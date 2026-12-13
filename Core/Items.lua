-- Item names, remembered. The game's name lookups return nil until an item's data is loaded and
-- can return nil again later, which made names flick between the name and "item 2589". A name
-- once seen is kept for good (MerchantsEyeDB.names), and each missing item is requested once.
local _, ns = ...
local Items = {}
ns.Items = Items

local session = {}
local byName -- lowercased name -> item ID, built on first use; Name keeps it up to date
local requested = {}

local function saved() return ns.db and ns.db.names end

-- The item's name, or nil when the game has not loaded it yet (a load is requested once).
function Items.Name(id)
  if not id then return nil end
  local name = session[id] or (saved() and saved()[id])
  if name then return name end
  name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and C_Item and C_Item.GetItemInfo then name = C_Item.GetItemInfo(id) end
  if type(name) == "string" and name ~= "" then
    session[id] = name
    if saved() then saved()[id] = name end
    if byName then byName[name:lower()] = id end
    return name
  end
  if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
    requested[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
  return nil
end

-- An item ID from its name (case-insensitive), from names already seen or the game's item cache.
-- nil when the item is unknown to both.
function Items.IdByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local k = name:lower()
  if not byName then
    byName = {}
    for id, n in pairs(saved() or {}) do byName[n:lower()] = id end
    for id, n in pairs(session) do byName[n:lower()] = id end
  end
  if byName[k] then return byName[k] end
  if C_Item and C_Item.GetItemInfoInstant then
    local id = C_Item.GetItemInfoInstant(name)
    if type(id) == "number" then byName[k] = id; return id end
  end
  return nil
end

-- An item ID from what a player typed: an item link, an item ID, or a name seen before ("[Name]"
-- too). nil when none of those fits. Every command and box that takes an item goes through here.
function Items.Parse(text)
  if type(text) ~= "string" then return nil end
  text = text:match("^%s*(.-)%s*$")
  if text == "" then return nil end
  local id = tonumber(text:match("item:(%d+)") or text:match("^(%d+)$"))
  if id then return id end
  return Items.IdByName(text:match("%[(.-)%]") or text)
end

-- The name, or a placeholder that says it is still loading.
function Items.Label(id)
  return Items.Name(id) or (id and ("Loading item " .. id .. "...")) or "?"
end

-- Item data arriving: keep its name straight away.
ns.On("GET_ITEM_INFO_RECEIVED", function(_, id, ok)
  if id and ok ~= false then requested[id] = nil; Items.Name(id) end
end)

return Items
