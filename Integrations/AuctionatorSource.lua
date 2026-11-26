-- Auctionator through its stable external API (Auctionator.API.v1, see its Source/API/v1/README.md).
-- It stores the last scanned lowest price per item and how many days ago it was seen (nil past
-- 21 days). It has no median, quantity or sales pace. Its API raises on bad arguments, so every
-- call is guarded.
local _, ns = ...

local CALLER = "Merchant's Eye"
local DAY = 86400

local function api()
  local A = _G.Auctionator
  return A and A.API and A.API.v1 or nil
end

local Source = {
  id = "auctionator",
  label = "Auctionator",
  credit = nil, -- no attribution terms published
  caps = { minBuyout = true, age = true, disenchant = true },
}

function Source.IsAvailable()
  local v1 = api()
  return v1 ~= nil and type(v1.GetAuctionPriceByItemID) == "function"
end

function Source.GetQuote(itemID, now)
  local v1 = api()
  if not v1 then return nil end
  local ok, price = pcall(v1.GetAuctionPriceByItemID, CALLER, itemID)
  if not ok or type(price) ~= "number" then return nil end
  local okAge, days = pcall(v1.GetAuctionAgeByItemID, CALLER, itemID)
  local updated = nil
  if okAge and type(days) == "number" and now then updated = now - days * DAY end
  return { minBuyout = price, updated = updated }
end

ns.Sources.Register(Source)
