-- Search results: rows for the table, the market comparison, filters that need prices, sorting,
-- and what buying a quantity of a commodity walks through. Pure.
local _, ns = ...
local R = {}
ns.Results = R

-- A stable string for an item key (the same item can come back from several searches).
function R.KeyString(k)
  if type(k) ~= "table" then return tostring(k) end
  return table.concat({ k.itemID or 0, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0 }, ":")
end

-- Percent of market (100 = at market), or nil.
function R.Pct(price, market)
  if not (price and market and market > 0) then return nil end
  return math.floor(price * 100 / market + 0.5)
end

-- Whether a row meets the query's result conditions ("only show auctions where"): price each at
-- most, % of market at most, at least this far below market, a vendor pays more, the tooltip says.
-- All must hold, or with q.any at least one. A condition that can't be checked (no market price)
-- doesn't hold. lines: the item's tooltip lines, needed only for q.tip. No conditions: true.
function R.Passes(r, q, lines)
  if not q then return true end
  local checks = {}
  local price, market = r.price, r.market
  if q.maxPrice then checks[#checks + 1] = price ~= nil and price <= q.maxPrice end
  if q.maxPct then
    local pct = r.pct or R.Pct(price, market)
    checks[#checks + 1] = pct ~= nil and pct <= q.maxPct
  end
  if q.below then checks[#checks + 1] = price ~= nil and market ~= nil and market - price >= q.below end
  if q.vendor then checks[#checks + 1] = price ~= nil and (r.vendor or 0) > price end
  if q.tip then
    local want, found = q.tip:lower(), false
    for _, l in ipairs(lines or {}) do if l:lower():find(want, 1, true) then found = true; break end end
    checks[#checks + 1] = found
  end
  if #checks == 0 then return true end
  for _, ok in ipairs(checks) do
    if q.any and ok then return true end
    if not q.any and not ok then return false end
  end
  return not q.any
end

-- rows: { {key, id, name, quality, icon, commodity, qty, price, market, vendor} }; adds pct, drops
-- repeats (first kept) and rows that fail the query's conditions (R.Passes). q may be nil.
function R.Collect(into, seen, rows, q, lines)
  for _, r in ipairs(rows) do
    local k = R.KeyString(r.key)
    if not seen[k] then
      r.pct = R.Pct(r.price, r.market)
      if R.Passes(r, q, lines) then seen[k] = true; into[#into + 1] = r end
    end
  end
  return into
end

-- Sorts in place by "name", "qty", "price" or "pct". Missing values sort last either way.
function R.Sort(rows, col, desc)
  table.sort(rows, function(a, b)
    local x, y = a[col], b[col]
    if x == nil and y == nil then return (a.name or "") < (b.name or "") end
    if x == nil then return false end
    if y == nil then return true end
    if x == y then return (a.name or "") < (b.name or "") end
    if desc then return x > y end
    return x < y
  end)
  return rows
end

-- Walks commodity tiers (cheapest first) for qty: total cost, units found, highest unit price.
function R.Walk(tiers, qty)
  local total, got, top = 0, 0, nil
  for _, t in ipairs(tiers or {}) do
    if got >= qty then break end
    local take = math.min(t.quantity, qty - got)
    total, got, top = total + take * t.unitPrice, got + take, t.unitPrice
  end
  return { total = total, got = got, enough = got >= qty, top = top }
end

return R
