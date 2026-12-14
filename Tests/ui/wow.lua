-- A headless stand-in for WoW's frame API that actually lays things out: anchors, sizes and text
-- widths resolve to screen rectangles, so the UI test can find text that overflows its box and
-- draw each window to an SVG. Text widths come from fontmetrics.lua (an Arial-like font a bit
-- wider than the game's), so the numbers are estimates, erring wide.
local M = {}
local metrics = dofile("Tests/ui/fontmetrics.lua")
local SCREEN_W, SCREEN_H = 1920, 1080
M.SCREEN_W, M.SCREEN_H = SCREEN_W, SCREEN_H

-- Font objects the addon names: size and default colour.
local GOLD, WHITE, GREY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }
M.FONTS = {
  GameFontNormal = { 12, GOLD }, GameFontNormalSmall = { 10, GOLD }, GameFontNormalLarge = { 16, GOLD },
  GameFontNormalHuge = { 20, GOLD }, GameFontHighlight = { 12, WHITE }, GameFontHighlightSmall = { 10, WHITE },
  GameFontHighlightLarge = { 16, WHITE }, GameFontDisable = { 12, GREY }, GameFontDisableSmall = { 10, GREY },
  GameFontDisableLarge = { 16, GREY }, GameFontRed = { 12, { 1, 0.1, 0.1 } }, GameFontGreen = { 12, { 0.1, 1, 0.1 } },
  GameFontNormalMed3 = { 14, GOLD }, GameFontHighlightMedium = { 14, WHITE }, ChatFontNormal = { 14, WHITE },
  NumberFontNormal = { 14, WHITE }, GameTooltipText = { 12, WHITE }, GameFontWhite = { 12, WHITE },
  SystemFont_Shadow_Med1 = { 12, WHITE }, Game11Font = { 11, WHITE },
}
for name in pairs(M.FONTS) do _G[name] = { fontName = name } end

-- Strips colour codes and turns |T..|t / |A..|a markup into their pixel width.
function M.Plain(text) return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function M.TextWidth(text, size)
  text = M.Plain(text)
  local w = 0
  text = text:gsub("|T[^|]*|t", function(tag)
    local _, h, tw = tag:match("^|T([^:|]*):?(%d*):?(%d*)")
    h, tw = tonumber(h), tonumber(tw)
    if not h or h == 0 then h = size end
    w = w + (tw and tw > 0 and tw or h)
    return ""
  end)
  text = text:gsub("|A[^|]*|a", function(tag)
    local h, aw = tag:match("^|A[^:|]*:(%d+):(%d+)")
    w = w + (tonumber(aw) or tonumber(h) or size)
    return ""
  end)
  text = text:gsub("||", "|")
  for i = 1, #text do
    local b = text:byte(i)
    if b >= 32 and b < 127 then w = w + metrics[b] * size
    elseif b >= 192 or b < 128 then w = w + 0.55 * size end -- a UTF-8 lead byte or control: one glyph
  end
  return w
end

-- Greedy word wrap, as the game wraps a bounded font string: returns the lines (raw text, with
-- any colour carried onto the next line).
-- Wraps at spaces; a "\n" in the text starts a new line, as in the game.
function M.WrapLines(text, size, width)
  local lines, colour = {}, nil
  for para in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    local cur = ""
    for word in para:gmatch("%S+") do
      local try = cur == "" and word or (cur .. " " .. word)
      if cur ~= "" and M.TextWidth(try, size) > width then
        lines[#lines + 1] = cur
        cur = (colour and ("|c" .. colour) or "") .. word
      else cur = try end
      for c in word:gmatch("|c(%x%x%x%x%x%x%x%x)") do colour = c end
      if word:find("|r", 1, true) and not word:match("|c%x+[^|]*$") then colour = nil end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
  end
  return lines
end

local all = {}         -- every region, in creation order
M.all = all
local gen = 0          -- bumped on any change that can move something; clears the rect memo
local function touch() gen = gen + 1 end

local Region = {}
Region.__index = function(o, k)
  local m = Region[k]
  if m ~= nil then return m end
  -- Unknown widget methods do nothing, as in the load test.
  if type(k) == "string" and k:match("^%u") and not k:match("^MerchantsEye") then
    return function() end
  end
end

-- Animation groups (LibDBIcon's fade): every method does nothing; CreateAnimation gives another.
local AnimMT = {}
local function anim() return setmetatable({}, AnimMT) end
AnimMT.__index = function(_, k) if k == "CreateAnimation" then return anim end return function() end end
function Region:CreateAnimationGroup() return anim() end

local function new(kind, name, parent)
  local o = setmetatable({ _kind = kind, _name = name, _parent = parent, _points = {}, _shown = true, _children = {},
    _regions = {}, _scripts = {}, _layer = "ARTWORK", _level = 0, _order = #all + 1 }, Region)
  all[#all + 1] = o
  if parent then
    local list = (kind == "FontString" or kind == "Texture" or kind == "Line") and parent._regions or parent._children
    list[#list + 1] = o
  end
  if name then _G[name] = o end
  touch()
  return o
end
M.New = new

-- Geometry ---------------------------------------------------------------------------------
local H = { TOPLEFT = "LEFT", LEFT = "LEFT", BOTTOMLEFT = "LEFT", TOP = "CENTER", CENTER = "CENTER", BOTTOM = "CENTER",
  TOPRIGHT = "RIGHT", RIGHT = "RIGHT", BOTTOMRIGHT = "RIGHT" }
local V = { TOPLEFT = "TOP", TOP = "TOP", TOPRIGHT = "TOP", LEFT = "CENTER", CENTER = "CENTER", RIGHT = "CENTER",
  BOTTOMLEFT = "BOTTOM", BOTTOM = "BOTTOM", BOTTOMRIGHT = "BOTTOM" }

local function resolveRel(o, rel)
  if type(rel) == "string" then rel = _G[rel] end
  if rel == nil then rel = o._parent or M.UIParent end
  return rel
end

function Region:SetPoint(point, a, b, c, d)
  point = point and point:upper() or "CENTER"
  local rel, relPoint, x, y
  if type(a) == "number" or a == nil and type(b) == "number" then rel, relPoint, x, y = nil, point, a, b
  elseif type(b) == "number" then rel, relPoint, x, y = a, point, b, c
  else rel, relPoint, x, y = a, b or point, c, d end
  if not (H[point]) then return end
  -- one anchor per point name, as in the game
  for i, p in ipairs(self._points) do if p.point == point then table.remove(self._points, i); break end end
  self._points[#self._points + 1] = { point = point, rel = resolveRel(self, rel), relPoint = (relPoint or point):upper(), x = x or 0, y = y or 0 }
  touch()
end
function Region:ClearAllPoints() self._points = {}; touch() end
function Region:SetAllPoints(rel)
  rel = resolveRel(self, rel)
  self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0); self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
end
function Region:GetNumPoints() return #self._points end
function Region:GetPoint(i)
  local p = self._points[i or 1]
  if p then return p.point, p.rel, p.relPoint, p.x, p.y end
end
function Region:SetWidth(w) self._w = w; touch() end
function Region:SetHeight(h) self._h = h; touch() end
function Region:SetSize(w, h) self._w, self._h = w, h; touch() end

-- The natural size of a region with no explicit one (text measures itself).
local function naturalW(o)
  if o._w then return o._w end
  if o._kind == "FontString" then return M.TextWidth(o._text, o._size or 12) end
end
local function naturalH(o)
  if o._h then return o._h end
  if o._kind == "FontString" then
    local size = o._size or 12
    if o._wrap and o._wrapW and o._wrapW > 0 then
      local lines = math.max(1, #M.WrapLines(o._text, size, o._wrapW))
      if o._maxLines and o._maxLines > 0 then lines = math.min(lines, o._maxLines) end
      return lines * (size + 2)
    end
    return size + 2
  end
end

local memo, memoGen, busy = {}, -1, {}
-- Returns left, right, bottom, top in screen pixels (y up, as WoW), or nil when unresolved.
function M.Rect(o)
  if o == M.UIParent then return 0, SCREEN_W, 0, SCREEN_H end
  if memoGen ~= gen then memo, memoGen = {}, gen end
  local m = memo[o]
  if m then return m[1], m[2], m[3], m[4] end
  if busy[o] then return nil end
  busy[o] = true
  local l, r, cx, t, b, cy
  for _, p in ipairs(o._points) do
    local rl, rr, rb, rt = M.Rect(p.rel)
    if rl then
      local hx = H[p.relPoint] == "LEFT" and rl or H[p.relPoint] == "RIGHT" and rr or (rl + rr) / 2
      local vy = V[p.relPoint] == "TOP" and rt or V[p.relPoint] == "BOTTOM" and rb or (rb + rt) / 2
      local x, y = hx + p.x, vy + p.y
      local hp, vp = H[p.point], V[p.point]
      if hp == "LEFT" then l = x elseif hp == "RIGHT" then r = x else cx = x end
      if vp == "TOP" then t = y elseif vp == "BOTTOM" then b = y else cy = y end
    end
  end
  local w
  if not (l and r) then w = naturalW(o) end
  if l and r then
  elseif l and w then r = l + w
  elseif r and w then l = r - w
  elseif cx and w then l, r = cx - w / 2, cx + w / 2
  elseif l then r = l elseif r then l = r end
  if o._kind == "FontString" and l and r then o._wrapW = r - l end
  local h
  if not (t and b) then h = naturalH(o) end
  if t and b then
  elseif t and h then b = t - h
  elseif b and h then t = b + h
  elseif cy and h then b, t = cy - h / 2, cy + h / 2
  elseif t then b = t elseif b then t = b end
  busy[o] = nil
  if not (l and t) then return nil end
  memo[o] = { l, r, b, t }
  return l, r, b, t
end
function Region:GetLeft() local l = M.Rect(self); return l end
function Region:GetRight() local _, r = M.Rect(self); return r end
function Region:GetBottom() local _, _, b = M.Rect(self); return b end
function Region:GetTop() local _, _, _, t = M.Rect(self); return t end
function Region:GetWidth() local l, r = M.Rect(self); if l then return r - l end return self._w or 0 end
function Region:GetHeight() local _, _, b, t = M.Rect(self); if b then return t - b end return self._h or 0 end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetCenter() local l, r, b, t = M.Rect(self); if l then return (l + r) / 2, (b + t) / 2 end end
function Region:GetRect() local l, r, b, t = M.Rect(self); if l then return l, b, r - l, t - b end end
function Region:GetEffectiveScale() return 1 end
function Region:GetScale() return 1 end

-- Visibility and scripts ---------------------------------------------------------------------
function Region:IsShown() return self._shown end
function Region:IsVisible()
  local o = self
  while o do if not o._shown then return false end; o = o._parent end
  return true
end
local function fire(o, name, ...) local fn = o._scripts[name]; if fn then return fn(o, ...) end end
M.Fire = fire
local function showChain(o, name)
  -- OnShow / OnHide reach shown descendants whose visibility changed
  fire(o, name)
  for _, c in ipairs(o._children) do if c._shown then showChain(c, name) end end
end
function Region:Show()
  if self._shown then return end
  self._shown = true; touch()
  if not self._parent or self._parent:IsVisible() then showChain(self, "OnShow") end
end
function Region:Hide()
  if not self._shown then return end
  local was = self:IsVisible()
  self._shown = false; touch()
  if was then showChain(self, "OnHide") end
  -- As in the game, a focused edit box that is hidden (itself or a parent) loses focus.
  local fb = M.focus
  if fb and not fb:IsVisible() then M.focus = nil; fire(fb, "OnEditFocusLost") end
end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:SetScript(name, fn) self._scripts[name] = fn end
function Region:GetScript(name) return self._scripts[name] end
function Region:HookScript(name, fn)
  local old = self._scripts[name]
  self._scripts[name] = old and function(...) old(...); fn(...) end or fn
end
-- A disabled button ignores clicks, as in the game.
function Region:Click(...) if self._enabled == false then return end return fire(self, "OnClick", ...) end
function Region:GetName() return self._name end
function Region:GetDebugName() return self._name or self._kind end
function Region:GetParent() return self._parent end
function Region:SetParent(p)
  if self._parent then
    for _, list in ipairs({ self._parent._children, self._parent._regions }) do
      for i, c in ipairs(list) do if c == self then table.remove(list, i); break end end
    end
  end
  self._parent = p
  if p then p._children[#p._children + 1] = self end
  touch()
end
function Region:GetChildren() return table.unpack and table.unpack(self._children) or unpack(self._children) end
function Region:GetRegions() return unpack(self._regions) end
function Region:GetObjectType() return self._kind end
function Region:IsObjectType(k) return self._kind == k end
function Region:IsForbidden() return false end
function Region:SetFrameLevel(l) self._level = l end
-- Stacking: a toplevel window comes above the others when clicked; Raise puts it on top now.
M.raises = 0
function Region:SetToplevel(v) self._toplevel = v and true or false end
function Region:IsToplevel() return self._toplevel or false end
function Region:Raise() M.raises = M.raises + 1; self._raisedAt = M.raises end
function Region:GetFrameLevel() return self._level end
function Region:SetFrameStrata(s) self._strata = s end
function Region:GetFrameStrata() return self._strata or "MEDIUM" end
function Region:SetAlpha(a) self._alpha = a end
function Region:GetAlpha() return self._alpha or 1 end
function Region:IsMouseOver() return false end
function Region:SetEnabled(v) self._enabled = v and true or false end
function Region:Enable() self._enabled = true end
function Region:Disable() self._enabled = false end
function Region:IsEnabled() return self._enabled ~= false end
function Region:RegisterEvent(e) M.registered[e] = M.registered[e] or {}; M.registered[e][self] = true end
function Region:UnregisterEvent(e) if M.registered[e] then M.registered[e][self] = nil end end
M.registered = {}
function M.FireEvent(e, ...)
  local list = {}
  for f in pairs(M.registered[e] or {}) do list[#list + 1] = f end
  table.sort(list, function(a, b) return a._order < b._order end)
  for _, f in ipairs(list) do fire(f, "OnEvent", e, ...) end
end

-- Backdrops, textures, lines -----------------------------------------------------------------
function Region:SetBackdrop(b) self._backdrop = b end
function Region:SetBackdropColor(r, g, b, a) self._bg = { r, g, b, a or 1 } end
function Region:SetBackdropBorderColor(r, g, b, a) self._border = { r, g, b, a or 1 } end
function Region:CreateTexture(name, layer, _, sub)
  local t = new("Texture", name, self); t._layer = layer or "ARTWORK"; t._sub = sub or 0; return t
end
-- What the renders need to draw a texture as the game would: its part of the file, tint, grey.
function Region:SetTexCoord(...) self._tc = { ... } end
function Region:SetVertexColor(r, g, b, a) self._vc = { r or 1, g or 1, b or 1, a or 1 } end
function Region:SetDesaturated(v) self._desat = v and true or false end
function Region:CreateLine(name, layer)
  local t = new("Line", name, self); t._layer = layer or "ARTWORK"; return t
end
function Region:SetColorTexture(r, g, b, a) self._color = { r, g, b, a or 1 }; self._file = nil end
function Region:SetTexture(f) self._file = f; if f then self._color = nil end end
function Region:SetAtlas(a) self._file = a end
function Region:GetTexture() return self._file end
function Region:SetStartPoint(_, rel, x, y) self._lineFrom = { rel, x, y } end
function Region:SetEndPoint(_, rel, x, y) self._lineTo = { rel, x, y } end
function Region:SetThickness(t) self._thick = t end
function Region:GetNormalTexture() return self._normalTex end

-- Text -------------------------------------------------------------------------------------
local function applyFont(fs, template)
  local f = M.FONTS[template or "GameFontNormal"] or { 12, WHITE }
  fs._template, fs._size, fs._fontColor = template, f[1], f[2]
end
function Region:CreateFontString(name, layer, template)
  local fs = new("FontString", name, self)
  fs._layer, fs._text, fs._wrap, fs._justify = layer or "ARTWORK", "", true, "CENTER"
  applyFont(fs, template)
  return fs
end
function Region:SetFontObject(obj)
  local name = type(obj) == "table" and obj.fontName or obj
  applyFont(self, name); touch()
end
function Region:SetFont(path, size, flags) self._size, self._fontPath, self._flags = size or self._size, path, flags; touch() end
function Region:GetFont() return self._fontPath or "Fonts\\FRIZQT__.TTF", self._size or 12, self._flags or "" end
function Region:SetText(t)
  if self._kind == "Button" or self._kind == "CheckButton" then
    local fs = self._fontString
    if not fs then fs = self:CreateFontString(nil, "OVERLAY", "GameFontNormal"); fs:SetPoint("CENTER"); self._fontString = fs end
    fs:SetText(t); return
  end
  self._text = t == nil and "" or tostring(t)
  touch()
  if self._kind == "EditBox" then fire(self, "OnTextChanged", false) end
end
function Region:SetFormattedText(f, ...) self:SetText(string.format(f, ...)) end
function Region:GetText()
  if self._kind == "Button" or self._kind == "CheckButton" then return self._fontString and self._fontString._text end
  return self._text
end
function Region:SetFontString(fs) self._fontString = fs end
function Region:GetFontString() return self._fontString end
function Region:SetTextColor(r, g, b) self._textColor = { r, g, b } end
function Region:GetTextColor() local c = self._textColor or self._fontColor or WHITE; return c[1], c[2], c[3] end
function Region:SetJustifyH(j) self._justify = j end
function Region:SetJustifyV(j) self._justifyV = j end
function Region:SetWordWrap(v) self._wrap = v and true or false; touch() end
function Region:GetStringWidth() return M.TextWidth(self._text, self._size or 12) end
function Region:GetUnboundedStringWidth() return self:GetStringWidth() end
function Region:GetStringHeight() return (self._size or 12) + 2 end
function Region:SetMaxLines(n) self._maxLines = n; touch() end

-- Edit boxes, check buttons, scroll frames ------------------------------------------------------
function Region:SetChecked(v) self._checked = v and true or false end
function Region:GetChecked() return self._checked end
function Region:SetAutoFocus() end
-- Keyboard focus: one edit box at a time. Clicking a button does not take it (as in the game);
-- another box taking it, or ClearFocus, fires OnEditFocusLost.
M.focus = nil
function Region:SetFocus()
  if M.focus == self then return end
  local old = M.focus
  M.focus = self
  if old then fire(old, "OnEditFocusLost") end
  fire(self, "OnEditFocusGained")
end
function Region:ClearFocus()
  if M.focus ~= self then return end
  M.focus = nil
  fire(self, "OnEditFocusLost")
end
function Region:HasFocus() return M.focus == self end
-- The player clicks into a box and types: focus, then the text as typed input.
function M.Type(box, text)
  box:SetFocus()
  box._text = tostring(text); touch()
  fire(box, "OnTextChanged", true)
end
function Region:SetNumeric(v) self._numeric = v and true or false end
function Region:IsNumeric() return self._numeric end
function Region:SetNumber(n) self:SetText(tostring(n)) end
function Region:GetNumber() return tonumber(self._text) or 0 end
function Region:SetScrollChild(c) self._scrollChild = c; c._parent = self; c:ClearAllPoints(); c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0); self._clips = true end
function Region:GetScrollChild() return self._scrollChild end
function Region:SetVerticalScroll(v) self._vscroll = v end
function Region:GetVerticalScroll() return self._vscroll or 0 end
function Region:GetVerticalScrollRange() return 0 end
function Region:SetClipsChildren(v) self._clips = v end
function Region:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Region:SetValue(v) self._value = v; fire(self, "OnValueChanged", v) end
function Region:GetValue() return self._value or 0 end

-- Templates: just enough of the game's to size and label things as it does.
local TEMPLATES = {}
TEMPLATES.UIPanelButtonTemplate = function(f)
  local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); fs:SetPoint("CENTER", f, "CENTER", 0, 0)
  f._fontString, f.Text = fs, fs
  f._isPanelButton = true
end
TEMPLATES.UIPanelCloseButton = function(f) f:SetSize(32, 32); f._isClose = true end
TEMPLATES.InputBoxTemplate = function(f) f._size = 14; f._text = ""; f._isEditBox = true end
TEMPLATES.UICheckButtonTemplate = function(f)
  f:SetSize(32, 32)
  local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); fs:SetPoint("LEFT", f, "RIGHT", 0, 1)
  f._text, f.Text = nil, fs
end
TEMPLATES.UIPanelScrollFrameTemplate = function(f)
  f.ScrollBar = new("Slider", nil, f); f.ScrollBar:SetWidth(16)
  f.ScrollBar:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, -16); f.ScrollBar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 6, 16)
  f._clips = true
end
TEMPLATES.BackdropTemplate = function() end

function M.CreateFrame(kind, name, parent, template)
  if type(parent) == "string" then parent = _G[parent] end
  local f = new(kind or "Frame", name, parent or nil)
  if kind == "EditBox" then f._text = ""; f._size = 14 end
  for t in tostring(template or ""):gmatch("[^,%s]+") do if TEMPLATES[t] then TEMPLATES[t](f) end end
  return f
end

M.UIParent = new("Frame", "UIParent")
M.UIParent._w, M.UIParent._h = SCREEN_W, SCREEN_H

-- Timers: a short one (0.3 s or less) runs at the next Settle; a longer one waits until the
-- clock is moved past it with M.Advance(seconds). GetTime and time() follow M.clock.
M.timers, M.later, M.clock = {}, {}, 0
function M.After(d, fn)
  if (d or 0) <= 0.3 then M.timers[#M.timers + 1] = fn
  else M.later[#M.later + 1] = { at = M.clock + d, fn = fn } end
end
function M.Advance(seconds)
  M.clock = M.clock + seconds
  local due, keep = {}, {}
  for _, t in ipairs(M.later) do if t.at <= M.clock then due[#due + 1] = t else keep[#keep + 1] = t end end
  M.later = keep
  table.sort(due, function(a, b) return a.at < b.at end)
  for _, t in ipairs(due) do t.fn() end
  M.Settle()
end

-- Runs OnSizeChanged for every frame whose size changed since last time, until nothing moves
-- (tables redraw their rows on it), then any C_Timer callbacks that came due.
function M.Settle()
  for _ = 1, 6 do
    local moved = false
    for _, o in ipairs(all) do
      if o._scripts.OnSizeChanged and o:IsVisible() then
        local w, h = o:GetWidth(), o:GetHeight()
        if o._lastW ~= w or o._lastH ~= h then
          o._lastW, o._lastH = w, h
          moved = true
          o._scripts.OnSizeChanged(o, w, h)
        end
      end
    end
    local due = M.timers; M.timers = {}
    for _, fn in ipairs(due) do fn(); moved = true end
    if not moved then break end
  end
end

return M
