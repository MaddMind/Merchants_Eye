-- The ledger's financial report: daily income, spending and realised profit, totals, where the
-- profit comes from, best and worst items, money tied up in unsold stock, and gold over time.
-- Pure: works on the ledger and gold log tables it is handed.
--
-- Realised profit is counted when an item is sold: sale - AH cut - the item's average purchase
-- cost (over all time) x units sold. An item never bought but made by a recipe you know
-- (opts.craftCost, see LedgerCraftCost) is charged its materials' cost instead ("crafted").
-- Other items never bought (farmed, looted, unknown recipe) count their net sale as profit.
-- Days are local days: tz is the offset in seconds added to unix time.
--
-- Not cash flow: buying is "spent", never profit, so charging a crafted item its materials does
-- not count them twice. Materials used by crafted items that sold leave "bought, not sold yet".
local _, ns = ...
local R = {}
ns.Report = R

R.KINDS = { "flips", "resale", "crafted", "farmed", "vendor" }

local function key(name) return name and name:lower() or nil end
function R.Day(t, tz) return math.floor((t + (tz or 0)) / 86400) end

-- Per item, over all time: average cost and where it was bought. A sold item never bought is
-- costed from its materials when craftCost knows its recipe (c.crafted, c.materials).
local function costs(entries, craftCost)
  local by = {}
  for _, e in ipairs(entries) do
    local k = key(e.name)
    local c = by[k]
    if not c then c = { bought = 0, spent = 0, sold = 0, vendor = false, ah = false, name = e.name }; by[k] = c end
    c.id = c.id or e.id
    if e.kind == "buy" then
      c.bought, c.spent = c.bought + e.qty, c.spent + e.total
      if e.src == "vendor" then c.vendor = true else c.ah = true end
    else
      c.sold = c.sold + e.qty
    end
  end
  for _, c in pairs(by) do
    c.avg = c.bought > 0 and c.spent / c.bought or nil
    if not c.avg and c.sold > 0 and craftCost then
      local unit, detail = craftCost(c.id, c.name)
      if unit then c.avg, c.crafted, c.materials, c.outputQty = unit, true, detail and detail.materials, detail and detail.outputQty end
    end
  end
  return by
end

local function kindOf(e, c)
  if e.src == "vendor" then return "vendor" end
  if c and c.vendor then return "flips" end
  if c and c.ah then return "resale" end
  if c and c.crafted then return "crafted" end
  return "farmed"
end

-- opts: { from, to (unix seconds; from nil = first entry), tz, top (default 5), craftCost,
--   hours = true: also rep.hours, the range in hour buckets (for a one-day period's chart) }
function R.Build(ledger, opts)
  opts = opts or {}
  local entries = ledger.entries or {}
  local tz, now = opts.tz or 0, opts.to or (time and time()) or (os and os.time())
  -- what an item cost you, over every character's buys (ledger may be one character's view)
  local everyone = ns.Ledger.CostEntries(ledger)
  local c = costs(everyone, opts.craftCost)
  local first = opts.from
  if not first then
    for _, e in ipairs(entries) do if not first or e.t < first then first = e.t end end
    first = first or now
  end
  local d0, d1 = R.Day(first, tz), R.Day(now, tz)
  if d1 - d0 > 365 then d0 = d1 - 365 end
  local days, byDay = {}, {}
  for d = d0, d1 do
    local row = { day = d, start = d * 86400 - tz, income = 0, spent = 0, profit = 0, trades = 0 }
    days[#days + 1] = row; byDay[d] = row
  end
  -- Hours: from the hour of `first` to the hour of now (at most a day and a bit).
  local hours, h0
  if opts.hours then
    hours, h0 = {}, math.floor(first / 3600) * 3600
    for h = h0, math.min(now, h0 + 2 * 86400), 3600 do
      hours[#hours + 1] = { start = h, income = 0, spent = 0, profit = 0, trades = 0 }
    end
  end
  local function hourOf(at) return hours and hours[math.floor((at - h0) / 3600) + 1] end
  local t = { income = 0, spent = 0, fees = 0, deposits = 0, profit = 0, costOfSold = 0, buys = 0, sales = 0, ahSales = 0,
    expired = 0, cancelled = 0, depositsLost = 0 }
  -- t.deposits: paid back with sales (not a cost). t.depositsLost: kept by the auction house on
  -- auctions that expired or were cancelled (a real cost, like repairs).
  for _, f in ipairs(ledger.failed or {}) do
    if f.t >= (opts.from or 0) and f.t <= now then
      t[f.reason] = (t[f.reason] or 0) + 1
      t.depositsLost = t.depositsLost + (f.deposit or 0)
    end
  end
  local kinds = {}
  for _, k in ipairs(R.KINDS) do kinds[k] = { income = 0, profit = 0, sales = 0 } end
  local items = {}
  for _, e in ipairs(entries) do
    if e.t >= first and e.t <= now then
      local row = byDay[R.Day(e.t, tz)]
      local hr = hourOf(e.t)
      local k = key(e.name)
      local it = items[k]
      if not it then it = { name = e.name, profit = 0, income = 0, sold = 0, costFrom = c[k] and c[k].crafted and "materials" or nil }; items[k] = it end
      it.id = it.id or e.id
      if e.kind == "buy" then
        t.spent, t.buys = t.spent + e.total, t.buys + 1
        if row then row.spent = row.spent + e.total; row.trades = row.trades + 1 end
        if hr then hr.spent = hr.spent + e.total; hr.trades = hr.trades + 1 end
      else
        local net = e.total - (e.fee or 0)
        local ci = c[k]
        local cost = (ci and ci.avg) and math.floor(ci.avg * e.qty + 0.5) or 0
        local p = net - cost
        t.income, t.fees, t.deposits = t.income + net, t.fees + (e.fee or 0), t.deposits + (e.deposit or 0)
        t.profit, t.costOfSold, t.sales = t.profit + p, t.costOfSold + cost, t.sales + 1
        if e.src == "ah" then t.ahSales = t.ahSales + 1 end
        local kd = kinds[kindOf(e, ci)]
        kd.income, kd.profit, kd.sales = kd.income + net, kd.profit + p, kd.sales + 1
        it.profit, it.income, it.sold = it.profit + p, it.income + net, it.sold + e.qty
        if row then row.income, row.profit, row.trades = row.income + net, row.profit + p, row.trades + 1 end
        if hr then hr.income, hr.profit, hr.trades = hr.income + net, hr.profit + p, hr.trades + 1 end
      end
    end
  end
  t.margin = t.costOfSold > 0 and t.profit / t.costOfSold * 100 or nil
  -- Running total of profit, best day and the daily average.
  local run, best = 0, nil
  for _, d in ipairs(days) do
    run = run + d.profit; d.running = run
    if not best or d.profit > best.profit then best = d end
  end
  t.bestDay = best and best.profit > 0 and best or nil
  run = 0
  for _, h in ipairs(hours or {}) do run = run + h.profit; h.running = run end
  -- per day over the period's length: a 7-day period spans 8 calendar days (part of the first
  -- and of today), so dividing by the day rows would understate it
  t.avgDaily = math.floor(t.profit / math.max(1, math.ceil((now - first) / 86400)) + 0.5)
  -- Best and worst items by realised profit (sold items only).
  local list = {}
  for _, it in pairs(items) do if it.sold > 0 then list[#list + 1] = it end end
  table.sort(list, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.name < b.name end)
  local n = opts.top or 5
  local top, worst = {}, {}
  for i = 1, math.min(n, #list) do if list[i].profit > 0 then top[#top + 1] = list[i] end end
  for i = #list, math.max(1, #list - n + 1), -1 do if list[i].profit < 0 then worst[#worst + 1] = list[i] end end
  -- Unsold stock at cost (all time, every character: stock moves between them by mail): bought
  -- minus sold, at the average cost. Materials that went into crafted items you sold are used up.
  local sold = {}
  for _, e in ipairs(everyone) do if e.kind == "sell" then local k = key(e.name); sold[k] = (sold[k] or 0) + e.qty end end
  for _, ci in pairs(c) do
    if ci.crafted then
      for _, m in ipairs(ci.materials or {}) do
        if m.key then sold[m.key] = (sold[m.key] or 0) + ci.sold * m.qty / (ci.outputQty or 1) end
      end
    end
  end
  local stock = 0
  for k, ci in pairs(c) do
    local left = ci.bought - (sold[k] or 0)
    if left > 0 and ci.avg then stock = stock + math.floor(ci.avg * left + 0.5) end
  end
  -- Days in the range that have any trade, and the first recorded trade (for the chart's minimum).
  local active = 0
  for _, d in ipairs(days) do if d.trades > 0 then active = active + 1 end end
  local firstEver
  for _, e in ipairs(entries) do if not firstEver or e.t < firstEver then firstEver = e.t end end
  return { days = days, hours = hours, totals = t, kinds = kinds, top = top, worst = worst, stock = stock, items = list,
    activeDays = active, firstTrade = firstEver }
end

-- How a period's net profit adds up, from the report's totals and the period's expenses
-- (ns.Ledger.Expenses). gross = sales before the AH cut; trading = profit on the items sold
-- (gross - cut - what they cost); net = trading - repairs/postage/flights - deposits lost.
-- costs = everything taken off gross on the way to net.
function R.Waterfall(t, ex)
  local expenses, lost = ex and ex.total or 0, t.depositsLost or 0
  local w = { gross = t.income + t.fees, cut = t.fees, costOfSold = t.costOfSold, trading = t.profit,
    expenses = expenses, depositsLost = lost }
  w.net = t.profit - expenses - lost
  w.costs = w.gross - w.net
  return w
end

-- Gold log ------------------------------------------------------------------------------------
R.GOLD_GAP = 3600       -- at most one reading an hour per character, unless it changed by 10%
R.GOLD_MAX = 3000       -- readings kept per character

function R.RecordGold(log, who, money, now)
  if not (log and who and money) then return false end
  local list = log[who]
  if not list then list = {}; log[who] = list end
  local last = list[#list]
  if last and now - last.t < R.GOLD_GAP then
    local big = math.abs(money - last.m) > math.max(10000, last.m * 0.1)
    if not big then last.m = money; return false end -- keep the latest reading in the hour
  end
  list[#list + 1] = { t = now, m = money }
  while #list > R.GOLD_MAX do table.remove(list, 1) end
  return true
end

-- Gold at the end of each day from..to, summed over characters (who = nil) or one character.
-- A character's balance carries forward on days without a reading. Returns array of
-- { day, start, money } with money nil before the first reading.
-- step = 3600: hour buckets from the hour of `from` (default: days in local time).
function R.GoldSeries(log, who, from, to, tz, step)
  local out = {}
  if step then
    for h = math.floor(from / step) * step, to, step do out[#out + 1] = { start = h } end
  else
    for d = R.Day(from, tz), R.Day(to, tz) do out[#out + 1] = { day = d, start = d * 86400 - (tz or 0) } end
  end
  step = step or 86400
  for name, list in pairs(log or {}) do
    if not who or name == who then
      local i, last = 1, nil
      for _, row in ipairs(out) do
        local dayEnd = row.start + step
        while list[i] and list[i].t < dayEnd do last = list[i].m; i = i + 1 end
        if last then row.money = (row.money or 0) + last end
      end
    end
  end
  return out
end

return R
