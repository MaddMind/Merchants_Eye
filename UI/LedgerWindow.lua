-- The ledger window: what you bought, what you sold it for, and the profit, per item or as a
-- dated history. Opened by /meye ledger, the shopping list's Ledger button and the settings page.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local LG = {}
ns.LedgerWindow = LG

local WIDTH, HEIGHT = 860, 520
local frame
local view, filter, sel = "report", "", nil
local VIEWS = { { "report", "Report" }, { "items", "By item" }, { "history", "History" } }

local PERIODS = { "all", "90", "30", "7", "1" }
local PERIOD_TEXT = { all = "All time", ["90"] = "Last 90 days", ["30"] = "Last 30 days", ["7"] = "Last 7 days", ["1"] = "Today" }

local function S() return ns.db.settings.ledger end
local function money(c) return C.Coins(c, { compact = 100 }) end
local function icon(id) return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end
local function hex(t) local c = ns.RowFormat.COLORS[t] or ns.RowFormat.COLORS.neutral
  return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function signed(v) return v and ((v >= 0 and hex("good") .. "+" or hex("bad") .. "-") .. money(math.abs(v)) .. "|r") or "|cff888888--|r" end

local function since()
  local p = S().period
  if p == "all" or not tonumber(p) then return nil end
  return time() - tonumber(p) * 86400
end

local function when(t) return date and date("%b %d %H:%M", t) or tostring(t) end

local ITEM_COLS = {
  { key = "name", label = "Item", width = 190, text = function(s) return s.name end, sort = function(s) return (s.name or ""):lower() end },
  { key = "bought", label = "Bought", width = 110, justify = "RIGHT",
    text = function(s) return s.bought > 0 and (s.bought .. " for " .. money(s.spent)) or "|cff888888--|r" end, sort = function(s) return s.spent or 0 end },
  { key = "sold", label = "Sold (after cut)", width = 120, justify = "RIGHT",
    text = function(s) return s.sold > 0 and (s.sold .. " for " .. money(s.revenue - s.fees)) or "|cff888888--|r" end,
    sort = function(s) return (s.revenue or 0) - (s.fees or 0) end },
  { key = "profit", label = "Profit", width = 90, justify = "RIGHT",
    text = function(s) return s.profit and ((s.costKnown and "" or "~") .. signed(s.profit)) or "|cff888888--|r" end,
    sort = function(s) return s.profit or -math.huge end },
}
local HIST_COLS = {
  { key = "t", label = "When", width = 90, text = function(e) return "|cffaaaaaa" .. when(e.t) .. "|r" end, sort = function(e) return e.t end },
  { key = "name", label = "Item", width = 190, text = function(e) return e.qty .. " x " .. e.name end, sort = function(e) return (e.name or ""):lower() end },
  { key = "kind", label = "Trade", width = 100,
    text = function(e) return (e.kind == "buy" and "Bought" or "Sold") .. " (" .. (e.src == "ah" and "AH" or "vendor") .. ")" end,
    sort = function(e) return e.kind .. e.src end },
  { key = "amount", label = "Amount", width = 90, justify = "RIGHT",
    text = function(e) return e.kind == "buy" and signed(-e.total) or signed(e.total - (e.fee or 0)) end,
    sort = function(e) return e.kind == "buy" and -e.total or e.total - (e.fee or 0) end },
}

-- A row's identity across redraws (the ledger builds fresh tables each time).
local function keyOf(r) return r and ((r.kind and (r.t .. ":" .. r.kind .. ":" .. (r.name or ""))) or ("item:" .. (r.name or ""))) end
local function matches(name) return filter == "" or (name or ""):lower():find(filter:lower(), 1, true) end

local function drawDetail(totals)
  local d = frame.detail
  local labels, vals = {}, {}
  if sel and view == "items" then
    d.icon:SetTexture(icon(sel.id)); d.name:SetText(sel.name)
    d.state:SetText(sel.last and ("Last trade " .. when(sel.last)) or "")
    labels = { "Bought", "Average cost", "Sold", "Average sale", "AH cut paid", "Profit" }
    vals = { sel.bought > 0 and (sel.bought .. " for " .. money(sel.spent)) or "--", sel.avgCost and money(sel.avgCost) or "--",
      sel.sold > 0 and (sel.sold .. " for " .. money(sel.revenue)) or "--", sel.avgSale and money(sel.avgSale) or "--",
      money(sel.fees or 0), sel.profit and signed(sel.profit) or "--" }
  elseif sel and view == "history" then
    d.icon:SetTexture(icon(sel.id)); d.name:SetText(sel.name)
    d.state:SetText(when(sel.t))
    labels = { "Trade", "Where", "Quantity", "Total", "AH cut", "Each" }
    vals = { sel.kind == "buy" and "Bought" or "Sold", sel.src == "ah" and "Auction house" or "Vendor", tostring(sel.qty), money(sel.total),
      sel.fee and sel.fee > 0 and money(sel.fee) or "--", sel.qty > 0 and money(math.floor(sel.total / sel.qty + 0.5)) or "--" }
  else
    d.icon:SetTexture(nil); d.name:SetText(view == "items" and "|cff888888Pick an item|r" or "|cff888888Pick a trade|r"); d.state:SetText("")
  end
  for i = 1, #d.labels do d.labels[i]:SetText(labels[i] or ""); d.values[i]:SetText(vals[i] or "") end
  frame.totals[1]:Set("Total spent", money(totals.spent))
  frame.totals[2]:Set("Earned (after the AH cut)", money(totals.earned))
  local c = ns.RowFormat.COLORS[totals.profit >= 0 and "good" or "bad"]
  frame.totals[3]:Set("Profit on what you sold", (totals.profit >= 0 and "+" or "-") .. money(math.abs(totals.profit)), c[1], c[2], c[3])
end

-- Redraws. Returns the report on the Report tab, else how many rows the list holds (for tests).
function LG.Refresh()
  if not frame then return end
  local from = since()
  frame.views:Select(view)
  frame.period:SetText(PERIOD_TEXT[S().period] or "All time")
  local isReport = view == "report"
  frame.report:SetShown(isReport)
  frame.reportBox:SetShown(isReport)
  frame.search:SetShown(not isReport)
  for _, f in ipairs({ frame.itemList, frame.histList, frame.side }) do f:SetShown(false) end
  if isReport then return ns.LedgerReport.Refresh(from) end
  local list = view == "items" and frame.itemList or frame.histList
  list:Show(); frame.side:Show()
  local data = {}
  if view == "items" then
    for _, s in ipairs(ns.Ledger.Summary(ns.db.ledger, from)) do if matches(s.name) then data[#data + 1] = s end end
  else
    for _, e in ipairs(ns.Ledger.History(ns.db.ledger, from, 500)) do if matches(e.name) then data[#data + 1] = e end end
  end
  -- Keep the pick on its fresh row; drop it when it is gone (or belongs to the other tab).
  local found
  for _, r in ipairs(data) do if sel and keyOf(r) == keyOf(sel) then found = r end end
  sel = found
  list:SetEmpty(filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "Nothing recorded yet")
  list:SetRows(data)
  drawDetail(ns.Ledger.Totals(ns.Ledger.Summary(ns.db.ledger, from)))
  return #data
end

function LG.SetView(v) view = v; sel = nil; if frame and frame.itemList then frame.itemList.offset = 0; frame.histList.offset = 0 end end
function LG.Select(r) sel = r; if frame then LG.Refresh() end end
function LG.SetFilter(t) filter = t or ""; if frame then LG.Refresh() end end

local LIST_W = 560
local function build()
  frame = W.Panel("MerchantsEyeLedger", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeLedger") end

  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Ledger")

  -- Report: one box the full width, with the tabs on its top edge
  frame.reportBox = W.Box(frame)
  frame.reportBox:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.reportBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  frame.report = ns.LedgerReport.Build(frame.reportBox)
  frame.report:SetPoint("TOPLEFT", frame.reportBox, "TOPLEFT", 10, -10)
  frame.report:SetPoint("BOTTOMRIGHT", frame.reportBox, "BOTTOMRIGHT", -10, 10)

  -- By item and History: the list on the left, the picked row and the totals on the right
  local function listBox(cols, sortKey)
    local t = W.Table(frame, { columns = cols, sort = sortKey, desc = true,
      icon = function(r) return icon(r.id) end, item = function(r) return r.id end,
      onClick = function(r) LG.Select(r) end, selected = function(r) return sel ~= nil and keyOf(sel) == keyOf(r) end })
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
    t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
    t:SetWidth(LIST_W)
    return t
  end
  frame.itemList = listBox(ITEM_COLS, "profit")
  frame.histList = listBox(HIST_COLS, "t")

  -- The view tabs sit on whichever box is showing; they are drawn on the report box's edge and
  -- the list box has the same top-left corner.
  frame.views = W.BoxTabs(frame.reportBox, VIEWS, 100, function(k) LG.SetView(k); LG.Refresh() end)
  for _, b in pairs(frame.views.byKey) do b:SetParent(frame); b:SetFrameLevel((frame.reportBox:GetFrameLevel() or 1) + 5) end

  frame.search = W.Search(frame, 150, "Search the ledger", function(t) LG.SetFilter(t) end)
  frame.search:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", W.PAD + LIST_W - 4, -40)

  local side = W.Box(frame)
  side:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD + LIST_W + 8, -44)
  side:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  frame.side = side
  local d = { labels = {}, values = {} }
  frame.detail = d
  d.icon = side:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(side, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetPoint("RIGHT", side, "RIGHT", -10, 0)
  d.state = W.Text(side, "GameFontDisableSmall"); d.state:SetPoint("TOPLEFT", 52, -32)
  for i = 1, 6 do
    d.labels[i] = W.Text(side); d.labels[i]:SetPoint("TOPLEFT", 12, -60 - (i - 1) * 20)
    d.values[i] = W.Text(side, nil, "RIGHT"); d.values[i]:SetPoint("TOPRIGHT", -12, -60 - (i - 1) * 20); d.values[i]:SetWidth(150)
  end
  local div = side:CreateTexture(nil, "ARTWORK"); div:SetColorTexture(0.45, 0.45, 0.5, 0.6)
  div:SetPoint("BOTTOMLEFT", 10, 70); div:SetPoint("BOTTOMRIGHT", -10, 70); div:SetHeight(1)
  frame.totals = {}
  for i = 1, 3 do
    local r = W.ValueRow(side)
    r:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 12, 48 - (i - 1) * 18)
    r:SetPoint("RIGHT", side, "RIGHT", -12, 0)
    frame.totals[i] = r
  end
  frame.spent, frame.earned, frame.profit = frame.totals[1], frame.totals[2], frame.totals[3]

  -- Bottom row: the period, Restock and Reset, and where AH trades come from
  frame.period = W.Button(frame, "All time", 110, function()
    local p, idx = S().period, 1
    for i, v in ipairs(PERIODS) do if v == p then idx = i end end
    S().period = PERIODS[idx % #PERIODS + 1]
    LG.Refresh()
  end)
  frame.period:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 5)
  frame.restock = W.Button(frame, "Restock", 80, function() ns.RestockWindow.Toggle() end)
  frame.restock:SetPoint("RIGHT", frame.period, "LEFT", -W.GAP, 0)
  frame.reset = W.Button(frame, "Reset", 70, function() LG.Reset() end)
  frame.reset:SetPoint("RIGHT", frame.restock, "LEFT", -W.GAP, 0)
  frame.reset:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Reset the ledger", 1, 0.82, 0)
    GameTooltip:AddLine("Deletes every recorded purchase and sale and the gold history. Click twice to confirm.", 1, 1, 1, true)
    GameTooltip:AddLine("Auction mail already in your mailbox is not counted again.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  frame.reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame.reset, "LEFT", -W.GAP, 0)
  frame.sub:SetText("Auction house trades are read from their mail when you open the mailbox.")
  frame:SetScript("OnShow", function() LG.Refresh() end)
end

function LG.Show()
  if not frame then build() end
  frame:Show()
  local ok, err = pcall(LG.Refresh)
  if not ok then ns.Diagnostics.Record("ledger", err) end
end
-- Two clicks: the first arms it for 5 seconds, the second wipes the ledger and gold history.
local resetArmed = false
function LG.Reset()
  if not frame then return end
  if not resetArmed then
    resetArmed = true
    frame.reset:SetText("Sure?")
    if C_Timer and C_Timer.NewTimer then
      C_Timer.NewTimer(5, function() if resetArmed then resetArmed = false; frame.reset:SetText("Reset") end end)
    end
    return false
  end
  resetArmed = false
  frame.reset:SetText("Reset")
  local n = ns.Ledger.Reset(ns.db.ledger)
  ns.db.gold = {}
  if ns.LedgerRecorder and ns.LedgerRecorder.Who and GetMoney then
    ns.Report.RecordGold(ns.db.gold, ns.LedgerRecorder.Who(), GetMoney(), time())
  end
  if ns.Print then ns.Print("ledger reset: " .. n .. " entries removed") end
  LG.Refresh()
  return true
end

function LG.Hide() if frame then frame:Hide() end end
function LG.IsShown() return frame ~= nil and frame:IsShown() end
function LG.Toggle() if LG.IsShown() then LG.Hide() else LG.Show() end end

return LG
