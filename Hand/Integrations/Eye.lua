-- What Hand reads from Merchant's Eye's side of the addon: prices, sales pace, your cost and the
-- AH cut. Calls ns.PublicAPI (the same functions MerchantsEyeAPI offers other addons) directly,
-- so Hand never reads Eye's saved data. A failing call is recorded and returns nil.
-- Your cost is nil while the Ledger is switched off; the shopping list is empty while it is off.
local _, ns = ...
local Eye = {}
ns.Eye = Eye

local function call(name, ...)
  local f = ns.PublicAPI and ns.PublicAPI[name]
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f, ...)
  if ok then return v end
  ns.RecordError("Eye." .. name, v)
end

-- Whether Eye's shopping list is there to search (its module is on).
function Eye.Available() return ns.Modules.IsOn("shopping") end
function Eye.Quote(id) return call("GetQuote", id) end
function Eye.SoldPerDay(id) return call("GetSoldPerDay", id) end
function Eye.CostBasis(id, name) return call("GetCostBasis", id, name) end
function Eye.CutBps() return call("GetAuctionCutBps") end
function Eye.ShoppingList(name) return call("GetShoppingList", name) or {} end

return Eye
