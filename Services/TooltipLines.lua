-- The lines Merchant's Eye adds to an item tooltip. Pure: no WoW globals.
-- Three levels, each adding to the one before:
--   basic   (no key held) the price you would pay now, sales pace, how fresh the data is
--   detail  (Shift by default) median and lowest listing side by side, listed quantity, vendor
--           price, what you own and what it is worth
--   history (Alt by default) 7- and 30-day medians and the 30-day range
-- Every line can be switched off (settings.tooltip.lines).
local _, ns = ...
local T = {}
ns.TooltipLines = T

T.LEVELS = { basic = 1, detail = 2, history = 3 }
T.LINES = { "market", "pace", "freshness", "median", "lowest", "listed", "vendor", "owned", "history" }

local function money(c) return ns.Currency.Format(c, { compact = 100 }) end

-- q: a market quote (Market.Quote) or nil. ctx: { level, lines = { name = bool }, now, owned,
-- vendorSell, sourceLabel, hints = { detail = "Shift", history = "Alt" } or nil, credit }.
-- Returns { {left, right, r, g, b} }; a line with only left is a full-width line.
function T.Build(q, ctx)
  local on = ctx.lines or {}
  local level = T.LEVELS[ctx.level] or 1
  local out = {}
  local function add(left, right, r, g, b) out[#out + 1] = { left = left, right = right, r = r, g = g, b = b } end
  local gray = 0.6

  add("Merchant's Eye", nil, 0.83, 0.63, 0.09)
  if not q then
    add("No market price for this item", nil, gray, gray, gray)
  else
    local lowest, median = q.minBuyout, q.median
    if on.market ~= false and level == 1 then
      if lowest then add("Lowest listing", money(lowest))
      elseif median then add("Market median", money(median)) end
    end
    if level >= 2 then
      if on.median ~= false and median then add("Market median", money(median)) end
      if on.lowest ~= false and lowest then add("Lowest listing", money(lowest)) end
      if on.listed ~= false and q.quantity then add("Listed", tostring(q.quantity)) end
    end
    if on.pace ~= false and q.soldPerDay then
      local tone = ns.RowFormat.COLORS[ns.RowFormat.PaceTone({ perDay = q.soldPerDay, quantity = q.quantity })]
      local text = ns.RowFormat.PerDay(q.soldPerDay):gsub("/d$", " a day")
      add("Sells", "~" .. text, tone and tone[1], tone and tone[2], tone and tone[3])
    end
    if level >= 3 and on.history ~= false then
      if q.median7d then add("7-day median", money(q.median7d)) end
      if q.median30d then add("30-day median", money(q.median30d)) end
      if q.low30d and q.high30d then add("30-day range", money(q.low30d) .. " - " .. money(q.high30d)) end
    end
  end
  if level >= 2 then
    if on.vendor ~= false and ctx.vendorSell and ctx.vendorSell > 0 then add("Vendor pays", money(ctx.vendorSell)) end
    if on.owned ~= false and ctx.owned and ctx.owned > 0 then
      local unit = q and (q.minBuyout or q.median)
      add("You own " .. ctx.owned, unit and ("worth " .. money(unit * ctx.owned)) or nil)
    end
  end
  if q and on.freshness ~= false then
    local when = q.snapshot and "Prices from the shipped snapshot" or ("Updated " .. ns.Freshness.Age(q.updated, ctx.now))
    if ctx.sourceLabel then when = when .. " (" .. ctx.sourceLabel .. ")" end
    add(when, nil, gray, gray, gray)
  end
  if ctx.hints and level < 3 then
    local h = {}
    if level < 2 and ctx.hints.detail then h[#h + 1] = ctx.hints.detail .. ": more" end
    if ctx.hints.history then h[#h + 1] = ctx.hints.history .. ": history" end
    if #h > 0 then add(table.concat(h, "   "), nil, 0.45, 0.45, 0.45) end
  end
  if q and ctx.credit then add(ctx.credit, nil, 0.45, 0.45, 0.45) end
  return out
end

-- Which level the held keys select. keys = { shift, alt, ctrl } booleans; detailKey/historyKey
-- are "shift", "alt", "ctrl", "always" or "never".
function T.Level(keys, detailKey, historyKey)
  local function held(k)
    if k == "always" then return true end
    if k == "never" or not k then return false end
    return keys[k] and true or false
  end
  if held(historyKey) then return "history" end
  if held(detailKey) then return "detail" end
  return "basic"
end

-- An item's category for the per-category switches, from GetItemInfoInstant's class ID.
-- (Waylaid crates are found from their tooltip text, not here.)
local CLASS = { [0] = "consumable", [2] = "equipment", [4] = "equipment", [7] = "reagent", [5] = "reagent" }
function T.Category(classID)
  return CLASS[classID] or "other"
end

-- A Waylaid crate's tooltip invites you to "Fill the crate" with bundles; auxForever prices those.
function T.IsCrate(texts)
  for _, t in ipairs(texts or {}) do
    if type(t) == "string" and t:lower():find("fill the crate", 1, true) then return true end
  end
  return false
end

return T
