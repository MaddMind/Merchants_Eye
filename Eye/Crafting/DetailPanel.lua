-- Recipe detail and material shopping, in a panel docked to the profession window's right edge.
-- It never moves or covers the native reagents or craft buttons: it lives outside the frame,
-- scrolls when its content is taller than the window, and collapses to a narrow tab.
local _, ns = ...
local On = ns.Modules.On("crafting")
local W = ns.Widgets
local C = ns.Currency
local Panel = {}
ns.DetailPanel = Panel

local MAX_CRAFTS = 10000
local COLS = { need = 30, own = 30, buy = 30, cost = 56 } -- material table widths (px)

local state = { recipeID = nil, crafts = {}, lastPlan = nil }
local frame, content, tab
local rows = {}        -- value rows (profit section)
local matRows = {}     -- pooled material table rows

local function S() return ns.db.settings end

local function itemName(id) return ns.Items.Label(id) end

local function owned(id)
  local includeBank = S().shopping.includeBank
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, includeBank) or 0 end
  return GetItemCount and GetItemCount(id, includeBank) or 0
end

local function tone(t) local c = ns.RowFormat.COLORS[t]; return c[1], c[2], c[3] end

-- Material table row (pooled): icon + name | need | own | buy | cost. Hover shows the item tooltip.
local function matRow(i)
  if matRows[i] then return matRows[i] end
  local r = CreateFrame("Button", nil, frame.shopBox)
  r:SetHeight(i == 0 and W.LINE or 20)
  r.cost = W.Text(r, nil, "RIGHT"); r.cost:SetWidth(COLS.cost); r.cost:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.buy = W.Text(r, nil, "RIGHT"); r.buy:SetWidth(COLS.buy); r.buy:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP, 0)
  r.own = W.Text(r, nil, "RIGHT"); r.own:SetWidth(COLS.own); r.own:SetPoint("RIGHT", r.buy, "LEFT", -W.GAP, 0)
  r.need = W.Text(r, nil, "RIGHT"); r.need:SetWidth(COLS.need); r.need:SetPoint("RIGHT", r.own, "LEFT", -W.GAP, 0)
  r.name = W.Text(r, nil, "LEFT")
  if i > 0 then
    r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints(); r.stripe:SetColorTexture(W.C("stripe"))
    r.stripe:SetShown(i % 2 == 0)
    r.hover = r:CreateTexture(nil, "HIGHLIGHT"); r.hover:SetAllPoints(); r.hover:SetColorTexture(W.C("rowHover"))
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
  else
    r.name:SetPoint("LEFT", r, "LEFT", 2, 0)
  end
  r.name:SetPoint("RIGHT", r.need, "LEFT", -W.GAP, 0)
  r:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetItemByID(self.itemID)
    if self.how then GameTooltip:AddLine(self.how, 1, 0.82, 0) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  matRows[i] = r
  return r
end

-- A box in the scrolling area with a section heading (and its rule) on top. Its rows are stacked
-- inside it by Refresh; box.top is where they start.
local function section(title)
  local b = W.Box(content)
  b.head = W.Text(b, "GameFontNormal"); b.head:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -9); b.head:SetText(title)
  W.Rule(b, b.head, -9)
  b.top = 30
  return b
end

local HEADER, RECIPE = 46, 40 -- the title bar and the recipe line under it (px)

local function build()
  if frame then return end
  frame = W.Panel("MerchantsEyePanel", ProfessionsFrame)
  frame:SetWidth(S().appearance.panelWidth)
  -- Default anchors; Panel.Place moves them past any edge tabs.
  frame:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 2, 0)
  frame:SetPoint("BOTTOMLEFT", ProfessionsFrame, "BOTTOMRIGHT", 2, 0)
  frame:SetFrameStrata(ProfessionsFrame:GetFrameStrata())

  -- Title bar, as Eye's main window has it: the banner (Lantern Market), the emblem, the name and
  -- what this panel is, with Settings and a close that folds the panel to its tab.
  frame.banner = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
  frame.banner:SetTexture(W.MEDIA .. "banner")
  frame.banner:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2); frame.banner:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
  frame.banner:SetHeight(HEADER)
  frame.banner:SetShown(W.T.banner)
  frame.headLine = W.Divider(frame)
  frame.headLine:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -HEADER - 1); frame.headLine:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -HEADER - 1)
  frame.emblem = frame:CreateTexture(nil, "ARTWORK")
  frame.emblem:SetTexture(ns.MainWindow and ns.MainWindow.ICON_ROUND or "Interface\\AddOns\\MerchantsEye\\Media\\IconRound")
  frame.emblem:SetSize(28, 28); frame.emblem:SetPoint("CENTER", frame, "TOPLEFT", 24, -HEADER / 2)
  frame.collapse = W.CloseButton(frame, function() Panel.SetCollapsed(true) end)
  frame.collapse:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, -(HEADER - 22) / 2)
  frame.gear = W.IconButton(frame, W.MEDIA .. "gear", "Settings", function() ns.SettingsPanel.Open() end, 22)
  frame.gear:SetPoint("RIGHT", frame.collapse, "LEFT", -5, 0)
  frame.brand = W.Text(frame, "GameFontNormalLarge")
  frame.brand:SetPoint("TOPLEFT", frame, "TOPLEFT", 44, -9); frame.brand:SetPoint("RIGHT", frame.gear, "LEFT", -6, 0)
  frame.brand:SetText(ns.title); frame.brand:SetTextColor(W.C("title"))
  frame.kind = W.Text(frame, "GameFontNormalSmall")
  frame.kind:SetPoint("TOPLEFT", frame.brand, "BOTTOMLEFT", 1, -2)
  frame.kind:SetText("RECIPE DETAILS"); frame.kind:SetTextColor(W.C("subtitle"))

  -- The recipe: its result's icon, name in its quality colour, and where the prices come from.
  frame.icon = frame:CreateTexture(nil, "ARTWORK")
  frame.icon:SetSize(28, 28); frame.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -HEADER - 8)
  frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 7, -1)
  frame.title:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)

  -- Bottom: Add to list / View list, what the last add did, and the price source's credit.
  frame.credit = W.Text(frame, "GameFontDisableSmall")
  frame.credit:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  frame.credit:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
  local btns = CreateFrame("Frame", nil, frame)
  btns:SetHeight(40)
  btns:SetPoint("BOTTOMLEFT", frame.credit, "TOPLEFT", 0, 4); btns:SetPoint("BOTTOMRIGHT", frame.credit, "TOPRIGHT", 0, 4)
  frame.buttons = btns
  btns.add = W.Button(btns, "Add to list", 100, function() Panel.AddToList() end)
  btns.add:SetPoint("BOTTOMLEFT", btns, "BOTTOMLEFT", 0, 0)
  btns.view = W.Button(btns, "View list", 100, function() ns.ListWindow.Toggle() end)
  btns.view:SetPoint("BOTTOMRIGHT", btns, "BOTTOMRIGHT", 0, 0)
  btns.status = W.Text(btns, "GameFontDisableSmall")
  btns.status:SetPoint("BOTTOMLEFT", btns.add, "TOPLEFT", 0, 4)
  btns.status:SetPoint("RIGHT", btns, "RIGHT", 0, 0)

  local sf
  sf, content = W.Scroll(frame, W.PAD - 2, HEADER + RECIPE + 8, W.PAD + 20, W.PAD + 14 + 4 + 40 + 4)
  frame.scroll = sf

  -- Profit: the value rows and any notes, in a box.
  frame.profitBox = section("Profit")
  for _, key in ipairs({ "materials", "ahMats", "vendorMats", "sale", "fee", "profit", "roi", "margin", "pace", "buyInstead", "skill", "canMake" }) do
    rows[key] = W.ValueRow(frame.profitBox)
  end
  frame.note = CreateFrame("Frame", nil, frame.profitBox)
  frame.note.text = W.Text(frame.note, "GameFontDisableSmall")
  frame.note.text:SetPoint("TOPLEFT", frame.note, "TOPLEFT", 0, 0)
  if frame.note.text.SetWordWrap then frame.note.text:SetWordWrap(true) end
  frame.note.text:SetJustifyV("TOP")

  -- Material shopping: how many crafts, the two filters, the material table and its totals.
  frame.shopBox = section("Material shopping")
  local shop = CreateFrame("Frame", nil, frame.shopBox)
  shop:SetHeight(50)
  frame.shop = shop
  shop.crafts = W.Text(shop, nil, "LEFT"); shop.crafts:SetText("Crafts")
  shop.crafts:SetPoint("TOPLEFT", shop, "TOPLEFT", 0, -5)
  shop.minus = W.Button(shop, "-", 22, function() Panel.SetCrafts(Panel.Crafts() - 1) end)
  shop.minus:SetPoint("LEFT", shop.crafts, "RIGHT", 8, 0)
  shop.count = W.Edit(shop, 44, true); shop.count:SetJustifyH("CENTER")
  shop.count:SetPoint("LEFT", shop.minus, "RIGHT", 4, 0)
  shop.plus = W.Button(shop, "+", 22, function() Panel.SetCrafts(Panel.Crafts() + 1) end)
  shop.plus:SetPoint("LEFT", shop.count, "RIGHT", 4, 0)
  -- A typed count goes to the recipe it was typed for (noted at the first key). Redraws leave the
  -- box alone while it has focus; +/- and picking another recipe write it (see SetCrafts, Select).
  shop.count:SetScript("OnTextChanged", function(self, user) if user and not self.recipeID then self.recipeID = state.recipeID end end)
  shop.count:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  shop.count:SetScript("OnEditFocusLost", function(self)
    self:SetBackdropBorderColor(W.C("inputEdge"))
    local rid = self.recipeID
    self.recipeID = nil
    if rid then Panel.SetCrafts(tonumber(self:GetText()) or 1, rid) else Panel.Refresh() end
  end)
  shop.missing = W.Check(shop, "Missing only", function(self) S().shopping.missingOnly = self:GetChecked() and true or false; Panel.Refresh() end)
  shop.missing:SetPoint("TOPLEFT", shop, "TOPLEFT", -3, -26)
  shop.vendor = W.Check(shop, "No vendor goods", function(self) S().shopping.excludeVendor = self:GetChecked() and true or false; Panel.Refresh() end)
  shop.vendor:SetPoint("LEFT", shop.missing.label, "RIGHT", 12, 0)

  local head = matRow(0)
  head.name:SetText("Material"); head.need:SetText("Need"); head.own:SetText("Own"); head.buy:SetText("Buy"); head.cost:SetText("Cost")
  for _, k in ipairs({ "name", "need", "own", "buy", "cost" }) do head[k]:SetTextColor(W.C("gold")) end
  head.line = W.Divider(head)
  head.line:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, -1); head.line:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, -1)
  frame.matHead = head
  frame.matHead.stackHeight = W.LINE + 2

  rows.ahTotal = W.ValueRow(frame.shopBox)
  rows.vendorTotal = W.ValueRow(frame.shopBox)
  rows.cash = W.ValueRow(frame.shopBox)

  -- Collapsed tab: a narrow button on the profession window's edge to bring the panel back.
  tab = W.Button(ProfessionsFrame, "<", 22, function() Panel.SetCollapsed(false) end)
  tab:SetSize(22, 64)
  tab:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 2, -40)
  tab:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(ns.title); GameTooltip:Show() end)
  tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Things other UI hangs on the profession window's right edge (profession shortcut tabs, from
-- the game or another addon). Returns how far past the edge they reach, so the panel starts
-- beyond them instead of underneath.
-- One candidate: shown, narrow, starting at the window's right edge and overlapping it vertically.
-- Some frames are forbidden to addons and raise on any method call, so each check is guarded.
local function edgeOf(child, pfRight, pfTop, pfBottom)
  if child == frame or child == tab then return nil end
  if child.IsForbidden and child:IsForbidden() then return nil end
  if not child:IsShown() then return nil end
  local l, r, t, b = child:GetLeft(), child:GetRight(), child:GetTop(), child:GetBottom()
  if l and r and t and b and (r - l) <= 96 and l >= pfRight - 24 and l <= pfRight + 64
    and r > pfRight and b < pfTop and t > pfBottom then
    return r - pfRight
  end
  return nil
end

local function scanList(list, pfRight, pfTop, pfBottom, reach)
  for _, child in ipairs(list) do
    local ok, edge = pcall(edgeOf, child, pfRight, pfTop, pfBottom)
    if ok and edge then reach = math.max(reach, edge) end
  end
  return reach
end

function Panel.EdgeReach()
  local pf = ProfessionsFrame
  local pfRight, pfTop, pfBottom = pf:GetRight(), pf:GetTop(), pf:GetBottom()
  if not (pfRight and pfTop and pfBottom) then return 0 end
  if InCombatLockdown and InCombatLockdown() then return 0 end
  local kids = { pf:GetChildren() }
  local reach = scanList(kids, pfRight, pfTop, pfBottom, 0)
  for _, kid in ipairs(kids) do
    if kid ~= frame then
      local ok, grand = pcall(function() return { kid:GetChildren() } end)
      if ok then reach = scanList(grand, pfRight, pfTop, pfBottom, reach) end
    end
  end
  if UIParent and UIParent.GetChildren then
    local ok, top = pcall(function() return { UIParent:GetChildren() } end)
    if ok then reach = scanList(top, pfRight, pfTop, pfBottom, reach) end
  end
  return reach
end

-- Anchors panel and tab beyond anything on the edge. A manual offset (/meye offset) adds to it.
function Panel.Place()
  if not frame then return end
  local ok, reach = pcall(Panel.EdgeReach)
  if not ok then
    ns.Diagnostics.Record("panel edge scan", reach)
    reach = 0
  end
  local x = 2 + math.ceil(reach) + (S().appearance.panelOffset or 0)
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", x, 0)
  frame:SetPoint("BOTTOMLEFT", ProfessionsFrame, "BOTTOMRIGHT", x, 0)
  tab:ClearAllPoints()
  tab:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", x, -40)
end

function Panel.SetCollapsed(collapsed)
  S().appearance.panelCollapsed = collapsed
  if not frame then return end
  frame:SetShown(not collapsed)
  tab:SetShown(collapsed)
  if not collapsed then Panel.Refresh() end
end

function Panel.Crafts() return state.crafts[state.recipeID] or 1 end

-- recipeID: the recipe a typed count was for (default: the one shown). The box is rewritten even
-- while it has focus, so +/- show the real count and a later focus loss cannot undo them.
function Panel.SetCrafts(n, recipeID)
  n = math.max(1, math.min(MAX_CRAFTS, math.floor(tonumber(n) or 1)))
  recipeID = recipeID or state.recipeID
  if recipeID then state.crafts[recipeID] = n end
  if frame then frame.shop.count.recipeID = nil; frame.shop.count:SetText(tostring(Panel.Crafts())) end
  Panel.Refresh()
end

local function freshnessText(q, now)
  if not q then return "No market data" end
  local labels = { live = "Live", recent = "Recent", stale = "Stale", historical = "Historical estimate", none = "No market data" }
  return labels[q.state] .. ", " .. ns.Freshness.Age(q.updated, now)
end

function Panel.Refresh()
  if not frame or not frame:IsShown() then return end
  local recipeID = state.recipeID
  local now = time()
  if not recipeID then
    frame.title:SetText("Pick a recipe"); frame.sub:SetText("Its profit and materials show here")
    frame.icon:SetTexture(nil)
    content:SetHeight(1)
    frame.profitBox:Hide(); frame.shopBox:Hide(); frame.buttons:Hide()
    return
  end

  local model = ns.Professions.Model(recipeID)
  state.model = model
  local res = ns.RecipeColumn.Evaluate(recipeID, now)
  local outQ = model and model.outputItemID and ns.Market.Quote(model.outputItemID, now)
  local outID = model and model.outputItemID
  local quality = outID and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(outID)
  frame.title:SetText(outID and W.Quality(itemName(outID), quality) or ("Recipe " .. recipeID))
  frame.icon:SetTexture(W.Icon(outID) or "Interface\\Icons\\INV_Misc_QuestionMark")
  local src = outQ and ns.Sources.Get(outQ.source)
  frame.sub:SetText(outQ and ((src and src.label or outQ.source) .. (outQ.marketLabel and (", " .. outQ.marketLabel) or "") .. " - " .. freshnessText(outQ, now)) or "No market data for the result")
  frame.credit:SetText(table.concat(ns.Sources.Credits(S().sources), "  "))

  -- Profit section: totals for the chosen number of crafts (ratios do not change with it).
  local crafts = Panel.Crafts()
  res = ns.Crafting.Scale(res, crafts)
  local per = crafts > 1 and (" x" .. crafts) or ""
  local order, notes = {}, {}
  local function show(key, label, value, t)
    local r = rows[key]
    if t then r:Set(label, value, tone(t)) else r:Set(label, value) end
    r:Show(); order[#order + 1] = r
  end
  for _, r in pairs(rows) do r:Hide() end
  if res.status == "unsupported" then
    notes[#notes + 1] = "Profit unknown: " .. tostring(res.reason) .. "."
  else
    show("materials", "Material cost" .. per, C.Coins(res.materialCost or res.partialMaterialCost))
    if (res.vendorMaterials or 0) > 0 then
      show("ahMats", "   Auction materials", C.Coins(res.auctionMaterials))
      show("vendorMats", "   Vendor materials", C.Coins(res.vendorMaterials))
    end
    if res.revenue then
      show("sale", "Expected sale" .. (res.items > 1 and (" (" .. res.items .. " items)") or ""), C.Coins(res.revenue))
      show("fee", "AH cut " .. (ns.Profit.FeeBps() / 100) .. "%", "-" .. C.Coins(res.fee))
    end
    if res.status == "ok" then
      local t = ns.RowFormat.Tone(res.roi)
      show("profit", "Net profit" .. per, C.Coins(res.netProfit), t)
      show("roi", "Return on materials", C.Percent(res.roi), t)
      show("margin", "Profit margin", C.Percent(res.margin))
    elseif res.status == "no_sale_price" then
      notes[#notes + 1] = "No sale price for the result, so profit is unknown."
    else
      notes[#notes + 1] = "Some materials have no price; the cost shown is partial."
    end
    if res.pace then
      local paceText = ns.RowFormat.PerDay(res.pace.perDay)
      show("pace", "Sales pace", (paceText:gsub("/d$", " per day")), ns.RowFormat.PaceTone(res.pace))
      if res.sellDays and res.items > 1 then
        local d = res.sellDays
        local when = d < 1 and "under a day" or (d < 2 and "about 1 day" or string.format("about %.0f days", d))
        notes[#notes + 1] = string.format("The market sells %d of these in %s at its current pace.", res.items, when)
      end
      if res.pace.perDay <= 0 then notes[#notes + 1] = "No recent sales of the result: profit may never be realised." end
    elseif res.status == "ok" then
      notes[#notes + 1] = "No sales-pace data for the result."
    end
    -- Craft or buy: what the finished item costs on the AH against the materials.
    local outBuy = outQ and ns.Market.BuyPrice(outQ)
    local cob = ns.Crafting.CraftOrBuy(res, outBuy)
    if cob then
      if cob.cheaper == "buy" then
        show("buyInstead", "Buying it instead", C.Coins(cob.buyTotal, { compact = 1 }) .. " (saves " .. C.Coins(-cob.saving, { compact = 1 }) .. ")", "warn")
      else
        show("buyInstead", "Buying it instead", C.Coins(cob.buyTotal, { compact = 1 }) .. " (crafting saves " .. C.Coins(cob.saving, { compact = 1 }) .. ")")
      end
    end
    -- Skill-ups, and what levelling costs when the craft loses money.
    local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(recipeID)
    local skillText, skillTone = ns.Crafting.SkillUp(info and info.relativeDifficulty)
    if skillText then
      if res.status == "ok" and res.netProfit < 0 and info.relativeDifficulty < 3 then
        skillText = skillText .. ", costs " .. C.Coins(math.floor(-res.netProfit / crafts + 0.5)) .. " each"
      end
      show("skill", "Levelling", skillText, skillTone)
    end
    if model and model.reagents and #model.reagents > 0 then
      local have = {}
      for _, r in ipairs(model.reagents) do have[r.id] = owned(r.id) end
      local n = ns.Crafting.CanMake(model.reagents, have)
      if n then show("canMake", "You can craft now", n == 0 and "none" or tostring(n), n > 0 and "good" or "missing") end
    end
    if res.estimated then notes[#notes + 1] = "Some materials are priced at their median, not a current listing." end
    if res.variableYield then notes[#notes + 1] = "Variable yield: costed at the guaranteed amount." end
    if model and model.choice then notes[#notes + 1] = "A choice slot is priced at its first option." end
  end

  -- Shopping section
  if not frame.shop.count:HasFocus() then frame.shop.count:SetText(tostring(crafts)) end -- not while typing in it
  frame.shop.missing:SetChecked(S().shopping.missingOnly)
  frame.shop.vendor:SetChecked(S().shopping.excludeVendor)
  local ownedMap, vendorSet = {}, {}
  local reagents = model and model.reagents or {}
  for _, r in ipairs(reagents) do
    ownedMap[r.id] = owned(r.id)
    if ns.Vendor.Steady(r.id) then vendorSet[r.id] = true end
  end
  local plan = ns.Shopping.Plan({ { crafts = crafts, reagents = reagents } }, ownedMap, vendorSet,
    { missingOnly = S().shopping.missingOnly, excludeVendor = S().shopping.excludeVendor })
  state.lastPlan = plan

  local items = {}
  for _, r in ipairs(order) do items[#items + 1] = r end
  if #notes > 0 then
    local width = content:GetWidth() or 0
    if width < 50 then width = S().appearance.panelWidth - 2 * W.PAD - 22 end
    frame.note.text:SetWidth(width - 20)
    frame.note.text:SetText(table.concat(notes, " "))
    frame.note:SetHeight(math.max(W.LINE, math.ceil(frame.note.text:GetStringHeight() or W.LINE) + 4))
    frame.note:Show(); items[#items + 1] = frame.note
  else
    frame.note:Hide()
  end
  local pb = frame.profitBox
  pb:Show(); pb:SetHeight(W.Stack(pb, items, pb.top, 1, 10) + 8)
  items = {}
  frame.shop:Show(); items[#items + 1] = frame.shop
  frame.matHead:Show(); items[#items + 1] = frame.matHead

  local ahTotal, vendTotal, cash, unknown = 0, 0, 0, false
  for i, row in ipairs(plan) do
    local r = matRow(i)
    r.itemID = row.id
    local unit, how = ns.Crafting.ReagentPrice(ns.Market.RecipePrices(now), row.id)
    local cost = unit and unit * row.buy or nil
    if cost then
      if row.vendor then vendTotal = vendTotal + cost else ahTotal = ahTotal + cost end
      cash = cash + cost
    elseif row.buy > 0 then unknown = true end
    -- the name column is narrow: how it is got shows as the name's colour, spelled out on hover
    local nm = itemName(row.id)
    r.icon:SetTexture(W.Icon(row.id))
    r.name:SetText(row.vendor and ("|cff9fc5ff" .. nm .. "|r") or how == "craft" and ("|cffffd100" .. nm .. "|r") or nm)
    r.how = row.vendor and "Sold by vendors" or how == "craft" and "Cheaper to craft from its own materials: priced at that cost" or nil
    r.need:SetText(row.need); r.own:SetText(row.owned); r.buy:SetText(row.buy)
    r.cost:SetText((how == "median" and "~" or "") .. C.Coins(cost, { compact = 1 }))
    r.buy:SetTextColor(row.buy > 0 and 1 or 0.5, row.buy > 0 and 1 or 0.5, row.buy > 0 and 1 or 0.5)
    r:Show(); items[#items + 1] = r
  end
  for i = #plan + 1, #matRows do matRows[i]:Hide() end

  rows.ahTotal:Set("Estimated AH cost", C.Coins(ahTotal) .. (unknown and " +?" or "")); rows.ahTotal:Show()
  rows.vendorTotal:Set("Vendor cost", C.Coins(vendTotal)); rows.vendorTotal:SetShown(vendTotal > 0)
  items[#items + 1] = rows.ahTotal
  if vendTotal > 0 then items[#items + 1] = rows.vendorTotal end
  frame.buttons:SetShown(ns.Modules.IsOn("shopping"))
  local sb = frame.shopBox
  sb:Show(); sb:SetHeight(W.Stack(sb, items, sb.top, 1, 10) + 8)

  local height = W.Stack(content, { pb, sb }, 0, 8) + 2
  content:SetHeight(height)
  -- The scrollbar shows only when the content is taller than the panel.
  local sf = frame.scroll
  local bar = sf.ScrollBar or (sf.GetName and sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
  if type(bar) == "table" and bar.SetShown then
    local needs = height > (sf:GetHeight() or 0) + 1
    bar:SetShown(needs)
    if not needs then sf:SetVerticalScroll(0) end
  end
end

-- Puts this recipe on the shopping list with the chosen craft count. The list keeps the
-- materials per craft, so the count can be changed there later.
function Panel._rows() return rows end

function Panel.AddToList()
  local model = state.model
  frame.buttons.status:SetText((ns.ListWindow.AddRecipe(model and {
    recipeID = state.recipeID, outputID = model.outputItemID, crafts = Panel.Crafts(), reagents = model.reagents,
  })))
end

function Panel.Select(recipeID)
  -- a count being typed is saved for its own recipe first, and the box then shows the new one's
  -- (only when the recipe changes: the game can re-init the same recipe while a count is typed)
  if frame and recipeID ~= state.recipeID and frame.shop.count:HasFocus() then frame.shop.count:ClearFocus() end
  state.recipeID = recipeID
  Panel.Refresh()
end

local hooked = false
local function hook()
  if hooked or not (ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm) then return end
  hooked = true
  build()
  local form = ProfessionsFrame.CraftingPage.SchematicForm
  hooksecurefunc(form, "Init", function(_, recipeInfo)
    local ok, err = pcall(Panel.Select, recipeInfo and recipeInfo.recipeID)
    if not ok then ns.Diagnostics.Record("detail panel", err) end
  end)
  ProfessionsFrame:HookScript("OnShow", function() C_Timer.After(0, Panel.Place) end)
  Panel.Place()
  Panel.SetCollapsed(S().appearance.panelCollapsed)
  local info = form.GetRecipeInfo and form:GetRecipeInfo()
  if info then Panel.Select(info.recipeID) end
end
Panel.Hook = hook

On("ADDON_LOADED", function(_, name) if name == "Blizzard_Professions" then hook() end end)
On("PLAYER_LOGIN", hook)
On("TRADE_SKILL_SHOW", function() hook(); Panel.Place(); Panel.Refresh() end)
-- Bag changes and item names arriving come in bursts: refresh once, a moment later.
local pending = false
local function soon()
  if pending or not (frame and frame:IsShown()) then return end
  pending = true
  C_Timer.After(0.2, function() pending = false; Panel.Refresh() end)
end
On("BAG_UPDATE_DELAYED", soon)
On("GET_ITEM_INFO_RECEIVED", soon)
On("MERCHANT_CLOSED", function() Panel.Refresh() end)

return Panel
