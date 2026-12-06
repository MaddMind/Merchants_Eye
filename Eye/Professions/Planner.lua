-- Skill-up planner: the cheapest way, at today's prices, from your skill to a target. Pure: no WoW
-- globals; everything comes in as plain data and functions, so it is tested outside the game.
--
-- At each skill point it takes the recipe with the lowest expected cost for that point: a craft's
-- cost divided by the chance the craft gives a point (Eye/Professions/ProfessionInfo.lua), plus,
-- for a recipe not learned yet, its learning cost spread over the points it can still give. With
-- `net` on, what a craft sells for after the AH cut is taken off its cost (crafts you can sell back
-- cost less). Consecutive points on one recipe make a step.
--
-- PL.Plan(recipes, from, to, opts) with opts = {
--   known = { [spellID] = true },
--   cost(recipe) -> copper a craft costs (nil = cannot be priced: not used),
--   value(recipe) -> copper a craft sells for after the cut, or nil (only with net),
--   learn(recipe) -> { cost, kind, ... } as ProfessionView.Learn gives (nil cost = not to be had,
--     except a trainer recipe whose fee is not known yet, taken at 0 and marked feeUnknown),
--   net = bool }
-- Returns { steps = { { recipe, from, to, crafts, each, cost, learn (first use when not known),
--   chance } }, reached, crafts, cost (materials), learnCost, value, stuck (skill where nothing gives
--   points) }.
local _, ns = ...
local PL = {}
ns.Planner = PL

local function learnable(r, opts)
  if opts.known and opts.known[r.spellID] then return 0, nil end
  local l = opts.learn and opts.learn(r) or nil
  if not l then return nil end
  if l.kind == "known" or l.kind == "start" then return 0, nil end
  if l.cost then return l.cost, l end
  if l.kind == "trainer" then return 0, l end -- fee unknown until a trainer is visited
  return nil -- a pattern with no price seen: a drop or quest reward, not planned on
end

function PL.Plan(recipes, from, to, opts)
  opts = opts or {}
  local PI = ns.ProfessionInfo
  local cands = {}
  for _, r in ipairs(recipes or {}) do
    if r.yellow and r.grey then
      local each = opts.cost and opts.cost(r) or nil
      local lc, linfo = learnable(r, opts)
      if each and lc then
        local net = each
        if opts.net and opts.value then
          local v = opts.value(r)
          -- A profitable craft counts as free, never as a gain: selling more of it is not a reason
          -- to craft more, the market only takes so many.
          if v then net = math.max(0, each - v) end
        end
        cands[#cands + 1] = { r = r, each = each, net = net, learnCost = lc, learn = linfo }
      end
    end
  end
  local plan = { steps = {}, reached = from, crafts = 0, cost = 0, learnCost = 0, value = 0 }
  local acquired, step = {}, nil
  for s = from, to - 1 do
    local best, bestCost, bestChance
    for _, c in ipairs(cands) do
      local chance = PI.Chance(s, c.r)
      if chance and chance > 0 then
        local per = c.net / chance
        if not acquired[c] and c.learnCost > 0 then
          local span = math.max(1, math.min(c.r.grey, to) - s)
          per = per + c.learnCost / span
        end
        if not bestCost or per < bestCost then best, bestCost, bestChance = c, per, chance end
      end
    end
    if not best then plan.stuck = s; break end
    if not (step and step.c == best) then
      step = { c = best, recipe = best.r, from = s, to = s, exp = 0, each = best.each }
      if not acquired[best] and best.learn then
        step.learn = best.learn
        plan.learnCost = plan.learnCost + best.learnCost
      end
      acquired[best] = true
      plan.steps[#plan.steps + 1] = step
    end
    step.exp = step.exp + 1 / bestChance
    step.to = s + 1
    plan.reached = s + 1
  end
  for _, st in ipairs(plan.steps) do
    st.crafts = math.ceil(st.exp - 1e-9)
    st.cost = st.crafts * st.each
    st.chance = nil
    plan.crafts = plan.crafts + st.crafts
    plan.cost = plan.cost + st.cost
    local v = opts.value and opts.value(st.recipe) or nil
    if v then plan.value = plan.value + v * st.crafts end
    st.c, st.exp = nil, nil
  end
  return plan
end

-- Every material the plan needs: { { id, qty, have, missing } }, most needed first.
-- owned(itemID) -> count you have (counted once across the plan).
function PL.Materials(plan, owned)
  local need, order = {}, {}
  for _, st in ipairs(plan.steps or {}) do
    for _, m in ipairs(st.recipe.reagents or {}) do
      if not need[m.id] then need[m.id] = 0; order[#order + 1] = m.id end
      need[m.id] = need[m.id] + m.qty * st.crafts
    end
  end
  local out = {}
  for _, id in ipairs(order) do
    local have = owned and owned(id) or 0
    out[#out + 1] = { id = id, qty = need[id], have = have, missing = math.max(0, need[id] - have) }
  end
  table.sort(out, function(a, b) if a.qty ~= b.qty then return a.qty > b.qty end return a.id < b.id end)
  return out
end

-- The default target: the current cap, or the next 25 points when already at it.
function PL.Target(skill, max)
  if not skill then return nil end
  if max and skill < max then return max end
  return skill + 25
end

return PL
