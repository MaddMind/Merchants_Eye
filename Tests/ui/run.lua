-- UI test: loads Merchant's Eye against a mock WoW that does real layout (Tests/ui/wow.lua), fills
-- it with sample data (Tests/ui/data.lua), opens every window, tab and view, and checks for text
-- that is cut off, spills out of its box, or overlaps other text. Each screen is also written as
-- an SVG to Tests/ui/out/ (node Tests/ui/render.js turns them into PNGs to look at).
--
-- Run from the addon folder: lua5.1 Tests/ui/run.lua [--strict]
-- Text widths are estimates from a font a little wider than the game's, so a near miss is
-- reported as a warning; --strict makes warnings fail too.
local M = dofile("Tests/ui/wow.lua")
-- EYE_UI_DATA=showcase draws the screens with Tests/ui/showcase.lua's data (believable prices, plain
-- names, drawn stand-ins for game icons) into Tests/ui/out/showcase/, for the addon's store page.
-- The checks are written for the test data, so the showcase only reports what they find.
local SHOWCASE = os.getenv("EYE_UI_DATA") == "showcase"
local D = dofile(SHOWCASE and "Tests/ui/showcase.lua" or "Tests/ui/data.lua")
local strict = arg and arg[1] == "--strict"
-- EYE_THEME=slate draws every screen in that theme, into Tests/ui/out/slate/.
local THEME = os.getenv("EYE_THEME")
local OUT = "Tests/ui/out/" .. (SHOWCASE and "showcase/" or "") .. (THEME and THEME ~= "" and THEME ~= "lantern" and (THEME .. "/") or "")
os.execute("mkdir -p " .. OUT)

-- Globals the addon reads --------------------------------------------------------------------
CreateFrame, UIParent = M.CreateFrame, M.UIParent
UISpecialFrames = {}
Minimap = M.CreateFrame("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
GameTooltip = M.CreateFrame("GameTooltip", "GameTooltip", UIParent)
function GameTooltip:AddLine() end; function GameTooltip:AddDoubleLine() end; function GameTooltip:NumLines() return 0 end
function GameTooltip:IsOwned() return false end
function time(t) if t then return os.time(t) end return D.NOW + math.floor(M.clock) end
date = os.date
function GetTime() return 1000 + M.clock end
function GetMoney() return D.MONEY end
function GetServerTime() return D.NOW end
function IsShiftKeyDown() return false end; function IsAltKeyDown() return false end; function IsControlKeyDown() return false end
C_Timer = { After = function(d, fn) M.After(d, fn) end, -- long ones wait for M.Advance
  NewTicker = function() return { Cancel = function() end } end, NewTimer = function() return { Cancel = function() end } end }
function hooksecurefunc(t, name, fn)
  if type(t) == "string" then t, name, fn = _G, t, name end
  local orig = t[name]; t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
C_AddOns = { GetAddOnMetadata = function() return "ui-test" end, IsAddOnLoaded = function() return false end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
SlashCmdList = {}
Enum = { CraftingReagentType = { Basic = 1 }, TooltipDataType = { Item = 0 }, TooltipDataLineType = { None = 0, SellPrice = 11 },
  AuctionHouseSortOrder = { Price = 0 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 } }
TooltipDataProcessor = { AddTooltipPostCall = function() end, AddTooltipPreCall = function() end, AddLinePostCall = function() end }
NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS, BANK_CONTAINER, NUM_BANKBAGSLOTS = 4, 5, -1, 6

local function item(id) return D.ITEMS[id] end
C_Item = {
  GetItemNameByID = function(id) return item(id) and item(id)[1] end,
  GetItemInfo = function(id)
    local it = item(id); if not it then return nil end
    return it[1], "|cff|Hitem:" .. id .. "|h[" .. it[1] .. "]|h|r", it[2], it[3], 1, "", "", it[6], it[5], D.Icon(id), it[7], it[4]
  end,
  GetItemInfoInstant = function(id) local it = item(id); if it then return id, "", "", it[5], D.Icon(id), it[4], 0 end end,
  GetItemQualityByID = function(id) return item(id) and item(id)[2] end,
  GetItemIconByID = function(id) return D.Icon(id) end,
  GetItemCount = function(id) local h = D.HOLDINGS[D.ME_KEY]; return (h.bags[id] or 0) + 0 end,
  GetDetailedItemLevelInfo = function(id) return item(id) and item(id)[3] end,
  RequestLoadItemDataByID = function() end,
}
local recipes = D.RECIPES
C_TradeSkillUI = {
  GetRecipeInfo = function(rid) local r = recipes[rid]; if r then return { recipeID = rid, relativeDifficulty = r[4], learned = true, name = item(r[1])[1] } end end,
  GetRecipeSchematic = function(rid)
    local r = recipes[rid]; if not r then return nil end
    local slots = {}
    for _, g in ipairs(r[3]) do slots[#slots + 1] = { reagentType = 1, quantityRequired = g[2], reagents = { { itemID = g[1] } } } end
    return { outputItemID = r[1], quantityMin = r[2], quantityMax = r[2], reagentSlotSchematics = slots }
  end,
  GetAllRecipeIDs = function() return { 77, 78, 79, 80, 81 } end,
}
AHledgerAPI = { VERSION = 1, CREDIT = "Prices from AHledger (ahledger.com)",
  GetMarket = function() return D.MARKET[1] end, GetMarketLabel = function() return D.MARKET[2] end,
  GetPrice = function(id)
    local it = item(id); if not it or not it[8] then return nil end
    return { minBuyout = it[8], median = math.floor(it[8] * 1.04), updated = D.NOW - 3600, soldPerDay = it[9], quantity = it[10] or 40,
      median7d = it[8], median30d = math.floor(it[8] * 1.1), low30d = math.floor(it[8] * 0.8), high30d = math.floor(it[8] * 1.5) }
  end,
  IsScannerOnly = function() return true end, RequestScannerOnly = function() return "on" end,
  GetTableInfo = function() return { market = D.MARKET[1], count = #D.ITEMS, updated = D.NOW - 3600 } end,
  GetAddonVersion = function() return "0.15.1" end }

-- Bags: slot contents from the sample character's bag holdings.
local bagSlots = {}
do
  local ids = {}
  for id in pairs(D.HOLDINGS[D.ME_KEY].bags) do ids[#ids + 1] = id end
  table.sort(ids)
  for i, id in ipairs(ids) do bagSlots["0:" .. i] = { itemID = id, stackCount = D.HOLDINGS[D.ME_KEY].bags[id], hyperlink = "item:" .. id } end
end
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
  GetContainerItemInfo = function(b, s) return bagSlots[b .. ":" .. s] end, UseContainerItem = function() end }
function UnitName() return D.ME end
function GetRealmName() return D.REALM end
function GetNormalizedRealmName() return D.REALM end
if D.RULESET then -- Forever: no realm name, the ruleset stands in for it (Core/Faction.lua)
  function RegionalUniqueNamesEnabled() return true end
  Enum.GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 }
  C_GameRules = { IsGameRuleActive = function(rule) return D.RULESET == "PvP" and rule == 1 end }
end
if D.FACTION then UnitFactionGroup = function() return D.FACTION end end

-- The profession window: a frame where the game puts it, its recipe list rows, and the schematic.
ProfessionsFrame = M.CreateFrame("Frame", "ProfessionsFrame", UIParent)
ProfessionsFrame:SetSize(942, 658); ProfessionsFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -120)
local recipeRows = {}
ScrollBoxListMixin = { Event = { OnInitializedFrame = "init" } }
local scrollBox = { callbacks = {} }
function scrollBox:RegisterCallback(e, fn) self.callbacks[e] = fn end
function scrollBox:ForEachFrame(fn) for _, r in ipairs(recipeRows) do fn(r.frame, r.node) end end
local form = {}
function form.Init() end
ProfessionsFrame.CraftingPage = { RecipeList = { ScrollBox = scrollBox }, SchematicForm = form }
ProfessionsRecipeListRecipeMixin = { OnEnter = function() end }
local listBox = M.CreateFrame("Frame", nil, ProfessionsFrame)
listBox:SetPoint("TOPLEFT", 8, -90); listBox:SetSize(274, 520)
for i, rid in ipairs({ 77, 78, 79, 80 }) do
  local row = M.CreateFrame("Button", nil, listBox)
  row:SetHeight(20); row:SetPoint("TOPLEFT", 0, -(i - 1) * 20); row:SetPoint("TOPRIGHT", 0, -(i - 1) * 20)
  row.Label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  row.Label:SetPoint("LEFT", row, "LEFT", 22, 0); row.Label:SetWidth(240); row.Label:SetWordWrap(false); row.Label:SetJustifyH("LEFT")
  row.Label:SetText(C_TradeSkillUI.GetRecipeInfo(rid).name)
  local node = { GetData = function() return { recipeInfo = { recipeID = rid } } end }
  recipeRows[#recipeRows + 1] = { frame = row, node = node }
end

-- Load the addon in .toc order -----------------------------------------------------------------
local ns = {}
for line in io.open("MerchantsEye.toc"):read("*a"):gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns) end
end
if THEME and THEME ~= "" then MerchantsEyeDB = { settings = { appearance = { theme = THEME } } } end
M.FireEvent("ADDON_LOADED", "MerchantsEye")
assert(not THEME or THEME == "" or ns.Widgets.theme == THEME, "unknown theme " .. tostring(THEME))
M.FireEvent("PLAYER_LOGIN")
M.Settle()

-- Sample saved data ----------------------------------------------------------------------------
D.Ledger(ns.db.ledger, ns.Ledger)
for who, places in pairs(D.HOLDINGS) do
  for place, counts in pairs(places) do ns.Holdings.Set(ns.db.holdings, who, place, counts, D.NOW - 7200) end
end
for who, gold in pairs(D.GOLD) do ns.Report.RecordGold(ns.db.gold, who, gold, D.NOW - 3600) end
for _, l in ipairs(D.LIST_RECIPES) do
  local r = D.RECIPES[l[1]]
  local reagents = {}
  for _, g in ipairs(r[3]) do reagents[#reagents + 1] = { id = g[1], qty = g[2] } end
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = l[1], outputID = r[1], crafts = l[2], reagents = reagents }, 1)
end
for id, v in pairs(D.VENDOR) do ns.db.vendor[id] = { p = v.p, t = D.NOW - 3600, who = v.who, limited = v.limited } end
-- a material you craft (Bolt of Runecloth from Runecloth), known from the profession window
M.FireEvent("TRADE_SKILL_SHOW"); M.FireEvent("TRADE_SKILL_LIST_UPDATE")
ns.Lists.Add(ns.db.lists, nil, D.LIST_ITEMS, 1)

-- Checks ---------------------------------------------------------------------------------------
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local problems, warnings, screens = {}, {}, {}

-- Minimap button: LibDBIcon puts it just outside the minimap's real edge (half its width plus
-- 5), and again when a minimap addon resizes the map and asks it to (SetButtonRadius), as
-- OpenMap does. The old hand-made button sat 80 px out whatever the size, so inside a big map.
do
  local DBIcon = LibStub("LibDBIcon-1.0")
  local function out()
    local b = _G.LibDBIcon10_MerchantsEye
    local bx, by = b:GetCenter(); local mx, my = Minimap:GetCenter()
    if not bx then return -1 end
    return math.sqrt((bx - mx) ^ 2 + (by - my) ^ 2)
  end
  local function want(d, msg) if math.abs(out() - d) > 0.5 then problems[#problems + 1] = { screen = "minimap", msg = msg .. ": " .. out() } end end
  want(75, "button not on a 140 px minimap's edge")
  Minimap:SetSize(260, 260); DBIcon:SetButtonRadius(DBIcon.radius); M.Settle()
  want(135, "button not on a 260 px minimap's edge")
  Minimap:SetSize(140, 140); DBIcon:SetButtonRadius(DBIcon.radius); M.Settle()
end
local function rect(o) local l, r, b, t = M.Rect(o); return l and { l = l, r = r, b = b, t = t } end
local function plain(t) return (M.Plain(t):gsub("|T[^|]*|t", "##"):gsub("|A[^|]*|a", "##")) end
local function label(fs) local t = plain(fs._text or ""); return #t > 40 and (t:sub(1, 37) .. "...") or t end
local function path(o)
  local bits = {}
  while o and o ~= UIParent do bits[#bits + 1] = o._name or o._kind; o = o._parent end
  local out = {}
  for i = #bits, 1, -1 do if not bits[i]:match("^%u%l+$") or i == 1 or i == #bits then out[#out + 1] = bits[i] end end
  return table.concat(out, ">")
end
-- Is a fontstring's box bounded horizontally (two anchors or a set width)?
local function bounded(fs)
  if fs._w then return true end
  local hasL, hasR = false, false
  for _, p in ipairs(fs._points) do
    local h = p.point
    if h:find("LEFT") then hasL = true elseif h:find("RIGHT") then hasR = true end
  end
  return hasL and hasR
end
-- Where the glyphs actually land: a bounded box draws its text per justify, cut at the box.
local function inked(fs)
  local r = rect(fs); if not r then return nil end
  local w = fs:GetStringWidth()
  if not bounded(fs) or w >= r.r - r.l then
    if bounded(fs) then return r end
    return r
  end
  local j = fs._justify or "CENTER"
  if j == "LEFT" then return { l = r.l, r = r.l + w, b = r.b, t = r.t }
  elseif j == "RIGHT" then return { l = r.r - w, r = r.r, b = r.b, t = r.t } end
  local c = (r.l + r.r) / 2
  return { l = c - w / 2, r = c + w / 2, b = r.b, t = r.t }
end
-- The nearest clipping ancestor's rect (scroll frames), or nil.
local function clipOf(o)
  local p = o._parent
  while p do if p._clips then return rect(p) end; p = p._parent end
end
-- The box a piece of text must stay inside: its nearest ancestor that draws something (a
-- backdrop, a button, an edit box) or the screen's root window.
local function container(o, root)
  local p = o._parent
  while p and p ~= root do
    if p._backdrop or p.eyeSkin or p._isPanelButton or p._kind == "EditBox" or (p._kind == "Button" and p._fontString == o) then return p end
    p = p._parent
  end
  return root
end

local function visibleText(root)
  local list = {}
  local function walk(f)
    if not f._shown then return end
    for _, r in ipairs(f._regions) do
      if r._kind == "FontString" and r._shown and plain(r._text):match("%S") then list[#list + 1] = r end
    end
    for _, c in ipairs(f._children) do walk(c) end
  end
  walk(root)
  return list
end

local function report(screen, level, fs, msg)
  local entry = { screen = screen, fs = fs, msg = msg, level = level }
  if level == "error" then problems[#problems + 1] = entry else warnings[#warnings + 1] = entry end
  return entry
end

-- Estimates can be off by a few pixels: an overflow under SLACK px (or, for a cut-off, within the
-- test font's extra width) is a warning, not an error.
local SLACK = 3
local function checkScreen(name, root)
  local found = {}
  local texts = visibleText(root)
  for _, fs in ipairs(texts) do
    local r = rect(fs)
    local clip = clipOf(fs)
    if r and not (clip and (r.t < clip.b or r.b > clip.t)) then
      local w = fs:GetStringWidth()
      local box = r.r - r.l
      -- 1. cut off: text wider than its bounded box (the game shows "..." or chops it)
      if bounded(fs) and not fs._wrap and w > box + 0.5 then
        -- the test font runs ~10% wide, so only a clear miss is an error
        found[#found + 1] = report(name, (w * 0.92 > box + SLACK) and "error" or "warn", fs,
          string.format("cut off: \"%s\" needs %.0f px, has %.0f", label(fs), w, box))
      end
      -- 1b. wrapped text taller than a box whose height is fixed
      if bounded(fs) and fs._wrap and (fs._h or #fs._points >= 2) then
        local lines = #M.WrapLines(fs._text, fs._size or 12, box)
        local need = lines * ((fs._size or 12) + 2)
        local have = r.t - r.b
        if lines > 1 and need > have + 2 then
          found[#found + 1] = report(name, "error", fs, string.format("wraps to %d lines but only has room for %d: \"%s\"", lines, math.max(1, math.floor(have / ((fs._size or 12) + 2))), label(fs)))
        end
      end
      -- 2. spills out of the box it sits in
      local c = container(fs, root)
      local cr = rect(c)
      local ink = inked(fs)
      if cr and ink and not (c == root and fs._parent ~= root and false) then
        local inset = c._isPanelButton and 6 or (c.eyeButton and 4) or (c._kind == "EditBox" and 2 or 0)
        local over = math.max(cr.l + inset - ink.l, ink.r - (cr.r - inset))
        if over > 0.5 then
          found[#found + 1] = report(name, over > SLACK and "error" or "warn", fs,
            string.format("sticks out of its %s by %.0f px: \"%s\"", c._kind == "Button" and "button" or "box", over, label(fs)))
        end
      end
    end
  end
  -- 4. controls on top of each other (a search box over tabs, buttons over buttons)
  local controls = {}
  local function walk(f)
    if not f._shown then return end
    if f ~= root and (f._kind == "EditBox" or f._isPanelButton or f.eyeButton or f._isClose or f._kind == "CheckButton" or (f._kind == "Button" and (f._backdrop or f.eyeSkin))) then
      controls[#controls + 1] = f
    end
    for _, c in ipairs(f._children) do walk(c) end
  end
  walk(root)
  local function related(a, b)
    local p = a; while p do if p == b then return true end; p = p._parent end
    p = b; while p do if p == a then return true end; p = p._parent end
  end
  -- a control inside a scroll frame only shows within it: only that part can overlap
  local function shown(c)
    local r, cl = rect(c), clipOf(c)
    if r and cl then
      r = { l = math.max(r.l, cl.l), r = math.min(r.r, cl.r), t = math.min(r.t, cl.t), b = math.max(r.b, cl.b) }
      if r.r <= r.l or r.t <= r.b then return nil end
    end
    return r
  end
  for i = 1, #controls do
    local a = shown(controls[i])
    for j = i + 1, #controls do
      local b = a and shown(controls[j])
      if b and not related(controls[i], controls[j]) then
        local ox = math.min(a.r, b.r) - math.max(a.l, b.l)
        local oy = math.min(a.t, b.t) - math.max(a.b, b.b)
        if ox > 1 and oy > 1 then
          local function what(c) return c._kind == "EditBox" and "search/edit box" or (c._fontString and ("\"" .. plain(c._fontString._text) .. "\"") or c._kind) end
          found[#found + 1] = report(name, "error", controls[i]._fontString or controls[i],
            string.format("controls overlap by %.0f x %.0f px: %s / %s", ox, oy, what(controls[i]), what(controls[j])))
        end
      end
    end
  end
  -- 5. text under a scroll bar (a list's slim track, or a scroll frame's bar). A list's track is
  -- checked even while hidden: it shows as soon as the list gets longer than the box.
  local bars = {}
  local function findBars(f)
    if f.eyeScrollbar or f._kind == "Slider" and f._parent and f._parent.ScrollBar == f then bars[#bars + 1] = f end
    for _, c in ipairs(f._children) do if c._shown or c.eyeScrollbar then findBars(c) end end
  end
  findBars(root)
  for _, bar in ipairs(bars) do
    local br = rect(bar)
    for _, fs in ipairs(br and texts or {}) do
      local ink = inked(fs)
      local inside = false
      local p = fs._parent; while p do if p == bar then inside = true end; p = p._parent end
      if ink and not inside then
        local ox = math.min(ink.r, br.r) - math.max(ink.l, br.l)
        local oy = math.min(ink.t, br.t) - math.max(ink.b, br.b)
        local cl = clipOf(fs)
        if ox > 0.5 and oy > 1 and not (cl and (ink.t < cl.b or ink.b > cl.t)) then
          found[#found + 1] = report(name, "error", fs, string.format("runs under the scroll bar by %.0f px: \"%s\"", ox, label(fs)))
        end
      end
    end
  end
  -- 3. text drawn over other text
  for i = 1, #texts do
    local a = inked(texts[i])
    for j = i + 1, #texts do
      local b = a and inked(texts[j])
      if b then
        local ox = math.min(a.r, b.r) - math.max(a.l, b.l)
        local oy = math.min(a.t, b.t) - math.max(a.b, b.b)
        local ca, cb = clipOf(texts[i]), clipOf(texts[j])
        local hidden = (ca and (a.t < ca.b or a.b > ca.t)) or (cb and (b.t < cb.b or b.b > cb.t))
        if ox > 1 and oy > 3 and not hidden then
          found[#found + 1] = report(name, ox > SLACK and "error" or "warn", texts[i],
            string.format("overlaps other text by %.0f px: \"%s\" / \"%s\"", ox, label(texts[i]), label(texts[j])))
          found[#found].other = texts[j]
        end
      end
    end
  end
  return found
end

-- SVG ------------------------------------------------------------------------------------------
-- PNG copies of our art (Tools/art/make_art.py writes them), with their pixel sizes.
local drawTexture
local ART = {}
do
  local here = (io.popen("pwd"):read("*l") or ".") .. "/Tests/ui/art/"
  local list = io.popen('ls "' .. here .. '" 2>/dev/null')
  for file in list:lines() do
    local name = file:match("^([%w_]+)%.png$")
    local fh = name and io.open(here .. file, "rb")
    if fh then
      local head = fh:read(24); fh:close()
      local function be(i) local a, b, c, d = head:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
      ART[name] = { href = "file://" .. here .. file, w = be(17), h = be(21) }
    end
  end
  list:close()
end
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;")) end
local function rgb(c, a) return string.format("rgba(%d,%d,%d,%.2f)", (c[1] or 1) * 255, (c[2] or 1) * 255, (c[3] or 1) * 255, a or c[4] or 1) end
local COIN = { ["coin-gold"] = "#e6b800", ["coin-silver"] = "#c7c7cf", ["coin-copper"] = "#c8733a" }
local function textSpans(fs, text)
  local base = { fs:GetTextColor() }
  local out, colour = {}, nil
  local s = tostring(text or fs._text or "")
  local i = 1
  local function push(t, col) if t ~= "" then out[#out + 1] = string.format('<tspan fill="%s">%s</tspan>', col and ("#" .. col) or rgb(base), esc(t)) end end
  while i <= #s do
    local c = s:match("^|c%x%x(%x%x%x%x%x%x)", i)
    if c then colour = c; i = i + 10
    elseif s:sub(i, i + 1) == "|r" then colour = nil; i = i + 2
    elseif s:sub(i, i + 1) == "|T" then
      local e = s:find("|t", i, true) or #s; out[#out + 1] = '<tspan fill="#888">\226\150\160</tspan>'; i = e + 2
    elseif s:sub(i, i + 1) == "|A" then
      local e = s:find("|a", i, true) or #s
      local atlas = s:sub(i + 3, e - 1):match("^[^:]+")
      out[#out + 1] = string.format('<tspan fill="%s">\226\151\143</tspan>', COIN[atlas] or "#888"); i = e + 2
    elseif s:sub(i, i + 1) == "||" then push("|", colour); i = i + 2
    else
      local j = s:find("|", i + 1, true) or (#s + 1)
      push(s:sub(i, j - 1), colour); i = j
    end
  end
  return table.concat(out)
end

local function svg(name, root, found)
  local rl, rr, rb, rt = M.Rect(root)
  if not rl then return end
  -- a frame docked beside the window (root._svgWith) is drawn in the same picture
  for _, f in ipairs(root._svgWith or {}) do
    local l, r, b, t = M.Rect(f)
    if l and f:IsVisible() then rl, rr, rb, rt = math.min(rl, l), math.max(rr, r), math.min(rb, b), math.max(rt, t + 30) end
  end
  local x0, y0, W0, H0 = rl - 60, rt + 50, (rr - rl) + 120, (rt - rb) + 100
  local function X(x) return x - x0 end
  local function Y(y) return y0 - y end
  local out = { string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Liberation Sans, Arial, sans-serif">',
    W0, H0, W0, H0), string.format('<rect width="%d" height="%d" fill="#2b2f36"/>', W0, H0), "<defs/>" }
  local clipN = 0
  local filters = {}
  -- A tint (vertex colour times the alpha of the texture and its frames), optionally grey, as an
  -- SVG filter; one per distinct tint.
  local function filterFor(vc, alpha, desat)
    local key = string.format("%.3f,%.3f,%.3f,%.3f,%s", vc[1], vc[2], vc[3], vc[4] * alpha, desat and 1 or 0)
    if filters[key] then return filters[key] end
    local id = "f" .. (#out)
    local r, g, b, a = vc[1], vc[2], vc[3], vc[4] * alpha
    local m
    if desat then
      m = string.format("%.3f %.3f %.3f 0 0 %.3f %.3f %.3f 0 0 %.3f %.3f %.3f 0 0 0 0 0 %.3f 0",
        0.3 * r, 0.59 * r, 0.11 * r, 0.3 * g, 0.59 * g, 0.11 * g, 0.3 * b, 0.59 * b, 0.11 * b, a)
    else
      m = string.format("%.3f 0 0 0 0 0 %.3f 0 0 0 0 0 %.3f 0 0 0 0 0 %.3f 0", r, g, b, a)
    end
    out[#out + 1] = string.format('<filter id="%s" color-interpolation-filters="sRGB"><feColorMatrix type="matrix" values="%s"/></filter>', id, m)
    filters[key] = id
    return id
  end
  local function alphaOf(o)
    local a = o._alpha or 1
    local p = o._parent
    while p do a = a * (p._alpha or 1); p = p._parent end
    return a
  end
  -- Our own art (Media/UI and the emblem) is drawn from its PNG copy in Tests/ui/art, cut to the
  -- texture coordinates and tinted; game icons are drawn as a plain bronze square.
  function drawTexture(o, r)
    local file = tostring(o._file)
    local name = file:match("MerchantsEye\\Media\\UI\\([%w_]+)$") or file:match("MerchantsEye\\Media\\([%w_]+)$")
    local art = name and ART[name]
    local w, h = r.r - r.l, r.t - r.b
    if w <= 0 or h <= 0 then return end
    local alpha = alphaOf(o)
    local stand = not art and D.DrawIcon and D.DrawIcon(o._file, X(r.l), Y(r.t), w, h, (o._desat and 0.5 or 1) * alpha)
    if stand then out[#out + 1] = stand; return end
    if not art then
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#6a5236" stroke="#2a2016" stroke-width="1" opacity="%.2f"/>',
        X(r.l), Y(r.t), w, h, (o._desat and 0.5 or 1) * alpha)
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#b08850" opacity="%.2f"/>',
        X(r.l) + w * 0.25, Y(r.t) + h * 0.25, w * 0.5, h * 0.5, 0.6 * alpha)
      return
    end
    local tc = o._tc or { 0, 1, 0, 1 }
    local ul, ll, ur
    if #tc >= 8 then ul, ll, ur = { tc[1], tc[2] }, { tc[3], tc[4] }, { tc[5], tc[6] }
    else ul, ll, ur = { tc[1], tc[3] }, { tc[1], tc[4] }, { tc[2], tc[3] } end
    local IW, IH = art.w, art.h
    local p0 = { ul[1] * IW, ul[2] * IH }
    local e1 = { ur[1] * IW - p0[1], ur[2] * IH - p0[2] }
    local e2 = { ll[1] * IW - p0[1], ll[2] * IH - p0[2] }
    local det = e1[1] * e2[2] - e2[1] * e1[2]
    if math.abs(det) < 1e-9 then return end
    local a11, a12 = w * e2[2] / det, -w * e2[1] / det
    local a21, a22 = -h * e1[2] / det, h * e1[1] / det
    local tx = X(r.l) - (a11 * p0[1] + a12 * p0[2])
    local ty = Y(r.t) - (a21 * p0[1] + a22 * p0[2])
    clipN = clipN + 1
    out[#out + 1] = string.format('<clipPath id="c%d"><rect x="%.2f" y="%.2f" width="%.2f" height="%.2f"/></clipPath>', clipN, X(r.l), Y(r.t), w, h)
    local f = filterFor(o._vc or { 1, 1, 1, 1 }, alpha, o._desat)
    out[#out + 1] = string.format('<g clip-path="url(#c%d)"><image href="%s" width="%d" height="%d" preserveAspectRatio="none" transform="matrix(%.5f %.5f %.5f %.5f %.3f %.3f)" filter="url(#%s)"/></g>',
      clipN, art.href, IW, IH, a11, a21, a12, a22, tx, ty, f)
  end
  local function drawRegion(o)
    local r = rect(o)
    if not r and o._kind ~= "Line" then return end
    if o._kind == "Texture" then
      if o._layer == "HIGHLIGHT" then return end
      if o._color then
        out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s"/>', X(r.l), Y(r.t), r.r - r.l, r.t - r.b, rgb(o._color))
      elseif o._file then
        drawTexture(o, r)
      end
    elseif o._kind == "Line" and o._lineFrom and o._lineTo then
      local a, b = rect(o._lineFrom[1]), rect(o._lineTo[1])
      if a and b then
        out[#out + 1] = string.format('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="%s"/>',
          X(a.l + o._lineFrom[2]), Y(a.b + o._lineFrom[3]), X(b.l + o._lineTo[2]), Y(b.b + o._lineTo[3]), rgb(o._color or { 1, 0.82, 0 }), o._thick or 1)
      end
    elseif o._kind == "FontString" and plain(o._text):match("%S") then
      local size = o._size or 12
      local j = o._justify or "CENTER"
      local anchor, x = "start", r.l
      if j == "RIGHT" then anchor, x = "end", r.r elseif j == "CENTER" then anchor, x = "middle", (r.l + r.r) / 2 end
      local clip = ""
      if bounded(o) then
        clipN = clipN + 1
        out[#out + 1] = string.format('<clipPath id="c%d"><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f"/></clipPath>', clipN, X(r.l) - 1, Y(r.t) - 4, r.r - r.l + 2, r.t - r.b + 8)
        clip = string.format(' clip-path="url(#c%d)"', clipN)
      end
      local lines = { o._text }
      if o._wrap and bounded(o) then lines = M.WrapLines(o._text, size, r.r - r.l) end
      local lh = size + 2
      local top = (r.t + r.b) / 2 + (#lines - 1) * lh / 2
      if #lines > 1 and o._justifyV ~= "MIDDLE" then top = r.t - lh / 2 end
      for k, ln in ipairs(lines) do
        out[#out + 1] = string.format('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="%s" dominant-baseline="central"%s>%s</text>',
          X(x), Y(top - (k - 1) * lh), size, anchor, clip, textSpans(o, ln))
      end
    end
  end
  local function drawFrame(f)
    if not f._shown then return end
    local later -- an edit box's text, drawn over its own textures
    local r = rect(f)
    if r and f._backdrop then
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" stroke="%s" stroke-width="1.5" rx="3"/>',
        X(r.l), Y(r.t), r.r - r.l, r.t - r.b, rgb(f._bg or { 0, 0, 0, 0.8 }), rgb(f._border or { 0.5, 0.5, 0.5 }))
    elseif r and f._isPanelButton then
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#6b0f0f" stroke="#c9a227" stroke-width="1" rx="3"/>', X(r.l), Y(r.t), r.r - r.l, r.t - r.b)
    elseif r and f._isClose then
      out[#out + 1] = string.format('<text x="%.1f" y="%.1f" font-size="16" fill="#c33" text-anchor="middle" dominant-baseline="central">X</text>', X((r.l + r.r) / 2), Y((r.t + r.b) / 2))
    elseif r and f._kind == "EditBox" then
      if not f.eyeSkin then
        out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#111" stroke="#666" rx="2"/>', X(r.l), Y(r.t), r.r - r.l, r.t - r.b)
      end
      if f._text ~= "" then later = string.format('<text x="%.1f" y="%.1f" font-size="12" fill="#fff" dominant-baseline="central">%s</text>', X(r.l + (f.eyeSkin and 20 or 4)), Y((r.t + r.b) / 2), esc(f._text)) end
    elseif r and f._kind == "CheckButton" then
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="#222" stroke="#aaa" rx="2"/>', X(r.l + 3), Y(r.t - 3), r.r - r.l - 6, r.t - r.b - 6)
      if f._checked then out[#out + 1] = string.format('<text x="%.1f" y="%.1f" font-size="14" fill="#ffd100" text-anchor="middle" dominant-baseline="central">&#10003;</text>', X((r.l + r.r) / 2), Y((r.t + r.b) / 2)) end
    end
    local regs = {}
    for _, g in ipairs(f._regions) do if g._shown then regs[#regs + 1] = g end end
    table.sort(regs, function(a, b)
      local la, lb = LAYERS[a._layer] or 3, LAYERS[b._layer] or 3
      if la ~= lb then return la < lb end
      if (a._sub or 0) ~= (b._sub or 0) then return (a._sub or 0) < (b._sub or 0) end
      return a._order < b._order
    end)
    for _, g in ipairs(regs) do drawRegion(g) end
    if later then out[#out + 1] = later end
    local kids = {}
    for _, c in ipairs(f._children) do kids[#kids + 1] = c end
    table.sort(kids, function(a, b) if a._level ~= b._level then return a._level < b._level end return a._order < b._order end)
    local clipRect = f._clips and r
    if clipRect then
      clipN = clipN + 1
      out[#out + 1] = string.format('<clipPath id="c%d"><rect x="%.1f" y="%.1f" width="%.1f" height="%.1f"/></clipPath><g clip-path="url(#c%d)">',
        clipN, X(r.l), Y(r.t), r.r - r.l, r.t - r.b, clipN)
    end
    for _, c in ipairs(kids) do drawFrame(c) end
    if clipRect then out[#out + 1] = "</g>" end
  end
  drawFrame(root)
  for n, p in ipairs(found) do
    local r = inked(p.fs) or rect(p.fs)
    if r then
      local col = p.level == "error" and "#ff3b3b" or "#ffb020"
      out[#out + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="none" stroke="%s" stroke-width="1.5"/>', X(r.l) - 1, Y(r.t) - 1, r.r - r.l + 2, r.t - r.b + 2, col)
      out[#out + 1] = string.format('<text x="%.1f" y="%.1f" font-size="10" fill="%s" font-weight="bold">%d</text>', X(r.r) + 2, Y(r.t) + 8, col, n)
    end
  end
  out[#out + 1] = "</svg>"
  local f = io.open(OUT .. name .. ".svg", "w"); f:write(table.concat(out, "\n")); f:close()
end

-- Every edit box on the screen takes typing: click into it, type two keys one at a time (each
-- fires OnTextChanged, which often redraws the window), and the box must still have focus and
-- hold both keys. A redraw that hides and shows the box, or sets its text, while the player
-- types makes the game drop focus after the first key. Then the box is put back as it was.
local function typeCheck(name, root)
  local boxes = {}
  local function walk(o)
    if not o._shown then return end
    if o._kind == "EditBox" and o._enabled ~= false and not o.eyeReadOnly then boxes[#boxes + 1] = o end
    for _, c in ipairs(o._children) do walk(c) end
  end
  walk(root)
  for _, box in ipairs(boxes) do
    if box:IsVisible() then
      local was = box:GetText()
      local keys = box._numeric and { "1", "12" } or { "a", "ab" }
      local ok, err = pcall(function()
        for _, k in ipairs(keys) do
          M.Type(box, k); M.Settle()
          if not box:HasFocus() then error("lost focus after typing \"" .. k .. "\"", 0) end
          if box:GetText() ~= k then error("typing \"" .. k .. "\" left \"" .. tostring(box:GetText()) .. "\" in it", 0) end
        end
      end)
      if not ok then problems[#problems + 1] = { screen = name, msg = "edit box " .. path(box) .. ": " .. tostring(err) } end
      box:ClearFocus()
      if box:IsVisible() and box:GetText() ~= was then M.Type(box, was or ""); box:ClearFocus() end
      M.Settle()
    end
  end
end

local function screen(name, root, setup)
  if setup then
    local ok, err = pcall(setup)
    if not ok then problems[#problems + 1] = { screen = name, msg = "setup failed: " .. tostring(err) }; return end
  end
  M.Settle()
  if type(root) == "string" then root = _G[root] end
  if not (root and root:IsVisible()) then problems[#problems + 1] = { screen = name, msg = "window not shown" }; return end
  local found = checkScreen(name, root)
  typeCheck(name, root)
  svg(name, root, found)
  screens[#screens + 1] = { name = name, found = found }
end

-- Screens --------------------------------------------------------------------------------------
local MW = ns.MainWindow
local main = "MerchantsEyeMain"
screen("shopping", main, function() MW.Open("shopping") end)
for _, v in ipairs({ "summary", "chart", "items", "resales", "history" }) do
  screen("ledger-" .. v, main, function() MW.Open("ledger"); ns.LedgerWindow.SetPeriod(D.LEDGER_PERIOD); ns.LedgerWindow.SetView(v); ns.LedgerWindow.Refresh() end)
end
screen("ledger-items-picked", main, function()
  ns.LedgerWindow.SetPeriod("30"); ns.LedgerWindow.SetView("items"); ns.LedgerWindow.Refresh(); M.Settle()
  local rows = _G.MerchantsEyeLedger and ns.LedgerWindow.Refresh and ns.LedgerWindow.Refresh()
  local first = type(rows) == "table" and rows[1]
  if first and ns.LedgerWindow.Select then ns.LedgerWindow.Select(first) end
end)
-- A crafted item you never bought (Elixir of the Mongoose: Dreamfoil you bought on the AH, Purple
-- Lotus you never bought): its cost comes from the recipe's materials and the detail box says so.
screen("ledger-items-crafted", main, function()
  ns.LedgerWindow.SetPeriod("30"); ns.LedgerWindow.ShowItem({ name = "Elixir of the Mongoose" })
  local note = _G.MerchantsEyeLedger.detail.note:GetText() or ""
  if not note:find("made from materials", 1, true) or not note:find("you paid", 1, true) or not note:find("market", 1, true) then
    problems[#problems + 1] = { screen = "ledger-items-crafted", msg = "crafted item's cost not explained: " .. note }
  end
end)
for _, k in ipairs({ "kinds", "activity" }) do
  screen("ledger-summary-" .. k, main, function() ns.LedgerReport.SetSide(k); ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.Refresh() end)
end
screen("ledger-summary-net", main, function() ns.LedgerReport.SetSide("net"); ns.LedgerWindow.Refresh() end)
screen("ledger-today", main, function() ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.SetPeriod("1") end)
screen("ledger-today-chart", main, function() ns.LedgerWindow.SetView("chart"); ns.LedgerWindow.SetPeriod("1") end)
screen("ledger-export", "MerchantsEyeCopy", function() ns.LedgerWindow.SetPeriod("30"); ns.LedgerWindow.Export() end)
screen("ledger-after-export", main, function() _G.MerchantsEyeCopy:Hide(); ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.Refresh() end)
screen("ledger-all", main, function() ns.LedgerWindow.SetPeriod("all") end)
-- This character: half the sample trades belong to the logged-in character, the rest are older
-- trades not tied to one (the line under the list says so)
do
  local realWho, me = ns.Faction.Who, "Madd Hellequin-PvP"
  for _, v in ipairs({ "summary", "chart", "items", "history" }) do
    screen("ledger-char-" .. v, main, function()
      ns.Faction.Who = function() return me end
      for i, e in ipairs(ns.db.ledger.entries) do if i % 2 == 0 then e.who = me end end
      ns.LedgerWindow.SetPeriod("30"); ns.LedgerWindow.SetView(v); ns.LedgerWindow.SetScope("char")
    end)
  end
  screen("ledger-char-back", main, function()
    ns.LedgerWindow.SetScope("all"); ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.Refresh()
    for _, e in ipairs(ns.db.ledger.entries) do e.who = nil end
    ns.Faction.Who = realWho
  end)
end
-- Restock: merchants with long names must stay inside the "Bought from" column (cut with "...").
screen("restock", main, function()
  ns.db.vendor[12958] = { p = 25000, t = D.NOW - 3600, who = "Kuna Thunderhorn the Wanderer" }
  ns.db.vendor[16252] = { p = 30000, t = D.NOW - 3600, who = "Jyn Stonehoof", limited = true }
  MW.Open("restock")
end)
-- The overview's expected flip profit is per item bought (a row's profit is all its sales together).
do
  local want = 0
  for _, d in ipairs(ns.RestockWindow.Refresh() or {}) do
    if d.due and (d.sold or 0) > 0 then want = want + math.floor(math.max(0, (d.target or 0) - (d.have or 0)) * math.max(0, d.profit / d.sold) + 0.5) end
  end
  local got = _G.MerchantsEyeRestock and _G.MerchantsEyeRestock.overview and _G.MerchantsEyeRestock.overview.cards[2].value:GetText()
  if got ~= "+" .. ns.Widgets.Money(want) then problems[#problems + 1] = { screen = "restock", msg = "expected flip profit should be per item: " .. tostring(got) } end
end
screen("restock-picked", main, function()
  local all = ns.RestockWindow.Refresh() or {}
  if all[1] then ns.RestockWindow.Select(all[1]) end
end)
for _, g in ipairs({ "all", "disenchant" }) do
  screen("bags-" .. g, main, function() MW.Open("bags"); ns.AppraisalWindow.ShowGroup(g) end)
end
screen("inventory", main, function() MW.Open("inventory"); ns.InventoryWindow.ShowGroup("all") end)
screen("inventory-picked", main, function()
  local rows = ns.InventoryWindow.Refresh()
  if rows and rows[1] then ns.InventoryWindow.Select(rows[1]) end
end)
-- Watchlist: three items, two weeks of looks for one of them (D.WatchHistory).
screen("watchlist", main, function()
  local W = ns.Watch
  for _, id in ipairs(D.WATCH_IDS) do W.Add(ns.db.watchlist, id) end
  D.WatchHistory(W, ns.db.watchHist)
  MW.Open("watch")
end)
screen("watchlist-picked", main, function()
  for _, r in ipairs(ns.WatchWindow.Refresh() or {}) do if r.id == D.WATCH_PICK then ns.WatchWindow.Select(r) end end
end)
screen("watchlist-picked-days", main, function() ns.WatchWindow.SetView("days") end)
screen("watchlist-few", main, function()
  for _, r in ipairs(ns.WatchWindow.Refresh() or {}) do if r.id == 13463 then ns.WatchWindow.Select(r) end end
  ns.WatchWindow.SetView("chart")
end)
-- Stop watching asks first: its recorded prices go too.
screen("watchlist-stop-sure", main, function()
  for _, r in ipairs(ns.WatchWindow.Refresh() or {}) do if r.id == D.WATCH_PICK then ns.WatchWindow.Select(r) end end
  ns.WatchWindow.AskRemove()
end)
screen("empty-watchlist", main, function()
  for k in pairs(ns.db.watchlist) do ns.db.watchlist[k] = nil end
  MW.Open("watch"); ns.WatchWindow.Refresh()
end)
-- Vendor Flips: merchants you have visited, standing in Elwynn Forest, with a map that takes pins.
local pins = {}
local zoneNow = { D.HERE.map }
C_Map = {
  GetBestMapForUnit = function() return zoneNow[1] end,
  GetMapInfo = function(id) local m = D.MAPS[id]; return m and m.name and { name = m.name, mapType = 3, parentMapID = m.parent } end,
  GetPlayerMapPosition = function() return { GetXY = function() return D.HERE.x, D.HERE.y end } end,
  SetUserWaypoint = function(p) pins[#pins + 1] = p end,
  -- map spots as world yards: each map at its own spot on its continent (D.MAPS)
  GetWorldPosFromMapPos = function(map, v)
    local m = D.MAPS[map]
    if not (m and m.at) then return nil end
    return m.continent, { GetXY = function() return m.at + v.x * 3500, v.y * 2300 end }
  end,
}
CreateVector2D = CreateVector2D or function(x, y) return { x = x, y = y } end
UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, x = x, y = y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(v) pins.tracked = v end }
screen("flips", main, function()
  ns.db.merchants[ns.Merchants.Faction()] = D.Merchants()
  MW.Open("flips")
  local rows = ns.FlipsWindow.Refresh() or {}
  if #rows ~= 4 then problems[#problems + 1] = { screen = "flips", msg = "this zone should list 4 flips, got " .. #rows } end
end)
-- Near me: flips within 500 yards, with each one's distance (the column sorts by it)
screen("flips-near", main, function()
  ns.FlipsWindow.ShowGroup("near")
  local rows = ns.FlipsWindow.Refresh() or {}
  local far = 0
  for _, r in ipairs(rows) do if not (r.yards and r.yards <= 500) then far = far + 1 end end
  if #rows == 0 or far > 0 then problems[#problems + 1] = { screen = "flips-near", msg = "near me should list only flips within 500 yd: " .. #rows .. " rows, " .. far .. " farther" } end
  local t = ns.FlipsWindow.DistanceText(rows[1] or {})
  if not t:find("yd", 1, true) then problems[#problems + 1] = { screen = "flips-near", msg = "no distance in yards: " .. t } end
end)
screen("flips-near-picked", main, function()
  local rows = ns.FlipsWindow.Refresh() or {}
  ns.FlipsWindow.Select(rows[1])
  ns.FlipsWindow.ShowGroup("here")
end)
screen("flips-picked", main, function()
  local rows = ns.FlipsWindow.Refresh() or {}
  ns.FlipsWindow.Select(rows[1])
  local where = _G.MerchantsEyeFlips.detail.where:GetText() or ""
  if where ~= "Elwynn Forest 43.8, 65.6" and where ~= "Elwynn Forest 47.1, 41.7" then
    problems[#problems + 1] = { screen = "flips-picked", msg = "place: " .. where }
  end
  _G.MerchantsEyeFlips.detail.pin:Click()
  if not (pins[1] and pins[1].uiMapID == 1429 and pins.tracked) then problems[#problems + 1] = { screen = "flips-picked", msg = "map pin not set" } end
end)
screen("flips-all-long", main, function()
  ns.FlipsWindow.ShowGroup("all")
  for _, r in ipairs(ns.FlipsWindow.Refresh() or {}) do if r.id == 13461 then ns.FlipsWindow.Select(r) end end
end)
screen("flips-no-place", main, function()
  for _, r in ipairs(ns.FlipsWindow.Refresh() or {}) do if r.id == 13463 then ns.FlipsWindow.Select(r) end end
  if _G.MerchantsEyeFlips.detail.pin:IsShown() then problems[#problems + 1] = { screen = "flips-no-place", msg = "pin offered without a place" } end
end)
screen("flips-other-zone", main, function()
  zoneNow[1] = 1446
  M.FireEvent("ZONE_CHANGED_NEW_AREA")
  ns.FlipsWindow.ShowGroup("here")
  zoneNow[1] = D.HERE.map
end)
-- ForeverDB installed (a few hand-written entries in its shapes): a merchant in Elwynn you have
-- not visited, and Innkeeper Farley's Runecloth, which you never saw there.
screen("flips-foreverdb", main, function()
  ForeverDB = { vend = { [14047] = { 295, 9001 }, [13463] = { 9001 } },
    vp = { [9001] = { [14047] = { 1500, 1 }, [13463] = { 6000, 1 } } }, vendx = { [295] = { [14047] = { p = 1400, s = 1 } } },
    npc = { [9001] = { "Barkeep Dobbins" }, [295] = { "Innkeeper Farley" } }, nfac = { [9001] = "A", [295] = "AH" },
    spm = { c9001 = { [1429] = { 415, 655 } }, c295 = { [1429] = { 438, 656 } } }, umap = { [1429] = { "Elwynn Forest", 1415, 3 } } }
  UnitFactionGroup = function() return "Alliance" end -- ForeverDB lists who is friendly to which faction
  ns.db.merchants.Alliance = D.Merchants()
  ns.FlipsWindow.ShowGroup("here")
  for _, r in ipairs(ns.FlipsWindow.Refresh() or {}) do if r.merchant == "Barkeep Dobbins" and r.id == 14047 then ns.FlipsWindow.Select(r) end end
  local warn = _G.MerchantsEyeFlips.detail.warn:GetText() or ""
  if not warn:find("From ForeverDB (not visited)", 1, true) then problems[#problems + 1] = { screen = "flips-foreverdb", msg = "not marked: " .. warn } end
end)
screen("detail-panel", "MerchantsEyePanel", function()
  M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show()
  ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = 78 })
end)
screen("recipe-list", listBox, function() ns.RecipeColumn.Refresh(true) end)
screen("settings", "MerchantsEyeSettings", function()
  MW.Hide(); ns.SettingsPanel.Open()
  local p = _G.MerchantsEyeSettings
  p:SetBackdrop({}); p:SetBackdropColor(0.08, 0.08, 0.1, 1); p:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
end)
-- the whole settings page at once (in game it scrolls), so every row is checked
screen("settings-full", "MerchantsEyeSettings", function() _G.MerchantsEyeSettings:SetSize(560, 2900) end)
-- Asked once on the first auction house visit: who runs the full scans.
screen("scan-choice", "MerchantsEyeScanChoice", function() _G.MerchantsEyeSettings:Hide(); ns.ScanChoice.Show() end)
screen("list-at-ah", "MerchantsEyeList", function()
  _G.MerchantsEyeSettings:Hide()
  C_AuctionHouse = { MakeItemKey = function(id) return { itemID = id } end, SendSearchQuery = function() end,
    IsThrottledMessageSystemReady = function() return true end, GetNumCommoditySearchResults = function() return 0 end,
    HasFullCommoditySearchResults = function() return true end, GetQuoteDurationRemaining = function() return 0 end }
  M.FireEvent("AUCTION_HOUSE_SHOW")
  -- On its own, the list is a window like the others: it came up as it opened (raised above the
  -- main window, boxes and all), and no level lifted by hand keeps it above every other window.
  local lw, mw = _G.MerchantsEyeList, _G.MerchantsEyeMain
  if lw.MerchantsEyeEmbedded or not (lw._raisedAt and (not mw._raisedAt or lw._raisedAt > mw._raisedAt)) then
    problems[#problems + 1] = { screen = "list-at-ah", msg = "the list on its own did not come up above the main window" }
  end
end)
-- Where the list and Hand meet: buying from the list (its popup, before and after the price
-- quote, and the list meanwhile) and the list with buying off. (Hand's side of it is in
-- Hand/Tests/ui.lua: search-while-list-buys.)
local quoteLeft = 0
local function buyingAH()
  local tiers = { [4338] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } }
  C_AuctionHouse = { MakeItemKey = function(id) return { itemID = id } end, SendSearchQuery = function() end,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return tiers[id] and #tiers[id] or 0 end,
    GetCommoditySearchResultInfo = function(id, i) return tiers[id][i] end,
    HasFullCommoditySearchResults = function() return true end, GetQuoteDurationRemaining = function() return quoteLeft end,
    StartCommoditiesPurchase = function() quoteLeft = 12 end, ConfirmCommoditiesPurchase = function() end,
    CancelCommoditiesPurchase = function() end, SendBrowseQuery = function() end }
end
screen("list-buy-popup", "MerchantsEyeBuyPopup", function()
  buyingAH()
  ns.ListWindow.BuyItems({ 4338 })
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", 4338)
end)
screen("list-buy-confirm", "MerchantsEyeBuyPopup", function()
  _G.MerchantsEyeBuyPopup.primary:Click()
  M.FireEvent("COMMODITY_PRICE_UPDATED", 250, 6000)
end)
screen("list-while-buying", "MerchantsEyeList")
screen("list-buy-off", "MerchantsEyeList", function()
  _G.MerchantsEyeBuyPopup.secondary:Click() -- cancel the list's purchase
  ns.ListWindow.Stop(); quoteLeft = 0
  local isOn = ns.Modules.IsOn
  ns.Modules.IsOn = function(id) if id == "buy" then return false end return isOn(id) end
  ns.ListWindow.Refresh()
  M.Settle()
  ns.Modules.IsOn = isOn
end)

-- Professions: OneForAll's recipe API stands in for the game's data (D.PROF_RECIPES): this
-- character's professions, an alt's, and the trainers visited.
do
  local T = D.PROF_RECIPES
  OneForAll_API = { version = 1,
    GetProfessions = function() return { "Tailoring", "First Aid" } end,
    GetRecipes = function(prof) local out = {}; for _, r in ipairs(T) do if r.profession == prof then out[#out + 1] = r end end; return out end }
  ns.RecipeBook.Invalidate()
  local me = ns.LedgerRecorder.Who()
  local tailoring = D.PROF_LINES[1]
  ns.Skills.SetLines(ns.db.profs, me, D.PROF_LINES, D.NOW, {})
  ns.Skills.SetKnown(ns.db.profs, me, "Tailoring", tailoring.skill, tailoring.max, D.PROF_KNOWN, D.NOW)
  ns.Skills.SetLines(ns.db.profs, D.ALT.who, D.ALT.lines, D.NOW, {})
  ns.Skills.SetKnown(ns.db.profs, D.ALT.who, "Tailoring", D.ALT.lines[1].skill, D.ALT.lines[1].max, D.ALT.known, D.NOW)
  local f = ns.Merchants.Faction()
  ns.db.trainers[f] = D.Trainers()
  ns.db.merchants[f] = ns.db.merchants[f] or D.Merchants()
end
screen("professions", main, function() MW.Open("professions"); ns.ProfessionsWindow.Page("overview") end)
screen("professions-tailoring", main, function() ns.ProfessionsWindow.Page("Tailoring") end)
-- The opt-in Listed column (Settings > Profession window): off by default, on adds it beside Profit.
local function listedHead(where, list, want)
  local h = list and list.heads and list.heads.supply
  if (h and h:IsShown() and true or false) ~= want then
    problems[#problems + 1] = { screen = where, msg = want and "no Listed column with the setting on" or "Listed column shown with the setting off" }
  end
end
screen("professions-listed", main, function()
  listedHead("professions-listed", _G.MerchantsEyeProfessions.prof.list, false)
  ns.db.settings.profit.showSupply = true
  local rows = ns.ProfessionsWindow.Refresh() or {}
  local list = _G.MerchantsEyeProfessions.prof.list
  listedHead("professions-listed", list, true)
  local seen
  for _, r in ipairs(rows) do if r.listed then seen = r end end
  if not seen then problems[#problems + 1] = { screen = "professions-listed", msg = "no row has a listed count" } end
end)
screen("professions-listed-off", main, function()
  ns.db.settings.profit.showSupply = false
  ns.ProfessionsWindow.Refresh()
  listedHead("professions-listed-off", _G.MerchantsEyeProfessions.prof.list, false)
end)
screen("professions-all-picked", main, function()
  ns.ProfessionsWindow.Group("all")
  local rows = ns.ProfessionsWindow.Refresh() or {}
  if #rows ~= 4 then problems[#problems + 1] = { screen = "professions-all-picked", msg = "Tailoring should list 4 recipes, got " .. #rows } end
  for _, r in ipairs(rows) do if r.recipe.spellID == 9003 then ns.ProfessionsWindow.Select(r) end end
end)
screen("professions-pattern", main, function()
  for _, r in ipairs(ns.ProfessionsWindow.Refresh() or {}) do if r.recipe.spellID == 9002 then ns.ProfessionsWindow.Select(r) end end
end)
screen("professions-plan", main, function()
  ns.ProfessionsWindow.Page("Tailoring"); ns.ProfessionsWindow.Plan(true)
  local plan = ns.PlanView.Current()
  if not (plan and #plan.steps > 0) then problems[#problems + 1] = { screen = "professions-plan", msg = "no plan for Tailoring 268 to 300" } end
  if ns.PlanView.AddAll() ~= #plan.steps then problems[#problems + 1] = { screen = "professions-plan", msg = "Add all to list did not add every step" } end
end)
for _, k in ipairs({ "mats", "learn" }) do
  screen("professions-plan-" .. k, main, function() ns.PlanView.SetSide(k); ns.ProfessionsWindow.Refresh() end)
end
screen("professions-plan-cost", main, function() ns.PlanView.SetSide("cost"); ns.ProfessionsWindow.Refresh() end)
screen("professions-plan-net", main, function() ns.PlanView.SetNet(true); ns.PlanView.SetTarget(280); ns.ProfessionsWindow.Refresh() end)
screen("professions-plan-full-resale", main, function()
  ns.db.settings.planner.overtime = 3
  ns.PlanView.SetObjective("net"); ns.ProfessionsWindow.Refresh()
  if ns.PlanView.Objective() ~= "net" then problems[#problems + 1] = { screen = "professions-plan-full-resale", msg = "objective tab not kept" } end
end)
screen("professions-plan-limit", main, function()
  ns.PlanView.SetLimit(1); ns.PlanView.SetTarget(300); ns.ProfessionsWindow.Refresh()
  local plan = ns.PlanView.Current()
  if not (plan and plan.limit == 10000 and plan.within) then problems[#problems + 1] = { screen = "professions-plan-limit", msg = "spending limit not applied" } end
end)
screen("professions-plan-fast", main, function()
  ns.PlanView.SetLimit(nil); ns.db.settings.planner.overtime = 0; ns.PlanView.SetObjective("fast"); ns.ProfessionsWindow.Refresh()
end)
-- The player's own plan: Swap tab with no step, a picked step's other recipes, a swap, leave out, reset.
screen("professions-plan-swap-empty", main, function() ns.PlanView.SetObjective("cost"); ns.PlanView.SetSide("swap"); ns.ProfessionsWindow.Refresh() end)
screen("professions-plan-swap", main, function()
  local plan = ns.PlanView.Current()
  local pick
  for _, st in ipairs(plan.steps) do
    if not pick and #ns.Planner.Options(plan.recipes, st.from, st.to, plan.opts) >= 2 then pick = st end
  end
  if not pick then problems[#problems + 1] = { screen = "professions-plan-swap", msg = "no step with two recipes to swap between" } end
  ns.PlanView.Pick(pick); ns.ProfessionsWindow.Refresh()
end)
screen("professions-plan-swapped", main, function()
  local plan = ns.PlanView.Current()
  local st = ns.PlanView.Picked()
  local other
  for _, o in ipairs(ns.Planner.Options(plan.recipes, st.from, st.to, plan.opts)) do if o.recipe ~= st.recipe then other = o; break end end
  ns.PlanView.Choose(other); ns.ProfessionsWindow.Refresh()
  local now = ns.PlanView.Current()
  local got = ns.PlanView.Picked()
  if not (got and got.recipe == other.recipe and got.pinned and now.swaps == 1) then
    problems[#problems + 1] = { screen = "professions-plan-swapped", msg = "the swap was not used for the step" } end
  local saved = ns.ProfessionsWindow.Mine("Tailoring").custom
  if not (saved and saved.pins[1] and saved.pins[1].spell == other.recipe.spellID) then
    problems[#problems + 1] = { screen = "professions-plan-swapped", msg = "the swap is not saved on the character's profession" } end
end)
screen("professions-plan-left-out", main, function()
  local st = ns.PlanView.Picked()
  local spell = st.recipe.spellID
  ns.PlanView.LeaveOut("Tailoring", spell); ns.ProfessionsWindow.Refresh()
  for _, s2 in ipairs(ns.PlanView.Current().steps) do
    if s2.recipe.spellID == spell then problems[#problems + 1] = { screen = "professions-plan-left-out", msg = "a left-out recipe is still planned" } end
  end
end)
screen("professions-plan-reset", main, function()
  ns.PlanView.Reset("Tailoring"); ns.ProfessionsWindow.Refresh()
  local plan = ns.PlanView.Current()
  if plan.swaps + plan.left ~= 0 or ns.ProfessionsWindow.Mine("Tailoring").custom then
    problems[#problems + 1] = { screen = "professions-plan-reset", msg = "reset kept changes" } end
  ns.PlanView.Pick(nil); ns.PlanView.SetSide("cost")
end)
screen("professions-plan-not-learned", main, function() ns.ProfessionsWindow.Page("Alchemy") end)
screen("professions-not-learned", main, function() ns.ProfessionsWindow.Plan(false) end)

-- Crafting from Eye (Eye/Professions/Craft.lua): Open <profession> while its window is closed,
-- Craft / Craft N once it is open, and the window opened from the tab kept out of sight.
ns.db.settings.planner.craftWindow = "game" -- the one-time question is its own screen below
local crafted, closedSkill = {}, 0
local windowOpen = false
local baseInfo = C_TradeSkillUI.GetRecipeInfo
C_TradeSkillUI.GetRecipeInfo = function(rid)
  local c = D.CRAFT[rid]
  if c then return { recipeID = rid, learned = c.learned, numAvailable = c.available or 0, name = "x", categoryID = c.category } end
  return baseInfo(rid)
end
local baseSchematic = C_TradeSkillUI.GetRecipeSchematic
C_TradeSkillUI.GetRecipeSchematic = function(rid)
  for _, r in ipairs(D.CRAFT[rid] and D.PROF_RECIPES or {}) do
    if r.spellID == rid then
      local slots = {}
      for _, g in ipairs(r.reagents) do slots[#slots + 1] = { reagentType = 1, quantityRequired = g.count, reagents = { { itemID = g.itemID } } } end
      return { outputItemID = r.itemID, quantityMin = r.count, quantityMax = r.count, reagentSlotSchematics = slots }
    end
  end
  return baseSchematic(rid)
end
C_TradeSkillUI.GetBaseProfessionInfo = function() if windowOpen then return { professionName = "Tailoring", skillLevel = 268, maxSkillLevel = 300 } end end
C_TradeSkillUI.CraftRecipe = function(rid, n) crafted[#crafted + 1] = rid .. "x" .. n end
C_TradeSkillUI.CloseTradeSkill = function() closedSkill = closedSkill + 1; windowOpen = false; M.FireEvent("TRADE_SKILL_CLOSE"); ProfessionsFrame:Hide() end
C_TradeSkillUI.OpenRecipe = function() end
C_TradeSkillUI.GetCategoryInfo = function(id) return D.CATEGORIES[id] end
local tracked = {}
C_TradeSkillUI.IsRecipeTracked = function(rid) return tracked[rid] == true end
C_TradeSkillUI.SetRecipeTracked = function(rid, on) tracked[rid] = on and true or nil end
C_TradeSkillUI.GetRecipeDescription = function(rid) if rid == 9001 then return "Weave runecloth into a bolt: the cloth that high-level tailoring patterns are made of." end end
C_TradeSkillUI.GetRecipeCooldown = function(rid) if rid == 9003 then return 5400 end; return 0 end
local function pickRecipe(spell)
  ns.ProfessionsWindow.Group("all")
  for _, r in ipairs(ns.ProfessionsWindow.Refresh() or {}) do if r.recipe.spellID == spell then ns.ProfessionsWindow.Select(r) end end
end
screen("professions-craft-closed", main, function()
  ProfessionsFrame:Hide()
  ns.ProfessionsWindow.Page("Tailoring"); pickRecipe(9001)
  local d = ns.ProfessionsWindow._detail and ns.ProfessionsWindow._detail()
  if not (d and d.craft.open:IsShown() and (d.craft.open:GetText() or ""):find("Open Tailoring", 1, true)) then
    problems[#problems + 1] = { screen = "professions-craft-closed", msg = "no Open Tailoring button" }
  end
end)
screen("professions-craft-open", main, function()
  local d = ns.ProfessionsWindow._detail()
  d.craft.secure:GetScript("PreClick")(d.craft.secure) -- the click on Open
  windowOpen = true
  M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if (ProfessionsFrame:GetScale() or 1) ~= 1 then
    problems[#problems + 1] = { screen = "professions-craft-open", msg = "the hidden game window was shrunk (breaks its layout)" }
  end
  if not ns.Craft.Concealed() or (ProfessionsFrame:GetAlpha() or 1) > 0 then
    problems[#problems + 1] = { screen = "professions-craft-open", msg = "the profession window opened from the tab is not hidden" }
  end
  if not ns.CraftWindow.IsShown() then problems[#problems + 1] = { screen = "professions-craft-open", msg = "Eye's crafting window did not open" } end
  pickRecipe(9001)
  if not (d.craft.one:IsShown() and d.craft.all:GetText() == "Craft 7") then
    problems[#problems + 1] = { screen = "professions-craft-open", msg = "craft buttons: " .. tostring(d.craft.all:GetText()) }
  end
  d.craft.all:Click()
  if crafted[1] ~= "9001x7" then problems[#problems + 1] = { screen = "professions-craft-open", msg = "Craft 7 crafted " .. tostring(crafted[1]) } end
end)
-- Eye's crafting window: the game's layout in Eye's look, the recipe panel inside it.
screen("crafting-window", "MerchantsEyeCrafting", function()
  MW.Hide()
  for _, r in ipairs(ns.CraftWindow.Refresh() or {}) do if r.recipe.spellID == 9001 then ns.CraftWindow.Pick(r) end end
  if not (ns.DetailPanel.Inside() and _G.MerchantsEyePanel:GetParent() == ns.CraftWindow.Slot()) then
    problems[#problems + 1] = { screen = "crafting-window", msg = "recipe panel not inside the crafting window" }
  end
  if MW.Active and _G.MerchantsEyeMain:IsShown() then problems[#problems + 1] = { screen = "crafting-window", msg = "the main window opened too" } end
  -- Track recipe, as the game's window has it: the game's own tracking
  local track = _G.MerchantsEyePanel.craft and _G.MerchantsEyePanel.craft.track
  if not (track and track:IsShown()) then
    problems[#problems + 1] = { screen = "crafting-window", msg = "no Track recipe check on the recipe" }
  else
    track:SetChecked(true); track:GetScript("OnClick")(track)
    if not C_TradeSkillUI.IsRecipeTracked(9001) then problems[#problems + 1] = { screen = "crafting-window", msg = "Track did not track the recipe in the game" } end
    track:SetChecked(false); track:GetScript("OnClick")(track)
  end
end)
screen("crafting-window-listed", "MerchantsEyeCrafting", function()
  listedHead("crafting-window-listed", _G.MerchantsEyeCrafting.list, false)
  ns.db.settings.profit.showSupply = true
  ns.CraftWindow.Refresh()
  listedHead("crafting-window-listed", _G.MerchantsEyeCrafting.list, true)
end)
screen("crafting-window-list", "MerchantsEyeCrafting", function()
  ns.db.settings.profit.showSupply = false
  -- like the game's window: only what you know, unlearned ones behind "Show unlearned" on All
  local function has(id) for _, r in ipairs(ns.CraftWindow.Refresh() or {}) do if r.recipe.spellID == id then return true end end end
  if has(9002) then problems[#problems + 1] = { screen = "crafting-window-list", msg = "an unlearned recipe is listed by default" } end
  if ns.DetailPanel.Pane() ~= "craft" then problems[#problems + 1] = { screen = "crafting-window-list", msg = "the recipe pane is not first: " .. tostring(ns.DetailPanel.Pane()) } end
  ns.db.settings.planner.showUnlearned = true
  if not has(9002) then problems[#problems + 1] = { screen = "crafting-window-list", msg = "Show unlearned did not add the unlearned recipe" } end
  -- the game's categories as headings, in the game's order, unlearned ones last
  local heads = {}
  for _, r in ipairs(_G.MerchantsEyeCrafting.list:Draw()) do if r._group ~= nil then heads[#heads + 1] = ns.CraftWindow.CategoryName(r._group) end end
  if table.concat(heads, ",") ~= "Cloth,Reagents,Not learned" then
    problems[#problems + 1] = { screen = "crafting-window-list", msg = "category headings: " .. table.concat(heads, ",") }
  end
end)
-- Craft / Craft N sit in the recipe panel by the recipe (Recipe and Profit tabs), not under the list
local function craftRow(where, want)
  local bar = _G.MerchantsEyePanel.craftBar
  local shown = bar and bar:IsShown() and bar.one:IsShown()
  if (shown and true or false) ~= want then
    problems[#problems + 1] = { screen = where, msg = want and "no Craft buttons on this tab" or "Craft buttons shown on this tab" }
  end
end
screen("crafting-window-profit", "MerchantsEyeCrafting", function()
  ns.db.settings.planner.showUnlearned = nil; ns.CraftWindow.Refresh()
  ns.DetailPanel.SetPane("craft"); craftRow("crafting-window-profit", true)
  ns.DetailPanel.SetPane("recipe"); craftRow("crafting-window-profit", true)
end)
screen("crafting-window-plan", "MerchantsEyeCrafting", function() ns.DetailPanel.SetPane("plan"); craftRow("crafting-window-plan", false) end)
screen("crafting-window-closed", main, function()
  ns.DetailPanel.SetPane("craft")
  _G.MerchantsEyeCrafting:Hide() -- closing it closes the profession
  if closedSkill ~= 1 or ns.Craft.Concealed() or (ProfessionsFrame:GetAlpha() or 0) < 1 then
    problems[#problems + 1] = { screen = "crafting-window-closed", msg = "closing the crafting window did not close and restore the profession" }
  end
  ProfessionsFrame:Hide()
  MW.Open("professions")
end)
-- Opening a profession yourself: the game sends its cast just before the window.
C_Spell = C_Spell or {}
local spellNames = { [3908] = "Tailoring", [2259] = "Alchemy" }
C_Spell.GetSpellName = function(id) return spellNames[id] end
local function castTailoring() M.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 3908) end
-- Eye as the crafting window: asked once at the first profession window; "Use Merchant's Eye"
-- hides the game's window and shows Eye's crafting window.
screen("craft-choice", "MerchantsEyeCraftChoice", function()
  MW.Hide(); ns.db.settings.planner.craftWindow = nil
  windowOpen = true
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if ns.Craft.Concealed() then problems[#problems + 1] = { screen = "craft-choice", msg = "window hidden before the answer" } end
end)
screen("professions-replace", "MerchantsEyeCrafting", function()
  _G.MerchantsEyeCraftChoice.a:Click()
  if ns.db.settings.planner.craftWindow ~= "eye" or ns.Craft.Asking() then problems[#problems + 1] = { screen = "professions-replace", msg = "answer not kept" } end
  if not (ns.Craft.Concealed() and ns.CraftWindow.IsShown() and ns.CraftWindow.Current() == "Tailoring") then
    problems[#problems + 1] = { screen = "professions-replace", msg = "choosing Eye did not show Eye's crafting window with the game window hidden" }
  end
  if _G.MerchantsEyeMain:IsShown() then problems[#problems + 1] = { screen = "professions-replace", msg = "the main window opened too" } end
  if not ns.DetailPanel.Inside() then problems[#problems + 1] = { screen = "professions-replace", msg = "recipe panel not inside the crafting window" } end
end)
screen("professions-replace-again", "MerchantsEyeCrafting", function()
  -- closed and opened again from the spellbook: Eye's window, no question
  _G.MerchantsEyeCrafting:Hide(); windowOpen = true
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if ns.Craft.Asking() or not (ns.Craft.Concealed() and ns.CraftWindow.IsShown()) then
    problems[#problems + 1] = { screen = "professions-replace-again", msg = "second open did not go straight to Eye" }
  end
end)
screen("professions-replace-revealed", "MerchantsEyePanel", function()
  local before = closedSkill
  _G.MerchantsEyeCrafting.reveal:Click()
  if ns.Craft.Concealed() or ns.CraftWindow.IsShown() or closedSkill ~= before then
    problems[#problems + 1] = { screen = "professions-replace-revealed", msg = "Game window did not show the game's window (still open)" }
  end
  if ns.DetailPanel.Docked() or _G.MerchantsEyePanel:GetParent() ~= ProfessionsFrame then
    problems[#problems + 1] = { screen = "professions-replace-revealed", msg = "recipe panel did not go back beside the game's window" }
  end
  -- the game's window comes back exactly as it was: full size, in its place, visible, clickable
  local p, rel, rp, x, y = ProfessionsFrame:GetPoint(1)
  if (ProfessionsFrame:GetScale() or 1) ~= 1 or (ProfessionsFrame:GetAlpha() or 1) ~= 1 or x == -5000 or p == nil then
    problems[#problems + 1] = { screen = "professions-replace-revealed", msg = "the game's window was not put back as it was: " .. tostring(p) .. " " .. tostring(x) .. " scale " .. tostring(ProfessionsFrame:GetScale()) }
  end
end)
-- The game's own Professions window (K) shows its overview without a cast: it stays the game's,
-- even with Eye as the crafting window, and Eye's window gives way if it was up.
screen("professions-book-key", "MerchantsEyePanel", function()
  windowOpen = false; M.FireEvent("TRADE_SKILL_CLOSE"); ProfessionsFrame:Hide(); M.Settle()
  -- K: the game's window on its overview (no trade skill opens): nothing of Eye's
  ProfessionsFrame:Show(); M.Settle()
  if ns.Craft.Concealed() or ns.CraftWindow.IsShown() or ns.Craft.Asking() then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "K (the overview) opened Eye's crafting window" }
  end
  ProfessionsFrame:Hide(); M.Settle()
  -- a profession opened with its cast arriving only after the window: still Eye's (Aj saw the
  -- game's window now and then)
  windowOpen = true
  M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); castTailoring(); M.Settle()
  if not ns.CraftWindow.IsShown() then problems[#problems + 1] = { screen = "professions-book-key", msg = "a profession whose cast came after the window opened the game's" } end
  windowOpen = false; M.FireEvent("TRADE_SKILL_CLOSE"); ProfessionsFrame:Hide(); M.Settle()
  if ns.CraftWindow.IsShown() then problems[#problems + 1] = { screen = "professions-book-key", msg = "closing the profession left Eye's window up" } end
  windowOpen = true
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if not ns.CraftWindow.IsShown() then problems[#problems + 1] = { screen = "professions-book-key", msg = "casting the profession did not open Eye's window" } end
  -- a profession picked inside the game's window (its overview or side tabs: a cast) opens Eye's
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); M.Settle()
  if not (ns.Craft.Concealed() and ns.CraftWindow.IsShown()) then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "picking a profession in the game's window did not open Eye's" }
  end
  -- after "Game window", switching profession stays in the game's window until it closes
  _G.MerchantsEyeCrafting.reveal:Click()
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); M.Settle()
  if ns.Craft.Concealed() or ns.CraftWindow.IsShown() then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "after Game window, switching profession jumped back to Eye's" }
  end
  -- "Eye window" on the game's window goes back to Eye's
  local back = ns.Craft._back
  if not (back and back:IsShown()) then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "no Eye window button on the game's window after Game window" }
  else
    back:Click(); M.Settle()
    if not (ns.Craft.Concealed() and ns.CraftWindow.IsShown()) or back:IsShown() then
      problems[#problems + 1] = { screen = "professions-book-key", msg = "Eye window did not switch back to Eye's window" }
    end
    _G.MerchantsEyeCrafting.reveal:Click(); M.Settle()
  end
  -- closing the game's window forgets its last profession tab, so K opens the overview next
  ProfessionsFrame.selectedSkillLine = 171
  windowOpen = false; M.FireEvent("TRADE_SKILL_CLOSE"); ProfessionsFrame:Hide(); M.Settle()
  if ProfessionsFrame.selectedSkillLine ~= nil then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "closing the game's window kept its last profession (K would reopen it)" }
  end
  windowOpen = true
  castTailoring(); M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if not ns.CraftWindow.IsShown() then
    problems[#problems + 1] = { screen = "professions-book-key", msg = "Game window choice outlived the game's window" }
  end
  _G.MerchantsEyeCrafting.reveal:Click(); M.Settle() -- back to the game's window for the next check
end)
-- K's Professions overview is the game's window without a crafting page: no recipe panel beside it
-- (not even its folded tab); back on a profession, the panel is back.
do
  local page = ProfessionsFrame.CraftingPage
  local pageShown = false
  page.IsShown = function() return pageShown end
  ns.DetailPanel.Place(); M.Settle()
  if _G.MerchantsEyePanel:IsShown() then problems[#problems + 1] = { screen = "professions-overview", msg = "the recipe panel opened beside the Professions overview (K)" } end
  pageShown = true
  ns.DetailPanel.Place(); M.Settle()
  if not _G.MerchantsEyePanel:IsShown() then problems[#problems + 1] = { screen = "professions-overview", msg = "the recipe panel did not come back with a profession" } end
  page.IsShown = nil
end
ns.db.settings.planner.craftWindow = "game"
windowOpen = false; M.FireEvent("TRADE_SKILL_CLOSE"); ProfessionsFrame:Hide()
-- The recipe panel's Skill-up plan tab beside the game's window (opened the usual way: shown).
screen("panel-plan", "MerchantsEyePanel", function()
  windowOpen = true
  MW.Hide()
  M.FireEvent("TRADE_SKILL_SHOW"); ProfessionsFrame:Show(); M.Settle()
  if ns.Craft.Concealed() then problems[#problems + 1] = { screen = "panel-plan", msg = "a window opened the usual way was hidden" } end
  ns.DetailPanel.SetPane("plan")
  local plan = ns.PlanPanel.Refresh()
  if not (plan and #plan.steps > 0) then problems[#problems + 1] = { screen = "panel-plan", msg = "no plan beside the profession window" } end
end)
screen("panel-plan-step", "MerchantsEyePanel", function()
  local plan = ns.PlanPanel.Refresh()
  ns.PlanPanel.Pick(plan.steps[#plan.steps])
  -- Mooncloth Robe needs Bolt of Runecloth, which this Tailor crafts: "Make N" on its row
  local made = false
  ns.db.crafts[14048] = 9001
  ns.PlanPanel.Refresh()
  local sb = ns.PlanPanel._step and ns.PlanPanel._step()
  for _, r in ipairs(sb and sb.rows or {}) do if r.make and r.make:IsShown() and r.make.rid == 9001 then made = true end end
  if not made then problems[#problems + 1] = { screen = "panel-plan-step", msg = "no Make button for Bolt of Runecloth" } end
end)
screen("panel-recipe-again", "MerchantsEyePanel", function() ns.DetailPanel.SetPane("recipe") end)
screen("panel-plan-off", "MerchantsEyePanel", function()
  ns.DetailPanel.SetPane("plan"); ns.db.settings.planner.panel = false; ns.DetailPanel.Refresh()
  if ns.DetailPanel.Pane() ~= "recipe" then problems[#problems + 1] = { screen = "panel-plan-off", msg = "plan tab shown with the setting off" } end
end)
ns.db.settings.planner.panel = true; windowOpen = false; ProfessionsFrame:Hide(); MW.Open("professions")

-- Empty states: a fresh character with nothing recorded.
screen("empty-ledger", main, function()
  M.FireEvent("AUCTION_HOUSE_CLOSED")
  ns.Ledger.Reset(ns.db.ledger); ns.db.gold = {}
  MW.Open("ledger"); ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.Refresh()
end)
screen("empty-inventory", main, function() for k in pairs(ns.db.holdings) do ns.db.holdings[k] = nil end; MW.Open("inventory") end)
screen("empty-restock", main, function() MW.Open("restock") end)
screen("empty-flips", main, function() ForeverDB, UnitFactionGroup = nil, nil; ns.db.merchants = {}; MW.Open("flips"); ns.FlipsWindow.ShowGroup("all") end)
screen("empty-shopping", main, function() ns.Lists.Clear(ns.db.lists, nil); MW.Open("shopping") end)
screen("empty-professions", main, function()
  OneForAll_API = nil; ns.RecipeBook.Invalidate(); ns.db.profs, ns.db.trainers, ns.db.recipes = {}, {}, {}
  MW.Open("professions"); ns.ProfessionsWindow.Page("overview")
end)
screen("empty-professions-page", main, function() ns.ProfessionsWindow.Page("Tailoring") end)

-- Merchant's Hand's AH window in this theme (its panels with data are in Hand/Tests/ui.lua; here
-- the window's chrome, boxes, buttons and text boxes are drawn and checked like Eye's).
for _, tab in ipairs({ "search", "post", "auctions" }) do
  screen("hand-" .. tab, "MerchantsHandFrame", function()
    if _G.MerchantsEyeMain then _G.MerchantsEyeMain:Hide() end
    for _, n in ipairs({ "MerchantsEyeList", "MerchantsEyeBuyPopup", "MerchantsEyeSettings" }) do if _G[n] then _G[n]:Hide() end end
    M.FireEvent("AUCTION_HOUSE_SHOW")
    ns.Window.Show(tab)
    if tab == "search" then -- a few results, so the list's rows are drawn in this theme too
      local rows = {}
      for i, it in ipairs(D.HAND_ROWS) do
        rows[i] = { key = { itemID = it[1] }, id = it[1], name = it[2], quality = it[3], icon = D.Icon(it[1]),
          commodity = it[3] < 4, qty = it[4], price = it[5], market = it[5] * 1.1, pct = 91 }
      end
      ns.Browse.rows = rows
      ns.SearchPanel.Draw()
    end
  end)
end
-- Search & Buy with a result picked: its heading, the listing ladder with what buying down to each
-- row costs (the rows Buy would take lit), and the money lines, as the Sell tab has them.
screen("hand-search-picked", "MerchantsHandFrame", function()
  ns.Window.Show("search")
  local tiers = {}
  for i, t in ipairs(D.HAND_TIERS) do
    tiers[i] = { quantity = t[1], unitPrice = t[2] }
  end
  ns.Search.results[D.HAND_ROWS[1][1]] = { tiers = tiers, ownQty = 0 }
  for _, r in ipairs(ns.Browse.rows) do if r.id == D.HAND_ROWS[1][1] then ns.SearchPanel.Select(r) end end
  local f = _G.MerchantsHandSearch
  f.qty:SetText("60"); ns.SearchPanel.Draw()
  local lit = 0
  for _, b in ipairs(f.detail.ladder) do if b:IsShown() and b.hl:IsShown() then lit = lit + 1 end end
  if lit ~= 3 then problems[#problems + 1] = { screen = "hand-search-picked", msg = "60 bought cheapest first should light 3 ladder rows, lit " .. lit } end
  local pay = f.detail.sum.rows[3]
  if not (pay:IsShown() and pay.label:GetText() == "You pay" and (pay.value:GetText() or ""):find("s", 1, true)) then
    problems[#problems + 1] = { screen = "hand-search-picked", msg = "no You pay line" }
  end
end)

-- Sell and My Auctions with the sample character's bags and auctions: an auction house built from
-- the sample prices (each item's listings start at its AH price), your own listings among them.
do
  local function link(id) return "|cffffffff|Hitem:" .. id .. "|h[" .. D.ITEMS[id][1] .. "]|h|r" end
  local function ladder(id)
    local p = D.ITEMS[id] and D.ITEMS[id][8]
    if not p then return {} end
    return { { unitPrice = p, quantity = 6, numOwnerItems = 0 }, { unitPrice = math.floor(p * 1.02), quantity = 14, numOwnerItems = 0 },
      { unitPrice = math.floor(p * 1.05), quantity = 9, numOwnerItems = 0 }, { unitPrice = math.floor(p * 1.12), quantity = 40, numOwnerItems = 0 } }
  end
  local function commodity(id) return (D.ITEMS[id][6] or 1) > 1 end
  local mine = D.HOLDINGS[D.ME_KEY]
  local owned = {}
  local ids = {}
  for id in pairs(mine.ah or {}) do if D.ITEMS[id] then ids[#ids + 1] = id end end
  table.sort(ids)
  for i, id in ipairs(ids) do
    local p = D.ITEMS[id][8] or 10000
    owned[i] = { auctionID = 900 + i, itemKey = { itemID = id }, quantity = mine.ah[id], itemLink = link(id),
      buyoutAmount = math.floor(p * (i % 3 == 0 and 1.08 or 1)) * (commodity(id) and 1 or mine.ah[id]), status = 0, timeLeftSeconds = 3600 * (2 + i * 3) }
  end
  local function slotItem(b, s) return bagSlots[b .. ":" .. s] end
  ItemLocation = { CreateFromBagAndSlot = function(_, b, s)
    return { bag = b, slot = s, IsValid = function() return true end, GetBagAndSlot = function() return b, s end } end }
  C_Item.GetItemID = function(loc) local i = slotItem(loc.bag, loc.slot); return i and i.itemID end
  C_Item.GetCurrentItemLevel = function(loc) local i = slotItem(loc.bag, loc.slot); return i and D.ITEMS[i.itemID][3] end
  local ah = {
    MakeItemKey = function(id) return { itemID = id } end, IsThrottledMessageSystemReady = function() return true end,
    SendSearchQuery = function() end, SendBrowseQuery = function() end, ReplicateItems = function() end, QueryOwnedAuctions = function() end,
    GetBrowseResults = function() return {} end, HasFullBrowseResults = function() return true end,
    GetNumCommoditySearchResults = function(id) return #ladder(id) end,
    GetCommoditySearchResultInfo = function(id, i) return ladder(id)[i] end, HasFullCommoditySearchResults = function() return true end,
    GetNumItemSearchResults = function(k) return #ladder(k.itemID) end,
    GetItemSearchResultInfo = function(k, i) local t = ladder(k.itemID)[i]; return t and { auctionID = i, quantity = 1, buyoutAmount = t.unitPrice } end,
    GetItemKeyInfo = function(k) local it = D.ITEMS[k.itemID]; return it and { itemName = it[1], quality = it[2], isCommodity = commodity(k.itemID), iconFileID = D.Icon(k.itemID) } end,
    GetItemKeyFromItem = function(loc) local i = slotItem(loc.bag, loc.slot); return { itemID = i.itemID, itemLevel = D.ITEMS[i.itemID][3] } end,
    GetItemCommodityStatus = function(loc) local i = slotItem(loc.bag, loc.slot); return (i and commodity(i.itemID)) and 2 or 1 end,
    IsSellItemValid = function() return true end,
    CalculateCommodityDeposit = function(id, d, q) return math.floor((D.ITEMS[id] and D.ITEMS[id][7] or 0) * 0.05 * d / 12) * q end,
    CalculateItemDeposit = function(loc, d, q) local i = slotItem(loc.bag, loc.slot); return math.floor(D.ITEMS[i.itemID][7] * 0.05 * d / 12) * q end,
    PostCommodity = function() end, PostItem = function() end,
    GetNumOwnedAuctions = function() return #owned end, GetOwnedAuctionInfo = function(i) return owned[i] end,
    CanCancelAuction = function() return true end, GetCancelCost = function() return 0 end, CancelAuction = function() end,
    GetQuoteDurationRemaining = function() return 0 end,
  }
  local function withAH(fn) return function() C_AuctionHouse = ah; fn() end end
  screen("hand-post-picked", "MerchantsHandFrame", withAH(function()
    M.FireEvent("AUCTION_HOUSE_SHOW")
    ns.Window.Show("post")
    local rows = ns.PostWindow.Refresh() or {}
    local pick
    for _, r in ipairs(rows) do if r.id == D.SELL_PICK then pick = r end end
    if not pick then problems[#problems + 1] = { screen = "hand-post-picked", msg = "nothing to sell from the bags" }; return end
    ns.PostWindow.Select(pick)
    M.FireEvent(commodity(pick.id) and "COMMODITY_SEARCH_RESULTS_UPDATED" or "ITEM_SEARCH_RESULTS_UPDATED", commodity(pick.id) and pick.id or { itemID = pick.id })
  end))
  screen("hand-auctions-picked", "MerchantsHandFrame", withAH(function()
    ns.Window.Show("auctions")
    ns.Owned.Refresh(true)
    M.FireEvent("OWNED_AUCTIONS_UPDATED")
    for _, id in ipairs(ids) do
      if commodity(id) then M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", id) else M.FireEvent("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id }) end
    end
    M.Settle()
    local rows = ns.AuctionsPanel.Rows()
    if #rows == 0 then problems[#problems + 1] = { screen = "hand-auctions-picked", msg = "your auctions are not listed" }
    else ns.AuctionsPanel.Select(rows[1]) end
  end))
end

-- Stacking: every Eye and Hand window is made by W.Window (one strata per kind, toplevel, raised
-- when it opens), so two open windows never draw through each other. Not windows of their own: the
-- recipe panel (docks into other windows) and the settings pages (they live in the game's Settings).
do
  local docked = { MerchantsEyePanel = true, MerchantsEyeSettings = true, MerchantsHandSettings = true }
  for _, c in ipairs(UIParent._children or {}) do
    local n = c.GetName and c:GetName()
    if n and (n:find("^MerchantsEye") or n:find("^MerchantsHand")) and c._kind == "Frame" and c.SetBackdrop and not docked[n] then
      if not c.eyeWindow then problems[#problems + 1] = { screen = "stacking", msg = n .. " is not made with W.Window" }
      elseif not c:IsToplevel() then problems[#problems + 1] = { screen = "stacking", msg = n .. " is not toplevel" }
      elseif c:GetFrameStrata() ~= ns.Widgets.WINDOW_STRATA and c:GetFrameStrata() ~= ns.Widgets.DIALOG_STRATA then
        problems[#problems + 1] = { screen = "stacking", msg = n .. " sits on its own layer: " .. c:GetFrameStrata() }
      end
    end
  end
  -- the one opened last is on top: Hand's window over the crafting window, then back
  local hand, craft = _G.MerchantsHandFrame, _G.MerchantsEyeCrafting
  if hand and craft then
    craft:Hide(); hand:Hide(); craft:Show(); hand:Show()
    if not (hand._raisedAt and craft._raisedAt and hand._raisedAt > craft._raisedAt) then
      problems[#problems + 1] = { screen = "stacking", msg = "the window opened last was not raised above the other" }
    end
    hand:Hide(); craft:Hide()
  end
  -- every window shares one layer (only questions sit above), so none keeps itself on top
  for _, n in ipairs({ "MerchantsEyeMain", "MerchantsEyeList", "MerchantsEyeCrafting", "MerchantsHandFrame", "MerchantsEyeLedger" }) do
    local w = _G[n]
    if w and w:GetFrameStrata() ~= ns.Widgets.WINDOW_STRATA then
      problems[#problems + 1] = { screen = "stacking", msg = n .. " is on layer " .. w:GetFrameStrata() .. ", not the windows' layer" }
    end
  end
  -- a window comes up when opened, clicked or dragged, never by refreshing itself: the shopping
  -- list on its own and inside the main window (its Shopping tab)
  local list = _G.MerchantsEyeList
  if list and craft then
    for _, inMain in ipairs({ false, true }) do
      list:Hide(); craft:Hide(); MW.Hide()
      if inMain then MW.Open("shopping") else ns.ListWindow.OpenAlone() end
      local win = list:GetParent() == UIParent and list or _G.MerchantsEyeMain
      local where = inMain and " (in the main window)" or ""
      if inMain ~= (win == _G.MerchantsEyeMain) then problems[#problems + 1] = { screen = "stacking", msg = "shopping list not where expected" .. where } end
      craft:Show()
      local before = win._raisedAt
      ns.ListWindow.Refresh(); M.Settle()
      if win._raisedAt ~= before then problems[#problems + 1] = { screen = "stacking", msg = "the shopping list raised itself on a refresh" .. where } end
      list:GetScript("OnDragStart")(list); list:GetScript("OnDragStop")(list)
      if not (win._raisedAt and craft._raisedAt and win._raisedAt > craft._raisedAt) then
        problems[#problems + 1] = { screen = "stacking", msg = "dragging the shopping list did not bring it on top" .. where }
      end
    end
    list:Hide(); craft:Hide(); MW.Hide()
  end
end

-- Windows remember where you drag them, across reloads (Aj: the crafting window reset each time).
do
  local W = ns.Widgets
  local f = W.Window("MerchantsEyeTestPlace", { width = 200, height = 100 })
  f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "CENTER", -300, 40)
  f:GetScript("OnDragStart")(f); f:GetScript("OnDragStop")(f)
  ns.db.settings.appearance.windows.MerchantsEyeTestPlace2 = ns.db.settings.appearance.windows.MerchantsEyeTestPlace
  local again = W.Window("MerchantsEyeTestPlace2", { width = 200, height = 100 })
  local p, _, rp, x, y = again:GetPoint(1)
  if not (p == "CENTER" and x == -300 and y == 40) then
    problems[#problems + 1] = { screen = "stacking", msg = "a dragged window's place is not remembered: " .. tostring(p) .. " " .. tostring(x) .. "," .. tostring(y) }
  end
  ns.db.settings.appearance.windows.MerchantsEyeTestPlace, ns.db.settings.appearance.windows.MerchantsEyeTestPlace2 = nil, nil
end

-- Report ---------------------------------------------------------------------------------------
local errs = ns.Diagnostics.Errors()
for _, e in ipairs(errs) do problems[#problems + 1] = { screen = "addon", msg = "error recorded: " .. tostring(e) } end
local f = io.open(OUT .. "report.txt", "w")
local function out(line) print(line); f:write(line, "\n") end
for _, s in ipairs(screens) do
  if #s.found > 0 then
    out(s.name .. ":")
    for n, p in ipairs(s.found) do out(string.format("  %d. [%s] %s  (%s)", n, p.level, p.msg, path(p.fs))) end
  end
end
for _, p in ipairs(problems) do if not p.fs then out("[error] " .. p.screen .. ": " .. p.msg) end end
out(string.format("%d screens, %d problems, %d warnings", #screens, #problems, #warnings))
f:close()
local failed = not SHOWCASE and (#problems > 0 or (strict and #warnings > 0))
print(failed and "UI test FAILED" or "UI test passed")
os.exit(failed and 1 or 0)
