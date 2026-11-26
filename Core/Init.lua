-- Bootstrap: saved variables, events, slash commands. Loaded last.
local addonName, ns = ...
ns.name = addonName
ns.title = "Merchant's Eye"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(addonName, "Version") or "dev"

local frame = CreateFrame("Frame")
local handlers = {}

-- ns.On("EVENT", fn): one frame, one registration per event, many handlers.
function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, event, ...)
    if not ok then ns.Diagnostics.Record(event, err) end
  end
end)

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffd4a017" .. ns.title .. "|r: " .. tostring(msg))
end

ns.On("ADDON_LOADED", function(_, loaded)
  if loaded ~= addonName then return end
  MerchantsEyeDB = ns.Config.Load(MerchantsEyeDB)
  ns.db = MerchantsEyeDB
end)

ns.On("PLAYER_LOGIN", function()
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
  if msg == "" or msg == "status" then
    ns.Diagnostics.Status()
  elseif msg:match("^price ") then
    local id = tonumber(msg:match("item:(%d+)") or msg:match("^price%s+(%d+)"))
    ns.Diagnostics.Price(id)
  else
    ns.Print("/meye status  |  /meye price <item id or link>")
  end
end
