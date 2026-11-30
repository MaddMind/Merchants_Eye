-- Bootstrap: saved settings, auto-open with the auction house, slash commands. Loaded last.
local addonName, ns = ...
ns.name = addonName
ns.title = "Merchant's Hand"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(addonName, "Version") or "dev"

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff6fb7d4" .. ns.title .. "|r: " .. tostring(msg))
end

ns.On("ADDON_LOADED", function(_, loaded)
  if loaded ~= addonName then return end
  MerchantsHandDB = ns.Config.Load(MerchantsHandDB)
  ns.db = MerchantsHandDB
end)

ns.On("AUCTION_HOUSE_SHOW", function()
  if ns.db.settings.post.autoOpen then ns.Window.Show() end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() ns.Window.Hide() end)

-- MerchantsHandAPI: what other addons (Merchant's Eye) may ask Hand. Version 1.
MerchantsHandAPI = {
  VERSION = 1,
  GetVersion = function() return ns.version end,
  -- Opens the Search tab and runs an exact search for each item, { {id, qty, name?} }, with qty
  -- filled in to buy. The auction house must be open. Returns true, or false and why.
  SearchItems = function(items)
    if not ns.db then return false, "Merchant's Hand is still loading" end
    return ns.SearchPanel.RunItems(items)
  end,
  -- Your listed quantity and lowest price for an item, from the last search this session.
  GetListed = function(itemID)
    local r = ns.Search.results[itemID]
    if r then return r.ownQty, r.ownLowest end
  end,
}

local function status()
  local p, s = ns.Print, ns.db.settings.post
  p("version " .. tostring(ns.version))
  p("Merchant's Eye: " .. (ns.Eye.Available() and "connected" or "not installed (live listings only)"))
  p(string.format("undercut %s, duration %s, AH cut %d%%, opens with the AH: %s", ns.Currency.Format(s.undercut),
    ns.Config.DURATIONS[s.duration] or "?", math.floor((ns.Eye.CutBps() or s.cutBps) / 100), s.autoOpen and "yes" or "no"))
  local errs = ns.Errors()
  p(#errs == 0 and "no errors" or (#errs .. " errors: " .. errs[#errs]))
end

SLASH_MERCHANTSHAND1 = "/mhand"
SLASH_MERCHANTSHAND2 = "/merchantshand"
SlashCmdList.MERCHANTSHAND = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  local s = ns.db.settings.post
  if msg == "" then
    ns.Window.Toggle()
  elseif msg == "post" then
    ns.Window.Toggle("post")
  elseif msg == "search" then
    ns.Window.Toggle("search")
  elseif msg == "settings" or msg == "options" or msg == "config" then
    ns.SettingsPanel.Open()
  elseif msg == "auctions" then
    ns.Window.Toggle("auctions")
  elseif msg == "watch on" or msg == "watch off" or msg == "watch quiet" then
    local w = ns.db.settings.watch
    w.onOpen = msg ~= "watch off"
    w.quiet = msg == "watch quiet"
    ns.Print("check your auctions when the AH opens: " .. (w.onOpen and (w.quiet and "yes, only say when undercut" or "yes") or "no"))
  elseif msg == "status" then
    status()
  elseif msg:match("^undercut") then
    local v = ns.Currency.Parse(msg:match("^undercut%s+(.+)$"))
    if v then s.undercut = v; ns.Print("undercut set to " .. ns.Currency.Format(v)) else ns.Print("usage: /mhand undercut 1c (or 1s, 0)") end
  elseif msg:match("^duration") then
    local h = tonumber(msg:match("(%d+)"))
    local d = ({ [12] = 1, [24] = 2, [48] = 3 })[h or 0]
    if d then s.duration = d; ns.Print("duration set to " .. h .. "h") else ns.Print("usage: /mhand duration 12|24|48") end
  elseif msg == "auto on" or msg == "auto off" then
    s.autoOpen = msg == "auto on"
    ns.Print("opens with the auction house: " .. (s.autoOpen and "yes" or "no"))
  else
    ns.Print("/mhand  window  |  /mhand search  |  /mhand post  |  /mhand settings  |  /mhand status  |  /mhand undercut 1c  |  /mhand duration 12|24|48  |  /mhand auto on|off  |  /mhand auctions  |  /mhand watch on|off|quiet")
  end
end
