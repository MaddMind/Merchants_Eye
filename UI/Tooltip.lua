-- Item tooltips: appends Merchant's Eye's market lines to item tooltips through the game's
-- TooltipDataProcessor (Forever builds item tooltips with it), after other addons' lines.
-- Hold Shift for more and Alt for price history (both configurable). It stays out of the way of
-- other displays: nothing on Waylaid crates (auxForever prices their bundles) unless switched on,
-- and nothing while AHledger's own tooltip block is on, so the same prices never show twice.
local _, ns = ...
local Tip = {}
ns.Tooltip = Tip

local function S() return ns.db and ns.db.settings.tooltip end

local KEY_LABEL = { shift = "Shift", alt = "Alt", ctrl = "Ctrl" }

local function keys()
  return { shift = IsShiftKeyDown and IsShiftKeyDown(), alt = IsAltKeyDown and IsAltKeyDown(), ctrl = IsControlKeyDown and IsControlKeyDown() }
end

local function lineTexts(data)
  local out = {}
  for _, l in ipairs(data and data.lines or {}) do out[#out + 1] = l.leftText end
  return out
end

local function sourceLabel(q)
  if not q or q.source == "ahledger" or not q.source then return nil end
  local src = ns.Sources.Get(q.source)
  return src and src.label or q.source
end

-- Whether this item gets our lines, and why not. Exposed for /meye status and tests.
function Tip.Wanted(itemID, data)
  local s = S()
  if not (s and s.enabled) then return false, "off" end
  if not itemID then return false, "no item" end
  local ahl = ns.Sources.Get("ahledger")
  if s.hideWhenAHledgerTooltip ~= false and ahl and ns.Sources.IsAvailable("ahledger") and ahl.Extra.IsTooltipOn() then
    return false, "AHledger's own tooltip is on"
  end
  if not s.categories.crate and ns.TooltipLines.IsCrate(lineTexts(data)) then return false, "Waylaid crate" end
  local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID))
  local cat = ns.TooltipLines.Category(classID)
  if s.categories[cat] == false then return false, cat .. " items are off" end
  return true
end

function Tip.Add(tooltip, itemID, data)
  local ok, why = Tip.Wanted(itemID, data)
  if not ok then return why end
  local s = S()
  local now = time()
  local q = ns.Market.Quote(itemID, now)
  local level = ns.TooltipLines.Level(keys(), s.detailKey, s.historyKey)
  local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(itemID))
  local owned = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID, true) or nil
  local credits = ns.Sources.Credits(ns.db.settings.sources)
  local lines = ns.TooltipLines.Build(q, {
    level = level, lines = s.lines, now = now, owned = owned, vendorSell = sell,
    sourceLabel = sourceLabel(q),
    hints = s.hints and { detail = KEY_LABEL[s.detailKey], history = KEY_LABEL[s.historyKey] } or nil,
    credit = q and credits[1] or nil,
    money = function(c) return ns.Currency.Coins(c, { compact = 100 }) end,
  })
  tooltip:AddLine(" ")
  for _, l in ipairs(lines) do
    if l.right then
      tooltip:AddDoubleLine(l.left, l.right, l.r or 1, l.g or 1, l.b or 1, l.rr or 1, l.rg or 1, l.rb or 1)
    else
      tooltip:AddLine(l.left, l.r or 1, l.g or 1, l.b or 1)
    end
  end
  return "shown"
end

local function onItem(tooltip, data)
  -- Only the game's own item tooltips (GameTooltip, ItemRefTooltip, shopping tooltips).
  if not (tooltip and tooltip.AddDoubleLine) then return end
  if tooltip.IsForbidden and tooltip:IsForbidden() then return end
  local itemID = data and data.id
  if not itemID and tooltip.GetItem then
    local _, link = tooltip:GetItem()
    itemID = link and tonumber(link:match("item:(%d+)"))
  end
  local ok, err = pcall(Tip.Add, tooltip, itemID, data)
  if not ok then ns.Diagnostics.Record("tooltip", err) end
end

local hooked = false
function Tip.Hook()
  if hooked or not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
  hooked = true
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
end

ns.On("PLAYER_LOGIN", Tip.Hook)
-- Pressing or letting go of Shift/Alt redraws an item tooltip that is showing.
ns.On("MODIFIER_STATE_CHANGED", function()
  if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetItem and GameTooltip:GetItem() and GameTooltip.RefreshData then
    pcall(GameTooltip.RefreshData, GameTooltip)
  end
end)

return Tip
