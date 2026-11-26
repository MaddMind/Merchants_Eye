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
