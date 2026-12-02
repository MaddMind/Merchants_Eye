-- Reads full scans for two things: every item's count and lowest price as of the scan (db.scan,
-- used by Market.Quote when it is newer than the price source), and random-stat versions.
-- Notes what each random-stat version of an item is listed for, from what the auction house
-- already shows: browse results (one row per version, with its lowest price), item searches (every
-- listing of one version) and full scans (ReplicateItems, which AHledger and other addons run).
-- Reads only; it never searches or scans by itself. Your own auctions are left out.
local _, ns = ...
local VR = { listeners = {} } -- listeners: f(items, now) after each full scan is read
ns.VersionRecorder = VR

local function store() return ns.db and ns.db.versions end
local function AH() return C_AuctionHouse end

-- A plain number, or nil for anything else, including values the game keeps secret.
local function num(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return type(v) == "number" and v or nil
end

local function suffixOf(key)
  local s = key and num(key.itemSuffix)
  if s and s ~= 0 then return s end
end

local function keyName(key)
  local a = AH()
  if not (a and a.GetItemKeyInfo) then return nil end
  local ok, info = pcall(a.GetItemKeyInfo, key)
  local n = ok and info and info.itemName
  return type(n) == "string" and not (issecretvalue and issecretvalue(n)) and n or nil
end

local function browse(results)
  local s, now = store(), time()
  if not s then return end
  for _, r in ipairs(results or {}) do
    local key = r.itemKey
    local id, suffix = key and num(key.itemID), suffixOf(key)
    local price = num(r.minPrice)
    -- A row whose only listing is yours says nothing about what others ask.
    local onlyMine = r.containsOwnerItem and num(r.totalQuantity) == 1
    if id and suffix and price and price > 0 and not onlyMine then
      ns.Versions.Record(s, id, suffix, price, now, keyName(key))
    end
  end
end

function VR.Browse()
  local a = AH()
  if not (a and a.GetBrowseResults) then return end
  local ok, results = pcall(a.GetBrowseResults)
  if ok then browse(results) end
end

function VR.ItemSearch(key)
  local a, s = AH(), store()
  local id = key and num(key.itemID)
  if not (a and s and id and a.GetNumItemSearchResults and a.GetItemSearchResultInfo) then return end
  local low = {} -- suffix -> { each, name }
  local n = num(a.GetNumItemSearchResults(key)) or 0
  for i = 1, n do
    local r = a.GetItemSearchResultInfo(key, i)
    if r and not r.containsOwnerItem then
      local link = type(r.itemLink) == "string" and not (issecretvalue and issecretvalue(r.itemLink)) and r.itemLink or nil
      local lid, lsuffix = ns.Versions.FromLink(link)
      local sfx = lsuffix or suffixOf(key)
      local each = num(r.buyoutAmount)
      if each and sfx and (not lid or lid == id) then
        each = each / math.max(1, num(r.quantity) or 1)
        local cur = low[sfx]
        if not cur or each < cur.each then low[sfx] = { each = each, name = link and link:match("%[(.-)%]") } end
      end
    end
  end
  local now = time()
  for sfx, v in pairs(low) do ns.Versions.Record(s, id, sfx, v.each, now, v.name or keyName(key)) end
end

-- A full scan holds tens of thousands of auctions. The game raises REPLICATE_ITEM_LIST_UPDATE
-- when the scan arrives and again each time more of its item data loads, so reading on every
-- event would start over and over (and asking for links loads more data, which raises it again).
-- So: one read per scan, a moment after its events go quiet, a few milliseconds per frame, only
-- rows whose data is already loaded, and never while the auction house is closed.
VR.FRAME_MS = 4       -- reading time per frame
VR.QUIET = 2          -- seconds without a new update before reading
VR.MIN_GAP = 600      -- without the ReplicateItems hook: at most one read this often
local scanGen, pending, lastRead, open, hooked = 0, false, nil, false, false
local function clock() return debugprofilestop and debugprofilestop() or (os and os.clock and os.clock() * 1000) or 0 end

function VR.Replicate()
  local a, s = AH(), store()
  if not (a and s and a.GetNumReplicateItems and a.GetReplicateItemInfo and a.GetReplicateItemLink) then return end
  scanGen = scanGen + 1
  pending, lastRead = false, time()
  local myGen, total, i = scanGen, num(a.GetNumReplicateItems()) or 0, 0
  local me = UnitName and UnitName("player")
  local low = {} -- "id:suffix" -> { id, suffix, each, name }
  local items = {} -- itemID -> { listed (all sellers), lowest each (others only) }
  local function step()
    if myGen ~= scanGen or not open then return end
    local t0 = clock()
    while i < total do
      local idx = i
      i = i + 1
      local ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemID, hasAll = pcall(a.GetReplicateItemInfo, idx)
      buyout, count, itemID = ok and num(buyout), ok and num(count), ok and num(itemID)
      -- Every item's count and lowest price, as this scan saw them (see Market.Quote).
      if itemID and count and count > 0 then
        local it = items[itemID]
        if not it then it = { 0, nil }; items[itemID] = it end
        it[1] = it[1] + count
        if buyout and buyout > 0 and owner ~= me then
          local each = math.ceil(buyout / count)
          if not it[2] or each < it[2] then it[2] = each end
        end
      end
      -- Random-stat gear never stacks; skipping stacks saves asking for most links. Rows whose
      -- data has not loaded are skipped too: asking would load it and raise the event again.
      if buyout and buyout > 0 and count == 1 and itemID and owner ~= me and hasAll ~= false then
        local lok, link = pcall(a.GetReplicateItemLink, idx)
        local id, suffix = ns.Versions.FromLink(lok and type(link) == "string" and link or nil)
        if id == itemID and suffix then
          local k = id .. ":" .. suffix
          local cur = low[k]
          if not cur or buyout < cur.each then
            low[k] = { id = id, suffix = suffix, each = buyout, name = type(name) == "string" and name or nil }
          end
        end
      end
      if i % 100 == 0 and clock() - t0 > VR.FRAME_MS then break end
    end
    if i < total then C_Timer.After(0, step); return end
    local now = time()
    for _, v in pairs(low) do ns.Versions.Record(s, v.id, v.suffix, v.each, now, v.name) end
    ns.Versions.Prune(s, now)
    if total > 0 and ns.db then
      ns.db.scan = { at = now, rows = total, items = items }
      for _, f in ipairs(VR.listeners) do
        local lok, err = pcall(f, items, now)
        if not lok and ns.Diagnostics then ns.Diagnostics.Record("scan listener", err) end
      end
      if ns.Market then ns.Market.Invalidate() end
      -- the open windows' estimates come from the scan just read
      if ns.MainWindow and ns.MainWindow.RefreshShown then ns.MainWindow.RefreshShown() end
    end
  end
  step()
end

-- A scan was asked for (by any addon): read its result once it has arrived.
local function hook()
  local a = AH()
  if hooked or not (hooksecurefunc and a and a.ReplicateItems) then return end
  hooked = true
  hooksecurefunc(a, "ReplicateItems", function() pending = true end)
end
hook()

local quietGen = 0
function VR.OnUpdate()
  if not open then return end
  -- Without the hook nothing says a new scan started, so only re-read after a long gap.
  if not pending and (hooked or (lastRead and time() - lastRead < VR.MIN_GAP)) then return end
  pending = true
  quietGen = quietGen + 1
  local my = quietGen
  C_Timer.After(VR.QUIET, function()
    if my == quietGen and pending and open then
      local ok, err = pcall(VR.Replicate)
      if not ok and ns.Diagnostics then ns.Diagnostics.Record("versions", err) end
    end
  end)
end

local function safe(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and ns.Diagnostics then ns.Diagnostics.Record("versions", err) end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() safe(VR.Browse) end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(_, added) safe(browse, added) end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(_, key) safe(VR.ItemSearch, key) end)
ns.On("REPLICATE_ITEM_LIST_UPDATE", function() safe(VR.OnUpdate) end)
ns.On("AUCTION_HOUSE_SHOW", function() open = true; hook() end)
ns.On("AUCTION_HOUSE_CLOSED", function() open, pending = false, false; scanGen = scanGen + 1 end)

return VR
