-- A stand-in for TradeSkillMaster's price function, so addons that ask TSM for prices get Eye's
-- prices while TSM is off.
--
-- Some addons read auction prices only through TSM_API.GetCustomPriceValue(source, "i:<id>").
-- OneForAll is one example: it asks "DBMinBuyout", then "DBMarket" (OneForAll SkillUp.lua).
-- While TradeSkillMaster is not installed or is switched off, Eye defines a small TSM_API that
-- answers those calls with what buying a few costs each (the cheapest 10 units on average, so a
-- single cheap unit does not make a skill-up look cheaper than it is) from the last full auction house scan Eye
-- read for this realm and faction (db.scan, Core/Integrations/VersionRecorder.lua). Those are Eye's
-- own readings of the auction house, never another source's prices, so no provider's terms apply.
--
-- Never touches the real TSM: nothing is defined when TradeSkillMaster can load, or when TSM_API
-- already exists. Off with Settings > "Answer TSM price requests with Eye's prices" (after /reload).
-- The saved setting keeps its first name, compatibility.oneForAllPrices, so nobody's choice is lost.
local _, ns = ...
local T = {}
ns.TSMStandIn = T

T.MAX_AGE = 3 * 24 * 3600 -- an older scan is not handed out; OneForAll, for one, uses a 3-day limit too
-- The TSM price sources answered. Everything else (region sale rates, history) gets nil, as TSM
-- gives for an item it has no data on. TSM ignores the case of a source name, and callers rely on
-- it (Syndicator, behind Baganator's bag search, asks "dbmarket" and "dbrecent"), so keys are lower case.
T.SOURCES = { dbminbuyout = true, dbmarket = true, dbrecent = true }

-- "i:2589", "i:2589::...", "2589", 2589 or an item link -> 2589
function T.ItemID(item)
  if type(item) == "number" then return item end
  if type(item) ~= "string" then return nil end
  local id = item:match("^i:(%d+)") or item:match("^(%d+)$") or item:match("item:(%d+)")
  return id and tonumber(id) or nil
end

-- Pure: the price for one call, from a scan table { at, items = { [id] = { listed, lowestEach, buyEach } } }.
function T.Price(source, item, scan, now)
  if type(source) ~= "string" or not T.SOURCES[source:lower()] then return nil end
  local id = T.ItemID(item)
  if not (id and type(scan) == "table" and scan.at and type(scan.items) == "table") then return nil end
  if now and now - scan.at > T.MAX_AGE then return nil end
  local seen = scan.items[id]
  local p = type(seen) == "table" and seen[2] and (seen[3] or seen[2]) or nil
  return type(p) == "number" and p > 0 and p or nil
end

-- True when the real TradeSkillMaster is installed and enabled for this character.
function T.RealTSM()
  if rawget(_G, "TSM_API") ~= nil then return true end
  local A = rawget(_G, "C_AddOns")
  local info = A and A.GetAddOnInfo
  if not info then return false end
  local ok, name, _, _, loadable, reason = pcall(info, "TradeSkillMaster")
  if not ok or not name then return false end
  if reason == "MISSING" or reason == "DISABLED" then return false end
  return loadable and true or false
end

function T.IsActive()
  local api = rawget(_G, "TSM_API")
  return type(api) == "table" and rawget(api, "_standIn") == ns.title
end

function T.Install()
  local s = ns.db and ns.db.settings and ns.db.settings.compatibility
  if not (s and s.oneForAllPrices) or T.RealTSM() then return false end
  local api = {
    _standIn = ns.title, -- so anyone looking can tell this is not TradeSkillMaster
    GetCustomPriceValue = function(source, item)
      return T.Price(source, item, ns.db and ns.db.scan, time())
    end,
    ToItemString = function(item)
      local id = T.ItemID(item)
      return id and ("i:" .. id) or nil
    end,
  }
  _G.TSM_API = api
  return true
end

if ns.On then
  -- At login: saved settings are loaded by then, and callers such as OneForAll look TSM_API up on every call.
  ns.On("PLAYER_LOGIN", function() T.Install() end)
end
