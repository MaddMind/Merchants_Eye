-- A chart: bars (profit by day, say) and an optional line on its own scale (a running total),
-- sharing one zero line, with a hover tooltip per bar. Used by the ledger's Chart tab and the
-- watchlist's price history.
--   local chart = W.Chart(host)   -- host holds the axis labels; anchor chart inside it
--   chart:Plot(points, barValues, lineValues, tip(point, i) -> lines, label(start) -> text, opts)
--   opts = { barFmt, lineFmt (value -> axis text, default short money), barColor }
-- chart.legend and chart.wait (a message when there is nothing to draw) are for the caller.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency

local GREEN, RED = { 0.25, 0.8, 0.35 }, { 0.9, 0.3, 0.25 }
local function short(c) return (c < 0 and "-" or "") .. C.Short(math.abs(c)) end

local function bar(chart, i)
  local b = chart.bars[i]
  if not b then b = chart:CreateTexture(nil, "ARTWORK"); chart.bars[i] = b end
  return b
end

local function hit(chart, i)
  local h = chart.hits[i]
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
    chart.hits[i] = h
  end
  return h
end

local function line(chart, i)
  local l = chart.lines[i]
  if l == nil then
    l = chart.CreateLine and chart:CreateLine(nil, "OVERLAY") or false
    chart.lines[i] = l
  end
  return l or nil
end

-- Draws points (array; each has .start for its label) as bars of barValues (numbers or nil) plus
-- the line of lineValues. Returns the number of bars drawn (for tests).
local function plot(self, days, barValues, lineValues, barTip, label, opts)
  opts = opts or {}
  local bars, hits, lines = self.bars, self.hits, self.lines
  local chart = self
  local w, h = chart:GetWidth() or 0, chart:GetHeight() or 0
  if w < 10 then w = 560 end
  if h < 10 then h = 150 end
  local n = #days
  -- Bars and the line each get their own scale (a running total dwarfs a day's profit), sharing
  -- one zero line. The left axis is the bars'; the line's top value is shown on the right.
  local function range(vals)
    local lo, hi = 0, 0
    for i = 1, n do local v = vals and vals[i]; if v then lo, hi = math.min(lo, v), math.max(hi, v) end end
    if hi == lo then hi = lo + 100 end
    return lo, hi
  end
  local both = barValues and lineValues
  local blo, bhi = range(barValues or lineValues)
  local llo, lhi = range(lineValues)
  -- where zero sits, as a share of the height: low enough for the deepest negative of either
  local f = math.max(-blo / (bhi - blo), lineValues and (-llo / (lhi - llo)) or 0)
  local function scaler(lo, hi)
    local k = math.huge
    if hi > 0 then k = math.min(k, (1 - f) * h / hi) end
    if lo < 0 then k = math.min(k, f * h / -lo) end
    if k == math.huge then k = 0 end
    return function(v) return f * h + v * k end
  end
  local y = scaler(blo, bhi)
  local ly = lineValues and scaler(llo, lhi) or y
  if not barValues then y = ly end
  local zero = f * h
  chart.zero:ClearAllPoints()
  chart.zero:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 0, zero)
  chart.zero:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, zero)
  local bf, lf = opts.barFmt or short, opts.lineFmt or short
  chart.hi:SetText((barValues and bf or lf)(barValues and bhi or lhi)); chart.lo:SetText((barValues and bf or lf)(barValues and blo or llo))
  chart.lineHi:SetText(both and lf(lhi) or ""); chart.lineLo:SetText(both and llo < 0 and lf(llo) or "")
  chart.first:SetText(n > 0 and label(days[1].start) or "")
  chart.last:SetText(n > 1 and label(days[n].start) or "")
  local bw = math.min(w / math.max(1, n), 28) -- a few days stay thin bars, not blocks
  local x0 = (w - bw * n) / 2
  local drawn = 0
  for i = 1, n do
    local v = barValues and barValues[i]
    local b = bar(self, i)
    b:ClearAllPoints()
    if v and v ~= 0 then
      local top, bottom = math.max(y(v), zero), math.min(y(v), zero)
      local c = opts.barColor or (v >= 0 and GREEN or RED)
      b:SetColorTexture(c[1], c[2], c[3], 0.85)
      b:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x0 + (i - 1) * bw + (bw > 3 and 2 or 0), bottom)
      b:SetSize(math.max(1, bw - (bw > 3 and 4 or 0)), math.max(1, top - bottom))
      b:Show(); drawn = drawn + 1
    else
      b:Hide()
    end
    local hf = hit(self, i)
    hf:ClearAllPoints()
    hf:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x0 + (i - 1) * bw, 0)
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
        local x, yy = x0 + (i - 0.5) * bw, ly(v)
        if px then
          used = used + 1
          local l = line(self, used)
          if l then
            l:SetThickness(2)
            l:SetColorTexture(W.C("gold", 1))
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

-- Shows or hides the axis labels and legend together (with nothing to draw).
local function showAxes(self, on)
  for _, r in ipairs({ self.zero, self.hi, self.lo, self.first, self.last, self.legend, self.lineHi, self.lineLo }) do r:SetShown(on) end
end

function W.Chart(host)
  local chart = CreateFrame("Frame", nil, host)
  chart.bars, chart.hits, chart.lines = {}, {}, {}
  local bg = chart:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(chart); bg:SetColorTexture(W.C("stripe"))
  local grid = W.T.chartGrid
  chart.zero = chart:CreateTexture(nil, "BORDER"); chart.zero:SetColorTexture(grid[1], grid[2], grid[3], 0.35); chart.zero:SetHeight(1)
  chart.hi = W.Text(host, "GameFontDisableSmall", "RIGHT"); chart.hi:SetPoint("TOPRIGHT", chart, "TOPLEFT", -4, 0)
  chart.lo = W.Text(host, "GameFontDisableSmall", "RIGHT"); chart.lo:SetPoint("BOTTOMRIGHT", chart, "BOTTOMLEFT", -4, 0)
  chart.lineHi = W.Text(host, "GameFontNormalSmall", "RIGHT"); chart.lineHi:SetPoint("BOTTOMRIGHT", chart, "TOPRIGHT", 0, 3)
  chart.lineLo = W.Text(chart, "GameFontNormalSmall", "RIGHT"); chart.lineLo:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -4, 3)
  chart.first = W.Text(host, "GameFontDisableSmall", "LEFT"); chart.first:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -4)
  chart.last = W.Text(host, "GameFontDisableSmall", "RIGHT"); chart.last:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -4)
  chart.legend = W.Text(host, "GameFontDisableSmall", "CENTER"); chart.legend:SetPoint("TOP", chart, "BOTTOM", 0, -4)
  chart.wait = W.Text(host, "GameFontDisable", "CENTER"); chart.wait:SetPoint("CENTER", chart, "CENTER", 0, 0)
  chart.wait:SetWidth(420); if chart.wait.SetWordWrap then chart.wait:SetWordWrap(true) end
  chart.Plot, chart.ShowAxes = plot, showAxes
  return chart
end
