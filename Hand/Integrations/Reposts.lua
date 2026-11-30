-- Items you cancelled to post again cheaper. A cancelled auction comes back by mail, so the
-- repost waits until the items are in your bags; the Sell tab then lists them first, priced by
-- the repost setting (1 under the lowest other seller, or the same as it).
--   MerchantsHandDB.reposts[itemID] = { qty, unit = price planned at cancel time, name, at }
local _, ns = ...
local Reposts = {}
ns.Reposts = Reposts

local KEEP = 3 * 86400 -- forget a repost after 3 days

local function db()
  if type(MerchantsHandDB) ~= "table" then return nil end
  MerchantsHandDB.reposts = MerchantsHandDB.reposts or {}
  return MerchantsHandDB.reposts
end
local function now() return time and time() or 0 end

-- "undercut" (1 under the lowest other seller, by your undercut amount) or "match".
function Reposts.Mode()
  local w = ns.db and ns.db.settings.watch
  return (w and w.repost == "match") and "match" or "undercut"
end

-- The price to repost at, from the lowest other seller (nil when not checked, false when nobody
-- else sells it: then your own price stands).
function Reposts.PriceFor(row, lowest)
  if not lowest then return row.unit end
  if Reposts.Mode() == "match" then return lowest end
  local by = ns.db and ns.db.settings.post.undercut or 1
  return math.max(1, lowest - by)
end

function Reposts.Add(id, qty, unit, name)
  local d = db()
  if not (d and id and qty and qty > 0) then return end
  local e = d[id] or { qty = 0 }
  e.qty, e.unit, e.name, e.at = e.qty + qty, unit or e.unit, name or e.name, now()
  d[id] = e
end

-- The repost waiting for an item, or nil. Old ones are dropped.
function Reposts.Get(id)
  local d = db()
  local e = d and d[id]
  if e and (e.at or 0) < now() - KEEP then d[id] = nil; return nil end
  return e
end

-- Posting some of it counts against the repost.
function Reposts.Posted(id, qty)
  local e = Reposts.Get(id)
  if not e then return end
  e.qty = e.qty - (qty or 0)
  if e.qty <= 0 then db()[id] = nil end
end

function Reposts.Forget(id) local d = db(); if d then d[id] = nil end end

function Reposts.Count()
  local n = 0
  for id in pairs(db() or {}) do if Reposts.Get(id) then n = n + 1 end end
  return n
end

return Reposts
