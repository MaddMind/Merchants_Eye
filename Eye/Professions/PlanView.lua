-- The skill-up plan on a profession's page: from your skill to a target, step by step, the recipe
-- that scores best per point at today's prices under the objective picked on the list's tabs
-- (Eye/Professions/Planner.lua: lowest cost, fastest, balanced, full resale), with how many
-- crafts, what they cost, and what has to be learned first. An optional spending limit keeps the
-- gold needed up front under it. On the right, the totals and the materials you still need after
-- what you own. "Add all to list" puts every step on the shopping list as its own recipe with its
-- craft count. Informational: it says what each way costs, nothing more.
local _, ns = ...
local W = ns.Widgets
local PV = {}
ns.PlanView = PV

local view, state = nil, { target = nil, prof = nil, plan = nil }

-- The objectives, as the tabs name them, and the line under the list that says what each counts.
PV.OBJECTIVES = {
  { "cost", "Lowest cost" }, { "fast", "Fastest" }, { "balanced", "Balanced" }, { "net", "Full resale" } }
PV.ABOUT = {
  cost = "Least gold for materials and recipes; sales not counted",
  fast = "Fewest crafts; the cheapest of equally fast recipes",
  balanced = "Counts sales the market takes in a few days, less cut and deposits",
  net = "Counts every craft as sold at today's price: a best case",
}
local function settings()
  local s = ns.db and ns.db.settings
  if s and type(s.planner) ~= "table" then s.planner = { objective = "cost", limit = 0, overtime = 0 } end
  return s and s.planner or { objective = "cost", limit = 0, overtime = 0 }
end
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
-- prices, trainers, merchants, owned). objective: one of Planner.OBJECTIVES (true = "balanced", as
-- the old sales switch); limit: most copper to spend up front (nil or 0 = none); bonus: extra
-- skill-up chance. Returns the plan (with cash, the gold it needs up front), or nil and why not.
function PV.Compute(prof, ctx, mine, target, objective, limit, bonus)
  if not (mine and mine.skill) then return nil, "Learn " .. prof .. " on this character to plan its skill-ups" end
  local recipes = ns.RecipeBook.Recipes(prof)
  local any = false
  for _, r in ipairs(recipes) do if r.yellow then any = true; break end end
  if not any then return nil, "Skill colours are not known: turn on OneForAll to plan skill-ups" end
  target = target or ns.Planner.Target(mine.skill, mine.max)
  if objective == true then objective = "balanced" elseif objective == false then objective = "cost" end
  local opts = {
    known = mine.known,
    cost = function(r) return (ns.ProfessionView.Materials(r, ctx)) end,
    value = function(r) return ns.ProfessionView.Value(r, ctx) end,
    resale = function(r) return ns.ProfessionView.Resale(r, ctx) end,
    learn = function(r) return ns.ProfessionView.Learn(r, ctx) end,
    objective = objective, bonus = bonus,
  }
  local price = function(id) return ctx.prices and (ns.Crafting.ReagentPrice(ctx.prices, id)) or nil end
  local cash = function(p) return (ns.Planner.Cash(p, ctx.owned, price)) end
  local plan = ns.Planner.Within(recipes, mine.skill, target, opts, limit, cash, ctx.owned, price)
  plan.target, plan.from, plan.max = target, mine.skill, mine.max
  plan.cash, plan.unpriced = ns.Planner.Cash(plan, ctx.owned, price)
  return plan
end

local function drawSide(plan, ctx)
  local d = view.side
  for _, r in ipairs(d.rows) do r:Hide() end
  local lines = {}
  if plan then
    lines[#lines + 1] = { "Skill", plan.from .. " to " .. plan.reached .. (plan.reached < plan.target and dim(" of " .. plan.target) or "") }
    local safe = plan.safe and plan.safe > plan.crafts and dim(" (" .. plan.safe .. " to be safe)") or ""
    lines[#lines + 1] = { "Crafts", tostring(plan.crafts) .. safe }
    lines[#lines + 1] = { "Materials", money(plan.cost) }
    if plan.learnCost > 0 then lines[#lines + 1] = { "Recipes to learn", money(plan.learnCost) } end
    lines[#lines + 1] = { "Gold up front, after what you own", money(plan.cash or 0) .. (plan.unpriced and dim(" +?") or "") }
    if plan.limit then
      local how = plan.within == "cut" and "runs out at " .. plan.reached or plan.within == "leaned" and "kept to it" or "fits"
      lines[#lines + 1] = { "Spending limit " .. money(plan.limit), how }
    end
    if plan.value > 0 then lines[#lines + 1] = { "The crafts sell for", money(plan.value) } end
    if plan.objective == "balanced" and plan.credit and plan.credit > 0 then
      lines[#lines + 1] = { "Sales counted", money(plan.credit) }
    elseif plan.objective == "net" and plan.value > 0 then
      local net = plan.cost + plan.learnCost - plan.value
      lines[#lines + 1] = { net < 0 and "Profit if all sell" or "Net of all sales", money(math.abs(net)) }
    end
    local mats = ns.Planner.Materials(plan, ctx.owned)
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
  local cfg = settings()
  local objective = PV.Objective()
  local limit = (cfg.limit or 0) > 0 and cfg.limit or nil
  local plan, why = PV.Compute(prof, ctx, mine, state.target, objective, limit, ns.ProfessionInfo.OvertimeBonus(cfg.overtime))
  state.plan = plan
  if not view.target:HasFocus() then view.target:SetText(plan and tostring(plan.target) or "") end
  if not view.limit:HasFocus() then view.limit:SetText(limit and tostring(math.floor(limit / 10000 + 0.5)) or "") end
  view.tabs:Select(objective)
  local note
  if plan and plan.stuck then
    note = "No recipe gives points at " .. plan.stuck .. " with known prices"
  elseif plan and plan.within == "cut" then
    note = "The spending limit runs out at " .. plan.reached .. ", on the cheapest way"
  elseif plan and plan.max and plan.target > plan.max then
    local nxt = ns.ProfessionInfo.NextRank(plan.max)
    note = "Past " .. plan.max .. " needs " .. (nxt and nxt.name or "the next rank") .. " from a trainer"
  elseif plan then
    note = PV.ABOUT[objective]
  end
  view.note:SetText(note and dim(note) or "")
  if plan and plan.within == "cut" and #plan.steps == 0 then why = "The spending limit does not cover the first step" end
  view.list:SetEmpty(why or "Already there")
  view.list:SetRows(plan and plan.steps or {})
  view.add:SetEnabled(plan ~= nil and #plan.steps > 0)
  drawSide(plan, ctx)
  return plan
end

function PV.SetTarget(n) state.target = tonumber(n) end
-- The objective: one of Planner.OBJECTIVES (kept in the settings).
function PV.SetObjective(o)
  for _, d in ipairs(PV.OBJECTIVES) do if d[1] == o then settings().objective = o end end
end
function PV.Objective()
  local o = settings().objective
  for _, d in ipairs(PV.OBJECTIVES) do if d[1] == o then return o end end
  return "cost"
end
-- The old sales switch: on is the balanced objective, off the lowest cost.
function PV.SetNet(on) PV.SetObjective(on and "balanced" or "cost") end
-- Most gold to spend up front (whole gold; nil or 0 = no limit).
function PV.SetLimit(gold)
  gold = tonumber(gold)
  settings().limit = (gold and gold > 0) and math.floor(gold * 10000 + 0.5) or 0
end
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
  v.list:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -56)
  v.list:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -(sideW + 8), 0)
  v.tabs = W.BoxTabs(v.list, PV.OBJECTIVES, 70, function(key) PV.SetObjective(key); redraw() end)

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
  v.limitLabel = W.Text(v, "GameFontHighlightSmall"); v.limitLabel:SetPoint("LEFT", v.target, "RIGHT", 18, 0)
  v.limitLabel:SetText("Spend at most")
  v.limit = CreateFrame("EditBox", nil, v, "InputBoxTemplate")
  v.limit:SetSize(48, 20); v.limit:SetAutoFocus(false); v.limit:SetNumeric(true)
  v.limit:SetPoint("LEFT", v.limitLabel, "RIGHT", 8, 0)
  v.limitUnit = W.Text(v, "GameFontHighlightSmall"); v.limitUnit:SetPoint("LEFT", v.limit, "RIGHT", 4, 0)
  v.limitUnit:SetText(dim("gold (empty: no limit)"))
  local function limitNow() local cur = settings().limit or 0; return cur > 0 and math.floor(cur / 10000 + 0.5) or nil end
  v.limit:SetScript("OnEnterPressed", function(self) PV.SetLimit(self:GetText()); self:ClearFocus(); redraw() end)
  v.limit:SetScript("OnEditFocusLost", function(self)
    if tonumber(self:GetText()) ~= limitNow() then PV.SetLimit(self:GetText()); redraw() end
  end)
  v.limit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  v.note = W.Text(v.list, "GameFontHighlightSmall"); v.note:SetPoint("BOTTOMLEFT", v.list, "BOTTOMLEFT", 10, 6)
  v.note:SetPoint("RIGHT", v.list, "RIGHT", -10, 0)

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
