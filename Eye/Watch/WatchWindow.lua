-- Watchlist window: the items you watch, their price and stock as last seen, and for the picked one
-- a weekday table (lowest price, listed, sold a day) with the day to list it. Opened by /meye watch
-- and the main window's Watchlist tab. Add items by shift-clicking or typing a name in the box below
-- the list, or with /meye watch <item>.
local _, ns = ...
local On = ns.Modules.On("watch")
local W = ns.Widgets
local WW = {}
ns.WatchWindow = WW

local WIDTH, HEIGHT = 860, 520
local frame
local sel, filter = nil, ""
local removeArmed -- the item the next "Sure?" click stops watching

local money, icon = W.Money, W.Icon
local function dim(s) return "|cff888888" .. s .. "|r" end
local function wday(t) return tonumber(date("%w", t)) + 1 end
local function dayKey(t) return date("%Y-%m-%d", t) end
local function short(i) return i and ns.Watch.SHORT[i] or dim("--") end
local function dayStart(t) local d = date("*t", t); return t - ((d.hour or 0) * 3600 + (d.min or 0) * 60 + (d.sec or 0)) end
local function dayText(t) return date("%b %d", t) end

-- The picked item's price history: listed each day (bars) and the lowest price (line).
-- Returns the days drawn (for tests).
-- The picked item's box: the advice first, then the chart or the weekday table (its tabs).
WW.VIEWS = { { "chart", "Price history" }, { "days", "By weekday" } }
local view = "chart"
local function drawChart(on)
  local d = frame.detail
  local chart = d.chart
  d.chartTitle:SetShown(on); chart:SetShown(on); chart.wait:SetShown(false)
  if on and view ~= "chart" then chart:ShowAxes(false); d.chartTitle:Hide(); chart:Hide(); return 0 end
  if not on then chart:ShowAxes(false); return 0 end
  local daily = ns.Watch.Daily(ns.db.watchHist[sel.id], dayStart)
  local enough = #daily >= 2
  chart:ShowAxes(enough); chart.wait:SetShown(not enough)
  chart.wait:SetText("The chart starts once it has been seen on two days.")
  if not enough then chart:Plot({}, {}, nil, function() return {} end, dayText); return 0 end
  local listed, price = {}, {}
  for i, day in ipairs(daily) do listed[i], price[i] = day.listed, day.price end
  chart.legend:SetText("")
  chart:Plot(daily, listed, price, function(day)
    return { dayText(day.start), day.price and ("Lowest: " .. money(day.price)) or "Not seen that day",
      day.listed and ("Listed: " .. day.listed) or nil }
  end, dayText, { barFmt = tostring, barColor = W.T.edge })
  return #daily
end

-- One row per watched item: { id, name, quality, last = point, days, totals, peaks }.
function WW.Rows()
  local out = {}
  for id in pairs(ns.db.watchlist or {}) do
    local pts = ns.db.watchHist[id] or {}
    local days, totals = ns.Watch.Pattern(pts, wday, dayKey)
    out[#out + 1] = { id = id, name = ns.Items.Label(id),
      quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or nil,
      last = pts[#pts], days = days, totals = totals, peaks = ns.Watch.Peaks(days, totals) }
  end
  return out
end

-- The Alert box: say in chat when a look finds it well under its usual lowest (off until ticked).
local function alertTip()
  return "Tick to be told in chat when an AH scan or search finds it " .. math.floor(ns.Watch.ALERT_UNDER * 100 + 0.5)
    .. "% or more under its usual lowest (the middle of your looks over the last two weeks). Off until you tick it."
end
local COLUMNS = {
  { key = "alert", label = "Alert", width = 34, justify = "CENTER", fit = false,
    check = { get = function(r) return ns.db.watchAlerts[r.id] end,
      set = function(r, on) ns.db.watchAlerts[r.id] = on or nil; ns.db.watchAlerted[r.id] = nil; if frame then WW.Refresh() end end,
      tip = alertTip() },
    sort = function(r) return ns.db.watchAlerts[r.id] and 0 or 1 end },
  { key = "name", label = "Item", width = 150, text = function(r) return W.Quality(r.name, r.quality) end,
    sort = function(r) return (r.name or ""):lower() end },
  { key = "lowest", label = "Lowest", width = 70, justify = "RIGHT", tip = "The lowest buyout at your last look (before any AH cut).",
    text = function(r) return r.last and r.last[3] and money(r.last[3]) or dim("--") end, sort = function(r) return r.last and r.last[3] or 0 end },
  { key = "listed", label = "Listed", width = 50, justify = "RIGHT", tip = "How many were up for sale at your last look.",
    text = function(r) return r.last and r.last[2] or dim("--") end, sort = function(r) return r.last and r.last[2] or -1 end },
  { key = "busiest", label = "Sells most", width = 64, justify = "CENTER", tip = "The weekday most of them disappear from the AH (sold or cancelled). Shown once one day clearly stands out.",
    text = function(r) return r.peaks.clear and short(r.peaks.busiest) or dim("--") end, sort = function(r) return r.peaks.busiest or 9 end },
  { key = "priciest", label = "Priciest", width = 54, justify = "CENTER", tip = "The weekday the lowest price is usually highest.",
    text = function(r) return r.peaks.enough and short(r.peaks.priciest) or dim("--") end, sort = function(r) return r.peaks.priciest or 9 end },
  { key = "points", label = "Seen", width = 40, justify = "RIGHT", tip = "How many looks are recorded: each AH scan and each search of the item adds one.", text = function(r) return r.totals.points end,
    sort = function(r) return r.totals.points end },
}

local function drawDetail()
  local d = frame.detail
  d.remove:SetShown(sel ~= nil)
  d.remove:SetText(sel and removeArmed == sel.id and "Sure? Its recorded prices go too" or "Stop watching")
  for _, row in ipairs(d.rows) do for _, c in ipairs(row) do c:SetText("") end end
  frame.overview:SetShown(sel == nil)
  for _, h in ipairs(d.heads) do h:SetShown(sel ~= nil and view == "days") end
  d.inner:SetShown(sel ~= nil)
  d.help:SetShown(sel ~= nil and view == "days")
  d.tabs:Select(view)
  d.days = drawChart(sel ~= nil)
  if not sel then
    d.icon:SetTexture(nil); d.name:SetText(""); d.state:SetText(""); d.advice:SetText("")
    local rows, looks, votes, top = frame.rows or {}, 0, {}, {}
    for _, r in ipairs(rows) do
      looks = looks + (r.totals.points or 0)
      if r.peaks.clear and r.peaks.busiest then
        votes[r.peaks.busiest] = (votes[r.peaks.busiest] or 0) + 1
        if #top < 5 then top[#top + 1] = { icon(r.id), W.Quality(r.name, r.quality), "sells most " .. short(r.peaks.busiest) } end
      end
    end
    local best, most = nil, 0
    for day, n in pairs(votes) do if n > most or (n == most and best and day < best) then best, most = day, n end end
    frame.overview:Set({ title = "Your watchlist", cards = {
        { "Interface\\Icons\\INV_Misc_Spyglass_02", #rows .. (#rows == 1 and " item watched" or " items watched"), looks .. " looks at the AH so far" },
        { "Interface\\Icons\\INV_Misc_PocketWatch_01", best and ns.Watch.SHORT[best] or dim("not yet"),
          best and "The busiest day for most of them" or "Needs a few days of looks" },
      }, topTitle = "Best days to sell", top = top,
      hint = "Pick an item for its prices and sales by weekday." })
    return
  end
  d.icon:SetTexture(icon(sel.id)); d.name:SetText(W.Quality(sel.name, sel.quality))
  local t = sel.totals
  local alert = ""
  if ns.db.watchAlerts[sel.id] then
    local under = ns.Watch.AlertPrice(ns.db.watchHist[sel.id], time())
    alert = under and ("  |cffffd100Alert under " .. money(under) .. "|r") or dim("  Alert on: needs a few more looks")
  end
  d.state:SetText((t.points == 0 and dim("Not seen on the AH yet") or (t.points .. (t.points == 1 and " look on " or " looks on ") .. t.dates .. (t.dates == 1 and " day" or " days"))) .. alert)
  local p = sel.peaks
  for i, day in ipairs(view == "days" and sel.days or {}) do
    local row = d.rows[i]
    local hot = p.clear and i == p.busiest
    row[1]:SetText(hot and ("|cffffd100" .. ns.Watch.SHORT[i] .. "|r") or ns.Watch.SHORT[i])
    row[2]:SetText(day.price and money(day.price) or dim("--"))
    row[3]:SetText(day.listed and tostring(day.listed) or dim("--"))
    row[4]:SetText(day.sold and tostring(day.sold) or dim("--"))
  end
  d.advice:SetText(ns.Watch.Advice(p) or dim(ns.Watch.NoAdvice(p)))
end

-- Redraws; returns the rows shown (for tests).
function WW.Refresh()
  if not frame then return end
  local rows, shown, needle = WW.Rows(), {}, filter:lower()
  for _, r in ipairs(rows) do
    if needle == "" or (r.name or ""):lower():find(needle, 1, true) then shown[#shown + 1] = r end
    if sel and sel.id == r.id then sel = r end
  end
  if sel and not ns.Watch.Has(ns.db.watchlist, sel.id) then sel = nil end
  frame.list:SetEmpty(#rows == 0 and "Nothing watched yet: add an item below" or ("Nothing matches \"" .. filter .. "\""))
  frame.list:SetRows(shown)
  frame.rows = rows
  drawDetail()
  return shown
end

-- The item ID in a link, a number or a name seen before, or nil.
function WW.ParseItem(text) return ns.Items.Parse(text) end

-- Adds (or with remove, drops) an item; returns the item ID or nil and a reason.
function WW.Add(text)
  local id = WW.ParseItem(text)
  if not id then return nil, "Item not found: shift-click it in, or look at it once first" end
  ns.Watch.Add(ns.db.watchlist, id)
  if frame then
    for _, r in ipairs(WW.Refresh() or {}) do if r.id == id then WW.Select(r) end end
  end
  return id
end
function WW.Remove(id)
  ns.Watch.Remove(ns.db.watchlist, ns.db.watchHist, id)
  ns.db.watchAlerts[id], ns.db.watchAlerted[id] = nil, nil
  if sel and sel.id == id then sel = nil end
  if frame then WW.Refresh() end
end

-- Stop watching in two clicks, as Clear and Reset are: it also deletes the item's recorded
-- prices, weeks of them. The first click arms it for a few seconds.
function WW.AskRemove()
  if not sel then return false end
  local id = sel.id
  if removeArmed ~= id then
    removeArmed = id
    if frame then drawDetail() end
    C_Timer.After(4, function()
      if removeArmed == id then removeArmed = nil; if frame then drawDetail() end end
    end)
    return false
  end
  removeArmed = nil
  WW.Remove(id)
  return true
end

function WW.Select(r) sel = r; if frame then frame.list:Draw(); drawDetail() end end
-- The picked item's tab: "chart" (price history) or "days" (by weekday).
function WW.SetView(k) view = k == "days" and "days" or "chart"; if frame then drawDetail() end end
function WW.SetFilter(t) filter = t or ""; if frame then frame.list.offset = 0; WW.Refresh() end end

local LIST_W = 520
local function build()
  frame = W.Panel("MerchantsEyeWatch", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeWatch") end
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Watchlist")
  frame.search = W.Search(frame, 150, "Search watchlist", function(t) WW.SetFilter(t) end)
  frame.search:SetPoint("TOPRIGHT", frame, "TOPLEFT", W.PAD + LIST_W, -W.PAD + 2)

  frame.list = W.Table(frame, { columns = COLUMNS, sort = "name",
    icon = function(r) return icon(r.id) end, item = function(r) return r.id end,
    onClick = function(r) WW.Select(r) end, selected = function(r) return sel ~= nil and sel.id == r.id end })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 60)
  frame.list:SetWidth(LIST_W)

  -- Add box: shift-click an item into it, or type a name you have seen.
  frame.add = W.Edit(frame)
  frame.add:SetSize(300, 20); frame.add:SetAutoFocus(false)
  frame.add:SetPoint("TOPLEFT", frame.list, "BOTTOMLEFT", 6, -8)
  frame.add.hint = W.Text(frame.add, "GameFontDisableSmall"); frame.add.hint:SetPoint("LEFT", 6, 0)
  frame.add.hint:SetText("Shift-click an item or type its name")
  local function doAdd()
    local id, why = WW.Add(frame.add:GetText())
    frame.status:SetText(id and ("Watching " .. ns.Items.Label(id)) or why)
    if id then frame.add:SetText("") end
    frame.add:ClearFocus()
  end
  frame.add:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
  frame.add:SetScript("OnEnterPressed", doAdd)
  frame.add:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  frame.addBtn = W.Button(frame, "Watch", 80, doAdd)
  frame.addBtn:SetPoint("LEFT", frame.add, "RIGHT", 8, 0)

  local db = W.Box(frame)
  db:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  local d = { rows = {}, heads = {} }
  frame.detail = d
  frame.overview = W.Overview(db, 64, 2, 5)
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  d.state = W.Text(db); d.state:SetPoint("TOPLEFT", 52, -32)
  -- The advice first, in plain words; then a box with the chart and the weekday table as tabs.
  d.advice = W.Text(db, "GameFontHighlight"); d.advice:SetPoint("TOPLEFT", 12, -58); d.advice:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  if d.advice.SetWordWrap then d.advice:SetWordWrap(true) end
  if d.advice.SetMaxLines then d.advice:SetMaxLines(3) end
  local inner = W.Box(db)
  inner:SetPoint("TOPLEFT", db, "TOPLEFT", 8, -128); inner:SetPoint("BOTTOMRIGHT", db, "BOTTOMRIGHT", -8, 70)
  d.inner = inner
  d.tabs = W.BoxTabs(inner, WW.VIEWS, 60, function(k) WW.SetView(k) end)
  -- Weekday table: Day | Lowest | Listed | Gone a day (drops in stock, not proven sales)
  local X = { { 8, "LEFT", 36 }, { 46, "RIGHT", 92 }, { 144, "RIGHT", 46 }, { 196, "RIGHT", 56 } }
  local heads = { "Day", "Lowest", "Listed", "Gone/day" }
  for c, x in ipairs(X) do
    local h = W.Text(inner, "GameFontNormalSmall", x[2]); h:SetPoint("TOPLEFT", x[1], -10); h:SetWidth(x[3]); h:SetText(heads[c])
    d.heads[c] = h
  end
  for i = 1, 7 do
    local row = {}
    for c, x in ipairs(X) do
      local fs = W.Text(inner, nil, x[2]); fs:SetPoint("TOPLEFT", x[1], -10 - i * 18); fs:SetWidth(x[3])
      row[c] = fs
    end
    d.rows[i] = row
  end
  -- Price history, for the eight weeks kept: listed each day (bars, left scale) and the lowest
  -- price (gold line, right scale).
  d.chartTitle = W.Text(inner, "GameFontNormalSmall"); d.chartTitle:SetPoint("TOPLEFT", 8, -10)
  d.chartTitle:SetText("Each day: listed (bars) and " .. W.Hex("gold") .. "lowest price|r")
  d.chart = W.Chart(inner)
  d.chart:SetPoint("TOPLEFT", d.chartTitle, "BOTTOMLEFT", 30, -18)
  d.chart:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", -10, 22)
  d.chart.wait:SetWidth(220)
  d.remove = W.Button(db, "Stop watching", 150, function() WW.AskRemove() end)
  d.remove:SetPoint("BOTTOMLEFT", 12, 34); d.remove:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  d.help = W.Text(d.inner, "GameFontDisableSmall"); d.help:SetPoint("BOTTOMLEFT", 8, 8); d.help:SetPoint("RIGHT", d.inner, "RIGHT", -8, 0)
  d.help:SetText("Gone/day: stock drops (sold or cancelled).")

  frame.status = W.Text(frame, "GameFontDisableSmall")
  frame.status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.status:SetPoint("RIGHT", frame.list, "RIGHT", 0, 0)
  frame.status:SetText("Recorded at each AH scan and each search of a watched item, per realm and faction.")
  frame:SetScript("OnShow", function() WW.Refresh() end)
end

function WW.Show()
  if not frame then build() end
  frame:Show()
  local ok, err = pcall(WW.Refresh)
  if not ok then ns.Diagnostics.Record("watchlist", err) end
end
function WW.Hide() if frame then frame:Hide() end end
function WW.IsShown() return frame ~= nil and frame:IsShown() end
function WW.Toggle() if WW.IsShown() then WW.Hide() else WW.Show() end end

-- Shift-clicking an item while the add box has focus puts its link there.
On("PLAYER_LOGIN", function()
  if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
      if frame and frame:IsShown() and frame.add:HasFocus() and type(link) == "string" then frame.add:SetText(link) end
    end)
  end
end)

return WW
