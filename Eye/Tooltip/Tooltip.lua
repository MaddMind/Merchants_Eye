-- Item tooltips, through the game's TooltipDataProcessor (Forever builds item tooltips with it).
-- Plain view: one "AH Price:" line right under the game's Sell Price, so it reads as part of the
-- tooltip. Hold Shift for the full Merchant's Eye block and Alt for price history (configurable).
-- Waylaid crates get the cost to fill them. Nothing shows while AHledger's own tooltip block is
-- on, so the same prices never show twice (merchant flips and crate fills still do).
local _, ns = ...
local On = ns.Modules.On("tooltip")
local Tip = {}
ns.Tooltip = Tip

local function S() return ns.db and ns.db.settings.tooltip end
local function ledgerOn() local l = ns.db and ns.db.settings.ledger; return l and l.tooltip and ns.Modules.IsOn("ledger") end

local KEY_LABEL = { shift = "Shift", alt = "Alt", ctrl = "Ctrl" }

-- Money with the game's coin icons, like its own Sell Price line.
local function coins(c) return ns.Currency.Icons(c, { compact = 100 }) end

-- The size of the coins on the game's own Sell Price line in this tooltip, read off its money
-- frame; nil when it has none.
local function readCoinSize(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  if not name then return nil end
  for i = 1, (tooltip.shownMoneyFrames or 1) do
    local mf = _G[name .. "MoneyFrame" .. i]
    if mf and mf.IsShown and mf:IsShown() and mf.GetName then
      for _, unit in ipairs({ "Copper", "Silver", "Gold" }) do
        local b = _G[mf:GetName() .. unit .. "Button"]
        if b and b.IsShown and b:IsShown() then
          local tex = b.GetNormalTexture and b:GetNormalTexture()
          local h = (tex and tex.GetHeight and tex:GetHeight()) or (b.GetHeight and b:GetHeight())
          -- the game hides some sizes from addons ("secret" values); never compare those
          if issecretvalue and issecretvalue(h) then return nil end
          if type(h) == "number" and h > 0 then return math.floor(h + 0.5) end
        end
      end
    end
  end
  return nil
end

local function sellCoinSize(tooltip)
  local ok, size = pcall(readCoinSize, tooltip)
  return ok and size or nil
end

-- The AH Price line, drawn with the game's own money frame (SetTooltipMoney, as its Sell Price
-- line is), so the coins match exactly. Where that fails: text with coin icons at the size the
-- Sell Price line uses (13 px, the game's small money frame, when there is none to measure).
-- The gap between a money frame's label and its first coin, in pixels; nil when it can't be read.
local UNITS = { "Gold", "Silver", "Copper" }
local function part(mf, key)
  return mf[key .. "Button"] or mf[key] or (mf.GetName and _G[mf:GetName() .. key .. "Button"]) or (mf.GetName and _G[mf:GetName() .. key])
end
-- The space between a money frame's label and its first coin. Read from the game's own anchors
-- (the coins hang off the label's right edge by an offset, minus the coin widths), so it works
-- while the tooltip is still being built and has no screen positions yet.
local function prefixOf(mf) return mf.PrefixText or (mf.GetName and _G[mf:GetName() .. "PrefixText"]) end
local function labelGap(mf)
  local prefix, copper = prefixOf(mf), part(mf, "Copper")
  if not (prefix and prefix.IsShown and prefix:IsShown() and copper and copper.GetPoint) then return nil end
  local _, rel, _, x = copper:GetPoint(1)
  if rel ~= prefix or not x then return nil end
  local used = 0
  for _, unit in ipairs(UNITS) do
    local btn = part(mf, unit)
    if btn and btn.IsShown and btn:IsShown() and btn.GetWidth then used = used + (btn:GetWidth() or 0) end
  end
  return x - used
end

-- The same space as drawn on screen: label's right edge to the first digit's left edge. Only
-- known once the tooltip has been laid out (a frame later).
local function textOf(b)
  return b and (b.Text or (b.GetFontString and b:GetFontString()) or (b.GetName and _G[b:GetName() .. "Text"]))
end
local function drawnGap(mf)
  local prefix = prefixOf(mf)
  local right = prefix and prefix.IsShown and prefix:IsShown() and prefix.GetRight and prefix:GetRight()
  if not right then return nil end
  for _, unit in ipairs(UNITS) do
    local btn = part(mf, unit)
    if btn and btn.IsShown and btn:IsShown() then
      local t = textOf(btn)
      local left = t and t.GetLeft and t:GetLeft()
      return left and (left - right) or nil
    end
  end
end
local function r1(v) return v and math.floor(v * 10 + 0.5) / 10 end

-- What the money frames in a tooltip look like, for /meye status.
local function describe(tooltip, name, n)
  local out = { "frames " .. tostring(n) }
  for i = 1, (n or 0) do
    local mf = _G[name .. "MoneyFrame" .. i]
    if not mf then out[#out + 1] = "#" .. i .. " missing"
    else
      local prefix = prefixOf(mf)
      local copper = part(mf, "Copper")
      local rel, x
      if copper and copper.GetPoint then _, rel, _, x = copper:GetPoint(1) end
      out[#out + 1] = string.format("#%d %s label=%q anchor=%s x=%s gap=%s drawn=%s", i, mf.IsShown and mf:IsShown() and "shown" or "hidden",
        tostring(prefix and prefix.GetText and prefix:GetText()), rel == prefix and "label" or tostring(rel and rel.GetName and rel:GetName() or rel),
        tostring(r1(x)), tostring(r1(labelGap(mf))), tostring(r1(drawnGap(mf))))
    end
  end
  return table.concat(out, "; ")
end

local function copyFont(to, from)
  if not (to and from and to.SetFont and from.GetFont) then return false end
  local font, size, flags = from:GetFont()
  if not font then return false end
  to:SetFont(font, size, flags)
  if from.GetTextColor and to.SetTextColor then to:SetTextColor(from:GetTextColor()) end
  if from.GetShadowOffset and to.SetShadowOffset then to:SetShadowOffset(from:GetShadowOffset()) end
  return true
end

-- Make the AH Price money frame look exactly like the Sell Price one in the same tooltip (or the
-- last one seen): the same fonts (another addon may restyle only the first money frame), then the
-- same gap between the label and the first coin (the game places coins by its own width sums,
-- which can leave a wider gap after "AH Price:"). Returns the pixels the coins moved, or nil.
-- How this tooltip draws its Sell Price line, for /meye status: the line's own text (escapes
-- shown) and any child frame that looks like a money display, with where it sits.
local function esc(t) return (tostring(t):gsub("|", "||")) end
function Tip.DescribeSellPrice(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  if not name then return "no tooltip name" end
  local out = {}
  for i = 1, (tooltip.NumLines and tooltip:NumLines() or 0) do
    local l, r = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
    local t = l and l.GetText and l:GetText()
    if t and (t:find("Sell", 1, true) or (SELL_PRICE and t:find(SELL_PRICE, 1, true))) then
      out[#out + 1] = string.format("line %d %q w=%s right=%q", i, esc(t), tostring(r1(l.GetStringWidth and l:GetStringWidth())),
        esc(r and r.IsShown and r:IsShown() and r.GetText and r:GetText() or ""))
    end
  end
  if tooltip.GetChildren then
    for _, c in ipairs({ tooltip:GetChildren() }) do
      local cn = c.GetName and c:GetName()
      local money = c.PrefixText or c.GoldButton or c.SilverButton or c.CopperButton or (cn and (_G[cn .. "SilverButton"] or _G[cn .. "PrefixText"]))
        or (cn and cn:find("Money", 1, true))
      if money and c.IsShown and c:IsShown() then
        local p, rel, rp, x = c:GetPoint(1)
        local relName = rel and rel.GetName and rel:GetName() or tostring(rel)
        out[#out + 1] = string.format("frame %s at %s %s %s %s", tostring(cn or (c.GetDebugName and c:GetDebugName()) or "?"), tostring(p), tostring(relName), tostring(rp), tostring(r1(x)))
      end
    end
  end
  return #out > 0 and table.concat(out, "; ") or "no Sell Price line found"
end

local ref -- { mf = Sell Price money frame, gap = label-to-coin gap }
function Tip.MatchSellPrice(tooltip, money)
  local name = tooltip.GetName and tooltip:GetName()
  local n = tooltip.shownMoneyFrames
  if not (name and n and n > 0) then return nil end
  local ours = _G[name .. "MoneyFrame" .. n]
  if not ours then return nil end
  for i = 1, n - 1 do
    local mf = _G[name .. "MoneyFrame" .. i]
    local p = mf and mf.IsShown and mf:IsShown() and prefixOf(mf)
    if p and p.IsShown and p:IsShown() then ref = { mf = mf, gap = labelGap(mf) or (ref and ref.gap) }; break end
  end
  if ref and ref.mf ~= ours then -- with no Sell Price line, ours may be the very frame Sell Price used before
    local changed = false
    for _, unit in ipairs(UNITS) do
      if copyFont(textOf(part(ours, unit)), textOf(part(ref.mf, unit))) then changed = true end
    end
    copyFont(prefixOf(ours), prefixOf(ref.mf))
    -- the coin widths come from the text widths, so lay the frame out again in the new font
    if changed and MoneyFrame_Update and money then MoneyFrame_Update(ours:GetName(), money) end
  end
  local shift
  local gap, copper = labelGap(ours), part(ours, "Copper")
  if gap and ref and ref.gap and copper then
    shift = ref.gap - gap
    if math.abs(shift) >= 0.5 then
      local point, rel, relPoint, x, y = copper:GetPoint(1)
      copper:ClearAllPoints()
      copper:SetPoint(point, rel, relPoint, x + shift, y or 0)
    else
      shift = 0
    end
  end
  Tip.moneyFrames = describe(tooltip, name, n)
  Tip.sellLine = Tip.DescribeSellPrice(tooltip)
  -- a frame later, when the tooltip has screen positions: check the gap as actually drawn and
  -- close whatever difference is left (fonts can draw narrower than the game measured them)
  local refMf = ref and ref.mf ~= ours and ref.mf
  if refMf and C_Timer and C_Timer.After then
    C_Timer.After(0, function()
      local ok, err = pcall(function()
        if not (ours.IsShown and ours:IsShown() and refMf.IsShown and refMf:IsShown()) then return end
        local want, have = drawnGap(refMf), drawnGap(ours)
        if want and have and math.abs(want - have) >= 0.5 then
          local point, rel, relPoint, x, y = copper:GetPoint(1)
          copper:ClearAllPoints()
          copper:SetPoint(point, rel, relPoint, x + (want - have), y or 0)
          Tip.inlineHow = (Tip.inlineHow or "") .. string.format("; drawn gap fixed %+.1f px", want - have)
        end
        Tip.moneyFrames = describe(tooltip, name, n)
      end)
      if not ok then ns.Diagnostics.Record("tooltip drawn gap", err) end
    end)
  end
  return shift
end

local moneyFailed -- the first failure is recorded for /meye status
-- The game's own Sell Price line when it is text with coin-atlas markup (as on Forever):
-- returns the line's text colour and the atlas size args (":14:14:2:0"), or nil.
function Tip.SellPriceAtlas(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  if not name then return nil end
  for i = 1, (tooltip.NumLines and tooltip:NumLines() or 0) do
    local fs = _G[name .. "TextLeft" .. i]
    local t = fs and fs.GetText and fs:GetText()
    if issecretvalue and issecretvalue(t) then t = nil end
    local args = type(t) == "string" and t:match("|A:coin%-%a+(:[%d%.%-:]+)|a")
    if args then
      local r, g, b = 1, 1, 1
      if fs.GetTextColor then r, g, b = fs:GetTextColor() end
      return args, r, g, b, fs, t:match("^(.-)%s*%-?%d")
    end
  end
  return nil
end

-- The AH Price label padded so "Price:" ends where Sell Price's does: the width difference of
-- the two labels in the Sell Price line's own font, measured once per font and filled with a
-- transparent inline texture between "AH" and "Price:". Falls back to the plain label.
local BLANK = "Interface\\AddOns\\MerchantsEye\\Media\\Blank"
local measurer, padCache = nil, {}
function Tip.PaddedLabel(fs, sellLabel, label)
  local first, rest = label:match("^(%S+)(%s.*)$")
  if not (first and fs and fs.GetFont and sellLabel and CreateFrame) then return label end
  local font, size, flags = fs:GetFont()
  if not font then return label end
  local key = font .. ":" .. tostring(size) .. ":" .. tostring(flags) .. ":" .. sellLabel .. ":" .. label
  local pad = padCache[key]
  if pad == nil then
    if not measurer then
      local f = CreateFrame("Frame", nil, UIParent); f:Hide()
      measurer = f:CreateFontString(nil, "OVERLAY")
    end
    measurer:SetFont(font, size, flags)
    measurer:SetText(sellLabel); local a = (measurer.GetStringWidth and measurer:GetStringWidth()) or 0
    measurer:SetText(label); local b = (measurer.GetStringWidth and measurer:GetStringWidth()) or 0
    pad = (a > 0 and b > 0) and math.floor(a - b + 0.5) or 0
    padCache[key] = pad
  end
  if pad <= 0 then return label end
  return first .. string.format("|T%s:1:%d|t", BLANK, pad) .. rest
end

function Tip.AddInline(tooltip, l)
  -- guarded: the tooltip's own text can be hidden from addons too
  local sok, args, sr, sg, sb, sfs, sellLabel = pcall(Tip.SellPriceAtlas, tooltip)
  if not sok then args = nil end
  if args then
    local label = l.label
    local pok, padded = pcall(Tip.PaddedLabel, sfs, sellLabel, l.label)
    if pok and padded then label = padded end
    local padW = label:match(":1:(%d+)|t")
    Tip.inlineHow = "text with coin atlas " .. args .. ", copied from Sell Price; label padded " .. (padW or "0") .. " px"
    Tip.lastAtlas = { args, sr, sg, sb }
    if ns.db then ns.db.tooltipAtlas = Tip.lastAtlas end -- remembered, so the next session knows from the start
    local note = l.noteWith and l.noteWith(function(c) return ns.Currency.Atlas(c, { compact = 100, args = args }) end) or l.note or ""
    tooltip:AddLine(label .. " " .. ns.Currency.Atlas(l.money, { compact = 100, args = args }) .. note, l.r or sr, l.g or sg, l.b or sb)
    return "atlas"
  end
  -- No Sell Price line (an item vendors won't buy) on a client that writes Sell Price as coin
  -- text (Forever): the same coin text as the last Sell Price seen, not the money frame.
  local last = Tip.lastAtlas or (ns.db and type(ns.db.tooltipAtlas) == "table" and ns.db.tooltipAtlas) or nil
  if last and type(last[1]) == "string" then
    Tip.inlineHow = "text with coin atlas " .. last[1] .. ", as the last Sell Price (none here)"
    local note = l.noteWith and l.noteWith(function(c) return ns.Currency.Atlas(c, { compact = 100, args = last[1] }) end) or l.note or ""
    tooltip:AddLine(l.label .. " " .. ns.Currency.Atlas(l.money, { compact = 100, args = last[1] }) .. note, l.r or last[2], l.g or last[3], l.b or last[4])
    return "atlas"
  end
  if SetTooltipMoney and tooltip.GetName and tooltip:GetName() then
    local ok, err = pcall(SetTooltipMoney, tooltip, l.money, nil, l.label, l.note ~= "" and l.note or nil)
    if ok then
      local aok, shift = pcall(Tip.MatchSellPrice, tooltip, l.money)
      if not aok then ns.Diagnostics.Record("tooltip match Sell Price", shift); shift = nil end
      Tip.inlineHow = "the game's money frame" .. (shift and string.format(", font and spacing matched to Sell Price (coins moved %+.1f px)", shift) or " (not aligned: no Sell Price seen yet)")
      return "money frame"
    end
    if not moneyFailed then moneyFailed = true; ns.Diagnostics.Record("tooltip money frame", err) end
  end
  local measured = sellCoinSize(tooltip)
  local size = measured or 13
  Tip.inlineHow = "text, coins " .. size .. " px" .. (measured and " (read off Sell Price)" or " (default)")
    .. (SetTooltipMoney and "" or "; SetTooltipMoney is missing")
  tooltip:AddLine(l.label .. " " .. ns.Currency.Icons(l.money, { compact = 100, size = size }) .. (l.note or ""), l.r, l.g, l.b)
  return "text"
end
local addInline = Tip.AddInline

local function keys()
  return { shift = IsShiftKeyDown and IsShiftKeyDown(), alt = IsAltKeyDown and IsAltKeyDown(), ctrl = IsControlKeyDown and IsControlKeyDown() }
end

local function lineTexts(data)
  local out = {}
  for _, l in ipairs(data and data.lines or {}) do out[#out + 1] = l.leftText end
  return out
end

local function sourceLabel(q)
  if not q or q.source == "ahledger" or not q.source then return nil end
  local src = ns.Sources.Get(q.source)
  if q.source == "scan" then return "your last scan" end
  return src and src.label or q.source
end

-- Whether this item gets our lines, and why not. Exposed for /meye status and tests.
function Tip.Wanted(itemID, data)
  local s = S()
  if not (s and s.enabled) then return false, "off" end
  if not itemID then return false, "no item" end
  local ahl = ns.Sources.Get("ahledger")
  if s.hideWhenAHledgerTooltip ~= false and ahl and ns.Sources.IsAvailable("ahledger") and ahl.Extra.IsTooltipOn() then
    return false, "AHledger's own tooltip is on"
  end
  if not s.categories.crate and ns.TooltipLines.IsCrate(lineTexts(data)) then return false, "Waylaid crate" end
  local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID))
  local cat = ns.TooltipLines.Category(classID)
  if s.categories[cat] == false then return false, cat .. " items are off" end
  return true
end

local function addLines(tooltip, lines)
  for _, l in ipairs(lines) do
    if l.right then
      tooltip:AddDoubleLine(l.left, l.right, l.r or 1, l.g or 1, l.b or 1, l.rr or 1, l.rg or 1, l.rb or 1)
    else
      tooltip:AddLine(l.left, l.r or 1, l.g or 1, l.b or 1)
    end
  end
end

-- Flip lines for an item the open merchant sells, in Build's line shape; {} when none.
local function flipLines(itemID, now)
  local v = ns.db and ns.db.settings.vendor
  if not (v and v.tooltip and itemID and ns.Vendor and ns.VendorMarkers and ns.Modules.IsOn("vendor")) then return {} end
  if not (MerchantFrame and MerchantFrame:IsShown()) then return {} end
  local r = ns.VendorMarkers.Flip(itemID, ns.Vendor.Current(itemID), now)
  local money = coins
  local out = {}
  for _, l in ipairs(ns.VendorDeals.Lines(r, money, ns.db.settings.profit.feeBps / 100)) do
    local c = ns.RowFormat.COLORS[l.tone] or ns.RowFormat.COLORS.neutral
    if l.right then
      out[#out + 1] = { left = l.left, right = l.right, r = 1, g = 0.82, b = 0, rr = c[1], rg = c[2], rb = c[3] }
    else
      out[#out + 1] = { left = l.left, r = c[1], g = c[2], b = c[3] }
    end
  end
  local due = ns.VendorMarkers.RestockDue(now)[itemID]
  if due then
    out[#out + 1] = { left = "Restock: you have " .. due.have .. " of " .. due.target .. ", buy " .. due.need, r = 0.45, g = 0.75, b = 1 }
  end
  return out
end

-- Disenchant lines. Plain view: one "Disenchant:" money line when it is the best use (or always,
-- by setting). Detail view: the expected value and each material with its chance.
local function deSetting() local t = S(); return t and t.disenchant or "best" end
function Tip.DisenchantInline(itemID, q, now)
  local mode = deSetting()
  if mode == "off" then return nil end
  local de = ns.Disenchant.ForItem(itemID, now)
  if not de then return nil end
  local feeBps = ns.db.settings.profit.feeBps
  local sale = q and ns.VendorDeals.SalePrice(q)
  local ah = sale and (sale - math.floor(sale * feeBps / 10000)) or nil
  local vendor = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(itemID)) or nil
  local best, gain, close = ns.Disenchant.BestUse(de, ah, vendor)
  if mode == "best" and best ~= "disenchant" then return nil end
  local note = ""
  if best == "disenchant" then
    note = close and "|cff888888  (about the same as selling)|r" or ("|cff40cc59  (best, +" .. ns.Currency.Coins(gain, { compact = 100 }) .. ")|r")
  end
  return { left = "Disenchant: " .. coins(de) .. note, r = 1, g = 1, b = 1, money = de, label = "Disenchant:", note = note }
end
function Tip.DisenchantDetail(itemID, now)
  if deSetting() == "off" then return {} end
  local de, yield = ns.Disenchant.ForItem(itemID, now)
  if not yield then return {} end
  local out = { { left = "Disenchant (expected)", right = de and coins(de) or "|cff888888no price|r", r = 1, g = 0.82, b = 0 } }
  for _, y in ipairs(yield) do
    local qty = y.min == y.max and tostring(y.min) or (y.min .. "-" .. y.max)
    local pct = y.chance >= 0.995 and "" or (" (" .. math.floor(y.chance * 1000 + 0.5) / 10 .. "%)")
    out[#out + 1] = { left = "  " .. qty .. " " .. (y.name or "?") .. pct, right = y.unit and (coins(y.unit) .. " each") or "|cff888888--|r",
      r = 0.8, g = 0.8, b = 0.8 }
  end
  return out
end

-- A Waylaid crate's bundles, remembered from its tooltip (so the Bags tab can price crates in
-- your bags without hovering them again).
function Tip.CrateBundles(itemID, data)
  local bundles = ns.Crates.Parse(lineTexts(data))
  if bundles and itemID and ns.db then ns.db.crates[itemID] = { bundles = bundles } end
  if not bundles and itemID and ns.db and ns.db.crates[itemID] then bundles = ns.db.crates[itemID].bundles end
  return bundles
end

-- Priced bundles for n crates, with lookups from the market, names and bags.
function Tip.PriceCrate(bundles, n, now)
  return ns.Crates.Price(bundles, {
    id = function(name) return ns.Items.IdByName(name) end,
    price = function(id) return (ns.Market.BuyPrice(ns.Market.Quote(id, now))) end,
    owned = function(id) return C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or 0 end,
  }, n)
end

local function crateLines(itemID, data, now)
  local bundles = Tip.CrateBundles(itemID, data)
  if not bundles then return {} end
  local res = Tip.PriceCrate(bundles, 1, now)
  local money = coins
  local out = { { left = "Cost to fill (one bundle)", right = "you pay", r = 1, g = 0.82, b = 0, rr = 0.6, rg = 0.6, rb = 0.6 } }
  for i, o in ipairs(res.options) do
    local left = o.qty .. " " .. o.name .. ((o.owned > 0 and o.buy > 0) and (" (have " .. o.owned .. ")") or "")
    local right, c
    if o.cost == 0 then right, c = "you have them", ns.RowFormat.COLORS.good
    elseif o.cost then right, c = money(o.cost), i == res.cheapest and ns.RowFormat.COLORS.good or ns.RowFormat.COLORS.neutral
    elseif not o.id then right, c = "item not seen yet", ns.RowFormat.COLORS.missing
    else right, c = "no price", ns.RowFormat.COLORS.missing end
    if i == res.cheapest then left = left .. "  (cheapest)" end
    local lc = i == res.cheapest and ns.RowFormat.COLORS.good or { 0.85, 0.85, 0.85 }
    out[#out + 1] = { left = "  " .. left, right = right, r = lc[1], g = lc[2], b = lc[3], rr = c[1], rg = c[2], rb = c[3] }
  end
  return out
end


local function level()
  local s = S()
  return ns.TooltipLines.Level(keys(), s.detailKey, s.historyKey)
end

-- Random-stat versions. The hovered item's suffix (nil for an ordinary item), from its link.
function Tip.SuffixOf(tooltip, data)
  local link = data and data.hyperlink
  if type(link) ~= "string" and tooltip and tooltip.GetItem then
    local ok, _, l = pcall(tooltip.GetItem, tooltip)
    link = ok and l or nil
  end
  if issecretvalue and issecretvalue(link) then return nil end
  local _, suffix = ns.Versions.FromLink(link)
  return suffix
end

local GRAYC = "|cff888888"
-- AH Price on a random-stat item is one price for every version, so it says so.
function Tip.MarkAllVersions(l)
  if not l then return l end
  local mark = GRAYC .. "  (all versions)|r"
  local noteWith = l.noteWith
  l.note = (l.note or "") .. mark
  l.left = l.left .. mark
  if noteWith then l.noteWith = function(fmt) return noteWith(fmt) .. mark end end
  return l
end

-- "This version:" with the lowest price it was last listed for, or a plain line saying it was not
-- seen yet. count > 1 never happens (random-stat gear does not stack).
function Tip.VersionInline(itemID, suffix, now)
  if not (suffix and ns.db and ns.db.versions) then return nil end
  local e = ns.Versions.Get(ns.db.versions, itemID, suffix)
  if not e then
    return { plain = true, left = "This version: " .. GRAYC .. "not seen at the AH yet|r", r = 1, g = 1, b = 1 }
  end
  local note = GRAYC .. "  (lowest listed, " .. ns.Versions.Age(e.t, now) .. ")|r"
  return { left = "This version: " .. coins(e.p) .. note, r = 1, g = 1, b = 1, money = e.p, label = "This version:", note = note }
end

-- Detail view: this version's price and the spread of the versions seen.
function Tip.VersionDetail(itemID, suffix, now)
  if not (suffix and ns.db and ns.db.versions) then return {} end
  local out = {}
  local e = ns.Versions.Get(ns.db.versions, itemID, suffix)
  out[1] = { left = "This version", right = e and (coins(e.p) .. GRAYC .. " (" .. ns.Versions.Age(e.t, now) .. ")|r") or (GRAYC .. "not seen at the AH yet|r"),
    r = 1, g = 0.82, b = 0 }
  local list = ns.Versions.List(ns.db.versions, itemID)
  if #list > 1 then
    local base = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID) or nil
    local lo, hi = list[1], list[#list]
    local function nm(v) return ns.Versions.SuffixName(v.n, base) or "?" end
    out[#out + 1] = { left = "  Cheapest seen: " .. nm(lo), right = coins(lo.p), r = 0.8, g = 0.8, b = 0.8 }
    out[#out + 1] = { left = "  Dearest seen: " .. nm(hi), right = coins(hi.p), r = 0.8, g = 0.8, b = 0.8 }
  end
  return out
end

local function addVersionLine(tooltip, vl)
  if not vl then return end
  if vl.plain then tooltip:AddLine(vl.left, vl.r, vl.g, vl.b) else Tip.AddInline(tooltip, vl) end
end

-- The plain "AH Price:" line, or nil when this item gets none (unwanted, Shift held, no price).
-- suffix: the hovered version of a random-stat item, which marks the price as for all versions.
function Tip.InlineLine(itemID, data, now, count, suffix)
  if not Tip.Wanted(itemID, data) then return nil end
  if ns.TooltipLines.LEVELS[level()] >= 2 then return nil end
  local l = ns.TooltipLines.Inline(ns.Market.Quote(itemID, now or time()), coins, count)
  if suffix then Tip.MarkAllVersions(l) end
  return l
end

-- How many are in the hovered stack, from the game's Sell Price line: its price is the stack's
-- vendor value, so it divided by one item's vendor price is the count. nil when unknown.
function Tip.StackCount(itemID, lineData)
  local price = lineData and lineData.price
  if issecretvalue and issecretvalue(price) then return nil end
  if type(price) ~= "number" or price <= 0 or not (itemID and C_Item and C_Item.GetItemInfo) then return nil end
  local each = select(11, C_Item.GetItemInfo(itemID))
  if issecretvalue and issecretvalue(each) then return nil end
  if type(each) ~= "number" or each <= 0 then return nil end
  local n = price / each
  if n < 1 or n ~= math.floor(n) then return nil end
  return n
end

-- inlineDone: the AH Price line was already placed under the game's Sell Price line.
function Tip.Add(tooltip, itemID, data, inlineDone)
  local now = time()
  local sok, suffix = pcall(Tip.SuffixOf, tooltip, data)
  if not sok then suffix = nil end
  local flip = flipLines(itemID, now)
  local crate = {}
  local cs = S()
  if cs and cs.categories and cs.categories.crate ~= false then crate = crateLines(itemID, data, now) end
  for _, l in ipairs(crate) do flip[#flip + 1] = l end
  local ok, why = Tip.Wanted(itemID, data)
  if not ok then
    -- The flip is ours alone, so it shows even when the rest of the block stays hidden.
    if #flip > 0 and why ~= "off" and why ~= "no item" then
      tooltip:AddLine(" ")
      tooltip:AddLine("Merchant's Eye", 1, 0.6, 0.1)
      addLines(tooltip, flip)
      return "flip only"
    end
    return why
  end
  local s = S()
  local q = ns.Market.Quote(itemID, now)
  local lvl = level()
  if ns.TooltipLines.LEVELS[lvl] < 2 then
    -- Plain view: blends into the game's tooltip. One AH Price line (under Sell Price when the
    -- item has one, else here), then a merchant flip or crate fill when there is one.
    if not inlineDone then
      local l = ns.TooltipLines.Inline(q, coins)
      if l and suffix then Tip.MarkAllVersions(l) end
      if l then addInline(tooltip, l) end
      addVersionLine(tooltip, Tip.VersionInline(itemID, suffix, now))
    end
    local dl = Tip.DisenchantInline(itemID, q, now)
    if dl then addInline(tooltip, dl) end
    if #flip > 0 then tooltip:AddLine(" "); addLines(tooltip, flip) end
    return inlineDone and "inline" or "plain"
  end
  local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(itemID))
  local owned = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true) or nil
  local credits = ns.Sources.Credits(ns.db.settings.sources)
  local lines = ns.TooltipLines.Build(q, {
    level = lvl, lines = s.lines, now = now, owned = owned, vendorSell = sell, layout = s.layout,
    vendorBuy = ns.Vendor and ns.Vendor.Price(itemID) or nil,
    trades = ledgerOn() and ns.Ledger.ForItem(ns.db.ledger, itemID, ns.Items and ns.Items.Name(itemID),
      { craftCost = ns.LedgerCraftCost.ForGame(ns.db.ledger, now) }) or nil,
    sourceLabel = sourceLabel(q),
    hints = s.hints and { detail = KEY_LABEL[s.detailKey], history = KEY_LABEL[s.historyKey] } or nil,
    credit = q and credits[1] or nil,
    money = coins,
    -- Whether the pace backs the lowest price, and your own auctions with their prices (Demand).
    demand = q and q.minBuyout and ns.DemandRecorder.For(itemID, q.minBuyout, now, q) or nil,
    own = ledgerOn() and ns.DemandRecorder.Own(itemID, nil, now) or nil,
  })
  ns.DemandRecorder.View(itemID) -- looked at closely: its history is kept for a while
  -- The flip goes right under the header, where it is seen first at a merchant.
  if #flip > 0 then
    for i, l in ipairs(flip) do table.insert(lines, 1 + i, l) end
  end
  -- Disenchanting goes before the credit line (the last line when there is one).
  -- A random-stat version's own price goes right under the header, next to the mixed price.
  local vlines = Tip.VersionDetail(itemID, suffix, now)
  for i, l in ipairs(vlines) do table.insert(lines, 1 + i, l) end
  -- A watched item's weekday pattern, before the disenchant and credit lines.
  if ns.Modules.IsOn("watch") and ns.Watch and ns.db.watchlist and ns.Watch.Has(ns.db.watchlist, itemID) then
    local days, totals = ns.Watch.Pattern(ns.db.watchHist[itemID] or {}, function(t) return tonumber(date("%w", t)) + 1 end,
      function(t) return date("%Y-%m-%d", t) end)
    local advice = ns.Watch.Advice(ns.Watch.Peaks(days, totals))
    local wat = (q and credits[1] and lines[#lines] and lines[#lines].left == credits[1]) and #lines or #lines + 1
    table.insert(lines, wat, { left = "Watchlist", right = advice and advice:gsub("^Sells most on (%a+): list on (%a+) evening$", "most sold %1, list %2")
      or ("|cff888888" .. totals.points .. " looks, " .. totals.dates .. " days|r"), r = 1, g = 0.82, b = 0 })
  end
  local dlines = Tip.DisenchantDetail(itemID, now)
  local at = (q and credits[1] and lines[#lines] and lines[#lines].left == credits[1]) and #lines or #lines + 1
  for i, l in ipairs(dlines) do table.insert(lines, at + i - 1, l) end
  tooltip:AddLine(" ")
  addLines(tooltip, lines)
  return "shown"
end

-- The tooltip being built and whether its AH Price line is placed, per tooltip.
local building = setmetatable({}, { __mode = "k" })

local function usable(tooltip)
  return tooltip and tooltip.AddDoubleLine and not (tooltip.IsForbidden and tooltip:IsForbidden())
end

local function itemOf(tooltip, data)
  local itemID = data and data.id
  if not itemID and tooltip.GetItem then
    local _, link = tooltip:GetItem()
    itemID = link and tonumber(link:match("item:(%d+)"))
  end
  return itemID
end

local function onItemStart(tooltip, data)
  if not usable(tooltip) then return end
  local lines = data and data.lines or {}
  building[tooltip] = { data = data, placed = false, last = lines[#lines], total = #lines, seen = 0 }
end

-- After each of the game's own lines: our AH Price goes right under its Sell Price line, or, when
-- the item has none, right after the game's last line (where Sell Price would be), before the
-- lines other addons append.
local SELL
local function onLine(tooltip, lineData)
  local b = usable(tooltip) and building[tooltip]
  if not b or b.placed then return end
  b.seen = b.seen + 1
  local isSell = lineData and SELL and lineData.type == SELL
  local isLast = (lineData ~= nil and lineData == b.last) or b.seen == b.total
  if not (isSell or isLast) then return end
  local id = itemOf(tooltip, b.data)
  local cok, count = pcall(Tip.StackCount, id, isSell and lineData or nil)
  local sok, suffix = pcall(Tip.SuffixOf, tooltip, b.data)
  if not sok then suffix = nil end
  local ok, l = pcall(Tip.InlineLine, id, b.data, nil, cok and count or nil, suffix)
  if not ok then ns.Diagnostics.Record("tooltip", l); b.placed = true; return end
  if l then addInline(tooltip, l) end
  -- The version line follows whenever the plain view shows, priced or not.
  if suffix and (l or (Tip.Wanted(id, b.data) and ns.TooltipLines.LEVELS[level()] < 2)) then
    local vok, err = pcall(addVersionLine, tooltip, Tip.VersionInline(id, suffix, time()))
    if not vok then ns.Diagnostics.Record("tooltip version", err) end
  end
  b.placed = true
end

local function onItem(tooltip, data)
  -- Only the game's own item tooltips (GameTooltip, ItemRefTooltip, shopping tooltips).
  if not usable(tooltip) then return end
  local b = building[tooltip]
  building[tooltip] = nil
  local ok, err = pcall(Tip.Add, tooltip, itemOf(tooltip, data), data, b and b.placed)
  if not ok then ns.Diagnostics.Record("tooltip", err) end
end

local hooked = false
function Tip.Hook()
  if hooked or not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
  hooked = true
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
  -- Placing the AH Price with the game's own lines needs the pre-call and line hooks; without
  -- them it simply goes at the end.
  if TooltipDataProcessor.AddTooltipPreCall and TooltipDataProcessor.AddLinePostCall and Enum.TooltipDataLineType then
    SELL = Enum.TooltipDataLineType.SellPrice
    TooltipDataProcessor.AddTooltipPreCall(Enum.TooltipDataType.Item, onItemStart)
    local seen = {}
    for _, v in pairs(Enum.TooltipDataLineType) do
      if type(v) == "number" and not seen[v] then seen[v] = true; TooltipDataProcessor.AddLinePostCall(v, onLine) end
    end
  end
end

On("PLAYER_LOGIN", Tip.Hook)
-- Pressing or letting go of Shift/Alt redraws an item tooltip that is showing.
On("MODIFIER_STATE_CHANGED", function()
  if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetItem and GameTooltip:GetItem() and GameTooltip.RefreshData then
    pcall(GameTooltip.RefreshData, GameTooltip)
  end
end)

return Tip
