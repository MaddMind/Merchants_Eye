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

-- Deposit for the post, or nil when it can't be known. row: a Bags row (or an item ID). Worked
-- out in one place for the Sell tab, posting and cancelling: see Core/Deposit.lua.
function Poster.Deposit(row, duration, qty) return (ns.Deposit.Quote(row, duration, qty)) end

-- Deposits paid for what Hand posted, so cancelling one can say what deposit it loses, and how
-- many units other sellers listed at that price when it went up (so My Auctions can tell the ones
-- posted after it, which sell first: Undercut.Newer):
-- ns.hand.deposits["itemID:unitPrice"] = { each = deposit per unit, duration, at, others }.
local KEEP = 2 * 86400 -- the longest an auction lasts (24h) plus a day
local function deposits()
  if type(ns.hand) ~= "table" then return nil end
  ns.hand.deposits = ns.hand.deposits or {}
  return ns.hand.deposits
end

function Poster.Remember(p)
  local db = deposits()
  if not (db and p and (p.deposit or p.others) and p.qty and p.qty > 0) then return end
  local now = time and time() or 0
  for k, v in pairs(db) do if (v.at or 0) < now - KEEP then db[k] = nil end end
  db[p.id .. ":" .. p.unitPrice] = { each = p.deposit and p.deposit / p.qty, duration = p.duration, at = now, others = p.others }
end

function Poster.Remembered(id, unitPrice)
  local db = deposits()
  return db and unitPrice and db[id .. ":" .. unitPrice] or nil
end

-- The newest deposit Hand recorded for any post of the item (for an auction that came back by
-- mail, where only the item and count are known).
function Poster.RememberedFor(id)
  local db = deposits()
  if not (db and id) then return nil end
  local best
  local prefix = id .. ":"
  for k, v in pairs(db) do
    if k:sub(1, #prefix) == prefix and v.each and (not best or (v.at or 0) > (best.at or 0)) then best = v end
  end
  return best
end

-- What a post really took from your gold, against what was worked out, so a wrong deposit shows
-- in /meye deposits. Called once the auction is up; gold may update a moment later.
local function checkDeposit(p)
  if not (GetMoney and p.moneyBefore) or type(ns.hand) ~= "table" then return end
  ns.hand.depositChecks = ns.hand.depositChecks or {}
  local c = { id = p.id, name = p.name, qty = p.qty, duration = p.duration, quoted = p.deposit,
    game = ns.Deposit.FromGame(p.row or p.id, p.duration, p.qty), at = time and time() or 0 }
  local function measure()
    local took = p.moneyBefore - GetMoney()
    if took > 0 and not c.measured then
      c.measured = took
      if took ~= p.deposit then p.deposit = took; Poster.Remember(p) end -- what the server took is exact
      return true
    end
  end
  ns.Deposit.AddCheck(ns.hand.depositChecks, c)
  if not measure() and C_Timer then C_Timer.After(1, measure); C_Timer.After(3, measure) end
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

-- row: a Bags row; others: other sellers' units listed at unitPrice right now (Pricing.Queue's
-- same), or nil when not known. Returns true, or false and why.
function Poster.Post(row, qty, unitPrice, duration, others)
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
  local p = { id = row.id, qty = qty, unitPrice = unitPrice, duration = duration, loc = loc, deposit = deposit, item = row.item,
    row = row, name = row.name, moneyBefore = GetMoney and GetMoney() or nil, others = others }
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
  checkDeposit(p)
  if ns.Eye and ns.Eye.RecordPost then ns.Eye.RecordPost(p.id, p.unitPrice, p.qty) end
  notify("posted", p.id, p)
end)
On("AUCTION_HOUSE_CLOSED", function() Poster.pending = nil end)

return Poster
