-- Vendor deal markers: a small green "+18s" over merchant items that flip at a profit on the
-- auction house and actually sell (VendorDeals decides). Drawn on the game's own merchant item
-- buttons after the merchant page updates; nothing is bought. Yellow means the market is crowded.
local _, ns = ...
local VM = {}
ns.VendorMarkers = VM

local function S() return ns.db and ns.db.settings.vendor end

-- The flip for an item at the open merchant, or nil. unit: the vendor's unit price.
function VM.Flip(itemID, unit, now)
  local s = S()
  if not (s and itemID and unit) then return nil end
  local q = ns.Market.Quote(itemID, now or time())
  local stack = C_Item and C_Item.GetItemInfo and select(8, C_Item.GetItemInfo(itemID))
  return ns.VendorDeals.Evaluate({ vendor = unit, quote = q, feeBps = ns.db.settings.profit.feeBps,
    minProfit = s.minProfit, minPerDay = s.minPerDay, stack = stack })
end

local function marker(button)
  local m = button.MerchantsEyeDeal
  if not m then
    m = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    m:SetPoint("TOP", button, "TOP", 0, 4)
    m:SetJustifyH("CENTER")
    button.MerchantsEyeDeal = m
  end
  return m
end

local function perPage() return MERCHANT_ITEMS_PER_PAGE or 10 end

local function hideAll()
  for i = 1, perPage() do
    local b = _G["MerchantItem" .. i .. "ItemButton"]
    if b and b.MerchantsEyeDeal then b.MerchantsEyeDeal:Hide() end
  end
end

-- Redraws the markers on the visible merchant page. Returns how many were shown (for tests).
function VM.Update()
  local s = S()
  hideAll()
  if not (s and s.markers) then return 0 end
  if MerchantFrame and MerchantFrame.selectedTab and MerchantFrame.selectedTab ~= 1 then return 0 end
  local now, shown = time(), 0
  for i = 1, perPage() do
    local b = _G["MerchantItem" .. i .. "ItemButton"]
    if b and b.IsShown and b:IsShown() then
      local id, unit = ns.Vendor.Slot(b:GetID())
      local r = id and VM.Flip(id, unit, now)
      if r and r.deal then
        local m = marker(b)
        local c = ns.RowFormat.COLORS[r.crowded and "warn" or "good"]
        m:SetText("+" .. ns.Currency.Short(r.profit))
        m:SetTextColor(c[1], c[2], c[3])
        m:Show()
        shown = shown + 1
      end
    end
  end
  return shown
end

local function safeUpdate()
  local ok, err = pcall(VM.Update)
  if not ok then ns.Diagnostics.Record("vendor", err) end
end

local hooked = false
local function hook()
  if hooked then return end
  hooked = true
  if hooksecurefunc and MerchantFrame_UpdateMerchantInfo then hooksecurefunc("MerchantFrame_UpdateMerchantInfo", safeUpdate) end
  if hooksecurefunc and MerchantFrame_UpdateBuybackInfo then hooksecurefunc("MerchantFrame_UpdateBuybackInfo", hideAll) end
end

ns.On("PLAYER_LOGIN", hook)
ns.On("MERCHANT_SHOW", function() hook(); safeUpdate() end)
ns.On("MERCHANT_UPDATE", safeUpdate)
ns.On("MERCHANT_CLOSED", hideAll)

return VM
