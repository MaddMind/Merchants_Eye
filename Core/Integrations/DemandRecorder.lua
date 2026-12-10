-- Feeds Demand (Core/Services/Demand.lua) and answers for it: after each full scan Eye reads, notes
-- listed / lowest / buy-a-few for a bounded set of items you care about; on request, says whether
-- the sales pace backs a price and what your own auctions of an item did. Reads only.
--
-- Cost: one pass over at most Demand.MAX_ITEMS items per scan, in its own frame after the scan's
-- read; nothing per tooltip beyond one item's short history line, unpacked once per scan.
local _, ns = ...
local DR = {}
ns.DemandRecorder = DR

local D = ns.Demand
local function hist() return ns.db and ns.db.demand end
local function posts() return ns.db and ns.db.posts end

-- Items worth tracking, most wanted first: the watchlist, your auctions, what your shopping lists
-- need or make, what you sold on the AH lately, what you looked at closely, merchant items that
-- look cheaper than the AH, then what your characters on this market hold.
function DR.Sources(items, now)
  local db = ns.db
  local src = {}
  src[#src + 1] = db.watchlist or {}
  local market = db.market
  local mine, held = {}, {}
  for _, c in pairs(db.holdings or {}) do
    if type(c) == "table" and (not market or not c.market or c.market == market) then
      for id in pairs(c.ah or {}) do mine[id] = true end
      for _, place in ipairs({ "bags", "bank", "mail" }) do
        for id in pairs(c[place] or {}) do held[id] = true end
      end
    end
  end
  src[#src + 1] = mine
  local lists = {}
  for _, l in pairs(db.lists or {}) do
    if type(l) == "table" then
      for id in pairs(l.items or {}) do lists[id] = true end
      for _, g in ipairs(l.groups or {}) do
        if g.outputID then lists[g.outputID] = true end
        for _, r in ipairs(g.reagents or {}) do if r.id then lists[r.id] = true end end
      end
    end
  end
  src[#src + 1] = lists
  local sold = {}
  for _, e in ipairs(db.ledger and db.ledger.entries or {}) do
    if e.kind == "sell" and e.src == "ah" and e.id and now - (e.t or 0) <= 30 * 86400 then sold[e.id] = true end
  end
  src[#src + 1] = sold
  local h = hist()
  src[#src + 1] = h and h.views or {}
  local flips = {}
  local faction = ns.Faction and ns.Faction.Current and ns.Faction.Current()
  for _, m in pairs(faction and db.merchants and db.merchants[faction] or {}) do
    for id, o in pairs(type(m) == "table" and m.offers or {}) do
      local it = items[id]
      if type(o) == "table" and o.p and it and it[2] and it[2] > o.p * 1.05 then flips[id] = true end
    end
  end
  src[#src + 1] = flips
  src[#src + 1] = held
  return src
end

local cache, cacheAt = {}, nil -- itemID -> unpacked points, for the scan at cacheAt

-- After a full scan: one look per tracked item (0 listed when the scan did not see it), a few
-- milliseconds per frame so a long list never makes one long frame.
DR.FRAME_MS = 4
local function clock() return debugprofilestop and debugprofilestop() or (os and os.clock and os.clock() * 1000) or 0 end
local gen = 0
function DR.FromScan(items, now)
  local h = hist()
  if not h then return end
  gen = gen + 1
  local my = gen
  local ids = D.Tracked(DR.Sources(items, now), function(id) return items[id] ~= nil or h.pts[id] ~= nil end)
  local i = 0
  local function step()
    if my ~= gen or hist() ~= h then return end -- a newer scan, or another market's data now
    local t0 = clock()
    while i < #ids do
      i = i + 1
      local id = ids[i]
      local it = items[id]
      if it then D.Record(h, id, now, it[1], it[2], it[3] or it[2]) else D.Record(h, id, now, 0, nil, nil) end
      if i % 20 == 0 and clock() - t0 > DR.FRAME_MS then break end
    end
    if i < #ids and C_Timer and C_Timer.After then C_Timer.After(0, step); return end
    if i < #ids then return step() end
    D.Prune(h, now)
    cache, cacheAt = {}, now
  end
  step()
end

function DR.Points(id)
  local h = hist()
  if not (h and id) then return nil end
  local at = ns.db.scan and ns.db.scan.at
  if at ~= cacheAt then cache, cacheAt = {}, at end
  local p = cache[id]
  if p == nil then
    p = h.pts[id] and D.Unpack(h.pts[id]) or false
    cache[id] = p
  end
  return p or nil
end

-- Does the sales pace back `ask` for this item? Demand.Assess's answer, or nil.
function DR.For(id, ask, now, q)
  now = now or time()
  q = q or (ns.Market and ns.Market.Quote(id, now))
  return D.Assess(q, DR.Points(id), ask, now)
end

-- Your own auctions of this item over the last Demand.OWN_DAYS: Demand.Own's answer, or nil.
-- Kept per item until the ledger or the posts change, or an hour passes (tooltips rebuild often).
local ownCache, ownKey = {}, nil
function DR.Own(id, name, now)
  local l = ns.db and ns.db.ledger
  if not (l and id) then return nil end
  now = now or time()
  local p = posts()
  local k = tostring(l) .. ":" .. #(l.entries or {}) .. ":" .. #(l.failed or {}) .. ":" .. #(p or {}) .. ":" .. math.floor(now / 3600)
  if k ~= ownKey then ownCache, ownKey = {}, k end
  local o = ownCache[id]
  if o == nil then
    o = D.Own(l, p, id, name or (ns.Items and ns.Items.Name(id)), now - D.OWN_DAYS * 86400) or false
    ownCache[id] = o
  end
  return o or nil
end

function DR.View(id) local h = hist(); if h then D.View(h, id, time()) end end

-- A post Merchant's Hand made (Hand/Integrations/Poster.lua).
function DR.Posted(id, each, qty)
  local p = posts()
  if p then D.LogPost(p, { id = id, each = each, qty = qty }, time()) end
end

ns.On("PLAYER_LOGIN", function()
  local VR = ns.VersionRecorder
  if VR then VR.listeners[#VR.listeners + 1] = DR.FromScan end
end)

return DR
