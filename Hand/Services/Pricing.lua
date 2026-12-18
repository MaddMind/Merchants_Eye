-- Posting suggestions: what price and how many to put up. Pure: takes plain tables, no WoW calls.
-- All money is integer copper; the auction house cut is in basis points (500 = 5%).
local _, ns = ...
local P = {}
ns.Pricing = P

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

-- What a sale pays after the cut: net, cut. The cut is Eye's (Core/Services/Profit.lua).
function P.Net(unitPrice, qty, cutBps)
  local cut, net = ns.Profit.Cut(unitPrice * qty, cutBps or 0)
  return net, cut
end

-- The lowest unit price worth posting at: after the cut it must at least return what you paid
-- (cost) and beat selling to a vendor (vendorSell). Never below 1c.
-- The lowest unit price whose sale returns at least `target` after the cut (rounded down, as
-- the cut is).
local function returning(target, cutBps)
  local keep = 10000 - cutBps
  local p = ceil(target * 10000 / keep)
  while p > 1 and P.Net(p - 1, 1, cutBps) >= target do p = p - 1 end
  return p
end

-- The deposit is left out on purpose: a sale pays it back (Core/Deposit.lua), so it never eats
-- into what a sale makes. It is only lost when an auction expires or is cancelled.
function P.Floor(cost, vendorSell, cutBps)
  cutBps = cutBps or 0
  local f = 1
  if cost and cost > 0 then f = max(f, returning(cost, cutBps)) end
  if vendorSell and vendorSell > 0 then f = max(f, returning(vendorSell + 1, cutBps)) end
  return f
end

-- Your place in line at a price. On WoW Forever's auction house the cheapest listing sells first
-- and, at the same price, the newest one does (players report this for stackable goods; Eye
-- assumes gear works the same). So only cheaper stock is ahead of a new post: stock at your
-- price is competition (anyone posting after you at it goes first), dearer stock is behind you.
-- listings: { {unitPrice or price, quantity} } in any order (quantity defaults to 1); price: yours.
-- Returns { cheaper (units under your price), cost (buying them all), cheapest, same (units at
-- exactly your price) }, or nil when either is not known. The one place "ahead" is counted.
function P.Queue(listings, price)
  if not (price and listings) then return nil end
  local q = { cheaper = 0, cost = 0, same = 0 }
  for _, l in ipairs(listings) do
    local p, n = l.unitPrice or l.price, l.quantity or 1
    if p and n > 0 then
      if p < price then
        q.cheaper, q.cost = q.cheaper + n, q.cost + p * n
        if not q.cheapest or p < q.cheapest then q.cheapest = p end
      elseif p == price then q.same = q.same + n end
    end
  end
  return q
end

P.MODES = {
  { "match", "Match the lowest" }, { "undercut", "Undercut the lowest" }, { "market", "Market price" },
  { "pct", "Percent of market" }, { "margin", "Your cost plus margin" },
}

-- o = {
--   tiers      other sellers' listings, cheapest first: { {unitPrice, quantity} }
--   ownQty     units you already have listed;  have  units in your bags
--   cost       your cost of one (Eye.Cost: what you paid, or a crafted item's materials), vendorSell  vendor price per unit
--   market     market price (Eye's median); perDay  sales a day (Eye)
--   mode       "match" (default), "undercut", "market", "pct" (pct of market), "margin" (cost + margin%)
--   undercut   copper under the lowest seller (default 1); pct (default 100); margin (default 20)
--   cutBps
--   demandFor  optional f(price) -> Eye's demand answer (PublicAPI.GetDemand) for the suggested price;
--              with a caution the quantity is half a day's sales
-- }
-- Returns { price, qty, floor, lowest, lowestQty, basis, cheaper, same, notes = {} }
--   basis: the mode used ("undercut", "match", "market", "pct", "margin"), "floor" when the price
--   was raised to your floor (your cost or the vendor price), or "none" (no price known: type one).
--   cheaper: units listed below the suggested price (ahead of yours); same: units at it (P.Queue).
function P.Suggest(o)
  local cutBps = o.cutBps or 500
  local r = { notes = {}, floor = P.Floor(o.cost, o.vendorSell, cutBps), cheaper = 0 }
  local first = o.tiers and o.tiers[1]
  r.lowest, r.lowestQty = first and first.unitPrice, first and first.quantity
  local function note(t) r.notes[#r.notes + 1] = t end
  local undercut = r.lowest and max(1, r.lowest - (o.undercut or 1))
  local mode = o.mode or "match"
  if mode == "match" then
    r.price, r.basis = r.lowest, "match"
  elseif mode == "market" then
    r.price, r.basis = o.market, "market"
    if not o.market then note("No market price") end
  elseif mode == "pct" then
    local pct = o.pct or 100
    r.price, r.basis = o.market and max(1, floor(o.market * pct / 100 + 0.5)), "pct"
    if not o.market then note("No market price") end
  elseif mode == "margin" then
    local m = o.margin or 20
    if o.cost and o.cost > 0 then
      r.price, r.basis = returning(ceil(o.cost * (100 + m) / 100), cutBps), "margin"
    else
      note("No cost known for a margin")
    end
  else
    r.price, r.basis = undercut, "undercut"
  end
  if not r.price then
    -- Fall back: the lowest seller's price (matching it is enough: the newest sells first), else the market.
    if r.lowest then r.price, r.basis = r.lowest, "match"; note("Using the lowest price instead")
    elseif o.market then
      r.price, r.basis = o.market, "market"
      note("Nobody else is listing it: priced at the market")
    else
      r.basis = "none"
      note("No price known: type one")
    end
  end
  if r.price and r.price < r.floor then
    r.price, r.basis = r.floor, "floor"
    r.notes[#r.notes + 1] = "The lowest seller is under your floor (your cost, materials or the vendor price)"
  end
  local q = P.Queue(o.tiers or {}, r.price)
  if q then r.cheaper, r.same = q.cheaper, q.same end

  local have, own = o.have or 0, o.ownQty or 0
  if o.demandFor and r.price and o.perDay and o.perDay > 0 then r.demand = o.demandFor(r.price) end
  if o.perDay and o.perDay > 0 then
    local day = max(1, floor(o.perDay + 0.5))
    if r.demand and r.demand.caution then
      local half = max(1, floor(o.perDay / 2 + 0.5)) -- as Demand.HalfDay (Hand's pure code loads without Eye's)
      if half < day then
        day = half
        r.notes[#r.notes + 1] = "Half a day's sales: the pace may not hold at this price"
      end
    end
    r.qty = max(0, day - own)
    if r.qty == 0 then
      r.notes[#r.notes + 1] = "You already have a day's sales listed (" .. own .. ")"
    end
  else
    r.qty = have
    if have > 0 then r.notes[#r.notes + 1] = "Sales pace unknown: posting everything you have" end
  end
  r.qty = min(r.qty, have)
  return r
end

-- Whether the chosen duration is likely too short to sell, from the day's sales: the units other
-- sellers list under your price go first (P.Queue: stock at your price is behind a new post), then yours. Says something only when it likely
-- changes the outcome: none of yours would sell before the auction ends, or most of them would
-- still be up (their part of the deposit lost). A post that sells a good part in time says
-- nothing, as sales come in bursts, not evenly through the day. perDay: Eye's sales a day (nil or
-- 0: nothing said); ahead: units that sell before yours (P.Queue's cheaper); qty: yours; hours: the
-- chosen duration; choices: durations in hours, shortest first (default WoW Forever's 2, 8, 24).
-- Returns nil or { hours (to sell all of yours), first (hours before yours start selling),
-- better (a longer choice that most of it sells in, or nil), text (short), detail }.
P.DURATION_HOURS = { 2, 8, 24 }
local function span(h)
  if h < 1 then return "under an hour" end
  if h < 36 then return "about " .. floor(h + 0.5) .. " h" end
  return "about " .. floor(h / 24 + 0.5) .. " days"
end
local function cap(t) return (t:gsub("^%l", string.upper)) end
function P.DurationHint(perDay, ahead, qty, hours, choices)
  if not (perDay and perDay > 0 and qty and qty > 0 and hours and hours > 0) then return nil end
  ahead = ahead or 0
  local need, first = (ahead + qty) / perDay * 24, ahead / perDay * 24
  local fits = function(h) return first < h and need <= 2 * h end -- some sell, and most of it
  if fits(hours) then return nil end
  local better
  for _, h in ipairs(choices or P.DURATION_HOURS) do
    if h > hours and fits(h) then better = h; break end
  end
  local at = " at " .. (perDay >= 10 and tostring(floor(perDay + 0.5)) or string.format("%.1f", perDay)) .. "/day"
  -- text: short enough for two lines beside Post; detail: the whole story, for its hover tip
  local text, detail
  if better then
    text = hours .. "h likely ends unsold: " .. better .. "h suits it"
    detail = "Sells in " .. span(need) .. at .. ": " .. hours .. "h likely comes back mostly unsold, " .. better .. "h suits it"
  elseif first >= hours then
    text = "Cheaper stock ahead: likely back unsold"
    detail = cap(span(first)) .. " of cheaper stock ahead" .. at .. ": likely back unsold"
  else
    text = "Too many for " .. hours .. "h: likely back unsold"
    detail = cap(span(need)) .. " to sell these" .. at .. ": most likely back unsold"
  end
  return { hours = need, first = first, better = better, text = text, detail = detail }
end

return P
