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
local function run(off)
  local M = prelude()
  local targets = hookTargets()
  local before = {}
  for k, get in pairs(targets) do before[k] = get() end
  local tipHooks = 0
  TooltipDataProcessor = { AddTooltipPostCall = function() tipHooks = tipHooks + 1 end,
    AddTooltipPreCall = function() end, AddLinePostCall = function() end }
  local modules = {}
  for _, id in ipairs(off) do modules[id] = false end
  MerchantsEyeDB = { settings = { modules = modules } }
  MerchantsEyeAPI = nil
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
  return ns, ran, hooked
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
  check(#dup == 0, "names on ns set by two files: " .. table.concat(dup, ", "))
  for _, def in ipairs(ns.Modules.LIST) do
    local dir = def.id:sub(1, 1):upper() .. def.id:sub(2)
    check(io.open("Eye/" .. dir .. "/" .. ({ tooltip = "Tooltip", crafting = "RecipeColumn", vendor = "VendorMarkers",
      ledger = "Ledger", bags = "Appraisal", shopping = "Lists" })[def.id] .. ".lua") ~= nil, "module " .. def.id .. " has its folder Eye/" .. dir)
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

local COMMANDS = { tooltip = "tooltip", crafting = "pace on", vendor = "restock", ledger = "ledger", bags = "bags", shopping = "list" }
local TAB = { vendor = "restock", ledger = "ledger", bags = "bags", shopping = "shopping" }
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
  SlashCmdList.MERCHANTSEYE(COMMANDS[id])
  check(chat[1] and chat[1]:find("switched off", 1, true), where .. "/meye " .. COMMANDS[id] .. " says so: " .. tostring(chat[1]))
  if TAB[id] then
    check(ns.MainWindow.Open(TAB[id]) == nil, where .. "its tab does not open")
    ns.MainWindow.Open()
    check(ns.MainWindow.Active() ~= TAB[id], where .. "the window opens on another tab")
    ns.MainWindow.Hide()
  end
  check(#ns.Diagnostics.Errors() == 0, where .. "no errors after commands: " .. tostring(ns.Diagnostics.Errors()[1]))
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

print(string.format("%d checks, %d failed", checks, failed))
if failed > 0 then os.exit(1) end
print("module test passed")
