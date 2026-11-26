-- AHledger through its public, read-only API (AHledgerAPI, API.VERSION 1, AHledger 0.14.3+).
-- Terms: show AHledgerAPI.CREDIT wherever these prices appear (ahledger.com/developers).
-- Nothing here reads AHledgerDB or any other internal table.
local _, ns = ...

local SUPPORTED_API = 1

local function api()
  local a = _G.AHledgerAPI
  if a and a.VERSION == SUPPORTED_API then return a end
  return nil
end

local Source = {
  id = "ahledger",
  label = "AHledger",
  credit = "Prices from AHledger (ahledger.com)",
  caps = { median = true, minBuyout = true, quantity = true, history = true, pace = true, age = true },
}

function Source.IsAvailable()
  return api() ~= nil and type(api().GetMarket) == "function" and api().GetMarket() ~= nil
end

function Source.GetQuote(itemID)
  local a = api()
  if not a then return nil end
  local p = a.GetPrice(itemID)
  if not p then return nil end
  return {
    median = p.median, minBuyout = p.minBuyout, quantity = p.quantity,
    median7d = p.median7d, median30d = p.median30d, low30d = p.low30d, high30d = p.high30d,
    soldPerDay = p.soldPerDay, updated = p.updated, snapshot = p.snapshot == true,
    market = p.market, marketLabel = a.GetMarketLabel and a.GetMarketLabel(p.market) or nil,
  }
end

-- Extras the rest of the addon may use when AHledger is present.
Source.Extra = {
  -- The credit text AHledger itself publishes, if it changed from ours.
  Credit = function() local a = api(); return a and a.CREDIT or Source.credit end,
  IsScannerOnly = function() local a = api(); return a and a.IsScannerOnly and a.IsScannerOnly() or false end,
  IsTooltipOn = function() local a = api(); return a and a.IsTooltipOn and a.IsTooltipOn() or false end,
  RequestScannerOnly = function(addonName, cb)
    local a = api()
    if not (a and a.RequestScannerOnly) then return "invalid" end
    return a.RequestScannerOnly(addonName, cb)
  end,
  Version = function() local a = api(); return a and a.GetAddonVersion and a.GetAddonVersion() or nil end,
  TableInfo = function() local a = api(); return a and a.GetTableInfo and a.GetTableInfo() or nil end,
}

ns.Sources.Register(Source)
