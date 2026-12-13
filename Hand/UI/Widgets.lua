-- Small widgets shared by the panels: text, buttons, edit boxes and our own dropdown menu (a
-- button that opens a list below it; one menu open at a time).
local _, ns = ...
local W = {}
ns.HandWidgets = W

W.Text = ns.Widgets.Text -- the same as Eye's (Core/UI/Widgets.lua)

local CW = ns.Widgets

-- A button in Eye's style (Core/UI/Widgets.lua) whose label always fits: a label too wide for it
-- (a count added, a client with a bigger font) is cut to the button with "..." instead of
-- spilling over the next button.
local function fit(b, w)
  local fs = b.GetFontString and b:GetFontString()
  if not (fs and fs.GetStringWidth and fs.SetWidth) then return end
  fs:SetWidth(w - 8) -- the game trims a longer label with "..."
  local sw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
  b.cut = sw > w - 12
end

function W.Button(parent, label, w, onClick)
  local b = CW.Button(parent, label, w, onClick)
  local setText = b.SetText
  function b:SetText(t) setText(self, t); fit(self, w) end
  b:SetText(label)
  return b
end

W.Edit = CW.Edit -- Eye's skinned text box

-- Sets a heading that has to fit a fixed width: the large font when it fits on one line, else
-- the normal one, else the small font on up to two lines (cut off with "..." after that).
local FIT_FONTS = { "GameFontNormalLarge", "GameFontNormal" }
function W.FitText(fs, text, width)
  fs:SetText(text)
  if fs.SetMaxLines then fs:SetMaxLines(1) end
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  for _, font in ipairs(FIT_FONTS) do
    fs:SetFontObject(font)
    local sw = fs.GetStringWidth and fs:GetStringWidth()
    if type(sw) ~= "number" or sw <= width then return font end
  end
  fs:SetFontObject("GameFontNormalSmall")
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  if fs.SetMaxLines then fs:SetMaxLines(2) end
  return "GameFontNormalSmall"
end

-- The panels' box: Eye's rounded box. With x, y it is placed at TOPLEFT of parent.
W.BOX_COLOR = CW.BOX
function W.Box(parent, x, y, w, h)
  local b = CW.Box(parent)
  if x then b:SetPoint("TOPLEFT", x, y) end
  if w then b:SetSize(w, h) end
  return b
end

local menu, menuOwner, catcher
local MENU_ROW = 16

local function closeMenu()
  if menu then menu:Hide() end
  if catcher then catcher:Hide() end
  menuOwner = nil
end
W.CloseMenu = closeMenu

local function menuFrame()
  if menu then return menu end
  menu = CreateFrame("Frame", "MerchantsHandMenu", UIParent)
  menu:SetFrameStrata("DIALOG")
  CW.Skin(menu, CW.BOX, CW.FRAME_C)
  menu:EnableMouse(true)
  menu.rows = {}
  menu:Hide()
  -- A clear frame over the whole screen, just under the menu: a click anywhere else closes it.
  catcher = CreateFrame("Button", "MerchantsHandMenuCatcher", UIParent)
  catcher:SetFrameStrata("DIALOG")
  catcher:SetAllPoints(UIParent)
  catcher:EnableMouse(true)
  catcher:RegisterForClicks("AnyUp")
  catcher:SetScript("OnClick", closeMenu)
  catcher:Hide()
  menu:SetFrameLevel((catcher:GetFrameLevel() or 1) + 10)
  menu:SetScript("OnHide", function() if catcher then catcher:Hide() end; menuOwner = nil end)
  -- Closes when the dropdown it belongs to is no longer on screen (window closed, tab changed).
  menu:SetScript("OnUpdate", function(self)
    if not (menuOwner and menuOwner:IsVisible()) then closeMenu() end
  end)
  table.insert(UISpecialFrames, "MerchantsHandMenu")
  return menu
end

-- A menu of choices under (or beside) anchor: items = { {text, value, checked} }, onPick(value, item).
-- Closes on a pick or a click anywhere else.
function W.OpenMenu(anchor, items, onPick, width)
  local m = menuFrame()
  menuOwner = anchor
  for i, it in ipairs(items) do
    local r = m.rows[i]
    if not r then
      r = CreateFrame("Button", nil, m)
      r:SetHeight(MENU_ROW)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(CW.C("rowHover"))
      r.text = W.Text(r); r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
      m.rows[i] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
    r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -4, -4 - (i - 1) * MENU_ROW)
    r.text:SetText((it.checked and (CW.Hex("gold") .. "+|r ") or "   ") .. it.text)
    r:SetScript("OnClick", function() closeMenu(); onPick(it.value, it) end)
    r:Show()
  end
  for i = #items + 1, #m.rows do m.rows[i]:Hide() end
  m:SetSize(width or 150, 8 + #items * MENU_ROW)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  catcher:Show()
  m:Show()
  return m
end

-- A dropdown. opts = {
--   width, items = function() -> { {text, value, checked} }, onPick(value, item),
--   multi = true keeps the menu open so several can be ticked, label = function() -> button text }
function W.Dropdown(parent, opts)
  local b = CW.Button(parent, "", opts.width or 110)
  -- Long choices are cut to the button ("Shadow Spell Da...") instead of spilling out.
  function b:Refresh()
    self:SetText((opts.label and opts.label()) or "")
    local fs = self.GetFontString and self:GetFontString()
    if fs then
      fs:SetWidth((opts.width or 110) - 16)
      if fs.SetWordWrap then fs:SetWordWrap(false) end
    end
  end
  b:SetScript("OnClick", function(self)
    if menuOwner == self then closeMenu(); return end
    local m = menuFrame()
    menuOwner = self
    local items = opts.items()
    local w = math.max(opts.width or 110, opts.menuWidth or 0)
    for i, it in ipairs(items) do
      local r = m.rows[i]
      if not r then
        r = CreateFrame("Button", nil, m)
        r:SetHeight(MENU_ROW)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(CW.C("rowHover"))
        r.text = W.Text(r); r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
        m.rows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
      r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -4, -4 - (i - 1) * MENU_ROW)
      r.text:SetText((it.checked and (CW.Hex("gold") .. "+|r ") or "   ") .. it.text)
      r:SetScript("OnClick", function()
        opts.onPick(it.value, it)
        self:Refresh()
        if opts.multi then
          menuOwner = nil
          self:GetScript("OnClick")(self) -- redraw with the new ticks; stays open
        else
          closeMenu()
        end
      end)
      r:Show()
    end
    for i = #items + 1, #m.rows do m.rows[i]:Hide() end
    m:SetSize(w, 8 + #items * MENU_ROW)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
    catcher:Show()
    m:Show()
  end)
  b:Refresh()
  return b
end

-- A checkbox with a label to its right.
function W.Check(parent, labelText, get, set)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = W.Text(parent); c.label:SetPoint("LEFT", c, "RIGHT", 2, 0); c.label:SetText(labelText)
  function c:Refresh() self:SetChecked(get() and true or false) end
  c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  c:Refresh()
  return c
end

-- A tab on the top edge of a window or box: the same as Eye's (Core/UI/Widgets.lua).
W.Tab = ns.Widgets.Tab

-- Lights a button (a warm plate, bright label) when on: a toggle that is on, the picked one of a
-- row of choices.
function W.SetLit(b, on, label)
  if not b.lit then
    b.lit = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.lit:SetPoint("TOPLEFT", 2, -2); b.lit:SetPoint("BOTTOMRIGHT", -2, 2); b.lit:SetColorTexture(CW.C("pick"))
  end
  b.lit:SetShown(on and true or false)
  b:SetText(on and (CW.Hex("tabOnText") .. label .. "|r") or label)
end

-- A toggle button: lit when on.
function W.Toggle(parent, label, w, get, set)
  local b = CW.Button(parent, label, w)
  function b:Refresh() W.SetLit(self, get(), label) end
  b:SetScript("OnClick", function(self) set(not get()); self:Refresh() end)
  b:Refresh()
  return b
end

return W
