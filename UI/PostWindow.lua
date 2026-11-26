-- The Post tab: commodities in your bags, a suggested price and quantity for the one you pick,
-- and a Post button.
local _, ns = ...
local Win = {}
ns.PostWindow = Win

local ROWS, ROW_H, PAD = 8, 20, 12
local C = ns.Currency
local f, rows, sel, offset = nil, {}, nil, 0
local edited = {} -- price/qty the player typed for the selected item, kept until it changes
local status = ""

local function S() return ns.db.settings end

local function text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, 22); b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function editBox(parent, w)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20); e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return e
end

local function cutBps() return ns.Eye.CutBps() or S().post.cutBps end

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

-- The suggestion for a bag row, from the latest live search (nil before one arrived).
function Win.SuggestFor(row)
  local res = ns.Search.results[row.id]
  if not res then return nil end
  local q = ns.Eye.Quote(row.id)
  return ns.Pricing.Suggest({
    tiers = res.tiers, ownQty = res.ownQty, have = row.count,
    cost = ns.Eye.CostBasis(row.id, row.name), vendorSell = row.vendorSell,
    market = q and (q.median or q.minBuyout), perDay = ns.Eye.SoldPerDay(row.id),
    mode = Win.ModeFor(row.id), undercut = S().post.undercut, pct = S().post.pct, margin = S().post.margin,
    cutBps = cutBps(),
  }), res
end

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandPost", parent)
  f.header = text(f); f.header:SetPoint("TOPLEFT", PAD, -4)
  f.priceAll = button(f, "Price all", 80, function() Win.PriceAll() end)
  f.priceAll:SetPoint("TOPRIGHT", -PAD, 0)
  f.mode = ns.Widgets.Dropdown(f, { width = 170,
    label = function() return MODE_LABEL[Win.ModeFor(sel and sel.id)] or "Undercut the lowest" end,
    items = function()
      local cur, out = Win.ModeFor(sel and sel.id), {}
      for _, m in ipairs(ns.Pricing.MODES) do out[#out + 1] = { text = m[2], value = m[1], checked = m[1] == cur } end
      return out
    end,
    onPick = function(v) Win.SetMode(v) end })
  f.mode:SetPoint("RIGHT", f.priceAll, "LEFT", -110, 0)
  f.modeValue = editBox(f, 50)
  f.modeValue:SetPoint("LEFT", f.mode, "RIGHT", 6, 0)
  f.modeValue:SetScript("OnEnterPressed", function(self) self:ClearFocus(); setModeValue(Win.ModeFor(sel and sel.id), self:GetText()) end)
  f.modeValue:SetScript("OnEditFocusLost", function(self) setModeValue(Win.ModeFor(sel and sel.id), self:GetText()) end)
  f.modeUnit = text(f); f.modeUnit:SetPoint("LEFT", f.modeValue, "RIGHT", 2, 0)

  f.list = CreateFrame("Frame", nil, f)
  f.list:SetPoint("TOPLEFT", PAD, -26); f.list:SetPoint("TOPRIGHT", -PAD, -26)
  f.list:SetHeight(ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, delta) Win.Scroll(-delta) end)
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetHeight(ROW_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H); b:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.12); b.hl:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 2, 0)
    b.price = text(b, nil, "RIGHT"); b.price:SetPoint("RIGHT", -2, 0); b.price:SetWidth(70)
    b.count = text(b, nil, "RIGHT"); b.count:SetPoint("RIGHT", b.price, "LEFT", -6, 0); b.count:SetWidth(40)
    b.name = text(b); b.name:SetPoint("LEFT", b.icon, "RIGHT", 4, 0); b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
    b:SetScript("OnClick", function(self) if self.row then Win.Select(self.row) end end)
    b:SetScript("OnEnter", function(self)
      if self.row and self.row.link and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetHyperlink(self.row.link); GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.list[i] = b
  end

  local y = -26 - ROWS * ROW_H - 10
  f.item = text(f, "GameFontNormal"); f.item:SetPoint("TOPLEFT", PAD, y); f.item:SetPoint("RIGHT", -PAD, 0)
  f.lines = {}
  for i = 1, 5 do
    local l = text(f); l:SetPoint("TOPLEFT", PAD, y - 18 - (i - 1) * 15); l:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    f.lines[i] = l
  end
  local ey = y - 18 - 5 * 15 - 8
  local pl = text(f); pl:SetPoint("TOPLEFT", PAD, ey - 4); pl:SetText("Price each")
  f.price = editBox(f, 110); f.price:SetPoint("TOPLEFT", PAD + 70, ey)
  f.price:SetScript("OnTextChanged", function(self, user) if user then edited.price = self:GetText() end; Win.UpdateTotals() end)
  local ql = text(f); ql:SetPoint("TOPLEFT", PAD + 196, ey - 4); ql:SetText("Qty")
  f.qty = editBox(f, 50); f.qty:SetPoint("TOPLEFT", PAD + 224, ey)
  f.qty:SetNumeric(true)
  f.qty:SetScript("OnTextChanged", function(self, user) if user then edited.qty = self:GetText() end; Win.UpdateTotals() end)
  f.duration = button(f, "24h", 50, function()
    local d = S().post.duration % 3 + 1
    S().post.duration = d
    Win.UpdateTotals()
  end)
  f.duration:SetPoint("TOPRIGHT", -PAD, ey + 1)
  f.totals = text(f); f.totals:SetPoint("TOPLEFT", PAD, ey - 28); f.totals:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
  f.post = button(f, "Post", 90, function() Win.Post() end)
  f.post:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  f.status = text(f); f.status:SetPoint("BOTTOMLEFT", PAD, PAD + 5); f.status:SetPoint("RIGHT", f.post, "LEFT", -8, 0)
end

local function priceText(row)
  local s = Win.SuggestFor(row)
  if not s then return "|cff888888--|r" end
  if s.basis == "floor" then return "|cffff9933" .. C.Short(s.price) .. "|r" end
  return C.Short(s.price)
end

function Win.Scroll(step)
  offset = math.max(0, math.min(offset + step, math.max(0, #rows - ROWS)))
  Win.DrawList()
end

function Win.DrawList()
  f.header:SetText(#rows == 0 and "Nothing to post in your bags" or ("In your bags: " .. #rows .. " items"))
  for i = 1, ROWS do
    local b, row = f.list[i], rows[i + offset]
    b.row = row
    if row then
      b.icon:SetTexture(row.icon); b.name:SetText(row.name); b.count:SetText("x" .. row.count)
      b.price:SetText(priceText(row))
      if sel and sel.id == row.id then b.hl:Show() else b.hl:Hide() end
      b:Show()
    else b:Hide() end
  end
end

local function setLines(t)
  for i = 1, #f.lines do f.lines[i]:SetText(t[i] or "") end
end

local function drawMode()
  local mode = Win.ModeFor(sel and sel.id)
  f.mode:Refresh()
  local v = modeValueText(mode)
  if v then
    f.modeValue:Show(); f.modeUnit:Show()
    if not (f.modeValue.HasFocus and f.modeValue:HasFocus()) then f.modeValue:SetText(v) end
    f.modeUnit:SetText(mode == "undercut" and "under" or "%")
  else f.modeValue:Hide(); f.modeUnit:Hide() end
end

function Win.DrawDetail()
  drawMode()
  if not sel then
    f.item:SetText("Pick an item to post")
    setLines({}); f.price:SetText(""); f.qty:SetText(""); f.totals:SetText("")
    f.post:Disable(); Win.UpdateTotals()
    return
  end
  f.item:SetText(sel.name .. "  |cffaaaaaa(" .. sel.count .. " in bags)|r")
  local s, res = Win.SuggestFor(sel)
  if not s then
    setLines({ ns.Search.IsOpen() and "Searching the auction house..." or "Open the auction house to price it" })
    f.post:Disable()
    return
  end
  local cost = ns.Eye.CostBasis(sel.id, sel.name)
  local perDay = ns.Eye.SoldPerDay(sel.id)
  local q = ns.Eye.Quote(sel.id)
  setLines({
    s.lowest and ("Lowest other seller: " .. C.Coins(s.lowest) .. "  (" .. s.lowestQty .. " there)") or "Nobody else is listing it",
    res.ownQty > 0 and ("You have " .. res.ownQty .. " listed, lowest at " .. C.Coins(res.ownLowest)) or "You have none listed",
    ns.Eye.Available() and ("Market " .. C.Coins(q and (q.median or q.minBuyout)) .. ", sells "
      .. (perDay and string.format("%.1f", perDay) or "?") .. " a day") or "Install Merchant's Eye for market data and your costs",
    "Floor " .. C.Coins(s.floor) .. (cost and ("  (you paid " .. C.Coins(cost) .. ")") or (sel.vendorSell and sel.vendorSell > 0 and "  (vendor price)" or "")),
    "|cffffcc66" .. table.concat(s.notes, ". ") .. "|r",
  })
  f.price:SetText(edited.price or (s.price and C.Format(s.price) or ""))
  f.qty:SetText(edited.qty or tostring(s.qty))
  f.post:Enable()
  Win.UpdateTotals()
end

function Win.UpdateTotals()
  if not f then return end
  local d = S().post.duration
  f.duration:SetText(ns.Config.DURATIONS[d] or "?")
  if not sel then f.status:SetText(status); return end
  local unit, qty = C.Parse(f.price:GetText()), tonumber(f.qty:GetText())
  if unit and qty and qty > 0 then
    local net, cut = ns.Pricing.Net(unit, qty, cutBps())
    local dep = ns.Poster.Deposit(sel.id, d, qty)
    local s = Win.SuggestFor(sel)
    local warn = (s and unit < s.floor) and "  |cffff5555below your floor|r" or ""
    f.totals:SetText("Total " .. C.Coins(unit * qty) .. ", after cut " .. C.Coins(net)
      .. (dep and (", deposit " .. C.Coins(dep)) or "") .. warn)
  else
    f.totals:SetText(f.price:GetText() ~= "" and not unit and "|cffff5555Price not understood: try 1g 2s 3c|r" or "")
  end
  f.status:SetText(status)
end

function Win.Select(row)
  if not (sel and sel.id == row.id) then edited = {}; ns.Poster.Abandon(); f.post:SetText("Post") end
  sel, status = row, ""
  if ns.Search.IsOpen() then ns.Search.Queue({ row.id }, true) end
  Win.DrawList(); Win.DrawDetail()
end

function Win.PriceAll()
  local ids = {}
  for _, r in ipairs(rows) do ids[#ids + 1] = r.id end
  local n = ns.Search.Queue(ids)
  status = ns.Search.IsOpen() and ("Searching " .. n .. " items...") or "Open the auction house first"
  Win.UpdateTotals()
end

function Win.Post()
  if ns.Poster.Warned() then
    local ok, why = ns.Poster.Confirm()
    status = ok and "Posting..." or ("|cffff5555" .. why .. "|r")
    f.post:SetText("Post")
    Win.UpdateTotals()
    return ok, why
  end
  if not sel then return end
  local unit, qty = C.Parse(f.price:GetText()), tonumber(f.qty:GetText())
  local ok, why = ns.Poster.Post(sel, qty, unit, S().post.duration)
  status = ok and "Posting..." or ("|cffff5555" .. why .. "|r")
  Win.UpdateTotals()
  return ok, why
end

function Win.Refresh()
  if not (f and f:IsShown()) then return end
  rows = ns.Bags.Commodities()
  if sel then
    local keep
    for _, r in ipairs(rows) do if r.id == sel.id then keep = r end end
    if not keep then edited = {} end
    sel = keep
  end
  offset = math.max(0, math.min(offset, math.max(0, #rows - ROWS)))
  Win.DrawList(); Win.DrawDetail()
  return rows
end

-- Opens the Sell tab on an item from your bags (scrolled into view and picked). Returns true,
-- or false when Hand can't post it (not a commodity, or not in your bags).
function Win.PickItem(id)
  ns.Window.Show("post")
  for i, r in ipairs(rows) do
    if r.id == id then
      if i <= offset or i > offset + ROWS then offset = math.max(0, math.min(i - 1, #rows - ROWS)) end
      Win.Select(r)
      return true
    end
  end
  return false
end

-- Right-clicking an item in your bags (or dropping it on the auction house) hands it to the
-- game's sell frame. While Hand stands in for that window, the item goes to Hand's Sell tab
-- instead; something Hand can't post yet (gear) swaps to the game's window, which has it ready.
local lastPick = {}
function Win.FromGameAH(loc)
  if not (loc and ns.Window.IsShown() and ns.Window.GameAHHidden()) then return false end
  if loc.IsValid and not loc:IsValid() then return false end
  local id = C_Item and C_Item.GetItemID and C_Item.GetItemID(loc)
  if not id then return false end
  local now = GetTime()
  if lastPick.id == id and lastPick.at == now then return true end -- the same click seen twice
  lastPick.id, lastPick.at = id, now
  if Win.PickItem(id) then return true end
  ns.Window.SwitchToGameAH()
  ns.Print("Hand can only post stackable goods so far, so the game's auction house has this one ready. The Merchant's Hand tab on it switches back.")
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
ns.On("AUCTION_HOUSE_SHOW", function() Win.HookGameAH() end)

function Win.Show() ns.Window.Show("post") end
function Win.Hide() ns.Window.Hide() end
function Win.Toggle() ns.Window.Toggle("post") end
function Win.Frame() return f end
function Win.Selected() return sel end
function Win.Status() return status end

ns.Search.onUpdate = function(id)
  if not (f and f:IsShown()) then return end
  Win.DrawList()
  if id == nil or (sel and sel.id == id) then Win.DrawDetail() end
  if ns.Search.Pending() == 0 and status:match("^Searching") then status = ""; Win.UpdateTotals() end
end

ns.Poster.onUpdate = function(kind, id, info)
  f.post:SetText("Post")
  if kind == "posted" then
    status = "|cff55ff55Posted " .. info.qty .. " at " .. C.Coins(info.unitPrice) .. " each|r"
    edited = {}
    if ns.Search.IsOpen() then ns.Search.Queue({ id }, true) end
  elseif kind == "warning" then
    status = "|cffffcc66The game says this price is unusual: click Confirm to post anyway|r"
    f.post:SetText("Confirm")
    Win.UpdateTotals()
    return
  elseif kind == "failed" then
    status = "|cffff5555" .. tostring(info) .. "|r"
  end
  Win.Refresh()
  Win.UpdateTotals()
end

ns.On("BAG_UPDATE_DELAYED", function() Win.Refresh() end)

ns.Window.Add("post", "Sell", function(parent) build(parent); return f end, function() Win.Refresh() end)

return Win
