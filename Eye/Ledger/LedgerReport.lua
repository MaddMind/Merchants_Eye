-- The ledger's Summary and Chart tabs. Summary answers "am I making money, and on what?": one
-- sentence, three numbers, the items that made and lost the most, and a side box with where the
-- profit came from and the finer numbers. Chart is the daily chart (profit bars with the running
-- total, or gold over time), drawn only once there are enough days to be worth a chart.
-- Built inside the ledger window; ns.Report does the sums.
local _, ns = ...
local W = ns.Widgets
local RP = {}
ns.LedgerReport = RP

local panel
local chartMode = "profit" -- or "gold"
local GREEN, RED = { 0.25, 0.8, 0.35 }, { 0.9, 0.3, 0.25 }

local money = W.Money
local function signed(c) return (c > 0 and "+" or c < 0 and "-" or "") .. money(math.abs(c)) end -- no sign on zero
-- Marks a profit whose cost came from a recipe's materials (an item you crafted, never bought).
local MATERIALS_MARK = "|cffaaaaaa*|r"

local function tzOffset(now)
  if not (date and time) then return 0 end
  local l, u = date("*t", now), date("!*t", now)
  l.isdst = false
  return time(l) - time(u)
end

-- A stat tile: a card with an icon, the big value and a small label.
local function tile(parent, icon)
  local t = W.Card(parent, nil, 46)
  t.iconFile = icon
  function t:Set(label, value, c)
    self.value:SetText(value or ""); self.caption:SetText(label or "")
    self.icon:SetTexture(self.iconFile)
    if c then self.value:SetTextColor(c[1], c[2], c[3]) else self.value:SetTextColor(1, 1, 1) end
  end
  t.label = t.caption
  return t
end

local function dayText(start)
  return date and date("%b %d", start) or tostring(start)
end
local function hourText(start)
  return date and date("%H:00", start) or tostring(start)
end

-- Draws the ledger's chart (see W.Chart in Core/UI/Chart.lua). Returns the bars drawn.
local function draw(chart, days, barValues, lineValues, barTip, label)
  return chart:Plot(days, barValues, lineValues, barTip, label or dayText)
end

-- Panel ---------------------------------------------------------------------------------------
RP.CHART_MIN_DAYS = 5

local function rowsWithIcons(t, onItem)
  return W.Table(t, {
    columns = {
      { key = "name", label = "Item", width = 210, text = function(it) return it.name end, sort = function(it) return (it.name or ""):lower() end },
      { key = "sold", label = "Sold", width = 50, justify = "RIGHT", text = function(it) return tostring(it.sold) end, sort = function(it) return it.sold end },
      { key = "income", label = "Earned", width = 100, justify = "RIGHT", text = function(it) return money(it.income) end, sort = function(it) return it.income end },
      { key = "profit", label = "Profit", width = 100, justify = "RIGHT",
        text = function(it) local c = it.profit >= 0 and "|cff40cc59" or "|cffe64d40"
          return (it.costFrom == "materials" and MATERIALS_MARK or "") .. c .. signed(it.profit) .. "|r" end,
        sort = function(it) return it.profit end },
    },
    sort = "profit", desc = true,
    icon = function(it) return it.id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id) or nil end,
    item = function(it) return it.id end,
    onClick = function(it) if onItem then onItem(it) end end,
  })
end

-- parent: the ledger's report box. onItem(item) runs when an item row is clicked.
function RP.Build(parent, onItem)
  panel = CreateFrame("Frame", nil, parent)
  local p = panel

  -- Summary ---------------------------------------------------------------------------------
  local sum = CreateFrame("Frame", nil, p); sum:SetAllPoints(p); p.summary = sum
  p.sentence = W.Text(sum, "GameFontHighlightLarge", "LEFT")
  if p.sentence.SetWordWrap then p.sentence:SetWordWrap(true) end
  p.sentence:SetPoint("TOPLEFT", sum, "TOPLEFT", 2, -2); p.sentence:SetPoint("RIGHT", sum, "RIGHT", -2, 0)
  p.tiles = {}
  local TILE_ICONS = { "Interface\\Icons\\INV_Misc_Coin_01", "Interface\\Icons\\INV_Misc_Coin_05", "Interface\\Icons\\INV_Misc_Coin_03" }
  for i = 1, 3 do p.tiles[i] = tile(sum, TILE_ICONS[i]) end
  local function layout(w)
    if not w or w < 100 then w = 816 end
    local tw = (w - 2 * 6) / 3
    for i, t in ipairs(p.tiles) do
      t:ClearAllPoints(); t:SetPoint("TOPLEFT", sum, "TOPLEFT", (i - 1) * (tw + 6), -44); t:SetWidth(tw)
    end
  end
  layout(p:GetWidth())
  p:SetScript("OnSizeChanged", function(_, w) layout(w); if p:IsShown() and p.drawnOnce then RP.Refresh(p.since, p.phrase, p.mode) end end)

  local SIDE_W = 270
  p.items = rowsWithIcons(sum, onItem)
  p.items:SetPoint("TOPLEFT", sum, "TOPLEFT", 0, -96)
  p.items:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", -(SIDE_W + 8), 0)
  p.items:SetEmpty("Nothing sold in this period")

  local side = W.Box(sum)
  side:SetPoint("TOPRIGHT", sum, "TOPRIGHT", 0, -96)
  side:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", 0, 0)
  side:SetWidth(SIDE_W)
  p.side = side
  p.leftTitle = W.Text(side, "GameFontNormal"); p.leftTitle:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -10)
  p.leftTitle:SetText("Where the profit came from"); W.Rule(side, p.leftTitle, -10)
  p.left = {}
  for i = 1, #ns.Report.KINDS do
    local l = W.ValueRow(side)
    l:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -12 - i * 17); l:SetPoint("RIGHT", side, "RIGHT", -10, 0)
    p.left[i] = l
  end
  p.moreTitle = W.Text(side, "GameFontNormal"); p.moreTitle:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -124)
  p.moreTitle:SetText("More numbers"); W.Rule(side, p.moreTitle, -124)
  p.more = {}
  for i = 1, 10 do
    local l = W.ValueRow(side)
    l:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -126 - i * 17); l:SetPoint("RIGHT", side, "RIGHT", -10, 0)
    l:EnableMouse(true)
    l:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(self.label:GetText() or "", 1, 0.82, 0)
      GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.more[i] = l
  end

  -- Chart -----------------------------------------------------------------------------------
  local ch = CreateFrame("Frame", nil, p); ch:SetAllPoints(p); p.chartPanel = ch
  p.chartTitle = W.Text(ch, "GameFontNormal")
  p.chartTitle:SetPoint("TOPLEFT", ch, "TOPLEFT", 0, -4)
  p.toggle = W.Button(ch, "Show gold", 100, function() chartMode = chartMode == "profit" and "gold" or "profit"; RP.Refresh(p.since, p.phrase, "chart") end)
  p.toggle:SetPoint("TOPRIGHT", ch, "TOPRIGHT", 0, 0)
  local chart = W.Chart(ch)
  chart:SetPoint("TOPLEFT", ch, "TOPLEFT", 44, -40)
  chart:SetPoint("BOTTOMRIGHT", ch, "BOTTOMRIGHT", 0, 40)
  p.chart = chart
  return p
end

local KIND_SHORT = { flips = "Vendor flips", resale = "AH resales", crafted = "Crafted, less materials", farmed = "Farmed or no known cost",
  vendor = "Sold to vendors" }

-- The one-line answer at the top of Summary. phrase: "Today", "In the last 7 days", ...
function RP.Sentence(rep, phrase)
  local t = rep.totals
  phrase = phrase or "So far"
  if t.sales == 0 and t.buys == 0 then return phrase .. ", nothing was bought or sold." end
  if t.sales == 0 then
    return string.format("%s, you spent %s on %d %s and haven't sold anything yet.", phrase, money(t.spent), t.buys, t.buys == 1 and "purchase" or "purchases")
  end
  local verb = t.profit >= 0 and "made" or "lost"
  local color = t.profit >= 0 and "|cff40cc59" or "|cffe64d40"
  local out = string.format("%s, you %s %s%s|r from %d %s.", phrase, verb, color, (t.profit >= 0 and "+" or "-") .. money(math.abs(t.profit)),
    t.sales, t.sales == 1 and "sale" or "sales")
  local best = rep.top[1]
  if best then out = out .. string.format(" Best item: %s (|cff40cc59%s|r).", best.name, signed(best.profit)) end
  return out
end

-- Whether the chart has enough to show, and the message when it doesn't.
function RP.ChartReady(rep, now)
  if rep.hours then -- Today: by the hour
    for _, h in ipairs(rep.hours) do if h.trades > 0 then return true end end
    return false, "Nothing bought or sold today yet. The chart shows each hour's profit once you trade."
  end
  if #rep.days < RP.CHART_MIN_DAYS then return false, "Pick 7 days or more above to see the chart." end
  local first = rep.firstTrade
  local have = first and (math.floor((now - first) / 86400) + 1) or 0
  if have < RP.CHART_MIN_DAYS then
    return false, string.format("The chart starts after %d days of trading. You have %d so far.", RP.CHART_MIN_DAYS, have)
  end
  return true
end

local function drawChart(rep, now, tz)
  local hourly = rep.hours ~= nil
  local days, chart = rep.hours or rep.days, panel.chart
  local label, unit = hourly and hourText or dayText, hourly and "hour" or "day"
  local ready, why = RP.ChartReady(rep, now)
  if chartMode == "gold" and (hourly or #days >= RP.CHART_MIN_DAYS) then ready, why = true, nil end
  chart:ShowAxes(ready)
  chart.wait:SetShown(not ready); chart.wait:SetText(why or "")
  if not ready then
    draw(chart, {}, nil, nil, function() return {} end)
    panel.chartTitle:SetText(chartMode == "gold" and "Gold on hand (all characters)" or ("Profit by " .. unit))
    panel.toggle:SetText(chartMode == "gold" and "Show profit" or "Show gold")
    return 0
  end
  if chartMode == "gold" then
    local g = ns.Report.GoldSeries(ns.db.gold, nil, days[1].start, now, tz, hourly and 3600 or nil)
    local vals = {}
    for i, d in ipairs(g) do vals[i] = d.money end
    panel.chartTitle:SetText("Gold on hand (all characters)")
    panel.toggle:SetText("Show profit")
    chart.legend:SetText("gold line: end of each " .. unit)
    return draw(chart, g, nil, vals, function(d)
      return { label(d.start), d.money and ("Gold: " .. money(d.money)) or "No reading" }
    end, label)
  end
  local vals, run = {}, {}
  for i, d in ipairs(days) do vals[i] = d.profit; run[i] = d.running end
  panel.chartTitle:SetText("Profit by " .. unit)
  panel.toggle:SetText("Show gold")
  chart.legend:SetText("bars: profit that " .. unit .. " (left scale)   " .. ns.Widgets.Hex("gold") .. "line: running total (right)|r")
  return draw(chart, days, vals, run, function(d)
    return { label(d.start), "Profit: " .. signed(d.profit), "Sales: " .. money(d.income), "Spent: " .. money(d.spent),
      "Running total: " .. signed(d.running), d.trades .. (d.trades == 1 and " trade" or " trades") }
  end, label)
end

local function drawSummary(rep)
  local t = rep.totals
  panel.sentence:SetText(RP.Sentence(rep, panel.phrase))
  local tl = panel.tiles
  tl[1]:Set("Profit on what sold", signed(t.profit), t.profit >= 0 and GREEN or RED)
  tl[2]:Set("Sold, after the AH cut", money(t.income))
  tl[3]:Set("Spent", money(t.spent))
  panel.items:SetRows(rep.items)

  local li = 0
  for _, k in ipairs(ns.Report.KINDS) do
    local kd = rep.kinds[k]
    if kd.sales > 0 and li < #panel.left then
      li = li + 1
      local c = kd.profit >= 0 and GREEN or RED
      panel.left[li]:Set(KIND_SHORT[k] .. " (" .. kd.sales .. ")", signed(kd.profit), c[1], c[2], c[3]); panel.left[li]:Show()
    end
  end
  if li == 0 then li = 1; panel.left[1]:Set("No sales in this period", ""); panel.left[1]:Show() end
  for i = li + 1, #panel.left do panel.left[i]:Hide() end

  local per1g = t.margin and math.floor(t.margin * 100 + 0.5) or nil -- profit per 1g (10000c) spent
  local rows = {
    { "Profit per 1g spent", per1g and signed(per1g) or "--", "For every 1g the sold items cost you, this much came back as profit." },
    { "What the sold items cost you", money(t.costOfSold),
      "What you paid for the items you sold, at their average buying price. Items you crafted count their materials (marked * in the list)." },
    { "Bought, not sold yet", money(rep.stock), "Items you bought and still hold, at what you paid. All time, not just this period." },
    { "AH cut paid", money(t.fees), "The auction house's share of your sales." },
    { t.bestDay and ("Best day, " .. dayText(t.bestDay.start)) or "Profit per day", t.bestDay and signed(t.bestDay.profit) or signed(t.avgDaily),
      t.bestDay and "The day in this period with the most profit." or "Average profit per day in this period." },
    { "Purchases and sales", t.buys .. " / " .. t.sales, "How many purchases and sales were recorded in this period." },
  }
  local sold, failed, rate = ns.Ledger.SaleRate(t.ahSales, (t.expired or 0) + (t.cancelled or 0))
  rows[#rows + 1] = { "Your auctions that sold", rate and (sold .. " of " .. (sold + failed) .. " (" .. math.floor(rate * 100 + 0.5) .. "%)") or "--",
    "Auction sales against auctions that came back unsold, counted per mail. Hover an item on By item for its own rate." }
  local ex = ns.Ledger.Expenses(ns.db.ledger, panel.since, time())
  local parts = {}
  for _, k in ipairs(ns.Ledger.EXPENSE_KINDS) do
    if ex[k] > 0 then parts[#parts + 1] = ns.Ledger.EXPENSE_TEXT[k] .. " " .. money(ex[k]) end
  end
  rows[#rows + 1] = { "Repairs, postage, flights", money(ex.total),
    #parts > 0 and table.concat(parts, ", ") or "Repair All at a merchant, mail you send and flights are counted here." }
  local lost = t.depositsLost or 0
  local after = t.profit - ex.total - lost
  rows[#rows + 1] = { "Profit after those costs", signed(after),
    "Profit on what sold, less repairs, postage, flights and the deposits lost on auctions that came back, in this period." }
  rows[#rows + 1] = { "Expired / cancelled", (t.expired or 0) .. " / " .. (t.cancelled or 0) .. (lost > 0 and (", -" .. money(lost)) or ""),
    "Auctions that came back in the mail this period, and the deposits they lost: an expired or cancelled auction keeps its deposit. "
      .. "Exact for what Merchant's Hand posted, worked out from the vendor price for the rest. Deposits on auctions that sold came back with the sale." }
  for i, r in ipairs(rows) do panel.more[i]:Set(r[1], r[2]); panel.more[i].tip = r[3] end
end

-- Redraws for the period starting at `since` (nil = all time). phrase opens the sentence;
-- mode is "summary" or "chart". Returns the report (for tests), with .drawn = bars drawn.
function RP.Refresh(since, phrase, mode)
  if not panel then return end
  mode = mode or panel.mode or "summary"
  panel.since, panel.phrase, panel.mode, panel.drawnOnce = since, phrase or panel.phrase, mode, true
  local now = time()
  local tz = tzOffset(now)
  local craftCost = ns.LedgerCraftCost and ns.LedgerCraftCost.ForGame(ns.db.ledger, now) or nil
  -- a period of a day or less (Today) is charted by the hour
  local hourly = since ~= nil and now - since <= 86400
  local rep = ns.Report.Build(ns.db.ledger, { from = since, to = now, tz = tz, craftCost = craftCost, hours = hourly or nil })
  panel.summary:SetShown(mode == "summary")
  panel.chartPanel:SetShown(mode == "chart")
  if mode == "chart" then rep.drawn = drawChart(rep, now, tz) else drawSummary(rep) end
  return rep
end

function RP.Show() if panel then panel:Show() end end
function RP.Hide() if panel then panel:Hide() end end
function RP.SetChart(mode) chartMode = mode end

return RP
