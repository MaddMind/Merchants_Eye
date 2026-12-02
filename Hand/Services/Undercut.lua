-- Your own auctions against the other sellers: is each one still the lowest? Pure.
local _, ns = ...
local U = {}
ns.Undercut = U

-- mine: your price each. lowest: the lowest other seller's price each, false when nobody else
-- sells it, nil when not checked yet. Returns { state, by } with state one of
-- "lowest", "tied", "alone", "undercut" (by = how much cheaper they are), "slight" (undercut, but
-- by less than the repost threshold: minBy copper or minPct percent of your price), "unknown".
function U.Status(mine, lowest, minBy, minPct)
  if not mine or lowest == nil then return { state = "unknown" } end
  if lowest == false then return { state = "alone" } end
  if lowest < mine then
    local by = mine - lowest
    if by < (minBy or 0) or by * 100 < mine * (minPct or 0) then return { state = "slight", by = by } end
    return { state = "undercut", by = by }
  end
  if lowest == mine then return { state = "tied" } end
  return { state = "lowest", by = lowest - mine }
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

-- The undercut ones, as a chat line: "Linen Cloth (by 2c), Sword (by 1s)", at most `max` named.
function U.Report(rows, fmt, max)
  local names, n = {}, 0
  for _, r in ipairs(rows or {}) do
    if not r.sold and r.status and r.status.state == "undercut" then
      n = n + 1
      if #names < (max or 5) then names[#names + 1] = (r.name or "?") .. " (by " .. fmt(r.status.by) .. ")" end
    end
  end
  if n == 0 then return nil end
  local more = n > #names and (" and " .. (n - #names) .. " more") or ""
  return table.concat(names, ", ") .. more, n
end

return U
