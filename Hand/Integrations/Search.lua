-- Live commodity listings for Hand's tabs. The searching and reading is Eye's (ns.LiveAH, one
-- queue for the shopping list and Hand alike, so their searches never trip over each other);
-- this is the name Hand's code knows it by.
-- results[id] = { tiers = other sellers cheapest first {unitPrice, quantity}, ownQty, ownLowest,
--                 complete, at }. Your own auctions are kept apart: you cannot undercut yourself.
local _, ns = ...
local Live = ns.LiveAH
local Search = {
  results = Live.listings,
  Listen = Live.Listen,   -- fn(id): an item read, or nil when the queue empties or the AH opens/closes
  IsOpen = Live.IsOpen,
  Pending = Live.Pending,
  Read = Live.Read,
  Queue = Live.Queue,     -- (ids, first): first puts them ahead of anything queued
  Forget = Live.Forget,
}
ns.Search = Search

return Search
