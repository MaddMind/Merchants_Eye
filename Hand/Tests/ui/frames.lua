-- A mock of the WoW frame API that keeps layout: sizes, anchors, text and fonts, so the UI harness
-- (Tests/ui.lua) can work out where everything lands on screen, measure text, and find text that
-- spills out of its button, gets cut off, or runs into something else. Not a full emulation: it
-- covers what Hand's UI uses.
local M = {}

local WIDTHS = assert(loadfile("Hand/Tests/ui/metrics.lua"))()
local N_WIDTH = WIDTHS[110]

-- Font objects: size (UI units) and colour.
M.FONTS = {
  GameFontNormal = { 12, "ffd100" }, GameFontHighlight = { 12, "ffffff" }, GameFontDisable = { 12, "808080" },
  GameFontNormalSmall = { 10, "ffd100" }, GameFontHighlightSmall = { 10, "ffffff" }, GameFontDisableSmall = { 10, "808080" },
  GameFontNormalLarge = { 16, "ffd100" }, GameFontHighlightLarge = { 16, "ffffff" },
  NumberFontNormalSmall = { 11, "ffffff" }, NumberFontNormal = { 12, "ffffff" },
}

-- Text with colour codes, textures and links taken out (what is drawn).
function M.Plain(t)
  t = tostring(t or "")
  t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  "):gsub("|H.-|h(.-)|h", "%1"):gsub("||", "|")
  return t
end

function M.TextWidth(text, font)
  local size = (M.FONTS[font] or M.FONTS.GameFontHighlightSmall)[1]
  local w = 0
  for line in (M.Plain(text) .. "\n"):gmatch("(.-)\n") do
    local lw = 0
    for i = 1, #line do
      local b = line:byte(i)
      if b < 128 or b >= 192 then lw = lw + (WIDTHS[b] or N_WIDTH) end -- count a UTF-8 character once
    end
    if lw > w then w = lw end
  end
  return w * size
end

-- How many lines text takes when wrapped at width (greedy, by words, like the game).
function M.WrapLines(text, font, width)
  local n = 0
  for para in (M.Plain(text) .. "\n"):gmatch("(.-)\n") do
    local line = ""
    n = n + 1
    for word in para:gmatch("%S+") do
      local try = line == "" and word or (line .. " " .. word)
      if line ~= "" and M.TextWidth(try, font) > width then n = n + 1; line = word else line = try end
    end
  end
  return n
end

function M.Lines(text)
  local n = 1
  for _ in tostring(text or ""):gmatch("\n") do n = n + 1 end
  return n
end

M.all = {}       -- every object, in creation order
M.named = {}
local Obj = {}
Obj.__index = function(o, k)
  local m = rawget(Obj, k)
  if m then return m end
  if type(k) == "string" and k:match("^%u") then return function() end end -- methods we don't model
  return nil
end
M.Obj = Obj

local function new(kind, parent, name)
  local o = setmetatable({ kind = kind, parent = parent, children = {}, points = {}, shown = true, text = "",
    enabled = true, scripts = {}, id = #M.all + 1 }, Obj)
  if parent then table.insert(parent.children, o) end
  M.all[#M.all + 1] = o
  if name then M.named[name] = o; _G[name] = o; o.fname = name end
  return o
end
M.New = new

-- Frames
function Obj:SetScript(name, fn) self.scripts[name] = fn; if M.onScript then M.onScript(self, name, fn) end end
function Obj:GetScript(name) return self.scripts[name] end
function Obj:HookScript(name, fn)
  local old = self.scripts[name]
  self.scripts[name] = function(...) if old then old(...) end; fn(...) end
end
function Obj:Show() if not self.shown then self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end end
function Obj:Hide()
  if not self.shown then return end
  self.shown = false
  if self.scripts.OnHide then self.scripts.OnHide(self) end
  local fb = M.focus
  if fb and not fb:IsVisible() then fb:ClearFocus() end
end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:IsShown() return self.shown end
function Obj:IsVisible()
  local o = self
  while o do if not o.shown then return false end; o = o.parent end
  return true
end
function Obj:GetParent() return self.parent end
function Obj:SetParent(p)
  if self.parent then for i, c in ipairs(self.parent.children) do if c == self then table.remove(self.parent.children, i); break end end end
  self.parent = p
  if p then table.insert(p.children, self) end
end
function Obj:Enable() self.enabled = true end
function Obj:Disable() self.enabled = false end
function Obj:SetEnabled(v) self.enabled = v and true or false end
function Obj:IsEnabled() return self.enabled end
function Obj:SetSize(w, h) self.w, self.h = w, h end
function Obj:SetWidth(w) self.w = w end
function Obj:SetHeight(h) self.h = h end
function Obj:GetWidth() local r = M.Rect(self); return r and (r.r - r.l) or (self.w or 0) end
function Obj:GetHeight() local r = M.Rect(self); return r and (r.b - r.t) or (self.h or 0) end
function Obj:GetSize() return self:GetWidth(), self:GetHeight() end
function Obj:SetScale(v) self.scale = v end
function Obj:GetScale() return self.scale or 1 end
function Obj:SetAlpha(v) self.alpha = v end
function Obj:GetAlpha() return self.alpha or 1 end
function Obj:SetFrameStrata(s) self.strata = s end
function Obj:SetFrameLevel(l) self.level = l end
function Obj:GetFrameLevel() return self.level or 1 end
function Obj:SetID(i) self.idn = i end
function Obj:GetID() return self.idn or 0 end
function Obj:GetName() return self.fname end
function Obj:EnableMouse(v) self.mouse = v end

local function relOf(self, rel)
  if type(rel) == "string" then rel = M.named[rel] or _G[rel] end
  return rel
end
-- SetPoint(point [, relativeTo [, relativePoint]] [, x, y])
function Obj:SetPoint(point, a, b, c, d)
  local rel, relPoint, x, y
  if type(a) == "number" then x, y = a, b
  elseif type(b) == "number" then rel, x, y = a, b, c
  else rel, relPoint, x, y = a, b, c, d end
  rel = relOf(self, rel)
  if rel == nil then rel = self.parent end
  for i, p in ipairs(self.points) do if p.point == point then table.remove(self.points, i); break end end
  self.points[#self.points + 1] = { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end
function Obj:SetAllPoints(rel)
  rel = relOf(self, rel) or self.parent
  self.points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
                  { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function Obj:ClearAllPoints() self.points = {} end
function Obj:GetPoint(i)
  local p = self.points[i or 1]
  if not p then return nil end
  return p.point, p.rel, p.relPoint, p.x, p.y
end
function Obj:GetNumPoints() return #self.points end

function Obj:CreateFontString(name, layer, template)
  local fs = new("FontString", self, name)
  fs.font, fs.layer, fs.justifyH, fs.wrap = template or "GameFontHighlightSmall", layer, "CENTER", true
  return fs
end
-- Animation groups (LibDBIcon's fade): every method does nothing; CreateAnimation gives another.
local AnimMT = {}
local function anim() return setmetatable({}, AnimMT) end
AnimMT.__index = function(_, k) if k == "CreateAnimation" then return anim end return function() end end
function Obj:CreateAnimationGroup() return anim() end

function Obj:CreateTexture(name, layer)
  local t = new("Texture", self, name)
  t.layer = layer
  return t
end

-- Text
function Obj:SetText(t)
  self.text = t == nil and "" or tostring(t)
  if self.kind == "Button" and self.fs then self.fs.text = self.text end
  if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function Obj:GetText() return self.text end
function Obj:SetFormattedText(f, ...) self:SetText(string.format(f, ...)) end
function Obj:SetFontObject(f) self.font = type(f) == "table" and f.name or f end
function Obj:GetFontObject() return self.font end
function Obj:SetJustifyH(j) self.justifyH = j end
function Obj:SetJustifyV(j) self.justifyV = j end
function Obj:SetWordWrap(v) self.wrap = v and true or false end
function Obj:SetMaxLines(n) self.maxLines = n end
function Obj:SetTextColor(r, g, b) self.color = string.format("%02x%02x%02x", r * 255, g * 255, b * 255) end
function Obj:GetStringWidth() return M.TextWidth(self.text, self.font) end
function Obj:GetStringHeight() return (M.FONTS[self.font] or M.FONTS.GameFontHighlightSmall)[1] * M.Lines(self.text) end

-- Textures
function Obj:SetColorTexture(r, g, b, a) self.colorTex = { r, g, b, a or 1 } end
function Obj:SetTexture(t) self.tex = t end
function Obj:SetTexCoord() end
function Obj:SetVertexColor(r, g, b, a) self.vertex = { r, g, b, a or 1 } end

-- Backdrop
function Obj:SetBackdrop(b) self.backdrop = b end
function Obj:SetBackdropColor(r, g, b, a) self.bg = { r, g, b, a or 1 } end
function Obj:SetBackdropBorderColor(r, g, b, a) self.border = { r, g, b, a or 1 } end

-- Buttons
function Obj:GetFontString() return self.fs end
function Obj:SetFontString(fs) self.fs = fs end
function Obj:SetNormalFontObject(f) if self.fs then self.fs.font = f end; self.normalFont = f end
function Obj:SetHighlightFontObject() end
function Obj:SetDisabledFontObject() end
function Obj:RegisterForClicks() end
function Obj:Click(button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton", false) end end
function Obj:SetChecked(v) self.checked = v and true or false end
function Obj:GetChecked() return self.checked end

-- Scroll frames: the child sits at the top left (scrolled to the top)
function Obj:SetScrollChild(c) self.child = c; c.scrolled = true; c:ClearAllPoints(); c:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end
function Obj:GetScrollChild() return self.child end

-- Edit boxes
function Obj:SetAutoFocus() end
function Obj:SetNumeric(v) self.numeric = v end
-- Keyboard focus, as in the game: one edit box at a time; another box taking it, ClearFocus, or
-- hiding the box (or a parent) drops it and fires OnEditFocusLost.
M.focus = nil
function Obj:SetFocus()
  if M.focus == self then return end
  local old = M.focus
  M.focus = self
  if old and old.scripts.OnEditFocusLost then old.scripts.OnEditFocusLost(old) end
  if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
end
function Obj:ClearFocus()
  if M.focus ~= self then return end
  M.focus = nil
  if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function Obj:HasFocus() return M.focus == self end
-- The player clicks into a box and types: focus, then the text as typed input.
function M.Type(box, text)
  box:SetFocus()
  box.text = tostring(text)
  if box.scripts.OnTextChanged then box.scripts.OnTextChanged(box, true) end
end
function Obj:SetMaxLetters() end
function Obj:HighlightText() end
function Obj:SetCursorPosition() end

-- Templates that give a frame visible parts.
local TEMPLATES = {}
TEMPLATES.UIPanelButtonTemplate = function(o)
  o.isButton = true
  o.fs = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  o.fs:SetPoint("CENTER", o, "CENTER", 0, 0)
  o.fs.buttonText = true
  o.h = 22
end
TEMPLATES.UIPanelCloseButton = function(o) o.w, o.h, o.isClose = 24, 24, true end
TEMPLATES.UICheckButtonTemplate = function(o) o.w, o.h, o.isCheck = 22, 22, true end
TEMPLATES.InputBoxTemplate = function(o) o.isEdit = true; o.font = "GameFontHighlight" end
TEMPLATES.BackdropTemplate = function() end

function M.CreateFrame(kind, name, parent, template)
  local o = new(kind == "EditBox" and "EditBox" or kind, parent or M.UIParent, name)
  o.fname = name
  if kind == "EditBox" then o.isEdit = true; o.font = o.font or "GameFontHighlight" end
  for t in tostring(template or ""):gmatch("[^,%s]+") do if TEMPLATES[t] then TEMPLATES[t](o) end end
  return o
end

-- Layout: each object's rectangle on screen (left, top, right, bottom; y grows downwards).
local H_OF = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local V_OF = { TOPLEFT = 0, TOP = 0, TOPRIGHT = 0, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }

local cache, busy = {}, {}
function M.Invalidate() cache = {} end

local function naturalSize(o)
  if o.kind == "FontString" then
    local size = (M.FONTS[o.font] or M.FONTS.GameFontHighlightSmall)[1]
    return M.TextWidth(o.text, o.font), size * M.Lines(o.text)
  end
  return nil, nil
end

function M.Rect(o)
  if cache[o] then return cache[o] end
  if o == M.UIParent then
    cache[o] = { l = 0, t = 0, r = M.SCREEN_W, b = M.SCREEN_H }
    return cache[o]
  end
  if busy[o] then return nil end
  busy[o] = true
  local hs, vs = {}, {} -- known positions of 0/0.5/1 along each axis
  for _, p in ipairs(o.points) do
    local rr = p.rel and M.Rect(p.rel)
    if rr then
      local px = rr.l + (rr.r - rr.l) * H_OF[p.relPoint] + p.x
      local py = rr.t + (rr.b - rr.t) * V_OF[p.relPoint] - p.y
      hs[H_OF[p.point]] = px
      vs[V_OF[p.point]] = py
    end
  end
  -- Anchored by its middle and an edge on the same axis: the game stretches it between them
  -- (twice as tall or wide as meant), so text lands in the middle of the area, not at the edge.
  o.mixedAnchors = ((vs[0.5] and (vs[0] or vs[1])) or (hs[0.5] and (hs[0] or hs[1]))) and true or nil
  local nw, nh = naturalSize(o)
  local w, h = o.w, o.h
  if (not w or w == 0) and hs[0] and hs[1] then w = hs[1] - hs[0] end
  if (not h or h == 0) and vs[0] and vs[1] then h = vs[1] - vs[0] end
  if o.kind == "FontString" then
    if not w or w == 0 then w = nw end
    if not h or h == 0 then
      h = nh
      -- wrapped text grows downwards
      if o.wrap and w and w > 0 and nw > w + 0.5 then
        local size = (M.FONTS[o.font] or M.FONTS.GameFontHighlightSmall)[1]
        local lines = M.WrapLines(o.text, o.font, w)
        if o.maxLines and o.maxLines > 0 then lines = math.min(lines, o.maxLines) end
        h = size * lines
      end
    end
  end
  w, h = w or 0, h or 0
  local l = hs[0] or (hs[0.5] and hs[0.5] - w / 2) or (hs[1] and hs[1] - w)
  local t = vs[0] or (vs[0.5] and vs[0.5] - h / 2) or (vs[1] and vs[1] - h)
  busy[o] = nil
  if not l or not t then return nil end
  local r = { l = l, t = t, r = l + w, b = t + h }
  cache[o] = r
  return r
end

M.SCREEN_W, M.SCREEN_H = 1100, 700
M.UIParent = new("Frame", nil, "UIParent")
M.UIParent.fname = "UIParent"

return M
