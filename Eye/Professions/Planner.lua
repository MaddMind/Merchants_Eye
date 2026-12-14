-- Skill-up planner: a way, at today's prices, from your skill to a target. Pure: no WoW globals;
-- everything comes in as plain data and functions, so it is tested outside the game.
--
-- At each skill point it takes the recipe that scores best for that point under the chosen
-- objective. Every score starts from a craft's expected count for the point (1 / the chance the
-- craft gives a point, Eye/Professions/ProfessionInfo.lua) and, for a recipe not learned yet, its
-- learning cost spread over the points it can still give. Consecutive points on one recipe make a
-- step. The objectives (PL.OBJECTIVES):
--   cost      lowest upfront cost: materials and learning only; what the crafts sell for is shown,
--             never counted.
--   fast      fewest crafts; the cheapest of equally fast recipes.
--   balanced  counts what the crafts sell for, but only as far as it is believable: only as many
--             crafts as the market takes in PL.ABSORB_DAYS of its sales pace (half that when the
--             price may not hold), less the AH cut and the deposits that unsold posts lose, and
--             never more than PL.MAX_CREDIT of what a craft's materials cost. So a profitable
--             recipe is preferred, but a low chance still costs crafts and materials, and nothing
--             is credited for a pile the market will not buy.
--   net       most profit ("Most profit"): every sale the market takes counted in full (after the
--             AH cut and deposit risk), no 3/4 cap, so a profitable recipe can pay for the levelling.
--             Never more crafts than the market takes (PL.ABSORB_DAYS of your share of its pace):
--             the rest count only what a vendor pays, so 80 robes of a 12-a-day item are not
--             counted as 80 sales.
--
-- PL.Plan(recipes, from, to, opts) with opts = {
--   known = { [spellID] = true },
--   cost(recipe) -> copper a craft costs (nil = cannot be priced: not used),
--   value(recipe) -> copper a craft sells for after the cut, or nil (shown; counted by "net"),
--   resale(recipe) -> { each = copper a sold craft brings back after the cut and deposit risk,
--     units = how many crafts the market takes (nil = pace unknown: nothing counted), vendor =
--     what a vendor pays for one craft's output } or nil (counted by "balanced" and "net"; the
--     totals use it for every objective),
--   learn(recipe) -> { cost, kind, ... } as ProfessionView.Learn gives (nil cost = not to be had,
--     except a trainer recipe whose fee is not known yet, taken at 0 and marked feeUnknown),
--   objective = one of PL.OBJECTIVES (default "cost"; the old `net = true` means "balanced"),
--   bonus = extra skill-up chance (ProfessionInfo.OvertimeBonus),
--   weight = 0..1, how far to lean towards the lowest upfront cost (PL.Within sets it),
--   out = { [spellID] = true }: recipes the player left out (never planned on),
--   pins = { { spell, from, to } }: the player's own choice of recipe for skill from..to-1; at
--     those points it is used whenever it gives points, whatever the objective prefers; the
--     planner fills the rest. A pin whose recipe cannot be planned (no price) is skipped. }
-- Returns { steps = { { recipe, from, to, crafts, each, cost, learn (first use when not known),
--   credited (crafts whose sale was counted), sell (what one craft sells for), per (expected crafts per point) } }, reached,
--   crafts, safe (crafts that reach the target 9 times in 10), cost (materials), learnCost,
--   value (what the crafts the market takes sell for, after the cut), sold (how many), over (crafts
--   past what the market takes), vendorValue (what a vendor pays for those), credit (sales counted
--   by the objective), objective,
--   stuck (skill where nothing gives points) }. A step made by a pin has pinned = true.
local _, ns = ...
local PL = {}
ns.Planner = PL

PL.OBJECTIVES = { "cost", "fast", "balanced", "net" }
PL.ABSORB_DAYS = 3     -- sales counted for at most this many days of the market's pace
PL.MAX_CREDIT = 0.75   -- "balanced": sales cover at most this share of a craft's materials
PL.FAST = 1e7          -- "fast": a craft weighs more than any price (1000g)
PL.Z90 = 1.2816        -- one-sided 90%: crafts that reach the target 9 times in 10

local function learnable(r, opts)
  if opts.known and opts.known[r.spellID] then return 0, nil end
  local l = opts.learn and opts.learn(r) or nil
  if not l then return nil end
  if l.kind == "known" or l.kind == "start" then return 0, nil end
  if l.cost then return l.cost, l end
  if l.kind == "trainer" then return 0, l end -- fee unknown until a trainer is visited
  return nil -- a pattern with no price seen: a drop or quest reward, not planned on
end

local function objectiveOf(opts)
  local o = opts.objective
  if o == "cost" or o == "fast" or o == "balanced" or o == "net" then return o end
  return opts.net and "balanced" or "cost"
end
PL.Objective = objectiveOf

-- The recipes the planner can use: priced and learnable, each with what it costs and what selling
-- it counts under the objective. Shared by PL.Plan and PL.Options.
local function candidates(recipes, opts, obj)
  local cands = {}
  for _, r in ipairs(recipes or {}) do
    if r.yellow and r.grey and not (opts.out and opts.out[r.spellID]) then
      local each = opts.cost and opts.cost(r) or nil
      local lc, linfo = learnable(r, opts)
      if each and lc then
        local c = { r = r, each = each, learnCost = lc, learn = linfo, credit = 0, over = 0, units = 0, used = 0, value = 0 }
        -- What selling a craft brings (ProfessionView.Resale): only as many as the market takes
        -- (s.units); the crafts past them can only go to a vendor (s.vendor), never the AH price.
        local s = opts.resale and opts.resale(r) or nil
        c.sellEach, c.vendor = s and s.each or nil, s and s.vendor or 0
        c.units = (s and s.each and s.each > 0 and s.units and s.units > 0) and s.units or 0
        if obj == "balanced" then
          local cap = math.floor(each * PL.MAX_CREDIT)
          if c.units > 0 then c.credit = math.min(s.each, cap) end
          c.over = math.min(c.vendor, cap)
        elseif obj == "net" then
          if s then
            if c.units > 0 then c.credit = s.each end
            c.over = c.vendor
          elseif opts.value then -- no resale figures: every craft at its value (old callers)
            c.credit, c.units = opts.value(r) or 0, math.huge
          end
        end
        cands[#cands + 1] = c
      end
    end
  end
  return cands
end

function PL.Plan(recipes, from, to, opts)
  opts = opts or {}
  local PI = ns.ProfessionInfo
  local obj = objectiveOf(opts)
  local w = math.max(0, math.min(1, opts.weight or 0))
  local bonus = opts.bonus
  local cands = candidates(recipes, opts, obj)
  local pinAt = {}
  for _, pn in ipairs(opts.pins or {}) do
    for _, c in ipairs(cands) do
      if c.r.spellID == pn.spell then
        for k = math.max(from, pn.from or from), math.min(to, pn.to or to) - 1 do pinAt[k] = c end
      end
    end
  end
  local plan = { steps = {}, reached = from, crafts = 0, cost = 0, learnCost = 0, value = 0, credit = 0, objective = obj }
  local acquired, step = {}, nil
  for s = from, to - 1 do
    local best, bestScore, bestChance, bestCredit
    for _, c in ipairs(cands) do
      local chance = PI.Chance(s, c.r, bonus)
      if chance and chance > 0 then
        local n = 1 / chance
        local spread = 0
        if not acquired[c] and c.learnCost > 0 then
          spread = c.learnCost / math.max(1, math.min(c.r.grey, to) - s)
        end
        local cash = c.each * n + spread
        local score, credit = cash, 0
        if obj == "fast" then
          score = PL.FAST * n + cash
        elseif obj == "net" or obj == "balanced" then
          -- only the crafts the market still takes this point get the sale; the rest a vendor's price
          local left = math.max(0, c.units - c.used)
          credit = c.credit * math.min(n, left) + c.over * math.max(0, n - left)
          score = cash - credit
        end
        if w > 0 then score = (1 - w) * score + w * cash end
        if not bestScore or score < bestScore then best, bestScore, bestChance, bestCredit = c, score, chance, credit end
      end
    end
    local pinned = pinAt[s]
    if pinned then
      local chance = PI.Chance(s, pinned.r, bonus)
      if chance and chance > 0 then
        local n = 1 / chance
        local left = math.max(0, pinned.units - pinned.used)
        best, bestChance = pinned, chance
        bestCredit = (obj == "net" or obj == "balanced") and (pinned.credit * math.min(n, left) + pinned.over * math.max(0, n - left)) or 0
      else pinned = nil end
    end
    if not best then plan.stuck = s; break end
    if not (step and step.c == best and (step.pinned or false) == (pinned ~= nil)) then
      step = { c = best, recipe = best.r, from = s, to = s, exp = 0, var = 0, each = best.each, per = {}, credit = 0, pinned = pinned ~= nil or nil }
      if not acquired[best] and best.learn then
        step.learn = best.learn
        plan.learnCost = plan.learnCost + best.learnCost
      end
      acquired[best] = true
      plan.steps[#plan.steps + 1] = step
    end
    local n = 1 / bestChance
    step.exp = step.exp + n
    step.var = step.var + (1 - bestChance) / (bestChance * bestChance)
    step.per[#step.per + 1] = n
    step.credit = step.credit + bestCredit
    best.used = best.used + n
    step.to = s + 1
    plan.reached = s + 1
  end
  -- What the crafts sell for: only as many as the market takes (each recipe's units, shared by its
  -- steps in order) at the AH price after the cut; the rest at a vendor's price.
  local var, left = 0, {}
  plan.sold, plan.over, plan.vendorValue = 0, 0, 0
  for _, st in ipairs(plan.steps) do
    st.crafts = math.ceil(st.exp - 1e-9)
    st.cost = st.crafts * st.each
    plan.crafts = plan.crafts + st.crafts
    plan.cost = plan.cost + st.cost
    plan.credit = plan.credit + math.floor(st.credit + 0.5)
    var = var + st.var
    local c = st.c
    if left[c] == nil then left[c] = opts.resale and c.units or math.huge end
    st.sold = math.min(st.crafts, math.floor(left[c]))
    left[c] = left[c] - st.sold
    st.over = st.crafts - st.sold
    st.credited = (obj == "balanced" or obj == "net") and c.credit > 0 and st.sold or 0
    local v = opts.value and opts.value(st.recipe) or nil
    st.sell = v
    if v then plan.value = plan.value + v * st.sold end
    plan.sold = plan.sold + (v and st.sold or 0)
    plan.over = plan.over + st.over
    plan.vendorValue = plan.vendorValue + st.over * (c.vendor or 0)
    st.c, st.exp, st.var, st.credit = nil, nil, nil, nil
  end
  plan.safe = plan.crafts + math.ceil(PL.Z90 * math.sqrt(var) - 1e-9)
  return plan
end

-- The recipes that could make a step from..to-1: every one the planner can use (priced and
-- learnable, left-out ones too, marked out) that gives a point at `from`, with what it would take
-- on its own: { { recipe, crafts, to (it gives points up to here, at most the step's end), cost
-- (materials, plus learning when not known), each (cost a point), learn, out } }, cheapest a point first.
-- had = { [spellID] = true }: recipes the plan already learns before this step (not paid again).
function PL.Options(recipes, from, to, opts, had)
  opts = opts or {}
  local PI = ns.ProfessionInfo
  local all = {}
  for k, v in pairs(opts) do all[k] = v end
  all.out = nil
  local out = {}
  for _, c in ipairs(candidates(recipes, all, objectiveOf(opts))) do
    local n, s = 0, from
    while s < to do
      local chance = PI.Chance(s, c.r, opts.bonus)
      if not (chance and chance > 0) then break end
      n, s = n + 1 / chance, s + 1
    end
    if s > from then
      local crafts = math.ceil(n - 1e-9)
      local paid = had and had[c.r.spellID]
      local cost = crafts * c.each + (paid and 0 or c.learnCost)
      out[#out + 1] = { recipe = c.r, crafts = crafts, to = s, cost = cost, each = cost / (s - from), learn = not paid and c.learn or nil,
        out = (opts.out and opts.out[c.r.spellID]) and true or nil }
    end
  end
  table.sort(out, function(a, b)
    if a.each ~= b.each then return a.each < b.each end
    return (a.recipe.spellID or 0) < (b.recipe.spellID or 0)
  end)
  return out
end

-- What the plan costs in gold to start: the materials still to buy after what you own (each
-- counted once across the plan) and the recipes to learn. price(itemID) -> unit copper or nil.
-- Returns copper, and true when some material has no price (left out of the sum).
function PL.Cash(plan, owned, price)
  local total, unpriced = plan.learnCost or 0, false
  for _, m in ipairs(PL.Materials(plan, owned)) do
    if m.missing > 0 then
      local unit = price and price(m.id) or nil
      if unit then total = total + unit * m.missing else unpriced = true end
    end
  end
  return total, unpriced
end

-- The plan cut where `budget` runs out: crafts in order, learning first, materials you own used
-- up before any are bought. Returns a new plan (reached is the last point the crafts made can be
-- expected to give), or the plan itself when the budget covers it.
function PL.Cut(plan, budget, owned, price)
  local pool, spent = {}, 0
  local function have(id) if pool[id] == nil then pool[id] = owned and owned(id) or 0 end return pool[id] end
  local out = { steps = {}, reached = plan.from or (plan.steps[1] and plan.steps[1].from) or plan.reached, crafts = 0,
    cost = 0, learnCost = 0, value = 0, credit = 0, objective = plan.objective, cut = true }
  for _, st in ipairs(plan.steps) do
    local lc = st.learn and st.learn.cost or 0
    if spent + lc > budget then break end
    local made = 0
    for _ = 1, st.crafts do
      local need = 0
      for _, m in ipairs(st.recipe.reagents or {}) do
        local buy = math.max(0, m.qty - have(m.id))
        need = need + buy * (price and price(m.id) or 0)
      end
      if spent + lc + need > budget then break end
      spent = spent + need
      for _, m in ipairs(st.recipe.reagents or {}) do pool[m.id] = math.max(0, have(m.id) - m.qty) end
      made = made + 1
    end
    if made == 0 then break end
    spent = spent + lc
    -- the points those crafts can be expected to give
    local pts, sum = 0, 0
    for _, n in ipairs(st.per or {}) do
      if sum + n > made + 1e-9 then break end
      sum, pts = sum + n, pts + 1
    end
    if pts == 0 then break end
    local copy = {}
    for k, v in pairs(st) do copy[k] = v end
    copy.to, copy.crafts, copy.cost = st.from + pts, made, made * st.each
    out.steps[#out.steps + 1] = copy
    out.reached, out.crafts, out.cost = copy.to, out.crafts + made, out.cost + copy.cost
    out.learnCost = out.learnCost + lc
    out.value = out.value + (st.sell or 0) * made
    if made < st.crafts or pts < st.to - st.from then break end
  end
  out.safe = out.crafts
  if #out.steps == #plan.steps and out.reached == plan.reached then return plan end
  return out
end

-- A plan that keeps its upfront cost within `limit` (copper; nil or 0 = no limit). The chosen
-- objective is kept as far as it fits: the plan leans towards the lowest upfront cost only as
-- much as it has to. When even the cheapest way costs more, it is cut where the money runs out.
-- cash(plan) -> copper (PL.Cash). Sets plan.limit and plan.within: "fits" | "leaned" | "cut".
PL.LEAN_STEPS = 6
-- A recipe's prices, asked once however many plans are tried.
local function memo(fn)
  if not fn then return nil end
  local seen = {}
  return function(r)
    local v = seen[r]
    if v == nil then v = { fn(r) }; seen[r] = v end
    return v[1]
  end
end
function PL.Within(recipes, from, to, opts, limit, cash, owned, price)
  if not (limit and limit > 0) then return PL.Plan(recipes, from, to, opts) end
  local o = {}
  for k, v in pairs(opts) do o[k] = v end
  o.cost, o.value, o.resale, o.learn = memo(opts.cost), memo(opts.value), memo(opts.resale), memo(opts.learn)
  local plan = PL.Plan(recipes, from, to, o)
  plan.limit = limit
  if cash(plan) <= limit then plan.within = "fits"; return plan end
  o.weight = 1
  local cheapest = PL.Plan(recipes, from, to, o)
  cheapest.limit = limit
  if objectiveOf(opts) ~= "cost" and cash(cheapest) <= limit then
    -- the least lean that fits (a few halvings; each plan is a few milliseconds)
    local lo, hi, best = 0, 1, cheapest
    for _ = 1, PL.LEAN_STEPS do
      local mid = (lo + hi) / 2
      o.weight = mid
      local p = PL.Plan(recipes, from, to, o)
      if cash(p) <= limit then hi, best = mid, p else lo = mid end
    end
    best.limit, best.within, best.objective = limit, "leaned", objectiveOf(opts)
    return best
  end
  if cash(cheapest) <= limit then cheapest.within = "fits"; return cheapest end
  local cut = PL.Cut(cheapest, limit, owned, price)
  cut.from, cut.limit, cut.within, cut.objective = from, limit, "cut", objectiveOf(opts)
  return cut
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
