-- Every recipe of every profession, as one plain model, from what is to hand:
--   1. OneForAll's public API (OneForAll_API v1, when that addon is on): WoW: Forever's recipes
--      from the game client's own data, with the skill thresholds of each colour. Read at run time
--      only, as OneForAll's terms ask; nothing of it is saved or copied into Eye's files.
--   2. What Eye saw in your own profession windows (db.recipes): the recipes the game lists there,
--      learned or not, with their materials. Used for recipes the first source lacks, and on its own
--      when OneForAll is off (then thresholds are unknown and only the game's colours are shown).
-- A recipe: { spellID, prof, name, itemID (made; nil for most enchants), count, quality, category,
--   learnedAt, learnedAtEstimated, yellow, green, grey, reagents = { { id, qty, name } },
--   recipeItemID (the pattern that teaches it), knownFromStart, from = "oneforall" | "seen" }.
local _, ns = ...
local RB = {}
ns.RecipeBook = RB

local cache -- prof -> { list, bySpell }; built once a session per profession, dropped by Invalidate
local index -- bySpell, byRecipeItem, byOutput, byName (all professions); built on first use

local function ofa()
  local api = rawget(_G, "OneForAll_API")
  if type(api) == "table" and type(api.version) == "number" and api.version >= 1 and type(api.GetRecipes) == "function" then
    return api
  end
  return nil
end
RB.HasOneForAll = function() return ofa() ~= nil end

local function num(v) return type(v) == "number" and v or nil end

-- OneForAll's recipe table in Eye's shape (kept apart so a change on their side breaks one place).
function RB.FromOneForAll(prof, t)
  if type(t) ~= "table" or not num(t.spellID) then return nil end
  local reagents = {}
  for _, r in ipairs(type(t.reagents) == "table" and t.reagents or {}) do
    if num(r.itemID) and num(r.count) then reagents[#reagents + 1] = { id = r.itemID, qty = r.count, name = r.name } end
  end
  return { spellID = t.spellID, prof = t.profession or prof, name = t.name, itemID = num(t.itemID), count = num(t.count) or 1,
    quality = num(t.quality), category = t.category, learnedAt = num(t.learnedAt), learnedAtEstimated = t.learnedAtEstimated == true,
    yellow = num(t.yellow), green = num(t.green), grey = num(t.grey), reagents = reagents,
    recipeItemID = num(t.recipeItemID), recipeItemName = t.recipeItemName, knownFromStart = t.knownFromStart == true,
    from = "oneforall" }
end

-- A recipe saved from the game's profession window, in Eye's shape.
function RB.FromSeen(spellID, s)
  if type(s) ~= "table" or type(s.p) ~= "string" then return nil end
  local reagents = {}
  for _, r in ipairs(type(s.r) == "table" and s.r or {}) do
    if num(r[1]) and num(r[2]) then reagents[#reagents + 1] = { id = r[1], qty = r[2] } end
  end
  return { spellID = spellID, prof = s.p, name = s.n, itemID = num(s.o), count = num(s.c) or 1, category = s.g,
    reagents = reagents, from = "seen" }
end

-- Saves a recipe the game's profession window showed. r: { spellID, prof, name, itemID, count,
-- category, reagents = { { id, qty } } }. Pure apart from the table it is handed (db.recipes).
function RB.Remember(store, r)
  if not (type(store) == "table" and r and num(r.spellID) and type(r.prof) == "string") then return end
  local list = {}
  for _, x in ipairs(r.reagents or {}) do if num(x.id) and num(x.qty) then list[#list + 1] = { x.id, x.qty } end end
  store[r.spellID] = { p = r.prof, n = r.name, o = r.itemID, c = r.count, g = r.category, r = list }
end

local function build(prof)
  local list, bySpell = {}, {}
  local api = ofa()
  if api then
    local ok, rows = pcall(api.GetRecipes, prof)
    if ok and type(rows) == "table" then
      for _, t in ipairs(rows) do
        local r = RB.FromOneForAll(prof, t)
        if r and not bySpell[r.spellID] then bySpell[r.spellID] = r; list[#list + 1] = r end
      end
    end
  end
  for spellID, s in pairs(ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}) do
    if type(s) == "table" and s.p == prof then
      local had = bySpell[spellID]
      if had then
        -- The game's own materials win where they differ: they are what this client crafts with.
        local seen = RB.FromSeen(spellID, s)
        if seen and #seen.reagents > 0 then had.reagents = seen.reagents end
      else
        local r = RB.FromSeen(spellID, s)
        if r then bySpell[spellID] = r; list[#list + 1] = r end
      end
    end
  end
  table.sort(list, function(a, b)
    local la, lb = a.learnedAt or 1e9, b.learnedAt or 1e9
    if la ~= lb then return la < lb end
    return (a.name or "") < (b.name or "")
  end)
  return { list = list, bySpell = bySpell }
end

-- The professions there are recipes for: OneForAll's list, else the ones seen in the game.
function RB.Professions()
  local out, seen = {}, {}
  local api = ofa()
  if api and type(api.GetProfessions) == "function" then
    local ok, names = pcall(api.GetProfessions)
    for _, n in ipairs(ok and type(names) == "table" and names or {}) do
      if type(n) == "string" and not seen[n] then seen[n] = true; out[#out + 1] = n end
    end
  end
  for _, s in pairs(ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}) do
    if type(s) == "table" and type(s.p) == "string" and not seen[s.p] then seen[s.p] = true; out[#out + 1] = s.p end
  end
  return out
end

-- A profession's recipes, lowest learn level first. The same table each call until Invalidate:
-- read it, do not change it.
function RB.Recipes(prof)
  cache = cache or {}
  if not cache[prof] then cache[prof] = build(prof) end
  return cache[prof].list
end

local function buildIndex()
  index = { bySpell = {}, byRecipeItem = {}, byOutput = {}, byName = {} }
  for _, prof in ipairs(RB.Professions()) do
    index.byName[prof] = {}
    for _, r in ipairs(RB.Recipes(prof)) do
      index.bySpell[r.spellID] = r
      if r.recipeItemID then index.byRecipeItem[r.recipeItemID] = r end
      if r.itemID and not index.byOutput[r.itemID] then index.byOutput[r.itemID] = r end
      if r.name then index.byName[prof][r.name:lower()] = r end
    end
  end
end

function RB.Get(spellID) if not index then buildIndex() end; return index.bySpell[spellID] end
-- The recipe a pattern, plan, formula or manual teaches (only known with OneForAll on).
function RB.TaughtBy(itemID) if not index then buildIndex() end; return index.byRecipeItem[itemID] end
function RB.Making(itemID) if not index then buildIndex() end; return index.byOutput[itemID] end
-- A profession's recipe by its name as a trainer lists it (any case).
function RB.Named(prof, name)
  if not index then buildIndex() end
  local t = index.byName[prof]
  return t and type(name) == "string" and t[name:lower()] or nil
end

function RB.Invalidate() cache, index = nil, nil end

return RB
