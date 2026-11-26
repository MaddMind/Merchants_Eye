-- The shopping list window: what is on the "Shopping" list, how many, and what it costs.
-- With the auction house open it shows live prices for the exact quantity (walking the
-- cheapest listings up) and clicking an item searches for it in the game's own auction house
-- window, where the player buys it. Opens from the recipe panel's "View list", /meye list, and
-- by itself when the auction house opens with items on the list (shopping.openWithAH).
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local LW = {}
ns.ListWindow = LW

local WIDTH, HEIGHT = 360, 400
local ROW = 20
local COLS = { qty = 44, cost = 74, x = 20 }

local frame, content
local pool = {}
local autoOpened = false
local clearArmed = false

local function S() return ns.db.settings end
local function listName() return ns.Lists.DEFAULT end

local function itemName(id)
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  return name
end

local function setQty(id, text)
  local n = tonumber(text)
  if n then ns.Lists.Set(ns.db.lists, listName(), id, math.floor(n)) end
  LW.Refresh()
end

local function row(i)
  if pool[i] then return pool[i] end
  local r = CreateFrame("Button", nil, content)
  r:SetHeight(ROW)
  r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
  r.remove:SetSize(COLS.x, COLS.x)
  r.remove:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.remove:SetScript("OnClick", function() ns.Lists.Set(ns.db.lists, listName(), r.itemID, 0); LW.Refresh() end)
  r.cost = W.Text(r, nil, "RIGHT"); r.cost:SetWidth(COLS.cost)
  r.cost:SetPoint("RIGHT", r.remove, "LEFT", -W.GAP, 0)
  r.qty = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
  r.qty:SetSize(COLS.qty - 6, 18); r.qty:SetAutoFocus(false); r.qty:SetNumeric(true); r.qty:SetJustifyH("RIGHT")
  r.qty:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP - 2, 0)
  r.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  r.qty:SetScript("OnEscapePressed", function(self) self:SetText(r.qtyValue or ""); self:ClearFocus() end)
  r.qty:SetScript("OnEditFocusLost", function(self) if tonumber(self:GetText()) ~= r.qtyValue then setQty(r.itemID, self:GetText()) end end)
  r.name = W.Text(r, nil, "LEFT")
  r.name:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.name:SetPoint("RIGHT", r.qty, "LEFT", -W.GAP - 6, 0)
  r:SetScript("OnClick", function(self)
    if ns.LiveAH.ShowInAH(itemName(self.itemID)) then
      frame.status:SetText("Searching the auction house for " .. (itemName(self.itemID) or "item"))
    end
  end)
  r:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetItemByID(self.itemID)
    if self.note then GameTooltip:AddLine(self.note, 1, 0.82, 0, true) end
    GameTooltip:AddLine(ns.LiveAH.IsOpen() and "Click to find it in the auction house"
      or "Open the auction house to search for it", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pool[i] = r
  return r
end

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

  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  frame.close:SetScript("OnClick", function() LW.Hide() end)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)

  local head = CreateFrame("Frame", nil, frame)
  head:SetHeight(W.LINE)
  head:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(W.PAD + 38))
  head:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(W.PAD + 22), -(W.PAD + 38))
  head.cost = W.Text(head, nil, "RIGHT"); head.cost:SetWidth(COLS.cost)
  head.cost:SetPoint("RIGHT", head, "RIGHT", -(COLS.x + W.GAP), 0); head.cost:SetText("Cost")
  head.qty = W.Text(head, nil, "RIGHT"); head.qty:SetWidth(COLS.qty)
  head.qty:SetPoint("RIGHT", head.cost, "LEFT", -W.GAP, 0); head.qty:SetText("Qty")
  head.name = W.Text(head, nil, "LEFT"); head.name:SetPoint("LEFT", head, "LEFT", 0, 0); head.name:SetText("Material")
  for _, k in ipairs({ "name", "qty", "cost" }) do head[k]:SetTextColor(1, 0.82, 0) end
  frame.head = head

  local sf
  sf, content = W.Scroll(frame, W.PAD, W.PAD + 38 + W.LINE + 2, W.PAD + 22, W.PAD + 92)
  frame.scroll = sf

  frame.total = W.ValueRow(frame)
  frame.total:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 72)
  frame.total:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 72)
  frame.status = W.Text(frame, "GameFontDisableSmall")
  frame.status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 56)
  frame.status:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)

  frame.live = W.Button(frame, "Live prices", 100, function() LW.CheckLive() end)
  frame.live:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 24)
  frame.clear = W.Button(frame, "Clear", 70, function() LW.Clear() end)
  frame.clear:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 24)
  frame.export = W.Button(frame, "Export to AHledger", 130, function() LW.Export() end)
  frame.export:SetPoint("RIGHT", frame.clear, "LEFT", -6, 0)

  frame.credit = W.Text(frame, "GameFontDisableSmall")
  frame.credit:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  frame.credit:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)

  ns.LiveAH.onUpdate = function() if frame:IsShown() then LW.Refresh() end end
end

local function place()
  frame:ClearAllPoints()
  local p = S().appearance.listPoint
  if type(p) == "table" and p[1] then
    frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  elseif ns.LiveAH.IsOpen() and AuctionHouseFrame then
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

function LW.Refresh()
  if not frame then return end
  local now = time()
  local items = ns.Lists.Items(ns.db.lists, listName())
  for _, it in ipairs(items) do ns.LiveAH.Want(it.id, it.qty) end
  local estimate = function(id) return ns.Market.BuyPrice(ns.Market.Quote(id, now)) end
  local costed, total, liveCount, unknown = ns.Lists.Cost(items, ns.LiveAH.results, estimate, now)

  local shortCount = 0
  for i, c in ipairs(costed) do
    local r = row(i)
    r.itemID, r.qtyValue, r.note = c.id, c.qty, nil
    r.name:SetText(itemName(c.id) or ("item " .. c.id))
    if not r.qty:HasFocus() then r.qty:SetText(c.qty) end
    if c.cost then
      r.cost:SetText((c.how == "median" and "~" or "") .. C.Format(c.cost, { compact = 1 }))
    else
      r.cost:SetText("--")
    end
    if c.how == "live" and c.short then
      shortCount = shortCount + 1
      r.cost:SetTextColor(1, 0.5, 0.1)
      r.note = c.partial and ("Only the first listings loaded: " .. (c.qty - c.short) .. " of " .. c.qty .. " priced")
        or ("Only " .. (c.qty - c.short) .. " of " .. c.qty .. " listed right now")
    elseif c.how == "live" then
      r.cost:SetTextColor(1, 1, 1)
      r.note = "Live: cheapest listings for " .. c.qty
    else
      r.cost:SetTextColor(0.75, 0.75, 0.75)
      r.note = c.how == "median" and "Estimate from the median price" or (c.how and "Estimate from the last scan's lowest price") or "No price known"
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW)
    r:Show()
  end
  for i = #costed + 1, #pool do pool[i]:Hide() end
  local height = #costed * ROW
  content:SetHeight(math.max(1, height))
  local sf = frame.scroll
  local bar = sf.ScrollBar or (sf.GetName and sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
  if type(bar) == "table" and bar.SetShown then
    local needs = height > (sf:GetHeight() or 0) + 1
    bar:SetShown(needs)
    if not needs then sf:SetVerticalScroll(0) end
  end

  frame.title:SetText("Shopping list")
  local n = #costed
  frame.sub:SetText(n == 0 and "Empty: use \"Add to list\" in a recipe's panel"
    or (n .. (n == 1 and " item" or " items") .. (liveCount > 0 and (", " .. liveCount .. " with live prices") or "")))
  frame.total:Set(liveCount == n and n > 0 and "Total" or "Estimated total",
    C.Format(total) .. (unknown > 0 and " +?" or ""))
  frame.total:SetShown(n > 0)

  local open = ns.LiveAH.IsOpen()
  local pending = ns.LiveAH.Pending()
  if not clearArmed then
    if pending > 0 then
      frame.status:SetText("Checking live prices... " .. pending .. " to go")
    elseif shortCount > 0 then
      frame.status:SetText(shortCount .. (shortCount == 1 and " item has" or " items have") .. " fewer listed than you need (orange)")
    elseif open then
      frame.status:SetText(n > 0 and "Click an item to find it in the auction house" or "")
    else
      frame.status:SetText(n > 0 and "Open the auction house for live prices" or "")
    end
  end
  frame.live:SetEnabled(open and n > 0 and pending == 0)
  frame.export:SetEnabled(n > 0)
  frame.clear:SetEnabled(n > 0)
  frame.credit:SetText(table.concat(ns.Sources.Credits(S().sources), "  "))
end

function LW.CheckLive()
  local items = ns.Lists.Items(ns.db.lists, listName())
  local queued = ns.LiveAH.Check(items)
  if queued == 0 and frame then frame.status:SetText("Nothing to check (only auction house goods sold by the stack are checked)") end
  LW.Refresh()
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
  LW.Refresh()
end

-- The list as an AHledger import line in a copy box (Ctrl+C, then /ahl list import).
function LW.Export()
  local line = ns.Lists.ExportLine(ns.db.lists, listName())
  if not line then return end
  if not frame.copy then
    local box = W.Panel(nil, frame)
    box:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -2)
    box:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -2)
    box:SetHeight(70)
    box.help = W.Text(box, "GameFontDisableSmall")
    box.help:SetPoint("TOPLEFT", box, "TOPLEFT", W.PAD, -10)
    box.help:SetText("Ctrl+C, then type /ahl list import and paste")
    box.edit = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
    box.edit:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", 4, -6)
    box.edit:SetPoint("RIGHT", box, "RIGHT", -W.PAD - 24, 0)
    box.edit:SetHeight(20); box.edit:SetAutoFocus(true)
    box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
    box.close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
    box.close:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 0)
    frame.copy = box
  end
  frame.copy.edit:SetText(line)
  frame.copy:Show()
  frame.copy.edit:SetFocus()
  frame.copy.edit:HighlightText()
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

-- Forget a dragged position and go back to docking beside the auction house.
function LW.ResetPosition()
  S().appearance.listPoint = nil
  if frame and frame:IsShown() then place() end
end

ns.On("AUCTION_HOUSE_SHOW", function()
  if LW.IsShown() then place(); LW.Refresh(); return end
  if S().shopping.openWithAH and #ns.Lists.Items(ns.db.lists, listName()) > 0 then
    LW.Open()
    autoOpened = true
  end
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  if autoOpened then LW.Hide() elseif LW.IsShown() then LW.Refresh() end
end)
local pending = false
local function soon()
  if pending or not LW.IsShown() then return end
  pending = true
  C_Timer.After(0.2, function() pending = false; LW.Refresh() end)
end
ns.On("GET_ITEM_INFO_RECEIVED", soon)

return LW
