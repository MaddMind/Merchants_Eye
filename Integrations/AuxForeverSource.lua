-- auxForever through its public API (AuxForeverAPI, version 1): GetLatestPrice and
-- GetUsualPrice, each returning copper and an age in whole days. No quantity or pace.
local _, ns = ...

local DAY = 86400

local function api()
  local a = _G.AuxForeverAPI
  if a and a.version == 1 then return a end
  return nil
end

local Source = {
  id = "auxforever",
  label = "auxForever",
  credit = nil,
  caps = { median = true, age = true },
}

function Source.IsAvailable()
  local a = api()
  return a ~= nil and (a.IsReady == nil or a.IsReady() == true)
end

function Source.GetQuote(itemID, now)
  local a = api()
  if not a then return nil end
  local latest, age = a.GetLatestPrice(itemID)
  local usual = a.GetUsualPrice and a.GetUsualPrice(itemID) or nil
  if not latest and not usual then return nil end
  return {
    -- aux's "Value": the market price of its latest complete look at the item.
    median = latest or usual,
    median7d = usual,
    updated = (age and now) and (now - age * DAY) or nil,
  }
end

ns.Sources.Register(Source)
