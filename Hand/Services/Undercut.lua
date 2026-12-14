-- Your own auctions against the other sellers: is each one still the lowest? Pure.
local _, ns = ...
local U = {}
ns.Undercut = U

-- mine: your price each. lowest: the lowest other seller's price each, false when nobody else
-- sells it, nil when not checked yet. Returns { state, by } with state one of
-- "lowest", "tied", "alone", "undercut" (by = how much cheaper they are), "slight" (undercut, but
-- by less than the repost threshold: minBy copper or minPct percent of your price), "floor"
-- (undercut under your floor, Pricing.Floor: a repost can't beat them without selling under your
-- cost or the vendor price, so cancelling would only lose the deposit), "unknown".
function U.Status(mine, lowest, minBy, minPct, floor)
  if not mine or lowest == nil then return { state = "unknown" } end
  if lowest == false then return { state = "alone" } end
  if lowest < mine then
    local by = mine - lowest
    if floor and lowest < floor then return { state = "floor", by = by, floor = floor } end
    if by < (minBy or 0) or by * 100 < mine * (minPct or 0) then return { state = "slight", by = by } end
    return { state = "undercut", by = by }
  end
  if lowest == mine then return { state = "tied" } end
  return { state = "lowest", by = lowest - mine }
end

-- What other sellers list under your price: listings = { {price, quantity} } (any order),
-- mine = your price each. Returns { units, cost, cheapest, same } (cost = buying them all; same =
-- units at exactly your price, which are not under you: Pricing.Queue), units 0 when none are
-- under you; nil when mine or the listings are not known.
function U.Below(listings, mine)
  local q = ns.Pricing.Queue(listings, mine)
  if not q then return nil end
  return { units = q.cheaper, cost = q.cost, cheapest = q.cheapest, same = q.same }
end

-- Of the units at your price, how many were posted after yours: today's count less the count when
-- you posted (Poster.Remember's others). At the same price the newest sells first, so these sell
-- before yours. A lower bound: older ones that were cancelled or expired, or newer ones already
-- sold, hide some. nil when the count at posting is not known.
function U.Newer(same, atPost)
  if not (same and atPost) then return nil end
  return math.max(0, same - atPost)
end

-- In what order the auction house lists gear auctions at the same price, from one item search in
-- the server's order: list = { {auctionID, unit} }. Auction IDs rise as auctions are posted, so
-- falling IDs within a price mean newest first. Returns { newest, oldest, mixed } counts of the
-- price groups with two or more auctions (all 0 when none are tied).
function U.TieOrder(list)
  local out, groups, order = { newest = 0, oldest = 0, mixed = 0 }, {}, {}
  for _, l in ipairs(list or {}) do
    if l.unit and l.auctionID then
      if not groups[l.unit] then groups[l.unit] = {}; order[#order + 1] = l.unit end
      local g = groups[l.unit]; g[#g + 1] = l.auctionID
    end
  end
  for _, p in ipairs(order) do
    local g = groups[p]
    if #g > 1 then
      local up, down = 0, 0
      for i = 2, #g do if g[i] > g[i - 1] then up = up + 1 elseif g[i] < g[i - 1] then down = down + 1 end end
      local k = (down > 0 and up == 0) and "newest" or (up > 0 and down == 0) and "oldest" or "mixed"
      out[k] = out[k] + 1
    end
  end
  return out
end

-- "40 under you" / "40+ under you" (partial = the auction house sent only part of the list).
function U.BelowText(b)
  if not b or b.units == 0 then return nil end
  return b.units .. (b.partial and "+" or "") .. " under you"
end

-- How long the stock ahead of you (under you, plus any posted after you at your price: b.newer)
-- takes to sell at the day's sales: "~2 days at 20/day", "under a day at 45/day"; "--" when the
-- pace is unknown; nil when nothing is ahead.
function U.DaysText(b)
  if not b or b.units + (b.newer or 0) == 0 then return nil end
  if not b.days then return "--" end
  local pace = (b.perDay >= 10 and string.format("%d", math.floor(b.perDay + 0.5)) or string.format("%.1f", b.perDay)) .. "/day"
  if b.days < 1 then return "under a day at " .. pace end
  local d = b.days < 10 and string.format("%.1f", b.days):gsub("%.0$", "") or string.format("%d", math.floor(b.days + 0.5))
  return "~" .. d .. (d == "1" and " day" or " days") .. " at " .. pace
end

-- Counts over rows that have .status (sold rows are left out): { active, undercut, value }.
function U.Summary(rows)
  local out = { active = 0, undercut = 0, value = 0, sold = 0 }
  for _, r in ipairs(rows or {}) do
    if r.sold then out.sold = out.sold + 1
    else
      out.active = out.active + 1
      out.value = out.value + (r.buyout or 0)
      if r.status and r.status.state == "undercut" then out.undercut = out.undercut + 1 end
    end
  end
  return out
end

-- Time left: exact seconds when the game gives them, else its band (0 short ... 3 very long).
local BANDS = { [0] = "< 30m", "30m - 2h", "2h - 8h", "> 8h" } -- WoW Forever: auctions last 2h, 8h or 24h
function U.TimeText(seconds, band)
  if seconds and seconds > 0 then
    local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
    if h > 0 then return h .. "h " .. m .. "m" end
    return math.max(m, 1) .. "m"
  end
  return BANDS[band or -1] or "?"
end

-- The undercut ones, as a chat line: "Linen Cloth (by 2c, 40 under you), Sword (by 1s)", at most
-- `max` named (r.below, from U.Below, adds how many are listed under your price).
function U.Report(rows, fmt, max)
  local names, n = {}, 0
  for _, r in ipairs(rows or {}) do
    if not r.sold and r.status and r.status.state == "undercut" then
      n = n + 1
      local under = U.BelowText(r.below)
      if #names < (max or 5) then
        names[#names + 1] = (r.name or "?") .. " (by " .. fmt(r.status.by) .. (under and (", " .. under) or "") .. ")"
      end
    end
  end
  if n == 0 then return nil end
  local more = n > #names and (" and " .. (n - #names) .. " more") or ""
  return table.concat(names, ", ") .. more, n
end

return U
