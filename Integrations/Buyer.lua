-- Buying commodities for the shopping list, one material at a time, always in two clicks:
--   Buy     asks the auction house for the exact price of the quantity (StartCommoditiesPurchase)
--   Confirm pays that quoted price (ConfirmCommoditiesPurchase)
-- Both are called straight from the player's click. Nothing is ever bought without the Confirm
-- click on a price the player has been shown. Only one purchase is open at a time.
-- Commodity purchases arrive by mail, so each success is kept as a receipt (MerchantsEyeDB.mail)
-- until the items reach the bags; the list counts them as owned meanwhile.
local _, ns = ...
local Buyer = { order = nil }
ns.Buyer = Buyer

local QUOTE_WAIT = 10   -- seconds to wait for the price reply
local QUOTE_LIFE = 15   -- seconds a price quote stays valid if the game does not say
Buyer.RISE_WARN = 1.10  -- warn when the quote is 10% above the searched price

local function notify(kind, a, b) if Buyer.onUpdate then Buyer.onUpdate(kind, a, b) end end
local function nowT() return GetTime and GetTime() or time() end
local function money() return GetMoney and GetMoney() or 0 end
local function bagCount(id)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true) or 0 end
  return 0
end

function Buyer.Busy() return Buyer.order ~= nil end
function Buyer.Phase() return Buyer.order and Buyer.order.phase or nil end

-- Step 1, from a click. qty: units to buy; expected: what the live search said they cost.
-- Returns true, or false and why.
function Buyer.Start(id, qty, expected)
  local AH = C_AuctionHouse
  if not ns.LiveAH.IsOpen() then return false, "Open the auction house first" end
  if Buyer.order then return false, "Finish the purchase in progress first" end
  if not (AH and AH.StartCommoditiesPurchase) then return false, "This client cannot buy commodities" end
  if not qty or qty <= 0 then return false, "Nothing to buy" end
  if expected and expected > money() then return false, "Not enough gold" end
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    return false, "The auction house is busy: click again in a moment"
  end
  local other = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
  if other and other > 0 then return false, "Another purchase is open: close it first" end
  local order = { id = id, qty = qty, expected = expected, phase = "quoting", at = nowT() }
  Buyer.order = order
  local unit = expected and math.ceil(expected / qty) or nil
  -- Called directly (not in pcall), as the game's own buy button does.
  AH.StartCommoditiesPurchase(id, qty, unit)
  C_Timer.After(QUOTE_WAIT, function()
    if Buyer.order == order and order.phase == "quoting" then
      Buyer.order = nil
      notify("failed", id, "The auction house did not answer: try again")
    end
  end)
  notify("quoting", id)
  return true
end

-- Step 2, from a click on Confirm. Returns true, or false and why.
function Buyer.Confirm()
  local o = Buyer.order
  local AH = C_AuctionHouse
  if not (o and o.phase == "quoted") then return false, "No price to confirm" end
  local left = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
  if (left and left <= 0) or (not left and nowT() - o.quotedAt > QUOTE_LIFE) then
    Buyer.Cancel()
    return false, "The price expired: click Buy again"
  end
  if o.total > money() then return false, "Not enough gold" end
  o.phase, o.bagBefore = "buying", bagCount(o.id)
  AH.ConfirmCommoditiesPurchase(o.id, o.qty)
  notify("buying", o.id)
  return true
end

function Buyer.Cancel()
  local o = Buyer.order
  if not o then return end
  if o.phase == "buying" then return end -- already sent: wait for the answer
  Buyer.order = nil
  if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  notify("cancelled", o.id)
end

-- Whether a quote is far above what the search showed (the player still decides).
function Buyer.Rose(o)
  return o and o.expected and o.total and o.total > o.expected * Buyer.RISE_WARN or false
end

ns.On("COMMODITY_PRICE_UPDATED", function(_, unit, total)
  local o = Buyer.order
  if not (o and o.phase == "quoting") then return end
  o.phase, o.unit, o.total, o.quotedAt = "quoted", unit, total, nowT()
  notify("quoted", o.id)
end)
ns.On("COMMODITY_PRICE_UNAVAILABLE", function()
  local o = Buyer.order
  if not (o and o.phase == "quoting") then return end
  Buyer.order = nil
  notify("failed", o.id, "No price available right now: the listings changed")
end)
ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
  local o = Buyer.order
  if not (o and o.phase == "buying") then return end
  Buyer.order = nil
  ns.Lists.AddReceipt(ns.db.mail, o.id, o.qty, o.bagBefore, time())
  ns.LiveAH.results[o.id] = nil
  notify("bought", o.id, o.qty)
end)
ns.On("COMMODITY_PURCHASE_FAILED", function()
  local o = Buyer.order
  if not (o and o.phase == "buying") then return end
  Buyer.order = nil
  ns.LiveAH.results[o.id] = nil
  notify("failed", o.id, "The purchase failed: nothing was bought")
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  local o = Buyer.order
  if o and o.phase ~= "buying" then Buyer.order = nil end
end)

return Buyer
