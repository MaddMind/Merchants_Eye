-- Small widgets shared by the panels: text, buttons, edit boxes and our own dropdown menu (a
-- button that opens a list below it; one menu open at a time).
local _, ns = ...
local W = {}
ns.HandWidgets = W

function W.Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

-- A button whose label always fits: a label too wide for it (a count added, a client with a
-- bigger font) drops to the small font instead of spilling over the next button.
local function setFont(b, small)
  b.smallFont = small
  b:SetNormalFontObject(small and "GameFontNormalSmall" or "GameFontNormal")
  if b.SetHighlightFontObject then b:SetHighlightFontObject(small and "GameFontHighlightSmall" or "GameFontHighlight") end
  if b.SetDisabledFontObject then b:SetDisabledFontObject(small and "GameFontDisableSmall" or "GameFontDisable") end
end
local function fit(b, w)
  local fs = b.GetFontString and b:GetFontString()
  if not (fs and fs.GetStringWidth and b.SetNormalFontObject) then return end
  if b.smallFont then setFont(b, false) end -- measure at the normal size
  if fs.SetWidth then fs:SetWidth(0) end
  if fs:GetStringWidth() > w - 14 then
    setFont(b, true)
    if fs.SetWidth then fs:SetWidth(w - 8) end -- still too wide: the game trims it with "..."
  end
end

function W.Button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  local setText = b.SetText
  function b:SetText(t) setText(self, t); fit(self, w) end
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

function W.Edit(parent, w, numeric)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20); e:SetAutoFocus(false)
  if numeric then e:SetNumeric(true) end
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return e
end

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

-- The panels' bordered box (dark, grey edge). With x, y it is placed at TOPLEFT of parent.
W.BOX_COLOR = { 0.09, 0.09, 0.11 }
function W.Box(parent, x, y, w, h)
  local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if x then b:SetPoint("TOPLEFT", x, y) end
  if w then b:SetSize(w, h) end
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    local c = W.BOX_COLOR
    b:SetBackdropColor(c[1], c[2], c[3], 1); b:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  end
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
  menu = CreateFrame("Frame", "MerchantsHandMenu", UIParent, "BackdropTemplate")
  menu:SetFrameStrata("DIALOG")
  menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  menu:SetBackdropColor(0.1, 0.1, 0.12, 1)
  menu:SetBackdropBorderColor(0.5, 0.5, 0.55, 1)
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
      r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.15)
      r.text = W.Text(r); r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
      m.rows[i] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
    r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -4, -4 - (i - 1) * MENU_ROW)
    r.text:SetText((it.checked and "|cff55ff55+|r " or "   ") .. it.text)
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
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(opts.width or 110, 22)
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
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.15)
        r.text = W.Text(r); r.text:SetPoint("LEFT", 6, 0); r.text:SetPoint("RIGHT", -6, 0)
        m.rows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4 - (i - 1) * MENU_ROW)
      r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -4, -4 - (i - 1) * MENU_ROW)
      r.text:SetText((it.checked and "|cff55ff55+|r " or "   ") .. it.text)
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

-- A tab: a raised label with a border on three sides. The selected one is lit and joins the
-- panel below it (its bottom edge is covered with the panel colour). bg = the panel's colour.
local BORDER = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
function W.Tab(parent, label, w, onClick, bg)
  bg = bg or { 0.06, 0.06, 0.08 }
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, 26)
  if b.SetBackdrop then b:SetBackdrop(BORDER) end
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.label:SetPoint("CENTER", 0, -1)
  if b.SetFontString then b:SetFontString(b.label) end
  b:SetText(label)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 4, -4); b.hl:SetPoint("BOTTOMRIGHT", -4, 2)
  b.hl:SetColorTexture(1, 1, 1, 0.08)
  -- Covers the tab's own bottom edge and the panel's border under it, so the tab joins the panel.
  b.join = b:CreateTexture(nil, "OVERLAY")
  b.join:SetPoint("BOTTOMLEFT", 3, -4); b.join:SetPoint("BOTTOMRIGHT", -3, -4); b.join:SetHeight(8)
  b.join:SetColorTexture(bg[1], bg[2], bg[3], 1)
  b:SetScript("OnClick", onClick)
  function b:SetSelected(on)
    self.selected = on and true or false
    if self.SetBackdropColor then
      if on then
        self:SetBackdropColor(bg[1], bg[2], bg[3], 1); self:SetBackdropBorderColor(0.8, 0.65, 0.3, 1)
      else
        self:SetBackdropColor(0.13, 0.13, 0.15, 1); self:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
      end
    end
    if on then self.label:SetTextColor(1, 0.82, 0) else self.label:SetTextColor(0.7, 0.7, 0.7) end
    self.join:SetShown(self.selected)
  end
  b:SetSelected(false)
  return b
end

-- A toggle button: lit when on.
function W.Toggle(parent, label, w, get, set)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22)
  function b:Refresh() self:SetText(get() and ("|cff55ff55" .. label .. "|r") or label) end
  b:SetScript("OnClick", function(self) set(not get()); self:Refresh() end)
  b:Refresh()
  return b
end

return W
