-- The ledger window: what you bought, what you sold it for, and the profit, per item or as a
-- dated history. Opened by /meye ledger, the shopping list's Ledger button and the settings page.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local LG = {}
ns.LedgerWindow = LG

local WIDTH, HEIGHT = 620, 520
local ROW = 18
local frame, content
local rows = {}
local view = "report"

local PERIODS = { "all", "90", "30", "7", "1" }
local PERIOD_TEXT = { all = "All time", ["90"] = "Last 90 days", ["30"] = "Last 30 days", ["7"] = "Last 7 days", ["1"] = "Today" }

local function S() return ns.db.settings.ledger end
local function money(c) return C.Coins(c, { compact = 100 }) end

local function since()
  local p = S().period
  if p == "all" or not tonumber(p) then return nil end
  return time() - tonumber(p) * 86400
end

local function itemTip(self)
  if not self.itemID then return end
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetItemByID(self.itemID)
  GameTooltip:Show()
end

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, content)
  r:SetHeight(ROW)
  r.c = {}
  for k = 1, 4 do r.c[k] = W.Text(r, "GameFontHighlightSmall", k == 1 and "LEFT" or "RIGHT") end
  r:SetScript("OnEnter", itemTip)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

-- Column layout per view: widths from the right; column 1 takes the rest.
local LAYOUT = {
  items = { head = { "Item", "Bought", "Sold", "Profit" }, w = { 0, 110, 110, 80 } },
  history = { head = { "Item", "When", "Trade", "Amount" }, w = { 0, 86, 100, 90 } },
}

local function place(r, layout)
  local x = 0
  for k = 4, 2, -1 do
    local fs = r.c[k]
    fs:ClearAllPoints(); fs:SetWidth(layout.w[k])
    fs:SetPoint("RIGHT", r, "RIGHT", -x, 0)
    x = x + layout.w[k] + W.GAP
  end
  r.c[1]:ClearAllPoints()
  r.c[1]:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.c[1]:SetPoint("RIGHT", r, "RIGHT", -x, 0)
end

local function setTone(fs, t)
  local c = ns.RowFormat.COLORS[t] or ns.RowFormat.COLORS.neutral
  fs:SetTextColor(c[1], c[2], c[3])
end

local function itemsView(from)
  local out = {}
  for _, s in ipairs(ns.Ledger.Summary(ns.db.ledger, from)) do
    local profit, tone = "--", "missing"
    if s.profit then
      profit = (s.profit >= 0 and "+" or "-") .. money(math.abs(s.profit))
      tone = s.profit >= 0 and "good" or "bad"
      if not s.costKnown then profit = "~" .. profit end
    end
    out[#out + 1] = { id = s.id, cells = {
      s.name,
      s.bought > 0 and (s.bought .. " for " .. money(s.spent)) or "--",
      s.sold > 0 and (s.sold .. " for " .. money(s.revenue - s.fees)) or "--",
      profit }, tones = { nil, nil, nil, tone } }
  end
  return out
end

local function historyView(from)
  local out = {}
  for _, e in ipairs(ns.Ledger.History(ns.db.ledger, from, 500)) do
    local where = e.src == "ah" and "AH" or "vendor"
    local amount, tone
    if e.kind == "buy" then amount, tone = "-" .. money(e.total), "bad"
    else amount, tone = "+" .. money(e.total - (e.fee or 0)), "good" end
    out[#out + 1] = { id = e.id, cells = {
      e.qty .. " x " .. e.name,
      date and date("%b %d %H:%M", e.t) or tostring(e.t),
      (e.kind == "buy" and "Bought" or "Sold") .. " (" .. where .. ")",
      amount }, tones = { nil, "missing", nil, tone } }
  end
  return out
end

function LG.Refresh()
  if not frame then return end
  local from = since()
  frame.reportTab:SetEnabled(view ~= "report")
  frame.items:SetEnabled(view ~= "items"); frame.history:SetEnabled(view ~= "history")
  frame.period:SetText(PERIOD_TEXT[S().period] or "All time")
  local isReport = view == "report"
  frame.report:SetShown(isReport)
  for _, f in ipairs({ frame.head, frame.scroll, frame.spent, frame.earned, frame.profit }) do f:SetShown(not isReport) end
  if isReport then
    frame.empty:Hide()
    local rep = ns.LedgerReport.Refresh(from)
    return rep
  end
  local layout = LAYOUT[view]
  for k = 1, 4 do frame.head.c[k]:SetText(layout.head[k]) end
  place(frame.head, layout)
  local data = view == "items" and itemsView(from) or historyView(from)
  for i, d in ipairs(data) do
    local r = row(i)
    place(r, layout)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW)
    r.itemID = d.id
    for k = 1, 4 do
      r.c[k]:SetText(d.cells[k] or "")
      if d.tones[k] then setTone(r.c[k], d.tones[k]) else r.c[k]:SetTextColor(1, 1, 1) end
    end
    r:Show()
  end
  for i = #data + 1, #rows do rows[i]:Hide() end
  content:SetHeight(math.max(1, #data * ROW))
  frame.empty:SetShown(#data == 0)
  local t = ns.Ledger.Totals(ns.Ledger.Summary(ns.db.ledger, from))
  frame.spent:Set("Total spent", money(t.spent))
  frame.earned:Set("Earned (after the AH cut)", money(t.earned))
  local c = ns.RowFormat.COLORS[t.profit >= 0 and "good" or "bad"]
  frame.profit:Set("Profit on what you sold", (t.profit >= 0 and "+" or "-") .. money(math.abs(t.profit)), c[1], c[2], c[3])
  return #data
end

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
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("Auction house trades are read from their mail when you open the mailbox")

  frame.reportTab = W.Button(frame, "Report", 80, function() view = "report"; LG.Refresh() end)
  frame.reportTab:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(W.PAD + 34))
  frame.items = W.Button(frame, "By item", 80, function() view = "items"; LG.Refresh() end)
  frame.items:SetPoint("LEFT", frame.reportTab, "RIGHT", W.GAP, 0)
  frame.history = W.Button(frame, "History", 80, function() view = "history"; LG.Refresh() end)
  frame.history:SetPoint("LEFT", frame.items, "RIGHT", W.GAP, 0)
  frame.period = W.Button(frame, "All time", 110, function()
    local p, idx = S().period, 1
    for i, v in ipairs(PERIODS) do if v == p then idx = i end end
    S().period = PERIODS[idx % #PERIODS + 1]
    LG.Refresh()
  end)
  frame.period:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -W.PAD, -(W.PAD + 34))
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

  local head = CreateFrame("Frame", nil, frame)
  head:SetHeight(W.LINE)
  head:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(W.PAD + 62))
  head:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(W.PAD + 22), -(W.PAD + 62))
  head.c = {}
  for k = 1, 4 do head.c[k] = W.Text(head, nil, k == 1 and "LEFT" or "RIGHT"); head.c[k]:SetTextColor(1, 0.82, 0) end
  frame.head = head

  local sf
  sf, content = W.Scroll(frame, W.PAD, W.PAD + 62 + W.LINE + 2, W.PAD + 22, W.PAD + 62)
  frame.scroll = sf
  frame.report = ns.LedgerReport.Build(frame)
  frame.report:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(W.PAD + 64))
  frame.report:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
  frame.empty = W.Text(frame, "GameFontDisable", "CENTER")
  frame.empty:SetPoint("CENTER", sf, "CENTER", 0, 0)
  frame.empty:SetText("Nothing recorded yet")

  frame.spent = W.ValueRow(frame)
  frame.spent:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 36)
  frame.spent:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 36)
  frame.earned = W.ValueRow(frame)
  frame.earned:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD + 18)
  frame.earned:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD + 18)
  frame.profit = W.ValueRow(frame)
  frame.profit:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, W.PAD)
  frame.profit:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, W.PAD)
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
function LG.SetView(v) view = v end

return LG
