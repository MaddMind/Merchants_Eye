-- Recipe economics from a recipe model and price lookups. Pure: no WoW globals.
--
-- model: { recipeID, outputItemID, outputMin, outputMax, reagents = { {id, qty} }, unsupported }
--   unsupported is a reason string when the recipe needs something we cannot price
--   (a currency, an unresolved optional choice), else nil.
-- prices: {
--   buy(itemID)    -> unit copper, how ("listing" | "median") or nil
--   vendor(itemID) -> unit copper a vendor sells it for, or nil
--   sale(itemID)   -> unit copper the output sells for, or nil (and "spike" | "thin" when held down)
--   pace(itemID)   -> { perDay, quantity } or nil
--   craft(itemID)  -> unit copper to craft it yourself (a recipe you know), or nil (optional)
-- }
-- opts: { feeBps }
local _, ns = ...
local Crafting = {}
ns.Crafting = Crafting

-- Cost of one reagent unit: the cheapest of the AH, a vendor, and crafting it yourself (when you
-- know a recipe for it). how: "listing" | "median" | "vendor" | "craft".
function Crafting.ReagentPrice(prices, itemID)
  local best, how = prices.buy(itemID)
  local vend = prices.vendor and prices.vendor(itemID) or nil
  if vend and (not best or vend <= best) then best, how = vend, "vendor" end
  local craft = prices.craft and prices.craft(itemID) or nil
  if craft and (not best or craft < best) then best, how = craft, "craft" end
  return best, how
end

-- Cost of one unit of a recipe's output from its materials, or nil when any is unpriced.
function Crafting.UnitCost(model, prices)
  if not model or model.unsupported or not model.reagents then return nil end
  local total = 0
  for _, r in ipairs(model.reagents) do
    local unit = Crafting.ReagentPrice(prices, r.id)
    if not unit then return nil end
    total = total + unit * r.qty
  end
  return math.floor(total / math.max(1, model.outputMin or 1) + 0.5)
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
  local unitSale, saleWarn = prices.sale(model.outputItemID)
  local res = ns.Profit.Compute({
    reagents = reagents, outputQty = outputQty,
    unitSale = unitSale, feeBps = opts.feeBps,
  })
  res.saleWarn = saleWarn -- "spike" | "thin": the sale price was held to the usual price (Market.CraftSale)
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

-- Craft or buy for a (scaled) result: the finished item's buy price (per unit) against what the
-- materials cost. Returns nil without both, else { buyTotal, craftTotal, saving, cheaper }
-- where saving > 0 means crafting saves that much.
function Crafting.CraftOrBuy(res, buyUnit)
  if not (res and res.materialCost and buyUnit and buyUnit > 0) then return nil end
  local items = res.items or res.outputQty or 1
  local buyTotal = buyUnit * items
  local saving = buyTotal - res.materialCost
  return { buyTotal = buyTotal, craftTotal = res.materialCost, saving = saving,
    cheaper = saving > 0 and "craft" or (saving < 0 and "buy" or "same") }
end

-- Skill-up chance from the recipe's difficulty colour (Enum.TradeskillRelativeDifficulty:
-- 0 optimal/orange, 1 medium/yellow, 2 easy/green, 3 trivial/gray). Returns text, tone or nil.
local SKILL = {
  [0] = { "Skill-up every craft (orange)", "good" },
  [1] = { "Skill-up likely (yellow)", "good" },
  [2] = { "Skill-up sometimes (green)", "warn" },
  [3] = { "No skill-ups (gray)", "missing" },
}
function Crafting.SkillUp(difficulty)
  local s = SKILL[difficulty]
  if s then return s[1], s[2] end
  return nil
end

-- How many crafts the owned materials cover. owned: itemID -> count. nil without reagents.
function Crafting.CanMake(reagents, owned)
  local n
  for _, r in ipairs(reagents or {}) do
    if r.qty and r.qty > 0 then
      local k = math.floor((owned[r.id] or 0) / r.qty)
      if not n or k < n then n = k end
    end
  end
  return n
end

-- Where "can make" counts materials from (the Profession window setting profit.canMakeFrom):
-- "bags" this character's bags, "bank" its bags and bank, "alts" also the bags, bank and mail of
-- your other characters on this realm and faction (as last seen).
Crafting.MAKE_FROM = { "bags", "bank", "alts" }
local function makeFrom() local p = ns.db and ns.db.settings.profit; return p and p.canMakeFrom or "alts" end

-- How many of item `id` count towards crafting. cache: optional table reused for one redraw.
function Crafting.Have(id, from, cache)
  if cache and cache[id] then return cache[id] end
  from = from or makeFrom()
  local count = C_Item and C_Item.GetItemCount or GetItemCount
  local n = count and count(id, from ~= "bags") or 0
  local market = from == "alts" and ns.db and ns.db.holdings and ns.Faction.CurrentKey()
  if market then -- only alts whose materials can reach this auction house's market
    local me = ns.Faction.Who()
    for who, c in pairs(ns.db.holdings) do
      if who ~= me and ns.Faction.Of(who, c) == market then
        for _, place in ipairs({ "bags", "bank", "mail" }) do n = n + (c[place] and c[place][id] or 0) end
      end
    end
  end
  if cache then cache[id] = n end
  return n
end

-- How many crafts the materials you have cover (see Crafting.Have). nil without reagents.
function Crafting.CanMakeNow(reagents, from, cache)
  local have = {}
  for _, r in ipairs(reagents or {}) do have[r.id] = Crafting.Have(r.id, from, cache) end
  return Crafting.CanMake(reagents, have)
end

return Crafting
