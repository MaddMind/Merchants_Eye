-- Vendor buy prices the player has seen at merchants, saved per item (account-wide).
-- Recorded from the merchant window; nothing is bought.
local _, ns = ...
local Vendor = {}
ns.Vendor = Vendor

local function store() return ns.db and ns.db.vendor end

-- The open merchant's gold prices, per unit, by item and by merchant slot. Empty when closed.
local current, slots = {}, {}

-- Unit price at the merchant that is open now, or nil.
function Vendor.Current(itemID) return itemID and current[itemID] or nil end
-- itemID, unit price for a merchant slot index on the open merchant.
function Vendor.Slot(index) local s = slots[index]; if s then return s.id, s.p, s.stack end end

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

local function record()
  local v = store()
  if not v or not GetMerchantNumItems then return end
  current, slots = {}, {}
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
      v[id] = { p = unit, t = time(), limited = numAvailable and numAvailable >= 0 or nil, who = who }
      if not current[id] or unit < current[id] then current[id] = unit end
      slots[i] = { id = id, p = unit, stack = math.max(1, quantity or 1) }
    end
  end
end

ns.On("MERCHANT_SHOW", record)
ns.On("MERCHANT_UPDATE", record)
ns.On("MERCHANT_CLOSED", function() current, slots = {}, {} end)

return Vendor
