-- Puts a commodity up for sale. One post at a time, straight from the player's click (the
-- game's own Post button calls PostCommodity the same way). The answer is the
-- AUCTION_HOUSE_AUCTION_CREATED event; without one in a few seconds the post is reported as
-- unanswered, since the game shows its own error text for refusals.
local _, ns = ...
local On = ns.Modules.On("sell")
local Poster = {}
ns.Poster = Poster

local WAIT = 6
local function notify(kind, a, b) if Poster.onUpdate then Poster.onUpdate(kind, a, b) end end

function Poster.Busy() return Poster.pending ~= nil end

-- Deposit for the post, or nil when the client cannot say. row: a Bags row (or an item ID for
-- a commodity); an item (gear) needs its bag location.
function Poster.Deposit(row, duration, qty)
  local AH = C_AuctionHouse
  if not (AH and qty and qty > 0) then return nil end
  if type(row) == "table" and row.item then
    local loc = AH.CalculateItemDeposit and ns.Bags.Location(row)
    if not loc then return nil end
    local ok, d = pcall(AH.CalculateItemDeposit, loc, duration, qty)
    return ok and d or nil
  end
  local id = type(row) == "table" and row.id or row
  if not AH.CalculateCommodityDeposit then return nil end
  local ok, d = pcall(AH.CalculateCommodityDeposit, id, duration, qty)
  return ok and d or nil
end

-- Deposits paid for what Hand posted, so cancelling one can say what deposit it loses:
-- ns.hand.deposits["itemID:unitPrice"] = { each = deposit per unit, duration, at }.
local KEEP = 2 * 86400 -- the longest an auction lasts (24h) plus a day
local function deposits()
  if type(ns.hand) ~= "table" then return nil end
  ns.hand.deposits = ns.hand.deposits or {}
  return ns.hand.deposits
end

function Poster.Remember(p)
  local db = deposits()
  if not (db and p and p.deposit and p.qty and p.qty > 0) then return end
  local now = time and time() or 0
  for k, v in pairs(db) do if (v.at or 0) < now - KEEP then db[k] = nil end end
  db[p.id .. ":" .. p.unitPrice] = { each = p.deposit / p.qty, duration = p.duration, at = now }
end

function Poster.Remembered(id, unitPrice)
  local db = deposits()
  return db and unitPrice and db[id .. ":" .. unitPrice] or nil
end

-- Gives up on a post the auction house never answered. Only the latest wait counts (a Confirm
-- starts a new one), and never while the game's price warning waits for the player's Confirm.
local function waitForAnswer(p)
  p.waits = (p.waits or 0) + 1
  local n = p.waits
  C_Timer.After(WAIT, function()
    if Poster.pending == p and p.waits == n and not p.warned then
      Poster.pending = nil
      notify("failed", p.id, "No answer from the auction house: check your auctions before posting again")
    end
  end)
end

-- row: a Bags row. Returns true, or false and why.
function Poster.Post(row, qty, unitPrice, duration)
  local AH = C_AuctionHouse
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if Poster.pending then return false, "Wait for the last post to go through" end
  if row.item then
    if not (AH and AH.PostItem) then return false, "This client cannot post items" end
  elseif not (AH and AH.PostCommodity) then return false, "This client cannot post commodities" end
  if not (qty and qty > 0) then return false, "Nothing to post" end
  if not (unitPrice and unitPrice > 0) then return false, "Type a price" end
  if qty > (row.count or 0) then return false, "You only have " .. tostring(row.count or 0) end
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    return false, "The auction house is busy: click again in a moment"
  end
  local loc = ns.Bags.Location(row)
  if not loc then return false, "That item is no longer in your bags" end
  local deposit = Poster.Deposit(row, duration, qty)
  if deposit and GetMoney and deposit > GetMoney() then return false, "Not enough gold for the deposit" end
  local p = { id = row.id, qty = qty, unitPrice = unitPrice, duration = duration, loc = loc, deposit = deposit, item = row.item }
  Poster.pending = p
  if row.item then
    AH.PostItem(loc, duration, qty, nil, unitPrice) -- buyout only, no bid
  else
    AH.PostCommodity(loc, duration, qty, unitPrice)
  end
  waitForAnswer(p)
  notify("posting", p.id)
  return true
end

-- The game asks for a second click when a price looks unusual (AUCTION_HOUSE_POST_WARNING).
function Poster.Warned() return Poster.pending and Poster.pending.warned or false end

function Poster.Confirm()
  local p = Poster.pending
  local AH = C_AuctionHouse
  if not (p and p.warned) then return false, "Nothing to confirm" end
  p.warned = false
  if p.item then
    if not AH.ConfirmPostItem then return false, "This client cannot confirm posts" end
    AH.ConfirmPostItem(p.loc, p.duration, p.qty, nil, p.unitPrice)
  else
    if not AH.ConfirmPostCommodity then return false, "This client cannot confirm posts" end
    AH.ConfirmPostCommodity(p.loc, p.duration, p.qty, p.unitPrice)
  end
  waitForAnswer(p)
  notify("posting", p.id)
  return true
end

function Poster.Abandon()
  if Poster.pending and Poster.pending.warned then Poster.pending = nil; notify("cancelled") end
end

On("AUCTION_HOUSE_POST_WARNING", function()
  local p = Poster.pending
  if not p then return end
  p.warned = true
  notify("warning", p.id)
end)

On("AUCTION_HOUSE_AUCTION_CREATED", function()
  local p = Poster.pending
  if not p then return end
  Poster.pending = nil
  ns.Search.Forget(p.id)
  Poster.Remember(p)
  if ns.Eye and ns.Eye.RecordPost then ns.Eye.RecordPost(p.id, p.unitPrice, p.qty) end
  notify("posted", p.id, p)
end)
On("AUCTION_HOUSE_CLOSED", function() Poster.pending = nil end)

return Poster
