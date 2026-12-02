-- Is an item something you don't have yet: a battle pet, toy or mount not in your collection, an
-- appearance you haven't collected, or a recipe you haven't learned? The collection APIs answer
-- when the client has them; otherwise the tooltip does ("Already known", "You haven't collected
-- this appearance").
local _, ns = ...
local Collect = {}
ns.Collect = Collect

local function pass(ok, ...) if ok then return ... end end
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  return pass(pcall(fn, ...))
end

local function has(lines, text)
  if not (lines and text and text ~= "") then return false end
  for _, l in ipairs(lines) do if l:find(text, 1, true) then return true end end
  return false
end

local KNOWN = ITEM_SPELL_KNOWN or "Already known"
local APPEARANCE_NEW = TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN or "You haven't collected this appearance"
local APPEARANCE_KNOWN = TRANSMOGRIFY_TOOLTIP_APPEARANCE_KNOWN or "You've collected this appearance"

-- An item's class ID (9 = recipe), or nil while the client cannot say.
local function classOf(id)
  local get = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if not get then return nil end
  local _, _, _, _, _, classID = call(get, id)
  return classID
end
Collect.ClassOf = classOf

-- What kind of collectible it is and whether you have it: kind, new (true/false), or nil when it
-- isn't a collectible (or nothing can tell). key: the item key; lines: its tooltip, if read.
function Collect.Status(id, key, lines)
  if not id then return nil end
  -- Battle pets (a caged pet's key carries its species)
  local species = key and key.battlePetSpeciesID
  if (not species or species == 0) and C_PetJournal then
    species = select(13, call(C_PetJournal.GetPetInfoByItemID, id))
  end
  if species and species ~= 0 and C_PetJournal and C_PetJournal.GetNumCollectedInfo then
    local n = call(C_PetJournal.GetNumCollectedInfo, species)
    if n then return "pet", n == 0 end
  end
  -- Toys
  if C_ToyBox and C_ToyBox.GetToyInfo and call(C_ToyBox.GetToyInfo, id) and PlayerHasToy then
    return "toy", not call(PlayerHasToy, id)
  end
  -- Mounts
  if C_MountJournal and C_MountJournal.GetMountFromItem then
    local mount = call(C_MountJournal.GetMountFromItem, id)
    if mount and mount ~= 0 and C_MountJournal.GetMountInfoByID then
      local collected = select(11, call(C_MountJournal.GetMountInfoByID, mount))
      if collected ~= nil then return "mount", not collected end
    end
  end
  -- Recipes: learned ones say "Already known"
  if classOf(id) == 9 then
    if lines then return "recipe", not has(lines, KNOWN) end
    return nil
  end
  -- Appearances
  if C_TransmogCollection and C_TransmogCollection.GetItemInfo then
    local _, source = call(C_TransmogCollection.GetItemInfo, id)
    if source and C_TransmogCollection.GetSourceInfo then
      local info = call(C_TransmogCollection.GetSourceInfo, source)
      if info and info.isCollected ~= nil then return "appearance", not info.isCollected end
    end
  end
  if lines then
    if has(lines, APPEARANCE_NEW) then return "appearance", true end
    if has(lines, APPEARANCE_KNOWN) then return "appearance", false end
    if has(lines, KNOWN) then return "known", false end
  end
  return nil
end

-- True when it's a collectible (or recipe) you don't have; recipeOnly = recipes only.
function Collect.IsNew(id, key, lines, recipeOnly)
  local kind, new = Collect.Status(id, key, lines)
  if recipeOnly and kind ~= "recipe" then return false end
  return new == true
end

return Collect
