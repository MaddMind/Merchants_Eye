-- Eye's own full auction house scan, for when no other addon runs one. Eye reads every full scan
-- the game receives, whoever asked for it (Core/Integrations/VersionRecorder.lua), so another
-- addon's scan always comes first: Eye only asks for one itself when
--   * the player chose so (scan.mode "eye"; asked once, on the first auction house visit, by
--     Core/UI/ScanChoice.lua; "others" = another addon scans, Eye only reads) and Eye's last scan
--     of this market is older than scan.hours,
--   * the auction house has been open AutoScan.WAIT seconds and nobody else asked for a scan
--     meanwhile (price addons that scan do so as the auction house opens), and
--   * the server would take it: one full scan every 15 minutes, account-wide, counted from any
--     addon's request (db.replicateAt, kept outside the per-market data).
-- At most one request per auction house visit, never repeated after a refusal. The Scan button in
-- Merchant's Hand's title bar and /meye scan ask for one by hand, under the same 15-minute rule.
local _, ns = ...
local AS = {}
ns.AutoScan = AS

AS.WAIT = 15            -- seconds after the AH opens for another addon's scan to start first
AS.SERVER_GAP = 15 * 60 -- the server allows one full scan every 15 minutes (account-wide)

local open, openGen, askedThisVisit, othersThisVisit = false, 0, false, false
local mine = false -- the next ReplicateItems call is Eye's own

local function S() return ns.db and ns.db.settings and ns.db.settings.scan or {} end
local function AH() return C_AuctionHouse end

-- Unix time of the last full scan request from any addon, or nil.
function AS.LastRequest() return ns.db and tonumber(ns.db.replicateAt) or nil end
-- Unix time of the last full scan Eye read for this market, or nil.
function AS.LastScan() return ns.db and type(ns.db.scan) == "table" and tonumber(ns.db.scan.at) or nil end

-- Seconds until the server takes another full scan (0 when it would now). Pure but for ns.db.
function AS.Wait(now)
  local last = math.max(AS.LastRequest() or 0, AS.LastScan() or 0)
  if last <= 0 then return 0 end
  return math.max(0, AS.SERVER_GAP - ((now or time()) - last))
end

-- Whether Eye should ask for a scan on its own now: the pure part of the rules above.
-- st = { auto, hours, lastScan, wait (AS.Wait), others (another addon asked this visit), asked }
function AS.ShouldAuto(st)
  if not st.auto or st.asked or st.others then return false end
  if (st.wait or 0) > 0 then return false end
  local hours = tonumber(st.hours) or 2
  return not st.lastScan or (st.now - st.lastScan) >= hours * 3600
end

-- Asks the server for a full scan. Returns true, or false and why not (in words for the player).
function AS.Now(reason)
  local a = AH()
  if not (a and a.ReplicateItems) then return false, "this game has no full auction house scan" end
  if not open then return false, "open the auction house first" end
  if ns.Scan and ns.Scan.Running and ns.Scan.Running() then return false, "a scan is already running" end
  local wait = AS.Wait(time())
  if wait > 0 then
    return false, "the server allows one full scan every 15 minutes: next in " .. math.ceil(wait / 60) .. " min"
  end
  mine, askedThisVisit = true, true
  AS.reason = reason or "asked"
  local ok = pcall(a.ReplicateItems)
  mine = false
  if not ok then return false, "the game refused the scan" end
  return true
end

-- Every full scan request, from any addon, is noted (only the time; nothing of the caller is read).
local hooked = false
function AS.Hook()
  local a = AH()
  if hooked or not (hooksecurefunc and a and a.ReplicateItems) then return end
  hooked = true
  hooksecurefunc(a, "ReplicateItems", function()
    if ns.db then ns.db.replicateAt = time() end
    if not mine then othersThisVisit = true; AS.reason = nil end
  end)
end
AS.Hook()

function AS.Check()
  if not open then return false end
  local s = S()
  local now = time()
  if not AS.ShouldAuto({ auto = s.mode == "eye", hours = s.hours, lastScan = AS.LastScan(), wait = AS.Wait(now),
      others = othersThisVisit, asked = askedThisVisit, now = now }) then return false end
  return (AS.Now("auto"))
end

-- Checks again AS.WAIT seconds from now (on opening the AH, and right after the player chose).
function AS.Later()
  openGen = openGen + 1
  local gen = openGen
  if C_Timer and C_Timer.After then
    C_Timer.After(AS.WAIT, function()
      if gen ~= openGen then return end
      local ok, err = pcall(AS.Check)
      if not ok and ns.Diagnostics then ns.Diagnostics.Record("scan", err) end
    end)
  end
end

ns.On("AUCTION_HOUSE_SHOW", function()
  open, askedThisVisit, othersThisVisit = true, false, false
  AS.Hook()
  AS.Later()
  if S().mode == nil and ns.ScanChoice then ns.ScanChoice.Show() end
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  open = false; openGen = openGen + 1
  if ns.ScanChoice then ns.ScanChoice.Hide() end
end)

-- The player's answer: "eye" (Eye scans when no other addon has lately) or "others".
function AS.SetMode(mode)
  if not (ns.db and ns.db.settings) then return end
  ns.db.settings.scan = ns.db.settings.scan or {}
  ns.db.settings.scan.mode = (mode == "eye" or mode == "others") and mode or nil
  if mode == "eye" and open then AS.Later() end
end

-- For tests.
function AS._Open(v) open = v and true or false end

return AS
