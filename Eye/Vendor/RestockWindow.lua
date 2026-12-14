-- Restock window: the vendor flips you make regularly (bought at a vendor, sold on the AH, from
-- the ledger), what you hold, how many you want on hand, and where you bought them. Merchants
-- that sell a due item mark it "buy N" and name it under their window. Opened by /meye restock,
-- the ledger window and the settings page.
local _, ns = ...
local On = ns.Modules.On("vendor")
local W = ns.Widgets
local RW = {}
ns.RestockWindow = RW

local WIDTH, HEIGHT = 860, 520
local frame
local show, filter, sel = "all", "", nil
local SHOWS = { { "all", "All" }, { "due", "To buy" }, { "stocked", "Stocked" }, { "off", "Not tracked" } }

local money, icon = W.Money, W.Icon

local function override(key)
  local o = ns.db.restock[key]
  if not o then o = {}; ns.db.restock[key] = o end
  return o
end

local function groupOf(d) if d.off then return "off" elseif d.due then return "due" end return "stocked" end
local function need(d) return math.max(0, (d.target or 0) - (d.have or 0)) end
local function statusText(d)
  if d.off then return "|cff888888Not tracked|r" end
  if d.due then return "|cff73bfffBuy " .. need(d) .. "|r" end
  if d.onAH then return "|cff55ff55" .. d.listed .. " on AH|r" end
  if d.unsold and need(d) > 0 then return "|cffffcc66Not selling|r" end
  return "|cff55ff55Stocked|r"
end

-- The columns add up to what the list box holds (LIST_W less the icon, gaps and scroll bar), so
-- a long merchant name is cut inside its column rather than running past the box.
local COLUMNS = {
  { key = "name", label = "Item", width = 160, fit = true, text = function(d) return d.off and ("|cff888888" .. d.name .. "|r") or d.name end,
    sort = function(d) return (d.name or ""):lower() end },
  { key = "have", label = "Have", tip = "How many you hold now, in your bags and bank.", width = 34, justify = "RIGHT", text = function(d) return d.have end, sort = function(d) return d.have or 0 end },
  { key = "target", label = "Keep", tip = "How many to keep on hand. Change it in the detail box; empty goes back to the suggested amount.", width = 34, justify = "RIGHT", text = function(d) return d.target end, sort = function(d) return d.target or 0 end },
  { key = "status", label = "Status", tip = "Buy N: short of what you keep. Stocked: you have enough. Not selling: short, but no recent sales on the AH, so not bought again.", width = 70, text = statusText,
    sort = function(d) return d.off and 2 or (d.due and 0 or 1) end },
  { key = "profit", label = "Profit so far", tip = "What you actually made flipping it, all sales together: AH sales after the AH cut, less what you paid the vendor (from the ledger, not an estimate).", width = 74, justify = "RIGHT",
    text = function(d) return (d.profit >= 0 and "+" or "-") .. money(math.abs(d.profit)) end, sort = function(d) return d.profit or 0 end },
  { key = "where", label = "Bought from", tip = "The merchant you last bought it from.", width = 110, fit = true, text = function(d) return "|cffaaaaaa" .. (d.id and ns.Vendor.Where(d.id) or "") .. "|r" end,
    sort = function(d) return d.id and ns.Vendor.Where(d.id) or "" end },
}

local function drawDetail()
  local dd = frame.detail
  local d = sel
  dd.target:SetShown(d ~= nil); dd.toggle:SetShown(d ~= nil)
  frame.overview:SetShown(d == nil)
  for _, l in ipairs(dd.labels) do l:SetShown(d ~= nil) end
  if not d then
    dd.icon:SetTexture(nil); dd.name:SetText(""); dd.state:SetText("")
    for _, v in ipairs(dd.values) do v:SetText("") end
    local due, stocked, off, gain, top = 0, 0, 0, 0, {}
    for _, x in ipairs(frame.all or {}) do
      local g = groupOf(x)
      if g == "due" then
        due = due + 1
        -- x.profit is all your sales of it together: per one, times how many to buy
        local each = (x.sold or 0) > 0 and (x.profit or 0) / x.sold or 0
        gain = gain + math.floor(need(x) * math.max(0, each) + 0.5)
        if #top < 5 then top[#top + 1] = { icon(x.id), x.name, "|cff73bfffbuy " .. need(x) .. "|r" } end
      elseif g == "stocked" then stocked = stocked + 1 else off = off + 1 end
    end
    frame.overview:Set({ title = "Restock at a glance", cards = {
        { "Interface\\Icons\\INV_Crate_03", due .. (due == 1 and " item to buy" or " items to buy"), "Short of what you keep on hand", 0.45, 0.75, 1,
          tip = "Items you have fewer of than you keep on hand. A merchant that sells one marks it \"buy N\"." },
        { "Interface\\Icons\\INV_Misc_Coin_02", "+" .. money(gain), "if they flip as they did before", 0.3, 0.9, 0.4,
          tip = "Buying what you are short of, at the profit each made on average when you flipped it before (after the AH cut). An estimate." },
        { "Interface\\Icons\\INV_Box_02", tostring(stocked), "Stocked" .. (off > 0 and (", " .. off .. " not tracked") or "") },
      }, topTitle = "To buy next", top = top })
    return
  end
  dd.icon:SetTexture(icon(d.id))
  W.Fit(dd.name, d.name)
  dd.state:SetText(statusText(d))
  local vals = { tostring(d.have), "", tostring(d.onAH and 0 or need(d)), (d.profit >= 0 and "+" or "-") .. money(math.abs(d.profit)) .. ((d.sold or 0) > 0 and ("|cff888888, " .. d.sold .. " sold|r") or ""),
    d.id and ns.Vendor.Where(d.id) or "|cff888888not seen yet|r" }
  for i, v in ipairs(dd.values) do v:SetText(vals[i] or "") end
  if not dd.target:HasFocus() then dd.target:SetText(tostring(d.target)) end
  dd.toggle:SetText(d.off and "Track it again" or "Stop tracking")
end

-- Redraws; returns every restock item (for tests).
function RW.Refresh()
  if not frame then return end
  local now = time()
  local opts = ns.VendorMarkers.RestockOpts(now)
  opts.includeOff = true
  local list = ns.Restock.List(ns.db.ledger, opts)
  local n, shown, needle = { all = #list, due = 0, stocked = 0, off = 0 }, {}, filter:lower()
  for _, d in ipairs(list) do
    local g = groupOf(d)
    n[g] = n[g] + 1
    if (show == "all" or show == g) and (needle == "" or (d.name or ""):lower():find(needle, 1, true)) then shown[#shown + 1] = d end
    if sel and sel.key == d.key then sel = d end
  end
  for _, t in ipairs(SHOWS) do frame.shows:Label(t[1], t[2] .. (n[t[1]] > 0 and (" (" .. n[t[1]] .. ")") or "")) end
  frame.shows:Select(show)
  frame.list:SetEmpty(#list == 0 and "No vendor flips in the ledger yet" or (filter ~= "" and ("Nothing matches \"" .. filter .. "\"") or "None here"))
  frame.list:SetRows(shown)
  frame.all = list
  drawDetail()
  return list
end

function RW.Select(d) sel = d; if frame then frame.list:Draw(); drawDetail() end end
function RW.ShowGroup(k) show = k or "all"; if frame then frame.list.offset = 0; RW.Refresh() end end
function RW.SetFilter(t) filter = t or ""; if frame then frame.list.offset = 0; RW.Refresh() end end
-- How many of the picked item to keep on hand (nil or 0 goes back to the suggestion).
-- v: how many to keep (empty or 0 = back to the suggestion). key: the item it was typed for
-- (default: the picked one).
function RW.SetTarget(v, key)
  key = key or (sel and sel.key)
  if not key then return end
  override(key).target = (v and v > 0) and v or nil
  RW.Refresh()
end
function RW.ToggleTracked()
  if not sel then return end
  local o = override(sel.key); o.off = not o.off or nil
  RW.Refresh()
end

local LIST_W = 560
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
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Restock")

  frame.list = W.Table(frame, { columns = COLUMNS, sort = "status",
    icon = function(d) return icon(d.id) end, item = function(d) return d.id end,
    onClick = function(d) RW.Select(d) end, selected = function(d) return sel and sel.key == d.key end })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
  frame.list:SetWidth(LIST_W)
  frame.shows = W.BoxTabs(frame.list, SHOWS, 60, function(k) RW.ShowGroup(k) end)
  frame.search = W.Search(frame, 150, "Search restock", function(t) RW.SetFilter(t) end)
  frame.shows:SetSearch(frame.search)

  local db = W.Box(frame)
  db:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  local dd = { values = {}, labels = {} }
  frame.detail = dd
  frame.overview = W.Overview(db, 80, 3, 5)
  dd.icon = db:CreateTexture(nil, "ARTWORK"); dd.icon:SetSize(36, 36); dd.icon:SetPoint("TOPLEFT", 10, -10)
  dd.name = W.Text(db, "GameFontNormalLarge"); dd.name:SetPoint("TOPLEFT", 52, -12); dd.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  dd.state = W.Text(db); dd.state:SetPoint("TOPLEFT", 52, -32)
  for i, l in ipairs({ "You have", "Keep on hand", "To buy", "Flip profit so far", "Bought from" }) do
    local a = W.Text(db); a:SetPoint("TOPLEFT", 12, -60 - (i - 1) * 22); a:SetText(l)
    local v = W.Text(db, nil, "RIGHT"); v:SetPoint("TOPRIGHT", -12, -60 - (i - 1) * 22); v:SetWidth(150)
    dd.values[i] = v; dd.labels[i] = a
  end
  dd.target = W.Edit(db)
  dd.target:SetSize(46, 20); dd.target:SetAutoFocus(false); dd.target:SetNumeric(true); dd.target:SetJustifyH("CENTER")
  dd.target:SetPoint("TOPRIGHT", db, "TOPRIGHT", -12, -78)
  dd.target:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  -- Saved for the item it was for when the box took focus (or at the first key), even if another
  -- got picked since, and only if the text changed: focus alone never turns the suggested amount
  -- into a fixed one, or moves one item's number to another.
  dd.target:SetScript("OnEditFocusGained", function(self) self.key, self.value = sel and sel.key, self:GetText() end)
  dd.target:SetScript("OnTextChanged", function(self, user) if user and not self.key then self.key, self.value = sel and sel.key, nil end end)
  dd.target:SetScript("OnEditFocusLost", function(self)
    local key, was = self.key, self.value
    self.key, self.value = nil, nil
    if key and self:GetText() ~= was then RW.SetTarget(tonumber(self:GetText()), key) else RW.Refresh() end
  end)
  dd.toggle = W.Button(db, "Stop tracking", 150, function() RW.ToggleTracked() end)
  dd.toggle:SetPoint("TOPLEFT", 12, -186); dd.toggle:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  dd.help = W.Text(db, "GameFontDisableSmall"); dd.help:SetPoint("BOTTOMLEFT", 12, 12); dd.help:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  if dd.help.SetWordWrap then dd.help:SetWordWrap(true) end
  dd.help:SetText("A merchant that sells an item you are short of marks it \"buy N\" and names it under its window. Empty the Keep box to go back to the suggested amount.")

  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame.sub:SetText("Items you bought at a vendor and sold on the AH. Set how many to keep on hand.")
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

On("BAG_UPDATE_DELAYED", function() if RW.IsShown() then pcall(RW.Refresh) end end)

return RW
