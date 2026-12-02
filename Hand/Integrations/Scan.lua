-- Notices a full auction house scan (the game's ReplicateItems, which AHledger and other price
-- addons use), so Hand can say so while it runs: it ties up the auction house, and searches
-- wait for it. Only the start is hooked; nothing of the scanning addon is read or changed.
local _, ns = ...
local On = ns.Modules.On("hand")
local Scan = {}
ns.Scan = Scan

Scan.LIMIT = 180 -- forget a scan that never said it finished after this many seconds
local started -- GetTime() when the running scan started

local function now() return GetTime and GetTime() or time() end
local function notify() if Scan.onUpdate then Scan.onUpdate() end end

-- Seconds the scan has been running, or nil when none is.
function Scan.Running()
  if not started then return nil end
  local s = now() - started
  if s > Scan.LIMIT then started = nil; return nil end
  return math.floor(s)
end

function Scan.Started() started = now(); notify() end
function Scan.Finished() if started then started = nil; notify() end end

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
On("AUCTION_HOUSE_CLOSED", function() Scan.Finished() end)

return Scan
