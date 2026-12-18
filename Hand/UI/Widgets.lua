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

-- The mark before a menu row: a gold + when ticked, a red - when left out (excluded = true).
function W.MenuMark(it)
  if it.excluded then return "|cffff5555-|r " end
  return it.checked and (CW.Hex("gold") .. "+|r ") or "   "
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
    r.text:SetText(W.MenuMark(it) .. it.text)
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
--   width, items = function() -> { {text, value, checked, excluded} }, onPick(value, item),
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
      r.text:SetText(W.MenuMark(it) .. it.text)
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

-- The picked item's heading, shared by the Sell and Search & Buy tabs: a 36 px icon at (x, y) of
-- parent, the name beside it (large when it fits nameW) and one line under it. The line can carry a
-- hover tip (h:Set's tipTitle, tip). h:Set(icon, name, sub, tipTitle, tip).
function W.ItemHeader(parent, x, y, nameW)
  local h = {}
  h.icon = parent:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(36, 36); h.icon:SetPoint("TOPLEFT", x, y)
  h.name = W.Text(parent, "GameFontNormalLarge"); h.name:SetPoint("TOPLEFT", x + 42, y - 2); h.name:SetWidth(nameW)
  h.sub = W.Text(parent); h.sub:SetPoint("TOPLEFT", h.name, "BOTTOMLEFT", 0, -4); h.sub:SetWidth(nameW)
  if h.sub.SetWordWrap then h.sub:SetWordWrap(false) end
  h.subHit = CreateFrame("Frame", nil, parent)
  h.subHit:SetPoint("TOPLEFT", h.sub, "TOPLEFT", 0, 2); h.subHit:SetPoint("BOTTOMRIGHT", h.sub, "BOTTOMRIGHT", 0, -2)
  h.subHit.tipAnchor = "ANCHOR_BOTTOM"
  CW.Tip(h.subHit)
  function h:Set(icon, name, sub, tipTitle, tip)
    self.icon:SetTexture(icon)
    W.FitText(self.name, name or "", nameW)
    self.sub:SetText(sub or "")
    self.subHit.tipTitle, self.subHit.tip = tipTitle, tip
  end
  return h
end

-- The listing ladder, shared by the Sell and Search & Buy tabs: the auctions of one item, cheapest
-- first, a row per price. cols = { {label, x, width, justify, tip} } (x from parent's left);
-- o = { x, y (first row's top), headY, w (row width), rows, rowH, onClick(row) }. Returns the rows
-- (Buttons with .cells[k], .hl for marking a row, and whatever the tab stores on them).
function W.Ladder(parent, cols, o)
  local rows = {}
  rows.heads = {}
  for k, c in ipairs(cols) do
    local hd = CreateFrame("Frame", nil, parent)
    hd:SetPoint("TOPLEFT", c[2], o.headY); hd:SetSize(c[3], 14)
    hd.text = W.Text(hd, "GameFontNormalSmall", c[4]); hd.text:SetAllPoints(); hd.text:SetText(c[1])
    if c[5] then hd.tipAnchor = "ANCHOR_TOP"; CW.Tip(hd, c[1], c[5]) end
    rows.heads[k] = hd
  end
  for i = 1, o.rows do
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(o.w, o.rowH); b:SetPoint("TOPLEFT", o.x, o.y - (i - 1) * o.rowH)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("pick")); b.hl:SetAlpha(0.45); b.hl:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(CW.C("rowHover"))
    b.cells = {}
    for k, c in ipairs(cols) do
      local t = W.Text(b, nil, c[4]); t:SetPoint("LEFT", c[2] - o.x, 0); t:SetWidth(c[3]); b.cells[k] = t
    end
    if o.onClick then b:SetScript("OnClick", function(self) o.onClick(self) end) end
    b:Hide()
    rows[i] = b
  end
  return rows
end

-- A clickable column title that sorts a list (Search & Buy's results, Sell's bags). onClick runs on
-- a click; b:SetActive(on) brightens the title the list is sorted by. tip: what the column holds.
function W.SortHeader(parent, label, w, x, y, justify, tip, onClick)
  local b = CreateFrame("Button", nil, parent)
  if tip then CW.Tip(b, label, tip .. "|n|cff9d9d9dClick to sort; again to reverse.|r"); b.tipAnchor = "ANCHOR_TOP" end
  b:SetSize(w, 16); b:SetPoint("TOPLEFT", x, y or 0)
  b.text = W.Text(b, "GameFontNormalSmall", justify); b.text:SetAllPoints(); b.text:SetText(label)
  b:SetScript("OnClick", function() onClick() end)
  -- the same sort arrow as Eye's tables (W.Table): beside the title, flipped when reversed
  b.arrow = b:CreateTexture(nil, "OVERLAY"); b.arrow:SetTexture(CW.MEDIA .. "arrow"); b.arrow:SetSize(10, 10)
  b.arrow:SetVertexColor(CW.C("arrow")); b.arrow:Hide()
  function b:SetActive(on, desc)
    self.arrow:SetShown(on and true or false)
    if not on then return end
    local tw = math.min(self.text:GetStringWidth() or 0, w)
    self.arrow:ClearAllPoints()
    if justify == "RIGHT" then self.arrow:SetPoint("RIGHT", self, "RIGHT", -tw - 3, 0)
    else self.arrow:SetPoint("LEFT", self, "LEFT", tw + 3, 0) end
    if desc then self.arrow:SetTexCoord(0, 1, 1, 0) else self.arrow:SetTexCoord(0, 1, 0, 1) end
  end
  return b
end

-- "Sells about 7,100 a day": the market's sales pace in words (RowFormat.Pace), or nil.
function W.PaceText(perDay)
  local p = ns.RowFormat.Pace(perDay)
  if p == "under 1" then return "Sells under 1 a day" end
  return p and ("Sells about " .. p .. " a day") or nil
end

-- How old a market quote is, quietly: "market 8 min ago" (Freshness.Age), or nil.
function W.FreshText(q)
  if not (q and q.updated) then return nil end
  return "|cff9d9d9dmarket " .. ns.Freshness.Age(q.updated, time()) .. "|r"
end

return W
