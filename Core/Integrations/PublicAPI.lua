-- MerchantsEyeAPI: the public, read-only face of Merchant's Eye for other addons; Hand's part of
-- this addon reads it as ns.PublicAPI (Hand/Integrations/Eye.lua). Versioned like AHledgerAPI: a
-- caller checks MerchantsEyeAPI.VERSION and treats an unknown version as missing. VERSION changes
-- only when something a caller relies on changes; a function added later (GetModules,
-- GetVersionPrice, GetShoppingNeeds) is additive under VERSION 1, so check that it exists before
-- calling it. Everything returned is a fresh copy, so a caller can never change Eye's saved data
-- through it. Every function is safe to call before login (returns nil / {}).
local _, ns = ...
local API = { VERSION = 1 }

local function now() return time and time() or 0 end
local function db() return ns.db end

local QUOTE_FIELDS = { "minBuyout", "median", "quantity", "soldPerDay", "updated", "state", "live",
  "median7d", "median30d", "low30d", "high30d" }

-- An item's market quote from the user's ordered sources, or nil.
-- { minBuyout, median, quantity, soldPerDay, updated, state, live, source, credit } (copper), plus
-- the price history when the source has it: median7d, median30d, low30d, high30d.
function API.GetQuote(itemID)
  if not db() or type(itemID) ~= "number" then return nil end
  local q = ns.Market.Quote(itemID, now())
  if not q then return nil end
  local out = {}
  for _, k in ipairs(QUOTE_FIELDS) do out[k] = q[k] end
  local src = q.source and ns.Sources.Get(q.source)
  out.source = q.source
  out.credit = src and src.credit or nil
  return out
end

-- The price a unit sells for, on the user's chosen basis (lowest listing or median), or nil.
function API.GetSalePrice(itemID)
  if not db() then return nil end
  return ns.Market.SalePrice(ns.Market.Quote(itemID, now()), db().settings.profit.saleBasis)
end

-- Sales a day the market shows for the item, or nil when unknown.
function API.GetSoldPerDay(itemID)
  local q = API.GetQuote(itemID)
  return q and q.soldPerDay or nil
end

-- The auction house cut on a sale, in basis points (500 = 5%).
function API.GetAuctionCutBps()
  return db() and db().settings.profit.feeBps or 500
end

-- What the ledger knows about an item (nil while the Ledger module is off) (by ID, or by name for items only seen in sale mail):
-- { avgCost, bought, spent, sold, avgSale, profit, costFrom, costEach } or nil. avgCost is nil when
-- nothing was bought. costFrom: "paid" (you bought it, costEach = avgCost), "materials" (never
-- bought, made by a recipe you know: costEach is its materials' cost and profit has it taken off)
-- or nil (no cost known, profit is the net sales).
function API.GetTrades(itemID, name)
  if not (db() and db().ledger and ns.Modules.IsOn("ledger")) then return nil end
  local s = ns.Ledger.ForItem(db().ledger, itemID, name, { craftCost = ns.LedgerCraftCost.ForGame(db().ledger, now()) })
  if not s then return nil end
  return { avgCost = s.avgCost, bought = s.bought, spent = s.spent, sold = s.sold,
    avgSale = s.avgSale, profit = s.profit, costFrom = s.costFrom, costEach = s.costEach }
end

-- Average price paid per unit, or nil.
function API.GetCostBasis(itemID, name)
  local t = API.GetTrades(itemID, name)
  return t and t.avgCost or nil
end

-- Modules switched on this session: { tooltip = true, ledger = false, ... }.
function API.GetModules()
  local out = {}
  for _, def in ipairs(ns.Modules.LIST) do out[def.id] = ns.Modules.IsOn(def.id) end
  return out
end

-- The shopping list before anything owned is taken off:
-- { { recipeID, outputID, crafts, rows = { {id, need} } } } (loose items last, recipeID nil).
function API.GetShoppingList(listName)
  if not (db() and db().lists and ns.Modules.IsOn("shopping")) then return {} end
  local groups = ns.Lists.Plan(db().lists, listName or ns.Lists.DEFAULT, nil, nil, { missingOnly = false })
  local out = {}
  for _, g in ipairs(groups) do
    local grp = { recipeID = g.recipeID, outputID = g.outputID, crafts = g.crafts, rows = {} }
    for _, r in ipairs(g.rows) do grp.rows[#grp.rows + 1] = { id = r.id, need = r.need } end
    out[#out + 1] = grp
  end
  return out
end

-- What is left to buy on the shopping list, as its window shows it: what you own (bags, the bank
-- when that setting is on, purchases still in the mailbox) taken off, vendor goods left off, and
-- materials you chose to craft replaced by their own materials. { {id, qty} } in list order.
-- (Working it out drops mailbox receipts whose items have arrived or are 30 days old, as the list
-- window does; nothing a caller could see changes.)
function API.GetShoppingNeeds()
  if not (db() and db().lists and ns.Modules.IsOn("shopping") and ns.ListWindow) then return {} end
  local out = {}
  for _, it in ipairs(ns.ListWindow.Remaining()) do out[#out + 1] = { id = it.id, qty = it.qty } end
  return out
end

-- A random-stat version's lowest listed price each, from an item link: copper, when it was seen
-- (unix seconds), or nil when the link has no suffix or Eye has not seen that version listed.
function API.GetVersionPrice(link)
  if not (db() and db().versions) then return nil end
  local id, suffix = ns.Versions.FromLink(link)
  local e = id and suffix and ns.Versions.Get(db().versions, id, suffix)
  if not e then return nil end
  return e.p, e.t
end

-- Listings the last full scan saw priced under what a vendor pays (others' auctions only):
-- { at = scan time, items = { {id, units, cost, vendor, lowest, listed} } } with units and cost
-- the listings under the vendor price, vendor the copper a vendor pays for one, lowest and listed
-- the item's lowest price each and count over all its listings. nil before any scan is read.
-- Items vendors refuse (Core/Unsellable.lua) are left out; flags changes when that list does.
function API.GetBelowVendor()
  local s = db() and db().scan
  if not (s and s.at) then return nil end
  local U = ns.Unsellable
  local out = { at = s.at, flags = U and U.Version() or 0, items = {} }
  for id, u in pairs(s.under or {}) do
    local it = s.items and s.items[id]
    -- items vendors refuse drop out at once, without waiting for the next scan
    if not (U and U.Is(id)) then
      out.items[#out.items + 1] = { id = id, units = u[1], cost = u[2], vendor = u[3],
        lowest = it and it[2], listed = it and it[1] }
    end
  end
  table.sort(out.items, function(a, b) return a.id < b.id end)
  return out
end

-- Whether the sales pace backs a price (copper each) for an item, from Eye's own scans and the
-- source's medians (Core/Services/Demand.lua). Inferred, never proof of sales. nil when there is
-- nothing worth saying, else { level = "held" | "mixed" | "under" | "unsettled" or nil (stock
-- only), caution (true for "under" and "unsettled"), lines = { {text, tone} }, supply = "pile" |
-- "high" or nil }.
function API.GetDemand(itemID, price)
  if not (db() and ns.DemandRecorder and type(itemID) == "number" and type(price) == "number") then return nil end
  local a = ns.DemandRecorder.For(itemID, price, now())
  if not a then return nil end
  local lines = {}
  for i, l in ipairs(ns.Demand.Lines(a, function(c) return ns.Currency.Format(c, { compact = 100 }) end)) do
    lines[i] = { text = l.text, tone = l.tone }
  end
  return { level = a.level, caution = ns.Demand.Caution(a), lines = lines, supply = a.supply and a.supply.kind or nil }
end

-- What your own auctions of an item did over the last 90 days (nil while the Ledger module is
-- off, or with nothing): { sold, soldEach (median copper each), returned, askedEach (median
-- asked of the returned ones, when Merchant's Hand posted them), asked, text }.
function API.GetOwnAuctions(itemID, name)
  if not (db() and ns.DemandRecorder and ns.Modules.IsOn("ledger")) then return nil end
  local o = ns.DemandRecorder.Own(itemID, name, now())
  if not o then return nil end
  return { sold = o.sold, soldEach = o.soldEach, returned = o.returned, askedEach = o.askedEach, asked = o.asked,
    text = ns.Demand.OwnText(o, function(c) return ns.Currency.Format(c, { compact = 100 }) end) }
end

function API.GetVersion() return ns.version end

MerchantsEyeAPI = API
ns.PublicAPI = API
return API
