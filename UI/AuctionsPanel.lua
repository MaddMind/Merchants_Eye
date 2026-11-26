-- The My Auctions tab: your auctions with the price each against the lowest other seller, so you
-- can see which are undercut. Opening the tab lists and checks them; Cancel then Confirm cancels one.
local _, ns = ...
local P = {}
ns.AuctionsPanel = P

local W, C = ns.Widgets, ns.Currency
local PAD, ROW_H, ROWS, LIST_W = 12, 18, 21, 836
local f, sel, offset, status = nil, nil, 0, ""

local QUALITY_COLOR = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }
local function coloured(name, q) return "|cff" .. (QUALITY_COLOR[q or 1] or "ffffff") .. name .. "|r" end

-- The status column for a row.
function P.StatusText(r)
  if r.sold then return "|cff888888Sold|r" end
  local s = r.status or { state = "unknown" }
  if s.state == "undercut" then return "|cffff5555Undercut by " .. C.Short(s.by) .. "|r" end
  if s.state == "lowest" then return "|cff55ff55Lowest|r" end
  if s.state == "alone" then return "|cff55ff55Only seller|r" end
  if s.state == "tied" then return "|cffffd100Tied for lowest|r" end
  return ns.Owned.Checking() and "|cff888888checking...|r" or "|cff888888--|r"
end

local function setStatus(t) status = t or ""; if f then f.status:SetText(status) end end

-- Undercut first, then by name; sold ones last.
local RANK = { undercut = 0, tied = 1, unknown = 2, lowest = 3, alone = 3 }
local function sorted()
  local rows = {}
  for _, r in ipairs(ns.Owned.rows) do rows[#rows + 1] = r end
  table.sort(rows, function(a, b)
    local x = a.sold and 9 or RANK[(a.status or {}).state or "unknown"] or 2
    local y = b.sold and 9 or RANK[(b.status or {}).state or "unknown"] or 2
    if x ~= y then return x < y end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return (a.auctionID or 0) < (b.auctionID or 0)
  end)
  return rows
end

function P.Draw()
  if not (f and f:IsShown()) then return end
  local rows = sorted()
  offset = math.max(0, math.min(offset, math.max(0, #rows - ROWS)))
  if sel then
    local still = false
    for _, r in ipairs(rows) do if r.auctionID == sel.auctionID then still = true end end
    if not still then sel = nil; ns.Owned.Disarm() end
  end
  for i = 1, ROWS do
    local b, r = f.rows[i], rows[i + offset]
    b.row = r
    if r then
      b.icon:SetTexture(r.icon)
      b.name:SetText(coloured(r.name, r.quality))
      b.qty:SetText(r.qty or "")
      b.each:SetText(r.unit and C.Short(r.unit) or "|cff888888bid only|r")
      local low = not r.sold and ns.Owned.Lowest(r)
      b.low:SetText(low and C.Short(low) or (low == false and "|cff888888none|r" or ""))
      b.state:SetText(P.StatusText(r))
      b.time:SetText(r.sold and "" or ns.Undercut.TimeText(r.timeLeftSeconds, r.timeLeft))
      if sel and sel.auctionID == r.auctionID then b.hl:Show() else b.hl:Hide() end
      b:Show()
    else b:Hide() end
  end
  local sum = ns.Undercut.Summary(ns.Owned.rows)
  if not ns.Owned.loaded then f.summary:SetText(ns.Search.IsOpen() and "Loading your auctions..." or "Open the auction house to see your auctions")
  elseif #ns.Owned.rows == 0 then f.summary:SetText("You have no auctions up")
  else
    f.summary:SetText(string.format("%d up%s, %s%d undercut|r, worth %s%s", sum.active,
      sum.sold > 0 and (", " .. sum.sold .. " sold") or "", sum.undercut > 0 and "|cffff5555" or "|cff55ff55",
      sum.undercut, C.Short(sum.value), ns.Owned.Checking() and "  |cff888888(checking prices...)|r" or ""))
  end
  local armed = ns.Owned.Armed()
  if armed then
    f.cancel:SetText(armed.cost and armed.cost > 0 and ("Confirm (fee " .. C.Short(armed.cost) .. ")") or "Confirm cancel")
  else f.cancel:SetText("Cancel auction") end
  if f.cancel.SetEnabled then f.cancel:SetEnabled(sel ~= nil and not sel.sold) end
  f.status:SetText(status)
end

function P.Select(r)
  if sel ~= r then ns.Owned.Disarm() end
  sel = r
  setStatus(r and r.link and ("Picked " .. (r.name or "")) or "")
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
  if not ok then setStatus("|cffff5555" .. why .. "|r") else setStatus("Click Confirm to cancel " .. (sel.name or "") .. "; it goes back to your mailbox") end
  P.Draw()
  return ok, why
end

function P.Refresh()
  local ok, why = ns.Owned.Refresh(true)
  if not ok then setStatus(why) else setStatus("") end
  P.Draw()
end

local function header(parent, label, x, w, justify)
  local t = W.Text(parent, "GameFontNormalSmall", justify); t:SetPoint("TOPLEFT", x, 0); t:SetWidth(w); t:SetText(label)
end

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandAuctions", parent)
  f.summary = W.Text(f, "GameFontNormal"); f.summary:SetPoint("TOPLEFT", PAD + 4, -4); f.summary:SetWidth(560)
  f.refresh = W.Button(f, "Refresh and check", 130, function() P.Refresh() end)
  f.refresh:SetPoint("TOPRIGHT", -PAD, 0)
  f.head = CreateFrame("Frame", nil, f); f.head:SetPoint("TOPLEFT", PAD, -30); f.head:SetSize(LIST_W, 16)
  header(f.head, "Name", 20, 300, "LEFT"); header(f.head, "Qty", 324, 50, "RIGHT")
  header(f.head, "Each", 380, 90, "RIGHT"); header(f.head, "Lowest other", 476, 96, "RIGHT")
  header(f.head, "Status", 586, 140, "LEFT"); header(f.head, "Time left", 732, 100, "LEFT")
  f.list = CreateFrame("Frame", nil, f); f.list:SetPoint("TOPLEFT", PAD, -48); f.list:SetSize(LIST_W, ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, d) offset = math.max(0, offset - d * 3); P.Draw() end)
  f.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetSize(LIST_W, ROW_H); b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.12); b.hl:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 2, 0)
    b.name = W.Text(b); b.name:SetPoint("LEFT", 20, 0); b.name:SetWidth(300)
    b.qty = W.Text(b, nil, "RIGHT"); b.qty:SetPoint("LEFT", 324, 0); b.qty:SetWidth(50)
    b.each = W.Text(b, nil, "RIGHT"); b.each:SetPoint("LEFT", 380, 0); b.each:SetWidth(90)
    b.low = W.Text(b, nil, "RIGHT"); b.low:SetPoint("LEFT", 476, 0); b.low:SetWidth(96)
    b.state = W.Text(b); b.state:SetPoint("LEFT", 586, 0); b.state:SetWidth(140)
    b.time = W.Text(b); b.time:SetPoint("LEFT", 732, 0); b.time:SetWidth(100)
    b:SetScript("OnClick", function(self) if self.row then P.Select(self.row) end end)
    b:SetScript("OnEnter", function(self)
      if self.row and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.row.link or ns.Browse.LinkFor(self.row.key)); GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[i] = b
  end
  f.cancel = W.Button(f, "Cancel auction", 150, function() P.Cancel() end)
  f.cancel:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  f.status = W.Text(f); f.status:SetPoint("BOTTOMLEFT", PAD + 4, PAD + 5); f.status:SetPoint("RIGHT", f.cancel, "LEFT", -8, 0)
  return f
end

function P.Frame() return f end
function P.Selected() return sel end

ns.Owned.onUpdate = function(kind)
  if kind == "canceled" then setStatus("Cancelled: it's in your mailbox") end
  P.Draw()
end
ns.On("AUCTION_HOUSE_CLOSED", function() sel = nil; ns.Owned.loaded = false; ns.Owned.rows = {}; P.Draw() end)

ns.Window.Add("auctions", "My Auctions", build, function() P.Refresh() end, function() sel = nil; ns.Owned.Disarm() end)

return P
