-- Bag appraisal: for each item you carry, whether it is worth more on the auction house, at a
-- vendor, or kept for your shopping list. Pure: takes item facts and quotes, decides nothing in game.
--
-- An item is { id, name, count, sell (vendor pays per unit), bound, quality, quote, keep, de }.
-- de is the expected value of disenchanting one (ns.Disenchant); it wins when it beats the AH or
-- vendor value by at least minGain for the stack (soulbound gear included: it can't go to the AH
-- but it can be disenchanted). opts.disenchant = false turns that off.
-- AH value is the lower of lowest listing and median, less the cut, per unit. It goes to the AH
-- only when it sells (any recent sales, or unknown pace when allowUnknownPace) and beats the
-- vendor by at least minGain for the whole stack.
local _, ns = ...
local A = {}
ns.Appraisal = A

A.GROUPS = { "keep", "ah", "disenchant", "vendor", "none" }

-- Returns { group, ahUnit, vendorUnit, value (total for the stack in its group), why }.
function A.Classify(item, opts)
  opts = opts or {}
  local vendorUnit = (item.sell and item.sell > 0) and item.sell or nil
  local q = item.quote
  local ahUnit
  if q and not item.bound then
    -- Same price rule as vendor flips: spikes and thin markets are held to the usual price.
    local net, sale, warn = ns.VendorDeals.NetSale(q, opts.feeBps)
    item.warn, item.sale, ahUnit = warn, sale, net
  end
  local n = item.count or 1
  local r = { ahUnit = ahUnit, vendorUnit = vendorUnit }
  if item.keep then
    r.group, r.value, r.why = "keep", (ahUnit or vendorUnit or 0) * n, "needed for your list"
    return r
  end
  local sells = q and ((q.soldPerDay and q.soldPerDay > 0) or (q.soldPerDay == nil and opts.allowUnknownPace))
  local gain = ahUnit and (ahUnit - (vendorUnit or 0)) * n or nil
  if item.bound then r.why = "soulbound"
  elseif not ahUnit then r.why = "no AH price"
  elseif not sells then r.why = q.soldPerDay == nil and "sales unknown" or "no recent sales"
  elseif gain < (opts.minGain or 100) then r.why = "AH barely beats the vendor"
  end
  if not r.why then
    r.group, r.value = "ah", ahUnit * n
    if item.warn == "spike" then r.why = "price spike: valued at usual"
    elseif item.warn == "thin" then r.why = "few listed: price may move" end
    -- opts.demand(id, sale) -> Demand assessment: say when the sales pace may not hold here.
    local d = opts.demand and item.id and item.sale and opts.demand(item.id, item.sale)
    if ns.Demand.Caution(d) then
      r.caution = true
      local w = d.level == "under" and "its recent sales were likely cheaper" or "price unsettled this week"
      r.why = r.why and (r.why .. "; " .. w) or w
    end
    -- A stack the market takes more than a week to buy (VendorDeals.CROWDED_DAYS, as flips call a
    -- crowded market): its AH value is slow money, and every relist risks a deposit.
    if q.soldPerDay and q.soldPerDay > 0 and n / q.soldPerDay > ns.VendorDeals.CROWDED_DAYS then
      r.slowDays = math.floor(n / q.soldPerDay + 0.5)
      local w = "about " .. r.slowDays .. " days of sales at " .. ns.RowFormat.PerDay(q.soldPerDay)
      r.why = r.why and (r.why .. "; " .. w) or w
    end
    local old = ns.VendorDeals.OldText({ old = q.state == "historical", updated = q.updated })
    if old then r.why = r.why and (r.why .. "; " .. old:lower()) or old:lower() end
  elseif vendorUnit then
    r.group, r.value = "vendor", vendorUnit * n
  else
    r.group, r.value = "none", 0
  end
  if item.de and item.de > 0 and opts.disenchant ~= false then
    r.deUnit = item.de
    if item.de * n - (r.value or 0) >= (opts.minGain or 100) then
      r.group, r.value = "disenchant", item.de * n
      r.why = (r.why and r.why ~= "" and (r.why .. "; ") or "") .. "worth more as enchanting materials"
    end
  end
  return r
end

-- Classifies a list of items and groups them. Returns { groups = { key -> array sorted by value },
-- totals = { key -> copper } }.
function A.Appraise(items, opts)
  local groups, totals = {}, {}
  for _, k in ipairs(A.GROUPS) do groups[k], totals[k] = {}, 0 end
  for _, item in ipairs(items) do
    local r = A.Classify(item, opts)
    r.item = item
    table.insert(groups[r.group], r)
    totals[r.group] = totals[r.group] + (r.value or 0)
  end
  for _, k in ipairs(A.GROUPS) do
    table.sort(groups[k], function(a, b)
      if a.value ~= b.value then return a.value > b.value end
      return (a.item.name or "") < (b.item.name or "")
    end)
  end
  return { groups = groups, totals = totals }
end

return A
