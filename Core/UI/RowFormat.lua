-- What the recipe list column shows for one evaluated recipe. Pure: no WoW globals.
local _, ns = ...
local RowFormat = {}
ns.RowFormat = RowFormat

RowFormat.MODES = { "percent", "money", "both", "margin", "pace", "dot", "hidden" }

-- Tone thresholds on return on materials (percent).
RowFormat.GOOD, RowFormat.LOSS, RowFormat.HEAVY = 10, -5, -25

-- Days the listed stock lasts at the estimated daily sales: how long one more would wait in line.
-- nil without a sales estimate or when nothing sells. The one sum behind the tooltip's "clears in",
-- the pace tiers and the recipe lists' Listed column.
function RowFormat.Days(perDay, quantity)
  if not perDay or perDay <= 0 then return nil end
  return (quantity or 0) / perDay
end

-- Pace tiers from days of listed stock at the estimated daily sales.
function RowFormat.PaceTier(pace)
  if not pace or not pace.perDay then return nil end
  if pace.perDay <= 0 then return "none" end
  local days = RowFormat.Days(pace.perDay, pace.quantity)
  if days < 1 then return "fast" end
  if days <= 3 then return "steady" end
  if days <= 14 then return "slow" end
  return "barely"
end

-- "420/d", "1.2k/d", "<1/d", "0/d": units the market sells a day.
function RowFormat.PerDay(perDay)
  if not perDay then return "--" end
  if perDay <= 0 then return "0/d" end
  if perDay < 1 then return "<1/d" end
  if perDay >= 10000 then return string.format("%.0fk/d", perDay / 1000) end
  if perDay >= 1000 then return string.format("%.1fk/d", perDay / 1000) end
  return string.format("%.0f/d", perDay)
end

-- A sales pace as words read it, without odd decimals: "7,100", "450", "12", "2.5", "under 1",
-- "0". Big paces are estimates (a listing gone between scans is counted as sold), so they are
-- rounded: to 100s from 1,000, to 10s from 100. Used for every "sells about N a day".
function RowFormat.Pace(perDay)
  if not perDay then return nil end
  if perDay <= 0 then return "0" end
  if perDay < 1 then return "under 1" end
  if perDay < 10 then return (string.format("%.1f", perDay):gsub("%.0$", "")) end
  local step = perDay >= 1000 and 100 or (perDay >= 100 and 10 or 1)
  local n = math.floor(perDay / step + 0.5) * step
  local s = tostring(n)
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then return s end
  end
end

-- Days of stock in a few letters: "<1d", "3d", "12d", "60d+"; "--" without a sales estimate,
-- "never" when nothing sells.
function RowFormat.DaysShort(perDay, quantity)
  if not perDay then return "--" end
  local days = RowFormat.Days(perDay, quantity)
  if not days then return "never" end
  if days < 1 then return "<1d" end
  if days >= 60 then return "60d+" end
  return string.format("%dd", math.floor(days + 0.5))
end

-- The Listed column: "120 \194\183 3d" (how many are listed, then days of stock at the sales
-- pace), or "--" when the market has no count.
function RowFormat.Supply(perDay, quantity)
  if not quantity then return "--" end
  local n = quantity < 1000 and tostring(quantity) or ns.TooltipLines.Count(quantity)
  return n .. " \194\183 " .. RowFormat.DaysShort(perDay, quantity)
end

local PACE_TONE = { fast = "good", steady = "neutral", slow = "warn", barely = "bad", none = "bad" }

function RowFormat.PaceTone(pace)
  local tier = RowFormat.PaceTier(pace)
  return tier and PACE_TONE[tier] or "missing"
end

function RowFormat.Tone(roi)
  if roi == nil then return "missing" end
  if roi >= RowFormat.GOOD then return "good" end
  if roi > RowFormat.LOSS then return "neutral" end
  if roi > RowFormat.HEAVY then return "warn" end
  return "bad"
end

-- Returns text, tone. tone is one of good, neutral, warn, bad, missing; text "" when hidden.
-- Missing data is "--", an unsupported recipe "?": never shown as 0%.
-- compact: shorter money ("+2.7s") for the narrow columns of the compact layout.
function RowFormat.Text(res, mode, compact)
  if mode == "hidden" then return "", "missing" end
  if not res or res.status == "no_output" then return "", "missing" end
  if res.status == "unsupported" then return "?", "missing" end
  if mode == "pace" then
    local tier = RowFormat.PaceTier(res.pace)
    if not tier then return "--", "missing" end
    return RowFormat.PerDay(res.pace.perDay), PACE_TONE[tier]
  end
  if res.status ~= "ok" then return "--", "missing" end
  local C = ns.Currency
  local tone = RowFormat.Tone(res.roi)
  local mark = res.estimated and "~" or ""
  if mode == "dot" then return "\226\128\162", tone end -- bullet
  if mode == "money" then
    local sign = res.netProfit > 0 and "+" or ""
    if compact then return mark .. sign .. C.Short(res.netProfit), tone end
    return mark .. sign .. C.Format(res.netProfit, { compact = 1 }), tone
  end
  if mode == "margin" then return mark .. C.Percent(res.margin), tone end
  if mode == "both" then
    local sign = res.netProfit > 0 and "+" or ""
    return mark .. sign .. C.Format(res.netProfit, { compact = 1 }) .. " " .. C.Percent(res.roi), tone
  end
  return mark .. C.Percent(res.roi), tone -- percent (default)
end

-- RGB for each tone, chosen to stay readable on dark UI skins.
RowFormat.COLORS = {
  good = { 0.25, 0.85, 0.35 }, neutral = { 0.85, 0.85, 0.85 }, warn = { 1.0, 0.82, 0.2 },
  bad = { 1.0, 0.35, 0.3 }, missing = { 0.5, 0.5, 0.5 },
}

return RowFormat
