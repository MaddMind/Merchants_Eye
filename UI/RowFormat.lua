-- What the recipe list column shows for one evaluated recipe. Pure: no WoW globals.
local _, ns = ...
local RowFormat = {}
ns.RowFormat = RowFormat

RowFormat.MODES = { "percent", "money", "both", "margin", "pace", "dot", "hidden" }

-- Tone thresholds on return on materials (percent).
RowFormat.GOOD, RowFormat.LOSS, RowFormat.HEAVY = 10, -5, -25

-- Pace tiers from days of listed stock at the estimated daily sales.
function RowFormat.PaceTier(pace)
  if not pace or not pace.perDay then return nil end
  if pace.perDay <= 0 then return "none" end
  local days = (pace.quantity or 0) / pace.perDay
  if days < 1 then return "fast" end
  if days <= 3 then return "steady" end
  if days <= 14 then return "slow" end
  return "barely"
end

local PACE_TEXT = { fast = "G", steady = "N", slow = "Y", barely = "R", none = "0" }
local PACE_TONE = { fast = "good", steady = "neutral", slow = "warn", barely = "bad", none = "bad" }

function RowFormat.Tone(roi)
  if roi == nil then return "missing" end
  if roi >= RowFormat.GOOD then return "good" end
  if roi > RowFormat.LOSS then return "neutral" end
  if roi > RowFormat.HEAVY then return "warn" end
  return "bad"
end

-- Returns text, tone. tone is one of good, neutral, warn, bad, missing; text "" when hidden.
-- Missing data is "--", an unsupported recipe "?": never shown as 0%.
function RowFormat.Text(res, mode)
  if mode == "hidden" then return "", "missing" end
  if not res or res.status == "no_output" then return "", "missing" end
  if res.status == "unsupported" then return "?", "missing" end
  if mode == "pace" then
    local tier = RowFormat.PaceTier(res.pace)
    if not tier then return "--", "missing" end
    return PACE_TEXT[tier], PACE_TONE[tier]
  end
  if res.status ~= "ok" then return "--", "missing" end
  local C = ns.Currency
  local tone = RowFormat.Tone(res.roi)
  local mark = res.estimated and "~" or ""
  if mode == "dot" then return "\226\128\162", tone end -- bullet
  if mode == "money" then
    local sign = res.netProfit > 0 and "+" or ""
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
