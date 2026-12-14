-- Feeds the trade ledger from what the game shows. Nothing here buys, sells or opens mail.
--  * Vendor purchases: after BuyMerchantItem, at the open merchant's price.
--  * Vendor sales: after an item is right-clicked into an open merchant (UseContainerItem).
--  * Auction house purchases and sales: from the invoices on auction house mail, whichever addon
--    or window made the trade. They are read when the mailbox lists them, once per mail.
--  * Auctions that come back unsold (expired or cancelled): from the returned item's mail.
--  * Other costs: repairs (Repair All at a merchant, not from the guild bank), postage (mail you
--    send) and flights, at the price the game shows for each.
-- Each is tagged with the logged-in character (who). Auction house mail only reaches the mailbox
-- of the character who bought or posted, so reading it on that character tags the right one.
local _, ns = ...
local On = ns.Modules.On("ledger")
local R = {}
ns.LedgerRecorder = R

local function on() local s = ns.db and ns.db.settings.ledger; return s and s.record end
local function ledger() return ns.db.ledger end
-- "Name Surname-Realm" (Core/Faction.lua: on Forever the realm is the ruleset, "Madd Hellequin-PvP").
function R.Who() return ns.Faction.Who() end

local function itemName(id)
  return (ns.Items and ns.Items.Name(id)) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
end

-- Vendor purchase of `quantity` items (nil: the merchant's default stack) from slot `index`.
function R.VendorBuy(index, quantity)
  if not on() then return end
  local id, unit, stack, price = ns.Vendor.Slot(index)
  if not (id and unit) then return end
  local qty = quantity or stack or 1
  -- from the stack's price, not the rounded-up unit price: 200 arrows for 10c cost 10c, not 2s
  local total = price and math.floor(price * qty / math.max(1, stack or 1) + 0.5) or unit * qty
  if GetMoney and GetMoney() < total then return end -- the game refuses it
  local name = itemName(id)
  if not name then return end
  return ns.Ledger.Add(ledger(), { t = time(), kind = "buy", src = "vendor", id = id, name = name, qty = qty, total = total, who = R.Who() })
end

-- Vendor sale of the item in a bag slot, while a merchant is open.
function R.VendorSell(bag, slot)
  if not on() or not (MerchantFrame and MerchantFrame:IsShown()) then return end
  local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
  if not (info and info.itemID) or info.hasNoValue then return end
  local sell = ns.Unsellable.SellPrice(info.itemID) -- 0 for items vendors refuse
  if not sell or sell <= 0 then return end
  local qty = info.stackCount or 1
  local name = itemName(info.itemID)
  if not name then return end
  local e = ns.Ledger.Add(ledger(), { t = time(), kind = "sell", src = "vendor", id = info.itemID, name = name, qty = qty, total = sell * qty, who = R.Who() })
  return e
end

-- The merchant refused the item just offered (Core/Unsellable.lua): the sale recorded for it
-- never happened. Returns true when an entry was taken back.
function R.UndoVendorSell(id)
  local list, now = ledger().entries, time()
  -- the newest vendor sale of that item in the last few seconds (others may have sold after it)
  for i = #list, math.max(1, #list - 50), -1 do
    local e = list[i]
    if e.kind == "sell" and e.src == "vendor" and e.id == id and math.abs(now - (e.t or 0)) <= 10 then
      table.remove(list, i)
      return true
    end
  end
  return false
end

local function idFromLink(link) return link and tonumber(link:match("item:(%d+)")) end

local function idFromName(name) return ns.Items.IdByName(name) end

-- "Auction expired: %s" -> a Lua pattern that captures the item name.
local function subjectPattern(fmt, fallback)
  fmt = type(fmt) == "string" and fmt or fallback
  local p = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%s", "(.+)")
  return "^" .. p .. "$"
end
-- The deposit an auction that came back unsold lost: amount, exact. Exact when Merchant's Hand
-- posted it (it recorded the deposit); otherwise from the vendor price at Hand's posting
-- duration (24h when Hand is off), so an estimate.
function R.Forfeited(id, qty)
  if not (id and ns.Deposit) then return nil end
  local paid = ns.Poster and ns.Poster.RememberedFor and ns.Poster.RememberedFor(id) or nil
  local post = type(ns.hand) == "table" and ns.hand.settings and ns.hand.settings.post
  return ns.Deposit.Forfeited(id, qty, paid, paid and paid.duration or (post and post.duration) or 3)
end

function R.FailedReason(subject)
  if type(subject) ~= "string" then return nil end
  local name = subject:match(subjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT, "Auction expired: %s"))
  if name then return "expired", name end
  name = subject:match(subjectPattern(AUCTION_REMOVED_MAIL_SUBJECT, "Auction cancelled: %s"))
  if name then return "cancelled", name end
  return nil
end

-- Reads every auction house invoice in the mailbox. Returns how many were new.
function R.ScanMail(now)
  if not on() or not (GetInboxNumItems and GetInboxInvoiceInfo) then return 0 end
  now = now or time()
  local added = 0
  -- identical invoices in the mailbox at once are separate trades: count which copy each one is
  local copies = {}
  local function nth(base, at)
    local list = copies[base] or {}
    copies[base] = list
    local n = 1
    for _, t in ipairs(list) do if math.abs(t - at) < ns.Ledger.SAME_MAIL_SECONDS then n = n + 1 end end
    list[#list + 1] = at
    return n
  end
  for i = 1, GetInboxNumItems() do
    local kind, name, _, bid, _, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(i)
    if (kind == "buyer" or kind == "seller") and name and bid and bid > 0 then
      local daysLeft = GetInboxHeaderInfo and select(7, GetInboxHeaderInfo(i)) or 30
      local receivedAt = math.floor(now - math.max(0, 30 - (daysLeft or 30)) * 86400)
      count = (count and count > 0) and count or 1
      local base = ns.Ledger.InvoiceBase(kind, name, bid, count)
      if ns.Ledger.FirstSight(ledger(), base, receivedAt, now, nth(base, receivedAt)) then
        local id = kind == "buyer" and GetInboxItemLink and idFromLink(GetInboxItemLink(i, 1)) or idFromName(name)
        ns.Ledger.Add(ledger(), { t = receivedAt, kind = kind == "buyer" and "buy" or "sell", src = "ah",
          id = id, name = name, qty = count, total = bid,
          fee = kind == "seller" and (consignment or 0) or 0, deposit = kind == "seller" and (deposit or 0) or 0, who = R.Who() })
        added = added + 1
      end
    elseif not kind and GetInboxHeaderInfo then
      local _, _, _, subject, _, _, daysLeft = GetInboxHeaderInfo(i)
      local reason, subjName = R.FailedReason(subject)
      if reason then
        local receivedAt = math.floor(now - math.max(0, 30 - (daysLeft or 30)) * 86400)
        local iname, id, _, count = nil, nil, nil, nil
        if GetInboxItem then iname, id, _, count = GetInboxItem(i, 1) end
        local name = iname or subjName
        count = (count and count > 0) and count or 1
        local base = table.concat({ "fail", reason, name:lower(), tostring(count) }, "|")
        if ns.Ledger.FirstSight(ledger(), base, receivedAt, now, nth(base, receivedAt)) then
          local fid = id or idFromName(name)
          local dep, exact = R.Forfeited(fid, count)
          ns.Ledger.AddFailed(ledger(), { t = receivedAt, reason = reason, id = fid, name = name, qty = count,
            deposit = dep, depositExact = exact or nil, who = R.Who() })
          added = added + 1
        end
      end
    end
  end
  if added > 0 and ns.LedgerWindow and ns.LedgerWindow.IsShown() then ns.LedgerWindow.Refresh() end
  return added
end

-- The Repair All price, read before the repair happens (the hook runs after it, when it is 0).
local repairCost = 0
local function readRepairCost()
  if GetRepairAllCost then
    local cost, can = GetRepairAllCost()
    repairCost = (can and cost) or 0
  end
end
function R.Repaired(guildBank)
  if not on() or guildBank or repairCost <= 0 then return end
  local x = ns.Ledger.AddExpense(ledger(), { t = time(), kind = "repair", total = repairCost, who = R.Who() })
  repairCost = 0
  return x
end
function R.Posted(price)
  if not on() then return end
  return ns.Ledger.AddExpense(ledger(), { t = time(), kind = "postage", total = price or 0, who = R.Who() })
end
function R.Flew(index)
  if not on() or not TaxiNodeCost then return end
  return ns.Ledger.AddExpense(ledger(), { t = time(), kind = "flight", total = TaxiNodeCost(index) or 0, who = R.Who() })
end

local hooked = false
local function hook()
  if hooked or not hooksecurefunc then return end
  hooked = true
  local function safe(fn) return function(...) local ok, err = pcall(fn, ...); if not ok then ns.Diagnostics.Record("ledger", err) end end end
  if RepairAllItems then hooksecurefunc("RepairAllItems", safe(R.Repaired)) end
  if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", safe(R.Flew)) end
  if SendMail and GetSendMailPrice then
    -- the price is read as the mail goes (the send form still holds it), and counted once the
    -- server says it went: a mail it refuses (no such player) costs nothing
    hooksecurefunc("SendMail", safe(function() R.sending = GetSendMailPrice() end))
  end
  if BuyMerchantItem then
    hooksecurefunc("BuyMerchantItem", function(index, quantity)
      local ok, err = pcall(R.VendorBuy, index, quantity)
      if not ok then ns.Diagnostics.Record("ledger", err) end
    end)
  end
  if C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
      local ok, err = pcall(R.VendorSell, bag, slot)
      if not ok then ns.Diagnostics.Record("ledger", err) end
    end)
  end
end

-- Gold over time, per character, for the report's gold chart.
local function gold()
  if not (GetMoney and ns.db and ns.db.gold) then return end
  local who = R.Who()
  ns.Faction.ClaimLegacy(ns.db.gold, who)
  ns.Report.RecordGold(ns.db.gold, who, GetMoney(), time())
end

On("PLAYER_LOGIN", hook)
On("PLAYER_LOGIN", gold)
On("PLAYER_MONEY", gold)
On("MERCHANT_SHOW", readRepairCost)
On("MAIL_SEND_SUCCESS", function()
  local price = R.sending
  R.sending = nil
  if price then R.Posted(price) end
end)
On("MAIL_FAILED", function() R.sending = nil end)
On("UPDATE_INVENTORY_DURABILITY", function() if MerchantFrame and MerchantFrame:IsShown() then readRepairCost() end end)
On("MAIL_INBOX_UPDATE", function()
  local ok, err = pcall(R.ScanMail)
  if not ok then ns.Diagnostics.Record("ledger", err) end
end)

return R
