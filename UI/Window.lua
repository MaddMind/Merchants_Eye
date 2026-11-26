-- Merchant's Hand's window: one frame with a tab per panel (Search, Post). Opens beside the
-- auction house, or beside auxForever's window when that is open (aux is never moved or changed).
-- Drag the title to move it; the position is kept.
local _, ns = ...
local Window = { panels = {}, order = {} }
ns.Window = Window

Window.WIDTH, Window.HEIGHT, Window.TOP = 620, 520, 56
local f, current

local function S() return ns.db.settings end

local function position()
  f:ClearAllPoints()
  local p = S().window
  if p.point then f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0); return end
  local aux = _G.aux_frame
  if ns.Search.AuxShown() and aux then
    f:SetPoint("TOPLEFT", aux, "TOPRIGHT", 8, 0)
  elseif AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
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
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    S().window = { point = point, rel = rel, x = x, y = y }
  end)
  f:Hide()
  table.insert(UISpecialFrames, "MerchantsHandFrame")
  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -12); title:SetText("Merchant's Hand")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  f.tabs = {}
  local x = 130
  for _, name in ipairs(Window.order) do
    local p = Window.panels[name]
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(80, 22); b:SetPoint("TOPLEFT", x, -8); b:SetText(p.label)
    b:SetScript("OnClick", function() Window.Show(name) end)
    f.tabs[name] = b
    x = x + 84
    p.frame = p.build(f)
    p.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -Window.TOP)
    p.frame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    p.frame:Hide()
  end
end

-- Registers a panel: build(parent) returns its frame; refresh() redraws it when shown.
function Window.Add(name, label, buildFn, refreshFn)
  Window.panels[name] = { label = label, build = buildFn, refresh = refreshFn }
  Window.order[#Window.order + 1] = name
end

function Window.Show(name)
  if not f then build() end
  name = name or current or S().tab or Window.order[1]
  if not Window.panels[name] then name = Window.order[1] end
  current = name
  S().tab = name
  for n, p in pairs(Window.panels) do
    if n == name then p.frame:Show() else p.frame:Hide() end
    if f.tabs[n].SetEnabled then f.tabs[n]:SetEnabled(n ~= name) end
  end
  if not f:IsShown() then position(); f:Show() end
  local p = Window.panels[name]
  if p.refresh then p.refresh() end
end

function Window.Hide() if f then f:Hide() end end
function Window.IsShown(name) return f and f:IsShown() and (name == nil or name == current) or false end
function Window.Toggle(name)
  if f and f:IsShown() and (name == nil or name == current) then Window.Hide() else Window.Show(name) end
end
function Window.Frame() return f end
function Window.Current() return current end

return Window
