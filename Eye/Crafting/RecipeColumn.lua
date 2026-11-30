-- Numeric profit beside each recipe in the profession window's recipe list.
--
-- Rows are recycled by Blizzard's ScrollBox, so nothing is created per recipe: each row frame
-- gets one font string the first time it is shown, and every (re)initialisation rewrites it.
-- The recipe name is narrowed only as far as needed to keep clear of the column.
local _, ns = ...
local On = ns.Modules.On("crafting")
local Column = {}
ns.RecipeColumn = Column

local EDGE = 4         -- gap to the row's right edge
local GAP = 6          -- gap between the name (or count) and the column
local RESULT_SECONDS = 30

local results = {}     -- recipeID -> { at, res }
local hooked = false

local function settings() return ns.db.settings end

-- Why the column is not shown, or nil when it is.
function Column.Blocked()
  if settings().profit.listMode == "hidden" and not settings().profit.showPace then return "hidden in settings" end
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  if loaded and loaded("AHledger_UIPlus") then return "AHledger UI-Plus decorates the same rows" end
  return nil
end

-- Extra room left at the right edge for AHledger's own recipe dot while AHledger draws it.
local function ahledgerGap()
  local ahl = ns.Sources.Get("ahledger")
  if ahl and ns.Sources.IsAvailable("ahledger") and not ahl.Extra.IsScannerOnly() then
    return settings().compatibility.ahledgerDotWidth or 30
  end
  return 0
end

function Column.Evaluate(recipeID, now)
  local cached = results[recipeID]
  if cached and now - cached.at < RESULT_SECONDS then return cached.res end
  local s = settings().profit
  local model = ns.Professions.Model(recipeID)
  local res = ns.Crafting.Evaluate(model, ns.Market.CraftPrices(now, s.saleBasis, ns.Vendor.Price), { feeBps = s.feeBps })
  results[recipeID] = { at = now, res = res }
  return res
end

local function fitLabel(frame, columnLeftInset)
  local label = frame.Label
  if not (label and label.GetLeft and frame.GetLeft) then return end
  local rowLeft, labelLeft, rowWidth = frame:GetLeft(), label:GetLeft(), frame:GetWidth()
  if not (rowLeft and labelLeft and rowWidth) then return end
  local countWidth = 0
  if frame.Count and frame.Count:IsShown() then countWidth = (frame.Count:GetStringWidth() or 0) + 4 end
  local available = rowWidth - columnLeftInset - GAP - (labelLeft - rowLeft) - countWidth
  if available > 20 and (label:GetWidth() or 0) > available then
    label:SetWidth(available)
    if label.SetWordWrap then label:SetWordWrap(false) end
  end
end

-- Column slots per mode, right to left: each is { width, mode to format with }.
-- "both" is two aligned columns (money, then percent) so neither is ever cut off.
local SLOTS = {
  percent = { { 44, "percent" } },
  margin = { { 44, "margin" } },
  money = { { 70, "money" } },
  both = { { 44, "percent" }, { 70, "money" } },
  pace = { { 46, "pace" } },
  dot = { { 14, "dot" } },
}
-- Compact layout (profit.compactList): short money and narrower slots, so names keep their room.
local COMPACT = {
  percent = { { 36, "percent" } },
  margin = { { 36, "margin" } },
  money = { { 40, "money" } },
  both = { { 36, "percent" }, { 40, "money" } },
  pace = { { 34, "pace" } },
  dot = { { 12, "dot" } },
}
local SLOT_GAP = 6

local function slot(frame, i)
  frame.MerchantsEyeSlots = frame.MerchantsEyeSlots or {}
  local fs = frame.MerchantsEyeSlots[i]
  if not fs then
    fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH("RIGHT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    frame.MerchantsEyeSlots[i] = fs
  end
  return fs
end

local function hideSlots(frame, from)
  for i, fs in ipairs(frame.MerchantsEyeSlots or {}) do
    if i >= from then fs:Hide() end
  end
end

function Column.Decorate(frame, node)
  local recipeID = ns.Professions.RowRecipeID(node)
  local mode = settings().profit.listMode
  local compact = settings().profit.compactList
  local slots = (compact and COMPACT or SLOTS)[mode]
  local paceWidth = compact and 34 or 46
  local gap = compact and 4 or SLOT_GAP
  -- Sales pace as its own extra column (/meye pace on), left of whatever the mode shows.
  if slots and settings().profit.showPace and mode ~= "pace" then
    local withPace = {}
    for i, d in ipairs(slots) do withPace[i] = d end
    withPace[#withPace + 1] = { paceWidth, "pace" }
    slots = withPace
  end
  if mode == "hidden" and settings().profit.showPace then slots = { { paceWidth, "pace" } } end
  if not recipeID or not slots or Column.Blocked() then
    hideSlots(frame, 1)
    return
  end
  local res = Column.Evaluate(recipeID, time())
  local right = EDGE + ahledgerGap()
  for i, def in ipairs(slots) do
    local fs = slot(frame, i)
    local text, tone = ns.RowFormat.Text(res, def[2], compact)
    local c = ns.RowFormat.COLORS[tone]
    fs:SetText(text)
    fs:SetTextColor(c[1], c[2], c[3])
    -- Never cut a number: a rare value wider than its slot widens that row's slot.
    local width = math.max(def[1], math.ceil((fs:GetStringWidth() or 0) + 2))
    fs:SetWidth(width)
    fs:ClearAllPoints()
    fs:SetPoint("RIGHT", frame, "RIGHT", -right, 0)
    fs:Show()
    right = right + width + gap
  end
  hideSlots(frame, #slots + 1)
  fitLabel(frame, right - gap)
end

-- Extra lines in the row's own tooltip: the numbers behind the column.
function Column.TooltipLines(frame)
  if not (GameTooltip and GameTooltip:IsOwned(frame)) or Column.Blocked() then return end
  local recipeID = ns.Professions.RowRecipeID(frame.GetElementData and frame:GetElementData() or frame.node)
  if not recipeID then return end
  local res = Column.Evaluate(recipeID, time())
  local C = ns.Currency
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(ns.title)
  if res.status == "unsupported" then
    GameTooltip:AddLine("Profit unknown: " .. tostring(res.reason), 0.6, 0.6, 0.6)
  elseif res.status ~= "ok" then
    GameTooltip:AddDoubleLine("Materials", C.Format(res.materialCost or res.partialMaterialCost), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(res.status == "no_sale_price" and "No sale price for the result" or "Some materials have no price", 0.6, 0.6, 0.6)
  else
    GameTooltip:AddDoubleLine("Materials", C.Format(res.materialCost), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Expected sale" .. (res.outputQty > 1 and (" x" .. res.outputQty) or ""), C.Format(res.revenue), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("AH fee", "-" .. C.Format(res.fee), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Net profit", C.Format(res.netProfit), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Return / margin", C.Percent(res.roi) .. " / " .. C.Percent(res.margin), 1, 1, 1, 1, 1, 1)
    if res.estimated then GameTooltip:AddLine("~ some materials priced at median, not a listing", 0.6, 0.6, 0.6) end
    if res.variableYield then GameTooltip:AddLine("Variable yield: costed at the guaranteed amount", 0.6, 0.6, 0.6) end
  end
  for _, line in ipairs(ns.Sources.Credits(settings().sources)) do GameTooltip:AddLine(line, 0.5, 0.5, 0.5) end
  GameTooltip:Show()
end

function Column.Refresh(clearResults)
  if clearResults then results = {} end
  local box = ns.Professions.RecipeScrollBox()
  if box and box.ForEachFrame then
    box:ForEachFrame(function(frame, node) pcall(Column.Decorate, frame, node) end)
  end
end

local function hook()
  if hooked or not ProfessionsFrame then return end
  local box = ns.Professions.RecipeScrollBox()
  if not box then return end
  hooked = true
  -- Every row (re)initialisation, including recycled rows while scrolling.
  if ScrollBoxListMixin and ScrollBoxListMixin.Event and box.RegisterCallback then
    box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, frame, node)
      local ok, err = pcall(Column.Decorate, frame, node)
      if not ok then ns.Diagnostics.Record("recipe row", err) end
    end, Column)
  end
  if ProfessionsRecipeListRecipeMixin and ProfessionsRecipeListRecipeMixin.OnEnter then
    hooksecurefunc(ProfessionsRecipeListRecipeMixin, "OnEnter", function(frame) pcall(Column.TooltipLines, frame) end)
  end
  Column.Refresh()
end
Column.Hook = hook

On("ADDON_LOADED", function(_, name) if name == "Blizzard_Professions" then hook() end end)
On("PLAYER_LOGIN", hook)
On("TRADE_SKILL_SHOW", function() hook(); Column.Refresh() end)
On("TRADE_SKILL_LIST_UPDATE", function() Column.Refresh() end)
On("MERCHANT_CLOSED", function() Column.Refresh(true) end)

return Column
