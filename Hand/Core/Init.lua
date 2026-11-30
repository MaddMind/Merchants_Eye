-- Merchant's Hand inside Merchant's Eye: chat output, error log, slash commands and opening with
-- the auction house. Hand's saved data is MerchantsEyeDB.hand (ns.hand), set up by Core/Init.lua.
-- Hand's parts are the modules buy (Search & Buy), sell (Sell) and auctions (My Auctions);
-- "hand" runs while any of them does. Loaded after Hand's other files, before Core/Init.lua.
local _, ns = ...
local On = ns.Modules.On("hand")
ns.handTitle = "Merchant's Hand"

function ns.HandPrint(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff6fb7d4" .. ns.handTitle .. "|r: " .. tostring(msg))
end

-- One error log for the whole addon (/meye status and /mhand status read the same list).
function ns.RecordError(where, err) ns.Diagnostics.Record(where, err) end
function ns.Errors() return ns.Diagnostics.Errors() end

On("AUCTION_HOUSE_SHOW", function()
  if ns.hand.settings.post.autoOpen then ns.Window.Show() end
end)
On("AUCTION_HOUSE_CLOSED", function() ns.Window.Hide() end)

-- What Merchant's Eye's shopping list asks Hand: an exact search for each item, { {id, qty, name?} },
-- with qty filled in to buy, in the Search & Buy tab. Returns true, or false and why.
ns.Hand = {}
function ns.Hand.SearchItems(items)
  if not ns.Modules.IsOn("buy") then return false, ns.Modules.OffMessage("buy") end
  return ns.SearchPanel.RunItems(items)
end

local function status()
  local p, s = ns.HandPrint, ns.hand.settings.post
  p("version " .. tostring(ns.version))
  p("parts: " .. ns.Modules.Status("Hand"))
  if ns.Modules.Blocked() then p("off this session: " .. ns.Modules.Blocked()) end
  p(string.format("undercut %s, duration %s, AH cut %d%%, opens with the AH: %s", ns.Currency.Format(s.undercut),
    ns.HandConfig.DURATIONS[s.duration] or "?", math.floor((ns.Eye.CutBps() or s.cutBps) / 100), s.autoOpen and "yes" or "no"))
  local errs = ns.Errors()
  p(#errs == 0 and "no errors" or (#errs .. " errors: " .. errs[#errs]))
end

SLASH_MERCHANTSHAND1 = "/mhand"
SLASH_MERCHANTSHAND2 = "/merchantshand"
-- The part each command needs; a switched-off part's commands say so instead.
local NEEDS = { search = "buy", post = "sell", auctions = "auctions", ["watch on"] = "auctions",
  ["watch off"] = "auctions", ["watch quiet"] = "auctions" }

SlashCmdList.MERCHANTSHAND = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if ns.Modules.Blocked() and msg ~= "status" then return ns.HandPrint(ns.Modules.Blocked()) end
  local need = NEEDS[msg]
  if need and ns.Modules.Guard(need) then return end
  if msg == "" and not ns.Modules.IsOn("hand") then return ns.Modules.Guard("buy") end
  local s = ns.hand.settings.post
  if msg == "" then
    ns.Window.Toggle()
  elseif msg == "post" then
    ns.Window.Toggle("post")
  elseif msg == "search" then
    ns.Window.Toggle("search")
  elseif msg == "settings" or msg == "options" or msg == "config" then
    ns.HandSettings.Open()
  elseif msg == "auctions" then
    ns.Window.Toggle("auctions")
  elseif msg == "watch on" or msg == "watch off" or msg == "watch quiet" then
    local w = ns.hand.settings.watch
    w.onOpen = msg ~= "watch off"
    w.quiet = msg == "watch quiet"
    ns.HandPrint("check your auctions when the AH opens: " .. (w.onOpen and (w.quiet and "yes, only say when undercut" or "yes") or "no"))
  elseif msg == "status" then
    status()
  elseif msg:match("^undercut") then
    local v = ns.Currency.Parse(msg:match("^undercut%s+(.+)$"))
    if v then s.undercut = v; ns.HandPrint("undercut set to " .. ns.Currency.Format(v)) else ns.HandPrint("usage: /mhand undercut 1c (or 1s, 0)") end
  elseif msg:match("^duration") then
    local h = tonumber(msg:match("(%d+)"))
    local d = ({ [12] = 1, [24] = 2, [48] = 3 })[h or 0]
    if d then s.duration = d; ns.HandPrint("duration set to " .. h .. "h") else ns.HandPrint("usage: /mhand duration 12|24|48") end
  elseif msg == "auto on" or msg == "auto off" then
    s.autoOpen = msg == "auto on"
    ns.HandPrint("opens with the auction house: " .. (s.autoOpen and "yes" or "no"))
  else
    ns.HandPrint("/mhand  window  |  /mhand search  |  /mhand post  |  /mhand settings  |  /mhand status  |  /mhand undercut 1c  |  /mhand duration 12|24|48  |  /mhand auto on|off  |  /mhand auctions  |  /mhand watch on|off|quiet")
  end
end
