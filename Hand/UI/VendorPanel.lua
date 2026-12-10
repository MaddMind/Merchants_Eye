-- The Below Vendor tab: auction listings priced under what a vendor pays for them, from the last
-- full scan, with the profit of buying them and selling them to a vendor. The vendor price is a
-- fixed floor, so this is never "below market" guesswork. Picking an item checks its live
-- listings; Buy then Confirm buys what is still under vendor price (a commodity in one purchase,
-- an item one auction per click). A price that has risen to the vendor price or above is never
-- bought: the quote is checked before Confirm is offered.
local _, ns = ...
local On = ns.Modules.On("buy")
local P = {}
ns.VendorPanel = P

local W, C, BV = ns.HandWidgets, ns.Currency, ns.BelowVendor
local PAD, ROW_H, ROWS = 12, 20, 19
local LIST_W, BOX_H = 572, 420
local DX = PAD + LIST_W + 8
local DW = 848 - DX
local f, sel, offset, status = nil, nil, 0, ""
local filter, show = "", "all"            -- name search; which items: all, commodity, item
local sortCol, sortDesc = "profit", true
local built                               -- { at, rows }: the rows for the scan last read

local QUALITY_COLOR = ns.Widgets.QUALITY
local function coloured(name, q) return "|cff" .. (QUALITY_COLOR[q or 1] or "ffffff") .. name .. "|r" end
local SHOWS = { { "all", "All" }, { "commodity", "Stackable" }, { "item", "Gear & items" } }

local function setStatus(t) status = t or ""; if f then f.status:SetText(status) end end

local function itemInfo(id)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local name, link, quality, _, _, _, _, _, _, icon = get(id)
  return name, link, quality, icon
end

-- Name, quality, icon and commodity filled in (again while an item's data is still loading).
local function fill(r)
  if r.name and r.icon then return end
  local name, link, quality, icon = itemInfo(r.id)
  r.name = name or ns.Items.Name(r.id)
  r.link, r.quality, r.icon = link, quality or r.quality, icon or r.icon
  r.commodity = ns.LiveAH.IsCommodity(r.id)
end

-- The scan's rows, rebuilt when a new scan has been read.
local function scanRows()
  local data = ns.Eye.BelowVendor()
  if not data then built = nil; return {}, nil end
  if not (built and built.at == data.at and built.flags == data.flags) then
    built = { at = data.at, flags = data.flags, rows = BV.Rows(data) }
  end
  for _, r in ipairs(built.rows) do fill(r) end
  return built.rows, data.at
end

-- The rows shown: the search and the box tab applied, sorted by the picked column.
function P.Rows()
  local rows, needle, out = scanRows(), filter:lower(), {}
  for _, r in ipairs(rows) do
    local nameOK = needle == "" or (r.name or ""):lower():find(needle, 1, true)
    local kindOK = show == "all" or (show == "commodity") == (r.commodity and true or false)
    if nameOK and kindOK then out[#out + 1] = r end
  end
  return BV.Sort(out, sortCol, sortDesc)
end

-- Live listings of the picked item ------------------------------------------------------------

local function keyFor(r) return C_AuctionHouse.MakeItemKey and C_AuctionHouse.MakeItemKey(r.id) or { itemID = r.id } end

-- An item's loaded auctions as tiers (cheapest first; each groups `quantity` auctions at one price).
local function itemListings(r)
  return ns.Browse.listings[ns.Results.KeyString(keyFor(r))]
end

-- What is under vendor price right now for the picked item, or nil while it is being searched.
function P.Live(r)
  r = r or sel
  if not r then return nil end
  if r.commodity then
    local res = ns.Search.results[r.id]
    return res and BV.Live(res.tiers, r.vendor) or nil
  end
  local list = itemListings(r)
  if not list then return nil end
  local tiers = {}
  for _, a in ipairs(list) do tiers[#tiers + 1] = { unitPrice = a.buyout, quantity = a.quantity or 1 } end
  return BV.Live(tiers, r.vendor)
end

-- The cheapest auction of an item that is under vendor price, or nil.
local function cheapestItem(r)
  for _, a in ipairs(itemListings(r) or {}) do
    if a.buyout and a.buyout < r.vendor then return a end
  end
end

-- Searches the picked item's live listings (forgetting the old ones, so nothing stale is bought).
function P.Check(r)
  r = r or sel
  if not r then return false end
  if not ns.Search.IsOpen() then setStatus("Open the auction house to check the live price"); return false end
  if r.commodity then
    ns.Search.Forget(r.id)
    ns.Search.Queue({ r.id }, true)
    return true
  end
  local key = keyFor(r)
  ns.Browse.listings[ns.Results.KeyString(key)] = nil
  local ok, why = ns.Browse.LoadItem(key)
  if not ok then setStatus("|cffff5555" .. tostring(why) .. "|r") end
  return ok, why
end

-- Drawing ---------------------------------------------------------------------------------------

local function ours() local o = ns.Buy.order; return o and ns.Buy.Owner() == "vendor" and o or nil end

-- The live line: "8 for 1g 20s" / "none now" / "checking..."
function P.LiveText(live)
  if not ns.Search.IsOpen() then return "|cff888888open the AH|r" end
  if not live then return "|cff888888checking...|r" end
  if live.units == 0 then return "|cffff7755none now|r" end
  return live.units .. " for " .. C.Short(live.cost)
end

local function drawDetail()
  local d = f.detail
  if not sel then
    d.icon:SetTexture(nil)
    W.FitText(d.name, "|cff888888Pick an item|r", DW - 62)
    d.state:SetText("")
    for _, v in ipairs(d.values) do v:SetText("") end
    f.buy:SetText("Buy"); if f.buy.SetEnabled then f.buy:SetEnabled(false) end
    if f.recheck.SetEnabled then f.recheck:SetEnabled(false); f.inSearch:SetEnabled(false); f.noSell:SetEnabled(false) end
    return
  end
  d.icon:SetTexture(sel.icon)
  W.FitText(d.name, coloured(sel.name or ns.Items.Label(sel.id), sel.quality), DW - 62)
  d.state:SetText(sel.commodity and "|cff888888Stackable: bought in one purchase|r" or "|cff888888Bought one auction per click|r")
  local live = P.Live(sel)
  local vals = {
    C.Coins(sel.vendor),
    sel.lowest and C.Coins(sel.lowest) or "|cff888888--|r",
    sel.units .. " for " .. C.Short(sel.cost),
    "|cff55ff55" .. C.Short(sel.profit) .. "|r",
    P.LiveText(live),
    live and live.units > 0 and ("|cff55ff55" .. C.Short(live.profit) .. "|r") or "",
  }
  for i, v in ipairs(d.values) do v:SetText(vals[i] or "") end

  local o = ours()
  local label, can = "Buy", false
  if o and o.id == sel.id and o.phase == "quoted" then
    label, can = "Confirm: pay " .. C.Short(o.total), true
  elseif o and o.phase == "quoting" then label = "Asking the price..."
  elseif o and o.phase == "buying" then label = "Buying..."
  elseif live and live.units > 0 then
    if sel.commodity then label = "Buy " .. live.units .. " for " .. C.Short(live.cost)
    else
      local a = cheapestItem(sel)
      label = "Buy one for " .. C.Short(a and a.buyout or live.cost)
    end
    can = not ns.Buy.Busy()
  end
  f.buy:SetText(label)
  if f.buy.SetEnabled then f.buy:SetEnabled(can) end
  if f.recheck.SetEnabled then
    f.recheck:SetEnabled(ns.Search.IsOpen() and not o)
    f.inSearch:SetEnabled(ns.Modules.IsOn("buy"))
    f.noSell:SetEnabled(true)
  end
end

function P.Draw()
  if not (f and f:IsShown()) then return end
  local rows = P.Rows()
  offset = math.max(0, math.min(offset, math.max(0, #rows - ROWS)))
  if sel then
    local still
    for _, r in ipairs(built and built.rows or {}) do if r.id == sel.id then still = r end end
    if still then sel = still else sel = nil; ns.Buy.Cancel("vendor") end
  end
  for i = 1, ROWS do
    local b, r = f.rows[i], rows[i + offset]
    b.row = r
    if r then
      b.icon:SetTexture(r.icon)
      b.name:SetText(coloured(r.name or ns.Items.Label(r.id), r.quality))
      b.units:SetText(r.units)
      b.lowest:SetText(r.lowest and C.Short(r.lowest) or "")
      b.vendor:SetText(C.Short(r.vendor))
      b.cost:SetText(C.Short(r.cost))
      b.profit:SetText("|cff55ff55" .. C.Short(r.profit) .. "|r")
      b.pct:SetText(C.Percent(r.pct * 100))
      if sel and sel.id == r.id then b.hl:Show() else b.hl:Hide() end
      if i % 2 == 0 then b.stripe:Show() else b.stripe:Hide() end
      b:Show()
    else b:Hide() end
  end
  for col, h in pairs(f.heads) do
    h.text:SetText(h.label .. (col == sortCol and (sortDesc and " v" or " ^") or ""))
  end
  local all = built and built.rows or {}
  local n = { all = #all, commodity = 0, item = 0 }
  for _, r in ipairs(all) do if r.commodity then n.commodity = n.commodity + 1 else n.item = n.item + 1 end end
  for _, t in ipairs(SHOWS) do
    local tab = f.shows[t[1]]
    tab:SetText(t[2] .. (n[t[1]] > 0 and (" (" .. n[t[1]] .. ")") or ""))
    tab:SetSelected(show == t[1])
  end
  f.empty:SetText("")
  if not built then f.empty:SetText("No full scan read yet: one is read whenever a price addon\n(such as AHledger) scans the whole auction house")
  elseif #all == 0 then f.empty:SetText("Nothing in the last scan was under vendor price")
  elseif #rows == 0 then f.empty:SetText(filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "None here") end
  f.range:SetText(#rows > ROWS and string.format("%d-%d of %d", offset + 1, math.min(offset + ROWS, #rows), #rows) or "")

  if built and #all > 0 then
    local s = BV.Summary(all)
    f.summary:SetText(string.format("%d items, %d units under vendor price", s.items, s.units))
    f.worth:SetText("Buying them all costs " .. C.Coins(s.cost, { compact = 100 }) .. "\nand a vendor pays |cff55ff55"
      .. C.Coins(s.profit, { compact = 100 }) .. "|r more")
  else f.summary:SetText(""); f.worth:SetText("") end
  f.age:SetText(built and ("From the scan " .. ns.Freshness.Age(built.at, time()) .. ". Cheap listings go fast:\nBuy checks the live price first.") or "")
  drawDetail()
  f.status:SetText(status)
end

function P.Select(r)
  if sel ~= r then ns.Buy.Cancel("vendor") end
  sel = r
  setStatus("")
  if r then P.Check(r) end
  P.Draw()
end

-- The picked item can't be sold to a vendor after all (the game shows a sell price, but merchants
-- refuse it): flag it so it leaves this tab and every vendor price (Core/Unsellable.lua).
function P.NoSell(r)
  r = r or sel
  if not r then return false end
  ns.Buy.Cancel("vendor")
  ns.Unsellable.Set(r.id, true, "user")
  sel = nil
  setStatus((r.name or ns.Items.Label(r.id)) .. ": left out of vendor prices from now on (/meye nosell to list or undo)")
  P.Draw()
  return true
end

function P.SetFilter(text)
  filter = text or ""
  offset = 0
  if f and f.search and f.search:GetText() ~= filter then f.search:SetText(filter) end
  if f and f.hint then f.hint:SetShown(filter == "") end
  P.Draw()
end

function P.Show(kind) show = kind or "all"; offset = 0; P.Draw() end

function P.SortBy(col)
  if sortCol == col then sortDesc = not sortDesc else sortCol, sortDesc = col, col ~= "name" end
  P.Draw()
end

-- Buy, then Confirm. A commodity is quoted for everything still under vendor price; an item arms
-- its cheapest auction under vendor price. Nothing at or above the vendor price is ever bought.
function P.Buy()
  if not sel then return false end
  local o = ns.Buy.order
  if o and ns.Buy.Owner() ~= "vendor" then
    setStatus("Another purchase is waiting for its Confirm: finish or cancel it first"); P.Draw()
    return false, "busy"
  end
  if o and o.phase == "quoted" and o.id == sel.id then
    local ok, why = ns.Buy.Confirm("vendor")
    if not ok then setStatus("|cffff5555" .. why .. "|r") end
    P.Draw()
    return ok, why
  end
  local live = P.Live(sel)
  if not live then setStatus("Still checking the live price"); P.Draw(); return false, "checking" end
  if live.units == 0 then setStatus("Nothing is under vendor price now"); P.Draw(); return false, "none" end
  local ok, why
  if sel.commodity then
    ok, why = ns.Buy.StartCommodity(sel.id, live.units, live.cost, "vendor")
  else
    ok, why = ns.Buy.ArmItem(sel.id, cheapestItem(sel), "vendor")
  end
  if not ok then setStatus("|cffff5555" .. why .. "|r") end
  P.Draw()
  return ok, why
end

-- Opens the picked item in Search & Buy (every version of random-stat gear is listed there).
function P.InSearch()
  if not (sel and ns.SearchPanel and ns.SearchPanel.SearchFor) then return false end
  local ok, why = ns.SearchPanel.SearchFor(sel.id, sel.name)
  if not ok then setStatus("|cffff5555" .. tostring(why) .. "|r"); P.Draw() end
  return ok, why
end

-- What the purchase says back. A quote at or above what a vendor pays is given up straight away.
local function heard(kind, id, info, o)
  if kind == "quoted" and o then
    local value = (sel and sel.id == id and sel.vendor or 0) * (o.qty or 1)
    if o.total and o.total >= value then
      ns.Buy.Cancel("vendor")
      setStatus("|cffff7755The price is now " .. C.Coins(o.total) .. ", not under what a vendor pays: nothing bought|r")
      if sel then P.Check(sel) end
    else
      setStatus("Confirm to pay " .. C.Coins(o.total) .. " for " .. (o.qty or 1) .. "; a vendor pays |cff55ff55" .. C.Coins(value) .. "|r")
    end
  elseif kind == "bought" then
    local q = (o and o.qty) or 1
    setStatus("|cff55ff55Bought " .. q .. ": it comes by mail. Sell it to any vendor.|r")
    if sel and sel.id == id then P.Check(sel) end
  elseif kind == "failed" then setStatus("|cffff5555" .. tostring(info) .. "|r")
  elseif kind == "cancelled" then
    if not status:find("not under what a vendor pays", 1, true) then setStatus("") end
  end
  P.Draw()
end
ns.Buy.Listen("vendor", heard)
-- another window's purchase greys the Buy button here
ns.Buy.Watch(function(_, _, _, o) if not (o and o.from == "vendor") then P.Draw() end end)

-- Columns of the list: key, label, x, width, justify.
local COLS = {
  { "name", "Name", 26, 164, "LEFT" }, { "units", "Qty", 192, 36, "RIGHT" }, { "lowest", "Lowest", 232, 56, "RIGHT" },
  { "vendor", "Vendor", 292, 56, "RIGHT" }, { "cost", "Cost", 352, 62, "RIGHT" }, { "profit", "Profit", 418, 66, "RIGHT" },
  { "pct", "Gain", 488, 60, "RIGHT" },
}
local TIPS = {
  units = "Units listed under vendor price", lowest = "Lowest price each", vendor = "What a vendor pays for one",
  cost = "What buying those units costs", profit = "What a vendor pays for them, minus what they cost",
  pct = "Profit for each gold spent",
}

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandVendor", parent)

  local lb = W.Box(f, PAD, -30, LIST_W, BOX_H)
  f.listBox = lb
  f.shows = {}
  local tx = 6
  for _, t in ipairs(SHOWS) do
    local b = W.Tab(lb, t[2], 118, function() P.Show(t[1]) end, W.BOX_COLOR)
    b:SetPoint("BOTTOMLEFT", lb, "TOPLEFT", tx, -3)
    f.shows[t[1]] = b
    tx = tx + 120
  end
  f.search = W.Edit(f, 150)
  f.search:SetPoint("BOTTOMRIGHT", lb, "TOPRIGHT", -4, 4)
  f.search:SetScript("OnTextChanged", function(self) P.SetFilter(self:GetText()) end)
  f.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  f.hint = W.Text(f.search, "GameFontDisableSmall"); f.hint:SetPoint("LEFT", 2, 0); f.hint:SetText("Search items")

  f.heads = {}
  for _, c in ipairs(COLS) do
    local h = CreateFrame("Button", nil, lb)
    h:SetSize(c[4], 16); h:SetPoint("TOPLEFT", c[3], -8)
    h.text = W.Text(h, "GameFontNormalSmall", c[5]); h.text:SetAllPoints()
    h.label = c[2]; h.text:SetText(c[2])
    h:SetScript("OnClick", function() P.SortBy(c[1]) end)
    if TIPS[c[1]] then
      h:SetScript("OnEnter", function(self)
        if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(TIPS[c[1]]); GameTooltip:Show() end
      end)
      h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    f.heads[c[1]] = h
  end
  f.list = CreateFrame("Frame", nil, lb); f.list:SetPoint("TOPLEFT", 5, -26); f.list:SetSize(LIST_W - 10, ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, d) offset = math.max(0, offset - d * 3); P.Draw() end)
  f.empty = W.Text(f.list, "GameFontDisable", "CENTER"); f.empty:SetPoint("TOP", 0, -60); f.empty:SetWidth(LIST_W - 20)
  f.range = W.Text(lb, nil, "RIGHT"); f.range:SetPoint("BOTTOMRIGHT", -10, 6)
  f.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetSize(LIST_W - 10, ROW_H); b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b.stripe = b:CreateTexture(nil, "BACKGROUND"); b.stripe:SetAllPoints(); b.stripe:SetColorTexture(1, 1, 1, 0.03)
    b.hl = b:CreateTexture(nil, "BORDER"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 0.82, 0, 0.18); b.hl:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(1, 1, 1, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 2, 0)
    local function cell(c)
      local t = W.Text(b, nil, c[5]); t:SetPoint("LEFT", c[3] - 5, 0); t:SetWidth(c[4]); return t
    end
    b.name, b.units, b.lowest, b.vendor = cell(COLS[1]), cell(COLS[2]), cell(COLS[3]), cell(COLS[4])
    b.cost, b.profit, b.pct = cell(COLS[5]), cell(COLS[6]), cell(COLS[7])
    b:SetScript("OnClick", function(self) if self.row then P.Select(self.row) end end)
    b:SetScript("OnEnter", function(self)
      if self.row and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.row.link then GameTooltip:SetHyperlink(self.row.link) else GameTooltip:SetText(self.row.name or "") end
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[i] = b
  end

  -- Right: the picked item, its live price and Buy; the totals underneath
  local db = W.Box(f, DX, -30, DW, BOX_H)
  local d = { values = {} }
  f.detail = d
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetWidth(DW - 62)
  d.state = W.Text(db); d.state:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4); d.state:SetWidth(DW - 62)
  local labels = { "Vendor pays each", "Lowest each", "Under vendor (scan)", "Profit (scan)", "Under vendor now", "Profit now" }
  for i, l in ipairs(labels) do
    local y = -58 - (i - 1) * 18 - (i > 4 and 8 or 0)
    local a = W.Text(db); a:SetPoint("TOPLEFT", 12, y); a:SetText(l)
    local v = W.Text(db, nil, "RIGHT"); v:SetPoint("TOPRIGHT", -12, y); v:SetWidth(110)
    d.values[i] = v
  end
  f.buy = W.Button(db, "Buy", DW - 24, function() P.Buy() end)
  f.buy:SetPoint("TOPLEFT", 12, -192)
  local half = math.floor((DW - 28) / 2)
  f.recheck = W.Button(db, "Check again", half, function() P.Check(); P.Draw() end)
  f.recheck:SetPoint("TOPLEFT", f.buy, "BOTTOMLEFT", 0, -4)
  f.inSearch = W.Button(db, "In Search & Buy", half, function() P.InSearch() end)
  f.inSearch:SetPoint("LEFT", f.recheck, "RIGHT", 4, 0)
  f.noSell = W.Button(db, "Vendors won't buy this", DW - 24, function() P.NoSell() end)
  f.noSell:SetPoint("TOPLEFT", f.recheck, "BOTTOMLEFT", 0, -4)

  local div = db:CreateTexture(nil, "ARTWORK"); div:SetColorTexture(0.45, 0.45, 0.5, 0.6)
  div:SetPoint("BOTTOMLEFT", 10, 132); div:SetPoint("BOTTOMRIGHT", -10, 132); div:SetHeight(1)
  f.summary = W.Text(db); f.summary:SetPoint("BOTTOMLEFT", 12, 114); f.summary:SetWidth(DW - 24)
  f.worth = W.Text(db); f.worth:SetPoint("TOPLEFT", f.summary, "BOTTOMLEFT", 0, -4); f.worth:SetWidth(DW - 24)
  f.worth:SetJustifyV("TOP")
  if f.worth.SetWordWrap then f.worth:SetWordWrap(true) end
  f.age = W.Text(db, "GameFontDisableSmall"); f.age:SetPoint("BOTTOMLEFT", 12, 12); f.age:SetWidth(DW - 24)
  f.age:SetJustifyV("BOTTOM")
  if f.age.SetWordWrap then f.age:SetWordWrap(true) end

  f.status = W.Text(f); f.status:SetPoint("TOPLEFT", lb, "BOTTOMLEFT", 4, -8); f.status:SetWidth(848 - PAD - 4)
  return f
end

function P.Frame() return f end
function P.Selected() return sel end
function P.Status() return status end

ns.Search.Listen(function(id) if sel and sel.commodity and (id == nil or id == sel.id) then P.Draw() end end)
ns.Browse.Listen(function(kind, a)
  if kind == "listings" and sel and not sel.commodity and a == ns.Results.KeyString(keyFor(sel)) then P.Draw() end
end)
-- a new full scan: new rows
ns.VersionRecorder.listeners[#ns.VersionRecorder.listeners + 1] = function() P.Draw() end
On("AUCTION_HOUSE_CLOSED", function() P.Draw() end)
ns.Unsellable.listeners[#ns.Unsellable.listeners + 1] = function() P.Draw() end

local function onShow() if sel then P.Check(sel) end; P.Draw() end
local function onClose() ns.Buy.Cancel("vendor"); sel = nil; setStatus("") end
ns.Window.Add("vendor", "Below Vendor", build, onShow, onClose)

return P
