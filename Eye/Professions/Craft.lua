-- Crafting from Eye's own windows. The game only crafts while that profession's window is open,
-- and only from a click, so:
--   * Craft.Bar(parent) is a row of buttons for one recipe: "Craft" and "Craft N" while the
--     profession's window is open (each is one click: C_TradeSkillUI.CraftRecipe(recipe, count)),
--     or "Open <profession>" while it is closed. Opening casts the profession's spell, which an
--     addon may only do through the game's secure button: an invisible one lies over our button
--     (it cannot be moved or shown in combat, so in combat the button says so and waits).
--   * Opened from Eye's Professions tab, the game's window can stay out of sight (Settings >
--     Skill-up planner): it is open, as crafting needs, but invisible and click-through (W.Conceal,
--     as Hand does with the auction house). Opening the profession any other way shows it again,
--     and leaving the Professions tab closes it.
-- Nothing is crafted without a click on Craft; nothing is opened without a click on Open.
local _, ns = ...
local W = ns.Widgets
local On = ns.Modules.On("professions")
local Craft = {}
ns.Craft = Craft

local function T() return C_TradeSkillUI end
local function call(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b, c = pcall(f, ...)
  if ok then return a, b, c end
  return nil
end
local function combat() return InCombatLockdown and InCombatLockdown() or false end
local function settings() return ns.db and ns.db.settings and ns.db.settings.planner or {} end

-- The spell that opens a profession's window ("Smelting" for Mining); nil when it has none.
Craft.SPELL = { Mining = "Smelting", Herbalism = false, Skinning = false, Fishing = false }
function Craft.Spell(prof)
  if not prof or not ns.ProfessionInfo.Get(prof) then return nil end
  local s = Craft.SPELL[prof]
  if s == false then return nil end
  return s or prof
end

-- The profession whose window is open now (this character's own), its skill and cap; or nil.
function Craft.Window()
  local PR = ns.ProfessionRecorder
  if not (PR and PR.OpenProfession) then return nil end
  if ProfessionsFrame and ProfessionsFrame.IsShown and not ProfessionsFrame:IsShown() then return nil end
  return PR.OpenProfession()
end
function Craft.IsOpen(prof) return prof ~= nil and Craft.Window() == prof end

-- Whether this character knows the recipe, as the open window says (nil: no window to ask).
function Craft.Learned(recipeID)
  local info = recipeID and T() and call(T().GetRecipeInfo, recipeID)
  if type(info) ~= "table" then return nil end
  return info.learned and true or false
end

-- How many crafts the materials in your bags make (what the game can craft right now).
function Craft.Available(recipeID, reagents)
  local info = recipeID and T() and call(T().GetRecipeInfo, recipeID)
  if type(info) == "table" and type(info.numAvailable) == "number" then return info.numAvailable end
  return ns.Crafting.CanMakeNow(reagents, "bags") or 0
end

-- What a Craft button can do for a recipe of `prof`: { state, n }. state is "craft" (n crafts the
-- bags make, at least 1), "none" (no materials), "unlearned", "closed" (open the window first),
-- "noWindow" (a profession with no window), or "combat" (closed, and opening waits for combat).
function Craft.State(prof, recipeID, reagents)
  if not Craft.Spell(prof) then return { state = "noWindow" } end
  if not Craft.IsOpen(prof) then return { state = combat() and "combat" or "closed" } end
  if not recipeID then return { state = "open" } end
  if Craft.Learned(recipeID) == false then return { state = "unlearned" } end
  local n = Craft.Available(recipeID, reagents)
  if n <= 0 then return { state = "none", n = 0 } end
  return { state = "craft", n = n }
end

-- Crafts `count` of a recipe in the open profession window. Call only from a click.
function Craft.Do(recipeID, count)
  local f = T() and T().CraftRecipe
  if not (recipeID and f) then return false, "this game client has no crafting call" end
  count = math.max(1, math.floor(count or 1))
  local ok, err = pcall(f, recipeID, count)
  if not ok then ns.Diagnostics.Record("craft", err); return false, "the game refused the craft" end
  return true
end

-- Picks the recipe in the game's own window too, so its reagents and buttons match (harmless while
-- that window is hidden).
function Craft.Show(recipeID)
  if recipeID and T() and T().OpenRecipe and Craft.Window() then call(T().OpenRecipe, recipeID) end
end

-- The hidden game window -----------------------------------------------------------------------

local pending   -- { prof, at }: our Open button was just clicked
local concealed -- what W.Conceal keeps, while the game's window is hidden
local wantHidden = false

local function now() return GetTime and GetTime() or time() end

function Craft.Concealed() return concealed ~= nil end
-- The recipe panel moves between the game's window and Eye's (DetailPanel.Host).
function Craft.Moved()
  local P = ns.DetailPanel
  if P and P.Place then pcall(P.Place); pcall(P.Refresh) end
end
local function apply()
  if wantHidden and not concealed and ProfessionsFrame then concealed = W.Conceal(ProfessionsFrame, { away = true }); Craft.Moved(); if Craft.SyncBack then Craft.SyncBack() end end
end
-- Shows the game's window again (it stays open). "Show game window" on the Professions page.
function Craft.Reveal()
  wantHidden = false
  local was = concealed
  if concealed and ProfessionsFrame then W.Reveal(ProfessionsFrame, concealed) end
  concealed = nil
  if was then Craft.Moved() end
  if Craft.SyncBack then Craft.SyncBack() end
end
-- Hide the game's window when it opens from our button, from the Professions tab, with the setting on.
function Craft.ShouldHide(p)
  return p ~= nil and now() - p.at < 10 and settings().hideGameWindow ~= false
    and p.from == "tab" and ns.ProfessionsWindow ~= nil and ns.ProfessionsWindow.IsVisible()
end
-- Eye as the crafting window (asked once, the first time a profession window opens; Settings >
-- Skill-up planner > Crafting window changes it): a profession
-- opened any way (spellbook, action bar) opens Eye's crafting window (Eye/Professions/CraftWindow.lua)
-- for it, with the game's window open behind it, out of sight. "Game window" on it brings that back.
function Craft.Replaces() return settings().craftWindow == "eye" and ns.ProfessionsWindow ~= nil end

-- The one-time question, as the auction house scans one asks (ns.Choice).
Craft.ASK = "Merchant's Eye can be your crafting window: opening a profession shows Eye's own,"
  .. " with profit, the skill-up plan and Craft buttons, while the game's window stays open out of sight."
  .. "\n\nOr keep the game's window, with Eye's panel beside it."
local dialog
function Craft.Ask()
  dialog = dialog or ns.Choice.New("MerchantsEyeCraftChoice", { title = "Crafting window", text = Craft.ASK, height = 206,
    a = { "eye", "Use Merchant's Eye" }, b = { "game", "Keep the game's window" }, onPick = function(k) Craft.Choose(k) end })
  dialog.Show()
end
function Craft.Asking() return dialog ~= nil and dialog.IsShown() end
-- The answer: kept in settings; "eye" switches the open window over at once.
function Craft.Choose(k)
  settings().craftWindow = k == "eye" and "eye" or "game"
  if dialog then dialog.Hide() end
  ns.Print(k == "eye" and "professions open in Merchant's Eye (Settings to change)."
    or "professions open in the game's window (Settings to change).")
  if k == "eye" and Craft.Window() and not combat() then Craft.TakeOver() end
end
local function hide()
  wantHidden = true
  apply()
  if C_Timer then C_Timer.After(0, apply) end -- the window may be built after this event
end
local replacing = false -- waiting for the window to say which profession it is
local function openEye()
  local prof = Craft.Window()
  if not prof then return false end
  replacing = false
  ns.CraftWindow.Show(prof) -- Eye's crafting window, not the whole main window (Aj)
  return true
end
-- Hides the game's window and shows Eye's crafting window for its profession.
function Craft.TakeOver()
  hide()
  replacing = true
  if not openEye() and C_Timer then C_Timer.After(0, function() if replacing then openEye() end end) end
end
-- Which opening is whose, on WoW: Forever's Professions window (Blizzard_Professions, Camelot):
--   * K toggles that window. On show it re-casts the profession whose side tab was picked last
--     (RecastSelectedProfession), or shows its overview (the book page) when none was. Eye wants
--     K to land on the overview (Aj), so when the window closes Eye forgets that last tab.
--   * A profession opened any other way (spellbook, action bar, the overview's entries, the side
--     tabs) is a cast of its spell, just before the window. With Eye as the crafting window, that
--     opens Eye's. "Game window" on Eye's window keeps the game's until it closes.
local lastCast -- { at }: the player's last profession cast
local gameChosen = false -- "Game window" was pressed; the game's window stays until it closes
local function professionSpell(spellID)
  local name = spellID and ((C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName, spellID))
    or (GetSpellInfo and call(GetSpellInfo, spellID)))
  if not name then return false end
  for _, p in ipairs(ns.ProfessionInfo.LIST) do if Craft.Spell(p.name) == name then return true end end
  return false
end
function Craft.Cast(unit, spellID)
  if unit ~= "player" or not professionSpell(spellID) then return end
  lastCast = { at = now() }
end
function Craft.FromCast()
  local c = lastCast
  return c ~= nil and now() - c.at < 5
end
-- The game's own window, by the player's choice ("Game window"): kept until it closes.
function Craft.UseGameWindow()
  gameChosen = true
  Craft.Reveal()
end
local function onShow()
  local p = pending
  pending = nil
  local cast = Craft.FromCast()
  lastCast = nil
  if Craft.ShouldHide(p) then
    Craft.TakeOver()
  elseif (not p or p.from ~= "tab") and cast and not gameChosen and Craft.Replaces() and not combat() then
    Craft.TakeOver()
  else
    -- the game's window, as the game opened it (and Eye's own window gives way to it)
    Craft.Reveal()
    if ns.CraftWindow and ns.CraftWindow.IsShown() then ns.CraftWindow.Hide(true) end
    if not p and cast and settings().craftWindow == nil and ns.Choice then Craft.Ask() end
  end
end
-- The game's window closed: "Game window" is over, and K next opens its overview, not the last
-- profession again. (Out of combat only: the overview holds the game's secure buttons.)
function Craft.FrameHidden(f)
  gameChosen = false
  f = f or ProfessionsFrame
  if f and not combat() then f.selectedSkillLine = nil end
end
-- Closing Eye's crafting window closes the hidden profession window behind it.
function Craft.Close()
  if not (concealed or wantHidden) then return end
  Craft.Reveal()
  if T() and T().CloseTradeSkill then call(T().CloseTradeSkill) end
end

-- "Eye window" on the game's window: the way back after "Game window" (Aj). Shown on a
-- profession's page while Eye is the crafting window; out of combat only.
local back
function Craft.SyncBack()
  if not back then return end
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  back:SetShown(Craft.Replaces() and not concealed and not combat() and not (page and page.IsShown and not page:IsShown()) and Craft.Window() ~= nil)
end
function Craft.BackToEye()
  if combat() then return end
  gameChosen = false
  Craft.TakeOver()
  Craft.SyncBack()
end
local function makeBack()
  if back or not ProfessionsFrame then return end
  back = W.Button(ProfessionsFrame, "Eye window", 96, function() Craft.BackToEye() end)
  back:SetPoint("TOPRIGHT", ProfessionsFrame, "TOPRIGHT", -30, -1)
  back:SetFrameLevel((ProfessionsFrame:GetFrameLevel() or 0) + 20)
  W.Tip(back, "Eye window", "Shows this profession in Merchant's Eye's crafting window again.")
  back:Hide()
  Craft._back = back
end

local hookedFrame = false
local function hookFrame()
  if hookedFrame or not (ProfessionsFrame and ProfessionsFrame.HookScript) then return end
  hookedFrame = true
  makeBack()
  ProfessionsFrame:HookScript("OnShow", function() Craft.SyncBack() end)
  if ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.HookScript then
    ProfessionsFrame.CraftingPage:HookScript("OnShow", function() Craft.SyncBack() end)
    ProfessionsFrame.CraftingPage:HookScript("OnHide", function() Craft.SyncBack() end)
  end
  ProfessionsFrame:HookScript("OnShow", apply)
  ProfessionsFrame:HookScript("OnHide", function(f) Craft.FrameHidden(f) end)
end

-- Secure Open buttons --------------------------------------------------------------------------

local bars = {}
-- Lays each bar's invisible secure button over its Open button, or takes it away. Only out of
-- combat: the game forbids moving or showing a secure button in combat.
function Craft.Sync()
  if combat() then return end
  for _, bar in ipairs(bars) do
    local s, host = bar.secure, bar.open
    if s then
      local show = host:IsShown() and host:IsVisible() and host:IsEnabled() and bar.spell ~= nil
      if show then
        s:ClearAllPoints(); s:SetAllPoints(host)
        s:SetFrameStrata(host:GetFrameStrata()); s:SetFrameLevel((host:GetFrameLevel() or 0) + 5)
        s:SetAttribute("type", "spell"); s:SetAttribute("spell", bar.spell)
      end
      s:SetShown(show)
    end
  end
end
local syncing = false
local function syncSoon()
  if syncing then return end
  syncing = true
  local function go() syncing = false; Craft.Sync() end
  if C_Timer then C_Timer.After(0, go) else go() end
end

local function secureFor(bar)
  local ok, s = pcall(CreateFrame, "Button", nil, UIParent, "SecureActionButtonTemplate")
  if not ok or not s then return nil end
  s:RegisterForClicks("AnyUp", "AnyDown")
  s:Hide()
  s:SetScript("PreClick", function() pending = { prof = bar.prof, at = now(), from = bar.from } end)
  s:SetScript("OnEnter", function()
    if bar.open.LockHighlight then bar.open:LockHighlight() end
    if GameTooltip then
      GameTooltip:SetOwner(bar.open, "ANCHOR_TOP")
      GameTooltip:SetText("Open " .. (bar.prof or ""))
      GameTooltip:AddLine("Crafting needs the profession's window open."
        .. (Craft.ShouldHide({ at = now(), from = bar.from }) and " It opens out of sight (Settings > Skill-up planner)." or ""), 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  s:SetScript("OnLeave", function()
    if bar.open.UnlockHighlight then bar.open:UnlockHighlight() end
    if GameTooltip then GameTooltip:Hide() end
  end)
  return s
end

-- A row of craft buttons for one recipe. opts.from = "tab" (Eye's Professions tab: may open the
-- window hidden) or "panel" (beside the game's window). bar:Set(prof, recipeID, reagents, most)
-- with most = the most "Craft N" offers (a plan step's crafts; nil = what the bags make).
-- bar.status says what the buttons can't do. Height 22.
function Craft.Bar(parent, opts)
  opts = opts or {}
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetHeight(22)
  bar.from = opts.from or "tab"
  bar.one = W.Button(bar, "Craft", 64, function() Craft.Click(bar, 1) end)
  bar.one:SetPoint("LEFT", bar, "LEFT", 0, 0)
  bar.all = W.Button(bar, "Craft all", 92, function() Craft.Click(bar, bar.n) end)
  bar.all:SetPoint("LEFT", bar.one, "RIGHT", 6, 0)
  bar.open = W.Button(bar, "Open", 130, function() end)
  bar.open:SetPoint("LEFT", bar, "LEFT", 0, 0)
  bar.open:SetScript("OnShow", syncSoon); bar.open:SetScript("OnHide", syncSoon)
  bar.status = W.Text(bar, "GameFontDisableSmall")
  bar.status:SetPoint("LEFT", bar.all, "RIGHT", 8, 0); bar.status:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
  W.Tip(bar.one, "Craft one", "Makes one in the open profession window.")
  W.Tip(bar.all, "Craft several", "Makes as many as the button says, one after another, in the open profession window. Moving stops it.")
  bar.secure = secureFor(bar)
  function bar:Set(prof, recipeID, reagents, most)
    self.prof, self.recipeID, self.reagents, self.most, self.spell = prof, recipeID, reagents, most, Craft.Spell(prof)
    local st = Craft.State(prof, recipeID, reagents)
    local opening = st.state == "closed" or st.state == "combat"
    self.open:SetShown(opening)
    self.one:SetShown(not opening and st.state ~= "noWindow" and recipeID ~= nil)
    self.all:SetShown(self.one:IsShown())
    self.status:ClearAllPoints()
    self.status:SetPoint("LEFT", opening and self.open or self.all, "RIGHT", 8, 0); self.status:SetPoint("RIGHT", self, "RIGHT", 0, 0)
    local msg = ""
    if opening then
      self.open:SetText(st.state == "combat" and "In combat" or ("Open " .. prof))
      self.open:SetEnabled(st.state ~= "combat")
      if st.state == "combat" then msg = "opens after combat" end
    elseif st.state == "craft" then
      local n = most and math.min(most, st.n) or st.n
      self.n = math.max(1, n)
      self.one:SetEnabled(true); self.all:SetEnabled(self.n > 1)
      self.all:SetText("Craft " .. self.n)
      msg = st.n .. " in bags"
    else
      self.n = 0
      self.one:SetEnabled(false); self.all:SetEnabled(false); self.all:SetText("Craft all")
      msg = st.state == "unlearned" and "not learned yet" or st.state == "none" and "no materials in bags" or ""
    end
    W.Fit(self.status, msg)
    self:SetShown(st.state ~= "noWindow")
    syncSoon()
    return st
  end
  bars[#bars + 1] = bar
  return bar
end

-- Materials you craft yourself ------------------------------------------------------------------

-- The recipe that makes `itemID` in the open profession window, when this character knows it:
-- recipeID, its model (reagents, yield). nil otherwise (no window, another profession, not known).
function Craft.MaterialRecipe(itemID)
  local open = Craft.Window()
  local rid = open and ns.Professions.RecipeFor(itemID)
  if not rid or Craft.Learned(rid) ~= true then return nil end
  local r = ns.RecipeBook and ns.RecipeBook.Get(rid)
  if r and r.prof and r.prof ~= open then return nil end
  return rid, ns.Professions.Model(rid)
end

-- A small "Make N" button for a material row: shown when the open profession window can craft the
-- material and your bags hold fewer than the row needs. place(shown, button) re-anchors the row's
-- right-hand cell beside it. button:Set(itemID, need) -> whether it shows.
function Craft.MakeButton(row, place)
  local b = W.Button(row, "Make", 60, function(self) if self.rid and self.n > 0 then Craft.Do(self.rid, self.n) end end)
  b:SetHeight(16)
  b:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  W.Tip(b)
  b:Hide()
  function b:Set(itemID, need)
    local short = itemID and need and need - ns.Crafting.Have(itemID, "bags") or 0
    local rid, model
    if short > 0 then rid, model = Craft.MaterialRecipe(itemID) end
    if not rid then
      self.rid = nil
      if self:IsShown() then self:Hide(); if place then place(false, self) end end
      return false
    end
    local yield = math.max(1, model and model.outputMin or 1)
    local want = math.ceil(short / yield)
    local can = Craft.Available(rid, model and model.reagents)
    self.rid, self.n = rid, math.min(want, can)
    self:SetText("Make " .. want)
    self:SetEnabled(self.n > 0)
    local name = ns.Items.Label(itemID) or "it"
    self.tipTitle = "Craft " .. name
    self.tip = "You need " .. short .. " more than your bags hold. This crafts " .. want .. " in the open profession window"
      .. (self.n < want and (": your bags have materials for " .. self.n .. ".") or ".")
    if not self:IsShown() then self:Show(); if place then place(true, self) end end
    return true
  end
  return b
end

-- The same button on a W.ValueRow: its value moves left while the button shows.
function Craft.MakeOnRow(vr)
  vr.make = Craft.MakeButton(vr, function(on, b)
    vr.value:ClearAllPoints()
    vr.value:SetPoint("RIGHT", on and b or vr, on and "LEFT" or "RIGHT", on and -6 or 0, 0)
    vr.value:SetPoint("LEFT", vr.label, "RIGHT", W.GAP, 0)
  end)
  return vr.make
end

-- A Craft button's click: crafts in the open window, then says what happened.
function Craft.Click(bar, count)
  if not (bar.recipeID and Craft.IsOpen(bar.prof)) then return false end
  local ok, why = Craft.Do(bar.recipeID, count)
  W.Fit(bar.status, ok and ("crafting " .. (count or 1)) or why)
  return ok
end

On("PLAYER_REGEN_DISABLED", function()
  if back then back:Hide() end
  -- the last moment a secure button can be hidden: hide them all, and say Open waits
  for _, bar in ipairs(bars) do
    if bar.secure then bar.secure:Hide() end
    if bar.open:IsShown() then bar.open:SetText("In combat"); bar.open:SetEnabled(false) end
  end
end)
On("PLAYER_REGEN_ENABLED", function()
  for _, bar in ipairs(bars) do if bar.prof and bar:IsShown() then pcall(bar.Set, bar, bar.prof, bar.recipeID, bar.reagents, bar.most) end end
  Craft.Sync()
  Craft.SyncBack()
end)
On("UNIT_SPELLCAST_SENT", function(_, unit, _, _, spellID) Craft.Cast(unit, spellID) end)
On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID) Craft.Cast(unit, spellID) end)
On("TRADE_SKILL_SHOW", function() hookFrame(); onShow() end)
On("TRADE_SKILL_CLOSE", function() replacing = false; Craft.Reveal(); if dialog then dialog.Hide() end end)
-- the window can name its profession only once its list arrives
On("TRADE_SKILL_LIST_UPDATE", function() if replacing then openEye() end; Craft.SyncBack() end)
On("ADDON_LOADED", function(_, name) if name == "Blizzard_Professions" then hookFrame() end end)

return Craft
