-- Quantity-aware purchase cost. Pure: no WoW globals.
-- Walks live auction tiers from cheapest up until the needed quantity is covered.
local _, ns = ...
local Depth = {}
ns.Depth = Depth

local floor, min = math.floor, math.min

-- tiers: array of { unitPrice, quantity } in any order (commodity search results).
-- need:  units wanted.
-- Returns { total, bought, need, sufficient, effectiveUnit, steps = { {unitPrice, take} } }.
-- When listings run out, total covers only what is listed and sufficient is false.
function Depth.Walk(tiers, need)
  local sorted = {}
  for i, t in ipairs(tiers) do sorted[i] = t end
  table.sort(sorted, function(a, b) return a.unitPrice < b.unitPrice end)
  local total, bought, steps = 0, 0, {}
  for _, t in ipairs(sorted) do
    if bought >= need then break end
    local take = min(t.quantity, need - bought)
    if take > 0 then
      total = total + take * t.unitPrice
      bought = bought + take
      steps[#steps + 1] = { unitPrice = t.unitPrice, take = take }
    end
  end
  return {
    total = total,
    bought = bought,
    need = need,
    sufficient = bought >= need,
    effectiveUnit = bought > 0 and floor(total / bought + 0.5) or nil,
    steps = steps,
  }
end

return Depth
