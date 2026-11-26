-- Reads recipes from the modern profession UI (Forever runs the Mainline ProfessionsFrame).
-- The only file that knows Blizzard's profession structures; the rest sees plain recipe models.
local _, ns = ...
local Professions = {}
ns.Professions = Professions

local models = {}

local function isBasic(slot)
  if slot.reagentType == nil then return true end
  return Enum and Enum.CraftingReagentType and slot.reagentType == Enum.CraftingReagentType.Basic
end

local function isRequired(slot)
  -- Optional and finishing reagents are not required to craft.
  if slot.required ~= nil then return slot.required end
  return isBasic(slot)
end

-- Plain model for Crafting.Evaluate, cached per recipe for the session.
function Professions.Model(recipeID)
  if not recipeID then return nil end
  if models[recipeID] ~= nil then return models[recipeID] or nil end
  local ok, s = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
  if not ok or type(s) ~= "table" then models[recipeID] = false; return nil end
  local model = {
    recipeID = recipeID, outputItemID = s.outputItemID,
    outputMin = s.quantityMin or 1, outputMax = s.quantityMax or s.quantityMin or 1,
    reagents = {},
  }
  local merged = {}
  for _, slot in ipairs(s.reagentSlotSchematics or {}) do
    if isRequired(slot) then
      local first = slot.reagents and slot.reagents[1]
      if not first then
        model.unsupported = "reagent without an item"
      elseif first.currencyID then
        model.unsupported = "needs a currency"
      elseif not isBasic(slot) or #slot.reagents > 1 then
        -- Choice slots (quality tiers or alternatives) are priced at the first listed item.
        model.choice = true
      end
      if first and first.itemID then
        local qty = slot.quantityRequired or 1
        if merged[first.itemID] then
          merged[first.itemID].qty = merged[first.itemID].qty + qty
        else
          merged[first.itemID] = { id = first.itemID, qty = qty }
          model.reagents[#model.reagents + 1] = merged[first.itemID]
        end
      end
    end
  end
  models[recipeID] = model
  return model
end

-- The recipe id behind a recipe list row (nil for category headers).
function Professions.RowRecipeID(node)
  local data = node and node.GetData and node:GetData()
  local info = type(data) == "table" and data.recipeInfo or nil
  return info and info.recipeID or nil, info
end

function Professions.RecipeScrollBox()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  return page and page.RecipeList and page.RecipeList.ScrollBox or nil
end

function Professions.Invalidate() models = {} end

return Professions
