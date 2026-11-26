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

-- rows: { {key, id, name, quality, icon, commodity, qty, price, market} }; adds pct, drops repeats
-- (first kept) and rows over the query's price or market cap. q may be nil.
function R.Collect(into, seen, rows, q)
  for _, r in ipairs(rows) do
    local k = R.KeyString(r.key)
    if not seen[k] then
      r.pct = R.Pct(r.price, r.market)
      local ok = true
      if q and q.maxPrice and not (r.price and r.price <= q.maxPrice) then ok = false end
      if q and q.maxPct and not (r.pct and r.pct <= q.maxPct) then ok = false end
      if ok then seen[k] = true; into[#into + 1] = r end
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
