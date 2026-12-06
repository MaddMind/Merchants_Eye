-- Modules: the parts of the addon that can be switched off in settings. A switched-off module's
-- files still load (WoW reads every file in the .toc), but nothing in it runs: its event
-- handlers are never registered, so it adds no hooks, frames, tooltip lines or AH queries.
-- Switches are read once, when the saved settings load, and take effect after /reload, because
-- the game cannot take back a tooltip or function hook once it has been added.
--
-- A module's files get their own event function: local On = ns.Modules.On("ledger").
-- Core files keep ns.On, which always runs.
local _, ns = ...
local Modules = { LIST = {}, byId = {} }
ns.Modules = Modules

local active -- id -> true, fixed for the session once Start has run; nil before

-- Registers a module. def: { id, label, desc, area ("Eye" or "Hand"), slash = { words } }
function Modules.Register(def)
  if Modules.byId[def.id] then return Modules.byId[def.id] end
  Modules.LIST[#Modules.LIST + 1] = def
  Modules.byId[def.id] = def
  return def
end

Modules.Register({ id = "tooltip", area = "Eye", label = "Item tooltips",
  desc = "AH price, trend, sales pace and disenchant value on item tooltips" })
Modules.Register({ id = "crafting", area = "Eye", label = "Profession window",
  desc = "Profit column in the recipe list, recipe panel, craft or buy" })
Modules.Register({ id = "vendor", area = "Eye", label = "Vendor flips and restock",
  desc = "Profit markers at merchants, the Vendor Flips tab and the restock list" })
Modules.Register({ id = "ledger", area = "Eye", label = "Ledger",
  desc = "Records what you buy and sell; profit report and gold history" })
Modules.Register({ id = "bags", area = "Eye", label = "Bags and inventory",
  desc = "Bag appraisal, account-wide inventory, Waylaid crates" })
Modules.Register({ id = "shopping", area = "Eye", label = "Shopping list",
  desc = "Materials for listed recipes, live AH prices and buying" })
Modules.Register({ id = "watch", area = "Eye", label = "Watchlist",
  desc = "Price and stock of chosen items at each scan, and the weekdays they sell most" })
Modules.Register({ id = "professions", area = "Eye", label = "Professions",
  desc = "Each character's professions, recipes and trainers, and a skill-up plan priced from the AH" })
Modules.Register({ id = "buy", area = "Hand", label = "Hand: Search & Buy",
  desc = "Merchant's Hand's auction house search, filters and buying, and the shopping list's Buy buttons" })
Modules.Register({ id = "sell", area = "Hand", label = "Hand: Sell",
  desc = "Posting with suggested prices, floors from your cost, cancel to repost" })
Modules.Register({ id = "auctions", area = "Hand", label = "Hand: My Auctions",
  desc = "Your auctions, cancelling, and the undercut check when the AH opens" })

-- Groups: not switches of their own. "hand" (Hand's window, search and settings) runs while any of
-- Hand's parts does.
local GROUPS = { hand = { "buy", "sell", "auctions" } }

-- The saved switch: what the next /reload will run. Unknown or unset = on.
function Modules.Wanted(id)
  local s = ns.db and ns.db.settings and ns.db.settings.modules
  return not (type(s) == "table" and s[id] == false)
end

-- Whether a module runs this session. Core (id nil) always does.
function Modules.IsOn(id)
  if id == nil then return true end
  if GROUPS[id] then
    for _, m in ipairs(GROUPS[id]) do if Modules.IsOn(m) then return true end end
    return false
  end
  return active ~= nil and active[id] == true
end

-- Stops an area's modules for this session (the old Merchant's Hand addon is still installed).
-- Called before Start it keeps them from ever starting; called later (the old addon loaded after
-- this one) their handlers stop running from the next event, though a hook already added stays.
-- reason is shown by /meye status and /mhand.
local blocked
function Modules.Block(area, reason)
  blocked = reason
  if not active then return end
  for _, def in ipairs(Modules.LIST) do
    if def.area == area then active[def.id] = nil end
  end
end
function Modules.Blocked() return blocked end

-- Saves a switch. Returns true when a /reload is needed for it to take effect.
function Modules.Set(id, on)
  if not Modules.byId[id] then return false end
  ns.db.settings.modules[id] = on and true or false
  return Modules.IsOn(id) ~= (on and true or false)
end

-- Any switch that differs from what is running.
function Modules.ReloadPending()
  if not active then return false end
  for _, def in ipairs(Modules.LIST) do
    if Modules.Wanted(def.id) ~= Modules.IsOn(def.id) and not (blocked and def.area == "Hand") then return true end
  end
  return false
end

-- Fixes the switches for this session and registers the running modules' events. Called once,
-- when the saved settings have loaded.
function Modules.Start()
  if active then return end
  active = {}
  for _, def in ipairs(Modules.LIST) do
    if Modules.Wanted(def.id) then active[def.id] = true end
  end
  if blocked then Modules.Block("Hand", blocked) end
  ns.Events.Activate(Modules.IsOn)
end

-- The logged-in character's realm and faction set (Core/Faction.lua) goes in place first thing at
-- login, before any module records into it (the ledger's gold reading, for one). ADDON_LOADED
-- already does this when the faction is known by then. Registered here, the first file after
-- Events.lua, because handlers for one event run in file-load order.
ns.On("PLAYER_LOGIN", function()
  if ns.db and ns.Faction.Use(ns.db, ns.Faction.CurrentKey()) then ns.Config.Load(ns.db) end
end)

-- The event function for one module's files: On(event, fn).
function Modules.On(id)
  return function(event, fn) ns.Events.Add(event, fn, id) end
end

-- The chat line for a command whose module is switched off.
function Modules.OffMessage(id)
  local def = Modules.byId[id]
  return (def and def.label or id) .. " is switched off. Turn it on with /meye modules on " .. id .. " (then /reload)."
end

-- Prints the off message and returns true when the module is off; for slash commands.
-- printer: whose chat prefix to use (default Eye's ns.Print; /mhand passes ns.HandPrint, so the
-- message looks the same as when Hand's window refuses a tab).
function Modules.Guard(id, printer)
  if Modules.IsOn(id) then return false end
  local say = printer or ns.Print
  say(Modules.OffMessage(id))
  return true
end

function Modules.Status(area)
  local parts = {}
  for _, def in ipairs(Modules.LIST) do
    if not area or def.area == area then
      local on, want = Modules.IsOn(def.id), Modules.Wanted(def.id)
      local note = ""
      if on ~= want then note = blocked and def.area == "Hand" and " (blocked)" or (" (" .. (want and "on" or "off") .. " after /reload)") end
      parts[#parts + 1] = def.id .. " " .. (on and "on" or "off") .. note
    end
  end
  return table.concat(parts, ", ")
end

return Modules
