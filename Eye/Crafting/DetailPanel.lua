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

local state = { recipeID = nil, crafts = {}, lastPlan = nil, view = "profit" }
local frame, content, tab
local rows = {}        -- value rows (profit section)

-- The profit box's tabs: how the profit adds up first; selling and making facts one click away.
Panel.VIEWS = { { "profit", "Profit" }, { "selling", "Selling" }, { "making", "Making" } }
function Panel.SetView(k) state.view = k or "profit"; Panel.Refresh() end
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
    -- "Make N" for a material this profession crafts (Eye/Professions/Craft.lua)
    if ns.Craft then r.make = ns.Craft.MakeButton(r) end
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

-- The panel's two panes, as its top-edge tabs name them.
-- "craft" is the recipe as the game's window shows it (Eye/Professions/RecipeView.lua): only inside
-- Eye's crafting window, where it comes first and "recipe" (profit, selling, making, material
-- shopping) is called Profit. Beside the game's window, the game shows the recipe itself.
Panel.PANES = { { "craft", "Recipe", "Interface\\Icons\\INV_Scroll_03" }, { "recipe", "Recipe", "Interface\\Icons\\INV_Misc_Coin_01" },
  { "plan", "Skill-up plan", "Interface\\Icons\\INV_Misc_Note_01" } }
-- Whether the plan pane can show: the planner's module and its setting on.
function Panel.PlanOn()
  local p = S().planner
  return ns.PlanPanel ~= nil and ns.Modules.IsOn("professions") and not (type(p) == "table" and p.panel == false)
end
local function inside() return frame ~= nil and frame.docked == "inside" and frame.craft ~= nil end
function Panel.Pane()
  if inside() then
    local k = S().appearance.craftPane
    if k == "plan" and not Panel.PlanOn() then k = nil end
    return (k == "recipe" or k == "plan") and k or "craft"
  end
  if not Panel.PlanOn() then return "recipe" end
  return S().appearance.panelPane == "plan" and "plan" or "recipe"
end
-- Shows a pane ("craft", "recipe" or "plan"); the choice is kept for the next time the window
-- opens (inside the crafting window and beside the game's window apart).
function Panel.SetPane(k)
  if inside() then S().appearance.craftPane = k
  elseif k ~= "craft" then S().appearance.panelPane = k == "plan" and "plan" or "recipe" end
  Panel.Refresh()
end
local function showPane()
  local pane = Panel.Pane()
  local on, inn = Panel.PlanOn(), inside()
  -- the tabs that apply here, left to right on the top edge
  local x = 14
  for _, d in ipairs(Panel.PANES) do
    local b = frame.paneTabs[d[1]]
    local shown = (d[1] == "craft" and inn) or (d[1] == "recipe" and (on or inn)) or (d[1] == "plan" and on)
    if d[1] == "recipe" then
      local label = inn and "Profit" or "Recipe"
      if b.label:GetText() ~= label then
        b.label:SetText(label)
        b:SetWidth(math.max(90, math.ceil((b.label:GetStringWidth() or 0) + 16 + 5 + 22)))
      end
    end
    b:SetShown(shown and true or false); b:SetSelected(d[1] == pane)
    if shown then b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", x, -3); x = x + b:GetWidth() + 2 end
  end
  for _, part in ipairs(frame.recipeParts) do part:SetShown(pane == "recipe") end
  -- the recipe as the game shows it keeps Add to list under it
  if pane == "craft" then frame.buttons:Show(); frame.credit:Show() end
  if frame.plan then frame.plan:SetShown(pane == "plan") end
  if frame.craft then frame.craft:SetShown(pane == "craft") end
  if Panel.ShowCraftBar then Panel.ShowCraftBar() end
  frame.subtitle:SetText(pane == "plan" and "SKILL-UP PLAN" or "RECIPE DETAILS")
  return pane
end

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
  local h = W.Header(frame, HEADER, { titleFont = "GameFontNormalLarge", button = 22,
    onClose = function() Panel.SetCollapsed(true) end, onSettings = function() ns.SettingsPanel.Open() end })
  h.title:SetPoint("RIGHT", h.right, "LEFT", -6, 0)
  h.subtitle:SetText("RECIPE DETAILS")
  frame.banner, frame.brand, frame.collapse, frame.subtitle = h.banner, h.title, h.close, h.subtitle
  frame.header = h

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

  -- Profit: the answer first (how the profit adds up), selling and making facts one tab away.
  local pb = W.Box(content)
  pb.top = 12
  frame.profitBox = pb
  pb.tabs = W.BoxTabs(pb, Panel.VIEWS, 56, function(k) Panel.SetView(k) end)
  for _, key in ipairs({ "sale", "fee", "materials", "profit", "roi", "pace", "margin", "buyInstead", "canMake", "skill", "ahMats", "vendorMats" }) do
    rows[key] = W.Tip(W.ValueRow(pb))
  end
  rows.profit.rule = W.Divider(rows.profit)
  rows.profit.rule:SetPoint("TOPLEFT", rows.profit, "TOPLEFT", 0, -2); rows.profit.rule:SetPoint("TOPRIGHT", rows.profit, "TOPRIGHT", 0, -2)
  rows.profit:SetHeight(W.LINE + 8) -- room for the sum line above it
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

  -- What the panel shows: the picked recipe's details, or the skill-up plan (Eye/Professions/
  -- PlanPanel.lua). Real tabs on its top edge, as Eye's windows have; the plan's tab only while the
  -- planner is on (Settings > Skill-up planner).
  frame.recipeParts = { frame.icon, frame.title, frame.sub, frame.scroll, frame.buttons, frame.credit }
  frame.paneTabs = {}
  local x = 14
  for _, d in ipairs(Panel.PANES) do
    local b = W.Tab(frame, d[2], 90, function() Panel.SetPane(d[1]) end, nil, d[3])
    b:SetWidth(math.max(90, math.ceil((b.label:GetStringWidth() or 0) + 16 + 5 + 22)))
    b:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", x, -3)
    x = x + b:GetWidth() + 2
    frame.paneTabs[d[1]] = b
  end
  if ns.PlanPanel then frame.plan = ns.PlanPanel.Build(frame, HEADER) end
  if ns.RecipeView then frame.craft = ns.RecipeView.Build(frame, HEADER) end
  -- Craft / Craft N inside Eye's crafting window: on the Recipe and Profit tabs, over Add to list,
  -- where the eye already is (Aj), as the Skill-up plan tab has them on its step.
  if ns.Craft and ns.Craft.Bar then
    frame.craftBar = ns.Craft.Bar(frame, { from = "window" })
    frame.craftBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 14 + 4 + 40 + 6)
    frame.craftBar:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
    frame.craftBar:Hide()
  end
  frame.top = HEADER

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

-- Where the panel lives: beside the game's profession window, or, while that window is open out
-- of sight behind Eye (Eye as the crafting window, or a profession opened from Eye's Professions
-- tab), beside Eye's own window, so the recipe details, material shopping and skill-up plan come
-- with Eye's crafting window. The same panel either way.
function Panel.Host()
  local cw = ns.CraftWindow and ns.CraftWindow.Slot()
  if cw then return cw, "inside" end
  local eye = ns.Craft and ns.Craft.Concealed() and ns.ProfessionsWindow and ns.ProfessionsWindow.IsVisible()
    and (_G.MerchantsEyeMain and _G.MerchantsEyeMain:IsVisible() and _G.MerchantsEyeMain or _G.MerchantsEyeProfessions)
  return eye or ProfessionsFrame, eye and "beside" or nil
end
function Panel.Docked() return frame ~= nil and frame.docked ~= nil end
function Panel.Inside() return frame ~= nil and frame.docked == "inside" end

-- Inside Eye's crafting window the panel drops its own title bar (the window has one): what it
-- shows starts at the top. top = HEADER beside a window, 0 inside.
local function setTop(top)
  if frame.top == top then return end
  frame.top = top
  local h = frame.header
  for _, part in ipairs({ h.banner, h.line, h.emblem, h.close, h.settings, h.title, h.subtitle, h.glow }) do
    if part then part:SetShown(top > 0 and (part ~= h.banner or W.T.banner) and true or false) end
  end
  frame.icon:ClearAllPoints(); frame.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -top - 8)
  frame.scroll:ClearAllPoints()
  frame.scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD - 2, -(top + RECIPE + 8))
  -- inside Eye's crafting window (top 0) the Craft row sits over Add to list
  local bottom = W.PAD + 14 + 4 + 40 + 4 + (top == 0 and frame.craftBar and 30 or 0)
  frame.scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(W.PAD + 20), bottom)
  if frame.plan then
    frame.plan:ClearAllPoints()
    frame.plan:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(top + 8))
    frame.plan:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
  end
  if frame.craft then ns.RecipeView.Place(top, bottom) end
  Panel.ShowCraftBar()
end

-- What Eye's crafting window has picked, for the Craft row (prof, recipeID, reagents).
local craftPick = {}
function Panel.SetCraft(prof, recipeID, reagents)
  craftPick = { prof = prof, recipeID = recipeID, reagents = reagents }
  Panel.ShowCraftBar()
end
function Panel.ShowCraftBar()
  local bar = frame and frame.craftBar
  if not bar then return end
  local show = frame.top == 0 and Panel.Inside() and craftPick.prof ~= nil and Panel.Pane() ~= "plan"
  bar:SetShown(show and true or false)
  if show then bar:Set(craftPick.prof, craftPick.recipeID, craftPick.reagents) end
end

-- Without a crafting page to ask (other clients): open between the game's TRADE_SKILL_SHOW and
-- TRADE_SKILL_CLOSE (and taken as open before either has come).
local tradeOpen = true
-- Whether the game's window shows a profession (its crafting page). The game's Professions
-- overview (K) is the same window without one: the panel stays away from it.
function Panel.ForProfession()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  if page and page.IsShown then return page:IsShown() and true or false end
  return tradeOpen
end
-- Beside the game's window: the panel (or its tab, folded) only while it shows a profession.
local function showBeside()
  local on, collapsed = Panel.ForProfession(), S().appearance.panelCollapsed
  frame:SetShown(on and not collapsed)
  tab:SetShown(on and collapsed and true or false)
end

-- Anchors panel and tab beyond anything on the edge. A manual offset (/meye offset) adds to it.
function Panel.Place()
  if not frame then return end
  local host, eye = Panel.Host()
  frame.docked = eye
  if frame:GetParent() ~= host then
    frame:SetParent(host); tab:SetParent(host)
    frame:SetFrameStrata(host:GetFrameStrata()); tab:SetFrameStrata(host:GetFrameStrata())
  end
  setTop(eye == "inside" and 0 or HEADER)
  if eye == "inside" then
    frame:ClearAllPoints(); frame:SetAllPoints(host)
    tab:Hide(); frame:Show()
    return
  end
  if eye then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
    frame:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 4, 0)
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, -40)
    if not S().appearance.panelCollapsed then frame:Show() end
    return
  end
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
  showBeside()
end

function Panel.SetCollapsed(collapsed)
  S().appearance.panelCollapsed = collapsed
  if not frame then return end
  if frame.docked then frame:SetShown(not collapsed); tab:SetShown(collapsed) else showBeside() end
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
  if showPane() == "plan" then
    local ok, err = pcall(ns.PlanPanel.Refresh)
    if not ok then ns.Diagnostics.Record("plan panel", err) end
    return
  end
  if Panel.Pane() == "craft" then
    state.model = state.recipeID and ns.Professions.Model(state.recipeID) or nil
    local ok, err = pcall(ns.RecipeView.Refresh, state.recipeID)
    if not ok then ns.Diagnostics.Record("recipe view", err) end
    return
  end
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
  local view = state.view
  local order, notes = {}, {}
  -- Each row and note belongs to one tab (where); only the picked tab's are shown.
  local function show(key, label, value, t, tip, where)
    local r = rows[key]
    if t then r:Set(label, value, tone(t)) else r:Set(label, value) end
    r.label:SetTextColor(1, 1, 1)
    r.tipTitle, r.tip = label, tip
    if (where or "profit") == view then r:Show(); order[#order + 1] = r end
  end
  local function note(text, where) if (where or "profit") == view then notes[#notes + 1] = text end end
  for _, r in pairs(rows) do r:Hide() end
  local profitTabs = frame.profitBox.tabs
  profitTabs:Select(view)
  if res.status == "unsupported" then
    note("Profit unknown: " .. tostring(res.reason) .. ".")
  else
    local function neg(c) return "-" .. C.Coins(c) end
    if res.revenue then
      show("sale", "Sale, before the AH cut" .. (res.items > 1 and (" (" .. res.items .. ")") or ""), C.Coins(res.revenue), nil,
        "What the result should sell for on the AH (Settings: sale price), before the auction house's cut. An estimate from today's prices.")
      show("fee", "AH cut " .. (ns.Profit.FeeBps() / 100) .. "%", neg(res.fee), nil, "The auction house's share of the sale.")
    end
    local mats = res.materialCost or res.partialMaterialCost
    show("materials", "Materials" .. per, mats and neg(mats) or C.Coins(mats), nil,
      "What the materials cost at today's prices: the cheaper of the AH and a vendor for each. "
        .. ((res.vendorMaterials or 0) > 0 and "See Making for the AH and vendor parts." or ""))
    if res.status == "ok" then
      local t = ns.RowFormat.Tone(res.roi)
      show("profit", "Profit, after the AH cut" .. per, C.Coins(res.netProfit), t,
        "Sale after the AH cut, less the materials. An estimate: prices can move before you sell.")
      rows.profit.label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
      show("roi", "Return on materials", C.Percent(res.roi), t, "Profit as a share of what the materials cost.")
      rows.roi.label:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])
      show("margin", "Profit margin", C.Percent(res.margin), nil, "Profit as a share of the sale price.", "selling")
      if res.saleWarn == "spike" then note("Today's price looks like a spike: the sale is counted at its usual price.", "selling")
      elseif res.saleWarn == "thin" then note("Only a few listed: the sale is counted at its usual price.", "selling") end
    elseif res.status == "no_sale_price" then
      note("No sale price for the result, so profit is unknown.")
    else
      note("Some materials have no price; the cost shown is partial.")
    end
    if (res.vendorMaterials or 0) > 0 then
      show("ahMats", "Auction materials", C.Coins(res.auctionMaterials), nil, "The part of the materials bought on the AH.", "making")
      show("vendorMats", "Vendor materials", C.Coins(res.vendorMaterials), nil, "The part of the materials a vendor sells.", "making")
    end
    if res.pace then
      local paceText = ns.RowFormat.PerDay(res.pace.perDay)
      show("pace", "Sales pace", (paceText:gsub("/d$", " per day")), ns.RowFormat.PaceTone(res.pace),
        "About how many of the result sell on the AH a day (estimated from the AH's sales data).", "selling")
      if res.sellDays and res.items > 1 then
        local d = res.sellDays
        local when = d < 1 and "under a day" or (d < 2 and "about 1 day" or string.format("about %.0f days", d))
        note(string.format("The market sells %d of these in %s at its current pace.", res.items, when), "selling")
      end
      if res.pace.perDay <= 0 then note("No recent sales of the result: profit may never be realised.") end
    elseif res.status == "ok" then
      note("No sales-pace data for the result.", "selling")
    end
    -- Craft or buy: what the finished item costs on the AH against the materials.
    local outBuy = outQ and ns.Market.BuyPrice(outQ)
    local cob = ns.Crafting.CraftOrBuy(res, outBuy)
    if cob then
      local tip = "What buying the finished item on the AH would cost, against crafting it from these materials."
      if cob.cheaper == "buy" then
        show("buyInstead", "Buying it instead", C.Coins(cob.buyTotal, { compact = 1 }) .. " (saves " .. C.Coins(-cob.saving, { compact = 1 }) .. ")", "warn", tip, "making")
      else
        show("buyInstead", "Buying it instead", C.Coins(cob.buyTotal, { compact = 1 }) .. " (crafting saves " .. C.Coins(cob.saving, { compact = 1 }) .. ")", nil, tip, "making")
      end
    end
    -- Skill-ups, and what levelling costs when the craft loses money.
    local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(recipeID)
    local skillText, skillTone = ns.Crafting.SkillUp(info and info.relativeDifficulty)
    if skillText then
      if res.status == "ok" and res.netProfit < 0 and info.relativeDifficulty < 3 then
        skillText = skillText .. ", costs " .. C.Coins(math.floor(-res.netProfit / crafts + 0.5)) .. " each"
      end
      show("skill", "Levelling", skillText, skillTone, "How likely a craft is to raise your skill, from the recipe's colour.", "making")
    end
    if model and model.reagents and #model.reagents > 0 then
      local n = ns.Crafting.CanMakeNow(model.reagents)
      local label = S().profit.canMakeFrom == "alts" and "You can craft, with alts" or "You can craft now"
      if n then show("canMake", label, n == 0 and "none" or tostring(n), n > 0 and "good" or "missing",
        "How many crafts the materials you have make (Settings: count materials from).", "making") end
    end
    if res.estimated then note("Some materials are priced at their median, not a current listing.") end
    if res.variableYield then note("Variable yield: costed at the guaranteed amount.", "making") end
    if model and model.choice then note("A choice slot is priced at its first option.", "making") end
  end
  if #order == 0 and #notes == 0 then note("Nothing to show here for this recipe.", view) end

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
  -- Materials you craft get a "Make N" button at the row's end; the columns move left for it.
  local makes = false
  for i, row in ipairs(plan) do
    local r = matRows[i]
    if r.make and r.make:Set(row.id, row.need) then makes = true end
  end
  for i = 0, #matRows do
    local r = matRows[i]
    if r then
      r.cost:ClearAllPoints()
      r.cost:SetPoint("RIGHT", r, "RIGHT", makes and -(60 + W.GAP) or 0, 0)
    end
  end

  rows.ahTotal:Set("Estimated AH cost", C.Coins(ahTotal) .. (unknown and " +?" or "")); rows.ahTotal:Show()
  rows.vendorTotal:Set("Vendor cost", C.Coins(vendTotal)); rows.vendorTotal:SetShown(vendTotal > 0)
  items[#items + 1] = rows.ahTotal
  if vendTotal > 0 then items[#items + 1] = rows.vendorTotal end
  frame.buttons:SetShown(ns.Modules.IsOn("shopping"))
  local sb = frame.shopBox
  sb:Show(); sb:SetHeight(W.Stack(sb, items, sb.top, 1, 10) + 8)

  local height = W.Stack(content, { pb, sb }, 26, 8) + 2 -- room for the profit box's tabs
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
  -- the game's window switches between a profession and its Professions overview (K)
  local page = ProfessionsFrame.CraftingPage
  if page.HookScript then
    page:HookScript("OnShow", function() Panel.Place(); Panel.Refresh() end)
    page:HookScript("OnHide", function() Panel.Place() end)
  end
  Panel.Place()
  Panel.SetCollapsed(S().appearance.panelCollapsed)
  local info = form.GetRecipeInfo and form:GetRecipeInfo()
  if info then Panel.Select(info.recipeID) end
end
Panel.Hook = hook

On("ADDON_LOADED", function(_, name) if name == "Blizzard_Professions" then hook() end end)
On("PLAYER_LOGIN", hook)
On("TRADE_SKILL_SHOW", function() tradeOpen = true; hook(); Panel.Place(); Panel.Refresh() end)
On("TRADE_SKILL_CLOSE", function() tradeOpen = false end)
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
