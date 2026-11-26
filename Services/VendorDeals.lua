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

-- args: vendor (copper per unit), quote (market quote or nil), feeBps, minProfit (copper),
-- minPerDay (sales a day; 0 accepts unknown pace), stack (max stack size, optional).
-- Returns nil without a vendor price or a sale price, else
-- { sale, fee, profit, margin, perDay, listed, crowded, suggest, deal, why }.
function VD.Evaluate(args)
  local vendor, q = args.vendor, args.quote
  if not vendor or vendor <= 0 or not q then return nil end
  local sale = q.minBuyout
  if q.median and (not sale or q.median < sale) then sale = q.median end
  if not sale or sale <= 0 then return nil end
  local fee = math.floor(sale * (args.feeBps or 0) / 10000)
  local profit = sale - fee - vendor
  local r = { sale = sale, fee = fee, profit = profit, margin = profit / vendor * 100,
    perDay = q.soldPerDay, listed = q.quantity }
  if r.perDay and r.perDay > 0 and r.listed then
    r.crowded = r.listed / r.perDay > VD.CROWDED_DAYS
  end
  if r.perDay and r.perDay > 0 then
    local n = math.max(1, math.floor(r.perDay))
    if args.stack and args.stack > 0 then n = math.min(n, args.stack) end
    r.suggest = n
  end
  local minProfit, minPerDay = args.minProfit or 100, args.minPerDay or 1
  if profit < minProfit then r.why = "under the minimum profit"
  elseif minPerDay > 0 and not r.perDay then r.why = "sales pace unknown"
  elseif minPerDay > 0 and r.perDay < minPerDay then r.why = "sells too slowly"
  else r.deal = true end
  return r
end

-- Tooltip lines for a flip: { {left, right, tone} }. money formats copper.
function VD.Lines(r, money, feePct)
  if not r then return {} end
  local out = {}
  local sign = r.profit >= 0 and "+" or "-"
  out[1] = { left = "Flip on the AH", right = sign .. money(math.abs(r.profit)) .. " each",
    tone = r.profit > 0 and (r.deal and "good" or "neutral") or "bad" }
  out[2] = { left = "Sells at " .. money(r.sale) .. ", less " .. money(r.fee) .. " cut" .. (feePct and (" (" .. feePct .. "%)") or ""),
    tone = "missing" }
  if r.suggest then
    local s = "List about " .. r.suggest .. " at a time"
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
