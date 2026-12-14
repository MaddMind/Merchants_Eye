-- Vendor flips at merchants you have visited: for each item a saved merchant sells for gold,
-- whether buying it there and listing it on the auction house pays, by VendorDeals' rules (the
-- same ones as the "+18s" markers at the merchant). Pure: takes the saved merchants and a way to
-- get market quotes.
--
-- Several merchants can sell the same item; each is its own row, as each is a place to go.
-- Rows come sorted by what a day's worth makes: profit each times how many to list (about a
-- day's sales, no more than the merchant had in stock when its stock is limited, one when sold out).
local _, ns = ...
local VF = {}
ns.VendorFlips = VF

-- Whether a merchant (or a row) is in the zone `here` ({ map, zone }). The map ID decides when
-- both have one, else the zone's name.
function VF.InZone(m, here)
  if not (type(m) == "table" and type(here) == "table") then return false end
  if m.map and here.map then return m.map == here.map end
  return type(m.zone) == "string" and type(here.zone) == "string" and m.zone:lower() == here.zone:lower()
end

-- merchants: key -> { name, npc, zone, map, x, y, t, offers = { [itemID] = { p, limited, n } } }.
-- opts: quote(itemID) -> market quote or nil, feeBps, minProfit, minPerDay, stack(itemID) -> max
-- stack (optional), here = { map, zone } to keep one zone only (optional), demand(itemID, sale) ->
-- Demand assessment (optional), listed(itemID) -> how many you already have up on the AH (optional;
-- taken off the quantity to buy).
-- Returns rows { id, key, mkey, merchant, npc, zone, map, x, y, seen, vendor, sale, fee, profit,
-- perDay, listed, warn, usual, listedPrice, crowded, suggest, limited, stock, qty, value, flip,
-- fdb = true when the offer comes from ForeverDB (Eye/Vendor/ForeverDB.lua), not a visit }.
function VF.List(merchants, opts)
  opts = opts or {}
  local out = {}
  for mkey, m in pairs(merchants or {}) do
    if type(m) == "table" and type(m.offers) == "table" and (not opts.here or VF.InZone(m, opts.here)) then
      for id, o in pairs(m.offers) do
        local unit = type(o) == "table" and o.p or nil
        local q = unit and opts.quote and opts.quote(id)
        local r = q and ns.VendorDeals.Evaluate({ vendor = unit, quote = q, feeBps = opts.feeBps,
          minProfit = opts.minProfit, minPerDay = opts.minPerDay, stack = opts.stack and opts.stack(id) or nil,
          demand = opts.demand and function(sale) return opts.demand(id, sale) end or nil })
        if r and r.deal then
          local limited = o.limited and true or nil
          local stock = limited and tonumber(o.n) or nil
          local qty = r.suggest or 1
          -- no more than it had; one when it had sold out (limited stock comes back over time)
          if stock then qty = math.min(qty, math.max(stock, 1)) end
          -- less what you already have up (as Hand's Sell tab posts a day's sales less your own)
          local mine = opts.listed and opts.listed(id) or 0
          if mine > 0 and r.suggest then qty = math.max(0, math.min(qty, r.suggest - mine)) end
          out[#out + 1] = { id = id, key = tostring(mkey) .. "#" .. tostring(id), mkey = mkey,
            merchant = m.name, npc = m.npc, zone = m.zone, map = m.map, x = m.x, y = m.y, seen = m.t,
            vendor = unit, sale = r.sale, fee = r.fee, profit = r.profit, perDay = r.perDay, listed = r.listed,
            warn = r.warn, usual = r.usual, listedPrice = r.listedPrice, crowded = r.crowded, suggest = r.suggest,
            limited = limited, stock = stock, qty = qty, mine = mine > 0 and mine or nil, value = r.profit * qty, flip = r, caution = r.caution,
            fdb = o.src == "foreverdb" or nil }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    if a.profit ~= b.profit then return a.profit > b.profit end
    if a.id ~= b.id then return a.id < b.id end
    return tostring(a.merchant) < tostring(b.merchant)
  end)
  return out
end

-- "Elwynn Forest 41.8, 65.6", the zone alone without coordinates, or nil without either.
function VF.Place(r)
  if not r then return nil end
  local xy = r.x and r.y and string.format("%.1f, %.1f", r.x * 100, r.y * 100) or nil
  if r.zone and xy then return r.zone .. " " .. xy end
  return r.zone or xy
end

-- What to watch out for, in plain words. money formats copper.
function VF.Warnings(r, money)
  local out = {}
  if r.warn == "spike" then
    out[#out + 1] = "Price spike: listed at " .. money(r.listedPrice) .. ", usually " .. money(r.usual) .. ". Profit is counted at the usual price."
  elseif r.warn == "thin" then
    out[#out + 1] = "Only " .. (r.listed or 0) .. " listed on the AH: one sale can move the price."
  end
  if r.crowded then
    out[#out + 1] = "Crowded: " .. (r.listed or 0) .. " listed, more than a week of sales."
  end
  local old = ns.VendorDeals.OldText(r.flip)
  if old then out[#out + 1] = old .. ": the AH may have moved since. Search it before buying." end
  if r.perDay == nil then out[#out + 1] = "Sales pace unknown: list one and see." end
  local d = r.flip and r.flip.demand
  for _, l in ipairs(ns.Demand.Lines(d, money)) do
    if l.tone ~= "good" then out[#out + 1] = l.text .. "." end
  end
  if r.mine then
    out[#out + 1] = "You already have " .. r.mine .. " up on the AH" .. (r.qty == 0 and ": a day's sales, so none to buy now." or ", so buy fewer.")
  end
  if r.flip and r.flip.halved then out[#out + 1] = "So the quantity is half a day's sales." end
  if r.limited then
    if r.stock == 0 then out[#out + 1] = "Limited stock: sold out when you were there. It comes back over time."
    elseif r.stock then out[#out + 1] = "Limited stock: " .. r.stock .. " left when you were there."
    else out[#out + 1] = "Limited stock." end
  end
  return out
end

return VF
