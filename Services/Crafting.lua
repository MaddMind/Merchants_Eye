-- Recipe economics from a recipe model and price lookups. Pure: no WoW globals.
--
-- model: { recipeID, outputItemID, outputMin, outputMax, reagents = { {id, qty} }, unsupported }
--   unsupported is a reason string when the recipe needs something we cannot price
--   (a currency, an unresolved optional choice), else nil.
-- prices: {
--   buy(itemID)    -> unit copper, how ("listing" | "median") or nil
--   vendor(itemID) -> unit copper a vendor sells it for, or nil
--   sale(itemID)   -> unit copper the output sells for, or nil
--   pace(itemID)   -> { perDay, quantity } or nil
-- }
-- opts: { feeBps }
local _, ns = ...
local Crafting = {}
ns.Crafting = Crafting

-- Cost of one reagent unit: a vendor price wins when there is no AH price or it is cheaper.
function Crafting.ReagentPrice(prices, itemID)
  local ah, how = prices.buy(itemID)
  local vend = prices.vendor and prices.vendor(itemID) or nil
  if vend and (not ah or vend <= ah) then return vend, "vendor" end
  return ah, how
end

function Crafting.Evaluate(model, prices, opts)
  opts = opts or {}
  if not model or not model.outputItemID then
    return { status = "no_output" }
  end
  if model.unsupported then
    return { status = "unsupported", reason = model.unsupported }
  end
  local reagents, estimated = {}, false
  for _, r in ipairs(model.reagents or {}) do
    local unit, how = Crafting.ReagentPrice(prices, r.id)
    if how == "median" then estimated = true end
    reagents[#reagents + 1] = { id = r.id, qty = r.qty, unitCost = unit, vendor = how == "vendor", how = how }
  end
  -- Variable yields are costed at the guaranteed (minimum) quantity.
  local outputQty = model.outputMin or 1
  local res = ns.Profit.Compute({
    reagents = reagents, outputQty = outputQty,
    unitSale = prices.sale(model.outputItemID), feeBps = opts.feeBps,
  })
  res.reagents = reagents
  res.estimated = estimated
  res.variableYield = (model.outputMax or outputQty) > outputQty
  res.pace = prices.pace and prices.pace(model.outputItemID) or nil
  return res
end

-- The same result for n crafts: money totals multiply, ratios (ROI, margin) stay the same.
-- sellDays estimates how long the market takes to absorb that many items at its current pace.
function Crafting.Scale(res, n)
  n = math.max(1, math.floor(n or 1))
  local out = {}
  for k, v in pairs(res) do out[k] = v end
  for _, k in ipairs({ "materialCost", "partialMaterialCost", "auctionMaterials", "vendorMaterials",
    "revenue", "fee", "netRevenue", "netProfit" }) do
    if res[k] then out[k] = res[k] * n end
  end
  out.crafts = n
  out.items = (res.outputQty or 1) * n
  if res.pace and res.pace.perDay and res.pace.perDay > 0 then
    out.sellDays = out.items / res.pace.perDay
  end
  return out
end

return Crafting
