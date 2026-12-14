-- Live commodity listings, read while the auction house is open, for the shopping list and for
-- Hand (ns.Search is this). Read-only: it searches and reads commodity listings; buying goes
-- through Hand's ns.Buy (Hand/Integrations/Buy.lua).
--   * Passive: whenever the game loads commodity listings for an item on the list (the player
--     opened it in the auction house), the listings are walked for the list's quantity.
--   * On request: Live.Check(items) searches each commodity item in turn, one at a time,
--     waiting for the auction house's throttle, with a timeout per item.
-- results[itemID] = Depth.Walk(...) plus at (unix seconds) and complete (all listings loaded).
local _, ns = ...
local Live = { results = {}, open = false }
ns.LiveAH = Live

local TIMEOUT = 4
local wanted = {}       -- itemID -> quantity the list needs
-- One queue of commodity searches for all of Eye and Hand: the auction house answers one search
-- at a time behind its throttle, so two queues would only trip over each other.
local queue, busy, gen = {}, nil, 0

-- Commodity listings as last read: listings[id] = { tiers = other sellers cheapest first
-- {unitPrice, quantity}, ownQty, ownLowest, complete, at }. Your own auctions are kept apart:
-- you cannot buy from or undercut yourself. Hand's Search & Buy and Sell tabs read this too.
Live.listings = {}

-- Listeners, called with the item read (nil when the queue empties or the AH opens or closes).
local listeners = {}
function Live.Listen(fn) listeners[#listeners + 1] = fn end
local function notify(id)
  -- the shopping list redraws for its own items only
  if Live.onUpdate and (id == nil or wanted[id]) then Live.onUpdate() end
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, id)
    if not ok and ns.Diagnostics then ns.Diagnostics.Record("Search listener", err) end
  end
end

function Live.Want(itemID, qty) wanted[itemID] = qty end
function Live.ClearWants() wanted = {} end
function Live.IsOpen() return Live.open end
function Live.Pending() return #queue + (busy and 1 or 0) end
-- Drops an item's listings and live walk, so the next look reads them again (after a purchase).
function Live.Forget(id) Live.results[id] = nil; Live.listings[id] = nil end

-- Reads the loaded commodity listings for an item into Live.listings[id] and returns them.
function Live.Read(id)
  local AH = C_AuctionHouse
  local n = AH.GetNumCommoditySearchResults and AH.GetNumCommoditySearchResults(id) or 0
  local r = { tiers = {}, ownQty = 0 }
  for i = 1, n do
    local x = AH.GetCommoditySearchResultInfo(id, i)
    if x and x.unitPrice and x.quantity then
      local mine = x.numOwnerItems or 0
      if mine > 0 then
        r.ownQty = r.ownQty + mine
        r.ownLowest = r.ownLowest and math.min(r.ownLowest, x.unitPrice) or x.unitPrice
      end
      local others = x.quantity - mine
      if others > 0 then r.tiers[#r.tiers + 1] = { unitPrice = x.unitPrice, quantity = others } end
    end
  end
  table.sort(r.tiers, function(a, b) return a.unitPrice < b.unitPrice end)
  r.complete = (not AH.HasFullCommoditySearchResults) or AH.HasFullCommoditySearchResults(id) and true or false
  r.at = time()
  Live.listings[id] = r
  return r
end

-- The shopping list's walk for an item it wants, from the listings just read.
local function record(id, r)
  local need = wanted[id]
  if not need or need <= 0 then return false end
  local w = ns.Depth.Walk(r.tiers, need)
  w.at, w.complete = r.at, r.complete
  -- Listings not all loaded: an unmet quantity may only be unloaded, not missing.
  w.partial = (not w.sufficient and not r.complete) or nil
  Live.results[id] = w
  return true
end

-- Whether an item is sold by the stack (a commodity). C_AuctionHouse.GetItemCommodityStatus
-- wants an item location in the bags, not an item ID, so the item's stack size decides: items
-- that stack are commodities. Unknown (item data not loaded yet) counts as a commodity.
function Live.IsCommodity(id)
  local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not getInfo then return true end
  local ok, stack = pcall(function() return select(8, getInfo(id)) end)
  if not ok or not stack then return true end
  return stack > 1
end

local pump
local function finish(id)
  if busy ~= id then return end
  busy = nil
  pump()
end

pump = function()
  if busy or not Live.open then return end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then return end -- resumes on the ready event
  local id = table.remove(queue, 1)
  if not id then notify(nil); return end
  busy = id
  local myGen = gen
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  local ok = pcall(AH.SendSearchQuery, AH.MakeItemKey(id), sorts, false)
  if not ok then finish(id); return end
  -- no answer in time: given up, so the queue goes on and the tabs stop waiting for it
  C_Timer.After(TIMEOUT, function() if gen == myGen and busy == id then finish(id); notify(id) end end)
end

-- Searches the items (ids), in order, skipping any already queued. first = true puts them ahead
-- of anything queued. Returns how many were added (0 while the auction house is closed).
function Live.Queue(ids, first)
  if not Live.open then return 0 end
  local inQueue = {}
  for _, id in ipairs(queue) do inQueue[id] = true end
  local add = {}
  for _, id in ipairs(ids) do
    if not inQueue[id] and busy ~= id then inQueue[id] = true; add[#add + 1] = id end
  end
  if first then
    for i = #add, 1, -1 do table.insert(queue, 1, add[i]) end
  else
    for _, id in ipairs(add) do queue[#queue + 1] = id end
  end
  pump()
  return #add
end

-- A live walk for exactly qty, at most maxAge seconds old, or nil.
function Live.Fresh(id, qty, maxAge, now)
  local w = Live.results[id]
  if w and w.need == qty and (now or time()) - (w.at or 0) <= (maxAge or 60) then return w end
end

-- Searches each commodity on the list (items: { {id, qty} }); first = ahead of anything queued
-- (the list's Buy, which waits on it). Returns how many were queued.
function Live.Check(items, first)
  if not Live.open then return 0 end
  local ids = {}
  for _, it in ipairs(items) do
    wanted[it.id] = it.qty
    if Live.IsCommodity(it.id) then ids[#ids + 1] = it.id end
  end
  return Live.Queue(ids, first)
end

-- auxForever replaces the auction house window while it is open (aux_frame is its window's
-- public name) and keeps the game's own window shrunk and invisible.
function Live.AuxShown()
  local f = _G.aux_frame
  return type(f) == "table" and f.IsShown and f:IsShown() and true or false
end

ns.On("AUCTION_HOUSE_SHOW", function() Live.open = true; notify(nil) end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  Live.open = false
  gen = gen + 1
  queue, busy = {}, nil
  notify(nil)
end)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() pump() end)
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
  if not id then return end
  local r = Live.Read(id)
  record(id, r)
  notify(id)
  finish(id)
end)

return Live
