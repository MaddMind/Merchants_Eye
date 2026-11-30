-- Market service: one place the UI asks for an item's price and how far to trust it.
-- Wraps Sources.Lookup with a short-lived cache and a freshness label.
local _, ns = ...
local Market = {}
ns.Market = Market

local cache, cacheAt = {}, {}
Market.CACHE_SECONDS = 30

local function settings() return ns.db and ns.db.settings.sources or nil end

-- Returns quote (with .state, the Freshness label, and .source) or nil.
-- now: unix seconds (time() in game). Cached per item for CACHE_SECONDS.
function Market.Quote(itemID, now)
  if type(itemID) ~= "number" then return nil end
  local at = cacheAt[itemID]
  if at and now - at < Market.CACHE_SECONDS then return cache[itemID] or nil end
  local q = ns.Sources.Lookup(itemID, settings(), now)
  if q then
    q.state = ns.Freshness.State({ hasPrice = true, updated = q.updated, snapshot = q.snapshot, live = q.live }, now)
  end
  cache[itemID], cacheAt[itemID] = q or false, now
  return q
end

-- The price used for selling (basis "minBuyout" or "median"), falling back to the other field.
function Market.SalePrice(q, basis)
  if not q then return nil end
  if basis == "median" then return q.median or q.minBuyout end
  return q.minBuyout or q.median
end

-- The price used for buying a reagent: lowest listing first, median as an estimate.
function Market.BuyPrice(q)
  if not q then return nil, nil end
  if q.minBuyout then return q.minBuyout, "listing" end
  if q.median then return q.median, "median" end
  return nil, nil
end

function Market.Invalidate() cache, cacheAt = {}, {} end

-- Price lookups in the shape Crafting.Evaluate takes. vendorPrice(itemID) is supplied by the
-- vendor adapter (prices the player has seen at merchants); nil when unknown.
-- Intermediates you can craft (ns.Professions.RecipeFor) are priced at their own material cost
-- when that is cheaper, two levels deep at most.
Market.CRAFT_DEPTH = 2
function Market.CraftPrices(now, basis, vendorPrice, depth)
  depth = depth or 0
  local craft
  if depth < Market.CRAFT_DEPTH and ns.Professions and ns.Professions.RecipeFor and ns.db and ns.db.settings.profit.craftIntermediates ~= false then
    local memo = {}
    craft = function(id)
      if memo[id] ~= nil then return memo[id] or nil end
      memo[id] = false -- guards against a recipe that needs its own output
      local rid = ns.Professions.RecipeFor(id)
      local model = rid and ns.Professions.Model(rid)
      local unit = model and ns.Crafting.UnitCost(model, Market.CraftPrices(now, basis, vendorPrice, depth + 1)) or nil
      memo[id] = unit or false
      return unit
    end
  end
  return {
    craft = craft,
    buy = function(id) return Market.BuyPrice(Market.Quote(id, now)) end,
    vendor = vendorPrice,
    sale = function(id) return Market.SalePrice(Market.Quote(id, now), basis) end,
    pace = function(id)
      local q = Market.Quote(id, now)
      if q and q.soldPerDay then return { perDay = q.soldPerDay, quantity = q.quantity } end
      return nil
    end,
  }
end

return Market
