-- The ledger's Report tab: headline numbers, a daily chart (profit bars with the running total,
-- or gold over time), where the profit comes from, and the best and worst items.
-- Built inside the ledger window; ns.Report does the sums.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local RP = {}
ns.LedgerReport = RP

local panel
local chartMode = "profit" -- or "gold"
local GREEN, RED, GOLD, GRID = { 0.25, 0.8, 0.35 }, { 0.9, 0.3, 0.25 }, { 1, 0.82, 0.1 }, { 1, 1, 1, 0.12 }

local function money(c) return C.Coins(c, { compact = 100 }) end
local function signed(c) return (c >= 0 and "+" or "-") .. money(math.abs(c)) end
local function short(c) return (c < 0 and "-" or "") .. C.Short(math.abs(c)) end

local function tzOffset(now)
  if not (date and time) then return 0 end
  local l, u = date("*t", now), date("!*t", now)
  l.isdst = false
  return time(l) - time(u)
end

-- A stat tile: big value over a small label.
local function tile(parent)
  local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if t.SetBackdrop then
    t:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    t:SetBackdropColor(1, 1, 1, 0.05)
  end
  t:SetHeight(40)
  t.value = W.Text(t, "GameFontNormalLarge", "LEFT"); t.value:SetPoint("TOPLEFT", t, "TOPLEFT", 6, -5)
  t.value:SetPoint("RIGHT", t, "RIGHT", -6, 0)
  t.label = W.Text(t, "GameFontDisableSmall", "LEFT"); t.label:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 6, 5)
  t.label:SetPoint("RIGHT", t, "RIGHT", -6, 0)
  function t:Set(label, value, c)
    self.label:SetText(label); self.value:SetText(value)
    if c then self.value:SetTextColor(c[1], c[2], c[3]) else self.value:SetTextColor(1, 1, 1) end
  end
  return t
end

-- Chart ---------------------------------------------------------------------------------------
local bars, hits, lines = {}, {}, {}

local function bar(chart, i)
  local b = bars[i]
  if not b then b = chart:CreateTexture(nil, "ARTWORK"); bars[i] = b end
  return b
end

local function hit(chart, i)
  local h = hits[i]
  if not h then
    h = CreateFrame("Frame", nil, chart)
    h:EnableMouse(true)
    h:SetScript("OnEnter", function(self)
      if not self.lines then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      for k, l in ipairs(self.lines) do
        if k == 1 then GameTooltip:SetText(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 1, 1, 1) end
      end
      GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hits[i] = h
  end
  return h
end

local function line(chart, i)
  local l = lines[i]
  if l == nil then
    l = chart.CreateLine and chart:CreateLine(nil, "OVERLAY") or false
    lines[i] = l
  end
  return l or nil
end

local function dayText(start)
  return date and date("%b %d", start) or tostring(start)
end

-- Draws series (array of numbers or nil) as bars (kind "bars") plus an optional line series.
-- Returns the number of bars drawn (for tests).
local function draw(chart, days, barValues, lineValues, barTip)
  local w, h = chart:GetWidth() or 0, chart:GetHeight() or 0
  if w < 10 then w = 560 end
  if h < 10 then h = 150 end
  local n = #days
  local lo, hi = 0, 0
  for i = 1, n do
    local v = barValues and barValues[i]
    if v then lo, hi = math.min(lo, v), math.max(hi, v) end
    local lv = lineValues and lineValues[i]
    if lv then lo, hi = math.min(lo, lv), math.max(hi, lv) end
  end
  if hi == lo then hi = lo + 100 end
  local function y(v) return (v - lo) / (hi - lo) * h end
  local zero = y(0)
  chart.zero:ClearAllPoints()
  chart.zero:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 0, zero)
  chart.zero:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, zero)
  chart.hi:SetText(short(hi)); chart.lo:SetText(short(lo))
  chart.first:SetText(n > 0 and dayText(days[1].start) or "")
  chart.last:SetText(n > 1 and dayText(days[n].start) or "")
  local bw = w / math.max(1, n)
  local drawn = 0
  for i = 1, n do
    local v = barValues and barValues[i]
    local b = bar(chart, i)
    b:ClearAllPoints()
    if v and v ~= 0 then
      local top, bottom = math.max(y(v), zero), math.min(y(v), zero)
      local c = v >= 0 and GREEN or RED
      b:SetColorTexture(c[1], c[2], c[3], 0.85)
      b:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", (i - 1) * bw + (bw > 3 and 1 or 0), bottom)
      b:SetSize(math.max(1, bw - (bw > 3 and 2 or 0)), math.max(1, top - bottom))
      b:Show(); drawn = drawn + 1
    else
      b:Hide()
    end
    local hf = hit(chart, i)
    hf:ClearAllPoints()
    hf:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", (i - 1) * bw, 0)
    hf:SetSize(math.max(1, bw), h)
    hf.lines = barTip(days[i], i)
    hf:Show()
  end
  for i = n + 1, #bars do bars[i]:Hide() end
  for i = n + 1, #hits do hits[i]:Hide() end
  local used = 0
  if lineValues then
    local px, py
    for i = 1, n do
      local v = lineValues[i]
      if v then
        local x, yy = (i - 0.5) * bw, y(v)
        if px then
          used = used + 1
          local l = line(chart, used)
          if l then
            l:SetThickness(2)
            l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
            l:SetStartPoint("BOTTOMLEFT", chart, px, py)
            l:SetEndPoint("BOTTOMLEFT", chart, x, yy)
            l:Show()
          end
        end
        px, py = x, yy
      end
    end
  end
  for i = used + 1, #lines do if lines[i] then lines[i]:Hide() end end
  return drawn
end

-- Panel ---------------------------------------------------------------------------------------
function RP.Build(parent)
  panel = CreateFrame("Frame", nil, parent)
  local p = panel
  p.tiles = {}
  for i = 1, 8 do p.tiles[i] = tile(p) end
  local function layout(w)
    if not w or w < 100 then w = 580 end
    local tw = (w - 3 * 4) / 4
    for i, t in ipairs(p.tiles) do
      local col, rowN = (i - 1) % 4, math.floor((i - 1) / 4)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", p, "TOPLEFT", col * (tw + 4), -rowN * 44)
      t:SetWidth(tw)
    end
  end
  layout(p:GetWidth())
  p:SetScript("OnSizeChanged", function(_, w) layout(w); if p:IsShown() and p.drawnOnce then RP.Refresh(p.since) end end)

  p.chartTitle = W.Text(p, "GameFontNormal")
  p.chartTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -94)
  p.toggle = W.Button(p, "Show gold", 100, function() chartMode = chartMode == "profit" and "gold" or "profit"; RP.Refresh() end)
  p.toggle:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -90)

  local chart = CreateFrame("Frame", nil, p)
  chart:SetPoint("TOPLEFT", p, "TOPLEFT", 40, -116)
  chart:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -116)
  chart:SetHeight(140)
  local bg = chart:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(chart); bg:SetColorTexture(1, 1, 1, 0.04)
  chart.zero = chart:CreateTexture(nil, "BORDER"); chart.zero:SetColorTexture(GRID[1], GRID[2], GRID[3], 0.35); chart.zero:SetHeight(1)
  chart.hi = W.Text(p, "GameFontDisableSmall", "RIGHT"); chart.hi:SetPoint("TOPRIGHT", chart, "TOPLEFT", -4, 0)
  chart.lo = W.Text(p, "GameFontDisableSmall", "RIGHT"); chart.lo:SetPoint("BOTTOMRIGHT", chart, "BOTTOMLEFT", -4, 0)
  chart.first = W.Text(p, "GameFontDisableSmall", "LEFT"); chart.first:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -2)
  chart.last = W.Text(p, "GameFontDisableSmall", "RIGHT"); chart.last:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -2)
  chart.legend = W.Text(p, "GameFontDisableSmall", "CENTER"); chart.legend:SetPoint("TOP", chart, "BOTTOM", 0, -2)
  p.chart = chart

  -- Bottom: where profit comes from (left), best and worst items (right).
  p.left, p.right = {}, {}
  p.leftTitle = W.Text(p, "GameFontNormal"); p.leftTitle:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -278)
  p.leftTitle:SetText("Where the profit came from")
  p.rightTitle = W.Text(p, "GameFontNormal"); p.rightTitle:SetPoint("TOPLEFT", p, "TOP", 8, -278)
  p.rightTitle:SetText("Best and worst items")
  for i = 1, 6 do
    local l = W.ValueRow(p)
    l:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -278 - i * 16)
    l:SetPoint("RIGHT", p, "CENTER", -8, 0)
    p.left[i] = l
  end
  for i = 1, 8 do
    local r = W.ValueRow(p)
    r:SetPoint("TOPLEFT", p, "TOP", 8, -278 - i * 16)
    r:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    p.right[i] = r
  end
  return p
end

local SHORT_KIND = { flips = "Vendor flips", resale = "AH resales", farmed = "Farmed or crafted", vendor = "Sold to vendors" }

-- Redraws for the period starting at `since` (nil = all time). Returns the report (for tests).
function RP.Refresh(since)
  if not panel then return end
  panel.since, panel.drawnOnce = since, true
  local now = time()
  local tz = tzOffset(now)
  local rep = ns.Report.Build(ns.db.ledger, { from = since, to = now, tz = tz })
  local t = rep.totals
  local tl = panel.tiles
  tl[1]:Set("Profit (on what sold)", signed(t.profit), t.profit >= 0 and GREEN or RED)
  tl[2]:Set("Sales after the AH cut", money(t.income))
  tl[3]:Set("Total spent", money(t.spent))
  tl[4]:Set("Return on cost", t.margin and C.Percent(t.margin) or "--", t.margin and (t.margin >= 0 and GREEN or RED) or nil)
  tl[5]:Set("Cost of what sold", money(t.costOfSold))
  tl[6]:Set("Unsold stock at cost", money(rep.stock))
  tl[7]:Set("AH cut paid", money(t.fees))
  tl[8]:Set(t.bestDay and ("Best day, " .. dayText(t.bestDay.start)) or "Profit per day",
    t.bestDay and signed(t.bestDay.profit) or signed(t.avgDaily))

  local days = rep.days
  local drawn
  if chartMode == "gold" then
    local g = ns.Report.GoldSeries(ns.db.gold, nil, days[1].start, now, tz)
    local vals = {}
    for i, d in ipairs(g) do vals[i] = d.money end
    panel.chartTitle:SetText("Gold on hand (all characters)")
    panel.toggle:SetText("Show profit")
    panel.chart.legend:SetText("gold line: end of each day")
    drawn = draw(panel.chart, g, nil, vals, function(d)
      return { dayText(d.start), d.money and ("Gold: " .. money(d.money)) or "No reading" }
    end)
  else
    local vals, run = {}, {}
    for i, d in ipairs(days) do vals[i] = d.profit; run[i] = d.running end
    panel.chartTitle:SetText("Profit by day")
    panel.toggle:SetText("Show gold")
    panel.chart.legend:SetText("bars: profit that day   line: running total")
    drawn = draw(panel.chart, days, vals, run, function(d)
      return { dayText(d.start), "Profit: " .. signed(d.profit), "Sales: " .. money(d.income), "Spent: " .. money(d.spent),
        "Running total: " .. signed(d.running), d.trades .. (d.trades == 1 and " trade" or " trades") }
    end)
  end

  local li = 0
  for _, k in ipairs(ns.Report.KINDS) do
    local kd = rep.kinds[k]
    if kd.sales > 0 then
      li = li + 1
      local c = kd.profit >= 0 and GREEN or RED
      panel.left[li]:Set(SHORT_KIND[k] .. " (" .. kd.sales .. ")", signed(kd.profit), c[1], c[2], c[3]); panel.left[li]:Show()
    end
  end
  if li == 0 then li = 1; panel.left[1]:Set("No sales in this period", ""); panel.left[1]:Show() end
  for i = li + 1, #panel.left do panel.left[i]:Hide() end

  local ri = 0
  for _, it in ipairs(rep.top) do
    if ri < 5 then ri = ri + 1; panel.right[ri]:Set(it.name, signed(it.profit), GREEN[1], GREEN[2], GREEN[3]); panel.right[ri]:Show() end
  end
  for _, it in ipairs(rep.worst) do
    if ri < #panel.right then ri = ri + 1; panel.right[ri]:Set(it.name, signed(it.profit), RED[1], RED[2], RED[3]); panel.right[ri]:Show() end
  end
  if ri == 0 then ri = 1; panel.right[1]:Set("Nothing sold yet", ""); panel.right[1]:Show() end
  for i = ri + 1, #panel.right do panel.right[i]:Hide() end
  rep.drawn = drawn
  return rep
end

function RP.Show() if panel then panel:Show() end end
function RP.Hide() if panel then panel:Hide() end end
function RP.SetChart(mode) chartMode = mode end

return RP
