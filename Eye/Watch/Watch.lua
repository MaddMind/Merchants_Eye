-- Watchlist: items whose price and stock are recorded every time Eye sees them on the auction
-- house (each full scan, and each search of them), to show which weekdays they sell and cost most.
-- Pure: works on the tables it is handed.
--   list: { [itemID] = true }   (shared by every realm and faction)
--   hist: { [itemID] = { { t, q, lo }, ... } } oldest first: when, listed, lowest each (or nil)
local _, ns = ...
local WL = {}
ns.Watch = WL

WL.MERGE_SECONDS = 300      -- sightings closer than this are one point
WL.KEEP_SECONDS = 56 * 86400 -- eight weeks
WL.MAX_POINTS = 2000
WL.GAP_SECONDS = 36 * 3600  -- a drop in stock counts as sold only between points this close
WL.DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
WL.SHORT = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

function WL.Has(list, id) return list ~= nil and list[id] == true end
function WL.Add(list, id) if list and type(id) == "number" then list[id] = true end end
function WL.Remove(list, hist, id)
  if list then list[id] = nil end
  if hist then hist[id] = nil end
end
function WL.Toggle(list, hist, id)
  if WL.Has(list, id) then WL.Remove(list, hist, id); return false end
  WL.Add(list, id); return true
end

function WL.Record(hist, id, t, qty, lo)
  if not (hist and id and t and qty) then return end
  local pts = hist[id]
  if not pts then pts = {}; hist[id] = pts end
  local last = pts[#pts]
  if last and t - last[1] < WL.MERGE_SECONDS then
    last[1], last[2] = t, qty
    if lo and (not last[3] or lo < last[3]) then last[3] = lo end
  else
    pts[#pts + 1] = { t, qty, lo }
  end
  local cut = 0
  while pts[cut + 1] and (t - pts[cut + 1][1] > WL.KEEP_SECONDS or #pts - cut > WL.MAX_POINTS) do cut = cut + 1 end
  if cut > 0 then
    local keep = {}
    for i = cut + 1, #pts do keep[#keep + 1] = pts[i] end
    hist[id] = keep
  end
end

-- Weekday pattern. wday(t) -> 1..7 (Sunday 1) and dayKey(t) -> a calendar-day key, both local time.
-- Returns days[1..7] = { points, price (average lowest), listed (average), sold (average a day,
-- from drops in stock: sales plus expired and cancelled auctions), dates } and totals
-- { points, dates, weeks }.
function WL.Pattern(points, wday, dayKey)
  local days = {}
  for i = 1, 7 do days[i] = { points = 0, priceSum = 0, priceN = 0, listedSum = 0, dropSum = 0, dateSet = {}, dates = 0 } end
  local allDates, n = {}, 0
  for i, p in ipairs(points or {}) do
    local d = days[wday(p[1])]
    d.points, n = d.points + 1, n + 1
    d.listedSum = d.listedSum + (p[2] or 0)
    if p[3] then d.priceSum, d.priceN = d.priceSum + p[3], d.priceN + 1 end
    local key = dayKey(p[1])
    if not d.dateSet[key] then d.dateSet[key] = true; d.dates = d.dates + 1 end
    allDates[key] = true
    local prev = points[i - 1]
    if prev and p[1] - prev[1] <= WL.GAP_SECONDS and prev[2] > p[2] then d.dropSum = d.dropSum + (prev[2] - p[2]) end
  end
  local nDates = 0
  for _ in pairs(allDates) do nDates = nDates + 1 end
  for _, d in ipairs(days) do
    d.price = d.priceN > 0 and math.floor(d.priceSum / d.priceN + 0.5) or nil
    d.listed = d.points > 0 and math.floor(d.listedSum / d.points + 0.5) or nil
    d.sold = d.dates > 0 and math.floor(d.dropSum / d.dates + 0.5) or nil
  end
  local first, last = points and points[1], points and points[#points]
  local weeks = (first and last) and math.floor((last[1] - first[1]) / (7 * 86400)) or 0
  return days, { points = n, dates = nDates, weeks = weeks }
end

-- Day by day, for the price history chart: one entry per calendar day from the first look to the
-- last (days without a look have no figures). dayStart(t) -> the local midnight before t.
-- Returns { { start, price (lowest seen that day), listed (most listed that day), looks } }.
function WL.Daily(points, dayStart)
  local out, by = {}, {}
  if not (points and points[1]) then return out end
  local d0, d1 = dayStart(points[1][1]), dayStart(points[#points][1])
  local d = d0
  while d <= d1 do
    local row = { start = d, looks = 0 }
    out[#out + 1] = row; by[d] = row
    d = dayStart(d + 86400 + 7200) -- the next midnight (an hour's slack either way for clock changes)
  end
  for _, p in ipairs(points) do
    local row = by[dayStart(p[1])]
    if row then
      row.looks = row.looks + 1
      if p[3] and (not row.price or p[3] < row.price) then row.price = p[3] end
      if p[2] and (not row.listed or p[2] > row.listed) then row.listed = p[2] end
    end
  end
  return out
end

-- The day each figure peaks: { busiest, priciest, cheapest, emptiest } as weekday numbers (or nil),
-- enough = at least 4 different days seen, below which a pattern means little, and clear = the
-- busiest day really stands out (WL.Clear), which the advice needs.
WL.MIN_WEEKDAYS = 5   -- weekdays with figures before one can be called the busiest
WL.MIN_REPEATS = 2    -- the busiest weekday seen on at least this many dates (one day is chance)
WL.STANDS_OUT = 1.25  -- and selling at least this many times the other days' average
function WL.Peaks(days, totals)
  local function best(field, lower)
    local pick, val
    for i, d in ipairs(days) do
      local v = d[field]
      if v and (val == nil or (lower and v < val) or (not lower and v > val)) then pick, val = i, v end
    end
    return pick
  end
  local p = {
    busiest = best("sold"), priciest = best("price"), cheapest = best("price", true), emptiest = best("listed", true),
    enough = totals and totals.dates >= 4,
  }
  p.clear = p.enough and WL.Clear(days, p.busiest) or false
  return p
end

-- Whether weekday `busy` stands out from the rest: enough weekdays seen, the busy one on more than
-- one date, and well above the others' average. A pattern from one Tuesday is not a pattern.
function WL.Clear(days, busy)
  local d = busy and days[busy]
  if not (d and d.sold and d.sold > 0 and (d.dates or 0) >= WL.MIN_REPEATS) then return false end
  local seen, sum = 0, 0
  for i, o in ipairs(days) do
    if o.sold then
      seen = seen + 1
      if i ~= busy then sum = sum + o.sold end
    end
  end
  if seen < WL.MIN_WEEKDAYS then return false end
  return d.sold >= WL.STANDS_OUT * (sum / (seen - 1))
end

-- One line of advice, or nil without a clear pattern: list the day before the busiest day.
function WL.Advice(peaks)
  if not (peaks and peaks.enough and peaks.clear and peaks.busiest) then return nil end
  local before = (peaks.busiest + 5) % 7 + 1
  return "Sells most on " .. WL.DAYS[peaks.busiest] .. ": list on " .. WL.DAYS[before] .. " evening"
end

-- Why there is no advice yet, in plain words (nil when there is advice).
function WL.NoAdvice(peaks)
  if WL.Advice(peaks) then return nil end
  if not (peaks and peaks.enough) then
    return "Needs looks on at least 4 different days to show a pattern. Each AH scan and each search of the item adds one."
  end
  return "No day stands out yet: needs each weekday seen, the busiest on two dates and clearly above the rest."
end

-- ---------------------------------------------------------------------------------------------
-- Price alerts (opt-in per item: the Alert box on the watchlist; off until ticked).
-- An alert says in chat when a look finds the lowest price well under its usual level: the median
-- lowest of your looks over the last two weeks (not counting the last half hour), less WL.ALERT_UNDER.
-- ---------------------------------------------------------------------------------------------
WL.ALERT_UNDER = 0.15        -- 15% under the usual lowest
WL.ALERT_DAYS = 14
WL.ALERT_MIN_LOOKS = 4       -- looks needed before "usual" means anything
WL.ALERT_AGAIN = 6 * 3600    -- once per item in this time, unless the price falls well further
WL.ALERT_FURTHER = 0.9

-- The usual lowest from your looks, or nil with too few.
function WL.Usual(points, now)
  local lows = {}
  for _, p in ipairs(points or {}) do
    if p[3] and now - p[1] <= WL.ALERT_DAYS * 86400 and now - p[1] > 1800 then lows[#lows + 1] = p[3] end
  end
  if #lows < WL.ALERT_MIN_LOOKS then return nil end
  table.sort(lows)
  local m = math.floor((#lows + 1) / 2)
  if #lows % 2 == 0 then return math.floor((lows[m] + lows[m + 1]) / 2 + 0.5) end
  return lows[m]
end

-- The price under which an alert fires, and the usual it comes from; nil without enough looks.
function WL.AlertPrice(points, now)
  local usual = WL.Usual(points, now)
  if not usual then return nil end
  return math.floor(usual * (1 - WL.ALERT_UNDER)), usual
end

-- Whether a look at `lo` should alert. last: { t, lo } of the last alert for the item, or nil.
-- Returns usual (the alert fires) or nil.
function WL.ShouldAlert(points, lo, now, last)
  if not lo then return nil end
  local under, usual = WL.AlertPrice(points, now)
  if not (under and lo <= under) then return nil end
  if last and last.t and now - last.t < WL.ALERT_AGAIN and not (last.lo and lo < last.lo * WL.ALERT_FURTHER) then return nil end
  return usual
end

return WL
