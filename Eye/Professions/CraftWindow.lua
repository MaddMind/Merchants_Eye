-- Eye's crafting window: what opens instead of the game's profession window when Eye is the
-- crafting window (Settings > Skill-up planner > Crafting window), or when a profession is opened
-- from Eye's Professions tab. The game's window stays open behind it, out of sight, because the
-- game only crafts while it is open (Eye/Professions/Craft.lua).
-- The game's layout in Eye's look: the profession and its skill on top, the recipe list on the
-- left (the recipes you know, as the game lists them: All and Skill-up, with "Show unlearned" on
-- All for planning; search, profit, margin and what your bags make), the picked recipe on the
-- right as the game shows it (Eye/Professions/RecipeView.lua), and Craft / Craft N under the list.
-- The right side is the recipe panel that otherwise sits beside the game's window
-- (Eye/Crafting/DetailPanel.lua), moved in here: Recipe first, then Profit (selling, making,
-- material shopping) and the Skill-up plan.
-- Closing this window closes the profession; "Game window" shows the game's own instead.
local _, ns = ...
local W = ns.Widgets
local On = ns.Modules.On("professions")
local CW = {}
ns.CraftWindow = CW

CW.WIDTH, CW.HEIGHT = 780, 600
local LIST_W = 380
local HEADER = 46
local TOP = HEADER + 46 -- the list's and the panel's top: skill bar and their tabs above it

local frame
local state = { prof = nil, group = "all", filter = "", pick = nil, rows = {} }
-- The game's window lists what you know; unlearned recipes only on All, behind its toggle.
CW.GROUPS = { { "all", "All" }, { "skillup", "Skill-up" } }
local revealing = false -- hiding only to show the game's window: the profession stays open

local function dim(s) return "|cff888888" .. s .. "|r" end

local function build()
  frame = W.Panel("MerchantsEyeCrafting", UIParent)
  frame:SetSize(CW.WIDTH, CW.HEIGHT)
  frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  frame:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeCrafting") end

  local h = W.Header(frame, HEADER, { titleFont = "GameFontNormalLarge", button = 22,
    onClose = function() frame:Hide() end, onSettings = function() ns.SettingsPanel.Open() end })
  frame.header = h
  frame.reveal = W.Button(frame, "Game window", 100, function() CW.ShowGameWindow() end)
  frame.reveal:SetPoint("RIGHT", h.right, "LEFT", -8, 0)
  W.Tip(frame.reveal, "Game window", "Shows the game's own profession window instead of this one (Settings > Skill-up planner > Crafting window decides which opens).")

  -- The skill: a bar under the title bar, as the game's window has it.
  frame.track = frame:CreateTexture(nil, "ARTWORK"); frame.track:SetColorTexture(W.C("track"))
  frame.track:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(HEADER + 10)); frame.track:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -W.PAD, -(HEADER + 10))
  frame.track:SetHeight(8)
  frame.fill = frame:CreateTexture(nil, "OVERLAY"); frame.fill:SetColorTexture(W.C("pickBar"))
  frame.fill:SetPoint("TOPLEFT", frame.track, "TOPLEFT", 0, 0); frame.fill:SetHeight(8); frame.fill:SetWidth(1)

  -- The recipe list, with its tabs and a search on its top edge.
  local PW = ns.ProfessionsWindow
  local cols = {}
  for _, k in ipairs({ "name", "profit", "margin", "make" }) do cols[#cols + 1] = PW.Column(k) end
  local make = {}
  for k, v in pairs(cols[4]) do make[k] = v end
  make.tip = "How many crafts the reagents in your bags make, vendor goods included."
  cols[4] = make
  frame.list = W.Table(frame, { columns = cols, sort = "name",
    icon = function(row) return row.recipe.itemID and W.Icon(row.recipe.itemID) or nil end,
    item = function(row) return row.recipe.itemID end,
    onClick = function(row) CW.Pick(row) end,
    selected = function(row) return state.pick ~= nil and row.recipe.spellID == state.pick end,
    -- the game's recipe categories (Camping, Reagents, Potions...), in the game's order
    group = { key = function(row) return row.cat end, label = function(k) return CW.CategoryName(k) end,
      order = function(k) return CW.CategoryOrder(k) end } })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -TOP)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 30)
  frame.list:SetWidth(LIST_W)
  frame.groups = W.BoxTabs(frame.list, CW.GROUPS, 64, function(k) state.group = k; frame.list.offset = 0; CW.Refresh() end)
  frame.unlearned = W.Check(frame, "Show unlearned", function(self)
    ns.db.settings.planner.showUnlearned = self:GetChecked() and true or false
    frame.list.offset = 0; CW.Refresh()
  end)
  frame.unlearned:SetPoint("BOTTOMRIGHT", frame.list, "TOPRIGHT", -(frame.unlearned.label:GetStringWidth() or 90) - 4, 2)
  W.Tip(frame.unlearned, "Show unlearned", "Adds the recipes you haven't learned yet to All, for planning. The game's window lists only what you know.")
  -- the search sits in the title bar, as the game's window has it over its list
  frame.search = W.Search(frame, 130, "Search recipes", function(t) state.filter = t or ""; frame.list.offset = 0; CW.Refresh() end)
  frame.search:SetPoint("RIGHT", frame.reveal, "LEFT", -10, 0)
  h.title:SetPoint("RIGHT", frame.search, "LEFT", -8, 0)

  -- Craft / Craft N for the picked recipe, under the list (Eye/Professions/Craft.lua).
  frame.craft = ns.Craft.Bar(frame, { from = "window" })
  frame.craft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  frame.craft:SetWidth(LIST_W)

  -- Where the recipe panel goes (DetailPanel.Host): right of the list, its tabs above it.
  frame.slot = CreateFrame("Frame", nil, frame)
  frame.slot:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 10, 0)
  frame.slot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
  frame.empty = W.Intro(frame.slot)
  frame.empty:SetPoint("TOPLEFT", frame.slot, "TOPLEFT", 10, -10); frame.empty:SetPoint("RIGHT", frame.slot, "RIGHT", -10, 0)
  frame.empty:SetText("Recipe details show here (Settings: the recipe panel is part of the Profession window section).")

  frame:SetScript("OnShow", function() ns.Craft.Moved() end)
  frame:SetScript("OnHide", function()
    ns.Craft.Moved()
    if revealing then revealing = false; return end
    ns.Craft.Close() -- closing Eye's crafting window closes the profession
  end)
end

-- The frame the recipe panel docks into while this window shows; nil when it doesn't.
function CW.Slot() return frame and frame:IsVisible() and frame.slot or nil end

-- The game's recipe categories. A recipe's category comes from the open window (a learned one's
-- is always there); one the game doesn't place goes under "Other" (or "Not learned"), last.
local categories = {}
local function category(id)
  if not id then return nil end
  if categories[id] == nil then
    local f = C_TradeSkillUI and C_TradeSkillUI.GetCategoryInfo
    local ok, info = false, nil
    if f then ok, info = pcall(f, id) end
    categories[id] = ok and type(info) == "table" and info or false
  end
  return categories[id] or nil
end
function CW.CategoryName(k)
  if k == "unlearned" then return "Not learned" end
  local c = type(k) == "number" and category(k)
  return c and c.name or "Other"
end
function CW.CategoryOrder(k)
  if k == "unlearned" then return 1e9 + 1 end
  local c = type(k) == "number" and category(k)
  if not c then return 1e9 end
  return (c.uiOrder or 0) * 1e5 + k
end
local function categoryOf(row)
  if not row.known then return "unlearned" end
  local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo and select(2, pcall(C_TradeSkillUI.GetRecipeInfo, row.recipe.spellID))
  local id = type(info) == "table" and info.categoryID or nil
  return id and category(id) and id or "other"
end

-- The rows for the open profession, filtered by the tab and the search.
local function rows()
  local prof = state.prof
  local PW = ns.ProfessionsWindow
  local ctx = PW.Context(prof)
  local mine = PW.Mine(prof)
  local _, live = ns.Craft.Window()
  if live then ctx.skill = live end
  local all = ns.ProfessionView.Rows(ns.RecipeBook.Recipes(prof), ctx)
  local have = {}
  state.rows = {}
  for _, row in ipairs(all) do
    row.make = ns.Crafting.CanMakeNow(row.recipe.reagents, "bags", have)
    -- the open window knows best what this character has learned
    local learned = ns.Craft.Learned(row.recipe.spellID)
    if learned ~= nil then row.known = learned end
    row.cat = categoryOf(row)
    state.rows[row.recipe.spellID] = row
  end
  local unlearned = ns.db.settings.planner.showUnlearned and true or false
  local function inGroup(row, g)
    if not row.known and not (g == "all" and unlearned) then return false end
    return ns.ProfessionView.InGroup(row, g, ctx.skill)
  end
  local shown, counts = {}, {}
  for _, g in ipairs(CW.GROUPS) do counts[g[1]] = 0 end
  local needle = state.filter:lower()
  for _, row in ipairs(all) do
    for _, g in ipairs(CW.GROUPS) do if inGroup(row, g[1]) then counts[g[1]] = counts[g[1]] + 1 end end
    if inGroup(row, state.group) and (needle == "" or (row.recipe.name or ""):lower():find(needle, 1, true)) then
      shown[#shown + 1] = row
    end
  end
  return shown, counts, ctx, mine
end

function CW.Refresh()
  if not (frame and frame:IsShown() and state.prof) then return end
  local prof = state.prof
  local _, skill, max = ns.Craft.Window()
  local mine = ns.ProfessionsWindow.Mine(prof)
  skill, max = skill or (mine and mine.skill), max or (mine and mine.max)
  local info = ns.ProfessionInfo.Get(prof)
  frame.header.title:SetText(prof)
  local rank = max and ns.ProfessionInfo.RankFor(max)
  frame.header.subtitle:SetText(("SKILL " .. (skill or "?") .. " / " .. (max or "?") .. (rank and ("  -  " .. rank.name:upper()) or "")))
  if info and frame.header.emblem then frame.header.emblem:SetTexture(info.icon) end
  local frac = skill and max and max > 0 and math.min(1, skill / max) or 0
  frame.fill:SetWidth(math.max(1, (frame.track:GetWidth() or 0) * frac))

  local shown, counts = rows()
  for _, g in ipairs(CW.GROUPS) do frame.groups:Label(g[1], g[2] .. " (" .. counts[g[1]] .. ")") end
  frame.groups:Select(state.group)
  frame.unlearned:SetChecked(ns.db.settings.planner.showUnlearned and true or false)
  frame.unlearned:SetShown(state.group == "all")
  -- keep the pick while it is listed; else the first recipe this character knows
  local picked
  for _, row in ipairs(shown) do if row.recipe.spellID == state.pick then picked = row end end
  -- (a pick Eye made itself moves to a known recipe once the window says which ones are known)
  -- (a search that hides the pick leaves it alone; it comes back when the search is cleared)
  if not state.pick or (state.auto and picked and not picked.known) then
    local first
    for _, row in ipairs(shown) do if row.known then first = row; break end end
    first = first or picked or shown[1]
    if first and first ~= picked then picked = first; CW.Pick(picked, true); state.auto = true end
  end
  frame.list:SetEmpty(state.filter ~= "" and ("Nothing matches \"" .. state.filter .. "\"") or "None here")
  frame.list:SetRows(shown)
  local r = picked and picked.recipe
  frame.craft:Set(prof, r and r.spellID, r and r.reagents)
  frame.empty:SetShown(not (ns.DetailPanel and ns.DetailPanel.Inside and ns.DetailPanel.Inside()))
  return shown
end

-- Picks a recipe: the recipe panel shows it, and so does the game's hidden window.
function CW.Pick(row, quiet)
  state.pick = row and row.recipe.spellID or nil
  state.auto = false
  if not state.pick then return end
  if ns.Craft.Learned(state.pick) then ns.Craft.Show(state.pick) end
  if ns.DetailPanel and ns.DetailPanel.Select then ns.DetailPanel.Select(state.pick) end
  if not quiet then CW.Refresh() end
end

-- Shows the window for the open profession.
function CW.Show(prof)
  if not frame then build() end
  if prof ~= state.prof then state.prof, state.pick, state.filter = prof, nil, ""; frame.search:SetText("") end
  if state.group ~= "skillup" then state.group = "all" end
  frame:Show()
  local ok, err = pcall(CW.Refresh)
  if not ok then ns.Diagnostics.Record("crafting window", err) end
end
-- Hides it; the profession stays open when `keepOpen` (the game's window takes over).
function CW.Hide(keepOpen)
  if not (frame and frame:IsShown()) then return end
  revealing = keepOpen and true or false
  frame:Hide()
end
function CW._pick() return state.pick end
-- The list's row for a recipe (its profit, margin, what your bags make), for the recipe view.
function CW.Row(recipeID) return recipeID and state.rows[recipeID] or nil end
function CW.IsShown() return frame ~= nil and frame:IsShown() end
function CW.Current() return state.prof end

-- "Game window": the game's own window, with the recipe panel beside it as usual.
function CW.ShowGameWindow()
  CW.Hide(true)
  ns.Craft.Reveal()
end

-- Crafting, learning and bag changes come in bursts: redraw once, a moment after.
local pending = false
local function soon()
  if pending or not CW.IsShown() then return end
  pending = true
  C_Timer.After(0.25, function() pending = false; pcall(CW.Refresh) end)
end
for _, e in ipairs({ "TRADE_SKILL_LIST_UPDATE", "SKILL_LINES_CHANGED", "BAG_UPDATE_DELAYED", "NEW_RECIPE_LEARNED", "PLAYER_REGEN_ENABLED" }) do On(e, soon) end
On("TRADE_SKILL_CLOSE", function() CW.Hide(true) end)

return CW
