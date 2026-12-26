-- The lines Merchant's Eye adds to an item tooltip. Pure: no WoW globals.
-- A compact block, in the style of AHledger's own tooltip:
--   Merchant's Eye · Normal Alliance (US)              13 min ago
--   Lowest 1s 30c   median 1s 59c   15901 listed
--   7 days: up 1% from 1s 57c
--   Sells steadily: ~13k a day, clears in about a day
--   Vendor pays 33c
-- Shift (by default) adds the 30-day range and what you own is worth; Alt adds the 7- and
-- 30-day medians. Every line can be switched off (settings.tooltip.lines).
local _, ns = ...
local T = {}
ns.TooltipLines = T

T.LEVELS = { basic = 1, detail = 2, history = 3 }
T.LINES = { "market", "trend", "pace", "vendor", "ledger", "freshness", "owned", "history" }

local GRAY = "|cff9d9d9d"
local function gray(s) return GRAY .. s .. "|r" end

-- 950 -> "950", 1234 -> "1.2k", 13456 -> "13k", 1234567 -> "1.2m".
function T.Count(n)
  if n < 1000 then return string.format("%d", n) end
  if n < 10000 then return (string.format("%.1f", n / 1000):gsub("%.0$", "")) .. "k" end
  if n < 999500 then return string.format("%.0f", n / 1000) .. "k" end -- 999,600 is "1m", not "1000k"
  return (string.format("%.1f", n / 1000000):gsub("%.0$", "")) .. "m"
end

local PACE_WORDS = { fast = "Sells fast", steady = "Sells steadily", slow = "Sells slowly", barely = "Barely sells", none = "No recent sales" }

-- "Sells steadily: ~13k a day, clears in about a day", or nil without a sales estimate.
function T.PaceText(perDay, quantity)
  if not perDay then return nil end
  local tier = ns.RowFormat.PaceTier({ perDay = perDay, quantity = quantity })
  if tier == "none" then return PACE_WORDS.none end
  local text = PACE_WORDS[tier] .. ": ~" .. (perDay < 1 and "<1" or T.Count(math.floor(perDay + 0.5))) .. " a day"
  if quantity and quantity > 0 then
    local days = ns.RowFormat.Days(perDay, quantity)
    local clear
    if days < 0.75 then clear = "under a day"
    elseif days < 1.5 then clear = "about a day"
    elseif days < 60 then clear = string.format("about %d days", math.floor(days + 0.5))
    else clear = "months" end
    text = text .. ", clears in " .. clear
  end
  return text, ns.RowFormat.PaceTone({ perDay = perDay, quantity = quantity })
end

-- "7 days: up 4% from 1s 57c" and a tone, or nil without both medians.
function T.TrendText(median, median7d, money)
  if not (median and median7d and median7d > 0) then return nil end
  local pct = (median - median7d) / median7d * 100
  local r = math.floor(math.abs(pct) + 0.5)
  if r < 1 then return "7 days: steady at " .. money(median7d), "neutral" end
  return "7 days: " .. (pct > 0 and "up " or "down ") .. r .. "% from " .. money(median7d), pct > 0 and "good" or "bad"
end

-- What one you own is worth: the same figure as the Inventory and Bags windows (the conservative
-- AH sale price, spikes held to the usual price, after the AH cut; VendorDeals.NetSale).
-- ctx.feeBps: the AH cut (default: the setting).
function T.OwnedEach(q, ctx)
  return (ns.VendorDeals.NetSale(q, ctx.feeBps or ns.Profit.FeeBps()))
end

-- q: a market quote (Market.Quote) or nil. ctx: { level, lines = { name = bool }, now, owned,
-- demand (Demand assessment for the lowest price), own (Demand.Own: your auctions, 90 days),
-- vendorSell, sourceLabel, money (formats copper; plain Currency.Format by default),
-- hints = { detail = "Shift", history = "Alt" } or nil, credit }.
-- Returns { {left, right, r, g, b, rr, rg, rb} }; a line with only left is a full-width line.
function T.Build(q, ctx)
  if ctx.layout == "table" then return T.BuildTable(q, ctx) end
  local on = ctx.lines or {}
  local level = math.max(2, T.LEVELS[ctx.level] or 2) -- the details view (the plain view is Inline)
  local money = ctx.money or function(c) return ns.Currency.Format(c, { compact = 100 }) end
  local out = {}
  local function add(left, right, color, rcolor)
    local c, rc = color or {}, rcolor or {}
    out[#out + 1] = { left = left, right = right, r = c[1], g = c[2], b = c[3], rr = rc[1], rg = rc[2], rb = rc[3] }
  end
  local ORANGE, GRAYC = { 1, 0.6, 0.1 }, { 0.62, 0.62, 0.62 }
  local function tone(t) return ns.RowFormat.COLORS[t] end

  local head = "Merchant's Eye" .. (q and q.marketLabel and (" \194\183 " .. q.marketLabel) or "")
  local when
  if q and on.freshness ~= false then
    when = q.snapshot and "shipped snapshot" or ns.Freshness.Age(q.updated, ctx.now)
    if ctx.sourceLabel then when = ctx.sourceLabel .. ", " .. when end
  end
  add(head, when, ORANGE, GRAYC)
  do
    if not q then
      add(gray("No market price for this item"))
    else
      if on.market ~= false then
        local parts = {}
        if q.minBuyout then parts[#parts + 1] = gray("Lowest ") .. money(q.minBuyout) end
        if q.median then parts[#parts + 1] = gray("median ") .. money(q.median) end
        if q.quantity then parts[#parts + 1] = q.quantity .. gray(" listed") end
        if #parts > 0 then add(table.concat(parts, "   ")) end
      end
      if on.trend ~= false then
        local text, t = T.TrendText(q.median, q.median7d, money)
        if text then add(text, nil, tone(t)) end
      end
      if on.pace ~= false then
        local text, t = T.PaceText(q.soldPerDay, q.quantity)
        if text then add(text, nil, tone(t)) end
        for _, d in ipairs(ns.Demand.Short(ctx.demand)) do add(gray(d[1] .. ": ") .. d[2], nil, tone(d[3])) end
      end
    end
    if on.vendor ~= false then
      local parts = {}
      if ctx.vendorBuy and ctx.vendorBuy > 0 then parts[#parts + 1] = gray("Vendor sells for ") .. money(ctx.vendorBuy) end
      if ctx.vendorSell and ctx.vendorSell > 0 then parts[#parts + 1] = gray(#parts > 0 and "pays " or "Vendor pays ") .. money(ctx.vendorSell) end
      if ctx.noVendor then parts[#parts + 1] = gray("Vendors won't buy it") end
      if #parts > 0 then add(table.concat(parts, "   ")) end
    end
    local tr = ctx.trades
    if on.ledger ~= false and tr and (tr.bought > 0 or tr.sold > 0) then
      local parts = {}
      if tr.bought > 0 then parts[#parts + 1] = gray("You bought " .. T.Count(tr.bought) .. " at ") .. money(tr.avgCost) end
      if tr.sold > 0 then parts[#parts + 1] = gray((#parts > 0 and "sold " or "You sold ") .. T.Count(tr.sold) .. " at ") .. money(tr.avgSale) end
      add(table.concat(parts, gray(", ")))
      if tr.profit then
        local label = tr.costKnown and "Your profit on them: "
          or tr.costFrom == "materials" and "Your profit, less materials: " or "Your sales after the cut: "
        local sign = tr.profit >= 0 and "+" or "-"
        add(gray(label) .. sign .. money(math.abs(tr.profit)), nil, tone(tr.profit >= 0 and "good" or "bad"))
      end
    end
    if on.ledger ~= false and ctx.own then
      add(gray("Your auctions, 90 days: ") .. ns.Demand.OwnText(ctx.own, money))
    elseif on.ledger ~= false and tr and tr.saleRate and (tr.failed or 0) > 0 then
      add(gray("Your auctions sold: " .. tr.ahSales .. " of " .. (tr.ahSales + tr.failed) .. " (") .. math.floor(tr.saleRate * 100 + 0.5) .. "%" .. gray(")"),
        nil, tone(tr.saleRate >= 0.5 and "good" or "bad"))
    end
  end
  if q then
    if on.history ~= false and q.low30d and q.high30d then add(gray("30 days: ") .. money(q.low30d) .. gray(" to ") .. money(q.high30d)) end
    if on.owned ~= false and ctx.owned and ctx.owned > 0 then
      local unit = T.OwnedEach(q, ctx)
      if unit then add(gray("Your " .. ctx.owned .. " are worth ") .. money(unit * ctx.owned) .. gray(" after the AH cut")) end
    end
  end
  if level >= 3 and q and on.history ~= false then
    local parts = {}
    if q.median7d then parts[#parts + 1] = gray("7-day median ") .. money(q.median7d) end
    if q.median30d then parts[#parts + 1] = gray("30-day ") .. money(q.median30d) end
    if #parts > 0 then add(table.concat(parts, "   ")) end
  end
  if ctx.hints and level < 3 then
    local h = {}
    if ctx.hints.history then h[#h + 1] = ctx.hints.history .. ": history" end
    if #h > 0 then add(gray(table.concat(h, "  \194\183  "))) end
  end
  if q and ctx.credit then add(gray(ctx.credit)) end
  return out
end

-- The same facts as a two-column table: one fact per line, a short dim label on the left and the
-- value on the right, so the eye can run down the numbers. Same ctx and return shape as Build.
local LABEL = { 0.62, 0.62, 0.62 }
local VALUE = { 1, 1, 1 }
function T.BuildTable(q, ctx)
  local on = ctx.lines or {}
  local level = math.max(2, T.LEVELS[ctx.level] or 2) -- the details view (the plain view is Inline)
  local money = ctx.money or function(c) return ns.Currency.Format(c, { compact = 100 }) end
  local out = {}
  local function row(label, value, vcolor)
    local v = vcolor or VALUE
    out[#out + 1] = { left = label, right = value, r = LABEL[1], g = LABEL[2], b = LABEL[3], rr = v[1], rg = v[2], rb = v[3] }
  end
  local function line(text, c)
    c = c or LABEL
    out[#out + 1] = { left = text, r = c[1], g = c[2], b = c[3] }
  end
  local function tone(t) return ns.RowFormat.COLORS[t] end

  local head = "Merchant's Eye" .. (q and q.marketLabel and (" \194\183 " .. q.marketLabel) or "")
  local when
  if q and on.freshness ~= false then
    when = q.snapshot and "shipped snapshot" or ns.Freshness.Age(q.updated, ctx.now)
    if ctx.sourceLabel then when = ctx.sourceLabel .. ", " .. when end
  end
  out[#out + 1] = { left = head, right = when, r = 1, g = 0.6, b = 0.1, rr = LABEL[1], rg = LABEL[2], rb = LABEL[3] }
  do
    if not q then
      line("No market price for this item")
    else
      if on.market ~= false then
        if q.minBuyout then row("Lowest", money(q.minBuyout)) end
        if q.median then row("Median", money(q.median)) end
        if q.quantity then row("Listed", T.Count(q.quantity)) end
      end
      if on.trend ~= false then
        local text, t = T.TrendText(q.median, q.median7d, money)
        if text then row("7-day trend", (text:gsub("^7 days: ", "")), tone(t)) end
      end
      if on.pace ~= false then
        local text, t = T.PaceText(q.soldPerDay, q.quantity)
        if text then
          local label, rest = text:match("^(.-):%s*(.+)$")
          if label then row(label, (rest:gsub("clears in ", "clears ")), tone(t))
          else row("Sales", text, tone(t)) end
        end
        for _, d in ipairs(ns.Demand.Short(ctx.demand)) do row(d[1], d[2], tone(d[3])) end
      end
    end
    if on.vendor ~= false then
      if ctx.vendorBuy and ctx.vendorBuy > 0 then row("Vendor sells for", money(ctx.vendorBuy)) end
      if ctx.vendorSell and ctx.vendorSell > 0 then row("Vendor pays", money(ctx.vendorSell)) end
      if ctx.noVendor then row("Vendor pays", gray("won't buy it")) end
    end
    local tr = ctx.trades
    if on.ledger ~= false and tr and (tr.bought > 0 or tr.sold > 0) then
      if tr.bought > 0 then row("You bought", T.Count(tr.bought) .. " at " .. money(tr.avgCost)) end
      if tr.sold > 0 then row("You sold", T.Count(tr.sold) .. " at " .. money(tr.avgSale)) end
      if tr.profit then
        row(tr.costKnown and "Your profit" or tr.costFrom == "materials" and "Your profit, less materials" or "Your sales after cut",
          (tr.profit >= 0 and "+" or "-") .. money(math.abs(tr.profit)),
          tone(tr.profit >= 0 and "good" or "bad"))
      end
    end
    if on.ledger ~= false and ctx.own then
      row("Your auctions, 90d", ns.Demand.OwnText(ctx.own, money))
    elseif on.ledger ~= false and tr and tr.saleRate and (tr.failed or 0) > 0 then
      row("Your auctions sold", tr.ahSales .. " of " .. (tr.ahSales + tr.failed) .. " (" .. math.floor(tr.saleRate * 100 + 0.5) .. "%)",
        tone(tr.saleRate >= 0.5 and "good" or "bad"))
    end
  end
  if q then
    if on.history ~= false and q.low30d and q.high30d then row("30-day range", money(q.low30d) .. " - " .. money(q.high30d)) end
    if on.owned ~= false and ctx.owned and ctx.owned > 0 then
      local unit = T.OwnedEach(q, ctx)
      if unit then row("Your " .. ctx.owned .. ", after AH cut", money(unit * ctx.owned)) end
    end
  end
  if level >= 3 and q and on.history ~= false then
    if q.median7d then row("7-day median", money(q.median7d)) end
    if q.median30d then row("30-day median", money(q.median30d)) end
  end
  if ctx.hints and level < 3 then
    local h = {}
    if ctx.hints.history then h[#h + 1] = ctx.hints.history .. ": history" end
    if #h > 0 then line(table.concat(h, "  \194\183  ")) end
  end
  if q and ctx.credit then line(ctx.credit) end
  return out
end

-- The plain view: one "AH Price:" line in the game's own Sell Price style, meant to sit right under
-- it. money formats copper (coin icons in game). Returns { left, r, g, b, money, label, note } or
-- nil when unpriced.
-- count > 1 (a hovered stack): the price is for the whole stack, as the game's Sell Price is,
-- with the price of one beside it.
function T.Inline(q, money, count)
  if not q then return nil end
  local sale, warn = ns.VendorDeals.SalePrice(q)
  if not sale then return nil end
  local note = warn == "spike" and gray("  (spike, usual price)")
    or warn == "thin" and gray("  (only " .. (q.quantity or 0) .. " listed)") or ""
  local warnNote, each = note, nil
  if count and count > 1 then
    each = sale
    note = gray("  (" .. money(sale) .. " each)") .. note
    sale = sale * count
  end
  -- money and note let the tooltip draw it with the game's own money frame instead.
  -- noteWith(fmt): the same note with its money in another format (the tooltip's coin text).
  local function noteWith(fmt) return each and (gray("  (") .. fmt(each) .. gray(" each)") .. warnNote) or warnNote end
  return { left = "AH Price: " .. money(sale) .. note, r = 1, g = 1, b = 1, money = sale, label = "AH Price:", note = note, noteWith = noteWith }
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

-- A Waylaid crate's tooltip invites you to "Fill the crate" with bundles.
function T.IsCrate(texts)
  for _, t in ipairs(texts or {}) do
    if type(t) == "string" and t:lower():find("fill the crate", 1, true) then return true end
  end
  return false
end

return T
