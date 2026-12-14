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
-- A permissive stand-in for any frame type: records what matters, ignores the rest.
local Stub = {}
local function newObject(kind)
  local o = { kind = kind, shown = true, text = "", w = 0, h = 0, children = {} }
  return setmetatable(o, Stub)
end
Stub.__index = function(o, k)
  local m = rawget(Stub, k)
  if m then return m end
  -- WoW widget methods are CamelCase; anything else is an unset field.
  -- Fields Merchant's Eye stores on game frames start with MerchantsEye and are data.
  if type(k) == "string" and k:match("^%u") and not k:match("^MerchantsEye") then return function() end end
  return nil
end
function Stub.RegisterEvent(o, e) registered[e] = true end
function Stub.SetScript(o, name, fn) local sc = rawget(o, "scripts") or {}; rawset(o, "scripts", sc); sc[name] = fn; if name == "OnEvent" then events.handler = fn end end
function Stub.CreateFontString(o) local fs = newObject("FontString"); return fs end
-- Animation groups (LibDBIcon's fade): every method does nothing; CreateAnimation gives another.
local AnimMT = {}
local function anim() return setmetatable({}, AnimMT) end
AnimMT.__index = function(_, k) if k == "CreateAnimation" then return anim end return function() end end
function Stub.CreateAnimationGroup() return anim() end
function Stub.CreateTexture(o) local t = newObject("Texture"); rawset(t, "parent", o); return t end
function Stub.GetParent(o) return rawget(o, "parent") end
function Stub.SetText(o, t) o.text = t end
function Stub.GetText(o) return o.text end
function Stub.SetWidth(o, w) o.w = w end
function Stub.GetWidth(o) return o.w end
function Stub.SetHeight(o, h) o.h = h end
function Stub.GetHeight(o) return o.h end
function Stub.SetSize(o, w, h) o.w, o.h = w, h end
function Stub.Show(o) o.shown = true end
function Stub.Hide(o) o.shown = false end
function Stub.SetShown(o, v) o.shown = v and true or false end
function Stub.IsShown(o) return o.shown end
function Stub.GetStringWidth(o) return #tostring(o.text) * 6 end
function Stub.GetStringHeight(o) return 12 end
function Stub.SetChecked(o, v) o.checked = v end
function Stub.GetChecked(o) return o.checked end
function Stub.SetEnabled(o, v) o.enabled = v and true or false end
function Stub.GetFrameStrata() return "MEDIUM" end
function Stub.GetLeft() return 0 end
function Stub.IsOwned() return false end
function CreateFrame(kind, name, parent) local f = newObject(kind); if name then _G[name] = f end; return f end
C_Timer = { After = function(_, fn) fn() end }
C_Item = { GetItemNameByID = function(id) return "Item" .. id end, GetItemCount = function(id) return id == 2589 and 3 or 0 end }
GameTooltip = newObject("GameTooltip")
UIParent = newObject("UIParent"); UISpecialFrames = {}; Minimap = newObject("Minimap")
function time() return 1000000 end
function hooksecurefunc(t, name, fn)
  if type(t) == "string" then t, name, fn = _G, t, name end
  local orig = t[name]; t[name] = function(...) orig(...); fn(...) end
end
local settingsOpened, settingsPanel
Settings = { RegisterCanvasLayoutCategory = function(f) settingsPanel = f; return { GetID = function() return 7 end } end,
  RegisterAddOnCategory = function() end, OpenToCategory = function(id) settingsOpened = id end }
local postCalls = {}
local preCalls, linePostCalls = {}, {}
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) postCalls[#postCalls + 1] = fn end,
  AddTooltipPreCall = function(kind, fn) preCalls[#preCalls + 1] = fn end,
  AddLinePostCall = function(kind, fn) linePostCalls[kind] = fn end }
function IsShiftKeyDown() return false end; function IsAltKeyDown() return false end; function IsControlKeyDown() return false end
C_AddOns = { GetAddOnMetadata = function() return "test" end, IsAddOnLoaded = function() return false end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
SlashCmdList = {}
Enum = { CraftingReagentType = { Basic = 1 }, TooltipDataType = { Item = 0 }, TooltipDataLineType = { None = 0, SellPrice = 11 } }
C_TradeSkillUI = { GetRecipeInfo = function() return { relativeDifficulty = 1 } end, GetRecipeSchematic = function(id)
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
local form = newObject("Form")
ProfessionsFrame = newObject("ProfessionsFrame")
ProfessionsFrame.CraftingPage = { RecipeList = { ScrollBox = box }, SchematicForm = form }
function form.Init() end
ProfessionsRecipeListRecipeMixin = { OnEnter = function() end }

local ns = {}
local toc = io.open("MerchantsEye.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then
    assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns)
  end
end
local bought = {}
function BuyMerchantItem(i, q) bought[#bought + 1] = { i, q } end
function RepairAllItems() end; function GetRepairAllCost() return 512, true end
function TakeTaxiNode() end; function TaxiNodeCost() return 150 end
function SendMail() end; function GetSendMailPrice() return 30 end
local bagInfo = {}
C_Container = { UseContainerItem = function() end, GetContainerItemInfo = function(b, s) return bagInfo[b .. ":" .. s] end }
local function fire(e, ...) events.handler(nil, e, ...) end
fire("ADDON_LOADED", "MerchantsEye")
fire("PLAYER_LOGIN")
ns.db.settings.profit.compactList = false -- the full layout first; compact is checked below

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

-- Without TradeSkillMaster, Eye stands in for TSM's price call so addons that ask TSM (OneForAll, say) get Eye's scan prices.
check(ns.TSMStandIn.IsActive(), "TSM stand-in installed at login without TSM")
do
  local saved = ns.db.scan
  ns.db.scan = { at = time(), rows = 1, items = { [2589] = { 447, 28 } } }
  check(TSM_API.GetCustomPriceValue("DBMinBuyout", "i:2589") == 28, "stand-in answers OneForAll's call")
  check(TSM_API.GetCustomPriceValue("DBRegionSaleRate", "i:2589") == nil, "stand-in leaves other sources empty")
  ns.db.scan = saved
  local real = TSM_API
  TSM_API = nil
  C_AddOns.GetAddOnInfo = function(n) if n == "TradeSkillMaster" then return n, n, "", true, nil end end
  check(ns.TSMStandIn.Install() == false and TSM_API == nil, "no stand-in while the real TSM can load")
  C_AddOns.GetAddOnInfo = nil
  TSM_API = real
end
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
SlashCmdList.MERCHANTSEYE("pace on")
check(frame.MerchantsEyeSlots[3] and frame.MerchantsEyeSlots[3].shown and frame.MerchantsEyeSlots[3].text == "5/d", "pace column beside both: " .. tostring(frame.MerchantsEyeSlots[3] and frame.MerchantsEyeSlots[3].text))
-- Compact layout gives the name more room: money "+2.8s" in a 40 px slot
local fullLabel = frame.Label.w
frame.Label.w = 300
ns.db.settings.profit.compactList = true
ns.RecipeColumn.Refresh(true)
check(frame.MerchantsEyeSlots[2].text == "+2.8s", "compact money text: " .. tostring(frame.MerchantsEyeSlots[2].text))
check(frame.Label.w > fullLabel, "compact layout leaves the name wider: " .. frame.Label.w .. " vs " .. fullLabel)
ns.db.settings.profit.compactList = false
ns.RecipeColumn.Refresh(true)
SlashCmdList.MERCHANTSEYE("pace off")
check(not frame.MerchantsEyeSlots[3].shown, "pace column off")
SlashCmdList.MERCHANTSEYE("mode percent")
check(not frame.MerchantsEyeSlots[2].shown, "extra column hidden when leaving both mode")
check(#ns.Diagnostics.Errors() == 0, "no errors after slash commands: " .. tostring(ns.Diagnostics.Errors()[1]))
-- Detail panel: selecting a recipe fills the profit section and shopping table
form:Init({ recipeID = 77 })
local panel = _G.MerchantsEyePanel
check(panel ~= nil and panel.shown, "panel built and shown")
check(tostring(panel.title.text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == "Item5000", "panel title is the crafted item: " .. tostring(panel.title.text))
ns.DetailPanel.SetCrafts(5)
-- recipe needs 2 x item 2589 per craft, 3 owned: need 10, buy 7 at 1s each
-- Money is coin-coloured on screen; the checks read it as plain text.
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check(ns.DetailPanel._rows().fee and tostring(ns.DetailPanel._rows().fee.label.text):find("^AH cut"), "recipe panel says AH cut, as everywhere else: " .. tostring(ns.DetailPanel._rows().fee and ns.DetailPanel._rows().fee.label.text))
local prow = ns.DetailPanel._rows()
check(not prow.buyInstead.shown and prow.profit.shown, "recipe panel opens on how the profit adds up")
ns.DetailPanel.SetView("making")
check(prow.buyInstead.shown and plain(prow.buyInstead.value.text) == "25s 00c (crafting saves 15s 00c)", "craft or buy row: " .. tostring(prow.buyInstead.value.text))
check(prow.skill.shown and prow.skill.value.text == "Skill-up likely (yellow)", "skill-up row: " .. tostring(prow.skill.value.text))
check(prow.canMake.shown and prow.canMake.value.text == "1", "can craft now from 3 owned: " .. tostring(prow.canMake.value.text))
ns.DetailPanel.SetView("profit")
check(#ns.Diagnostics.Errors() == 0, "no errors after panel refresh: " .. tostring(ns.Diagnostics.Errors()[1]))
ns.DetailPanel.AddToList()
local groups = ns.Lists.Groups(ns.db.lists, "Shopping")
check(#groups == 1 and groups[1].recipeID == 77 and groups[1].crafts == 5, "add to list stores the recipe with 5 crafts")
-- Shopping list window: grouped by recipe, crafts editable, buy with a Confirm click
panel.buttons.view.scripts.OnClick()
local lw = _G.MerchantsEyeList
check(lw ~= nil and lw.shown, "View list opens the list window")
check(lw.sub.text == "1 recipe, 1 material to buy", "list window summary: " .. tostring(lw.sub.text))
check(plain(lw.total.value.text) == "7s 00c", "estimated total 7 x 1s: " .. tostring(lw.total.value.text))
check(lw.buyAll.enabled == false, "buying off while the AH is closed")
-- 10 crafts need 20, own 3, buy 17
ns.Lists.SetCrafts(ns.db.lists, "Shopping", 77, 10); ns.ListWindow.Refresh()
local sent, started, confirmed = {}, nil, nil
local quoteLeft = 10
function GetMoney() return 10000000 end
function GetTime() return 500 end
C_AuctionHouse = {
  MakeItemKey = function(id) return { itemID = id } end,
  SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
  IsThrottledMessageSystemReady = function() return true end,
  GetNumCommoditySearchResults = function() return 2 end,
  GetCommoditySearchResultInfo = function(_, i)
    return i == 1 and { unitPrice = 90, quantity = 5, numOwnerItems = 0 } or { unitPrice = 150, quantity = 20, numOwnerItems = 0 }
  end,
  HasFullCommoditySearchResults = function() return true end,
  GetQuoteDurationRemaining = function() return started and quoteLeft or 0 end,
  StartCommoditiesPurchase = function(id, qty, unit) started = { id, qty, unit } end,
  ConfirmCommoditiesPurchase = function(id, qty) confirmed = { id, qty } end,
  CancelCommoditiesPurchase = function() started = nil end,
}
Enum.AuctionHouseSortOrder = { Price = 0 }
C_Timer.After = function() end -- timeouts never fire in this test
fire("AUCTION_HOUSE_SHOW")
check(lw.buyAll.enabled == true, "buy all on at the AH")
-- Merchant's Hand is part of the addon now: its Search & Buy part takes the list (ns.Hand).
local handGot
local realSearch = ns.Hand.SearchItems
ns.Hand.SearchItems = function(items) handGot = items; return true end
ns.ListWindow.Refresh()
check(lw.toHand.shown and lw.toHand.enabled, "Search in Hand shown with Merchant's Hand at the AH")
lw.toHand.scripts.OnClick()
check(handGot and handGot[1].id == 2589 and handGot[1].qty > 0 and handGot[1].name, "materials sent to Hand with quantities")
check(lw.status.text:find("Sent 1 materials", 1, true), "status says it was sent: " .. tostring(lw.status.text))
ns.Hand.SearchItems = function() return false, "Open the auction house first" end
lw.toHand.scripts.OnClick()
check(lw.status.text:find("Open the auction house", 1, true), "Hand's refusal shown")
ns.Hand.SearchItems = realSearch
ns.ListWindow.Refresh()
check(plain(lw.gold.value.text) == "1000g 00s", "your gold shown: " .. tostring(lw.gold.value.text))
lw.buyAll.scripts.OnClick()
check(sent[1] == 2589, "buying searches the material first")
check(lw.buyAll.text == "Stop", "buy all turns into Stop")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
-- 17 to buy: 5 at 90c + 12 at 150c = 22s 50c
check(plain(lw.total.value.text) == "22s 50c", "live total for 17: " .. tostring(lw.total.value.text))
check(lw.total.value.text:find("|cff", 1, true), "money on the list is coin-coloured, as in the other windows")
check(lw.left.label.text == "Left after buying" and plain(lw.left.value.text) == "999g 77s", "gold left after buying: " .. tostring(lw.left.value.text))
check(_G.MerchantsEyeBuyPopup.primary.shown and _G.MerchantsEyeBuyPopup.primary.text == "Buy", "Buy offered after the search")
local pop = _G.MerchantsEyeBuyPopup
check(pop.shown and pop.heading.text == "17 x Item2589" and plain(pop.price.text) == "22s 50c", "buy popup: " .. tostring(pop.heading.text) .. " / " .. tostring(pop.price.text))
_G.MerchantsEyeBuyPopup.primary.scripts.OnClick()
check(started and started[1] == 2589 and started[2] == 17 and started[3] == 133, "asks the exact price for 17: " .. tostring(started and started[3]))
check(confirmed == nil, "nothing bought before Confirm")
fire("COMMODITY_PRICE_UPDATED", 150, 2600)
check(_G.MerchantsEyeBuyPopup.primary.text == "Confirm", "Confirm offered on the quote")
check(plain(pop.price.text) == "Pay 26s 00c?" and pop.warn.text:find("16%% more"), "quote and rise warning in the popup: " .. tostring(pop.warn.text))
_G.MerchantsEyeBuyPopup.primary.scripts.OnClick()
check(confirmed and confirmed[1] == 2589 and confirmed[2] == 17, "Confirm pays for 17")
fire("COMMODITY_PURCHASE_SUCCEEDED")
check(ns.db.mail[2589] and ns.db.mail[2589].qty == 17, "receipt kept while the items are in the mail")
check(lw.sub.text == "1 recipe, 0 materials to buy", "bought materials come off the list: " .. tostring(lw.sub.text))
check(lw.buyAll.text == "Buy all", "queue done")
check(not pop.shown, "popup closes when nothing is left to buy")
-- a failed quote never buys
ns.Lists.SetCrafts(ns.db.lists, "Shopping", 77, 20); ns.ListWindow.Refresh()
started, confirmed = nil, nil
lw.buyAll.scripts.OnClick(); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
_G.MerchantsEyeBuyPopup.primary.scripts.OnClick()
fire("COMMODITY_PRICE_UNAVAILABLE")
check(confirmed == nil and not ns.Buy.Busy(), "unavailable price ends the order without buying")
lw.buyAll.scripts.OnClick() -- Stop
check(lw.buyAll.text == "Buy all", "Stop ends the queue")
fire("AUCTION_HOUSE_CLOSED")
ns.ListWindow.Clear()
check(#ns.Lists.Groups(ns.db.lists, "Shopping") == 1, "first clear click only arms")
ns.ListWindow.Clear()
check(#ns.Lists.Groups(ns.db.lists, "Shopping") == 0, "second click clears")
-- Opens with the auction house only when the list has something on it
ns.ListWindow.Hide()
fire("AUCTION_HOUSE_SHOW")
check(not lw.shown, "empty list does not open with the AH")
fire("AUCTION_HOUSE_CLOSED")
ns.DetailPanel.AddToList()
fire("AUCTION_HOUSE_SHOW")
check(lw.shown, "list with items opens with the AH")
fire("AUCTION_HOUSE_CLOSED")
check(not lw.shown, "auto-opened list closes with the AH")
SlashCmdList.MERCHANTSEYE("list")
check(lw.shown, "/meye list opens the window")
SlashCmdList.MERCHANTSEYE("list")
check(not lw.shown, "/meye list toggles it closed")
check(#ns.Diagnostics.Errors() == 0, "no errors in list window: " .. tostring(ns.Diagnostics.Errors()[1]))
ns.DetailPanel.SetCrafts(0)
check(ns.DetailPanel.Crafts() == 1, "craft count floors at 1")
-- Edge tabs another frame hangs on the window's right edge push the panel past them
function ProfessionsFrame.GetRight() return 1000 end
function ProfessionsFrame.GetTop() return 800 end
function ProfessionsFrame.GetBottom() return 100 end
local edgeTab = newObject("Button")
function edgeTab.GetLeft() return 1002 end; function edgeTab.GetRight() return 1088 end
function edgeTab.GetTop() return 760 end; function edgeTab.GetBottom() return 680 end
local farFrame = newObject("Frame") -- a big frame elsewhere must not count
function farFrame.GetLeft() return 1500 end; function farFrame.GetRight() return 1900 end
function farFrame.GetTop() return 700 end; function farFrame.GetBottom() return 200 end
function ProfessionsFrame.GetChildren() return edgeTab, farFrame end
check(ns.DetailPanel.EdgeReach() == 88, "edge tabs detected: " .. tostring(ns.DetailPanel.EdgeReach()))
-- A forbidden frame raises on every call; the scan must skip it, not fail
local forbidden = setmetatable({}, { __index = function() error("Attempt to access forbidden object") end })
function ProfessionsFrame.GetChildren() return forbidden, edgeTab, farFrame end
check(ns.DetailPanel.EdgeReach() == 88, "forbidden frame skipped: " .. tostring(select(2, pcall(ns.DetailPanel.EdgeReach))))
ns.DetailPanel.Place()
check(#ns.Diagnostics.Errors() == 0, "place survives forbidden frames: " .. tostring(ns.Diagnostics.Errors()[1]))
function ProfessionsFrame.GetChildren() return edgeTab, farFrame end
edgeTab:Hide()
check(ns.DetailPanel.EdgeReach() == 0, "hidden tabs ignored")
ns.DetailPanel.SetCollapsed(true)
check(not panel.shown, "collapse hides panel")
ns.DetailPanel.SetCollapsed(false)
-- Several recipes and loose items draw in one go; the commodity check never passes an item ID
-- to GetItemCommodityStatus (it wants a bag location and raises on a number in the game).
C_AuctionHouse.GetItemCommodityStatus = function(loc) if type(loc) ~= "table" then error("Usage: GetItemCommodityStatus(itemLocation)") end end
Enum.ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }
C_Item.GetItemInfo = function(id) return "Item" .. id, nil, nil, nil, nil, nil, nil, id == 9999 and 1 or 200 end
ns.Lists.Clear(ns.db.lists, "Shopping")
ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 1, outputID = 6001, crafts = 2, reagents = { { id = 2589, qty = 3 }, { id = 2592, qty = 1 } } }, 1)
ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 2, outputID = 6002, crafts = 1, reagents = { { id = 4306, qty = 2 } } }, 1)
ns.Lists.Add(ns.db.lists, nil, { { id = 9999, buy = 4 } }, 1)
ns.ListWindow.Open()
check(#ns.Diagnostics.Errors() == 0, "multi-recipe list draws without errors: " .. tostring(ns.Diagnostics.Errors()[1]))
check(lw.sub.text == "2 recipes, 3 materials to buy", "all recipes and materials counted (one is in the mail): " .. tostring(lw.sub.text))
check(ns.LiveAH.IsCommodity(2589) == true and ns.LiveAH.IsCommodity(9999) == false, "commodity from stack size")
ns.ListWindow.Hide()
-- Names, once seen, stay even when the game's lookup returns nil again
check(ns.Items.Name(2589) == "Item2589", "name read")
local realName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function() return nil end
local oldInfo = C_Item.GetItemInfo; C_Item.GetItemInfo = function() return nil end
local asked = 0; C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
check(ns.Items.Name(2589) == "Item2589", "name kept when the lookup forgets it")
check(ns.db.names[2589] == "Item2589", "name saved for next session")
check(ns.Items.Label(424242) == "Loading item 424242...", "unloaded item says it is loading")
ns.Items.Name(424242); ns.Items.Name(424242)
check(asked == 1, "a missing item is requested once: " .. asked)
C_Item.GetItemNameByID, C_Item.GetItemInfo = realName, oldInfo
-- Settings page: registered with the game's settings, opened by /meye, controls change settings
check(settingsPanel ~= nil, "settings page registered")
SlashCmdList.MERCHANTSEYE("")
check(settingsOpened == 7, "/meye opens the settings page")
settingsPanel.scripts.OnShow()
check(#ns.Diagnostics.Errors() == 0, "settings page draws: " .. tostring(ns.Diagnostics.Errors()[1]))
ns.SettingsPanel.Update()
-- find the "Also show sales pace" check and the tooltip master switch, and click them
ns.db.settings.profit.showPace = false
for _, f in ipairs(ns.SettingsPanel._rows()) do
  if f.check and f.item.label == "Also show sales pace" then f.check:SetChecked(true); f.check.scripts.OnClick(f.check) end
  if f.button and f.item.label == "Column shows" then f.button.scripts.OnClick(f.button, "LeftButton") end
end
check(ns.db.settings.profit.showPace == true, "settings check turns pace on")
local gridRow, headers = nil, 0
for _, f in ipairs(ns.SettingsPanel._rows()) do
  if f.item.kind == "grid" and f.item.label == "In the details, show" then gridRow = f end
  if f.item.kind == "header" then headers = headers + 1 end
end
check(headers >= 8 and gridRow and #gridRow.checks == #ns.TooltipLines.LINES, "settings: sections and a grid of detail lines")
local firstLine = ns.TooltipLines.LINES[1]
gridRow.checks[1]:SetChecked(false); gridRow.checks[1].scripts.OnClick(gridRow.checks[1])
check(ns.db.settings.tooltip.lines[firstLine] == false, "settings grid switches a detail line off")
gridRow.checks[1]:SetChecked(true); gridRow.checks[1].scripts.OnClick(gridRow.checks[1])
check(ns.db.settings.tooltip.lines[firstLine] == true, "and back on")
check(ns.db.settings.profit.listMode == "money", "settings choice button cycles the column mode: " .. ns.db.settings.profit.listMode)
check(#ns.Diagnostics.Errors() == 0, "no errors after settings changes: " .. tostring(ns.Diagnostics.Errors()[1]))
-- Item tooltips: our block is appended through the tooltip post-call
check(#postCalls == 1, "tooltip post-call registered")
local tip = { lines = {} }
-- colour codes dropped and coin icons read back as g/s/c, so checks can compare plain text
local function plain(t)
  t = t:gsub("|T[^|]*UI%-MoneyIcons:%d+:%d+:2:0:64:16:(%d+):[^|]*|t", { ["0"] = "g", ["16"] = "s", ["32"] = "c" })
  return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
function tip:AddLine(t) self.lines[#self.lines + 1] = plain(t) end
function tip:AddDoubleLine(l, r) self.lines[#self.lines + 1] = plain(l) .. "=" .. plain(r) end
postCalls[1](tip, { id = 2589, lines = { { leftText = "Item2589" } } })
check(#tip.lines == 1 and tip.lines[1] == "AH Price: 1s", "plain view: one AH Price line, no block: " .. table.concat(tip.lines, " | "))
-- with a Sell Price line, the AH Price goes right under it, and not again at the end
check(#preCalls == 1 and linePostCalls[11], "sell price line hook registered")
local st = { lines = {} }; st.AddLine = tip.AddLine; st.AddDoubleLine = tip.AddDoubleLine
local sell = { type = 11 }
local sd = { id = 2589, lines = { { type = 0, leftText = "Item2589" }, sell, { type = 0 } } }
preCalls[1](st, sd)
st:AddLine("Item2589"); linePostCalls[0](st, sd.lines[1])
st:AddLine("Sell Price: 5c"); linePostCalls[11](st, sell)
st:AddLine("Last game line"); linePostCalls[0](st, sd.lines[3])
st:AddLine("Other addon line")
postCalls[1](st, sd)
check(table.concat(st.lines, " | ") == "Item2589 | Sell Price: 5c | AH Price: 1s | Last game line | Other addon line", "AH Price under Sell Price, with coin icons: " .. table.concat(st.lines, " | "))
-- a stack of 4: Sell Price's line carries the stack's vendor value, so AH Price is for 4 too
do
  local oldInfo = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id) if id == 2589 then return "Item2589", nil, 1, 5, 1, "", "", 200, "", 0, 5 end end
  local kt = { lines = {} }; kt.AddLine = tip.AddLine; kt.AddDoubleLine = tip.AddDoubleLine
  local ksell = { type = 11, price = 20 }
  local kd = { id = 2589, lines = { { type = 0, leftText = "Item2589" }, ksell } }
  preCalls[1](kt, kd)
  kt:AddLine("Item2589"); linePostCalls[0](kt, kd.lines[1])
  kt:AddLine("Sell Price: 20c"); linePostCalls[11](kt, ksell)
  postCalls[1](kt, kd)
  check(kt.lines[3] == "AH Price: 4s  (1s each)", "stack of 4: AH Price for the stack, one beside it: " .. tostring(kt.lines[3]))
  C_Item.GetItemInfo = oldInfo
end
-- no Sell Price: it goes where Sell Price would be, after the game's last line
local nt = { lines = {} }; nt.AddLine = tip.AddLine; nt.AddDoubleLine = tip.AddDoubleLine
local nd = { id = 2589, lines = { { type = 0, leftText = "Item2589" }, { type = 0 } } }
preCalls[1](nt, nd)
nt:AddLine("Item2589"); linePostCalls[0](nt, nd.lines[1])
nt:AddLine("Crafting Reagent"); linePostCalls[0](nt, nd.lines[2])
nt:AddLine("Other addon line")
postCalls[1](nt, nd)
check(table.concat(nt.lines, " | ") == "Item2589 | Crafting Reagent | AH Price: 1s | Other addon line", "no Sell Price: AH Price after the game's lines: " .. table.concat(nt.lines, " | "))
-- with the game's SetTooltipMoney, the AH Price uses its money frame (as Sell Price does)
local moneyCalls = {}
SetTooltipMoney = function(f, money, kind, prefix, suffix) moneyCalls[#moneyCalls + 1] = { f, money, prefix, suffix } end
local mt = { lines = {}, GetName = function() return "GameTooltip" end }; mt.AddLine = tip.AddLine; mt.AddDoubleLine = tip.AddDoubleLine
postCalls[1](mt, { id = 2589, lines = { { leftText = "Item2589" } } })
check(#mt.lines == 0 and #moneyCalls == 1 and moneyCalls[1][1] == mt and moneyCalls[1][2] == 100 and moneyCalls[1][3] == "AH Price:" and moneyCalls[1][4] == nil,
  "AH Price drawn with the game's money frame")
SetTooltipMoney = nil
-- the AH Price money frame takes the Sell Price frame's fonts and label-to-coin gap
local function fs(font) local f = { font = font }
  function f:GetFont() return self.font, 12, "" end
  function f:SetFont(a) self.font = a end
  function f:GetTextColor() return 1, 1, 1 end; function f:SetTextColor() end
  return f end
local function mframe(name, x, font)
  local p = fs(font); p.IsShown = function() return true end; p.GetText = function() return "Price:" end
  local copper = { IsShown = function() return true end, Text = fs(font), x = x }
  function copper:GetWidth() return 34 end
  function copper:GetPoint() return "RIGHT", p, "RIGHT", self.x, 0 end
  function copper:ClearAllPoints() end
  function copper:SetPoint(_, _, _, nx) self.x = nx end
  return { name = name, IsShown = function() return true end, GetName = function() return name end, PrefixText = p, CopperButton = copper }
end
_G.GameTooltipMoneyFrame1 = mframe("GameTooltipMoneyFrame1", 40, "SellFont")
_G.GameTooltipMoneyFrame2 = mframe("GameTooltipMoneyFrame2", 48, "OtherFont")
local relaid
MoneyFrame_Update = function(n) relaid = n end
SetTooltipMoney = function(f) f.shownMoneyFrames = 2 end
local at = { lines = {}, GetName = function() return "GameTooltip" end }; at.AddLine = tip.AddLine; at.AddDoubleLine = tip.AddDoubleLine
postCalls[1](at, { id = 2589, lines = { { leftText = "Item2589" } } })
local ours = _G.GameTooltipMoneyFrame2
check(ours.CopperButton.x == 40 and ns.Tooltip.moneyFrames:find("#1 shown", 1, true) and ours.CopperButton.Text.font == "SellFont" and ours.PrefixText.font == "SellFont" and relaid == "GameTooltipMoneyFrame2"
  and ns.Tooltip.inlineHow:find("matched to Sell Price", 1, true),
  "AH Price coins match Sell Price's font and gap: " .. tostring(ours.CopperButton.x) .. " " .. tostring(ns.Tooltip.inlineHow))
_G.GameTooltipMoneyFrame1, _G.GameTooltipMoneyFrame2, MoneyFrame_Update = nil, nil, nil
-- without it, the coins are sized like the Sell Price coins in the same tooltip
_G.GameTooltipMoneyFrame1 = { IsShown = function() return true end, GetName = function() return "GameTooltipMoneyFrame1" end }
_G.GameTooltipMoneyFrame1SilverButton = { IsShown = function() return true end, GetHeight = function() return 15.2 end }
SetTooltipMoney = function() error("no money frames here") end
local zt = { lines = {}, GetName = function() return "GameTooltip" end, shownMoneyFrames = 1 }
function zt:AddLine(t) self.lines[#self.lines + 1] = t end; zt.AddDoubleLine = zt.AddLine
postCalls[1](zt, { id = 2589, lines = { { leftText = "Item2589" } } })
check(zt.lines[1] and zt.lines[1]:find("UI-MoneyIcons:15:15:", 1, true) and ns.Tooltip.inlineHow:find("15 px (read off Sell Price)", 1, true),
  "coins sized like the Sell Price line: " .. tostring(zt.lines[1]) .. " / " .. tostring(ns.Tooltip.inlineHow))
_G.GameTooltipMoneyFrame1, _G.GameTooltipMoneyFrame1SilverButton = nil, nil
check(ns.Diagnostics.Errors()[#ns.Diagnostics.Errors()]:find("tooltip money frame", 1, true), "money frame failure recorded for /meye status")
for i = #ns.Diagnostics.Errors(), 1, -1 do if ns.Diagnostics.Errors()[i]:find("tooltip money frame", 1, true) then table.remove(ns.Diagnostics.Errors(), i) end end
SetTooltipMoney = nil
local dt = { lines = {} }; dt.AddLine = tip.AddLine; dt.AddDoubleLine = tip.AddDoubleLine
IsShiftKeyDown = function() return true end
postCalls[1](dt, { id = 2589, lines = { { leftText = "Item2589" } } })
IsShiftKeyDown = function() return false end
check(dt.lines[2]:find("^Merchant's Eye \194\183 PvP Horde %(US%)=") and dt.lines[#dt.lines] == "Prices from AHledger (ahledger.com)", "Shift: the full block with credit: " .. table.concat(dt.lines, " | "))
local crateTip = { lines = {} }; crateTip.AddLine = tip.AddLine; crateTip.AddDoubleLine = tip.AddDoubleLine
ns.Items.Name(5000)
postCalls[1](crateTip, { id = 7777, lines = { { leftText = "Waylaid Crate: Test" },
  { leftText = "Use: Fill the crate with any bundle from the following list:\n- 20 Item2589\n- 5 Item5000\n- 3 Mystery Ore" } } })
local ct = table.concat(crateTip.lines, " | ")
check(ct:find("Cost to fill (one bundle)=you pay", 1, true) and ct:find("20 Item2589 (have 3)  (cheapest)=17s", 1, true)
  and ct:find("5 Item5000=25s", 1, true) and ct:find("3 Mystery Ore=item not seen yet", 1, true), "crate fill costs: " .. ct)
check(ns.db.crates[7777] and #ns.db.crates[7777].bundles == 3, "crate bundles remembered")
AHledgerAPI.IsTooltipOn = function() return true end
local dupTip = { lines = {} }; dupTip.AddLine = tip.AddLine; dupTip.AddDoubleLine = tip.AddDoubleLine
postCalls[1](dupTip, { id = 2589 })
check(#dupTip.lines == 0, "nothing while AHledger draws its own tooltip")
AHledgerAPI.IsTooltipOn = function() return false end
SlashCmdList.MERCHANTSEYE("tooltip pace off")
check(ns.db.settings.tooltip.lines.pace == false, "/meye tooltip pace off")
-- Vendor flips: a merchant sells item 5000 (lowest 5s, 5 a day) for 20c and item 2589 for 99c
MERCHANT_ITEMS_PER_PAGE = 10
local mprices = { [1] = { 5000, 20 }, [2] = { 2589, 99 } }
function GetMerchantNumItems() return 2 end
function GetMerchantItemID(i) return mprices[i] and mprices[i][1] end
function GetMerchantItemInfo(i) return "x", nil, mprices[i][2], 1, -1, true, true, false end
MerchantFrame = newObject("Frame"); MerchantFrame.selectedTab = 1
local merchantUpdated = 0
function MerchantFrame_UpdateMerchantInfo() merchantUpdated = merchantUpdated + 1 end
for i = 1, 10 do
  local b = CreateFrame("Button", "MerchantItem" .. i .. "ItemButton"); b.GetID = function() return i end
  b.shown = i <= 2
end
fire("MERCHANT_SHOW")
local axe = _G.MerchantItem1ItemButton.MerchantsEyeDeal
check(axe and axe.shown and axe.text == "+4.4s!", "flip marker on the profitable item, flagged for a thin market: " .. tostring(axe and axe.text))
check(not (_G.MerchantItem2ItemButton.MerchantsEyeDeal and _G.MerchantItem2ItemButton.MerchantsEyeDeal.shown), "no marker under 1s profit")
MerchantFrame_UpdateMerchantInfo()
check(merchantUpdated == 1 and axe.shown, "markers redrawn after the merchant page updates")
local vtip = { lines = {} }; vtip.AddLine = tip.AddLine; vtip.AddDoubleLine = tip.AddDoubleLine
postCalls[1](vtip, { id = 5000 })
check(vtip.lines[3] == "Flip on the AH=+4s 36c each" and vtip.lines[4] == "Only 3 listed: one sale can move the price" and vtip.lines[5] == "Sells at 4s 80c, less 24c cut (5%)", "flip in merchant tooltip: " .. table.concat(vtip.lines, " | "))
AHledgerAPI.IsTooltipOn = function() return true end
local ftip = { lines = {} }; ftip.AddLine = tip.AddLine; ftip.AddDoubleLine = tip.AddDoubleLine
postCalls[1](ftip, { id = 5000 })
check(ftip.lines[2] == "Merchant's Eye" and ftip.lines[3] == "Flip on the AH=+4s 36c each", "flip shows even beside AHledger's tooltip: " .. table.concat(ftip.lines, " | "))
AHledgerAPI.IsTooltipOn = function() return false end
-- Disenchanting: gear worth more as materials gets a "Disenchant:" line in the plain view
do
  local oldPrice, oldInfo, oldLvl = AHledgerAPI.GetPrice, C_Item.GetItemInfo, C_Item.GetDetailedItemLevelInfo
  AHledgerAPI.GetPrice = function(id)
    if id == 10940 then return { minBuyout = 2000, median = 2000, updated = 999000, soldPerDay = 50, quantity = 200 } end
    if id == 7001 then return { minBuyout = 300, median = 300, updated = 999000, soldPerDay = 2, quantity = 20 } end
    return oldPrice(id)
  end
  C_Item.GetItemInfo = function(id)
    if id == 7001 then return "Item7001", nil, 2, 18, 13, "Armor", "Cloth", 1, "INVTYPE_CHEST", nil, 25, 4, 1 end
    return oldInfo(id)
  end
  C_Item.GetDetailedItemLevelInfo = nil
  ns.Market.Invalidate()
  IsShiftKeyDown = function() return false end
  local det = { lines = {} }; det.AddLine = tip.AddLine; det.AddDoubleLine = tip.AddDoubleLine
  postCalls[1](det, { id = 7001, lines = { { leftText = "Item7001" } } })
  local all = table.concat(det.lines, " | ")
  check(all:find("Disenchant: ", 1, true) and all:find("best, +", 1, true), "plain tooltip shows disenchant as best use: " .. all)
  IsShiftKeyDown = function() return true end
  local det2 = { lines = {} }; det2.AddLine = tip.AddLine; det2.AddDoubleLine = tip.AddDoubleLine
  postCalls[1](det2, { id = 7001, lines = { { leftText = "Item7001" } } })
  local all2 = table.concat(det2.lines, " | ")
  check(all2:find("Disenchant (expected)", 1, true) and all2:find("2-3 Item10940 (75%)", 1, true), "Shift shows the materials: " .. all2)
  IsShiftKeyDown = function() return false end
  AHledgerAPI.GetPrice, C_Item.GetItemInfo, C_Item.GetDetailedItemLevelInfo = oldPrice, oldInfo, oldLvl
  ns.Market.Invalidate()
end
ns.db.settings.vendor.minProfit = 1000
check(ns.VendorMarkers.Update() == 0 and not axe.shown, "raising the minimum hides the marker")
ns.db.settings.vendor.minProfit = 100
-- Ledger: buying at the merchant and selling into it are recorded
BuyMerchantItem(1, 3)
local e1 = ns.db.ledger.entries[#ns.db.ledger.entries]
check(#bought == 1 and e1 and e1.kind == "buy" and e1.id == 5000 and e1.qty == 3 and e1.total == 60, "vendor purchase recorded")
-- Goods sold in stacks (200 arrows for 10c): the ledger counts the stack's price, not 200 x the
-- rounded-up 1c each (which recorded 2s for 10c of arrows)
do
  local n0, oldNum, oldInfo = #ns.db.ledger.entries, GetMerchantNumItems, GetMerchantItemInfo
  mprices[3] = { 2512, 10 }
  GetMerchantNumItems = function() return 3 end
  GetMerchantItemInfo = function(i) return "x", nil, mprices[i][2], i == 3 and 200 or 1, -1, true, true, false end
  fire("MERCHANT_UPDATE")
  BuyMerchantItem(3)
  local a = ns.db.ledger.entries[#ns.db.ledger.entries]
  check(a.id == 2512 and a.qty == 200 and a.total == 10, "a stack of 200 for 10c is recorded as 10c: " .. tostring(a.total))
  BuyMerchantItem(3, 400)
  check(ns.db.ledger.entries[#ns.db.ledger.entries].total == 20, "two stacks: 20c")
  check(ns.Vendor.Price(2512) == 1, "the unit price shown stays rounded up to whole copper")
  for i = #ns.db.ledger.entries, n0 + 1, -1 do table.remove(ns.db.ledger.entries, i) end
  for i = #bought, 2, -1 do bought[i] = nil end
  mprices[3], GetMerchantNumItems, GetMerchantItemInfo = nil, oldNum, oldInfo
  ns.db.vendor[2512] = nil
  fire("MERCHANT_UPDATE")
end
MerchantFrame.shown = true
C_Item.GetItemInfo = function(id) if id == 2589 then return "Item2589", nil, nil, nil, nil, nil, nil, 20, nil, nil, 5 end end
bagInfo["0:1"] = { itemID = 2589, stackCount = 4 }
C_Container.UseContainerItem(0, 1)
local e2 = ns.db.ledger.entries[#ns.db.ledger.entries]
check(e2.kind == "sell" and e2.src == "vendor" and e2.total == 20 and e2.qty == 4, "vendor sale recorded")
bagInfo["0:1"] = nil -- sold: the merchant took it
-- Items with a sell price that merchants refuse (Core/Unsellable.lua): known ones count as worth
-- nothing to a vendor; a refusal takes back the sale just recorded and flags the item.
do
  local oldInfo, oldTime = C_Item.GetItemInfo, GetTime
  C_Item.GetItemInfo = function(id)
    if id == 5530 then return "Blinding Powder", nil, 1, 1, 1, "", "", 20, "", 0, 125 end
    if id == 4444 then return "Odd Dust", nil, 1, 1, 1, "", "", 20, "", 0, 50 end
    if id == 4445 then return "Plain Dust", nil, 1, 1, 1, "", "", 20, "", 0, 40 end
    return oldInfo(id)
  end
  local U = ns.Unsellable
  check(U.SellPrice(5530) == 0 and U.SellPrice(4444) == 50 and U.SellPrice(1) == nil, "a known unsellable item is worth nothing to a vendor")
  local before = #ns.db.ledger.entries
  bagInfo["0:2"] = { itemID = 5530, stackCount = 3 }
  C_Container.UseContainerItem(0, 2)
  check(#ns.db.ledger.entries == before, "no vendor sale recorded for an item vendors refuse")
  bagInfo["0:3"] = { itemID = 4444, stackCount = 2 }
  C_Container.UseContainerItem(0, 3)
  check(#ns.db.ledger.entries == before + 1, "a sale is recorded before the merchant answers")
  fire("UI_ERROR_MESSAGE", 1, "The merchant doesn't want that item.")
  check(#ns.db.ledger.entries == before and U.Is(4444) and U.Why(4444) == "auto", "a refusal takes the sale back and flags the item")
  check(U.SellPrice(4444) == 0, "a flagged item has no vendor price")
  SlashCmdList.MERCHANTSEYE("nosell 4444")
  check(not U.Is(4444) and U.SellPrice(4444) == 50, "/meye nosell clears a flag")
  SlashCmdList.MERCHANTSEYE("nosell item:5530")
  check(not U.Is(5530) and ns.db.unsellable[5530] == false, "a known item can be cleared")
  SlashCmdList.MERCHANTSEYE("nosell 5530")
  check(U.Is(5530) and ns.db.unsellable[5530] == nil, "and flagged again")
  SlashCmdList.MERCHANTSEYE("nosell")
  -- another error, or a refusal long after the item was offered, flags nothing
  C_Container.UseContainerItem(0, 3)
  fire("UI_ERROR_MESSAGE", 1, "You can't do that yet.")
  check(not U.Is(4444), "other errors flag nothing")
  C_Container.UseContainerItem(0, 3)
  GetTime = function() return oldTime() + 10 end
  fire("UI_ERROR_MESSAGE", 1, "The merchant doesn't want that item.")
  check(not U.Is(4444), "a late refusal flags nothing")
  GetTime = oldTime
  -- a bagful sold at once (a junk seller): the refusal can't be pinned on one, so none is flagged
  bagInfo["0:4"] = { itemID = 4445, stackCount = 1 }
  C_Container.UseContainerItem(0, 3); C_Container.UseContainerItem(0, 4)
  fire("UI_ERROR_MESSAGE", 1, "The merchant doesn't want that item.")
  check(not U.Is(4444) and not U.Is(4445), "several items offered: nothing flagged")
  local function sales(id) local n = 0; for _, e in ipairs(ns.db.ledger.entries) do if e.id == id and e.kind == "sell" then n = n + 1 end end; return n end
  local s44, s45 = sales(4444), sales(4445)
  C_Container.UseContainerItem(0, 3); C_Container.UseContainerItem(0, 4)
  bagInfo["0:4"] = nil -- that one sold; the refused one is still in its slot
  fire("UI_ERROR_MESSAGE", 1, "The merchant doesn't want that item.")
  check(U.Is(4444) and not U.Is(4445), "the one left in the bags is the refused one")
  check(sales(4444) == s44 and sales(4445) == s45 + 1, "its sale is taken back, not the one sold after it")
  U.Set(4444, false)
  MerchantFrame.shown = false
  C_Container.UseContainerItem(0, 3)
  fire("UI_ERROR_MESSAGE", 1, "The merchant doesn't want that item.")
  check(not U.Is(4444), "nothing offered while no merchant is open")
  MerchantFrame.shown = true
  C_Item.GetItemInfo = oldInfo
  while #ns.db.ledger.entries > before do table.remove(ns.db.ledger.entries) end -- the late test's sales
end
local vt = { lines = {} }; vt.AddLine = tip.AddLine; vt.AddDoubleLine = tip.AddDoubleLine
IsShiftKeyDown = function() return true end
postCalls[1](vt, { id = 5000 })
IsShiftKeyDown = function() return false end
local vtext = table.concat(vt.lines, " | ")
check(vtext:find("Vendor sells for=20c", 1, true) and vtext:find("You bought=3 at 20c", 1, true), "tooltip shows vendor price and what you paid: " .. vtext)
-- other costs: Repair All (not from the guild bank), postage, flights
fire("MERCHANT_SHOW")
RepairAllItems(); RepairAllItems(true)
TakeTaxiNode(2); SendMail("Nobody", "hi", ""); fire("MAIL_FAILED"); SendMail("Bob", "hi", ""); fire("MAIL_SEND_SUCCESS")
local ex = ns.Ledger.Expenses(ns.db.ledger)
check(ex.repair == 512 and ex.flight == 150 and ex.postage == 30 and ex.total == 692, "repairs, flights and postage recorded: " .. ex.total)
fire("MERCHANT_CLOSED")
check(not axe.shown and ns.Vendor.Current(5000) == nil, "markers and current prices cleared on close")
local ctip = { lines = {} }; ctip.AddLine = tip.AddLine; ctip.AddDoubleLine = tip.AddDoubleLine
postCalls[1](ctip, { id = 5000 })
check(not table.concat(ctip.lines, "|"):find("Flip"), "no flip away from the merchant")
-- Ledger: auction house mail invoices, each counted once
local inbox = {
  { "seller", "Item5000", "", 1980, 1980, 50, 98, 0, 0, 0, 2 }, -- the buyer's name is still blank on the first read
  { "buyer", "Item2589", "Ann", 300, 300, 0, 0, 0, 0, 0, 3 },
  {}, -- an auction that expired: no invoice, the item comes back
}
function GetInboxNumItems() return #inbox end
function GetInboxInvoiceInfo(i) return unpack(inbox[i]) end
function GetInboxHeaderInfo(i) return nil, nil, "Auction House", i == 3 and "Auction expired: Item5000" or "Sold", 0, 0, 29.5 end
function GetInboxItem(i) if i == 3 then return "Item5000", 5000, nil, 2 end end
function GetInboxItemLink(i) return i == 2 and "|Hitem:2589::|h[x]|h" or nil end
local before = #ns.db.ledger.entries
fire("MAIL_INBOX_UPDATE")
inbox[1][3] = "Bob" -- and filled in on the next
fire("MAIL_INBOX_UPDATE")
check(#ns.db.ledger.entries == before + 2, "two invoices recorded once each: " .. (#ns.db.ledger.entries - before))
local sale = ns.Ledger.ForItem(ns.db.ledger, 5000, "Item5000")
check(sale.sold == 2 and sale.fees == 98 and sale.profit == 1980 - 98 - 40, "AH sale matched to the vendor cost: " .. tostring(sale.profit))
check(#ns.db.ledger.failed == 1 and ns.db.ledger.failed[1].reason == "expired" and ns.db.ledger.failed[1].qty == 2, "expired auction recorded once")
do
  local info = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id) if id == 5000 then return "Item5000", nil, 1, 1, 1, "x", "y", 20, "", 1, 100 end return info(id) end
  local dep, exact = ns.LedgerRecorder.Forfeited(5000, 2)
  local dur = ns.hand and ns.hand.settings and ns.hand.settings.post.duration or 3
  check(dep == ns.Deposit.Formula(100, dur, 2) and not exact, "an auction that came back: deposit lost worked out from the vendor price: " .. tostring(dep))
  ns.Poster.Remember({ id = 5000, unitPrice = 990, qty = 2, deposit = 120, duration = 3 })
  dep, exact = ns.LedgerRecorder.Forfeited(5000, 1)
  check(dep == 60 and exact, "and exact when Hand posted it: " .. tostring(dep))
  C_Item.GetItemInfo = info
end
check(sale.expired == 1 and sale.saleRate == 0.5, "sale rate: 1 sold, 1 came back: " .. tostring(sale.saleRate))
check(select(1, ns.LedgerRecorder.FailedReason("Auction cancelled: Linen Cloth")) == "cancelled", "cancelled mail recognised")
SlashCmdList.MERCHANTSEYE("ledger")
check(_G.MerchantsEyeLedger and _G.MerchantsEyeLedger.shown, "/meye ledger opens the ledger")
local rep = ns.LedgerWindow.Refresh()
check(type(rep) == "table" and rep.totals.sales == 2 and rep.totals.spent == 60 + 300, "ledger opens on the report: " .. tostring(rep and rep.totals.sales) .. " " .. tostring(rep and rep.totals.spent))
check(rep.kinds.flips.sales == 1 and rep.kinds.vendor.sales == 1, "profit split by kind of trade")
local lw = _G.MerchantsEyeLedger
check(lw.views.byKey.summary.selected and lw.periods["7"].selected, "ledger opens on Summary, last 7 days")
local said = lw.report.sentence:GetText() or ""
check(said:find("^In the last 7 days, you made") and said:find("from 2 sales", 1, true), "summary sentence: " .. said)
check(#lw.report.items.rowsData == 2, "summary lists the sold items: " .. #lw.report.items.rowsData)
-- the chart waits for 5 days of trading instead of drawing a blob
ns.LedgerWindow.SetView("chart")
rep = ns.LedgerWindow.Refresh()
check(rep.drawn == 0 and lw.report.chart.wait:IsShown() and (lw.report.chart.wait:GetText() or ""):find("after 5 days", 1, true), "chart waits: " .. tostring(lw.report.chart.wait:GetText()))
local old = { t = time() - 6 * 86400, kind = "buy", src = "vendor", name = "Item5000", id = 5000, qty = 1, total = 10 }
table.insert(ns.db.ledger.entries, 1, old)
rep = ns.LedgerWindow.Refresh()
check(rep.drawn >= 1 and not lw.report.chart.wait:IsShown(), "chart draws once there are 5 days: " .. tostring(rep.drawn))
ns.LedgerReport.SetChart("gold"); ns.LedgerWindow.Refresh(); ns.LedgerReport.SetChart("profit")
check(#ns.Diagnostics.Errors() == 0, "gold chart draws: " .. tostring(ns.Diagnostics.Errors()[1]))
table.remove(ns.db.ledger.entries, 1)
-- Today is charted by the hour: the trades made today are drawn, not "pick 7 days"
ns.LedgerWindow.SetPeriod("1"); ns.LedgerWindow.SetView("chart")
rep = ns.LedgerWindow.Refresh()
check(rep.hours and #rep.hours >= 1 and rep.drawn >= 1 and not lw.report.chart.wait:IsShown()
  and not (lw.report.chart.wait:GetText() or ""):find("Pick 7 days", 1, true), "Today's chart by the hour: " .. tostring(rep.drawn))
check((lw.report.chartTitle:GetText() or "") == "Profit by hour", "Today's chart title: " .. tostring(lw.report.chartTitle:GetText()))
ns.LedgerReport.SetChart("gold"); ns.LedgerWindow.Refresh(); ns.LedgerReport.SetChart("profit")
check(#ns.Diagnostics.Errors() == 0, "Today's gold chart draws: " .. tostring(ns.Diagnostics.Errors()[1]))
ns.LedgerWindow.SetPeriod("7")
-- Export CSV: the period's rows in a copy window, text selected
do
  local text, n = ns.LedgerWindow.Export()
  local cw = _G.MerchantsEyeCopy
  check(n >= 1 and text:find(ns.Ledger.CSV_HEADER, 1, true) == 1 and cw and cw:IsShown(), "export: CSV in the copy window: " .. tostring(n))
  check(cw.edit:GetText() == text, "export: the box holds the CSV")
  cw:Hide()
end
-- This character / All characters: new trades carry the character; the toggle narrows every tab
do
  local realWho = ns.Faction.Who
  local me, alt = "Madd Hellequin-PvP", "Bow Zangas-PvP"
  ns.Faction.Who = function() return me end
  local L = ns.db.ledger
  local x = ns.LedgerRecorder.Posted(30)
  check(x and x.who == me, "new expenses are tagged with the character: " .. tostring(x and x.who))
  local now = time()
  local mine = ns.Ledger.Add(L, { t = now - 60, kind = "sell", src = "vendor", id = 5000, name = "Item5000", qty = 1, total = 25, who = me })
  local theirs = ns.Ledger.Add(L, { t = now - 50, kind = "sell", src = "vendor", id = 5000, name = "Item5000", qty = 1, total = 25, who = alt })
  local allRep = (function() ns.LedgerWindow.SetScope("all"); ns.LedgerWindow.SetView("summary"); return ns.LedgerWindow.Refresh() end)()
  ns.LedgerWindow.SetScope("char")
  local rep = ns.LedgerWindow.Refresh()
  check(lw.scopes.char.selected and not lw.scopes.all.selected, "This character is picked")
  check(rep.totals.sales == 1 and allRep.totals.sales >= 3, "This character: only its sales: " .. rep.totals.sales .. " of " .. allRep.totals.sales)
  local sub = lw.sub:GetText() or ""
  check(sub:find("Madd Hellequin's trades only", 1, true) and sub:find("aren't tied to a character", 1, true), "says whose trades and why older ones are missing: " .. sub)
  ns.LedgerWindow.SetView("history")
  check(ns.LedgerWindow.Refresh() == 1, "history: one trade on this character")
  local text, n = ns.LedgerWindow.Export()
  check(n == 2 and text:find(",Madd Hellequin%-PvP\n") and not text:find("Bow Zangas", 1, true), "export: this character's rows, with the character: " .. n)
  check((_G.MerchantsEyeCopy.note:GetText() or ""):find("Madd Hellequin only", 1, true), "export says whose: " .. tostring(_G.MerchantsEyeCopy.note:GetText()))
  _G.MerchantsEyeCopy:Hide()
  ns.LedgerWindow.SetView("chart"); ns.LedgerReport.SetChart("gold"); ns.LedgerWindow.Refresh(); ns.LedgerReport.SetChart("profit")
  check((lw.report.chartTitle:GetText() or ""):find("Madd Hellequin)", 1, true), "gold chart is this character's: " .. tostring(lw.report.chartTitle:GetText()))
  ns.LedgerWindow.SetScope("all"); ns.LedgerWindow.SetView("summary")
  check(ns.db.settings.ledger.scope == "all" and lw.scopes.all.selected, "back to All characters")
  for i = #L.entries, 1, -1 do if L.entries[i] == mine or L.entries[i] == theirs then table.remove(L.entries, i) end end
  for i = #L.expenses, 1, -1 do if L.expenses[i] == x then table.remove(L.expenses, i) end end
  ns.Faction.Who = realWho
  check(#ns.Diagnostics.Errors() == 0, "character toggle: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- clicking a Summary row opens the item on By item
ns.LedgerWindow.SetView("summary"); ns.LedgerWindow.Refresh()
ns.LedgerWindow.ShowItem(lw.report.items.rowsData[1])
check(lw.views.byKey.items.selected and lw.detail.labels[1]:GetText() == "Bought", "summary row opens the item")
ns.LedgerWindow.SetView("items")
check(ns.LedgerWindow.Refresh() == 2, "ledger lists two items")
ns.LedgerWindow.SetView("resales")
local nres = ns.LedgerWindow.Refresh(); local rrow = _G.MerchantsEyeLedger.resaleList.rowsData[1]
check(nres == 2 and rrow and rrow.bought > 0 and rrow.sold > 0, "resales list items bought and resold: " .. tostring(nres) .. " " .. tostring(rrow and rrow.name))
ns.LedgerWindow.SetView("history")
check(ns.LedgerWindow.Refresh() == 5, "history lists four trades and the expired auction")
local lgf = _G.MerchantsEyeLedger
check(lgf.views.byKey.history.selected and lgf.histList:IsShown() and not lgf.reportBox:IsShown(), "ledger: History tab shows the list")
ns.LedgerWindow.Select(lgf.histList.rowsData[1])
check(lgf.detail.labels[1]:GetText() == "Trade" and lgf.detail.values[3]:GetText() ~= "", "ledger: detail box shows the picked trade")
ns.LedgerWindow.SetFilter("item5000")
local nf = ns.LedgerWindow.Refresh()
check(nf >= 1 and nf < 4, "ledger: search narrows the history: " .. tostring(nf))
ns.LedgerWindow.SetFilter("")
-- Restock: item 5000 was bought at the vendor and sold on the AH, so the merchant marks it
UnitName = function() return "Thrag" end
fire("MERCHANT_SHOW")
local rmark = _G.MerchantItem1ItemButton.MerchantsEyeRestock
check(rmark and rmark.shown and rmark.text == "buy 5", "restock marker on the merchant item: " .. tostring(rmark and rmark.text))
check(ns.VendorMarkers.Summary(ns.VendorMarkers.RestockDue(time())) == "Restock here: Item5000 (buy 5)", "restock line under the merchant")
local rt = { lines = {} }; rt.AddLine = tip.AddLine; rt.AddDoubleLine = tip.AddDoubleLine
postCalls[1](rt, { id = 5000 })
check(table.concat(rt.lines, "|"):find("Restock: you have 0 of 5, buy 5", 1, true), "restock line in the tooltip: " .. table.concat(rt.lines, " | "))
SlashCmdList.MERCHANTSEYE("restock")
local rlist = ns.RestockWindow.Refresh()
check(_G.MerchantsEyeRestock.shown and #rlist == 1 and rlist[1].name == "Item5000", "restock window lists the flip")
local rwf = _G.MerchantsEyeRestock
check(rwf.shows.byKey.due:GetText() == "To buy (1)" and #rwf.list.rowsData == 1, "restock: To buy tab counts the due item")
ns.RestockWindow.Select(rwf.list.rowsData[1])
ns.RestockWindow.SetTarget(8)
check(ns.RestockWindow.Refresh()[1].target == 8 and rwf.detail.values[3]:GetText() == "8", "restock: keep-on-hand set from the detail box")
ns.RestockWindow.SetTarget(nil)
ns.RestockWindow.ToggleTracked()
check(ns.RestockWindow.Refresh()[1].off and rwf.shows.byKey.off:GetText() == "Not tracked (1)", "restock: stop tracking")
ns.RestockWindow.ToggleTracked()
check(not ns.RestockWindow.Refresh()[1].off, "restock: track again")
check(ns.Vendor.Where(5000) == "Thrag", "remembers which merchant sells it")
-- Bag appraisal
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 2 or 0 end
bagInfo["0:2"] = { itemID = 5000, stackCount = 2 }
SlashCmdList.MERCHANTSEYE("bags")
local ap = ns.AppraisalWindow.Refresh()
check(_G.MerchantsEyeAppraisal.shown and ap and #ap.groups.ah == 1 and ap.groups.ah[1].item.id == 5000, "appraisal: item 5000 sells on the AH")
local apf = _G.MerchantsEyeAppraisal
check(apf.shows.byKey.ah:GetText() == "Sell on AH (1)" and apf.shows.byKey.ah.selected == false and apf.shows.byKey.all.selected, "bags: group tabs with counts")
ns.AppraisalWindow.ShowGroup("vendor")
check(#apf.list.rowsData == #ap.groups.vendor and apf.shows.byKey.vendor.selected, "bags: Vendor tab shows only vendor items")
ns.AppraisalWindow.ShowGroup("all"); ns.AppraisalWindow.SetFilter("item5000")
check(#apf.list.rowsData == 1 and apf.list.rowsData[1].item.id == 5000, "bags: search by name")
ns.AppraisalWindow.Select(apf.list.rowsData[1])
check(apf.detail.sum.rows[1].value:GetText() == "2" and apf.detail.group:GetText():find("Sell on AH", 1, true), "bags: detail box shows the picked item")
ns.AppraisalWindow.SetFilter("")
-- Public API for Merchant's Hand
local api = _G.MerchantsEyeAPI
check(api and api.VERSION == 1, "MerchantsEyeAPI v1 published")
local aq = api.GetQuote(5000)
check(aq and aq.minBuyout == 500 and aq.soldPerDay == 5 and aq.source == "ahledger" and aq.credit, "API quote")
aq.minBuyout = 1; check(api.GetQuote(5000).minBuyout == 500, "API quote is a copy")
do
  local oldGet = AHledgerAPI.GetPrice
  AHledgerAPI.GetPrice = function(id)
    if id == 5001 then return { minBuyout = 90, median = 100, median7d = 95, median30d = 98, low30d = 80, high30d = 120, updated = 999000 } end
    return oldGet(id)
  end
  local hq = api.GetQuote(5001)
  check(hq and hq.median7d == 95 and hq.median30d == 98 and hq.low30d == 80 and hq.high30d == 120, "API quote carries the price history")
  AHledgerAPI.GetPrice = oldGet
end
check(api.GetSalePrice(5000) == 500 and api.GetSoldPerDay(5000) == 5 and api.GetAuctionCutBps() == 500, "API sale price, pace, cut")
check(api.GetCostBasis(5000, "Item5000") == 20, "API cost basis from the ledger: " .. tostring(api.GetCostBasis(5000, "Item5000")))
check(api.GetQuote("x") == nil and api.GetTrades(424242) == nil, "API bad input is nil")
-- What you own and what one sells back for, for Hand's Search & Buy heading and money lines
do
  local o = api.GetOwned(2589)
  check(o and o.bags == 3 and o.bank == 0 and o.total >= 3 and o.alts == o.total - 3, "API owned: bags, bank, alts: " .. tostring(o and o.total))
  local b = api.GetSellBack(5000)
  check(b and b.resale and b.sale and b.resale < b.sale, "API sell back: after the cut is under the sale: " .. tostring(b and b.resale))
  check(api.GetOwned("x") == nil and api.GetSellBack("x") == nil, "API owned/sell back bad input is nil")
end
-- Craft cost for Hand's floor: item 5000's recipe takes 2 x item 2589, which the AH lists at 1s
-- and a merchant always sells for 99c, so 2 x 99c = 1s 98c; no recipe, no cost
do
  local saved = ns.db.crafts[5000]
  ns.db.crafts[5000] = 77
  ns.Market.Invalidate()
  check(api.GetCraftCost(5000) == 198, "API craft cost: 2 x 99c: " .. tostring(api.GetCraftCost(5000)))
  check(api.GetCraftCost(424242) == nil, "API craft cost: no recipe known")
  ns.db.crafts[5000] = saved
end
check(type(api.GetShoppingList()) == "table", "API shopping list")
-- Main window: tabs embed each window; the list also opens alone beside the AH
local MWn = ns.MainWindow
MWn.Hide(); ns.ListWindow.Hide()
SlashCmdList.MERCHANTSEYE("open")
local main = _G.MerchantsEyeMain
check(main and main.shown, "/meye open shows the main window")
MWn.Open("ledger")
check(MWn.Active() == "ledger" and _G.MerchantsEyeLedger.MerchantsEyeEmbedded and ns.LedgerWindow.IsShown(), "ledger tab embeds the ledger")
ns.RestockWindow.Toggle()
check(MWn.Active() == "restock" and not _G.MerchantsEyeLedger.shown, "switching tabs hides the old one")
MWn.Open("shopping")
local lwf = _G.MerchantsEyeList
check(lwf.MerchantsEyeEmbedded and lwf.shown and ns.ListWindow.IsShown(), "shopping tab embeds the list")
MWn.Hide()
check(not main.shown and not lwf.shown, "closing the main window hides its tab")
-- Opening with no tab asked for: the Ledger comes first, and an empty shopping list (a blank
-- page) is skipped even when it was the last tab used.
local realHas = ns.ListWindow.HasItems
ns.ListWindow.HasItems = function() return false end
check(MWn.DefaultTab() == "ledger", "an empty list's tab is not opened by default: " .. tostring(MWn.DefaultTab()))
ns.ListWindow.HasItems = realHas
check(MWn.DefaultTab() == "shopping", "a list with items reopens on its tab")
MWn.Open("restock"); MWn.Hide()
check(MWn.DefaultTab() == "restock", "otherwise the last tab used")
ns.db.settings.appearance.mainTab = "shopping"
ns.DetailPanel.AddToList()
fire("AUCTION_HOUSE_SHOW")
check(lwf.shown and not lwf.MerchantsEyeEmbedded and not main.shown and MWn.ListIsAlone(), "list opens as its own window with the AH")
MWn.Open("bags")
check(lwf.shown and main.shown, "the lone list stays up beside the main window")
MWn.Open("shopping")
check(lwf.MerchantsEyeEmbedded and not MWn.ListIsAlone(), "the shopping tab pulls the list back in")
fire("AUCTION_HOUSE_CLOSED")
MWn.Hide()
check(_G.LibDBIcon10_MerchantsEye ~= nil, "minimap button made")
-- The old minimap settings move into LibDBIcon's: off stays off, the angle becomes its position.
local look = ns.db.settings.appearance
look.minimapIcon, look.minimap, look.minimapAngle = nil, false, -90
check(not MWn.MinimapShown() and look.minimapIcon.hide and look.minimapIcon.minimapPos == 270
  and look.minimap == nil and look.minimapAngle == nil, "old minimap settings migrate")
MWn.SetMinimapShown(true)
check(MWn.MinimapShown() and look.minimapIcon.hide == nil, "minimap button turned back on")
look.minimapIcon, look.minimapAngle = nil, 200
check(MWn.MinimapShown() and look.minimapIcon.minimapPos == 200, "a shown button keeps its place")
check(#ns.Diagnostics.Errors() == 0, "no errors in the main window: " .. tostring(ns.Diagnostics.Errors()[1]))
-- Crate fills to the shopping list from the Bags tab
bagInfo["0:1"] = { itemID = 7777, stackCount = 2 }
local beforeGroups = #ns.Lists.Groups(ns.db.lists, "Shopping")
check(ns.AppraisalWindow.AddCrateFills() == 1, "one crate type added")
local cg = ns.Lists.Groups(ns.db.lists, "Shopping")
local last = cg[#cg]
check(#cg == beforeGroups + 1 and last.recipeID == "crate:7777" and last.crafts == 2 and last.reagents[1].id == 2589 and last.reagents[1].qty == 20,
  "cheapest bundle for 2 crates on the list")
ns.AppraisalWindow.AddCrateFills()
check(#ns.Lists.Groups(ns.db.lists, "Shopping") == beforeGroups + 1 and ns.Lists.Groups(ns.db.lists, "Shopping")[#cg].crafts == 2, "adding again keeps one entry with the crate count")
-- A name learned after the name index is built is still found by name
ns.Items.IdByName("anything")
local oldNameByID, oldInstant = C_Item.GetItemNameByID, C_Item.GetItemInfoInstant
C_Item.GetItemNameByID = function(id) if id == 4242 then return "Late Item" end return oldNameByID and oldNameByID(id) end
C_Item.GetItemInfoInstant = function() return nil end
ns.Items.Name(4242)
check(ns.Items.IdByName("late item") == 4242, "names learned later are found by name")
C_Item.GetItemNameByID, C_Item.GetItemInfoInstant = oldNameByID, oldInstant
-- Inventory: bags are recorded and the tab lists them with their worth
bagInfo["0:1"] = { itemID = 2589, stackCount = 4 }
fire("BAG_UPDATE_DELAYED")
local me = ns.LedgerRecorder.Who()
check(me and ns.db.holdings[me] and ns.db.holdings[me].bags[2589] == 4, "bags recorded for this character")
ns.Holdings.Set(ns.db.holdings, "Alt-Elsewhere", "bank", { [2589] = 6 }, 1)
MWn.Open("inventory")
local inv = ns.InventoryWindow.Refresh()
do -- "Can make" counts materials per the setting: bags, bank, or with alts on this market
  local Cr = ns.Crafting
  local oldKey = ns.Faction.CurrentKey
  ns.Faction.CurrentKey = function() return "Test/Alliance" end
  ns.Holdings.Set(ns.db.holdings, "Makealt-Test", "bags", { [2589] = 7 }, time(), "Test/Alliance")
  ns.Holdings.Set(ns.db.holdings, "Makealt-Test", "bank", { [2589] = 2 }, time(), "Test/Alliance")
  ns.Holdings.Set(ns.db.holdings, "Faraway-Test", "bags", { [2589] = 50 }, time(), "Other/Horde")
  local reag = { { id = 2589, qty = 2 } }
  check(Cr.CanMakeNow(reag, "bags") == 1, "bags only: 3 cloth make 1")
  check(Cr.Have(2589, "alts") == 12 and Cr.CanMakeNow(reag, "alts") == 6, "with alts on this market: 12 cloth make 6: " .. Cr.Have(2589, "alts"))
  ns.db.settings.profit.canMakeFrom = "bags"
  check(Cr.CanMakeNow(reag) == 1, "the setting picks bags only")
  ns.db.settings.profit.canMakeFrom = "alts"
  ns.Faction.CurrentKey = function() return nil end
  check(Cr.Have(2589, "alts") == 3, "market unknown: alts not counted")
  ns.Faction.CurrentKey = oldKey
  ns.Holdings.Forget(ns.db.holdings, "Makealt-Test"); ns.Holdings.Forget(ns.db.holdings, "Faraway-Test")
end
do -- "Last sold": days, "today", "never"; idle stock (30 days or more) dimmed
  local T, D = ns.InventoryWindow.LastSoldText, 86400
  check(T(nil, D):find("never", 1, true) and T(nil, D):find("|cff777777", 1, true), "never sold: dimmed")
  check(T(D, D + 60) == "today" and T(D, 4 * D) == "3d", "recent sales: " .. T(D, 4 * D))
  check(T(D, 40 * D) == "|cff777777" .. "39d|r", "idle stock dimmed: " .. T(D, 40 * D))
end
local cloth
for _, it in ipairs(inv or {}) do if it.id == 2589 then cloth = it end end
check(_G.MerchantsEyeInventory and _G.MerchantsEyeInventory.MerchantsEyeEmbedded and cloth and cloth.total >= 10 and cloth.bank == 6,
  "inventory tab lists items across characters: " .. tostring(cloth and cloth.total))
ns.InventoryWindow.Select(cloth); ns.InventoryWindow.ShowGroup("bank")
check(#ns.InventoryWindow.Refresh() >= 1, "bank group shows the alt's bank")
ns.InventoryWindow.SetFilter("zzz")
check(#ns.InventoryWindow.Refresh() == 0, "search filters the inventory")
ns.InventoryWindow.SetFilter(""); ns.InventoryWindow.ShowGroup("all")
ns.Holdings.Forget(ns.db.holdings, "Alt-Elsewhere")
MWn.Hide()
check(#ns.Diagnostics.Errors() == 0, "no errors in the inventory: " .. tostring(ns.Diagnostics.Errors()[1]))
-- When Sell Price is text with coin atlases (Forever), AH Price copies that markup
do
  local fsl = { GetText = function() return "Sell Price: 42|A:coin-silver:13:13:1:0|a" end, GetTextColor = function() return 1, 1, 1 end,
    GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
  -- the measuring string: 7 px per character, so "Sell Price:" is 77 and "AH Price:" 63 (pad 14)
  local oldCF = CreateFrame
  CreateFrame = function(...) local f = oldCF(...); f.CreateFontString = function()
    local t = {}; return { SetFont = function() end, SetText = function(_, x) t.x = x end, GetStringWidth = function() return #(t.x or "") * 7 end }
  end; return f end
  _G.AtlasTipTextLeft1 = fsl
  local added
  local at2 = { GetName = function() return "AtlasTip" end, NumLines = function() return 1 end,
    AddLine = function(_, text, r) added = { text, r } end }
  local how = ns.Tooltip.AddInline(at2, { label = "AH Price:", money = 10199 })
  check(how == "atlas" and added and added[1] == "AH|TInterface\\AddOns\\MerchantsEye\\Media\\Blank:1:14|t Price: 1|A:coin-gold:13:13:1:0|a 1|A:coin-silver:13:13:1:0|a 99|A:coin-copper:13:13:1:0|a" and added[2] == 1,
    "AH Price drawn in Sell Price's atlas markup: " .. tostring(added and added[1]))
  -- a stack: the "each" note uses the same coin text, not the money-frame icons
  ns.Tooltip.AddInline(at2, ns.TooltipLines.Inline({ minBuyout = 150, quantity = 50, median7d = 150 }, ns.Currency.Icons, 4))
  check(added[1]:find("6|A:coin%-silver") and added[1]:find("50|A:coin-copper:13:13:1:0|a|cff9d9d9d each)", 1, true) and not added[1]:find("MoneyIcons", 1, true),
    "stack note in Sell Price's coin text: " .. tostring(added[1]))
  -- an item with no Sell Price line now uses the same coin text, not the money frame
  _G.AtlasTipTextLeft1 = nil
  local none = { GetName = function() return "AtlasTip" end, NumLines = function() return 0 end, AddLine = function(_, text) added = { text } end }
  check(ns.Tooltip.AddInline(none, { label = "AH Price:", money = 18800 }) == "atlas" and added[1] == "AH Price: 1|A:coin-gold:13:13:1:0|a 88|A:coin-silver:13:13:1:0|a",
    "no Sell Price: same coin text as the last Sell Price: " .. tostring(added[1]))
  check(ns.db.tooltipAtlas and ns.db.tooltipAtlas[1] == ":13:13:1:0", "coin style remembered for next session")
  -- a money frame left shown with a size the game hides ("secret") must not raise
  _G.AtlasTipMoneyFrame1 = { IsShown = function() return true end, GetName = function() return "AtlasTipMoneyFrame1" end }
  _G.AtlasTipMoneyFrame1CopperButton = { IsShown = function() return true end, GetHeight = function() return "secret" end }
  issecretvalue = function(v) return v == "secret" end
  local before = #ns.Diagnostics.Errors()
  ns.Tooltip.AddInline(none, { label = "AH Price:", money = 18800 })
  check(#ns.Diagnostics.Errors() == before and added[1]:find("coin%-gold"), "secret sizes never compared")
  _G.AtlasTipMoneyFrame1, _G.AtlasTipMoneyFrame1CopperButton, issecretvalue = nil, nil, nil
  CreateFrame = oldCF
end
-- Random-stat versions: prices noted per suffix from browse, item search and full scans
do
  local AH = C_AuctionHouse
  local L = "|cff1eff00|Hitem:2589::::::-19:777:15:::::|h[Item2589 of the Eagle]|h|r"
  AH.GetBrowseResults = function() return { { itemKey = { itemID = 2589, itemSuffix = -19 }, minPrice = 5000, totalQuantity = 3 },
    { itemKey = { itemID = 2589, itemSuffix = 0 }, minPrice = 10, totalQuantity = 9 } } end
  AH.GetItemKeyInfo = function() return { itemName = "Item2589 of the Eagle" } end
  fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  local e = ns.Versions.Get(ns.db.versions, 2589, -19)
  check(e and e.p == 5000 and ns.Versions.FullName(2589, -19, e) == "Item2589 of the Eagle", "browse row noted for its version")
  check(e and e.n == nil and ns.db.suffixNames["-19"] == "of the Eagle", "suffix name kept once, not in the entry")
  check(ns.Versions.Get(ns.db.versions, 2589, 0) == nil, "suffix 0 is no version")
  AH.GetNumItemSearchResults = function() return 2 end
  AH.GetItemSearchResultInfo = function(_, i)
    return i == 1 and { buyoutAmount = 4200, quantity = 1, itemLink = L } or { buyoutAmount = 100, quantity = 1, itemLink = L, containsOwnerItem = true }
  end
  fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2589, itemSuffix = -19 })
  check(ns.Versions.Get(ns.db.versions, 2589, -19).p == 4200, "item search: lowest of others' listings")
  -- three identical auctions grouped at 40s each: buyoutAmount is the price of one, never / 3
  local L2 = "|cff1eff00|Hitem:2589::::::-20:777:15:::::|h[Item2589 of the Bear]|h|r"
  AH.GetNumItemSearchResults = function() return 1 end
  AH.GetItemSearchResultInfo = function() return { buyoutAmount = 4000, quantity = 3, itemLink = L2 } end
  fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2589, itemSuffix = -20 })
  check(ns.Versions.Get(ns.db.versions, 2589, -20).p == 4000, "item search: grouped auctions priced each, not split: "
    .. tostring(ns.Versions.Get(ns.db.versions, 2589, -20).p))
  ns.db.versions[2589]["-20"] = nil
  AH.GetNumReplicateItems = function() return 3 end
  AH.GetReplicateItemInfo = function(i)
    local own = i == 1 and UnitName("player") or "Someone"
    return "Item2589 of the Monkey", nil, 1, 2, true, 15, 0, 0, 0, i == 2 and 900 or 300, 0, false, nil, own, nil, 0, 2589, true
  end
  local links = 0
  AH.GetReplicateItemLink = function() links = links + 1; return "|Hitem:2589::::::7:1:15|h[Item2589 of the Monkey]|h" end
  -- a scan raises the update event many times; it is read once, after the events go quiet
  local timers, oldAfter = {}, C_Timer.After
  C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
  AH.ReplicateItems = function() end
  fire("AUCTION_HOUSE_SHOW")
  timers = {}
  fire("REPLICATE_ITEM_LIST_UPDATE")
  check(#timers == 0 and links == 0, "no read without a scan being asked for: " .. #timers .. " " .. links)
  AH.ReplicateItems()
  for _ = 1, 20 do fire("REPLICATE_ITEM_LIST_UPDATE") end
  check(links == 0 and #timers == 20, "nothing read while the scan events keep coming: " .. links .. " " .. #timers)
  for _, fn in ipairs(timers) do fn() end
  check(links == 2, "the scan read once (2 not-own rows): " .. links)
  check(ns.db.scan and ns.db.scan.rows == 3 and ns.db.scan.items[2589][1] == 3 and ns.db.scan.items[2589][2] == 300, "scan counts every listing, lowest of others")
  local sq = ns.Market.Quote(2589, time() + 31)
  check(sq and sq.fromScan and sq.quantity == 3 and sq.minBuyout == 300 and sq.sourceMinBuyout, "price uses the newer scan's count and lowest: " .. tostring(sq and sq.minBuyout))
  timers = {}
  fire("REPLICATE_ITEM_LIST_UPDATE"); for _, fn in ipairs(timers) do fn() end
  check(links == 2, "later item-data updates do not read it again")
  -- a scan the server refuses leaves the same list: read again, it keeps its own time
  ns.db.scan.at = 5
  timers = {}
  AH.ReplicateItems(); fire("REPLICATE_ITEM_LIST_UPDATE"); for _, fn in ipairs(timers) do fn() end
  check(ns.db.scan.at == 5 and links == 2, "the same list read again is not made new: " .. tostring(ns.db.scan.at))
  ns.db.scan.at = time()
  -- what buying a few costs: the cheapest DEPTH units, from scan listings
  do
    local VR = ns.VersionRecorder
    local c = {}
    VR.AddCheap(c, 100, 1); VR.AddCheap(c, 210, 20); VR.AddCheap(c, 300, 5)
    check(#c == 2, "listings past the cheapest 10 units are dropped")
    check(VR.CheapAverage(c) == 199, "one cheap unit and nine at 210")
    VR.AddCheap(c, 50, 12)
    check(#c == 1 and VR.CheapAverage(c) == 50, "a big cheaper stack covers it alone")
    local few = {}; VR.AddCheap(few, 80, 2); VR.AddCheap(few, 120, 1)
    check(VR.CheapAverage(few) == 94, "fewer than ten listed: their average")
  end
  fire("AUCTION_HOUSE_CLOSED")
  C_Timer.After = oldAfter
  local m = ns.Versions.Get(ns.db.versions, 2589, 7)
  check(m and m.p == 300, "full scan: lowest not-own listing per version: " .. tostring(m and m.p))
  check(select(1, MerchantsEyeAPI.GetVersionPrice(L)) == 4200, "API gives a version's price")
  -- the tooltip marks the mixed price and adds this version's own
  local vt = { lines = {} }; vt.AddLine = tip.AddLine; vt.AddDoubleLine = tip.AddDoubleLine
  vt.GetItem = function() return "Item2589 of the Eagle", L end
  postCalls[1](vt, { id = 2589, lines = { { leftText = "Item2589" } } })
  local all = table.concat(vt.lines, " | ")
  check(all:find("(all versions)", 1, true) and all:find("This version: 42", 1, true) and all:find("lowest listed, today", 1, true), "version tooltip: " .. all)
  local ut = { lines = {} }; ut.AddLine = tip.AddLine; ut.AddDoubleLine = tip.AddDoubleLine
  ut.GetItem = function() return "x", "|Hitem:2589::::::99:1|h[x]|h" end
  postCalls[1](ut, { id = 2589, lines = { { leftText = "Item2589" } } })
  local dl = ns.Tooltip.VersionDetail(2589, -19, time())
  check(#dl == 3 and dl[2].left:find("of the Monkey", 1, true) and dl[3].left:find("of the Eagle", 1, true), "detail: this version and the spread: " .. tostring(dl[2] and dl[2].left))
  check(table.concat(ut.lines, " | "):find("not seen at the AH yet", 1, true), "unseen version says so: " .. table.concat(ut.lines, " | "))
end
-- Merchants: the open merchant is saved with its gold offers, its NPC ID and where it stands, per
-- faction; the Vendor Flips tab lists its profitable items.
do
  local stock = { [1] = { 5000, 20, 1, -1 }, [2] = { 2589, 99, 1, 4 }, [3] = { 6000, 50, 1, -1, true } }
  local oldNum, oldID, oldInfo, oldName = GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, UnitName
  GetMerchantNumItems = function() return 3 end
  GetMerchantItemID = function(i) return stock[i][1] end
  GetMerchantItemInfo = function(i) local s = stock[i]; return "x", nil, s[2], s[3], s[4], true, true, s[5] or false end
  local npc = { name = "Innkeeper Farley", guid = "Creature-0-4372-0-15-295-0000ABCDEF" }
  UnitName = function(u) if u == "npc" then return npc.name end return "Thrag" end
  UnitGUID = function(u) return u == "npc" and npc.guid or nil end
  UnitFactionGroup = function() return "Alliance" end
  local mapCalls = 0
  C_Map = {
    -- standing in a building inside Elwynn Forest: its own map, the zone above it
    GetBestMapForUnit = function() mapCalls = mapCalls + 1; return 1500 end,
    GetMapInfo = function(id) return ({ [1500] = { name = "Lion's Pride Inn", mapType = 5, parentMapID = 1429 },
      [1429] = { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 } })[id] end,
    GetPlayerMapPosition = function(id) if id == 1429 then return { GetXY = function() return 0.43781, 0.65623 end } end end,
  }
  fire("MERCHANT_SHOW")
  local A = ns.db.merchants.Alliance
  local m = A and A["295"]
  check(m and m.name == "Innkeeper Farley" and m.npc == 295, "merchant saved by its NPC ID: " .. tostring(m and m.npc))
  check(m and m.zone == "Elwynn Forest" and m.map == 1429 and m.x == 0.4378 and m.y == 0.6562 and m.t == time(),
    "merchant's zone (not the building) and coordinates: " .. tostring(m and m.zone) .. " " .. tostring(m and m.x))
  check(m and m.offers[5000].p == 20 and not m.offers[5000].limited and m.offers[2589].limited and m.offers[2589].n == 4,
    "offers with limited stock and how many are left")
  check(m and m.offers[6000] == nil, "offers for something other than gold left out")
  check(ns.db.vendor[5000] and ns.db.vendor[5000].who == "Innkeeper Farley", "old vendor rows still saved")
  -- A second merchant selling the same item; this client has no map functions: name only.
  npc.name, npc.guid = "Brother Danil", "Creature-0-4372-0-15-1351-0000ABCDEF"
  local map = C_Map
  C_Map = nil
  stock[1][2] = 18
  fire("MERCHANT_SHOW")
  local d = A["1351"]
  check(A["295"] and d and d.name == "Brother Danil" and d.offers[5000].p == 18 and d.zone == nil and d.x == nil,
    "two merchants selling one item are both kept; no map, name only")
  -- Map functions that fail are contained, and a merchant seen before keeps its place.
  npc.name, npc.guid = "Innkeeper Farley", "Creature-0-4372-0-15-295-0000ABCDEF"
  C_Map = { GetBestMapForUnit = function() error("no map here") end }
  fire("MERCHANT_UPDATE")
  check(A["295"].zone == "Elwynn Forest" and A["295"].x == 0.4378 and A["295"].offers[5000].p == 18, "a visit without a place keeps the place saved before")
  check(#ns.Diagnostics.Errors() == 0, "map errors contained: " .. tostring(ns.Diagnostics.Errors()[1]))
  -- No GUID: keyed by name and place.
  npc.name, npc.guid = "Wandering Trader", nil
  C_Map = map
  fire("MERCHANT_SHOW")
  check(A["Wandering Trader@1429"] ~= nil and A["Wandering Trader@1429"].npc == nil, "a merchant without a GUID keyed by name and zone")
  -- Horde characters keep their own merchants.
  UnitFactionGroup = function() return "Horde" end
  npc.name, npc.guid = "Innkeeper Gryshka", "Creature-0-4372-1-1637-6929-0000ABCDEF"
  fire("MERCHANT_SHOW")
  check(ns.db.merchants.Horde and ns.db.merchants.Horde["6929"] and not A["6929"], "merchants kept per faction")
  check(ns.Merchants.NpcID("Player-4372-00ABCDEF") == nil and ns.Merchants.NpcID("Vehicle-0-1-2-3-4-5-6") == 4, "NPC ID only from creatures")
  UnitFactionGroup = function() return "Alliance" end
  fire("MERCHANT_CLOSED")
  -- The Vendor Flips tab: Farley's item 5000 (18c, sells for 4s 80c, 5 a day) is a flip in this zone.
  SlashCmdList.MERCHANTSEYE("flips")
  check(_G.MerchantsEyeFlips and _G.MerchantsEyeFlips.shown and ns.MainWindow.Active() == "flips", "/meye flips opens the Vendor Flips tab")
  local rows = ns.FlipsWindow.Refresh()
  local here = {}
  for _, r in ipairs(rows) do here[#here + 1] = r.merchant .. ":" .. r.id end
  table.sort(here)
  check(table.concat(here, ",") == "Innkeeper Farley:5000,Wandering Trader:5000", "this zone lists Farley's flip and the trader's: " .. table.concat(here, ","))
  ns.FlipsWindow.ShowGroup("all")
  check(#ns.FlipsWindow.Refresh() == 3, "All adds Danil's (no place saved), not the Horde merchant's: " .. #ns.FlipsWindow.Refresh())
  ns.FlipsWindow.Select(rows[1])
  local before = mapCalls
  fire("ZONE_CHANGED_NEW_AREA")
  check(mapCalls > before, "a new zone redraws the tab")
  -- ForeverDB not installed: nothing loaded, and no other addon named.
  local fw = _G.MerchantsEyeFlips
  check(ns.ForeverMerchants.Status() == "missing" and not fw.sub.text:find("ForeverDB", 1, true),
    "ForeverDB missing: the tab does not name it: " .. tostring(fw.sub.text))
  ns.MainWindow.Hide()
  -- ForeverDB.net's Companion (same folder name) shares no vendor lists: says so, never loads anything.
  ForeverDB_Companion = { version = "0.81.1" }
  SlashCmdList.MERCHANTSEYE("flips")
  check(ns.ForeverMerchants.Status() == "companion" and ns.ForeverMerchants.Load() == nil
    and fw.sub.text:find("doesn't share its vendor lists", 1, true), "ForeverDB Companion: explained, nothing loaded: " .. tostring(fw.sub.text))
  ForeverDB_Companion = nil
  ns.MainWindow.Hide()
  -- Installed but switched off: says so, does not load it.
  local loads = 0
  local reason = "DISABLED"
  C_AddOns.GetAddOnInfo = function(n) if n == "ForeverDB" then return "ForeverDB", "ForeverDB", "", reason ~= "DISABLED", reason end end
  C_AddOns.LoadAddOn = function(n)
    loads = loads + 1
    -- a few hand-written entries in ForeverDB's shapes: Barkeep Dobbins in Elwynn sells item 5000
    ForeverDB = { vend = { [5000] = { 9001, 9002 } }, vp = { [9001] = { [2589] = { 50, 1 } } },
      npc = { [9001] = { "Barkeep Dobbins" }, [9002] = { "Horde Only" } }, nfac = { [9001] = "AH", [9002] = "H" },
      spm = { c9001 = { [1429] = { 415, 655 } } }, umap = { [1429] = { "Elwynn Forest", 1415, 3 } } }
    return true
  end
  SlashCmdList.MERCHANTSEYE("flips")
  check(loads == 0 and ForeverDB == nil and fw.sub.text:find("Turn on ForeverDB", 1, true), "ForeverDB switched off: not loaded, says how: " .. tostring(fw.sub.text))
  ns.MainWindow.Hide()
  -- Installed and on: loaded the first time the tab opens, once.
  reason = "DEMAND_LOADED"
  fire("ZONE_CHANGED_NEW_AREA"); fire("MERCHANT_SHOW"); fire("MERCHANT_CLOSED")
  check(loads == 0 and ForeverDB == nil, "ForeverDB not loaded before the tab opens")
  SlashCmdList.MERCHANTSEYE("flips")
  check(loads == 1 and ns.ForeverMerchants.Status() == "loaded", "ForeverDB loaded when the tab opens: " .. loads)
  ns.FlipsWindow.ShowGroup("here")
  local fdbRow
  for _, r in ipairs(ns.FlipsWindow.Refresh()) do if r.merchant == "Barkeep Dobbins" then fdbRow = r end end
  check(fdbRow and fdbRow.fdb and fdbRow.id == 5000 and fdbRow.vendor == 18 and fdbRow.x == 0.415,
    "ForeverDB's merchant in this zone, priced from what you recorded elsewhere")
  ns.FlipsWindow.Select(fdbRow)
  check(fw.detail.warn.text:find("From ForeverDB (not visited)", 1, true) and fw.detail.sum.rows[9].value.text:find("not visited", 1, true),
    "detail marks it as from ForeverDB, not visited: " .. tostring(fw.detail.warn.text))
  check(fw.sub.text:find("and from ForeverDB", 1, true), "footer names ForeverDB: " .. tostring(fw.sub.text))
  ns.MainWindow.Hide(); SlashCmdList.MERCHANTSEYE("flips")
  check(loads == 1, "ForeverDB loaded only once")
  ns.MainWindow.Hide()
  ForeverDB, C_AddOns.GetAddOnInfo, C_AddOns.LoadAddOn = nil, nil, nil
  GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo, UnitName = oldNum, oldID, oldInfo, oldName
  UnitGUID, UnitFactionGroup, C_Map = nil, nil, nil
  check(#ns.Diagnostics.Errors() == 0, "no errors after merchants: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- Professions: skills read at login, the profession window's recipes and a trainer's fees saved.
do
  local oldName = UnitName
  UnitName = function(u) if u == "npc" then return "Georgio Bolero" end return "Thrag" end
  UnitFactionGroup = function() return "Alliance" end
  GetProfessions = function() return 1, nil, 3 end
  GetProfessionInfo = function(i)
    if i == 1 then return "Alchemy", 0, 120, 150, 0, 0, 171 end
    if i == 3 then return "Cooking", 0, 40, 75, 0, 0, 185 end
  end
  fire("SKILL_LINES_CHANGED")
  local me = ns.LedgerRecorder.Who()
  check(ns.Skills.Get(ns.db.profs, me, "Alchemy") and ns.Skills.Get(ns.db.profs, me, "Alchemy").skill == 120
    and ns.Skills.Get(ns.db.profs, me, "Cooking").max == 75, "skills read from the profession list: " .. tostring(me))
  -- The profession window: two recipes listed, one learned.
  local T = C_TradeSkillUI
  local oldAll, oldInfo, oldSchem, oldBase = T.GetAllRecipeIDs, T.GetRecipeInfo, T.GetRecipeSchematic, T.GetBaseProfessionInfo
  T.GetAllRecipeIDs = function() return { 501, 502 } end
  T.GetRecipeInfo = function(id) return { recipeID = id, learned = id == 501, relativeDifficulty = 1, name = id == 501 and "Minor Healing Potion" or "Swiftness Potion" } end
  T.GetRecipeSchematic = function(id) return { outputItemID = 118 + id - 501, quantityMin = 1, reagentSlotSchematics = {
    { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 765 } } } } } end
  T.GetBaseProfessionInfo = function() return { professionName = "Alchemy", skillLevel = 121, maxSkillLevel = 150 } end
  ns.Professions.Invalidate()
  fire("TRADE_SKILL_SHOW"); fire("TRADE_SKILL_LIST_UPDATE")
  local alc = ns.Skills.Get(ns.db.profs, me, "Alchemy")
  check(alc.skill == 121 and alc.known and alc.known[501] and not alc.known[502], "known recipes saved from the window")
  check(ns.db.recipes[502] and ns.db.recipes[502].p == "Alchemy" and ns.db.recipes[502].r[1][1] == 765, "unlearned recipe saved with its materials")
  check(#ns.RecipeBook.Recipes("Alchemy") == 2, "recipe book lists the window's recipes")
  T.IsTradeSkillLinked = function() return true end
  T.GetAllRecipeIDs = function() return { 503 } end
  fire("TRADE_SKILL_SHOW"); fire("TRADE_SKILL_LIST_UPDATE")
  check(ns.Skills.Get(ns.db.profs, me, "Alchemy").known[501] and not ns.db.recipes[503], "someone else's linked profession is not saved as yours")
  T.IsTradeSkillLinked = nil
  T.GetAllRecipeIDs, T.GetRecipeInfo, T.GetRecipeSchematic, T.GetBaseProfessionInfo = oldAll, oldInfo, oldSchem, oldBase
  -- A trainer: two services with fees; a class trainer is not saved.
  local services = { { "Swiftness Potion", 1500, "Alchemy", 60 }, { "Journeyman Alchemy", 5000, "Alchemy", 50 } }
  IsTradeskillTrainer = function() return true end
  GetNumTrainerServices = function() return #services end
  GetTrainerServiceInfo = function(i) return services[i][1], "", "available" end
  GetTrainerServiceCost = function(i) return services[i][2] end
  GetTrainerServiceSkillReq = function(i) return services[i][3], services[i][4], true end
  GetTrainerServiceLevelReq = function() return 10 end
  UnitGUID = function(u) return u == "npc" and "Creature-0-1-0-1-1346-00AB" or nil end
  fire("TRAINER_SHOW")
  local tr = ns.db.trainers.Alliance and ns.db.trainers.Alliance["1346"]
  check(tr and tr.prof == "Alchemy" and tr.teaches["swiftness potion"].cost == 1500 and tr.teaches["swiftness potion"].skill == 60,
    "trainer saved with its fees and skill needed")
  check(ns.ProfessionView.Learn(ns.RecipeBook.Get(502), { trainers = ns.db.trainers.Alliance }).cost == 1500, "the fee shows for the recipe")
  IsTradeskillTrainer = function() return false end
  UnitGUID = function(u) return u == "npc" and "Creature-0-1-0-1-9999-00AB" or nil end
  fire("TRAINER_SHOW")
  check(ns.db.trainers.Alliance["9999"] == nil, "a class trainer is not saved")
  SlashCmdList.MERCHANTSEYE("professions")
  check(ns.MainWindow.Active() == "professions", "/meye professions opens the Professions tab")
  ns.ProfessionsWindow.Page("Alchemy")
  check(#(ns.ProfessionsWindow.Refresh() or {}) == 2, "a profession page opens on All")
  ns.ProfessionsWindow.Group("skillup")
  local rows = ns.ProfessionsWindow.Refresh()
  check(rows and #rows == 1, "Alchemy's skill-up recipes: the known yellow one, by the game's colour: " .. tostring(rows and #rows))
  ns.ProfessionsWindow.Select(rows[1]); ns.ProfessionsWindow.AddToList()
  check(ns.db.lists[ns.Lists.DEFAULT] and #ns.db.lists[ns.Lists.DEFAULT].groups > 0, "Add to list puts the recipe on the shopping list")
  -- Its materials are on the list to buy, even ones a merchant sells a few of (limited stock);
  -- only goods a merchant always has are left to the vendor.
  ns.db.vendor[765] = { p = 40, limited = true, t = 1 }
  local need = {}
  for _, it in ipairs(ns.ListWindow.Remaining()) do need[it.id] = it.qty end
  check((need[765] or 0) > 0, "a limited-stock vendor herb stays on the list to buy: " .. tostring(need[765]))
  ns.db.vendor[765] = { p = 40, t = 1 }
  need = {}
  for _, it in ipairs(ns.ListWindow.Remaining()) do need[it.id] = it.qty end
  check(need[765] == nil, "an always-stocked vendor good is left to the vendor")
  ns.db.vendor[765] = nil
  ns.MainWindow.Hide()
  IsTradeskillTrainer, GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceCost, GetTrainerServiceSkillReq, GetTrainerServiceLevelReq = nil, nil, nil, nil, nil, nil
  GetProfessions, GetProfessionInfo, UnitGUID, UnitFactionGroup, UnitName = nil, nil, nil, nil, oldName
  check(#ns.Diagnostics.Errors() == 0, "no errors after professions: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- Demand: tracked items get a short history from each scan; the API answers for a price
do
  local DRr = ns.DemandRecorder
  ns.db.watchlist[2589] = true
  ns.db.demand.pts[2589] = nil -- earlier scans in this test may have noted it at time()
  local t = time()
  for i = 0, 4 do DRr.FromScan({ [2589] = { 20, 300, 310 }, [4444] = { 5, 10, 10 } }, t - (4 - i) * 8 * 3600) end
  check(ns.db.demand.pts[2589] and #ns.Demand.Unpack(ns.db.demand.pts[2589]) == 5, "watched item: one look per scan: " .. tostring(ns.db.demand.pts[2589]))
  check(ns.db.demand.pts[4444] == nil, "an item nobody cares about is not tracked")
  local d = MerchantsEyeAPI.GetDemand(2589, 300)
  check(d == nil or d.level == "held", "API: pace held at 3s (or nothing to say without a pace): " .. tostring(d and d.level))
  local d2 = ns.Demand.Assess({ soldPerDay = 4 }, ns.DemandRecorder.Points(2589), 1000, t)
  check(d2 and d2.level == "under", "your looks: the lowest sat under 10s all week")
  ns.DemandRecorder.Posted(2589, 400, 5)
  check(#ns.db.posts == 1 and ns.db.posts[1].each == 400, "a post is logged")
  check(type(MerchantsEyeAPI.GetOwnAuctions(2589)) ~= "string", "own auctions answer without error")
  ns.db.watchlist[2589] = nil
  check(#ns.Diagnostics.Errors() == 0, "no errors after demand: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- Watchlist price alerts: off until ticked; then one chat line when a scan finds it well under usual
do
  local WR, id, t = ns.WatchRecorder, 2589, time()
  ns.db.watchlist[id] = true
  ns.db.watchHist[id] = { { t - 4 * 86400, 10, 1000 }, { t - 3 * 86400, 10, 1000 }, { t - 2 * 86400, 10, 1000 }, { t - 86400, 10, 1000 } }
  local function said() for _, m in ipairs(chat) do if m:find("watchlist alert", 1, true) then return true end end end
  local n0 = #chat
  WR.FromScan({ [id] = { 10, 500 } }, t)
  check(not said(), "alerts are off until ticked")
  ns.db.watchAlerts[id] = true
  WR.FromScan({ [id] = { 10, 500 } }, t + 600)
  check(said(), "ticked: a scan far under the usual says so in chat")
  local n1 = #chat
  WR.FromScan({ [id] = { 10, 500 } }, t + 1200)
  check(#chat == n1, "not said again minutes later")
  ns.db.watchAlerts[id], ns.db.watchAlerted[id], ns.db.watchlist[id], ns.db.watchHist[id] = nil, nil, nil, nil
  check(#ns.Diagnostics.Errors() == 0, "no errors after alerts: " .. tostring(ns.Diagnostics.Errors()[1]) .. " " .. n0)
end
-- Disenchanting is left out when your characters here are known and none has Enchanting
do
  local was, m = ns.db.profs, ns.Faction.CurrentKey()
  ns.db.profs = {}
  check(ns.Disenchant.Able(), "no characters recorded: disenchanting stays")
  ns.db.profs = { ["Me-X"] = { market = m, list = { Alchemy = { skill = 10 } } } }
  check(not ns.Disenchant.Able(), "nobody here enchants: disenchanting left out")
  ns.db.profs["Alt-X"] = { market = m, list = { Enchanting = { skill = 10 } } }
  check(ns.Disenchant.Able(), "an enchanter on this market: disenchanting shown")
  ns.db.profs["Alt-X"] = nil
  SlashCmdList.MERCHANTSEYE("disenchant always")
  check(ns.db.settings.disenchant.who == "always" and ns.Disenchant.Able(), "/meye disenchant always: shown without an enchanter")
  SlashCmdList.MERCHANTSEYE("disenchant auto")
  check(ns.db.settings.disenchant.who == "auto" and not ns.Disenchant.Able(), "/meye disenchant auto: hidden again")
  ns.db.profs = was
end
-- Markets: a Horde login (or another realm) gets its own ledger; this one's comes back after
do
  local before = #ns.db.ledger.entries
  check(ns.Faction.Use(ns.db, "Other/Horde") and ns.Config.Load(ns.db) and #ns.db.ledger.entries == 0 and ns.db.versions and next(ns.db.versions) == nil,
    "Horde starts with an empty ledger and no version prices")
  check(ns.LedgerWindow.Refresh() == 0, "ledger window shows the Horde ledger")
  local home = next(ns.db.byMarket)
  check(home and home:find("/Alliance$") and ns.Faction.Use(ns.db, home) and #ns.db.ledger.entries == before, "Alliance ledger back: " .. tostring(home))
end
-- Ledger reset (last, since the tests above use the ledger)
ns.LedgerWindow.Show(); ns.LedgerWindow.SetView("history")
local before = #ns.db.ledger.entries
check(ns.LedgerWindow.Reset() == false and #ns.db.ledger.entries == before and before > 0, "first Reset click only asks")
check(ns.LedgerWindow.Reset() == true and #ns.db.ledger.entries == 0, "second click empties the ledger")
fire("MAIL_INBOX_UPDATE")
check(#ns.db.ledger.entries == 0, "old mail is not counted again after a reset")
check(ns.LedgerWindow.Refresh() == 0, "history empty after reset")
check(#ns.Diagnostics.Errors() == 0, "no errors at the end: " .. tostring(ns.Diagnostics.Errors()[1]))
for _, m in ipairs(chat) do print("  chat: " .. m) end
print(ok and "load test passed" or "load test FAILED")
os.exit(ok and 0 or 1)
