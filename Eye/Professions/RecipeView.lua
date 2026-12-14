-- The picked recipe as the game's profession window shows it, inside Eye's crafting window
-- (Eye/Professions/CraftWindow.lua): what it makes, its description, tools and cooldown, and
-- every reagent with how many your bags hold of how many it needs. Eye's extras sit on it as
-- accents: one profit line (the full breakdown is the recipe panel's Profit tab) and a "Make N"
-- button on a reagent the open profession can craft. Shopping-list filters never apply here:
-- vendor goods (Empty Vial) are reagents like any other.
-- A pane of the recipe panel (Eye/Crafting/DetailPanel.lua), shown only inside the crafting window.
local _, ns = ...
local W = ns.Widgets
local RV = {}
ns.RecipeView = RV

local MAX_REAGENTS = 10
local pane

local function dim(s) return "|cff888888" .. s .. "|r" end
local function C(t) local c = ns.RowFormat.COLORS[t]; return c[1], c[2], c[3] end
local function T() return C_TradeSkillUI end
local function call(f, ...) if not f then return nil end; local ok, a = pcall(f, ...); if ok then return a end end

local function reagentRow(parent, i)
  local r = W.Tip(W.ValueRow(parent))
  r:SetHeight(22)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.label:ClearAllPoints(); r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  ns.Craft.MakeOnRow(r)
  r:EnableMouse(true)
  r:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) else GameTooltip:SetText(ns.Items.Label(self.itemID)) end
    if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetPoint("TOPLEFT", parent.reagentHead, "BOTTOMLEFT", 0, -4 - (i - 1) * 24)
  r:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
  return r
end

function RV.Build(parent, top)
  local p = CreateFrame("Frame", nil, parent)
  pane = p
  RV.Place(top)

  -- What it makes: the result's icon, its name in its quality colour, how many a craft makes.
  p.icon = p:CreateTexture(nil, "ARTWORK"); p.icon:SetSize(40, 40); p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p.iconHit = CreateFrame("Frame", nil, p); p.iconHit:SetAllPoints(p.icon); p.iconHit:EnableMouse(true)
  p.iconHit:SetScript("OnEnter", function(self)
    if not p.outID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(p.outID) end
    GameTooltip:Show()
  end)
  p.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- "Track recipe", as the game's window has it: the game's own tracking (its objective tracker
  -- lists the materials), so it is the same tracked recipe whichever window set it.
  p.track = W.Check(p, "Track", function(self)
    if not (p.recipeID and T() and T().SetRecipeTracked) then return end
    call(T().SetRecipeTracked, p.recipeID, self:GetChecked() and true or false, false)
    if PlaySound and SOUNDKIT and SOUNDKIT.UI_PROFESSION_TRACK_RECIPE_CHECKBOX then PlaySound(SOUNDKIT.UI_PROFESSION_TRACK_RECIPE_CHECKBOX) end
  end)
  p.track:SetPoint("TOPRIGHT", p, "TOPRIGHT", -(p.track.label:GetStringWidth() or 30) - 4, 0)
  W.Tip(p.track, "Track recipe", "Shows this recipe's materials in the game's objective tracker, the same as Track recipe in the game's window.")
  p.track:Hide()
  p.title = W.Text(p, "GameFontNormalLarge"); p.title:SetPoint("TOPLEFT", p.icon, "TOPRIGHT", 8, -2); p.title:SetPoint("RIGHT", p.track, "LEFT", -8, 0)
  p.makes = W.Text(p, "GameFontDisableSmall"); p.makes:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -4); p.makes:SetPoint("RIGHT", p, "RIGHT", 0, 0)

  -- The game's text for it, then tools and cooldown (each only when there is one).
  p.desc = W.Text(p, "GameFontHighlightSmall"); p.desc:SetPoint("TOPLEFT", p.icon, "BOTTOMLEFT", 0, -10); p.desc:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  if p.desc.SetWordWrap then p.desc:SetWordWrap(true) end
  p.desc:SetJustifyV("TOP")
  p.needs = W.Text(p, "GameFontHighlightSmall"); p.needs:SetPoint("TOPLEFT", p.desc, "BOTTOMLEFT", 0, -6); p.needs:SetPoint("RIGHT", p, "RIGHT", 0, 0)

  -- Eye's accent: what one craft earns, in one line (the Profit tab has how it adds up).
  p.profit = W.Tip(W.ValueRow(p))
  -- (anchored under the last line that has text: RV.Refresh)
  p.profit.label:SetTextColor(W.C("gold"))

  p.reagentHead = W.Heading(p, "Reagents")
  p.reagentHead:SetPoint("TOPLEFT", p.profit, "BOTTOMLEFT", 0, -10); p.reagentHead:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  p.haveHead = W.Text(p.reagentHead, "GameFontDisableSmall", "RIGHT"); p.haveHead:SetPoint("RIGHT", p.reagentHead, "RIGHT", 0, -3)
  p.haveHead:SetText("in bags / need")
  p.reagentHead.line:SetPoint("TOPRIGHT", p.haveHead, "TOPLEFT", -8, -7)
  W.Tip(p.reagentHead, "Reagents", "Everything one craft uses, vendor goods included, with how many your bags hold. Make crafts a reagent you can make yourself in the open profession window.")
  p.rows = {}
  for i = 1, MAX_REAGENTS do p.rows[i] = reagentRow(p, i) end
  p.more = W.Text(p, "GameFontDisableSmall")
  p:Hide()
  return p
end

-- Anchors the pane under `top` (the recipe panel's own title bar, none inside the window).
function RV.Place(top, bottom)
  if not pane then return end
  local parent = pane:GetParent()
  pane:ClearAllPoints()
  pane:SetPoint("TOPLEFT", parent, "TOPLEFT", W.PAD, -(top + 10))
  pane:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -W.PAD, bottom or (W.PAD + 14 + 4 + 40 + 4))
end

-- The recipe book's entry for a recipe, for what the game's window doesn't say (unlearned ones).
local function bookEntry(recipeID)
  return ns.RecipeBook and ns.RecipeBook.Get and ns.RecipeBook.Get(recipeID) or nil
end

-- The reagents: the game's schematic (every required slot), else the recipe book's list.
local function reagents(recipeID, model)
  if model and model.reagents and #model.reagents > 0 then return model.reagents end
  local out = {}
  local r = bookEntry(recipeID)
  for _, g in ipairs(r and r.reagents or {}) do out[#out + 1] = { id = g.itemID, qty = g.count or 1 } end
  return out
end

local function cooldownText(recipeID)
  local cd, daily, charges, maxCharges = call(T() and T().GetRecipeCooldown, recipeID)
  if type(cd) ~= "number" or cd <= 0 then
    if maxCharges and maxCharges > 0 then return "Charges: " .. (charges or 0) .. " / " .. maxCharges end
    return nil
  end
  local h, m = math.floor(cd / 3600), math.ceil((cd % 3600) / 60)
  local left = h >= 24 and (math.floor(h / 24) .. "d " .. (h % 24) .. "h") or h > 0 and (h .. "h " .. m .. "m") or (m .. " min")
  return "|cffff5050Cooldown: " .. left .. " left|r"
end

local function toolsText(recipeID)
  local reqs = call(T() and T().GetRecipeRequirements, recipeID)
  if type(reqs) ~= "table" or #reqs == 0 then return nil end
  local parts = {}
  for _, q in ipairs(reqs) do
    if q.name then parts[#parts + 1] = (q.met == false and "|cffff5050" or "|cffffffff") .. q.name .. "|r" end
  end
  return #parts > 0 and ("Requires: " .. table.concat(parts, ", ")) or nil
end

-- The Track check for a recipe: shown where the game's window would show it (a recipe of the open
-- window that takes materials: Professions.CanTrackRecipe when the game has it), ticked when
-- the game tracks it.
function RV.SyncTrack(recipeID, info)
  local p = pane
  if not (p and p.track) then return end
  p.recipeID = recipeID
  local can = recipeID and type(info) == "table" and T() and T().IsRecipeTracked and T().SetRecipeTracked and true or false
  if can and Professions and Professions.CanTrackRecipe then
    local ok, yes = pcall(Professions.CanTrackRecipe, info)
    can = ok and yes and true or false
  end
  p.track:SetShown(can)
  if can then p.track:SetChecked(call(T().IsRecipeTracked, recipeID, false) and true or false) end
end

function RV.Refresh(recipeID)
  local p = pane
  if not p then return end
  if p.track and not recipeID then p.track:Hide() end
  if not recipeID then
    p.title:SetText("Pick a recipe"); p.makes:SetText(""); p.desc:SetText(""); p.needs:SetText("")
    p.icon:SetTexture(nil); p.profit:Hide(); p.reagentHead:Hide()
    for _, r in ipairs(p.rows) do r:Hide() end
    p.more:Hide()
    return
  end
  local model = ns.Professions.Model(recipeID)
  local book = bookEntry(recipeID)
  local outID = (model and model.outputItemID) or (book and book.itemID)
  p.outID = outID
  local quality = outID and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(outID)
  local info = call(T() and T().GetRecipeInfo, recipeID)
  local name = outID and ns.Items.Name(outID) or (type(info) == "table" and info.name) or (book and book.name) or ("Recipe " .. recipeID)
  W.Fit(p.title, W.Quality(name, quality))
  p.icon:SetTexture((type(info) == "table" and info.icon) or W.Icon(outID) or "Interface\\Icons\\INV_Misc_QuestionMark")
  local lo = model and model.outputMin or (book and book.count) or 1
  local hi = model and model.outputMax or lo
  local learned = type(info) == "table" and info.learned
  RV.SyncTrack(recipeID, info)
  local makes = "Makes " .. (hi > lo and (lo .. "-" .. hi) or tostring(lo))
  if learned == false then makes = makes .. "  -  " .. dim("not learned") end
  p.makes:SetText(makes)

  local desc = call(T() and T().GetRecipeDescription, recipeID, {})
  p.desc:SetText(type(desc) == "string" and desc or "")
  local needs = {}
  local tools = toolsText(recipeID); if tools then needs[#needs + 1] = tools end
  local cd = cooldownText(recipeID); if cd then needs[#needs + 1] = cd end
  p.needs:SetText(table.concat(needs, "\n"))
  p.desc:SetShown(p.desc:GetText() ~= "")
  p.needs:SetShown(#needs > 0)
  p.needs:ClearAllPoints()
  p.needs:SetPoint("TOPLEFT", p.desc:IsShown() and p.desc or p.icon, "BOTTOMLEFT", 0, p.desc:IsShown() and -6 or -10)
  p.needs:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  local above = p.needs:IsShown() and p.needs or p.desc:IsShown() and p.desc or p.icon
  p.profit:ClearAllPoints()
  p.profit:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -10); p.profit:SetPoint("RIGHT", p, "RIGHT", 0, 0)

  -- profit for one craft, from the same row the list shows
  local row = ns.CraftWindow and ns.CraftWindow.Row and ns.CraftWindow.Row(recipeID)
  if row and row.profit then
    local PW = ns.ProfessionsWindow
    local extra = {}
    if row.margin then extra[#extra + 1] = ns.Currency.Percent(row.margin) .. " margin" end
    if row.perDay then extra[#extra + 1] = "sells " .. ns.RowFormat.PerDay(row.perDay) end
    p.profit:Set("Profit a craft", PW.Signed(row.profit) .. (#extra > 0 and dim("  (" .. table.concat(extra, ", ") .. ")") or ""))
    p.profit.tipTitle = "Profit a craft"
    p.profit.tip = "What one craft should sell for after the AH cut, less what its reagents cost at today's prices. The Profit tab shows how it adds up."
  else
    p.profit:Set("Profit a craft", dim("no price yet"))
    p.profit.tipTitle, p.profit.tip = "Profit a craft", "Eye has no price yet for the result or a reagent. Scan or search the auction house to fill it in."
  end
  p.profit:Show()
  p.profit.label:SetTextColor(W.C("gold"))

  p.reagentHead:Show()
  local list = reagents(recipeID, model)
  for i, r in ipairs(p.rows) do
    local g = list[i]
    if g then
      local have = ns.Crafting.Have(g.id, "bags") or 0
      r.itemID = g.id
      r.icon:SetTexture(W.Icon(g.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
      local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(g.id)
      local vendor = ns.Vendor.Steady(g.id)
      r.label:SetText(W.Quality(ns.Items.Label(g.id), q) .. (vendor and dim("  vendor") or ""))
      local enough = have >= g.qty
      r:Set(r.label:GetText(), have .. " / " .. g.qty, C(enough and "good" or "bad"))
      r.tip = vendor and ("Sold by merchants for " .. W.Money(vendor) .. ".") or nil
      r.make:Set(g.id, g.qty)
      r:Show()
    else
      r.itemID = nil
      r:Hide()
    end
  end
  if #list > MAX_REAGENTS then
    p.more:ClearAllPoints(); p.more:SetPoint("TOPLEFT", p.rows[MAX_REAGENTS], "BOTTOMLEFT", 0, -2)
    p.more:SetText("+" .. (#list - MAX_REAGENTS) .. " more"); p.more:Show()
  else
    p.more:Hide()
  end
  if #list == 0 then p.reagentHead:SetText("Reagents  " .. dim("(none known)")) else p.reagentHead:SetText("Reagents") end
end

-- Tracked from anywhere (the game's window, the objective tracker): the check follows.
if ns.Modules and ns.Modules.On then
  ns.Modules.On("professions")("TRACKED_RECIPE_UPDATE", function()
    if pane and pane.recipeID and pane:IsShown() then RV.SyncTrack(pane.recipeID, call(T() and T().GetRecipeInfo, pane.recipeID)) end
  end)
end

return RV
