-- UI harness: opens every Hand window and tab against a mock of the game's frame API that keeps
-- layout (Tests/ui/frames.lua), with sample data that has long names and big prices. For each
-- screen it works out where everything lands and reports text that spills out of its button, is
-- cut off ("..."), runs into other text, or leaves the window. It also writes each screen's layout
-- to Tests/ui/out/<screen>.json, which Tests/ui/render.py draws as a PNG to look at.
--   lua5.1 Hand/Tests/ui.lua       (from the addon root; exits 1 when something is found)
--   python3 Hand/Tests/ui/render.py (then look at Hand/Tests/ui/out/*.png)
local M = assert(loadfile("Hand/Tests/ui/frames.lua"))()

-- The game ------------------------------------------------------------------------------------
local handler
M.onScript = function(o, name, fn) if name == "OnEvent" then handler = fn end end
CreateFrame = M.CreateFrame
UIParent = M.UIParent
UISpecialFrames = {}
GameTooltip = M.CreateFrame("GameTooltip", "GameTooltip", UIParent)
Minimap = M.CreateFrame("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
AuctionHouseFrame = M.CreateFrame("Frame", "AuctionHouseFrame", UIParent)
AuctionHouseFrame:SetSize(800, 538); AuctionHouseFrame:SetPoint("TOPLEFT", 16, -100)
AuctionHouseFrame.CommoditiesSellFrame, AuctionHouseFrame.ItemSellFrame = false, false
RETRIEVING_ITEM_INFO = "Retrieving item information"
local now = 1000000
function time() return now end
function GetTime() return now end
function GetMoney() return 123456789 end
function GetItemCount() return 3 end
hooksecurefunc = function() end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_AddOns = { GetAddOnMetadata = function() return "0.9.0" end }
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
SlashCmdList = {}
Enum = { AuctionHouseSortOrder = { Price = 0 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 },
  AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4, EpicQuality = 5,
    LegendaryQuality = 6, ArtifactQuality = 7, ExactMatch = 9, UsableOnly = 10 } }

-- Items: long names, every quality, commodities and gear.
local ITEMS = {
  [2589] = { "Linen Cloth", 1, 7, 13, true },
  [4306] = { "Silk Cloth", 1, 7, 150, true },
  [13444] = { "Major Mana Potion", 1, 0, 1200, true },
  [22829] = { "Super Healing Potion", 1, 0, 1500, true },
  [22861] = { "Flask of Blinding Light", 1, 0, 9000, true },
  [21877] = { "Netherweave Cloth", 1, 7, 400, true },
  [23427] = { "Eternium Ore", 1, 7, 2500, true },
  [22457] = { "Primal Mana", 2, 7, 80000, true },
  [28483] = { "Formula: Enchant Weapon - Major Spellpower", 3, 9, 25000, true },
  [30183] = { "Nether Vortex", 4, 7, 400000, true },
  [1200] = { "Blade of the Wandering Ancient Monkey King", 4, 2, 154321, false },
  [1201] = { "Robe of the Elder Shadow Weaver of Agility", 3, 4, 33210, false },
  [1202] = { "Worn Shortsword", 0, 2, 7, false },
}
local bag = {
  ["0:1"] = { itemID = 2589, stackCount = 200 }, ["0:2"] = { itemID = 4306, stackCount = 37 },
  ["0:3"] = { itemID = 13444, stackCount = 5 }, ["0:4"] = { itemID = 22829, stackCount = 20 },
  ["0:5"] = { itemID = 22861, stackCount = 3 }, ["0:6"] = { itemID = 21877, stackCount = 1000 },
  ["0:7"] = { itemID = 23427, stackCount = 18 }, ["0:8"] = { itemID = 22457, stackCount = 2 },
  ["0:9"] = { itemID = 28483, stackCount = 1 }, ["0:10"] = { itemID = 30183, stackCount = 4 },
  ["1:1"] = { itemID = 1200, stackCount = 1 }, ["1:2"] = { itemID = 1201, stackCount = 1 },
  ["1:3"] = { itemID = 1202, stackCount = 1 }, ["1:4"] = { itemID = 1200, stackCount = 1 },
}
for k, v in pairs(bag) do v.hyperlink = "|cffffffff|Hitem:" .. v.itemID .. "|h[" .. ITEMS[v.itemID][1] .. "]|h|r"; v.itemName = ITEMS[v.itemID][1] end
C_Container = {
  GetContainerNumSlots = function(b) return (b == 0 and 10) or (b == 1 and 4) or 0 end,
  GetContainerItemInfo = function(b, s) return bag[b .. ":" .. s] end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, b, s)
  return { bag = b, slot = s, IsValid = function() return true end, GetBagAndSlot = function() return b, s end } end }
local function info(id)
  local it = ITEMS[id]
  if not it then return nil end
  return it[1], "|cffffffff|Hitem:" .. id .. "|h[" .. it[1] .. "]|h|r", it[2], 60, 1, "", "", it[5] and 200 or 1, "", 134400 + id, it[4], it[3]
end
C_Item = {
  GetItemInfo = info,
  GetItemInfoInstant = function(id) local it = ITEMS[id]; if it then return id, "", "", "", 134400, it[3] end end,
  GetItemQualityByID = function(id) return ITEMS[id] and ITEMS[id][2] end,
  GetItemID = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return i and i.itemID end,
  GetCurrentItemLevel = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return i and (i.itemID == 1200 and (loc.slot == 1 and 115 or 100) or 70) end,
}
GetItemInfo = info

-- The auction house
local results = {}
for id, it in pairs(ITEMS) do
  if it[5] then
    local base = it[4] * 3
    results[id] = { { unitPrice = base, quantity = 12, numOwnerItems = 0 }, { unitPrice = base + 7, quantity = 3, numOwnerItems = 3 },
      { unitPrice = base * 2, quantity = 19999, numOwnerItems = 0 } }
  end
end
local owned = {}
local n = 0
for id, it in pairs(ITEMS) do
  n = n + 1
  owned[#owned + 1] = { auctionID = 500 + n, itemKey = { itemID = id }, quantity = it[5] and 200 or 1,
    buyoutAmount = it[4] * 3 + (n % 3 == 0 and 5000 or -1), status = (n == 5) and 1 or 0, timeLeftSeconds = n * 4000,
    itemLink = "|cffffffff|Hitem:" .. id .. "|h[" .. it[1] .. "]|h|r" }
end
local browse = {}
for id, it in pairs(ITEMS) do
  browse[#browse + 1] = { itemKey = { itemID = id }, totalQuantity = it[5] and 12345 or 3, minPrice = it[4] * 3, containsOwnerItem = id == 2589 }
end
table.sort(browse, function(a, b) return a.itemKey.itemID < b.itemKey.itemID end)
local itemResults = { { auctionID = 77, quantity = 1, buyoutAmount = 1234567 }, { auctionID = 78, quantity = 2, buyoutAmount = 2345678 } }
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return true end,
  MakeItemKey = function(id) return { itemID = id } end,
  SendSearchQuery = function() end,
  SendBrowseQuery = function() end,
  GetBrowseResults = function() return browse end,
  HasFullBrowseResults = function() return true end,
  GetNumCommoditySearchResults = function(id) return results[id] and #results[id] or 0 end,
  GetCommoditySearchResultInfo = function(id, i) return results[id][i] end,
  HasFullCommoditySearchResults = function() return true end,
  GetNumItemSearchResults = function() return #itemResults end,
  GetItemSearchResultInfo = function(_, i) return itemResults[i] end,
  GetItemKeyInfo = function(k) local it = ITEMS[k.itemID]; return it and { itemName = it[1], quality = it[2], isCommodity = it[5], iconFileID = 134400 } end,
  GetItemKeyFromItem = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return { itemID = i.itemID, itemLevel = 115 } end,
  GetItemCommodityStatus = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return (i and ITEMS[i.itemID][5]) and 2 or 1 end,
  IsSellItemValid = function() return true end,
  CalculateCommodityDeposit = function(_, d, q) return 30 * q * d end,
  CalculateItemDeposit = function(_, d, q) return 2500 * q * d end,
  PostCommodity = function() end, PostItem = function() end,
  QueryOwnedAuctions = function() end,
  GetNumOwnedAuctions = function() return #owned end,
  GetOwnedAuctionInfo = function(i) return owned[i] end,
  CanCancelAuction = function() return true end,
  GetCancelCost = function() return 2500 end,
  CancelAuction = function() end,
  ReplicateItems = function() end,
}
C_TooltipInfo = { GetHyperlink = function() return { lines = { { leftText = "Item" }, { leftText = "+15 Agility" } } } end }

EyeFeed = { VERSION = 1,
  GetQuote = function(id)
    local it = ITEMS[id]
    if not it then return nil end
    local p = it[4] * 3
    return { median = p + 11, minBuyout = p, soldPerDay = 12.5, median7d = p + 20, median30d = p - 30, low30d = math.floor(p * 0.6), high30d = p * 2 }
  end,
  GetSoldPerDay = function() return 12.5 end,
  GetCostBasis = function(id) return ITEMS[id] and ITEMS[id][4] * 2 end,
  GetAuctionCutBps = function() return 500 end,
  -- the last full scan's listings under vendor price (sell price = ITEMS[id][4])
  -- (items flagged as refused by vendors left out, as the real one does)
  GetBelowVendor = function()
    local U = MerchantsEyeTestUnsellable
    local out = { at = now - 3 * 3600, flags = U and U.Version() or 0, items = {} }
    for _, it in ipairs({
      { id = 2589, units = 640, cost = 640 * 5, vendor = 13, lowest = 5, listed = 12000 },
      { id = 22861, units = 3, cost = 3 * 4000, vendor = 9000, lowest = 4000, listed = 40 },
      { id = 1200, units = 1, cost = 99999, vendor = 154321, lowest = 99999, listed = 3 },
      { id = 28483, units = 2, cost = 30000, vendor = 25000, lowest = 15000, listed = 2 },
    }) do if not (U and U.Is(it.id)) then out.items[#out.items + 1] = it end end
    return out
  end,
  GetShoppingList = function() return { { id = 2589, qty = 400, name = "Linen Cloth" }, { id = 22457, qty = 6, name = "Primal Mana" } } end,
}
AuctionCategories = {
  { name = "Weapons", filters = { { classID = 2 } }, subCategories = { { name = "One-Handed Swords", filters = { { classID = 2, subClassID = 7 } } } } },
  { name = "Armor", filters = { { classID = 4 } } },
  { name = "Consumables", filters = { { classID = 0 } } },
  { name = "Trade Goods", filters = { { classID = 7 } } },
  { name = "Recipes", filters = { { classID = 9 } } },
}

-- Load the addon ----------------------------------------------------------------------------
local ns = {}
local toc = io.open("MerchantsEye.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then
    assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns)
  end
end
local function fire(e, ...) handler(nil, e, ...) end
local function runTimers(times) for _ = 1, times or 3 do local t = timers; timers = {}; for _, fn in ipairs(t) do pcall(fn) end end end
ns.PublicAPI = setmetatable({}, { __index = function(_, k) return EyeFeed and EyeFeed[k] or function() end end })
MerchantsEyeTestUnsellable = ns.Unsellable
fire("ADDON_LOADED", "MerchantsEye")
fire("PLAYER_LOGIN")

-- Checks --------------------------------------------------------------------------------------
local problems, screens, notes = {}, {}, {}
local function visible(o) return o:IsVisible() end
local function within(o, root)
  while o do if o == root then return true end; o = o.parent end
  return false
end
local function describe(o)
  local bits = {}
  local p = o
  while p and #bits < 4 do bits[#bits + 1] = p.fname or p.kind; p = p.parent end
  return table.concat(bits, " < ")
end
local function overlap(a, b, slack)
  slack = slack or 1
  return a.l < b.r - slack and b.l < a.r - slack and a.t < b.b - slack and b.t < a.b - slack
end

-- Where text is drawn: a fontstring's own rectangle (the button's for button text).
local function textItems(root)
  local out = {}
  for _, o in ipairs(M.all) do
    if o.kind == "FontString" and visible(o) and within(o, root) and M.Plain(o.text):match("%S") then
      local r = M.Rect(o)
      if r then out[#out + 1] = { o = o, r = r } end
    end
  end
  return out
end

local function color(c) return c and string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) or nil end
local function esc(s) return (tostring(s):gsub('\\', '\\\\'):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("[%c]", " ")) end
os.execute("mkdir -p Hand/Tests/ui/out")
local function dump(name, root)
  M.Invalidate()
  local items = {}
  for _, o in ipairs(M.all) do
    if visible(o) and within(o, root) then
      local r = M.Rect(o)
      if r and (r.r > r.l or o.kind == "FontString") then
        local e = { id = o.id, kind = o.kind, l = r.l, t = r.t, r = r.r, b = r.b, flag = o.flag or nil, strata = o.strata }
        if o.kind == "FontString" then
          e.text, e.font, e.justify, e.color, e.wrap, e.maxLines = o.text, o.font, o.justifyH, o.color, o.wrap, o.maxLines
        end
        if o.backdrop or o.bg then e.bg = color(o.bg) or "1a1a1e"; e.border = color(o.border) end
        if o.colorTex then e.fill = color(o.colorTex); e.alpha = o.colorTex[4]; e.layer = o.layer end
        if o.tex then e.icon = true end
        if o.isButton then e.button = true; e.enabled = o.enabled end
        if o.isCheck then e.check = true; e.checked = o.checked end
        if o.isEdit then e.edit = true; e.text = o.text; e.font = o.font end
        if o.isClose then e.close = true end
        items[#items + 1] = e
      end
    end
  end
  local parts = {}
  for _, e in ipairs(items) do
    local f = {}
    for k, v in pairs(e) do
      if type(v) == "string" then f[#f + 1] = '"' .. k .. '":"' .. esc(v) .. '"'
      elseif type(v) == "boolean" then f[#f + 1] = '"' .. k .. '":' .. tostring(v)
      elseif type(v) == "number" then f[#f + 1] = '"' .. k .. '":' .. string.format("%.2f", v) end
    end
    parts[#parts + 1] = "{" .. table.concat(f, ",") .. "}"
  end
  local out = io.open("Hand/Tests/ui/out/" .. name .. ".json", "w")
  out:write("[" .. table.concat(parts, ",\n") .. "]\n")
  out:close()
end
-- Every edit box on the screen takes typing: click into it, type two keys one at a time (each
-- fires OnTextChanged, which often redraws the window), and the box must still have focus and
-- hold both keys. A redraw that hides and shows the box, or sets its text, while the player
-- types makes the game drop focus after the first key. Then the box is put back as it was.
local function typeCheck(name, root)
  local boxes = {}
  for _, o in ipairs(M.all) do
    if o.kind == "EditBox" and o.enabled ~= false and visible(o) and within(o, root) then boxes[#boxes + 1] = o end
  end
  for _, box in ipairs(boxes) do
    if visible(box) then
      local was = box:GetText()
      local keys = box.numeric and { "1", "12" } or { "a", "ab" }
      local ok, err = pcall(function()
        for _, k in ipairs(keys) do
          M.Type(box, k); runTimers()
          if not box:HasFocus() then error("lost focus after typing \"" .. k .. "\"", 0) end
          if box:GetText() ~= k then error("typing \"" .. k .. "\" left \"" .. tostring(box:GetText()) .. "\" in it", 0) end
        end
      end)
      if not ok then problems[#problems + 1] = name .. ": edit box [" .. describe(box) .. "] " .. tostring(err) end
      box:ClearFocus()
      if visible(box) and box:GetText() ~= was then M.Type(box, was or ""); box:ClearFocus(); runTimers() end
    end
  end
end

local function check(name, root)
  M.Invalidate()
  for _, o in ipairs(M.all) do o.flag = nil end
  local found = {}
  local function add(o, what) found[#found + 1] = what .. "  [" .. describe(o) .. "]"; o.flag = true end
  local rootR = M.Rect(root)
  local texts = textItems(root)
  for _, t in ipairs(texts) do
    local o, r = t.o, t.r
    local natural = M.TextWidth(o.text, o.font)
    local p = o.parent
    if o.buttonText and p then
      local pr = M.Rect(p)
      if pr and natural > (pr.r - pr.l) - 6 then
        add(o, string.format('"%s" %s its %d-wide button (needs %d)', M.Plain(o.text),
          (o.w and o.w > 0) and "is cut off in" or "spills out of", pr.r - pr.l, natural + 6))
      end
    elseif o.wrap and o.maxLines and o.maxLines > 0 and M.WrapLines(o.text, o.font, r.r - r.l) > o.maxLines then
      add(o, string.format('"%s" needs more than %d lines at %d wide', M.Plain(o.text), o.maxLines, r.r - r.l))
    elseif (r.r - r.l) + 1 < natural and not o.wrap then
      local inRow = p and p.kind == "Button" and not p.isButton -- a clickable list row: "..." is expected
      local msg = string.format('"%s" is cut off at %d wide (needs %d)', M.Plain(o.text), r.r - r.l, natural)
      if inRow then notes[#notes + 1] = name .. ": " .. msg else add(o, msg) end
    end
    local box = o.parent
    while box and not box.fname do box = box.parent end
    local br = box and M.Rect(box) or rootR
    local above = (box == root) and 34 or 1 -- the tabs sit on the window's top edge
    if br and (r.l < br.l - 1 or r.r > br.r + 1 or r.b > br.b + 1 or r.t < br.t - above) then
      add(o, string.format('"%s" goes outside the window', M.Plain(o.text)))
    end
  end
  for _, o in ipairs(M.all) do
    if visible(o) and within(o, root) and M.Rect(o) and o.mixedAnchors then
      add(o, "\"" .. M.Plain(o.text):sub(1, 30) .. "\" is anchored by its middle and an edge on the same axis (use a corner point, e.g. BOTTOMRIGHT, not RIGHT)")
    end
  end
  -- Text running into other text (not its own button)
  for i = 1, #texts do
    for j = i + 1, #texts do
      local a, b = texts[i], texts[j]
      local ra, rb = a.r, b.r
      if a.o.buttonText then ra = M.Rect(a.o.parent) or ra end
      if b.o.buttonText then rb = M.Rect(b.o.parent) or rb end
      -- text drawn width, not the box it may sit in
      local function ink(t, r)
        if t.o.buttonText then return r end
        local w = math.min(r.r - r.l, M.TextWidth(t.o.text, t.o.font))
        local l = r.l
        if t.o.justifyH == "RIGHT" then l = r.r - w elseif t.o.justifyH == "CENTER" then l = r.l + ((r.r - r.l) - w) / 2 end
        return { l = l, r = l + w, t = r.t, b = r.b }
      end
      if overlap(ink(a, ra), ink(b, rb), 2) then
        add(a.o, string.format('"%s" runs into "%s"', M.Plain(a.o.text):sub(1, 40), M.Plain(b.o.text):sub(1, 40)))
      end
    end
  end
  -- Buttons running into each other
  local buttons = {}
  for _, o in ipairs(M.all) do
    if (o.isButton or o.isCheck or o.isEdit) and visible(o) and within(o, root) then
      local r = M.Rect(o)
      if r and r.r > r.l then buttons[#buttons + 1] = { o = o, r = r } end
    end
  end
  for i = 1, #buttons do
    for j = i + 1, #buttons do
      if overlap(buttons[i].r, buttons[j].r, 3) then
        add(buttons[i].o, "overlaps another control [" .. describe(buttons[j].o) .. "]")
      end
    end
  end
  -- Text running into a button, edit box or check box (not its own)
  for _, t in ipairs(texts) do
    if not t.o.buttonText then
      local r = t.r
      local w = math.min(r.r - r.l, M.TextWidth(t.o.text, t.o.font))
      local l = r.l
      if t.o.justifyH == "RIGHT" then l = r.r - w elseif t.o.justifyH == "CENTER" then l = r.l + ((r.r - r.l) - w) / 2 end
      local ink = { l = l, r = l + w, t = r.t, b = r.b }
      for _, c in ipairs(buttons) do
        if not within(t.o, c.o) and overlap(ink, c.r, 2) then
          add(t.o, string.format('"%s" runs into a control [%s]', M.Plain(t.o.text):sub(1, 40), describe(c.o)))
        end
      end
    end
  end
  for _, s in ipairs(found) do problems[#problems + 1] = name .. ": " .. s end
  typeCheck(name, root)
  screens[#screens + 1] = name
  dump(name, root)
end

-- Screens -------------------------------------------------------------------------------------
fire("AUCTION_HOUSE_SHOW")
runTimers()
local main = _G.MerchantsHandFrame
main:ClearAllPoints(); main:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -20)

ns.Window.Show("search")
ns.SearchPanel.Run("cloth; potion; blade")
for _ = 1, 4 do fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
runTimers()
check("search-results", main)
local rows = ns.Browse.rows
local function pick(id) for _, r in ipairs(rows) do if r.id == id then return r end end end
if pick(2589) then ns.SearchPanel.Select(pick(2589)); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) end
check("search-commodity-picked", main)
if pick(1200) then ns.SearchPanel.Select(pick(1200)); fire("ITEM_SEARCH_RESULTS_UPDATED", pick(1200).key) end
check("search-item-picked", main)
-- Merchant's Eye's shopping list has a price waiting for its Confirm: this tab's Buy is greyed
-- and says where the purchase is.
if pick(2589) then
  ns.SearchPanel.Select(pick(2589)); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  ns.Buy.order = { kind = "commodity", id = 22457, qty = 6, phase = "quoted", total = 9000, quotedAt = now, from = "list" }
  ns.SearchPanel.Draw()
  check("search-while-list-buys", main)
  ns.Buy.order = nil
end
ns.SearchPanel.ToggleFilters(true)
check("search-filters", main)
ns.SearchPanel.ToggleFilters(false)
ns.SearchPanel.ShowView("favorites")
check("search-favorites", main)
ns.SearchPanel.ShowView("results")

ns.Window.Show("post")
local post = ns.PostWindow.Refresh() or {}
check("sell-list", main)
for _, r in ipairs(post) do if r.id == 22861 then ns.PostWindow.Select(r) end end
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 22861)
check("sell-commodity", main)
for _, r in ipairs(post) do if r.id == 1200 then ns.PostWindow.Select(r) end end
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1200, itemLevel = 115 })
check("sell-gear", main)
for _, r in ipairs(post) do if r.id == 22457 then ns.PostWindow.Select(r) end end
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 22457)
local pf = _G.MerchantsHandPost
pf.price:SetText("1"); ns.PostWindow.Post()
check("sell-low-price-guard", main)

ns.Window.Show("auctions")
ns.Owned.Refresh(true)
fire("OWNED_AUCTIONS_UPDATED")
runTimers()
for id in pairs(results) do fire("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
for id, it in pairs(ITEMS) do if not it[5] then fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = id }) end end
runTimers()
check("auctions", main)
local arows = ns.AuctionsPanel.Rows()
if arows[1] then ns.AuctionsPanel.Select(arows[1]) end
check("auctions-picked", main)
-- An undercut commodity says how many are under your price and how long they take to sell
for _, r in ipairs(arows) do
  if r.commodity and r.status and r.status.state == "undercut" then
    ns.AuctionsPanel.Select(r)
    local vals = _G.MerchantsHandAuctions.detail.values
    local under, days = vals[5]:GetText(), vals[6]:GetText()
    if not (under and under:find("12", 1, true)) then problems[#problems + 1] = "under your price: " .. tostring(under) end
    if days ~= "under a day at 13/day" then problems[#problems + 1] = "sells through in: " .. tostring(days) end
    check("auctions-undercut-stock", main)
    break
  end
end

-- Below Vendor: the scan's rows, a commodity checked live and bought, an item bought per auction
do
  local AH = C_AuctionHouse
  local started, confirmed, bid
  AH.StartCommoditiesPurchase = function(id, qty) started = { id, qty } end
  AH.ConfirmCommoditiesPurchase = function(id, qty) confirmed = { id, qty } end
  AH.CancelCommoditiesPurchase = function() end
  AH.PlaceBid = function(aid, amount) bid = { aid, amount } end
  local VP = ns.VendorPanel
  ns.Window.Show("vendor")
  check("vendor", main)
  local vrows = VP.Rows()
  if not (#vrows == 4 and vrows[1].id == 1200 and vrows[1].profit == 154321 - 99999) then
    problems[#problems + 1] = "below vendor: rows by profit: " .. tostring(vrows[1] and vrows[1].id)
  end
  VP.Show("commodity")
  if #VP.Rows() ~= 3 then problems[#problems + 1] = "below vendor: stackable tab has " .. #VP.Rows() end
  VP.Show("all")
  local linen
  for _, r in ipairs(vrows) do if r.id == 2589 then linen = r end end
  results[2589] = { { unitPrice = 5, quantity = 600, numOwnerItems = 0 }, { unitPrice = 9, quantity = 30, numOwnerItems = 0 },
    { unitPrice = 40, quantity = 900, numOwnerItems = 0 } }
  VP.Select(linen)
  check("vendor-checking", main)
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  local f = VP.Frame()
  if f.detail.values[5]:GetText() ~= "630 for " .. ns.Currency.Short(600 * 5 + 30 * 9) then
    problems[#problems + 1] = "below vendor: live line " .. tostring(f.detail.values[5]:GetText())
  end
  check("vendor-commodity-live", main)
  VP.Buy()
  if not (started and started[1] == 2589 and started[2] == 630) then problems[#problems + 1] = "below vendor: commodity quote not asked for 630" end
  -- the price rose to the vendor price: given up, nothing bought
  fire("COMMODITY_PRICE_UPDATED", 13, 630 * 13)
  if ns.Buy.order or not VP.Status():find("nothing bought", 1, true) then problems[#problems + 1] = "below vendor: a quote at vendor price was not given up" end
  check("vendor-quote-too-high", main)
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  VP.Buy()
  fire("COMMODITY_PRICE_UPDATED", 6, 3500)
  if f.buy:GetText() ~= "Confirm: pay " .. ns.Currency.Short(3500) then problems[#problems + 1] = "below vendor: Confirm label " .. tostring(f.buy:GetText()) end
  check("vendor-confirm", main)
  VP.Buy()
  if not (confirmed and confirmed[1] == 2589 and confirmed[2] == 630) then problems[#problems + 1] = "below vendor: Confirm did not buy" end
  fire("COMMODITY_PURCHASE_SUCCEEDED")
  check("vendor-bought", main)
  -- gear: one auction per click, only those under vendor price
  local keep = { itemResults[1], itemResults[2] }
  itemResults[1] = { auctionID = 91, quantity = 1, buyoutAmount = 99999 }
  itemResults[2] = { auctionID = 92, quantity = 1, buyoutAmount = 200000 }
  local blade
  for _, r in ipairs(VP.Rows()) do if r.id == 1200 then blade = r end end
  VP.Select(blade)
  fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1200 })
  check("vendor-item-live", main)
  VP.Buy()
  if not (ns.Buy.order and ns.Buy.order.auction.auctionID == 91 and ns.Buy.order.from == "vendor") then
    problems[#problems + 1] = "below vendor: the cheap auction was not armed"
  end
  VP.Buy()
  if not (bid and bid[1] == 91 and bid[2] == 99999) then problems[#problems + 1] = "below vendor: Confirm did not bid on it" end
  fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 91)
  itemResults[1], itemResults[2] = keep[1], keep[2]
  -- "Vendors won't buy this": the item leaves the tab at once and comes back when cleared
  for _, r in ipairs(VP.Rows()) do if r.id == 2589 then linen = r end end
  VP.Select(linen)
  if not (f.noSell:IsEnabled() and VP.NoSell()) then problems[#problems + 1] = "below vendor: no-sell button" end
  for _, r in ipairs(VP.Rows()) do if r.id == 2589 then problems[#problems + 1] = "below vendor: flagged item still listed" end end
  if VP.Selected() or #VP.Rows() ~= 3 or not VP.Status():find("left out of vendor prices", 1, true) then
    problems[#problems + 1] = "below vendor: after no-sell " .. #VP.Rows() .. " rows, " .. VP.Status()
  end
  check("vendor-nosell", main)
  ns.Unsellable.Set(2589, false)
  if #VP.Rows() ~= 4 then problems[#problems + 1] = "below vendor: cleared item not back" end
  VP.Select(nil)
  check("vendor-none-picked", main)
end

ns.HandSettings.Open()
local sp = _G.MerchantsHandSettings
check("settings", sp)

-- Report and dump -----------------------------------------------------------------------------

for _, e in ipairs(ns.Diagnostics.Errors()) do problems[#problems + 1] = "error: " .. e end
local seenNote = {}
for _, nt in ipairs(notes) do local k = nt:gsub("^[^:]*: ", ""); if not seenNote[k] then seenNote[k] = true; print("note  " .. k) end end
for _, p in ipairs(problems) do print(p) end
print(#problems == 0 and "ui check passed" or (#problems .. " UI problems"))
os.exit(#problems == 0 and 0 or 1)
