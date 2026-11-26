-- The shopping list window, grouped by what the materials are for. Each recipe on the list has
-- a header with the item it makes, an editable craft count (its materials follow it) and a
-- Search button; loose items sit under "Other items". With the auction house open, Search and
-- Search all show each material in turn in the game's own auction house window, where the
-- player buys it, and fetch live prices for the exact quantity. It opens from the recipe
-- panel's "View list", /meye list, and by itself when the auction house opens with items on the
-- list (never when the list is empty).
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local LW = {}
ns.ListWindow = LW

local WIDTH, HEIGHT = 400, 440
local HEAD, ROW = 26, 18
local INDENT = 12
local COLS = { qty = 44, cost = 74, x = 20 }

local frame, content
local heads, mats = {}, {}
local autoOpened, clearArmed = false, false
local seq, seqIndex = nil, 0 -- the current step-through search: { {id, qty} }
local lastNeeds, lastMerged = {}, {}

local function S() return ns.db.settings end
local function listName() return ns.Lists.DEFAULT end

local function itemName(id)
  local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if id and not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  return name
end

local function owned(id)
  local bank = S().shopping.includeBank
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, bank) or 0 end
  return GetItemCount and GetItemCount(id, bank) or 0
end

local function tooltipItem(self)
  if not self.itemID then return end
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetItemByID(self.itemID)
  if self.note then GameTooltip:AddLine(self.note, 1, 0.82, 0, true) end
  if self.hint then GameTooltip:AddLine(self.hint, 0.6, 0.6, 0.6, true) end
  GameTooltip:Show()
end

-- Search steps ---------------------------------------------------------------------------
local function showStep()
  local it = seq and seq[seqIndex]
  if not it then
    seq, seqIndex = nil, 0
    if frame then frame.next:Hide(); LW.Refresh() end
    return
  end
  local name = itemName(it.id) or ("item " .. it.id)
  ns.LiveAH.ShowInAH(name)
  frame.next:SetShown(seqIndex < #seq)
  frame.status:SetText(string.format("Showing %d of %d in the auction house: %s (buy %d)", seqIndex, #seq, name, it.qty))
end

-- auxForever has no way for another addon to start a search, so the search goes in a copy
-- box: one paste into aux's search box lists every item at once.
local function auxSearch(list)
  local names, missing = {}, 0
  for _, it in ipairs(list) do
    local n = itemName(it.id)
    if n then names[#names + 1] = n else missing = missing + 1 end
  end
  local query, skipped = ns.Lists.AuxQuery(names)
  if not query then
    frame.status:SetText("Item names are still loading: try again in a moment")
    return
  end
  LW.ShowCopy(query, "Ctrl+C, click aux's search box, Ctrl+A, Ctrl+V, Enter")
  local left = missing + #skipped
  frame.status:SetText(#names - #skipped .. " items in one aux search" .. (left > 0 and (" (" .. left .. " left out: name not loaded or unusable)") or ""))
end

-- Searches the given items ({id, qty}, qty = the whole list's need): all at once in auxForever
-- when it is open, else one after another in the game's own auction house window. Live prices
-- for all of them load either way.
function LW.Search(items)
  if not ns.LiveAH.IsOpen() then
    frame.status:SetText("Open the auction house to search")
    return
  end
  local list = {}
  for _, it in ipairs(items) do if it.qty > 0 then list[#list + 1] = it end end
  if #list == 0 then
    frame.status:SetText("Nothing left to buy here")
    return
  end
  if ns.LiveAH.AuxShown() then
    -- aux shows the prices itself; our own queries could cut into its search, so none are sent.
    seq, seqIndex = nil, 0
    frame.next:Hide()
    auxSearch(list)
    return
  end
  ns.LiveAH.Check(list)
  seq, seqIndex = list, 1
  showStep()
end

function LW.Next()
  if not seq then return end
  seqIndex = seqIndex + 1
  showStep()
end

-- Rows --------------------------------------------------------------------------------------
local function headRow(i)
  if heads[i] then return heads[i] end
  local h = CreateFrame("Button", nil, content)
  h:SetHeight(HEAD)
  h.remove = CreateFrame("Button", nil, h, "UIPanelCloseButton")
  h.remove:SetSize(COLS.x, COLS.x)
  h.remove:SetPoint("RIGHT", h, "RIGHT", 0, 0)
  h.remove:SetScript("OnClick", function()
    if h.recipeID then ns.Lists.SetCrafts(ns.db.lists, listName(), h.recipeID, 0) end
    LW.Refresh()
  end)
  h.search = W.Button(h, "Search", 62, function() LW.Search(h.items or {}) end)
  h.search:SetPoint("RIGHT", h.remove, "LEFT", -4, 0)
  h.crafts = CreateFrame("EditBox", nil, h, "InputBoxTemplate")
  h.crafts:SetSize(40, 18); h.crafts:SetAutoFocus(false); h.crafts:SetNumeric(true); h.crafts:SetJustifyH("CENTER")
  h.crafts:SetPoint("RIGHT", h.search, "LEFT", -8, 0)
  h.crafts:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  h.crafts:SetScript("OnEscapePressed", function(self) self:SetText(h.craftsValue or ""); self:ClearFocus() end)
  h.crafts:SetScript("OnEditFocusLost", function(self)
    local n = tonumber(self:GetText())
    if h.recipeID and n and n ~= h.craftsValue then
      ns.Lists.SetCrafts(ns.db.lists, listName(), h.recipeID, math.max(1, n))
    end
    LW.Refresh()
  end)
  h.label = W.Text(h, "GameFontHighlightSmall", "RIGHT"); h.label:SetText("Crafts")
  h.label:SetPoint("RIGHT", h.crafts, "LEFT", -6, 0)
  h.name = W.Text(h, "GameFontNormal", "LEFT")
  h.name:SetPoint("LEFT", h, "LEFT", 0, 0)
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
  r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
  r.remove:SetSize(COLS.x, COLS.x)
  r.remove:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.remove:SetScript("OnClick", function() ns.Lists.Set(ns.db.lists, listName(), r.itemID, 0); LW.Refresh() end)
  r.cost = W.Text(r, nil, "RIGHT"); r.cost:SetWidth(COLS.cost)
  r.cost:SetPoint("RIGHT", r, "RIGHT", -(COLS.x + W.GAP), 0)
  r.qtyText = W.Text(r, nil, "RIGHT"); r.qtyText:SetWidth(COLS.qty)
  r.qtyText:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP, 0)
  r.qty = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
  r.qty:SetSize(COLS.qty - 6, 16); r.qty:SetAutoFocus(false); r.qty:SetNumeric(true); r.qty:SetJustifyH("RIGHT")
  r.qty:SetPoint("RIGHT", r.cost, "LEFT", -W.GAP - 2, 0)
  r.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  r.qty:SetScript("OnEscapePressed", function(self) self:SetText(r.qtyValue or ""); self:ClearFocus() end)
  r.qty:SetScript("OnEditFocusLost", function(self)
    local n = tonumber(self:GetText())
    if n and n ~= r.qtyValue then ns.Lists.Set(ns.db.lists, listName(), r.itemID, math.floor(n)) end
    LW.Refresh()
  end)
  r.name = W.Text(r, nil, "LEFT")
  r.name:SetPoint("LEFT", r, "LEFT", INDENT, 0)
  r.name:SetPoint("RIGHT", r.qtyText, "LEFT", -W.GAP - 6, 0)
  r:SetScript("OnClick", function(self)
    if not self.itemID then return end
    LW.Search({ { id = self.itemID, qty = lastNeeds[self.itemID] or 0 } })
  end)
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

  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  frame.close:SetScript("OnClick", function() LW.Hide() end)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetPoint("RIGHT", frame.close, "LEFT", -2, 0)
  frame.title:SetText("Shopping list")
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
  head.qty:SetPoint("RIGHT", head.cost, "LEFT", -W.GAP, 0); head.qty:SetText("Buy")
  head.name = W.Text(head, nil, "LEFT"); head.name:SetPoint("LEFT", head, "LEFT", 0, 0); head.name:SetText("For / material")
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

  frame.searchAll = W.Button(frame, "Search all", 100, function() LW.Search(lastMerged) end)
  frame.searchAll:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 24)
  frame.next = W.Button(frame, "Next item", 80, function() LW.Next() end)
  frame.next:SetPoint("LEFT", frame.searchAll, "RIGHT", 6, 0)
  frame.next:Hide()
  frame.clear = W.Button(frame, "Clear", 70, function() LW.Clear() end)
  frame.clear:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 24)
  frame.export = W.Button(frame, "AHL export", 84, function() LW.Export() end)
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
  elseif ns.LiveAH.IsOpen() and ns.LiveAH.AuxShown() then
    frame:SetPoint("TOPLEFT", _G.aux_frame, "TOPRIGHT", 4, 0)
  elseif ns.LiveAH.IsOpen() and AuctionHouseFrame then
    frame:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- The list's plan: groups and the merged quantities to buy. Vendor goods are left off.
local function plan()
  local ownedMap, skip = {}, {}
  local function note(id)
    if ownedMap[id] == nil then
      ownedMap[id] = owned(id)
      if ns.Vendor.Price(id) then skip[id] = true end
    end
  end
  for _, g in ipairs(ns.Lists.Groups(ns.db.lists, listName())) do
    for _, r in ipairs(g.reagents) do note(r.id) end
  end
  return ns.Lists.Plan(ns.db.lists, listName(), ownedMap, skip, { missingOnly = S().shopping.missingOnly })
end

local function hasItems()
  local groups = plan()
  return #groups > 0
end

function LW.Refresh()
  if not frame then return end
  local now = time()
  local groups, needs = plan()
  local merged = ns.Lists.Needs(groups, needs)
  lastNeeds, lastMerged = needs, merged
  for _, it in ipairs(merged) do ns.LiveAH.Want(it.id, it.qty) end
  local estimate = function(id) return ns.Market.BuyPrice(ns.Market.Quote(id, now)) end
  local open = ns.LiveAH.IsOpen()

  local y, hi, mi = 0, 0, 0
  local total, unknown, liveRows, shortIDs = 0, 0, 0, {}
  local function place_(f, h)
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
    h.items = {}
    for _, r in ipairs(g.rows) do
      if r.buy > 0 then h.items[#h.items + 1] = { id = r.id, qty = needs[r.id] or r.buy } end
    end
    if g.recipeID then
      h.name:SetText(itemName(g.outputID) or ("Recipe " .. g.recipeID))
      if not h.crafts:HasFocus() then h.crafts:SetText(g.crafts) end
      h.crafts:Show(); h.label:Show(); h.remove:Show()
      h.hint = "Materials below are for this many crafts"
    else
      h.name:SetText("Other items")
      h.crafts:Hide(); h.label:Hide(); h.remove:Hide()
    end
    h.search:SetEnabled(open and #h.items > 0)
    if y > 0 then y = y + 4 end
    place_(h, HEAD)

    local rowsIn = {}
    for _, r in ipairs(g.rows) do rowsIn[#rowsIn + 1] = { id = r.id, qty = r.buy } end
    local costed = ns.Lists.Cost(rowsIn, ns.LiveAH.results, estimate, now, needs)
    for k, c in ipairs(costed) do
      local row = g.rows[k]
      mi = mi + 1
      local r = matRow(mi)
      r.itemID, r.qtyValue = row.id, row.buy
      r.name:SetText(itemName(row.id) or ("item " .. row.id))
      if row.loose then
        if not r.qty:HasFocus() then r.qty:SetText(row.buy) end
        r.qty:Show(); r.qtyText:Hide(); r.remove:Show()
      else
        r.qtyText:SetText(row.buy)
        r.qtyText:SetTextColor(row.buy > 0 and 1 or 0.5, row.buy > 0 and 1 or 0.5, row.buy > 0 and 1 or 0.5)
        r.qty:Hide(); r.qtyText:Show(); r.remove:Hide()
      end
      local note = row.loose and nil or ("Need " .. row.need .. ", have " .. row.owned .. " counted here")
      if row.buy == 0 then
        r.cost:SetText("--"); r.cost:SetTextColor(0.5, 0.5, 0.5)
        note = (note and note .. ". " or "") .. "Nothing to buy"
      elseif c.cost then
        total = total + c.cost
        r.cost:SetText((c.how == "median" and "~" or "") .. C.Format(c.cost, { compact = 1 }))
        if c.how == "live" and c.short then
          shortIDs[row.id] = true
          r.cost:SetTextColor(1, 0.5, 0.1)
          note = (note and note .. ". " or "") .. (c.partial and "Only the first listings loaded" or ("The auction house is " .. c.short .. " short of the list's total"))
        elseif c.how == "live" then
          liveRows = liveRows + 1
          r.cost:SetTextColor(1, 1, 1)
          note = (note and note .. ". " or "") .. "Live price from the cheapest listings"
        else
          r.cost:SetTextColor(0.75, 0.75, 0.75)
          note = (note and note .. ". " or "") .. (c.how == "median" and "Estimate from the median price" or "Estimate from the last scan's lowest price")
        end
      else
        unknown = unknown + 1
        r.cost:SetText("--"); r.cost:SetTextColor(0.75, 0.75, 0.75)
        note = (note and note .. ". " or "") .. "No price known"
      end
      r.note = note
      r.hint = open and "Click to find it in the auction house" or "Open the auction house to search for it"
      place_(r, ROW)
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
  local shortCount = 0
  for _ in pairs(shortIDs) do shortCount = shortCount + 1 end
  if #groups == 0 then
    frame.sub:SetText("Empty: use \"Add to list\" in a recipe's panel")
  else
    frame.sub:SetText(recipes .. (recipes == 1 and " recipe, " or " recipes, ") .. #merged .. " materials to buy")
  end
  frame.total:Set(liveRows > 0 and "Total (live where shown in white)" or "Estimated total", C.Format(total) .. (unknown > 0 and " +?" or ""))
  frame.total:SetShown(#merged > 0)

  if not clearArmed and not seq then
    local pending = ns.LiveAH.Pending()
    if pending > 0 then
      frame.status:SetText("Checking live prices... " .. pending .. " to go")
    elseif shortCount > 0 then
      frame.status:SetText(shortCount .. (shortCount == 1 and " material has" or " materials have") .. " fewer listed than you need (orange)")
    elseif #merged == 0 then
      frame.status:SetText(#groups > 0 and "You have everything on the list" or "")
    elseif open then
      frame.status:SetText(ns.LiveAH.AuxShown() and "Search or Search all gives one aux search for every material"
        or "Search a recipe, Search all, or click one material")
    else
      frame.status:SetText("Open the auction house to search and get live prices")
    end
  end
  frame.searchAll:SetEnabled(open and #merged > 0)
  frame.export:SetEnabled(#merged > 0)
  frame.clear:SetEnabled(#groups > 0)
  frame.credit:SetText(table.concat(ns.Sources.Credits(S().sources), "  "))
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
  seq, seqIndex = nil, 0
  frame.next:Hide()
  ns.Lists.Clear(ns.db.lists, listName())
  ns.LiveAH.ClearWants()
  LW.Refresh()
end

-- What is still to buy, as an AHledger import line in a copy box (Ctrl+C, /ahl list import).
function LW.Export()
  local line = ns.Lists.ExportLine(ns.db.lists, listName(), lastMerged)
  if not line then return end
  LW.ShowCopy(line, "Ctrl+C, then type /ahl list import and paste")
end

-- A copy box under the window with text selected for Ctrl+C.
function LW.ShowCopy(text, help)
  if not frame.copy then
    local box = W.Panel(nil, frame)
    box:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -2)
    box:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", 0, -2)
    box:SetHeight(70)
    box.help = W.Text(box, "GameFontDisableSmall")
    box.help:SetPoint("TOPLEFT", box, "TOPLEFT", W.PAD, -10)
    box.edit = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
    box.edit:SetPoint("TOPLEFT", box.help, "BOTTOMLEFT", 4, -6)
    box.edit:SetPoint("RIGHT", box, "RIGHT", -W.PAD - 24, 0)
    box.edit:SetHeight(20); box.edit:SetAutoFocus(true)
    box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
    box.close = CreateFrame("Button", nil, box, "UIPanelCloseButton")
    box.close:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 0)
    frame.copy = box
  end
  frame.copy.help:SetText(help)
  frame.copy.edit:SetText(text)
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
  seq, seqIndex = nil, 0
  if frame then frame.next:Hide(); frame:Hide() end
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
  -- Opens with the auction house only when something is on the list.
  if S().shopping.openWithAH and hasItems() then
    LW.Open()
    autoOpened = true
  end
end)
ns.On("AUCTION_HOUSE_CLOSED", function()
  seq, seqIndex = nil, 0
  if frame then frame.next:Hide() end
  if autoOpened then LW.Hide() elseif LW.IsShown() then LW.Refresh() end
end)
local pending = false
local function soon()
  if pending or not LW.IsShown() then return end
  pending = true
  C_Timer.After(0.2, function() pending = false; LW.Refresh() end)
end
ns.On("GET_ITEM_INFO_RECEIVED", soon)
ns.On("BAG_UPDATE_DELAYED", soon) -- bought materials come off what is left to buy

return LW
