-- Vendor buy prices the player has seen at merchants, saved per item (account-wide).
-- Recorded from the merchant window; nothing is bought.
local _, ns = ...
local Vendor = {}
ns.Vendor = Vendor

local function store() return ns.db and ns.db.vendor end

function Vendor.Price(itemID)
  local v = store()
  local row = v and v[itemID]
  return row and row.p or nil
end

local function record()
  local v = store()
  if not v or not GetMerchantNumItems then return end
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
      v[id] = { p = unit, t = time(), limited = numAvailable and numAvailable >= 0 or nil }
    end
  end
end

ns.On("MERCHANT_SHOW", record)
ns.On("MERCHANT_UPDATE", record)

return Vendor
