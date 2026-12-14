-- Each character's professions as last seen: skill, cap and the recipes it knows. Pure: works on
-- the saved table it is handed (MerchantsEyeDB.profs), keyed by character as the ledger and the
-- inventory key them (ns.LedgerRecorder.Who()):
--   profs[who] = { market, faction, level, t, list = { [profession] = { skill, max, known = { [spellID] = true },
--     colours = { [spellID] = 0..3 as last seen }, t } } }
-- `known` is filled only when that profession's window has been open on the character; skill and
-- cap are read at every login.
local _, ns = ...
local SK = {}
ns.Skills = SK

local function char(db, who)
  local c = db[who]
  if type(c) ~= "table" then c = { list = {} }; db[who] = c end
  c.list = type(c.list) == "table" and c.list or {}
  return c
end

-- The character's professions now: lines = { { name, skill, max } }. A profession it no longer
-- has (unlearned) is dropped; what was known of the others is kept. meta: { market, faction, level }.
function SK.SetLines(db, who, lines, now, meta)
  if not (type(db) == "table" and who and type(lines) == "table") then return end
  local c = char(db, who)
  local keep = {}
  for _, l in ipairs(lines) do
    if type(l.name) == "string" and type(l.skill) == "number" then
      local p = c.list[l.name] or {}
      p.skill, p.max, p.t = l.skill, l.max or p.max, now
      c.list[l.name] = p
      keep[l.name] = true
    end
  end
  for name in pairs(c.list) do if not keep[name] then c.list[name] = nil end end
  c.t = now
  for k, v in pairs(meta or {}) do c[k] = v end
end

-- One profession seen in its window: skill, cap and every recipe the character knows in it.
-- colours: { [spellID] = the game's colour index (0 orange .. 3 grey) } as the window showed them.
function SK.SetKnown(db, who, prof, skill, max, known, now, colours)
  if not (type(db) == "table" and who and type(prof) == "string") then return end
  local c = char(db, who)
  local p = c.list[prof] or {}
  p.skill, p.max, p.t = skill or p.skill, max or p.max, now
  if type(known) == "table" then p.known = known end
  if type(colours) == "table" then p.colours = colours end
  c.list[prof] = p
end

-- A character's profession record, or nil.
function SK.Get(db, who, prof)
  local c = type(db) == "table" and db[who]
  return type(c) == "table" and type(c.list) == "table" and c.list[prof] or nil
end

-- Who has a profession: { { who, skill, max, known (count, or nil when never opened) } }, best
-- skill first. keep(who, record): only characters it says yes to.
function SK.Who(db, prof, keep)
  local out = {}
  for who, c in pairs(type(db) == "table" and db or {}) do
    local p = type(c) == "table" and type(c.list) == "table" and c.list[prof]
    if p and (not keep or keep(who, c)) then
      local n
      if type(p.known) == "table" then n = 0; for _ in pairs(p.known) do n = n + 1 end end
      out[#out + 1] = { who = who, skill = p.skill, max = p.max, known = n }
    end
  end
  table.sort(out, function(a, b)
    if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) > (b.skill or 0) end
    return a.who < b.who
  end)
  return out
end

-- Whether a character on `market` (nil: any) has `prof`: true, false (characters on it are known
-- and none has it), or nil (no character on it recorded yet, so nothing can be said).
function SK.Has(db, prof, market)
  local seen = false
  for _, c in pairs(type(db) == "table" and db or {}) do
    if type(c) == "table" and (not market or not c.market or c.market == market) then
      seen = true
      if type(c.list) == "table" and c.list[prof] then return true end
    end
  end
  if seen then return false end
  return nil
end

-- Whether any of the kept characters knows the recipe; the first such character's name.
function SK.KnownBy(db, prof, spellID, keep)
  for who, c in pairs(type(db) == "table" and db or {}) do
    local p = type(c) == "table" and type(c.list) == "table" and c.list[prof]
    if p and type(p.known) == "table" and p.known[spellID] and (not keep or keep(who, c)) then return who end
  end
  return nil
end

-- The name to show for a character key ("Madd Hellequin-PvP" -> "Madd Hellequin").
function SK.Name(who) return type(who) == "string" and (who:match("^(.-)%-[^%-]*$") or who) or "?" end

return SK
