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
  local f, i = {}, 0
  for part in (body .. ":"):gmatch("([^:]*):") do i = i + 1; f[i] = part end
  local id = tonumber(f[1])
  if not id then return nil end
  local suffix = tonumber(f[7] or "")
  if suffix == 0 then suffix = nil end
  return id, suffix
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
    byItem[key] = { p = math.floor(each), t = now, n = name or (e and e.n) }
    e = byItem[key]
  end
  if name and not e.n then e.n = name end
end

function V.Get(store, itemID, suffix)
  local byItem = store and itemID and store[itemID]
  return byItem and suffix and byItem[tostring(suffix)] or nil
end

-- Every version seen, cheapest first: { { suffix, p, t, n } }.
function V.List(store, itemID)
  local out = {}
  for k, e in pairs(store and store[itemID] or {}) do
    out[#out + 1] = { suffix = tonumber(k), p = e.p, t = e.t, n = e.n }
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
