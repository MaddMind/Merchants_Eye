-- What Hand reads from Merchant's Eye's side of the addon: prices, sales pace, your cost and the
-- AH cut. Calls ns.PublicAPI (the same functions MerchantsEyeAPI offers other addons) directly,
-- so Hand never reads Eye's saved data. A failing call is recorded and returns nil.
-- Your cost is nil while the Ledger is switched off; the shopping list is empty while it is off.
local _, ns = ...
local Eye = {}
ns.Eye = Eye

local function call(name, ...)
  local ok, v = pcall(ns.PublicAPI[name], ...)
  if ok then return v end
  ns.Diagnostics.Record("Eye." .. name, v)
end

-- Whether Eye's shopping list is there to search (its module is on).
function Eye.Available() return ns.Modules.IsOn("shopping") end
function Eye.Quote(id) return call("GetQuote", id) end
function Eye.SoldPerDay(id) return call("GetSoldPerDay", id) end
function Eye.CostBasis(id, name) return call("GetCostBasis", id, name) end
function Eye.CutBps() return call("GetAuctionCutBps") end
function Eye.ShoppingList(name) return call("GetShoppingList", name) or {} end
function Eye.ShoppingNeeds() return call("GetShoppingNeeds") or {} end
-- Does the sales pace back this price? (PublicAPI.GetDemand), and your own auctions of it.
function Eye.Demand(id, price) return call("GetDemand", id, price) end
function Eye.OwnAuctions(id, name) return call("GetOwnAuctions", id, name) end
-- A post Hand made, so Eye can say later what your returned auctions had asked.
function Eye.RecordPost(id, each, qty)
  local ok, err = pcall(function() if ns.DemandRecorder then ns.DemandRecorder.Posted(id, each, qty) end end)
  if not ok then ns.Diagnostics.Record("Eye.RecordPost", err) end
end
-- What the last full scan saw under vendor price (see PublicAPI.GetBelowVendor), or nil.
function Eye.BelowVendor() return call("GetBelowVendor") end

return Eye
