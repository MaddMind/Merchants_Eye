-- The skill-up plan beside the game's profession window: the recipe panel's "Skill-up plan" tab
-- (Eye/Crafting/DetailPanel.lua). The same plan as the Professions tab (PlanView.PlanFor: its
-- objective, spending limit and target), worked out from the skill the open window shows, so it
-- moves on as you craft. On top: skill and how far to go, then two headline figures (crafts left,
-- gold up front). The steps, the one you are on first; the picked step's materials (in your bags
-- against what the step needs) and Craft / Craft N for it. Details stay in the Professions tab
-- ("Full plan"). Informational: it says what the plan is, never where to go.
local _, ns = ...
local W = ns.Widgets
local On = ns.Modules.On("professions")
local PP = {}
ns.PlanPanel = PP

local pane
local pickedSpell -- the step picked by a click (by recipe); nil = the step you are on
local MATS = 5    -- material rows in the step box

local function dim(s) return "|cff888888" .. s .. "|r" end
local function rgb(c, s) return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, s) end
local GOOD, WARN = { 0.3, 0.9, 0.3 }, { 1, 0.7, 0.2 }

-- The plan for the profession whose window is open, from the skill that window shows now.
-- Returns plan, why-not, prof, mine (nil plan when there is none).
function PP.Compute()
  local prof, liveSkill, liveMax = ns.Craft.Window()
  if not prof then return nil, "Open a profession to see its plan" end
  local PW = ns.ProfessionsWindow
  local stored = PW.Mine(prof)
  local mine
  if stored or liveSkill then
    mine = {}
    for k, v in pairs(stored or {}) do mine[k] = v end
    mine.skill, mine.max = liveSkill or mine.skill, liveMax or mine.max
  end
  local ctx = PW.Context(prof)
  if mine then ctx.skill = mine.skill end
  local plan, why = ns.PlanView.PlanFor(prof, ctx, mine)
  return plan, why, prof, mine
end

-- The step the craft buttons are for: the picked one if it is still in the plan, else the first.
local function current(plan)
  if not (plan and plan.steps[1]) then return nil end
  for _, st in ipairs(plan.steps) do if st.recipe.spellID == pickedSpell then return st end end
  return plan.steps[1]
end

local function bags(id) return ns.Crafting.Have(id, "bags") end
local function makeNow(st) return ns.Crafting.CanMakeNow(st.recipe.reagents, "bags") or 0 end

local COLUMNS = {
  { key = "skill", label = "Skill", width = 50, tip = "The skill points this step covers. The step you are on is first.",
    text = function(st) return st.from .. "-" .. st.to end, sort = function(st) return st.from end },
  { key = "name", label = "Recipe", width = 120, fit = true, text = function(st) return ns.PlanView.StepLabel(st) end, sort = function(st) return st.recipe.name or "" end },
  { key = "crafts", label = "Crafts", width = 38, justify = "RIGHT", tip = "How many crafts the step expects, from the recipe's skill-up chance.",
    text = function(st) return tostring(st.crafts) end, sort = function(st) return st.crafts end },
  { key = "bags", label = "Bags", width = 34, justify = "RIGHT", tip = "How many crafts the materials in your bags make now.",
    text = function(st) local n = makeNow(st); return n >= st.crafts and rgb(GOOD, tostring(n)) or n > 0 and tostring(n) or dim("0") end, sort = makeNow },
}

function PP.Build(parent, top)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", parent, "TOPLEFT", W.PAD, -(top + 8))
  p:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -W.PAD, W.PAD)
  pane = p

  -- The profession and its skill, with a bar of how far along the plan you are.
  p.icon = p:CreateTexture(nil, "ARTWORK"); p.icon:SetSize(28, 28); p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  p.title = W.Text(p, "GameFontNormal"); p.title:SetPoint("TOPLEFT", p.icon, "TOPRIGHT", 7, -1); p.title:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  p.sub = W.Text(p, "GameFontDisableSmall"); p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -3); p.sub:SetPoint("RIGHT", p, "RIGHT", 0, 0)
  p.track = p:CreateTexture(nil, "ARTWORK"); p.track:SetColorTexture(W.C("track"))
  p.track:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -36); p.track:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -36); p.track:SetHeight(6)
  p.fill = p:CreateTexture(nil, "OVERLAY"); p.fill:SetColorTexture(W.C("pickBar"))
  p.fill:SetPoint("TOPLEFT", p.track, "TOPLEFT", 0, 0); p.fill:SetHeight(6); p.fill:SetWidth(1)
  p.bar = CreateFrame("Frame", nil, p); p.bar:SetAllPoints(p.track)
  W.Tip(p.bar, "Skill", "Where your skill is between the plan's start and its target.")

  -- Two headline figures: crafts left, and the gold the rest needs up front.
  p.cards = {}
  for i = 1, 2 do
    local c = W.Card(p, 100, 40)
    c.icon:SetSize(24, 24); c.value:SetFontObject("GameFontHighlight")
    p.cards[i] = c
  end
  p.cards[1]:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -50); p.cards[1]:SetPoint("RIGHT", p, "CENTER", -3, 0)
  p.cards[2]:SetPoint("TOPLEFT", p, "TOP", 3, -50); p.cards[2]:SetPoint("RIGHT", p, "RIGHT", 0, 0)

  -- Footer: the full plan in Eye, and every step onto the shopping list.
  p.full = W.Button(p, "Full plan", 90, function() PP.OpenFull() end)
  p.full:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  W.Tip(p.full, "Full plan", "Opens the plan in Eye's Professions tab: the objective, a spending limit, the target, the materials and where to learn.")
  p.add = W.Button(p, "Add all to list", 110, function() PP.AddAll() end)
  p.add:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  p.status = W.Text(p, "GameFontDisableSmall")
  p.status:SetPoint("BOTTOMLEFT", p.full, "TOPLEFT", 0, 5); p.status:SetPoint("RIGHT", p, "RIGHT", 0, 0)

  -- The picked step: its recipe, what it needs against your bags, how it is learned, Craft.
  local sb = W.Box(p)
  sb:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 46); sb:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 46)
  sb:SetHeight(28 + 18 + MATS * 17 + 8 + 22 + 12)
  p.step = sb
  sb.name = W.Text(sb, "GameFontNormal"); sb.name:SetPoint("TOPLEFT", sb, "TOPLEFT", 10, -10); sb.name:SetPoint("RIGHT", sb, "RIGHT", -10, 0)
  sb.sub = W.Text(sb, "GameFontHighlightSmall"); sb.sub:SetPoint("TOPLEFT", sb.name, "BOTTOMLEFT", 0, -4); sb.sub:SetPoint("RIGHT", sb, "RIGHT", -10, 0)
  sb.head = W.ValueRow(sb)
  sb.head:SetPoint("TOPLEFT", sb, "TOPLEFT", 10, -46); sb.head:SetPoint("RIGHT", sb, "RIGHT", -10, 0)
  sb.head.label:SetTextColor(W.C("gold")); sb.head.value:SetTextColor(W.C("gold"))
  sb.rows = {}
  for i = 1, MATS do
    local r = W.Tip(W.ValueRow(sb))
    ns.Craft.MakeOnRow(r)
    r:SetPoint("TOPLEFT", sb, "TOPLEFT", 10, -46 - i * 17); r:SetPoint("RIGHT", sb, "RIGHT", -10, 0)
    sb.rows[i] = r
  end
  sb.craft = ns.Craft.Bar(sb, { from = "panel" })
  sb.craft:SetPoint("BOTTOMLEFT", sb, "BOTTOMLEFT", 10, 10); sb.craft:SetPoint("RIGHT", sb, "RIGHT", -10, 0)

  -- The steps, between the cards and the step box.
  p.list = W.Table(p, { columns = COLUMNS, sort = "skill",
    icon = function(st) return st.recipe.itemID and W.Icon(st.recipe.itemID) or nil end,
    item = function(st) return st.recipe.itemID end,
    onClick = function(st) PP.Pick(st) end,
    selected = function(st) return pane.picked ~= nil and pane.picked == st end })
  p.list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -96)
  p.list:SetPoint("BOTTOMRIGHT", sb, "TOPRIGHT", 0, 8)
  p:Hide()
  return p
end

local function drawStep(st, prof)
  local sb = pane.step
  sb:SetShown(st ~= nil)
  if not st then return end
  W.Fit(sb.name, ns.PlanView.StepName(st))
  local bits = { "Skill " .. st.from .. "-" .. st.to, st.crafts .. (st.crafts == 1 and " craft" or " crafts") }
  if st.learn then bits[#bits + 1] = "learn: " .. ns.PlanView.LearnText(st) end
  W.Fit(sb.sub, table.concat(bits, "  |  "))
  sb.head:Set("Materials for the step", "Bags / need")
  sb.head.value:SetTextColor(W.C("gold"))
  local mats = st.recipe.reagents or {}
  for i, r in ipairs(sb.rows) do
    local m = mats[i]
    if i == MATS and #mats > MATS then
      r:Set(dim((#mats - MATS + 1) .. " more materials"), ""); r.tipTitle, r.tip = nil, nil; r.make:Set(nil); r:Show()
    elseif m then
      local need, have = m.qty * st.crafts, bags(m.id)
      local nm = ns.Items.Label(m.id) or ("Item " .. m.id)
      local c = have >= need and GOOD or WARN
      r:Set(m.qty .. "x " .. nm, have .. " / " .. need, c[1], c[2], c[3])
      r.tipTitle, r.tip = nm, m.qty .. " a craft, " .. need .. " for the step's " .. st.crafts .. " crafts. In your bags: " .. have .. "."
      r.make:Set(m.id, need)
      r:Show()
    else r:Hide() end
  end
  sb.craft:Set(prof, st.recipe.spellID, mats, st.crafts)
end

function PP.Refresh()
  if not (pane and pane:IsVisible()) then return end
  local plan, why, prof, mine = PP.Compute()
  pane.plan, pane.prof = plan, prof
  local info = prof and ns.ProfessionInfo.Get(prof)
  pane.icon:SetTexture(info and info.icon or "Interface\\Icons\\INV_Misc_Book_09")
  local skill, target = mine and mine.skill, plan and plan.target
  W.Fit(pane.title, (prof or "Skill-up plan") .. (skill and ("  " .. skill .. (target and (" / " .. target) or "")) or ""))
  local note
  if plan and plan.stuck then note = "No recipe gives points at " .. plan.stuck .. " with known prices"
  elseif plan and plan.within == "cut" then note = "The spending limit runs out at " .. plan.reached
  elseif plan then
    local name
    for _, d in ipairs(ns.PlanView.OBJECTIVES) do if d[1] == plan.objective then name = d[2] end end
    if (plan.swaps or 0) + (plan.left or 0) > 0 then name = "Your plan" end
    note = (name or "Plan") .. " to " .. plan.target .. (plan.max and plan.target > plan.max and (", past your cap of " .. plan.max) or "")
  end
  W.Fit(pane.sub, note and dim(note) or "")
  -- the bar: how far along from where the plan started (the first time it was drawn) to the target
  local start = pane.start
  if not (start and start.prof == prof and start.target == target and skill and skill >= start.skill) then
    start = { prof = prof, target = target, skill = skill }
    pane.start = start
  end
  local span = (target and start.skill) and (target - start.skill) or 0
  local frac = span > 0 and math.max(0, math.min(1, (skill - start.skill) / span)) or (plan and #plan.steps == 0 and 1 or 0)
  pane.fill:SetWidth(math.max(1, (pane.track:GetWidth() or 0) * frac))
  pane.bar.tip = skill and target and ("Skill " .. skill .. " of " .. target .. (start.skill < skill and (", from " .. start.skill .. " when this plan started") or "") .. ".") or nil

  local has = plan ~= nil and #plan.steps > 0
  for _, c in ipairs(pane.cards) do c:SetShown(has) end
  if has then
    local safe = plan.safe and plan.safe > plan.crafts and (plan.safe .. " to be safe") or "to the target"
    pane.cards[1]:Set("Interface\\Icons\\INV_Misc_Note_01", plan.crafts .. (plan.crafts == 1 and " craft" or " crafts") .. " left", safe, nil, nil, nil,
      "How many crafts the rest of the plan expects. Skill-ups are chancy: \"to be safe\" is enough 9 times in 10.")
    pane.cards[2]:Set("Interface\\Icons\\INV_Misc_Coin_02", W.Money(plan.cash or 0) .. (plan.unpriced and dim(" +?") or ""), "gold up front", nil, nil, nil,
      "What the rest of the plan needs: materials still to buy after what you own, and recipes to learn, at today's prices.")
  end
  pane.list:SetEmpty(why or (plan and plan.within == "cut" and "The spending limit does not cover the next step")
    or (plan and plan.stuck and "Nothing to plan from here") or "Target reached")
  local st = current(plan)
  pane.picked = st
  pane.list:SetRows(plan and plan.steps or {})
  pane.add:SetEnabled(has)
  pane.add:SetShown(ns.Modules.IsOn("shopping"))
  drawStep(st, prof)
  return plan
end

-- Picks a step for the step box (and the game's window shows its recipe).
function PP.Pick(st)
  pickedSpell = st and st.recipe.spellID or nil
  if st and ns.Craft.Learned(st.recipe.spellID) then ns.Craft.Show(st.recipe.spellID) end
  PP.Refresh()
end

function PP._step() return pane and pane.step end

function PP.AddAll()
  if not (pane and pane.plan) then return 0 end
  return ns.PlanView.AddAll(pane.plan, pane.status)
end

-- The whole plan in Eye's Professions tab, on this profession's page.
function PP.OpenFull()
  local prof = pane and pane.prof
  if ns.MainWindow and ns.MainWindow.Open then ns.MainWindow.Open("professions") else ns.ProfessionsWindow.Show() end
  if prof then ns.ProfessionsWindow.Page(prof) end
  ns.ProfessionsWindow.Plan(true)
end

-- Skill and bags change as you craft: redraw a moment after, once per burst.
local pending = false
local function soon()
  if pending or not (pane and pane:IsVisible()) then return end
  pending = true
  C_Timer.After(0.3, function() pending = false; PP.Refresh() end)
end
for _, e in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_LIST_UPDATE", "CHAT_MSG_SKILL", "NEW_RECIPE_LEARNED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED" }) do
  On(e, soon)
end

return PP
