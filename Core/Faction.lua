-- Each realm and faction has its own auction house and mail (Alliance and Horde, a normal and a
-- PvP server), so what Eye learns in one never mixes with another. The ledger, the gold log,
-- version prices and pending purchases are kept per market, "Realm/Faction": the logged-in
-- market's set sits in the usual places (db.ledger, ...), the others wait in db.byMarket until a
-- character there logs in. Holdings stay per character, each tagged with its market.
local _, ns = ...
local F = {}
ns.Faction = F

F.SPLIT = { "ledger", "gold", "versions", "mail", "scan", "watchHist", "demand", "posts" }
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

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
end

-- WoW Forever has one "megaserver" per ruleset and unique names across the region: since client
-- 1.60.1 (2026-11-20) GetRealmName() is "" and UnitName() gives the first name only. Each ruleset
-- has its own auction houses, so the ruleset stands in for the realm.
function F.Ruleset()
  local GR, E = C_GameRules, Enum and Enum.GameRule
  if not (GR and E and type(GR.IsGameRuleActive) == "function") then return nil end
  local function on(rule) return rule ~= nil and call(GR.IsGameRuleActive, rule) == true end
  local pvp, rp = on(E.PvPRuleset), on(E.RPRuleset)
  if pvp and rp then return "RPPvP" end
  if pvp then return "PvP" end
  if rp then return "RP" end
  if on(E.HardcoreRuleset) then return "HC" end
  return "PvE"
end

-- The server number in the character's GUID, "Player-6934-0A1B2C3D".
function F.ServerId()
  local guid = call(UnitGUID, "player")
  return type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
end

-- The logged-in character's realm: the ruleset where names are region-wide, else the realm name,
-- else the server number. Nil while none is known yet.
function F.Realm()
  if call(RegionalUniqueNamesEnabled) then
    local r = F.Ruleset()
    if r then return r end
  end
  local name = call(GetRealmName)
  if type(name) == "string" and name ~= "" then return name end
  local rules = F.Ruleset()
  if rules then return rules end
  local id = F.ServerId()
  return id and ("#" .. id) or nil
end

-- "First Surname" where the game has surnames, else the name.
function F.PlayerName()
  local name, second = call(UnitName, "player")
  if type(name) ~= "string" or name == "" then return nil end
  local surname = (type(second) == "string" and second ~= "") and second or nil
  if not surname then
    local _, s = call(UnitFullName, "player")
    -- Where realms exist this second value is the realm, so only take it when realms are gone.
    if type(s) == "string" and s ~= "" and s ~= call(GetRealmName) and s:match("^%a+$") and call(RegionalUniqueNamesEnabled) then
      surname = s
    end
  end
  if not surname then return name end
  local C = Constants and Constants.CharacterNameSeparatorConsts
  local sep = C and type(C.CHARACTERNAME_SURNAME_SEPARATOR) == "string" and C.CHARACTERNAME_SURNAME_SEPARATOR or " "
  return name .. sep .. surname
end

-- "Name Surname-Realm", the key for the logged-in character's gold and holdings.
function F.Who()
  local name, realm = F.PlayerName(), F.Realm()
  return name and (realm and (name .. "-" .. realm) or name) or nil
end

-- The logged-in character's market, or nil while the realm or faction is not known.
function F.CurrentKey()
  return F.Key(F.Realm(), F.Current())
end

-- "PvP/Horde" -> "PvP Horde", for showing which market Eye is on.
function F.Label(key)
  if type(key) ~= "string" then return "unknown" end
  local realm, faction = key:match("^(.*)/([^/]+)$")
  if not realm then return key end
  return realm .. " " .. faction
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

-- Keys saved while the realm name was empty ("Madd-"): one per first name, shared by every
-- character with that first name on any ruleset.
function F.NoRealm(who) return type(who) == "string" and who:match("^[^%-]+%-$") ~= nil end

-- A character with a full key ("Madd Hellequin-PvP") takes over the gold log saved under its first
-- name alone ("Madd-") in this market, so the chart does not count one character twice.
function F.ClaimLegacy(log, who)
  if type(log) ~= "table" or type(who) ~= "string" then return false end
  local first = who:match("^([^%s%-]+)[%s%-]")
  local old = first and (first .. "-")
  if not old or old == who or type(log[old]) ~= "table" then return false end
  local list = log[old]
  for _, r in ipairs(type(log[who]) == "table" and log[who] or {}) do list[#list + 1] = r end
  table.sort(list, function(a, b) return (a.t or 0) < (b.t or 0) end)
  log[who], log[old] = list, nil
  return true
end

-- Splitting and joining market sets by time --------------------------------------------------
local function tOf(r) return type(r) == "table" and (r.t or r.at or r[1]) or nil end
local function splitList(list, cut)
  local a, b = {}, {}
  for _, r in ipairs(type(list) == "table" and list or {}) do
    local t = tonumber(tOf(r))
    if t and t >= cut then b[#b + 1] = r else a[#a + 1] = r end
  end
  return a, b
end
local function splitTimes(map, cut) -- key -> { time, time, ... }
  local a, b = {}, {}
  for k, times in pairs(type(map) == "table" and map or {}) do
    for _, t in ipairs(type(times) == "table" and times or {}) do
      local into = (tonumber(t) or 0) >= cut and b or a
      into[k] = into[k] or {}
      table.insert(into[k], t)
    end
  end
  return a, b
end
local function splitMap(map, cut, depth) -- key -> list (depth 1) or key -> key -> record (depth 2)
  local a, b = {}, {}
  for k, v in pairs(type(map) == "table" and map or {}) do
    if depth == 1 then
      local x, y = splitList(v, cut)
      if #x > 0 then a[k] = x end
      if #y > 0 then b[k] = y end
    elseif depth == 2 then
      for k2, r in pairs(type(v) == "table" and v or {}) do
        local into = (tonumber(tOf(r)) or 0) >= cut and b or a
        into[k] = into[k] or {}
        into[k][k2] = r
      end
    else
      local into = (tonumber(tOf(v)) or 0) >= cut and b or a
      into[k] = v
    end
  end
  return a, b
end

-- One market set (the F.SPLIT keys) cut at time `cut`: what came before, and from then on.
function F.SplitSet(set, cut)
  local a, b = {}, {}
  local l = type(set.ledger) == "table" and set.ledger or {}
  a.ledger, b.ledger = {}, {}
  a.ledger.entries, b.ledger.entries = splitList(l.entries, cut)
  a.ledger.expenses, b.ledger.expenses = splitList(l.expenses, cut)
  a.ledger.failed, b.ledger.failed = splitList(l.failed, cut)
  a.ledger.seen, b.ledger.seen = splitTimes(l.seen, cut)
  a.gold, b.gold = splitMap(set.gold, cut, 1)
  a.watchHist, b.watchHist = splitMap(set.watchHist, cut, 1)
  a.versions, b.versions = splitMap(set.versions, cut, 2)
  a.mail, b.mail = splitMap(set.mail, cut)
  if type(set.scan) == "table" and (tonumber(set.scan.at) or 0) >= cut then b.scan = set.scan else a.scan = set.scan end
  return a, b
end

-- `older` and `newer` (market sets) as one; `newer` wins where both hold the same record.
function F.JoinSets(older, newer)
  older, newer = older or {}, newer or {}
  local out = { ledger = { entries = {}, expenses = {}, failed = {}, seen = {} }, gold = {}, watchHist = {}, versions = {}, mail = {} }
  local byT = function(x, y) return (tonumber(tOf(x)) or 0) < (tonumber(tOf(y)) or 0) end
  for _, set in ipairs({ older, newer }) do
    local l = type(set.ledger) == "table" and set.ledger or {}
    for _, k in ipairs({ "entries", "expenses", "failed" }) do
      for _, r in ipairs(type(l[k]) == "table" and l[k] or {}) do table.insert(out.ledger[k], r) end
    end
    for k, times in pairs(type(l.seen) == "table" and l.seen or {}) do
      out.ledger.seen[k] = out.ledger.seen[k] or {}
      for _, t in ipairs(type(times) == "table" and times or {}) do table.insert(out.ledger.seen[k], t) end
    end
    for _, key in ipairs({ "gold", "watchHist" }) do
      for k, list in pairs(type(set[key]) == "table" and set[key] or {}) do
        out[key][k] = out[key][k] or {}
        for _, r in ipairs(type(list) == "table" and list or {}) do table.insert(out[key][k], r) end
      end
    end
    for id, sfx in pairs(type(set.versions) == "table" and set.versions or {}) do
      out.versions[id] = out.versions[id] or {}
      for k2, r in pairs(type(sfx) == "table" and sfx or {}) do out.versions[id][k2] = r end
    end
    for k, v in pairs(type(set.mail) == "table" and set.mail or {}) do out.mail[k] = v end
    if type(set.scan) == "table" and (not out.scan or (tonumber(set.scan.at) or 0) >= (tonumber(out.scan.at) or 0)) then out.scan = set.scan end
  end
  for _, k in ipairs({ "entries", "expenses" }) do table.sort(out.ledger[k], byT) end
  for _, key in ipairs({ "gold", "watchHist" }) do for _, list in pairs(out[key]) do table.sort(list, byT) end end
  return out
end

-- From client 1.60.1 (2026-11-20) the realm name was empty, so Eye never noticed a change of
-- market: everything since the faction-only split went into the Horde set in place, whichever
-- character earned it. On this account that was PvE (normal) Alliance play, then from
-- 2026-12-04 a new PvP Horde character. This puts each part with its market once: the part
-- before NO_REALM_CUT joins the Alliance set kept aside (as PvE Alliance), the rest is PvP Horde.
F.NO_REALM_CUT = 1796371200 -- 2026-12-04 08:00 UTC, between the last PvE and the first PvP reading
function F.RepairNoRealm(db)
  if db.market or db.faction ~= "Horde" then return false end
  local mixed = false
  for _, t in ipairs({ db.holdings or {}, db.gold or {} }) do
    for who in pairs(t) do if F.NoRealm(who) then mixed = true end end
  end
  if not mixed then return false end
  local inPlace = {}
  for _, k in ipairs(F.SPLIT) do inPlace[k] = db[k] end
  local before, after = F.SplitSet(inPlace, F.NO_REALM_CUT)
  local aside = type(db.byFaction) == "table" and db.byFaction.Alliance or nil
  db.byMarket = type(db.byMarket) == "table" and db.byMarket or {}
  db.byMarket["PvE/Alliance"] = F.JoinSets(aside, before)
  for f, set in pairs(type(db.byFaction) == "table" and db.byFaction or {}) do
    if f ~= "Alliance" and not db.byMarket["PvE/" .. f] then db.byMarket["PvE/" .. f] = set end
  end
  for _, k in ipairs(F.SPLIT) do db[k] = after[k] end
  db.market, db.byFaction, db.faction = "PvP/Horde", nil, nil
  -- Holdings are snapshots that every character refreshes at login (the bank when it is opened);
  -- the merged "Madd-" ones mix several characters, so they go.
  for who in pairs(type(db.holdings) == "table" and db.holdings or {}) do
    if F.NoRealm(who) then db.holdings[who] = nil end
  end
  return true
end

-- Puts `key`'s set in place. Pure apart from the db it is handed. Returns true when it swapped.
function F.Use(db, key)
  if not (db and type(key) == "string") then return false end
  db.byMarket = type(db.byMarket) == "table" and db.byMarket or {}
  F.RepairNoRealm(db)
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
