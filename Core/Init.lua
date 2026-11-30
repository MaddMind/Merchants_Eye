-- Bootstrap: saved variables, events, slash commands. Loaded last.
local addonName, ns = ...
ns.name = addonName
ns.title = "Merchant's Eye"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(addonName, "Version") or "dev"

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffd4a017" .. ns.title .. "|r: " .. tostring(msg))
end

ns.On("ADDON_LOADED", function(_, loaded)
  if loaded ~= addonName then return end
  MerchantsEyeDB = ns.Config.Load(MerchantsEyeDB)
  ns.db = MerchantsEyeDB
  -- This realm and faction's ledger, gold log and version prices (the faction is usually known by now).
  if ns.Faction.Use(ns.db, ns.Faction.CurrentKey()) then ns.Config.Load(ns.db) end
end)

ns.On("PLAYER_LOGIN", function()
  if ns.Faction.Use(ns.db, ns.Faction.CurrentKey()) then ns.Config.Load(ns.db) end
  ns.Market.Invalidate()
  local ahl = ns.Sources.Get("ahledger")
  if ns.db.settings.compatibility.askScannerOnly and ahl and ns.Sources.IsAvailable("ahledger") then
    -- AHledger shows its own dialog and remembers the answer; "declined" is never asked again.
    ahl.Extra.RequestScannerOnly(addonName, function() end)
  end
end)

SLASH_MERCHANTSEYE1 = "/meye"
SLASH_MERCHANTSEYE2 = "/merchantseye"
SlashCmdList.MERCHANTSEYE = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "" or msg == "settings" or msg == "options" or msg == "config" then
    ns.SettingsPanel.Open()
  elseif msg == "status" then
    ns.Diagnostics.Status()
  elseif msg:match("^price ") then
    local id = tonumber(msg:match("item:(%d+)") or msg:match("^price%s+(%d+)"))
    ns.Diagnostics.Price(id)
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
  elseif msg == "restock" then
    ns.RestockWindow.Toggle()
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
    ns.Print("/meye (settings)  |  /meye open  |  /meye list  |  /meye ledger  |  /meye bags  |  /meye inventory  |  /meye restock  |  /meye tooltip  |  /meye status  |  /meye price <item id or link>  |  /meye pace on|off  |  /meye offset <px>  |  /meye mode <" .. table.concat(ns.RowFormat.MODES, "|") .. ">")
  end
end
