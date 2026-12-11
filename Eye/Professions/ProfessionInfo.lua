-- The professions of WoW: Forever and the arithmetic of skilling them up. Pure: no WoW globals.
-- Recipe thresholds (learnedAt, yellow, green, grey) come from Eye/Professions/RecipeBook.lua.
local _, ns = ...
local PI = {}
ns.ProfessionInfo = PI

-- kind: "craft" (recipes that make things), "gather" (skill comes from gathering) or
-- "secondary" (Cooking, First Aid, Fishing: any character can have them besides two primaries).
PI.LIST = {
  { name = "Alchemy", kind = "craft", icon = "Interface\\Icons\\Trade_Alchemy", line = 171 },
  { name = "Blacksmithing", kind = "craft", icon = "Interface\\Icons\\Trade_BlackSmithing", line = 164 },
  { name = "Enchanting", kind = "craft", icon = "Interface\\Icons\\Trade_Engraving", line = 333 },
  { name = "Engineering", kind = "craft", icon = "Interface\\Icons\\Trade_Engineering", line = 202 },
  { name = "Leatherworking", kind = "craft", icon = "Interface\\Icons\\Trade_LeatherWorking", line = 165 },
  { name = "Tailoring", kind = "craft", icon = "Interface\\Icons\\Trade_Tailoring", line = 197 },
  { name = "Herbalism", kind = "gather", icon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow", line = 182 },
  { name = "Mining", kind = "gather", icon = "Interface\\Icons\\Trade_Mining", line = 186 },
  { name = "Skinning", kind = "gather", icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", line = 393 },
  { name = "Cooking", kind = "secondary", icon = "Interface\\Icons\\INV_Misc_Food_15", line = 185 },
  { name = "First Aid", kind = "secondary", icon = "Interface\\Icons\\Spell_Holy_SealOfSacrifice", line = 129 },
  { name = "Fishing", kind = "secondary", icon = "Interface\\Icons\\Trade_Fishing", line = 356 },
}
PI.byName, PI.byLine = {}, {}
for i, p in ipairs(PI.LIST) do p.order = i; PI.byName[p.name] = p; PI.byLine[p.line] = p end

-- A profession's record by its name or skill line ID, or nil for something that is no profession
-- (a weapon skill, a language).
function PI.Get(nameOrLine)
  if type(nameOrLine) == "number" then return PI.byLine[nameOrLine] end
  return PI.byName[nameOrLine]
end

-- The ranks a trainer teaches: each lifts the skill cap. learnAt is the skill it can be trained at.
-- These are the usual values; a trainer's own list (Eye/Professions/Trainers.lua) says better.
PI.RANKS = {
  { name = "Apprentice", cap = 75, learnAt = 1 },
  { name = "Journeyman", cap = 150, learnAt = 50 },
  { name = "Expert", cap = 225, learnAt = 125 },
  { name = "Artisan", cap = 300, learnAt = 200 },
}
function PI.RankFor(cap)
  for _, r in ipairs(PI.RANKS) do if cap and cap <= r.cap then return r end end
  return PI.RANKS[#PI.RANKS]
end
-- The rank that comes after the one with this cap, or nil at the top.
function PI.NextRank(cap)
  for _, r in ipairs(PI.RANKS) do if cap and r.cap > cap then return r end end
  return nil
end

-- A recipe's colour at a skill: "orange" (a point every craft), "yellow", "green", "grey"
-- (no more points), or "red" when it cannot be learned yet. nil when the thresholds are unknown.
function PI.Colour(skill, r)
  if not (skill and r and r.yellow and r.grey) then return nil end
  if r.learnedAt and skill < r.learnedAt then return "red" end
  if skill < r.yellow then return "orange" end
  if skill < (r.green or r.yellow) then return "yellow" end
  if skill < r.grey then return "green" end
  return "grey"
end
PI.COLOURS = { orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, grey = { 0.5, 0.5, 0.5 },
  red = { 0.9, 0.2, 0.2 } }
-- Enum.TradeskillRelativeDifficulty, as the game's profession window gives it.
PI.RELATIVE = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey" }

-- The chance that one craft at this skill gives a point: certain while orange, then falling in a
-- straight line from the yellow threshold to none at grey (the classic rule). nil when unknown.
-- bonus: extra chance added while a recipe still gives points (yellow and green), as the Legacy
-- perk Working Overtime gives (PI.OVERTIME a rank); grey stays at none.
function PI.Chance(skill, r, bonus)
  if not (skill and r and r.yellow and r.grey) then return nil end
  if r.learnedAt and skill < r.learnedAt then return 0 end
  if skill < r.yellow then return 1 end
  if skill >= r.grey or r.grey <= r.yellow then return 0 end
  local c = (r.grey - skill) / (r.grey - r.yellow)
  if bonus and bonus > 0 then c = math.min(1, c + bonus) end
  return c
end

-- Working Overtime (Legacy perk, Professions tree, 5 ranks): +4% chance of a skill-up per rank.
-- Read as 4 percentage points added to the chance (guides say "+4% chance"); not measured in game.
PI.OVERTIME, PI.OVERTIME_RANKS = 0.04, 5
function PI.OvertimeBonus(rank)
  rank = math.floor(tonumber(rank) or 0)
  return math.max(0, math.min(PI.OVERTIME_RANKS, rank)) * PI.OVERTIME
end

-- How many crafts it takes, on average, to go from skill `from` to `to` with this one recipe
-- (nil when it stops giving points before `to`).
function PI.CraftsFor(from, to, r, bonus)
  local n = 0
  for s = from, to - 1 do
    local c = PI.Chance(s, r, bonus)
    if not c or c <= 0 then return nil end
    n = n + 1 / c
  end
  return n
end

return PI
