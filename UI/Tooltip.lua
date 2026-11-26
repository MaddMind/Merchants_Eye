-- Item tooltips, through the game's TooltipDataProcessor (Forever builds item tooltips with it).
-- Plain view: one "AH Price:" line right under the game's Sell Price, so it reads as part of the
-- tooltip. Hold Shift for the full Merchant's Eye block and Alt for price history (configurable). It stays out of the way of
-- other displays: nothing on Waylaid crates (auxForever prices their bundles) unless switched on,
-- and nothing while AHledger's own tooltip block is on, so the same prices never show twice.
local _, ns = ...
local Tip = {}
ns.Tooltip = Tip

local function S() return ns.db and ns.db.settings.tooltip end
local function ledgerOn() local l = ns.db and ns.db.settings.ledger; return l and l.tooltip end

local KEY_LABEL = { shift = "Shift", alt = "Alt", ctrl = "Ctrl" }

-- Money with the game's coin icons, like its own Sell Price line.
local function coins(c) return ns.Currency.Icons(c, { compact = 100 }) end

-- The size of the coins on the game's own Sell Price line in this tooltip, read off its money
-- frame; nil when it has none.
local function sellCoinSize(tooltip)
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
          if h and h > 0 then return math.floor(h + 0.5) end
        end
      end
    end
  end
  return nil
end

-- The AH Price line, drawn with the game's own money frame (SetTooltipMoney, as its Sell Price
-- line is), so the coins match exactly. Where that fails: text with coin icons at the size the
-- Sell Price line uses (13 px, the game's small money frame, when there is none to measure).
local moneyFailed -- the first failure is recorded for /meye status
function Tip.AddInline(tooltip, l)
  if SetTooltipMoney and tooltip.GetName and tooltip:GetName() then
    local ok, err = pcall(SetTooltipMoney, tooltip, l.money, nil, l.label, l.note ~= "" and l.note or nil)
    if ok then Tip.inlineHow = "the game's money frame"; return "money frame" end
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
  if not (v and v.tooltip and itemID and ns.Vendor and ns.VendorMarkers) then return {} end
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

-- The plain "AH Price:" line, or nil when this item gets none (unwanted, Shift held, no price).
function Tip.InlineLine(itemID, data, now)
  if not Tip.Wanted(itemID, data) then return nil end
  if ns.TooltipLines.LEVELS[level()] >= 2 then return nil end
  return ns.TooltipLines.Inline(ns.Market.Quote(itemID, now or time()), coins)
end

-- inlineDone: the AH Price line was already placed under the game's Sell Price line.
function Tip.Add(tooltip, itemID, data, inlineDone)
  local now = time()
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
      if l then addInline(tooltip, l) end
    end
    if #flip > 0 then tooltip:AddLine(" "); addLines(tooltip, flip) end
    return inlineDone and "inline" or "plain"
  end
  local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(itemID))
  local owned = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true) or nil
  local credits = ns.Sources.Credits(ns.db.settings.sources)
  local lines = ns.TooltipLines.Build(q, {
    level = lvl, lines = s.lines, now = now, owned = owned, vendorSell = sell, layout = s.layout, noWarn = #flip > 0,
    vendorBuy = ns.Vendor and ns.Vendor.Price(itemID) or nil,
    trades = ledgerOn() and ns.Ledger.ForItem(ns.db.ledger, itemID, ns.Items and ns.Items.Name(itemID)) or nil,
    sourceLabel = sourceLabel(q),
    hints = s.hints and { detail = KEY_LABEL[s.detailKey], history = KEY_LABEL[s.historyKey] } or nil,
    credit = q and credits[1] or nil,
    money = coins,
  })
  -- The flip goes right under the header, where it is seen first at a merchant.
  if #flip > 0 then
    for i, l in ipairs(flip) do table.insert(lines, 1 + i, l) end
  end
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
  local ok, l = pcall(Tip.InlineLine, itemOf(tooltip, b.data), b.data)
  if not ok then ns.Diagnostics.Record("tooltip", l); b.placed = true; return end
  if l then addInline(tooltip, l) end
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

ns.On("PLAYER_LOGIN", Tip.Hook)
-- Pressing or letting go of Shift/Alt redraws an item tooltip that is showing.
ns.On("MODIFIER_STATE_CHANGED", function()
  if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetItem and GameTooltip:GetItem() and GameTooltip.RefreshData then
    pcall(GameTooltip.RefreshData, GameTooltip)
  end
end)

return Tip
