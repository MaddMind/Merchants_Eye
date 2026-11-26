-- The Search tab: a search box (several searches with ";", filters with "/"), dropdowns for
-- quality, type, stats and level, saved and recent searches, a sortable results table with the
-- price against Eye's market, and Buy then Confirm for the item you pick.
local _, ns = ...
local P = {}
ns.SearchPanel = P

local W, C, Q = ns.Widgets, ns.Currency, ns.Query
local PAD, ROW_H, ROWS, LIST_W, SIDE_W = 12, 18, 12, 470, 170
local LISTINGS = 4
local f, offset, sel, status = nil, 0, nil, ""
local sortCol, sortDesc = "price", false
local picked -- the auction picked for an item buy
local needs = {} -- [itemID] = quantity a caller (Eye's shopping list) asked to buy
local choice = { qualities = {}, stats = {}, class = nil, exact = false, usable = false }

local function S() return ns.db.settings end
local function store()
  local s = ns.db.searches
  if not s then s = { recent = {}, saved = {} }; ns.db.searches = s end
  return s
end

local QUALITY_COLOR = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }
local function coloured(name, q)
  local c = QUALITY_COLOR[q or 1] or "ffffff"
  return "|cff" .. c .. name .. "|r"
end

local function pctText(p)
  if not p then return "|cff888888--|r" end
  local c = p <= 80 and "55ff55" or (p <= 100 and "ffffff" or "ff7755")
  return "|cff" .. c .. p .. "%|r"
end

local function setStatus(t) status = t or ""; if f then f.status:SetText(status) end end

-- Dropdown choices as the extra fields Query.ParseWith takes.
local function extra()
  local x = { qualities = choice.qualities, class = choice.class, sub = choice.sub, slot = choice.slot, exact = choice.exact, usable = choice.usable, stats = {} }
  for _, label in ipairs(choice.stats) do
    for _, st in ipairs(Q.STATS) do if st[1] == label then x.stats[#x.stats + 1] = st[2] end end
  end
  local lo, hi = tonumber(f.minLevel:GetText()), tonumber(f.maxLevel:GetText())
  if lo or hi then x.minLevel, x.maxLevel = lo or 1, hi or lo end
  return x
end

-- Exact searches for a list of items, { {id, qty, name} }, with each quantity filled in to buy.
-- Called by Merchant's Eye's shopping list through MerchantsHandAPI.SearchItems.
function P.RunItems(items)
  if not f then ns.Window.Show("search") end
  local qs, wanted, missing = {}, {}, 0
  for _, it in ipairs(items or {}) do
    local name = it.name or ns.Bags.ItemInfo(it.id)
    if it.id and name then
      qs[#qs + 1] = { text = name, exact = true, qualities = {}, stats = {}, source = name }
      wanted[it.id] = it.qty
    else missing = missing + 1 end
  end
  if #qs == 0 then return false, "No items to search" end
  ns.Window.Show("search")
  local ok, err = ns.Browse.Run(qs)
  if not ok then setStatus("|cffff5555" .. err .. "|r"); return false, err end
  needs = wanted
  P.ClearChoices() -- the list's searches ignore the dropdowns, so do not show stale ones
  f.box:SetText("")
  sel, picked, offset = nil, nil, 0
  ns.Buy.Cancel()
  setStatus("Shopping list: " .. #qs .. " items" .. (missing > 0 and (" (" .. missing .. " not loaded yet, try again)") or ""))
  P.Draw()
  return true
end

function P.Need(id) return needs[id] end

function P.Run(text)
  if text then f.box:SetText(text) end
  text = f.box:GetText()
  local qs, why = Q.ParseWith(text, extra())
  if not qs then setStatus("|cffff5555" .. why .. "|r"); return false, why end
  local ok, err = ns.Browse.Run(qs)
  if not ok then setStatus("|cffff5555" .. err .. "|r"); return false, err end
  local full = P.FullText()
  if full ~= "" then Q.Remember(store().recent, full, 10) end
  needs = {}
  sel, picked, offset = nil, nil, 0
  ns.Buy.Cancel()
  P.Draw()
  return true
end

local function sorted()
  return ns.Results.Sort(ns.Browse.rows, sortCol, sortDesc)
end

function P.Select(row)
  sel, picked = row, nil
  ns.Buy.Cancel()
  if row.commodity then
    ns.Search.Queue({ row.id }, true)
    f.qty:SetText(needs[row.id] and tostring(needs[row.id]) or (f.qty:GetText() ~= "" and f.qty:GetText() or "1"))
  else
    local ok, why = ns.Browse.LoadItem(row.key)
    if not ok then setStatus("|cffff5555" .. why .. "|r") end
  end
  P.Draw()
end

local function listingsFor(row)
  return ns.Browse.listings[ns.Results.KeyString(row.key)]
end

-- What the Buy button would spend: commodity walk for the typed quantity, or the picked auction.
function P.Estimate()
  if not sel then return nil end
  if sel.commodity then
    local res = ns.Search.results[sel.id]
    local qty = tonumber(f.qty:GetText())
    if not (res and qty and qty > 0) then return nil end
    return ns.Results.Walk(res.tiers, qty), qty
  end
  return picked and { total = picked.buyout, got = picked.quantity, enough = true }, picked and picked.quantity
end

local function drawSide()
  local s = store()
  local items = {}
  for _, t in ipairs(s.saved) do items[#items + 1] = { text = t, saved = true } end
  for _, t in ipairs(s.recent) do items[#items + 1] = { text = t } end
  for i, b in ipairs(f.side) do
    local it = items[i]
    b.item = it
    if it then
      b.text:SetText((it.saved and "|cffffd100*|r " or "  ") .. it.text)
      b:Show()
    else b:Hide() end
  end
end

local function drawDetail()
  local d = f.detail
  for _, l in ipairs(d.listings) do l:Hide() end
  d.qty:Hide(); d.qtyLabel:Hide()
  if not sel then
    d.name:SetText("Pick a result to buy it")
    d.info:SetText(""); d.cost:SetText(""); f.buy:Disable(); f.buy:SetText("Buy")
    return
  end
  d.name:SetText(coloured(sel.name, sel.quality) .. (sel.mine and "  |cffaaaaaa(you have some listed)|r" or ""))
  local cost = ns.Eye.CostBasis(sel.id, sel.name)
  d.info:SetText("Lowest " .. C.Coins(sel.price) .. "   market " .. C.Coins(sel.market) .. "   " .. pctText(sel.pct)
    .. (cost and ("   you paid " .. C.Coins(cost)) or ""))
  local phase = ns.Buy.Phase()
  if sel.commodity then
    d.qty:Show(); d.qtyLabel:Show()
    local w, qty = P.Estimate()
    if not ns.Search.results[sel.id] then d.cost:SetText("Loading listings...")
    elseif w then
      d.cost:SetText("Cost " .. C.Coins(w.total) .. (w.enough and "" or ("  |cffff5555only " .. w.got .. " listed|r"))
        .. (w.top and ("  up to " .. C.Coins(w.top) .. " each") or ""))
    else d.cost:SetText("Type how many") end
  else
    local list = listingsFor(sel)
    if not list then d.cost:SetText("Loading auctions...")
    elseif #list == 0 then d.cost:SetText("No auctions with a buyout")
    else
      d.cost:SetText(picked and ("Buyout " .. C.Coins(picked.buyout)) or "Pick an auction")
      for i = 1, LISTINGS do
        local a, b = list[i], d.listings[i]
        if a then
          b.auction = a
          b.text:SetText(((picked == a) and "|cff55ff55> |r" or "  ") .. "x" .. a.quantity .. "  " .. C.Coins(a.buyout)
            .. (a.quantity > 1 and ("  (" .. C.Coins(a.unit) .. " each)") or ""))
          b:Show()
        end
      end
    end
  end
  local o = ns.Buy.order
  if phase == "quoted" and o and o.id == sel.id then
    f.buy:SetText("Confirm"); f.buy:Enable()
    setStatus((ns.Buy.Rose(o) and "|cffff7755Price rose since the search: |r" or "") .. "Confirm to pay " .. C.Coins(o.total))
  elseif phase == "quoting" or phase == "buying" then
    f.buy:SetText(phase == "quoting" and "Asking..." or "Buying..."); f.buy:Disable()
  else
    f.buy:SetText("Buy")
    if sel.commodity or picked then f.buy:Enable() else f.buy:Disable() end
  end
end

function P.Draw()
  if not (f and f:IsShown()) then return end
  local rows = sorted()
  offset = math.max(0, math.min(offset, math.max(0, #rows - ROWS)))
  local i, n, done = ns.Browse.Status()
  if ns.Browse.running and i then f.count:SetText("Searching " .. i .. " of " .. n .. "...  " .. #rows .. " found")
  elseif i then f.count:SetText(#rows .. " found") else f.count:SetText("") end
  for r = 1, ROWS do
    local b, row = f.rows[r], rows[r + offset]
    b.row = row
    if row then
      b.icon:SetTexture(row.icon)
      b.name:SetText(coloured(row.name, row.quality) .. (needs[row.id] and ("  |cffaaaaaaneed " .. needs[row.id] .. "|r") or ""))
      b.qty:SetText(row.qty or "")
      b.price:SetText(C.Short(row.price))
      b.pct:SetText(pctText(row.pct))
      if sel and ns.Results.KeyString(sel.key) == ns.Results.KeyString(row.key) then b.hl:Show() else b.hl:Hide() end
      b:Show()
    else b:Hide() end
  end
  drawSide()
  drawDetail()
  f.status:SetText(status)
  for _, d in ipairs(f.drops) do d:Refresh() end
end

local function header(parent, label, col, w, x, justify)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 16); b:SetPoint("TOPLEFT", x, 0)
  b.text = W.Text(b, "GameFontNormalSmall", justify); b.text:SetAllPoints(); b.text:SetText(label)
  b:SetScript("OnClick", function()
    if sortCol == col then sortDesc = not sortDesc else sortCol, sortDesc = col, col == "qty" end
    P.Draw()
  end)
  return b
end

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandSearch", parent)

  -- Row 1: the search box
  f.box = W.Edit(f, 280)
  f.box:SetPoint("TOPLEFT", PAD + 4, 0)
  f.box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); P.Run() end)
  local lvl = W.Text(f); lvl:SetPoint("LEFT", f.box, "RIGHT", 10, 0); lvl:SetText("Lvl")
  f.minLevel = W.Edit(f, 30, true); f.minLevel:SetPoint("LEFT", lvl, "RIGHT", 8, 0)
  f.maxLevel = W.Edit(f, 30, true); f.maxLevel:SetPoint("LEFT", f.minLevel, "RIGHT", 8, 0)
  -- Tab moves box -> min level -> max level -> box; Enter in any of them searches.
  local order = { f.box, f.minLevel, f.maxLevel }
  for i, e in ipairs(order) do
    e:SetScript("OnTabPressed", function()
      local nxt = order[(IsShiftKeyDown and IsShiftKeyDown()) and ((i - 2) % #order + 1) or (i % #order + 1)]
      nxt:SetFocus()
    end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); P.Run() end)
  end
  f.go = W.Button(f, "Search", 70, function() P.Run() end); f.go:SetPoint("LEFT", f.maxLevel, "RIGHT", 10, 0)
  f.save = W.Button(f, "Save", 54, function() P.SaveCurrent() end); f.save:SetPoint("LEFT", f.go, "RIGHT", 4, 0)
  f.clear = W.Button(f, "Reset", 60, function() P.Reset() end); f.clear:SetPoint("LEFT", f.save, "RIGHT", 4, 0)

  -- Row 2: dropdowns
  f.drops = {}
  local quality = W.Dropdown(f, { width = 95, multi = true,
    label = function() return #choice.qualities == 0 and "Any quality" or (#choice.qualities == 1 and Q.QUALITY_MENU[choice.qualities[1] + 1][1] or (#choice.qualities .. " qualities")) end,
    items = function()
      local out = {}
      for _, m in ipairs(Q.QUALITY_MENU) do
        local on = false
        for _, n in ipairs(choice.qualities) do if n == m[2] then on = true end end
        out[#out + 1] = { text = m[1], value = m[2], checked = on }
      end
      return out
    end,
    onPick = function(v)
      for i, n in ipairs(choice.qualities) do if n == v then table.remove(choice.qualities, i); return end end
      choice.qualities[#choice.qualities + 1] = v
      table.sort(choice.qualities)
    end })
  quality:SetPoint("TOPLEFT", PAD, -26)
  local kind = W.Dropdown(f, { width = 95,
    label = function()
      for _, m in ipairs(Q.CLASS_MENU) do if m[2] == choice.class then return m[1] end end
      return "Any type"
    end,
    items = function()
      local out = { { text = "Any type", value = false, checked = choice.class == nil } }
      for _, m in ipairs(Q.CLASS_MENU) do out[#out + 1] = { text = m[1], value = m[2], checked = choice.class == m[2] } end
      return out
    end,
    onPick = function(v)
      choice.class = v or nil
      if choice.sub and not (Q.SUBTYPES[choice.sub][2] == choice.class) then choice.sub = nil end
      if choice.slot and choice.class ~= 4 then choice.slot = nil end
      P.Draw()
    end })
  kind:SetPoint("LEFT", quality, "RIGHT", 4, 0)
  local sub = W.Dropdown(f, { width = 105, menuWidth = 130,
    label = function() return choice.sub and Q.SUBTYPES[choice.sub][1] or "Any subtype" end,
    items = function()
      local keys = Q.SUBTYPE_MENU[choice.class or -1]
      if not keys then return { { text = "Pick Armor or Weapon first", value = false } } end
      local out = { { text = "Any subtype", value = false, checked = choice.sub == nil } }
      for _, k in ipairs(keys) do out[#out + 1] = { text = Q.SUBTYPES[k][1], value = k, checked = choice.sub == k } end
      return out
    end,
    onPick = function(v)
      choice.sub = v or nil
      if v then choice.class = Q.SUBTYPES[v][2] end
      if choice.class ~= 4 then choice.slot = nil end
      P.Draw()
    end })
  sub:SetPoint("LEFT", kind, "RIGHT", 4, 0)
  local slot = W.Dropdown(f, { width = 90,
    label = function() return choice.slot and Q.SLOTS[choice.slot][1] or "Any slot" end,
    items = function()
      local out = { { text = "Any slot", value = false, checked = choice.slot == nil } }
      for _, k in ipairs(Q.SLOT_MENU) do out[#out + 1] = { text = Q.SLOTS[k][1], value = k, checked = choice.slot == k } end
      return out
    end,
    onPick = function(v)
      choice.slot = v or nil
      if v and choice.class ~= 4 then choice.class, choice.sub = 4, nil end
      P.Draw()
    end })
  slot:SetPoint("LEFT", sub, "RIGHT", 4, 0)
  local stat = W.Dropdown(f, { width = 130, menuWidth = 170, multi = true,
    label = function() return #choice.stats == 0 and "Any stats" or (#choice.stats == 1 and choice.stats[1] or (#choice.stats .. " stats")) end,
    items = function()
      local out = {}
      for _, st in ipairs(Q.STATS) do
        local on = false
        for _, l in ipairs(choice.stats) do if l == st[1] then on = true end end
        out[#out + 1] = { text = st[1], value = st[1], checked = on }
      end
      return out
    end,
    onPick = function(v)
      for i, l in ipairs(choice.stats) do if l == v then table.remove(choice.stats, i); return end end
      choice.stats[#choice.stats + 1] = v
    end })
  stat:SetPoint("LEFT", slot, "RIGHT", 4, 0)
  f.drops = { quality, kind, stat, sub, slot }
  local exact = W.Toggle(f, "Exact", 50, function() return choice.exact end, function(v) choice.exact = v end)
  exact:SetPoint("LEFT", stat, "RIGHT", 6, 0)
  local usable = W.Toggle(f, "Usable", 58, function() return choice.usable end, function(v) choice.usable = v end)
  usable:SetPoint("LEFT", exact, "RIGHT", 4, 0)
  f.toggles = { exact, usable }

  -- Results table
  local top = -56
  f.head = CreateFrame("Frame", nil, f)
  f.head:SetPoint("TOPLEFT", PAD, top); f.head:SetSize(LIST_W, 16)
  header(f.head, "Name", "name", 280, 20, "LEFT")
  header(f.head, "Qty", "qty", 50, 304, "RIGHT")
  header(f.head, "Price", "price", 66, 356, "RIGHT")
  header(f.head, "Mkt", "pct", 44, 426, "RIGHT")
  f.list = CreateFrame("Frame", nil, f)
  f.list:SetPoint("TOPLEFT", PAD, top - 18); f.list:SetSize(LIST_W, ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta * 3); P.Draw() end)
  f.rows = {}
  for r = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetSize(LIST_W, ROW_H); b:SetPoint("TOPLEFT", 0, -(r - 1) * ROW_H)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.12); b.hl:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 2, 0)
    b.name = W.Text(b); b.name:SetPoint("LEFT", 20, 0); b.name:SetWidth(280)
    b.qty = W.Text(b, nil, "RIGHT"); b.qty:SetPoint("LEFT", 304, 0); b.qty:SetWidth(50)
    b.price = W.Text(b, nil, "RIGHT"); b.price:SetPoint("LEFT", 356, 0); b.price:SetWidth(66)
    b.pct = W.Text(b, nil, "RIGHT"); b.pct:SetPoint("LEFT", 426, 0); b.pct:SetWidth(44)
    b:SetScript("OnClick", function(self) if self.row then P.Select(self.row) end end)
    b:SetScript("OnEnter", function(self)
      if self.row and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(ns.Browse.LinkFor(self.row.key)); GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[r] = b
  end
  f.count = W.Text(f); f.count:SetPoint("TOPLEFT", PAD, top - 20 - ROWS * ROW_H)

  -- Saved and recent searches
  local sideTitle = W.Text(f, "GameFontNormalSmall"); sideTitle:SetPoint("TOPLEFT", PAD + LIST_W + 14, top)
  sideTitle:SetText("|cffffd100*|r Favorites, then recent")
  f.side = {}
  for i = 1, 13 do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(SIDE_W, 16); b:SetPoint("TOPLEFT", PAD + LIST_W + 14, top - 18 - (i - 1) * 16)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.12)
    b.text = W.Text(b); b.text:SetAllPoints()
    b:SetScript("OnClick", function(self, button)
      if not self.item then return end
      if button == "RightButton" then P.Forget(self.item.text) else P.ClearChoices(); P.Run(self.item.text) end
    end)
    f.side[i] = b
  end

  -- Detail and buying
  local dy = top - 40 - ROWS * ROW_H
  local d = {}
  f.detail = d
  d.name = W.Text(f, "GameFontNormal"); d.name:SetPoint("TOPLEFT", PAD, dy); d.name:SetWidth(LIST_W)
  d.info = W.Text(f); d.info:SetPoint("TOPLEFT", PAD, dy - 18); d.info:SetWidth(LIST_W + 150)
  d.qtyLabel = W.Text(f); d.qtyLabel:SetPoint("TOPLEFT", PAD, dy - 40); d.qtyLabel:SetText("Buy how many")
  f.qty = W.Edit(f, 60, true); f.qty:SetPoint("TOPLEFT", PAD + 90, dy - 36)
  f.qty:SetScript("OnTextChanged", function() ns.Buy.Cancel(); drawDetail() end)
  d.qty = f.qty
  d.cost = W.Text(f); d.cost:SetPoint("TOPLEFT", PAD + 160, dy - 40); d.cost:SetWidth(320)
  d.listings = {}
  for i = 1, LISTINGS do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(300, 16); b:SetPoint("TOPLEFT", PAD, dy - 56 - (i - 1) * 16)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(1, 1, 1, 0.12)
    b.text = W.Text(b); b.text:SetAllPoints()
    b:SetScript("OnClick", function(self) picked = self.auction; ns.Buy.Cancel(); drawDetail() end)
    b:Hide()
    d.listings[i] = b
  end
  f.buy = W.Button(f, "Buy", 90, function() P.Buy() end)
  f.buy:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  f.status = W.Text(f); f.status:SetPoint("BOTTOMLEFT", PAD, PAD + 5); f.status:SetPoint("RIGHT", f.buy, "LEFT", -8, 0)
  return f
end

function P.Buy()
  if not sel then return false end
  if ns.Buy.Phase() == "quoted" then
    local ok, why = ns.Buy.Confirm()
    if not ok then setStatus("|cffff5555" .. why .. "|r") end
    P.Draw()
    return ok, why
  end
  local ok, why
  if sel.commodity then
    local w, qty = P.Estimate()
    if not w then return false, "Type how many" end
    if not w.enough then setStatus("|cffff5555Only " .. w.got .. " listed|r"); return false, "not enough" end
    ok, why = ns.Buy.StartCommodity(sel.id, qty, w.total)
  else
    ok, why = ns.Buy.ArmItem(sel.id, picked)
  end
  if not ok then setStatus("|cffff5555" .. why .. "|r") end
  P.Draw()
  return ok, why
end

-- The search as one line: the typed text with the dropdown choices written in as filters.
function P.FullText()
  local lo, hi = tonumber(f.minLevel:GetText()), tonumber(f.maxLevel:GetText())
  return Q.ToText(f.box:GetText(), { qualities = choice.qualities, class = choice.class, sub = choice.sub, slot = choice.slot, stats = choice.stats,
    minLevel = lo or (hi and 1), maxLevel = hi or lo, exact = choice.exact, usable = choice.usable })
end

-- Saves the whole search (text and dropdowns) as a favorite.
function P.SaveCurrent()
  local t = P.FullText()
  if t == "" then setStatus("Type a search or pick filters to save"); return end
  if not Q.Parse(t) then setStatus("|cffff5555That search would not run|r"); return end
  Q.Remember(store().saved, t, 13)
  setStatus("Saved to favorites: " .. t)
  P.Draw()
end

function P.Forget(text)
  local s = store()
  for _, list in ipairs({ s.saved, s.recent }) do
    for i = #list, 1, -1 do if list[i] == text then table.remove(list, i) end end
  end
  P.Draw()
end

function P.ClearChoices()
  choice = { qualities = {}, stats = {}, class = nil, sub = nil, slot = nil, exact = false, usable = false }
  f.minLevel:SetText(""); f.maxLevel:SetText("")
  for _, t in ipairs(f.toggles) do t:Refresh() end
  for _, d in ipairs(f.drops) do d:Refresh() end
end

-- Clears the search box, the dropdowns, the results and the pick.
function P.Reset()
  if not f then return end
  P.ClearChoices()
  f.box:SetText("")
  ns.Browse.Stop("reset")
  ns.Browse.rows = {}
  sel, picked, offset, needs = nil, nil, 0, {}
  setStatus("")
  P.Draw()
end

function P.Frame() return f end
function P.Selected() return sel end
function P.Status() return status end
function P.Choice() return choice end
function P.Pick(a) picked = a; drawDetail() end

ns.Browse.onUpdate = function(kind, a)
  if kind == "stopped" and a == "closed" then setStatus("") end
  if kind == "listings" and sel and a == ns.Results.KeyString(sel.key) then picked = nil end
  P.Draw()
end
local prevSearch = ns.Search.onUpdate
ns.Search.onUpdate = function(id)
  if prevSearch then prevSearch(id) end
  if sel and sel.commodity and (id == nil or id == sel.id) then P.Draw() end
end
ns.Buy.onUpdate = function(kind, id, info)
  if kind == "bought" then
    setStatus("|cff55ff55Bought " .. ((info and info.qty) or (info and info.auction and info.auction.quantity) or "") .. ": it comes by mail|r")
    if sel and sel.id == id then
      if sel.commodity then ns.Search.Queue({ id }, true) else ns.Browse.LoadItem(sel.key) end
    end
  elseif kind == "failed" then setStatus("|cffff5555" .. tostring(info) .. "|r")
  elseif kind == "cancelled" then setStatus("")
  end
  P.Draw()
end

ns.Window.Add("search", "Search", build, function() P.Draw() end, function() P.Reset() end)

return P
