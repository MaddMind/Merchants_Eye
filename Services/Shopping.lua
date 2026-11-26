-- Shopping quantities. Pure: no WoW globals.
-- Merges several recipes into one material list, subtracts owned stock once per material,
-- and separates vendor goods.
local _, ns = ...
local Shopping = {}
ns.Shopping = Shopping

local ceil, max = math.ceil, math.max

-- Crafts needed to make at least `wanted` items when each craft makes `perCraft`.
function Shopping.CraftsFor(wanted, perCraft)
  perCraft = perCraft or 1
  if perCraft < 1 or wanted <= 0 then return 0 end
  return ceil(wanted / perCraft)
end

-- entries: array of { crafts, reagents = { {id, qty} } }   (qty per craft)
-- owned:   map id -> count available (bags, optionally bank)
-- vendor:  map id -> true for goods sold by a vendor
-- opts:    { missingOnly = true, excludeVendor = false }
-- Returns rows sorted by id for stability: { id, need, owned, buy, vendor }, and totals.
function Shopping.Plan(entries, owned, vendor, opts)
  owned, vendor, opts = owned or {}, vendor or {}, opts or {}
  local missingOnly = opts.missingOnly ~= false
  local need, order = {}, {}
  for _, e in ipairs(entries) do
    local crafts = e.crafts or 0
    for _, r in ipairs(e.reagents or {}) do
      if need[r.id] == nil then need[r.id] = 0; order[#order + 1] = r.id end
      need[r.id] = need[r.id] + r.qty * crafts
    end
  end
  table.sort(order)
  local rows = {}
  for _, id in ipairs(order) do
    local isVendor = vendor[id] == true
    if not (opts.excludeVendor and isVendor) and need[id] > 0 then
      local have = owned[id] or 0
      local buy = missingOnly and max(0, need[id] - have) or need[id]
      rows[#rows + 1] = { id = id, need = need[id], owned = have, buy = buy, vendor = isVendor }
    end
  end
  return rows
end

-- Rows to buy (buy > 0), split into auction and vendor lists.
function Shopping.Split(rows)
  local ah, vend = {}, {}
  for _, row in ipairs(rows) do
    if row.buy > 0 then
      if row.vendor then vend[#vend + 1] = row else ah[#ah + 1] = row end
    end
  end
  return ah, vend
end

return Shopping
