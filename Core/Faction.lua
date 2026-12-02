-- Each realm and faction has its own auction house and mail (Alliance and Horde, a normal and a
-- PvP server), so what Eye learns in one never mixes with another. The ledger, the gold log,
-- version prices and pending purchases are kept per market, "Realm/Faction": the logged-in
-- market's set sits in the usual places (db.ledger, ...), the others wait in db.byMarket until a
-- character there logs in. Holdings stay per character, each tagged with its market.
local _, ns = ...
local F = {}
ns.Faction = F

F.SPLIT = { "ledger", "gold", "versions", "mail", "scan", "watchHist" }
-- Everything saved before markets were told apart came from Alliance characters.
F.DEFAULT = "Alliance"

function F.Current()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if f == "Alliance" or f == "Horde" then return f end
  return nil
end

function F.Key(realm, faction)
  if type(realm) ~= "string" or realm == "" or not faction then return nil end
  return realm .. "/" .. faction
end

-- The logged-in character's market, or nil while the realm or faction is not known.
function F.CurrentKey()
  return F.Key(GetRealmName and GetRealmName() or nil, F.Current())
end

local function realmOf(who) return type(who) == "string" and who:match("^[^%-]+%-(.+)$") or nil end

-- A character record's market. Records from before the split have none: their realm comes from
-- the "Name-Realm" key and their faction is the default.
function F.Of(who, c)
  if type(c) == "table" and c.market then return c.market end
  return F.Key(realmOf(who), type(c) == "table" and c.faction or F.DEFAULT)
end

-- Where data saved before the split came from: the realm most of the known characters are on.
function F.LegacyRealm(db)
  local n, best, most = {}, nil, 0
  for _, t in ipairs({ db.holdings or {}, db.gold or {} }) do
    for who in pairs(t) do
      local r = realmOf(who)
      if r then n[r] = (n[r] or 0) + 1; if n[r] > most then best, most = r, n[r] end end
    end
  end
  return best
end

-- Puts `key`'s set in place. Pure apart from the db it is handed. Returns true when it swapped.
function F.Use(db, key)
  if not (db and type(key) == "string") then return false end
  db.byMarket = type(db.byMarket) == "table" and db.byMarket or {}
  if not db.market then
    -- First run with markets: the data in place, and any set aside per faction only, belong to
    -- the realm the characters seen so far are on (else this one).
    local realm = F.LegacyRealm(db) or key:match("^(.*)/[^/]+$")
    db.market = F.Key(realm, db.faction or F.DEFAULT)
    for f, set in pairs(type(db.byFaction) == "table" and db.byFaction or {}) do
      local k = F.Key(realm, f)
      if k and not db.byMarket[k] then db.byMarket[k] = set end
    end
    db.byFaction, db.faction = nil, nil
  end
  if db.market == key then return false end
  local stash = {}
  for _, k in ipairs(F.SPLIT) do stash[k] = db[k] end
  db.byMarket[db.market] = stash
  local take = db.byMarket[key] or {}
  for _, k in ipairs(F.SPLIT) do db[k] = take[k] end
  db.byMarket[key] = nil
  db.market = key
  return true
end

return F
