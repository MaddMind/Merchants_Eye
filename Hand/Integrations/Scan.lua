-- Notices a full auction house scan (the game's ReplicateItems, which AHledger and other price
-- addons use), so Hand can say so while it runs: it ties up the auction house, and searches
-- wait for it. Only the start is hooked; nothing of the scanning addon is read or changed.
local _, ns = ...
local On = ns.Modules.On("hand")
local Scan = {}
ns.Scan = Scan

Scan.LIMIT = 300 -- forget a scan that never arrived after this many seconds
Scan.READ_LIMIT = 120 -- forget an arrived scan Eye never finished reading after this many seconds
Scan.SERVER_GAP = 15 * 60 -- the server allows one full scan every 15 minutes (account-wide)
Scan.REFUSED_SHOWN = 30 -- seconds a refusal stays in the title bar
local started -- GetTime() when the running scan started
local dropped -- the server dropped a request while the scan was waiting (maybe the scan, maybe not)
local readingAt -- GetTime() when the scan's list arrived; Eye is reading it
local refusedAt -- GetTime() when the server last refused one

local function now() return GetTime and GetTime() or time() end
local function notify() if Scan.onUpdate then Scan.onUpdate() end end

-- Seconds the scan has been running, or nil when none is. A scan that never arrives is forgotten
-- after Scan.LIMIT; if the server dropped a request meanwhile, that was the scan being refused.
function Scan.Running()
  if not started then return nil end
  local s = now() - started
  if s > Scan.LIMIT then
    started = nil
    if dropped then refusedAt = now() end
    dropped = nil
    return nil
  end
  return math.floor(s)
end

-- True while the scan's list has arrived and Eye is reading the prices out of it.
function Scan.Reading()
  if readingAt and now() - readingAt <= Scan.READ_LIMIT then return true end
  readingAt = nil
  return false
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

local function refused() started, dropped, readingAt, refusedAt = nil, nil, nil, now(); notify() end

function Scan.Started() started, dropped, readingAt, refusedAt = now(), nil, nil, nil; notify() end
-- The scan's list arrived (the game raises this again as its item data loads; only the first
-- counts). Eye reads it next and says how that went through Scan.Read.
function Scan.Arrived()
  if not started then return end
  started, dropped, readingAt = nil, nil, now()
  notify()
end
-- Eye finished reading the list: "new" (prices updated), "same" (the old list again: the server
-- refused the scan) or "none" (nothing in it).
function Scan.Read(outcome)
  if outcome == "same" and (readingAt or started) then return refused() end
  if readingAt or started then started, dropped, readingAt = nil, nil, nil; notify() end
end
function Scan.Finished() if started or readingAt then started, dropped, readingAt = nil, nil, nil; notify() end end
-- The server dropped a request. A scan asked for too soon is refused, so then this is it. During
-- a scan the server is busy and drops other addons' searches too, so otherwise it is only noted:
-- the scan is called refused only if its list never arrives (Scan.Running) or comes back
-- unchanged (Scan.Read).
function Scan.Dropped()
  if not started then return end
  if Scan.TooSoon(time()) then return refused() end
  dropped = true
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
On("REPLICATE_ITEM_LIST_UPDATE", function() Scan.Arrived() end)
On("AUCTION_HOUSE_SHOW", function() Scan.Hook() end)
On("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", function() Scan.Dropped() end)
-- Closing the AH stops Eye reading a list it has not finished, so the line clears then.
On("AUCTION_HOUSE_CLOSED", function() Scan.Finished(); refusedAt = nil end)

return Scan
