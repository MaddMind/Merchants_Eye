-- Buying from the search results, always in two clicks on a price you have been shown:
--   commodity: Buy asks for the exact price of the quantity (StartCommoditiesPurchase), Confirm
--              pays it (ConfirmCommoditiesPurchase).
--   item:      Buy arms the cheapest auction you picked, Confirm buys it out (PlaceBid at its
--              buyout).
-- Both are called straight from the click. One purchase at a time, for the whole addon: Hand's
-- Search & Buy tab and Merchant's Eye's shopping list (from = "list") both buy through here.
-- Nothing is bought while the Search & Buy part (module "buy") is switched off.
local _, ns = ...
local On = ns.Modules.On("buy")
local Buy = { order = nil }
ns.Buy = Buy

local QUOTE_WAIT, QUOTE_LIFE, ANSWER_WAIT = 10, 15, 10
Buy.RISE_WARN = 1.10 -- warn when a quote is over 10% above what the search showed

-- Who hears about a purchase: watchers (Buy.Watch(fn)) about every purchase, whoever started it,
-- so a window can grey its Buy buttons while the other one buys; then Buy.onUpdate (the Search &
-- Buy tab) for its own, or the listener registered for the order's from (Buy.Listen("list", fn)).
-- fn(kind, id, info, order). Watchers hear first, and Buy.Watch(fn, true) puts one before the
-- others: the shopping list counts a purchase there, so everyone after it reads what is left.
Buy.listeners, Buy.watchers = {}, {}
function Buy.Listen(from, fn) Buy.listeners[from] = fn end
function Buy.Watch(fn, first)
  if first then table.insert(Buy.watchers, 1, fn) else Buy.watchers[#Buy.watchers + 1] = fn end
end
local function notify(kind, a, b, o)
  for _, fn in ipairs(Buy.watchers) do
    local ok, err = pcall(fn, kind, a, b, o)
    if not ok then ns.Diagnostics.Record("Buy.Watch", err) end
  end
  local from = o and o.from or "search"
  if from == "search" then
    if Buy.onUpdate then Buy.onUpdate(kind, a, b) end
  elseif Buy.listeners[from] then
    Buy.listeners[from](kind, a, b, o)
  end
end
local function nowT() return GetTime and GetTime() or time() end
local function money() return GetMoney and GetMoney() or 0 end
local function bagCount(id)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true) or 0 end
  return 0
end

function Buy.Busy() return Buy.order ~= nil end
function Buy.Phase() return Buy.order and Buy.order.phase or nil end
-- Who started the purchase in progress: "search" (Hand's Search & Buy tab), "list", or nil.
function Buy.Owner() return Buy.order and (Buy.order.from or "search") or nil end
local function mine(o, from) return from == nil or (o.from or "search") == from end

local function ready()
  local AH = C_AuctionHouse
  if not ns.Modules.IsOn("buy") then return false, ns.Modules.OffMessage("buy") end
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if Buy.order then return false, "Finish the purchase in progress first" end
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    return false, "The auction house is busy: click again in a moment"
  end
  return true
end

-- Gives up on a step the auction house never answered: only the step it was set for (the price
-- wait must not end a purchase that was confirmed meanwhile, with "try again").
local function expire(o, after, msg)
  local phase = o.phase
  C_Timer.After(after, function()
    if Buy.order == o and o.phase == phase then
      Buy.order = nil
      notify("failed", o.id, msg, o)
    end
  end)
end

-- Commodity, step 1. expected: what the walk over the listings said qty would cost. from: who
-- asked ("list" for Eye's shopping list; nil for the Search & Buy tab).
function Buy.StartCommodity(id, qty, expected, from)
  local ok, why = ready()
  if not ok then return false, why end
  local AH = C_AuctionHouse
  if not AH.StartCommoditiesPurchase then return false, "This client cannot buy commodities" end
  if not (qty and qty > 0) then return false, "Type how many to buy" end
  if expected and expected > money() then return false, "Not enough gold" end
  local other = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
  if other and other > 0 then return false, "Another purchase is open: close it first" end
  local o = { kind = "commodity", id = id, qty = qty, expected = expected, phase = "quoting", from = from }
  Buy.order = o
  -- Called directly (not in pcall), as the game's own buy button does.
  AH.StartCommoditiesPurchase(id, qty, expected and math.ceil(expected / qty) or nil)
  expire(o, QUOTE_WAIT, "The auction house did not answer: try again")
  notify("quoting", id, nil, o)
  return true
end

-- Item, step 1: arm one auction (from Browse.listings). Nothing is sent yet. A buyout buys one
-- item, however many identical auctions the game grouped at that price (auction.quantity), so
-- the order's qty is 1: whoever hears "bought" counts o.qty and never guesses. from: as StartCommodity.
function Buy.ArmItem(id, auction, from)
  local ok, why = ready()
  if not ok then return false, why end
  if not (auction and auction.auctionID and auction.buyout) then return false, "Pick an auction" end
  if auction.buyout > money() then return false, "Not enough gold" end
  Buy.order = { kind = "item", id = id, qty = 1, auction = auction, total = auction.buyout, phase = "quoted", quotedAt = nowT(), from = from }
  notify("quoted", id, nil, Buy.order)
  return true
end

-- Step 2, from the Confirm click. Returns true, or false and why. from: who clicked ("search" or
-- "list"); a window only confirms its own purchase. nil confirms whatever is waiting.
function Buy.Confirm(from)
  local o, AH = Buy.order, C_AuctionHouse
  if not (o and o.phase == "quoted") then return false, "No price to confirm" end
  if not mine(o, from) then return false, "Another purchase is waiting for its Confirm: finish or cancel it first" end
  if o.total > money() then return false, "Not enough gold" end
  if o.kind == "commodity" then
    local left = AH.GetQuoteDurationRemaining and AH.GetQuoteDurationRemaining()
    if (left and left <= 0) or (not left and nowT() - o.quotedAt > QUOTE_LIFE) then
      Buy.Cancel()
      return false, "The price expired: click Buy again"
    end
    o.phase, o.bagBefore = "buying", bagCount(o.id)
    AH.ConfirmCommoditiesPurchase(o.id, o.qty)
  else
    o.phase, o.bagBefore = "buying", bagCount(o.id)
    AH.PlaceBid(o.auction.auctionID, o.auction.buyout)
  end
  expire(o, ANSWER_WAIT, "No answer from the auction house: check your mailbox before buying again")
  notify("buying", o.id, nil, o)
  return true
end

-- from: who asks ("search" or "list"); a window only cancels its own purchase. nil cancels any.
function Buy.Cancel(from)
  local o = Buy.order
  if not o or o.phase == "buying" or not mine(o, from) then return end
  Buy.order = nil
  if o.kind == "commodity" and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
  notify("cancelled", o.id, nil, o)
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
  ns.LiveAH.Forget(o.id) -- the list's live prices too
  notify(kind, o.id, msg or o, o)
end

On("COMMODITY_PRICE_UPDATED", function(_, unit, total)
  local o = Buy.order
  if not (o and o.kind == "commodity" and o.phase == "quoting") then return end
  o.phase, o.unit, o.total, o.quotedAt = "quoted", unit, total, nowT()
  notify("quoted", o.id, nil, o)
end)
On("COMMODITY_PRICE_UNAVAILABLE", function()
  local o = Buy.order
  if not (o and o.kind == "commodity" and o.phase == "quoting") then return end
  Buy.order = nil
  notify("failed", o.id, "No price available right now: the listings changed", o)
end)
On("COMMODITY_PURCHASE_SUCCEEDED", function() if Buy.order and Buy.order.kind == "commodity" then done("bought") end end)
On("COMMODITY_PURCHASE_FAILED", function()
  if Buy.order and Buy.order.kind == "commodity" then done("failed", "The purchase failed: nothing was bought") end
end)
On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(_, auctionID)
  local o = Buy.order
  if o and o.kind == "item" and (auctionID == nil or auctionID == o.auction.auctionID) then done("bought") end
end)
-- A price waiting for Confirm dies with the auction house: tell whoever showed it.
On("AUCTION_HOUSE_CLOSED", function()
  local o = Buy.order
  if o and o.phase ~= "buying" then
    Buy.order = nil
    notify("cancelled", o.id, nil, o)
  end
end)

return Buy
