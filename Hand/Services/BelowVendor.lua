-- Below vendor: auction listings priced under what a vendor pays for them. The vendor price is a
-- fixed floor that no seller can move, so buying these and selling them to a vendor makes the
-- difference for certain (unlike "below market", which a few odd listings can skew).
-- Pure helpers for the Below Vendor tab: the rows from the last full scan, and what is under
-- vendor price in a live search. Prices are copper.
local _, ns = ...
local BV = {}
ns.BelowVendor = BV

-- Rows from Eye's scan data (PublicAPI.GetBelowVendor): one per item with
-- { id, units, cost, vendor, value (what a vendor pays for them all), profit, pct (profit per
--   copper spent, 0.25 = 25%), lowest, listed }. Items with nothing to gain are left out.
function BV.Rows(data)
  local rows = {}
  for _, it in ipairs(data and data.items or {}) do
    local units, cost, vendor = it.units or 0, it.cost or 0, it.vendor or 0
    local value = vendor * units
    if units > 0 and value > cost then
      rows[#rows + 1] = { id = it.id, units = units, cost = cost, vendor = vendor, value = value,
        profit = value - cost, pct = cost > 0 and (value - cost) / cost or 0, lowest = it.lowest, listed = it.listed }
    end
  end
  return rows
end

-- What is under vendor price in live listings. tiers: cheapest first { {unitPrice, quantity} }
-- (others' only). Returns { units, cost, profit, cheapest } for the listings a vendor pays more
-- for; cheapest = the lowest price each (any, under vendor or not), nil when nothing is listed.
function BV.Live(tiers, vendor)
  local r = { units = 0, cost = 0, profit = 0 }
  for _, t in ipairs(tiers or {}) do
    local each, qty = t.unitPrice, t.quantity or 0
    if each and qty > 0 then
      if not r.cheapest or each < r.cheapest then r.cheapest = each end
      if vendor and each < vendor then
        r.units, r.cost = r.units + qty, r.cost + each * qty
      end
    end
  end
  r.profit = r.units * (vendor or 0) - r.cost
  return r
end

-- Totals for the summary: items, units, cost to buy them all and the profit from vendoring them.
function BV.Summary(rows)
  local s = { items = #rows, units = 0, cost = 0, profit = 0 }
  for _, r in ipairs(rows or {}) do
    s.units, s.cost, s.profit = s.units + r.units, s.cost + r.cost, s.profit + r.profit
  end
  return s
end

-- Sort keys for the list's columns.
BV.KEYS = {
  name = function(r) return (r.name or ""):lower() end,
  units = function(r) return r.units end,
  lowest = function(r) return r.lowest or 0 end,
  vendor = function(r) return r.vendor end,
  cost = function(r) return r.cost end,
  profit = function(r) return r.profit end,
  pct = function(r) return r.pct end,
}

function BV.Sort(rows, col, desc)
  local key = BV.KEYS[col] or BV.KEYS.profit
  table.sort(rows, function(a, b)
    local x, y = key(a), key(b)
    if x ~= y then if desc then return x > y end return x < y end
    return a.id < b.id
  end)
  return rows
end

return BV
