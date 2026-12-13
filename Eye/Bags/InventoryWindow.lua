-- Inventory window: everything you own across your characters (bags, bank, mail, auctions, as
-- last seen on each), what it is worth, and your net worth with gold. Opened by /meye inventory
-- and the main window's Inventory tab.
local _, ns = ...
local W = ns.Widgets
local IW = {}
ns.InventoryWindow = IW

local WIDTH, HEIGHT = 860, 520
local frame
local show, filter, sel = "all", "", nil
local SHOWS = { { "all", "All" }, { "bags", "Bags" }, { "bank", "Bank" }, { "mail", "Mail" }, { "ah", "On the AH" } }

local money, icon = W.Money, W.Icon
local function n(v) return v > 0 and tostring(v) or "|cff555555-|r" end

-- Stock not sold for this long (or never) is idle: its "Last sold" is dimmed.
IW.IDLE_DAYS = 30
local function daysSince(t, now) return t and math.floor((now - t) / 86400) or nil end
-- "today", "12d", "never"; dimmed when idle.
function IW.LastSoldText(t, now)
  local d = daysSince(t, now)
  if not d then return "|cff777777never|r" end
  local text = d < 1 and "today" or (d .. "d")
  return d >= IW.IDLE_DAYS and ("|cff777777" .. text .. "|r") or text
end

-- What one unit is worth: the AH sale price after the cut (spikes held to the usual price), else
-- what a vendor pays. Returns copper, "ah" | "vendor", or nil.
function IW.UnitValue(id, now)
  local net = ns.VendorDeals.NetSale(ns.Market.Quote(id, now), ns.Profit.FeeBps())
  if net then return net, "ah" end
  local sell = ns.Unsellable.SellPrice(id)
  if sell and sell > 0 then return sell, "vendor" end
  return nil
end

-- On All, one "Where" column names the places an item sits; a place's tab shows that place's
-- count instead (the full split per character is in the detail box when an item is picked).
local PLACE_WORD = { bags = "Bags", bank = "Bank", mail = "Mail", ah = "AH" }
function IW.WhereText(it)
  local bits = {}
  for _, place in ipairs({ "bags", "bank", "mail", "ah" }) do
    if (it[place] or 0) > 0 then bits[#bits + 1] = PLACE_WORD[place] end
  end
  return table.concat(bits, ", ")
end
local WHERE_LABEL = { all = "Where", bags = "In bags", bank = "In bank", mail = "In mail", ah = "On AH" }
local whereCol = { key = "where", label = "Where", width = 110, tip = "Where you have it: bags, bank, mail or on the AH (any of your characters). Pick an item for each character's count.",
  text = function(it) if show == "all" then return IW.WhereText(it) end return n(it[show] or 0) end,
  sort = function(it) if show == "all" then return IW.WhereText(it) end return it[show] or 0 end }

local COLUMNS = {
  { key = "name", label = "Item", width = 210, text = function(it) return W.Quality(it.name, it.quality) end,
    sort = function(it) return (it.name or ""):lower() end },
  whereCol,
  { key = "total", label = "Total", width = 44, justify = "RIGHT", tip = "How many you have everywhere, on all your characters of this faction.",
    text = function(it) return it.total end, sort = function(it) return it.total end },
  { key = "sold", label = "Last sold", width = 58, justify = "RIGHT", tip = "When you last sold one (from the ledger). Dimmed after 30 days: stock that isn't moving.",
    text = function(it) return IW.LastSoldText(it.lastSold, time()) end, sort = function(it) return it.lastSold or 0 end },
  { key = "value", label = "Worth", width = 80, justify = "RIGHT", tip = "All of them at today's AH price after the AH cut, or what a vendor pays when the AH has no price. An estimate.",
    text = function(it) return it.value and money(it.value) or "|cff888888--|r" end, sort = function(it) return it.value or 0 end },
}

-- Latest gold per character, from the ledger's gold log.
-- The overview's cards: where, how it reads, icon.
local PLACE_CARDS = {
  { "bags", "in bags", "Interface\\Icons\\INV_Misc_Bag_08" }, { "bank", "in the bank", "Interface\\Icons\\INV_Box_02" },
  { "mail", "in the mail", "Interface\\Icons\\INV_Letter_15" }, { "ah", "on the AH", "Interface\\Icons\\INV_Misc_Coin_02" },
}

local function goldByChar()
  local out, total = {}, 0
  for who, list in pairs(ns.db.gold or {}) do
    local last = type(list) == "table" and list[#list]
    local m = type(last) == "table" and last.m or nil
    if m then out[who] = m; total = total + m end
  end
  return out, total
end

local function drawDetail(totalValue, gold)
  local d = frame.detail
  local key = ns.Faction.CurrentKey()
  local who = (key and ns.Faction.Label(key) or ns.Faction.Current() or ns.Faction.DEFAULT) .. " characters"
  frame.totals:Set({
    { "Items, after AH cut", money(totalValue), "Everything listed, at today's AH price after the AH cut (or what a vendor pays). An estimate of what it would bring." },
    { "Gold, " .. who, money(gold), "The gold each of your " .. who .. " had when last logged in." },
    { "Net worth", money(totalValue + gold), "Items and gold together.", color = W.GOLD, sum = true },
  }, 12, -(HEIGHT - 44 - 30 - 70), 12) -- the detail box is the window less its top and bottom margins
  for _, r in ipairs(d.rows) do r:Hide() end
  frame.overview:SetShown(sel == nil)
  if not sel then
    d.icon:SetTexture(nil); d.name:SetText(""); d.state:SetText("")
    local byPlace = { bags = 0, bank = 0, mail = 0, ah = 0 }
    local items = frame.items or {}
    for _, it in ipairs(items) do
      for place in pairs(byPlace) do byPlace[place] = byPlace[place] + (it.unit or 0) * (it[place] or 0) end
    end
    local cards = { { "Interface\\Icons\\INV_Misc_Coin_01", money(totalValue + gold), "net worth: items and gold", W.GOLD[1], W.GOLD[2], W.GOLD[3],
      tip = "Your items (after the AH cut) and gold, on this faction's characters. How it adds up is at the bottom." } }
    for _, pl in ipairs(PLACE_CARDS) do
      local n = frame.counts and frame.counts[pl[1]] or 0
      cards[#cards + 1] = { pl[3], money(byPlace[pl[1]]), n .. (n == 1 and " item " or " items ") .. pl[2],
        tip = "What the items " .. pl[2] .. " are worth, after the AH cut." }
    end
    local sorted = {}
    for _, it in ipairs(items) do if it.value then sorted[#sorted + 1] = it end end
    table.sort(sorted, function(a, b) return a.value > b.value end)
    local top = {}
    for i = 1, math.min(5, #sorted) do top[i] = { icon(sorted[i].id), W.Quality(sorted[i].name, sorted[i].quality), money(sorted[i].value) } end
    frame.overview:Set({ title = "Where your worth sits", cards = cards, topTitle = "Worth the most", top = top,
      hint = "Pick an item for who holds it, and where." })
    return
  end
  d.icon:SetTexture(icon(sel.id)); d.name:SetText(W.Quality(sel.name, sel.quality))
  local soldDays = daysSince(sel.lastSold, time())
  d.state:SetText((sel.unit and ((sel.how == "ah" and "AH " or "Vendor ") .. money(sel.unit) .. " each") or "|cff888888No price|r")
    .. "  |cff888888" .. (not soldDays and "never sold" or soldDays < 1 and "sold today"
      or ("last sold " .. soldDays .. (soldDays == 1 and " day" or " days") .. " ago")) .. "|r")
  local whos = {}
  for who in pairs(sel.chars) do whos[#whos + 1] = who end
  table.sort(whos)
  local i = 0
  for _, who in ipairs(whos) do
    local ch, bits = sel.chars[who], {}
    for _, place in ipairs(ns.Holdings.PLACES) do
      if ch[place] then bits[#bits + 1] = ch[place] .. " " .. (place == "ah" and "on AH" or place) end
    end
    i = i + 1
    local r = d.rows[i]
    if not r then break end
    r:Set(who:match("^[^-]+") or who, table.concat(bits, ", ")); r:Show()
  end
end

-- Redraws; returns the item rows (for tests).
function IW.Refresh()
  if not frame then return end
  local now = time()
  -- Only characters on this realm and faction: others' items cannot reach this auction house.
  local mine = ns.Faction.CurrentKey()
  local items = ns.Holdings.Items(ns.db.holdings, function(who, c) return not mine or ns.Faction.Of(who, c) == mine end)
  local counts, shown, needle, totalValue = { all = #items, bags = 0, bank = 0, mail = 0, ah = 0 }, {}, filter:lower(), 0
  local picked = nil
  local lastSold = ns.Ledger.LastSold(ns.db.ledger)
  for _, it in ipairs(items) do
    it.lastSold = lastSold[it.id]
    it.name = ns.Items.Label(it.id)
    it.quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(it.id) or nil
    it.unit, it.how = IW.UnitValue(it.id, now)
    it.value = it.unit and it.unit * it.total or nil
    totalValue = totalValue + (it.value or 0)
    for _, place in ipairs(ns.Holdings.PLACES) do if it[place] > 0 then counts[place] = counts[place] + 1 end end
    if (show == "all" or it[show] > 0) and (needle == "" or (it.name or ""):lower():find(needle, 1, true)) then shown[#shown + 1] = it end
    if sel and sel.id == it.id then picked = it end
  end
  sel = picked -- the picked item with today's counts, or nothing when it is gone
  frame.items, frame.counts = items, counts
  for _, t in ipairs(SHOWS) do frame.shows:Label(t[1], t[2] .. (counts[t[1]] > 0 and (" (" .. counts[t[1]] .. ")") or "")) end
  frame.shows:Select(show)
  frame.list:SetEmpty(#items == 0 and "Nothing seen yet: log in each character and open its bank and mailbox once"
    or (filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "None here"))
  frame.list:SetRows(shown)
  local _, gold = goldByChar()
  drawDetail(totalValue, gold)
  return shown
end

function IW.Select(it) sel = it; if frame then frame.list:Draw(); IW.Refresh() end end
function IW.ShowGroup(k) show = k or "all"; if frame then frame.list.offset = 0; IW.Refresh() end end
function IW.SetFilter(t) filter = t or ""; if frame then frame.list.offset = 0; IW.Refresh() end end

local LIST_W = 600
local function build()
  frame = W.Panel("MerchantsEyeInventory", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeInventory") end
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Inventory")

  frame.list = W.Table(frame, { columns = COLUMNS, sort = "value", desc = true,
    icon = function(it) return icon(it.id) end, item = function(it) return it.id end,
    onClick = function(it) IW.Select(it) end, selected = function(it) return sel ~= nil and sel.id == it.id end })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
  frame.list:SetWidth(LIST_W)
  frame.shows = W.BoxTabs(frame.list, SHOWS, 60, function(k) IW.ShowGroup(k) end)
  frame.search = W.Search(frame, 140, "Search inventory", function(t) IW.SetFilter(t) end)
  frame.shows:SetSearch(frame.search)

  local db = W.Box(frame)
  db:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  local d = { rows = {} }
  frame.detail = d
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  d.state = W.Text(db); d.state:SetPoint("TOPLEFT", 52, -32)
  for i = 1, 10 do
    local r = W.ValueRow(db)
    r:SetPoint("TOPLEFT", db, "TOPLEFT", 12, -60 - (i - 1) * 18); r:SetPoint("RIGHT", db, "RIGHT", -12, 0)
    r:Hide(); d.rows[i] = r
  end
  frame.overview = W.Overview(db, 78, 5, 3)
  -- At the bottom, always: how the net worth adds up.
  frame.detailBox = db
  frame.totals = W.SumRows(db, 3, 0)

  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("As last seen on each character: bags always, the bank and mailbox when opened, auctions when the AH lists them.")
  frame:SetScript("OnShow", function() IW.Refresh() end)
end

function IW.Show()
  if not frame then build() end
  frame:Show()
  local ok, err = pcall(IW.Refresh)
  if not ok then ns.Diagnostics.Record("inventory", err) end
end
function IW.Hide() if frame then frame:Hide() end end
function IW.IsShown() return frame ~= nil and frame:IsShown() end
function IW.Toggle() if IW.IsShown() then IW.Hide() else IW.Show() end end

return IW
