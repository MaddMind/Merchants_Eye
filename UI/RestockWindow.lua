-- Restock window: the vendor flips you make regularly (bought at a vendor, sold on the AH, from
-- the ledger), what you hold, how many you want on hand, and where you bought them. Merchants
-- that sell a due item mark it "buy N" and name it under their window. Opened by /meye restock,
-- the ledger window and the settings page.
local _, ns = ...
local W = ns.Widgets
local C = ns.Currency
local RW = {}
ns.RestockWindow = RW

local WIDTH, HEIGHT = 480, 380
local ROW = 22
local frame, content
local rows = {}

local function money(c) return C.Coins(c, { compact = 100 }) end

local function override(key)
  local o = ns.db.restock[key]
  if not o then o = {}; ns.db.restock[key] = o end
  return o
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
  r.toggle = W.Button(r, "x", 22, function() local o = override(r.key); o.off = not o.off or nil; RW.Refresh() end)
  r.toggle:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.target = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
  r.target:SetSize(34, 18); r.target:SetAutoFocus(false); r.target:SetNumeric(true); r.target:SetJustifyH("CENTER")
  r.target:SetPoint("RIGHT", r.toggle, "LEFT", -6, 0)
  local function commit(self)
    local v = tonumber(self:GetText())
    if r.key then override(r.key).target = (v and v > 0) and v or nil end
    RW.Refresh()
  end
  r.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  r.target:SetScript("OnEditFocusLost", commit)
  r.have = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.have:SetWidth(40)
  r.have:SetPoint("RIGHT", r.target, "LEFT", -6, 0)
  r.profit = W.Text(r, "GameFontHighlightSmall", "RIGHT"); r.profit:SetWidth(80)
  r.profit:SetPoint("RIGHT", r.have, "LEFT", -W.GAP, 0)
  r.where = W.Text(r, "GameFontDisableSmall", "RIGHT"); r.where:SetWidth(100)
  r.where:SetPoint("RIGHT", r.profit, "LEFT", -W.GAP, 0)
  r.name = W.Text(r, "GameFontHighlightSmall", "LEFT")
  r.name:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.name:SetPoint("RIGHT", r.where, "LEFT", -W.GAP, 0)
  r:SetScript("OnEnter", itemTip)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

-- Redraws; returns the rows shown (for tests).
function RW.Refresh()
  if not frame then return end
  local now = time()
  local list = ns.Restock.List(ns.db.ledger, {
    overrides = ns.db.restock, includeOff = true,
    have = function(id) return C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or 0 end,
    deal = function(id) return ns.VendorMarkers.Flip(id, ns.Vendor.Current(id) or ns.Vendor.Price(id), now) end,
  })
  table.sort(list, function(a, b) if (a.off or false) ~= (b.off or false) then return not a.off end return false end)
  for i, d in ipairs(list) do
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW)
    r.itemID, r.key = d.id, d.key
    r.name:SetText(d.name)
    local grey = d.off and 0.5 or 1
    r.name:SetTextColor(grey, grey, grey)
    r.where:SetText(d.id and ns.Vendor.Where(d.id) or "")
    r.profit:SetText((d.profit >= 0 and "+" or "-") .. money(math.abs(d.profit)))
    r.have:SetText(d.have .. " /")
    if d.due then r.have:SetTextColor(0.45, 0.75, 1) else r.have:SetTextColor(1, 1, 1) end
    if not r.target:HasFocus() then r.target:SetText(tostring(d.target)) end
    r.toggle:SetText(d.off and "+" or "x")
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  content:SetHeight(math.max(1, #list * ROW))
  frame.empty:SetShown(#list == 0)
  return list
end

local function build()
  frame = W.Panel("MerchantsEyeRestock", UIParent)
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  frame:SetFrameStrata("HIGH")
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetClampedToScreen(true)
  if UISpecialFrames then table.insert(UISpecialFrames, "MerchantsEyeRestock") end
  frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Restock")
  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -3)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("Items you bought at a vendor and sold on the AH. Set how many to keep on hand.")
  local head = CreateFrame("Frame", nil, frame)
  head:SetHeight(W.LINE)
  head:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -(W.PAD + 34))
  head:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(W.PAD + 22), -(W.PAD + 34))
  local labels = { { "Item", "LEFT", 0 }, { "Keep", "RIGHT", 28 }, { "Have", "RIGHT", 74 }, { "Flip profit", "RIGHT", 120 }, { "Bought from", "RIGHT", 204 } }
  for _, l in ipairs(labels) do
    local t = W.Text(head, nil, l[2]); t:SetText(l[1]); t:SetTextColor(1, 0.82, 0)
    t:SetPoint(l[2], head, l[2], l[2] == "RIGHT" and -l[3] or 0, 0)
  end
  local sf
  sf, content = W.Scroll(frame, W.PAD, W.PAD + 34 + W.LINE + 2, W.PAD + 22, W.PAD)
  frame.empty = W.Text(frame, "GameFontDisable", "CENTER")
  frame.empty:SetPoint("CENTER", sf, "CENTER", 0, 0)
  frame.empty:SetText("No vendor flips in the ledger yet")
  frame:SetScript("OnShow", function() RW.Refresh() end)
end

function RW.Show()
  if not frame then build() end
  frame:Show()
  local ok, err = pcall(RW.Refresh)
  if not ok then ns.Diagnostics.Record("restock", err) end
end
function RW.Hide() if frame then frame:Hide() end end
function RW.IsShown() return frame ~= nil and frame:IsShown() end
function RW.Toggle() if RW.IsShown() then RW.Hide() else RW.Show() end end

ns.On("BAG_UPDATE_DELAYED", function() if RW.IsShown() then pcall(RW.Refresh) end end)

return RW
