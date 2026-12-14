-- Records the logged-in character's professions: skill and cap at login and whenever they change,
-- and, when a profession window lists its recipes, which ones it knows and every recipe the game
-- lists there (learned or not) with its materials (Eye/Professions/RecipeBook.lua).
local _, ns = ...
local On = ns.Modules.On("professions")
local PR = {}
ns.ProfessionRecorder = PR

local function call(f, ...)
  if type(f) ~= "function" then return nil end
  local r = { pcall(f, ...) }
  if not r[1] then return nil end
  return unpack(r, 2)
end

local function who() return ns.LedgerRecorder and ns.LedgerRecorder.Who() or nil end
local function meta()
  return { market = ns.Faction.CurrentKey(), faction = ns.Faction.Current(), level = call(UnitLevel, "player") }
end

-- The character's professions as { { name, skill, max } }: from the spellbook's profession list
-- on clients that have one, else from the skill list. nil when the game gives neither.
function PR.ReadLines()
  local PI = ns.ProfessionInfo
  if type(GetProfessions) == "function" then
    local lines, idx = {}, { call(GetProfessions) }
    for i = 1, 6 do
      if idx[i] then
        local name, _, skill, max, _, _, line = call(GetProfessionInfo, idx[i])
        local p = PI.Get(line) or PI.Get(name)
        if p and type(skill) == "number" then lines[#lines + 1] = { name = p.name, skill = skill, max = max } end
      end
    end
    return lines
  end
  if type(GetNumSkillLines) == "function" then
    local lines = {}
    for i = 1, call(GetNumSkillLines) or 0 do
      local name, header, _, skill, _, _, max = call(GetSkillLineInfo, i)
      local p = not header and PI.Get(name)
      if p and type(skill) == "number" then lines[#lines + 1] = { name = p.name, skill = skill, max = max } end
    end
    return lines
  end
  return nil
end

function PR.RecordLines()
  local w = who()
  local lines = w and ns.db and PR.ReadLines()
  if not lines then return end
  ns.db.profs = type(ns.db.profs) == "table" and ns.db.profs or {}
  ns.Skills.SetLines(ns.db.profs, w, lines, time(), meta())
end

-- The open profession window, when it shows this character's own profession (not a link, a guild
-- list or an NPC's crafting): its name, skill and cap.
local function openProfession()
  local T = C_TradeSkillUI
  if not T then return nil end
  if call(T.IsTradeSkillLinked) or call(T.IsTradeSkillGuild) or call(T.IsNPCCrafting) then return nil end
  local info = call(T.GetBaseProfessionInfo) or call(T.GetChildProfessionInfo)
  if type(info) ~= "table" then return nil end
  local p = ns.ProfessionInfo.Get(info.professionName) or ns.ProfessionInfo.Get(info.profession)
  if not p then return nil end
  return p.name, info.skillLevel, info.maxSkillLevel
end
PR.OpenProfession = openProfession

-- Whether a recipe the open window lists belongs to another profession than `prof`: the game's
-- list can still be the last profession's for a moment after switching (Aj saw Cooking recipes
-- in Alchemy). Asks the game, then Eye's own data.
function PR.Elsewhere(rid, prof)
  local T = C_TradeSkillUI
  if T and T.GetTradeSkillLineForRecipe then
    local line, _, parent = call(T.GetTradeSkillLineForRecipe, rid)
    local p = ns.ProfessionInfo.Get(parent) or ns.ProfessionInfo.Get(line)
    if p then return p.name ~= prof end
  end
  local owner = ns.RecipeBook.DataProfession and ns.RecipeBook.DataProfession(rid)
  return owner ~= nil and owner ~= prof
end

-- Reads the open profession window. Returns how many recipes it listed.
function PR.RecordWindow()
  local T = C_TradeSkillUI
  local w = who()
  if not (T and w and ns.db and T.GetAllRecipeIDs and T.GetRecipeInfo) then return 0 end
  local prof, skill, max = openProfession()
  if not prof then return 0 end
  ns.db.recipes = type(ns.db.recipes) == "table" and ns.db.recipes or {}
  local known, colours, n = {}, {}, 0
  for _, rid in ipairs(call(T.GetAllRecipeIDs) or {}) do
    local info = call(T.GetRecipeInfo, rid)
    if type(info) == "table" and not PR.Elsewhere(rid, prof) then
      n = n + 1
      if info.learned then
        known[rid] = true
        if type(info.relativeDifficulty) == "number" then colours[rid] = info.relativeDifficulty end
      end
      local model = ns.Professions and ns.Professions.Model(rid)
      if model and not model.unsupported then
        ns.RecipeBook.Remember(ns.db.recipes, { spellID = rid, prof = prof, name = info.name, itemID = model.outputItemID,
          count = model.outputMin, reagents = model.reagents })
      end
    end
  end
  if n == 0 then return 0 end
  ns.db.profs = type(ns.db.profs) == "table" and ns.db.profs or {}
  ns.Skills.SetKnown(ns.db.profs, w, prof, skill, max, known, time(), colours)
  ns.RecipeBook.Invalidate()
  return n
end

local function safely(fn, what)
  return function()
    local ok, err = pcall(fn)
    if not ok then ns.Diagnostics.Record(what, err) end
  end
end
On("PLAYER_LOGIN", safely(PR.RecordLines, "professions"))
On("SKILL_LINES_CHANGED", safely(PR.RecordLines, "professions"))
-- The list arrives in parts; read once it has settled after the window opened.
local read = false
On("TRADE_SKILL_SHOW", function() read = false end)
On("TRADE_SKILL_LIST_UPDATE", function()
  if read then return end
  read = true
  safely(PR.RecordWindow, "professions")()
end)
-- A recipe just learned (from a trainer or a pattern) shows on the next list update.
On("NEW_RECIPE_LEARNED", function() read = false end)

return PR
