-- Loads every file in the .toc order against minimal WoW stubs and drives the main events, to
-- catch load-order and nil errors outside the game. It does not prove anything renders.
local events, registered = {}, {}
local function fontString()
  local fs = { shown = false, text = "" }
  function fs:SetJustifyH() end; function fs:SetWidth(w) self.w = w end; function fs:SetWordWrap() end
  function fs:ClearAllPoints() end; function fs:SetPoint(...) self.point = { ... } end
  function fs:SetText(t) self.text = t end; function fs:SetTextColor() end
  function fs:Show() self.shown = true end; function fs:Hide() self.shown = false end
  function fs:IsShown() return self.shown end; function fs:GetStringWidth() return 10 end
  return fs
end
function CreateFrame()
  local f = {}
  function f:RegisterEvent(e) registered[e] = true end
  function f:SetScript(_, fn) events.handler = fn end
  return f
end
function time() return 1000000 end
function hooksecurefunc(t, name, fn) local orig = t[name]; t[name] = function(...) orig(...); fn(...) end end
C_AddOns = { GetAddOnMetadata = function() return "test" end, IsAddOnLoaded = function() return false end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
SlashCmdList = {}
Enum = { CraftingReagentType = { Basic = 1 } }
C_TradeSkillUI = { GetRecipeSchematic = function(id)
  return { outputItemID = 5000, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {
    { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 2589 } } } } }
end }
AHledgerAPI = { VERSION = 1, CREDIT = "Prices from AHledger (ahledger.com)",
  GetMarket = function() return "forever/pvp/horde/us" end, GetMarketLabel = function() return "PvP Horde (US)" end,
  GetPrice = function(id)
    if id == 2589 then return { minBuyout = 100, median = 110, updated = 999000 } end
    if id == 5000 then return { minBuyout = 500, median = 480, updated = 999000, soldPerDay = 5, quantity = 3 } end
  end,
  IsScannerOnly = function() return true end, RequestScannerOnly = function() return "on" end,
  GetTableInfo = function() return { market = "forever/pvp/horde/us", count = 10, updated = 999000 } end,
  GetAddonVersion = function() return "0.15.1" end }

local rows = {}
ScrollBoxListMixin = { Event = { OnInitializedFrame = "init" } }
local box = { callbacks = {} }
function box:RegisterCallback(e, fn, owner) self.callbacks[e] = fn end
function box:ForEachFrame(fn) for _, r in ipairs(rows) do fn(r.frame, r.node) end end
ProfessionsFrame = { CraftingPage = { RecipeList = { ScrollBox = box } } }
ProfessionsRecipeListRecipeMixin = { OnEnter = function() end }

local ns = {}
local toc = io.open("MerchantsEye.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then
    assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns)
  end
end
local function fire(e, ...) events.handler(nil, e, ...) end
fire("ADDON_LOADED", "MerchantsEye")
fire("PLAYER_LOGIN")

local function row(recipeID)
  local label = { w = 300 }
  function label:GetLeft() return 20 end; function label:GetWidth() return self.w end
  function label:SetWidth(w) self.w = w end; function label:SetWordWrap() end
  local frame = { Label = label }
  function frame:GetLeft() return 0 end; function frame:GetWidth() return 260 end
  function frame:CreateFontString() return fontString() end
  local node = { GetData = function() return recipeID and { recipeInfo = { recipeID = recipeID } } or {} end }
  rows[#rows + 1] = { frame = frame, node = node }
  return frame, node
end
local frame, node = row(77)
local hdr = row(nil)
box.callbacks.init(nil, frame, node)
box.callbacks.init(nil, hdr, rows[2].node)

local ok = true
local function check(cond, msg) if not cond then ok = false; print("FAIL " .. msg) end end
local errs = ns.Diagnostics.Errors()
check(#errs == 0, "no recorded errors: " .. tostring(errs[1]))
check(frame.MerchantsEyeSlots and frame.MerchantsEyeSlots[1].shown, "column shown on recipe row")
-- 500 sale - 25 fee - 200 materials = 275 on 200 -> +138%
check(frame.MerchantsEyeSlots[1].text == "+138%", "column text " .. tostring(frame.MerchantsEyeSlots[1].text))
check(frame.Label.w <= 260 - 48 - 6 - 20, "label narrowed to clear the column: " .. frame.Label.w)
check(hdr.MerchantsEyeSlots == nil, "no column on header rows")
SlashCmdList.MERCHANTSEYE("status")
SlashCmdList.MERCHANTSEYE("price 2589")
SlashCmdList.MERCHANTSEYE("mode money")
check(frame.MerchantsEyeSlots[1].text == "+2s 75c", "mode switch refreshes rows: " .. frame.MerchantsEyeSlots[1].text)
SlashCmdList.MERCHANTSEYE("mode both")
check(frame.MerchantsEyeSlots[1].text == "+138%" and frame.MerchantsEyeSlots[2].text == "+2s 75c" and frame.MerchantsEyeSlots[2].shown, "both mode = two columns")
check(frame.Label.w <= 260 - (4 + 44 + 6 + 70) - 6 - 20, "label clears both columns: " .. frame.Label.w)
SlashCmdList.MERCHANTSEYE("mode percent")
check(not frame.MerchantsEyeSlots[2].shown, "extra column hidden when leaving both mode")
check(#ns.Diagnostics.Errors() == 0, "no errors after slash commands: " .. tostring(ns.Diagnostics.Errors()[1]))
for _, m in ipairs(chat) do print("  chat: " .. m) end
print(ok and "load test passed" or "load test FAILED")
os.exit(ok and 0 or 1)
