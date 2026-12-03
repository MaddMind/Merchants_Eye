-- ForeverDB as an optional source of merchants you have not visited yet. ForeverDB is a separate,
-- LoadOnDemand data addon (about 12 MB, global ForeverDB, plain tables, no API). Merchant's Eye
-- never depends on it and never loads it at login: it is loaded the first time the Vendor Flips
-- tab opens, and only when the game lists it as installed and switched on. Nothing of its data is
-- saved or copied; it is read when the tab draws.
--
-- Tables read: vend[itemID] = { npcID, ... }; vp[npcID][itemID] = { price, stack };
-- vendx[npcID][itemID] = { p = price, s = stack }; npc[npcID] = { name, ... }; nfac[npcID] =
-- "A" | "H" | "AH" (friendly to); spm["c"..npcID] = { [uiMapID] = { x, y, ... } } (0-1000);
-- spw["c"..npcID] = { { continentID, worldX, worldY, ... } }; umap[uiMapID] = { name, ... }.
-- ForeverDB has no stock data, so its offers are never "limited".
local _, ns = ...
local FM = {}
ns.ForeverMerchants = FM

FM.ADDON = "ForeverDB"
FM.SOURCE = "foreverdb"

-- Unit price for an item at an NPC from ForeverDB's own prices, or nil.
local function listed(D, npc, item)
  local vp = type(D.vp) == "table" and D.vp[npc]
  local e = type(vp) == "table" and vp[item]
  if type(e) == "table" and tonumber(e[1]) and e[1] > 0 then return math.ceil(e[1] / math.max(1, tonumber(e[2]) or 1)) end
  local vx = type(D.vendx) == "table" and D.vendx[npc]
  e = type(vx) == "table" and vx[item]
  if type(e) == "table" and tonumber(e.p) and e.p > 0 then return math.ceil(e.p / math.max(1, tonumber(e.s) or 1)) end
  return nil
end

-- Where an NPC stands: uiMapID, x, y (0-1), or nil. A map spot in the zone `here` first, else the
-- lowest-numbered map with a spot, else the first world spot the game can turn into a map spot.
function FM.Place(D, npc, opts)
  local key = "c" .. tostring(npc)
  local spm = type(D.spm) == "table" and D.spm[key]
  if type(spm) == "table" then
    local here = opts.here and opts.here.map
    local map = here and type(spm[here]) == "table" and spm[here][2] and here or nil
    if not map then
      for m, pts in pairs(spm) do
        if type(m) == "number" and type(pts) == "table" and tonumber(pts[1]) and tonumber(pts[2]) and (not map or m < map) then map = m end
      end
    end
    if map then return map, spm[map][1] / 1000, spm[map][2] / 1000 end
  end
  local spw = type(D.spw) == "table" and D.spw[key]
  if type(spw) == "table" and opts.worldToMap then
    for _, g in ipairs(spw) do
      if type(g) == "table" and tonumber(g[1]) and tonumber(g[2]) and tonumber(g[3]) then
        local map, x, y = opts.worldToMap(g[1], g[2], g[3])
        if map then return map, x, y end
      end
    end
  end
  return nil
end

-- ForeverDB's merchants friendly to `faction` that sell something with a known price, shaped
-- like the saved ones (Eye/Vendor/Merchants.lua) and keyed the same way (NPC ID): key ->
-- { name, npc, zone, map, x, y, offers = { [itemID] = { p, src = "foreverdb" } } } (no t: not
-- visited). Pure. opts: faction ("Alliance" | "Horde"), price(itemID) -> a unit price recorded at
-- any merchant (used when ForeverDB has none; an item with neither is left out), here = { map },
-- mapName(uiMapID) -> name, worldToMap(continentID, x, y) -> uiMapID, x, y.
function FM.Merchants(D, opts)
  opts = opts or {}
  local out = {}
  local letter = ({ Alliance = "A", Horde = "H" })[opts.faction or ""]
  if not (type(D) == "table" and letter) then return out end
  local names, nfac, umap = type(D.npc) == "table" and D.npc or {}, type(D.nfac) == "table" and D.nfac or {}, type(D.umap) == "table" and D.umap or {}
  local fallback = {}
  local function add(npc, item)
    if type(npc) ~= "number" or type(item) ~= "number" then return end
    local f = nfac[npc]
    if not (type(f) == "string" and f:find(letter, 1, true)) then return end
    local unit = listed(D, npc, item)
    if not unit then
      if fallback[item] == nil then fallback[item] = opts.price and opts.price(item) or false end
      unit = fallback[item] or nil
    end
    if not unit then return end
    local key = tostring(npc)
    local m = out[key]
    if not m then
      local n = names[npc]
      local map, x, y = FM.Place(D, npc, opts)
      local zone = map and ((opts.mapName and opts.mapName(map)) or (type(umap[map]) == "table" and umap[map][1])) or nil
      m = { name = type(n) == "table" and type(n[1]) == "string" and n[1] or ("NPC " .. npc), npc = npc,
        zone = type(zone) == "string" and zone or nil, map = map, x = x, y = y, offers = {}, src = FM.SOURCE }
      out[key] = m
    end
    m.offers[item] = { p = unit, src = FM.SOURCE }
  end
  for item, list in pairs(type(D.vend) == "table" and D.vend or {}) do
    if type(list) == "table" then for _, npc in ipairs(list) do add(npc, item) end end
  end
  for _, t in ipairs({ D.vp, D.vendx }) do
    for npc, items in pairs(type(t) == "table" and t or {}) do
      if type(items) == "table" then for item in pairs(items) do add(npc, item) end end
    end
  end
  return out
end

-- The merchants you visited with ForeverDB's added. Pure. A visited merchant matches ForeverDB's
-- by NPC ID, else (no ID saved) by name in the same zone; what you recorded there wins item by
-- item, ForeverDB's other items stay (marked as its), and its place fills in one you lack.
function FM.Merge(visited, fdb)
  local out = {}
  for k, m in pairs(fdb or {}) do out[k] = m end
  for k, m in pairs(visited or {}) do
    if type(m) == "table" then
      local fkey = m.npc and fdb and fdb[tostring(m.npc)] and tostring(m.npc) or nil
      if not fkey and not m.npc then
        for fk, f in pairs(fdb or {}) do
          if f.name == m.name and ns.VendorFlips.InZone(f, m) then fkey = fk; break end
        end
      end
      if fkey then
        local base, merged = fdb[fkey], {}
        for f, v in pairs(m) do merged[f] = v end
        merged.offers = {}
        for id, o in pairs(base.offers) do merged.offers[id] = o end
        for id, o in pairs(type(m.offers) == "table" and m.offers or {}) do merged.offers[id] = o end
        if not merged.map and not merged.zone then merged.zone, merged.map, merged.x, merged.y = base.zone, base.map, base.x, base.y end
        merged.npc = merged.npc or base.npc
        out[fkey] = nil
        out[k] = merged
      else
        out[k] = m
      end
    end
  end
  return out
end

-- In the game ---------------------------------------------------------------------------------

local tried, failed -- a load was attempted this session; why it did not work

-- "loaded", "available" (installed and switched on, not loaded yet), "disabled", "failed" or
-- "missing".
-- "companion": the ForeverDB installed is ForeverDB.net's Companion addon (same folder name), which
-- keeps its data to itself (only ForeverDB_Companion, without vendor lists, is shared).
function FM.Status()
  if type(_G.ForeverDB) == "table" and type(_G.ForeverDB.vend) == "table" then return "loaded" end
  if type(_G.ForeverDB_Companion) == "table" then return "companion" end
  if failed then return "failed" end
  local A = C_AddOns or {}
  if type(A.DoesAddOnExist) == "function" then
    local ok, yes = pcall(A.DoesAddOnExist, FM.ADDON)
    if ok and not yes then return "missing" end
  end
  local info = A.GetAddOnInfo or GetAddOnInfo
  if type(info) ~= "function" then return "missing" end
  local ok, name, _, _, _, reason = pcall(info, FM.ADDON)
  if not ok or not name or reason == "MISSING" then return "missing" end
  if reason == "DISABLED" then return "disabled" end
  if type(A.GetAddOnEnableState) == "function" then
    local ok2, s = pcall(A.GetAddOnEnableState, FM.ADDON, UnitName and UnitName("player") or nil)
    if ok2 and s == 0 then return "disabled" end
  end
  return "available"
end

-- Loads ForeverDB once, when it is installed and switched on. Returns its table or nil.
function FM.Load()
  if FM.Status() == "loaded" then return _G.ForeverDB end
  if tried or FM.Status() ~= "available" then return nil end
  tried = true
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if type(load) ~= "function" then failed = "no LoadAddOn"; return nil end
  local ok, loaded, why = pcall(load, FM.ADDON)
  if ok and loaded and type(_G.ForeverDB) == "table" and type(_G.ForeverDB.vend) == "table" then return _G.ForeverDB end
  failed = tostring(ok and (why or "not loaded") or loaded)
  return nil
end

-- ForeverDB's table when it has been loaded (by us or another addon), else nil. Never loads it.
function FM.Data()
  local D = _G.ForeverDB
  return type(D) == "table" and type(D.vend) == "table" and D or nil
end

-- A world position as a map spot, where the game can do that (C_Map.GetMapPosFromWorldPos).
function FM.WorldToMap(continent, wx, wy)
  if not (C_Map and type(C_Map.GetMapPosFromWorldPos) == "function" and type(CreateVector2D) == "function") then return nil end
  local ok, map, pos = pcall(function() return C_Map.GetMapPosFromWorldPos(continent, CreateVector2D(wx, wy)) end)
  if not (ok and map and pos) then return nil end
  local ok2, x, y = pcall(function() if pos.GetXY then return pos:GetXY() end return pos.x, pos.y end)
  if ok2 and type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
    return map, x, y
  end
  return nil
end

-- The map's name from the game, or nil.
function FM.MapName(map)
  if not (C_Map and type(C_Map.GetMapInfo) == "function") then return nil end
  local ok, info = pcall(C_Map.GetMapInfo, map)
  return ok and type(info) == "table" and info.name or nil
end

return FM
