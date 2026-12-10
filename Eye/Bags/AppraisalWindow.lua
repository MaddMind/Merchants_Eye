-- Bag appraisal window: what you carry, sorted into keep / sell on the AH / sell to a vendor /
-- no value, with what each group is worth. Read-only: it never sells or moves anything.
-- Opened by /meye bags, the "Appraise bags" button beside a merchant, and the settings page.
local _, ns = ...
local On = ns.Modules.On("bags")
local W = ns.Widgets
local AW = {}
ns.AppraisalWindow = AW

local WIDTH, HEIGHT = 860, 520
local frame
local BAGS = { 0, 1, 2, 3, 4, 5 }

local function S() return ns.db.settings.appraisal end
local money = W.Money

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
            quote = ns.Market.Quote(info.itemID, now),
            de = (info.quality or 0) >= 2 and ns.Disenchant and ns.Disenchant.ForItem(info.itemID, now) or nil }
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

local GROUP_TONE = { keep = { 0.6, 0.8, 1 }, ah = { 0.25, 0.85, 0.35 }, disenchant = { 0.75, 0.5, 1 }, vendor = { 1, 0.82, 0.2 },
  none = { 0.6, 0.6, 0.6 } }
local GROUP_SHORT = { keep = "Keep", ah = "Sell on AH", disenchant = "Disenchant", vendor = "Vendor", none = "No value" }
local SHOWS = { { "all", "All" }, { "ah", "Sell on AH" }, { "disenchant", "Disenchant" }, { "vendor", "Vendor" }, { "keep", "Keep" },
  { "none", "No value" } }
local show, filter, sel = "all", "", nil

local function hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local GROUP_ICON = { ah = "Interface\\Icons\\INV_Misc_Coin_02", disenchant = "Interface\\Icons\\INV_Enchant_DustArcane",
  vendor = "Interface\\Icons\\INV_Misc_Bag_10", keep = "Interface\\Icons\\INV_Misc_Key_03", none = "Interface\\Icons\\INV_Misc_QuestionMark" }
local function groupText(k) return hex(GROUP_TONE[k]) .. GROUP_SHORT[k] .. "|r" end
local icon = W.Icon
local function each(r) return r.item.count > 0 and math.floor((r.value or 0) / r.item.count) or 0 end

-- The rows shown: the "show" tab and the name search applied.
function AW.Rows(result)
  local out, needle = {}, filter:lower()
  for _, k in ipairs(ns.Appraisal.GROUPS) do
    if show == "all" or show == k then
      for _, r in ipairs(result.groups[k]) do
        r.groupKey = k
        if needle == "" or (r.item.name or ""):lower():find(needle, 1, true) then out[#out + 1] = r end
      end
    end
  end
  return out
end

local COLUMNS = {
  { key = "name", label = "Item", width = 220, text = function(r) return W.Quality(r.item.name, r.item.quality) end,
    sort = function(r) return (r.item.name or ""):lower() end },
  { key = "qty", label = "Qty", width = 36, justify = "RIGHT", text = function(r) return r.item.count end, sort = function(r) return r.item.count end },
  { key = "each", label = "Each", width = 70, justify = "RIGHT", text = function(r) return r.value > 0 and money(each(r)) or "|cff888888--|r" end, sort = each },
  { key = "value", label = "Worth", width = 74, justify = "RIGHT", text = function(r) return r.value > 0 and money(r.value) or "|cff888888--|r" end,
    sort = function(r) return r.value or 0 end },
  { key = "group", label = "Best place", width = 84, text = function(r) return groupText(r.groupKey) end, sort = function(r) return r.groupKey end },
}

local function drawDetail()
  local d = frame.detail
  frame.overview:SetShown(sel == nil)
  for _, l in ipairs(d.labels) do l:SetShown(sel ~= nil) end
  if not sel then
    d.icon:SetTexture(nil); d.name:SetText(""); d.group:SetText("")
    for _, v in ipairs(d.values) do v:SetText("") end
    d.why:SetText("")
    local res, cards = frame.result, {}
    for _, k in ipairs({ "ah", "disenchant", "vendor", "keep" }) do
      local rows = res and res.groups[k] or {}
      local worth = 0
      for _, r in ipairs(rows) do worth = worth + (r.value or 0) end
      local c = GROUP_TONE[k]
      cards[#cards + 1] = { GROUP_ICON[k], #rows == 0 and "|cff888888--|r" or money(worth),
        GROUP_SHORT[k] .. ": " .. #rows .. (#rows == 1 and " item" or " items"), c[1], c[2], c[3] }
    end
    frame.overview:Set({ title = "Your bags at a glance", cards = cards,
      hint = "Pick an item to see its prices and why it goes where it does." })
    return
  end
  local it, q = sel.item, sel.item.quote
  d.icon:SetTexture(icon(it.id))
  d.name:SetText(W.Quality(it.name, it.quality))
  d.group:SetText(groupText(sel.groupKey))
  local sale = q and ns.VendorDeals.SalePrice(q)
  local vals = {
    tostring(it.count),
    sale and money(sale) or "|cff888888no price|r",
    it.sell and it.sell > 0 and money(it.sell) or "|cff888888won't buy|r",
    q and q.soldPerDay and (math.floor(q.soldPerDay + 0.5) .. " a day") or "|cff888888unknown|r",
    sel.value > 0 and money(sel.value) or "|cff888888--|r",
  }
  for i, v in ipairs(d.values) do v:SetText(vals[i] or "") end
  d.why:SetText((sel.why and ("Why: " .. sel.why) or "") .. (sel.deUnit and ("\nDisenchant: " .. money(sel.deUnit) .. " each, expected") or ""))
end

-- Redraws; returns the appraisal (for tests).
function AW.Refresh()
  if not frame then return end
  local now = time()
  local result = ns.Appraisal.Appraise(AW.Collect(now), {
    feeBps = ns.db.settings.profit.feeBps, minGain = S().minGain, allowUnknownPace = S().allowUnknownPace,
    disenchant = S().disenchant ~= false,
    demand = function(id, sale) return ns.DemandRecorder.For(id, sale, now) end })
  local rows = AW.Rows(result)
  frame.result = result
  if sel then
    local still
    for _, k in ipairs(ns.Appraisal.GROUPS) do
      for _, r in ipairs(result.groups[k]) do if r.item.id == sel.item.id then still = r end end
    end
    sel = still
  end
  local total = 0
  for _, k in ipairs(ns.Appraisal.GROUPS) do total = total + #result.groups[k] end
  for _, t in ipairs(SHOWS) do
    local n = t[1] == "all" and total or #result.groups[t[1]]
    frame.shows:Label(t[1], t[2] .. (n > 0 and (" (" .. n .. ")") or ""))
  end
  frame.shows:Select(show)
  frame.list:SetEmpty(total == 0 and "Your bags are empty" or (filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "None here"))
  frame.list:SetRows(rows)
  local t = result.totals
  frame.totals[1]:Set("Sell on the AH", money(t.ah), 0.25, 0.85, 0.35)
  frame.totals[2]:Set("Sell to a vendor", money(t.vendor), 1, 0.82, 0.2)
  frame.totals[3]:Set("Best value, all of it" .. (t.disenchant > 0 and " (incl. disenchanting)" or ""), money(t.ah + t.vendor + t.disenchant))
  local fills = AW.CrateFills(now)
  frame.crates:SetText("Crate fills to list" .. (#fills > 0 and (" (" .. #fills .. ")") or ""))
  frame.crates:SetEnabled(#fills > 0 and ns.Modules.IsOn("shopping"))
  drawDetail()
  return result
end

function AW.Select(r) sel = r; if frame then frame.list:Draw(); drawDetail() end end
function AW.ShowGroup(k) show = k or "all"; if frame then frame.list.offset = 0; AW.Refresh() end end
function AW.SetFilter(text) filter = text or ""; if frame then frame.list.offset = 0; AW.Refresh() end end

local LIST_W = 560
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
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Bag appraisal")

  -- Left: what you carry, in a box with All / Sell on AH / Vendor / Keep / No value on its top edge
  frame.list = W.Table(frame, { columns = COLUMNS, sort = "value", desc = true,
    icon = function(r) return icon(r.item.id) end, item = function(r) return r.item.id end,
    onClick = function(r) AW.Select(r) end, selected = function(r) return sel and sel.item.id == r.item.id end })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
  frame.list:SetWidth(LIST_W)
  frame.shows = W.BoxTabs(frame.list, SHOWS, 60, function(k) AW.ShowGroup(k) end)
  frame.search = W.Search(frame, 150, "Search your bags", function(t) AW.SetFilter(t) end)
  frame.shows:SetSearch(frame.search)

  -- Right: the picked item, then what everything is worth and the crate button
  local db = W.Box(frame)
  db:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  local d = { values = {}, labels = {} }
  frame.detail = d
  frame.overview = W.Overview(db, 126, 4, 0)
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  d.group = W.Text(db); d.group:SetPoint("TOPLEFT", 52, -32)
  for i, l in ipairs({ "In your bags", "AH price each", "Vendor pays each", "Sells on the AH", "Worth (best place)" }) do
    local a = W.Text(db); a:SetPoint("TOPLEFT", 12, -60 - (i - 1) * 20); a:SetText(l)
    local v = W.Text(db, nil, "RIGHT"); v:SetPoint("TOPRIGHT", -12, -60 - (i - 1) * 20); v:SetWidth(130)
    d.values[i] = v; d.labels[i] = a
  end
  d.why = W.Text(db, "GameFontDisableSmall"); d.why:SetPoint("TOPLEFT", 12, -166); d.why:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  if d.why.SetWordWrap then d.why:SetWordWrap(true) end
  local div = W.Divider(db)
  div:SetPoint("BOTTOMLEFT", 10, 118); div:SetPoint("BOTTOMRIGHT", -10, 118)
  frame.totals = {}
  for i = 1, 3 do
    local r = W.ValueRow(db)
    r:SetPoint("BOTTOMLEFT", db, "BOTTOMLEFT", 12, 96 - (i - 1) * 18)
    r:SetPoint("RIGHT", db, "RIGHT", -12, 0)
    frame.totals[i] = r
  end
  frame.crates = W.Button(db, "Crate fills to list", 150, function() AW.AddCrateFills() end)
  frame.crates:SetHeight(26)
  frame.crates:SetPoint("BOTTOMLEFT", db, "BOTTOMLEFT", 12, 12); frame.crates:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  frame.crates:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Waylaid crates in your bags", 1, 0.82, 0)
    GameTooltip:AddLine("Adds the cheapest bundle to fill each crate to your shopping list, counting what you already have.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame.crates:SetScript("OnLeave", function() GameTooltip:Hide() end)

  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("Where each item is worth most. Nothing is sold for you.")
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

On("MERCHANT_SHOW", function() if S().merchantButton then addMerchantButton(); if merchantButton then merchantButton:Show() end
  elseif merchantButton then merchantButton:Hide() end end)
On("BAG_UPDATE_DELAYED", function() if AW.IsShown() then safeRefresh() end end)
On("GET_ITEM_INFO_RECEIVED", function() if AW.IsShown() then safeRefresh() end end)

return AW
