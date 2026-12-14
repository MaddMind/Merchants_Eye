-- Profession trainers you have visited: what each teaches, for how much and at what skill. Saved
-- when a trainer's window opens (nothing is trained), per faction like merchants:
--   db.trainers[faction][key] = { name, npc, zone, map, x, y, t, prof,
--     teaches = { [lower-case name] = { name, cost, skill, level } } }
-- Fees on WoW: Forever are read from the trainer itself, so they are always this game's own.
-- The pure functions work on the table they are handed; Record reads the open trainer.
local _, ns = ...
local On = ns.Modules.On("professions")
local TR = {}
ns.Trainers = TR

-- A trainer's list for one faction (key -> trainer).
function TR.Known(db, faction)
  local all = type(db) == "table" and db.trainers
  return type(all) == "table" and type(all[faction]) == "table" and all[faction] or {}
end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

-- How near a place is to where = { zone, map, x, y }: 0 on the same map (plus the distance), 1 in
-- the same zone, 2 elsewhere. Lower is nearer.
local function nearness(t, where)
  if not where then return 2 end
  if where.map and t.map == where.map then return (where.x and t.x) and dist(where, t) or 0.5 end
  if where.zone and t.zone == where.zone then return 1 end
  return 2
end
TR.Nearness = nearness

-- What learning a service costs: the cheapest fee seen at any trainer of the profession, with the
-- skill it needs and the trainer; among trainers asking the same, the one nearest `where` (optional).
-- nil when no visited trainer lists it.
function TR.Fee(trainers, prof, name, where)
  if type(name) ~= "string" then return nil end
  local key, best, bestNear = name:lower(), nil, nil
  for _, t in pairs(trainers or {}) do
    local s = type(t) == "table" and t.prof == prof and type(t.teaches) == "table" and t.teaches[key]
    if s then
      local n = nearness(t, where)
      if not best or (s.cost or 0) < (best.cost or 0) or ((s.cost or 0) == (best.cost or 0) and n < bestNear) then
        best, bestNear = { cost = s.cost, skill = s.skill, level = s.level, trainer = t }, n
      end
    end
  end
  return best
end

-- The skill a recipe needs before a trainer will teach it, as any trainer you visited (on any
-- faction) listed it; nil when none did.
function TR.Requires(db, prof, name)
  if type(name) ~= "string" or type(db) ~= "table" or type(db.trainers) ~= "table" then return nil end
  local key, best = name:lower(), nil
  for _, list in pairs(db.trainers) do
    for _, t in pairs(type(list) == "table" and list or {}) do
      local s = type(t) == "table" and t.prof == prof and type(t.teaches) == "table" and t.teaches[key]
      local need = type(s) == "table" and tonumber(s.skill)
      if need and need > 0 and (not best or need > best) then best = need end
    end
  end
  return best
end

-- A profession's trainers (every profession's with prof nil), nearest first: on your map by
-- distance, then the rest of your zone, then the rest by zone name. where = { zone, map, x, y }.
-- Each row: { trainer, here (same map or zone), d (map distance when both are known) }.
function TR.Nearest(trainers, prof, where)
  local out = {}
  where = where or {}
  for _, t in pairs(trainers or {}) do
    if type(t) == "table" and (not prof or t.prof == prof) then
      local here = (where.map and t.map == where.map) or (where.zone and t.zone == where.zone) or false
      local d = here and where.x and t.x and where.map == t.map and dist(where, t) or nil
      out[#out + 1] = { trainer = t, here = here, d = d }
    end
  end
  table.sort(out, function(a, b)
    if a.here ~= b.here then return a.here end
    if a.d and b.d and a.d ~= b.d then return a.d < b.d end
    if (a.d ~= nil) ~= (b.d ~= nil) then return a.d ~= nil end
    local za, zb = a.trainer.zone or "~", b.trainer.zone or "~"
    if za ~= zb then return za < zb end
    return (a.trainer.name or "") < (b.trainer.name or "")
  end)
  return out
end

-- Calls a game function only when it exists, never letting an error out; its first results.
local function call(f, ...)
  if type(f) ~= "function" then return nil end
  local r = { pcall(f, ...) }
  if not r[1] then return nil end
  return unpack(r, 2)
end

-- The profession the open trainer teaches: the skill its services need, else a profession named
-- in the trainer's title line, else nil (a class or weapon trainer).
local function trainerProfession(n)
  for i = 1, n do
    local skill = call(GetTrainerServiceSkillReq, i)
    if type(skill) == "string" and ns.ProfessionInfo.Get(skill) then return skill end
  end
  for i = 1, n do
    local name = call(GetTrainerServiceInfo, i)
    if type(name) == "string" then
      for _, p in ipairs(ns.ProfessionInfo.LIST) do
        if name:find(p.name, 1, true) then return p.name end
      end
    end
  end
  return nil
end

-- Saves the open trainer. Returns its key, or nil when it is no profession trainer.
function TR.Record()
  local db = ns.db
  if not (db and type(GetNumTrainerServices) == "function" and UnitName) then return nil end
  if type(IsTradeskillTrainer) == "function" and not call(IsTradeskillTrainer) then return nil end
  local n = call(GetNumTrainerServices) or 0
  local prof = trainerProfession(n)
  if not prof then return nil end
  local teaches = {}
  for i = 1, n do
    local name, _, kind = call(GetTrainerServiceInfo, i)
    if type(name) == "string" and name ~= "" and kind ~= "header" then
      local _, rank = call(GetTrainerServiceSkillReq, i)
      teaches[name:lower()] = { name = name, cost = call(GetTrainerServiceCost, i) or 0, skill = tonumber(rank),
        level = tonumber(call(GetTrainerServiceLevelReq, i)) }
    end
  end
  local npcName = UnitName("npc")
  if type(npcName) ~= "string" or npcName == "" then return nil end
  local MR = ns.Merchants
  local where = MR.Where()
  local f = ns.Faction.Current() or "Neutral"
  db.trainers = type(db.trainers) == "table" and db.trainers or {}
  db.trainers[f] = type(db.trainers[f]) == "table" and db.trainers[f] or {}
  local t = { name = npcName, npc = MR.NpcID(UnitGUID and call(UnitGUID, "npc")), prof = prof,
    zone = where.zone, map = where.map, x = where.x, y = where.y, t = time(), teaches = teaches }
  local key = TR.Save(db.trainers[f], t)
  -- What the trainer says a recipe needs corrects the recipe book's learn levels.
  if ns.RecipeBook and ns.RecipeBook.Invalidate then ns.RecipeBook.Invalidate() end
  return key
end

-- Saves a trainer into a faction's list (pure). The trainer window's filter may hide some
-- services (those already learned, say), so what was seen before and is not listed now is kept.
function TR.Save(list, t)
  local old = list[ns.Merchants.Key(t)]
  if type(old) == "table" and type(old.teaches) == "table" then
    for k, s in pairs(old.teaches) do if t.teaches[k] == nil then t.teaches[k] = s end end
  end
  return ns.Merchants.Save(list, t)
end

local function record()
  local ok, err = pcall(TR.Record)
  if not ok then ns.Diagnostics.Record("trainer", err) end
end
On("TRAINER_SHOW", record)
On("TRAINER_UPDATE", record)

return TR
