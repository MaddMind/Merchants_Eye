-- Random-stat versions of an item ("... of the Eagle", "... of Healing"): the same item ID with a
-- different suffix in its link. Price sources give one price per item ID, mixing every version, so
-- Eye notes the lowest price each version has been listed for when the auction house shows it.
-- store[itemID][suffix] = { p = copper each, t = when seen, n = full name }
local _, ns = ...
local V = {}
ns.Versions = V

V.MERGE_SECONDS = 1800        -- sightings this close together are one look: the lowest wins
V.KEEP_SECONDS = 60 * 86400   -- versions not seen for this long are forgotten

-- The item ID and random suffix ID in an item link or item string, or nil. suffix is nil when the
-- item has none (an ordinary item). Item strings: item:ID:enchant:gem1:gem2:gem3:gem4:suffix:...
function V.FromLink(link)
  if type(link) ~= "string" then return nil end
  local body = link:match("item:([%-%d:]+)")
  if not body then return nil end
  -- Read the first and seventh fields without splitting the whole string: a full scan asks this
  -- of thousands of links, and a table per link was most of the scan's garbage.
  local id = tonumber(body:match("^([^:]*)"))
  if not id then return nil end
  local suffix = tonumber(body:match("^[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:]*)") or "")
  if suffix == 0 then suffix = nil end
  return id, suffix
end

-- Suffix names ("of the Eagle") are the same for every item with that suffix ID, so they are kept
-- once (MerchantsEyeDB.suffixNames) instead of a full name in every entry: that was a third of
-- the saved file. V.Use hands in the table and a way to get an item's base name.
V.names, V.base = nil, nil
function V.Use(names, baseName) V.names, V.base = names, baseName end

-- The suffix part of a full name when it can be kept in V.names; nil when it must stay with the
-- entry (no base name yet, a name that does not start with it, or a suffix ID already named
-- differently).
local function sharedSuffix(itemID, suffix, name)
  if not (V.names and V.base and type(name) == "string") then return nil end
  local base = V.base(itemID)
  if type(base) ~= "string" or base == "" or #name <= #base or name:sub(1, #base) ~= base then return nil end
  local s = (name:sub(#base + 1):gsub("^%s+", ""))
  local key = tostring(suffix)
  local known = V.names[key]
  if known == nil then V.names[key] = s; return s end
  return known == s and s or nil
end

-- An entry's full name: its own, else the base name and the shared suffix name.
function V.FullName(itemID, suffix, e)
  if e and e.n then return e.n end
  local s = V.names and V.names[tostring(suffix)]
  local base = s and V.base and V.base(itemID)
  if s and base then return base .. " " .. s end
  return nil
end

-- Moves names that the shared suffix names can rebuild out of a store's entries. Returns how many.
-- base(id), when given, is used instead of V.base (at login: saved names only, no item requests).
function V.Compact(store, base)
  local n = 0
  local keep = V.base
  if base then V.base = base end
  for id, byItem in pairs(store or {}) do
    for k, e in pairs(byItem) do
      if type(e) == "table" and e.n and sharedSuffix(id, k, e.n) then e.n = nil; n = n + 1 end
    end
  end
  V.base = keep
  return n
end

-- One sighting: the lowest price each for that version in one look at the auction house.
function V.Record(store, itemID, suffix, each, now, name)
  if not (store and itemID and suffix and type(each) == "number" and each > 0) then return end
  local byItem = store[itemID]
  if not byItem then byItem = {}; store[itemID] = byItem end
  local key = tostring(suffix)
  local e = byItem[key]
  if e and now - (e.t or 0) < V.MERGE_SECONDS then
    if each < e.p then e.p = each end
    e.t = now
  else
    byItem[key] = { p = math.floor(each), t = now, n = e and e.n }
    e = byItem[key]
  end
  if name and not e.n and not sharedSuffix(itemID, suffix, name) then e.n = name end
end

function V.Get(store, itemID, suffix)
  local byItem = store and itemID and store[itemID]
  return byItem and suffix and byItem[tostring(suffix)] or nil
end

-- Every version seen, cheapest first: { { suffix, p, t, n } }.
function V.List(store, itemID)
  local out = {}
  for k, e in pairs(store and store[itemID] or {}) do
    out[#out + 1] = { suffix = tonumber(k), p = e.p, t = e.t, n = V.FullName(itemID, k, e) }
  end
  table.sort(out, function(a, b) return a.p < b.p end)
  return out
end

function V.Prune(store, now)
  for id, byItem in pairs(store or {}) do
    for k, e in pairs(byItem) do
      if now - (e.t or 0) > V.KEEP_SECONDS then byItem[k] = nil end
    end
    if next(byItem) == nil then store[id] = nil end
  end
end

-- "of the Eagle" from "Gleaming Dagger of the Eagle" when the base name is known.
function V.SuffixName(full, base)
  if type(full) ~= "string" then return nil end
  if type(base) == "string" and #base > 0 and full:sub(1, #base) == base and #full > #base then
    return (full:sub(#base + 1):gsub("^%s+", ""))
  end
  return full
end

-- "today", "1 day ago", "5 days ago".
function V.Age(t, now)
  local d = math.floor(math.max(0, now - (t or now)) / 86400)
  if d == 0 then return "today" end
  return d == 1 and "1 day ago" or (d .. " days ago")
end

return V
