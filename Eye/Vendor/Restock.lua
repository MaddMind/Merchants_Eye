-- Restock: the vendor flips you make regularly, found from the ledger (bought from a vendor and
-- sold on the auction house), and how many to pick up next time. Pure.
--
-- The target is what you set, else about a day's sales (VendorDeals' suggestion), else 1.
-- An item is due when you hold fewer than the target and the flip still pays and still sells (an
-- item with no recent sales on the AH is not bought again, however well it paid). An item a merchant
-- sells without a stock limit is not due while you have some of it up on the auction house (you
-- can buy more any time); limited-stock goods stay due, as they may be gone next time.
local _, ns = ...
local R = {}
ns.Restock = R

local function key(name) return name and name:lower() or nil end
R.Key = key

-- Items bought at a vendor and sold on the AH, with their flip history:
-- array of { name, id, bought, sold, revenue, fees, spent, profit }.
function R.Flips(ledger)
  local by, out = {}, {}
  for _, e in ipairs(ledger.entries or {}) do
    local k = key(e.name)
    local f = by[k]
    if not f then f = { name = e.name, bought = 0, sold = 0, spent = 0, revenue = 0, fees = 0 }; by[k] = f end
    f.id = f.id or e.id
    if e.kind == "buy" and e.src == "vendor" then f.bought, f.spent = f.bought + e.qty, f.spent + e.total
    elseif e.kind == "sell" and e.src == "ah" then f.sold, f.revenue, f.fees = f.sold + e.qty, f.revenue + e.total, f.fees + (e.fee or 0) end
  end
  for k, f in pairs(by) do
    if f.bought > 0 and f.sold > 0 then
      f.key = k
      f.profit = f.revenue - f.fees - math.floor(f.spent / f.bought * f.sold + 0.5)
      out[#out + 1] = f
    end
  end
  table.sort(out, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.name < b.name end)
  return out
end

-- How many of each item your characters on one market have listed on the auction house:
-- itemID -> count, from the holdings (MerchantsEyeDB.holdings). market: "PvP/Horde" or nil for
-- every market. Lists seen more than a day ago are skipped: the longest auction (24h) has ended.
R.LISTED_FOR = 24 * 3600
function R.Listed(holdings, market, now)
  local out = {}
  for _, c in pairs(holdings or {}) do
    local seen = c.seen and c.seen.ah
    if type(c.ah) == "table" and (not market or c.market == market) and (not now or not seen or now - seen <= R.LISTED_FOR) then
      for id, n in pairs(c.ah) do out[id] = (out[id] or 0) + n end
    end
  end
  return out
end

-- The restock list. opts: have(id) -> count, deal(id) -> VendorDeals result or nil (needs a
-- known vendor price), listed(id) -> how many you have up on the AH, limited(id) -> true when
-- its merchant's stock is limited, overrides (key -> { target, off }), includeOff.
-- Returns rows { name, id, key, profit, sold, have, listed, target, need, deal, due, onAH, off,
-- unsold (no recent AH sales, so not due) }.
-- onAH: not due only because some are listed (and its merchant always has it).
function R.List(ledger, opts)
  opts = opts or {}
  local overrides = opts.overrides or {}
  local out = {}
  for _, f in ipairs(R.Flips(ledger)) do
    local o = overrides[f.key] or {}
    if not o.off or opts.includeOff then
      local d = f.id and opts.deal and opts.deal(f.id) or nil
      local target = o.target or (d and d.suggest) or 1
      local have = f.id and opts.have and opts.have(f.id) or 0
      local need = math.max(0, target - have)
      local listed = f.id and opts.listed and opts.listed(f.id) or 0
      -- no recent sales (a known pace of 0): restocking it only adds to a pile nobody buys
      local unsold = d ~= nil and d.perDay == 0 or nil
      local due = need > 0 and d ~= nil and d.profit > 0 and not unsold or false
      local onAH = due and listed > 0 and not (opts.limited and opts.limited(f.id)) or nil
      if onAH then due = false end
      out[#out + 1] = { name = f.name, id = f.id, key = f.key, profit = f.profit, sold = f.sold, have = have,
        listed = listed, target = target, need = need, deal = d, off = o.off or nil, due = due, onAH = onAH, unsold = unsold }
    end
  end
  return out
end

return R
