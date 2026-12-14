-- The ledger window: a plain Summary of the period, a daily Chart, and what you bought and sold
-- per item (By item) or as a dated History. The period toggles sit at the top right; All
-- characters / This character at the bottom left (settings.ledger.scope) narrows every tab, the
-- chart and the CSV export to the logged-in character's trades. Opened by /meye ledger, the shopping list's Ledger button and the settings page.
local _, ns = ...
local W = ns.Widgets
local LG = {}
ns.LedgerWindow = LG

local WIDTH, HEIGHT = 860, 520
local frame
local view, filter, sel = "summary", "", nil
local VIEWS = { { "summary", "Summary" }, { "chart", "Chart" }, { "items", "By item" }, { "resales", "Resales" }, { "history", "History" } }
local REPORT_VIEWS = { summary = true, chart = true }

-- The period buttons at the top right, left to right; the phrase opens the Summary sentence.
local PERIODS = { { "1", "Today", "Today" }, { "7", "7 days", "In the last 7 days" }, { "30", "30 days", "In the last 30 days" },
  { "90", "90 days", "In the last 90 days" }, { "all", "All", "Since you started recording" } }
local function phraseOf(p) for _, d in ipairs(PERIODS) do if d[1] == p then return d[3] end end return "So far" end

local function S() return ns.db.settings.ledger end
-- The character the ledger is narrowed to, or nil for all characters.
local function who() return S().scope == "char" and ns.Faction.Who() or nil end
-- The ledger to read: one character's view of it (ns.Ledger.View) or all of it.
local function book() return ns.Ledger.View(ns.db.ledger, who()) end
local function nameOf(w) return w and (w:match("^(.-)%-[^%-]*$") or w) or nil end
local money, icon = W.Money, W.Icon
local function hex(t) local c = ns.RowFormat.COLORS[t] or ns.RowFormat.COLORS.neutral
  return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local function signed(v) return v and ((v >= 0 and hex("good") .. "+" or hex("bad") .. "-") .. money(math.abs(v)) .. "|r") or "|cff888888--|r" end

local function since()
  local p = S().period
  if p == "all" or not tonumber(p) then return nil end
  if p == "1" and date then -- today: from local midnight
    local now = time()
    local d = date("*t", now)
    return now - ((d.hour or 0) * 3600 + (d.min or 0) * 60 + (d.sec or 0))
  end
  return time() - tonumber(p) * 86400
end

local function when(t) return date and date("%b %d %H:%M", t) or tostring(t) end

-- Profit marks: none when you bought the item (cost known), * when the cost came from the
-- materials of a recipe you know (you crafted it), ~ when there is no cost at all (the whole sale).
local MATERIALS_MARK = "|cffaaaaaa*|r"
local function profitText(s)
  if not s.profit then return "|cff888888--|r" end
  return (s.costKnown and "" or s.costFrom == "materials" and MATERIALS_MARK or "~") .. signed(s.profit)
end
local SUB_TEXT = "Auction house trades are read from their mail when you open the mailbox."
local SUB_SUMMARY = "An item's cost counts when it sells. " .. MATERIALS_MARK .. " crafted: cost from its materials. AH trades are read from mail at the mailbox."
local SUB_ITEMS = "Profit marks: " .. MATERIALS_MARK .. " cost from the materials of a recipe you know,  ~ nothing bought, so the whole sale."
-- The ledger summary with crafted items costed from their materials (one resolver per redraw).
local function summary(from)
  return ns.Ledger.Summary(book(), from, { craftCost = ns.LedgerCraftCost.ForGame(ns.db.ledger) })
end

local ITEM_COLS = {
  { key = "name", label = "Item", width = 190, text = function(s) return s.name end, sort = function(s) return (s.name or ""):lower() end },
  { key = "bought", label = "Bought", tip = "How many you bought in this period, and what you paid.", width = 110, justify = "RIGHT",
    text = function(s) return s.bought > 0 and (s.bought .. " for " .. money(s.spent)) or "|cff888888--|r" end, sort = function(s) return s.spent or 0 end },
  { key = "sold", label = "Sold, after AH cut", tip = "How many you sold, and what reached you after the AH cut.", width = 120, justify = "RIGHT",
    text = function(s) return s.sold > 0 and (s.sold .. " for " .. money(s.revenue - s.fees)) or "|cff888888--|r" end,
    sort = function(s) return (s.revenue or 0) - (s.fees or 0) end },
  { key = "profit", label = "Profit", tip = "Sales after the AH cut, less what the sold ones cost you (* crafted: their materials).", width = 90, justify = "RIGHT",
    text = profitText,
    sort = function(s) return s.profit or -math.huge end },
}
-- Resales: items you both bought and sold, to see which flips actually pay.
local function netEach(s) return s.sold > 0 and math.floor((s.revenue - s.fees) / s.sold + 0.5) or nil end
local function pct(s) local n = netEach(s); return (n and s.avgCost and s.avgCost > 0) and (n - s.avgCost) / s.avgCost * 100 or nil end
local RESALE_COLS = {
  { key = "name", label = "Item", width = 170, text = function(s) return s.name end, sort = function(s) return (s.name or ""):lower() end },
  { key = "buy", label = "Avg buy", tip = "What you paid for one, on average over all your buys of it.", width = 76, justify = "RIGHT", text = function(s) return money(s.avgCost) end, sort = function(s) return s.avgCost or 0 end },
  { key = "sell", label = "Avg sale, after cut", tip = "What one brought, on average, after the AH cut.", width = 90, justify = "RIGHT", text = function(s) return money(netEach(s)) end,
    sort = function(s) return netEach(s) or 0 end },
  { key = "pct", label = "Profit %", tip = "Profit as a share of what you paid.", width = 64, justify = "RIGHT",
    text = function(s) local v = pct(s); return v and ((v >= 0 and hex("good") .. "+" or hex("bad")) .. math.floor(v + 0.5) .. "%|r") or "--" end,
    sort = function(s) return pct(s) or -math.huge end },
  { key = "profit", label = "Profit", tip = "Sales after the AH cut, less what the sold ones cost you (* crafted: their materials).", width = 90, justify = "RIGHT", text = function(s) return signed(s.profit) end,
    sort = function(s) return s.profit or -math.huge end },
}
local HIST_COLS = {
  { key = "t", label = "When", tip = "When the trade was recorded.", width = 90, text = function(e) return "|cffaaaaaa" .. when(e.t) .. "|r" end, sort = function(e) return e.t end },
  { key = "name", label = "Item", width = 190, text = function(e) return e.qty .. " x " .. e.name end, sort = function(e) return (e.name or ""):lower() end },
  { key = "kind", label = "Trade", tip = "Bought or sold, and where (AH or a vendor). Expired and cancelled auctions came back in the mail.", width = 100,
    text = function(e)
      if e.kind == "fail" then return "|cffe64d40" .. (e.reason == "expired" and "Expired" or "Cancelled") .. "|r (AH)" end
      return (e.kind == "buy" and "Bought" or "Sold") .. " (" .. (e.src == "ah" and "AH" or "vendor") .. ")" end,
    sort = function(e) return e.kind .. (e.src or e.reason or "") end },
  { key = "amount", label = "Amount", tip = "Gold in (sales, after the AH cut) or out (purchases).", width = 90, justify = "RIGHT",
    text = function(e) if e.kind == "fail" then return "|cff888888--|r" end
      return e.kind == "buy" and signed(-e.total) or signed(e.total - (e.fee or 0)) end,
    sort = function(e) if e.kind == "fail" then return 0 end return e.kind == "buy" and -e.total or e.total - (e.fee or 0) end },
}

-- A row's identity across redraws (the ledger builds fresh tables each time).
local function keyOf(r) return r and ((r.kind and (r.t .. ":" .. r.kind .. ":" .. (r.reason or "") .. ":" .. (r.name or ""))) or ("item:" .. (r.name or ""))) end
local function matches(name) return filter == "" or (name or ""):lower():find(filter:lower(), 1, true) end

-- The picked item's cost in plain words: what it was made from and where each price came from.
local function costNote(s)
  if s.costFrom == "materials" then
    local out = { "|cffffd100Cost:|r made from materials, " .. money(s.costEach) .. " each" }
    for _, m in ipairs(s.materials or {}) do
      out[#out + 1] = "|cffaaaaaa" .. m.qty .. " x|r " .. (m.name or ("item " .. m.id)) .. " at " .. money(m.unit)
        .. " |cffaaaaaa(" .. ns.LedgerCraftCost.HowText(m.how) .. ")|r"
    end
    local q = s.outputQty
    if q and q ~= 1 then
      out[#out + 1] = "|cffaaaaaaOne craft makes " .. (q == math.floor(q) and q or string.format("%.1f", q))
        .. " on average, so the materials are split between them.|r"
    end
    return table.concat(out, "\n")
  end
  if (s.sold or 0) > 0 and (s.bought or 0) == 0 then
    return "|cffaaaaaaNothing bought and no recipe known for it, so its whole sale counts as profit (~). "
      .. "If you craft it, open your profession window once so Eye learns the recipe.|r"
  end
  return ""
end

-- With nothing picked on By item, Resales or History: what the period's list adds up to and its
-- best items, instead of an empty box. data: the rows shown.
local function drawOverview(data)
  local ov = frame.overview
  local items = view == "history" and summary(since()) or data
  local made, top = 0, {}
  local best = {}
  for _, s in ipairs(items) do if s.profit then best[#best + 1] = s end end
  table.sort(best, function(a, b) return a.profit > b.profit end)
  for _, s in ipairs(best) do if s.profit > 0 then made = made + 1 end end
  for i = 1, math.min(5, #best) do
    if best[i].profit > 0 then top[#top + 1] = { icon(best[i].id), best[i].name, signed(best[i].profit) } end
  end
  local n = #data
  local what = view == "history" and (n .. (n == 1 and " trade" or " trades")) or (n .. (n == 1 and " item" or " items"))
  ov:Set({ title = phraseOf(S().period), cards = {
      { "Interface\\Icons\\INV_Misc_Note_01", what, view == "resales" and "bought, then sold" or "in this list" },
      { "Interface\\Icons\\INV_Misc_Coin_02", tostring(made), made == 1 and "item sold at a profit" or "items sold at a profit" },
    }, topTitle = "Made the most", top = top,
    hint = view == "history" and "Pick a trade to see it in full." or "Pick an item for its buys, sales and how its auctions sold." })
end

local function drawDetail(totals, data)
  local d = frame.detail
  local labels, vals = {}, {}
  d.note:SetText("")
  if sel and (view == "items" or view == "resales") then
    d.icon:SetTexture(icon(sel.id)); d.name:SetText(sel.name)
    d.state:SetText(sel.last and ("Last trade " .. when(sel.last)) or "")
    labels = { "Bought", "Average cost", "Sold, before cut", "Each, before cut", "AH cut paid", "Profit", "Auctions sold", "Came back" }
    vals = { sel.bought > 0 and (sel.bought .. " for " .. money(sel.spent)) or "--", sel.avgCost and money(sel.avgCost) or "--",
      sel.sold > 0 and (sel.sold .. " for " .. money(sel.revenue)) or "--", sel.avgSale and money(sel.avgSale) or "--",
      money(sel.fees or 0), sel.profit and signed(sel.profit) or "--",
      sel.saleRate and (sel.ahSales .. " of " .. (sel.ahSales + sel.failed) .. " (" .. math.floor(sel.saleRate * 100 + 0.5) .. "%)") or "--",
      (sel.failed or 0) > 0 and ((sel.expired or 0) .. " expired, " .. (sel.cancelled or 0) .. " cancelled"
        .. ((sel.depositsLost or 0) > 0 and (", " .. money(sel.depositsLost) .. " deposit lost") or "")) or "--" }
    if sel.costFrom == "materials" then labels[2], vals[2] = "Cost (materials)", money(sel.costEach) end
    d.note:SetText(costNote(sel))
  elseif sel and view == "history" and sel.kind == "fail" then
    d.icon:SetTexture(icon(sel.id)); d.name:SetText(sel.name)
    d.state:SetText(when(sel.t))
    labels = { "Auction", "Quantity", "Deposit lost" }
    vals = { sel.reason == "expired" and "Expired unsold" or "Cancelled", tostring(sel.qty),
      sel.deposit and ((sel.depositExact and "" or "about ") .. money(sel.deposit)) or "--" }
  elseif sel and view == "history" then
    d.icon:SetTexture(icon(sel.id)); d.name:SetText(sel.name)
    d.state:SetText(when(sel.t))
    labels = { "Trade", "Where", "Quantity", "Total", "AH cut", "Each", "Deposit back" }
    vals = { sel.kind == "buy" and "Bought" or "Sold", sel.src == "ah" and "Auction house" or "Vendor", tostring(sel.qty), money(sel.total),
      sel.fee and sel.fee > 0 and money(sel.fee) or "--", sel.qty > 0 and money(math.floor(sel.total / sel.qty + 0.5)) or "--",
      sel.kind == "sell" and (sel.deposit or 0) > 0 and money(sel.deposit) or "--" }
  else
    d.icon:SetTexture(nil); d.name:SetText(""); d.state:SetText("")
  end
  frame.overview:SetShown(sel == nil)
  if not sel then drawOverview(data or {}) end
  for i = 1, #d.labels do d.labels[i]:SetText(labels[i] or ""); d.values[i]:SetText(vals[i] or "") end
  frame.totals[1]:Set("Spent buying", money(totals.spent))
  frame.totals[2]:Set("Sales, after the AH cut", money(totals.earned))
  local c = ns.RowFormat.COLORS[totals.profit >= 0 and "good" or "bad"]
  frame.totals[3]:Set("Profit on items sold", (totals.profit >= 0 and "+" or "-") .. money(math.abs(totals.profit)), c[1], c[2], c[3])
end

-- Redraws. Returns the report on the Report tab, else how many rows the list holds (for tests).
function LG.Refresh()
  if not frame then return end
  local from = since()
  frame.views:Select(view)
  for k, b in pairs(frame.periods) do b:SetSelected(k == S().period) end
  local me = who()
  for k, b in pairs(frame.scopes) do b:SetSelected(k == (me and "char" or "all")) end
  ns.LedgerReport.SetWho(me)
  local isReport = REPORT_VIEWS[view] or false
  frame.report:SetShown(isReport)
  frame.reportBox:SetShown(isReport)
  frame.search:SetShown(not isReport)
  for _, f in ipairs({ frame.itemList, frame.resaleList, frame.histList, frame.side }) do f:SetShown(false) end
  local function sub(text) frame.sub:SetText(me and LG.ScopeNote(me) or text) end
  if isReport then sub(view == "summary" and SUB_SUMMARY or SUB_TEXT); return ns.LedgerReport.Refresh(from, phraseOf(S().period), view) end
  local list = view == "items" and frame.itemList or view == "resales" and frame.resaleList or frame.histList
  list:Show(); frame.side:Show()
  sub(view == "items" and SUB_ITEMS or SUB_TEXT)
  local data = {}
  if view == "items" then
    for _, s in ipairs(summary(from)) do if matches(s.name) then data[#data + 1] = s end end
  elseif view == "resales" then
    for _, s in ipairs(summary(from)) do
      -- sold in this period and bought at any time (an item bought last week and sold today is a resale)
      if s.costKnown and s.sold > 0 and matches(s.name) then data[#data + 1] = s end
    end
  else
    -- the newest 500 that match the search (searching first, so older matches are found too)
    local b = book()
    for _, e in ipairs(ns.Ledger.History(b, from)) do
      if #data >= 500 then break end
      if matches(e.name) then data[#data + 1] = e end
    end
    for _, f in ipairs(ns.Ledger.Failed(b, from)) do
      if matches(f.name) then f.kind = "fail"; data[#data + 1] = f end
    end
  end
  -- Keep the pick on its fresh row; drop it when it is gone (or belongs to the other tab).
  local found
  for _, r in ipairs(data) do if sel and keyOf(r) == keyOf(sel) then found = r end end
  sel = found
  list:SetEmpty(filter ~= "" and ("Nothing matches \"" .. filter .. "\"")
    or view == "resales" and "Nothing you bought was sold in this period" or "Nothing recorded yet")
  list:SetRows(data)
  -- The totals add up what the search shows (everything when there is no search).
  local sums = view == "items" and data or {}
  if view ~= "items" then for _, s in ipairs(summary(from)) do if matches(s.name) then sums[#sums + 1] = s end end end
  drawDetail(ns.Ledger.Totals(sums), data)
  return #data
end

-- A new view, search or period starts its list at the top.
local function toTop()
  if frame and frame.itemList then frame.itemList.offset = 0; frame.resaleList.offset = 0; frame.histList.offset = 0 end
end
function LG.SetView(v) view = v; sel = nil; toTop() end
function LG.Select(r) sel = r; if frame then LG.Refresh() end end
function LG.SetFilter(t) filter = t or ""; toTop(); if frame then LG.Refresh() end end
-- "all" or "char" (the logged-in character only).
function LG.SetScope(k) S().scope = k == "char" and "char" or "all"; sel = nil; toTop(); if frame then LG.Refresh() end end
-- The line under the lists while one character is shown: whose trades, and why older ones are missing.
function LG.ScopeNote(me)
  local n = ns.Ledger.Untagged(ns.db.ledger)
  return nameOf(me) .. "'s trades only." .. (n > 0 and " Older trades aren't tied to a character: see All characters." or "")
end
function LG.SetPeriod(p) S().period = p; S().periodPicked = true; sel = nil; toTop(); if frame then LG.Refresh() end end
-- From a Summary row: the item on the By item tab, picked.
function LG.ShowItem(it) view = "items"; filter = ""; if frame then frame.search:SetText(""); frame.itemList.offset = 0 end
  sel = { name = it.name }; if frame then LG.Refresh() end end

local LIST_W = 560
-- Hover tips on the totals under the detail box (they add up the rows the list shows).
local TOTAL_TIPS = {
  "Gold spent buying the items in the list, in this period. Not a cost until they sell.",
  "What the items in the list sold for, less the auction house's cut.",
  "Sales after the AH cut, less what the sold items cost you. Repairs, postage and lost deposits are on the Summary tab.",
}
local function build()
  -- the ledger used to open on All time; open on 7 days until a period is picked
  if not S().periodPicked then S().period = "7" end
  frame = W.Panel("MerchantsEyeLedger", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeLedger") end

  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Ledger")

  -- Summary and Chart: one box the full width, with the tabs on its top edge
  frame.reportBox = W.Box(frame)
  frame.reportBox:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.reportBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  frame.report = ns.LedgerReport.Build(frame.reportBox, function(it) LG.ShowItem(it) end)
  frame.report:SetPoint("TOPLEFT", frame.reportBox, "TOPLEFT", 10, -10)
  frame.report:SetPoint("BOTTOMRIGHT", frame.reportBox, "BOTTOMRIGHT", -10, 10)

  -- By item and History: the list on the left, the picked row and the totals on the right
  local function listBox(cols, sortKey)
    local t = W.Table(frame, { columns = cols, sort = sortKey, desc = true,
      icon = function(r) return icon(r.id or ns.Items.IdByName(r.name)) end, item = function(r) return r.id or ns.Items.IdByName(r.name) end,
      onClick = function(r) LG.Select(r) end, selected = function(r) return sel ~= nil and keyOf(sel) == keyOf(r) end })
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
    t:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
    t:SetWidth(LIST_W)
    return t
  end
  frame.itemList = listBox(ITEM_COLS, "profit")
  frame.resaleList = listBox(RESALE_COLS, "pct")
  frame.histList = listBox(HIST_COLS, "t")

  -- The view tabs sit on whichever box is showing; they are drawn on the report box's edge and
  -- the list box has the same top-left corner.
  frame.views = W.BoxTabs(frame.reportBox, VIEWS, 60, function(k) LG.SetView(k); LG.Refresh() end)
  for _, b in pairs(frame.views.byKey) do b:SetParent(frame); b:SetFrameLevel((frame.reportBox:GetFrameLevel() or 1) + 5) end

  frame.search = W.Search(frame, 140, "Search the ledger", function(t) LG.SetFilter(t) end)
  frame.search:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", W.PAD + LIST_W - 36, -40) -- clear of the period toggles

  local side = W.Box(frame)
  side:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD + LIST_W + 8, -44)
  side:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  frame.side = side
  local d = { labels = {}, values = {} }
  frame.detail = d
  d.icon = side:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(side, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetPoint("RIGHT", side, "RIGHT", -10, 0)
  d.state = W.Text(side, "GameFontDisableSmall"); d.state:SetPoint("TOPLEFT", 52, -32)
  for i = 1, 8 do
    d.labels[i] = W.Text(side); d.labels[i]:SetPoint("TOPLEFT", 12, -60 - (i - 1) * 20)
    d.values[i] = W.Text(side, nil, "RIGHT"); d.values[i]:SetPoint("TOPRIGHT", -12, -60 - (i - 1) * 20); d.values[i]:SetWidth(150)
  end
  -- Below the rows: how the picked item's cost was worked out (a crafted item's materials).
  d.note = W.Text(side, "GameFontHighlightSmall", "LEFT")
  if d.note.SetWordWrap then d.note:SetWordWrap(true) end
  d.note:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -60 - 8 * 20 - 6); d.note:SetPoint("RIGHT", side, "RIGHT", -12, 0)
  if d.note.SetSpacing then d.note:SetSpacing(3) end
  local div = side:CreateTexture(nil, "ARTWORK"); div:SetColorTexture(W.C("divider"))
  div:SetPoint("BOTTOMLEFT", 10, 70); div:SetPoint("BOTTOMRIGHT", -10, 70); div:SetHeight(1)
  frame.totals = {}
  for i = 1, 3 do
    local r = W.ValueRow(side)
    r:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 12, 48 - (i - 1) * 18)
    r:SetPoint("RIGHT", side, "RIGHT", -12, 0)
    frame.totals[i] = r
    r.tip = TOTAL_TIPS[i]
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(self.label:GetText() or "", 1, 0.82, 0)
      GameTooltip:AddLine(self.tip, 1, 1, 1, true); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  frame.spent, frame.earned, frame.profit = frame.totals[1], frame.totals[2], frame.totals[3]
  frame.overview = W.Overview(side, 78, 2, 5)

  -- The period, top right: a row of small toggles (Today, 7 days, 30 days, 90 days, All)
  frame.periods = {}
  local prev
  for i = #PERIODS, 1, -1 do
    local d = PERIODS[i]
    local b = W.Tab(frame, d[2], d[1] == "all" and 40 or (d[1] == "1" and 52 or 58), function() LG.SetPeriod(d[1]) end)
    b:SetHeight(22)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -2, 0) else b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -32, -8) end
    b.join:Hide(); b.SetSelectedBase = b.SetSelected
    function b:SetSelected(on) self:SetSelectedBase(on); self.join:Hide() end
    frame.periods[d[1]] = b
    prev = b
  end

  -- Whose trades, bottom left: All characters or This character (the top row is full: view tabs,
  -- search and periods)
  frame.scopes = {}
  local SCOPES = { { "all", "All characters", 104 }, { "char", "This character", 104 } }
  local SCOPE_TIPS = {
    all = "Every character's trades on this market (ruleset and faction), including trades recorded before they were tied to a character.",
    char = "Only the character you are logged in on. Auction house trades count for the character whose mailbox their mail reaches, "
      .. "which is the one who bought or posted. An item's cost is still what you paid on any character, since items move between them by mail. "
      .. "Trades recorded before this was added aren't tied to a character, so they show under All characters only.",
  }
  for i, d in ipairs(SCOPES) do
    local b = W.Tab(frame, d[2], d[3], function() LG.SetScope(d[1]) end)
    b:SetHeight(22)
    if i == 1 then b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 5) else b:SetPoint("LEFT", frame.scopes.all, "RIGHT", 2, 0) end
    b.join:Hide(); b.SetSelectedBase = b.SetSelected
    function b:SetSelected(on) self:SetSelectedBase(on); self.join:Hide() end
    W.Tip(b, d[2], SCOPE_TIPS[d[1]])
    b.tipAnchor = "ANCHOR_TOP"
    frame.scopes[d[1]] = b
  end

  -- Bottom row: Restock and Reset, and where AH trades come from
  frame.restock = W.Button(frame, "Restock", 80, function() ns.RestockWindow.Toggle() end)
  frame.restock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 5)
  frame.reset = W.Button(frame, "Reset", 70, function() LG.Reset() end)
  frame.reset:SetPoint("RIGHT", frame.restock, "LEFT", -W.GAP, 0)
  if not ns.Modules.IsOn("vendor") then -- the restock list is the vendor module's
    frame.restock:Hide()
    frame.reset:ClearAllPoints(); frame.reset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 5)
  end
  frame.export = W.Button(frame, "Export CSV", 90, function() LG.Export() end)
  frame.export:SetPoint("RIGHT", frame.reset, "LEFT", -W.GAP, 0)
  frame.reset:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Reset the ledger", 1, 0.82, 0)
    GameTooltip:AddLine("Deletes every recorded purchase and sale and the gold history, for all characters. Click twice to confirm.", 1, 1, 1, true)
    GameTooltip:AddLine("Auction mail already in your mailbox is not counted again.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  frame.reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.sub = W.Text(frame, "GameFontDisableSmall", "LEFT")
  if frame.sub.SetWordWrap then frame.sub:SetWordWrap(true) end
  frame.sub:SetPoint("LEFT", frame.scopes.char, "RIGHT", W.GAP + 2, 0)
  frame.sub:SetPoint("RIGHT", frame.export, "LEFT", -W.GAP, 0)
  frame.sub:SetText(SUB_TEXT)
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
-- The period's trades, returned auctions and expenses as CSV, in a window to copy them from.
-- Returns the text and the row count (for tests).
function LG.Export()
  local me = who()
  local text, n = ns.Ledger.CSV(book(), since())
  local p = S().period
  local what = phraseOf(p)
  local market = ns.Faction.CurrentKey()
  W.CopyBox("Ledger export", text, n .. (n == 1 and " row" or " rows") .. " (" .. (p == "all" and "all time" or what:lower())
    .. (market and (", " .. ns.Faction.Label(market)) or "") .. (me and (", " .. nameOf(me) .. " only") or "")
    .. "). Money is in copper: 10000 is 1g.")
  return text, n
end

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
