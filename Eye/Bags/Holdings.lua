-- What you own across your characters: each character's bags, bank, mailbox and auctions, as
-- last seen. Pure: works on the saved table it is handed (MerchantsEyeDB.holdings), keyed by
-- character ("Name-Realm"), then place, then item ID -> count.
local _, ns = ...
local H = {}
ns.Holdings = H

H.PLACES = { "bags", "bank", "mail", "ah" }
H.PLACE_TEXT = { bags = "Bags", bank = "Bank", mail = "Mail", ah = "On the AH" }

-- Replaces one place's counts for a character. counts: itemID -> count. market: the
-- character's realm and faction ("Realm/Alliance"), kept with it so each is shown on its own.
function H.Set(db, who, place, counts, now, market)
  if not (db and who and H.PLACE_TEXT[place]) then return end
  local c = db[who]
  if not c then c = { seen = {} }; db[who] = c end
  c.seen = c.seen or {}
  local clean = {}
  for id, n in pairs(counts or {}) do if type(id) == "number" and n and n > 0 then clean[id] = n end end
  c[place], c.seen[place] = clean, now
  if market then c.market = market end
end

-- Every item across characters: array of { id, bags, bank, mail, ah, total, chars = { who -> {
-- place -> count } } }, unsorted. keep(who, record): only characters it says yes to (all without).
function H.Items(db, keep)
  local by, out = {}, {}
  for who, c in pairs(db or {}) do
    if not keep or keep(who, c) then
      for _, place in ipairs(H.PLACES) do
        for id, n in pairs(c[place] or {}) do
          local it = by[id]
          if not it then
            it = { id = id, bags = 0, bank = 0, mail = 0, ah = 0, total = 0, chars = {} }
            by[id] = it; out[#out + 1] = it
          end
          it[place], it.total = it[place] + n, it.total + n
          local ch = it.chars[who]
          if not ch then ch = {}; it.chars[who] = ch end
          ch[place] = (ch[place] or 0) + n
        end
      end
    end
  end
  return out
end

-- One item: total and a short "where" text naming characters other than `me`, e.g.
-- "Alt: 5 bank, 2 mail". Returns total, text (nil when only `me` has it).
function H.Where(db, itemID, me)
  local total, parts = 0, {}
  local whos = {}
  for who in pairs(db or {}) do whos[#whos + 1] = who end
  table.sort(whos)
  for _, who in ipairs(whos) do
    local c, bits = db[who], {}
    for _, place in ipairs(H.PLACES) do
      local n = c[place] and c[place][itemID]
      if n and n > 0 then
        total = total + n
        bits[#bits + 1] = n .. " " .. (place == "ah" and "on AH" or place)
      end
    end
    if #bits > 0 and who ~= me then parts[#parts + 1] = (who:match("^[^-]+") or who) .. ": " .. table.concat(bits, ", ") end
  end
  return total, #parts > 0 and table.concat(parts, "; ") or nil
end

-- Forgets a character.
function H.Forget(db, who) if db then db[who] = nil end end

return H
