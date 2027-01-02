-- The My Auctions tab: your auctions with the price each against the lowest other seller, so you
-- can see which are undercut. Opening the tab lists and checks them; Cancel then Confirm cancels one.
local _, ns = ...
local On = ns.Modules.On("auctions")
local P = {}
ns.AuctionsPanel = P

local W, C = ns.HandWidgets, ns.Currency
local CW = ns.Widgets -- Eye\'s widgets and theme colours
local box = W.Box
local PAD, ROW_H, ROWS = 12, 20, 19
local LIST_W, BOX_H = 572, 420             -- the auctions list box; the detail box sits to its right
local DX = PAD + LIST_W + 8                 -- left edge of the detail box
local f, sel, offset, status = nil, nil, 0, ""
local filter, show = "", "all"              -- name search; which auctions: all, undercut, lowest, sold
local sortCol, sortDesc = "status", false

local coloured = ns.Widgets.Quality -- item name in its quality colour

-- The status column for a row.
function P.StatusText(r)
  if r.sold then return "|cff888888Sold|r" end
  local s = r.status or { state = "unknown" }
  if s.state == "undercut" then return "|cffff5555Undercut by " .. C.Short(s.by) .. "|r" end
  if s.state == "floor" then return "|cffff9955Under your floor|r" end
  if s.state == "slight" then return "|cffffcc66Under by " .. C.Short(s.by) .. "|r |cff888888(small)|r" end
  if s.state == "lowest" then return "|cff55ff55Lowest|r" end
  if s.state == "alone" then return "|cff55ff55Only seller|r" end
  if s.state == "tied" then
    local newer = r.below and r.below.newer
    if newer and newer > 0 then return "|cffffcc66Tied: " .. newer .. " newer sell first|r" end
    return "|cffffd100Tied for lowest|r"
  end
  return ns.Owned.Checking() and "|cff888888checking...|r" or "|cff888888--|r"
end

-- How much is listed under your price: "40 for 3g 20s", "none" or "--" (not checked yet).
function P.BelowText(r)
  if not r or r.sold then return "" end
  local b = r.below
  if not b then return "|cff888888--|r" end
  if b.units == 0 then return "|cff55ff55none|r" end
  return "|cffff5555" .. b.units .. (b.partial and "+" or "") .. "|r for " .. C.Short(b.cost)
end

-- Others at your price: "6", "6, 2+ newer" (2+ posted after yours, so they sell first), "none"
-- or "--" (not checked, or the list was cut short).
function P.SameText(r)
  if not r or r.sold then return "" end
  local b = r.below
  if not (b and b.same) then return "|cff888888--|r" end
  if b.same == 0 then return "|cff55ff55none|r" end
  return tostring(b.same) .. ((b.newer and b.newer > 0) and (", |cffffcc66" .. b.newer .. "+ newer|r") or "")
end

-- How long what sells before yours takes (Undercut.DaysText): "~2 days at 20/day"; "none
-- ahead" when nothing cheaper or newer is listed ("none cheaper" while others at your price may
-- be newer: their posting time is not known); "--" when not checked.
function P.AheadText(r)
  if not r or r.sold then return "" end
  local b = r.below
  if not b then return "|cff888888--|r" end
  local days = ns.Undercut.DaysText(b)
  if days then return days end
  if (b.same or 0) > 0 and b.newer == nil then return "|cff888888none cheaper|r" end
  return "|cff55ff55none ahead|r"
end

-- The list's Under column: units other sellers list under your price ("" for none or unchecked).
function P.UnderCount(r)
  local b = not (r and r.sold) and r and r.below
  if not b or b.units == 0 then return "" end
  return "|cffff5555" .. b.units .. (b.partial and "+" or "") .. "|r"
end

local function setStatus(t) status = t or ""; if f then f.status:SetText(status) end end

-- Which "show" group a row is in.
local function groupOf(r)
  if r.sold then return "sold" end
  local st = (r.status or {}).state
  if st == "undercut" then return "undercut" end
  if st == "lowest" or st == "alone" or st == "tied" then return "lowest" end
  return "other"
end

local SHOWS = { { "all", "All" }, { "undercut", "Undercut" }, { "lowest", "Lowest" }, { "sold", "Sold" } }

-- Status: undercut first, then tied, unchecked, lowest; sold ones last.
local RANK = { undercut = 0, floor = 1, slight = 1, tied = 1, unknown = 2, lowest = 3, alone = 3 }
local function rank(r) return r.sold and 9 or RANK[(r.status or {}).state or "unknown"] or 2 end
local KEYS = {
  name = function(r) return (r.name or ""):lower() end,
  qty = function(r) return r.qty or 0 end,
  each = function(r) return r.unit or 0 end,
  low = function(r) return (not r.sold and ns.Owned.Lowest(r)) or math.huge end,
  under = function(r) return (not r.sold and r.below and r.below.units) or -1 end,
  status = rank,
  time = function(r) return r.sold and math.huge or r.timeLeftSeconds or ((r.timeLeft or 0) * 1e6) end,
}

-- The auctions shown: the search and the "show" tab applied, sorted by the picked column.
function P.Rows()
  local rows, needle = {}, filter:lower()
  for _, r in ipairs(ns.Owned.rows) do
    local nameOK = needle == "" or (r.name or ""):lower():find(needle, 1, true)
    if nameOK and (show == "all" or groupOf(r) == show) then rows[#rows + 1] = r end
  end
  local key = KEYS[sortCol] or rank
  table.sort(rows, function(a, b)
    local x, y = key(a), key(b)
    if x ~= y then if sortDesc then return x > y end return x < y end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return (a.auctionID or 0) < (b.auctionID or 0)
  end)
  return rows
end

local function counts()
  local n = { all = #ns.Owned.rows, undercut = 0, lowest = 0, sold = 0, other = 0 }
  for _, r in ipairs(ns.Owned.rows) do local g = groupOf(r); n[g] = n[g] + 1 end
  return n
end

-- What cancelling an auction costs: the deposit it loses (the game keeps it), plus any fee. A
-- second value, when there is one, is the why (shown as the line's hover tip, so the line stays
-- one line above the Cancel buttons).
function P.LoseText(r)
  if not r or r.sold then return "" end
  local dep, exact = ns.Owned.DepositFor(r)
  local armed = ns.Owned.Armed()
  local fee = armed and armed.auctionID == r.auctionID and armed.cost or 0
  local newer = r.status and r.status.state == "tied" and r.below and r.below.newer
  local undercut = r.status and r.status.state == "undercut" or (newer and newer > 0)
  local lead = undercut and "|cffff7755Cancel to repost loses|r " or "Cancelling loses "
  if not dep then return lead .. "its deposit", "The amount is not known." end
  local floor = r.status and r.status.state == "floor" and r.status.floor
  local why = {}
  if undercut then why[#why + 1] = "The new post puts down its own deposit, back if it sells." end
  if floor then why[#why + 1] = "They sell under your floor of " .. C.Coins(floor) .. ": a repost would not beat them." end
  return lead .. (exact and "" or "about ") .. C.Coins(dep) .. " deposit" .. (fee > 0 and (" + " .. C.Coins(fee) .. " fee") or ""),
    #why > 0 and table.concat(why, " ") or nil
end

local function drawDetail()
  local d = f.detail
  for i, a in ipairs(d.labels) do a:SetShown(sel ~= nil); d.hits[i]:SetShown(sel ~= nil) end
  d.hint:SetShown(sel == nil)
  if not sel then
    d.icon:SetTexture(nil); W.FitText(d.name, "|cff888888Pick an auction|r", 848 - DX - 62)
    for _, v in ipairs(d.values) do v:SetText("") end
    d.state:SetText(""); d.sell:Hide(); d.lose:SetText("")
    return
  end
  d.icon:SetTexture(sel.icon)
  W.FitText(d.name, coloured(sel.name or "?", sel.quality), 848 - DX - 62)
  local low = not sel.sold and ns.Owned.Lowest(sel)
  local vals = {
    tostring(sel.qty or 1),
    sel.unit and C.Coins(sel.unit) or "|cff888888bid only|r",
    sel.buyout and C.Coins(sel.buyout) or "",
    low and C.Coins(low) or (low == false and "|cff888888nobody else|r" or "|cff888888--|r"),
    P.BelowText(sel),
    P.SameText(sel),
    P.AheadText(sel),
    sel.sold and "" or ns.Undercut.TimeText(sel.timeLeftSeconds, sel.timeLeft),
  }
  for i, v in ipairs(d.values) do v:SetText(vals[i] or "") end
  local lose, why = P.LoseText(sel)
  CW.Fit(d.lose, why and (lose .. " |cff888888(?)|r") or lose)
  CW.Tip(d.loseHit, "Cancelling", why)
  d.state:SetText(P.StatusText(sel))
  d.sell:SetShown(not sel.sold and ns.Modules.IsOn("sell")) -- Sell more opens the Sell tab
end

function P.Draw()
  if not (f and f:IsShown()) then return end
  local rows = P.Rows()
  offset = math.max(0, math.min(offset, math.max(0, #rows - ROWS)))
  if sel then
    local still = false
    for _, r in ipairs(ns.Owned.rows) do if r.auctionID == sel.auctionID then still = true; sel = r end end
    if not still then sel = nil; ns.Owned.Disarm() end
  end
  for i = 1, ROWS do
    local b, r = f.rows[i], rows[i + offset]
    b.row = r
    if r then
      b.icon:SetTexture(r.icon)
      CW.Fit(b.name, coloured(r.name or "?", r.quality))
      b.qty:SetText(r.qty or "")
      b.each:SetText(r.unit and C.Short(r.unit) or "|cff888888bid only|r")
      local low = not r.sold and ns.Owned.Lowest(r)
      b.low:SetText(low and C.Short(low) or (low == false and "|cff888888none|r" or ""))
      b.under:SetText(P.UnderCount(r))
      b.state:SetText(P.StatusText(r))
      b.time:SetText(r.sold and "" or ns.Undercut.TimeText(r.timeLeftSeconds, r.timeLeft))
      if sel and sel.auctionID == r.auctionID then b.hl:Show() else b.hl:Hide() end
      if i % 2 == 0 then b.stripe:Show() else b.stripe:Hide() end
      b:Show()
    else b:Hide() end
  end
  for col, h in pairs(f.heads) do
    h.text:SetText(h.label .. (col == sortCol and (sortDesc and " v" or " ^") or ""))
  end
  local n = counts()
  for _, t in ipairs(SHOWS) do
    local tab = f.shows[t[1]]
    tab:SetText(t[2] .. ((n[t[1]] or 0) > 0 and (" (" .. n[t[1]] .. ")") or ""))
    tab:SetSelected(show == t[1])
  end
  f.empty:SetText("")
  if not ns.Owned.loaded then f.empty:SetText(ns.Search.IsOpen() and "Loading your auctions..." or "Open the auction house to see your auctions")
  elseif #ns.Owned.rows == 0 then f.empty:SetText("You have no auctions up")
  elseif #rows == 0 then f.empty:SetText(filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "None here") end
  f.range:SetText(#rows > ROWS and string.format("%d-%d of %d", offset + 1, math.min(offset + ROWS, #rows), #rows) or "")

  local sum = ns.Undercut.Summary(ns.Owned.rows)
  if not ns.Owned.loaded or #ns.Owned.rows == 0 then f.summary:SetText("")
  else
    f.summary:SetText(string.format("%d up%s, %s%d undercut|r%s", sum.active,
      sum.sold > 0 and (", " .. sum.sold .. " sold") or "", sum.undercut > 0 and "|cffff5555" or "|cff55ff55",
      sum.undercut, ns.Owned.Checking() and "  |cff888888(checking prices...)|r" or ""))
  end
  -- Two short lines above Refresh: what it is all worth, and what reposting the undercut ones costs.
  local worth = ns.Owned.loaded and #ns.Owned.rows > 0 and ("Worth " .. C.Coins(sum.value, { compact = 100 }) .. " at buyout, before the cut") or ""
  if sum.undercut > 0 then
    local dep, known = ns.Owned.UndercutDeposits()
    worth = worth .. "\nReposting undercut: " .. (known and "" or "at least ") .. C.Coins(dep, { compact = 1 }) .. " in deposits"
  end
  f.worth:SetText(worth)

  local armed = ns.Owned.Armed()
  if armed then
    f.cancel:SetText(armed.cost and armed.cost > 0 and ("Confirm (fee " .. C.Short(armed.cost) .. ")") or "Confirm cancel")
  else f.cancel:SetText("Cancel auction") end
  if f.cancel.SetEnabled then f.cancel:SetEnabled(sel ~= nil and not sel.sold) end
  if f.repost.SetEnabled then f.repost:SetEnabled(sel ~= nil and not sel.sold and not sel.cancelling) end
  local uc = ns.Owned.Undercut()
  local nx = uc[1]
  if nx then
    local dep = ns.Owned.DepositFor(nx)
    f.nextUC:SetText("Next (of " .. #uc .. "): " .. coloured(nx.name or "?", nx.quality) .. " x" .. (nx.qty or 1)
      .. (dep and ("  |cffff7755-" .. C.Short(dep) .. "|r") or ""))
  else f.nextUC:SetText("|cff888888No undercut auctions|r") end
  if f.cancelAll.SetEnabled then f.cancelAll:SetEnabled(#uc > 0); f.repostAll:SetEnabled(#uc > 0) end
  drawDetail()
  f.status:SetText(status)
end

function P.Select(r)
  if sel ~= r then ns.Owned.Disarm() end
  sel = r
  setStatus("")
  P.Draw()
end

-- The name search (part of a name, any case).
function P.SetFilter(text)
  filter = text or ""
  offset = 0
  if f and f.search and f.search:GetText() ~= filter then f.search:SetText(filter) end
  P.Draw()
end

function P.Show(kind) show = kind or "all"; offset = 0; P.Draw() end

function P.SortBy(col)
  if sortCol == col then sortDesc = not sortDesc else sortCol, sortDesc = col, col == "under" end -- most under you first
  P.Draw()
end

-- Cancel: the first click asks for Confirm (and shows any fee), the second cancels.
function P.Cancel()
  if not sel then return false end
  if ns.Owned.Armed() then
    local ok, why = ns.Owned.ConfirmCancel()
    setStatus(ok and ("Cancelling " .. (sel.name or "") .. "...") or ("|cffff5555" .. why .. "|r"))
    P.Draw()
    return ok, why
  end
  local ok, why = ns.Owned.ArmCancel(sel)
  if not ok then setStatus("|cffff5555" .. why .. "|r")
  else
    local dep = ns.Owned.DepositFor(sel)
    setStatus("Click Confirm to cancel " .. (sel.name or "") .. "; it goes back to your mailbox"
      .. (dep and (" and the " .. C.Short(dep) .. " deposit is lost") or ""))
  end
  P.Draw()
  return ok, why
end

local function cancelled(r, repost)
  local dep = ns.Owned.DepositFor(r)
  return "Cancelling " .. (r.name or "") .. (dep and (", " .. C.Short(dep) .. " deposit lost") or "")
    .. (repost and ": take it from the mail and it waits in the Sell tab to repost" or ": it comes back by mail")
end

-- Right-click: searches the auction's item in Search & Buy, to see who else sells it and at what.
function P.Competition(r)
  if not (r and ns.SearchPanel and ns.SearchPanel.SearchFor) then return false end
  if not ns.Modules.IsOn("buy") then
    setStatus("Seeing the other sellers needs Hand: Search & Buy, which is switched off")
    P.Draw()
    return false, "buy off"
  end
  local ok, why = ns.SearchPanel.SearchFor(r.id, r.name)
  if not ok then setStatus("|cffff5555" .. tostring(why) .. "|r"); P.Draw() end
  return ok, why
end

-- Cancel to repost the picked auction, in one click: it comes back by mail and waits in the Sell
-- tab, priced by the repost setting.
function P.CancelRepost()
  if not sel then return false end
  local r = sel
  local ok, why = ns.Owned.CancelNow(r, true)
  setStatus(ok and cancelled(r, true) or ("|cffff5555" .. why .. "|r"))
  P.Draw()
  return ok, why
end

-- Cancels the next undercut auction (the most undercut first); click again for the next one.
-- repost = queue each to post again.
function P.CancelNext(repost)
  local r = ns.Owned.Undercut()[1]
  if not r then setStatus("No undercut auctions left"); P.Draw(); return false, "none" end
  local ok, why = ns.Owned.CancelNow(r, repost)
  setStatus(ok and cancelled(r, repost) or ("|cffff5555" .. why .. "|r"))
  P.Draw()
  return ok, why
end

-- Sell more of the picked item: opens it in the Sell tab when some is in your bags.
function P.SellMore()
  if not sel then return false end
  if ns.PostWindow and ns.PostWindow.PickItem and ns.PostWindow.PickItem(sel.id) then return true end
  ns.Window.Show("auctions")
  setStatus("You have no " .. (sel.name or "more") .. " in your bags to sell")
  return false
end

function P.Refresh()
  local ok, why = ns.Owned.Refresh(true)
  if not ok then setStatus(why) else setStatus("") end
  P.Draw()
end


-- Columns of the list: key, label, x, width, justify.
local COLS = {
  { "name", "Name", 26, 152, "LEFT" }, { "qty", "Qty", 180, 36, "RIGHT" }, { "each", "Each", 220, 62, "RIGHT" },
  { "low", "Lowest", 286, 62, "RIGHT" }, { "under", "Under", 352, 44, "RIGHT" }, { "status", "Status", 404, 96, "LEFT" },
  { "time", "Time left", 502, 62, "LEFT" },
}

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandAuctions", parent)

  -- The list, in a box with All / Undercut / Lowest / Sold as tabs on its top edge
  local lb = box(f, PAD, -30, LIST_W, BOX_H)
  f.listBox = lb
  f.shows = {}
  local tx = 6
  for _, t in ipairs(SHOWS) do
    local b = W.Tab(lb, t[2], 96, function() P.Show(t[1]) end, W.BOX_COLOR)
    b:SetPoint("BOTTOMLEFT", lb, "TOPLEFT", tx, -3)
    f.shows[t[1]] = b
    tx = tx + 98
  end
  f.search = CW.Search(f, 150, "Search your auctions", function(t) P.SetFilter(t) end) -- Eye's search box
  f.search:SetPoint("BOTTOMRIGHT", lb, "TOPRIGHT", -4, 4)

  f.heads = {}
  for _, c in ipairs(COLS) do
    local h = CreateFrame("Button", nil, lb)
    h:SetSize(c[4], 16); h:SetPoint("TOPLEFT", c[3], -8)
    h.text = W.Text(h, "GameFontNormalSmall", c[5]); h.text:SetAllPoints()
    h.label = c[2]; h.text:SetText(c[2])
    h:SetScript("OnClick", function() P.SortBy(c[1]) end)
    f.heads[c[1]] = h
  end
  f.list = CreateFrame("Frame", nil, lb); f.list:SetPoint("TOPLEFT", 5, -26); f.list:SetSize(LIST_W - 10, ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, d) offset = math.max(0, offset - d * 3); P.Draw() end)
  f.empty = W.Text(f.list, "GameFontDisable", "CENTER"); f.empty:SetPoint("TOP", 0, -60); f.empty:SetWidth(LIST_W - 20)
  f.range = W.Text(lb, nil, "RIGHT"); f.range:SetPoint("BOTTOMRIGHT", -10, 6)
  f.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetSize(LIST_W - 10, ROW_H); b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b.stripe = b:CreateTexture(nil, "BACKGROUND"); b.stripe:SetAllPoints(); b.stripe:SetColorTexture(CW.C("stripe"))
    b.hl = b:CreateTexture(nil, "BORDER"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("pick")); b.hl:Hide()
    b.hover = b:CreateTexture(nil, "HIGHLIGHT"); b.hover:SetAllPoints(); b.hover:SetColorTexture(CW.C("rowHover"))
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 2, 0)
    local function cell(c, template)
      local t = W.Text(b, template, c[5]); t:SetPoint("LEFT", c[3] - 5, 0); t:SetWidth(c[4]); return t
    end
    b.name, b.qty, b.each = cell(COLS[1]), cell(COLS[2]), cell(COLS[3])
    b.low, b.under, b.state, b.time = cell(COLS[4]), cell(COLS[5]), cell(COLS[6]), cell(COLS[7])
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, mouse)
      if not self.row then return end
      if mouse == "RightButton" then P.Competition(self.row) else P.Select(self.row) end
    end)
    b:SetScript("OnEnter", function(self)
      if self.row and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.row.link or ns.Browse.LinkFor(self.row.key))
        local under = ns.Undercut.BelowText(self.row.below)
        if under and GameTooltip.AddLine then
          GameTooltip:AddLine((self.row.below.units == 1 and "1 is" or (under:match("^%S+") .. " are"))
            .. " listed under your price (" .. C.Short(self.row.below.cost) .. " to buy them all)", 1, 0.45, 0.45)
        end
        local newer = self.row.below and self.row.below.newer
        if newer and newer > 0 and GameTooltip.AddLine then
          GameTooltip:AddLine(newer .. "+ at your price were posted after yours: newest sells first", 1, 0.8, 0.4)
        end
        local days = ns.Undercut.DaysText(self.row.below)
        if days and days ~= "--" and GameTooltip.AddLine then GameTooltip:AddLine("What sells before yours goes in " .. days, 0.8, 0.8, 0.8) end
        if GameTooltip.AddLine and ns.Modules.IsOn("buy") then GameTooltip:AddLine("Right-click: see the other sellers", 0.6, 0.6, 0.6) end
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[i] = b
  end

  -- Right: the picked auction, with Cancel and Sell more; the totals underneath
  local db = box(f, DX, -30, 848 - DX, BOX_H)
  local d = { values = {} }
  f.detail = d
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(36, 36); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormalLarge"); d.name:SetPoint("TOPLEFT", 52, -12); d.name:SetWidth(848 - DX - 62)
  d.state = W.Text(db); d.state:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
  d.labels, d.hits = {}, {}
  local LINES = {
    { "Quantity", "How many are in this auction." },
    { "Price each", "Your buyout for one, before the AH cut." },
    { "Buyout", "The whole auction at your price, before the AH cut." },
    { "Lowest other", "The cheapest one someone else lists, at the last check." },
    { "Under your price", "How many others list for less than you: they sell first." },
    { "At your price", "Others listing at exactly your price. At the same price the newest listing sells first, so \"newer\" ones (posted after yours) sell before it; older ones wait behind it. Newer is at least this many, counted from what was listed when Merchant's Hand posted yours. This holds for stackable goods and, as seen in play, for gear too (/meye tieorder shows what your auction house does)." },
    { "Sells through in", "How long the market takes to buy what sells before yours (the cheaper ones and any newer at your price), at its usual pace. An estimate." },
    { "Time left", "Until the auction ends and comes back in the mail (its deposit is lost then)." },
  }
  for i, l in ipairs(LINES) do
    local a = W.Text(db); a:SetPoint("TOPLEFT", 12, -58 - (i - 1) * 16); a:SetText(l[1])
    local v = W.Text(db, nil, "RIGHT"); v:SetPoint("TOPRIGHT", -12, -58 - (i - 1) * 16); v:SetWidth(140)
    local hit = CreateFrame("Frame", nil, db)
    hit:SetPoint("TOPLEFT", a, "TOPLEFT", 0, 2); hit:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", 0, -2)
    CW.Tip(hit, l[1], l[2])
    d.values[i], d.labels[i], d.hits[i] = v, a, hit
  end
  -- With nothing picked: a short line on what picking one shows, in place of empty labels.
  d.hint = W.Text(db, "GameFontDisableSmall"); d.hint:SetPoint("TOPLEFT", 12, -58); d.hint:SetWidth(848 - DX - 24)
  if d.hint.SetWordWrap then d.hint:SetWordWrap(true) end
  d.hint:SetText("Pick an auction for its price, the cheapest other seller, how fast the cheaper ones sell, and what cancelling it loses.")
  d.lose = W.Text(db); d.lose:SetPoint("TOPLEFT", 12, -196); d.lose:SetWidth(848 - DX - 24)
  if d.lose.SetWordWrap then d.lose:SetWordWrap(false) end
  d.loseHit = CreateFrame("Frame", nil, db)
  d.loseHit:SetPoint("TOPLEFT", d.lose, "TOPLEFT", 0, 2); d.loseHit:SetPoint("BOTTOMRIGHT", d.lose, "BOTTOMRIGHT", 0, -2)
  local half = math.floor((848 - DX - 28) / 2)
  f.cancel = W.Button(db, "Cancel auction", half, function() P.Cancel() end)
  f.cancel:SetPoint("TOPLEFT", 12, -220)
  f.repost = W.Button(db, "Cancel to repost", half, function() P.CancelRepost() end)
  f.repost:SetPoint("LEFT", f.cancel, "RIGHT", 4, 0)
  d.sell = W.Button(db, "Sell more", 848 - DX - 24, function() P.SellMore() end)
  d.sell:SetPoint("TOPLEFT", f.cancel, "BOTTOMLEFT", 0, -4)
  -- Every undercut auction: one click each (the game allows one cancel per click)
  local div0 = db:CreateTexture(nil, "ARTWORK"); div0:SetColorTexture(CW.C("divider"))
  div0:SetPoint("TOPLEFT", 10, -276); div0:SetPoint("TOPRIGHT", -10, -276); div0:SetHeight(1)
  f.nextUC = W.Text(db); f.nextUC:SetPoint("TOPLEFT", 12, -283); f.nextUC:SetWidth(848 - DX - 24)
  f.cancelAll = W.Button(db, "Cancel next undercut", half, function() P.CancelNext(false) end)
  f.cancelAll:SetPoint("TOPLEFT", 12, -300)
  f.repostAll = W.Button(db, "Cancel to repost next", half, function() P.CancelNext(true) end)
  f.repostAll:SetPoint("LEFT", f.cancelAll, "RIGHT", 4, 0)
  -- Reposting waits in the Sell tab: without it, only plain cancels.
  if not ns.Modules.IsOn("sell") then f.repost:Hide(); f.repostAll:Hide() end
  local div = db:CreateTexture(nil, "ARTWORK"); div:SetColorTexture(CW.C("divider"))
  div:SetPoint("BOTTOMLEFT", 10, 92); div:SetPoint("BOTTOMRIGHT", -10, 92); div:SetHeight(1)
  f.summary = W.Text(db); f.summary:SetPoint("BOTTOMLEFT", 12, 76); f.summary:SetWidth(848 - DX - 24)
  f.worth = W.Text(db); f.worth:SetPoint("TOPLEFT", f.summary, "BOTTOMLEFT", 0, -4); f.worth:SetWidth(848 - DX - 24)
  f.worth:SetJustifyV("TOP")
  if f.worth.SetWordWrap then f.worth:SetWordWrap(true) end
  f.refresh = W.Button(db, "Refresh and check", 848 - DX - 24, function() P.Refresh() end)
  f.refresh:SetPoint("BOTTOMLEFT", 12, 12)

  f.status = W.Text(f); f.status:SetPoint("TOPLEFT", lb, "BOTTOMLEFT", 4, -8); f.status:SetWidth(848 - PAD - 4)
  return f
end

function P.Frame() return f end
function P.Selected() return sel end

ns.Owned.onUpdate = function(kind)
  if kind == "canceled" then setStatus("Cancelled: it's in your mailbox") end
  P.Draw()
end
On("AUCTION_HOUSE_CLOSED", function() sel = nil; ns.Owned.loaded = false; ns.Owned.rows = {}; P.Draw() end)

ns.Window.Add("auctions", "My Auctions", build, function() P.Refresh() end, function() sel = nil; ns.Owned.Disarm() end)

return P
