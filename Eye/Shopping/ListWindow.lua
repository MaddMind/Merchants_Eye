-- The shopping list window, grouped by what the materials are for, with buying built in.
-- Each recipe has a header with the item it makes, an editable craft count (its materials
-- follow it) and a Buy button for all its materials; each material has its own Buy button, and
-- Buy all works through the whole list. Loose items sit under "Other items".
-- Buying one material: search its live listings, show "buy N for X", Buy asks the auction house
-- for the exact price, Confirm pays it. The buying itself is Merchant's Hand's (ns.Buy, the one
-- purchase path in the addon), so the Buy buttons are only here while Hand's Search & Buy part is
-- on. Nothing is paid without the Confirm click.
-- Opens from the recipe panel's "View list", /meye list, and by itself when the auction house
-- opens with something on the list (never when the list is empty).
local _, ns = ...
local On = ns.Modules.On("shopping")
local W = ns.Widgets
local C = ns.Currency
local LW = {}
ns.ListWindow = LW

local WIDTH, HEIGHT = 460, 520
local HEAD, ROW = 26, 20
local INDENT = 12
local ICON = 18
local COLS = { qty = 44, cost = 74, buy = 44, x = 20 }
local FRESH = 60 -- seconds a live search counts for buying

local frame, content
local heads, mats = {}, {}
local autoOpened, clearArmed = false, false
local queue, qi = nil, 0        -- materials being bought, in order (item ids)
local message = nil             -- last result line ("Bought 17 Copper Ore ...")
local lastNeeds, lastMerged = {}, {}

local function S() return ns.db.settings end
local function listName() return ns.Lists.DEFAULT end

local function itemName(id) return ns.Items.Label(id) end
local function itemIcon(id) return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end
local function itemQuality(id)
  return id and C_Item and C_Item.GetItemInfo and select(3, C_Item.GetItemInfo(id)) or nil
end

local function count(id, bank)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, bank) or 0 end
  return GetItemCount and GetItemCount(id, bank) or 0
end

local function tooltipItem(self)
  if not self.itemID then return end
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetItemByID(self.itemID)
  if self.note then GameTooltip:AddLine(self.note, 1, 0.82, 0, true) end
  GameTooltip:Show()
end

local function simpleTip(self)
  if not self.tip then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
  GameTooltip:Show()
end

-- Buying queue ------------------------------------------------------------------------------
local function current() return queue and queue[qi] end

local step
step = function()
  if not queue then return end
  while queue[qi] and ((lastNeeds[queue[qi]] or 0) <= 0 or not ns.LiveAH.IsCommodity(queue[qi])) do qi = qi + 1 end
  local id = queue[qi]
  if not id then
    queue, qi = nil, 0
    message = message or "Nothing left to buy"
  else
    local need = lastNeeds[id]
    if not ns.LiveAH.Fresh(id, need, FRESH) then ns.LiveAH.Check({ { id = id, qty = need } }, true) end
  end
  LW.Refresh()
end

-- The purchase in progress if it is the list's (Hand's Search & Buy tab buys through ns.Buy too).
local function listOrder()
  local o = ns.Buy.order
  return o and o.from == "list" and o or nil
end
local function cancelOurs() if listOrder() then ns.Buy.Cancel("list") end end

-- Starts buying the given materials (item ids), one after another.
function LW.BuyItems(ids)
  if not ns.LiveAH.IsOpen() then message = "Open the auction house to buy"; LW.Refresh(); return end
  if not ns.Modules.IsOn("buy") then message = ns.Modules.OffMessage("buy"); LW.Refresh(); return end
  if ns.Buy.Busy() then
    message = listOrder() and "Finish the purchase in progress first"
      or "Hand's Search & Buy tab is buying: confirm or cancel it there first"
    LW.Refresh()
    return
  end
  queue, qi, message = {}, 1, nil
  local seen = {}
  for _, id in ipairs(ids) do
    if not seen[id] then seen[id] = true; queue[#queue + 1] = id end
  end
  step()
end

function LW.Stop()
  cancelOurs()
  queue, qi = nil, 0
  LW.Refresh()
end

local function skip()
  cancelOurs()
  qi = qi + 1
  step()
end

-- What the buy popup shows and does for the current material:
-- { id, heading, price, warn, detail, primary = {label, fn}, secondary = {label, fn} } or nil.
local function buyState()
  local o = listOrder()
  if o then
    local st = { id = o.id, heading = o.qty .. " x " .. itemName(o.id) }
    if o.phase == "quoting" then
      st.price = "~" .. C.Coins(o.expected)
      st.detail = "Asking the auction house for the exact price..."
      st.secondary = { "Cancel", function() ns.Buy.Cancel("list") end }
    elseif o.phase == "quoted" then
      st.price = "Pay " .. C.Coins(o.total) .. "?"
      st.cost = o.total
      st.detail = C.Coins(math.ceil(o.total / o.qty)) .. " each. Gold is only spent when you click Confirm."
      if ns.Buy.Rose(o) then
        st.warn = "That is " .. math.floor((o.total / o.expected - 1) * 100 + 0.5) .. "% more than the search showed (" .. C.Coins(o.expected) .. ")."
      end
      st.primary = { "Confirm", function()
        local ok, why = ns.Buy.Confirm("list")
        if not ok then message = why; LW.Refresh() end
      end }
      st.secondary = { "Cancel", function() ns.Buy.Cancel("list") end }
    else
      st.price = C.Coins(o.total)
      st.detail = "Buying..."
    end
    return st
  end
  local id = current()
  if not id then return nil end
  local need = lastNeeds[id] or 0
  local w = ns.LiveAH.Fresh(id, need, FRESH)
  local st = { id = id, heading = need .. " x " .. itemName(id), secondary = { "Skip", skip } }
  if not w then
    st.detail = "Getting the cheapest listings..."
    return st
  end
  if w.bought <= 0 then
    st.detail = "None listed right now."
    return st
  end
  st.heading = w.bought .. " x " .. itemName(id)
  st.price = C.Coins(w.total)
  st.cost = w.total
  st.detail = "From the cheapest listings, about " .. C.Coins(math.ceil(w.total / w.bought)) .. " each."
  if w.bought < need then
    st.warn = "Only " .. w.bought .. " of the " .. need .. " you need are " .. (w.partial and "loaded" or "listed") .. "."
  end
  st.primary = { "Buy", function()
    local ok, why = ns.Buy.StartCommodity(id, w.bought, w.total, "list")
    if not ok then message = why end
    LW.Refresh()
  end }
  return st
end

-- The buy popup: its own window in the middle of the screen, so a price waiting for Confirm
-- cannot be missed.
local popup
local function buildPopup()
  if popup then return end
  popup = W.Panel("MerchantsEyeBuyPopup", UIParent)
  popup:SetSize(380, 212)
  popup:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup:SetClampedToScreen(true)
  popup:SetMovable(true); popup:EnableMouse(true); popup:RegisterForDrag("LeftButton")
  popup:SetScript("OnDragStart", function(self) self:StartMoving() end)
  popup:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  popup:SetBackdropBorderColor(W.C("frame"))
  popup:Hide()
  popup.title = W.Text(popup, "GameFontNormal", "CENTER")
  popup.title:SetPoint("TOP", popup, "TOP", 0, -W.PAD)
  popup.title:SetText("Merchant's Eye: buy from the auction house")
  popup.step = W.Text(popup, "GameFontDisableSmall", "CENTER")
  popup.step:SetPoint("TOP", popup.title, "BOTTOM", 0, -2)
  popup.icon = popup:CreateTexture(nil, "ARTWORK")
  popup.icon:SetSize(36, 36)
  popup.icon:SetPoint("TOPLEFT", popup, "TOPLEFT", W.PAD + 4, -46)
  popup.heading = W.Text(popup, "GameFontHighlightLarge", "LEFT")
  popup.heading:SetPoint("TOPLEFT", popup.icon, "TOPRIGHT", 10, 0)
  popup.heading:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.price = W.Text(popup, "GameFontNormalLarge", "LEFT")
  popup.price:SetPoint("TOPLEFT", popup.heading, "BOTTOMLEFT", 0, -4)
  popup.price:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.detail = W.Text(popup, "GameFontHighlightSmall", "LEFT")
  if popup.detail.SetWordWrap then popup.detail:SetWordWrap(true) end
  popup.detail:SetPoint("TOPLEFT", popup, "TOPLEFT", W.PAD + 4, -92)
  popup.detail:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.warn = W.Text(popup, "GameFontHighlightSmall", "LEFT")
  if popup.warn.SetWordWrap then popup.warn:SetWordWrap(true) end
  popup.warn:SetPoint("TOPLEFT", popup.detail, "BOTTOMLEFT", 0, -4)
  popup.warn:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.warn:SetTextColor(1, 0.35, 0.3)
  popup.gold = W.Text(popup, "GameFontHighlightSmall", "LEFT")
  popup.gold:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", W.PAD + 4, W.PAD + 50)
  popup.gold:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.last = W.Text(popup, "GameFontDisableSmall", "LEFT")
  popup.last:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", W.PAD + 4, W.PAD + 34)
  popup.last:SetPoint("RIGHT", popup, "RIGHT", -W.PAD, 0)
  popup.primary = W.Button(popup, "Buy", 120, function() if popup.primary.run then popup.primary.run() end end)
  popup.primary:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", W.PAD + 4, W.PAD)
  popup.secondary = W.Button(popup, "Skip", 90, function() if popup.secondary.run then popup.secondary.run() end end)
  popup.secondary:SetPoint("LEFT", popup.primary, "RIGHT", 8, 0)
  popup.stop = W.Button(popup, "Stop", 80, function() LW.Stop() end)
  popup.stop:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -W.PAD - 4, W.PAD)
end

local function drawPopup(st)
  buildPopup()
  if not st then popup:Hide(); return end
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(st.id)
  popup.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  popup.step:SetText(queue and #queue > 1 and ("Material " .. qi .. " of " .. #queue) or "")
  popup.heading:SetText(st.heading or "")
  popup.price:SetText(st.price or "")
  popup.detail:SetText(st.detail or "")
  popup.warn:SetText(st.warn or "")
  popup.last:SetText(message or "")
  local gold = GetMoney and GetMoney() or 0
  popup.gold:SetText("You have " .. C.Coins(gold, { compact = 1 }) .. (st.cost and st.cost > gold and "  |cffff5555(not enough)|r" or ""))
  popup.primary:SetShown(st.primary ~= nil)
  if st.primary then popup.primary:SetText(st.primary[1]); popup.primary.run = st.primary[2] end
  popup.secondary:SetShown(st.secondary ~= nil)
  if st.secondary then popup.secondary:SetText(st.secondary[1]); popup.secondary.run = st.secondary[2] end
  popup.stop:SetShown(queue ~= nil and not (listOrder() and listOrder().phase == "buying"))
  popup:Show()
end

function LW.HidePopup() if popup then popup:Hide() end end

-- A purchase counts on the list at once, whoever made it (the list's own Buy, or Hand's Search &
-- Buy tab after "Search in Hand"), so it is not bought twice. It arrives by mail: what a recipe
-- needs (a material, one you chose to craft, or one of its own materials) is kept as a receipt
-- (MerchantsEyeDB.mail) and counted as owned until the bags hold it. What is left after the
-- recipes comes off the "Other items" row, which is bought as listed and never counts what you own.
-- (plan is defined further down.)
local plan
local function record(id, qty, bagBefore)
  local recipeNeed, onRecipe, loose = 0, false, nil
  for _, g in ipairs((plan())) do
    for _, r in ipairs(g.rows) do
      if r.id == id then
        if r.loose then loose = r
        else onRecipe = true; recipeNeed = recipeNeed + (r.crafting and r.make or r.buy) end
      end
    end
  end
  if onRecipe then ns.Lists.AddReceipt(ns.db.mail, id, qty, bagBefore, time()) end
  local rest = qty - recipeNeed
  if loose and rest > 0 then ns.Lists.Set(ns.db.lists, listName(), id, loose.buy - rest) end
end

-- The list's own purchases (Hand's buyer, ns.Buy, reports them here after the watchers).
local function onPurchase(kind, id, extra, o)
  if kind == "bought" then
    message = "Bought " .. o.qty .. " " .. itemName(id) .. ": it is in your mailbox"
    LW.Refresh() -- what is left to buy is lower now
    qi = qi + 1
    step()
  elseif kind == "failed" then
    message = extra
    if queue then step() else LW.Refresh() end -- searches the same material again; stopped: redraws
  else
    LW.Refresh()
  end
end
-- Every purchase, heard before anyone else (so Hand's tab reads what is left after it): it is
-- counted on the list, and the list's Buy buttons follow one started in Hand (greyed while it
-- runs). A purchase in Hand moves the list's queue along when it covered the material it is on.
local function onAnyPurchase(kind, id, extra, o)
  if kind == "bought" and o then record(o.id, o.qty or 1, o.bagBefore) end
  if o and o.from == "list" then return end -- the list's own: onPurchase
  if kind == "bought" and queue then LW.Refresh(); step() -- the material it is on may be done
  elseif frame and frame:IsShown() then LW.Refresh() end
end
-- (Hand's files load after this one, so the listeners are added at login.)
On("PLAYER_LOGIN", function() ns.Buy.Listen("list", onPurchase); ns.Buy.Watch(onAnyPurchase, true) end)

-- Rows --------------------------------------------------------------------------------------
local function buyButton(parent, width, label)
  local b = W.Button(parent, label, width, nil)
  b:SetHeight(18)
  b:SetScript("OnEnter", simpleTip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function headRow(i)
  if heads[i] then return heads[i] end
  local h = CreateFrame("Button", nil, content)
  h:SetHeight(HEAD)
  h.remove = W.IconButton(h, W.MEDIA .. "close", "Remove", nil, COLS.x)
  h.remove:SetSize(COLS.x, COLS.x)
  h.remove:SetPoint("RIGHT", h, "RIGHT", 0, 0)
  h.remove:SetScript("OnClick", function()
    if h.recipeID then ns.Lists.SetCrafts(ns.db.lists, listName(), h.recipeID, 0) end
    LW.Refresh()
  end)
  h.buy = buyButton(h, 62, "Buy all")
  h.buy:SetHeight(20)
  h.buy:SetPoint("RIGHT", h, "RIGHT", -(COLS.x + W.GAP), 0)
  h.buy:SetScript("OnClick", function() LW.BuyItems(h.ids or {}) end)
  h.crafts = W.Edit(h)
  h.crafts:SetSize(40, 18); h.crafts:SetAutoFocus(false); h.crafts:SetNumeric(true); h.crafts:SetJustifyH("CENTER")
  h.crafts:SetPoint("RIGHT", h.buy, "LEFT", -8, 0)
  h.crafts:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  h.crafts:SetScript("OnEscapePressed", function(self) self.recipeID = nil; self:SetText(h.craftsValue or ""); self:ClearFocus() end)
  -- Saved for the recipe it was typed for (noted when the box takes focus, or at the first key),
  -- and only if the number changed, even if a redraw moved this row to another recipe meanwhile.
  h.crafts:SetScript("OnEditFocusGained", function(self) self.recipeID, self.value = h.recipeID, h.craftsValue end)
  h.crafts:SetScript("OnTextChanged", function(self, user)
    if user and not self.recipeID then self.recipeID, self.value = h.recipeID, h.craftsValue end
  end)
  h.crafts:SetScript("OnEditFocusLost", function(self)
    local n, rid = tonumber(self:GetText()), self.recipeID or h.recipeID
    local was = self.recipeID and self.value or h.craftsValue
    self.recipeID, self.value = nil, nil
    if rid and n and n ~= was then
      ns.Lists.SetCrafts(ns.db.lists, listName(), rid, math.max(1, n))
    end
    LW.Refresh()
  end)
  h.label = W.Text(h, "GameFontHighlightSmall", "RIGHT"); h.label:SetText("Crafts")
  h.label:SetPoint("RIGHT", h.crafts, "LEFT", -6, 0)
  -- A recipe is a band across the list, with the item it makes, like Hand's grouped lists.
  h.band = h:CreateTexture(nil, "BACKGROUND"); h.band:SetAllPoints(); h.band:SetColorTexture(W.C("band"))
  h.icon = h:CreateTexture(nil, "ARTWORK"); h.icon:SetSize(ICON + 2, ICON + 2); h.icon:SetPoint("LEFT", h, "LEFT", 2, 0)
  h.name = W.Text(h, "GameFontNormal", "LEFT")
  h.name:SetPoint("LEFT", h.icon, "RIGHT", 6, 0)
  h.name:SetPoint("RIGHT", h.label, "LEFT", -W.GAP, 0)
  h:SetScript("OnEnter", tooltipItem)
  h:SetScript("OnLeave", function() GameTooltip:Hide() end)
  heads[i] = h
  return h
end

local function matRow(i)
  if mats[i] then return mats[i] end
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(ROW)
  r.remove = W.IconButton(r, W.MEDIA .. "close", "Remove", nil, COLS.x)
  r.remove:SetSize(COLS.x, COLS.x)
  r.remove:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.remove:SetScript("OnClick", function() ns.Lists.Set(ns.db.lists, listName(), r.itemID, 0); LW.Refresh() end)
  r.buy = buyButton(r, COLS.buy, "Buy")
  r.buy:SetPoint("RIGHT", r, "RIGHT", -(COLS.x + W.GAP), 0)
  r.buy:SetScript("OnClick", function() LW.BuyItems({ r.itemID }) end)
  -- in the Buy button's place on a vendor good: it is bought at a vendor, not here
  r.vendor = W.Text(r, "GameFontHighlightSmall", "CENTER"); r.vendor:SetWidth(COLS.buy)
  r.vendor:SetPoint("CENTER", r.buy, "CENTER", 0, 0); r.vendor:SetText("Vendor"); r.vendor:SetTextColor(0.6, 0.8, 1)
  r.vendor:Hide()
  r.cost = W.Text(r, nil, "RIGHT"); r.cost:SetWidth(COLS.cost)
  r.cost:SetPoint("RIGHT", r.buy, "LEFT", -W.GAP, 0)
  r.qtyText = W.Text(r, nil, "RIGHT"); r.qtyText:SetWidth(COLS.qty)
  r.qtyText:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP, 0)
  r.qty = W.Edit(r)
  r.qty:SetSize(COLS.qty - 6, 16); r.qty:SetAutoFocus(false); r.qty:SetNumeric(true); r.qty:SetJustifyH("RIGHT")
  r.qty:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP - 2, 0)
  r.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  r.qty:SetScript("OnEscapePressed", function(self) self.itemID = nil; self:SetText(r.qtyValue or ""); self:ClearFocus() end)
  -- as the crafts box: saved for the item it was for when it took focus, and only if changed
  r.qty:SetScript("OnEditFocusGained", function(self) self.itemID, self.value = r.itemID, r.qtyValue end)
  r.qty:SetScript("OnTextChanged", function(self, user)
    if user and not self.itemID then self.itemID, self.value = r.itemID, r.qtyValue end
  end)
  r.qty:SetScript("OnEditFocusLost", function(self)
    local n, id = tonumber(self:GetText()), self.itemID or r.itemID
    local was = self.itemID and self.value or r.qtyValue
    self.itemID, self.value = nil, nil
    if id and n and n ~= was then ns.Lists.Set(ns.db.lists, listName(), id, math.floor(n)) end
    LW.Refresh()
  end)
  -- Craft it / buy it, on materials you know how to make.
  r.toggle = W.Check(r, "Craft", function()
    if r.recipeID and r.itemID then ns.Lists.SetCraft(ns.db.lists, listName(), r.recipeID, r.itemID, not r.crafting) end
    LW.Refresh()
  end)
  r.toggle:SetSize(18, 18)
  r.toggle:SetPoint("RIGHT", r.qtyText, "LEFT", -W.GAP - 34, 0)
  r.toggle:SetScript("OnEnter", simpleTip)
  r.toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints(); r.stripe:SetColorTexture(W.C("stripe"))
  r.hover = r:CreateTexture(nil, "HIGHLIGHT"); r.hover:SetAllPoints(); r.hover:SetColorTexture(W.C("rowHover"))
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(ICON, ICON); r.icon:SetPoint("LEFT", r, "LEFT", INDENT, 0)
  r.name = W.Text(r, nil, "LEFT")
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.name:SetPoint("RIGHT", r.qtyText, "LEFT", -W.GAP - 6, 0)
  -- the name stops short of the Craft/Buy switch when it shows, and sub-materials sit indented
  function r:Arrange(toggle, depth)
    self.toggle:SetShown(toggle)
    self.icon:ClearAllPoints(); self.icon:SetPoint("LEFT", self, "LEFT", INDENT + (depth or 0) * 16, 0)
    self.name:ClearAllPoints(); self.name:SetPoint("LEFT", self.icon, "RIGHT", 6, 0)
    self.name:SetPoint("RIGHT", toggle and self.toggle or self.qtyText, "LEFT", -W.GAP - 6, 0)
  end
  r:SetScript("OnEnter", tooltipItem)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  mats[i] = r
  return r
end

-- Window ------------------------------------------------------------------------------------
local function savePoint()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  if point then S().appearance.listPoint = { point, relPoint, x, y } end
end

local function build()
  if frame then return end
  frame = W.Panel("MerchantsEyeList", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePoint() end)
  frame:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeList") end -- Esc closes it
  frame:SetScript("OnHide", function() cancelOurs(); queue, qi = nil, 0; LW.HidePopup() end)

  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.close:SetScript("OnClick", function() LW.Hide() end)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
  frame.title:SetText("Shopping list")
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)

  -- The list in its own box, as Hand's lists are; the money and the buttons in a box below it.
  local SUMMARY_H = 110
  local box = W.Box(frame)
  box:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 34 + SUMMARY_H)
  frame.box = box
  local head = CreateFrame("Frame", nil, box)
  head:SetHeight(W.LINE)
  head:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
  head:SetPoint("TOPRIGHT", box, "TOPRIGHT", -30, -8)
  head.cost = W.Text(head, "GameFontNormalSmall", "RIGHT"); head.cost:SetWidth(COLS.cost)
  head.cost:SetPoint("RIGHT", head, "RIGHT", -(COLS.x + COLS.buy + 2 * W.GAP), 0); head.cost:SetText("Cost")
  head.qty = W.Text(head, "GameFontNormalSmall", "RIGHT"); head.qty:SetWidth(COLS.qty)
  head.qty:SetPoint("RIGHT", head.cost, "LEFT", -W.GAP, 0); head.qty:SetText("To buy")
  head.name = W.Text(head, "GameFontNormalSmall", "LEFT"); head.name:SetPoint("LEFT", head, "LEFT", 0, 0); head.name:SetText("For / material")
  frame.head = head

  local sf
  sf, content = W.Scroll(box, 8, 28, 30, 6)
  frame.scroll = sf
  -- An empty list says how to fill it, in the box, as the other tabs' empty lists do.
  frame.empty = W.Text(box, "GameFontDisable", "CENTER")
  frame.empty:SetPoint("TOP", box, "TOP", 0, -80)
  frame.empty:SetPoint("LEFT", box, "LEFT", 20, 0); frame.empty:SetPoint("RIGHT", box, "RIGHT", -20, 0)
  if frame.empty.SetWordWrap then frame.empty:SetWordWrap(true) end
  frame.empty:SetText("Nothing on the list yet. Open a profession, pick a recipe and click Add to list.")

  local sum = W.Box(frame)
  sum:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -6)
  sum:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 30)
  frame.summary = sum
  -- Money: what you have, what the list costs, and what is left after buying it.
  frame.gold = W.ValueRow(sum)
  frame.gold:SetPoint("TOPLEFT", sum, "TOPLEFT", 12, -10)
  frame.gold:SetPoint("RIGHT", sum, "RIGHT", -12, 0)
  frame.total = W.ValueRow(sum)
  frame.total:SetPoint("TOPLEFT", frame.gold, "BOTTOMLEFT", 0, -1)
  frame.total:SetPoint("RIGHT", sum, "RIGHT", -12, 0)
  frame.left = W.ValueRow(sum)
  frame.left:SetPoint("TOPLEFT", frame.total, "BOTTOMLEFT", 0, -2)
  -- reads as a sum: your gold, less the list's cost, leaves this (a line above it, as everywhere)
  frame.left.rule = W.Divider(sum)
  frame.left.rule:SetPoint("BOTTOMLEFT", frame.left, "TOPLEFT", 0, 1); frame.left.rule:SetPoint("BOTTOMRIGHT", frame.left, "TOPRIGHT", 0, 1)
  W.Tip(frame.gold, "Your gold", "What this character carries now.")
  W.Tip(frame.total, "The list's cost", "What buying everything still missing should cost: the cheapest listings when the AH has been searched (white), else today's prices (an estimate). Vendor goods are not in it: their price shows on their row.")
  W.Tip(frame.left, "Left after buying", "Your gold less the list's auction house cost (vendor goods not included).")
  frame.left:SetPoint("RIGHT", sum, "RIGHT", -12, 0)
  frame.status = W.Text(sum, "GameFontHighlightSmall")
  if frame.status.SetWordWrap then frame.status:SetWordWrap(true) end
  frame.status:SetPoint("TOPLEFT", frame.left, "BOTTOMLEFT", 0, -4)
  frame.status:SetPoint("RIGHT", sum, "RIGHT", -12, 0)
  frame.status:SetHeight(28)
  frame.status:SetJustifyV("MIDDLE")
  frame.credit = W.Text(sum, "GameFontDisableSmall")
  frame.credit:SetPoint("BOTTOMLEFT", sum, "BOTTOMLEFT", 12, 6)
  frame.credit:SetPoint("RIGHT", sum, "RIGHT", -12, 0)

  frame.buyAll = W.Button(frame, "Buy all", 90, function()
    if queue then LW.Stop() else LW.BuyItems((function()
      local ids = {}
      for _, it in ipairs(lastMerged) do ids[#ids + 1] = it.id end
      return ids
    end)()) end
  end)
  frame.buyAll:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  -- While Hand's Search & Buy part is on: send every material to its Search tab instead of buying here.
  frame.toHand = W.Button(frame, "Search in Hand", 110, function() LW.SearchInHand() end)
  frame.toHand:SetPoint("LEFT", frame.buyAll, "RIGHT", W.GAP, 0)
  frame.clear = W.Button(frame, "Clear", 64, function() LW.Clear() end)
  frame.clear:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
  frame.ledger = W.Button(frame, "Ledger", 70, function() ns.LedgerWindow.Toggle() end)
  frame.ledger:SetPoint("RIGHT", frame.clear, "LEFT", -W.GAP, 0)
  frame.ledger:SetShown(ns.Modules.IsOn("ledger"))

  ns.LiveAH.onUpdate = function() if frame:IsShown() then LW.Refresh() end end
end

local function place()
  if frame.MerchantsEyeEmbedded then return end -- inside the main window, which places itself
  frame:ClearAllPoints()
  local p = S().appearance.listPoint
  if type(p) == "table" and p[1] then
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  elseif ns.LiveAH.IsOpen() and ns.LiveAH.AuxShown() then
    frame:SetPoint("TOPLEFT", _G.aux_frame, "TOPRIGHT", 4, 0)
  elseif ns.LiveAH.IsOpen() and AuctionHouseFrame then
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- The list's plan. Owned = bags (and bank, by setting) plus purchases still in the mailbox;
-- vendor goods are shown but bought at a vendor (never searched or bought on the AH).
plan = function()
  local ownedMap, skipSet, mailMap = {}, {}, {}
  local now = time()
  local function note(id)
    if ownedMap[id] == nil then
      local inMail = ns.Lists.InMail(ns.db.mail, id, count(id, true), now)
      mailMap[id] = inMail
      ownedMap[id] = count(id, S().shopping.includeBank) + inMail
      if ns.Vendor.Steady(id) then skipSet[id] = true end
    end
  end
  -- Materials you know how to craft: their recipe, and whether crafting is the cheaper way.
  local recipes = {}
  local function recipeOf(id)
    if recipes[id] == nil then
      local rid = ns.Professions and ns.Professions.RecipeFor and ns.Professions.RecipeFor(id)
      local m = rid and ns.Professions.Model(rid)
      recipes[id] = (m and not m.unsupported and #m.reagents > 0) and { outputQty = m.outputMin or 1, reagents = m.reagents } or false
    end
    return recipes[id] or nil
  end
  local prices
  local function craftCheaper(id)
    prices = prices or ns.Market.RecipePrices(now)
    local _, how = ns.Crafting.ReagentPrice(prices, id)
    return how == "craft"
  end
  for _, g in ipairs(ns.Lists.Groups(ns.db.lists, listName())) do
    for _, r in ipairs(g.reagents) do
      note(r.id)
      local rec = recipeOf(r.id)
      if rec then for _, sr in ipairs(rec.reagents) do note(sr.id) end end
    end
  end
  local groups, needs = ns.Lists.Plan(ns.db.lists, listName(), ownedMap, skipSet,
    { missingOnly = S().shopping.missingOnly, recipeOf = recipeOf, craftCheaper = craftCheaper })
  -- The vendor goods still to buy (direct materials, and those of materials you craft), to say so.
  local vendorLeft = {}
  for _, g in ipairs(groups) do
    for _, row in ipairs(g.rows) do if row.vendor and row.buy > 0 then vendorLeft[row.id] = true end end
  end
  return groups, needs, mailMap, vendorLeft
end

-- What is left to buy, { {id, qty} } in list order: the same rows the window shows. Hand's own
-- "Shopping list" button reads this too (through MerchantsEyeAPI.GetShoppingNeeds).
function LW.Remaining()
  local groups, needs = plan()
  return ns.Lists.Needs(groups, needs)
end

local function hasItems()
  local groups = plan()
  return #groups > 0
end

local function refresh()
  if not frame then return end
  local now = time()
  local groups, needs, mailMap, vendorLeft = plan()
  local merged = ns.Lists.Needs(groups, needs)
  lastNeeds, lastMerged = needs, merged
  for _, it in ipairs(merged) do ns.LiveAH.Want(it.id, it.qty) end
  local estimate = function(id) return ns.Market.BuyPrice(ns.Market.Quote(id, now)) end
  local canBuy = ns.Modules.IsOn("buy") -- Hand's Search & Buy part does the buying
  local open = ns.LiveAH.IsOpen()
  local busy = ns.Buy.Busy() or queue ~= nil

  local y, hi, mi = 0, 0, 0
  local total, unknown, liveRows = 0, 0, 0
  local function put(f, h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
    f:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
    f:Show()
    y = y + h
  end
  for _, g in ipairs(groups) do
    hi = hi + 1
    local h = headRow(hi)
    h.recipeID, h.itemID, h.craftsValue = g.recipeID, g.outputID, g.crafts
    h.ids = {}
    for _, r in ipairs(g.rows) do if r.buy > 0 and not r.vendor then h.ids[#h.ids + 1] = r.id end end
    h.icon:SetTexture(g.recipeID and itemIcon(g.outputID) or nil)
    if g.recipeID then
      h.name:SetText(itemName(g.outputID))
      if not h.crafts:HasFocus() then h.crafts:SetText(g.crafts) end
      h.crafts:Show(); h.label:Show(); h.remove:Show()
      h.note = (type(g.recipeID) == "string" and g.recipeID:find("^crate:")) and "Materials below fill this many crates"
        or "Materials below are for this many crafts"
    else
      h.name:SetText("Other items")
      h.crafts:Hide(); h.label:Hide(); h.remove:Hide()
      h.note = nil
    end
    h.buy:SetShown(canBuy)
    h.buy:SetEnabled(open and not busy and #h.ids > 0)
    h.buy.tip = open and "Buy every material of this recipe, one after another" or "Open the auction house to buy"
    if y > 0 then y = y + 4 end
    put(h, HEAD)

    local rowsIn = {}
    for _, r in ipairs(g.rows) do rowsIn[#rowsIn + 1] = { id = r.id, qty = r.vendor and 0 or r.buy } end
    local costed = ns.Lists.Cost(rowsIn, ns.LiveAH.results, estimate, now, needs)
    for k, c in ipairs(costed) do
      local row = g.rows[k]
      mi = mi + 1
      local r = matRow(mi)
      r.itemID, r.qtyValue, r.recipeID, r.crafting = row.id, row.buy, g.recipeID, row.crafting
      local isCur = current() == row.id
      r.name:SetText((isCur and "> " or "") .. W.Quality(itemName(row.id), itemQuality(row.id)))
      r:Arrange(row.craftable and g.recipeID ~= nil and not row.sub, row.sub and 1 or 0)
      r.toggle:SetChecked(row.crafting and true or false)
      r.toggle.tip = row.crafting and ("Crafting " .. itemName(row.id) .. ": its materials are on the list. Untick to buy it instead.")
        or ("Tick to craft " .. itemName(row.id) .. ": its materials go on the list instead")
      r.icon:SetTexture(itemIcon(row.id))
      r.stripe:SetShown(k % 2 == 0)
      if row.loose then
        if not r.qty:HasFocus() then r.qty:SetText(row.buy) end
        r.qty:Show(); r.qtyText:Hide(); r.remove:Show()
      else
        r.qtyText:SetText(row.buy)
        local v = row.buy > 0 and 1 or 0.5
        r.qtyText:SetTextColor(v, v, v)
        r.qty:Hide(); r.qtyText:Show(); r.remove:Hide()
      end
      local notes = {}
      if row.crafting then
        r.qtyText:SetText(row.make); r.qtyText:SetTextColor(W.C("gold"))
      end
      if not row.loose then notes[#notes + 1] = "Need " .. row.need .. ", have " .. row.owned .. " counted here" end
      if row.crafting then
        notes[#notes + 1] = "You craft these: " .. row.make .. " to make (" .. row.crafts .. (row.crafts == 1 and " craft" or " crafts") .. "), from the materials below"
      elseif row.sub then
        notes[#notes + 1] = "For crafting " .. itemName(row.parent)
      elseif row.craftable then
        notes[#notes + 1] = "You can craft this: Craft puts its materials on the list instead"
      end
      if (mailMap[row.id] or 0) > 0 then notes[#notes + 1] = mailMap[row.id] .. " bought and waiting in your mailbox" end
      if row.crafting then
        r.cost:SetText("craft"); r.cost:SetTextColor(W.C("gold"))
      elseif row.vendor and row.buy > 0 then
        -- bought at a vendor: its price is shown, outside the auction house total
        local p = ns.Vendor.Price(row.id)
        r.cost:SetText(p and C.Coins(p * row.buy, { compact = 1 }) or "--")
        r.cost:SetTextColor(0.6, 0.8, 1)
        notes[#notes + 1] = "Sold by a vendor" .. (ns.Vendor.Where(row.id) and (" (" .. ns.Vendor.Where(row.id) .. ")") or "")
          .. ": buy it there. Not in the auction house total"
      elseif row.buy == 0 then
        r.cost:SetText("--"); r.cost:SetTextColor(0.5, 0.5, 0.5)
        notes[#notes + 1] = "Nothing to buy"
      elseif c.cost then
        total = total + c.cost
        r.cost:SetText((c.how == "median" and "~" or "") .. C.Coins(c.cost, { compact = 1 }))
        if c.how == "live" and c.short then
          r.cost:SetTextColor(1, 0.5, 0.1)
          notes[#notes + 1] = c.partial and "Only the first listings loaded" or ("The auction house is " .. c.short .. " short")
        elseif c.how == "live" then
          liveRows = liveRows + 1
          r.cost:SetTextColor(1, 1, 1)
          notes[#notes + 1] = "Live price from the cheapest listings"
        else
          r.cost:SetTextColor(0.75, 0.75, 0.75)
          notes[#notes + 1] = c.how == "median" and "Estimate from the median price" or "Estimate from the last scan's lowest price"
        end
      else
        unknown = unknown + 1
        r.cost:SetText("--"); r.cost:SetTextColor(0.75, 0.75, 0.75)
        notes[#notes + 1] = "No price known"
      end
      r.note = table.concat(notes, ". ")
      local commodity = ns.LiveAH.IsCommodity(row.id)
      r.buy:SetShown(canBuy and row.buy > 0 and not row.vendor)
      r.vendor:SetShown(row.vendor and row.buy > 0 or false)
      r.buy:SetEnabled(open and not busy and commodity)
      r.buy.tip = not open and "Open the auction house to buy"
        or (not commodity and "Not sold by the stack: buy it in the auction house window")
        or "Search the cheapest listings, then buy with a Confirm click"
      put(r, ROW)
    end
  end
  for i = hi + 1, #heads do heads[i]:Hide() end
  for i = mi + 1, #mats do mats[i]:Hide() end

  content:SetHeight(math.max(1, y))
  local sf = frame.scroll
  local bar = sf.ScrollBar or (sf.GetName and sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
  if type(bar) == "table" and bar.SetShown then
    local needsBar = y > (sf:GetHeight() or 0) + 1
    bar:SetShown(needsBar)
    if not needsBar then sf:SetVerticalScroll(0) end
  end

  local recipes = #ns.Lists.Groups(ns.db.lists, listName())
  local vendorGoods = 0
  for _ in pairs(vendorLeft) do vendorGoods = vendorGoods + 1 end
  frame.empty:SetShown(#groups == 0)
  frame.head:SetShown(#groups > 0)
  frame.sub:SetText(#groups == 0 and "" -- the box says how to fill it
    or (recipes .. (recipes == 1 and " recipe, " or " recipes, ") .. #merged .. (#merged == 1 and " material" or " materials") .. " to buy"
      .. (vendorGoods > 0 and ("; " .. vendorGoods .. (vendorGoods == 1 and " vendor good" or " vendor goods") .. " to buy at a vendor") or "")))
  frame.total:Set(liveRows > 0 and "Total (live prices in white)" or "Estimated total", C.Coins(total) .. (unknown > 0 and " +?" or ""))
  frame.total:SetShown(#merged > 0)
  local gold = GetMoney and GetMoney() or 0
  frame.gold:Set("Your gold", C.Coins(gold, { compact = 1 }))
  local after = gold - total
  if after >= 0 then
    frame.left:Set("Left after buying", C.Coins(after, { compact = 1 }) .. (unknown > 0 and " or less" or ""), 0.25, 0.85, 0.35)
    frame.left.label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
  else
    frame.left:Set("Short by", C.Coins(-after, { compact = 1 }), 1, 0.35, 0.3)
    frame.left.label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
  end
  frame.left:SetShown(#merged > 0); frame.left.rule:SetShown(#merged > 0)

  -- Buy popup
  local st = buyState()
  drawPopup(st)
  local text = st and "Buying: see the window in the middle of the screen" or nil
  frame.buyAll:SetShown(canBuy)
  frame.buyAll:SetText(queue and "Stop" or "Buy all")
  frame.buyAll:SetEnabled(queue ~= nil or (open and not ns.Buy.Busy() and #merged > 0))
  if clearArmed then
    -- keeps "Click Sure? to empty the list"
  elseif text then
    frame.status:SetText(message and (message .. "\n" .. text) or text)
  elseif ns.Buy.Owner() == "search" then
    -- the Buy buttons are greyed meanwhile, so say why here
    frame.status:SetText("Hand's Search & Buy tab is buying: confirm or cancel it there first")
  elseif message then
    frame.status:SetText(message)
  elseif #merged == 0 then
    frame.status:SetText(#groups > 0 and "You have everything on the list" or "")
  elseif not canBuy and ns.Modules.Blocked() then -- the switch is on, but the old addon keeps Hand off
    frame.status:SetText("Buying is off: the old Merchant's Hand addon is still installed (see /mhand)")
  elseif not canBuy then
    frame.status:SetText("Buying is switched off: turn on \"Hand: Search & Buy\" under Modules in the settings")
  elseif open then
    frame.status:SetText("Buy one material, a recipe's materials, or Buy all")
  else
    frame.status:SetText("Open the auction house to buy")
  end
  frame.clear:SetEnabled(#groups > 0 and not busy)
  frame.toHand:SetShown(ns.Modules.IsOn("buy"))
  frame.toHand:SetEnabled(open and not busy and #merged > 0)
  frame.credit:SetText(table.concat(ns.Sources.Credits(S().sources), "  "))
end

-- Sends what is left to buy to Hand's Search tab (ns.Hand.SearchItems, Hand/Core/Init.lua): one
-- exact search per material, with the quantity filled in. Buying then happens in Hand's window.
-- Nothing while Hand's Search & Buy part is off.
function LW.SearchInHand()
  if not ns.Modules.IsOn("buy") then return false end
  local items = {}
  for _, it in ipairs(LW.Remaining()) do
    items[#items + 1] = { id = it.id, qty = it.qty, name = ns.Items and ns.Items.Name(it.id) or nil }
  end
  if #items == 0 then return false end
  local ok, res, why = pcall(ns.Hand.SearchItems, items)
  if not ok then ns.Diagnostics.Record("Hand.SearchItems", res); message = "Merchant's Hand could not search: /meye status"
  elseif not res then message = why or "Merchant's Hand could not search"
  else message = "Sent " .. #items .. " materials to Merchant's Hand" end
  LW.Refresh()
  return ok and res
end

-- A failure while drawing must not leave the window half drawn without a trace: it is recorded
-- for /meye status.
function LW.Refresh()
  local ok, err = pcall(refresh)
  if not ok then
    ns.Diagnostics.Record("shopping list", err)
    if frame then frame.status:SetText("|cffff5555Something went wrong drawing the list: /meye status shows it|r") end
  end
end

-- The one way a recipe goes on the shopping list, from the game's profession window, the
-- Professions tab and the skill-up planner alike: { recipeID, outputID, crafts, reagents }.
-- Returns a status line for the caller, and the craft count now on the list (0 when nothing went on).
function LW.AddRecipe(entry)
  if not (entry and entry.recipeID and #(entry.reagents or {}) > 0) then
    return "This recipe has no materials to add", 0
  end
  local name, crafts = ns.Lists.AddRecipe(ns.db.lists, ns.Lists.DEFAULT, {
    recipeID = entry.recipeID, outputID = entry.outputID, crafts = entry.crafts or 1, reagents = entry.reagents,
  }, time())
  if LW.IsShown() then LW.Refresh() end
  return crafts .. (crafts == 1 and " craft" or " crafts") .. " on \"" .. name .. "\": View list to see it", crafts
end

-- Two clicks: the first arms it for a few seconds, so a stray click cannot empty the list.
function LW.Clear()
  if not clearArmed then
    clearArmed = true
    frame.clear:SetText("Sure?")
    frame.status:SetText("Click \"Sure?\" to empty the list")
    C_Timer.After(4, function()
      if clearArmed then clearArmed = false; frame.clear:SetText("Clear"); LW.Refresh() end
    end)
    return
  end
  clearArmed = false
  frame.clear:SetText("Clear")
  ns.Lists.Clear(ns.db.lists, listName())
  ns.LiveAH.ClearWants()
  message = nil
  LW.Refresh()
end

function LW.Open()
  build()
  place()
  frame:Show()
  LW.Refresh()
end

function LW.Hide()
  autoOpened = false
  if frame then frame:Hide() end
end

function LW.Toggle()
  if frame and frame:IsShown() then LW.Hide() else LW.Open() end
end

function LW.IsShown() return frame ~= nil and frame:IsShown() end
function LW._mats() return mats end -- for tests

-- Forget a dragged position and go back to docking beside the auction house.
function LW.ResetPosition()
  S().appearance.listPoint = nil
  if frame and frame:IsShown() then place() end
end

On("AUCTION_HOUSE_SHOW", function()
  message = nil
  if LW.IsShown() then place(); LW.Refresh(); return end
  -- Opens with the auction house only when something is on the list.
  if S().shopping.openWithAH and hasItems() then
    if LW.OpenAlone then LW.OpenAlone() else LW.Open() end
    autoOpened = true
  end
end)
-- Closing the auction house closes the list only if it opened by itself and is still its own
-- window: once the player closed it, or it went into the main window's tab, it is theirs.
On("AUCTION_HOUSE_CLOSED", function()
  queue, qi = nil, 0
  local auto = autoOpened
  autoOpened = false
  local alone = LW.IsAlone and LW.IsAlone() or (not LW.IsAlone and LW.IsShown())
  if auto and alone then LW.Hide() elseif LW.IsShown() then LW.Refresh() end
end)
local pending = false
local function soon()
  if pending or not LW.IsShown() then return end
  pending = true
  C_Timer.After(0.2, function() pending = false; LW.Refresh() end)
end
On("GET_ITEM_INFO_RECEIVED", soon)
On("BAG_UPDATE_DELAYED", soon) -- mail collected: receipts resolve against the bags
On("MAIL_INBOX_UPDATE", soon)
On("PLAYER_MONEY", soon) -- the gold line follows spending

return LW
