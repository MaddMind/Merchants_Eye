-- Module switches: loads Merchant's Eye once with everything on and once with each module
-- switched off, on the UI test's mock WoW, and checks that a switched-off module does nothing:
-- its event handlers never run, events only it listens to are never registered, its hooks are
-- never added, its commands and tabs say it is off, and the public API leaves out its data.
--
-- Run from the addon folder: lua5.1 Tests/modules.lua
local src = io.open("Tests/ui/run.lua"):read("*a")
local cut = src:find("-- Load the addon in .toc order", 1, true)
assert(cut, "Tests/ui/run.lua: load marker not found")
local prelude = assert(loadstring(src:sub(1, cut - 1) .. "\nreturn M", "ui prelude"))

local failed, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then failed = failed + 1; print("FAIL " .. msg) end
end

-- Functions the modules hook, so we can see whether a hook went in.
local function hookTargets()
  MerchantFrame_UpdateMerchantInfo = function() end
  MerchantFrame_UpdateBuybackInfo = function() end
  BuyMerchantItem = function() end
  RepairAllItems = function() end
  ProfessionsRecipeListRecipeMixin = { OnEnter = function() end }
  return {
    vendor = function() return MerchantFrame_UpdateMerchantInfo end,
    ledger = function() return BuyMerchantItem end,
    crafting = function() return ProfessionsRecipeListRecipeMixin.OnEnter end,
  }
end

local EVENTS = {
  { "PLAYER_LOGIN" }, { "ADDON_LOADED", "Blizzard_Professions" }, { "TRADE_SKILL_SHOW" }, { "TRADE_SKILL_LIST_UPDATE" },
  { "MERCHANT_SHOW" }, { "MERCHANT_UPDATE" }, { "MERCHANT_CLOSED" }, { "AUCTION_HOUSE_SHOW" }, { "AUCTION_HOUSE_CLOSED" },
  { "BAG_UPDATE_DELAYED" }, { "MAIL_INBOX_UPDATE" }, { "PLAYER_MONEY" }, { "BANKFRAME_OPENED" }, { "BANKFRAME_CLOSED" },
  { "GET_ITEM_INFO_RECEIVED", 2589, true }, { "MODIFIER_STATE_CHANGED" },
}

-- Loads the addon with these modules switched off. Returns ns, what ran, and the hook state.
local function run(off, before)
  local M = prelude()
  MerchantsHandAPI, MerchantsHandDB = nil, nil
  if before then before() end
  local targets = hookTargets()
  local before = {}
  for k, get in pairs(targets) do before[k] = get() end
  -- Full AH scans: the core version recorder and Eye's own-scan timer always hook ReplicateItems; Hand's scan banner
  -- ("hand") adds a third hook only while one of Hand's parts runs.
  C_AuctionHouse = { ReplicateItems = function() end }
  local replicateHooks, hook = 0, hooksecurefunc
  hooksecurefunc = function(t, name, ...)
    if t == C_AuctionHouse and name == "ReplicateItems" then replicateHooks = replicateHooks + 1 end
    return hook(t, name, ...)
  end
  local tipHooks = 0
  TooltipDataProcessor = { AddTooltipPostCall = function() tipHooks = tipHooks + 1 end,
    AddTooltipPreCall = function() end, AddLinePostCall = function() end }
  local modules = {}
  for _, id in ipairs(off) do modules[id] = false end
  MerchantsEyeDB = { settings = { modules = modules } }
  MerchantsEyeAPI = nil
  LibStub = nil -- each run is a fresh game session: the embedded libraries load again
  local ns, ran = {}, {}
  for line in io.open("MerchantsEye.toc"):read("*a"):gmatch("[^\r\n]+") do
    if not line:match("^##") and line:match("%.lua$") then
      assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns)
      if line:match("Events%.lua$") then
        -- Count every handler call by module.
        local add = ns.Events.Add
        ns.Events.Add = function(event, fn, module)
          add(event, function(...) ran[module or "core"] = (ran[module or "core"] or 0) + 1; return fn(...) end, module)
        end
      end
    end
  end
  M.FireEvent("ADDON_LOADED", "MerchantsEye")
  for _, e in ipairs(EVENTS) do M.FireEvent(unpack(e)) end
  M.Settle()
  local hooked = {}
  for k, get in pairs(targets) do hooked[k] = get() ~= before[k] end
  hooked.tooltip = tipHooks > 0
  hooked.hand = replicateHooks > 2 -- Eye's scan reader and its own-scan timer always hook it
  hooksecurefunc = hook
  return ns, ran, hooked, M
end

-- An auction house with commodity listings (tiers: id -> { {unitPrice, quantity} }), recording
-- what is started and confirmed. QUOTE_LEFT: seconds the game says a price quote has left.
local AH = {}
local function auctionHouse(tiers)
  AH = { started = {}, confirmed = {}, cancelled = 0, quoteLeft = 0, bids = {} }
  C_AuctionHouse = { MakeItemKey = function(id) return { itemID = id } end, SendSearchQuery = function() end,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return tiers[id] and #tiers[id] or 0 end,
    GetCommoditySearchResultInfo = function(id, i) return tiers[id][i] end,
    HasFullCommoditySearchResults = function() return true end,
    GetQuoteDurationRemaining = function() return AH.quoteLeft end,
    StartCommoditiesPurchase = function(id, q) AH.started[#AH.started + 1] = { id, q } end,
    ConfirmCommoditiesPurchase = function(id, q) AH.confirmed[#AH.confirmed + 1] = { id, q } end,
    CancelCommoditiesPurchase = function() AH.cancelled = AH.cancelled + 1 end,
    PlaceBid = function(a, p) AH.bids[#AH.bids + 1] = { a, p } end,
    SendBrowseQuery = function() end, ReplicateItems = function() end }
  return AH
end

-- Layout: each name on ns belongs to one file, and the files in Eye/<Module>/ register their
-- events only through their own module (never ns.On, which always runs).
do
  local owner, dup, store, file = {}, {}, {}, nil
  -- A proxy, so every assignment is seen, not only the first.
  local ns = setmetatable({}, { __index = store, __newindex = function(_, k, v)
    if owner[k] and owner[k] ~= file then dup[#dup + 1] = k .. " (" .. owner[k] .. " and " .. file .. ")" end
    owner[k] = owner[k] or file
    store[k] = v
  end })
  prelude()
  for line in io.open("MerchantsEye.toc"):read("*a"):gmatch("[^\r\n]+") do
    if not line:match("^##") and line:match("%.lua$") then
      local path = line:gsub("\\", "/")
      file = path
      assert(loadfile(path))("MerchantsEye", ns)
      local folder = path:match("^Eye/(%a+)/")
      if folder then
        local text = io.open(path):read("*a")
        check(not text:find("ns%.On%("), path .. ": uses ns.On, which ignores the module switch")
        for id in text:gmatch('ns%.Modules%.On%("(%a+)"%)') do
          check(id == folder:lower(), path .. ": registers as \"" .. id .. "\" inside Eye/" .. folder)
        end
      end
    end
  end
  local saved = ns.Config.Load({ settings = { modules = { watch = false } } }).settings.modules
  check(saved.watch == false and saved.ledger == true, "a saved switch is kept; missing ones are filled in as on")
  check(#dup == 0, "names on ns set by two files: " .. table.concat(dup, ", "))
  for _, def in ipairs(ns.Modules.LIST) do
    check(ns.Config.DEFAULTS.modules[def.id] == true, "module " .. def.id .. " has a default switch in Config.DEFAULTS.modules")
    if def.area == "Eye" then
    local dir = def.id:sub(1, 1):upper() .. def.id:sub(2)
    check(io.open("Eye/" .. dir .. "/" .. ({ tooltip = "Tooltip", crafting = "RecipeColumn", vendor = "VendorMarkers",
      ledger = "Ledger", bags = "Appraisal", shopping = "Lists", watch = "Watch", professions = "ProfessionInfo" })[def.id] .. ".lua") ~= nil, "module " .. def.id .. " has its folder Eye/" .. dir)
    end
  end
end

-- Everything on: every module runs and adds its hooks (so the checks below can tell).
local ns, ran, hooked = run({})
check(#ns.Diagnostics.Errors() == 0, "all on: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
for _, def in ipairs(ns.Modules.LIST) do
  check(ns.Modules.IsOn(def.id), "all on: " .. def.id .. " is on")
  check((ran[def.id] or 0) > 0, "all on: " .. def.id .. " handlers ran")
end
for k, v in pairs(hooked) do check(v, "all on: " .. k .. " hook added") end

local COMMANDS = { tooltip = "tooltip", crafting = "pace on", vendor = "restock", ledger = "ledger", bags = "bags", shopping = "list",
  watch = "watch", professions = "professions", buy = "/mhand search", sell = "/mhand post", auctions = "/mhand auctions" }
local HAND_TAB = { buy = "search", sell = "post", auctions = "auctions" }
local TAB = { vendor = "restock", ledger = "ledger", bags = "bags", shopping = "shopping", watch = "watch", professions = "professions" }
local ids = {}
for _, def in ipairs(ns.Modules.LIST) do ids[#ids + 1] = def.id end

for _, id in ipairs(ids) do
  local ns, ran, hooked = run({ id })
  local where = id .. " off: "
  check(#ns.Diagnostics.Errors() == 0, where .. "no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
  check(not ns.Modules.IsOn(id), where .. "reported off")
  check((ran[id] or 0) == 0, where .. "none of its handlers ran (" .. tostring(ran[id]) .. ")")
  for _, other in ipairs(ids) do
    if other ~= id then check((ran[other] or 0) > 0, where .. other .. " still runs") end
  end
  if hooked[id] ~= nil then check(not hooked[id], where .. "its hook was not added") end
  -- An event only this module handles is never registered with the game.
  for _, e in ipairs(EVENTS) do
    local hs = ns.Events.Handlers(e[1])
    local onlyThis = #hs > 0
    for _, h in ipairs(hs) do if h.module ~= id then onlyThis = false end end
    if onlyThis then check(not ns.Events.IsRegistered(e[1]), where .. e[1] .. " not registered") end
  end
  -- Its command says it is off instead of running.
  local chat = {}
  DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
  local hand = COMMANDS[id]:match("^/mhand (.+)$")
  if hand then SlashCmdList.MERCHANTSHAND(hand) else SlashCmdList.MERCHANTSEYE(COMMANDS[id]) end
  check(chat[1] and chat[1]:find("switched off", 1, true), where .. COMMANDS[id] .. " says so: " .. tostring(chat[1]))
  if hand then -- /mhand speaks as Hand, as Hand's window does for the same message
    check(chat[1] and chat[1]:find("Merchant's Hand", 1, true), where .. "/mhand's off message has Hand's prefix: " .. tostring(chat[1]))
  end
  if HAND_TAB[id] then
    ns.Window.Show(HAND_TAB[id])
    check(not ns.Window.IsShown(HAND_TAB[id]), where .. "Hand's " .. HAND_TAB[id] .. " tab does not open")
    ns.Window.Show()
    check(ns.Window.IsShown() and ns.Window.Current() ~= HAND_TAB[id], where .. "Hand's window opens on another tab")
    ns.Window.Hide()
  end
  if TAB[id] then
    check(ns.MainWindow.Open(TAB[id]) == nil, where .. "its tab does not open")
    ns.MainWindow.Open()
    check(ns.MainWindow.Active() ~= TAB[id], where .. "the window opens on another tab")
    ns.MainWindow.Hide()
  end
  check(#ns.Diagnostics.Errors() == 0, where .. "no errors after commands: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- Vendor off: no merchants saved, and the Vendor Flips tab and command say it is off.
do
  local function merchant()
    GetMerchantNumItems = function() return 1 end
    GetMerchantItemID = function() return 5000 end
    GetMerchantItemInfo = function() return "x", nil, 20, 1, -1, true, true, false end
    UnitName = function(u) return u == "npc" and "Innkeeper Farley" or "Ajtrader" end
  end
  -- ForeverDB installed: loaded only when the Vendor Flips tab opens, never at login.
  local loads = 0
  local function withForeverDB()
    merchant()
    C_AddOns.GetAddOnInfo = function(n) if n == "ForeverDB" then return n, n, "", false, "DEMAND_LOADED" end end
    C_AddOns.LoadAddOn = function() loads = loads + 1; ForeverDB = { vend = {} }; return true end
  end
  local on = run({}, withForeverDB)
  check(next(on.db.merchants) ~= nil, "vendor on: the merchant is saved")
  check(loads == 0 and ForeverDB == nil, "vendor on: ForeverDB not loaded at login")
  on.MainWindow.Open("flips")
  check(loads == 1 and ForeverDB ~= nil, "vendor on: ForeverDB loaded when the tab opens")
  on.MainWindow.Hide()
  ForeverDB, loads = nil, 0
  local ns = run({ "vendor" }, withForeverDB)
  check(next(ns.db.merchants) == nil, "vendor off: no merchant saved")
  check(ns.MainWindow.Open("flips") == nil, "vendor off: the Vendor Flips tab does not open")
  check(not ns.Events.IsRegistered("ZONE_CHANGED_NEW_AREA"), "vendor off: zone changes not listened to")
  local chat = {}
  DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
  SlashCmdList.MERCHANTSEYE("flips")
  check(chat[1] and chat[1]:find("switched off", 1, true), "vendor off: /meye flips says so: " .. tostring(chat[1]))
  check(loads == 0 and ForeverDB == nil, "vendor off: ForeverDB never loaded")
  C_AddOns.GetAddOnInfo, C_AddOns.LoadAddOn = nil, nil
  GetMerchantNumItems, GetMerchantItemID, GetMerchantItemInfo = nil, nil, nil
  UnitName = function() return "Ajtrader" end
end

-- The public API leaves out a switched-off module's data.
do
  local ns = run({ "ledger", "shopping" })
  check(next(MerchantsEyeAPI.GetShoppingList()) == nil, "shopping off: API shopping list empty")
  check(MerchantsEyeAPI.GetTrades(2589) == nil, "ledger off: API trades nil")
  local m = MerchantsEyeAPI.GetModules()
  check(m.ledger == false and m.shopping == false and m.tooltip == true, "API GetModules")
end

-- Switching: saved at once, runs after /reload.
do
  local ns = run({})
  local chat = {}
  DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
  SlashCmdList.MERCHANTSEYE("modules off ledger")
  check(ns.db.settings.modules.ledger == false, "modules off ledger: saved")
  check(ns.Modules.IsOn("ledger") and ns.Modules.ReloadPending(), "modules off ledger: still running until /reload")
  check(chat[1] and chat[1]:find("/reload", 1, true), "modules off ledger: asks for /reload: " .. tostring(chat[1]))
  SlashCmdList.MERCHANTSEYE("modules on ledger")
  check(not ns.Modules.ReloadPending(), "switching back clears the pending reload")
  chat = {}
  SlashCmdList.MERCHANTSEYE("modules off nothing")
  check(chat[1] and chat[1]:find("no module", 1, true), "unknown module named: " .. tostring(chat[1]))
  chat = {}
  SlashCmdList.MERCHANTSEYE("modules")
  check(#chat == #ns.Modules.LIST + 1, "modules lists each module")
end

-- Everything off at once still loads and opens settings.
do
  local ns = run(ids)
  check(#ns.Diagnostics.Errors() == 0, "all off: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
  check(ns.MainWindow.Open() == nil, "all off: the main window has no tab to open")
  ns.SettingsPanel.Open()
  check(#ns.Diagnostics.Errors() == 0, "all off: settings open: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- The old, full Merchant's Hand addon still installed: Hand's parts stay off, Eye's run.
do
  local chat = {}
  local ns, ran = run({}, function()
    MerchantsHandAPI = { VERSION = 1 }
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
  end)
  check(not ns.Modules.IsOn("buy") and not ns.Modules.IsOn("sell") and not ns.Modules.IsOn("auctions") and not ns.Modules.IsOn("hand"),
    "old Hand installed: Hand's parts off")
  check((ran.buy or 0) + (ran.sell or 0) + (ran.auctions or 0) + (ran.hand or 0) == 0, "old Hand installed: none of Hand's handlers ran")
  check(ns.Modules.IsOn("ledger") and (ran.ledger or 0) > 0, "old Hand installed: Eye still runs")
  local said = false
  for _, m in ipairs(chat) do
    if m:find("old Merchant's Hand", 1, true) then
      said = true
      -- Its saved data is only read while its folder is there; deleting it first skips the import.
      check(m:find("Do not delete its folder yet", 1, true), "old Hand installed: says to keep its folder until the import: " .. m)
    end
  end
  check(said, "old Hand installed: says so at login")
  chat = {}
  SlashCmdList.MERCHANTSHAND("")
  check(chat[1] and chat[1]:find("old Merchant's Hand", 1, true), "old Hand installed: /mhand says why: " .. tostring(chat[1]))
  -- the list does not tell you to turn on a switch that is already on
  ns.Lists.Add(ns.db.lists, nil, { { id = 2589, buy = 5 } }, 1)
  ns.MainWindow.Open("shopping"); ns.ListWindow.Refresh()
  local st = _G.MerchantsEyeList.status._text
  check(st:find("old Merchant's Hand", 1, true) and not st:find("turn on", 1, true), "old Hand installed: the list says why it cannot buy: " .. st)
  ns.MainWindow.Hide()
  check(not ns.Modules.ReloadPending(), "old Hand installed: no reload asked for")
end

-- Hand's scan banner hook (ReplicateItems) goes in only while one of Hand's parts runs, and a
-- scan then does nothing in Hand.
for _, case in ipairs({ { "all of Hand off", { "buy", "sell", "auctions" } },
    { "old Hand installed", {}, function() MerchantsHandAPI = { VERSION = 1 } end } }) do
  local ns, ran, hooked = run(case[2], case[3])
  check(not ns.Modules.IsOn("hand"), case[1] .. ": hand group off")
  check(not hooked.hand, case[1] .. ": Hand's ReplicateItems hook not added")
  C_AuctionHouse.ReplicateItems()
  check(ns.Scan.Running() == nil, case[1] .. ": a full scan is not noticed by Hand")
end
do
  local ns = run({ "buy", "sell" })
  C_AuctionHouse.ReplicateItems()
  check(ns.Scan.Running() ~= nil, "one of Hand's parts on: a full scan is noticed")
end

-- The retired Merchant's Hand hands over its saved data once.
do
  local chat = {}
  local ns = run({}, function()
    MerchantsHandDB = { schema = 1, settings = { post = { undercut = 5, favorites = { [2589] = true } }, watch = { quiet = true } },
      searches = { saved = { { text = "silk" } }, recent = {} }, maxPrice = { [2589] = 150 }, reposts = { [5000] = { qty = 2 } } }
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
  end)
  local h = ns.hand
  check(h.imported and h.settings.post.undercut == 5 and h.settings.post.favorites[2589], "import: posting settings and favorites")
  check(h.settings.post.duration == 2 and h.settings.watch.quiet == true and h.settings.watch.onOpen == true, "import: missing settings get defaults")
  check(h.searches.saved[1].text == "silk" and h.maxPrice[2589] == 150 and h.reposts[5000].qty == 2, "import: searches, max prices, reposts")
  check(MerchantsHandDB.settings.post.undercut == 5, "import: the old data is left alone")
  local said = false
  for _, m in ipairs(chat) do if m:find("brought over", 1, true) then said = true end end
  check(said, "import: says so in chat")
  check(ns.HandConfig.Import(h, { settings = { post = { undercut = 99 } } }) == false and h.settings.post.undercut == 5, "import: only once")
end

-- The faction is not known yet at ADDON_LOADED: the login swap to this character's market runs
-- before anything records, so the first gold reading lands in this market's gold log.
do
  local M = prelude()
  MerchantsHandAPI, MerchantsHandDB, MerchantsEyeAPI = nil, nil, nil
  local faction
  UnitFactionGroup = function() return faction end
  MerchantsEyeDB = { market = "Nightslayer/Alliance", gold = { ["Allyalt-Nightslayer"] = { { t = 1, m = 5 } } } }
  local ns = {}
  for line in io.open("MerchantsEye.toc"):read("*a"):gmatch("[^\r\n]+") do
    if not line:match("^##") and line:match("%.lua$") then assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns) end
  end
  M.FireEvent("ADDON_LOADED", "MerchantsEye")
  check(ns.db.market == "Nightslayer/Alliance", "faction unknown at load: saved market kept until login")
  faction = "Horde"
  M.FireEvent("PLAYER_LOGIN")
  M.Settle()
  local horde, ally = ns.db.gold, ns.db.byMarket["Nightslayer/Alliance"].gold
  check(ns.db.market == "Nightslayer/Horde", "login: this character's market in place")
  check(horde["Ajtrader-Nightslayer"] ~= nil, "login: the gold reading is in this market's log")
  check(ally["Allyalt-Nightslayer"] ~= nil and ally["Ajtrader-Nightslayer"] == nil, "login: the other market's log is untouched")
  check(#ns.Diagnostics.Errors() == 0, "faction at login: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
  UnitFactionGroup = nil
end

-- One purchase path: the shopping list buys through Hand's ns.Buy, and only while "buy" is on.
do
  local ns = run({ "buy" })
  local ok, why = ns.Buy.StartCommodity(2589, 1, 100, "list")
  check(not ok and why:find("switched off", 1, true), "buy off: nothing can be bought: " .. tostring(why))
  ns.ListWindow.Open(); ns.ListWindow.Refresh()
  local lw = _G.MerchantsEyeList
  check(lw and lw:IsShown() and not lw.buyAll:IsShown(), "buy off: the list has no Buy all")
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = 4338, qty = 2 } } }, 1)
  ns.ListWindow.Refresh()
  check(lw.status._text:find("switched off", 1, true), "buy off: the list says buying is off, not to buy: " .. tostring(lw.status._text))
  ns.ListWindow.Hide()
end
do
  local ns = run({})
  -- A purchase from Hand's Search & Buy tab is left alone by the list window.
  ns.Buy.order = { kind = "commodity", id = 2589, qty = 1, phase = "quoted", total = 100, quotedAt = 0 }
  ns.ListWindow.Open(); ns.ListWindow.Refresh()
  check(_G.MerchantsEyeList.buyAll:IsShown(), "buy on: the list has Buy all")
  ns.ListWindow.Hide()
  check(ns.Buy.order ~= nil, "closing the list does not cancel Hand's purchase")
  ns.Buy.order = nil
end

-- The list and Hand's Search & Buy tab share one purchase at a time, and each window only
-- confirms or cancels its own.
local MAGEWEAVE = 4338
local function listQuote(ns, M)
  ns.ListWindow.Refresh()
  ns.ListWindow.BuyItems({ MAGEWEAVE })
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", MAGEWEAVE); M.Settle()
  _G.MerchantsEyeBuyPopup.primary:Click() -- Buy: asks for the price
  AH.quoteLeft = 12
  M.FireEvent("COMMODITY_PRICE_UPDATED", 250, 6000); M.Settle()
end
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = 14047, qty = 5 }, { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  local other = { id = 999, commodity = true, key = { itemID = 999 }, name = "Other Thing", price = 50 }
  ns.Browse.rows = { other }
  ns.SearchPanel.Select(other)
  listQuote(ns, M)
  local pop = _G.MerchantsEyeBuyPopup
  check(ns.Buy.Phase() == "quoted" and ns.Buy.Owner() == "list" and pop.primary:GetText() == "Confirm", "list: price quoted, waiting for Confirm")
  -- Hand's Buy, on another item, must not pay for the list's quote.
  local hf = _G.MerchantsHandSearch
  ns.SearchPanel.Draw()
  check(not hf.buy:IsEnabled(), "Hand: Buy greyed while the list's purchase waits")
  local ok = ns.SearchPanel.Buy()
  check(not ok and #AH.confirmed == 0 and ns.Buy.Phase() == "quoted", "Hand: Buy does not confirm the list's quote")
  check(ns.SearchPanel.Status():find("shopping list", 1, true), "Hand: says the list is buying: " .. ns.SearchPanel.Status())
  check(select(1, ns.Buy.Confirm("search")) == false, "Buy.Confirm: a window cannot confirm the other's purchase")
  -- Typing in Hand's quantity box, or searching there, leaves the list's quote alone.
  hf.qty:SetText("5"); hf.qty._scripts.OnTextChanged(hf.qty, true)
  ns.SearchPanel.Select(other)
  check(ns.Buy.Owner() == "list" and ns.Buy.Phase() == "quoted", "Hand: its own cancels leave the list's quote alone")
  -- The list's Confirm still works, and Hand's Buy comes back when it is done.
  pop.primary:Click()
  check(#AH.confirmed == 1 and AH.confirmed[1][1] == MAGEWEAVE, "list: Confirm pays its own quote")
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); AH.quoteLeft = 0; M.Settle()
  check(not ns.Buy.Busy() and hf.buy:IsEnabled() and not ns.SearchPanel.Status():find("shopping list", 1, true),
    "Hand: Buy back once the list's purchase is done: " .. ns.SearchPanel.Status())

  -- Hand's own quote: the list's Buy says why it does nothing.
  ns.SearchPanel.Select(other)
  ns.Buy.order = { kind = "commodity", id = 999, qty = 1, phase = "quoted", total = 50, quotedAt = 0 }
  ns.ListWindow.BuyItems({ MAGEWEAVE })
  check(_G.MerchantsEyeList.status._text:find("Search & Buy", 1, true), "list: Buy while Hand buys says so: " .. tostring(_G.MerchantsEyeList.status._text))
  ns.ListWindow.Stop()
  check(ns.Buy.Owner() == "search", "list: Stop leaves Hand's purchase alone")
  ns.Buy.Cancel("search")

  -- The auction house closes while the list's price waits: the popup goes too.
  ns.db.mail[MAGEWEAVE] = nil -- (the purchase above is in the mail: need it again)
  listQuote(ns, M)
  check(pop:IsShown() and ns.Buy.Phase() == "quoted", "list: quoted again")
  AH.quoteLeft = 0
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  check(not ns.Buy.Busy() and not pop:IsShown(), "AH closed: no purchase left and the buy popup is gone")
  check(#ns.Diagnostics.Errors() == 0, "purchase owners: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- A list material bought in Hand's Search & Buy tab (after "Search in Hand") counts on the list
-- while it waits in the mailbox, and Hand stops asking for it: it cannot be bought twice.
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = 14047, qty = 5 }, { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  local before = _G.MerchantsEyeList.sub._text
  check(ns.ListWindow.SearchInHand(), "Search in Hand sends the list")
  local row = { id = MAGEWEAVE, commodity = true, key = { itemID = MAGEWEAVE }, name = "Mageweave Cloth", price = 250 }
  ns.Browse.rows = { row }
  ns.SearchPanel.Select(row)
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", MAGEWEAVE); M.Settle()
  local hf = _G.MerchantsHandSearch
  check(hf.qty:GetText() == "24" and ns.SearchPanel.Need(MAGEWEAVE) == 24, "Hand: quantity filled in from the list: " .. hf.qty:GetText())
  hf.buy:Click()
  AH.quoteLeft = 10; M.FireEvent("COMMODITY_PRICE_UPDATED", 250, 6000)
  hf.buy:Click() -- Confirm
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); AH.quoteLeft = 0; M.Settle()
  check(ns.db.mail[MAGEWEAVE] and ns.db.mail[MAGEWEAVE].qty == 24, "Hand purchase of a list material: kept as a mail receipt")
  ns.ListWindow.Refresh()
  check(_G.MerchantsEyeList.sub._text ~= before, "list: one material fewer to buy: " .. tostring(_G.MerchantsEyeList.sub._text))
  check(ns.SearchPanel.Need(MAGEWEAVE) == nil and hf.qty:GetText() == "", "Hand: the need is met and the quantity box emptied")
  -- Something not on the list leaves no receipt.
  ns.Buy.order = { kind = "commodity", id = 999, qty = 3, phase = "buying", total = 150 }
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); M.Settle()
  check(ns.db.mail[999] == nil, "Hand purchase of something not on the list: no receipt")
  check(#ns.Diagnostics.Errors() == 0, "Hand purchases: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- A non-commodity bought in Hand: a buyout buys ONE item, even when the auction house groups
-- several identical auctions at that price. The list and Hand count one, not the group.
local INSIGNIA = 15002
local function leftText(ns)
  local t = {}
  for _, it in ipairs(ns.ListWindow.Remaining()) do t[#t + 1] = it.id .. "x" .. it.qty end
  return table.concat(t, " ")
end
do
  local ns, _, _, M = run({})
  local ah = auctionHouse({})
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 900, outputID = 5002, crafts = 5, reagents = { { id = INSIGNIA, qty = 1 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  check(ns.ListWindow.SearchInHand() and ns.SearchPanel.Need(INSIGNIA) == 5, "item: Hand asked for 5")
  local key = { itemID = INSIGNIA }
  local row = { id = INSIGNIA, commodity = false, key = key, name = "Insignia", price = 450000 }
  ns.Browse.rows = { row }
  ns.SearchPanel.Select(row)
  ns.Browse.listings[ns.Results.KeyString(key)] = { { auctionID = 11, quantity = 4, buyout = 450000, unit = 450000 } }
  local hf = _G.MerchantsHandSearch
  M.Type(hf.qty, "1"); hf.qty:ClearFocus()
  ns.SearchPanel.Buy(); ns.SearchPanel.Buy() -- arm, confirm
  M.FireEvent("AUCTION_HOUSE_PURCHASE_COMPLETED", 11); M.Settle()
  check(#ah.bids == 1, "item: one buyout placed")
  check(ns.db.mail[INSIGNIA] and ns.db.mail[INSIGNIA].qty == 1, "item: the receipt counts one, not the group of 4: " .. tostring(ns.db.mail[INSIGNIA] and ns.db.mail[INSIGNIA].qty))
  check(ns.SearchPanel.Need(INSIGNIA) == 4, "item: Hand still needs 4: " .. tostring(ns.SearchPanel.Need(INSIGNIA)))
  check(leftText(ns) == INSIGNIA .. "x4", "item: the list has 4 left to buy: " .. leftText(ns))
  check(#ns.Diagnostics.Errors() == 0, "item buy: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- The list and Hand keep one count of what is left: whichever window buys, the other asks for
-- less (R4-R6, R8 of the phase 4 review).
local function handBuy(ns, M, id, qty, unit)
  ns.Window.Show("search")
  local row = { id = id, commodity = true, key = { itemID = id }, name = "Item " .. id, price = unit }
  ns.Browse.rows = { row }
  ns.SearchPanel.Select(row)
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", id); M.Settle()
  local hf = _G.MerchantsHandSearch
  if qty then M.Type(hf.qty, qty); hf.qty:ClearFocus() end
  hf.buy:Click()
  AH.quoteLeft = 10; M.FireEvent("COMMODITY_PRICE_UPDATED", unit, unit * tonumber(hf.qty:GetText()))
  hf.buy:Click() -- Confirm
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); AH.quoteLeft = 0; M.Settle()
end
-- R4: what the list buys itself lowers what Hand was asked for.
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  ns.ListWindow.SearchInHand()
  local row = { id = MAGEWEAVE, commodity = true, key = { itemID = MAGEWEAVE }, name = "Mageweave Cloth", price = 250 }
  ns.Browse.rows = { row }
  ns.SearchPanel.Select(row)
  local hf = _G.MerchantsHandSearch
  check(ns.SearchPanel.Need(MAGEWEAVE) == 24 and hf.qty:GetText() == "24", "sync: Hand asked for 24")
  listQuote(ns, M)
  _G.MerchantsEyeBuyPopup.primary:Click() -- the list's Confirm
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); AH.quoteLeft = 0; M.Settle()
  check(ns.db.mail[MAGEWEAVE] and ns.db.mail[MAGEWEAVE].qty == 24, "sync: the list's purchase is a receipt")
  check(ns.SearchPanel.Need(MAGEWEAVE) == nil and hf.qty:GetText() == "", "sync: the list's purchase lowers Hand's need: "
    .. tostring(ns.SearchPanel.Need(MAGEWEAVE)) .. " / " .. hf.qty:GetText())
  check(#ns.Diagnostics.Errors() == 0, "sync R4: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- R5: an "Other items" row bought in Hand comes off the row (no receipt: loose rows never count
-- what you own, so a receipt there would be ignored and outlive the row).
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.Add(ns.db.lists, nil, { { id = MAGEWEAVE, buy = 24 } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  ns.ListWindow.SearchInHand()
  handBuy(ns, M, MAGEWEAVE, "10", 250)
  check(ns.db.mail[MAGEWEAVE] == nil, "sync: a loose item leaves no receipt")
  check(leftText(ns) == MAGEWEAVE .. "x14" and ns.SearchPanel.Need(MAGEWEAVE) == 14,
    "sync: 10 of a loose 24 bought in Hand: 14 left on the list and in Hand: " .. leftText(ns) .. " / " .. tostring(ns.SearchPanel.Need(MAGEWEAVE)))
  handBuy(ns, M, MAGEWEAVE, nil, 250) -- the box holds the 14 left
  check(leftText(ns) == "" and ns.SearchPanel.Need(MAGEWEAVE) == nil and #ns.Lists.Items(ns.db.lists, nil) == 0,
    "sync: the rest bought: the row is gone and Hand asks for nothing: " .. leftText(ns))
  check(#ns.Diagnostics.Errors() == 0, "sync R5: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- R6: a material set to Craft but bought finished in Hand counts: its own materials come off.
do
  local ns, _, _, M = run({})
  local BOLT, RUNE = 14048, 14047
  auctionHouse({ [BOLT] = { { unitPrice = 41000, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 78, outputID = 5002, crafts = 40, reagents = { { id = BOLT, qty = 4 } } }, 1)
  ns.Lists.SetCraft(ns.db.lists, nil, 78, BOLT, true)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  check(leftText(ns):find(RUNE .. "x", 1, true) and not leftText(ns):find(BOLT .. "x", 1, true), "sync: crafting bolts puts runecloth on the list: " .. leftText(ns))
  handBuy(ns, M, BOLT, "160", 41000)
  check(ns.db.mail[BOLT] and ns.db.mail[BOLT].qty == 160, "sync: finished bolts bought in Hand are a receipt")
  check(not leftText(ns):find(RUNE .. "x", 1, true), "sync: their runecloth is off the list: " .. leftText(ns))
  check(#ns.Diagnostics.Errors() == 0, "sync R6: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end
-- R8: the list's buy popup is on a material that Hand then buys: the popup moves on, not "0 x".
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  ns.ListWindow.BuyItems({ MAGEWEAVE })
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", MAGEWEAVE); M.Settle()
  local pop = _G.MerchantsEyeBuyPopup
  check(pop:IsShown() and pop.primary:GetText() == "Buy", "sync: the list offers to buy")
  handBuy(ns, M, MAGEWEAVE, "24", 250)
  check(not pop:IsShown(), "sync: Hand bought it all: the popup is done, not left on 0 x: " .. tostring(pop.heading._text))
  check(_G.MerchantsEyeList.buyAll:GetText() == "Buy all", "sync: the list's queue is finished")
  check(#ns.Diagnostics.Errors() == 0, "sync R8: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- The price wait (10 s from Buy) only ends a purchase still waiting for its price: one confirmed
-- meanwhile waits for its own answer.
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  listQuote(ns, M)
  M.Advance(5)
  _G.MerchantsEyeBuyPopup.primary:Click() -- Confirm, 5 s after Buy
  M.Advance(6)                            -- the price wait is over, the answer wait is not
  check(ns.Buy.Phase() == "buying", "timers: a confirmed purchase is not ended by the price wait: " .. tostring(ns.Buy.Phase())
    .. " / " .. tostring(_G.MerchantsEyeList.status._text))
  M.FireEvent("COMMODITY_PURCHASE_SUCCEEDED"); M.Settle()
  check(ns.db.mail[MAGEWEAVE] and ns.db.mail[MAGEWEAVE].qty == 24, "timers: the late answer still counts")
end

-- R7: the list's purchase is confirmed, the auction house closes before it answers, and the
-- answer wait runs out: the popup goes, not stuck on "Buying..." with no buttons.
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  listQuote(ns, M)
  local pop = _G.MerchantsEyeBuyPopup
  pop.primary:Click() -- Confirm
  check(ns.Buy.Phase() == "buying", "timeout: buying")
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  M.Advance(11) -- the 10 s answer wait
  check(not ns.Buy.Busy() and not pop:IsShown(), "timeout: no purchase left and the popup is gone: " .. tostring(pop.detail._text))
  check(_G.MerchantsEyeList.status._text:find("No answer", 1, true), "timeout: the list says so: " .. tostring(_G.MerchantsEyeList.status._text))
  check(#ns.Diagnostics.Errors() == 0, "timeout: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- R9: a price Hand's tab was showing for Confirm does not outlive Hand's window (the auction
-- house still open): the shopping list's Buy buttons come back.
do
  local ns, _, _, M = run({})
  auctionHouse({ [MAGEWEAVE] = { { unitPrice = 250, quantity = 500, numOwnerItems = 0 } } })
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.MainWindow.Open("shopping"); M.Settle()
  ns.Window.Show("search")
  local row = { id = MAGEWEAVE, commodity = true, key = { itemID = MAGEWEAVE }, name = "Mageweave Cloth", price = 250 }
  ns.Browse.rows = { row }
  ns.SearchPanel.Select(row)
  M.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", MAGEWEAVE); M.Settle()
  _G.MerchantsHandSearch.buy:Click()
  AH.quoteLeft = 10; M.FireEvent("COMMODITY_PRICE_UPDATED", 250, 250); M.Settle()
  check(ns.Buy.Owner() == "search" and ns.Buy.Phase() == "quoted", "Hand closed: Hand's price waits for Confirm")
  check(not _G.MerchantsEyeList.buyAll:IsEnabled(), "Hand closed: meanwhile the list's Buy all is greyed")
  -- R11: the greyed buttons cannot be clicked, so the list says why without a click
  check(_G.MerchantsEyeList.status._text:find("Search & Buy tab is buying", 1, true), "list: says Hand is buying: " .. tostring(_G.MerchantsEyeList.status._text))
  ns.Window.Hide(); M.Settle()
  check(not ns.Buy.Busy() and AH.cancelled > 0, "Hand closed: its price is given up")
  check(_G.MerchantsEyeList.buyAll:IsEnabled(), "Hand closed: the list's Buy all is back")
  check(#ns.Diagnostics.Errors() == 0, "Hand closed: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- Hand's "Shopping list" button searches the same materials and amounts as the list window's
-- "Search in Hand": bank, mailbox, vendor goods and craft-it-yourself choices included.
do
  local ns, _, _, M = run({})
  auctionHouse({})
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = 14047, qty = 5 }, { id = MAGEWEAVE, qty = 2 } } }, 1)
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 78, outputID = 5002, crafts = 3, reagents = { { id = 14048, qty = 4 }, { id = 13463, qty = 2 }, { id = 12359, qty = 2 } } }, 1)
  ns.db.vendor[12359] = { p = 500, t = 1 }         -- Thorium Bar: a vendor sells it
  ns.Lists.AddReceipt(ns.db.mail, 13463, 6, 0, time()) -- 6 Dreamfoil bought, in the mail
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  local sent = {}
  local orig = ns.SearchPanel.RunItems
  ns.SearchPanel.RunItems = function(items) sent[#sent + 1] = items; return true end
  ns.ListWindow.Open(); ns.ListWindow.Refresh()
  ns.ListWindow.SearchInHand()
  ns.SearchPanel.RunShoppingList()
  ns.SearchPanel.RunItems = orig
  local function text(items)
    local t = {}
    for _, it in ipairs(items or {}) do t[#t + 1] = it.id .. "x" .. it.qty end
    table.sort(t); return table.concat(t, " ")
  end
  check(sent[1] and #sent[1] > 0, "list: Search in Hand sends something")
  check(text(sent[1]) == text(sent[2]), "both shopping-list buttons search the same: [" .. text(sent[1]) .. "] / [" .. text(sent[2]) .. "]")
  check(not text(sent[2]):find("12359x", 1, true) and not text(sent[2]):find("13463x", 1, true), "Hand's button leaves out vendor goods and what is in the mail")
  check(text(MerchantsEyeAPI.GetShoppingNeeds()) == text(sent[1]), "MerchantsEyeAPI.GetShoppingNeeds is the list's left to buy")
end
do
  local ns = run({ "shopping" })
  check(next(MerchantsEyeAPI.GetShoppingNeeds()) == nil, "shopping off: GetShoppingNeeds empty")
end

-- The list that opens by itself with the auction house closes with it, but never takes the
-- main window the player opened later with it.
do
  local ns, _, _, M = run({})
  auctionHouse({})
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 77, outputID = 5000, crafts = 12, reagents = { { id = MAGEWEAVE, qty = 2 } } }, 1)
  local MW = ns.MainWindow
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  check(MW.ListIsAlone(), "AH open: the list opens by itself beside it")
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  check(not ns.ListWindow.IsShown(), "AH closed: the list it opened closes")
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  _G.MerchantsEyeList.close:Click() -- the player closes it
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  MW.Open("shopping"); M.Settle()
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  check(MW.IsShown() and MW.Active() == "shopping", "AH closed: the main window the player opened stays open")
  MW.Hide()
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  MW.Open("shopping"); M.Settle() -- the list goes into the tab
  M.FireEvent("AUCTION_HOUSE_CLOSED"); M.Settle()
  check(MW.IsShown(), "AH closed: a list moved into the main window is not closed with the AH")
end

-- My Auctions with Search & Buy off: right-click ("see the other sellers") says why instead of
-- failing, and sends no search.
do
  local ns, _, _, M = run({ "buy" })
  auctionHouse({})
  local browse = 0
  C_AuctionHouse.SendBrowseQuery = function() browse = browse + 1 end
  C_AuctionHouse.QueryOwnedAuctions = function() end
  C_AuctionHouse.GetNumOwnedAuctions = function() return 1 end
  C_AuctionHouse.GetOwnedAuctionInfo = function()
    return { auctionID = 5, itemKey = { itemID = MAGEWEAVE }, quantity = 10, buyoutAmount = 300, status = 0, timeLeft = 2 }
  end
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.Window.Show("auctions"); M.FireEvent("OWNED_AUCTIONS_UPDATED"); M.Settle()
  local af = _G.MerchantsHandAuctions
  local row = af and af.rows[1]
  check(row and row.row, "buy off: My Auctions lists the auction")
  local ok, err = pcall(function() row._scripts.OnClick(row, "RightButton") end)
  check(ok, "buy off: right-click does not fail: " .. tostring(err))
  check(browse == 0, "buy off: right-click sends no search")
  check(select(1, ns.SearchPanel.SearchFor(MAGEWEAVE, "Mageweave Cloth")) == false, "buy off: SearchFor refuses")
  check(#ns.Diagnostics.Errors() == 0, "buy off, My Auctions: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- Ledger history: the search looks past the newest 500 trades, the totals follow the search, and
-- a new search starts at the top.
do
  local ns = run({})
  local now = time()
  ns.Ledger.Add(ns.db.ledger, { t = now - 3000, kind = "buy", src = "vendor", id = 4338, name = "Old Thing", qty = 1, total = 700 })
  for i = 1, 600 do
    ns.Ledger.Add(ns.db.ledger, { t = now - 1000 + i, kind = "buy", src = "vendor", id = 2589, name = "Linen Cloth", qty = 1, total = 10 })
  end
  ns.MainWindow.Open("ledger"); ns.LedgerWindow.SetPeriod("all"); ns.LedgerWindow.SetView("history")
  ns.LedgerWindow.SetFilter("old thing")
  check(ns.LedgerWindow.Refresh() == 1, "ledger: a search finds a trade older than the newest 500")
  local function totalSpent()
    local fr = _G.MerchantsEyeLedger
    for _, row in ipairs(fr and fr.totals or {}) do if row.label._text == "Spent buying" then return row.value._text end end
  end
  local searched = totalSpent()
  ns.LedgerWindow.SetFilter("")
  check(searched ~= nil and searched ~= totalSpent(), "ledger: the totals add up what the search shows: " .. tostring(searched) .. " / " .. tostring(totalSpent()))
  _G.MerchantsEyeLedger.histList.offset = 200
  ns.LedgerWindow.SetFilter("linen")
  check(_G.MerchantsEyeLedger.histList.offset == 0, "ledger: a new search starts at the top")
end

-- Inventory: a picked item that is gone is dropped from the detail box.
do
  local ns = run({})
  ns.Holdings.Set(ns.db.holdings, "Ajtrader-Nightslayer", "bags", { [2589] = 5 }, time())
  ns.MainWindow.Open("inventory")
  local rows = ns.InventoryWindow.Refresh()
  if rows and rows[1] then ns.InventoryWindow.Select(rows[1]) end
  check(_G.MerchantsEyeInventory.detail.name._text ~= "" and not _G.MerchantsEyeInventory.overview:IsShown(), "inventory: an item is picked")
  for k in pairs(ns.db.holdings) do ns.db.holdings[k] = nil end
  ns.InventoryWindow.Refresh()
  check(_G.MerchantsEyeInventory.detail.name._text == "" and _G.MerchantsEyeInventory.overview:IsShown(), "inventory: a picked item that is gone is dropped (the overview is back)")
end

-- A settings change or a finished scan redraws the open tab.
do
  local ns = run({})
  ns.MainWindow.Open("inventory")
  local redrawn = 0
  local orig = ns.InventoryWindow.Refresh
  ns.InventoryWindow.Refresh = function(...) redrawn = redrawn + 1; return orig(...) end
  ns.MainWindow.RefreshShown()
  check(redrawn == 1, "settings / scan end: the open tab is redrawn")
  ns.InventoryWindow.Refresh = orig
end

-- Leftover buttons for switched-off parts are hidden.
do
  local ns = run({ "vendor" })
  ns.MainWindow.Open("ledger")
  check(not _G.MerchantsEyeLedger.restock:IsShown(), "vendor off: no Restock button on the ledger")
end
do
  local ns = run({ "ledger" })
  ns.MainWindow.Open("shopping")
  check(not _G.MerchantsEyeList.ledger:IsShown(), "ledger off: no Ledger button on the shopping list")
end
do
  local ns, _, _, M = run({ "sell" })
  auctionHouse({})
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.Window.Show("auctions")
  local af = _G.MerchantsHandAuctions
  check(af and not af.repostAll:IsShown(), "sell off: no Cancel to repost buttons")
end

-- Shopping list: a count typed into a row is saved for the item it was typed for, even if a
-- redraw moved the row to another item before the box lost focus.
do
  local ns = run({})
  ns.Lists.Add(ns.db.lists, nil, { { id = 2589, buy = 5 }, { id = 4338, buy = 7 } }, 1)
  ns.MainWindow.Open("shopping"); ns.ListWindow.Refresh()
  local qtyRow
  for _, c in ipairs(_G.MerchantsEyeList.scroll:GetScrollChild()._children) do
    if c.itemID == 2589 and c.qty and c.qty:IsShown() then qtyRow = c end
  end
  check(qtyRow ~= nil, "list: a loose item has a quantity box")
  if qtyRow then
    qtyRow.qty:SetText("9"); qtyRow.qty._scripts.OnTextChanged(qtyRow.qty, true)
    qtyRow.itemID = 4338 -- a redraw moved the row to another item meanwhile
    qtyRow.qty._scripts.OnEditFocusLost(qtyRow.qty)
    local got = {}
    for _, it in ipairs(ns.Lists.Items(ns.db.lists, nil)) do got[it.id] = it.qty end
    check(got[2589] == 9 and got[4338] == 7, "list: the typed count goes to the item it was typed for")
  end
end

-- Recipe panel: the crafts box while it has keyboard focus (a click on +/- leaves the focus in
-- the box, as in the game). A redraw keeps what is being typed; +/- show and keep the real count;
-- a count typed for one recipe is not given to the next one picked.
do
  local ns, _, _, M = run({})
  ProfessionsFrame:Show()
  M.FireEvent("TRADE_SKILL_SHOW"); M.Settle()
  local P = ns.DetailPanel
  P.SetCollapsed(false)
  P.Select(77)
  local panel = _G.MerchantsEyePanel
  local box = panel.shop.count
  P.SetCrafts(1)
  box:SetFocus() -- clicked into, nothing typed
  panel.shop.plus:Click(); panel.shop.plus:Click(); panel.shop.plus:Click()
  check(P.Crafts() == 4 and box:GetText() == "4", "panel: + with the box focused shows the real count: " .. P.Crafts() .. " / " .. box:GetText())
  box:ClearFocus()
  check(P.Crafts() == 4, "panel: focus leaving does not undo +: " .. P.Crafts())
  M.Type(box, "15")
  P.Refresh()
  check(box:GetText() == "15", "panel: a redraw keeps the count being typed: " .. box:GetText())
  box._scripts.OnEnterPressed(box)
  check(P.Crafts() == 15 and not box:HasFocus(), "panel: Enter saves the typed count: " .. P.Crafts())
  M.Type(box, "20")
  P.Select(78)
  check(P.Crafts() == 1 and box:GetText() == "1", "panel: the next recipe keeps its own count: " .. P.Crafts() .. " / " .. box:GetText())
  P.Select(77)
  check(P.Crafts() == 20, "panel: the count typed for a recipe is saved for it: " .. P.Crafts())
  check(#ns.Diagnostics.Errors() == 0, "panel focus: no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
end

-- R10: a box that has focus but was not typed in, whose row is moved to another item (the row
-- above removed; another restock item picked), does not write its old number into the new item.
do
  local ns = run({})
  ns.Lists.Add(ns.db.lists, nil, { { id = 2589, buy = 5 }, { id = 4338, buy = 7 }, { id = 14047, buy = 9 } }, 1)
  ns.MainWindow.Open("shopping"); ns.ListWindow.Refresh()
  local rows = {}
  for _, c in ipairs(_G.MerchantsEyeList.scroll:GetScrollChild()._children) do
    if c.itemID and c.qty and c.qty:IsShown() then rows[c.itemID] = c end
  end
  local second = rows[4338]
  second.qty:SetFocus()       -- clicked into Mageweave's box (7), nothing typed
  rows[2589].remove:Click()   -- the row above goes: this row now shows 14047
  second.qty:ClearFocus()
  local got = {}
  for _, it in ipairs(ns.Lists.Items(ns.db.lists, nil)) do got[#got + 1] = it.id .. "x" .. it.qty end
  check(table.concat(got, " ") == "4338x7 14047x9", "list: a focused, untyped box moved to another row writes nothing: " .. table.concat(got, " "))

  local D = dofile("Tests/ui/data.lua")
  D.Ledger(ns.db.ledger, ns.Ledger)
  ns.MainWindow.Open("restock")
  local items = ns.RestockWindow.Refresh()
  check(#items >= 2, "restock: two items to pick")
  local box = _G.MerchantsEyeRestock.detail.target
  ns.RestockWindow.Select(items[1])
  box:SetFocus()                      -- clicked into the Keep box, nothing typed
  ns.RestockWindow.Select(items[2])
  box:ClearFocus()
  check(next(ns.db.restock) == nil, "restock: a focused, untyped Keep box sets no amount on any item")
  ns.RestockWindow.Select(items[1])
  box:SetFocus(); box:SetText("6"); box._scripts.OnTextChanged(box, true)
  ns.RestockWindow.Select(items[2])
  box:ClearFocus()
  check(ns.db.restock[items[1].key] and ns.db.restock[items[1].key].target == 6 and not (ns.db.restock[items[2].key] and ns.db.restock[items[2].key].target),
    "restock: a typed amount goes to the item it was typed for")
end

-- Hand: picking an item the list did not ask for starts at 1, not the last item's amount; the
-- "hide the game AH" switch leaves the game's window alone while Hand is closed.
do
  local ns, _, _, M = run({})
  auctionHouse({})
  M.FireEvent("AUCTION_HOUSE_SHOW"); M.Settle()
  ns.Window.Show("search")
  local a = { id = 999, commodity = true, key = { itemID = 999 }, name = "A", price = 50 }
  local b = { id = 998, commodity = true, key = { itemID = 998 }, name = "B", price = 5000 }
  ns.Browse.rows = { a, b }
  ns.SearchPanel.Select(a)
  local hf = _G.MerchantsHandSearch
  hf.qty:SetText("24")
  ns.SearchPanel.Select(b)
  check(hf.qty:GetText() == "1", "Hand: a newly picked item starts at 1: " .. hf.qty:GetText())
  ns.Window.SwitchToGameAH()
  ns.hand.settings.hideGameAH = false
  for _, e in ipairs(ns.HandSettings.Entries()) do
    if e.label and e.label:find("Hide the game", 1, true) then e.set(true) end
  end
  check(not ns.Window.GameAHHidden(), "Hand closed: ticking Hide the game AH does not hide the game's window")
end

-- The list says how many vendor goods it left off (they are never on it).
do
  local ns = run({})
  ns.Lists.AddRecipe(ns.db.lists, nil, { recipeID = 78, outputID = 5002, crafts = 3, reagents = { { id = 14048, qty = 4 }, { id = 12359, qty = 2 } } }, 1)
  ns.db.vendor[12359] = { p = 500, t = 1 }
  ns.MainWindow.Open("shopping"); ns.ListWindow.Refresh()
  local sub = _G.MerchantsEyeList.sub._text
  check(sub:find("1 vendor good to buy at a vendor", 1, true), "list: says a vendor good is to buy at a vendor: " .. sub)
  -- the vendor good is a row of its own, marked vendor, with no Buy button
  local shown
  for _, r in ipairs(ns.ListWindow._mats()) do
    if r.itemID == 12359 and r:IsShown() then shown = r end
  end
  check(shown ~= nil, "list: the vendor good is shown under its recipe")
  check(shown and shown.vendor:IsShown(), "list: it is marked Vendor")
  check(shown and not shown.buy:IsShown(), "list: a vendor good has no AH Buy button")
end

-- Settings: the reload row says whether a reload is waiting.
do
  local ns = run({})
  ns.SettingsPanel.Open(); ns.SettingsPanel.Update()
  local reload, ledger
  for _, r in ipairs(ns.SettingsPanel._rows()) do
    if r.item.state and not reload then reload = r end -- the modules' one comes first
    if r.item.kind == "check" and r.item.label == "Ledger" then ledger = r end
  end
  check(reload and reload.label._text:find("No module changes", 1, true) and not reload.button:IsEnabled(), "settings: nothing waiting, Reload greyed")
  ledger.check:SetChecked(false); ledger.check._scripts.OnClick(ledger.check)
  check(reload.label._text:find("Reload to apply", 1, true) and reload.button:IsEnabled(), "settings: a module switched, Reload lit: " .. reload.label._text)
  -- the theme: picking Night Slate lights its own Reload row; the windows keep the old one till then
  local themeRow, themeReload
  for _, r in ipairs(ns.SettingsPanel._rows()) do
    if r.item.label == "Theme" then themeRow = r end
    if r.item.label == "Theme changes apply after a reload" then themeReload = r end
  end
  check(themeRow and themeReload and not themeReload.button:IsEnabled(), "settings: theme row, nothing waiting")
  themeRow.button._scripts.OnClick(themeRow.button, "LeftButton")
  check(ns.db.settings.appearance.theme == "slate" and themeReload.button:IsEnabled()
    and themeReload.label._text:find("new theme", 1, true) and ns.Widgets.theme == "lantern", "settings: Night Slate picked, Reload lit")
  ledger.check:SetChecked(true); ledger.check._scripts.OnClick(ledger.check)
  check(not reload.button:IsEnabled(), "settings: switched back, nothing waiting")
end

-- Watchlist: Stop watching takes two clicks, since the item's recorded prices go with it.
do
  local ns = run({})
  ns.Watch.Add(ns.db.watchlist, 14047)
  ns.Watch.Record(ns.db.watchHist, 14047, time() - 3600, 40, 3900)
  ns.MainWindow.Open("watch")
  for _, r in ipairs(ns.WatchWindow.Refresh() or {}) do if r.id == 14047 then ns.WatchWindow.Select(r) end end
  local det = _G.MerchantsEyeWatch.detail
  check(det.days == 0 and det.chart.wait:IsShown(), "watchlist chart: one day seen, it waits")
  table.insert(ns.db.watchHist[14047], 1, { time() - 3 * 86400, 60, 4100 }) -- a look three days ago
  for _, r in ipairs(ns.WatchWindow.Refresh() or {}) do if r.id == 14047 then ns.WatchWindow.Select(r) end end
  check(det.days >= 3 and not det.chart.wait:IsShown(), "watchlist chart: days drawn: " .. tostring(det.days))
  local btn = det.remove
  btn:Click()
  check(ns.Watch.Has(ns.db.watchlist, 14047) and ns.db.watchHist[14047] ~= nil, "watchlist: one click does not delete")
  check(btn:GetText():find("Sure?", 1, true), "watchlist: the button asks Sure?: " .. tostring(btn:GetText()))
  btn:Click()
  check(not ns.Watch.Has(ns.db.watchlist, 14047) and ns.db.watchHist[14047] == nil, "watchlist: the second click stops watching and drops its prices")
end

-- An empty shopping list says how to fill it, in the box.
do
  local ns = run({})
  ns.MainWindow.Open("shopping"); ns.ListWindow.Refresh()
  local lw = _G.MerchantsEyeList
  check(lw.empty:IsShown() and lw.empty._text:find("Add to list", 1, true), "empty list: says how to fill it")
  ns.Lists.Add(ns.db.lists, nil, { { id = 2589, buy = 5 } }, 1)
  ns.ListWindow.Refresh()
  check(not lw.empty:IsShown(), "list with something on it: no empty text")
end

print(string.format("%d checks, %d failed", checks, failed))
if failed > 0 then os.exit(1) end
print("module test passed")
