-- Vendor flips: what buying an item from a merchant and listing it on the auction house would
-- make, and whether it is worth marking. Pure: takes a vendor unit price and a market quote.
--
-- The sale price is the lower of the lowest listing and the median, so a flip is never priced
-- off one high listing. Profit is per unit after the auction house cut. A deal also needs sales:
-- an item nobody buys is not an opportunity however cheap it is. The suggested quantity is about
-- a day's sales, because listing a pile of a cheap item invites being undercut.
local _, ns = ...
local VD = {}
ns.VendorDeals = VD

VD.CROWDED_DAYS = 7 -- listings that would take longer than this to sell mark a crowded market
VD.THIN = 3          -- this many listed or fewer is a thin market: one sale can move the price
VD.SPIKE = 1.5       -- a price this many times its usual (7 or 30-day median) is a spike

-- The price a flip can count on, and a warning when the current listings mislead.
-- Normally the lower of lowest listing and median. When the price is a spike over its usual
-- level, or the market is thin, it is held to the usual price (7-day median, else 30-day).
-- Returns sale, warn ("spike" | "thin" | nil), usual.
function VD.SalePrice(q)
  if not q then return nil end
  local sale = q.minBuyout
  if q.median and (not sale or q.median < sale) then sale = q.median end
  if not sale or sale <= 0 then return nil end
  local usual = q.median7d or q.median30d
  local warn
  if usual and usual > 0 and sale > usual * VD.SPIKE then
    warn, sale = "spike", usual
  elseif q.quantity and q.quantity <= VD.THIN then
    warn = "thin"
    if usual and usual > 0 and usual < sale then sale = usual end
  end
  return sale, warn, usual
end

-- What selling one at SalePrice brings after the AH cut (feeBps; nil = no cut): net, sale, warn,
-- or nil without a sale price. Flips, bag appraisal, inventory value and disenchant all use it.
function VD.NetSale(q, feeBps)
  local sale, warn, usual = VD.SalePrice(q)
  if not sale then return nil end
  local _, net = ns.Profit.Cut(sale, feeBps or 0)
  return net, sale, warn, usual
end

-- args: vendor (copper per unit), quote (market quote or nil), feeBps, minProfit (copper),
-- minPerDay (sales a day; 0 accepts unknown pace), stack (max stack size, optional),
-- paceless (true: no source Eye has gives a sales pace, so an unknown pace is not held against a
-- flip; it is still marked "Sales pace unknown"; default: asked of Sources.HasCap("pace")),
-- demand(sale) -> Demand assessment for the sale price (optional, see Core/Services/Demand.lua).
-- Returns nil without a vendor price or a sale price, else
-- { sale, fee, profit, margin, perDay, listed, crowded, suggest, deal, why, demand, caution }.
-- caution: the sales pace may not hold at this price (it stays a deal; the lines say why), and the
-- suggested quantity is halved.
function VD.Evaluate(args)
  local vendor, q = args.vendor, args.quote
  if not vendor or vendor <= 0 or not q then return nil end
  local sale, warn, usual = VD.SalePrice(q)
  if not sale then return nil end
  local listedPrice = q.minBuyout or q.median
  local fee = ns.Profit.Cut(sale, args.feeBps or 0)
  local profit = sale - fee - vendor
  local r = { sale = sale, fee = fee, profit = profit, margin = profit / vendor * 100,
    perDay = q.soldPerDay, listed = q.quantity, warn = warn, usual = usual, listedPrice = listedPrice }
  -- Market.Quote labels a quote "historical" when its listings are over a day old (or an old
  -- snapshot): the lowest price and the count may have moved, so the views say so.
  if q.state == "historical" then r.old, r.updated = true, q.updated end
  if r.perDay and r.perDay > 0 and r.listed then
    r.crowded = r.listed / r.perDay > VD.CROWDED_DAYS
  end
  if args.demand and r.perDay and r.perDay > 0 then
    r.demand = args.demand(sale)
    r.caution = ns.Demand.Caution(r.demand) or nil
  end
  if r.perDay and r.perDay > 0 then
    local n = math.max(1, math.floor(r.perDay))
    if r.caution then
      local half = ns.Demand.HalfDay(r.perDay)
      if half < n then n, r.halved = half, true end
    end
    if args.stack and args.stack > 0 then n = math.min(n, args.stack) end
    r.suggest = n
  end
  local minProfit, minPerDay = args.minProfit or 100, args.minPerDay or 1
  local paceless = args.paceless
  if paceless == nil and ns.Sources and ns.Sources.HasCap then
    paceless = not ns.Sources.HasCap("pace", ns.db and ns.db.settings and ns.db.settings.sources)
  end
  if profit < minProfit then r.why = "under the minimum profit"
  elseif minPerDay > 0 and not r.perDay and not paceless then r.why = "sales pace unknown"
  elseif minPerDay > 0 and r.perDay and r.perDay < minPerDay then r.why = "sells too slowly"
  else r.deal = true end
  return r
end

-- "Prices from 3 d ago" / "Prices are an old snapshot" for a result with .old, else nil.
function VD.OldText(r)
  if not (r and r.old) then return nil end
  if not r.updated then return "Prices are an old snapshot" end
  local clock = time or os.time
  return "Prices from " .. ns.Freshness.Age(r.updated, clock())
end

-- Tooltip lines for a flip: { {left, right, tone} }. money formats copper.
function VD.Lines(r, money, feePct)
  if not r then return {} end
  local out = {}
  local sign = r.profit >= 0 and "+" or "-"
  out[1] = { left = "Flip on the AH", right = sign .. money(math.abs(r.profit)) .. " each",
    tone = r.profit > 0 and (r.deal and "good" or "neutral") or "bad" }
  if r.warn == "spike" then
    out[#out + 1] = { left = "Price spike: listed " .. money(r.listedPrice) .. ", usually " .. money(r.usual), tone = "bad" }
    out[#out + 1] = { left = "Profit counted at the usual price", tone = "bad" }
  elseif r.warn == "thin" then
    out[#out + 1] = { left = "Only " .. (r.listed or 0) .. " listed: one sale can move the price", tone = "bad" }
  end
  local old = VD.OldText(r)
  if old then out[#out + 1] = { left = old .. ": check the AH before buying", tone = "warn" } end
  out[#out + 1] = { left = "Sells at " .. money(r.sale) .. ", less " .. money(r.fee) .. " cut" .. (feePct and (" (" .. feePct .. "%)") or ""),
    tone = "missing" }
  -- Only the cautions, in their short tooltip form (Demand.Short): the tooltip stays narrow.
  for _, d in ipairs(ns.Demand.Short(r.demand)) do
    if d[3] ~= "good" then out[#out + 1] = { left = d[1] .. ": " .. d[2], tone = d[3] } end
  end
  if r.suggest then
    local s = "List about " .. r.suggest .. " at a time" .. (r.halved and " (half a day's sales)" or "")
    if r.crowded then s = s .. " (crowded: " .. ns.TooltipLines.Count(r.listed) .. " listed)" end
    out[#out + 1] = { left = s, tone = r.crowded and "warn" or "neutral" }
  elseif r.perDay == nil then
    out[#out + 1] = { left = "Sales pace unknown: list one and see", tone = "warn" }
  else
    out[#out + 1] = { left = "No recent sales", tone = "bad" }
  end
  return out
end

return VD
