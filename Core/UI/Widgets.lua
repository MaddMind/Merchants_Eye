-- Small layout helpers shared by Merchant's Eye windows. Every element gets a parent and
-- explicit anchors; widths come from the parent so nothing is placed by absolute screen offsets.
local _, ns = ...
local W = {}
ns.Widgets = W

W.PAD = 12      -- inner padding of a panel
W.LINE = 16     -- height of one text row
W.GAP = 4       -- gap between columns

-- Merchant's Eye's own look (art in Media/UI, painted by Tools/art/make_art.py): warm dark
-- panels with thin rounded gold-brown edges, gold headings and soft fades. ------------------------
W.MEDIA = "Interface\\AddOns\\MerchantsEye\\Media\\UI\\"
W.ICON_ROUND = "Interface\\AddOns\\MerchantsEye\\Media\\IconRound" -- the round emblem (header, minimap)

-- Themes (Settings > Appearance > Theme, after /reload): every colour Eye's and Hand's windows
-- draw with comes from the active one, W.T, so a window never picks its own. Each entry is
-- { r, g, b [, a] }. "lantern" (Lantern Market, the default) is the warm dark look with gold
-- edges and the painted banner; "slate" (Night Slate, the dark mode) is flat charcoal with thin
-- grey edges and one amber accent.
local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end
W.THEMES = {
  lantern = {
    label = "Lantern Market", banner = true,
    bg = { 0.067, 0.059, 0.051 },        -- window background
    box = { 0.098, 0.087, 0.075 },       -- a box inside a window
    edge = { 0.36, 0.29, 0.19 },         -- a box's edge
    frame = { 0.62, 0.48, 0.26 },        -- a window's edge
    gold = { 1, 0.82, 0.38 },            -- headings, column titles, the picked tab's text
    tan = { 0.74, 0.67, 0.55 },          -- quiet labels
    shine = { 1, 0.78, 0.4, 0.05 },      -- the soft light along a window's top
    tabOff = { 0.085, 0.077, 0.066 }, tabOffEdge = { 0.36, 0.28, 0.16 },
    tabOn = { 0.21, 0.15, 0.08 }, tabOnEdge = { 0.95, 0.76, 0.38 }, tabOnText = { 1, 0.86, 0.45 },
    tabShine = { 1, 0.78, 0.35, 0.22 }, tabGlow = { 1, 0.8, 0.4, 0.9 }, tabHover = { 1, 0.85, 0.5, 0.07 },
    button = { 0.16, 0.115, 0.065 }, buttonEdge = { 0.7, 0.54, 0.28 }, buttonEdgeOff = { 0.35, 0.3, 0.24 },
    buttonShine = { 1, 0.82, 0.45, 0.14 }, hover = { 1, 0.85, 0.5, 0.12 },
    iconButton = { 0.13, 0.1, 0.065, 0.92 }, iconEdge = { 0.75, 0.58, 0.3 }, glyph = { 1, 0.82, 0.42 },
    rule = { 0.85, 0.62, 0.25, 0.7 }, divider = { 0.8, 0.6, 0.3, 0.55 },
    card = { 0.12, 0.105, 0.088 }, cardEdge = { 0.42, 0.33, 0.2 }, cardShine = { 1, 0.8, 0.45, 0.06 },
    ring = { 0.8, 0.62, 0.3 }, cardHover = { 1, 0.85, 0.5, 0.05 },
    input = { 0.04, 0.035, 0.03 }, inputEdge = { 0.42, 0.33, 0.2 }, inputFocus = { 0.9, 0.72, 0.38 },
    glass = { 0.85, 0.7, 0.45 },
    arrow = { 1, 0.82, 0.4 }, headHover = { 1, 0.85, 0.5, 0.06 },
    track = { 1, 0.9, 0.7, 0.06 }, thumb = { 0.85, 0.66, 0.32, 0.75 }, thumbHover = { 1, 0.9, 0.6, 0.3 },
    stripe = { 1, 0.9, 0.75, 0.035 }, pick = { 1, 0.75, 0.3, 0.3 }, pickBar = { 1, 0.8, 0.35 },
    rowHover = { 1, 0.88, 0.6, 0.07 },
    title = { 1, 0.84, 0.45 }, titleFont = "GameFontNormalHuge", subtitle = { 0.85, 0.72, 0.5 },
    emblemGlow = { 1, 0.7, 0.3, 0.55 }, band = { 1, 0.82, 0, 0.07 }, chartGrid = { 1, 1, 1, 0.12 },
  },
  slate = {
    label = "Night Slate (dark mode)", banner = false,
    bg = hex("14171c"), box = hex("191d23"), edge = hex("2a3039"), frame = hex("343b46"),
    gold = hex("e8a33d"), tan = hex("8a93a1"),
    shine = { 1, 1, 1, 0 },
    tabOff = hex("14171c"), tabOffEdge = hex("2a3039"),
    tabOn = hex("191d23"), tabOnEdge = hex("343b46"), tabOnText = hex("f1f3f6"),
    tabShine = { 1, 1, 1, 0 }, tabGlow = hex("e8a33d", 1), tabHover = { 1, 1, 1, 0.05 },
    button = hex("222831"), buttonEdge = hex("343b46"), buttonEdgeOff = hex("2a3039"),
    buttonShine = { 1, 1, 1, 0 }, hover = { 1, 1, 1, 0.07 },
    iconButton = hex("222831"), iconEdge = hex("343b46"), glyph = hex("dfe3ea"),
    rule = hex("2a3039", 1), divider = hex("343b46", 1),
    card = hex("1d2229"), cardEdge = hex("2a3039"), cardShine = { 1, 1, 1, 0 },
    ring = hex("343b46"), cardHover = { 1, 1, 1, 0.04 },
    input = hex("101318"), inputEdge = hex("343b46"), inputFocus = hex("e8a33d"),
    glass = hex("8a93a1"),
    arrow = hex("e8a33d"), headHover = { 1, 1, 1, 0.05 },
    track = { 1, 1, 1, 0.05 }, thumb = hex("4a525e", 0.9), thumbHover = { 1, 1, 1, 0.2 },
    stripe = { 1, 1, 1, 0.025 }, pick = hex("e8a33d", 0.2), pickBar = hex("e8a33d"),
    rowHover = { 1, 1, 1, 0.05 },
    title = hex("f1f3f6"), titleFont = "GameFontHighlightLarge", subtitle = hex("8a93a1"),
    emblemGlow = { 1, 1, 1, 0 }, band = hex("e8a33d", 0.07), chartGrid = { 1, 1, 1, 0.08 },
  },
}
W.THEME_ORDER = { "lantern", "slate" }

-- r, g, b, a of the active theme's colour `role` (a overrides its alpha when given).
function W.C(role, a)
  local c = W.T[role]
  return c[1], c[2], c[3], a or c[4] or 1
end

-- The colour code ("|cffRRGGBB") of the active theme's colour `role`, for coloured text.
function W.Hex(role)
  local c = W.T[role]
  local function byte(v) return math.floor(v * 255 + 0.5) end
  return string.format("|cff%02x%02x%02x", byte(c[1]), byte(c[2]), byte(c[3]))
end

-- Makes `name` the active theme (unknown names fall back to the default). Windows are built
-- with it, so a change shows after /reload. W.BG, W.BOX, W.EDGE_C, W.FRAME_C, W.GOLD and W.TAN
-- name its main colours for the windows that tint their own pieces.
function W.UseTheme(name)
  W.theme = W.THEMES[name] and name or "lantern"
  W.T = W.THEMES[W.theme]
  W.BG, W.BOX, W.EDGE_C, W.FRAME_C, W.GOLD, W.TAN = W.T.bg, W.T.box, W.T.edge, W.T.frame, W.T.gold, W.T.tan
end
W.UseTheme("lantern")

-- Nine textures that draw `file` (a square with `corner`-pixel corners in a `size`-pixel file)
-- around `owner`'s edges at any size. openBottom leaves the bottom row out (a tab's plate).
-- Returns a set with :SetColor(r, g, b, a) and :SetShown(on).
function W.Nine(owner, file, size, corner, layer, sub, out, openBottom)
  out = out or 0
  local u = corner / size
  local set = { pieces = {} }
  local spec = { -- point, x sign, y sign, u0, u1, v0, v1
    { "TOPLEFT", 0, u, 0, u }, { "TOP", u, 1 - u, 0, u }, { "TOPRIGHT", 1 - u, 1, 0, u },
    { "LEFT", 0, u, u, 1 - u }, { "CENTER", u, 1 - u, u, 1 - u }, { "RIGHT", 1 - u, 1, u, 1 - u },
    { "BOTTOMLEFT", 0, u, 1 - u, 1 }, { "BOTTOM", u, 1 - u, 1 - u, 1 }, { "BOTTOMRIGHT", 1 - u, 1, 1 - u, 1 },
  }
  local t = {}
  for i, p in ipairs(spec) do
    local tex = owner:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    tex:SetTexture(file)
    tex:SetTexCoord(p[2], p[3], p[4], p[5])
    t[i] = tex
    set.pieces[i] = tex
  end
  local c = corner
  local bottom = openBottom and 0 or c
  t[1]:SetPoint("TOPLEFT", owner, "TOPLEFT", -out, out); t[1]:SetSize(c, c)
  t[3]:SetPoint("TOPRIGHT", owner, "TOPRIGHT", out, out); t[3]:SetSize(c, c)
  t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT"); t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
  if openBottom then
    for _, i in ipairs({ 7, 8, 9 }) do t[i]:Hide() end
    t[4]:SetPoint("TOPLEFT", t[1], "BOTTOMLEFT"); t[4]:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -out, 0); t[4]:SetWidth(c)
    t[6]:SetPoint("TOPRIGHT", t[3], "BOTTOMRIGHT"); t[6]:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", out, 0); t[6]:SetWidth(c)
  else
    t[7]:SetPoint("BOTTOMLEFT", owner, "BOTTOMLEFT", -out, -out); t[7]:SetSize(c, c)
    t[9]:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", out, -out); t[9]:SetSize(c, c)
    t[8]:SetPoint("TOPLEFT", t[7], "TOPRIGHT"); t[8]:SetPoint("BOTTOMRIGHT", t[9], "BOTTOMLEFT")
    t[4]:SetPoint("TOPLEFT", t[1], "BOTTOMLEFT"); t[4]:SetPoint("BOTTOMRIGHT", t[7], "TOPRIGHT")
    t[6]:SetPoint("TOPLEFT", t[3], "BOTTOMLEFT"); t[6]:SetPoint("BOTTOMRIGHT", t[9], "TOPRIGHT")
  end
  t[5]:SetPoint("TOPLEFT", t[1], "BOTTOMRIGHT"); t[5]:SetPoint("BOTTOMRIGHT", openBottom and t[6] or t[9], openBottom and "BOTTOMLEFT" or "TOPLEFT")
  set.open = openBottom and true or false
  function set:SetColor(r, g, b, a) for _, x in ipairs(self.pieces) do x:SetVertexColor(r, g, b, a or 1) end end
  function set:SetShown(on)
    for i, x in ipairs(self.pieces) do x:SetShown(on and not (self.open and i >= 7)) end
  end
  return set
end

-- Gives a frame a rounded background and edge, with SetBackdropColor and
-- SetBackdropBorderColor working on them as on a backdrop (so callers that dim or tint a
-- backdrop keep working). Marks it .eyeSkin, which the UI test reads as a box.
function W.Skin(f, bg, edge, openBottom)
  f.eyeSkin = true
  f.skinFill = W.Nine(f, W.MEDIA .. "fill", 32, 8, "BACKGROUND", -6, 0, openBottom)
  f.skinEdge = W.Nine(f, W.MEDIA .. "edge", 32, 8, "BORDER", -6, 0, openBottom)
  function f:SetBackdropColor(r, g, b, a) self.skinFill:SetColor(r, g, b, a) end
  function f:SetBackdropBorderColor(r, g, b, a) self.skinEdge:SetColor(r, g, b, a) end
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
  f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
  return f
end

-- A texture of the fade (opaque at `from`, clear at the other end) or the centre line.
function W.FadeTex(parent, layer, kind, dir)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(W.MEDIA .. (kind or "fade"))
  if dir == "right" then t:SetTexCoord(1, 0, 0, 1)                       -- clear on the left
  elseif dir == "down" then t:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)        -- opaque at the top
  elseif dir == "up" then t:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1) end     -- opaque at the bottom
  return t
end

-- A window: the warm dark background (opacity from settings) with a gold-brown rounded edge and
-- a faint warm shine along the top.
function W.Panel(name, parent)
  local f = CreateFrame("Frame", name, parent)
  local c = W.BG
  W.Skin(f, { c[1], c[2], c[3], ns.db.settings.appearance.opacity or 1 }, W.FRAME_C)
  f.shine = W.FadeTex(f, "BACKGROUND", "fade", "down")
  f.shine:SetPoint("TOPLEFT", 3, -3); f.shine:SetPoint("TOPRIGHT", -3, -3); f.shine:SetHeight(60)
  f.shine:SetVertexColor(W.C("shine"))
  return f
end

-- Every Eye and Hand window is made here, so they all stack the same way: one layer for all of
-- them, toplevel (a click or a drag brings the whole window, lists and all, above the others),
-- raised when it opens and at no other time (never on a refresh), movable by dragging, kept on
-- screen, closed by Escape. The window you last opened, clicked or moved is on top; no window
-- keeps itself above the others. Two open windows never draw through each other. Only a question
-- that waits for an answer (opts.dialog: the one-time choices, the buy confirmation, the copy box)
-- sits on the layer above. Never make a window with W.Panel on UIParent or set its strata
-- yourself: the UI test fails on it.
-- opts = { width, height, dialog, point = { ... } (default the screen's centre), onDragStop = fn(f),
--   escape = false (Escape leaves it open), clampInsets = { l, r, t, b } }
-- Where you drag a window is remembered across reloads (settings.appearance.windows[name]); a
-- window that places itself (point = false) keeps its own place instead.
W.WINDOW_STRATA, W.DIALOG_STRATA = "HIGH", "DIALOG"
function W.Window(name, opts)
  opts = opts or {}
  local f = W.Panel(name, UIParent)
  f.eyeWindow = true
  if opts.width then f:SetSize(opts.width, opts.height) end
  local remember = opts.point ~= false and not opts.dialog and name ~= nil
  if opts.point ~= false then
    local saved = remember and W.SavedPoint(name)
    if saved then f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else f:SetPoint(unpack(opts.point or { "CENTER", UIParent, "CENTER", 0, 0 })) end
  end
  f:SetFrameStrata(opts.dialog and W.DIALOG_STRATA or W.WINDOW_STRATA)
  if f.SetToplevel then f:SetToplevel(true) end
  f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetClampedToScreen(true)
  if opts.clampInsets then f:SetClampRectInsets(unpack(opts.clampInsets)) end
  f:SetScript("OnDragStart", function(self) W.Raise(self); self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if remember then W.SavePoint(name, self) end
    if opts.onDragStop then opts.onDragStop(self) end
  end)
  -- raised whenever it opens: a child's OnShow runs then, and the window's own scripts stay free
  f.raiser = CreateFrame("Frame", nil, f)
  f.raiser:SetScript("OnShow", function() W.Raise(f) end)
  f:Hide()
  if opts.escape ~= false and name and UISpecialFrames then table.insert(UISpecialFrames, name) end
  return f
end
-- A window's remembered place: { point, relPoint, x, y } on UIParent, or nil.
local function placeStore()
  local st = ns.db and ns.db.settings
  local a = st and st.appearance
  if type(a) ~= "table" then return nil end
  a.windows = type(a.windows) == "table" and a.windows or {}
  return a.windows
end
function W.SavedPoint(name)
  local store = placeStore()
  local p = store and store[name]
  if type(p) == "table" and type(p[1]) == "string" and type(p[3]) == "number" and type(p[4]) == "number" then return p end
  return nil
end
function W.SavePoint(name, f)
  local store = placeStore()
  local point, _, relPoint, x, y = f:GetPoint(1)
  if store and point then store[name] = { point, relPoint or point, x or 0, y or 0 } end
end
-- Brings a window above the other windows of its strata, with everything in it.
function W.Raise(f) if f and f.Raise then pcall(f.Raise, f) end end

function W.Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  -- the game's gold label fonts take the theme's accent (Night Slate's amber) outside the default
  if W.theme ~= "lantern" and template and template:find("^GameFontNormal") then fs:SetTextColor(W.C("gold")) end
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
  -- The value (most often an amount of gold) shows whole: a label too long to leave it room is
  -- cut with "..." first, down to 40% of the row; only past that does the value give way.
  row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.value:SetPoint("LEFT", row.label, "RIGHT", W.GAP, 0)
  local function wide(fs) return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0) end
  function row:Set(label, value, r, g, b)
    self.label:ClearAllPoints(); self.label:SetPoint("LEFT", self, "LEFT", 0, 0) -- back to its own width
    self.label:SetText(label)
    self.value:SetText(value or "")
    self.value:SetTextColor(r or 1, g or 1, b or 1)
    local rw = self:GetWidth() or 0
    local lw, vw = wide(self.label), wide(self.value)
    if rw > 0 and vw > 0 and lw + W.GAP + vw > rw then
      self.label:SetPoint("RIGHT", self, "LEFT", math.max(math.floor(rw * 0.4), rw - vw - W.GAP), 0)
      W.Fit(self.label)
    end
  end
  return row
end

-- Lays out children top to bottom inside parent at full width; hidden children take no space.
-- items: array of frames, each with a height (or .stackHeight). Returns the total height.
-- inset: room left on both sides (inside a box).
function W.Stack(parent, items, top, spacing, inset)
  local y = top or 0
  spacing, inset = spacing or 0, inset or 0
  for _, item in ipairs(items) do
    if item:IsShown() then
      item:ClearAllPoints()
      item:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -y)
      item:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, -y)
      y = y + (item.stackHeight or item:GetHeight()) + spacing
    end
  end
  return y
end

-- A button in the window's style: a dark warm plate with a gold-brown rounded edge and a gold
-- label (the game's red buttons looked out of place). Dims when disabled.
function W.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width, 22)
  W.Skin(b, W.T.button, W.T.buttonEdge)
  b.shine = W.FadeTex(b, "BACKGROUND", "fade", "down")
  b.shine:SetPoint("TOPLEFT", 2, -2); b.shine:SetPoint("TOPRIGHT", -2, -2); b.shine:SetHeight(11)
  b.shine:SetVertexColor(W.C("buttonShine"))
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER", 0, 0)
  if b.SetFontString then b:SetFontString(fs) end
  if b.SetNormalFontObject then
    b:SetNormalFontObject("GameFontNormalSmall"); b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
  end
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 2, -2); b.hl:SetPoint("BOTTOMRIGHT", -2, 2)
  b.hl:SetColorTexture(W.C("hover"))
  b.eyeButton = true
  local function look(on)
    b:SetBackdropBorderColor(W.C(on and "buttonEdge" or "buttonEdgeOff"))
    b.shine:SetShown(on)
  end
  b:SetScript("OnEnable", function() look(true) end)
  b:SetScript("OnDisable", function() look(false) end)
  b:SetText(text)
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

-- Boxes and tabs (Merchant's Hand's window uses Text, Tab, EDGE and QUALITY from here too) -------

local EDGE = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
W.EDGE = EDGE -- a backdrop for frames that still use one (menus)

-- A rounded box, a shade lighter than the window, for a list or a detail panel.
function W.Box(parent)
  local b = CreateFrame("Frame", nil, parent)
  return W.Skin(b, W.BOX, W.EDGE_C)
end

-- A tab: a raised plate with rounded top corners on the top edge of a window or box, with an
-- optional icon before its label. The picked one is a warm gold plate with a bright edge, a shine
-- and a glowing line under its label, and joins the panel below; the others are dark and quiet.
-- bg = the colour of the panel it sits on.
function W.Tab(parent, label, w, onClick, bg, icon)
  bg = bg or W.BG
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 26)
  W.Skin(b, W.T.tabOff, W.T.tabOffEdge, true)
  b.shine = W.FadeTex(b, "BACKGROUND", "fade", "down")
  b.shine:SetPoint("TOPLEFT", 2, -2); b.shine:SetPoint("TOPRIGHT", -2, -2); b.shine:SetHeight(18)
  b.shine:SetVertexColor(W.C("tabShine"))
  b.glow = W.FadeTex(b, "ARTWORK", "line")
  b.glow:SetPoint("BOTTOMLEFT", 8, 3); b.glow:SetPoint("BOTTOMRIGHT", -8, 3); b.glow:SetHeight(2)
  b.glow:SetVertexColor(W.C("tabGlow"))
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if b.SetFontString then b:SetFontString(b.label) end
  if icon then
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); b.icon:SetSize(16, 16)
  end
  function b:Place()
    self.label:ClearAllPoints()
    if self.icon then
      local tw = 16 + 5 + (self.label:GetStringWidth() or 0)
      self.icon:ClearAllPoints(); self.icon:SetPoint("LEFT", self, "CENTER", -tw / 2, -1)
      self.label:SetPoint("LEFT", self.icon, "RIGHT", 5, 0)
    else
      self.label:SetPoint("CENTER", 0, -1)
    end
  end
  local setText = b.SetText
  function b:SetText(t) if setText then setText(self, t) else self.label:SetText(t) end; self:Place() end
  b:SetText(label)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 3, -3); b.hl:SetPoint("BOTTOMRIGHT", -3, 0)
  b.hl:SetColorTexture(W.C("tabHover"))
  b.join = b:CreateTexture(nil, "OVERLAY")
  b.join:SetPoint("BOTTOMLEFT", 1, -4); b.join:SetPoint("BOTTOMRIGHT", -1, -4); b.join:SetHeight(5)
  b.join:SetColorTexture(bg[1], bg[2], bg[3], 1)
  b:SetScript("OnClick", onClick)
  function b:SetSelected(on)
    self.selected = on and true or false
    if on then
      self:SetBackdropColor(W.C("tabOn")); self:SetBackdropBorderColor(W.C("tabOnEdge"))
      self.label:SetTextColor(W.C("tabOnText"))
    else
      self:SetBackdropColor(W.C("tabOff")); self:SetBackdropBorderColor(W.C("tabOffEdge"))
      self.label:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])
    end
    if self.icon then
      if self.icon.SetDesaturated then self.icon:SetDesaturated(not on) end
      self.icon:SetAlpha(on and 1 or 0.6)
    end
    self.shine:SetShown(self.selected); self.glow:SetShown(self.selected)
    self.join:SetShown(self.selected)
  end
  b:SetSelected(false)
  return b
end

-- The close button of a window of its own (the small gold-edged X); hides the parent unless given
-- another OnClick.
function W.CloseButton(parent, onClick)
  return W.IconButton(parent, W.MEDIA .. "close", CLOSE or "Close", onClick or function() parent:Hide() end, 22)
end

-- A window's title bar, height px tall: the market-street banner (Lantern Market only) with a
-- divider under it, the round emblem (in a soft glow when o.glow), a title and a small subtitle,
-- and icon buttons on the right: close (o.onClose) and Settings (o.onSettings, optional).
-- o = { title, titleFont, emblem (size), emblemX, glow, textX, textY, button (size), edge }.
-- Returns { banner, line, glow, emblem, title, subtitle, close, settings }.
function W.Header(f, height, o)
  o = o or {}
  local h, bs = {}, o.button or 24
  h.banner = f:CreateTexture(nil, "BACKGROUND", nil, 2)
  h.banner:SetTexture(W.MEDIA .. "banner")
  h.banner:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2); h.banner:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
  h.banner:SetHeight(height)
  h.banner:SetShown(W.T.banner) -- Night Slate: a plain title bar
  h.line = W.Divider(f)
  h.line:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -height - 1); h.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -height - 1)
  local ex, es = o.emblemX or 24, o.emblem or 28
  if o.glow then
    h.glow = f:CreateTexture(nil, "BORDER")
    h.glow:SetTexture(W.MEDIA .. "glow"); h.glow:SetVertexColor(W.C("emblemGlow"))
    h.glow:SetSize(es * 1.6, es * 1.6); h.glow:SetPoint("CENTER", f, "TOPLEFT", ex, -height / 2)
  end
  h.emblem = f:CreateTexture(nil, "ARTWORK")
  h.emblem:SetTexture(W.ICON_ROUND)
  h.emblem:SetSize(es, es); h.emblem:SetPoint("CENTER", f, "TOPLEFT", ex, -height / 2)
  h.close = W.IconButton(f, W.MEDIA .. "close", CLOSE or "Close", o.onClose or function() f:Hide() end, bs)
  h.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(o.edge or 10), -(height - bs) / 2)
  local right = h.close
  if o.onSettings then
    h.settings = W.IconButton(f, W.MEDIA .. "gear", "Settings", o.onSettings, bs)
    h.settings:SetPoint("RIGHT", h.close, "LEFT", -6, 0)
    right = h.settings
  end
  h.title = W.Text(f, o.titleFont or W.T.titleFont)
  h.title:SetPoint("TOPLEFT", f, "TOPLEFT", o.textX or 44, -(o.textY or 9))
  h.title:SetText(o.title or ns.title); h.title:SetTextColor(W.C("title"))
  h.right = right
  h.subtitle = W.Text(f, "GameFontNormalSmall")
  h.subtitle:SetPoint("TOPLEFT", h.title, "BOTTOMLEFT", 1, -3)
  h.subtitle:SetTextColor(W.C("subtitle"))
  return h
end

-- Headings, intros, cards and icon buttons -------------------------------------------------

-- A gold section heading with a thin line fading out to its right. Place it with anchors; its
-- height is 18. :SetText changes the heading.
function W.Heading(parent, text)
  local h = CreateFrame("Frame", nil, parent)
  h:SetHeight(18)
  h.text = W.Text(h, "GameFontNormal")
  h.text:SetPoint("TOPLEFT", 0, -3); h.text:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
  h.line = W.FadeTex(h, "ARTWORK", "fade")
  h.line:SetPoint("TOPLEFT", h.text, "TOPRIGHT", 8, -7); h.line:SetPoint("TOPRIGHT", h, "TOPRIGHT", 0, -10); h.line:SetHeight(1)
  h.line:SetVertexColor(W.C("rule"))
  function h:SetText(t) self.text:SetText(t) end
  h:SetText(text or "")
  return h
end

-- Turns a gold fontstring on `p` into a section heading: a thin line from its end fading out
-- towards p's right edge. y = the fontstring's TOPLEFT offset from p's top (both ends of the line
-- hang from a top edge, so nothing pulls it two ways).
function W.Rule(p, fs, y, inset)
  local t = W.FadeTex(p, "ARTWORK", "fade")
  t:SetPoint("TOPLEFT", fs, "TOPRIGHT", 8, -7); t:SetPoint("TOPRIGHT", p, "TOPRIGHT", -(inset or 10), (y or 0) - 7); t:SetHeight(1)
  t:SetVertexColor(W.C("rule"))
  fs:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
  return t
end

-- A thin divider line that is brightest in the middle.
function W.Divider(parent)
  local t = W.FadeTex(parent, "ARTWORK", "line")
  t:SetHeight(1); t:SetVertexColor(W.C("divider"))
  return t
end

-- A quiet one- or two-line description, for the top of a tab or the empty part of a box.
function W.Intro(parent)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT"); fs:SetJustifyV("TOP")
  fs:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  if fs.SetMaxLines then fs:SetMaxLines(3) end
  return fs
end

-- A hover tip on any frame: a gold title and one wrapped line. W.Tip(f, title, text) sets them;
-- W.Tip(f) only wires the hover, reading f.tipTitle / f.tip when shown (so a redraw can change
-- them). No tip text, no tooltip. Every figure Eye shows should carry one (what it counts,
-- before or after the AH cut, estimate or actual).
function W.Tip(f, title, text)
  if title ~= nil or text ~= nil then f.tipTitle, f.tip = title, text end
  if f.eyeTipped then return f end
  f.eyeTipped = true
  f:EnableMouse(true)
  local enter, leave = f:GetScript("OnEnter"), f:GetScript("OnLeave")
  f:SetScript("OnEnter", function(self, ...)
    if enter then enter(self, ...) end
    if not self.tip or not GameTooltip then return end
    GameTooltip:SetOwner(self, self.tipAnchor or "ANCHOR_LEFT"); GameTooltip:SetText(self.tipTitle or "", W.GOLD[1], W.GOLD[2], W.GOLD[3])
    GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function(self, ...)
    if leave then leave(self, ...) end
    if GameTooltip then GameTooltip:Hide() end
  end)
  return f
end

-- A column of label/value lines that reads as a sum: the parts, then a total with a line above
-- it, then (optionally) a quiet section of figures that are NOT part of the total. Each line has
-- a hover tip. Used wherever a figure is built from others (the ledger's net profit, a recipe's
-- profit, a flip's profit, a skill-up plan's cost), so every "how it adds up" looks the same.
-- sr = W.SumRows(parent, nRows, nHeads); height = sr:Set(rows, x, y[, rightInset]) lays them out
-- from parent's TOPLEFT (x, y) and returns the height used. A row: { label, value, tip,
-- color = {r,g,b} (the value's), sum = true (a total), quiet = true (muted, not counted) }, or
-- { head = "Heading" } to start a section.
function W.SumRows(parent, nRows, nHeads)
  local sr = { rows = {}, heads = {} }
  for i = 1, nRows or 12 do
    local l = W.Tip(W.ValueRow(parent))
    l.rule = W.Divider(parent)
    l.rule:SetPoint("BOTTOMLEFT", l, "TOPLEFT", 0, 1); l.rule:SetPoint("BOTTOMRIGHT", l, "TOPRIGHT", 0, 1)
    l:Hide(); l.rule:Hide()
    sr.rows[i] = l
  end
  for i = 1, nHeads or 2 do sr.heads[i] = W.Heading(parent); sr.heads[i]:Hide() end
  function sr:Set(rows, x, y, right)
    x, y, right = x or 10, y or -10, right or 10
    local top, ri, hi = y, 0, 0
    for _, r in ipairs(rows) do
      if r.head then
        hi = hi + 1
        local h = self.heads[hi]
        if h then
          h:ClearAllPoints(); h:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 6); h:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -right, y - 6)
          h:SetText(r.head); h:Show()
          y = y - 28
        end
      elseif ri < #self.rows then
        ri = ri + 1
        local l = self.rows[ri]
        if r.sum then y = y - 5 end
        l:ClearAllPoints(); l:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y); l:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -right, y)
        local c = r.color or (r.quiet and W.TAN)
        l:Set(r[1], r[2], c and c[1], c and c[2], c and c[3])
        if r.quiet then l.label:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])
        elseif r.sum then l.label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
        else l.label:SetTextColor(1, 1, 1) end
        l.rule:SetShown(r.sum == true)
        l.tipTitle, l.tip = r[1], r[3]
        l:Show()
        y = y - (r.sum and 22 or 18)
      end
    end
    for i = ri + 1, #self.rows do self.rows[i]:Hide(); self.rows[i].rule:Hide() end
    for i = hi + 1, #self.heads do self.heads[i]:Hide() end
    return top - y
  end
  function sr:Hide() for _, l in ipairs(self.rows) do l:Hide(); l.rule:Hide() end; for _, h in ipairs(self.heads) do h:Hide() end end
  return sr
end

-- A card: a framed icon, a big value and a caption under it, in a small rounded box.
-- card:Set(icon, value, caption, r, g, b) (colour for the value, default white).
function W.Card(parent, w, h)
  local c = CreateFrame("Button", nil, parent)
  c:SetSize(w or 180, h or 46)
  W.Skin(c, W.T.card, W.T.cardEdge)
  c.shine = W.FadeTex(c, "BACKGROUND", "fade", "down")
  c.shine:SetPoint("TOPLEFT", 2, -2); c.shine:SetPoint("TOPRIGHT", -2, -2); c.shine:SetHeight(20)
  c.shine:SetVertexColor(W.C("cardShine"))
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(30, 30); c.icon:SetPoint("LEFT", 8, 0); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.ring = c:CreateTexture(nil, "OVERLAY")
  c.ring:SetTexture(W.MEDIA .. "edge"); c.ring:SetPoint("TOPLEFT", c.icon, -2, 2); c.ring:SetPoint("BOTTOMRIGHT", c.icon, 2, -2)
  c.ring:SetVertexColor(W.C("ring"))
  c.value = W.Text(c, "GameFontHighlightLarge")
  c.value:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 1); c.value:SetPoint("RIGHT", c, "RIGHT", -8, 0)
  c.caption = W.Text(c, "GameFontDisableSmall")
  c.caption:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 8, 1); c.caption:SetPoint("RIGHT", c, "RIGHT", -8, 0)
  c.caption:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])
  c.hl = c:CreateTexture(nil, "HIGHLIGHT"); c.hl:SetPoint("TOPLEFT", 2, -2); c.hl:SetPoint("BOTTOMRIGHT", -2, 2)
  c.hl:SetColorTexture(W.C("cardHover"))
  W.Tip(c)
  -- tip: what the figure counts (hover); nil leaves the card without a tooltip.
  function c:Set(icon, value, caption, r, g, b, tip)
    self.tipTitle, self.tip = caption, tip
    self.icon:SetTexture(icon)
    self.value:SetText(value or ""); self.value:SetTextColor(r or 1, g or 1, b or 1)
    W.Fit(self.value)
    self.caption:SetText(caption or ""); W.Fit(self.caption)
  end
  return c
end

-- What a detail box shows while no row is picked: a heading, a stack of cards, and a short list
-- of top rows (icon, name, value), with a quiet hint at the bottom. Fills `box` above `bottom`
-- px from its bottom. ov:Set{ title, cards = { {icon, value, caption, r, g, b}, ... },
-- topTitle, top = { {icon, name, value}, ... }, hint } ; ov:Hide() / ov:Show(). A card's
-- tip = "..." (a named field) is shown on hover: say what the figure counts.
function W.Overview(box, bottom, nCards, nTop)
  local ov = CreateFrame("Frame", nil, box)
  ov:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -10); ov:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, bottom or 10)
  ov.head = W.Heading(ov, "")
  ov.head:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, 0); ov.head:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, 0)
  ov.cards = {}
  local CH, GAP = 40, 5
  for i = 1, nCards or 4 do
    local c = W.Card(ov, nil, CH)
    c:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, -24 - (i - 1) * (CH + GAP)); c:SetPoint("RIGHT", ov, "RIGHT", 0, 0)
    c.icon:SetSize(26, 26); c.value:SetFontObject("GameFontHighlight")
    ov.cards[i] = c
  end
  local y = -24 - (nCards or 4) * (CH + GAP) - 8
  ov.topHead = W.Heading(ov, "")
  ov.topHead:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, y); ov.topHead:SetPoint("TOPRIGHT", ov, "TOPRIGHT", 0, y)
  ov.top = {}
  for i = 1, nTop or 5 do
    local r = CreateFrame("Frame", nil, ov)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", ov, "TOPLEFT", 0, y - 22 - (i - 1) * 19); r:SetPoint("RIGHT", ov, "RIGHT", 0, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.value = W.Text(r, nil, "RIGHT"); r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.name = W.Text(r); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0); r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    ov.top[i] = r
  end
  ov.hint = W.Intro(ov)
  ov.hint:SetPoint("BOTTOMLEFT", ov, "BOTTOMLEFT", 0, 0); ov.hint:SetPoint("RIGHT", ov, "RIGHT", 0, 0)
  function ov:Set(o)
    self.head:SetText(o.title or "")
    for i, c in ipairs(self.cards) do
      local d = o.cards and o.cards[i]
      if d then c:Set(d[1], d[2], d[3], d[4], d[5], d[6], d.tip); c:Show() else c:Hide() end
    end
    local top = o.top or {}
    self.topHead:SetText(#top > 0 and (o.topTitle or "") or "")
    self.topHead:SetShown(#top > 0)
    for i, r in ipairs(self.top) do
      local d = top[i]
      if d then
        r.icon:SetTexture(d[1]); r.value:SetText(d[3] or ""); r.name:SetText(d[2] or ""); W.Fit(r.name); r:Show()
      else r:Hide() end
    end
    self.hint:SetText(o.hint or "")
  end
  return ov
end

-- A small square gold-edged button with a glyph (W.MEDIA .. "gear", "close") and a tooltip.
function W.IconButton(parent, glyph, tip, onClick, size)
  size = size or 24
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  W.Skin(b, W.T.iconButton, W.T.iconEdge)
  b.glyph = b:CreateTexture(nil, "ARTWORK")
  b.glyph:SetTexture(glyph); b.glyph:SetSize(size - 10, size - 10); b.glyph:SetPoint("CENTER")
  b.glyph:SetVertexColor(W.C("glyph"))
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 2, -2); b.hl:SetPoint("BOTTOMRIGHT", -2, 2)
  b.hl:SetColorTexture(W.C("hover"))
  b.eyeButton = true
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    if tip and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show() end
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

-- A text box in the theme's style (in place of the game's InputBoxTemplate): a dark inset with
-- the box edge, lit while typing. Escape and Enter leave it. numeric = digits only.
function W.Edit(parent, w, numeric)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w or 60, 20); e:SetAutoFocus(false)
  W.Skin(e, W.T.input, W.T.inputEdge)
  e:SetFontObject("GameFontHighlight")
  if e.SetTextInsets then e:SetTextInsets(6, 6, 0, 0) end
  if numeric then e:SetNumeric(true) end
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  if e.HookScript then
    e:HookScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(W.C("inputFocus")) end)
    e:HookScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(W.C("inputEdge")) end)
  end
  return e
end

-- A window with text to copy out of the game (addons can't write files): the text is selected
-- in a read-only box, ready for Ctrl+C. One shared window; W.CopyBox(title, text, note).
local copyBox
function W.CopyBox(title, text, note)
  if not copyBox then
    local f = W.Window("MerchantsEyeCopy", { width = 560, height = 380, dialog = true })
    f.title = W.Text(f, "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", W.PAD, -W.PAD)
    f.title:SetTextColor(W.C("title"))
    f.close = W.CloseButton(f); f.close:SetPoint("TOPRIGHT", -8, -8)
    f.note = W.Text(f, "GameFontHighlightSmall"); f.note:SetPoint("TOPLEFT", W.PAD, -38); f.note:SetPoint("RIGHT", f, "RIGHT", -W.PAD, 0)
    local box = W.Box(f)
    box:SetPoint("TOPLEFT", W.PAD, -58); box:SetPoint("BOTTOMRIGHT", -W.PAD, 42)
    local sf, content = W.Scroll(box, 6, 6, 26, 6)
    local e = CreateFrame("EditBox", nil, content)
    e:SetMultiLine(true); e:SetAutoFocus(false); e:SetFontObject("GameFontHighlightSmall")
    e.eyeReadOnly = true -- (the UI harness's typing check leaves it out)
    e:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0); e:SetPoint("RIGHT", content, "RIGHT", 0, 0); e:SetHeight(200)
    e:SetScript("OnEscapePressed", function() f:Hide() end)
    -- read-only: typing puts the text back and selects it again
    e:SetScript("OnTextChanged", function(self, user)
      if user and f.text and self:GetText() ~= f.text then self:SetText(f.text); self:HighlightText() end
    end)
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    sf:SetScript("OnMouseDown", function() e:SetFocus() end)
    f.edit, f.scroll, f.content = e, sf, content
    f.hint = W.Text(f, "GameFontDisableSmall"); f.hint:SetPoint("BOTTOMLEFT", W.PAD + 2, 16)
    f.hint:SetText("Press Ctrl+C to copy, then paste into a spreadsheet or a text file.")
    f.done = W.Button(f, "Close", 80, function() f:Hide() end); f.done:SetPoint("BOTTOMRIGHT", -W.PAD, 10)
    copyBox = f
  end
  local f = copyBox
  f.text = text or ""
  f.title:SetText(title or "")
  f.note:SetText(note or "")
  local lines = 1
  for _ in f.text:gmatch("\n") do lines = lines + 1 end
  f.edit:SetHeight(math.max(200, lines * 14 + 8)); f.content:SetHeight(math.max(200, lines * 14 + 8))
  f.edit:SetText(f.text)
  f:Show()
  f.edit:SetFocus(); f.edit:HighlightText()
  return f
end

-- A search box with a grey hint while empty; onChange(text) on every key.
function W.Search(parent, w, hint, onChange)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, 20); e:SetAutoFocus(false)
  W.Skin(e, W.T.input, W.T.inputEdge)
  e:SetFontObject("GameFontHighlightSmall")
  if e.SetTextInsets then e:SetTextInsets(20, 6, 0, 0) end
  e.glass = e:CreateTexture(nil, "ARTWORK")
  e.glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon"); e.glass:SetSize(12, 12); e.glass:SetPoint("LEFT", 5, -1)
  e.glass:SetVertexColor(W.C("glass"))
  e.hint = W.Text(e, "GameFontDisableSmall"); e.hint:SetPoint("LEFT", 20, 0); e.hint:SetText(hint or "Search")
  e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(W.C("inputFocus")) end)
  e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(W.C("inputEdge")) end)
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
-- Makes a game window invisible and click-through while it stays open (closing it would end what
-- it is for: the auction house session, the profession window crafts need). Returns what to put
-- back with W.Reveal; nil when there is no frame. Used by Hand (auction house) and Eye (crafting).
-- opts.away (the profession window): instead of shrinking it, it keeps its size and is moved off
-- the screen. Shrinking it to almost nothing breaks the game's own layout (the profession window
-- came back with no reagents and no Create buttons), so a window with a live layout goes away.
local away = {} -- frame -> keep, while moved off the screen
local function call(f, m, ...) if f[m] then return pcall(f[m], f, ...) end end
local function points(f)
  local out = {}
  for i = 1, (f.GetNumPoints and f:GetNumPoints() or 0) do out[i] = { f:GetPoint(i) } end
  return out
end
local function sendAway(f)
  call(f, "SetClampedToScreen", false)
  call(f, "ClearAllPoints")
  call(f, "SetPoint", "TOPRIGHT", UIParent, "TOPLEFT", -5000, 0)
end
-- A protected frame can't be moved in combat: there it only turns invisible and click-through.
local function movable(f)
  return not (InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected())
end
function W.Conceal(f, opts)
  if not f then return nil end
  local keep = { scale = f:GetScale() or 1, alpha = f:GetAlpha() or 1 }
  if opts and opts.away and movable(f) then
    keep.away, keep.points = true, points(f)
    keep.clamped = f.IsClampedToScreen and f:IsClampedToScreen() or false
    sendAway(f)
    away[f] = keep
  else
    f:SetScale(0.001)
  end
  f:SetAlpha(0)
  if f.EnableMouse then f:EnableMouse(false) end
  return keep
end
function W.Reveal(f, keep)
  if not (f and keep) then return false end
  if keep.away then
    away[f] = nil
    call(f, "ClearAllPoints")
    for _, pt in ipairs(keep.points or {}) do call(f, "SetPoint", unpack(pt)) end
    call(f, "SetClampedToScreen", keep.clamped)
  else
    f:SetScale(keep.scale)
  end
  f:SetAlpha(keep.alpha)
  if f.EnableMouse then f:EnableMouse(true) end
  return true
end
-- The game places its windows again now and then (another window opens): a window that is away
-- takes the new place as the one to come back to, and goes away again.
if hooksecurefunc and type(UpdateUIPanelPositions) == "function" then
  hooksecurefunc("UpdateUIPanelPositions", function()
    for f, keep in pairs(away) do
      local now = points(f)
      local first = now[1]
      if first and not (first[2] == UIParent and first[4] == -5000) and movable(f) then
        keep.points = now
        sendAway(f)
      end
    end
  end)
end

function W.Money(c) return ns.Currency.Coins(c, { compact = 100 }) end
function W.Icon(id) return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end

-- Cuts one line of text to its fontstring's width, ending it with "...", as the game does by
-- itself, so a long name is cut the same way everywhere (and the UI test sees it). Colour codes,
-- icons and links are kept whole (never cut in half), and an open colour is closed after the
-- "...". Does nothing while the fontstring has no width yet.
local ESCAPES = { "^|c%x%x%x%x%x%x%x%x", "^|r", "^|T.-|t", "^|A.-|a", "^|H.-|h", "^|h", "^||" }
function W.Fit(fs, text)
  if text ~= nil then fs:SetText(text) end
  local width = fs:GetWidth() or 0
  local function wide() return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0) end
  if width <= 0 or wide() <= width then return end
  local s = fs:GetText() or ""
  -- tokens: { text, shows } where shows = it takes room on screen (a letter or an icon)
  local toks, i = {}, 1
  while i <= #s do
    local tok, shows
    if s:sub(i, i) == "|" then
      for _, pat in ipairs(ESCAPES) do
        local m = s:match(pat, i)
        if m then tok, shows = m, (pat == "^|T.-|t" or pat == "^|A.-|a" or pat == "^||"); break end
      end
    end
    if not tok then tok, shows = s:match("^[%z\1-\127\194-\244][\128-\191]*", i) or s:sub(i, i), true end
    toks[#toks + 1] = { tok, shows }
    i = i + #tok
  end
  local visible = 0
  for _, t in ipairs(toks) do if t[2] then visible = visible + 1 end end
  local function cut(n)
    local out, seen, open = {}, 0, false
    for _, t in ipairs(toks) do
      if t[2] then
        if seen >= n then break end
        seen = seen + 1
      end
      out[#out + 1] = t[1]
      if t[1]:sub(1, 2) == "|c" then open = true elseif t[1] == "|r" then open = false end
    end
    return (table.concat(out):gsub("%s+$", "")) .. "..." .. (open and "|r" or "")
  end
  local lo, hi = 0, visible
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
--   sort = key, desc = bool, empty = text, rowHeight,
--   group = { key = fn(row) -> group key, label = fn(key) -> text, order = fn(key) -> sortable } }
-- With opts.group the rows come under a heading per group (the game's recipe categories), sorted
-- inside each; a click on a heading folds it (t.folded[key]).
-- Size the returned box with anchors; call :SetRows(rows) then :Draw().
function W.Table(parent, opts)
  local t = W.Box(parent)
  local RH = opts.rowHeight or 20
  t.rowsData, t.offset, t.sortKey, t.desc = {}, 0, opts.sort, opts.desc and true or false
  t.heads, t.lines, t.folded = {}, {}, {}
  -- One column (opts.fill, else the "name" column) takes any width the box has to spare, so long
  -- item names are cut only when there really is no room.
  local fill = opts.fill
  if fill == nil then for _, c in ipairs(opts.columns) do if c.key == "name" then fill = "name" end end end
  -- The columns always fit between the icon and the scroll bar: with room to spare the fill column
  -- takes it; short of room the fill column gives way first (down to MIN_FILL), then every column
  -- in proportion. Text longer than its column is cut with "..." (W.Fit), never drawn past it.
  local LEFT, RIGHT, GAP, MIN_FILL, MIN_COL = 28, 10 + 6, 6, 80, 24 -- RIGHT: the bar (5) and a gap
  -- c.show = fn() -> bool: an optional column (a setting); while it is off it takes no room.
  local function on(c) return c.show == nil or c.show() and true or false end
  local function place()
    local cols, sum = {}, 0
    for _, c in ipairs(opts.columns) do
      c.off = not on(c)
      if c.off then c.x, c.shown = 0, 0 else cols[#cols + 1] = c; sum = sum + c.width end
    end
    local w = t:GetWidth() or 0
    local room = w > 0 and math.floor(w - LEFT - RIGHT - GAP * (#cols - 1)) or sum
    local shown = {}
    for i, c in ipairs(cols) do shown[i] = c.width end
    local over = sum - room
    for i, c in ipairs(cols) do
      if c.key == fill then
        if over < 0 then shown[i] = c.width - over
        else local take = math.min(over, math.max(0, c.width - MIN_FILL)); shown[i] = c.width - take; over = over - take end
      end
    end
    if over > 0 then
      local left = 0
      for i in ipairs(cols) do left = left + shown[i] end
      local scale = (left - over) / left
      for i in ipairs(cols) do shown[i] = math.max(MIN_COL, math.floor(shown[i] * scale)) end
    end
    local x = LEFT
    for i, c in ipairs(cols) do
      c.x, c.shown = x, shown[i]
      x = x + c.shown + GAP
    end
    local sig = {}
    for _, c in ipairs(opts.columns) do sig[#sig + 1] = c.off and "0" or "1" end
    t.placedFor = table.concat(sig)
  end
  t.Place = place
  place()
  for _, c in ipairs(opts.columns) do
    local h = CreateFrame("Button", nil, t)
    h:SetSize(c.shown, 16); h:SetPoint("TOPLEFT", c.x, -8)
    h.text = W.Text(h, "GameFontNormalSmall", c.justify or "LEFT"); h.text:SetAllPoints()
    h.text:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
    h.arrow = h:CreateTexture(nil, "OVERLAY"); h.arrow:SetTexture(W.MEDIA .. "arrow"); h.arrow:SetSize(10, 10)
    h.arrow:SetVertexColor(W.C("arrow")); h.arrow:Hide()
    h.hl = h:CreateTexture(nil, "HIGHLIGHT"); h.hl:SetAllPoints(); h.hl:SetColorTexture(W.C("headHover"))
    h:SetScript("OnClick", function() t:SortBy(c.key) end)
    h:SetShown(not c.off)
    -- c.tip: what the column counts (before/after the AH cut, estimate or actual), on hover.
    if c.tip then W.Tip(h, c.label, c.tip .. "|n|cff9d9d9dClick to sort.|r"); h.tipAnchor = "ANCHOR_TOP" end
    t.heads[c.key] = h
  end
  t.headLine = W.Divider(t)
  t.headLine:SetPoint("TOPLEFT", 6, -25); t.headLine:SetPoint("TOPRIGHT", -6, -25)
  t.list = CreateFrame("Frame", nil, t)
  t.list:SetPoint("TOPLEFT", 5, -27); t.list:SetPoint("BOTTOMRIGHT", -12, 22)
  -- A slim scrollbar on the right: a track and a thumb that can be dragged; a click on the track
  -- pages. Shown only when there are more rows than fit.
  t.track = CreateFrame("Button", nil, t)
  t.track.eyeScrollbar = true -- the layout test checks no text runs under it
  t.track:SetPoint("TOPRIGHT", -5, -29); t.track:SetPoint("BOTTOMRIGHT", -5, 24); t.track:SetWidth(5)
  t.track.bg = t.track:CreateTexture(nil, "BACKGROUND"); t.track.bg:SetAllPoints(); t.track.bg:SetColorTexture(W.C("track"))
  t.thumb = CreateFrame("Button", nil, t.track)
  t.thumb:SetWidth(5)
  t.thumb.tex = t.thumb:CreateTexture(nil, "ARTWORK"); t.thumb.tex:SetAllPoints(); t.thumb.tex:SetColorTexture(W.C("thumb"))
  t.thumb.hl = t.thumb:CreateTexture(nil, "HIGHLIGHT"); t.thumb.hl:SetAllPoints(); t.thumb.hl:SetColorTexture(W.C("thumbHover"))
  local function maxOffset() return math.max(0, (t.shownCount or #(t.rowsData or {})) - t:Visible()) end
  t.track:SetScript("OnClick", function(self)
    local _, cy = GetCursorPosition(); cy = cy / (self:GetEffectiveScale() or 1)
    local ty = t.thumb:GetTop() or 0
    local page = t:Visible()
    t.offset = math.max(0, math.min(maxOffset(), t.offset + (cy > ty and -page or page))); t:Draw()
  end)
  t.thumb:SetScript("OnMouseDown", function(self)
    local _, cy = GetCursorPosition()
    self.dragFrom, self.dragOffset = cy / (self:GetEffectiveScale() or 1), t.offset
    self:SetScript("OnUpdate", function(me)
      local _, y = GetCursorPosition(); y = y / (me:GetEffectiveScale() or 1)
      local room = (t.track:GetHeight() or 1) - (me:GetHeight() or 0)
      if room <= 0 then return end
      local o = math.floor(me.dragOffset + (me.dragFrom - y) / room * maxOffset() + 0.5)
      o = math.max(0, math.min(maxOffset(), o))
      if o ~= t.offset then t.offset = o; t:Draw() end
    end)
  end)
  t.thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
  t.list:EnableMouseWheel(true)
  t.list:SetScript("OnMouseWheel", function(_, d) t.offset = math.max(0, t.offset - d * 3); t:Draw() end)
  t.empty = W.Text(t.list, "GameFontDisable", "CENTER"); t.empty:SetPoint("TOP", 0, -60)
  t.range = W.Text(t, "GameFontDisableSmall", "RIGHT"); t.range:SetPoint("BOTTOMRIGHT", -12, 7)
  t.range:SetTextColor(W.TAN[1], W.TAN[2], W.TAN[3])

  local function line(i)
    local b = t.lines[i]
    if b then return b end
    b = CreateFrame("Button", nil, t.list)
    b:SetHeight(RH)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * RH); b:SetPoint("TOPRIGHT", 0, -(i - 1) * RH)
    b.stripe = b:CreateTexture(nil, "BACKGROUND"); b.stripe:SetAllPoints(); b.stripe:SetColorTexture(W.C("stripe"))
    -- The picked row: a warm gold wash fading to the right and a gold bar on its left edge.
    b.hl = W.FadeTex(b, "BORDER", "fade"); b.hl:SetAllPoints(); b.hl:SetVertexColor(W.C("pick")); b.hl:Hide()
    b.mark = b:CreateTexture(nil, "OVERLAY"); b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:SetWidth(2)
    b.mark:SetColorTexture(W.C("pickBar")); b.mark:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(W.C("rowHover"))
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(RH - 4, RH - 4); b.icon:SetPoint("LEFT", 5, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- A thin ring in the item's quality colour around its icon.
    b.ring = b:CreateTexture(nil, "OVERLAY"); b.ring:SetTexture(W.MEDIA .. "edge")
    b.ring:SetPoint("TOPLEFT", b.icon, -1, 1); b.ring:SetPoint("BOTTOMRIGHT", b.icon, 1, -1)
    -- a group's heading: its name in gold and a fold sign, over the whole row
    b.headText = W.Text(b, "GameFontNormal", "LEFT"); b.headText:SetPoint("LEFT", 8, 0); b.headText:SetPoint("RIGHT", -24, 0)
    b.headText:SetTextColor(W.C("gold")); b.headText:Hide()
    b.fold = W.Text(b, "GameFontNormal", "RIGHT"); b.fold:SetPoint("RIGHT", -8, 0); b.fold:SetTextColor(W.C("gold")); b.fold:Hide()
    b.headLine = W.Divider(b); b.headLine:SetPoint("BOTTOMLEFT", 4, 1); b.headLine:SetPoint("BOTTOMRIGHT", -4, 1); b.headLine:Hide()
    b.cells, b.checks = {}, {}
    for _, c in ipairs(opts.columns) do
      local fs = W.Text(b, nil, c.justify or "LEFT"); fs:SetPoint("LEFT", c.x - 5, 0); fs:SetWidth(c.shown)
      fs:SetShown(not c.off)
      b.cells[c.key] = fs
      -- c.check = { get(row) -> bool, set(row, on), tip }: a checkbox in the cell instead of text
      if c.check then
        local cb = W.Check(b, "", function(self) if b.row then c.check.set(b.row, self:GetChecked() and true or false) end end)
        cb:SetSize(RH - 2, RH - 2)
        cb:SetPoint("LEFT", c.x - 5 + math.max(0, math.floor((c.shown - (RH - 2)) / 2)), 0)
        if c.check.tip then W.Tip(cb, c.label, c.check.tip) end
        b.checks[c.key] = cb
      end
    end
    b:SetScript("OnClick", function(self)
      local r = self.row
      if r and r._group ~= nil then t.folded[r._group] = not t.folded[r._group] or nil; t:Draw(); return end
      if r and opts.onClick then opts.onClick(r) end
    end)
    b:SetScript("OnEnter", function(self)
      local id = self.row and self.row._group == nil and opts.item and opts.item(self.row)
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
    if not opts.group then return rows end
    -- under their group headings, in the groups' order, each group sorted as above
    local byKey, keys = {}, {}
    for _, r in ipairs(rows) do
      local k = opts.group.key(r)
      if k == nil then k = "" end
      if not byKey[k] then byKey[k] = {}; keys[#keys + 1] = k end
      table.insert(byKey[k], r)
    end
    local order = opts.group.order or function(k) return k end
    table.sort(keys, function(a, b)
      local x, y = order(a), order(b)
      if type(x) ~= type(y) then x, y = tostring(x), tostring(y) end
      if x ~= y then return x < y end
      return tostring(a) < tostring(b)
    end)
    local out = {}
    for _, k in ipairs(keys) do
      out[#out + 1] = { _group = k, _count = #byKey[k] }
      if not self.folded[k] then for _, r in ipairs(byKey[k]) do out[#out + 1] = r end end
    end
    return out
  end
  function t:Draw()
    -- an optional column switched on or off since the last layout: spread the columns again
    local sig = {}
    for _, c in ipairs(opts.columns) do sig[#sig + 1] = on(c) and "1" or "0" end
    if table.concat(sig) ~= self.placedFor then
      self:Layout()
      for _, c in ipairs(opts.columns) do if c.off and c.key == self.sortKey then self.sortKey, self.desc = opts.sort, opts.desc and true or false end end
    end
    local rows = self:Sorted()
    self.shownCount = #rows
    local n = self:Visible()
    self.offset = math.max(0, math.min(self.offset, math.max(0, #rows - n)))
    for i = 1, n do
      local b, r = line(i), rows[i + self.offset]
      b.row = r
      local head = r ~= nil and r._group ~= nil
      b.headText:SetShown(head); b.fold:SetShown(head); b.headLine:SetShown(head)
      if head then
        b.icon:SetTexture(nil); b.ring:Hide(); b.hl:Hide(); b.mark:Hide(); b.stripe:Hide()
        for _, c in ipairs(opts.columns) do b.cells[c.key]:SetText(""); if c.check then b.checks[c.key]:Hide() end end
        W.Fit(b.headText, (opts.group.label and opts.group.label(r._group) or tostring(r._group)) .. "  |cff888888(" .. r._count .. ")|r")
        b.fold:SetText(self.folded[r._group] and "+" or "-")
        b:Show()
      elseif r then
        for _, c in ipairs(opts.columns) do if c.check then b.checks[c.key]:Show() end end
        local tex = opts.icon and opts.icon(r) or nil
        b.icon:SetTexture(tex)
        local id = tex and opts.item and opts.item(r)
        local q = id and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        local qhex = W.QUALITY[q or 1] or "ffffff"
        if q == 1 or q == nil then qhex = "8a7a62" end -- plain items: a quiet bronze ring
        b.ring:SetVertexColor(tonumber(qhex:sub(1, 2), 16) / 255, tonumber(qhex:sub(3, 4), 16) / 255, tonumber(qhex:sub(5, 6), 16) / 255, 0.9)
        b.ring:SetShown(tex ~= nil)
        for _, c in ipairs(opts.columns) do
          local fs = b.cells[c.key]
          fs:SetText(not c.off and c.text and c.text(r) or "")
          if c.fit ~= false then W.Fit(fs) end
          if c.check then b.checks[c.key]:SetChecked(c.check.get(r) and true or false) end
        end
        local picked = opts.selected and opts.selected(r) and true or false
        b.hl:SetShown(picked); b.mark:SetShown(picked)
        b.stripe:SetShown(i % 2 == 0)
        b:Show()
      else b:Hide() end
    end
    for i = n + 1, #self.lines do self.lines[i]:Hide() end
    for _, c in ipairs(opts.columns) do
      local h = self.heads[c.key]
      h.text:SetText(c.label)
      local on = c.key == self.sortKey
      h.arrow:SetShown(on)
      if on then
        h.arrow:ClearAllPoints()
        local tw = h.text:GetStringWidth() or 0
        if (c.justify or "LEFT") == "RIGHT" then h.arrow:SetPoint("RIGHT", h, "RIGHT", -tw - 3, 0)
        else h.arrow:SetPoint("LEFT", h, "LEFT", tw + 3, 0) end
        if self.desc then h.arrow:SetTexCoord(0, 1, 1, 0) else h.arrow:SetTexCoord(0, 1, 0, 1) end
      end
    end
    self.empty:SetText(#rows == 0 and (self.emptyText or opts.empty or "Nothing here") or "")
    self.range:SetText(#rows > n and string.format("%d-%d of %d", self.offset + 1, math.min(self.offset + n, #rows), #rows) or "")
    local more = #rows > n
    self.track:SetShown(more)
    if more then
      local th = self.track:GetHeight() or 0
      if th <= 0 then th = 300 end
      local size = math.max(16, th * n / #rows)
      self.thumb:SetHeight(size)
      self.thumb:ClearAllPoints()
      self.thumb:SetPoint("TOPLEFT", self.track, "TOPLEFT", 0, -(th - size) * self.offset / math.max(1, #rows - n))
    end
    return rows
  end
  -- Re-spread the columns when the box gets its size.
  function t:Layout()
    place()
    for _, c in ipairs(opts.columns) do
      local h = self.heads[c.key]
      h:SetWidth(math.max(1, c.shown)); h:ClearAllPoints(); h:SetPoint("TOPLEFT", c.x, -8); h:SetShown(not c.off)
      for _, b in ipairs(self.lines) do
        local fs = b.cells[c.key]
        fs:ClearAllPoints(); fs:SetPoint("LEFT", c.x - 5, 0); fs:SetWidth(math.max(1, c.shown)); fs:SetShown(not c.off)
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
