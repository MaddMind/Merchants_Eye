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

-- The day each figure peaks: { busiest, priciest, cheapest, emptiest } as weekday numbers (or nil),
-- and enough = at least 4 different days seen, below which a pattern means little.
function WL.Peaks(days, totals)
  local function best(field, lower)
    local pick, val
    for i, d in ipairs(days) do
      local v = d[field]
      if v and (val == nil or (lower and v < val) or (not lower and v > val)) then pick, val = i, v end
    end
    return pick
  end
  return {
    busiest = best("sold"), priciest = best("price"), cheapest = best("price", true), emptiest = best("listed", true),
    enough = totals and totals.dates >= 4,
  }
end

-- One line of advice, or nil without enough data: list the day before the busiest day.
function WL.Advice(peaks)
  if not (peaks and peaks.enough and peaks.busiest) then return nil end
  local before = (peaks.busiest + 5) % 7 + 1
  return "Sells most on " .. WL.DAYS[peaks.busiest] .. ": list on " .. WL.DAYS[before] .. " evening"
end

return WL
