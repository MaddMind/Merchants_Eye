-- Merchants you have visited: who sells what for gold, and where they stand. Saved when a
-- merchant's window opens (nothing is bought), so the Vendor Flips tab can show the profitable
-- ones in the zone you are in. Merchants are the same on every realm but differ by faction, so
-- they are kept per faction: db.merchants[faction][key] = { name, npc, zone, map, x, y, t,
-- offers = { [itemID] = { p = unit price, limited = true or nil, n = stock left when limited } } }.
-- The place is the player's own, read from the map while the window is open; any part the game
-- does not give is left out (a merchant with only a name still lists, it just has no place).
local _, ns = ...
local On = ns.Modules.On("vendor")
local MR = {}
ns.Merchants = MR

local ZONE = 3 -- Enum.UIMapType.Zone: the level of map people name a place by

-- The NPC ID in a creature's GUID ("Creature-0-server-instance-zone-npcID-spawn"), or nil.
function MR.NpcID(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

-- A merchant's key in the saved list: its NPC ID, else its name and zone.
function MR.Key(m)
  if m.npc then return tostring(m.npc) end
  return (m.name or "?") .. "@" .. tostring(m.map or m.zone or "")
end

-- Calls a game function only when it exists, and never lets an error out. Returns its first two
-- results, or nil.
local function call(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b = pcall(f, ...)
  if ok then return a, b end
  return nil
end

local function round(v) return math.floor(v * 10000 + 0.5) / 10000 end

-- A map spot (x, y from 0 to 1) as a place in the world: continent, world x, world y (yards), via
-- C_Map.GetWorldPosFromMapPos; nil where the game can't say. Merchants don't move, so it is kept.
local worldCache = {}
function MR.WorldPos(map, x, y)
  if not (map and x and y and C_Map and type(C_Map.GetWorldPosFromMapPos) == "function" and type(CreateVector2D) == "function") then return nil end
  local key = map .. ":" .. x .. ":" .. y
  local hit = worldCache[key]
  if hit then return hit[1], hit[2], hit[3] end
  local ok, cont, pos = pcall(function() return C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y)) end)
  if not (ok and cont and pos) then return nil end
  local ok2, wx, wy = pcall(function() if pos.GetXY then return pos:GetXY() end return pos.x, pos.y end)
  if not (ok2 and type(wx) == "number" and type(wy) == "number") then return nil end
  worldCache[key] = { cont, wx, wy }
  return cont, wx, wy
end

-- How far a merchant (or anything with map, x, y) is from here (MR.Where()), in yards, as the crow
-- flies. Returns yards, or nil and why: "elsewhere" (another continent) or "unknown" (no place).
function MR.Yards(here, m)
  if not (here and m) then return nil, "unknown" end
  local c1, x1, y1 = MR.WorldPos(here.map, here.x, here.y)
  local c2, x2, y2 = MR.WorldPos(m.map, m.x, m.y)
  if not (c1 and c2) then return nil, "unknown" end
  if c1 ~= c2 then return nil, "elsewhere" end
  local dx, dy = x1 - x2, y1 - y2
  return math.sqrt(dx * dx + dy * dy)
end

-- Where the player stands: { zone, map, x, y } (x and y from 0 to 1), each part only when the game
-- gives it. A cave, a building or a dungeon floor has a map of its own; the zone it is in is used
-- instead, as people name the place by that and the zone's map can take a pin.
function MR.Where()
  local out = {}
  local M = C_Map
  local map = M and call(M.GetBestMapForUnit, "player")
  local info = map and call(M.GetMapInfo, map)
  local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or ZONE
  for _ = 1, 4 do
    if not (type(info) == "table" and info.mapType and info.mapType > zoneType and info.parentMapID and info.parentMapID > 0) then break end
    local up = call(M.GetMapInfo, info.parentMapID)
    if not (type(up) == "table" and up.mapType and up.mapType >= zoneType) then break end
    map, info = info.parentMapID, up
  end
  if map then
    out.map = map
    local pos = call(M.GetPlayerMapPosition, map, "player")
    local x, y
    if type(pos) == "table" or type(pos) == "userdata" then
      local ok, px, py = pcall(function()
        if pos.GetXY then return pos:GetXY() end
        return pos.x, pos.y
      end)
      if ok then x, y = px, py end
    end
    -- 0, 0 is what the game gives when it does not know.
    if type(x) == "number" and type(y) == "number" and (x > 0 or y > 0) and x <= 1 and y <= 1 then
      out.x, out.y = round(x), round(y)
    end
  end
  out.zone = type(info) == "table" and type(info.name) == "string" and info.name ~= "" and info.name or nil
  if not out.zone then
    local z = call(GetRealZoneText) or call(GetZoneText)
    if type(z) == "string" and z ~= "" then out.zone = z end
  end
  return out
end

-- Saves a merchant into a faction's list (key -> merchant). Pure. A visit where the place could
-- not be read keeps the place saved before. Returns the key.
function MR.Save(list, m)
  local key = MR.Key(m)
  local old = list[key]
  if type(old) == "table" then
    if not m.zone and not m.map then m.zone, m.map, m.x, m.y = old.zone, old.map, old.x, old.y
    elseif not m.x and old.x and ((m.map and m.map == old.map) or (not m.map and m.zone == old.zone)) then m.x, m.y = old.x, old.y end
    m.map = m.map or (m.zone == old.zone and old.map or nil)
  end
  list[key] = m
  return key
end

-- The merchants saved for the logged-in character's faction (key -> merchant).
function MR.Faction() return ns.Faction.Current() or "Neutral" end
function MR.Known()
  local all = ns.db and ns.db.merchants
  return type(all) == "table" and type(all[MR.Faction()]) == "table" and all[MR.Faction()] or {}
end

-- Saves the open merchant with its gold offers (from Core/Integrations/VendorAdapter.lua, which
-- reads the merchant first). A merchant that sells nothing for gold is not saved.
function MR.Record()
  local db = ns.db
  if not (db and type(db.merchants) == "table" and UnitName) then return nil end
  local name = UnitName("npc")
  if type(name) ~= "string" or name == "" then return nil end
  local offers, n = {}, 0
  for id, o in pairs(ns.Vendor.Offers()) do
    offers[id] = { p = o.p, limited = o.limited, n = o.n }
    n = n + 1
  end
  if n == 0 then return nil end
  local where = MR.Where()
  local f = MR.Faction()
  db.merchants[f] = type(db.merchants[f]) == "table" and db.merchants[f] or {}
  return MR.Save(db.merchants[f], { name = name, npc = MR.NpcID(UnitGUID and call(UnitGUID, "npc")),
    zone = where.zone, map = where.map, x = where.x, y = where.y, t = time(), offers = offers })
end

local function record()
  local ok, err = pcall(MR.Record)
  if not ok then ns.Diagnostics.Record("vendor", err) end
end
On("MERCHANT_SHOW", record)
On("MERCHANT_UPDATE", record)

return MR
