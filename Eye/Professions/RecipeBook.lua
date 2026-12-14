-- Every recipe of every profession, as one plain model. Works on its own: nothing here needs
-- another addon. In order:
--   1. LibProfessionDB-1.0 (MIT, embedded in Libs/): WoW: Forever's recipes from the game client's
--      own data, with the skill thresholds of each colour. Where it says a learn level was taken
--      from vanilla (IsBorrowed "requiredSkill"), the level is marked learnedAtEstimated. Recipes
--      the game never made obtainable (IsHiddenRecipe) are left out.
--   2. OneForAll's public API (OneForAll_API v1), only when that addon happens to be on: an extra
--      that fills recipes and fields the first lacks (how many a craft makes, quality, category).
--      Read at run time only, as OneForAll's terms ask; nothing of it is saved into Eye's files.
--   3. What Eye saw in your own profession windows (db.recipes): the recipes the game lists there,
--      learned or not, with their materials. The game's own materials and yield win over both.
-- A recipe: { spellID, prof, name, itemID (made; nil for most enchants), count, quality, category,
--   learnedAt, learnedAtEstimated, yellow, green, grey, reagents = { { id, qty, name } },
--   recipeItemID (the pattern that teaches it), knownFromStart, spec (spell of a specialization it
--   needs, e.g. Dragonscale), from = "data" | "oneforall" | "seen" }.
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

-- The embedded recipe database, when it loaded data for this client (nil on any other client).
local function lpdb()
  local LS = rawget(_G, "LibStub")
  local lib = type(LS) == "table" and LS.GetLibrary and LS:GetLibrary("LibProfessionDB-1.0", true) or nil
  if lib and type(lib.IsReady) == "function" and lib:IsReady() then return lib end
  return nil
end
-- Whether Eye has every recipe with its skill colours (from its own data, or OneForAll's).
function RB.HasData() return lpdb() ~= nil or ofa() ~= nil end

local function num(v) return type(v) == "number" and v or nil end

-- Which profession Eye's data puts a recipe in (nil for one it has no data on). Built once.
local owners
function RB.DataProfession(spellID)
  if not owners then
    local lib = lpdb()
    if not lib then return nil end
    owners = {}
    for _, p in ipairs(ns.ProfessionInfo and ns.ProfessionInfo.LIST or {}) do
      if lib:HasProfession(p.line) then
        for id in pairs(lib:GetRecipes(p.line) or {}) do owners[id] = owners[id] or p.name end
      end
    end
  end
  return owners[spellID]
end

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

-- LibProfessionDB's recipe entry in Eye's shape. lib answers IsBorrowed / IsAutoTaughtRecipe.
function RB.FromData(prof, spellID, t, lib)
  if type(t) ~= "table" or not num(spellID) or type(t.difficulty) ~= "table" then return nil end
  local d = t.difficulty
  local yellow, green, grey = num(d[2]), num(d[3]), num(d[4])
  if not (yellow and grey) then return nil end
  local reagents = {}
  for id, qty in pairs(type(t.reagents) == "table" and t.reagents or {}) do
    if num(id) and num(qty) then reagents[#reagents + 1] = { id = id, qty = qty } end
  end
  table.sort(reagents, function(a, b) return a.id < b.id end)
  local borrowed = lib and lib.IsBorrowed and lib:IsBorrowed(spellID, "requiredSkill") or nil
  local learnedAt = num(t.requiredSkill) or num(d[1])
  -- Recipes new to Forever often carry no learn level, only a placeholder 1 where the orange
  -- range starts. build() puts a guess from the yellow threshold in its place (learnGuess).
  local guess = not num(t.requiredSkill) and (learnedAt or 1) <= 1 and yellow > 1 or nil
  return { spellID = spellID, prof = prof, name = t.name, itemID = num(t.craftedItemId), count = 1,
    learnedAt = learnedAt, learnedAtEstimated = (borrowed or not num(t.requiredSkill)) and true or false, learnGuess = guess,
    yellow = yellow, green = green, grey = grey, reagents = reagents, recipeItemID = num(t.itemId),
    knownFromStart = lib and lib.IsAutoTaughtRecipe and lib:IsAutoTaughtRecipe(spellID) or false,
    spec = num(t.requiredSpec), from = "data" }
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

-- How far below yellow a profession's recipes are usually learned: the median gap over the
-- recipes whose learn level the data does give (15 when it gives none).
function RB.TypicalGap(list)
  local gaps = {}
  for _, r in ipairs(list) do
    if r.from == "data" and not r.learnedAtEstimated and r.learnedAt and r.yellow and r.yellow >= r.learnedAt then
      gaps[#gaps + 1] = r.yellow - r.learnedAt
    end
  end
  if #gaps == 0 then return 15 end
  table.sort(gaps)
  return gaps[math.ceil(#gaps / 2)]
end

-- Puts the best known learn level on each recipe, so nothing (the planner, the lists) counts a
-- recipe from a skill where it cannot be learned yet:
--   1. a trainer you visited said what skill it needs (Trainers.Requires): that is the game's own
--      word, and wins over everything;
--   2. the data gave only a placeholder 1: guessed as yellow less the profession's typical gap,
--      marked learnedAtEstimated ("~").
-- Works on the list it is handed; db is Eye's saved table (for the trainers).
function RB.FixLearnLevels(prof, list, db)
  local gap = RB.TypicalGap(list) -- before any change below, so trainer levels do not skew it
  for _, r in ipairs(list) do
    local need = ns.Trainers and ns.Trainers.Requires(db, prof, r.name)
    if need then
      r.learnedAt, r.learnedAtEstimated = need, false
    elseif r.learnGuess then
      r.learnedAt, r.learnedAtEstimated = math.max(1, r.yellow - gap), true
    end
    r.learnGuess = nil
  end
end

local function build(prof)
  local list, bySpell = {}, {}
  local lib, info = lpdb(), ns.ProfessionInfo and ns.ProfessionInfo.Get(prof)
  if lib and info then
    for spellID, t in pairs(lib:GetRecipes(info.line) or {}) do
      if not (lib.IsHiddenRecipe and lib:IsHiddenRecipe(spellID)) then
        local r = RB.FromData(prof, spellID, t, lib)
        if r then bySpell[spellID] = r; list[#list + 1] = r end
      end
    end
  end
  local api = ofa()
  if api then
    local ok, rows = pcall(api.GetRecipes, prof)
    if ok and type(rows) == "table" then
      for _, t in ipairs(rows) do
        local r = RB.FromOneForAll(prof, t)
        local had = r and bySpell[r.spellID]
        if had then
          -- Eye's own data stays; OneForAll only fills what it lacks.
          had.count = r.count or had.count
          for _, k in ipairs({ "name", "itemID", "quality", "category", "recipeItemID", "recipeItemName" }) do
            if had[k] == nil then had[k] = r[k] end
          end
          if r.knownFromStart then had.knownFromStart = true end
        elseif r then bySpell[r.spellID] = r; list[#list + 1] = r end
      end
    end
  end
  for spellID, s in pairs(ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}) do
    -- (a recipe saved under the wrong profession, read while the window switched, stays out)
    local owner = RB.DataProfession(spellID)
    if type(s) == "table" and s.p == prof and (owner == nil or owner == prof) then
      local had = bySpell[spellID]
      if had then
        -- The game's own materials and yield win where they differ: they are what this client crafts.
        local seen = RB.FromSeen(spellID, s)
        if seen and #seen.reagents > 0 then had.reagents = seen.reagents end
        if seen and num(s.c) then had.count = s.c end
        had.name = had.name or seen and seen.name
      else
        local r = RB.FromSeen(spellID, s)
        if r then bySpell[spellID] = r; list[#list + 1] = r end
      end
    end
  end
  RB.FixLearnLevels(prof, list, ns.db)
  table.sort(list, function(a, b)
    local la, lb = a.learnedAt or 1e9, b.learnedAt or 1e9
    if la ~= lb then return la < lb end
    return (a.name or "") < (b.name or "")
  end)
  return { list = list, bySpell = bySpell }
end

-- The professions there are recipes for: Eye's data, OneForAll's list, and the ones seen in game.
function RB.Professions()
  local out, seen = {}, {}
  local lib = lpdb()
  if lib then
    for _, p in ipairs(ns.ProfessionInfo and ns.ProfessionInfo.LIST or {}) do
      if lib:HasProfession(p.line) and not seen[p.name] then seen[p.name] = true; out[#out + 1] = p.name end
    end
  end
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
-- The recipe a pattern, plan, formula or manual teaches (nil for one Eye has no data on).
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
