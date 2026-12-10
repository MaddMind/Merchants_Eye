-- Merchant's Hand's window: one frame with a tab per panel (Search & Buy, Sell, My Auctions,
-- Below Vendor). Opens beside the
-- auction house, or beside auxForever's window when that is open (aux is never moved or changed).
-- Drag the title to move it; the position is kept.
local _, ns = ...
local On = ns.Modules.On("hand")
local Window = { panels = {}, order = {} }
ns.Window = Window

Window.WIDTH, Window.HEIGHT, Window.TOP = 860, 560, 56
local f, current
local swapping -- hiding only to show the game's window: panels keep their search and picks

local function S() return ns.hand.settings end

-- Each tab is one of Hand's switchable parts; a switched-off part has no tab.
Window.MODULE = { search = "buy", post = "sell", auctions = "auctions", vendor = "buy" }
local function usable(name) return Window.panels[name] ~= nil and ns.Modules.IsOn(Window.MODULE[name]) end
local function firstUsable() for _, n in ipairs(Window.order) do if usable(n) then return n end end end

-- The game's own auction house window. While Hand is open it is made invisible and click-through
-- (it has to stay open: closing it ends the auction house session). Never touched while
-- auxForever is loaded, since aux handles that window itself.
local hidden -- { scale, alpha } to put back

function Window.AuxLoaded() return type(_G.aux_frame) == "table" end

function Window.HideGameAH()
  local ah = AuctionHouseFrame
  if hidden or not ah or Window.AuxLoaded() or not S().hideGameAH then return false end
  hidden = { scale = ah:GetScale() or 1, alpha = ah:GetAlpha() or 1 }
  ah:SetScale(0.001)
  ah:SetAlpha(0)
  if ah.EnableMouse then ah:EnableMouse(false) end
  return true
end

function Window.ShowGameAH()
  local ah = AuctionHouseFrame
  if not (hidden and ah) then return false end
  ah:SetScale(hidden.scale)
  ah:SetAlpha(hidden.alpha)
  if ah.EnableMouse then ah:EnableMouse(true) end
  hidden = nil
  return true
end

function Window.GameAHHidden() return hidden ~= nil end

local function position()
  f:ClearAllPoints()
  local p = S().window
  if p.point then f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0); return end
  local aux = _G.aux_frame
  if ns.LiveAH.AuxShown() and aux then
    f:SetPoint("TOPLEFT", aux, "TOPRIGHT", 8, 0)
  elseif AuctionHouseFrame and AuctionHouseFrame:IsShown() and not hidden then
    f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
  else
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -110)
  end
end

local function build()
  f = CreateFrame("Frame", "MerchantsHandFrame", UIParent, "BackdropTemplate")
  f:SetSize(Window.WIDTH, Window.HEIGHT)
  f:SetFrameStrata("HIGH")
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(0.06, 0.06, 0.08, 1)
  f:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:SetClampRectInsets(0, 0, 26, 0) -- keep the tabs above the window on screen too
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    S().window = { point = point, rel = rel, x = x, y = y }
  end)
  f:Hide()
  table.insert(UISpecialFrames, "MerchantsHandFrame")
  -- Closing Hand while it hides the game's window closes the auction house, as that window would.
  f:SetScript("OnHide", function()
    ns.HandWidgets.CloseMenu()
    if swapping then return end
    for _, p in pairs(Window.panels) do if p.frame and p.close then pcall(p.close) end end
    if hidden then
      Window.ShowGameAH()
      if ns.Search.IsOpen() and C_AuctionHouse.CloseAuctionHouse then C_AuctionHouse.CloseAuctionHouse() end
    end
  end)
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  local icon = f:CreateTexture(nil, "ARTWORK")
  -- Eye's own round emblem (the same file as Eye's header and minimap button): Hand is part of Eye
  -- now, and Hand's old hand-and-gem art read as an eye with its centre pushed down and right.
  icon:SetSize(28, 28); icon:SetPoint("TOPLEFT", 7, -5)
  icon:SetTexture("Interface\\AddOns\\MerchantsEye\\Media\\IconRound")
  title:SetPoint("TOPLEFT", 40, -12); title:SetText("Merchant's Hand")
  -- The price sources' credit lines, under the title (AHledger asks for one wherever its prices show).
  f.credit = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.credit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  -- "Scanning the AH... 12s" while a price addon's full scan runs (see Scan).
  f.scan = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.scan:SetPoint("LEFT", title, "RIGHT", 16, 0)
  f.scanTick = 0
  f:SetScript("OnUpdate", function(_, elapsed)
    f.scanTick = f.scanTick + (elapsed or 0)
    if f.scanTick >= 0.5 then f.scanTick = 0; Window.DrawScan() end
  end)
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  f.gameAH = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.gameAH:SetSize(104, 22); f.gameAH:SetPoint("RIGHT", close, "LEFT", -4, 0)
  f.gameAH:SetScript("OnClick", function() Window.SwitchToGameAH() end)
  f.settings = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.settings:SetSize(74, 22); f.settings:SetPoint("RIGHT", f.gameAH, "LEFT", -4, 0)
  f.settings:SetText("Settings")
  f.settings:SetScript("OnClick", function() ns.HandSettings.Open() end)
  -- Tabs along the top edge of the window, as the game's own windows have.
  f.tabs = {}
  local x = 14
  for _, name in ipairs(Window.order) do
    local p = Window.panels[name]
    if usable(name) then
    local b = ns.HandWidgets.Tab(f, p.label, 120, function() Window.Show(name) end)
    b:SetPoint("BOTTOMLEFT", f, "TOPLEFT", x, -3)
    f.tabs[name] = b
    x = x + 122
    p.frame = p.build(f)
    p.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -Window.TOP)
    p.frame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    p.frame:Hide()
    end
  end
end

-- Registers a panel: build(parent) returns its frame; refresh() redraws it when shown.
-- onClose() runs when the window closes (the search forgets its filters and results).
function Window.Add(name, label, buildFn, refreshFn, onClose)
  Window.panels[name] = { label = label, build = buildFn, refresh = refreshFn, close = onClose }
  Window.order[#Window.order + 1] = name
end

function Window.Show(name)
  if name and Window.panels[name] and not usable(name) then ns.HandPrint(ns.Modules.OffMessage(Window.MODULE[name])); return end
  name = (usable(name) and name) or (usable(current) and current) or (usable(S().tab) and S().tab) or firstUsable()
  if not name then return end
  if not f then build() end
  current = name
  S().tab = name
  ns.HandWidgets.CloseMenu()
  for n, p in pairs(Window.panels) do
    if p.frame then
      if n == name then p.frame:Show() else p.frame:Hide() end
      f.tabs[n]:SetSelected(n == name)
    end
  end
  if ns.Search.IsOpen() then Window.HideGameAH() end
  if not f:IsShown() then position(); f:Show() end
  if ns.Sources and ns.db then f.credit:SetText(ns.Sources.CreditText(ns.db.settings.sources)) end
  Window.DrawGameAHButton()
  local p = Window.panels[name]
  if p.refresh then p.refresh() end
end

-- A "Merchant's Hand" tab on top of the game's auction house window, to switch back to Hand.
local backTab
local function ensureBackTab()
  local ah = AuctionHouseFrame
  if backTab or not ah or Window.AuxLoaded() then return backTab end
  backTab = ns.HandWidgets.Tab(ah, "Merchant's Hand", 140, function() Window.Show() end)
  backTab:SetPoint("BOTTOMRIGHT", ah, "TOPRIGHT", -24, -2)
  return backTab
end
function Window.BackTab() return backTab end

-- The title bar button: swap to the game's own auction house window. Hand hides (the auction
-- house stays open) and the game's window gets a Merchant's Hand tab to swap back.
function Window.SwitchToGameAH()
  if not (AuctionHouseFrame and ns.Search.IsOpen()) then return false end
  ensureBackTab()
  -- a price waiting for Confirm in the Search tab can't be confirmed from the game's window, and
  -- would keep the shopping list's Buy buttons greyed, so it is given up here
  if ns.Buy then ns.Buy.Cancel("search"); ns.Buy.Cancel("vendor") end
  Window.ShowGameAH()
  swapping = true
  if f then f:Hide() end
  swapping = nil
  return true
end

function Window.DrawGameAHButton()
  if not f then return end
  local can = AuctionHouseFrame and not Window.AuxLoaded() and ns.Search.IsOpen()
  f.gameAH:SetShown(can and true or false)
  f.gameAH:SetText("Blizzard's AH")
  if can then ensureBackTab() end
end

-- Forgets where the window was dragged; it docks beside the auction house again.
function Window.ResetPosition()
  S().window = {}
  if f then position() end
end

-- The scan line in the title bar.
-- A scan asked for less than 15 minutes after the last one is refused by the server, so it says
-- that and how old the prices are instead of "Scanning".
function Window.DrawScan()
  if not f then return end
  local S = ns.Scan
  local s = S.Running()
  local at = S.LastAt()
  local age = at and ns.Freshness.Age(at, time()) or nil
  local text = ""
  if s and S.TooSoon(time()) then
    text = "|cffff9933Scan asked too soon: the server allows one every 15 min|r  |cff888888prices are from the scan " .. age .. "|r"
  elseif s then
    text = "|cffffd100Scanning the auction house... " .. s .. "s|r  |cff888888searches wait for it|r"
  elseif S.Refused() then
    text = "|cffff9933The server refused the scan (one every 15 min)|r" .. (age and ("  |cff888888prices are from the scan " .. age .. "|r") or "")
  end
  f.scan:SetText(text)
end
ns.Scan.onUpdate = function() Window.DrawScan() end

function Window.Hide() if f then f:Hide() end end
function Window.IsShown(name) return f and f:IsShown() and (name == nil or name == current) or false end
function Window.Toggle(name)
  if f and f:IsShown() and (name == nil or name == current) then Window.Hide() else Window.Show(name) end
end
function Window.Frame() return f end
function Window.Current() return current end

On("AUCTION_HOUSE_CLOSED", function() Window.ShowGameAH(); Window.DrawGameAHButton() end)

return Window
