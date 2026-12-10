-- Auction deposits: the one place Eye and Hand work them out.
--
-- How WoW Forever charges them (checked against the deposits on Aj's sale mails, 2026-12-10):
--  * deposit = the item's vendor sell price x quantity x a rate for the duration, rounded down,
--    with a 1c minimum. Rates: 2h 5%, 8h 20%, 24h 60%. Black Rose (sells for 12s 50c), one
--    posted for 24h: 7s 50c, which is what the sale mail paid back.
--  * The deposit is paid when you post. It comes back with the money when the auction SELLS
--    (the sale mail adds it to your payment, so it is never a cost of a sale).
--  * It is LOST when the auction expires or you cancel it (the item comes back by mail, the
--    deposit does not).
--
-- Every deposit shown or counted goes through D.Quote (a post about to be made) or
-- D.ForAuction (an auction that is up). The game's C_AuctionHouse.CalculateCommodityDeposit /
-- CalculateItemDeposit are only a fallback when the vendor price is not known: on Forever the
-- server charges the vendor-price amount, and the client calls have been seen to answer 1c for an
-- item the server then charged 7s 50c. Hand also measures what a post really took from your gold
-- (D.Check) so a mismatch shows up in /meye deposits.
local _, ns = ...
local D = {}
ns.Deposit = D

D.PERCENT = { 5, 20, 60 } -- of the vendor sell price, by duration: 1 = 2h, 2 = 8h, 3 = 24h
D.MIN = 1                 -- copper (Forever hotfix, Nov 2026; was 1s at launch)
D.DURATION_TEXT = { "2h", "8h", "24h" }

local function itemInfo(id)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(id) end
  if GetItemInfo then return GetItemInfo(id) end
end

-- The item's vendor sell price as the game data has it (the server's basis for the deposit), or
-- nil when not known yet. Not Unsellable.SellPrice: a merchant refusing it changes no deposit.
function D.SellPrice(id)
  if id == nil then return nil end
  local ok, _, _, _, _, _, _, _, _, _, _, sell = pcall(itemInfo, id)
  if ok and type(sell) == "number" and sell >= 0 then return sell end
  return nil
end

-- The deposit for qty of an item that sells to a vendor for `sell` each, posted for `duration`.
-- Whole-copper maths on the whole stack (a stack of 18 at 1c for 24h is 10c, not 18 x 0c).
function D.Formula(sell, duration, qty)
  local pct = D.PERCENT[duration]
  if not (pct and type(sell) == "number" and sell >= 0 and type(qty) == "number" and qty > 0) then return nil end
  return math.max(D.MIN, math.floor(sell * qty * pct / 100))
end

local function idOf(item)
  if type(item) == "table" then return item.id end
  return item
end

-- What the game client's own calls answer, or nil. item: an item ID (commodity) or a Bags row
-- (gear rows need their bag location).
function D.FromGame(item, duration, qty)
  local AH = C_AuctionHouse
  if not (AH and qty and qty > 0) then return nil end
  if type(item) == "table" and item.item then
    local loc = AH.CalculateItemDeposit and ns.Bags and ns.Bags.Location(item)
    if not loc then return nil end
    local ok, d = pcall(AH.CalculateItemDeposit, loc, duration, qty)
    return ok and type(d) == "number" and d or nil
  end
  if not AH.CalculateCommodityDeposit then return nil end
  local ok, d = pcall(AH.CalculateCommodityDeposit, idOf(item), duration, qty)
  return ok and type(d) == "number" and d or nil
end

-- The deposit a post will take: amount, how ("vendor" = from the vendor price, "game" = the
-- client's answer because the vendor price is not known), or nil when neither can say.
-- item: an item ID or a Bags row.
function D.Quote(item, duration, qty)
  local d = D.Formula(D.SellPrice(idOf(item)), duration, qty)
  if d then return d, "vendor" end
  d = D.FromGame(item, duration, qty)
  if d then return d, "game" end
  return nil
end

-- The shortest posting duration (1 = 2h, 2 = 8h, 3 = 24h) that fits the time an auction has left.
function D.DurationFor(r)
  local s = r and r.timeLeftSeconds
  if s then return s > 8 * 3600 and 3 or (s > 2 * 3600 and 2 or 1) end
  local band = r and r.timeLeft
  return (band == 3) and 3 or ((band == 2) and 2 or 1)
end

-- The deposit an auction that is up would lose if it is cancelled or expires: amount, exact.
-- Exact when Hand posted it (`paid` = { each = deposit per unit } it recorded); otherwise
-- worked out from the vendor price for the shortest duration that fits its time left, so it may
-- be less than was paid. nil when it can't be known.
function D.ForAuction(r, paid)
  if not r or r.sold then return nil end
  local qty = r.qty or 1
  if paid and paid.each then return math.floor(paid.each * qty + 0.5), true end
  local d = D.Formula(D.SellPrice(r.id), D.DurationFor(r), qty)
  if d then return d, false end
  if r.commodity then
    d = D.FromGame(r.id, D.DurationFor(r), qty)
    if d then return d, false end
  end
  return nil
end

-- What an auction that came back unsold (expired or cancelled) lost: amount, exact, or nil.
-- paid: the per-unit deposit recorded when it was posted, if any; duration: the guess to use
-- when nothing was recorded.
function D.Forfeited(id, qty, paid, duration)
  qty = (qty and qty > 0) and qty or 1
  if paid and paid.each then return math.floor(paid.each * qty + 0.5), true end
  local d = D.Formula(D.SellPrice(id), duration or 3, qty)
  if d then return d, false end
  return nil
end

-- Checks of what posts really cost (Hand fills these): newest last, at most KEEP_CHECKS.
D.KEEP_CHECKS = 20
function D.AddCheck(list, c)
  if type(list) ~= "table" or not c then return end
  list[#list + 1] = c
  while #list > D.KEEP_CHECKS do table.remove(list, 1) end
end

-- One line about a check: "Black Rose x1, 24h: took 7s 50c (Hand worked out 7s 50c, game said 1c)".
function D.CheckText(c, coins)
  coins = coins or (ns.Currency and ns.Currency.Format) or tostring
  local function m(v) return v and coins(v) or "?" end
  local name = c.name or ("item " .. tostring(c.id))
  return string.format("%s x%d, %s: took %s (Hand worked out %s, game said %s)", name, c.qty or 0,
    D.DURATION_TEXT[c.duration] or "?", m(c.measured), m(c.quoted), m(c.game))
end

-- /meye deposits [item]: what each source says for the item at every duration, and the last
-- posts' checks. Returns the lines (for tests).
function D.Report(id, qty)
  local out = {}
  local coins = ns.Currency and ns.Currency.Format or tostring
  if id then
    qty = qty or 1
    local sell = D.SellPrice(id)
    local label = ns.Items and ns.Items.Label and ns.Items.Label(id) or ("item " .. id)
    out[#out + 1] = label .. " x" .. qty .. ": vendor price " .. (sell and coins(sell) or "not known")
    for dur = 1, 3 do
      local f = D.Formula(sell, dur, qty)
      local g = D.FromGame(id, dur, qty)
      out[#out + 1] = string.format("  %s: %s from the vendor price, game says %s", D.DURATION_TEXT[dur],
        f and coins(f) or "?", g and coins(g) or "?")
    end
  end
  local checks = ns.hand and ns.hand.depositChecks
  if checks and #checks > 0 then
    out[#out + 1] = "Your last posts (what the deposit really took from your gold):"
    for i = #checks, math.max(1, #checks - 4), -1 do out[#out + 1] = "  " .. D.CheckText(checks[i], coins) end
  elseif not id then
    out[#out + 1] = "No posts checked yet: post something with Merchant's Hand, then try again."
  end
  return out
end

return D
