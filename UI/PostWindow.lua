-- The post window: commodities in your bags, a suggested price and quantity for the one you pick,
-- and a Post button. Opens beside the auction house (beside auxForever's window when that is
-- open; aux is never moved or changed). Drag the title to move it; the position is kept.
local _, ns = ...
local Win = {}
ns.PostWindow = Win

local WIDTH, ROWS, ROW_H, PAD = 360, 8, 20, 12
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

-- The suggestion for a bag row, from the latest live search (nil before one arrived).
function Win.SuggestFor(row)
  local res = ns.Search.results[row.id]
  if not res then return nil end
  local q = ns.Eye.Quote(row.id)
  return ns.Pricing.Suggest({
    tiers = res.tiers, ownQty = res.ownQty, have = row.count,
    cost = ns.Eye.CostBasis(row.id, row.name), vendorSell = row.vendorSell,
    market = q and (q.median or q.minBuyout), perDay = ns.Eye.SoldPerDay(row.id),
    undercut = S().post.undercut, cutBps = cutBps(),
  }), res
end

local function position()
  f:ClearAllPoints()
  local p = S().window
  if p.point then f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0); return end
  local aux = _G.aux_frame
  if ns.Search.AuxShown and ns.Search.AuxShown() and aux then
    f:SetPoint("TOPLEFT", aux, "TOPRIGHT", 8, 0)
  elseif AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

local function build()
  f = CreateFrame("Frame", "MerchantsHandPost", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 470)
  f:SetFrameStrata("HIGH")
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(0.06, 0.06, 0.08, 1)
  f:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  f:SetMovable(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    S().window = { point = point, rel = rel, x = x, y = y }
  end)
  f:Hide()
  table.insert(UISpecialFrames, "MerchantsHandPost")

  f.title = text(f, "GameFontNormal"); f.title:SetPoint("TOPLEFT", PAD, -PAD)
  f.title:SetText("Merchant's Hand: Post")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  f.header = text(f); f.header:SetPoint("TOPLEFT", PAD, -36)
  f.priceAll = button(f, "Price all", 80, function() Win.PriceAll() end)
  f.priceAll:SetPoint("TOPRIGHT", -PAD, -32)

  f.list = CreateFrame("Frame", nil, f)
  f.list:SetPoint("TOPLEFT", PAD, -58); f.list:SetPoint("TOPRIGHT", -PAD, -58)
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

  local y = -58 - ROWS * ROW_H - 10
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

function Win.DrawDetail()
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

function Win.Show()
  if not f then build() end
  position()
  f:Show()
  Win.Refresh()
end

function Win.Hide() if f then f:Hide() end end
function Win.Toggle() if f and f:IsShown() then Win.Hide() else Win.Show() end end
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

return Win
