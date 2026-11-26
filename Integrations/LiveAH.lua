-- Live auction house prices for shopping list items, read while the auction house is open.
-- Read-only: it searches and reads commodity listings; buying stays in the game's own window.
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
local queue, busy, gen = {}, nil, 0

local function notify() if Live.onUpdate then Live.onUpdate() end end

function Live.Want(itemID, qty) wanted[itemID] = qty end
function Live.ClearWants() wanted = {} end
function Live.IsOpen() return Live.open end
function Live.Pending() return #queue + (busy and 1 or 0) end

local function readTiers(id)
  local AH = C_AuctionHouse
  local n = AH.GetNumCommoditySearchResults and AH.GetNumCommoditySearchResults(id) or 0
  local tiers = {}
  for i = 1, n do
    local r = AH.GetCommoditySearchResultInfo(id, i)
    -- The player's own auctions cannot be bought from, so they do not count.
    local qty = r and r.quantity and (r.quantity - (r.numOwnerItems or 0)) or 0
    if r and r.unitPrice and qty > 0 then tiers[#tiers + 1] = { unitPrice = r.unitPrice, quantity = qty } end
  end
  local complete = not AH.HasFullCommoditySearchResults or AH.HasFullCommoditySearchResults(id)
  return tiers, complete and true or false
end

local function record(id)
  local need = wanted[id]
  if not need or need <= 0 then return false end
  local tiers, complete = readTiers(id)
  local w = ns.Depth.Walk(tiers, need)
  w.at, w.complete = time(), complete
  -- Listings not all loaded: an unmet quantity may only be unloaded, not missing.
  w.partial = (not w.sufficient and not complete) or nil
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
  notify()
  pump()
end

pump = function()
  if busy or not Live.open then return end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then return end -- resumes on the ready event
  local id = table.remove(queue, 1)
  if not id then notify(); return end
  busy = id
  local myGen = gen
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  local ok = pcall(AH.SendSearchQuery, AH.MakeItemKey(id), sorts, false)
  if not ok then finish(id); return end
  C_Timer.After(TIMEOUT, function() if gen == myGen then finish(id) end end)
end

-- A live walk for exactly qty, at most maxAge seconds old, or nil.
function Live.Fresh(id, qty, maxAge, now)
  local w = Live.results[id]
  if w and w.need == qty and (now or time()) - (w.at or 0) <= (maxAge or 60) then return w end
end

-- Searches each commodity on the list (items: { {id, qty} }). Returns how many were queued.
function Live.Check(items)
  if not Live.open then return 0 end
  gen = gen + 1
  queue, busy = {}, nil
  for _, it in ipairs(items) do
    wanted[it.id] = it.qty
    if Live.IsCommodity(it.id) then queue[#queue + 1] = it.id end
  end
  local n = #queue
  pump()
  return n
end

-- auxForever replaces the auction house window while it is open (aux_frame is its window's
-- public name) and keeps the game's own window shrunk and invisible.
function Live.AuxShown()
  local f = _G.aux_frame
  return type(f) == "table" and f.IsShown and f:IsShown() and true or false
end

-- Shows the item in the game's own auction house window (Buy tab), where the player buys it.
function Live.ShowInAH(name)
  if not (Live.open and AuctionHouseFrame and name) then return false end
  return pcall(function()
    if AuctionHouseFrame.SetDisplayMode and AuctionHouseFrameDisplayMode then
      AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    end
    local bar = AuctionHouseFrame.SearchBar
    bar.SearchBox:SetText(name)
    bar:StartSearch()
  end)
end

ns.On("AUCTION_HOUSE_SHOW", function() Live.open = true; notify() end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  Live.open = false
  gen = gen + 1
  queue, busy = {}, nil
  notify()
end)
ns.On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() pump() end)
ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
  if id and record(id) then
    if busy == id then finish(id) else notify() end
  end
end)

return Live
