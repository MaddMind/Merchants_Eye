-- The skill-up plan on a profession's page: from your skill to a target, step by step, the recipe
-- that costs least per point at today's prices (Eye/Professions/Planner.lua), with how many
-- crafts, what they cost, and what has to be learned first. On the right, the totals and the
-- materials you still need after what you own. "Add all to list" puts every step on the shopping
-- list as its own recipe with its craft count. Informational: it says what is cheapest, nothing more.
local _, ns = ...
local W = ns.Widgets
local PV = {}
ns.PlanView = PV

local view, state = nil, { target = nil, net = false, prof = nil, plan = nil }
local money = W.Money
local function dim(s) return "|cff888888" .. s .. "|r" end
local function rgb(c, s) return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, s) end

-- Short money for the narrow Learn column: copper left out from 1g.
local function short(c) return ns.Currency.Coins(c, { compact = 1 }) end
local function learnText(st)
  local l = st.learn
  if not l then return dim("known") end
  if l.kind == "pattern" then
    if l.vendors and l.vendors[1] and l.cost == l.vendors[1].price then return "Vendor " .. short(l.cost) end
    return "AH " .. short(l.cost or 0)
  end
  if l.cost then return "Trainer " .. short(l.cost) end
  return "Trainer " .. dim("?")
end

local function stepName(st)
  local r = st.recipe
  local c = ns.ProfessionInfo.COLOURS[ns.ProfessionInfo.Colour(st.from, r) or "grey"]
  return rgb(c, r.name or (r.itemID and ns.Items.Label(r.itemID)) or ("Recipe " .. r.spellID))
end

local COLUMNS = {
  { key = "skill", label = "Skill", width = 54, text = function(st) return st.from .. "-" .. st.to end, sort = function(st) return st.from end },
  { key = "name", label = "Recipe", width = 100, fit = true, text = stepName, sort = function(st) return st.from end },
  { key = "crafts", label = "Crafts", width = 40, justify = "RIGHT", text = function(st) return tostring(st.crafts) end, sort = function(st) return st.crafts end },
  { key = "cost", label = "Cost", width = 64, justify = "RIGHT", text = function(st) return money(st.cost) end, sort = function(st) return st.cost end },
  { key = "learn", label = "Learn", width = 96, text = learnText, sort = function(st) return st.learn and (st.learn.cost or 0) or -1 end },
}

-- Works out the plan for a profession with a context from the Professions tab (skill, known,
-- prices, trainers, merchants, owned). Returns the plan, or nil and why not.
function PV.Compute(prof, ctx, mine, target, net)
  if not (mine and mine.skill) then return nil, "Learn " .. prof .. " on this character to plan its skill-ups" end
  local recipes = ns.RecipeBook.Recipes(prof)
  local any = false
  for _, r in ipairs(recipes) do if r.yellow then any = true; break end end
  if not any then return nil, "Skill colours are not known: turn on OneForAll to plan skill-ups" end
  target = target or ns.Planner.Target(mine.skill, mine.max)
  local plan = ns.Planner.Plan(recipes, mine.skill, target, {
    known = mine.known,
    cost = function(r) return (ns.ProfessionView.Materials(r, ctx)) end,
    value = function(r) return ns.ProfessionView.Value(r, ctx) end,
    learn = function(r) return ns.ProfessionView.Learn(r, ctx) end,
    net = net,
  })
  plan.target, plan.from, plan.max = target, mine.skill, mine.max
  return plan
end

local function drawSide(plan, ctx)
  local d = view.side
  for _, r in ipairs(d.rows) do r:Hide() end
  local lines = {}
  if plan then
    lines[#lines + 1] = { "Skill", plan.from .. " to " .. plan.reached .. (plan.reached < plan.target and dim(" of " .. plan.target) or "") }
    lines[#lines + 1] = { "Crafts", tostring(plan.crafts) }
    lines[#lines + 1] = { "Materials", money(plan.cost) }
    if plan.learnCost > 0 then lines[#lines + 1] = { "Recipes to learn", money(plan.learnCost) } end
    if plan.value > 0 then lines[#lines + 1] = { "The crafts sell for", money(plan.value) } end
    local mats = ns.Planner.Materials(plan, ctx.owned)
    local missingCost, unpriced = 0, false
    for _, m in ipairs(mats) do
      if m.missing > 0 then
        local unit = ctx.prices and ns.Crafting.ReagentPrice(ctx.prices, m.id)
        if unit then missingCost = missingCost + unit * m.missing else unpriced = true end
      end
    end
    lines[#lines + 1] = { "To buy, after what you own", money(missingCost) .. (unpriced and dim(" +?") or "") }
    -- Where each recipe to learn is to be had (the nearest place you know of).
    for _, st in ipairs(plan.steps) do
      local l = st.learn
      local place = l and ((l.trainer) or (l.vendors and l.vendors[1] and l.vendors[1].merchant))
      if place then
        lines[#lines + 1] = { "Learn at " .. (place.name or "?"), place.zone or dim("?") }
      end
    end
    lines[#lines + 1] = { "", "" }
    for _, m in ipairs(mats) do
      if #lines >= #d.rows then break end
      local nm = ns.Items.Label(m.id) or ("Item " .. m.id)
      lines[#lines + 1] = { m.qty .. "x " .. nm, m.missing > 0 and (m.missing .. " to get") or rgb({ 0.3, 0.9, 0.3 }, "have") }
    end
  end
  for i, x in ipairs(lines) do local r = d.rows[i]; if r then r:Set(x[1], x[2]); r:Show() end end
end

function PV.Draw(prof, ctx, mine)
  if not view then return end
  if prof ~= state.prof then state.prof, state.target = prof, nil end
  local plan, why = PV.Compute(prof, ctx, mine, state.target, state.net)
  state.plan = plan
  view.target:SetText(plan and tostring(plan.target) or "")
  view.net:SetChecked(state.net)
  local note
  if plan and plan.stuck then
    note = "No recipe gives points at " .. plan.stuck .. " with known prices"
  elseif plan and plan.max and plan.target > plan.max then
    local nxt = ns.ProfessionInfo.NextRank(plan.max)
    note = "Past " .. plan.max .. " needs " .. (nxt and nxt.name or "the next rank") .. " from a trainer"
  end
  view.note:SetText(note and dim(note) or "")
  view.list:SetEmpty(why or "Already there")
  view.list:SetRows(plan and plan.steps or {})
  view.add:SetEnabled(plan ~= nil and #plan.steps > 0)
  drawSide(plan, ctx)
  return plan
end

function PV.SetTarget(n) state.target = tonumber(n) end
function PV.SetNet(on) state.net = on and true or false end
function PV.Current() return state.plan end

-- Every step onto the shopping list, each recipe with its craft count.
function PV.AddAll()
  local plan = state.plan
  if not plan then return 0 end
  local n = 0
  for _, st in ipairs(plan.steps) do
    local r = st.recipe
    if #(r.reagents or {}) > 0 then
      ns.Lists.AddRecipe(ns.db.lists, ns.Lists.DEFAULT, { recipeID = r.spellID, outputID = r.itemID, crafts = st.crafts, reagents = r.reagents }, time())
      n = n + 1
    end
  end
  view.status:SetText(n .. (n == 1 and " recipe" or " recipes") .. " added to \"" .. ns.Lists.DEFAULT .. "\"")
  if ns.ListWindow and ns.ListWindow.IsShown() then ns.ListWindow.Refresh() end
  return n
end

-- Builds the plan view inside `parent`, below its header (top = offset from its top).
-- redraw() is called when the target or the sales switch changes.
function PV.Build(parent, top, sideW, redraw)
  local v = CreateFrame("Frame", nil, parent)
  v:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
  v:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
  view = v
  v.list = W.Table(v, { columns = COLUMNS, sort = "skill",
    icon = function(st) return st.recipe.itemID and W.Icon(st.recipe.itemID) or nil end,
    item = function(st) return st.recipe.itemID end })
  v.list:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -28)
  v.list:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -(sideW + 8), 0)

  v.targetLabel = W.Text(v, "GameFontHighlightSmall"); v.targetLabel:SetPoint("TOPLEFT", v, "TOPLEFT", 2, -6)
  v.targetLabel:SetText("Plan to skill")
  v.target = CreateFrame("EditBox", nil, v, "InputBoxTemplate")
  v.target:SetSize(40, 20); v.target:SetAutoFocus(false); v.target:SetNumeric(true)
  v.target:SetPoint("LEFT", v.targetLabel, "RIGHT", 8, 0)
  local function apply(self)
    PV.SetTarget(self:GetText()); self:ClearFocus(); redraw()
  end
  v.target:SetScript("OnEnterPressed", apply)
  v.target:SetScript("OnEditFocusLost", function(self) if tonumber(self:GetText()) ~= state.target then PV.SetTarget(self:GetText()); redraw() end end)
  v.target:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  v.net = W.Check(v, "Count what the crafts sell for", function(self) PV.SetNet(self:GetChecked()); redraw() end)
  v.net:SetPoint("LEFT", v.target, "RIGHT", 14, 0)
  v.note = W.Text(v.list, "GameFontHighlightSmall"); v.note:SetPoint("BOTTOMLEFT", v.list, "BOTTOMLEFT", 10, 6)
  v.note:SetPoint("RIGHT", v.list, "RIGHT", -90, 0)

  local side = W.Box(v)
  side:SetPoint("TOPLEFT", v.list, "TOPRIGHT", 8, 0)
  side:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
  v.side = { rows = {} }
  for i = 1, 16 do
    local r = W.ValueRow(side)
    r:SetPoint("TOPLEFT", side, "TOPLEFT", 10, -10 - (i - 1) * 17); r:SetPoint("RIGHT", side, "RIGHT", -10, 0)
    r:Hide(); v.side.rows[i] = r
  end
  v.add = W.Button(side, "Add all to list", 120, function() PV.AddAll() end)
  v.add:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 10, 10)
  v.status = W.Text(side, "GameFontHighlightSmall"); v.status:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 12, 36)
  v.status:SetPoint("RIGHT", side, "RIGHT", -10, 0)
  return v
end

return PV
