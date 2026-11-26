-- Item names, remembered. The game's name lookups return nil until an item's data is loaded and
-- can return nil again later, which made names flick between the name and "item 2589". A name
-- once seen is kept for good (MerchantsEyeDB.names), and each missing item is requested once.
local _, ns = ...
local Items = {}
ns.Items = Items

local session = {}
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
    return name
  end
  if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
    requested[id] = true
    C_Item.RequestLoadItemDataByID(id)
  end
  return nil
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
