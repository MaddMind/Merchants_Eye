-- The trade ledger: every purchase and sale Merchant's Eye has seen, and what each item made.
-- Pure: works on the saved table it is handed (MerchantsEyeDB.ledger).
--
-- An entry is { t, kind = "buy"|"sell", src = "vendor"|"ah", id, name, qty, total, fee, deposit }.
-- total is what changed hands before any cut (copper); fee is the auction house cut on a sale.
-- deposit on a sale is the deposit the sale mail paid BACK (so never a cost of the sale).
-- Items are grouped by name, because auction house sale mails name the item but carry no ID.
-- Auctions that came back unsold are kept apart in ledger.failed, as { t, reason = "expired" |
-- "cancelled", id, name, qty, deposit, depositExact }, so nothing that sums trades counts them as
-- money. deposit there is the deposit LOST (expired or cancelled auctions keep it); depositExact
-- when Merchant's Hand posted it, otherwise worked out from the vendor price (Core/Deposit.lua).
-- Entries, failed auctions and expenses recorded since 2026-12-14 carry who: the character
-- ("Name Surname-Realm", Core/Faction.lua Who) whose trade it was. Older ones have none.
local _, ns = ...
local L = {}
ns.Ledger = L

L.MAX_ENTRIES = 5000
L.SEEN_DAYS = 31
L.SAME_MAIL_SECONDS = 2 * 3600

function L.New(t)
  t = type(t) == "table" and t or {}
  t.entries = type(t.entries) == "table" and t.entries or {}
  t.seen = type(t.seen) == "table" and t.seen or {}
  t.failed = type(t.failed) == "table" and t.failed or {}
  t.expenses = type(t.expenses) == "table" and t.expenses or {}
  return t
end

-- Money that leaves without buying an item: { t, kind = "repair" | "postage" | "flight", total }.
L.EXPENSE_KINDS = { "repair", "postage", "flight" }
L.EXPENSE_TEXT = { repair = "Repairs", postage = "Postage", flight = "Flights" }
function L.AddExpense(ledger, x)
  if not (x and L.EXPENSE_TEXT[x.kind] and x.total and x.total > 0) then return nil end
  ledger.expenses = ledger.expenses or {}
  local list = ledger.expenses
  list[#list + 1] = x
  while #list > L.MAX_ENTRIES do table.remove(list, 1) end
  return x
end

-- Expenses between from and to (either may be nil): totals per kind, and .total.
function L.Expenses(ledger, from, to)
  local out = { total = 0 }
  for _, k in ipairs(L.EXPENSE_KINDS) do out[k] = 0 end
  for _, x in ipairs(ledger.expenses or {}) do
    if (not from or x.t >= from) and (not to or x.t <= to) then
      out[x.kind] = (out[x.kind] or 0) + x.total; out.total = out.total + x.total
    end
  end
  return out
end

-- Item names, lowercased (grouping ignores case); remembered, as the same few hundred names are
-- lowercased again on every pass over the ledger.
local lower = {}
local function key(name)
  if not name then return nil end
  local k = lower[name]
  if not k then k = name:lower(); lower[name] = k end
  return k
end

-- One character's part of the ledger, to hand to anything that reads a ledger (Summary,
-- Report.Build, Expenses, History, Failed, CSV). who nil: the whole ledger, unchanged.
-- .all is the whole ledger: an item's cost stays what you paid on any character, since items
-- move between characters by mail (an alt buys, the main sells).
function L.View(ledger, who)
  if not who then return ledger end
  local function pick(list)
    local out = {}
    for _, x in ipairs(list or {}) do if x.who == who then out[#out + 1] = x end end
    return out
  end
  return { entries = pick(ledger.entries), failed = pick(ledger.failed), expenses = pick(ledger.expenses),
    seen = ledger.seen, who = who, all = ledger }
end

-- Every buy and sale on every character, for working out what an item cost you.
function L.CostEntries(ledger) return ledger and (ledger.all or ledger).entries or {} end

-- How many recorded trades, returned auctions and expenses carry no character (from before
-- trades were tied to one). They count under All characters only.
function L.Untagged(ledger)
  local n = 0
  for _, list in ipairs({ ledger and ledger.entries, ledger and ledger.failed, ledger and ledger.expenses }) do
    for _, x in ipairs(list or {}) do if not x.who then n = n + 1 end end
  end
  return n
end

function L.Add(ledger, e)
  if not (e and e.name and e.qty and e.qty > 0 and e.total and e.total >= 0) then return nil end
  e.fee, e.deposit = e.fee or 0, e.deposit or 0
  local list = ledger.entries
  list[#list + 1] = e
  while #list > L.MAX_ENTRIES do table.remove(list, 1) end
  return e
end

-- Empties the ledger. Mail already read stays marked as read, so auction house mail still in the
-- mailbox is not counted again (it belongs to the old data). Returns how many entries went.
function L.Reset(ledger)
  local n = #ledger.entries + #(ledger.failed or {}) + #(ledger.expenses or {})
  ledger.entries, ledger.failed, ledger.expenses = {}, {}, {}
  return n
end

-- An auction that came back: expired or cancelled.
function L.AddFailed(ledger, f)
  if not (f and f.name and (f.reason == "expired" or f.reason == "cancelled")) then return nil end
  f.qty = (f.qty and f.qty > 0) and f.qty or 1
  ledger.failed = ledger.failed or {}
  local list = ledger.failed
  list[#list + 1] = f
  while #list > L.MAX_ENTRIES do table.remove(list, 1) end
  return f
end

-- Failed auctions since `since`, newest first.
function L.Failed(ledger, since)
  local out = {}
  for _, f in ipairs(ledger.failed or {}) do if not since or f.t >= since then out[#out + 1] = f end end
  table.sort(out, function(a, b) return a.t > b.t end)
  return out
end

-- How often your auctions sell: AH sales against auctions that came back, counted per mail.
-- Returns sold, failed, rate (0-1, nil with nothing to go on).
function L.SaleRate(sold, failed)
  local n = (sold or 0) + (failed or 0)
  return sold or 0, failed or 0, n > 0 and (sold or 0) / n or nil
end

-- Mail invoices have no stable ID, so one is remembered by what it says plus roughly when it
-- arrived (now minus the days it has been waiting). nth says which copy this is among identical
-- invoices in the mailbox right now (1 when it is the only one), so two real sales of the same
-- item at the same price an hour apart are both counted. Returns true the first time it is seen.
function L.FirstSight(ledger, base, receivedAt, now, nth)
  local seen = ledger.seen
  for k, times in pairs(seen) do
    for i = #times, 1, -1 do
      if now - times[i] > L.SEEN_DAYS * 86400 then table.remove(times, i) end
    end
    if #times == 0 then seen[k] = nil end
  end
  local times = seen[base]
  if times then
    local matches = 0
    for _, at in ipairs(times) do
      if math.abs(at - receivedAt) < L.SAME_MAIL_SECONDS then matches = matches + 1 end
    end
    if matches >= (nth or 1) then return false end
  else
    times = {}; seen[base] = times
  end
  times[#times + 1] = receivedAt
  return true
end

-- The other player's name is left out: the game often hands it over blank ("") the first time
-- the mailbox lists a fresh invoice and fills it in a moment later, and a key with the name in
-- it then counted the same sale twice.
function L.InvoiceBase(kind, name, amount, count)
  return table.concat({ kind or "?", key(name) or "?", tostring(amount or 0), tostring(count or 1) }, "|")
end

-- Ledgers recorded before invoices were keyed without the other player's name (to 2026-12-10)
-- hold some AH trades twice: once from a read with the name still blank, once with it filled
-- in. Rekeys the remembered invoices and drops the second copy of each such trade. A blank and
-- a named read of the same mail are worked out moments apart, so only a blank read within
-- REPAIR_SECONDS of a named one counts as a copy. Runs once per ledger. Returns trades removed.
L.REPAIR_SECONDS = 300
function L.RepairInvoices(ledger)
  if ledger.invoiceKeys == 2 then return 0 end
  local groups = {}
  for k, times in pairs(ledger.seen or {}) do
    local kind, item, player, amount, count = k:match("^(%a+)|(.*)|([^|]*)|(%d+)|(%d+)$")
    if (kind == "buyer" or kind == "seller") and type(times) == "table" then
      local base = table.concat({ kind, item, amount, count }, "|")
      local g = groups[base] or { kind = kind, item = item, amount = tonumber(amount), count = tonumber(count), named = {}, blank = {} }
      groups[base] = g
      local into = (player == "" or player == "?") and g.blank or g.named
      for _, t in ipairs(times) do into[#into + 1] = t end
      ledger.seen[k] = nil
    end
  end
  local removed = 0
  for base, g in pairs(groups) do
    local times, used = {}, {}
    for _, t in ipairs(g.named) do times[#times + 1] = t end
    for _, b in ipairs(g.blank) do
      local twin
      for i, t in ipairs(g.named) do
        if not used[i] and math.abs(t - b) <= L.REPAIR_SECONDS then twin = i; break end
      end
      if twin then
        used[twin] = true
        -- drop one of the two entries this mail made, only when both are there
        local kind = g.kind == "buyer" and "buy" or "sell"
        local hits = {}
        for i, e in ipairs(ledger.entries) do
          if e.src == "ah" and e.kind == kind and key(e.name) == g.item and e.total == g.amount and e.qty == g.count
            and (math.abs(e.t - b) <= L.REPAIR_SECONDS or math.abs(e.t - g.named[twin]) <= L.REPAIR_SECONDS) then
            hits[#hits + 1] = i
          end
        end
        if #hits >= 2 then table.remove(ledger.entries, hits[#hits]); removed = removed + 1 end
      else
        times[#times + 1] = b
      end
    end
    if #times > 0 then
      local into = ledger.seen[base] or {}
      for _, t in ipairs(times) do into[#into + 1] = t end
      ledger.seen[base] = into
    end
  end
  ledger.invoiceKeys = 2
  return removed
end

-- A sold item you never bought may be one you crafted: opts.craftCost(id, name) -> unitCost,
-- detail (from LedgerCraftCost, handed in so this file stays pure) gives its cost from the
-- materials. Sets costFrom = "materials", costEach, materials, outputQty on s; nil leaves it alone.
-- Only for an item never bought at any time (an item you bought is never costed from materials,
-- the same rule as Report).
local function fromMaterials(s, craftCost)
  if not (craftCost and s.sold > 0 and not s.costKnown) then return end
  local unit, detail = craftCost(s.id, s.name)
  if not unit then return end
  s.costFrom, s.costEach = "materials", unit
  s.materials, s.outputQty = detail and detail.materials or nil, detail and detail.outputQty or nil
  s.profit = s.revenue - s.fees - unit * s.sold
end

-- When each item was last sold (vendor or AH), by item ID: { [id] = unix time }.
function L.LastSold(ledger)
  local out = {}
  for _, e in ipairs(ledger and ledger.entries or {}) do
    if e.kind == "sell" and e.id and (not out[e.id] or e.t > out[e.id]) then out[e.id] = e.t end
  end
  return out
end

-- Per-item totals since `since` (unix seconds, optional). Returns an array sorted by last trade,
-- newest first, of { name, id, bought, spent, sold, revenue, fees, deposits (paid back on sales),
-- depositsLost (on auctions that came back), last, avgCost,
-- avgSale, profit, costKnown, costFrom, costEach, ahSales, failed, expired, cancelled, saleRate }.
-- bought and spent are this period's buys; sold, revenue and fees this period's sales.
-- profit is net sales minus the cost of what was sold. That cost is the item's average price
-- paid over ALL your buys of it (avgCost), as the Summary tab's report counts it: an item bought
-- last week and sold today cost what you paid for it, even in a Today view. costKnown is true
-- when you ever bought the item (costFrom "paid", costEach = avgCost). An item never bought but
-- made by a recipe you know (opts.craftCost) is costed from its materials: costKnown false,
-- costFrom "materials", costEach the cost per item, materials the detail. Otherwise (farmed,
-- looted, unknown recipe) costFrom is nil and profit is the net sales. On one character's view
-- (L.View) the cost is still over every character's buys.
function L.Summary(ledger, since, opts)
  local by, order = {}, {}
  local paid = {} -- every buy, any time: key -> { bought, spent }
  local function new(name, id)
    return { name = name, id = id, bought = 0, spent = 0, sold = 0, revenue = 0, fees = 0, deposits = 0, depositsLost = 0, last = 0,
      ahSales = 0, failed = 0, expired = 0, cancelled = 0 }
  end
  for _, e in ipairs(L.CostEntries(ledger)) do
    local k = key(e.name)
    if e.kind == "buy" and k then
      local p = paid[k] or { bought = 0, spent = 0 }
      paid[k] = p
      p.bought, p.spent = p.bought + e.qty, p.spent + e.total
    end
  end
  for _, e in ipairs(ledger.entries) do
    local k = key(e.name)
    if not since or e.t >= since then
      local s = by[k]
      if not s then s = new(e.name); by[k] = s; order[#order + 1] = s end
      s.id = s.id or e.id
      if e.kind == "buy" then s.bought, s.spent = s.bought + e.qty, s.spent + e.total
      elseif e.kind == "sell" then
        s.sold, s.revenue, s.fees, s.deposits = s.sold + e.qty, s.revenue + e.total, s.fees + e.fee, s.deposits + (e.deposit or 0)
        if e.src == "ah" then s.ahSales = s.ahSales + 1 end
      end
      if e.t > s.last then s.last = e.t end
    end
  end
  for _, f in ipairs(ledger.failed or {}) do
    if not since or f.t >= since then
      local k = key(f.name)
      local s = by[k]
      if not s then s = new(f.name, f.id); by[k] = s; order[#order + 1] = s end
      s.failed = s.failed + 1
      s[f.reason] = (s[f.reason] or 0) + 1
      s.depositsLost = s.depositsLost + (f.deposit or 0)
      if f.t > s.last then s.last = f.t end
    end
  end
  local craftCost = opts and opts.craftCost
  for _, s in ipairs(order) do
    local p = paid[key(s.name)]
    s.costKnown = p ~= nil and p.bought > 0
    s.avgCost = s.costKnown and math.floor(p.spent / p.bought + 0.5) or nil
    s.avgSale = s.sold > 0 and math.floor(s.revenue / s.sold + 0.5) or nil
    if s.costKnown then s.costFrom, s.costEach = "paid", s.avgCost end
    local _, _, rate = L.SaleRate(s.ahSales, s.failed)
    s.saleRate = rate
    if s.sold > 0 then
      s.profit = s.revenue - s.fees - (s.costKnown and math.floor(p.spent / p.bought * s.sold + 0.5) or 0)
    end
    fromMaterials(s, craftCost)
  end
  table.sort(order, function(a, b) if a.last ~= b.last then return a.last > b.last end return a.name < b.name end)
  return order
end

-- One item's totals (by id or name), or nil when the ledger has nothing on it. opts as Summary;
-- only this item is costed from materials (a tooltip should not price the whole ledger).
-- Callers ask once per item (each tooltip, each Sell tab row, each of your auctions), and the
-- ledger holds up to MAX_ENTRIES trades, so only this item's names are summed: the names whose
-- trades carry this id or name, then every trade, return and all-time buy under those names.
-- Summary groups by name, so its figures for them are the same as over the whole ledger.
function L.ForItem(ledger, id, name, opts)
  local k = key(name)
  local names = {}
  local function mark(list)
    for _, x in ipairs(list or {}) do
      local xk = key(x.name)
      if xk and (xk == k or (id and x.id == id)) then names[xk] = true end
    end
  end
  mark(ledger.entries); mark(ledger.failed)
  if not next(names) then return nil end
  local function pick(list)
    local out = {}
    for _, x in ipairs(list or {}) do
      local xk = key(x.name)
      if xk and names[xk] then out[#out + 1] = x end
    end
    return out
  end
  local mine = { entries = pick(ledger.entries), failed = pick(ledger.failed), all = { entries = pick(L.CostEntries(ledger)) } }
  for _, s in ipairs(L.Summary(mine)) do
    if (id and s.id == id) or (k and key(s.name) == k) then
      if opts and opts.craftCost then fromMaterials(s, function(sid, sname) return opts.craftCost(sid or id, sname) end) end
      return s
    end
  end
  return nil
end

-- Totals over a summary: spent, earned (sales less cuts), profit (summed item profits; a crafted
-- item's profit already has its materials taken off, see Summary).
function L.Totals(summary)
  local t = { spent = 0, earned = 0, profit = 0 }
  for _, s in ipairs(summary) do
    t.spent = t.spent + s.spent
    t.earned = t.earned + s.revenue - s.fees
    t.profit = t.profit + (s.profit or 0)
  end
  return t
end

-- Entries newest first since `since`, at most `limit`.
function L.History(ledger, since, limit)
  local out = {}
  for _, e in ipairs(ledger.entries) do
    if not since or e.t >= since then out[#out + 1] = e end
  end
  table.sort(out, function(a, b) return a.t > b.t end)
  if limit then for i = #out, limit + 1, -1 do out[i] = nil end end
  return out
end

-- The ledger as CSV text (a spreadsheet's import format) from `since` on (nil = all): trades,
-- auctions that came back, and expenses, oldest first. Money columns are copper. fmt(t) -> the
-- date text (default ISO "YYYY-MM-DD HH:MM" in local time). character is empty for rows from
-- before trades were tied to a character.
L.CSV_HEADER = "date,type,where,item,item_id,qty,total_copper,ah_cut_copper,deposit_copper,character"
local function csvField(v)
  v = v == nil and "" or tostring(v)
  if v:find('[,"\r\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
  return v
end
function L.CSV(ledger, since, fmt)
  fmt = fmt or function(t) return date and date("%Y-%m-%d %H:%M", t) or tostring(t) end
  local rows = {}
  local function add(t, ...) rows[#rows + 1] = { t = t, cells = { fmt(t), ... } } end
  for _, e in ipairs(ledger and ledger.entries or {}) do
    if not since or e.t >= since then
      add(e.t, e.kind, e.src == "ah" and "auction house" or "vendor", e.name, e.id, e.qty, e.total, e.fee or 0, e.deposit or 0, e.who)
    end
  end
  for _, f in ipairs(ledger and ledger.failed or {}) do
    if not since or f.t >= since then add(f.t, f.reason, "auction house", f.name, f.id, f.qty, 0, 0, f.deposit or 0, f.who) end
  end
  for _, x in ipairs(ledger and ledger.expenses or {}) do
    if not since or x.t >= since then add(x.t, x.kind, "", L.EXPENSE_TEXT[x.kind] or x.kind, "", "", x.total, 0, 0, x.who) end
  end
  table.sort(rows, function(a, b) return a.t < b.t end)
  local out = { L.CSV_HEADER }
  for _, r in ipairs(rows) do
    local cells = {}
    for i = 1, 10 do cells[i] = csvField(r.cells[i]) end
    out[#out + 1] = table.concat(cells, ",")
  end
  return table.concat(out, "\n"), #rows
end

return L
