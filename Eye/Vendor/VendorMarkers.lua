-- Vendor deal markers: a small green "+18s" over merchant items that flip at a profit on the
-- auction house and actually sell (VendorDeals decides). Drawn on the game's own merchant item
-- buttons after the merchant page updates; nothing is bought. Yellow means the market is crowded,
-- the price is a spike or thin, the prices are over a day old, or the sales pace may not hold at
-- this price (Demand).
local _, ns = ...
local On = ns.Modules.On("vendor")
local VM = {}
ns.VendorMarkers = VM

local function S() return ns.db and ns.db.settings.vendor end

-- The flip for an item at the open merchant, or nil. unit: the vendor's unit price.
function VM.Flip(itemID, unit, now)
  local s = S()
  if not (s and itemID and unit) then return nil end
  local q = ns.Market.Quote(itemID, now or time())
  local stack = C_Item and C_Item.GetItemInfo and select(8, C_Item.GetItemInfo(itemID))
  return ns.VendorDeals.Evaluate({ vendor = unit, quote = q, feeBps = ns.Profit.FeeBps(),
    minProfit = s.minProfit, minPerDay = s.minPerDay, stack = stack,
    demand = function(sale) return ns.DemandRecorder.For(itemID, sale, now, q) end })
end

-- How many of each item you have up on the auction house on this market: every character's
-- auctions as last seen (holdings), or this character's live list from My Auctions when it
-- shows more (it is fresher while the auction house is open).
function VM.Listed(now)
  local listed = ns.Restock.Listed(ns.db.holdings, ns.Faction.CurrentKey(), now)
  local owned = ns.Owned and ns.Owned.loaded and ns.Owned.rows
  if owned then
    local mine = {}
    for _, a in ipairs(owned) do if a.id and not a.sold then mine[a.id] = (mine[a.id] or 0) + (a.qty or 1) end end
    for id, n in pairs(mine) do if n > (listed[id] or 0) then listed[id] = n end end
  end
  return listed
end

-- The lookups Restock.List needs, for the restock window and the merchant marks.
function VM.RestockOpts(now)
  local listed = VM.Listed(now)
  return {
    overrides = ns.db.restock,
    have = function(id) return C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or 0 end,
    deal = function(id) return VM.Flip(id, (ns.Vendor.Current(id) or ns.Vendor.Price(id)), now) end,
    listed = function(id) return listed[id] or 0 end,
    limited = function(id) return ns.Vendor.Limited(id) end,
  }
end

-- The restock list as a map by item ID (due rows only), built from the ledger.
function VM.RestockDue(now)
  local s = ns.db.settings.restock
  local due = {}
  if not (s and s.enabled and ns.Restock) then return due end
  local list = ns.Restock.List(ns.db.ledger, VM.RestockOpts(now))
  for _, r in ipairs(list) do if r.due and r.id then due[r.id] = r end end
  return due
end

local function restockMark(button)
  local m = button.MerchantsEyeRestock
  if not m then
    m = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    m:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", -2, -2)
    m:SetTextColor(0.45, 0.75, 1)
    button.MerchantsEyeRestock = m
  end
  return m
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
    if b and b.MerchantsEyeRestock then b.MerchantsEyeRestock:Hide() end
  end
end

-- One line under the merchant window naming what to restock here (every page, not just this one).
local summary
function VM.Summary(due)
  if not MerchantFrame then return nil end
  if not summary then
    summary = ns.Widgets.Text(MerchantFrame, "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", MerchantFrame, "BOTTOMLEFT", 4, -8)
    summary:SetPoint("RIGHT", MerchantFrame, "RIGHT", -120, 0)
    summary:SetTextColor(0.45, 0.75, 1)
  end
  local names, seen = {}, {}
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local id = ns.Vendor.Slot(i)
    local r = id and due[id]
    if r and not seen[id] then seen[id] = true; names[#names + 1] = r.name .. " (buy " .. r.need .. ")" end
  end
  local text = #names > 0 and ("Restock here: " .. table.concat(names, ", ")) or ""
  summary:SetText(text)
  if #names > 0 then summary:Show() else summary:Hide() end
  return text
end

-- Redraws the markers on the visible merchant page. Returns how many were shown (for tests).
function VM.Update()
  local s = S()
  hideAll()
  if not (s and s.markers) then return 0 end
  if MerchantFrame and MerchantFrame.selectedTab and MerchantFrame.selectedTab ~= 1 then return 0 end
  local now, shown = time(), 0
  local due = VM.RestockDue(now)
  VM.Summary(due)
  for i = 1, perPage() do
    local b = _G["MerchantItem" .. i .. "ItemButton"]
    if b and b.IsShown and b:IsShown() then
      local id, unit = ns.Vendor.Slot(b:GetID())
      if id and due[id] then
        local m = restockMark(b)
        m:SetText("buy " .. due[id].need)
        m:Show()
      end
      local r = id and VM.Flip(id, unit, now)
      if r and r.deal then
        local m = marker(b)
        local c = ns.RowFormat.COLORS[(r.crowded or r.warn or r.caution or r.old) and "warn" or "good"]
        m:SetText("+" .. ns.Currency.Short(r.profit) .. (r.warn and "!" or ""))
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

On("PLAYER_LOGIN", hook)
On("MERCHANT_SHOW", function() hook(); safeUpdate() end)
On("MERCHANT_UPDATE", safeUpdate)
On("MERCHANT_CLOSED", function() hideAll(); if summary then summary:Hide() end end)

return VM
