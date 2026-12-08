-- Notices a full auction house scan (the game's ReplicateItems, which AHledger and other price
-- addons use), so Hand can say so while it runs: it ties up the auction house, and searches
-- wait for it. Only the start is hooked; nothing of the scanning addon is read or changed.
local _, ns = ...
local On = ns.Modules.On("hand")
local Scan = {}
ns.Scan = Scan

Scan.LIMIT = 180 -- forget a scan that never said it finished after this many seconds
Scan.SERVER_GAP = 15 * 60 -- the server allows one full scan every 15 minutes (account-wide)
Scan.REFUSED_SHOWN = 30 -- seconds a refusal stays in the title bar
local started -- GetTime() when the running scan started
local refusedAt -- GetTime() when the server last refused one

local function now() return GetTime and GetTime() or time() end
local function notify() if Scan.onUpdate then Scan.onUpdate() end end

-- Seconds the scan has been running, or nil when none is.
function Scan.Running()
  if not started then return nil end
  local s = now() - started
  if s > Scan.LIMIT then started = nil; return nil end
  return math.floor(s)
end

-- The last full scan Eye read for this market: its unix time, or nil.
function Scan.LastAt()
  local s = ns.db and ns.db.scan
  return s and tonumber(s.at) or nil
end

-- True when a scan asked for now comes too soon after the last one, so the server will refuse
-- it and the prices stay those of the last scan.
function Scan.TooSoon(unixNow)
  local at = Scan.LastAt()
  return at ~= nil and (unixNow or time()) - at < Scan.SERVER_GAP
end

-- True for a while after the server refused a scan.
function Scan.Refused()
  if refusedAt and now() - refusedAt <= Scan.REFUSED_SHOWN then return true end
  refusedAt = nil
  return false
end

function Scan.Started() started, refusedAt = now(), nil; notify() end
function Scan.Finished() if started then started = nil; notify() end end
-- The server dropped a request. While a scan is waiting that is almost surely the scan.
function Scan.Dropped()
  if not started then return end
  started, refusedAt = nil, now()
  notify()
end

-- Added through the module's events (at login, or when the AH opens if the game had no
-- ReplicateItems before), so it is never added while all of Hand's parts are off or the old
-- Merchant's Hand addon blocks them. A hook cannot be taken back, so it also does nothing if Hand
-- is blocked after it went in.
local hooked = false
function Scan.Hook()
  local AH = C_AuctionHouse
  if hooked or not (hooksecurefunc and AH and AH.ReplicateItems) then return hooked end
  hooked = true
  hooksecurefunc(AH, "ReplicateItems", function() if ns.Modules.IsOn("hand") then Scan.Started() end end)
  return hooked
end

On("PLAYER_LOGIN", function() Scan.Hook() end)
On("REPLICATE_ITEM_LIST_UPDATE", function() Scan.Finished() end)
On("AUCTION_HOUSE_SHOW", function() Scan.Hook() end)
On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function() Scan.Dropped() end)
On("AUCTION_HOUSE_CLOSED", function() Scan.Finished(); refusedAt = nil end)

return Scan
