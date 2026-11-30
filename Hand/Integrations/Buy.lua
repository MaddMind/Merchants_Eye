-- Buying from the search results, always in two clicks on a price you have been shown:
--   commodity: Buy asks for the exact price of the quantity (StartCommoditiesPurchase), Confirm
--              pays it (ConfirmCommoditiesPurchase).
--   item:      Buy arms the cheapest auction you picked, Confirm buys it out (PlaceBid at its
--              buyout).
-- Both are called straight from the click. One purchase at a time.
local _, ns = ...
local On = ns.Modules.On("buy")
local Buy = { order = nil }
ns.Buy = Buy

local QUOTE_WAIT, QUOTE_LIFE, ANSWER_WAIT = 10, 15, 10
Buy.RISE_WARN = 1.10 -- warn when a quote is over 10% above what the search showed

local function notify(kind, a, b) if Buy.onUpdate then Buy.onUpdate(kind, a, b) end end
local function nowT() return GetTime and GetTime() or time() end
local function money() return GetMoney and GetMoney() or 0 end

function Buy.Busy() return Buy.order ~= nil end
function Buy.Phase() return Buy.order and Buy.order.phase or nil end

local function ready()
  local AH = C_AuctionHouse
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if Buy.order then return false, "Finish the purchase in progress first" end
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    return false, "The auction house is busy: click again in a moment"
  end
  return true
end

local function expire(o, after, msg)
  C_Timer.After(after, function()
    if Buy.order == o and (o.phase == "quoting" or o.phase == "buying") then
      Buy.order = nil
      notify("failed", o.id, msg)
    end
  end)
end

-- Commodity, step 1. expected: what the walk over the listings said qty would cost.
function Buy.StartCommodity(id, qty, expected)
  local ok, why = ready()
  if not ok then return false, why end
  local AH = C_AuctionHouse
  if not AH.StartCommoditiesPurchase then return false, "This client cannot buy commodities" end
  if not (qty and qty > 0) then return false, "Type how many to buy" end
  if expected and expected > money() then return false, "Not enough gold" end
  local other = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
  if other and other > 0 then return false, "Another purchase is open: close it first" end
  local o = { kind = "commodity", id = id, qty = qty, expected = expected, phase = "quoting" }
  Buy.order = o
  AH.StartCommoditiesPurchase(id, qty, expected and math.ceil(expected / qty) or nil)
  expire(o, QUOTE_WAIT, "The auction house did not answer: try again")
  notify("quoting", id)
  return true
end

-- Item, step 1: arm one auction (from Browse.listings). Nothing is sent yet.
function Buy.ArmItem(id, auction)
  local ok, why = ready()
  if not ok then return false, why end
  if not (auction and auction.auctionID and auction.buyout) then return false, "Pick an auction" end
  if auction.buyout > money() then return false, "Not enough gold" end
  Buy.order = { kind = "item", id = id, auction = auction, total = auction.buyout, phase = "quoted", quotedAt = nowT() }
  notify("quoted", id)
  return true
end

-- Step 2, from the Confirm click. Returns true, or false and why.
function Buy.Confirm()
  local o, AH = Buy.order, C_AuctionHouse
  if not (o and o.phase == "quoted") then return false, "No price to confirm" end
  if o.total > money() then return false, "Not enough gold" end
  if o.kind == "commodity" then
    local left = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
    if (left and left <= 0) or (not left and nowT() - o.quotedAt > QUOTE_LIFE) then
      Buy.Cancel()
      return false, "The price expired: click Buy again"
    end
    o.phase = "buying"
    AH.ConfirmCommoditiesPurchase(o.id, o.qty)
  else
    o.phase = "buying"
    AH.PlaceBid(o.auction.auctionID, o.auction.buyout)
  end
  expire(o, ANSWER_WAIT, "No answer from the auction house: check your mailbox before buying again")
  notify("buying", o.id)
  return true
end

function Buy.Cancel()
  local o = Buy.order
  if not o or o.phase == "buying" then return end
  Buy.order = nil
  if o.kind == "commodity" and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  notify("cancelled", o.id)
end

-- Whether a quote is far above what the search showed (you still decide).
function Buy.Rose(o)
  return o and o.expected and o.total and o.total > o.expected * Buy.RISE_WARN or false
end

local function done(kind, msg)
  local o = Buy.order
  if not (o and o.phase == "buying") then return end
  Buy.order = nil
  ns.Search.Forget(o.id)
  notify(kind, o.id, msg or o)
end

On("COMMODITY_PRICE_UPDATED", function(_, unit, total)
  local o = Buy.order
  if not (o and o.kind == "commodity" and o.phase == "quoting") then return end
  o.phase, o.unit, o.total, o.quotedAt = "quoted", unit, total, nowT()
  notify("quoted", o.id)
end)
On("COMMODITY_PRICE_UNAVAILABLE", function()
  local o = Buy.order
  if not (o and o.kind == "commodity" and o.phase == "quoting") then return end
  Buy.order = nil
  notify("failed", o.id, "No price available right now: the listings changed")
end)
On("COMMODITY_PURCHASE_SUCCEEDED", function() if Buy.order and Buy.order.kind == "commodity" then done("bought") end end)
On("COMMODITY_PURCHASE_FAILED", function()
  if Buy.order and Buy.order.kind == "commodity" then done("failed", "The purchase failed: nothing was bought") end
end)
On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
  local o = Buy.order
  if o and o.kind == "item" and (auctionID == nil or auctionID == o.auction.auctionID) then done("bought") end
end)
On("AUCTION_HOUSE_CLOSED", function()
  local o = Buy.order
  if o and o.phase ~= "buying" then Buy.order = nil end
end)

return Buy
