-- One Merchant's Eye window with tabs: Shopping, Ledger, Restock, Vendor Flips, Bags, Inventory, Watchlist and Professions. Each tab is the
-- existing window's frame, embedded in the host's body (its own border, title, close button and
-- dragging are turned off there). The windows' Show/Hide/Toggle/IsShown are routed here, so
-- every button, slash command and auto-open keeps working and lands on the right tab.
-- Opened by /meye open, the minimap button, and any of the old ways to open a window.
local _, ns = ...
local W = ns.Widgets
local MW = {}
ns.MainWindow = MW

local WIDTH, HEIGHT = 860, 584 -- as wide as Merchant's Hand; taller by the banner
local HEADER = 58 -- the banner with the emblem, title and market (the tabs sit on the window's top edge)
local TOP = HEADER + 8 -- where a tab's frame starts (its own title row, hidden, keeps room for a search box)
local host, active
local tabs = {
  { key = "shopping", label = "Shopping", icon = "Interface\\Icons\\INV_Misc_Note_01", mod = "ListWindow", show = "Open", frame = "MerchantsEyeList", module = "shopping" },
  { key = "ledger", label = "Ledger", icon = "Interface\\Icons\\INV_Misc_Book_09", mod = "LedgerWindow", show = "Show", frame = "MerchantsEyeLedger", module = "ledger" },
  { key = "restock", label = "Restock", icon = "Interface\\Icons\\INV_Crate_03", mod = "RestockWindow", show = "Show", frame = "MerchantsEyeRestock", module = "vendor" },
  { key = "flips", label = "Vendor Flips", icon = "Interface\\Icons\\INV_Misc_Coin_02", mod = "FlipsWindow", show = "Show", frame = "MerchantsEyeFlips", module = "vendor" },
  { key = "bags", label = "Bags", icon = "Interface\\Icons\\INV_Misc_Bag_08", mod = "AppraisalWindow", show = "Show", frame = "MerchantsEyeAppraisal", module = "bags" },
  { key = "inventory", label = "Inventory", icon = "Interface\\Icons\\INV_Box_01", mod = "InventoryWindow", show = "Show", frame = "MerchantsEyeInventory", module = "bags" },
  { key = "watch", label = "Watchlist", icon = "Interface\\Icons\\INV_Misc_Spyglass_02", mod = "WatchWindow", show = "Show", frame = "MerchantsEyeWatch", module = "watch" },
  { key = "professions", label = "Professions", icon = "Interface\\Icons\\Trade_Alchemy", mod = "ProfessionsWindow", show = "Show", frame = "MerchantsEyeProfessions", module = "professions" },
}
local TAB_W = math.floor((WIDTH - 28) / #tabs) - 2 -- every tab fits along the window's width
local byKey, original = {}, {}
local listAlone = false -- the shopping list is up as its own window (beside the AH)
for _, t in ipairs(tabs) do byKey[t.key] = t end

local function A() return ns.db.settings.appearance end
-- A tab shows only while its module is switched on.
local function usable(key) local t = key and byKey[key]; return t ~= nil and ns.Modules.IsOn(t.module) end
local function firstUsable() for _, t in ipairs(tabs) do if usable(t.key) then return t.key end end end
MW.ICON = "Interface\\AddOns\\MerchantsEye\\Media\\Icon"
MW.ICON_ROUND = "Interface\\AddOns\\MerchantsEye\\Media\\IconRound"

local function savePoint()
  local point, _, relPoint, x, y = host:GetPoint(1)
  if point then A().mainPoint = { point, relPoint, x, y } end
end

-- Where the window goes: where you dragged it, else beside the auction house when it is open
-- (auxForever's window or the game's), else the middle of the screen.
function MW.Dock()
  if not host then return end
  host:ClearAllPoints()
  local p = A().mainPoint
  if type(p) == "table" and p[1] then
    host:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  elseif ns.LiveAH and ns.LiveAH.IsOpen() and ns.LiveAH.AuxShown() then
    host:SetPoint("TOPLEFT", _G.aux_frame, "TOPRIGHT", 4, 0)
  elseif ns.LiveAH and ns.LiveAH.IsOpen() and AuctionHouseFrame then
    host:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  else
    host:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

function MW.ResetPosition()
  A().mainPoint = nil
  if host and host:IsShown() then MW.Dock() end
end

local function build()
  if host then return end
  host = W.Panel("MerchantsEyeMain", UIParent)
  host:SetSize(WIDTH, HEIGHT)
  host:SetFrameStrata("DIALOG")
  host:SetClampedToScreen(true)
  host:SetMovable(true); host:EnableMouse(true); host:RegisterForDrag("LeftButton")
  host:SetScript("OnDragStart", function(self) self:StartMoving() end)
  host:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePoint() end)
  host:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeMain") end

  host:SetClampRectInsets(0, 0, 26, 0) -- keep the tabs above the window on screen too
  -- The header: our market-street banner across the top, the emblem in a soft glow, the title,
  -- and the market this character trades in (realm and faction).
  host.banner = host:CreateTexture(nil, "BACKGROUND", nil, 2)
  host.banner:SetTexture(W.MEDIA .. "banner")
  host.banner:SetPoint("TOPLEFT", host, "TOPLEFT", 2, -2); host.banner:SetPoint("TOPRIGHT", host, "TOPRIGHT", -2, -2)
  host.banner:SetHeight(HEADER)
  host.bannerLine = W.Divider(host)
  host.bannerLine:SetPoint("TOPLEFT", host, "TOPLEFT", 10, -HEADER - 1); host.bannerLine:SetPoint("TOPRIGHT", host, "TOPRIGHT", -10, -HEADER - 1)
  host.iconGlow = host:CreateTexture(nil, "BORDER")
  host.iconGlow:SetTexture(W.MEDIA .. "glow"); host.iconGlow:SetVertexColor(1, 0.7, 0.3, 0.55)
  host.iconGlow:SetSize(64, 64); host.iconGlow:SetPoint("CENTER", host, "TOPLEFT", 34, -HEADER / 2)
  host.icon = host:CreateTexture(nil, "ARTWORK")
  host.icon:SetTexture(MW.ICON_ROUND)
  host.icon:SetSize(40, 40)
  host.icon:SetPoint("CENTER", host, "TOPLEFT", 34, -HEADER / 2)
  host.title = W.Text(host, "GameFontNormalHuge")
  host.title:SetPoint("TOPLEFT", host, "TOPLEFT", 62, -12)
  host.title:SetText("Merchant's Eye")
  host.title:SetTextColor(1, 0.84, 0.45)
  host.market = W.Text(host, "GameFontNormalSmall")
  host.market:SetPoint("TOPLEFT", host.title, "BOTTOMLEFT", 1, -3)
  host.market:SetTextColor(0.85, 0.72, 0.5)
  host.close = W.IconButton(host, W.MEDIA .. "close", CLOSE or "Close", function() MW.Hide() end)
  host.close:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -(HEADER - 24) / 2)
  host.settings = W.IconButton(host, W.MEDIA .. "gear", "Settings", function() ns.SettingsPanel.Open() end)
  host.settings:SetPoint("RIGHT", host.close, "LEFT", -6, 0)

  -- Tabs along the top edge of the window, as the game's own windows (and Merchant's Hand) have.
  host.tabs = {}
  local x = 14
  for _, t in ipairs(tabs) do
    if usable(t.key) then
      local b = W.Tab(host, t.label, TAB_W, function() MW.Open(t.key) end, nil, t.icon)
      b:SetPoint("BOTTOMLEFT", host, "TOPLEFT", x, -3)
      host.tabs[t.key] = b
      x = x + TAB_W + 2
    end
  end

  host.body = CreateFrame("Frame", nil, host)
  host.body:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -TOP)
  host.body:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)

  host:SetScript("OnHide", function()
    local t = active and byKey[active]
    local f = t and _G[t.frame]
    if f and f.MerchantsEyeEmbedded then f:Hide() end
  end)
end

-- Puts a window's frame into the body: no border of its own, no close button, no title (the
-- tab names it), and dragging it moves the whole window. unembed puts it back as its own window.
local function embed(f)
  if f.MerchantsEyeEmbedded then return end
  f.MerchantsEyeEmbedded = true
  f.MerchantsEyeOwn = { strata = f:GetFrameStrata(), title = f.title and f.title:GetText(),
    dragStart = f:GetScript("OnDragStart"), dragStop = f:GetScript("OnDragStop") }
  f:SetParent(host.body)
  if f.SetBackdropColor then f:SetBackdropColor(0, 0, 0, 0); f:SetBackdropBorderColor(0, 0, 0, 0) end
  if f.shine then f.shine:Hide() end
  if f.close then f.close:Hide() end
  if f.title then f.title:SetText("") end
  f:SetMovable(false)
  f:SetScript("OnDragStart", function() host:StartMoving() end)
  f:SetScript("OnDragStop", function() host:StopMovingOrSizing(); savePoint() end)
  if UISpecialFrames then
    for i = #UISpecialFrames, 1, -1 do if UISpecialFrames[i] == f:GetName() then table.remove(UISpecialFrames, i) end end
  end
end

local function unembed(f)
  if not f.MerchantsEyeEmbedded then return end
  local own = f.MerchantsEyeOwn or {}
  f.MerchantsEyeEmbedded = nil
  f:Hide()
  f:SetParent(UIParent)
  if f.SetBackdropColor then
    f:SetBackdropColor(W.BG[1], W.BG[2], W.BG[3], ns.db.settings.appearance.opacity or 1)
    f:SetBackdropBorderColor(W.FRAME_C[1], W.FRAME_C[2], W.FRAME_C[3], 1)
  end
  if f.shine then f.shine:Show() end
  if f.close then f.close:Show() end
  if f.title and own.title then f.title:SetText(own.title) end
  f:SetMovable(true)
  f:SetScript("OnDragStart", own.dragStart)
  f:SetScript("OnDragStop", own.dragStop)
  if own.strata then f:SetFrameStrata(own.strata) end
  if UISpecialFrames and f:GetName() then table.insert(UISpecialFrames, f:GetName()) end
end

local function fit(f)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", host.body, "TOPLEFT", 0, 0)
  f:SetPoint("BOTTOMRIGHT", host.body, "BOTTOMRIGHT", 0, 0)
  f:SetFrameStrata(host:GetFrameStrata())
  if f.SetFrameLevel and host.GetFrameLevel then f:SetFrameLevel((host:GetFrameLevel() or 1) + 2) end
end

-- Shows the window on a tab (default: the last one used).
function MW.Open(key)
  if byKey[key] and not usable(key) then ns.Print(ns.Modules.OffMessage(byKey[key].module)); return nil end
  key = usable(key) and key or (usable(A().mainTab) and A().mainTab) or firstUsable()
  if not key then ns.Print("Every tab's module is switched off: /meye modules"); return nil end
  build()
  local wasShown = host:IsShown()
  if active and active ~= key then
    local old = _G[byKey[active].frame]
    if old and old.MerchantsEyeEmbedded then old:Hide() end
  end
  active = key
  A().mainTab = key
  if not wasShown then MW.Dock() end
  host:Show()
  local t = byKey[key]
  local mod = ns[t.mod]
  local ok, err = pcall(original[t.key], mod)
  if not ok then ns.Diagnostics.Record("window", err) end
  local f = _G[t.frame]
  if key == "shopping" then listAlone = false end
  if f then embed(f); fit(f); f:Show() end
  for k, b in pairs(host.tabs) do b:SetSelected(k == key) end
  MW.ShowMarket()
  return f
end

-- The subtitle under the title: the realm and faction whose auction house the numbers are for.
function MW.ShowMarket()
  if not host then return end
  local realm = GetRealmName and GetRealmName() or nil
  local faction = ns.Faction and ns.Faction.Current() or nil
  local parts = { "MARKET COMPANION" }
  if realm and realm ~= "" then parts[#parts + 1] = realm end
  if faction then parts[#parts + 1] = faction end
  -- The price sources' credit lines follow (AHledger asks for one wherever its prices show).
  local credit = ns.Sources.CreditText(ns.db.settings.sources)
  if credit ~= "" then parts[#parts + 1] = credit end
  host.market:SetText(table.concat(parts, "  \194\183  "))
end

function MW.Hide()
  if not host then return end
  local t = active and byKey[active]
  local f = t and _G[t.frame]
  if f and f.MerchantsEyeEmbedded then f:Hide() end
  host:Hide()
end
function MW.IsShown() return host ~= nil and host:IsShown() end
function MW.Active() return MW.IsShown() and active or nil end
function MW.Toggle(key)
  if MW.IsShown() and (not key or key == active) then MW.Hide() else MW.Open(key) end
end

-- The shopping list can also be its own window (opened beside the auction house when it has
-- items), apart from its tab. Opening the tab pulls it back in.
function MW.ListAlone()
  if MW.Active() == "shopping" then return _G.MerchantsEyeList end -- already on screen in the tab
  local f = _G.MerchantsEyeList
  if f then unembed(f) end
  listAlone = true
  local ok, err = pcall(original.shopping, ns.ListWindow)
  if not ok then ns.Diagnostics.Record("window", err) end
  f = _G.MerchantsEyeList
  -- Both windows sit in the DIALOG strata, and the main window's tabs nest their boxes several
  -- frames deep, so their frame levels climb past a list window of its own: lift the list well
  -- above the whole main window, so none of a tab's boxes draws over it.
  if f and f.SetFrameLevel then
    local base = host and host.GetFrameLevel and host:GetFrameLevel() or 1
    f:SetFrameLevel(math.min(base + 100, 9000))
  end
  return f
end
function MW.ListIsAlone()
  local f = _G.MerchantsEyeList
  return listAlone and f ~= nil and f:IsShown() and not f.MerchantsEyeEmbedded
end

-- Redraws what is on screen: the open tab, and the shopping list on its own. For changes that
-- touch every window's numbers (a setting, a finished scan).
function MW.RefreshShown()
  local t = MW.Active() and byKey[active]
  local mod = t and ns[t.mod]
  if mod and mod.Refresh then
    local ok, err = pcall(mod.Refresh)
    if not ok then ns.Diagnostics.Record("window", err) end
  end
  if MW.ListIsAlone() and ns.ListWindow then ns.ListWindow.Refresh() end
end

-- Route each window's own open/close through the tabs.
for _, t in ipairs(tabs) do
  local mod = ns[t.mod]
  if mod then
    local show = mod[t.show]
    original[t.key] = function() show() end
    local function open() return MW.Open(t.key) end
    mod[t.show] = open
    if t.show ~= "Show" then mod.Show = open end
    mod.Hide = function() if MW.Active() == t.key then MW.Hide() end end
    mod.IsShown = function() return MW.Active() == t.key end
    mod.Toggle = function() MW.Toggle(t.key) end
    if t.key == "shopping" then
      mod.Hide = function()
        if MW.ListIsAlone() then listAlone = false; _G.MerchantsEyeList:Hide()
        elseif MW.Active() == "shopping" then MW.Hide() end
      end
      mod.IsShown = function() return MW.ListIsAlone() or MW.Active() == "shopping" end
      mod.Toggle = function() if mod.IsShown() then mod.Hide() else MW.Open("shopping") end end
      mod.OpenAlone = MW.ListAlone
      mod.IsAlone = MW.ListIsAlone
    end
  end
end

-- Minimap button: left-click opens or closes the window, right-click opens settings; drag it
-- around the minimap.
local mini
function MW.MinimapButton()
  if mini or not Minimap then return mini end
  local s = A()
  if s.minimap == false then return nil end
  mini = CreateFrame("Button", "MerchantsEyeMinimapButton", Minimap)
  mini:SetSize(31, 31)
  mini:SetFrameStrata("MEDIUM")
  mini:SetFrameLevel(8)
  mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mini:RegisterForDrag("LeftButton")
  -- The emblem already cut to a circle in the file (no mask), and named .icon, so minimap button
  -- collectors (EllesmereUI's flyout and the like) find it and can resize or re-crop it safely.
  local icon = mini:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(MW.ICON_ROUND)
  icon:SetSize(21, 21); icon:SetPoint("TOPLEFT", mini, "TOPLEFT", 6, -5)
  mini.icon = icon
  local border = mini:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53); border:SetPoint("TOPLEFT", mini, "TOPLEFT", 0, 0)
  local function placeMini()
    local a = math.rad(s.minimapAngle or 200)
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
  end
  placeMini()
  mini:SetScript("OnClick", function(_, button)
    if button == "RightButton" then ns.SettingsPanel.Open() else MW.Toggle() end
  end)
  mini:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      s.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
      placeMini()
    end)
  end)
  mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mini:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Merchant's Eye", 1, 0.6, 0.1)
    GameTooltip:AddLine("Click: open or close", 1, 1, 1)
    GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return mini
end

function MW.SetMinimapShown(v)
  A().minimap = v and true or false
  if v then MW.MinimapButton(); if mini then mini:Show() end elseif mini then mini:Hide() end
end

-- The game's addon menu (the compartment by the minimap), when the client has one.
function MerchantsEye_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then ns.SettingsPanel.Open() else MW.Toggle() end
end

ns.On("PLAYER_LOGIN", function() MW.MinimapButton() end)

return MW
