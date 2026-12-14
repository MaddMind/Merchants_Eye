-- Your own auctions: the list from the auction house, a price check of each against the other
-- sellers (commodities through Search, items through an item search that Browse reads), and
-- cancelling one (Cancel, then Confirm, as the cancel can cost a fee).
--   Owned.rows  { {auctionID, key, id, name, quality, icon, link, commodity, qty, unit, buyout,
--                  sold, timeLeftSeconds, timeLeft, status, below} }  (below: Owned.Below)
local _, ns = ...
local On = ns.Modules.On("auctions")
local Owned = { rows = {}, loaded = false }
ns.Owned = Owned

local ITEM_TIMEOUT, REPORT_AFTER = 4, 30
local itemQueue, itemBusy, gen = {}, nil, 0
local pending = {}   -- [id or keyString] = true while its price check is out
local report = false -- say in chat what is undercut once the checks are back
local armed = nil    -- { auctionID, cost } after Cancel, until Confirm

local function notify(kind, a) if Owned.onUpdate then Owned.onUpdate(kind, a) end end
local function KS(k) return ns.Results.KeyString(k) end

-- The lowest other seller for a row: a price, false (nobody else), or nil (not checked).
function Owned.Lowest(row)
  if row.commodity then
    local r = ns.Search.results[row.id]
    if not r then return nil end
    return r.tiers[1] and r.tiers[1].unitPrice or false
  end
  local l = ns.Browse.listings[KS(row.key)]
  if not l then return nil end
  return l[1] and l[1].unit or false
end

-- What other sellers list under a row's price, from its latest price check (the live search, so
-- fresher than a full scan): { units, cost, cheapest, same, newer, partial, perDay, days }, or nil
-- when not checked. same: others at your price; newer: how many of those were posted after yours
-- (they sell first: Undercut.Newer), when Hand posted it. days = (units + newer) / sales a day,
-- when Eye knows the sales pace.
function Owned.Below(row)
  if not row or row.sold or not row.unit then return nil end
  local list, partial = {}, nil
  if row.commodity then
    local r = ns.Search.results[row.id]
    if not r then return nil end
    for _, t in ipairs(r.tiers) do list[#list + 1] = { price = t.unitPrice, quantity = t.quantity } end
    -- An incomplete list that is all under you may go on past what the game sent.
    local last = r.tiers[#r.tiers]
    partial = r.complete == false and last and last.unitPrice < row.unit or nil
  else
    local l = ns.Browse.listings[KS(row.key)]
    if not l then return nil end
    for _, x in ipairs(l) do list[#list + 1] = { price = x.unit, quantity = x.quantity } end
  end
  local b = ns.Undercut.Below(list, row.unit)
  if b then
    b.partial = partial
    if partial then b.same = nil end -- the list may go on: the count at your price is not known
    local posted = ns.Poster and ns.Poster.Remembered and ns.Poster.Remembered(row.id, row.unit)
    b.newer = ns.Undercut.Newer(b.same, posted and posted.others)
    -- Against the day's sales (Eye): how long what sells before yours takes to sell through.
    local perDay = ns.Eye and ns.Eye.SoldPerDay and ns.Eye.SoldPerDay(row.id)
    if perDay and perDay > 0 then b.perDay, b.days = perDay, (b.units + (b.newer or 0)) / perDay end
  end
  return b
end

local function restatus()
  local w = (ns.hand and ns.hand.settings.watch) or {}
  for _, r in ipairs(Owned.rows) do
    if not r.sold then
      -- your floor (cost or vendor price, as the Sell tab's): undercut under it is not worth a repost
      if r.floor == nil and r.id and ns.Eye and ns.Eye.Floor then
        local sell = ns.Unsellable and ns.Unsellable.SellPrice and ns.Unsellable.SellPrice(r.id)
        r.floor = ns.Eye.Floor(r.id, r.name, sell) or false
      end
      r.status = ns.Undercut.Status(r.unit, Owned.Lowest(r), w.minBy, w.minPct, r.floor or nil)
      r.below = Owned.Below(r)
    end
  end
end
function Owned.Renamed() notify("rows") end

-- Checks the statuses again against what is already known (after the repost threshold changes).
function Owned.Restatus() restatus(); notify("rows") end

function Owned.Read()
  local AH = C_AuctionHouse
  local out = {}
  for i = 1, (AH.GetNumOwnedAuctions and AH.GetNumOwnedAuctions() or 0) do
    local a = AH.GetOwnedAuctionInfo(i)
    if a and a.itemKey then
      local key = a.itemKey
      local info = AH.GetItemKeyInfo and AH.GetItemKeyInfo(key)
      local name, _, stack, icon = ns.Bags.ItemInfo(key.itemID)
      local commodity
      if info and info.isCommodity ~= nil then commodity = info.isCommodity else commodity = (stack or 1) > 1 end
      local qty = a.quantity or 1
      out[#out + 1] = {
        auctionID = a.auctionID, key = key, id = key.itemID, link = a.itemLink,
        name = (info and info.itemName) or name or ns.Bags.NameFromLink(a.itemLink) or ("item " .. key.itemID),
        unnamed = not ((info and info.itemName) or name or ns.Bags.NameFromLink(a.itemLink)) or nil,
        quality = info and info.quality, icon = (info and info.iconFileID) or icon, commodity = commodity,
        -- buyoutAmount is the price of one (the game shows "Sacred Candle x4  45s" for 45s each).
        qty = qty, unit = a.buyoutAmount, buyout = a.buyoutAmount and a.buyoutAmount * qty,
        sold = a.status == 1, timeLeftSeconds = a.timeLeftSeconds, timeLeft = a.timeLeft,
      }
    end
  end
  Owned.rows, Owned.loaded = out, true
  restatus()
  if ns.Browse.RetryNames then ns.Browse.RetryNames() end
  return out
end

-- Asks the auction house for your auctions; check = also price-check them when they arrive.
function Owned.Refresh(check, say)
  local AH = C_AuctionHouse
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if not AH.QueryOwnedAuctions then return false, "This client can't list your auctions" end
  Owned.wantCheck = check and true or nil
  if say then report = true end
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Name or 1, reverseSort = false } }
  local ok, err = pcall(AH.QueryOwnedAuctions, sorts)
  if not ok then ns.Diagnostics.Record("QueryOwnedAuctions", err); return false, tostring(err) end
  return true
end

local function finishReport()
  if not report or next(pending) then return end
  report = false
  restatus()
  local line, n = ns.Undercut.Report(Owned.rows, ns.Currency.Short)
  local sum = ns.Undercut.Summary(Owned.rows)
  if line then ns.HandPrint(n .. " of your " .. sum.active .. " auctions are undercut: " .. line)
  elseif sum.active > 0 and ns.hand.settings.watch.quiet ~= true then ns.HandPrint("Your " .. sum.active .. " auctions are all still the lowest") end
  notify("report", n or 0)
end

local pumpItems
local function itemDone(ks)
  pending[ks] = nil
  if itemBusy == ks then itemBusy = nil end
  pumpItems()
  finishReport()
end

pumpItems = function()
  if itemBusy or not ns.Search.IsOpen() then return end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then return end
  local key = table.remove(itemQueue, 1)
  if not key then return end
  local ks = KS(key)
  itemBusy = ks
  local myGen = gen
  local sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
  local ok = pcall(AH.SendSearchQuery, key, sorts, true)
  if not ok then itemDone(ks); return end
  C_Timer.After(ITEM_TIMEOUT, function() if gen == myGen and itemBusy == ks then itemDone(ks); notify("rows") end end)
end

-- Checks every active auction against the other sellers. Returns how many items are checked.
function Owned.Check()
  if not ns.Search.IsOpen() then return 0 end
  local ids, seen, n = {}, {}, 0
  for _, r in ipairs(Owned.rows) do
    if not r.sold then
      if r.commodity then
        if not seen[r.id] then
          seen[r.id] = true; ids[#ids + 1] = r.id; pending[r.id] = true; n = n + 1
          ns.Search.Forget(r.id)
        end
      else
        local ks = KS(r.key)
        if not seen[ks] then
          seen[ks] = true; pending[ks] = true; n = n + 1
          ns.Browse.listings[ks] = nil
          itemQueue[#itemQueue + 1] = r.key
        end
      end
    end
  end
  restatus()
  if #ids > 0 then ns.Search.Queue(ids, true) end
  pumpItems()
  local myGen = gen
  C_Timer.After(REPORT_AFTER, function() if gen == myGen and report then pending = {}; finishReport() end end)
  finishReport()
  notify("rows")
  return n
end

function Owned.Checking() return next(pending) ~= nil end

-- Cancel, step one: says what it costs. Returns true and the cost (or nil), or false and why.
function Owned.ArmCancel(row)
  local AH = C_AuctionHouse
  if not (row and row.auctionID) or row.sold then return false, "Pick one of your auctions" end
  if not ns.Search.IsOpen() then return false, "Open the auction house first" end
  if AH.CanCancelAuction and not AH.CanCancelAuction(row.auctionID) then return false, "This auction can't be cancelled" end
  local cost = AH.GetCancelCost and AH.GetCancelCost(row.auctionID) or nil
  armed = { auctionID = row.auctionID, cost = cost }
  return true, cost
end

-- Cancel, step two.
function Owned.ConfirmCancel()
  if not armed then return false, "Click Cancel first" end
  local id = armed.auctionID
  armed = nil
  local ok, err = pcall(C_AuctionHouse.CancelAuction, id)
  if not ok then return false, tostring(err) end
  return true
end

function Owned.Armed() return armed end

local reposting = {} -- [auctionID] = { id, qty, unit, name } waiting for AUCTION_CANCELED

-- Cancels at once (the click that calls it is the confirmation: its button names the auction
-- and what cancelling loses). repost = also queue it to post again, at the repost price.
-- Returns true, or false and why.
function Owned.CancelNow(row, repost)
  if row and row.cancelling then return false, "Already cancelling that one" end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    return false, "The auction house is busy: click again in a moment"
  end
  local ok, why = Owned.ArmCancel(row)
  if not ok then return false, why end
  if repost then
    reposting[row.auctionID] = { id = row.id, qty = row.qty or 1, name = row.name,
      unit = ns.Reposts.PriceFor(row, Owned.Lowest(row)) }
  end
  ok, why = Owned.ConfirmCancel()
  if ok then row.cancelling = true else reposting[row.auctionID] = nil end
  return ok, why
end

-- Your undercut auctions, the most undercut first.
function Owned.Undercut()
  local out = {}
  for _, r in ipairs(Owned.rows) do
    if not r.sold and r.status and r.status.state == "undercut" and not r.cancelling then out[#out + 1] = r end
  end
  table.sort(out, function(a, b)
    if a.status.by ~= b.status.by then return a.status.by > b.status.by end
    return (a.auctionID or 0) < (b.auctionID or 0)
  end)
  return out
end

-- The deposit you lose by cancelling an auction (the game keeps it): amount, exact. Exact when
-- Hand posted it (the deposit it paid); otherwise worked out from the vendor price for the
-- shortest duration that fits its time left. See Core/Deposit.lua.
function Owned.DepositFor(r)
  if not r or r.sold then return nil end
  return ns.Deposit.ForAuction(r, ns.Poster.Remembered(r.id, r.unit))
end

-- What cancelling every undercut auction to repost it would lose in deposits: total, all known.
function Owned.UndercutDeposits()
  local total, known = 0, true
  for _, r in ipairs(Owned.rows) do
    if not r.sold and r.status and r.status.state == "undercut" then
      local d = Owned.DepositFor(r)
      if d then total = total + d else known = false end
    end
  end
  return total, known
end
function Owned.Disarm() armed = nil end

On("OWNED_AUCTIONS_UPDATED", function()
  Owned.Read()
  if Owned.wantCheck then Owned.wantCheck = nil; Owned.Check() end
  notify("rows")
end)
On("AUCTION_CANCELED", function(_, auctionID)
  local rp = reposting[auctionID]
  if rp then reposting[auctionID] = nil; ns.Reposts.Add(rp.id, rp.qty, rp.unit, rp.name) end
  for i, r in ipairs(Owned.rows) do if r.auctionID == auctionID then table.remove(Owned.rows, i); break end end
  notify("canceled", auctionID)
  Owned.Refresh()
end)
-- True when one of your active auctions is for this item (commodity id or item key string).
local function holds(id, ks)
  for _, r in ipairs(Owned.rows) do
    if not r.sold and ((id and r.commodity and r.id == id) or (ks and not r.commodity and KS(r.key) == ks)) then return true end
  end
end
-- Results that arrive late (after the report gave up waiting) or from your own searches still
-- update the statuses, so a row never stays at "--" while its Lowest price is known.
On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id)
  if not id then return end
  if pending[id] then pending[id] = nil; restatus(); notify("rows"); finishReport()
  elseif holds(id) then restatus(); notify("rows") end
end)
On("ITEM_SEARCH_RESULTS_UPDATED", function(_, key)
  if not key then return end
  local ks = KS(key)
  if pending[ks] then restatus(); notify("rows"); itemDone(ks)
  elseif holds(nil, ks) then restatus(); notify("rows") end
end)
On("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() pumpItems() end)
On("AUCTION_HOUSE_SHOW", function()
  local w = ns.hand and ns.hand.settings.watch
  if w and w.onOpen then C_Timer.After(2, function() if ns.Search.IsOpen() then Owned.Refresh(true, true) end end) end
end)
On("AUCTION_HOUSE_CLOSED", function()
  gen = gen + 1
  itemQueue, itemBusy, pending, report, armed = {}, nil, {}, false, nil
end)

return Owned
