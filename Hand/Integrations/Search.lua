-- Live commodity listings, searched one item at a time with the auction house's throttle.
-- results[id] = { tiers = other sellers cheapest first {unitPrice, quantity}, ownQty, ownLowest,
--                 complete, at }. Your own auctions are kept apart: you cannot undercut yourself.
local _, ns = ...
local On = ns.Modules.On("hand")
local Search = { results = {}, open = false }
ns.Search = Search

local TIMEOUT = 4
local queue, busy, gen = {}, nil, 0

-- Listeners, called with the item searched (nil when the queue or the AH opened/closed). Both the
-- Search & Buy and Sell tabs listen, so this is a list, not one onUpdate slot.
local listeners = {}
function Search.Listen(fn) listeners[#listeners + 1] = fn end
local function notify(id)
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, id)
    if not ok then ns.Diagnostics.Record("Search listener", err) end
  end
end

function Search.IsOpen() return Search.open end
function Search.Pending() return #queue + (busy and 1 or 0) end

function Search.Read(id)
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
  Search.results[id] = r
  return r
end

local pump
local function finish(id)
  if busy ~= id then return end
  busy = nil
  pump()
end

pump = function()
  if busy or not Search.open then return end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then return end
  local id = table.remove(queue, 1)
  if not id then notify(nil); return end
  busy = id
  local myGen = gen
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  local ok = pcall(AH.SendSearchQuery, AH.MakeItemKey(id), sorts, false)
  if not ok then finish(id); return end
  C_Timer.After(TIMEOUT, function() if gen == myGen and busy == id then finish(id); notify(id) end end)
end

-- Searches the items (ids), in order. first = true puts them ahead of anything queued.
function Search.Queue(ids, first)
  if not Search.open then return 0 end
  local inQueue = {}
  for _, id in ipairs(queue) do inQueue[id] = true end
  local add = {}
  for _, id in ipairs(ids) do if not inQueue[id] and busy ~= id then add[#add + 1] = id end end
  if first then
    for i = #add, 1, -1 do table.insert(queue, 1, add[i]) end
  else
    for _, id in ipairs(add) do queue[#queue + 1] = id end
  end
  pump()
  return #add
end

-- A result at most maxAge seconds old, or nil.
function Search.Fresh(id, maxAge)
  local r = Search.results[id]
  if r and time() - r.at <= (maxAge or 120) then return r end
end

-- auxForever's window (public name aux_frame) is open. Hand only reads that it is shown.
function Search.AuxShown()
  local a = _G.aux_frame
  return type(a) == "table" and a.IsShown and a:IsShown() and true or false
end

function Search.Forget(id) Search.results[id] = nil end

On("AUCTION_HOUSE_SHOW", function() Search.open = true; notify(nil) end)
On("AUCTION_HOUSE_CLOSED", function()
  Search.open = false
  gen = gen + 1
  queue, busy = {}, nil
  notify(nil)
end)
On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() pump() end)
On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
  if not id then return end
  Search.Read(id)
  notify(id)
  finish(id)
end)

return Search
