-- The Search tab: a search bar (several searches with ";", typed filters with "/"), the game-style
-- category tree on the left (Armor > Cloth > Chest), and three views on the right: Results (a
-- sortable table with the price against Eye's market, Buy then Confirm) and Favorites (saved and
-- recent searches). Filter > opens a side panel, as the game's own: level range, I can use, a
-- checkbox per rarity, stats and price caps.
local _, ns = ...
local P = {}
ns.SearchPanel = P

local W, C, Q = ns.HandWidgets, ns.Currency, ns.Query
local CW = ns.Widgets -- Eye\'s widgets and theme colours
local PAD, ROW_H, ROWS, TREE_W, TREE_ROWS, RIGHT_X = 12, 18, 13, 170, 20, 196
local LIST_W = 640
local DETAIL_H, PICKED_ROWS = 236, 7 -- the picked item's part under the list, and the list rows left above it
local COL_A, LADDER_W, LADDER_ROWS = 206, 222, 11
local f, offset, sel, status = nil, 0, nil, ""
local sortCol, sortDesc = "price", false
local picked -- the auction a single item buy goes to (always the cheapest listed)
local batch  -- buying several of an item, one auction at a time: { id, want, left, estimate }
local needs = {} -- [itemID] = quantity a caller (Eye's shopping list) asked to buy
local function allQualities() local q = {}; for n = 0, 5 do q[n] = true end; return q end
local function freshChoice()
  return { stats = {}, notStats = {}, class = nil, sub = nil, slot = nil, quals = allQualities(), exact = false, usable = false, new = false, vendor = false, any = false }
end
local choice = freshChoice()
local open = {}         -- tree nodes opened
local treeOffset = 0
local view = "results"  -- results, favorites
local favOffset = 0     -- favorites scrolled by (up to 25 kept, 22 rows shown)

local function S() return ns.hand.settings end
local function store()
  local s = ns.hand.searches
  if not s then s = { recent = {}, saved = {} }; ns.hand.searches = s end
  return s
end

local coloured = ns.Widgets.Quality -- item name in its quality colour

local function pctText(p)
  if not p then return "|cff888888--|r" end
  local c = p <= 80 and "55ff55" or (p <= 100 and "ffffff" or "ff7755")
  return "|cff" .. c .. p .. "%|r"
end

-- A result's tooltip. A random-suffix item's stats come from, in order: a real auction's link (once
-- its auctions were looked up), the game's item-key tooltip, else the item link plus a line naming
-- what the suffix adds when the tooltip shows none of it.
function P.ShowRowTooltip(tip, row)
  local key = row.key
  local listings = ns.Browse.listings and ns.Browse.listings[ns.Results.KeyString(key)]
  local link = listings and listings[1] and listings[1].link
  if link then tip:SetHyperlink(link); return "link" end
  if tip.SetItemKey and key.itemSuffix and key.itemSuffix ~= 0 and pcall(tip.SetItemKey, tip, key.itemID, key.itemLevel or 0, key.itemSuffix) then
    return "key"
  end
  tip:SetHyperlink(ns.Browse.LinkFor(key))
  local stats, suffix = Q.SuffixStats(row.name)
  if stats and tip.GetName and tip.NumLines then
    local shown = {}
    for i = 1, tip:NumLines() do
      local fs = _G[tip:GetName() .. "TextLeft" .. i]
      local t = fs and fs.GetText and fs:GetText()
      if t then shown[#shown + 1] = t end
    end
    local missing = {}
    local FILLER = { done = true, by = true, per = true, sec = true }
    for _, s in ipairs(stats) do
      local stat = s:gsub("^%+ ", "")
      local words = {}
      for w in stat:lower():gmatch("%a+") do if not FILLER[w] then words[#words + 1] = w end end
      if not Q.StatsMatch({ words }, shown) then missing[#missing + 1] = stat end
    end
    if #missing > 0 then tip:AddLine("\"" .. suffix .. "\" adds " .. table.concat(missing, " and ") .. " (amount varies)", 0.1, 1, 0.1, true) end
  end
  return "suffix"
end

local function setStatus(t) status = t or ""; if f then f.status:SetText(status) end end

-- Dropdown choices as the extra fields Query.ParseWith takes.
local function extra()
  local quals = P.QualityList()
  local x = { qualities = quals, class = choice.class, sub = choice.sub, slot = choice.slot,
    path = choice.node and Q.NodePath(choice.node), filters = choice.node and Q.NodeFilters(choice.node), exact = choice.exact, usable = choice.usable, new = choice.new or nil, stats = {},
    maxPrice = C.Parse(f.maxPrice:GetText()), maxPct = tonumber(f.maxPct:GetText()),
    below = C.Parse(f.below:GetText()), vendor = choice.vendor or nil, tip = f.tip:GetText(), any = choice.any or nil }
  x.notStats = {}
  for _, pair in ipairs({ { choice.stats, x.stats }, { choice.notStats, x.notStats } }) do
    for _, label in ipairs(pair[1]) do
      for _, st in ipairs(Q.STATS) do if st[1] == label then pair[2][#pair[2] + 1] = st[2] end end
    end
  end
  local lo, hi = tonumber(f.minLevel:GetText()), tonumber(f.maxLevel:GetText())
  if lo or hi then x.minLevel, x.maxLevel = lo or 1, hi or lo end
  return x
end

-- Exact searches for a list of items, { {id, qty, name} }, with each quantity filled in to buy.
-- Called by Merchant's Eye's shopping list through ns.Hand.SearchItems.
function P.RunItems(items)
  if not ns.Modules.IsOn("buy") then return false, ns.Modules.OffMessage("buy") end
  if not f then ns.Window.Show("search") end
  local qs, wanted, missing = {}, {}, 0
  for _, it in ipairs(items or {}) do
    local name = it.name or ns.Bags.ItemInfo(it.id)
    if it.id and name then
      qs[#qs + 1] = { text = name, exact = true, qualities = {}, stats = {}, source = name }
      wanted[it.id] = it.qty
      if it.max then P.SetMax(it.id, it.max) end
    else missing = missing + 1 end
  end
  if #qs == 0 then return false, "No items to search" end
  ns.Window.Show("search")
  local ok, err = ns.Browse.Run(qs)
  if not ok then setStatus("|cffff5555" .. err .. "|r"); return false, err end
  needs = wanted
  P.ClearChoices() -- the list's searches ignore the dropdowns, so do not show stale ones
  f.box:SetText("")
  sel, picked, batch, offset = nil, nil, nil, 0
  ns.Buy.Cancel("search")
  view = "results"
  setStatus("Shopping list: " .. #qs .. " items" .. (missing > 0 and (" (" .. missing .. " not loaded yet, try again)") or ""))
  P.Draw()
  return true
end

-- An exact search for one item (My Auctions' right-click, to see the other sellers).
function P.SearchFor(id, name)
  name = name or (id and ns.Bags.ItemInfo(id))
  if not name then return false, "That item isn't loaded yet: try again" end
  if not ns.Modules.IsOn("buy") then return false, ns.Modules.OffMessage("buy") end
  ns.Window.Show("search")
  if not f then return false, "The Search & Buy tab is not there" end
  local ok, err = ns.Browse.Run({ { text = name, exact = true, qualities = {}, stats = {}, source = name } })
  if not ok then setStatus("|cffff5555" .. err .. "|r"); return false, err end
  needs = {}
  P.ClearChoices()
  f.box:SetText(name .. "/exact")
  sel, picked, batch, offset = nil, nil, nil, 0
  ns.Buy.Cancel("search")
  P.ShowView("results")
  return true
end

function P.Need(id) return needs[id] end

-- The most you'll pay for one of an item (copper), or nil. Kept between sessions.
function P.MaxFor(id) return ns.hand.maxPrice and ns.hand.maxPrice[id] or nil end
function P.SetMax(id, copper)
  ns.hand.maxPrice = ns.hand.maxPrice or {}
  ns.hand.maxPrice[id] = (copper and copper > 0) and copper or nil
end

-- Merchant's Eye's shopping list, searched here: one exact search per material with the quantity
-- filled in. The same materials and amounts as the list's own "Search in Hand" (what you own,
-- the mailbox, vendor goods and craft-it-yourself choices are already taken into account).
function P.RunShoppingList()
  if not ns.Eye.Available() then setStatus("|cffff5555The shopping list is switched off (/meye modules)|r"); return false, "no list" end
  local items = {}
  for _, it in ipairs(ns.Eye.ShoppingNeeds()) do
    if it.id and (it.qty or 0) > 0 then items[#items + 1] = { id = it.id, qty = it.qty } end
  end
  if #items == 0 then
    setStatus(#ns.Eye.ShoppingList() == 0 and "The shopping list is empty" or "You have everything on the shopping list")
    P.Draw()
    return false, "nothing"
  end
  return P.RunItems(items)
end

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
  sel, picked, batch, offset = nil, nil, nil, 0
  ns.Buy.Cancel("search")
  P.ShowView("results")
  return true
end

local function sorted()
  return ns.Results.Sort(ns.Browse.rows, sortCol, sortDesc)
end

function P.Select(row)
  sel, picked, batch = row, nil, nil
  -- what the shopping list still needs of it (a list search says so; else ask the list once here)
  row.listNeed = needs[row.id]
  if not row.listNeed and ns.Eye.Available() then
    for _, it in ipairs(ns.Eye.ShoppingNeeds()) do if it.id == row.id and (it.qty or 0) > 0 then row.listNeed = it.qty end end
  end
  -- keep the picked row in view above the detail
  for i, r in ipairs(sorted()) do
    if r == row and (i <= offset or i > offset + PICKED_ROWS) then offset = math.max(0, i - PICKED_ROWS) end
  end
  ns.Buy.Cancel("search")
  local max = P.MaxFor(row.id)
  f.maxEach:SetText(max and C.Format(max) or "")
  -- what the shopping list asked for, else 1: never the last item's amount, which may be dear here
  f.qty:SetText(needs[row.id] and tostring(needs[row.id]) or "1")
  if row.commodity then
    ns.Search.Queue({ row.id }, true)
  else
    local ok, why = ns.Browse.LoadItem(row.key)
    if not ok then setStatus("|cffff5555" .. why .. "|r") end
  end
  P.Draw()
end

local function listingsFor(row)
  return ns.Browse.listings[ns.Results.KeyString(row.key)]
end

-- An item's auctions as tiers for Results.Walk (cheapest first; each groups `quantity` auctions).
local function itemTiers(list)
  local t = {}
  for _, a in ipairs(list or {}) do t[#t + 1] = { unitPrice = a.buyout, quantity = a.quantity or 1 } end
  return t
end

-- What the Buy button would spend for the typed quantity, cheapest listings first.
-- Only the tiers at or under max (all of them when there is no max).
local function capped(tiers, max)
  if not max then return tiers end
  local out = {}
  for _, t in ipairs(tiers or {}) do if t.unitPrice <= max then out[#out + 1] = t end end
  return out
end

-- What the Buy button would spend for the typed quantity, cheapest listings first, never above
-- your max price for the item (w.capped: some listings were left out for it).
function P.Estimate()
  if not sel then return nil end
  local qty = tonumber(f.qty:GetText())
  local max = P.MaxFor(sel.id)
  local tiers
  if sel.commodity then
    local res = ns.Search.results[sel.id]
    if not (res and qty and qty > 0) then return nil end
    tiers = res.tiers
  else
    local list = listingsFor(sel)
    if batch and batch.id == sel.id then qty = batch.left end
    if not (list and qty and qty > 0) then return nil end
    tiers = itemTiers(list)
  end
  local ok = capped(tiers, max)
  local w = ns.Results.Walk(ok, qty)
  w.capped = #ok < #(tiers or {})
  return w, qty
end

-- "only 3 listed", or "only 3 at or under your max" when the max left some out.
local function shortText(w, word)
  return "|cffff5555only " .. w.got .. (w.capped and " at or under your max" or (" " .. word)) .. "|r"
end

local function drawFavorites()
  local st = store()
  local items = {}
  for _, t in ipairs(st.saved) do items[#items + 1] = { text = t, saved = true } end
  for _, t in ipairs(st.recent) do items[#items + 1] = { text = t } end
  favOffset = math.max(0, math.min(favOffset, #items - #f.favRows))
  for i, b in ipairs(f.favRows) do
    local it = items[i + favOffset]
    b.item = it
    if it then
      b.text:SetText((it.saved and "|cffffd100*|r  " or "    ") .. it.text)
      b:Show()
    else b:Hide() end
  end
  f.favEmpty:SetShown(#items == 0)
end

-- The rarities ticked, as a list, or {} when all are ticked (no filter).
function P.QualityList()
  local out, all = {}, true
  for n = 0, 5 do if choice.quals[n] then out[#out + 1] = n else all = false end end
  if all then return {} end
  return out
end

-- How many filters in the side panel are in use (shown on the Filter button).
function P.FilterCount()
  local n = 0
  if #P.QualityList() > 0 then n = n + 1 end
  if choice.usable then n = n + 1 end
  if choice.new then n = n + 1 end
  if #choice.stats > 0 or #choice.notStats > 0 then n = n + 1 end
  if f.minLevel:GetText() ~= "" or f.maxLevel:GetText() ~= "" then n = n + 1 end
  if f.maxPrice:GetText() ~= "" then n = n + 1 end
  if f.maxPct:GetText() ~= "" then n = n + 1 end
  if f.below:GetText() ~= "" then n = n + 1 end
  if choice.vendor then n = n + 1 end
  if f.tip:GetText() ~= "" then n = n + 1 end
  return n
end

-- The whole search in plain words (each search on its own line), or what's wrong with it.
function P.Words()
  local text = f.box:GetText()
  local qs, why = Q.ParseWith(text, extra())
  if not qs then
    if tostring(text or ""):gsub("[%s;]", "") == "" then return "Type a name, pick a category or set a filter" end
    return "|cffff5555" .. tostring(why) .. "|r"
  end
  local out, also = {}, {}
  local function flush()
    if #also > 0 then out[#out] = out[#out] .. ", plus gear named " .. table.concat(also, ", "); also = {} end
  end
  for _, q in ipairs(Q.WithSuffixSearches(qs)) do
    if q.suffixSearch then also[#also + 1] = '"' .. q.text .. '"'
    else flush(); out[#out + 1] = Q.Words(q) end
  end
  flush()
  return table.concat(out, ";\n")
end

function P.ToggleFilters(show)
  if show == nil then show = not f.flyout:IsShown() end
  f.flyout:SetShown(show)
  if not show then ns.HandWidgets.CloseMenu() end
  P.Draw()
end

local function nodeSelected(n) return choice.node == n end

-- The category path, for the Filters view: "Armor > Cloth > Chest" or "Any".
function P.CategoryText()
  if not choice.node then return "Any" end
  return Q.NodePath(choice.node)
end

local function drawTree()
  local list = Q.TreeRows(open)
  treeOffset = math.max(0, math.min(treeOffset, math.max(0, #list - TREE_ROWS)))
  for i, b in ipairs(f.tree) do
    local r = list[i + treeOffset]
    b.node = r and r.node
    if r then
      local n = r.node
      local mark = n.children and (open[n] and "- " or "+ ") or "  "
      b.text:SetPoint("LEFT", 4 + r.depth * 12, 0)
      b.text:SetText((r.depth == 0 and "|cffffd100" or "|cffffffff") .. mark .. n.label .. "|r")
      if nodeSelected(n) then b.sel:Show() else b.sel:Hide() end
      b:Show()
    else b:Hide() end
  end
end

-- Picks a tree node (clicking the picked one again clears it). Opens it when it has children.
function P.PickNode(n)
  if n and nodeSelected(n) and not (n.children and not open[n]) then
    choice.node, choice.class, choice.sub, choice.slot = nil, nil, nil, nil
    open[n] = nil
  elseif n then
    choice.node, choice.class, choice.sub, choice.slot = n, n.class, n.sub, n.slot
    if n.children then open[n] = true end
  end
  P.Draw()
end

function P.ShowView(v)
  view = v
  P.Draw()
end

-- The item's recent prices from Merchant's Eye (when its price source keeps history), so a
-- price can be judged against what it usually goes for: "7 days 1g 2s  30 days 98s  (80s - 1g 20s)".
function P.HistoryText(id)
  local q = id and ns.Eye.Quote(id)
  if not q then return "" end
  local parts = {}
  local g = function(t) return "|cffaaaaaa" .. t .. "|r " end
  if q.median7d then parts[#parts + 1] = g("7 days") .. C.Short(q.median7d) end
  if q.median30d then parts[#parts + 1] = g("30 days") .. C.Short(q.median30d) end
  if q.low30d and q.high30d then parts[#parts + 1] = g("30-day range") .. C.Short(q.low30d) .. g(" to") .. C.Short(q.high30d) end
  return table.concat(parts, "   ")
end

-- What Buy says while the shopping list has a purchase open (one purchase at a time).
local LIST_BUSY = "The shopping list is buying: confirm or cancel it there first"

-- The picked item's listings as ladder tiers, cheapest first ({ unitPrice, quantity }), or nil and
-- what to say while there are none yet.
local function tiersOf(row)
  if row.commodity then
    local res = ns.Search.results[row.id]
    if not res then return nil, "Loading listings..." end
    return res.tiers or {}
  end
  local list = listingsFor(row)
  if not list then return nil, "Loading auctions..." end
  if #list == 0 then return {}, "No auctions with a buyout" end
  return itemTiers(list)
end

-- "You have 5  ·  list needs 2" and the hover's breakdown (bags, bank, alts on this market).
local function ownedText(row)
  local o = ns.Eye.Owned(row.id)
  local bits, tip = {}, nil
  if o then
    bits[#bits + 1] = "You have " .. o.total
    tip = "In your bags " .. o.bags .. "|nIn your bank " .. o.bank .. "|nOn your other characters " .. o.alts
      .. " (bags, bank and mail, this auction house's side)"
  end
  if row.listNeed then bits[#bits + 1] = "list needs " .. row.listNeed end
  if row.mine then bits[#bits + 1] = "some listed by you" end
  return table.concat(bits, "  |cff9d9d9d·|r  "), tip
end

-- The ladder: each price, % of market, and what buying down to it costs. The rows Buy would take
-- (cheapest first, up to qty, none over max) are lit; a row over your max shows its price in red.
local function drawLadder(tiers, qty, max, market)
  local got, run = 0, 0
  for i, b in ipairs(f.detail.ladder) do
    local t = tiers and tiers[i]
    b.upTo = nil
    if t then
      local before = got
      got, run = got + t.quantity, run + t.unitPrice * t.quantity
      b.upTo = got
      local over = max and t.unitPrice > max
      local pct = ns.Results.Pct(t.unitPrice, market)
      b.cells[1]:SetText(t.quantity)
      b.cells[2]:SetText(over and ("|cffff5555" .. C.Short(t.unitPrice) .. "|r") or C.Coins(t.unitPrice))
      b.cells[3]:SetText(pct and (((pct <= 100) and "|cff55ff55" or "|cffff7755") .. pct .. "%|r") or "|cff888888--|r")
      b.cells[4]:SetText(C.Short(run))
      b.hl:SetShown(qty ~= nil and before < qty and not over)
      b:Show()
    else b:Hide() end
  end
end

-- The money lines: what one costs on average, how many, You pay (the total); then, quietly and not
-- part of the sum, the market price, what one sells back for after the AH cut, what a merchant
-- pays, and what you paid before.
local function drawSum(w, qty, market)
  local d = f.detail
  local rows = {}
  if w and w.got > 0 then
    local avg = math.floor(w.total / w.got + 0.5)
    rows[#rows + 1] = { "Average each", C.Coins(avg) .. "  " .. pctText(ns.Results.Pct(avg, market)),
      "What each one costs on average, buying the cheapest first, and that against the market's usual price." }
    rows[#rows + 1] = { "How many", w.got .. ((w.got < (qty or 0)) and ("|cffff5555 of " .. qty .. "|r") or ""),
      "How many Buy would get" .. (w.capped and ", at or under your max each." or ".") }
    rows[#rows + 1] = { "You pay", C.Coins(w.total), "The whole purchase: what leaves your bags.", sum = true }
  end
  if market then rows[#rows + 1] = { "Market price", C.Coins(market), "The market's usual price for one (the median).", quiet = true } end
  local back = ns.Eye.SellBack(sel.id)
  if back and back.resale then
    rows[#rows + 1] = { "Sells for", C.Coins(back.resale), "What one fetches on the auction house after the AH cut, at its usual price (a spike is not counted).", quiet = true }
  end
  if back and back.vendor and back.vendor > 0 then
    rows[#rows + 1] = { "Vendor pays", C.Coins(back.vendor), "What a merchant pays for one.", quiet = true }
  end
  local cost = ns.Eye.CostBasis(sel.id, sel.name)
  if cost then rows[#rows + 1] = { "You paid", C.Coins(cost), "What you paid for one on average before (your ledger).", quiet = true } end
  d.sum:Set(rows, d.sumX, -10, 6)
end

local function drawDetail()
  local d = f.detail
  -- SetShown, not Hide then Show: this runs on every key typed in these boxes, and hiding a
  -- box takes the keyboard focus away from it (the next key would go nowhere).
  d.frame:SetShown(sel ~= nil)
  if not sel then
    d.cost:SetText(""); d.history:SetText(""); d.pace:SetText(""); f.buy:Disable(); f.buy:SetText("Buy")
    return
  end
  local q = ns.Eye.Quote(sel.id)
  local market = sel.market or (q and (q.median or q.minBuyout))
  local owned, ownedTip = ownedText(sel)
  d.head:Set(sel.icon, coloured(sel.name, sel.quality), owned, ownedTip and "What you own" or nil, ownedTip)
  d.history:SetText(P.HistoryText(sel.id))
  local pace = W.PaceText(ns.Eye.SoldPerDay(sel.id))
  local fresh = W.FreshText(q)
  d.pace:SetText((pace or "") .. ((pace and fresh) and "  " or "") .. (fresh or ""))
  local phase = ns.Buy.Phase()
  local tiers, note = tiersOf(sel)
  local w, qty = P.Estimate()
  if not sel.commodity and tiers and #tiers > 0 then picked = listingsFor(sel)[1] end -- always the cheapest
  if not tiers then d.cost:SetText(note)
  elseif #tiers == 0 then d.cost:SetText(note or "Nobody is selling it")
  elseif batch and batch.id == sel.id then
    d.cost:SetText("Bought " .. (batch.want - batch.left) .. " of " .. batch.want .. ", " .. batch.left .. " to go"
      .. (w and ("  about " .. C.Coins(w.total) .. " more") or ""))
  elseif w then
    -- You pay is on the right; this says how it is bought, and when there aren't enough.
    d.cost:SetText((w.enough and "" or (shortText(w, sel.commodity and "listed" or "up") .. "|n"))
      .. "Cheapest first" .. (w.top and (", up to " .. C.Coins(w.top) .. " each") or ""))
  else d.cost:SetText("Type how many") end
  drawLadder(tiers, qty, P.MaxFor(sel.id), market)
  drawSum(w, qty, market)
  local o = ns.Buy.order
  local ours = ns.Buy.Owner() == "search"
  if o and not ours then
    -- the shopping list's purchase: not this tab's to confirm
    f.buy:SetText("Buy"); f.buy:Disable()
    setStatus(LIST_BUSY)
  elseif phase == "quoted" and o and o.id == sel.id then
    f.buy:SetText("Confirm"); f.buy:Enable()
    if batch and batch.id == sel.id and batch.left == batch.want then
      setStatus("Confirm to buy " .. batch.want .. ", cheapest first, about " .. C.Coins(batch.estimate) .. ": then one click per item")
    else
      setStatus((ns.Buy.Rose(o) and "|cffff7755Price rose since the search: |r" or "") .. "Confirm to pay " .. C.Coins(o.total))
    end
  elseif ours and (phase == "quoting" or phase == "buying") then
    f.buy:SetText(phase == "quoting" and "Asking..." or "Buying..."); f.buy:Disable()
  elseif batch and batch.id == sel.id and batch.left > 0 then
    f.buy:SetText(picked and ("Buy next " .. C.Short(picked.buyout)) or "Loading..."); if picked then f.buy:Enable() else f.buy:Disable() end
  else
    f.buy:SetText("Buy")
    if sel.commodity or picked then f.buy:Enable() else f.buy:Disable() end
  end
end

local gameTree = false
function P.Draw()
  if not (f and f:IsShown()) then return end
  -- The game's own category list, once its auction house has built it, so the tree matches it.
  if not gameTree and type(_G.AuctionCategories) == "table" then
    gameTree = true
    if Q.UseGameCategories(_G.AuctionCategories) then open, treeOffset, choice.node = {}, 0, nil end
  end
  local rows = sorted()
  local shown = sel and PICKED_ROWS or ROWS -- a picked item's detail takes the lower part
  offset = math.max(0, math.min(offset, math.max(0, #rows - shown)))
  local i, n, done = ns.Browse.Status()
  if ns.Browse.running and i then f.count:SetText("Searching " .. i .. " of " .. n .. "...  " .. #rows .. " found")
  elseif i then f.count:SetText(#rows .. " found" .. ((not sel and #rows > 0) and "  |cff9d9d9d·  pick one to see its listings and what buying it costs|r" or ""))
  else f.count:SetText("") end
  f.count:ClearAllPoints(); f.count:SetPoint("TOPLEFT", 0, -20 - shown * ROW_H)
  for r = 1, ROWS do
    local b, row = f.rows[r], r <= shown and rows[r + offset] or nil
    b.row = row
    if row then
      b.icon:SetTexture(row.icon)
      b.name:SetText(coloured(row.name, row.quality) .. (needs[row.id] and ("  |cffaaaaaaneed " .. needs[row.id] .. "|r") or ""))
      b.qty:SetText(row.qty or "")
      local max = P.MaxFor(row.id)
      b.price:SetText((max and row.price and row.price > max) and ("|cffff5555" .. C.Short(row.price) .. "|r") or C.Short(row.price))
      b.pct:SetText(pctText(row.pct))
      if sel and ns.Results.KeyString(sel.key) == ns.Results.KeyString(row.key) then b.hl:Show() else b.hl:Hide() end
      b:Show()
    else b:Hide() end
  end
  for col, h in pairs(f.heads) do h:SetActive(col == sortCol, sortDesc) end
  for name, frame in pairs(f.views) do frame:SetShown(name == view) end
  for name, b in pairs(f.viewTabs) do b:SetSelected(name == view) end
  drawTree()
  drawFavorites()
  drawDetail()
  f.category:SetText("Category:  |cffffffff" .. P.CategoryText() .. "|r")
  local fc = P.FilterCount()
  f.filterBtn:SetText((fc > 0 and ("Filter (" .. fc .. ")") or "Filter") .. (f.flyout:IsShown() and " <" or " >"))
  for _, c in ipairs(f.checks) do c:Refresh() end
  f.match:Refresh()
  f.words:SetText(P.Words())
  f.status:SetText(status)
  for _, d in ipairs(f.drops) do d:Refresh() end
  for _, t in ipairs(f.toggles) do t:Refresh() end
end

local function header(parent, label, col, w, x, justify, tip)
  return W.SortHeader(parent, label, w, x, 0, justify, tip, function()
    if sortCol == col then sortDesc = not sortDesc else sortCol, sortDesc = col, col == "qty" end
    P.Draw()
  end)
end

local function label(parent, text, x, y, template)
  local l = W.Text(parent, template or "GameFontNormalSmall"); l:SetPoint("TOPLEFT", x, y); l:SetText(text)
  return l
end

local function build(parent)
  f = CreateFrame("Frame", "MerchantsHandSearch", parent)

  -- Search bar
  f.box = W.Edit(f, 266)
  f.box:SetPoint("TOPLEFT", PAD + 4, 0)
  local exact = W.Toggle(f, "Exact", 54, function() return choice.exact end, function(v) choice.exact = v end)
  exact:SetPoint("LEFT", f.box, "RIGHT", 8, 0)
  f.go = W.Button(f, "Search", 70, function() P.Run() end); f.go:SetPoint("LEFT", exact, "RIGHT", 6, 0)
  f.clear = W.Button(f, "Clear all", 72, function() P.Reset() end); f.clear:SetPoint("LEFT", f.go, "RIGHT", 4, 0)
  f.save = W.Button(f, "Save to favorites", 124, function() P.SaveCurrent() end); f.save:SetPoint("LEFT", f.clear, "RIGHT", 4, 0)
  f.shopping = W.Button(f, "Shopping list", 100, function() P.RunShoppingList() end); f.shopping:SetPoint("LEFT", f.save, "RIGHT", 4, 0)
  f.filterBtn = W.Button(f, "Filter >", 100, function() P.ToggleFilters() end); f.filterBtn:SetPoint("TOPRIGHT", -PAD, 0)

  -- Category tree
  local treeTop = -30
  f.treeBox = CreateFrame("Frame", nil, f)
  f.treeBox:SetPoint("TOPLEFT", PAD, treeTop); f.treeBox:SetSize(TREE_W, TREE_ROWS * 16)
  f.treeBox:EnableMouseWheel(true)
  f.treeBox:SetScript("OnMouseWheel", function(_, delta) treeOffset = math.max(0, treeOffset - delta * 3); drawTree() end)
  local tbg = f.treeBox:CreateTexture(nil, "BACKGROUND"); tbg:SetAllPoints(); tbg:SetColorTexture(CW.C("stripe"))
  f.tree = {}
  for i = 1, TREE_ROWS do
    local b = CreateFrame("Button", nil, f.treeBox)
    b:SetSize(TREE_W, 16); b:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("rowHover"))
    b.sel = b:CreateTexture(nil, "BACKGROUND"); b.sel:SetAllPoints(); b.sel:SetColorTexture(CW.C("pick")); b.sel:Hide()
    b.text = W.Text(b); b.text:SetPoint("RIGHT", -2, 0)
    b:SetScript("OnClick", function(self)
      local n = self.node
      if not n then return end
      if n.children and open[n] and nodeSelected(n) then open[n] = nil; P.Draw(); return end
      P.PickNode(n)
    end)
    f.tree[i] = b
  end

  -- In words: the whole search read back, under the tree so it stays in view.
  local wordsTop = treeTop - TREE_ROWS * 16 - 8
  local wl = f:CreateTexture(nil, "ARTWORK"); wl:SetColorTexture(CW.C("divider"))
  wl:SetPoint("TOPLEFT", PAD, wordsTop); wl:SetSize(TREE_W, 1)
  label(f, "In words", PAD, wordsTop - 6)
  f.words = W.Text(f, "GameFontHighlightSmall")
  f.words:SetPoint("TOPLEFT", PAD, wordsTop - 22); f.words:SetWidth(TREE_W)
  f.words:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, PAD)
  f.words:SetJustifyV("TOP")
  if f.words.SetWordWrap then f.words:SetWordWrap(true) end

  -- View tabs on the right
  -- A bordered box for the views, with Results and Favorites as tabs on its top edge.
  local box = W.Box(f)
  box:SetPoint("TOPLEFT", RIGHT_X - 8, treeTop - 20); box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD + 6, PAD + 26)
  f.viewBox = box
  f.viewTabs, f.views = {}, {}
  local tx = 6
  for _, v in ipairs({ { "results", "Results" }, { "favorites", "Favorites" } }) do
    local b = W.Tab(box, v[2], 96, function() P.ShowView(v[1]) end, W.BOX_COLOR)
    b:SetPoint("BOTTOMLEFT", box, "TOPLEFT", tx, -3)
    f.viewTabs[v[1]] = b
    tx = tx + 98
    local fr = CreateFrame("Frame", nil, f)
    fr:SetPoint("TOPLEFT", RIGHT_X, treeTop - 26); fr:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, PAD + 28)
    fr:SetFrameLevel((box:GetFrameLevel() or 1) + 2)
    f.views[v[1]] = fr
  end
  f.category = W.Text(f); f.category:SetPoint("LEFT", f.viewTabs.favorites, "RIGHT", 12, 0); f.category:SetWidth(360)

  -- Results view
  local rv = f.views.results
  f.head = CreateFrame("Frame", nil, rv)
  f.head:SetPoint("TOPLEFT", 0, 0); f.head:SetSize(LIST_W, 16)
  f.heads = {
    name = header(f.head, "Name", "name", 400, 20, "LEFT"),
    qty = header(f.head, "Qty", "qty", 60, 424, "RIGHT", "How many are for sale."),
    price = header(f.head, "Price", "price", 80, 488, "RIGHT", "The cheapest one's buyout, what you would pay."),
    pct = header(f.head, "% of market", "pct", 76, 556, "RIGHT", "The price against the market's usual price (the median): under 100% is cheaper than usual."),
  }
  f.list = CreateFrame("Frame", nil, rv)
  f.list:SetPoint("TOPLEFT", 0, -18); f.list:SetSize(LIST_W, ROWS * ROW_H)
  f.list:EnableMouseWheel(true)
  f.list:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta * 3); P.Draw() end)
  f.rows = {}
  for r = 1, ROWS do
    local b = CreateFrame("Button", nil, f.list)
    b:SetSize(LIST_W, ROW_H); b:SetPoint("TOPLEFT", 0, -(r - 1) * ROW_H)
    b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("pick")); b.hl:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(16, 16); b.icon:SetPoint("LEFT", 2, 0)
    b.name = W.Text(b); b.name:SetPoint("LEFT", 20, 0); b.name:SetWidth(400)
    b.qty = W.Text(b, nil, "RIGHT"); b.qty:SetPoint("LEFT", 424, 0); b.qty:SetWidth(60)
    b.price = W.Text(b, nil, "RIGHT"); b.price:SetPoint("LEFT", 488, 0); b.price:SetWidth(80)
    b.pct = W.Text(b, nil, "RIGHT"); b.pct:SetPoint("LEFT", 572, 0); b.pct:SetWidth(60)
    b:SetScript("OnClick", function(self) if self.row then P.Select(self.row) end end)
    b:SetScript("OnEnter", function(self)
      if self.row and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); P.ShowRowTooltip(GameTooltip, self.row); GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.rows[r] = b
  end
  f.count = W.Text(rv); f.count:SetPoint("TOPLEFT", 0, -20 - ROWS * ROW_H)

  -- The picked item, laid out like the Sell tab with the same parts (Hand/UI/Widgets.lua): its
  -- heading with what you own; how many and your max; the listing ladder with what buying down to
  -- each row costs; and the money lines (the key number, You pay, in gold). Under the list.
  local d = {}
  f.detail = d
  local fr = CreateFrame("Frame", nil, rv)
  fr:SetPoint("BOTTOMLEFT", rv, "BOTTOMLEFT", 0, 0); fr:SetPoint("BOTTOMRIGHT", rv, "BOTTOMRIGHT", 0, 0)
  fr:SetHeight(DETAIL_H)
  d.frame = fr
  local top = fr:CreateTexture(nil, "ARTWORK"); top:SetColorTexture(CW.C("divider"))
  top:SetPoint("TOPLEFT", 0, 0); top:SetPoint("TOPRIGHT", 0, 0); top:SetHeight(1)
  d.head = W.ItemHeader(fr, 0, -10, COL_A - 42)
  d.name = d.head.name
  d.qtyLabel = W.Text(fr); d.qtyLabel:SetPoint("TOPLEFT", 0, -62); d.qtyLabel:SetText("Buy how many")
  f.qty = W.Edit(fr, 60, true); f.qty:SetPoint("TOPLEFT", 98, -58)
  f.qty:SetScript("OnTextChanged", function(_, user) if user then batch = nil end; ns.Buy.Cancel("search"); drawDetail() end)
  f.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  d.qty = f.qty
  d.maxLabel = W.Text(fr); d.maxLabel:SetPoint("TOPLEFT", 0, -90); d.maxLabel:SetText("Max each")
  CW.Tip(d.maxLabel, "Max each", "The most you'll pay for one. Buy skips anything dearer; kept for this item.")
  f.maxEach = W.Edit(fr, 80); f.maxEach:SetPoint("TOPLEFT", 98, -86)
  f.maxEach:SetScript("OnTextChanged", function(self, user)
    if user and sel then P.SetMax(sel.id, C.Parse(self:GetText())); batch = nil; ns.Buy.Cancel("search"); drawDetail() end
  end)
  d.cost = W.Text(fr, "GameFontHighlightSmall"); d.cost:SetPoint("TOPLEFT", 0, -116); d.cost:SetWidth(COL_A)
  d.cost:SetHeight(30); d.cost:SetJustifyV("TOP")
  if d.cost.SetWordWrap then d.cost:SetWordWrap(true) end
  d.pace = W.Text(fr, "GameFontHighlightSmall"); d.pace:SetPoint("TOPLEFT", 0, -152); d.pace:SetWidth(COL_A)
  d.paceHit = CreateFrame("Frame", nil, fr)
  d.paceHit:SetPoint("TOPLEFT", d.pace, "TOPLEFT", 0, 2); d.paceHit:SetPoint("BOTTOMRIGHT", d.pace, "BOTTOMRIGHT", 0, -2)
  d.paceHit.tipAnchor = "ANCHOR_BOTTOM"
  CW.Tip(d.paceHit, "Sales pace", "Units the market sells a day, estimated from listings that left the auction house between scans: a cancel looks the same as a sale. The age is how old the market price is.")
  d.history = W.Text(fr, "GameFontHighlightSmall"); d.history:SetPoint("TOPLEFT", 0, -170); d.history:SetWidth(COL_A)
  d.history:SetHeight(44); d.history:SetJustifyV("TOP")
  if d.history.SetWordWrap then d.history:SetWordWrap(true) end
  local div1 = fr:CreateTexture(nil, "ARTWORK"); div1:SetColorTexture(CW.C("divider"))
  div1:SetPoint("TOPLEFT", COL_A + 8, -10); div1:SetSize(1, DETAIL_H - 20)

  local lx = COL_A + 18
  local cols = { { "For sale", lx, 40, "RIGHT", "How many are listed at this price." },
    { "Price each", lx + 44, 74, "RIGHT", "What each one costs. Red: over your max each, so Buy skips it." },
    { "%", lx + 120, 36, "RIGHT", "This price against the market's usual price (the median): under 100% is cheaper than usual." },
    { "Up to here", lx + 158, 58, "RIGHT", "What buying every one from the cheapest down to this row costs. The rows Buy would take are lit. Click a row to buy that many." } }
  d.ladder = W.Ladder(fr, cols, { x = lx - 4, y = -28, headY = -10, w = LADDER_W, rows = LADDER_ROWS, rowH = 17,
    onClick = function(self)
      if not (sel and self.upTo) then return end
      f.qty:SetText(tostring(self.upTo)); batch = nil; ns.Buy.Cancel("search"); drawDetail()
    end })
  local sx = lx - 4 + LADDER_W + 10
  local div2 = fr:CreateTexture(nil, "ARTWORK"); div2:SetColorTexture(CW.C("divider"))
  div2:SetPoint("TOPLEFT", sx, -10); div2:SetSize(1, DETAIL_H - 20)
  d.sumX = sx + 10
  d.sum = CW.SumRows(fr, 7, 0) -- the same "how it adds up" lines as the Sell tab's

  -- Filter side panel, opened by Filter > (as the game's own)
  local fv = CreateFrame("Frame", "MerchantsHandFilters", f)
  f.flyout = fv
  fv:SetSize(250, 404)
  fv:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 0) -- beside the window, so the results stay in view
  fv:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
  CW.Skin(fv, CW.BOX, CW.FRAME_C)
  fv:EnableMouse(true)
  fv:Hide()
  local x0 = 12
  label(fv, "Level range", x0, -10)
  f.minLevel = W.Edit(fv, 44, true); f.minLevel:SetPoint("TOPLEFT", x0 + 6, -26)
  label(fv, "-", x0 + 56, -30, "GameFontHighlightSmall")
  f.maxLevel = W.Edit(fv, 44, true); f.maxLevel:SetPoint("TOPLEFT", x0 + 70, -26)
  for _, e in ipairs({ f.minLevel, f.maxLevel }) do e:SetScript("OnTextChanged", function() P.Draw() end) end
  f.checks = {}
  local usable = W.Check(fv, "Usable only", function() return choice.usable end, function(v) choice.usable = v; P.Draw() end)
  usable:SetPoint("TOPLEFT", x0, -54)
  f.checks[#f.checks + 1] = usable
  -- Pets, toys, mounts and appearances you don't have, and recipes you haven't learned
  local new = W.Check(fv, "Not collected", function() return choice.new end, function(v) choice.new = v; P.Draw() end)
  new:SetPoint("TOPLEFT", x0 + 115, -54)
  f.newCheck = new
  label(fv, "Rarity", x0, -84)
  local QCOL = ns.Widgets.QUALITY -- Poor to Legendary, as in the menu
  for i, m in ipairs(Q.QUALITY_MENU) do
    local n = m[2]
    local c = W.Check(fv, "|cff" .. QCOL[n] .. m[1] .. "|r", function() return choice.quals[n] end,
      function(v) choice.quals[n] = v; P.Draw() end)
    c:SetPoint("TOPLEFT", x0 + ((i - 1) % 2) * 115, -98 - math.floor((i - 1) / 2) * 20)
    f.checks[#f.checks + 1] = c
  end
  f.checks[#f.checks + 1] = new -- after the rarities, which come in order
  -- Each stat cycles on a click: with it (+), without it (-), then not filtered.
  label(fv, "Stats: click twice to leave one out", x0, -164)
  local function indexOf(list, v) for i, l in ipairs(list) do if l == v then return i end end end
  local stat = W.Dropdown(fv, { width = 226, menuWidth = 200, multi = true,
    label = function()
      if #choice.stats + #choice.notStats == 0 then return "Any stats" end
      local parts = {}
      for _, l in ipairs(choice.stats) do parts[#parts + 1] = l end
      for _, l in ipairs(choice.notStats) do parts[#parts + 1] = "not " .. l end
      return table.concat(parts, ", ")
    end,
    items = function()
      local out = {}
      for _, st in ipairs(Q.STATS) do
        out[#out + 1] = { text = st[1], value = st[1], checked = indexOf(choice.stats, st[1]) ~= nil,
          excluded = indexOf(choice.notStats, st[1]) ~= nil }
      end
      return out
    end,
    onPick = function(v) P.CycleStat(v) end })
  stat:SetPoint("TOPLEFT", x0, -180)

  -- Only show auctions where (all or any of these)
  local line = fv:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(CW.C("divider"))
  line:SetPoint("TOPLEFT", x0, -212); line:SetSize(226, 1)
  label(fv, "Only show auctions where", x0, -220)
  local match = W.Button(fv, "All", 50, function() choice.any = not choice.any; P.Draw() end)
  match:SetPoint("TOPRIGHT", -12, -214)
  function match:Refresh() self:SetText(choice.any and "Any" or "All") end
  f.match = match
  label(fv, "Price each, at most", x0, -240)
  f.maxPrice = W.Edit(fv, 100); f.maxPrice:SetPoint("TOPLEFT", x0 + 6, -256)
  label(fv, "% of market, at most", x0 + 120, -240)
  f.maxPct = W.Edit(fv, 44, true); f.maxPct:SetPoint("TOPLEFT", x0 + 126, -256)
  label(fv, "Below market by at least", x0, -282)
  f.below = W.Edit(fv, 100); f.below:SetPoint("TOPLEFT", x0 + 6, -298)
  local vendor = W.Check(fv, "Vendor pays more", function() return choice.vendor end, function(v) choice.vendor = v; P.Draw() end)
  vendor:SetPoint("TOPLEFT", x0 + 114, -295)
  f.checks[#f.checks + 1] = vendor
  label(fv, "Tooltip says", x0, -324)
  f.tip = W.Edit(fv, 220); f.tip:SetPoint("TOPLEFT", x0 + 6, -340)
  for _, e in ipairs({ f.maxPrice, f.maxPct, f.below, f.tip }) do e:SetScript("OnTextChanged", function() P.Draw() end) end


  f.resetFilters = W.Button(fv, "Reset filters", 100, function() P.ClearFilters() end)
  f.resetFilters:SetPoint("BOTTOMLEFT", x0, 10)
  f.applyFilters = W.Button(fv, "Search", 80, function() P.Run() end)
  f.applyFilters:SetPoint("BOTTOMRIGHT", -12, 10)
  f.drops = { stat }
  f.statDrop = stat
  f.toggles = { exact }

  -- Tab: level from -> level to -> price -> percent -> level from. Enter searches.
  f.box:SetScript("OnEnterPressed", function(self) self:ClearFocus(); P.Run() end)
  local order = { f.minLevel, f.maxLevel, f.maxPrice, f.maxPct, f.below, f.tip }
  for i, e in ipairs(order) do
    e:SetScript("OnTabPressed", function()
      local back = IsShiftKeyDown and IsShiftKeyDown()
      order[back and ((i - 2) % #order + 1) or (i % #order + 1)]:SetFocus()
    end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); P.Run() end)
  end

  -- Favorites view
  local sv = f.views.favorites
  label(sv, "|cffffd100*|r Favorites, then recent searches. Click to run; right-click to remove.", 0, 0, "GameFontHighlightSmall")
  f.favEmpty = label(sv, "Nothing yet: run a search, or Save to favorites.", 0, -22, "GameFontDisableSmall")
  f.favRows = {}
  sv:EnableMouseWheel(true)
  sv:SetScript("OnMouseWheel", function(_, delta) favOffset = math.max(0, favOffset - delta * 3); drawFavorites() end)
  for i = 1, 22 do
    local b = CreateFrame("Button", nil, sv)
    b:SetSize(LIST_W, 16); b:SetPoint("TOPLEFT", 0, -20 - (i - 1) * 17)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(CW.C("rowHover"))
    b.text = W.Text(b); b.text:SetAllPoints()
    b:SetScript("OnClick", function(self, button)
      if not self.item then return end
      if button == "RightButton" then P.Forget(self.item.text) else P.ClearChoices(); P.Run(self.item.text) end
    end)
    f.favRows[i] = b
  end

  f.buy = W.Button(f, "Buy", 90, function() P.Buy() end)
  f.buy:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  f.status = W.Text(f); f.status:SetPoint("BOTTOMLEFT", RIGHT_X, PAD + 5); f.status:SetPoint("BOTTOMRIGHT", f.buy, "BOTTOMLEFT", -8, 5)
  return f
end

function P.Buy()
  if not sel then return false end
  local o = ns.Buy.order
  if o and ns.Buy.Owner() ~= "search" then
    local busy = LIST_BUSY
    setStatus(busy); P.Draw()
    return false, busy
  end
  if ns.Buy.Phase() == "quoted" and o.id == sel.id then
    local ok, why = ns.Buy.Confirm("search")
    if not ok then setStatus("|cffff5555" .. why .. "|r") end
    P.Draw()
    return ok, why
  end
  local ok, why
  if sel.commodity then
    local w, qty = P.Estimate()
    if not w then return false, "Type how many" end
    if not w.enough then
      if not (w.capped and w.got > 0) then setStatus("|cffff5555Only " .. w.got .. " listed|r"); return false, "not enough" end
      qty = w.got -- buy what's at or under your max
    end
    ok, why = ns.Buy.StartCommodity(sel.id, qty, w.total)
  elseif batch and batch.id == sel.id and batch.left > 0 then
    -- Later items of a batch: you confirmed the batch, so each click buys the cheapest one left.
    local list = listingsFor(sel)
    picked = list and list[1]
    local max = P.MaxFor(sel.id)
    if picked and max and picked.buyout > max then
      batch = nil
      setStatus("|cffff7755The next one is " .. C.Coins(picked.buyout) .. ", above your max of " .. C.Coins(max) .. ": stopped|r")
      P.Draw()
      return false, "above max"
    end
    ok, why = ns.Buy.ArmItem(sel.id, picked)
    if ok then ok, why = ns.Buy.Confirm("search") end
  else
    local w, qty = P.Estimate()
    if not w then return false, "Type how many" end
    if not w.enough then
      if not (w.capped and w.got > 0) then setStatus("|cffff5555Only " .. w.got .. " up|r"); return false, "not enough" end
      qty = w.got
    end
    picked = listingsFor(sel)[1]
    ok, why = ns.Buy.ArmItem(sel.id, picked)
    if ok then
      batch = qty > 1 and { id = sel.id, want = qty, left = qty, estimate = w.total } or nil
    end
  end
  if not ok then setStatus("|cffff5555" .. why .. "|r") end
  P.Draw()
  return ok, why
end

-- The search as one line: the typed text with the dropdown choices written in as filters.
function P.FullText()
  local lo, hi = tonumber(f.minLevel:GetText()), tonumber(f.maxLevel:GetText())
  return Q.ToText(f.box:GetText(), { qualities = P.QualityList(), class = choice.class, sub = choice.sub, slot = choice.slot,
    path = choice.node and Q.NodePath(choice.node),
    stats = choice.stats, notStats = choice.notStats, minLevel = lo or (hi and 1), maxLevel = hi or lo, exact = choice.exact, usable = choice.usable, new = choice.new,
    maxPrice = C.Parse(f.maxPrice:GetText()), maxPct = tonumber(f.maxPct:GetText()),
    below = C.Parse(f.below:GetText()), vendor = choice.vendor, tip = f.tip:GetText(), any = choice.any })
end

-- Saves the whole search (text and dropdowns) as a favorite.
function P.SaveCurrent()
  local t = P.FullText()
  if t == "" then setStatus("Type a search or pick filters to save"); return end
  if not Q.Parse(t) then setStatus("|cffff5555That search would not run|r"); return end
  Q.Remember(store().saved, t, 15)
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

-- A stat in the Filter panel's list: not filtered -> with it -> without it -> not filtered.
function P.CycleStat(v)
  for i, l in ipairs(choice.stats) do
    if l == v then table.remove(choice.stats, i); choice.notStats[#choice.notStats + 1] = v; return "without" end
  end
  for i, l in ipairs(choice.notStats) do
    if l == v then table.remove(choice.notStats, i); return "off" end
  end
  choice.stats[#choice.stats + 1] = v
  return "with"
end

-- Clears the side panel's filters (not the category or the search text).
function P.ClearFilters()
  choice.stats, choice.notStats, choice.quals, choice.usable, choice.vendor, choice.any, choice.new = {}, {}, allQualities(), false, false, false, false
  f.minLevel:SetText(""); f.maxLevel:SetText(""); f.maxPrice:SetText(""); f.maxPct:SetText("")
  f.below:SetText(""); f.tip:SetText("")
  P.Draw()
end

function P.ClearChoices()
  choice = freshChoice()
  open, treeOffset = {}, 0
  f.minLevel:SetText(""); f.maxLevel:SetText(""); f.maxPrice:SetText(""); f.maxPct:SetText("")
  f.below:SetText(""); f.tip:SetText("")
  for _, t in ipairs(f.toggles) do t:Refresh() end
  for _, d in ipairs(f.drops) do d:Refresh() end
end

-- Clears the search box, the dropdowns, the results and the pick (when Hand's window closes). A
-- price this tab was showing for Confirm goes too: nobody can confirm it with the window shut, and
-- it would keep the shopping list's Buy buttons greyed.
function P.Reset()
  if not f then return end
  ns.Buy.Cancel("search")
  P.ClearChoices()
  f.box:SetText("")
  ns.Browse.Stop("reset")
  ns.Browse.rows = {}
  sel, picked, batch, offset, needs = nil, nil, nil, 0, {}
  view = "results"
  f.flyout:Hide()
  setStatus("")
  P.Draw()
end

function P.Frame() return f end
function P.Selected() return sel end
function P.Status() return status end
function P.Choice() return choice end

ns.Browse.Listen(function(kind, a)
  if kind == "stopped" and a == "closed" then setStatus("") end
  if kind == "listings" and sel and a == ns.Results.KeyString(sel.key) then picked = nil end
  P.Draw()
end)
ns.Search.Listen(function(id)
  if sel and sel.commodity and (id == nil or id == sel.id) then P.Draw() end
end)
-- What the shopping list asked for goes down after every purchase of it, Hand's or the list's own,
-- so it is not bought twice: by what was bought, and never above what the list itself still has
-- left to buy (it counts the purchase before this runs: Buy.Watch). Crafted materials bought
-- finished lower their own materials' amounts the same way.
local function lowerNeeds(id, got)
  if not next(needs) then return end
  local before = sel and needs[sel.id]
  if needs[id] then needs[id] = needs[id] - got end
  local left = {}
  for _, it in ipairs(ns.Eye.ShoppingNeeds()) do left[it.id] = it.qty end
  for nid, n in pairs(needs) do
    n = math.min(n, left[nid] or 0)
    needs[nid] = n > 0 and n or nil
  end
  if f and before and not batch and needs[sel.id] ~= before then
    f.qty:SetText(needs[sel.id] and tostring(needs[sel.id]) or "")
  end
end

ns.Buy.Watch(function(kind, id, info, o)
  if kind == "bought" and o then lowerNeeds(o.id, o.qty or 1) end
  if not (o and o.from) then return end -- this tab's own: onUpdate below
  if kind ~= "quoting" and kind ~= "quoted" and kind ~= "buying" and status == LIST_BUSY then setStatus("") end
  P.Draw()
end)
ns.Buy.onUpdate = function(kind, id, info)
  if kind == "bought" then
    -- (what the shopping list asked for is lowered in the watcher above, before this)
    if batch and batch.id == id and info and info.kind == "item" then
      batch.left = batch.left - 1
      if batch.left > 0 then
        setStatus("|cff55ff55Bought " .. (batch.want - batch.left) .. " of " .. batch.want .. "|r: click Buy next for another")
      else
        setStatus("|cff55ff55Bought all " .. batch.want .. ": they come by mail|r")
        batch = nil
      end
    else
      setStatus("|cff55ff55Bought " .. ((info and info.qty) or 1) .. ": it comes by mail|r")
    end
    if sel and sel.id == id then
      if sel.commodity then ns.Search.Queue({ id }, true)
      else ns.Browse.listings[ns.Results.KeyString(sel.key)] = nil; picked = nil; ns.Browse.LoadItem(sel.key) end
    end
  elseif kind == "failed" then setStatus("|cffff5555" .. tostring(info) .. "|r"); batch = nil
  elseif kind == "cancelled" then
    setStatus("")
    if batch and batch.left == batch.want then batch = nil end -- backed out before buying any
  end
  P.Draw()
end

ns.Window.Add("search", "Search & Buy", build, function() P.Draw() end, function() P.Reset() end)

return P
