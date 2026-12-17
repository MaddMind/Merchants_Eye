-- Browsing the auction house for searches parsed by Query: each search is sent in turn (with the
-- throttle), its results merged into one list, and stat filters checked against each item's
-- tooltip. Also loads the auctions of one non-commodity item for buying.
--   Browse.rows      merged result rows (see Results.Collect)
--   Browse.listings  [keyString] = { {auctionID, quantity, buyout, unit, link} } cheapest first
local _, ns = ...
local On = ns.Modules.On("hand")
local Browse = { rows = {}, listings = {}, running = false }
ns.Browse = Browse

Browse.MAX_PER_SEARCH = 3000 -- results read per search (cheapest first); wide categories have many
local TIMEOUT = 8
local run, gen = nil, 0
local loadLater, loadWaiting -- an item to load once the auction house is free (see LoadItem)

-- Listeners (kind, a): the Search & Buy and Sell tabs both listen, so this is a list.
local listeners = {}
function Browse.Listen(fn) listeners[#listeners + 1] = fn end
local function notify(kind, a)
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, kind, a)
    if not ok then ns.Diagnostics.Record("Browse listener", err) end
  end
end

local QUALITY_FILTER = { [0] = "PoorQuality", "CommonQuality", "UncommonQuality", "RareQuality", "EpicQuality", "LegendaryQuality" }

-- The query table SendBrowseQuery takes.
function Browse.BuildQuery(q)
  local F = Enum.AuctionHouseFilter or {}
  local filters = {}
  local quals = q.qualities and #q.qualities > 0 and q.qualities or { 0, 1, 2, 3, 4, 5 }
  for _, n in ipairs(quals) do
    local f = F[QUALITY_FILTER[n]]
    if f then filters[#filters + 1] = f end
  end
  if #(q.qualities or {}) == 0 and F.ArtifactQuality then filters[#filters + 1] = F.ArtifactQuality end
  if q.exact and F.ExactMatch then filters[#filters + 1] = F.ExactMatch end
  if q.usable and F.UsableOnly then filters[#filters + 1] = F.UsableOnly end
  return {
    searchString = q.text or "",
    sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } },
    filters = filters,
    itemClassFilters = ns.Query.ClassFilters(q),
    minLevel = q.minLevel, maxLevel = q.maxLevel,
  }
end

-- An item link good enough for a tooltip: the item, and its random suffix when it has one.
function Browse.LinkFor(key)
  if key.itemSuffix and key.itemSuffix ~= 0 then return string.format("item:%d::::::%d", key.itemID, key.itemSuffix) end
  return "item:" .. key.itemID
end

-- Tooltip lines for a key, or nil while the item's data is still loading. The game's own item-key
-- tooltip is used where the client has it (it knows the key's suffix best), else the item link.
local function tooltipData(key)
  local T = C_TooltipInfo
  if not T then return nil end
  if T.GetItemKey and key.itemSuffix and key.itemSuffix ~= 0 then
    local ok, data = pcall(T.GetItemKey, key.itemID, key.itemLevel or 0, key.itemSuffix)
    if ok and data and data.lines and #data.lines > 0 then return true, data end
  end
  if not T.GetHyperlink then return nil end
  return pcall(T.GetHyperlink, Browse.LinkFor(key))
end
function Browse.TooltipLines(key)
  local ok, data = tooltipData(key)
  if not (ok and data and data.lines and #data.lines > 0) then return nil end
  local out = {}
  for _, l in ipairs(data.lines) do
    if l.leftText then out[#out + 1] = l.leftText end
    if l.rightText then out[#out + 1] = l.rightText end
  end
  if out[1] == nil or out[1] == "" or out[1] == RETRIEVING_ITEM_INFO then return nil end
  return out
end

local function toRow(r)
  local key = r.itemKey
  local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(key)
  local name, _, stack, icon, sell = ns.Bags.ItemInfo(key.itemID)
  local commodity
  if info and info.isCommodity ~= nil then commodity = info.isCommodity else commodity = (stack or 1) > 1 end
  local q = ns.Eye.Quote(key.itemID)
  local known = (info and info.itemName) or name
  if not known and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, key.itemID) end
  return {
    unnamed = not known or nil,
    key = key, id = key.itemID, name = known or ("item " .. key.itemID),
    quality = info and info.quality, icon = (info and info.iconFileID) or icon,
    commodity = commodity, qty = r.totalQuantity, price = r.minPrice, mine = r.containsOwnerItem,
    market = q and (q.median or q.minBuyout), vendor = sell,
  }
end

-- Stat filters and a "tooltip says" condition need the item's tooltip.
-- Asks the client again for the data of rows still without a name.
local function requestNames(rows)
  local AH = C_AuctionHouse
  for _, r in ipairs(rows) do
    if r.unnamed then
      if AH.GetItemKeyInfo and r.key then pcall(AH.GetItemKeyInfo, r.key) end
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, r.id) end
    end
  end
end

local function needsLines(q) return (q.stats and #q.stats > 0) or (q.notStats and #q.notStats > 0) or q.tip or q.new or q.unlearned end

-- The checks that need the tooltip: stats, and "not collected yet" (or unlearned recipes).
-- A random suffix's stats can be missing from the tooltip built from an item key, so the name's
-- suffix ("of the Monkey") counts too.
local function linesPass(row, q, lines)
  if (q.stats and #q.stats > 0) or (q.notStats and #q.notStats > 0) then
    local all = ns.Query.WithSuffixStats(lines, not row.unnamed and row.name or nil)
    if not ns.Query.StatsMatch(q.stats, all) or not ns.Query.StatsNone(q.notStats, all) then return false end
  end
  if (q.new or q.unlearned) and not ns.Collect.IsNew(row.id, row.key, lines, q.unlearned) then return false end
  return true
end

local function renameIn(rows, id)
  local n = 0
  for _, r in ipairs(rows) do
    if r.unnamed and (id == nil or r.id == id) then
      local info = C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(r.key)
      local name, _, _, icon = ns.Bags.ItemInfo(r.id)
      local known = (info and info.itemName) or name
      if known then
        r.name, r.unnamed = known, nil
        r.quality = r.quality or (info and info.quality)
        r.icon = r.icon or (info and info.iconFileID) or icon
        n = n + 1
      end
    end
  end
  return n
end

-- Fills in names (and quality, icon) of rows whose item data had not loaded yet. Returns how many.
function Browse.Rename(id) return renameIn(Browse.rows, id) end

local function consider(row, q)
  local lines
  if needsLines(q) then
    lines = Browse.TooltipLines(row.key)
    if not lines then
      run.pending[ns.Results.KeyString(row.key)] = { row = row, q = q }
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, row.id) end
      return
    end
    if not linesPass(row, q, lines) then return end
  end
  ns.Results.Collect(Browse.rows, run.seen, { row }, q, lines)
end

local nextSearch

-- Gives up on a search only after TIMEOUT seconds with no new page (a big category comes in
-- many pages, so the clock restarts with each one).
local function watchdog()
  run.tick = (run.tick or 0) + 1
  local myGen, myI, myTick = gen, run.i, run.tick
  C_Timer.After(TIMEOUT, function()
    if gen == myGen and run and run.i == myI and run.tick == myTick and not run.done then nextSearch() end
  end)
end

-- Asks for the next page, waiting for the throttle when the auction house is busy.
local function requestMore()
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then run.wantMore = true; return end
  run.wantMore = false
  AH.RequestMoreBrowseResults()
end

local function readResults()
  if not run then return end
  watchdog()
  local q = run.queries[run.i]
  local list = C_AuctionHouse.GetBrowseResults() or {}
  for i = run.read + 1, #list do consider(toRow(list[i]), q) end
  run.read = #list
  notify("rows")
  Browse.RetryNames()
  local full = (not C_AuctionHouse.HasFullBrowseResults) or C_AuctionHouse.HasFullBrowseResults()
  if not full and #list < Browse.MAX_PER_SEARCH and C_AuctionHouse.RequestMoreBrowseResults then
    run.more = true
    requestMore()
  else
    nextSearch()
  end
end

nextSearch = function()
  if not run then return end
  if not ns.Search.IsOpen() then Browse.Stop("closed"); return end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then run.waiting = true; return end
  run.waiting = false
  run.i, run.read, run.more = run.i + 1, 0, false
  local q = run.queries[run.i]
  if not q then
    run.done = true
    Browse.running = false
    notify("done", #Browse.rows)
    if loadLater then C_Timer.After(0, loadWaiting) end
    return
  end
  notify("searching", q.source)
  local ok, err = pcall(AH.SendBrowseQuery, Browse.BuildQuery(q))
  if not ok then ns.Diagnostics.Record("SendBrowseQuery", err); nextSearch(); return end
  watchdog()
end

-- Starts the searches (Query.Parse output). Returns true, or false and why.
function Browse.Run(queries)
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  gen = gen + 1
  Browse.rows = {}
  -- Stat searches also look for random-suffix gear by name ("of Magic"): Query.WithSuffixSearches.
  run = { queries = ns.Query.WithSuffixSearches(queries), i = 0, seen = {}, pending = {} }
  Browse.running = true
  nextSearch()
  return true
end

function Browse.Stop(why)
  gen = gen + 1
  run, Browse.running, loadLater = nil, false, nil
  notify("stopped", why)
end

function Browse.Status()
  if not run then return nil end
  return run.i, #run.queries, run.done
end

-- Loads the auctions of a non-commodity item (for buying one). Returns true, or false and why.
-- While the auction house is busy (or a search is still running) it waits and loads it after.
function Browse.LoadItem(key)
  local AH = C_AuctionHouse
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if (AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady()) or (run and not run.done) then
    loadLater = key
    return true, "waiting"
  end
  loadLater = nil
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  local ok, err = pcall(AH.SendSearchQuery, key, sorts, true)
  if not ok then return false, tostring(err) end
  return true
end

-- Which way the server orders gear at the same price (Undercut.TieOrder), added up over the
-- item searches seen: ns.hand.tieOrder = { newest, oldest, mixed }. /meye tieorder reports it.
function Browse.TallyTies(list)
  if type(ns.hand) ~= "table" then return end
  local t = ns.Undercut.TieOrder(list)
  local db = ns.hand.tieOrder or { newest = 0, oldest = 0, mixed = 0 }
  for k, n in pairs(t) do db[k] = (db[k] or 0) + n end
  ns.hand.tieOrder = db
end

function Browse.TieReport()
  local t = type(ns.hand) == "table" and ns.hand.tieOrder
  local n = t and (t.newest + t.oldest + t.mixed) or 0
  if n == 0 then return "No gear seen at the same price yet: look up some gear in Merchant's Hand first." end
  return "Gear at the same price, in the auction house's list (" .. n .. " price groups seen): newest first " .. t.newest
    .. ", oldest first " .. t.oldest .. ", mixed " .. t.mixed .. "."
end

local function readItems(key)
  local AH = C_AuctionHouse
  local ks = ns.Results.KeyString(key)
  local out, all = {}, {}
  for i = 1, (AH.GetNumItemSearchResults(key) or 0) do
    local r = AH.GetItemSearchResultInfo(key, i)
    if r and r.buyoutAmount and r.buyoutAmount > 0 then all[#all + 1] = { auctionID = r.auctionID, unit = r.buyoutAmount } end
    if r and r.buyoutAmount and r.buyoutAmount > 0 and not r.containsOwnerItem then
      -- The auction house groups identical auctions: quantity is how many are up at this price,
      -- and buyoutAmount is the price of one (a buyout buys one of them).
      out[#out + 1] = { auctionID = r.auctionID, quantity = r.quantity or 1, buyout = r.buyoutAmount,
        unit = r.buyoutAmount, link = r.itemLink, timeLeft = r.timeLeft }
    end
  end
  -- Cheapest first, keeping the server's order within a price (buying goes top down, as the game's list).
  for i, x in ipairs(out) do x.pos = i end
  table.sort(out, function(a, b) if a.unit ~= b.unit then return a.unit < b.unit end return a.pos < b.pos end)
  Browse.TallyTies(all)
  Browse.listings[ks] = out
  return ks
end

On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() if run and not run.done then readResults() end end)
On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function() if run and not run.done then readResults() end end)
loadWaiting = function()
  if loadLater and not (run and not run.done) then
    local key = loadLater
    Browse.LoadItem(key)
  end
end
function Browse.Waiting() return loadLater end

On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  if not run or run.done then loadWaiting(); return end
  if run.wantMore then requestMore() elseif run.waiting then nextSearch() end
end)
On("ITEM_SEARCH_RESULTS_UPDATED", function(_, key)
  if not key then return end
  notify("listings", readItems(key))
end)
local function renamed(id)
  if Browse.Rename(id) > 0 then notify("rows") end
  if ns.Owned and renameIn(ns.Owned.rows or {}, id) > 0 and ns.Owned.Renamed then ns.Owned.Renamed() end
end

-- Names that don't arrive by event (the client doesn't always say) are asked for again every
-- second, up to RETRIES times, until every row has one.
local RETRIES, retryGen = 10, 0
local function anyUnnamed(rows) for _, r in ipairs(rows) do if r.unnamed then return true end end return false end
local function retryTick(myGen, left)
  local owned = (ns.Owned and ns.Owned.rows) or {}
  if myGen ~= retryGen or left <= 0 or not (anyUnnamed(Browse.rows) or anyUnnamed(owned)) then return end
  requestNames(Browse.rows); requestNames(owned)
  C_Timer.After(1, function()
    if myGen ~= retryGen then return end
    renamed(nil); retryTick(myGen, left - 1)
  end)
end
-- New rows came in: (re)start the retries with the full count.
function Browse.RetryNames()
  retryGen = retryGen + 1
  retryTick(retryGen, RETRIES)
end
On("ITEM_DATA_LOAD_RESULT", function(_, id) renamed(id) end)
On("ITEM_KEY_ITEM_INFO_RECEIVED", function(_, id) renamed(id) end)
On("GET_ITEM_INFO_RECEIVED", function(_, id)
  renamed(id)
  if not (run and next(run.pending)) then return end
  local changed = false
  for ks, p in pairs(run.pending) do
    if p.row.id == id then
      local lines = Browse.TooltipLines(p.row.key)
      if lines then
        run.pending[ks] = nil
        if linesPass(p.row, p.q, lines) then
          local before = #Browse.rows
          ns.Results.Collect(Browse.rows, run.seen, { p.row }, p.q, lines)
          changed = changed or #Browse.rows > before
        end
      end
    end
  end
  if changed then notify("rows") end
end)
On("AUCTION_HOUSE_CLOSED", function() if run then Browse.Stop("closed") end end)

return Browse
