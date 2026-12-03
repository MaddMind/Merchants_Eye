-- Small layout helpers shared by Merchant's Eye windows. Every element gets a parent and
-- explicit anchors; widths come from the parent so nothing is placed by absolute screen offsets.
local _, ns = ...
local W = {}
ns.Widgets = W

W.PAD = 12      -- inner padding of a panel
W.LINE = 16     -- height of one text row
W.GAP = 4       -- gap between columns

-- A panel with a solid background (opacity from settings, 1 = fully solid) and a tooltip border,
-- so names and text behind it never show through.
function W.Panel(name, parent)
  local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.06, 0.06, 0.08, ns.db.settings.appearance.opacity or 1)
  f:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  return f
end

function W.Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

-- A label on the left and a value on the right, sharing one line of the parent's width.
-- Returns a row object; row:Set(label, value, r, g, b) and row:SetShown(bool). Rows are stacked
-- with W.Stack so a hidden row gives its height back.
function W.ValueRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(W.LINE)
  row.label = W.Text(row, "GameFontHighlightSmall", "LEFT")
  row.value = W.Text(row, "GameFontHighlightSmall", "RIGHT")
  -- The label keeps its full width; a long value gives way (and the game marks it with "...").
  row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.value:SetPoint("LEFT", row.label, "RIGHT", W.GAP, 0)
  function row:Set(label, value, r, g, b)
    self.label:SetText(label)
    self.value:SetText(value or "")
    self.value:SetTextColor(r or 1, g or 1, b or 1)
  end
  return row
end

-- Lays out children top to bottom inside parent at full width; hidden children take no space.
-- items: array of frames, each with a height (or .stackHeight). Returns the total height.
function W.Stack(parent, items, top, spacing)
  local y = top or 0
  spacing = spacing or 0
  for _, item in ipairs(items) do
    if item:IsShown() then
      item:ClearAllPoints()
      item:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
      item:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -y)
      y = y + (item.stackHeight or item:GetHeight()) + spacing
    end
  end
  return y
end

function W.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetText(text)
  b:SetSize(width, 22)
  b:SetScript("OnClick", onClick)
  return b
end

function W.Check(parent, text, onClick)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = W.Text(c, "GameFontHighlightSmall")
  c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
  c.label:SetText(text)
  c:SetScript("OnClick", onClick)
  return c
end

-- A vertically scrolling content area filling `parent` inside the given insets. Returns
-- scrollFrame, content; set content's height after layout and the scrollbar appears only when
-- the content is taller than the view.
function W.Scroll(parent, left, top, right, bottom)
  local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", parent, "TOPLEFT", left, -top)
  sf:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -right, bottom)
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(1, 1)
  sf:SetScrollChild(content)
  sf:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
  return sf, content
end

-- Hand-style pieces (the look of Merchant's Hand's window, so Eye's and Hand's windows match;
-- Hand/UI/Widgets.lua uses Text, Tab, EDGE and QUALITY from here) ---------------------------------

W.BG = { 0.06, 0.06, 0.08 }   -- window background
W.BOX = { 0.09, 0.09, 0.11 }  -- a box inside a window
local EDGE = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
W.EDGE = EDGE -- the backdrop of a box, a tab or a menu

-- A bordered box, a shade lighter than the window, for a list or a detail panel.
function W.Box(parent)
  local b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if b.SetBackdrop then
    b:SetBackdrop(EDGE)
    b:SetBackdropColor(W.BOX[1], W.BOX[2], W.BOX[3], 1); b:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  end
  return b
end

-- A tab: a raised label with a border on three sides, on the top edge of a window or box. The
-- selected one is gold-edged, lit, and joins the panel below it; the others are dimmed.
-- bg = the colour of the panel it sits on.
function W.Tab(parent, label, w, onClick, bg)
  bg = bg or W.BG
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, 26)
  if b.SetBackdrop then b:SetBackdrop(EDGE) end
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.label:SetPoint("CENTER", 0, -1)
  if b.SetFontString then b:SetFontString(b.label) end
  b:SetText(label)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 4, -4); b.hl:SetPoint("BOTTOMRIGHT", -4, 2)
  b.hl:SetColorTexture(1, 1, 1, 0.08)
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

-- A search box with a grey hint while empty; onChange(text) on every key.
function W.Search(parent, w, hint, onChange)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20); e:SetAutoFocus(false)
  e.hint = W.Text(e, "GameFontDisableSmall"); e.hint:SetPoint("LEFT", 2, 0); e.hint:SetText(hint or "Search")
  e:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self)
    local t = self:GetText() or ""
    self.hint:SetShown(t == "")
    if onChange then onChange(t) end
  end)
  return e
end

-- Money in a list (coin icons, copper left out from 100g) and an item's icon (nil while unknown),
-- as Eye's windows show them.
function W.Money(c) return ns.Currency.Coins(c, { compact = 100 }) end
function W.Icon(id) return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end

-- Cuts one line of text to its fontstring's width, ending it with "...", as the game does by
-- itself, so a long name is cut the same way everywhere (and the UI test sees it). A colour that
-- wraps the whole text is kept. Does nothing while the fontstring has no width yet.
function W.Fit(fs, text)
  if text ~= nil then fs:SetText(text) end
  local width = fs:GetWidth() or 0
  local function wide() return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0) end
  if width <= 0 or wide() <= width then return end
  local s = fs:GetText() or ""
  local pre, body, post = s:match("^(|c%x%x%x%x%x%x%x%x)(.-)(|r)$")
  if not pre then pre, body, post = "", s, "" end
  local chars = {}
  for ch in body:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
  local function cut(n) return pre .. (table.concat(chars, "", 1, n):gsub("%s+$", "")) .. "..." .. post end
  local lo, hi = 0, #chars
  while lo < hi do
    local mid = math.ceil((lo + hi) / 2)
    fs:SetText(cut(mid))
    if wide() <= width then lo = mid else hi = mid - 1 end
  end
  fs:SetText(cut(lo))
end

-- Item names in their quality colour.
W.QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }
function W.Quality(name, q) return "|cff" .. (W.QUALITY[q or 1] or "ffffff") .. (name or "?") .. "|r" end

-- A list in its own box: sortable column headers (click to sort, again to reverse), striped rows
-- with an item icon, the picked row lit, mouse-wheel scrolling and the item's tooltip on hover.
-- opts = { columns = { { key, label, width, justify, text = fn(row), sort = fn(row), fit = cut long text } },
--   icon = fn(row), item = fn(row) -> itemID, onClick = fn(row), selected = fn(row) -> bool,
--   sort = key, desc = bool, empty = text, rowHeight }
-- Size the returned box with anchors; call :SetRows(rows) then :Draw().
function W.Table(parent, opts)
  local t = W.Box(parent)
  local RH = opts.rowHeight or 20
  t.rowsData, t.offset, t.sortKey, t.desc = {}, 0, opts.sort, opts.desc and true or false
  t.heads, t.lines = {}, {}
  -- One column (opts.fill, else the "name" column) takes any width the box has to spare, so long
  -- item names are cut only when there really is no room.
  local fill = opts.fill
  if fill == nil then for _, c in ipairs(opts.columns) do if c.key == "name" then fill = "name" end end end
  local function place()
    local used = 28 + 10
    for _, c in ipairs(opts.columns) do used = used + c.width + 6 end
    local spare = math.max(0, math.floor(((t:GetWidth() or 0) > 0 and t:GetWidth() or used) - used))
    local x = 28
    for _, c in ipairs(opts.columns) do
      c.x, c.shown = x, c.width + (c.key == fill and spare or 0)
      x = x + c.shown + 6
    end
  end
  place()
  for _, c in ipairs(opts.columns) do
    local h = CreateFrame("Button", nil, t)
    h:SetSize(c.shown, 16); h:SetPoint("TOPLEFT", c.x, -8)
    h.text = W.Text(h, "GameFontNormalSmall", c.justify or "LEFT"); h.text:SetAllPoints()
    h:SetScript("OnClick", function() t:SortBy(c.key) end)
    t.heads[c.key] = h
  end
  t.list = CreateFrame("Frame", nil, t)
  t.list:SetPoint("TOPLEFT", 5, -26); t.list:SetPoint("BOTTOMRIGHT", -5, 22)
  t.list:EnableMouseWheel(true)
  t.list:SetScript("OnMouseWheel", function(_, d) t.offset = math.max(0, t.offset - d * 3); t:Draw() end)
  t.empty = W.Text(t.list, "GameFontDisable", "CENTER"); t.empty:SetPoint("TOP", 0, -60)
  t.range = W.Text(t, nil, "RIGHT"); t.range:SetPoint("BOTTOMRIGHT", -10, 6)

  local function line(i)
    local b = t.lines[i]
    if b then return b end
    b = CreateFrame("Button", nil, t.list)
    b:SetHeight(RH)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * RH); b:SetPoint("TOPRIGHT", 0, -(i - 1) * RH)
    b.stripe = b:CreateTexture(nil, "BACKGROUND"); b.stripe:SetAllPoints(); b.stripe:SetColorTexture(1, 1, 1, 0.03)
    b.hl = b:CreateTexture(nil, "BORDER"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.82, 0, 0.18); b.hl:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(1, 1, 1, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(RH - 2, RH - 2); b.icon:SetPoint("LEFT", 2, 0)
    b.cells = {}
    for _, c in ipairs(opts.columns) do
      local fs = W.Text(b, nil, c.justify or "LEFT"); fs:SetPoint("LEFT", c.x - 5, 0); fs:SetWidth(c.shown)
      b.cells[c.key] = fs
    end
    b:SetScript("OnClick", function(self) if self.row and opts.onClick then opts.onClick(self.row) end end)
    b:SetScript("OnEnter", function(self)
      local id = self.row and opts.item and opts.item(self.row)
      if id and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(id); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    t.lines[i] = b
    return b
  end

  function t:Visible()
    local h = self.list:GetHeight() or 0
    return math.max(1, math.floor((h > 0 and h or 300) / RH))
  end
  function t:SortBy(key)
    if self.sortKey == key then self.desc = not self.desc else self.sortKey, self.desc = key, false end
    self:Draw()
  end
  function t:SetRows(rows) self.rowsData = rows or {}; self:Draw() end
  function t:SetEmpty(text) self.emptyText = text end
  function t:Sorted()
    local rows = {}
    for i, r in ipairs(self.rowsData) do rows[i] = r end
    local col
    for _, c in ipairs(opts.columns) do if c.key == self.sortKey then col = c end end
    local key = col and (col.sort or col.text)
    if key then
      local desc = self.desc
      table.sort(rows, function(a, b)
        local x, y = key(a), key(b)
        if type(x) ~= type(y) then x, y = tostring(x), tostring(y) end
        if x ~= y then if desc then return x > y end return x < y end
        return false
      end)
    end
    return rows
  end
  function t:Draw()
    local rows = self:Sorted()
    local n = self:Visible()
    self.offset = math.max(0, math.min(self.offset, math.max(0, #rows - n)))
    for i = 1, n do
      local b, r = line(i), rows[i + self.offset]
      b.row = r
      if r then
        b.icon:SetTexture(opts.icon and opts.icon(r) or nil)
        for _, c in ipairs(opts.columns) do
          local fs = b.cells[c.key]
          fs:SetText(c.text and c.text(r) or "")
          if c.fit then W.Fit(fs) end
        end
        b.hl:SetShown(opts.selected and opts.selected(r) and true or false)
        b.stripe:SetShown(i % 2 == 0)
        b:Show()
      else b:Hide() end
    end
    for i = n + 1, #self.lines do self.lines[i]:Hide() end
    for _, c in ipairs(opts.columns) do
      local h = self.heads[c.key]
      h.text:SetText(c.label .. (c.key == self.sortKey and (self.desc and " v" or " ^") or ""))
    end
    self.empty:SetText(#rows == 0 and (self.emptyText or opts.empty or "Nothing here") or "")
    self.range:SetText(#rows > n and string.format("%d-%d of %d", self.offset + 1, math.min(self.offset + n, #rows), #rows) or "")
    return rows
  end
  -- Re-spread the columns when the box gets its size.
  function t:Layout()
    place()
    for _, c in ipairs(opts.columns) do
      local h = self.heads[c.key]
      h:SetWidth(c.shown); h:ClearAllPoints(); h:SetPoint("TOPLEFT", c.x, -8)
      for _, b in ipairs(self.lines) do
        local fs = b.cells[c.key]
        fs:ClearAllPoints(); fs:SetPoint("LEFT", c.x - 5, 0); fs:SetWidth(c.shown)
      end
    end
  end
  t:SetScript("OnSizeChanged", function(self) self:Layout(); self:Draw() end)
  return t
end

-- A row of tabs on a box's top edge, each as wide as its label (at least minWidth). defs =
-- { {key, label}, ... }; onPick(key). Returns a table with :Select(key), :Label(key, text) and
-- :SetSearch(editBox), which keeps a search box at the box's top right, or just above that
-- corner when the tabs need the room.
local TAB_PAD = 20
function W.BoxTabs(box, defs, minWidth, onPick)
  local tabs = { byKey = {}, order = {} }
  for _, d in ipairs(defs) do
    local b = W.Tab(box, d[2], minWidth, function() onPick(d[1]) end, W.BOX)
    tabs.byKey[d[1]] = b
    tabs.order[#tabs.order + 1] = b
  end
  function tabs:Layout()
    local x = 6
    for _, b in ipairs(self.order) do
      local w = math.max(minWidth, math.ceil((b.label.GetStringWidth and b.label:GetStringWidth() or 0) + TAB_PAD))
      b:SetWidth(w); b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", box, "TOPLEFT", x, -3)
      x = x + w + 2
    end
    self.right = x
    local e = self.search
    if e then
      local room = (box:GetWidth() or 0) - x - 8
      e:ClearAllPoints()
      if room >= (e:GetWidth() or 0) then e:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -4, 4)
      else e:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -4, 30) end
    end
  end
  function tabs:Select(key) for k, b in pairs(self.byKey) do b:SetSelected(k == key) end end
  function tabs:Label(key, text) local b = self.byKey[key]; if b then b:SetText(text); self:Layout() end end
  function tabs:SetSearch(e) self.search = e; self:Layout() end
  tabs:Layout()
  return tabs
end

return W
