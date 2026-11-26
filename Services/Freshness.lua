-- Data confidence labels. Pure: no WoW globals.
local _, ns = ...
local Freshness = {}
ns.Freshness = Freshness

Freshness.RECENT_SECONDS = 2 * 3600 -- AHledger sync refreshes every 30 minutes
Freshness.STALE_SECONDS = 24 * 3600

-- info: { live = bool, updated = unix seconds or nil, snapshot = bool, hasPrice = bool }
-- Returns "live", "recent", "stale", "historical" or "none".
function Freshness.State(info, now)
  if not info or not info.hasPrice then return "none" end
  if info.live then return "live" end
  if info.snapshot or not info.updated then return "historical" end
  local age = now - info.updated
  if age <= Freshness.RECENT_SECONDS then return "recent" end
  if age <= Freshness.STALE_SECONDS then return "stale" end
  return "historical"
end

-- "5 min ago", "3 h ago", "2 d ago".
function Freshness.Age(updated, now)
  if not updated then return "unknown age" end
  local s = now - updated
  if s < 60 then return "just now" end
  if s < 3600 then return math.floor(s / 60) .. " min ago" end
  if s < 86400 then return math.floor(s / 3600) .. " h ago" end
  return math.floor(s / 86400) .. " d ago"
end

return Freshness
