-- What in your bags can go on the auction house: commodities (one row per item, stacks added up)
-- and other items such as gear (one row per bag slot, as each can differ: item level, suffix).
local _, ns = ...
local Bags = {}
ns.Bags = Bags

Bags.LAST_BAG = 5 -- backpack 0, bags 1-4, reagent bag 5 where the client has one

local function itemInfo(id)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local name, link, _, _, _, _, _, stack, _, icon, sell = get(id)
  if name and ns.Unsellable and ns.Unsellable.Is(id) then sell = 0 end -- vendors refuse it: no floor
  return name, link, stack, icon, sell
end
Bags.ItemInfo = itemInfo

-- Commodity: the auction house says so when it can; otherwise items that stack are commodities.
local function isCommodity(loc, stack)
  local AH = C_AuctionHouse
  if AH and AH.GetItemCommodityStatus and Enum and Enum.ItemCommodityStatus then
    local ok, st = pcall(AH.GetItemCommodityStatus, loc)
    if ok and st == Enum.ItemCommodityStatus.Commodity then return true end
    if ok and st == Enum.ItemCommodityStatus.Item then return false end
  end
  return (stack or 1) > 1
end

local function sellable(loc)
  local AH = C_AuctionHouse
  if AH and AH.IsSellItemValid then
    local ok, v = pcall(AH.IsSellItemValid, loc, false)
    if ok then return v and true or false end
  end
  return true
end

-- Rows { uid, id, name, link, icon, count, vendorSell, bag, slot [, item = true, key, ilvl] }, by
-- name. uid tells rows apart: the item ID for a commodity, "i:bag:slot" for an item.
function Bags.Postable(withItems)
  local by, out = {}, {}
  if not (C_Container and ItemLocation) then return out end
  for bag = 0, Bags.LAST_BAG do
    for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID and not info.isBound then
        local id = info.itemID
        local row = by[id]
        if row and not row.items then
          row.count = row.count + (info.stackCount or 1)
        else
          local name, link, stack, icon, sell = itemInfo(id)
          local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
          if not row and isCommodity(loc, stack) then
            if sellable(loc) then
              row = { uid = id, id = id, name = name or info.itemName or ("item " .. id), link = link or info.hyperlink,
                icon = icon or info.iconFileID, count = info.stackCount or 1, vendorSell = sell, bag = bag, slot = slot }
              by[id] = row; out[#out + 1] = row
            else
              by[id] = { count = 0 } -- not postable; remember so later stacks are skipped
            end
          else
            by[id] = by[id] or { items = true }
            if withItems and sellable(loc) then
              local AH = C_AuctionHouse
              local okKey, key = pcall(function() return AH.GetItemKeyFromItem and AH.GetItemKeyFromItem(loc) end)
              local okLvl, ilvl = pcall(function() return C_Item and C_Item.GetCurrentItemLevel and C_Item.GetCurrentItemLevel(loc) end)
              out[#out + 1] = { uid = "i:" .. bag .. ":" .. slot, id = id, item = true,
                key = (okKey and key) or { itemID = id }, ilvl = okLvl and ilvl or nil,
                name = name or info.itemName or ("item " .. id), link = info.hyperlink or link,
                icon = icon or info.iconFileID, count = info.stackCount or 1, vendorSell = sell, bag = bag, slot = slot }
            end
          end
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return (a.ilvl or 0) > (b.ilvl or 0)
  end)
  return out
end

function Bags.Commodities() return Bags.Postable(false) end

-- The name inside an item link ("|cff...|Hitem:...|h[Linen Cloth]|h|r"), or nil.
function Bags.NameFromLink(link)
  local n = type(link) == "string" and link:match("%[(.-)%]")
  return (n and n ~= "") and n or nil
end

-- An item location for the row, checked to still hold that item.
function Bags.Location(row)
  if not (row and ItemLocation) then return nil end
  local info = C_Container.GetContainerItemInfo(row.bag, row.slot)
  if info and info.itemID == row.id then return ItemLocation:CreateFromBagAndSlot(row.bag, row.slot) end
  if row.item then return nil end -- that very piece moved or went: pick it again
  for _, r in ipairs(Bags.Commodities()) do
    if r.id == row.id then row.bag, row.slot = r.bag, r.slot; return ItemLocation:CreateFromBagAndSlot(r.bag, r.slot) end
  end
end

return Bags
