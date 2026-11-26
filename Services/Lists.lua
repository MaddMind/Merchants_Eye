-- Saved shopping lists. Pure: works on the table it is given (MerchantsEyeDB.lists).
--   lists[name] = { items = { [itemID] = qty }, order = { itemID, ... }, updated = unix seconds }
local _, ns = ...
local Lists = {}
ns.Lists = Lists

Lists.DEFAULT = "Shopping"
Lists.MAX_QTY = 10000

function Lists.CleanName(name)
  name = tostring(name or ""):gsub("[|:,%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
  if #name > 40 then name = name:sub(1, 40):match("^(.-)%s*$") end
  return name ~= "" and name or Lists.DEFAULT
end

local function get(lists, name)
  name = Lists.CleanName(name)
  local l = lists[name]
  if type(l) ~= "table" then
    l = { items = {}, order = {} }
    lists[name] = l
  end
  return l, name
end

-- Adds quantities to a list, merging items already on it. rows: { {id, buy} } (Shopping rows).
-- Returns the list name used and how many units were added.
function Lists.Add(lists, name, rows, now)
  local l
  l, name = get(lists, name)
  local added = 0
  for _, row in ipairs(rows) do
    local qty = row.buy or row.qty or 0
    if row.id and qty > 0 then
      if not l.items[row.id] then l.order[#l.order + 1] = row.id end
      l.items[row.id] = math.min(Lists.MAX_QTY, (l.items[row.id] or 0) + qty)
      added = added + qty
    end
  end
  l.updated = now
  return name, added
end

-- Sets one item's remaining quantity (0 removes it).
function Lists.Set(lists, name, itemID, qty)
  local l = get(lists, name)
  if qty <= 0 then
    l.items[itemID] = nil
    for i, id in ipairs(l.order) do if id == itemID then table.remove(l.order, i) break end end
  else
    if not l.items[itemID] then l.order[#l.order + 1] = itemID end
    l.items[itemID] = math.min(Lists.MAX_QTY, qty)
  end
end

-- Items in the order they were added: { {id, qty} }.
function Lists.Items(lists, name)
  local l = lists[Lists.CleanName(name)]
  local out = {}
  if not l then return out end
  for _, id in ipairs(l.order) do
    if l.items[id] then out[#out + 1] = { id = id, qty = l.items[id] } end
  end
  return out
end

-- Removes every item from a list (the list itself stays).
function Lists.Clear(lists, name)
  local l = get(lists, name)
  l.items, l.order = {}, {}
end

Lists.LIVE_TTL = 15 * 60 -- a live auction house walk counts as current for 15 minutes

-- Costs a list. items: Lists.Items(...). live[id] = { total, bought, need, sufficient, at } from
-- Depth.Walk over live auction listings; estimate(id) returns (unitPrice, "listing"|"median") or nil.
-- A live walk is used only while fresh and for the same quantity. Returns
--   rows  { {id, qty, cost, how = "live"|"listing"|"median"|nil, short = units not covered,
--           partial = true when the listings were not all loaded, so short may be unloaded} }
--   total (copper, rows with a cost), liveCount, unknown (rows without any price).
function Lists.Cost(items, live, estimate, now)
  local out, total, liveCount, unknown = {}, 0, 0, 0
  for _, it in ipairs(items) do
    local r = { id = it.id, qty = it.qty }
    local w = live and live[it.id]
    if w and w.need == it.qty and now - (w.at or 0) <= Lists.LIVE_TTL then
      r.cost, r.how = w.total, "live"
      if not w.sufficient then r.short, r.partial = it.qty - w.bought, w.partial end
      liveCount = liveCount + 1
    else
      local unit, how = estimate(it.id)
      if unit then r.cost, r.how = unit * it.qty, how end
    end
    if r.cost then total = total + r.cost else unknown = unknown + 1 end
    out[#out + 1] = r
  end
  return out, total, liveCount, unknown
end

-- A line AHledger accepts with /ahl list import: AHL-LIST:1:<name>:<id>x<qty>,...
-- (AHledger keeps at most 100 items and 10000 of each.)
function Lists.ExportLine(lists, name)
  local parts = {}
  for _, it in ipairs(Lists.Items(lists, name)) do
    if #parts < 100 then parts[#parts + 1] = it.id .. "x" .. it.qty end
  end
  if #parts == 0 then return nil end
  return "AHL-LIST:1:" .. Lists.CleanName(name) .. ":" .. table.concat(parts, ",")
end

return Lists
