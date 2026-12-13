-- Vendor buy prices the player has seen at merchants, saved per item (account-wide).
-- Recorded from the merchant window; nothing is bought.
local _, ns = ...
local Vendor = {}
ns.Vendor = Vendor

local function store() return ns.db and ns.db.vendor end

-- The open merchant's gold prices, per unit, by item and by merchant slot, and its offers with
-- their stock. Empty when closed.
local current, slots, offers = {}, {}, {}

-- Unit price at the merchant that is open now, or nil.
function Vendor.Current(itemID) return itemID and current[itemID] or nil end
-- itemID, unit price, stack size and the price of that stack for a merchant slot index on the
-- open merchant. The unit price is rounded up to whole copper (200 arrows for 10c show as 1c
-- each); the stack price is what the merchant really charges.
function Vendor.Slot(index) local s = slots[index]; if s then return s.id, s.p, s.stack, s.price end end
-- The open merchant's gold offers: itemID -> { p = unit price, limited = true or nil, n = how many
-- it has left when its stock is limited }. The cheapest slot when it sells an item twice.
function Vendor.Offers() return offers end

-- The merchant that last sold it (name), or nil.
function Vendor.Where(itemID)
  local v = store()
  local row = v and v[itemID]
  return row and row.who or nil
end

function Vendor.Price(itemID)
  local v = store()
  local row = v and v[itemID]
  return row and row.p or nil
end

-- The price when a merchant sells it without a stock limit, or nil. Goods a merchant has only a
-- few of (herbs at a herbalism supplier, say) cannot be counted on, so the shopping list keeps
-- them on to buy at the auction house instead of leaving them to a vendor.
function Vendor.Steady(itemID)
  local v = store()
  local row = v and v[itemID]
  return row and not row.limited and row.p or nil
end

-- True when its merchant has only a few of it (the open merchant's stock, else the last seen).
function Vendor.Limited(itemID)
  local o = itemID and offers[itemID]
  if o then return o.limited and true or false end
  local v = store()
  local row = v and itemID and v[itemID]
  return row and row.limited and true or false
end

local function record()
  local v = store()
  if not v or not GetMerchantNumItems then return end
  current, slots, offers = {}, {}, {}
  local who = UnitName and UnitName("npc") or nil
  for i = 1, GetMerchantNumItems() do
    local id = GetMerchantItemID and GetMerchantItemID(i)
    local price, quantity, numAvailable, extendedCost
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
      local info = C_MerchantFrame.GetItemInfo(i)
      if info then price, quantity, numAvailable, extendedCost = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
    elseif GetMerchantItemInfo then
      local _
      _, _, price, quantity, numAvailable, _, _, extendedCost = GetMerchantItemInfo(i)
    end
    -- Gold-only offers with a stack size: the per-unit price, rounded up to whole copper.
    if id and price and price > 0 and not extendedCost then
      local unit = math.ceil(price / math.max(1, quantity or 1))
      local limited = numAvailable and numAvailable >= 0 or nil
      v[id] = { p = unit, t = time(), limited = limited, who = who }
      if not current[id] or unit < current[id] then
        current[id] = unit
        offers[id] = { p = unit, limited = limited, n = limited and numAvailable or nil }
      end
      slots[i] = { id = id, p = unit, stack = math.max(1, quantity or 1), price = price }
    end
  end
end

ns.On("MERCHANT_SHOW", record)
ns.On("MERCHANT_UPDATE", record)
ns.On("MERCHANT_CLOSED", function() current, slots, offers = {}, {}, {} end)

return Vendor
