-- What the Professions tab shows for one profession: each recipe with its colour at your skill,
-- what a craft costs and makes at today's prices, and how it is learned. Pure: everything it needs
-- comes in `ctx`, so it is tested outside the game.
--   ctx = { skill, known = { [spellID] = true } or nil, colours = { [spellID] = 0..3 } (the game's own colours
--     as last seen, used where the thresholds are not known), prices (Market.CraftPrices shape),
--     feeBps, trainers (one faction's), merchants (one faction's), patternPrice(itemID) -> copper,
--     owned(itemID) -> count, where = { zone, map, x, y } (you, so the nearest trainer or vendor is named) }
local _, ns = ...
local PV = {}
ns.ProfessionView = PV

-- Materials of one craft: total copper (nil when any is unpriced), and a row per material
-- { id, qty, name, unit, how, have }.
function PV.Materials(r, ctx)
  local total, rows = 0, {}
  for _, m in ipairs(r.reagents or {}) do
    local unit, how
    if ctx.prices then unit, how = ns.Crafting.ReagentPrice(ctx.prices, m.id) end
    rows[#rows + 1] = { id = m.id, qty = m.qty, name = m.name, unit = unit, how = how, have = ctx.owned and ctx.owned(m.id) or nil }
    if unit and total then total = total + unit * m.qty else total = nil end
  end
  if #rows == 0 then total = nil end
  return total, rows
end

-- What a craft sells for after the auction house's cut, or nil (no item, or no price).
function PV.Value(r, ctx)
  if not (r.itemID and ctx.prices and ctx.prices.sale) then return nil end
  local unit = ctx.prices.sale(r.itemID)
  if not unit then return nil end
  local _, net = ns.Profit.Cut(unit * (r.count or 1), ctx.feeBps or 0)
  return net
end

-- What selling a craft can be counted on for, for the planner's "balanced" objective
-- (Eye/Professions/Planner.lua). Reuses what the flips and bag appraisal use: the sale price is the
-- lower of the lowest listing and the median, held to the usual price on a spike
-- (VendorDeals.SalePrice), less the AH cut; the market takes about a day's sales a day, half that
-- when the price may not hold (Demand.Caution, as flips and Hand's posting halve theirs); and a
-- share of posts expire and lose their deposit (Deposit, the vendor-price rule).
-- ctx adds: quote(itemID) -> market quote, demand(itemID, sale) -> Demand assessment,
--   deposit(itemID, qty) -> copper one post takes, sellPrice(itemID) -> what a vendor pays (all optional).
-- Returns nil (no item or no price), else { value (after the cut), each (after deposit risk),
--   units (crafts the market takes in Planner.ABSORB_DAYS at your share of its pace; nil when the
--   pace is unknown), vendor (what a vendor pays for one craft's output),
--   perDay, caution }.
PV.UNSOLD, PV.UNSOLD_CAUTION = 0.25, 0.5 -- share of posts expected to come back unsold
PV.SHARE = 0.5 -- the share of an item's daily sales your crafts can count on
function PV.Resale(r, ctx)
  if not (r.itemID and ctx.prices and ctx.prices.sale) then return nil end
  local q = ctx.quote and ctx.quote(r.itemID) or nil
  local unit
  if q then unit = ns.VendorDeals.SalePrice(q) end
  unit = unit or ctx.prices.sale(r.itemID)
  if not unit or unit <= 0 then return nil end
  local count = r.count or 1
  local gross = unit * count
  local _, value = ns.Profit.Cut(gross, ctx.feeBps or 0)
  local pace = ctx.prices.pace and ctx.prices.pace(r.itemID) or nil
  local perDay = pace and pace.perDay or nil
  local vend = ctx.sellPrice and ctx.sellPrice(r.itemID) or nil
  local out = { value = value, each = value, perDay = perDay, vendor = (vend or 0) * count }
  if not (perDay and perDay > 0) then return out end
  local caution = ctx.demand and ns.Demand.Caution(ctx.demand(r.itemID, unit)) or false
  -- Your share of the day's sales (PV.SHARE): other sellers' stock sells into the same buyers, and
  -- a pile of yours pushes the price down. Half that again when the price may not hold.
  local share = perDay * PV.SHARE
  local daily = caution and ns.Demand.HalfDay(share) or math.max(1, math.floor(share))
  local dep = ctx.deposit and ctx.deposit(r.itemID, count) or 0
  out.caution = caution or nil
  out.each = value - math.floor(dep * (caution and PV.UNSOLD_CAUTION or PV.UNSOLD) + 0.5)
  out.units = math.floor(daily * ns.Planner.ABSORB_DAYS / count)
  return out
end

-- How a recipe is learned: { kind = "known" | "start" | "trainer" | "pattern" | "spec", cost (copper,
-- nil when not known), trainer, vendors = { { merchant, price } }, ah (pattern's AH price), text }.
-- "spec": it needs a specialization (r.spec, a spell) the character does not have; never planned on.
-- ctx.hasSpell(spellID) -> whether the character has that spell (optional).
function PV.Learn(r, ctx)
  if ctx.known and ctx.known[r.spellID] then return { kind = "known", text = "Known" } end
  if r.spec and not (ctx.hasSpell and ctx.hasSpell(r.spec)) then
    return { kind = "spec", text = "Specialization" }
  end
  if r.knownFromStart then return { kind = "start", cost = 0, text = "Starts known" } end
  if r.recipeItemID then
    local vendors, best = {}, nil
    for _, m in pairs(ctx.merchants or {}) do
      local o = type(m) == "table" and type(m.offers) == "table" and m.offers[r.recipeItemID]
      if o and o.p then
        vendors[#vendors + 1] = { merchant = m, price = o.p }
        if not best or o.p < best then best = o.p end
      end
    end
    -- Cheapest first; at the same price, the nearest.
    local N = ns.Trainers.Nearness
    table.sort(vendors, function(a, b)
      if a.price ~= b.price then return a.price < b.price end
      return N(a.merchant, ctx.where) < N(b.merchant, ctx.where)
    end)
    local ah = ctx.patternPrice and ctx.patternPrice(r.recipeItemID) or nil
    local cost = best
    if ah and (not cost or ah < cost) then cost = ah end
    local text = best and "Vendor" or (ah and "Auction house" or "Pattern")
    return { kind = "pattern", cost = cost, vendors = vendors, ah = ah, text = text }
  end
  local fee = ns.Trainers.Fee(ctx.trainers, r.prof, r.name, ctx.where)
  if fee then return { kind = "trainer", cost = fee.cost, trainer = fee.trainer, skill = fee.skill, text = "Trainer" } end
  return { kind = "trainer", text = "Trainer" }
end

-- How a craft's profit adds up, from the same prices as PV.Value (the sale held to its usual price
-- on a spike or a thin market, Market.CraftSale) and PV.Materials:
-- { sale (gross, all the craft makes), fee (AH cut), value (after the cut), cost (materials),
--   profit, margin (profit / sale), roi (profit / materials), perDay (the result's sales a day),
--   held ("spike" | "thin" when the sale was held to its usual price), estimated (a material priced
--   at its median) }. Fields are nil where a price is missing.
function PV.Breakdown(r, ctx, cost)
  local b = {}
  if cost == nil then cost = PV.Materials(r, ctx) end
  b.cost = cost
  if r.itemID and ctx.prices and ctx.prices.sale then
    local unit = ctx.prices.sale(r.itemID)
    if unit then
      b.sale = unit * (r.count or 1)
      b.fee, b.value = ns.Profit.Cut(b.sale, ctx.feeBps or 0)
    end
    local q = ctx.quote and ctx.quote(r.itemID) or nil
    if q then local _, warn = ns.Market.CraftSale(q, ns.db and ns.db.settings.profit.saleBasis); b.held = warn end
    local pace = ctx.prices.pace and ctx.prices.pace(r.itemID) or nil
    b.perDay = pace and pace.perDay or nil
    b.listed = q and q.quantity or (pace and pace.quantity) or nil
  end
  if b.value and cost then
    b.profit = b.value - cost
    -- in percent, as Profit.Evaluate gives them (RowFormat.Tone, Currency.Percent)
    b.margin = b.sale > 0 and b.profit / b.sale * 100 or nil
    b.roi = cost > 0 and b.profit / cost * 100 or nil
  end
  return b
end

-- One row per recipe: { recipe, colour, known, cost, value, profit, margin, roi, perDay, listed, learn }.
function PV.Rows(recipes, ctx)
  local out = {}
  for _, r in ipairs(recipes or {}) do
    local cost = PV.Materials(r, ctx)
    local b = PV.Breakdown(r, ctx, cost)
    local colour = ns.ProfessionInfo.Colour(ctx.skill, r)
    if not colour and ctx.colours and ctx.colours[r.spellID] then colour = ns.ProfessionInfo.RELATIVE[ctx.colours[r.spellID]] end
    out[#out + 1] = { recipe = r, colour = colour, known = ctx.known and ctx.known[r.spellID] or false,
      cost = cost, value = b.value, profit = b.profit, margin = b.margin, roi = b.roi, perDay = b.perDay, listed = b.listed, held = b.held,
      learn = PV.Learn(r, ctx) }
  end
  return out
end

-- Which rows a group shows: "skillup" (known or learnable now, still giving points), "known",
-- "unlearned", or "all".
function PV.InGroup(row, group, skill)
  if group == "all" then return true end
  if group == "known" then return row.known end
  if group == "unlearned" then return not row.known end
  if group == "skillup" then
    local c = row.colour
    return c == "orange" or c == "yellow" or c == "green"
  end
  return true
end

-- "1 / 10 / 12 / 15" with each number in its colour: learn, yellow, green and grey from.
function PV.Thresholds(r)
  if not (r.yellow and r.grey) then return nil end
  local C = ns.ProfessionInfo.COLOURS
  local function c(v, rgb) return string.format("|cff%02x%02x%02x%s|r", rgb[1] * 255, rgb[2] * 255, rgb[3] * 255, tostring(v)) end
  return table.concat({ c(r.learnedAt or "?", C.orange), c(r.yellow, C.yellow), c(r.green or r.yellow, C.green), c(r.grey, C.grey) }, " ")
end

-- A profession's summary for the overview: recipe count, and how many of them `known` holds.
function PV.Count(recipes, known)
  local n, k = 0, 0
  for _, r in ipairs(recipes or {}) do
    n = n + 1
    if known and known[r.spellID] then k = k + 1 end
  end
  return n, k
end

return PV
