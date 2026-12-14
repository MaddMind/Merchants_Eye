-- Bootstrap: saved variables, events, slash commands. Loaded last.
local addonName, ns = ...
ns.name = addonName
ns.title = "Merchant's Eye"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(addonName, "Version") or "dev"
-- A git checkout (not a packaged release) still has the packager's placeholder.
if ns.version:find("@", 1, true) then ns.version = "dev" end

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffd4a017" .. ns.title .. "|r: " .. tostring(msg))
end

ns.On("ADDON_LOADED", function(_, loaded)
  if loaded ~= addonName then return end
  MerchantsEyeDB = ns.Config.Load(MerchantsEyeDB)
  ns.db = MerchantsEyeDB
  -- Every window is built in the saved theme (Core/UI/Widgets.lua), so it is set before any is.
  ns.Widgets.UseTheme(ns.db.settings.appearance.theme)
  -- This realm and faction's ledger, gold log and version prices (the faction is usually known by now).
  if ns.Faction.Use(ns.db, ns.Faction.CurrentKey()) then ns.Config.Load(ns.db) end
  -- Version prices keep suffix names once, not a full name per entry (older entries are slimmed here).
  ns.Versions.Use(ns.db.suffixNames, function(id) return ns.Items.Name(id) end)
  local saved = function(id) return ns.db.names[id] end -- no item data requests at login
  ns.Versions.Compact(ns.db.versions, saved)
  for _, m in pairs(type(ns.db.byMarket) == "table" and ns.db.byMarket or {}) do
    if type(m) == "table" then ns.Versions.Compact(m.versions, saved) end
  end
  -- Older ledgers counted some AH trades twice (Eye/Ledger/Ledger.lua RepairInvoices): fixed once.
  if ns.Ledger and ns.Ledger.RepairInvoices then
    local removed = ns.Ledger.RepairInvoices(ns.db.ledger)
    for _, m in pairs(type(ns.db.byMarket) == "table" and ns.db.byMarket or {}) do
      if type(m) == "table" and type(m.ledger) == "table" and type(m.ledger.entries) == "table" then
        m.ledger.seen = type(m.ledger.seen) == "table" and m.ledger.seen or {}
        removed = removed + ns.Ledger.RepairInvoices(m.ledger)
      end
    end
    if removed > 0 then ns.repairedTrades = removed end
  end
  -- Merchant's Hand's settings and saved searches (Hand/Core/Config.lua).
  ns.db.hand = ns.HandConfig.Load(ns.db.hand)
  ns.hand = ns.db.hand
  ns.CheckOldHand()
  ns.Modules.Start() -- the switched-on modules start listening from here
end)

-- The old Merchant's Hand addon, if it is still installed in full, would open a second Hand
-- window and buy and post on its own. Its retired version (a stub kept only to hand over its saved
-- data) defines nothing. While the full one is loaded, Hand's parts here stay off this session.
local OLD_HAND = "The old Merchant's Hand addon is still installed, so Hand stays off for now. "
  .. "Run its update shortcut once, then restart WoW. Do not delete its folder yet: your Hand settings and "
  .. "saved searches are copied over at the next login."
function ns.CheckOldHand()
  if type(_G.MerchantsHandAPI) == "table" then ns.Modules.Block("Hand", OLD_HAND) end
end
ns.On("ADDON_LOADED", function(_, loaded) if loaded == "MerchantsHand" then ns.CheckOldHand() end end)

-- The realm and faction set was already put in place at login by Core/Modules.lua, before the modules ran.
ns.On("PLAYER_LOGIN", function()
  ns.CheckOldHand()
  if ns.Modules.Blocked() then
    ns.Print(ns.Modules.Blocked())
  elseif type(_G.MerchantsHandDB) == "table" and not ns.hand.imported then
    if ns.HandConfig.Import(ns.hand, _G.MerchantsHandDB) then
      ns.HandPrint("your settings and saved searches were brought over. Merchant's Hand is part of Merchant's Eye now: "
        .. "you can delete the AddOns\\MerchantsHand folder.")
    end
  end
  if ns.repairedTrades then
    ns.Print("removed " .. ns.repairedTrades .. " auction house trade" .. (ns.repairedTrades == 1 and "" or "s")
      .. " the ledger had counted twice.")
    ns.repairedTrades = nil
  end
  ns.Market.Invalidate()
  local ahl = ns.Sources.Get("ahledger")
  if ns.db.settings.compatibility.askScannerOnly and ahl and ns.Sources.IsAvailable("ahledger") then
    -- AHledger shows its own dialog and remembers the answer; "declined" is never asked again.
    ahl.Extra.RequestScannerOnly(addonName, function() end)
  end
end)

SLASH_MERCHANTSEYE1 = "/meye"
SLASH_MERCHANTSEYE2 = "/merchantseye"
-- /meye modules [on|off <id>]
local function modulesCommand(msg)
  local M = ns.Modules
  local v, id = msg:match("^modules%s+(%a+)%s+(%a+)$")
  if v == "on" or v == "off" then
    if not M.byId[id] then
      local ids = {}
      for _, def in ipairs(M.LIST) do ids[#ids + 1] = def.id end
      return ns.Print("no module \"" .. id .. "\"; modules: " .. table.concat(ids, ", "))
    end
    local reload = M.Set(id, v == "on")
    ns.Print(M.byId[id].label .. " switched " .. v .. (reload and ": type /reload to apply" or ""))
    if ns.SettingsPanel and ns.SettingsPanel.Refresh then pcall(ns.SettingsPanel.Refresh) end
    return
  end
  for _, def in ipairs(M.LIST) do
    local on, want = M.IsOn(def.id), M.Wanted(def.id)
    ns.Print(string.format("%s (%s): %s%s", def.label, def.id, on and "on" or "off",
      on ~= want and (", " .. (want and "on" or "off") .. " after /reload") or ""))
  end
  ns.Print("/meye modules on|off <name>")
end

-- The module each command belongs to; a switched-off module's commands say so instead.
local NEEDS = { list = "shopping", shopping = "shopping", ["list reset"] = "shopping",
  ledger = "ledger", ["ledger reset"] = "ledger", bags = "bags", appraise = "bags", crates = "bags",
  inventory = "bags", inv = "bags", restock = "vendor", flips = "vendor", professions = "professions", profs = "professions" }
local function needs(msg)
  if NEEDS[msg] then return NEEDS[msg] end
  if msg:match("^tooltip") then return "tooltip" end
  if msg == "watch" or msg:match("^watch%s") then return "watch" end
  if msg:match("^pace") or msg:match("^offset") or msg:match("^mode") then return "crafting" end
end

SlashCmdList.MERCHANTSEYE = function(msg)
  local raw = (msg or ""):match("^%s*(.-)%s*$")
  msg = raw:lower()
  local need = needs(msg)
  if need and ns.Modules.Guard(need) then return end
  if msg == "crates" and ns.Modules.Guard("shopping") then return end
  if msg == "modules" or msg:match("^modules%s") then
    modulesCommand(msg)
  elseif msg == "" or msg == "settings" or msg == "options" or msg == "config" then
    ns.SettingsPanel.Open()
  elseif msg == "status" then
    ns.Diagnostics.Status()
  elseif msg == "scan" then
    local ok, why = ns.AutoScan.Now("command")
    ns.Print(ok and "scanning the auction house" or ("no scan: " .. why))
  elseif msg:match("^price ") then
    ns.Diagnostics.Price(ns.Items.Parse(raw:match("^%S+%s+(.+)$")))
  elseif msg == "deposits" or msg == "deposit" or msg:match("^deposits? ") then
    local arg = raw:match("^%S+%s+(.+)$")
    local id = arg and ns.Items.Parse((arg:gsub("%s+[xX]?%d+%s*$", ""))) -- an item, then an optional count
    local qty = arg and tonumber(arg:match("%s[xX]?(%d+)%s*$")) or 1
    if arg and not id then ns.Print("item not found: shift-click it in, or use its item ID")
    else for _, l in ipairs(ns.Deposit.Report(id, qty)) do ns.Print(l) end end
  elseif msg == "tieorder" or msg == "ties" then
    ns.Print(ns.Browse and ns.Browse.TieReport and ns.Browse.TieReport() or "Merchant's Hand is off")
  elseif msg == "open" or msg == "window" or msg == "show" then
    ns.MainWindow.Toggle()
  elseif msg == "list" or msg == "shopping" then
    ns.ListWindow.Toggle()
  elseif msg == "ledger" then
    ns.LedgerWindow.Toggle()
  elseif msg == "ledger reset" then
    ns.Ledger.Reset(ns.db.ledger); ns.db.gold = {}
    ns.Print("ledger and gold history cleared")
    if ns.LedgerWindow.IsShown() then ns.LedgerWindow.Refresh() end
  elseif msg == "bags" or msg == "appraise" then
    ns.AppraisalWindow.Toggle()
  elseif msg == "crates" then
    local n = ns.AppraisalWindow.AddCrateFills()
    ns.Print(n > 0 and ("added the cheapest fill for " .. n .. " crate type(s) to the shopping list") or "no crates with a priced bundle in your bags")
  elseif msg == "inventory" or msg == "inv" then
    ns.InventoryWindow.Toggle()
  elseif msg == "watch" then
    ns.WatchWindow.Toggle()
  elseif msg:match("^watch%s") then
    local arg = raw:match("^%S+%s+(.+)$")
    local id = ns.WatchWindow.ParseItem(arg)
    if not id then
      ns.Print("item not found: shift-click it in, or look at it once first")
    else
      local on = ns.Watch.Toggle(ns.db.watchlist, ns.db.watchHist, id)
      ns.Print((on and "watching " or "stopped watching ") .. ns.Items.Label(id))
      if ns.WatchWindow.IsShown() then ns.WatchWindow.Refresh() end
    end
  elseif msg == "nosell" or msg:match("^nosell%s") then
    ns.Unsellable.Command(raw:match("^%S+%s*(.*)$"))
  elseif msg == "restock" then
    ns.RestockWindow.Toggle()
  elseif msg == "flips" then
    ns.FlipsWindow.Toggle()
  elseif msg == "professions" or msg == "profs" then
    ns.ProfessionsWindow.Toggle()
  elseif msg == "list reset" then
    ns.ListWindow.ResetPosition()
    ns.Print("shopping list window will dock beside the auction house again")
  elseif msg:match("^tooltip") then
    local t = ns.db.settings.tooltip
    local a, b = msg:match("^tooltip%s+(%S+)%s*(%S*)")
    local KEYS = { shift = true, alt = true, ctrl = true, always = true, never = true }
    if a == "on" or a == "off" then
      t.enabled = (a == "on")
    elseif a == "hints" and (b == "on" or b == "off") then
      t.hints = (b == "on")
    elseif a == "more" and KEYS[b] then
      t.detailKey = b
    elseif a == "history" and KEYS[b] then
      t.historyKey = b
    elseif a and t.lines[a] ~= nil and (b == "on" or b == "off") then
      t.lines[a] = (b == "on")
    elseif a and t.categories[a] ~= nil and (b == "on" or b == "off") then
      t.categories[a] = (b == "on")
    elseif a then
      ns.Print("tooltip: on|off, hints on|off, more <shift|alt|ctrl|always|never>, history <key>, <line> on|off, <category> on|off")
    end
    local offL, offC = {}, {}
    for _, k in ipairs(ns.TooltipLines.LINES) do if t.lines[k] == false then offL[#offL + 1] = k end end
    for _, k in ipairs({ "reagent", "equipment", "consumable", "other", "crate" }) do if not t.categories[k] then offC[#offC + 1] = k end end
    ns.Print(string.format("tooltip %s; more: %s, history: %s; lines off: %s; categories off: %s",
      t.enabled and "on" or "off", t.detailKey, t.historyKey,
      #offL > 0 and table.concat(offL, ", ") or "none", #offC > 0 and table.concat(offC, ", ") or "none"))
  elseif msg:match("^pace") then
    local v = msg:match("^pace%s+(%a+)")
    if v == "on" or v == "off" then ns.db.settings.profit.showPace = (v == "on") end
    ns.RecipeColumn.Refresh(true)
    ns.Print("sales pace column: " .. (ns.db.settings.profit.showPace and "on" or "off") .. " (/meye pace on|off)")
  elseif msg:match("^disenchant") then
    local v = msg:match("^disenchant%s+(%a+)")
    if v == "auto" or v == "always" then ns.db.settings.disenchant.who = v end
    local who = ns.db.settings.disenchant.who
    ns.Print("disenchanting: " .. (who == "always" and "always shown" or "hidden when none of your characters here has Enchanting")
      .. " (/meye disenchant auto|always)")
  elseif msg:match("^offset") then
    local px = tonumber(msg:match("^offset%s+(-?%d+)"))
    if px then
      ns.db.settings.appearance.panelOffset = math.max(-200, math.min(400, px))
      ns.DetailPanel.Place()
    end
    ns.Print("panel offset: " .. ns.db.settings.appearance.panelOffset .. " px beyond the detected edge (/meye offset <px>)")
  elseif msg:match("^mode") then
    local mode = msg:match("^mode%s+(%a+)")
    local valid = {}
    for _, m in ipairs(ns.RowFormat.MODES) do valid[m] = true end
    if valid[mode] then
      ns.db.settings.profit.listMode = mode
      ns.RecipeColumn.Refresh(true)
      ns.Print("recipe list shows: " .. mode)
    else
      ns.Print("modes: " .. table.concat(ns.RowFormat.MODES, ", "))
    end
  else
    ns.Print("/meye (settings)  |  /meye open  |  /meye list  |  /meye ledger  |  /meye bags  |  /meye inventory  |  /meye restock  |  /meye flips  |  /meye nosell [item]  |  /meye professions  |  /meye watch [item]  |  /meye tooltip  |  /meye modules  |  /mhand (auction house)  |  /meye status  |  /meye price <item id or link>  |  /meye deposits [item] [qty]  |  /meye tieorder  |  /meye pace on|off  |  /meye disenchant auto|always  |  /meye offset <px>  |  /meye mode <" .. table.concat(ns.RowFormat.MODES, "|") .. ">")
  end
end
