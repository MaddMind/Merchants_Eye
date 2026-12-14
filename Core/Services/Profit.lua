-- Crafting profitability. Pure: no WoW globals. Integer copper throughout.
--
--   Material cost     = sum of reagent unit cost x quantity
--   Expected revenue  = unit sale price x output quantity
--   Auction fee       = floor(revenue x feeBps / 10000)
--   Net revenue       = revenue - fee
--   Net profit        = net revenue - material cost
--   Return (ROI)      = net profit / material cost x 100   (nil when cost is 0)
--   Profit margin     = net profit / revenue x 100         (nil when revenue is 0)
--
-- Owned materials are costed at replacement price (economic cost). OutOfPocket gives the
-- separate cash figure for what must still be bought.
local _, ns = ...
local Profit = {}
ns.Profit = Profit

local floor, max = math.floor, math.max

Profit.DEFAULT_FEE_BPS = 500 -- 5% AH commission; unverified on Forever, see discovery D6

-- The AH's cut of a sale and what is left: fee, net. Every view takes its cut through here.
function Profit.Cut(revenue, feeBps)
  local fee = floor(revenue * (feeBps or Profit.DEFAULT_FEE_BPS) / 10000)
  return fee, revenue - fee
end

-- The AH cut setting (basis points, 500 = 5%), from Eye's Profit math settings.
function Profit.FeeBps()
  local p = ns.db and ns.db.settings and ns.db.settings.profit
  return p and tonumber(p.feeBps) or Profit.DEFAULT_FEE_BPS
end

-- reagents: array of { id, qty, unitCost (copper or nil), vendor (bool) }
-- returns { cost, auctionCost, vendorCost, missing = {ids}, complete }
function Profit.MaterialCost(reagents)
  local total, ah, vendor, missing = 0, 0, 0, {}
  for _, r in ipairs(reagents) do
    if r.unitCost == nil then
      missing[#missing + 1] = r.id
    else
      local line = r.unitCost * r.qty
      total = total + line
      if r.vendor then vendor = vendor + line else ah = ah + line end
    end
  end
  return { cost = total, auctionCost = ah, vendorCost = vendor, missing = missing, complete = #missing == 0 }
end

-- args: { reagents, outputQty (default 1), unitSale (copper or nil), feeBps (default 500) }
-- Returns a result table. status: "ok", "no_sale_price" or "missing_materials".
-- Monetary fields are nil when they cannot be known; partial material cost is still reported.
function Profit.Compute(args)
  local outputQty = args.outputQty or 1
  local feeBps = args.feeBps or Profit.DEFAULT_FEE_BPS
  local mats = Profit.MaterialCost(args.reagents or {})
  local res = {
    materialCost = mats.complete and mats.cost or nil,
    partialMaterialCost = mats.cost,
    auctionMaterials = mats.auctionCost,
    vendorMaterials = mats.vendorCost,
    missing = mats.missing,
    outputQty = outputQty,
  }
  if args.unitSale == nil then
    res.status = "no_sale_price"
    return res
  end
  local revenue = args.unitSale * outputQty
  local fee, net = Profit.Cut(revenue, feeBps)
  res.revenue, res.fee, res.netRevenue = revenue, fee, net
  if not mats.complete then
    res.status = "missing_materials"
    return res
  end
  res.netProfit = res.netRevenue - mats.cost
  res.roi = mats.cost > 0 and (res.netProfit / mats.cost * 100) or nil
  res.margin = revenue > 0 and (res.netProfit / revenue * 100) or nil
  res.status = "ok"
  return res
end

-- Cash still needed: only the units not already owned. reagents as above plus owned (count).
-- Returns copper, or nil if a reagent that must be bought has no price.
function Profit.OutOfPocket(reagents)
  local total = 0
  for _, r in ipairs(reagents) do
    local buy = max(0, r.qty - (r.owned or 0))
    if buy > 0 then
      if r.unitCost == nil then return nil end
      total = total + r.unitCost * buy
    end
  end
  return total
end

return Profit
