-- Merchant's Eye, when it is installed: prices, sales pace, your cost and the AH cut, through its
-- public MerchantsEyeAPI (version 1 only; another version is treated as missing). Nothing here
-- reads Eye's saved data. Every function returns nil when Eye is not there.
local _, ns = ...
local Eye = {}
ns.Eye = Eye

local function api()
  local a = _G.MerchantsEyeAPI
  if type(a) == "table" and a.VERSION == 1 then return a end
end

local function call(name, ...)
  local a = api()
  if not (a and type(a[name]) == "function") then return nil end
  local ok, v = pcall(a[name], ...)
  if ok then return v end
  ns.RecordError("MerchantsEyeAPI." .. name, v)
end

function Eye.Available() return api() ~= nil end
function Eye.Quote(id) return call("GetQuote", id) end
function Eye.SoldPerDay(id) return call("GetSoldPerDay", id) end
function Eye.CostBasis(id, name) return call("GetCostBasis", id, name) end
function Eye.CutBps() return call("GetAuctionCutBps") end
function Eye.ShoppingList(name) return call("GetShoppingList", name) or {} end

return Eye
