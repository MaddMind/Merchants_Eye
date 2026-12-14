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
  local q = Market.WithScan(ns.Sources.Lookup(itemID, settings(), now), ns.db and ns.db.scan, itemID)
  if q then
    q.state = ns.Freshness.State({ hasPrice = true, updated = q.updated, snapshot = q.snapshot, live = q.live }, now)
  end
  cache[itemID], cacheAt[itemID] = q or false, now
  return q
end

-- The last full auction house scan this character's game saw (any addon may have run it) beats
-- a source that is not clearly newer for what is listed now: its count and lowest price replace the source's, and
-- the source's own figures stay in q.sourceQuantity / q.sourceMinBuyout. Medians, history and
-- pace stay the source's. Items the scan did not see keep the source's figures.
-- q.buyEach is what buying a few really costs each (the scan's cheapest VersionRecorder.DEPTH
-- units on average), so one cheap unit that will be gone by the time you search does not make
-- a craft look cheaper than it is. q.minBuyout stays the lowest listing: the price to undercut.
Market.SCAN_LEEWAY = 60
function Market.WithScan(q, scan, itemID)
  local seen = scan and scan.at and scan.items and scan.items[itemID]
  if not seen then return q end
  -- Only a source clearly newer than the scan keeps its own counts (its own scan of the same
  -- auctions finishes moments before Eye has read them).
  if q and q.updated and q.updated > scan.at + Market.SCAN_LEEWAY then return q end
  q = q or { source = "scan" }
  q.sourceQuantity, q.sourceMinBuyout = q.quantity, q.minBuyout
  q.quantity, q.minBuyout = seen[1], seen[2] or q.minBuyout
  q.buyEach = seen[2] and (seen[3] or seen[2]) or nil
  q.updated, q.fromScan, q.snapshot = scan.at, true, false
  return q
end

-- The price used for selling (basis "minBuyout" or "median"), falling back to the other field.
function Market.SalePrice(q, basis)
  if not q then return nil end
  if basis == "median" then return q.median or q.minBuyout end
  return q.minBuyout or q.median
end

-- The sale price every crafting view counts on: your sale-price setting (Market.SalePrice), but
-- never above what vendor flips and bag appraisal count on when today's price misleads: a spike
-- over its usual level, or a thin market, is held to the usual price (VendorDeals.SalePrice).
-- Returns price, warn ("spike" | "thin" | nil, only when it lowered the price).
function Market.CraftSale(q, basis)
  local s = Market.SalePrice(q, basis)
  if not s then return nil end
  local _, warn, usual = ns.VendorDeals.SalePrice(q)
  if warn and usual and usual > 0 and usual < s then return usual, warn end
  return s, nil
end

-- The price used for buying a reagent: what the cheapest few listings cost each, else the lowest
-- listing, median as an estimate.
function Market.BuyPrice(q)
  if not q then return nil, nil end
  if q.buyEach then return q.buyEach, "listing" end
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
    sale = function(id) return Market.CraftSale(Market.Quote(id, now), basis) end,
    pace = function(id)
      local q = Market.Quote(id, now)
      if q and q.soldPerDay then return { perDay = q.soldPerDay, quantity = q.quantity } end
      return nil
    end,
  }
end

-- The one set of recipe prices every crafting view uses (the game's profession window, its recipe
-- panel, the Professions tab and planner, the shopping list and the ledger), so they all agree:
-- your sale-price setting, and a vendor's price only for goods a merchant always stocks
-- (Vendor.Steady; a limited-stock herb is bought on the AH, as the shopping list does).
function Market.RecipePrices(now)
  local s = ns.db and ns.db.settings.profit or {}
  return Market.CraftPrices(now or time(), s.saleBasis, ns.Vendor and ns.Vendor.Steady)
end

return Market
