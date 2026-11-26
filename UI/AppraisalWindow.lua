-- Bag appraisal window: what you carry, sorted into keep / sell on the AH / sell to a vendor /
-- no value, with what each group is worth. Read-only: it never sells or moves anything.
-- Opened by /meye bags, the "Appraise bags" button beside a merchant, and the settings page.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local AW = {}
ns.AppraisalWindow = AW

local WIDTH, HEIGHT = 420, 460
local ROW = 18
local frame, content
local rows = {}
local BAGS = { 0, 1, 2, 3, 4, 5 }

local function S() return ns.db.settings.appraisal end
local function money(c) return C.Coins(c, { compact = 100 }) end

-- Items on the shopping list (as materials) are kept.
local function listItems()
  local keep = {}
  for _, g in ipairs(ns.Lists.Groups(ns.db.lists, ns.Lists.DEFAULT) or {}) do
    for _, r in ipairs(g.reagents or {}) do keep[r.id] = true end
  end
  for _, it in ipairs(ns.Lists.Items(ns.db.lists, ns.Lists.DEFAULT) or {}) do keep[it.id] = true end
  return keep
end

-- The bags' contents, one entry per item ID.
function AW.Collect(now)
  local by, out = {}, {}
  if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return out end
  local keep = S().keepListItems and listItems() or {}
  for _, bag in ipairs(BAGS) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local e = by[info.itemID]
        if not e then
          local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(info.itemID))
          e = { id = info.itemID, name = ns.Items.Label(info.itemID), count = 0, sell = (not info.hasNoValue) and sell or nil,
            bound = info.isBound or nil, quality = info.quality, keep = keep[info.itemID] or nil,
            quote = ns.Market.Quote(info.itemID, now) }
          by[info.itemID] = e; out[#out + 1] = e
        end
        e.count = e.count + (info.stackCount or 1)
      end
    end
  end
  return out
end

-- Waylaid crates in your bags and the cheapest way to fill them all:
-- array of { id, name, count, option = { qty, name, id, unit, need, buy, cost } }.
function AW.CrateFills(now)
  local out = {}
  if not (C_Container and C_Container.GetContainerNumSlots) then return out end
  local counts, order = {}, {}
  for _, bag in ipairs(BAGS) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        if not counts[info.itemID] then counts[info.itemID] = 0; order[#order + 1] = info.itemID end
        counts[info.itemID] = counts[info.itemID] + (info.stackCount or 1)
      end
    end
  end
  for _, id in ipairs(order) do
    local saved = ns.db.crates[id]
    local bundles = saved and saved.bundles
    if not bundles and C_TooltipInfo and C_TooltipInfo.GetItemByID then
      bundles = ns.Tooltip.CrateBundles(id, C_TooltipInfo.GetItemByID(id))
    end
    if bundles then
      local res = ns.Tooltip.PriceCrate(bundles, counts[id], now or time())
      local o = res.cheapest and res.options[res.cheapest]
      if o and o.id then out[#out + 1] = { id = id, name = ns.Items.Label(id), count = counts[id], option = o } end
    end
  end
  return out
end

-- Puts each crate's cheapest bundle on the shopping list (one entry per crate type; its count is
-- the number of crates). Returns how many crate types were added.
function AW.AddCrateFills()
  local fills = AW.CrateFills(time())
  for _, f in ipairs(fills) do
    local key = "crate:" .. f.id
    ns.Lists.AddRecipe(ns.db.lists, ns.Lists.DEFAULT, { recipeID = key, outputID = f.id, crafts = f.count,
      reagents = { { id = f.option.id, qty = f.option.qty } } }, time())
    ns.Lists.SetCrafts(ns.db.lists, ns.Lists.DEFAULT, key, f.count)
  end
  if frame then
    frame.sub:SetText(#fills > 0 and ("Added the cheapest fill for " .. #fills .. (#fills == 1 and " crate type" or " crate types") .. " to the shopping list")
      or "No crates with a priced bundle in your bags")
  end
  if ns.ListWindow and ns.ListWindow.IsShown() then ns.ListWindow.Refresh() end
  return #fills
end

local function itemTip(self)
  if not self.itemID then return end
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetItemByID(self.itemID)
  GameTooltip:Show()
end

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, content)
  r:SetHeight(ROW)
  r.value = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.value:SetWidth(90)
  r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.why = W.Text(r, "GameFontDisableSmall", "RIGHT"); r.why:SetWidth(120)
  r.why:SetPoint("RIGHT", r.value, "LEFT", -W.GAP, 0)
  r.name = W.Text(r, "GameFontHighlightSmall", "LEFT")
  r.name:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.name:SetPoint("RIGHT", r.why, "LEFT", -W.GAP, 0)
  r:SetScript("OnEnter", itemTip)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

local GROUP_TONE = { keep = { 0.6, 0.8, 1 }, ah = { 0.25, 0.85, 0.35 }, vendor = { 1, 0.82, 0.2 }, none = { 0.6, 0.6, 0.6 } }

-- Redraws; returns the appraisal (for tests).
function AW.Refresh()
  if not frame then return end
  local now = time()
  local result = ns.Appraisal.Appraise(AW.Collect(now), {
    feeBps = ns.db.settings.profit.feeBps, minGain = S().minGain, allowUnknownPace = S().allowUnknownPace })
  local i = 0
  local function place(r)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -i * ROW)
    r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -i * ROW)
    r:Show()
    i = i + 1
  end
  for _, k in ipairs(ns.Appraisal.GROUPS) do
    local list = result.groups[k]
    if #list > 0 then
      local h = row(i + 1); place(h)
      h.itemID = nil
      local c = GROUP_TONE[k]
      h.name:SetText(ns.Appraisal.GROUP_TEXT[k]); h.name:SetTextColor(c[1], c[2], c[3])
      h.why:SetText(#list .. (#list == 1 and " item" or " items"))
      h.value:SetText(k == "none" and "" or money(result.totals[k])); h.value:SetTextColor(c[1], c[2], c[3])
      for _, r in ipairs(list) do
        local x = row(i + 1); place(x)
        x.itemID = r.item.id
        x.name:SetText("   " .. r.item.name .. (r.item.count > 1 and (" x" .. r.item.count) or "")); x.name:SetTextColor(1, 1, 1)
        x.why:SetText(r.why or "")
        x.value:SetText(r.value > 0 and money(r.value) or "--"); x.value:SetTextColor(1, 1, 1)
      end
    end
  end
  for j = i + 1, #rows do rows[j]:Hide() end
  content:SetHeight(math.max(1, i * ROW))
  frame.empty:SetShown(i == 0)
  local t = result.totals
  frame.sum:Set("Best value (AH + vendor)", money(t.ah + t.vendor))
  local fills = AW.CrateFills(now)
  frame.crates:SetText("Crate fills to list" .. (#fills > 0 and (" (" .. #fills .. ")") or ""))
  frame.crates:SetEnabled(#fills > 0)
  return result
end

local function build()
  frame = W.Panel("MerchantsEyeAppraisal", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeAppraisal") end
  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Bag appraisal")
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("Where each item is worth most. Nothing is sold for you.")
  local sf
  sf, content = W.Scroll(frame, W.PAD, W.PAD + 36, W.PAD + 22, W.PAD + 22)
  frame.empty = W.Text(frame, "GameFontDisable", "CENTER")
  frame.empty:SetPoint("CENTER", sf, "CENTER", 0, 0)
  frame.empty:SetText("Your bags are empty")
  frame.crates = W.Button(frame, "Crate fills to list", 150, function() AW.AddCrateFills() end)
  frame.crates:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD - 4)
  frame.crates:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Waylaid crates in your bags", 1, 0.82, 0)
    GameTooltip:AddLine("Adds the cheapest bundle to fill each crate to your shopping list, counting what you already have.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame.crates:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.sum = W.ValueRow(frame)
  frame.sum:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  frame.sum:SetPoint("RIGHT", frame.crates, "LEFT", -W.GAP, 0)
  frame:SetScript("OnShow", function() AW.Refresh() end)
end

local function safeRefresh()
  local ok, err = pcall(AW.Refresh)
  if not ok then ns.Diagnostics.Record("appraisal", err) end
end

function AW.Show() if not frame then build() end; frame:Show(); safeRefresh() end
function AW.Hide() if frame then frame:Hide() end end
function AW.IsShown() return frame ~= nil and frame:IsShown() end
function AW.Toggle() if AW.IsShown() then AW.Hide() else AW.Show() end end

-- A small button under the merchant window.
local merchantButton
local function addMerchantButton()
  if merchantButton or not MerchantFrame then return end
  merchantButton = W.Button(MerchantFrame, "Appraise bags", 110, function() AW.Toggle() end)
  merchantButton:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", 0, -2)
end

ns.On("MERCHANT_SHOW", function() if S().merchantButton then addMerchantButton(); if merchantButton then merchantButton:Show() end
  elseif merchantButton then merchantButton:Hide() end end)
ns.On("BAG_UPDATE_DELAYED", function() if AW.IsShown() then safeRefresh() end end)
ns.On("GET_ITEM_INFO_RECEIVED", function() if AW.IsShown() then safeRefresh() end end)

return AW
