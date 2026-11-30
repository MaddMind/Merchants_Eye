-- Alliance and Horde have separate auction houses and mailboxes, so what Eye learns on one side
-- never mixes with the other. The ledger, the gold log, version prices and pending purchases are
-- kept per faction: the logged-in faction's set sits in the usual places (db.ledger, ...), the
-- other's waits in db.byFaction until a character of that faction logs in. Holdings stay per
-- character, each tagged with its faction.
local _, ns = ...
local F = {}
ns.Faction = F

F.SPLIT = { "ledger", "gold", "versions", "mail" }
-- Everything saved before factions were told apart came from Alliance characters.
F.DEFAULT = "Alliance"

function F.Current()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if f == "Alliance" or f == "Horde" then return f end
  return nil
end

-- A character record's faction (untagged ones are from before the split).
function F.Of(c) return type(c) == "table" and c.faction or F.DEFAULT end

-- Puts `faction`'s set in place. Pure apart from the db it is handed. Returns true when it swapped.
function F.Use(db, faction)
  if not (db and (faction == "Alliance" or faction == "Horde")) then return false end
  local cur = db.faction or F.DEFAULT
  db.byFaction = type(db.byFaction) == "table" and db.byFaction or {}
  if cur == faction then db.faction = faction; return false end
  local stash = {}
  for _, k in ipairs(F.SPLIT) do stash[k] = db[k] end
  db.byFaction[cur] = stash
  local take = db.byFaction[faction] or {}
  for _, k in ipairs(F.SPLIT) do db[k] = take[k] end
  db.byFaction[faction] = nil
  db.faction = faction
  return true
end

return F
