-- The skill-up plan on a profession's page: from your skill to a target, step by step, the recipe
-- that scores best per point at today's prices under the objective picked on the list's tabs
-- (Eye/Professions/Planner.lua: lowest cost, fastest, balanced, full resale), with how many
-- crafts, what they cost, and what has to be learned first. An optional spending limit keeps the
-- gold needed up front under it. On the right, the totals and the materials you still need after
-- what you own. "Add all to list" puts every step on the shopping list as its own recipe with its
-- craft count. Informational: it says what each way costs, nothing more.
--
-- The plan can be the player's own (opt-in): click a step, then on the side's "Swap" tab pick
-- another recipe for its points or leave its recipe out; the planner fills the rest around those
-- choices. Saved per character and profession (Skills record: custom = { out, pins }); "Reset to
-- suggested" drops them.
local _, ns = ...
local W = ns.Widgets
local PV = {}
ns.PlanView = PV

local view, state = nil, { target = nil, prof = nil, plan = nil, side = "cost", pickFrom = nil }

-- The objectives, as the tabs name them, and the line under the list that says what each counts.
PV.OBJECTIVES = {
  { "cost", "Lowest cost" }, { "fast", "Fastest" }, { "balanced", "Balanced" }, { "net", "Most profit" } }
PV.ABOUT = {
  cost = "Least gold for materials and recipes; sales not counted",
  fast = "Fewest crafts; the cheapest of equally fast recipes",
  balanced = "Counts sales the market takes in a few days, less cut and deposits",
  net = "Counts every sale the market takes in a few days; the rest at vendor price",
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

-- The step's recipe, marked when it is the player's own choice (a swap).
local function stepLabel(st)
  return stepName(st) .. (st.pinned and dim(" (yours)") or "")
end

PV.StepName, PV.LearnText, PV.StepLabel = stepName, learnText, stepLabel

-- The player's own changes to a profession's plan on this character: { out = { [spellID] = true },
-- pins = { { spell, from, to } } } kept on its Skills record (nil when the profession is not
-- learned here). make = create it when missing.
function PV.Custom(prof, make)
  local mine = ns.ProfessionsWindow and ns.ProfessionsWindow.Mine(prof)
  if not mine then return nil end
  local c = mine.custom
  if type(c) ~= "table" then
    if not make then return nil end
    c = {}; mine.custom = c
  end
  c.out = type(c.out) == "table" and c.out or {}
  c.pins = type(c.pins) == "table" and c.pins or {}
  return c
end
-- How many swaps and left-out recipes the changes hold (pins already passed by `skill` not counted).
function PV.Changes(c, skill)
  if type(c) ~= "table" then return 0, 0 end
  local swaps, out = 0, 0
  for _, pn in ipairs(type(c.pins) == "table" and c.pins or {}) do if not (skill and pn.to <= skill) then swaps = swaps + 1 end end
  for _ in pairs(type(c.out) == "table" and c.out or {}) do out = out + 1 end
  return swaps, out
end
local function dropPins(c, keep)
  local kept = {}
  for _, pn in ipairs(c.pins) do if keep(pn) then kept[#kept + 1] = pn end end
  c.pins = kept
end
-- Use recipe `spell` for the skill points from..to-1 (a step's): replaces earlier swaps there and
-- brings the recipe back if it was left out.
function PV.Swap(prof, from, to, spell)
  local c = PV.Custom(prof, true)
  if not (c and from and to and spell) then return false end
  dropPins(c, function(pn) return pn.to <= from or pn.from >= to end)
  c.pins[#c.pins + 1] = { spell = spell, from = from, to = to }
  c.out[spell] = nil
  return true
end
-- Never plan on recipe `spell` (and forget swaps to it).
function PV.LeaveOut(prof, spell)
  local c = PV.Custom(prof, true)
  if not (c and spell) then return false end
  c.out[spell] = true
  dropPins(c, function(pn) return pn.spell ~= spell end)
  return true
end
-- Back to the suggested plan: every swap and left-out recipe dropped.
function PV.Reset(prof)
  local mine = ns.ProfessionsWindow and ns.ProfessionsWindow.Mine(prof)
  if mine then mine.custom = nil end
end

local COLUMNS = {
  { key = "skill", label = "Skill", width = 54, tip = "The skill points this step covers.", text = function(st) return st.from .. "-" .. st.to end, sort = function(st) return st.from end },
  { key = "name", label = "Recipe", width = 100, fit = true, text = stepLabel, sort = function(st) return st.from end },
  { key = "crafts", label = "Crafts", width = 40, justify = "RIGHT", tip = "How many crafts the step expects, from the recipe's skill-up chance.", text = function(st) return tostring(st.crafts) end, sort = function(st) return st.crafts end },
  { key = "cost", label = "Cost", width = 64, justify = "RIGHT", tip = "The step's materials at today's prices (what you own included).", text = function(st) return money(st.cost) end, sort = function(st) return st.cost end },
  { key = "learn", label = "Learn", width = 96, tip = "Where to get the recipe and what it costs, when you don't know it yet.", text = learnText, sort = function(st) return st.learn and (st.learn.cost or 0) or -1 end },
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
  if not any then return nil, "Eye has no skill colours for " .. prof .. ", so it cannot plan its skill-ups" end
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
  -- the player's own changes (PV.Custom), only the swaps still ahead
  local c = type(mine.custom) == "table" and mine.custom or nil
  if c then
    opts.out = type(c.out) == "table" and c.out or nil
    local pins = {}
    for _, pn in ipairs(type(c.pins) == "table" and c.pins or {}) do if pn.to > mine.skill then pins[#pins + 1] = pn end end
    opts.pins = pins
  end
  local price = function(id) return ctx.prices and (ns.Crafting.ReagentPrice(ctx.prices, id)) or nil end
  local cash = function(p) return (ns.Planner.Cash(p, ctx.owned, price)) end
  local plan = ns.Planner.Within(recipes, mine.skill, target, opts, limit, cash, ctx.owned, price)
  plan.target, plan.from, plan.max = target, mine.skill, mine.max
  plan.cash, plan.unpriced = ns.Planner.Cash(plan, ctx.owned, price)
  plan.swaps, plan.left = PV.Changes(c, mine.skill)
  plan.recipes, plan.opts = recipes, opts
  return plan
end

-- The side: two headline cards (gold up front, crafts), then the details behind tabs: what it
-- costs (a sum), the materials to get, and where to learn the recipes.
PV.SIDE_VIEWS = { { "cost", "Cost" }, { "mats", "Materials" }, { "learn", "Learn" }, { "swap", "Swap" } }
local function sideRows(plan, ctx)
  local out = {}
  if state.side == "mats" then
    for _, m in ipairs(ns.Planner.Materials(plan, ctx.owned)) do
      local nm = ns.Items.Label(m.id) or ("Item " .. m.id)
      out[#out + 1] = { m.qty .. "x " .. nm, m.missing > 0 and (m.missing .. " to get") or rgb({ 0.3, 0.9, 0.3 }, "have"),
        "Needed for the whole plan: " .. m.qty .. ". " .. (m.missing > 0 and ("You have " .. (m.qty - m.missing) .. ", so " .. m.missing .. " to buy or make.") or "You have them all.") }
    end
    if #out == 0 then out[1] = { "No materials needed", "" } end
    return out
  elseif state.side == "learn" then
    for _, st in ipairs(plan.steps) do
      local l = st.learn
      local place = l and ((l.trainer) or (l.vendors and l.vendors[1] and l.vendors[1].merchant))
      if place then
        out[#out + 1] = { place.name or "?", place.zone or dim("?"), "Teaches " .. stepName(st) .. ": the nearest place you know of." }
      end
    end
    if #out == 0 then out[1] = { "Nothing to learn for this plan", "" } end
    return out
  end
  out[#out + 1] = { "Materials, all crafts", money(plan.cost), "Every craft's materials at today's prices, including ones you already own." }
  if plan.learnCost > 0 then out[#out + 1] = { "Recipes to learn", money(plan.learnCost), "What the trainers and vendors charge for the recipes the plan learns." } end
  out[#out + 1] = { "Total cost", money(plan.cost + plan.learnCost), "Materials and recipes together, at today's prices. Gold up front (above) is less: it leaves out what you own.", sum = true }
  if plan.limit then
    local how = plan.within == "cut" and "runs out at " .. plan.reached or plan.within == "leaned" and "kept to it" or "fits"
    out[#out + 1] = { "Spending limit " .. money(plan.limit), how, "The most gold up front you set. The plan stops or leans cheaper to stay within it." }
  end
  if plan.value > 0 or (plan.over or 0) > 0 then
    out[#out + 1] = { head = "If you sell the crafts" }
    local days = ns.Planner.ABSORB_DAYS
    out[#out + 1] = { "AH sales, after cut" .. ((plan.over or 0) > 0 and (" (" .. plan.sold .. ")") or ""), money(plan.value),
      "What the crafts the market takes in about " .. days .. " days would bring on the AH after its cut, at today's prices: "
        .. "half of each item's daily sales (other sellers sell to the same buyers), less when the price may not hold. An estimate, and not part of the cost above.", quiet = true }
    if (plan.over or 0) > 0 then
      out[#out + 1] = { plan.over .. " more than sells: vendor", money(plan.vendorValue),
        "Crafts past what the market takes in about " .. days .. " days. Counted only at what a vendor pays: dumping them on the AH would push the price down.", quiet = true }
    end
    if plan.objective == "balanced" and plan.credit and plan.credit > 0 then
      out[#out + 1] = { "Sales counted", money(plan.credit), "The part of the sales the Balanced plan counts against the cost (only items that sell steadily, at most 3/4 of a craft's materials).", quiet = true }
    elseif plan.objective == "net" then
      local net = plan.cost + plan.learnCost - plan.value - (plan.vendorValue or 0)
      out[#out + 1] = { net < 0 and "Profit if these sell" or "Cost after these sales", money(math.abs(net)),
        "Total cost less the AH sales and vendor value above. Assumes prices hold while you sell.", quiet = true }
    end
  end
  return out
end

-- The step picked in the list (by the skill it starts at, so a swap keeps it picked), or nil.
local function picked(plan)
  if not (plan and state.pickFrom) then return nil end
  for _, st in ipairs(plan.steps) do
    if state.pickFrom >= st.from and state.pickFrom < st.to then return st end
  end
  return nil
end
PV.Picked = function() return picked(state.plan) end

-- The Swap tab: the picked step's other recipes (Planner.Options), Leave out and Reset.
local function drawSwap(plan)
  local sw = view.side.swap
  local st = picked(plan)
  sw.step = st
  if st then
    W.Fit(sw.title, "Skill " .. st.from .. "-" .. st.to .. ": " .. stepLabel(st))
    W.Fit(sw.sub, dim("Click a recipe to use it for these points"))
    local had = {}
    for _, o in ipairs(plan.steps) do if o.from < st.from then had[o.recipe.spellID] = true end end
    sw.options = ns.Planner.Options(plan.recipes, st.from, st.to, plan.opts, had)
    sw.list:SetEmpty("No other recipe gives points here")
  else
    W.Fit(sw.title, "Make the plan your own")
    W.Fit(sw.sub, dim("Click a step in the plan to swap its recipe"))
    sw.options = {}
    sw.list:SetEmpty("Pick a step first")
  end
  sw.list:SetRows(sw.options)
  sw.leave:SetEnabled(st ~= nil)
  sw.reset:SetEnabled((plan.swaps or 0) + (plan.left or 0) > 0)
end

local function drawSide(plan, ctx)
  local d = view.side
  d.tabs:Select(state.side)
  d.box:SetShown(plan ~= nil)
  for _, c in ipairs(d.cards) do c:SetShown(plan ~= nil) end
  local swapping = plan ~= nil and state.side == "swap"
  d.swap:SetShown(swapping)
  view.add:SetShown(not swapping); view.status:SetShown(not swapping)
  if not plan then d.sum:Hide(); return end
  d.cards[1]:Set("Interface\\Icons\\INV_Misc_Coin_02", money(plan.cash or 0) .. (plan.unpriced and dim(" +?") or ""), "gold up front, after what you own", nil, nil, nil,
    "What you need to start: the materials still to buy after what you own, and the recipes to learn, at today's prices."
      .. (plan.unpriced and " +? : some materials have no price and are left out." or ""))
  local safe = plan.safe and plan.safe > plan.crafts and (", " .. plan.safe .. " to be safe") or ""
  d.cards[2]:Set("Interface\\Icons\\INV_Misc_Note_01", plan.crafts .. (plan.crafts == 1 and " craft" or " crafts"),
    "skill " .. plan.from .. " to " .. plan.reached .. (plan.reached < plan.target and (" of " .. plan.target) or "") .. safe, nil, nil, nil,
    "How many crafts the plan expects. Skill-ups are chancy: \"to be safe\" is enough crafts 9 times in 10.")
  if swapping then d.sum:Hide(); drawSwap(plan) else d.sum:Set(sideRows(plan, ctx), 10, -10) end
end

-- The plan with the saved settings (objective, spending limit, Working Overtime) and the target
-- typed on this profession's page, if any: what the Professions tab and the panel beside the game's
-- profession window both show. Returns plan, why-not, objective, limit.
function PV.PlanFor(prof, ctx, mine)
  local cfg = settings()
  local objective = PV.Objective()
  local limit = (cfg.limit or 0) > 0 and cfg.limit or nil
  local target = state.prof == prof and state.target or nil
  local plan, why = PV.Compute(prof, ctx, mine, target, objective, limit, ns.ProfessionInfo.OvertimeBonus(cfg.overtime))
  return plan, why, objective, limit
end

function PV.Draw(prof, ctx, mine)
  if not view then return end
  if prof ~= state.prof then state.prof, state.target, state.pickFrom = prof, nil, nil end
  local plan, why, objective, limit = PV.PlanFor(prof, ctx, mine)
  state.plan = plan
  if not view.target:HasFocus() then view.target:SetText(plan and tostring(plan.target) or "") end
  if not view.limit:HasFocus() then view.limit:SetText(limit and tostring(math.floor(limit / 10000 + 0.5)) or "") end
  view.tabs:Select(objective)
  local note
  if plan and plan.stuck then
    note = "No recipe gives points at " .. plan.stuck .. " with known prices"
      .. ((plan.left or 0) > 0 and " (Reset plan undoes left out)" or "")
  elseif plan and plan.within == "cut" then
    note = "The spending limit runs out at " .. plan.reached .. ", on the cheapest way"
  elseif plan and plan.max and plan.target > plan.max then
    local nxt = ns.ProfessionInfo.NextRank(plan.max)
    note = "Past " .. plan.max .. " needs " .. (nxt and nxt.name or "the next rank") .. " from a trainer"
  elseif plan and (plan.swaps + plan.left) > 0 then
    local bits = {}
    if plan.swaps > 0 then bits[#bits + 1] = plan.swaps .. (plan.swaps == 1 and " swap" or " swaps") end
    if plan.left > 0 then bits[#bits + 1] = plan.left .. " left out" end
    note = "Your plan: " .. table.concat(bits, ", ") .. "; the rest is " .. (PV.Name(objective) or "suggested"):lower()
  elseif plan then
    note = PV.ABOUT[objective]
  end
  view.note:SetText(note and dim(note) or "")
  if plan and plan.within == "cut" and #plan.steps == 0 then why = "The spending limit does not cover the first step" end
  if plan and plan.stuck and #plan.steps == 0 then why = why or "Nothing to plan from here" end
  view.list:SetEmpty(why or "Already there")
  view.list:SetRows(plan and plan.steps or {})
  view.add:SetEnabled(plan ~= nil and #plan.steps > 0)
  drawSide(plan, ctx)
  return plan
end

function PV.SetTarget(n) state.target = tonumber(n) end
-- An objective's name as its tab shows it.
function PV.Name(o) for _, d in ipairs(PV.OBJECTIVES) do if d[1] == o then return d[2] end end end
-- Picks a step (the Swap tab shows its other recipes); nil = none.
function PV.Pick(st)
  state.pickFrom = st and st.from or nil
  if st then state.side = "swap" end
end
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
-- The side box's tab: "cost", "mats" or "learn".
function PV.SetSide(k) state.side = k or "cost" end

-- Uses an option from the Swap tab (Planner.Options) for the picked step's points.
function PV.Choose(o)
  local st = picked(state.plan)
  if not (st and o and state.prof) then return false end
  if o.recipe == st.recipe and not o.out then return false end
  return PV.Swap(state.prof, st.from, st.to, o.recipe.spellID)
end

-- Every step onto the shopping list, each recipe with its craft count.
function PV.AddAll(plan, status)
  plan = plan or state.plan
  if not plan then return 0 end
  local n = 0
  for _, st in ipairs(plan.steps) do
    local r = st.recipe
    local _, crafts = ns.ListWindow.AddRecipe({ recipeID = r.spellID, outputID = r.itemID, crafts = st.crafts, reagents = r.reagents })
    if crafts > 0 then n = n + 1 end
  end
  local fs = status or (view and view.status)
  if fs then fs:SetText(n .. (n == 1 and " recipe" or " recipes") .. " added to \"" .. ns.Lists.DEFAULT .. "\"") end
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
    item = function(st) return st.recipe.itemID end,
    onClick = function(st) PV.Pick(st); redraw() end,
    selected = function(st) return picked(state.plan) == st end })
  v.list:SetPoint("TOPLEFT", v, "TOPLEFT", 0, -56)
  v.list:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -(sideW + 8), 0)
  v.tabs = W.BoxTabs(v.list, PV.OBJECTIVES, 70, function(key) PV.SetObjective(key); redraw() end)

  v.targetLabel = W.Text(v, "GameFontHighlightSmall"); v.targetLabel:SetPoint("TOPLEFT", v, "TOPLEFT", 2, -6)
  v.targetLabel:SetText("Plan to skill")
  v.target = W.Edit(v)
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
  v.limit = W.Edit(v)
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

  -- The side column: two headline cards level with the list's tabs, then the details box with
  -- its own tabs (Cost / Materials / Learn) on its top edge.
  local col = CreateFrame("Frame", nil, v)
  col:SetPoint("TOPLEFT", v.list, "TOPRIGHT", 8, 26); col:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, 0)
  v.side = { cards = {} }
  for i = 1, 2 do
    local c = W.Card(col, nil, 40)
    c:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -(i - 1) * 45); c:SetPoint("RIGHT", col, "RIGHT", 0, 0)
    c.icon:SetSize(26, 26); c.value:SetFontObject("GameFontHighlight")
    c:Hide(); v.side.cards[i] = c
  end
  local box = W.Box(col)
  box:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -(2 * 45 + 26)); box:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
  v.side.box = box
  v.side.tabs = W.BoxTabs(box, PV.SIDE_VIEWS, 50, function(k) state.side = k; redraw() end)
  v.side.sum = W.SumRows(box, 14, 1)
  v.add = W.Button(box, "Add all to list", 120, function() PV.AddAll() end)
  v.add:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 10)
  v.status = W.Text(box, "GameFontHighlightSmall"); v.status:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 12, 36)
  v.status:SetPoint("RIGHT", box, "RIGHT", -10, 0)

  -- The Swap tab: the picked step, the recipes that could make it instead, Leave out and Reset.
  local sw = CreateFrame("Frame", nil, box)
  sw:SetAllPoints(box); sw:Hide()
  v.side.swap = sw
  sw.title = W.Text(sw, "GameFontNormal"); sw.title:SetPoint("TOPLEFT", sw, "TOPLEFT", 10, -10); sw.title:SetPoint("RIGHT", sw, "RIGHT", -10, 0)
  sw.sub = W.Text(sw, "GameFontHighlightSmall"); sw.sub:SetPoint("TOPLEFT", sw.title, "BOTTOMLEFT", 0, -4); sw.sub:SetPoint("RIGHT", sw, "RIGHT", -10, 0)
  local function optName(o)
    local st = sw.step
    local c = ns.ProfessionInfo.COLOURS[ns.ProfessionInfo.Colour(st and st.from or 1, o.recipe) or "grey"]
    local r = o.recipe
    local name = rgb(c, r.name or (r.itemID and ns.Items.Label(r.itemID)) or ("Recipe " .. r.spellID))
    if o.out then name = name .. dim(" (left out)") elseif st and o.to < st.to then name = name .. dim(" to " .. o.to) end
    return name
  end
  sw.list = W.Table(sw, { sort = "each", columns = {
      { key = "name", label = "Recipe", width = 90, fit = true, text = optName, sort = function(o) return o.recipe.name or "" end },
      { key = "crafts", label = "Crafts", width = 36, justify = "RIGHT", tip = "Crafts this recipe needs for the step's points (or as many as it gives, when it turns grey first).",
        text = function(o) return tostring(o.crafts) end, sort = function(o) return o.crafts end },
      { key = "each", label = "Cost", width = 52, justify = "RIGHT", tip = "Materials for those crafts at today's prices, plus learning it when you don't know it yet. Sorted by cost a point.",
        text = function(o) return short(o.cost) end, sort = function(o) return o.each end } },
    icon = function(o) return o.recipe.itemID and W.Icon(o.recipe.itemID) or nil end,
    item = function(o) return o.recipe.itemID end,
    onClick = function(o) PV.Choose(o); redraw() end,
    selected = function(o) return sw.step ~= nil and sw.step.recipe == o.recipe end })
  sw.list:SetPoint("TOPLEFT", sw, "TOPLEFT", 4, -44)
  sw.list:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -4, 40)
  sw.leave = W.Button(sw, "Leave out", 90, function() if sw.step then PV.LeaveOut(state.prof, sw.step.recipe.spellID); redraw() end end)
  sw.leave:SetPoint("BOTTOMLEFT", sw, "BOTTOMLEFT", 10, 10)
  W.Tip(sw.leave, "Leave out", "Never plan on this step's recipe: the planner picks the next best for its points. Reset brings it back.")
  sw.reset = W.Button(sw, "Reset plan", 96, function() PV.Reset(state.prof); redraw() end)
  sw.reset:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -10, 10)
  W.Tip(sw.reset, "Reset plan", "Back to the suggested plan: every swap and left-out recipe for this profession on this character is dropped.")
  return v
end

return PV
