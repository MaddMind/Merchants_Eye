-- Feeds ns.Holdings from what the game shows this character: bags (as they change), the bank
-- (while it is open), the mailbox (when it lists its mail) and your auctions (when the auction
-- house lists them). Reads only; opens nothing.
local _, ns = ...
local On = ns.Modules.On("bags")
local HR = {}
ns.HoldingsRecorder = HR

local function who() return ns.LedgerRecorder and ns.LedgerRecorder.Who() or nil end
local function db() return ns.db and ns.db.holdings end

local function scanContainers(ids)
  local counts = {}
  if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return counts end
  for _, bag in ipairs(ids) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
    end
  end
  return counts
end

-- The last bag you carry (with a reagent bag on clients that have one); bank bags follow it.
local function lastBag() return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 end

function HR.Bags()
  local ids = {}
  for b = 0, lastBag() do ids[#ids + 1] = b end
  ns.Holdings.Set(db(), who(), "bags", scanContainers(ids), time(), ns.Faction.CurrentKey())
end

function HR.Bank()
  local first = lastBag() + 1
  local ids = { BANK_CONTAINER or -1 }
  for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do ids[#ids + 1] = b end
  ns.Holdings.Set(db(), who(), "bank", scanContainers(ids), time(), ns.Faction.CurrentKey())
end

function HR.Mail()
  if not (GetInboxNumItems and GetInboxItem) then return end
  local counts = {}
  for i = 1, GetInboxNumItems() do
    for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
      local _, id, _, count = GetInboxItem(i, a)
      if id then counts[id] = (counts[id] or 0) + (count or 1) end
    end
  end
  ns.Holdings.Set(db(), who(), "mail", counts, time(), ns.Faction.CurrentKey())
end

function HR.Auctions()
  if not (C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions and C_AuctionHouse.GetOwnedAuctionInfo) then return end
  local counts = {}
  for i = 1, C_AuctionHouse.GetNumOwnedAuctions() or 0 do
    local a = C_AuctionHouse.GetOwnedAuctionInfo(i)
    -- status 1 is sold (waiting for its mail); only what is still listed counts
    local id = a and a.itemKey and a.itemKey.itemID
    if id and a.status ~= 1 then counts[id] = (counts[id] or 0) + (a.quantity or 1) end
  end
  ns.Holdings.Set(db(), who(), "ah", counts, time(), ns.Faction.CurrentKey())
end

local function safe(name, fn)
  return function()
    local ok, err = pcall(fn)
    if not ok then ns.Diagnostics.Record("holdings " .. name, err) end
    if ns.InventoryWindow and ns.InventoryWindow.IsShown() then pcall(ns.InventoryWindow.Refresh) end
  end
end

local bankOpen = false
On("PLAYER_LOGIN", safe("bags", HR.Bags))
On("BAG_UPDATE_DELAYED", safe("bags", function() HR.Bags(); if bankOpen then HR.Bank() end end))
On("BANKFRAME_OPENED", safe("bank", function() bankOpen = true; HR.Bank() end))
On("BANKFRAME_CLOSED", function() bankOpen = false end)
On("PLAYERBANKSLOTS_CHANGED", safe("bank", function() if bankOpen then HR.Bank() end end))
On("MAIL_INBOX_UPDATE", safe("mail", HR.Mail))
On("OWNED_AUCTIONS_UPDATED", safe("auctions", HR.Auctions))

return HR
