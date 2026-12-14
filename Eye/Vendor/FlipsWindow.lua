-- Vendor Flips window: items that merchants you have visited sell for less than they make on the
-- auction house, so while questing you can see which merchants in this zone are worth a stop.
-- "This zone" (the default) or "All"; the picked flip's merchant, place, prices and warnings at
-- the right, with a map pin where the game allows one. Merchants are saved when their window
-- opens (Eye/Vendor/Merchants.lua); flips are worked out from today's prices (Eye/Vendor/Flips.lua).
-- With ForeverDB installed (optional; Eye/Vendor/ForeverDB.lua) merchants you have not visited
-- are added, marked as from ForeverDB. Opened by /meye flips and the main window's Vendor Flips tab.
local _, ns = ...
local On = ns.Modules.On("vendor")
local W = ns.Widgets
local FW = {}
ns.FlipsWindow = FW

local WIDTH, HEIGHT = 860, 520
local frame
local show, filter, sel = "here", "", nil
local NEAR = 500 -- yards: "Near me" lists flips at merchants this close
local SHOWS = { { "near", "Near me" }, { "here", "This zone" }, { "all", "All" } }

local money, icon = W.Money, W.Icon
local function dim(s) return "|cff888888" .. s .. "|r" end
local function tint(s, c) return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, s) end
local C = ns.RowFormat.COLORS

local function name(r) return ns.Items.Label(r.id) end
local function quality(id) return C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or nil end
local function pace(n)
  if not n then return dim("?") end
  if n >= 10 then return ns.TooltipLines.Count(math.floor(n + 0.5)) end
  return (string.format("%.1f", n):gsub("%.0$", ""))
end
local function plus(c) return (c >= 0 and "+" or "-") .. money(math.abs(c)) end
local function stockText(r)
  if not r.limited then return "" end
  if r.stock == 0 then return tint("sold out", C.bad) end
  if r.stock then return tint(r.stock .. " left", C.warn) end
  return tint("limited", C.warn)
end

-- The game has a map pin it can point the way to (C_Map.SetUserWaypoint, newer clients).
function FW.CanPin()
  return C_Map ~= nil and type(C_Map.SetUserWaypoint) == "function" and type(UiMapPoint) == "table"
    and type(UiMapPoint.CreateFromCoordinates) == "function"
end

-- "85 yd", "1,240 yd", "12k yd"; "elsewhere" on another continent; "--" when the place isn't known.
function FW.DistanceText(r)
  local y = r.yards
  if not y then return dim(r.far == "elsewhere" and "elsewhere" or "--") end
  if y >= 10000 then return string.format("%dk yd", math.floor(y / 1000 + 0.5)) end
  local n = y >= 100 and math.floor(y / 10 + 0.5) * 10 or math.floor(y + 0.5)
  return ns.TooltipLines.Count(n) .. " yd"
end

-- Works out each row's distance from here (Merchants.Yards); the rows keep it as yards / far.
local function measure(rows, here)
  for _, r in ipairs(rows) do r.yards, r.far = ns.Merchants.Yards(here, r) end
end

local COLUMNS = {
  { key = "name", label = "Item", width = 140, fit = true, text = function(r) return W.Quality(name(r), quality(r.id)) end,
    sort = function(r) return name(r):lower() end },
  { key = "merchant", label = "Merchant", width = 100, fit = true,
    text = function(r) return r.seen and (r.merchant or "?") or ("|cffaaaaaa" .. (r.merchant or "?") .. "|r") end,
    sort = function(r) return (r.merchant or ""):lower() end },
  { key = "zone", label = "Zone", width = 90, fit = true, text = function(r) return r.zone and ("|cffaaaaaa" .. r.zone .. "|r") or dim("unknown") end,
    sort = function(r) return (r.zone or "~"):lower() end },
  { key = "profit", label = "Profit each", width = 70, justify = "RIGHT",
    tip = "What one flip leaves you: the AH sale after the AH cut, less the vendor price. An estimate from today's AH prices.", text = function(r) return tint("+", C.good) .. money(r.profit) end,
    sort = function(r) return r.profit end },
  { key = "pace", label = "Sells/day", width = 50, justify = "RIGHT",
    tip = "About how many sell on the AH a day (estimated from the AH's own sales data).", text = function(r) return pace(r.perDay) end,
    sort = function(r) return r.perDay or -1 end },
  { key = "dist", label = "Distance", width = 56, justify = "RIGHT",
    tip = "How far the merchant is from where you stand, in yards as the crow flies; it updates as you move. \"Elsewhere\": on another continent. Limited stock is in the picked flip's notes.",
    text = function(r) return FW.DistanceText(r) end, sort = function(r) return r.yards or (r.far == "elsewhere" and 1e8 or 1e9) end },
}

local function drawDetail()
  local dd = frame.detail
  local r = sel
  dd.head:SetShown(r ~= nil)
  if not r then dd.sum:Hide() end
  if dd.pin then dd.pin:SetShown(r ~= nil and r.map ~= nil and r.x ~= nil) end
  frame.overview:SetShown(r == nil)
  if not r then
    dd.icon:SetTexture(nil); dd.name:SetText(""); dd.merchant:SetText(""); dd.where:SetText(""); dd.warn:SetText("")
    -- nothing picked: the flips in this list at a glance and the best of them
    local rows, best, here = frame.rows or {}, {}, 0
    for _, f in ipairs(rows) do best[#best + 1] = f; if f.profit and f.profit > 0 then here = here + 1 end end
    table.sort(best, function(a, b) return (a.value or 0) > (b.value or 0) end)
    local top = {}
    for i = 1, math.min(5, #best) do top[i] = { icon(best[i].id), W.Quality(name(best[i]), quality(best[i].id)), plus(best[i].value or 0) } end
    local merchants = {}
    for _, f in ipairs(rows) do if f.merchant then merchants[f.merchant] = true end end
    local nm = 0
    for _ in pairs(merchants) do nm = nm + 1 end
    frame.overview:Set({ title = "Flips at a glance", cards = {
        { "Interface\\Icons\\INV_Misc_Coin_02", here .. (here == 1 and " flip" or " flips"), "buy from a vendor, sell on the AH" },
        { "Interface\\Icons\\INV_Misc_Bag_10", nm .. (nm == 1 and " merchant" or " merchants"), "with a flip in this list" },
      }, topTitle = "Most profit for one buy", top = top,
      hint = #rows == 0 and "Merchants show up here once you have visited them: open a merchant's window and Eye saves what it sells and where it stands."
        or "Pick a flip for its numbers and where the merchant stands." })
    return
  end
  dd.icon:SetTexture(icon(r.id))
  W.Fit(dd.name, W.Quality(name(r), quality(r.id)))
  W.Fit(dd.merchant, r.merchant or "?")
  W.Fit(dd.where, ns.VendorFlips.Place(r) or dim("Place not known"))
  -- The answer first (profit each, after the cut), then how it adds up, then the rest.
  local function neg(v) return "-" .. money(v) end
  dd.head:Set("Interface\\Icons\\INV_Misc_Coin_02", tint(plus(r.profit), C.good) .. " each",
    "profit, after the AH cut", nil, nil, nil,
    "What one flip leaves you: the AH sale after its cut, less what the merchant charges. "
      .. (r.qty > 1 and ("For " .. r.qty .. ": about a day's sales" .. (r.limited and ", or what the merchant had" or "") .. ".") or ""))
  dd.sum:Set({
    { "AH sale, before the cut", money(r.sale), "What one is likely to sell for, before the AH cut: today's lowest price, held to the usual price when a spike or a thin market makes it look higher." },
    { "AH cut", neg(r.fee), "The auction house's share of the sale." },
    { "Merchant's price", neg(r.vendor), "What the merchant charges for one." },
    { "Profit each", tint(plus(r.profit), C.good), "Sale after the AH cut, less the merchant's price. An estimate: the AH price can move before you sell.", sum = true },
    { head = "Good to know" },
    { "Profit for " .. r.qty, tint(plus(r.value), C.good), "Profit each times how many to buy: about a day's sales, less what you already have up on the AH, no more than the merchant had in stock.", quiet = true },
    { "Sells a day", r.perDay and pace(r.perDay) or dim("not known"), "About how many sell on the AH a day.", quiet = true },
    { "At this merchant", r.trip and r.trip.n > 1 and (tint(plus(r.trip.value), C.good) .. dim("  " .. r.trip.n .. " flips")) or dim("only this one"),
      "Every flip at this merchant added up (each at its profit for the suggested amount): what one trip there could bring.", quiet = true },
    { "Distance", FW.DistanceText(r), "How far the merchant is from where you stand, in yards as the crow flies.", quiet = true },
    { "Last visited", r.seen and ns.Freshness.Age(r.seen, time()) or dim("not visited"), "When you last opened this merchant's window. Stock and price are as you saw them then.", quiet = true },
  }, 12, -142, 12)
  local warns = ns.VendorFlips.Warnings(r, money)
  for i, w in ipairs(warns) do warns[i] = tint(w, C.warn) end
  if r.fdb then
    table.insert(warns, 1, dim(r.seen and "Item and price from ForeverDB: you did not see it at this merchant."
      or "From ForeverDB (not visited): its price and place, not seen by you."))
  end
  dd.warn:SetText(table.concat(warns, "\n"))
end

-- The zone the player is in: { map, zone }, either may be nil.
function FW.Here() return ns.Merchants.Where() end

-- ForeverDB's merchants for this faction, worked out again only when the zone, the faction or the
-- prices you have recorded change (a merchant visit clears it).
local fdbCache
local function foreverMerchants(here)
  local D = ns.ForeverMerchants.Data()
  if not D then return nil end
  local key = ns.Merchants.Faction() .. ":" .. tostring(here.map)
  if fdbCache and fdbCache.key == key and fdbCache.D == D then return fdbCache.list end
  local list = ns.ForeverMerchants.Merchants(D, { faction = ns.Merchants.Faction(), here = here,
    price = function(id) return ns.Vendor.Price(id) end, mapName = ns.ForeverMerchants.MapName,
    worldToMap = ns.ForeverMerchants.WorldToMap })
  fdbCache = { key = key, D = D, list = list }
  return list
end

local HINTS = {
  disabled = " Turn on ForeverDB in the AddOns list to add merchants you haven't visited.",
  failed = " ForeverDB is installed but did not load.",
  companion = " Your ForeverDB (ForeverDB.net Companion) doesn't share its vendor lists with other addons.",
}

-- Redraws; returns the rows shown (for tests).
function FW.Refresh()
  if not frame then return end
  local s, now = ns.db.settings, time()
  local here = FW.Here()
  local fdb = foreverMerchants(here)
  local merchants = fdb and ns.ForeverMerchants.Merge(ns.Merchants.Known(), fdb) or ns.Merchants.Known()
  local listed = ns.VendorMarkers and ns.VendorMarkers.Listed(now) or {}
  local all = ns.VendorFlips.List(merchants, {
    listed = function(id) return listed[id] or 0 end,
    quote = function(id) return ns.Market.Quote(id, now) end,
    stack = function(id) return C_Item and C_Item.GetItemInfo and select(8, C_Item.GetItemInfo(id)) or nil end,
    feeBps = ns.Profit.FeeBps(), minProfit = s.vendor.minProfit, minPerDay = s.vendor.minPerDay,
    demand = function(id, sale) return ns.DemandRecorder.For(id, sale, now) end })
  local n, shown, needle = { near = 0, here = 0, all = #all }, {}, filter:lower()
  local found = false
  measure(all, here)
  -- each merchant's flips added up: one trip buys them all
  local trip = {}
  for _, r in ipairs(all) do
    local k = r.merchant or "?"
    local t = trip[k] or { n = 0, value = 0 }
    t.n, t.value = t.n + 1, t.value + (r.value or 0)
    trip[k] = t
  end
  for _, r in ipairs(all) do
    r.trip = trip[r.merchant or "?"]
    local inZone = ns.VendorFlips.InZone(r, here)
    local near = r.yards ~= nil and r.yards <= NEAR
    if inZone then n.here = n.here + 1 end
    if near then n.near = n.near + 1 end
    if (show == "all" or (show == "here" and inZone) or (show == "near" and near)) and (needle == "" or name(r):lower():find(needle, 1, true)
      or (r.merchant or ""):lower():find(needle, 1, true) or (r.zone or ""):lower():find(needle, 1, true)) then
      shown[#shown + 1] = r
    end
    if sel and sel.key == r.key then sel, found = r, true end
  end
  if not found then sel = nil end
  for _, t in ipairs(SHOWS) do frame.shows:Label(t[1], t[2] .. (n[t[1]] > 0 and (" (" .. n[t[1]] .. ")") or "")) end
  frame.shows:Select(show)
  local empty
  if next(merchants) == nil then empty = "No merchants visited yet: open a merchant's window to add it"
  elseif #all == 0 then empty = "No profitable flips at the merchants you have visited"
  elseif filter ~= "" and #shown == 0 then empty = "Nothing matches \"" .. filter .. "\""
  elseif show == "here" then empty = "None in " .. (here.zone or "this zone") .. ": see All for other zones"
  elseif show == "near" then empty = "No flips within " .. NEAR .. " yards: see This zone or All"
  else empty = "None here" end
  frame.here = here
  frame.list:SetEmpty(empty)
  frame.list:SetRows(shown)
  frame.rows = shown
  local hint = HINTS[ns.ForeverMerchants.Status()]
  frame.sub:SetText((fdb and "Flips at merchants you have visited and from ForeverDB, at today's AH prices."
    or "Flips at merchants you have visited, at today's AH prices.") .. (hint or (here.zone and (" You are in " .. here.zone .. ".") or "")))
  drawDetail()
  return shown
end

-- Re-measures the shown rows when you have moved (a yard or more, or to another map) and redraws.
function FW.Track()
  if not (frame and frame:IsShown() and frame.rows) then return end
  local here, was = FW.Here(), frame.here
  if was and here.map == was.map and here.x and was.x and math.abs(here.x - was.x) < 0.0002 and math.abs(here.y - was.y) < 0.0002 then return end
  if show == "near" then FW.Refresh(); return end -- what is near changes as you move
  frame.here = here
  measure(frame.rows, here)
  frame.list:Draw()
  if sel then drawDetail() end
end

function FW.Select(r) sel = r; if frame then frame.list:Draw(); drawDetail() end end
function FW.ShowGroup(k) show = k or "here"; if frame then frame.list.offset = 0; FW.Refresh() end end
function FW.SetFilter(t) filter = t or ""; if frame then frame.list.offset = 0; FW.Refresh() end end

-- Puts a map pin on the picked flip's merchant and has the game point the way. Returns true when
-- the game took it.
function FW.Pin(r)
  r = r or sel
  if not (r and r.map and r.x and r.y and FW.CanPin()) then return false end
  local ok = pcall(function()
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(r.map) then error("no pins on this map") end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(r.map, r.x, r.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
  end)
  if ok then ns.Print("map pin set at " .. (r.merchant or "the merchant") .. ", " .. ns.VendorFlips.Place(r))
  else ns.Print("the game would not put a pin on that map") end
  return ok
end

local LIST_W = 580
local function build()
  frame = W.Window("MerchantsEyeFlips", { width = WIDTH, height = HEIGHT })
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Vendor Flips")

  frame.list = W.Table(frame, { columns = COLUMNS,
    icon = function(r) return icon(r.id) end, item = function(r) return r.id end,
    onClick = function(r) FW.Select(r) end, selected = function(r) return sel ~= nil and sel.key == r.key end })
  frame.list:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -44)
  frame.list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
  frame.list:SetWidth(LIST_W)
  frame.shows = W.BoxTabs(frame.list, SHOWS, 60, function(k) FW.ShowGroup(k) end)
  frame.search = W.Search(frame, 150, "Search flips", function(t) FW.SetFilter(t) end)
  frame.shows:SetSearch(frame.search)

  local db = W.Box(frame)
  db:SetPoint("TOPLEFT", frame.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  local dd = { values = {}, labels = {} }
  frame.detail = dd
  dd.icon = db:CreateTexture(nil, "ARTWORK"); dd.icon:SetSize(36, 36); dd.icon:SetPoint("TOPLEFT", 10, -10)
  dd.name = W.Text(db, "GameFontNormalLarge"); dd.name:SetPoint("TOPLEFT", 52, -12); dd.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  dd.merchant = W.Text(db, "GameFontHighlight"); dd.merchant:SetPoint("TOPLEFT", 12, -56); dd.merchant:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  dd.where = W.Text(db, "GameFontDisableSmall"); dd.where:SetPoint("TOPLEFT", 12, -74); dd.where:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  -- Picked: the profit each as a headline card, how it adds up, then the rest (W.SumRows).
  dd.head = W.Card(db, nil, 40)
  dd.head:SetPoint("TOPLEFT", 10, -92); dd.head:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  dd.head.icon:SetSize(26, 26); dd.head.value:SetFontObject("GameFontHighlight")
  dd.sum = W.SumRows(db, 10, 1)
  dd.warn = W.Text(db); dd.warn:SetPoint("BOTTOMLEFT", 12, 44); dd.warn:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  if dd.warn.SetWordWrap then dd.warn:SetWordWrap(true) end
  dd.warn:SetJustifyV("BOTTOM")
  if FW.CanPin() then
    dd.pin = W.Button(db, "Set map pin", 150, function() FW.Pin() end)
    dd.pin:SetPoint("BOTTOMLEFT", 12, 12); dd.pin:SetPoint("RIGHT", db, "RIGHT", -12, 0)
  end
  frame.overview = W.Overview(db, 12, 2, 5)

  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame:SetScript("OnShow", function() FW.Refresh() end)
  -- While the tab is open, distances follow you: every second, and only when you have moved.
  local wait = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = 1
    FW.Track()
  end)
end

function FW.Show()
  -- ForeverDB (optional, large) is loaded the first time the tab opens, never at login.
  local ok, err = pcall(ns.ForeverMerchants.Load)
  if not ok then ns.Diagnostics.Record("flips", err) end
  if not frame then build() end
  frame:Show()
  ok, err = pcall(FW.Refresh)
  if not ok then ns.Diagnostics.Record("flips", err) end
end
function FW.Hide() if frame then frame:Hide() end end
function FW.IsShown() return frame ~= nil and frame:IsShown() end
function FW.Toggle() if FW.IsShown() then FW.Hide() else FW.Show() end end

local function refresh()
  if not FW.IsShown() then return end
  local ok, err = pcall(FW.Refresh)
  if not ok then ns.Diagnostics.Record("flips", err) end
end
-- A new zone changes what "This zone" holds; a merchant just visited (saved by Merchants.lua,
-- which loads first) may add flips.
On("ZONE_CHANGED_NEW_AREA", refresh)
On("MERCHANT_SHOW", function() fdbCache = nil; refresh() end)

return FW
