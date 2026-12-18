-- The Sell tab: what you can post from your bags on the left (commodities, and gear piece by piece); the picked one's quantity, duration,
-- pricing, totals and Post button on the right, with the live listings underneath.
local _, ns = ...
local On = ns.Modules.On("sell")
local Win = {}
ns.PostWindow = Win

local PAD = 12
local C = ns.Currency
local f, rows, sel, offset = nil, {}, nil, 0
local edited = {} -- price/qty the player typed for the selected item, kept until it changes
local guarded -- the item, price and quantity the low price guard has asked about (the next click posts)
local status = ""
-- Several copies of the same gear (10 maces): each is its own auction and the game lets an addon
-- post only one per click, so the Post button walks through them. After each one goes up the next
-- copy is picked at the same price and duration ("Post 4 of 10"); it stops when they're all up,
-- on a failed post, or for one click when someone lists it cheaper meanwhile (the price is updated).
-- { id, ks, unit, posted, total, low = lowest other seller, done = { [uid] = true }, paused, guardOk }
local run

local function S() return ns.hand.settings end

local W = ns.HandWidgets
local CW = ns.Widgets -- Eye\'s widgets and theme colours
local QUEUE_TIP = "The cheapest listing sells first. At the same price the newest one does, so a new post at the lowest price goes to the front; only cheaper stock is ahead of it. Others at your price are competition: anyone posting after you at it sells first. This holds for stackable goods and, as seen in play, for gear's list too (your own listings get no special place). Gear buyers can still pick any listing; /meye tieorder shows the order your auction house lists gear in."
local text, button, editBox, box = W.Text, W.Button, W.Edit, W.Box

-- The AH cut is Merchant's Eye's setting (Profit math); 5% if it cannot be read.
local function cutBps() return ns.Eye.CutBps() or 500 end

-- The pricing mode for an item: the one last picked for it, else the last one picked at all.
function Win.ModeFor(id)
  local p = S().post
  return (id and p.itemModes[id]) or p.mode
end

local MODE_LABEL = {}
for _, m in ipairs(ns.Pricing.MODES) do MODE_LABEL[m[1]] = m[2] end

function Win.SetMode(mode)
  local p = S().post
  p.mode = mode
  if sel then p.itemModes[sel.id] = mode end
  edited.price = nil
  Win.DrawList(); Win.DrawDetail()
end

-- The amount the mode takes, as typed text: undercut in money, pct and margin in percent.
local function modeValueText(mode)
  local p = S().post
  if mode == "undercut" then return C.Format(p.undercut) end
  if mode == "pct" then return tostring(p.pct) end
  if mode == "margin" then return tostring(p.margin) end
end

local function setModeValue(mode, text)
  local p = S().post
  if mode == "undercut" then local v = C.Parse(text); if v then p.undercut = v end
  elseif mode == "pct" then local v = tonumber(text); if v and v > 0 then p.pct = v end
  elseif mode == "margin" then local v = tonumber(text); if v then p.margin = v end end
  edited.price = nil
  Win.DrawList(); Win.DrawDetail()
end

-- Modes that need the live listings; before a search comes in these price at the market instead.
local NEEDS_LISTINGS = { undercut = true, match = true }

-- The suggestion for a bag row, from the latest live search. Before one has arrived it is our
-- current price (Merchant's Eye's market price, or your mode when that needs no listings), with
-- early = true; nil when there is nothing to go on yet.
-- The live listings for a row: the commodity search, or for an item (gear) its auctions loaded
-- by item key, shaped the same way (other sellers only, so none of yours).
local function resultsFor(row)
  if not row.item then return ns.Search.results[row.id] end
  local l = ns.Browse.listings[ns.Results.KeyString(row.key)]
  if not l then return nil end
  local tiers = {}
  for _, a in ipairs(l) do tiers[#tiers + 1] = { unitPrice = a.unit, quantity = a.quantity } end
  return { tiers = tiers, ownQty = 0 }
end

-- Your place in line at a price, from the live listings (Pricing.Queue: only cheaper stock is
-- ahead of a new post; stock at your price is competition). same is nil when it can't be told:
-- an incomplete commodity list that is all under your price may go on past what the game sent.
local function queueFor(row, unit)
  local res = row and resultsFor(row)
  local q = res and ns.Pricing.Queue(res.tiers, unit)
  if not q then return nil end
  local last = res.tiers[#res.tiers]
  if res.complete == false and last and last.unitPrice < unit then q.same, q.partial = nil, true end
  return q, res
end

-- Two bag rows are the same pick: same item ID for a commodity, same bag slot for gear.
local function same(a, b) return a and b and (a.uid or a.id) == (b.uid or b.id) end

-- Gear copies count as one batch when they share the item and its auction house item key.
local function keyOf(row) return row and row.item and ns.Results.KeyString(row.key) or nil end
local function inRun(row) return run ~= nil and row ~= nil and row.item and row.id == run.id and keyOf(row) == run.ks end

-- The bag rows that are copies of the gear row (itself included), not yet posted in this run.
local function copiesOf(row)
  local out, ks = {}, keyOf(row)
  if not ks then return out end
  for _, r in ipairs(rows) do
    if r.item and r.id == row.id and keyOf(r) == ks and not (run and run.done[r.uid]) then out[#out + 1] = r end
  end
  return out
end

-- The cheapest other seller in the row's loaded listings, or nil.
local function lowestOther(res)
  local low
  for _, t in ipairs(res and res.tiers or {}) do if not low or t.unitPrice < low then low = t.unitPrice end end
  return low
end

function Win.SuggestFor(row)
  local res = resultsFor(row)
  local q = ns.Eye.Quote(row.id)
  local market = q and (q.median or q.minBuyout)
  local mode = Win.ModeFor(row.id)
  local rp = ns.Reposts.Get(row.id)
  if rp then
    -- A cancelled auction to post again: priced by the repost setting against the live listings,
    -- or at the price planned when it was cancelled until the search comes in.
    mode = ns.Reposts.Mode()
    if not res and rp.unit then
      local s = { price = rp.unit, qty = math.min(rp.qty, row.count), basis = "repost", early = true, notes = {},
        floor = ns.Eye.Floor(row.id, row.name, row.vendorSell), cheaper = 0, repost = rp }
      if s.price < s.floor then s.price, s.basis = s.floor, "floor" end -- as Pricing.Suggest does
      return s, nil
    end
  end
  if not res then
    if NEEDS_LISTINGS[mode] then mode = "market" end
    if mode ~= "margin" and not market then return nil end
  end
  local s = ns.Pricing.Suggest({
    tiers = res and res.tiers, ownQty = res and res.ownQty, have = row.count,
    cost = (ns.Eye.Cost(row.id, row.name)), vendorSell = row.vendorSell,
    market = market, perDay = ns.Eye.SoldPerDay(row.id),
    mode = mode, undercut = S().post.undercut, pct = S().post.pct, margin = S().post.margin,
    cutBps = cutBps(), demandFor = function(price) return ns.Eye.Demand(row.id, price) end,
  })
  if not res then
    if s.basis == "none" then return nil end
    s.early, s.notes = true, {}
  end
  if rp then s.repost, s.qty = rp, math.min(rp.qty, row.count) end
  return s, res
end

-- Layout: bag items on the left; on the right the picked item (quantity, duration), its pricing,
-- the totals with the Post button, and the live listings underneath.
local LEFT_W, ITEM_H, ITEM_ROWS = 236, 26, 15
local RX = PAD + LEFT_W + 14          -- left edge of the right side
local LIST_ROWS, LIST_H = 14, 18
-- The bag list's sort titles: key, label, x, width, justify, tip.
local BAG_SORTS = {
  { "kind", "Kind", 10, 34, "LEFT", "Grouped by kind of item (Trade Goods, Consumables...), names in order." },
  { "name", "Name", 48, 44, "LEFT", "By name, all kinds together." },
  { "count", "Qty", 96, 32, "LEFT", "By how many are in your bags." },
  { "each", "Each", 128, 44, "RIGHT", "By the price each Hand would post at." },
  { "value", "Value", 172, 54, "RIGHT", "By what the whole stack brings after the AH cut, at the price Hand would post at. The right column shows it while this sort is on." },
}
local QCOL = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
local CLASS_NAME = { [0] = "Consumables", [1] = "Containers", [2] = "Weapons", [3] = "Gems", [4] = "Armor", [5] = "Reagents", [6] = "Ammo",
  [7] = "Trade Goods", [8] = "Enhancements", [9] = "Recipes", [12] = "Quest Items", [15] = "Miscellaneous" }
local entries = {} -- the left list: { header = "Trade Goods" } or { row = bag row }


-- A row of buttons where one is picked (durations, pricing modes).
local function segmented(parent, items, w, onPick)
  local out = {}
  for i, it in ipairs(items) do
    local b = button(parent, it[2], w, function() onPick(it[1]) end)
    if i > 1 then b:SetPoint("LEFT", out[i - 1], "RIGHT", 2, 0) end
    b.value = it[1]
    out[i] = b
  end
  -- The picked one is lit, as Hand's on/off toggles are when on.
  function out.Refresh(cur)
    for _, b in ipairs(out) do W.SetLit(b, b.value == cur, b.label) end
  end
  for i, it in ipairs(items) do out[i].label = it[2] end
  return out
end

local function classOf(id) return ns.Collect.ClassOf(id) end

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandPost", parent)

  -- Left: your bag items, grouped by kind
  local left = box(f, PAD, 0, LEFT_W, ITEM_ROWS * ITEM_H + 52)
  f.header = text(left, "GameFontNormal"); f.header:SetPoint("TOPLEFT", 10, -10)
  f.priceAll = button(left, "Check all", 72, function() Win.PriceAll() end)
  f.priceAll:SetPoint("TOPRIGHT", -6, -5)
  -- Sort titles, as Search & Buy's: Kind groups the list (the default); the rest list it flat.
  f.bagHeads = {}
  for _, h in ipairs(BAG_SORTS) do
    f.bagHeads[h[1]] = W.SortHeader(left, h[2], h[4], h[3], -32, h[5], h[6], function() Win.SortBags(h[1]) end)
  end
  f.list = CreateFrame("Frame", nil, left)
  f.list:SetPoint("TOPLEFT", 5, -48); f.list:SetSize(LEFT_W - 10, ITEM_ROWS * ITEM_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, delta) Win.Scroll(-delta * 2) end)
  for i = 1, ITEM_ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetHeight(ITEM_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * ITEM_H); b:SetPoint("TOPRIGHT", 0, -(i - 1) * ITEM_H)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("pick")); b.hl:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(CW.C("rowHover"))
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(22, 22); b.icon:SetPoint("LEFT", 2, 0)
    b.count = text(b, "NumberFontNormalSmall", "RIGHT"); b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 1, 0)
    b.price = text(b, nil, "RIGHT"); b.price:SetPoint("RIGHT", -4, 0); b.price:SetWidth(56)
    b.name = text(b); b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0); b.name:SetPoint("RIGHT", b.price, "LEFT", -4, 0)
    b.head = text(b, "GameFontNormalSmall"); b.head:SetPoint("LEFT", 4, -2)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, mouse)
      if self.toggle then Win.ShowHidden(); return end
      if not self.row then return end
      if mouse == "RightButton" then Win.ItemMenu(self, self.row) else Win.Select(self.row) end
    end)
    b:SetScript("OnEnter", function(self)
      if self.row and self.row.link and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetHyperlink(self.row.link)
        GameTooltip:AddLine("Right-click: favourite or hide", 0.6, 0.6, 0.6)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.list[i] = b
  end

  -- Right, top: the item, quantity and duration
  local top = box(f, RX, 0, 848 - RX, 168)
  f.top = top
  f.head = W.ItemHeader(top, 10, -10, 170) -- the same heading as the Search & Buy tab's
  f.icon, f.item, f.have = f.head.icon, f.head.name, f.head.sub
  local ql = text(top); ql:SetPoint("TOPLEFT", 12, -66); ql:SetText("Quantity")
  f.minus = button(top, "-", 22, function() Win.Nudge(-1) end); f.minus:SetPoint("TOPLEFT", 70, -61)
  f.qty = editBox(top, 44); f.qty:SetPoint("LEFT", f.minus, "RIGHT", 6, 0)
  f.qty:SetNumeric(true); f.qty:SetJustifyH("CENTER")
  f.qty:SetScript("OnTextChanged", function(self, user) if user then edited.qty = self:GetText() end; Win.UpdateTotals() end)
  f.plus = button(top, "+", 22, function() Win.Nudge(1) end); f.plus:SetPoint("LEFT", f.qty, "RIGHT", 2, 0)
  f.max = button(top, "Max", 40, function() Win.Nudge("max") end); f.max:SetPoint("LEFT", f.plus, "RIGHT", 2, 0)
  local dl = text(top); dl:SetPoint("TOPLEFT", 12, -98); dl:SetText("Duration")
  f.durations = segmented(top, { { 1, ns.HandConfig.DURATIONS[1] }, { 2, ns.HandConfig.DURATIONS[2] }, { 3, ns.HandConfig.DURATIONS[3] } }, 46,
    function(d) S().post.duration = d; Win.UpdateTotals() end)
  f.durations[1]:SetPoint("TOPLEFT", 70, -93)

  -- Right, middle: how it is priced
  local mx = 228
  local div1 = top:CreateTexture(nil, "ARTWORK"); div1:SetColorTexture(CW.C("divider"))
  div1:SetPoint("TOPLEFT", mx - 10, -10); div1:SetSize(1, 148)
  local short = { undercut = "Undercut", match = "Match", market = "Market", pct = "% mkt", margin = "Margin" }
  local modes = {}
  for _, m in ipairs(ns.Pricing.MODES) do modes[#modes + 1] = { m[1], short[m[1]] or m[2] } end
  f.modes = segmented(top, modes, 68, function(m) Win.SetMode(m) end)
  f.modes[1]:SetPoint("TOPLEFT", mx, -8)
  for _, b in ipairs(f.modes) do
    if b.value == "match" then CW.Tip(b, "Match the lowest", "Post at the lowest other seller's price. At the same price the newest listing sells first, so matching puts yours at the front without lowering the price.")
    elseif b.value == "undercut" then CW.Tip(b, "Undercut the lowest", "Post just under the lowest other seller. Usually not needed: at the same price the newest listing sells first, so matching already puts yours in front.") end
  end
  if f.modes[4] then f.modes[4]:ClearAllPoints(); f.modes[4]:SetPoint("TOPLEFT", mx, -32) end -- second row
  f.mode = { Refresh = function() f.modes.Refresh(Win.ModeFor(sel and sel.id)) end }
  f.modeName = text(top); f.modeName:SetPoint("TOPLEFT", mx, -60); f.modeName:SetWidth(208)
  f.modeValue = editBox(top, 48)
  f.modeValue:SetPoint("TOPLEFT", mx + 146, -33)
  f.modeValue:SetScript("OnEnterPressed", function(self) self:ClearFocus(); setModeValue(Win.ModeFor(sel and sel.id), self:GetText()) end)
  f.modeValue:SetScript("OnEditFocusLost", function(self) setModeValue(Win.ModeFor(sel and sel.id), self:GetText()) end)
  f.modeUnit = text(top); f.modeUnit:SetPoint("LEFT", f.modeValue, "RIGHT", 3, 0)
  local pl = text(top, "GameFontNormal"); pl:SetPoint("TOPLEFT", mx, -80); pl:SetText("Price each")
  f.price = editBox(top, 116); f.price:SetPoint("TOPLEFT", mx + 4, -96)
  f.price:SetScript("OnTextChanged", function(self, user) if user then edited.price = self:GetText() end; Win.UpdateTotals() end)
  f.pricePct = text(top); f.pricePct:SetPoint("LEFT", f.price, "RIGHT", 8, 0)
  f.why = text(top); f.why:SetPoint("TOPLEFT", mx, -122); f.why:SetWidth(208); f.why:SetHeight(42)
  f.why:SetJustifyV("TOP")
  if f.why.SetWordWrap then f.why:SetWordWrap(true) end
  -- Hover the reasons for the sales pace and your own auctions of the item (set in DrawDetail).
  f.whyHit = CreateFrame("Frame", nil, top)
  f.whyHit:SetPoint("TOPLEFT", f.why, "TOPLEFT"); f.whyHit:SetSize(208, 42)
  f.whyHit:SetScript("OnEnter", function(self)
    if not (self.lines and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("This price against the market")
    local tones = { good = { 0.33, 0.87, 0.33 }, bad = { 1, 0.4, 0.4 }, warn = { 1, 0.8, 0.4 } }
    for _, l in ipairs(self.lines) do
      local c = tones[l[2]] or { 0.85, 0.85, 0.85 }
      GameTooltip:AddLine(l[1], c[1], c[2], c[3], true)
    end
    GameTooltip:AddLine("Worked out from listings, not from sales: a cancel looks the same as a sale.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  f.whyHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  -- Right, top right: totals and Post
  local tx = 446
  local div2 = top:CreateTexture(nil, "ARTWORK"); div2:SetColorTexture(CW.C("divider"))
  div2:SetPoint("TOPLEFT", tx - 10, -10); div2:SetSize(1, 148)
  -- Reads as a sum: the sale, less the AH cut, is what you get (the line that matters, in gold);
  -- the deposit sits apart, as it comes back when the auction sells. Each line has a hover tip.
  local SUM = {
    { "Buyers pay", "The sale before the AH cut: price each times how many." },
    { "AH cut", "The auction house's share, taken when it sells." },
    { "You get", "After the AH cut: what reaches your mailbox when everything sells.", sum = true },
    { "Deposit", "Paid now, when you post. It comes back if the auction sells; it is lost if the auction expires or you cancel it.", quiet = true },
  }
  f.SUM = SUM
  f.sumRows = CW.SumRows(top, #SUM, 0) -- the same "how it adds up" lines as the Search & Buy tab's
  f.sumX = tx
  Win.SetSum({})
  f.post = button(top, "Post", 126, function() Win.Post() end)
  f.post:SetHeight(30); f.post:SetPoint("BOTTOMRIGHT", -10, 10)
  -- The line under the sum stops above Post: two short lines, the long story in its hover tip.
  f.totals = text(top); f.totals:SetPoint("TOPLEFT", tx, -92)
  f.totals:SetPoint("BOTTOMRIGHT", f.post, "TOPRIGHT", 0, 4)
  f.totals:SetJustifyV("TOP")
  if f.totals.SetWordWrap then f.totals:SetWordWrap(true) end
  local tipHit = CreateFrame("Frame", nil, top)
  tipHit:SetPoint("TOPLEFT", f.totals, "TOPLEFT", 0, 2); tipHit:SetPoint("BOTTOMRIGHT", f.totals, "BOTTOMRIGHT", 0, -2)
  f.totalsHit = tipHit
  CW.Tip(tipHit, "Your place in line", QUEUE_TIP)

  -- Right, below: the live listings, cheapest first; click one to match its price
  local lb = box(f, RX, -176, 848 - RX, LIST_ROWS * LIST_H + 32)
  local cols = { { "For sale", 10, 70, "RIGHT", "How many are listed at this price." },
    { "Price each", 100, 110, "RIGHT", "What each one is listed for. Click a row to use its price." },
    { "% of market", 230, 90, "RIGHT", "This price against the market's usual price (the median): under 100% is cheaper than usual." },
    { "", 340, 200, "LEFT" } }
  -- The same listing ladder as the Search & Buy tab's.
  f.listings = W.Ladder(lb, cols, { x = 5, y = -26, headY = -9, w = 848 - RX - 10, rows = LIST_ROWS, rowH = LIST_H,
    onClick = function(self) if self.unit then Win.UsePrice(self.unit) end end })

  f.status = text(f); f.status:SetPoint("BOTTOMLEFT", RX + 4, PAD); f.status:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

-- The money lines on the right: Buyers pay, AH cut, You get, Deposit (values: their texts, "" blank).
function Win.SetSum(values)
  local rows = {}
  for i, l in ipairs(f.SUM) do rows[i] = { l[1], values[i] or "", l[2], sum = l.sum, quiet = l.quiet } end
  f.sumRows:Set(rows, f.sumX, -10, 10)
  f.sum = {}
  for i = 1, #f.SUM do f.sum[i] = f.sumRows.rows[i].value end
end

local function priceText(row)
  local s = Win.SuggestFor(row)
  if not s then return "|cff888888--|r" end
  if s.early then return "|cffaaaaaa" .. C.Short(s.price) .. "|r" end -- our price, not checked yet
  if s.basis == "floor" then return "|cffff9933" .. C.Short(s.price) .. "|r" end
  return C.Short(s.price)
end

function Win.Scroll(step)
  offset = math.max(0, math.min(offset + step, math.max(0, #entries - ITEM_ROWS)))
  Win.DrawList()
end

-- What the bag list sorts on for a row: name, count, price each (Hand's suggested price) or the
-- stack's value after the AH cut at that price. nil when not known yet (those go last).
local function sortValue(r, key)
  if key == "name" then return (r.name or ""):lower() end
  if key == "count" then return r.count end
  local s = Win.SuggestFor(r)
  local each = s and s.price
  if key == "each" or not each then return each end
  return (ns.Pricing.Net(each, r.count or 1, cutBps()))
end

local function sortRows(list, key, desc)
  local v = {}
  for _, r in ipairs(list) do v[r] = sortValue(r, key) end
  table.sort(list, function(a, b)
    local x, y = v[a], v[b]
    if x == y or x == nil and y == nil then return (a.name or "") < (b.name or "") end
    if x == nil then return false end
    if y == nil then return true end
    if desc then return x > y end
    return x < y
  end)
  return list
end

-- Sorts the bag list by key (BAG_SORTS); the same key again reverses it. Counts and money start
-- highest first. Kept in settings.
function Win.SortBags(key)
  local p = S().post
  if p.bagSort == key then p.bagDesc = not p.bagDesc
  else p.bagSort, p.bagDesc = key, (key == "count" or key == "each" or key == "value") end
  offset = 0
  Win.DrawList()
end

-- The left list, with a header for each kind of item.
local showHidden = false
function Win.IsFavorite(id) return S().post.favorites[id] == true end
function Win.IsHidden(id) return S().post.hidden[id] == true end
function Win.SetFavorite(id, on) S().post.favorites[id] = on or nil; if on then S().post.hidden[id] = nil end; Win.DrawList() end
function Win.SetHidden(id, on) S().post.hidden[id] = on or nil; if on then S().post.favorites[id] = nil end; Win.DrawList() end
function Win.ShowHidden(on) if on == nil then on = not showHidden end; showHidden = on; Win.DrawList() end

-- Right-click on a bag item: favourite it (listed first) or hide it (left out).
function Win.ItemMenu(anchor, row)
  local fav, hid = Win.IsFavorite(row.id), Win.IsHidden(row.id)
  return W.OpenMenu(anchor, {
    { text = fav and "Remove from favourites" or "Favourite: list it first", value = "fav" },
    { text = hid and "Show it again" or "Hide: I don't sell this", value = "hide" },
  }, function(v)
    if v == "fav" then Win.SetFavorite(row.id, not fav) else Win.SetHidden(row.id, not hid) end
  end, 170)
end

-- The left list, with a header for each kind of item: reposts first, then favourites, then the
-- rest by kind; hidden items only when shown, last.
local function buildEntries()
  local groups, order = {}, {}
  local reposts, favs, hidden = {}, {}, {}
  for _, r in ipairs(rows) do
    local name = CLASS_NAME[classOf(r.id) or -1] or "Other"
    if ns.Reposts.Get(r.id) then reposts[#reposts + 1] = r; name = nil
    elseif Win.IsHidden(r.id) then hidden[#hidden + 1] = r; name = nil
    elseif Win.IsFavorite(r.id) then favs[#favs + 1] = r; name = nil end
    if name then
      if not groups[name] then groups[name] = {}; order[#order + 1] = name end
      table.insert(groups[name], r)
    end
  end
  table.sort(order)
  local key, desc = S().post.bagSort or "kind", S().post.bagDesc
  if key ~= "kind" then -- one flat list in that order (reposts and favourites still first)
    local all = {}
    for _, name in ipairs(order) do for _, r in ipairs(groups[name]) do all[#all + 1] = r end end
    groups, order = { ["All items"] = sortRows(all, key, desc) }, #all > 0 and { "All items" } or {}
    sortRows(reposts, key, desc); sortRows(favs, key, desc)
  elseif desc then -- Kind reversed: the kinds in reverse order
    local rev = {}
    for i = #order, 1, -1 do rev[#rev + 1] = order[i] end
    order = rev
  end
  entries = {}
  if #reposts > 0 then -- cancelled to post again cheaper: first
    entries[#entries + 1] = { header = "|cff6fb7d4To repost|r" }
    for _, r in ipairs(reposts) do entries[#entries + 1] = { row = r } end
  end
  if #favs > 0 then
    entries[#entries + 1] = { header = "|cffffd100Favourites|r" }
    for _, r in ipairs(favs) do entries[#entries + 1] = { row = r } end
  end
  for _, name in ipairs(order) do
    if (#order > 1 or #reposts > 0 or #favs > 0) and (key == "kind" or #reposts > 0 or #favs > 0) then entries[#entries + 1] = { header = name } end
    for _, r in ipairs(groups[name]) do entries[#entries + 1] = { row = r } end
  end
  if #hidden > 0 then
    entries[#entries + 1] = { header = "|cff888888" .. (showHidden and "Hidden (click to fold)" or ("Hidden: " .. #hidden .. " (click to show)")) .. "|r", toggle = true }
    if showHidden then for _, r in ipairs(hidden) do entries[#entries + 1] = { row = r, dim = true } end end
  end
end

function Win.DrawList()
  buildEntries()
  offset = math.max(0, math.min(offset, math.max(0, #entries - ITEM_ROWS)))
  f.header:SetText(#rows == 0 and "Nothing to post" or ("Your bags  |cffaaaaaa" .. #rows .. "|r"))
  local key = S().post.bagSort or "kind"
  for k, h in pairs(f.bagHeads) do h:SetActive(k == key, S().post.bagDesc) end
  for i = 1, ITEM_ROWS do
    local b, e = f.list[i], entries[i + offset]
    b.row = e and e.row
    b.toggle = e and e.toggle
    if e and e.header then
      b.head:SetText(e.header); b.head:Show()
      b.icon:Hide(); b.name:SetText(""); b.count:SetText(""); b.price:SetText(""); b.hl:Hide()
      b:Show()
    elseif e then
      local row = e.row
      b.head:Hide(); b.icon:Show()
      b.icon:SetTexture(row.icon)
      local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(row.id)
      CW.Fit(b.name, (e.dim and "|cff888888" or ("|cff" .. (QCOL[q or 1] or "ffffff"))) .. row.name .. "|r"
        .. (row.ilvl and ("  |cffaaaaaa" .. row.ilvl .. "|r") or ""))
      local n = row.count
      b.count:SetText(n > 9999 and (math.floor(n / 1000) .. "k") or n > 999 and (string.format("%.1f", n / 1000):gsub("%.0$", "") .. "k") or n > 1 and n or "")
      if key == "value" then
        local v = sortValue(row, "value")
        b.price:SetText(v and C.Short(v) or "|cff888888--|r")
      else b.price:SetText(priceText(row)) end
      if same(sel, row) then b.hl:Show() else b.hl:Hide() end
      b:Show()
    else b:Hide() end
  end
end

-- Scrolls the left list so the row shows.
function Win.Reveal(row)
  buildEntries()
  for i, e in ipairs(entries) do
    if e.row and same(e.row, row) and (i <= offset or i > offset + ITEM_ROWS) then
      offset = math.max(0, math.min(i - 1, #entries - ITEM_ROWS))
    end
  end
end

local MODE_HELP = {
  undercut = "Undercut the lowest other seller by",
  match = "Same price as the lowest other seller",
  market = "Merchant's Eye's market price",
  pct = "A percent of the market price:",
  margin = "What you paid, plus a margin of",
}

local function drawMode()
  local mode = Win.ModeFor(sel and sel.id)
  f.mode:Refresh()
  f.modeName:SetText(MODE_HELP[mode] or "")
  local v = modeValueText(mode)
  if v then
    f.modeValue:Show(); f.modeUnit:Show()
    if not (f.modeValue.HasFocus and f.modeValue:HasFocus()) then f.modeValue:SetText(v) end
    f.modeUnit:SetText(mode == "undercut" and "" or "%")
  else f.modeValue:Hide(); f.modeUnit:Hide() end
end

-- The listings table: other sellers' tiers cheapest first, and yours.
local function drawListings(res)
  local list = {}
  if res then
    for _, t in ipairs(res.tiers) do list[#list + 1] = { qty = t.quantity, unit = t.unitPrice } end
    if res.ownQty and res.ownQty > 0 then list[#list + 1] = { qty = res.ownQty, unit = res.ownLowest, mine = true } end
    table.sort(list, function(a, b) return a.unit < b.unit end)
  end
  local q = sel and ns.Eye.Quote(sel.id)
  local market = q and (q.median or q.minBuyout)
  for i, b in ipairs(f.listings) do
    local l = list[i]
    b.unit = l and l.unit
    if l then
      local pct = ns.Results.Pct(l.unit, market)
      local pc = not pct and "|cff888888--|r" or ((pct <= 100 and "|cff55ff55" or "|cffff7755") .. pct .. "%|r")
      b.cells[1]:SetText(l.qty); b.cells[2]:SetText(C.Coins(l.unit)); b.cells[3]:SetText(pc)
      b.cells[4]:SetText(l.mine and "|cff6fb7d4yours|r" or "")
      b:Show()
    elseif i == 1 and sel then
      b.cells[1]:SetText(""); b.cells[2]:SetText("")
      b.cells[3]:SetText("")
      b.cells[4]:SetText(res and "|cff888888Nobody else is selling it|r" or "|cff888888Searching...|r")
      b:Show()
    else b:Hide() end
  end
end

function Win.DrawDetail()
  if f and f.whyHit then f.whyHit.lines = nil end
  drawMode()
  if not sel then
    f.head:Set(nil, "Pick an item to sell", "")
    f.why:SetText(""); f.price:SetText(""); f.qty:SetText(""); f.totals:SetText(""); f.pricePct:SetText("")
    drawListings(nil)
    f.post:Disable(); Win.UpdateTotals()
    return
  end
  f.head:Set(sel.icon, sel.name, (sel.ilvl and ("Item level " .. sel.ilvl .. ",  ") or "") .. sel.count .. " in your bags")
  local s, res = Win.SuggestFor(sel)
  drawListings(res)
  local waiting = ns.Search.IsOpen() and "Searching the auction house..." or "Open the auction house to price it"
  if not s then
    f.why:SetText(waiting)
    f.post:Disable()
    Win.UpdateTotals()
    return
  end
  if s.early then
    -- Our price for now; the search replaces it (unless you typed one) when it comes in.
    f.why:SetText(waiting .. "\n|cffaaaaaaUntil then: " .. (s.repost and "the price planned at the cancel"
      or MODE_LABEL[s.basis] or "our price") .. "|r")
    f.price:SetText(edited.price or C.Format(s.price))
    f.qty:SetText(edited.qty or tostring(s.qty))
    f.post:Disable()
    Win.UpdateTotals()
    return
  end
  local cost, costHow = ns.Eye.Cost(sel.id, sel.name)
  local perDay = ns.Eye.SoldPerDay(sel.id)
  local why = {}
  if #s.notes > 0 then why[#why + 1] = "|cffffcc66" .. table.concat(s.notes, ". ") .. "|r" end
  why[#why + 1] = "Floor " .. C.Coins(s.floor) .. (cost and (costHow == "materials" and (" (materials " .. C.Coins(cost) .. ")") or (" (you paid " .. C.Coins(cost) .. ")")) or (sel.vendorSell and sel.vendorSell > 0 and " (vendor)" or ""))
  -- Whether that pace held at this price (Eye's scans) as a short tag; the reasons and what your
  -- own auctions of it did are on the hover (f.whyHit), so the box stays three lines.
  local d = s.demand
  local tag = d and (d.caution and " |cffffcc66(may not hold here)|r" or d.level == "held" and " |cff55dd55(lowest held near this)|r") or ""
  if perDay then why[#why + 1] = W.PaceText(perDay) .. tag end
  local own = ns.Eye.OwnAuctions(sel.id, sel.name)
  local tip = {}
  for _, l in ipairs(d and d.lines or {}) do tip[#tip + 1] = { l.text, l.tone } end
  if own and own.text and own.text ~= "" then tip[#tip + 1] = { "Your auctions, 90 days: " .. own.text, "neutral" } end
  f.whyHit.lines = #tip > 0 and tip or nil
  if res.ownQty > 0 then why[#why + 1] = "You have " .. res.ownQty .. " listed" end
  if s.repost then
    table.insert(why, 1, "|cff6fb7d4Reposting " .. s.repost.qty .. " you cancelled: "
      .. (ns.Reposts.Mode() == "match" and "at the lowest price" or "under the lowest") .. "|r")
  end
  f.why:SetText(table.concat(why, "\n"))
  f.price:SetText(edited.price or (s.price and C.Format(s.price) or ""))
  f.qty:SetText(edited.qty or tostring(s.qty))
  f.post:Enable()
  Win.UpdateTotals()
end

-- Quantity: -1, +1 or "max" (everything in your bags).
function Win.Nudge(step)
  if not sel then return end
  local q = tonumber(f.qty:GetText()) or 0
  if step == "max" then q = sel.count else q = math.max(1, math.min(sel.count, q + step)) end
  edited.qty = tostring(q)
  f.qty:SetText(edited.qty)
  Win.UpdateTotals()
end

-- Uses a listing's price (clicked in the table).
function Win.UsePrice(unit)
  if not sel or not unit then return end
  edited.price = C.Format(unit)
  f.price:SetText(edited.price)
  Win.UpdateTotals()
end

-- A post waiting on the game's price warning is confirmed only as it was sent: changing the
-- price, the quantity or the duration gives it up, and the button is a fresh Post again, so
-- Confirm never posts values that are no longer on screen.
local function dropChangedWarning()
  local p = ns.Poster.Warned() and ns.Poster.pending
  if not (p and sel) then return end
  if C.Parse(f.price:GetText()) ~= p.unitPrice or tonumber(f.qty:GetText()) ~= p.qty or S().post.duration ~= p.duration then
    ns.Poster.Abandon()
    status = "Changed since the warning: click Post to post the new price"
  end
end

function Win.UpdateTotals()
  if not f then return end
  dropChangedWarning()
  local d = S().post.duration
  f.durations.Refresh(d)
  Win.SetSum({})
  f.post:SetText(ns.Poster.Warned() and "Confirm" or "Post")
  if not sel then f.status:SetText(status); return end
  local unit, qty = C.Parse(f.price:GetText()), tonumber(f.qty:GetText())
  local q = ns.Eye.Quote(sel.id)
  local pct = unit and ns.Results.Pct(unit, q and (q.median or q.minBuyout))
  f.pricePct:SetText(pct and (((pct <= 100) and "|cff55ff55" or "|cffff7755") .. pct .. "%|r of market") or "")
  if unit and qty and qty > 0 then
    local net, cut = ns.Pricing.Net(unit, qty, cutBps())
    local dep = ns.Poster.Deposit(sel, d, qty)
    local s = Win.SuggestFor(sel)
    Win.SetSum({ C.Coins(unit * qty), "|cffff7755-" .. C.Coins(cut or (unit * qty - net)) .. "|r",
      "|cff55ff55" .. C.Coins(net) .. "|r", dep and ("|cffff7755-" .. C.Coins(dep) .. "|r") or "?" })
    -- Only when the chosen duration likely runs out before these sell (Pricing.DurationHint).
    -- Only cheaper stock is ahead of yours (Pricing.Queue); stock at your price is shown as competition.
    local q = queueFor(sel, unit)
    local hint = q and ns.Pricing.DurationHint(ns.Eye.SoldPerDay(sel.id), q.cheaper, qty, ns.HandConfig.DURATION_HOURS[d])
    local tied = q and q.same and q.same > 0
      and ("|cffcccccc" .. (q.cheaper == 0 and "None cheaper. " or "") .. q.same .. " others at your price: newest sells first|r")
    local warn = (s and unit < s.floor) and "|cffff5555Below your floor|r"
      or (hint and ("|cffffcc66" .. hint.text .. "|r"))
      or tied
      or (dep and "|cff888888Deposit comes back if it sells, lost if it expires or you cancel|r" or "")
    f.totals:SetText(warn)
    if hint and warn:find(hint.text, 1, true) then CW.Tip(f.totalsHit, "Time to sell", hint.detail .. "\n\n" .. QUEUE_TIP)
    else CW.Tip(f.totalsHit, "Your place in line", QUEUE_TIP) end
    if Win.Guarded() then f.post:SetText("|cffffcc66Confirm low price|r")
    elseif ns.Poster.Warned() then -- the game's Confirm, set above
    elseif inRun(sel) and run.paused then f.post:SetText("|cffffcc66New price: OK|r")
    elseif inRun(sel) then f.post:SetText("Post " .. (run.posted + 1) .. " of " .. run.total)
    elseif sel.item and qty == 1 and #copiesOf(sel) > 1 then f.post:SetText("Post 1 of " .. #copiesOf(sel))
    else f.post:SetText("Post " .. qty .. (qty == 1 and " item" or " items")) end
  else
    f.totals:SetText(f.price:GetText() ~= "" and not unit and "|cffff5555Price not understood: try 1g 2s 3c|r" or "")
  end
  f.status:SetText(status)
end

-- Asks the auction house for the row's listings: a commodity search, or an item's auctions.
local function lookUp(row)
  if not ns.Search.IsOpen() then return end
  if row.item then ns.Browse.LoadItem(row.key) else ns.Search.Queue({ row.id }, true) end
end

function Win.Select(row)
  if not inRun(row) then run = nil end
  if not same(sel, row) then
    edited = run and { price = C.Format(run.unit), qty = "1" } or {}
    ns.Poster.Abandon(); f.post:SetText("Post")
  end
  sel, status = row, ""
  lookUp(row)
  Win.DrawList(); Win.DrawDetail()
end

function Win.PriceAll()
  local ids = {}
  for _, r in ipairs(rows) do if not r.item then ids[#ids + 1] = r.id end end -- gear: one at a time
  local n = ns.Search.Queue(ids)
  status = ns.Search.IsOpen() and ("Searching " .. n .. " items...") or "Open the auction house first"
  Win.UpdateTotals()
end

-- Low price guard: why this price needs a second click (far under market, or under your floor),
-- or nil when it's fine. A typo such as 1s for 1g is caught before the auction goes up.
function Win.GuardReason(row, unit)
  if not (row and unit) then return nil end
  local p = S().post
  local q = ns.Eye.Quote(row.id)
  local market = q and (q.median or q.minBuyout)
  local pct = ns.Results.Pct(unit, market)
  if (p.guardPct or 0) > 0 and pct and pct < p.guardPct then
    return "That's only " .. pct .. "% of market (" .. C.Coins(market) .. ")"
  end
  local s = p.guardFloor and Win.SuggestFor(row)
  if s and s.floor and unit < s.floor then return "That's under your floor of " .. C.Coins(s.floor) end
  return nil
end
local function guardKey(unit, qty) return sel and ((sel.uid or sel.id) .. ":" .. tostring(unit) .. ":" .. tostring(qty)) end
function Win.Guarded() return guarded ~= nil and guarded == guardKey(C.Parse(f.price:GetText()), tonumber(f.qty:GetText())) end

function Win.Post()
  if ns.Poster.Warned() then
    local ok, why = ns.Poster.Confirm()
    status = ok and "Posting..." or ("|cffff5555" .. why .. "|r")
    f.post:SetText("Post")
    Win.UpdateTotals()
    return ok, why
  end
  if not sel then return end
  if run and run.paused and inRun(sel) then
    -- Someone listed it cheaper mid-batch: this click only says you've seen the new price.
    run.paused = nil
    status = "Price checked: click Post " .. (run.posted + 1) .. " of " .. run.total .. " to go on"
    Win.UpdateTotals()
    return false, "paused"
  end
  local unit, qty = C.Parse(f.price:GetText()), tonumber(f.qty:GetText())
  local reason = Win.GuardReason(sel, unit)
  if reason and not Win.Guarded() then
    guarded = guardKey(unit, qty)
    status = "|cffffcc66" .. reason .. ": click Confirm low price to post anyway|r"
    Win.UpdateTotals()
    return false, "guard"
  end
  if sel.item and not inRun(sel) then
    local n = #copiesOf(sel)
    run = n > 1 and { id = sel.id, ks = keyOf(sel), posted = 0, total = n, done = {} } or nil
  end
  if inRun(sel) then
    run.unit, run.guardOk = unit, reason ~= nil
    run.low = lowestOther(resultsFor(sel))
  end
  guarded = nil
  -- Others at this price now, so My Auctions can later tell the ones posted after yours.
  local q, res = queueFor(sel, unit)
  local fresh = res and (not res.at or not time or time() - res.at < 300)
  local ok, why = ns.Poster.Post(sel, qty, unit, S().post.duration, fresh and q and q.same or nil)
  status = ok and "Posting..." or ("|cffff5555" .. why .. "|r")
  Win.UpdateTotals()
  return ok, why
end

-- Picks the next copy of the batch at the same price, or ends the batch when none are left.
local function advance()
  local left = {}
  for _, r in ipairs(rows) do if inRun(r) and not run.done[r.uid] then left[#left + 1] = r end end
  local each = C.Coins(run.unit)
  if #left == 0 then
    status = "|cff55ff55Posted all " .. run.posted .. " at " .. each .. " each|r"
    sel, run, edited, guarded = nil, nil, {}, nil
    return
  end
  sel = left[1]
  run.total = run.posted + #left
  edited = { price = C.Format(run.unit), qty = "1" }
  guarded = run.guardOk and guardKey(run.unit, 1) or nil -- a low price you confirmed stays confirmed
  status = "|cff55ff55Posted " .. run.posted .. " of " .. run.total .. " at " .. each .. " each|r"
  Win.Reveal(sel)
  lookUp(sel) -- fresh listings, to catch anyone listing it cheaper meanwhile
end

function Win.Refresh()
  if not (f and f:IsShown()) then return end
  rows = ns.Bags.Postable(true)
  if run then -- a posted copy that has left your bags is done with; its slot may hold another later
    local here = {}
    for _, r in ipairs(rows) do here[r.uid] = true end
    for uid in pairs(run.done) do if not here[uid] then run.done[uid] = nil end end
  end
  if sel then
    local keep
    for _, r in ipairs(rows) do if same(r, sel) then keep = r end end
    if not keep and not run then edited = {} end
    sel = keep
  end
  if run and (not sel or run.done[sel.uid]) then advance() end
  Win.DrawList(); Win.DrawDetail()
  return rows
end

-- Opens the Sell tab on an item from your bags (scrolled into view and picked). bag and slot
-- pick that very piece of gear; without them the first one of that item. Returns true, or false
-- when Hand can't post it (soulbound, or not in your bags).
function Win.PickItem(id, bag, slot)
  ns.Window.Show("post")
  local pick
  for _, r in ipairs(rows) do
    if r.id == id then
      if not r.item or not bag or (r.bag == bag and r.slot == slot) then pick = r; break end
      pick = pick or r
    end
  end
  if not pick then return false end
  Win.Reveal(pick)
  Win.Select(pick)
  return true
end

-- Right-clicking an item in your bags (or dropping it on the auction house) hands it to the
-- game's sell frame. While Hand stands in for that window, the item goes to Hand's Sell tab
-- instead; something Hand can't post (soulbound, say) swaps to the game's window.
local lastPick = {}
function Win.FromGameAH(loc)
  if not (loc and ns.Window.IsShown() and ns.Window.GameAHHidden()) then return false end
  if loc.IsValid and not loc:IsValid() then return false end
  local id = C_Item and C_Item.GetItemID and C_Item.GetItemID(loc)
  if not id then return false end
  local now = GetTime()
  if lastPick.id == id and lastPick.at == now then return true end -- the same click seen twice
  lastPick.id, lastPick.at = id, now
  local bag, slot
  if loc.GetBagAndSlot then bag, slot = loc:GetBagAndSlot() end
  if Win.PickItem(id, bag, slot) then return true end
  ns.Window.SwitchToGameAH()
  ns.HandPrint("Hand can't post that one, so the game's auction house has it ready. The Merchant's Hand tab on it switches back.")
  return false
end

local hooked = false
function Win.HookGameAH()
  local ah = AuctionHouseFrame
  if hooked or not (ah and hooksecurefunc) then return hooked end
  hooked = true
  local function on(_, loc) pcall(Win.FromGameAH, loc) end
  if ah.SetPostItem then hooksecurefunc(ah, "SetPostItem", on) end
  for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
    local fr = ah[key]
    if fr and fr.SetItem then hooksecurefunc(fr, "SetItem", on) end
  end
  return hooked
end
On("AUCTION_HOUSE_SHOW", function() Win.HookGameAH() end)

function Win.Frame() return f end
function Win.Selected() return sel end
function Win.Status() return status end

ns.Search.Listen(function(id)
  if not (f and f:IsShown()) then return end
  Win.DrawList()
  if id == nil or (sel and sel.id == id) then Win.DrawDetail() end
  if ns.Search.Pending() == 0 and status:match("^Searching") then status = ""; Win.UpdateTotals() end
end)

ns.Browse.Listen(function(kind, ks)
  if kind ~= "listings" or not (f and f:IsShown() and sel and sel.item) then return end
  if ks ~= ns.Results.KeyString(sel.key) then return end
  local low = run and not run.paused and run.posted > 0 and inRun(sel) and lowestOther(resultsFor(sel))
  if low and low < (run.low or run.unit) then
    -- Listed cheaper since the batch began: show the new suggestion and hold the next click.
    run.paused, run.low = true, low
    edited.price = nil
    status = "|cffffcc66Someone listed one at " .. C.Coins(low) .. " (you were posting at " .. C.Coins(run.unit)
      .. "): the price is updated, check it|r"
  end
  Win.DrawList(); Win.DrawDetail()
end)

ns.Poster.onUpdate = function(kind, id, info)
  f.post:SetText("Post")
  if kind == "posted" then
    status = "|cff55ff55Posted " .. info.qty .. " at " .. C.Coins(info.unitPrice) .. " each|r"
    ns.Reposts.Posted(id, info.qty)
    edited = {}
    if run and info.row and inRun(info.row) then
      run.posted, run.unit = run.posted + 1, info.unitPrice
      run.done[info.row.uid] = true
      edited = { price = C.Format(run.unit), qty = "1" }
    end
    if ns.Search.IsOpen() and not info.item then ns.Search.Queue({ id }, true) end
  elseif kind == "warning" then
    status = "|cffffcc66The game says this price is unusual: click Confirm to post anyway|r"
    f.post:SetText("Confirm")
    Win.UpdateTotals()
    return
  elseif kind == "failed" then
    status = "|cffff5555" .. tostring(info) .. "|r"
    if run then -- stop the batch: check your auctions before going on
      if run.posted > 0 then status = status .. " |cffaaaaaa(stopped after " .. run.posted .. " of " .. run.total .. ")|r" end
      run = nil
    end
  end
  Win.Refresh()
  Win.UpdateTotals()
end

On("BAG_UPDATE_DELAYED", function() Win.Refresh() end)
On("AUCTION_HOUSE_CLOSED", function() run = nil end)
function Win.Batch() return run end

ns.Window.Add("post", "Sell", function(parent) build(parent); return f end, function() Win.Refresh() end)

return Win
