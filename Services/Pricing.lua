-- Posting suggestions: what price and how many to put up. Pure: takes plain tables, no WoW calls.
-- All money is integer copper; the auction house cut is in basis points (500 = 5%).
local _, ns = ...
local P = {}
ns.Pricing = P

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

-- What a sale pays after the cut: net, cut.
function P.Net(unitPrice, qty, cutBps)
  local total = unitPrice * qty
  local cut = floor(total * cutBps / 10000)
  return total - cut, cut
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

function P.Floor(cost, vendorSell, cutBps)
  cutBps = cutBps or 0
  local f = 1
  if cost and cost > 0 then f = max(f, returning(cost, cutBps)) end
  if vendorSell and vendorSell > 0 then f = max(f, returning(vendorSell + 1, cutBps)) end
  return f
end

-- o = {
--   tiers      other sellers' listings, cheapest first: { {unitPrice, quantity} }
--   ownQty     units you already have listed;  have  units in your bags
--   cost       your average cost (Merchant's Eye ledger), vendorSell  vendor price per unit
--   market     market price when nobody is listing (Eye's median); perDay  sales a day (Eye)
--   undercut   copper under the lowest seller (default 1); cutBps
-- }
-- Returns { price, qty, floor, lowest, lowestQty, basis, cheaper, notes = {} }
--   basis: "undercut" (just under the lowest seller), "floor" (the lowest is below your floor,
--   so you would not be first), "market" (nobody listing), "none" (no price known: type one).
--   cheaper: units listed below the suggested price.
function P.Suggest(o)
  local cutBps = o.cutBps or 500
  local r = { notes = {}, floor = P.Floor(o.cost, o.vendorSell, cutBps), cheaper = 0 }
  local first = o.tiers and o.tiers[1]
  r.lowest, r.lowestQty = first and first.unitPrice, first and first.quantity
  if r.lowest then
    r.price, r.basis = max(1, r.lowest - (o.undercut or 1)), "undercut"
  elseif o.market then
    r.price, r.basis = o.market, "market"
    r.notes[#r.notes + 1] = "Nobody else is listing it: priced at the market"
  else
    r.basis = "none"
    r.notes[#r.notes + 1] = "No price known: type one"
  end
  if r.price and r.price < r.floor then
    r.price, r.basis = r.floor, "floor"
    r.notes[#r.notes + 1] = "The lowest seller is under your floor (your cost or the vendor price)"
  end
  if r.price then
    for _, t in ipairs(o.tiers or {}) do
      if t.unitPrice < r.price then r.cheaper = r.cheaper + t.quantity end
    end
  end

  local have, own = o.have or 0, o.ownQty or 0
  if o.perDay and o.perDay > 0 then
    local day = max(1, floor(o.perDay + 0.5))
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

return P
