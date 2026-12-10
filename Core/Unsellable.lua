-- Items a vendor refuses although the game gives them a sell price. GetItemInfo's sell price
-- comes from the client's item data, and nothing the client can read (item info, the bag slot's
-- hasNoValue, the tooltip's Sell Price line) knows that the server will refuse the sale: the only
-- sign is the "The merchant doesn't want that item." error after you try. So:
--  * KNOWN: items confirmed in game on WoW Forever (add a line here for each one found).
--  * Your own flags (MerchantsEyeDB.unsellable): /meye nosell <item>, the Below Vendor tab's
--    "Vendors won't buy this" button, and automatically when a merchant refuses one of your items.
--    false there means you said a KNOWN item does sell after all.
-- Every vendor price Eye and Hand read goes through U.SellPrice, so flagged items count as worth
-- nothing to a vendor everywhere (Below Vendor, bag appraisal, inventory value, tooltips,
-- posting floors) without another pass over the market.
local _, ns = ...
local U = {}
ns.Unsellable = U

U.KNOWN = {
  [5530] = true, -- Blinding Powder: shows 1s 25c, vendors refuse it (Aj, 2026-12-10)
}

U.REFUSED_WINDOW = 3 -- seconds between trying to sell an item and the merchant's refusal
U.listeners = {}
local version = 0 -- changes with every flag, so cached rows know to rebuild

local function saved() return ns.db and ns.db.unsellable end

-- Whether vendors refuse the item.
function U.Is(id)
  if type(id) ~= "number" then return false end
  local s = saved()
  local v = s and s[id]
  if v == false then return false end
  if v then return true end
  return U.KNOWN[id] == true
end

-- How it came to be flagged: "known", "user", "auto" or nil.
function U.Why(id)
  if not U.Is(id) then return nil end
  local s = saved()
  local v = s and s[id]
  if type(v) == "table" then return v.by end
  return "known"
end

function U.Version() return version end

-- Flags (on) or clears an item. by: "user" (default) or "auto". Returns true when it changed.
function U.Set(id, on, by)
  local s = saved()
  if not (s and type(id) == "number") then return false end
  if (U.Is(id) and true or false) == (on and true or false) then return false end
  if U.KNOWN[id] then
    if on then s[id] = nil else s[id] = false end -- false: you say it sells after all
  elseif on then
    s[id] = { by = by or "user", t = time and time() or 0 }
  else
    s[id] = nil
  end
  version = version + 1
  if ns.Market and ns.Market.Invalidate then pcall(ns.Market.Invalidate) end
  for _, fn in ipairs(U.listeners) do pcall(fn, id, on) end
  return true
end

-- Every flagged item ID, sorted.
function U.List()
  local out, seen = {}, {}
  local function add(id) if not seen[id] and U.Is(id) then seen[id] = true; out[#out + 1] = id end end
  for id in pairs(U.KNOWN) do add(id) end
  for id in pairs(saved() or {}) do add(id) end
  table.sort(out)
  return out
end

-- What a vendor pays for one (copper): 0 for an item vendors refuse or that has no price, nil
-- while the item's data is not loaded.
function U.SellPrice(id)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not (get and id) then return nil end
  local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(get, id)
  if not (ok and name) then return nil end
  if U.Is(id) then return 0 end
  return tonumber(sell) or 0
end

-- An item ID from what was typed: a link, a number or a name seen before.
function U.Parse(text)
  if type(text) ~= "string" then return nil end
  local id = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$"))
  if id then return id end
  local name = text:match("%[(.-)%]") or text:match("^%s*(.-)%s*$")
  return ns.Items and ns.Items.IdByName(name) or nil
end

-- /meye nosell [item]: flags or clears an item; with no item, lists the flagged ones.
function U.Command(arg)
  local pr = ns.Print or print
  if not arg or arg:match("^%s*$") then
    local names = {}
    for _, id in ipairs(U.List()) do names[#names + 1] = ns.Items.Label(id) end
    pr("vendors won't buy: " .. (#names > 0 and table.concat(names, ", ") or "nothing flagged")
      .. ". /meye nosell <item> flags or clears one.")
    return
  end
  local id = U.Parse(arg)
  if not id then return pr("item not found: shift-click it in, or look at it once first") end
  local on = not U.Is(id)
  U.Set(id, on, "user")
  pr(ns.Items.Label(id) .. (on and ": vendors won't buy it, so it is left out of vendor prices"
    or ": counted at its vendor price again"))
end

-- Seeing a refusal ----------------------------------------------------------------------------

local pending -- { id, at }: the item last offered to an open merchant

local function clock() return (GetTime and GetTime()) or (time and time()) or 0 end
local function merchantOpen() return MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown() end

-- An item in a bag slot was offered to the open merchant (right-click, or picked up to drop).
function U.Offered(bag, slot)
  if not merchantOpen() then return end
  local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
  if info and info.itemID then pending = { id = info.itemID, at = clock() } end
end

local function refusedText()
  return type(ERR_VENDOR_DOESNT_BUY) == "string" and ERR_VENDOR_DOESNT_BUY or "The merchant doesn't want that item."
end

-- UI_ERROR_MESSAGE: a merchant refusing the item just offered flags it.
function U.Error(_, a, b)
  local msg = type(b) == "string" and b or a
  if msg ~= refusedText() or not pending then return end
  local p = pending
  pending = nil
  if clock() - p.at > U.REFUSED_WINDOW then return end
  if ns.LedgerRecorder and ns.LedgerRecorder.UndoVendorSell then pcall(ns.LedgerRecorder.UndoVendorSell, p.id) end
  if U.Set(p.id, true, "auto") and ns.Print then
    ns.Print(ns.Items.Label(p.id) .. ": the merchant refused it, so it is left out of vendor prices from now on"
      .. " (/meye nosell " .. p.id .. " to undo)")
  end
end

local hooked
local function hook()
  if hooked or not hooksecurefunc then return end
  hooked = true
  local function offered(bag, slot) pcall(U.Offered, bag, slot) end
  if C_Container then
    if C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", offered) end
    if C_Container.PickupContainerItem then hooksecurefunc(C_Container, "PickupContainerItem", offered) end
  end
end

if ns.On then
  ns.On("PLAYER_LOGIN", hook)
  ns.On("UI_ERROR_MESSAGE", U.Error)
end

return U
