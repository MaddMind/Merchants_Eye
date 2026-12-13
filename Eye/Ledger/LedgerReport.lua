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

-- A hover tip on any frame: title and one wrapped line, read from frame.tipTitle / frame.tip.
local function tipped(f)
  f:EnableMouse(true)
  f:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(self.tipTitle or "", 1, 0.82, 0)
    GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

local function rowsWithIcons(t, onItem)
  return W.Table(t, {
    columns = {
      { key = "name", label = "Item", width = 200, text = function(it) return it.name end, sort = function(it) return (it.name or ""):lower() end },
      { key = "sold", label = "Sold", width = 50, justify = "RIGHT", text = function(it) return tostring(it.sold) end, sort = function(it) return it.sold end },
      { key = "income", label = "After AH cut", width = 105, justify = "RIGHT", text = function(it) return money(it.income) end, sort = function(it) return it.income end },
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

-- The side box's three tabs: the money flow first, the finer numbers one click away.
RP.SIDE_VIEWS = { { "net", "How it adds up" }, { "kinds", "By kind" }, { "activity", "Activity" } }
local sideView = "net"
local SIDE_ROWS = 14

-- parent: the ledger's report box. onItem(item) runs when an item row is clicked.
function RP.Build(parent, onItem)
  panel = CreateFrame("Frame", nil, parent)
  local p = panel

  -- Summary ---------------------------------------------------------------------------------
  -- One sentence, then three tiles that read left to right: sales - costs = net profit.
  local sum = CreateFrame("Frame", nil, p); sum:SetAllPoints(p); p.summary = sum
  p.sentence = W.Text(sum, "GameFontHighlightLarge", "LEFT")
  if p.sentence.SetWordWrap then p.sentence:SetWordWrap(true) end
  p.sentence:SetPoint("TOPLEFT", sum, "TOPLEFT", 2, -2); p.sentence:SetPoint("RIGHT", sum, "RIGHT", -2, 0)
  p.tiles = {}
  local TILE_ICONS = { "Interface\\Icons\\INV_Misc_Coin_02", "Interface\\Icons\\INV_Misc_Coin_05", "Interface\\Icons\\INV_Misc_Coin_01" }
  for i = 1, 3 do p.tiles[i] = tipped(tile(sum, TILE_ICONS[i])) end
  p.ops = {}
  for i, op in ipairs({ "-", "=" }) do
    local o = W.Text(sum, "GameFontNormalHuge", "CENTER"); o:SetText(op); o:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
    p.ops[i] = o
  end
  local OP_W, TILE_Y = 24, -30
  local function layout(w)
    if not w or w < 100 then w = 816 end
    local tw = (w - 2 * OP_W) / 3
    for i, t in ipairs(p.tiles) do
      t:ClearAllPoints(); t:SetPoint("TOPLEFT", sum, "TOPLEFT", (i - 1) * (tw + OP_W), TILE_Y); t:SetWidth(tw)
    end
    for i, o in ipairs(p.ops) do
      o:ClearAllPoints(); o:SetPoint("CENTER", sum, "TOPLEFT", i * tw + (i - 0.5) * OP_W, TILE_Y - 23)
    end
  end
  layout(p:GetWidth())
  p:SetScript("OnSizeChanged", function(_, w) layout(w); if p:IsShown() and p.drawnOnce then RP.Refresh(p.since, p.phrase, p.mode) end end)

  local SIDE_W, TOP = 300, -104
  p.items = rowsWithIcons(sum, onItem)
  p.items:SetPoint("TOPLEFT", sum, "TOPLEFT", 0, TOP)
  p.items:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", -(SIDE_W + 8), 0)
  p.items:SetEmpty("Nothing sold in this period")

  local side = W.Box(sum)
  side:SetPoint("TOPRIGHT", sum, "TOPRIGHT", 0, TOP)
  side:SetPoint("BOTTOMRIGHT", sum, "BOTTOMRIGHT", 0, 0)
  side:SetWidth(SIDE_W)
  p.side = side
  p.sideTabs = W.BoxTabs(side, RP.SIDE_VIEWS, 60, function(k) sideView = k; RP.Refresh(p.since, p.phrase, "summary") end)
  -- One set of rows the tabs share: a label and value each, a hover tip, and the look of a sum line.
  p.rows = {}
  for i = 1, SIDE_ROWS do
    local l = tipped(W.ValueRow(side))
    l:SetPoint("RIGHT", side, "RIGHT", -10, 0)
    l.rule = W.Divider(side)
    l.rule:SetPoint("BOTTOMLEFT", l, "TOPLEFT", 0, 1); l.rule:SetPoint("BOTTOMRIGHT", l, "TOPRIGHT", 0, 1)
    p.rows[i] = l
  end
  p.heads = {}
  for i = 1, 2 do p.heads[i] = W.Heading(side) end
  p.sideNote = W.Intro(side)
  p.sideNote:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 10, 8); p.sideNote:SetPoint("RIGHT", side, "RIGHT", -10, 0)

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
-- net: the profit after every cost (Waterfall's net); falls back to the profit on items sold.
function RP.Sentence(rep, phrase, net)
  local t = rep.totals
  phrase = phrase or "So far"
  if t.sales == 0 and t.buys == 0 then return phrase .. ", nothing was bought or sold." end
  if t.sales == 0 then
    return string.format("%s, you spent %s on %d %s and haven't sold anything yet.", phrase, money(t.spent), t.buys, t.buys == 1 and "purchase" or "purchases")
  end
  net = net or t.profit
  local verb = net >= 0 and "made" or "lost"
  local color = net >= 0 and "|cff40cc59" or "|cffe64d40"
  local out = string.format("%s, you %s %s%s|r after all costs, from %d %s.", phrase, verb, color, (net >= 0 and "+" or "-") .. money(math.abs(net)),
    t.sales, t.sales == 1 and "sale" or "sales")
  return out -- the best items are the top of the list below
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

-- The side box's rows for one tab. Each row: { label, value, tip, color = {r,g,b} | nil,
-- sum = true (a total: a line above it), quiet = true (not part of the profit: muted) }, or
-- { head = "Heading" } to start a section.
local function sideRows(rep, wf, ex)
  local t = rep.totals
  local function neg(v) return v > 0 and ("-" .. money(v)) or money(0) end
  local function pl(v) return v >= 0 and GREEN or RED end
  if sideView == "net" then
    local quiet = W.T.tan
    return {
      { "Sales, before the AH cut", money(wf.gross), "Everything your sales brought in, before the auction house took its share." },
      { "AH cut", neg(wf.cut), "The auction house's share of your auction sales." },
      { "What the sold items cost you", neg(wf.costOfSold),
        "What you paid for the items you sold, at their average buying price. Items you crafted count their materials (marked * in the list). "
          .. "An item's cost is only counted here once it sells." },
      { "Profit on items sold", signed(wf.trading), "Sales after the AH cut, less what the sold items cost you.", color = pl(wf.trading), sum = true },
      { "Repairs, postage, flights", neg(wf.expenses), ex.parts or "Repair All at a merchant, mail you send and flights are counted here." },
      { "Deposits lost", neg(wf.depositsLost),
        "Deposits kept by the auction house on auctions that expired or were cancelled. Deposits on auctions that sold came back with the sale." },
      { "Net profit", signed(wf.net), "What you actually came out ahead in this period: profit on items sold, less repairs, postage, flights and lost deposits.",
        color = pl(wf.net), sum = true },
      { head = "Not counted in profit" },
      { "Gold spent buying", money(t.spent),
        "All the gold you spent buying in this period, including on items you haven't sold yet. Spending only counts against profit when the item sells.",
        quiet = quiet },
      { "Unsold stock, at what you paid", money(rep.stock),
        "Items you bought and still hold, at what you paid (all time). An estimate of gold tied up, not of what they will sell for.", quiet = quiet },
    }
  elseif sideView == "kinds" then
    local out = {}
    for _, k in ipairs(ns.Report.KINDS) do
      local kd = rep.kinds[k]
      if kd.sales > 0 then
        out[#out + 1] = { KIND_SHORT[k] .. " (" .. kd.sales .. ")", signed(kd.profit), "Profit on items sold this way, before repairs and lost deposits.",
          color = pl(kd.profit) }
      end
    end
    if #out == 0 then out[1] = { "No sales in this period", "" } end
    out[#out + 1] = { "Profit on items sold", signed(wf.trading), "The kinds above added up.", color = pl(wf.trading), sum = true }
    return out
  end
  local per1g = t.margin and math.floor(t.margin * 100 + 0.5) or nil -- profit per 1g (10000c) of cost
  local sold, failed, rate = ns.Ledger.SaleRate(t.ahSales, (t.expired or 0) + (t.cancelled or 0))
  local out = {
    { "Purchases and sales", t.buys .. " / " .. t.sales, "How many purchases and sales were recorded in this period." },
    { "Your auctions that sold", rate and (sold .. " of " .. (sold + failed) .. " (" .. math.floor(rate * 100 + 0.5) .. "%)") or "--",
      "Auction sales against auctions that came back unsold, counted per mail. Pick an item on By item for its own rate." },
    { "Expired / cancelled", (t.expired or 0) .. " / " .. (t.cancelled or 0),
      "Auctions that came back in the mail this period. Each keeps its deposit (see Deposits lost)." },
    { t.bestDay and ("Best day, " .. dayText(t.bestDay.start)) or "Profit per day", t.bestDay and signed(t.bestDay.profit) or signed(t.avgDaily),
      t.bestDay and "The day in this period with the most profit on items sold." or "Average profit on items sold per day in this period." },
    { "Profit per 1g of cost", per1g and signed(per1g) or "--", "For every 1g the sold items cost you, this much came back as profit." },
    { head = "Costs in detail" },
  }
  for _, k in ipairs(ns.Ledger.EXPENSE_KINDS) do
    out[#out + 1] = { ns.Ledger.EXPENSE_TEXT[k], money(ex[k] or 0), "Counted from the game as you pay it." }
  end
  out[#out + 1] = { "AH cut", money(t.fees), "The auction house's share of your auction sales." }
  out[#out + 1] = { "Deposits lost", money(t.depositsLost or 0),
    "Exact for what Merchant's Hand posted, worked out from the vendor price for the rest." }
  return out
end

local function drawSummary(rep)
  local t = rep.totals
  local ex = ns.Ledger.Expenses(ns.db.ledger, panel.since, time())
  local parts = {}
  for _, k in ipairs(ns.Ledger.EXPENSE_KINDS) do
    if (ex[k] or 0) > 0 then parts[#parts + 1] = ns.Ledger.EXPENSE_TEXT[k] .. " " .. money(ex[k]) end
  end
  ex.parts = #parts > 0 and table.concat(parts, ", ") or nil
  local wf = ns.Report.Waterfall(t, ex)
  panel.waterfall = wf
  panel.sentence:SetText(RP.Sentence(rep, panel.phrase, wf.net))
  local tl = panel.tiles
  tl[1]:Set("Sales, before the AH cut", money(wf.gross))
  tl[1].tipTitle, tl[1].tip = "Sales", "What your " .. t.sales .. (t.sales == 1 and " sale" or " sales") .. " brought in, before the auction house's cut."
  tl[2]:Set("Costs", money(wf.costs))
  tl[2].tipTitle, tl[2].tip = "Costs", "The AH cut, what the sold items cost you, repairs, postage, flights and lost deposits. "
    .. "Open How it adds up on the right for each one."
  tl[3]:Set("Net profit", signed(wf.net), wf.net >= 0 and GREEN or RED)
  tl[3].tipTitle, tl[3].tip = "Net profit", "Sales less every cost: what you came out ahead. Unsold stock is not in it."
  panel.items:SetRows(rep.items)

  panel.sideTabs:Select(sideView)
  local rows, y, ri, hi = sideRows(rep, wf, ex), -10, 0, 0
  for _, r in ipairs(rows) do
    if r.head then
      hi = hi + 1
      local h = panel.heads[hi]
      h:ClearAllPoints(); h:SetPoint("TOPLEFT", panel.side, "TOPLEFT", 10, y - 6); h:SetPoint("RIGHT", panel.side, "RIGHT", -10, 0)
      h:SetText(r.head); h:Show()
      y = y - 28
    elseif ri < #panel.rows then
      ri = ri + 1
      local l = panel.rows[ri]
      if r.sum then y = y - 5 end
      l:ClearAllPoints(); l:SetPoint("TOPLEFT", panel.side, "TOPLEFT", 10, y); l:SetPoint("RIGHT", panel.side, "RIGHT", -10, 0)
      local c = r.color or r.quiet
      l:Set(r[1], r[2], c and c[1], c and c[2], c and c[3])
      if r.quiet then l.label:SetTextColor(r.quiet[1], r.quiet[2], r.quiet[3])
      elseif r.sum then l.label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
      else l.label:SetTextColor(1, 1, 1) end
      l.rule:SetShown(r.sum == true)
      l.tipTitle, l.tip = r[1], r[3]
      l:Show()
      y = y - (r.sum and 22 or 18)
    end
  end
  for i = ri + 1, #panel.rows do panel.rows[i]:Hide(); panel.rows[i].rule:Hide() end
  for i = hi + 1, #panel.heads do panel.heads[i]:Hide() end
  panel.sideNote:SetText(sideView == "net" and "Hover any line for what it counts." or "")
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
-- The Summary side box's tab: "net" (How it adds up), "kinds" or "activity".
function RP.SetSide(k) sideView = k end

return RP
