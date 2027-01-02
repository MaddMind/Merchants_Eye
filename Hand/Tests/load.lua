-- Loads every file in the .toc order against minimal WoW stubs and drives the main events, to
-- catch load-order and nil errors outside the game. It does not prove anything renders.
--   lua5.1 Hand/Tests/load.lua  (from the addon root). Loads the whole addon (MerchantsEye.toc);
-- Merchant's Eye's data comes from EyeFeed, a stand-in for ns.PublicAPI.
local handler
local Stub = {}
local function newObject(kind)
  return setmetatable({ kind = kind, shown = true, text = "", enabled = true }, Stub)
end
Stub.__index = function(o, k)
  local m = rawget(Stub, k)
  if m then return m end
  if type(k) == "string" and k:match("^%u") then return function() end end -- any other widget method
  return nil
end
function Stub.SetScript(o, name, fn) local sc = rawget(o, "scripts") or {}; rawset(o, "scripts", sc); sc[name] = fn; if name == "OnEvent" then handler = fn end end
function Stub.CreateFontString() return newObject("FontString") end
-- Animation groups (LibDBIcon's fade): every method does nothing; CreateAnimation gives another.
local AnimMT = {}
local function anim() return setmetatable({}, AnimMT) end
AnimMT.__index = function(_, k) if k == "CreateAnimation" then return anim end return function() end end
function Stub.CreateAnimationGroup() return anim() end
function Stub.CreateTexture(o) local t = newObject("Texture"); rawset(t, "parent", o); return t end
function Stub.GetParent(o) return rawget(o, "parent") end
function Stub.SetText(o, t) o.text = t end
function Stub.GetText(o) return o.text end
function Stub.Show(o) o.shown = true end
function Stub.Hide(o)
  local was = o.shown
  o.shown = false
  if was and o.scripts and o.scripts.OnHide then o.scripts.OnHide(o) end
end
function Stub.SetShown(o, v) o.shown = v and true or false end
function Stub.IsShown(o) return o.shown end
function Stub.Enable(o) o.enabled = true end
function Stub.Disable(o) o.enabled = false end
function Stub.SetScale(o, v) o.scale = v end
function Stub.GetScale(o) return o.scale or 1 end
function Stub.SetAlpha(o, v) o.alpha = v end
function Stub.GetAlpha(o) return o.alpha or 1 end
function Stub.IsVisible(o) return o.shown end
function Stub.GetScript(o, name) local sc = rawget(o, "scripts"); return sc and sc[name] end
function Stub.GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
function CreateFrame(kind, name) local f = newObject(kind); if name then _G[name] = f end; return f end

local now = 1000000
function time() return now end
function GetTime() return now end
function GetMoney() return 1000000 end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
UIParent = newObject("UIParent"); UISpecialFrames = {}; GameTooltip = newObject("GameTooltip"); Minimap = newObject("Minimap")
AuctionHouseFrame = newObject("AuctionHouseFrame")
C_AddOns = { GetAddOnMetadata = function() return "test" end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
SlashCmdList = {}
Enum = { AuctionHouseSortOrder = { Price = 0 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 } }

-- Bags: 20 Linen Cloth (2589) in two stacks, a soulbound item, and a sword that is not a commodity.
local bag = {
  ["0:1"] = { itemID = 2589, stackCount = 12, hyperlink = "[Linen Cloth]" },
  ["0:2"] = { itemID = 2589, stackCount = 8 },
  ["0:3"] = { itemID = 777, stackCount = 1, isBound = true },
  ["1:1"] = { itemID = 1200, stackCount = 1 },
}
C_Container = {
  GetContainerNumSlots = function(b) return (b == 0 and 3) or (b == 1 and 1) or 0 end,
  GetContainerItemInfo = function(b, s) return bag[b .. ":" .. s] end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
C_Item = { GetItemInfo = function(id)
  if id == 2589 then return "Linen Cloth", "[Linen Cloth]", 1, 1, 1, "Trade Goods", "Cloth", 200, "", 132889, 13 end
  if id == 1200 then return "Sword", "[Sword]", 1, 1, 1, "Weapon", "Sword", 1, "", 1, 500 end
end }

-- The auction house: other sellers at 50c (x4) and 55c (x100); 3 of ours at 52c.
local sent, posted = {}, {}
local results = {
  [2589] = { { unitPrice = 50, quantity = 4, numOwnerItems = 0 }, { unitPrice = 52, quantity = 3, numOwnerItems = 3 },
             { unitPrice = 55, quantity = 100, numOwnerItems = 0 } },
}
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return true end,
  MakeItemKey = function(id) return { itemID = id } end,
  SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
  GetNumCommoditySearchResults = function(id) return results[id] and #results[id] or 0 end,
  GetCommoditySearchResultInfo = function(id, i) return results[id][i] end,
  HasFullCommoditySearchResults = function() return true end,
  GetItemCommodityStatus = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return i and i.itemID == 1200 and 1 or 2 end,
  IsSellItemValid = function() return true end,
  CalculateCommodityDeposit = function(_, d, q) return 3 * q * d end,
  PostCommodity = function(loc, d, q, p) posted[#posted + 1] = { loc = loc, duration = d, qty = q, price = p } end,
}

-- Merchant's Eye: Linen sells 6 a day, median 60c, you paid 40c.
EyeFeed = { VERSION = 1,
  GetQuote = function(id) if id == 2589 then return { median = 60, minBuyout = 50, soldPerDay = 6 } end end,
  GetSoldPerDay = function(id) if id == 2589 then return 6 end end,
  GetCostBasis = function(id) if id == 2589 then return 40 end end,
  GetAuctionCutBps = function() return 500 end,
}

local ns = {}
local toc = io.open("MerchantsEye.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then
    assert(loadfile((line:gsub("\\", "/"))))("MerchantsEye", ns)
  end
end
local function fire(e, ...) handler(nil, e, ...) end
local ok = true
local function check(cond, msg) if not cond then ok = false; print("FAIL " .. msg) end end

-- Hand reads Eye through ns.PublicAPI; here it reads the stand-in. A function the stand-in
-- leaves out answers nil, as the real one does for an item it knows nothing about.
ns.PublicAPI = setmetatable({}, { __index = function(_, k) return EyeFeed and EyeFeed[k] or function() end end })
fire("ADDON_LOADED", "MerchantsEye")
check(ns.hand and ns.hand.settings.post.undercut == 1, "settings loaded with defaults")
check(ns.Hand and ns.Hand.SearchItems, "ns.Hand.SearchItems for Eye's shopping list")

-- Opening the AH opens the window, listing the cloth and the sword (bound item left out)
fire("AUCTION_HOUSE_SHOW")
local main = _G.MerchantsHandFrame
check(main and main.shown and ns.Window.Current() == "search", "window opens with the auction house, on Search")
check(AuctionHouseFrame.alpha == 0 and AuctionHouseFrame.scale < 0.01, "the game's AH window is hidden")
local closedBySwap = false
C_AuctionHouse.CloseAuctionHouse = function() closedBySwap = true end
check(main.gameAH.text == "Blizzard's AH" and main.gameAH.shown, "Blizzard's AH button shown")
ns.Browse.rows = { { name = "kept" } }
main.gameAH.scripts.OnClick(main.gameAH)
check(#ns.Browse.rows == 1, "swapping to the game's window keeps your search")
ns.Browse.rows = {}
check(AuctionHouseFrame.alpha == 1 and AuctionHouseFrame.scale == 1 and not main.shown, "swapped: the game's AH back, Hand hidden")
check(not closedBySwap and ns.Search.IsOpen() and ns.hand.settings.hideGameAH, "the auction house stays open, setting kept")
local back = ns.Window.BackTab()
check(back and back.text == "Merchant's Hand", "the game's window has a Merchant's Hand tab")
back.scripts.OnClick(back)
check(main.shown and AuctionHouseFrame.alpha == 0, "and it swaps back")
C_AuctionHouse.CloseAuctionHouse = nil
ns.Window.Show("post")
local f = _G.MerchantsHandPost
check(f and f.shown and not _G.MerchantsHandSearch.shown, "Post tab shown, Search hidden")
local rows = ns.PostWindow.Refresh()
check(#rows == 2 and rows[1].id == 2589 and rows[1].count == 20, "the cloth, both stacks counted, and the sword: " .. #rows)
check(rows[2].id == 1200 and rows[2].item and rows[2].uid == "i:1:1" and not rows[1].item, "the sword is its own bag-slot row")
check(rows[1].vendorSell == 13, "vendor price kept")

-- Pick it: a search goes out; results come back; suggestion fills in
ns.PostWindow.Select(rows[1])
check(sent[1] == 2589, "search sent for the picked item")
local early = ns.PostWindow.SuggestFor(rows[1])
check(early and early.early and early.price == 60, "before the search: our price (Eye's market): " .. tostring(early and early.price))
check(f.price.text == "60c" and not f.post.enabled, "price box starts at our price, Post waits for the search: " .. f.price.text)
check(f.list[1].price.text:find("60c", 1, true) or f.list[2].price.text:find("60c", 1, true), "the bag list shows our price too")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local s, res = ns.PostWindow.SuggestFor(rows[1])
check(res.ownQty == 3 and res.ownLowest == 52, "own auctions kept apart")
check(res.tiers[1].unitPrice == 50 and res.tiers[1].quantity == 4, "cheapest other seller first")
check(s.price == 50 and s.basis == "match", "matches the lowest other seller: " .. tostring(s.price))
check(s.qty == 3, "a day's sales (6) minus the 3 listed: " .. tostring(s.qty))
check(s.floor == 42, "floor from your 40c cost after the 5% cut: " .. tostring(s.floor))
-- A sword you craft (never bought), materials 20s at today's prices, vendor pays 5s: the floor is
-- the lowest price that returns 20s after the 5% cut (21s 05c: 2105 - 105 cut = 2000), not the
-- vendor's 5s 27c; "cost plus margin" (20%) prices it to return 24s (25s 26c).
do
  EyeFeed.GetCraftCost = function(id) if id == 1200 then return 2000 end end
  local c, how = ns.Eye.Cost(1200, "Sword")
  check(c == 2000 and how == "materials", "crafted item: cost from its materials: " .. tostring(c) .. " " .. tostring(how))
  check(ns.Eye.Cost(2589) == 40, "an item you bought keeps what you paid")
  ns.hand.settings.post.itemModes[1200] = "margin"
  local m = ns.PostWindow.SuggestFor(rows[2])
  check(m and m.floor == 2105 and m.price == 2526 and m.basis == "margin", "crafted: floor 21s 05c, margin price 25s 26c: "
    .. tostring(m and m.floor) .. " " .. tostring(m and m.price))
  ns.hand.settings.post.craftFloor = "vendor"
  check(ns.Eye.Cost(1200) == nil, "setting: crafted items floored at the vendor price")
  check(ns.Pricing.Floor((ns.Eye.Cost(1200)), 500, 500) == 527, "vendor floor: 5s 27c returns more than the vendor's 5s")
  check(ns.Eye.Cost(2589) == 40, "the setting leaves what you paid alone")
  ns.hand.settings.post.craftFloor = "materials"
  ns.hand.settings.post.itemModes[1200] = nil
  EyeFeed.GetCraftCost = nil
end
check(f.price.text == "50c" and f.qty.text == "3", "price and quantity filled in: " .. f.price.text .. " / " .. f.qty.text)
check(f.post.enabled, "post enabled")
check(f.sum[4].text ~= "" and f.totals.text:find("None cheaper. 4 others at your price", 1, true), "the 4 at your price are competition, not ahead: " .. f.totals.text)
do -- the duration hint only shows when it likely changes the outcome
  local was = ns.hand.settings.post.duration
  ns.hand.settings.post.duration = 1
  ns.PostWindow.UpdateTotals()
  check(f.totals.text:find("8h suits it", 1, true), "2h too short for 3 at 6/day: says 8h suits it: " .. f.totals.text)
  ns.hand.settings.post.duration = was
  ns.PostWindow.UpdateTotals()
  check(f.totals.text:find("others at your price", 1, true), "back at 8h: no hint")
end

-- Pricing modes from the dropdown, remembered per item
ns.PostWindow.SetMode("match")
check(f.price.text == "50c" and ns.hand.settings.post.itemModes[2589] == "match", "match the lowest: " .. f.price.text)
ns.PostWindow.SetMode("pct")
f.modeValue.text = "90"; f.modeValue.scripts.OnEnterPressed(f.modeValue)
check(f.price.text == "54c", "90% of the 60c market: " .. f.price.text)
ns.PostWindow.SetMode("undercut")
check(f.price.text == "49c", "back to undercut")

-- A typed price is kept across refreshes
f.price.scripts.OnTextChanged(f.price, true)
f.price.text = "2s"; f.price.scripts.OnTextChanged(f.price, true)
ns.PostWindow.Refresh()
check(f.price.text == "2s", "typed price survives a refresh")

-- Post
local okPost = ns.PostWindow.Post()
check(okPost and #posted == 1, "posted")
check(posted[1].qty == 3 and posted[1].price == 200 and posted[1].duration == 2, "post arguments")
check(posted[1].loc.bag == 0 and posted[1].loc.slot == 1, "posted from the item's bag slot")
local again, why = ns.PostWindow.Post()
check(not again and why:find("last post"), "one post at a time")
check(ns.Poster.pending.deposit == 7, "deposit from the vendor price: 13c x 3 x 20% = 7c: " .. tostring(ns.Poster.pending.deposit))
GetMoney = function() return 1000000 - 9 end -- the server took 9c
fire("AUCTION_HOUSE_AUCTION_CREATED", 1)
GetMoney = function() return 1000000 end
local chk = ns.hand.depositChecks and ns.hand.depositChecks[#ns.hand.depositChecks]
check(chk and chk.measured == 9 and chk.quoted == 7 and chk.game == 18, "what the post really took is checked against both answers")
check(ns.Poster.Remembered(2589, 200).each == 3, "and what it took is the deposit remembered for cancelling it")
check(table.concat(ns.Deposit.Report(nil), "\n"):find("took 9c (Hand worked out 7c, game said 18c)", 1, true), "/meye deposits shows it")
check(ns.db.posts and #ns.db.posts == 1 and ns.db.posts[1].each == 200 and ns.db.posts[1].qty == 3, "Hand's post is logged for Eye")
check(ns.PostWindow.Status():find("Posted 3", 1, true), "posted status: " .. ns.PostWindow.Status())
check(sent[#sent] == 2589, "re-searched after posting")

-- Unanswered post times out
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
ns.PostWindow.Post()
runTimers()
check(not ns.Poster.Busy() and ns.PostWindow.Status():find("No answer", 1, true), "unanswered post reported: " .. ns.PostWindow.Status())

-- The game warns about an unusual price: the second click confirms
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local confirmed
C_AuctionHouse.ConfirmPostCommodity = function(loc, d, q, p) confirmed = { qty = q, price = p } end
local w1, w2 = ns.PostWindow.Post()
check(w1, "post before the warning: " .. tostring(w2))
fire("AUCTION_HOUSE_POST_WARNING")
check(f.post.text == "Confirm" and ns.Poster.Warned(), "warning turns Post into Confirm")
runTimers() -- the player reads the warning longer than the answer wait
check(ns.Poster.Warned() and ns.Poster.Busy() and f.post.text == "Confirm", "a post waiting on the warning's Confirm is not given up")
ns.PostWindow.Post()
check(confirmed and confirmed.price == 49 and confirmed.qty == 3, "Confirm sends the same post")
fire("AUCTION_HOUSE_AUCTION_CREATED", 2)
check(f.post.text:find("^Post") and not ns.Poster.Busy(), "back to Post after it went through: " .. f.post.text)

-- A price changed after the warning is not confirmed at the old price: the warned post is given
-- up and the click posts what the box says.
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
confirmed = nil
local nPosted = #posted
ns.PostWindow.Post()
fire("AUCTION_HOUSE_POST_WARNING")
check(ns.Poster.Warned() and f.post.text == "Confirm", "warned again")
f.price.text = "5s"; f.price.scripts.OnTextChanged(f.price, true)
check(not ns.Poster.Warned() and not f.post.text:find("Confirm", 1, true), "editing the price gives up the warned post: " .. f.post.text)
ns.PostWindow.Post()
check(confirmed == nil, "the old price is not confirmed")
check(#posted == nPosted + 2 and posted[#posted].price == 500, "the click posts the edited price: " .. tostring(posted[#posted].price))
fire("AUCTION_HOUSE_AUCTION_CREATED", 3)

-- Refusals
f.qty.text = "50"
local okBig, whyBig = ns.PostWindow.Post()
check(not okBig and whyBig:find("only have"), "cannot post more than you have")

-- No price data from Eye's side: live listings only, pace unknown -> everything
local eye = EyeFeed; EyeFeed = nil
fire("AUCTION_HOUSE_SHOW"); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local s2 = ns.PostWindow.SuggestFor(rows[1])
check(s2.price == 49 and s2.qty == 20 and s2.floor == 14, "works without Eye's data: " .. tostring(s2.qty) .. " " .. tostring(s2.floor))
EyeFeed = eye

-- Slash commands
SlashCmdList.MERCHANTSHAND("undercut 1s")
check(ns.hand.settings.post.undercut == 100, "undercut setting")
SlashCmdList.MERCHANTSHAND("duration 48")
check(ns.hand.settings.post.duration == 3, "duration setting")
SlashCmdList.MERCHANTSHAND("status")

-- Dropdown menus close on an outside click and when the window closes
do
  ns.Window.Show("search")
  ns.SearchPanel.ToggleFilters(true)
  local drop = _G.MerchantsHandSearch.statDrop
  drop.scripts.OnClick(drop)
  local menu, catcher = _G.MerchantsHandMenu, _G.MerchantsHandMenuCatcher
  check(menu.shown and catcher.shown, "stats menu opens")
  menu.rows[1].scripts.OnClick()
  check(menu.shown and ns.SearchPanel.Choice().stats[1] == "Agility", "ticking a stat keeps the menu open")
  menu.rows[1].scripts.OnClick()
  check(#ns.SearchPanel.Choice().stats == 0 and ns.SearchPanel.Choice().notStats[1] == "Agility", "second click leaves the stat out")
  check(tostring(menu.rows[1].text.text or menu.rows[1].text:GetText()):find("ff5555", 1, true) ~= nil, "left-out stat marked red")
  menu.rows[1].scripts.OnClick()
  check(#ns.SearchPanel.Choice().notStats == 0, "third click clears it")
  menu.rows[1].scripts.OnClick()
  catcher.scripts.OnClick()
  check(not menu.shown and not catcher.shown, "a click outside closes it")
  drop.scripts.OnClick(drop)
  ns.Window.Show("post")
  check(not menu.shown, "changing tab closes it")
  drop.scripts.OnClick(drop)
  drop.shown = false
  menu.scripts.OnUpdate(menu)
  check(not menu.shown, "closes once its dropdown is off screen")
  drop.shown = true
  ns.SearchPanel.Reset()
end

-- Search tab: two exact searches merged into one table, a stat filter read from tooltips
local browseSent = {}
local browseFor = {
  ["linen cloth"] = { { itemKey = { itemID = 2589 }, totalQuantity = 104, minPrice = 50 } },
  ["sword"] = { { itemKey = { itemID = 1200 }, totalQuantity = 1, minPrice = 900 },
                { itemKey = { itemID = 1200, itemSuffix = 7 }, totalQuantity = 1, minPrice = 1500 } },
}
local current
Enum.AuctionHouseFilter = { PoorQuality = 1, CommonQuality = 2, UncommonQuality = 3, RareQuality = 4, EpicQuality = 5, LegendaryQuality = 6, ArtifactQuality = 7, ExactMatch = 9, UsableOnly = 10 }
C_AuctionHouse.SendBrowseQuery = function(q) browseSent[#browseSent + 1] = q; current = browseFor[q.searchString:lower()] or {} end
C_AuctionHouse.GetBrowseResults = function() return current end
C_AuctionHouse.HasFullBrowseResults = function() return true end
C_AuctionHouse.GetItemKeyInfo = function(k) return { itemName = k.itemID == 2589 and "Linen Cloth" or "Sword", quality = k.itemID == 2589 and 1 or 2, isCommodity = k.itemID == 2589 } end
C_TooltipInfo = { GetHyperlink = function(link)
  if link == "item:1200::::::7" then return { lines = { { leftText = "Sword of the Monkey" }, { leftText = "+5 Agility" } } } end
  return { lines = { { leftText = "Sword" }, { leftText = "+3 Stamina" } } }
end }
fire("AUCTION_HOUSE_SHOW")
ns.Window.Show("search")
local sp = _G.MerchantsHandSearch
check(sp and sp.shown, "Search tab shown")
check(ns.SearchPanel.Run("linen cloth/exact; sword"), "search runs")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(#browseSent == 2 and browseSent[1].searchString == "linen cloth", "two searches sent one after the other")
local hasExact = false
for _, x in ipairs(browseSent[1].filters) do if x == 9 then hasExact = true end end
check(hasExact and #browseSent[1].filters == 8, "exact plus every quality: " .. #browseSent[1].filters)
check(#ns.Browse.rows == 3 and not ns.Browse.running, "results merged: " .. #ns.Browse.rows)
check(ns.Browse.rows[1].name == "Linen Cloth" and ns.Browse.rows[1].pct == 83, "cheapest first, 50c is 83% of 60c")
check(ns.SearchPanel.Status() == "" and #ns.hand.searches.recent == 1, "search kept in recent")
browseSent = {}
ns.SearchPanel.Choice().stats = { "Agility" }
ns.SearchPanel.Run("sword")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(#ns.Browse.rows == 1 and ns.Browse.rows[1].price == 1500, "only the Agility sword: " .. #ns.Browse.rows)
check(browseSent[1].filters and browseSent[1].itemClassFilters, "query built")
ns.SearchPanel.Reset()
check(#ns.SearchPanel.Choice().stats == 0, "reset clears the dropdowns")
local bad = ns.SearchPanel.Run("sword/shiny")
check(not bad and ns.SearchPanel.Status():find("shiny", 1, true), "bad filter reported")

-- Category tree, Filter side panel, Tab between the level boxes
do
  local sp2 = _G.MerchantsHandSearch
  local function treeRow(label)
    for _, b in ipairs(sp2.tree) do if b.node and b.node.label == label and b.shown then return b end end
  end
  treeRow("Armor").scripts.OnClick(treeRow("Armor"))
  check(ns.SearchPanel.Choice().class == 4 and treeRow("Cloth"), "Armor picked and opened")
  treeRow("Cloth").scripts.OnClick(treeRow("Cloth"))
  check(ns.SearchPanel.Choice().sub == "cloth" and treeRow("Chest"), "Cloth opens to its slots")
  treeRow("Chest").scripts.OnClick(treeRow("Chest"))
  check(ns.SearchPanel.Choice().slot == "chest" and ns.SearchPanel.CategoryText() == "Armor > Cloth > Chest", "category path: " .. ns.SearchPanel.CategoryText())
  check(treeRow("Relic") and treeRow("Miscellaneous"), "Relic and Miscellaneous under Armor")
  ns.SearchPanel.ToggleFilters(true)
  check(sp2.flyout.shown, "Filter opens the side panel")
  sp2.checks[2].SetChecked = function(self, v) self.checked = v end
  sp2.checks[2].GetChecked = function(self) return false end
  sp2.checks[2].scripts.OnClick(sp2.checks[2]) -- untick Poor
  check(#ns.SearchPanel.QualityList() == 5 and ns.SearchPanel.FilterCount() == 1, "rarity unticked counts as a filter")
  check(sp2.filterBtn.text:find("Filter (1)", 1, true), "Filter button shows the count: " .. sp2.filterBtn.text)
  browseSent = {}
  ns.SearchPanel.Run("")
  local icf = browseSent[1] and browseSent[1].itemClassFilters
  check(icf and #icf == 2 and icf[1].subClassID == 1 and icf[1].inventoryType == 5, "cloth chest sent as class filters")
  check(#browseSent[1].filters == 5, "five rarities sent: " .. #browseSent[1].filters)
  fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  local focused
  sp2.maxLevel.SetFocus = function() focused = "max" end
  sp2.minLevel.scripts.OnTabPressed(sp2.minLevel)
  check(focused == "max", "Tab goes from the first level box to the second")
  sp2.tip:SetText("unique"); sp2.below:SetText("50s")
  sp2.match.scripts.OnClick(sp2.match)
  check(ns.SearchPanel.Choice().any and sp2.match.text == "Any", "Match toggles to Any")
  check(ns.SearchPanel.FilterCount() == 3, "conditions count as filters: " .. ns.SearchPanel.FilterCount())
  local words = ns.SearchPanel.Words()
  check(words:find("Cloth Chest items", 1, true) and words:find('tooltip says "unique"', 1, true) and words:find(" or ", 1, true), "in words: " .. words)
  check(ns.SearchPanel.FullText():find("tooltip unique", 1, true) and ns.SearchPanel.FullText():find("/any", 1, true), "full text has conditions: " .. ns.SearchPanel.FullText())
  ns.SearchPanel.Draw()
  check(sp2.words.text == words, "In words shown in the panel")
  ns.SearchPanel.ClearFilters()
  check(ns.SearchPanel.FilterCount() == 0 and ns.SearchPanel.Choice().sub == "cloth", "Reset filters keeps the category")
  check(not ns.SearchPanel.Choice().any and sp2.tip:GetText() == "", "Reset filters clears conditions")
  ns.SearchPanel.Reset()
  check(not sp2.flyout.shown and ns.SearchPanel.Choice().class == nil, "Clear all closes the panel and the category")
end

-- Favorites keep the dropdowns; closing the window forgets the search
ns.SearchPanel.Choice().class = 4
ns.SearchPanel.Choice().stats = { "Agility" }
_G.MerchantsHandSearch.box.text = "boots"
ns.SearchPanel.SaveCurrent()
check(ns.hand.searches.saved[1] == "boots/armor/+agility", "favorite saved with its filters: " .. tostring(ns.hand.searches.saved[1]))
main.scripts.OnHide(main)
check(_G.MerchantsHandSearch.box.text == "" and ns.SearchPanel.Choice().class == nil and #ns.Browse.rows == 0, "closing forgets the search")
check(ns.hand.searches.saved[1] == "boots/armor/+agility", "but keeps favorites")
fire("AUCTION_HOUSE_SHOW")
ns.Window.Show("search")

-- Buying a non-commodity: pick an auction, Buy arms it, Confirm buys it out
ns.SearchPanel.Run("sword")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
local itemResults = { { auctionID = 77, quantity = 1, buyoutAmount = 900 }, { auctionID = 78, quantity = 1, buyoutAmount = 950, containsOwnerItem = true } }
C_AuctionHouse.GetNumItemSearchResults = function() return #itemResults end
C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return itemResults[i] end
local bid
C_AuctionHouse.PlaceBid = function(id, amount) bid = { id, amount } end
local swordRow
for _, r in ipairs(ns.Browse.rows) do if not r.key.itemSuffix then swordRow = r end end
ns.SearchPanel.Select(swordRow)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
local lst = ns.Browse.listings[ns.Results.KeyString(swordRow.key)]
check(lst and #lst == 1 and lst[1].auctionID == 77, "own auctions left out of the buy list")
check(ns.SearchPanel.Buy() and ns.Buy.Phase() == "quoted" and not bid, "first click only arms")
check(ns.SearchPanel.Buy() and bid and bid[1] == 77 and bid[2] == 900, "Confirm buys out at the shown price")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 77)
check(not ns.Buy.Busy() and ns.SearchPanel.Status():find("Bought", 1, true), "bought: " .. ns.SearchPanel.Status())

-- Buying several of an item: cheapest auction first, then one click each for the next cheapest
itemResults = { { auctionID = 81, quantity = 2, buyoutAmount = 2175 }, { auctionID = 80, quantity = 2, buyoutAmount = 1925 } }
ns.SearchPanel.Select(swordRow)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
sp.qty.text = "3"
local wb = ns.SearchPanel.Estimate()
check(wb and wb.total == 2 * 1925 + 2175, "estimate walks the cheapest auctions: " .. tostring(wb and wb.total))
bid = nil
check(ns.SearchPanel.Buy() and ns.Buy.Phase() == "quoted" and not bid, "first click arms the batch")
check(ns.SearchPanel.Status():find("Confirm to buy 3, cheapest first", 1, true), "the batch's Confirm says what it does: " .. ns.SearchPanel.Status())
check(ns.SearchPanel.Buy() and bid and bid[1] == 80 and bid[2] == 1925, "confirm buys the cheapest first: " .. tostring(bid and bid[1]))
itemResults = { { auctionID = 81, quantity = 2, buyoutAmount = 2175 }, { auctionID = 80, quantity = 1, buyoutAmount = 1925 } }
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 80)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
check(sp.buy.text:find("^Buy next"), "then offers the next: " .. tostring(sp.buy.text))
bid = nil
check(ns.SearchPanel.Buy() and bid and bid[1] == 80, "next click buys the cheapest left at once")
itemResults = { { auctionID = 81, quantity = 2, buyoutAmount = 2175 } }
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 80)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
bid = nil
check(ns.SearchPanel.Buy() and bid and bid[1] == 81 and bid[2] == 2175, "then the next price up")
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 81)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
check(ns.SearchPanel.Status():find("Bought all 3", 1, true) and sp.buy.text == "Buy", "batch ends after 3: " .. ns.SearchPanel.Status())
-- A max price stops a batch when the next auction is above it
itemResults = { { auctionID = 90, quantity = 1, buyoutAmount = 1925 }, { auctionID = 91, quantity = 1, buyoutAmount = 3000 } }
ns.SearchPanel.Select(swordRow)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
sp.qty.text = "2"
ns.SearchPanel.SetMax(swordRow.id, 2000)
check(not ns.SearchPanel.Buy() or ns.Buy.Phase() == "quoted", "first buy is under the max")
ns.SearchPanel.SetMax(swordRow.id, nil)
ns.Buy.Cancel()
check(ns.SearchPanel.Buy() and ns.Buy.Phase() == "quoted", "batch of 2 armed")
bid = nil
check(ns.SearchPanel.Buy() and bid and bid[1] == 90, "first bought")
itemResults = { { auctionID = 91, quantity = 1, buyoutAmount = 3000 } }
fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 90)
fire("ITEM_SEARCH_RESULTS_UPDATED", swordRow.key)
ns.SearchPanel.SetMax(swordRow.id, 2000)
bid = nil
check(not ns.SearchPanel.Buy() and not bid, "a max under the next price stops the batch")
check(ns.SearchPanel.Status():find("above your max", 1, true), "and says why: " .. ns.SearchPanel.Status())
ns.SearchPanel.SetMax(swordRow.id, nil)

-- Buying a commodity: quantity walk, quote, confirm
local started, confirmed2
C_AuctionHouse.StartCommoditiesPurchase = function(id, q) started = { id, q } end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, q) confirmed2 = { id, q } end
C_AuctionHouse.GetQuoteDurationRemaining = function() return nil end
ns.SearchPanel.Run("linen cloth")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
ns.Search.Forget(2589)
ns.SearchPanel.Select(ns.Browse.rows[1])
check(sp.detail.cost.text == "Loading listings...", "waits for the listings: " .. sp.detail.cost.text)
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
check(sp.detail.cost.text:find("^Cheapest first"), "and redraws when they come in: " .. sp.detail.cost.text)
check(sp.detail.sum.rows[3].label.text == "You pay" and sp.detail.sum.rows[3].value.text ~= "", "the money lines lead with You pay")
check(sp.detail.ladder[1]:IsShown() and sp.detail.ladder[1].upTo ~= nil, "the listing ladder is filled")
-- clicking a ladder row buys everything down to it
local deep = sp.detail.ladder[2]
deep.scripts.OnClick(deep)
check(sp.qty.text == tostring(deep.upTo), "a ladder row sets how many to buy: " .. tostring(sp.qty.text))
sp.qty.text = "6"
local w = ns.SearchPanel.Estimate()
check(w and w.total == 4 * 50 + 2 * 55, "walks the listings for 6: " .. tostring(w and w.total))
-- A max price each: only listings at or under it count, and Buy takes what's there
ns.SearchPanel.SetMax(2589, 50)
w = ns.SearchPanel.Estimate()
check(w and w.got == 4 and w.capped and not w.enough, "max 50c leaves 4 of 6: " .. tostring(w and w.got))
ns.SearchPanel.Draw()
check(sp.detail.cost.text:find("at or under your max", 1, true), "says so: " .. sp.detail.cost.text)
started = nil
check(ns.SearchPanel.Buy() and started and started[2] == 4, "Buy asks for the 4 under the max")
ns.Buy.Cancel()
ns.SearchPanel.SetMax(2589, nil)
started = nil
check(ns.SearchPanel.Buy() and started and started[2] == 6, "Buy asks for a quote")
fire("COMMODITY_PRICE_UPDATED", 52, 312)
check(ns.Buy.Phase() == "quoted" and sp.buy.text == "Confirm", "quote shown, Confirm offered")
check(ns.SearchPanel.Buy() and confirmed2 and confirmed2[2] == 6, "Confirm pays")
fire("COMMODITY_PURCHASE_SUCCEEDED")
check(not ns.Buy.Busy(), "purchase done")

-- Merchant's Eye's shopping list sends its materials
browseSent = {}
ns.SearchPanel.Choice().class = 2
local okItems = ns.Hand.SearchItems({ { id = 2589, qty = 12 }, { id = 1200, qty = 1 }, { id = 999999, qty = 3 } })
check(okItems and #browseSent == 1 and browseSent[1].searchString == "Linen Cloth", "list search sends exact names")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(ns.SearchPanel.Choice().class == nil, "list search clears the dropdowns")
check(ns.SearchPanel.Need(2589) == 12 and ns.SearchPanel.Status():find("not loaded", 1, true), "needs kept, unknown item reported")
for _, r in ipairs(ns.Browse.rows) do if r.id == 2589 then ns.SearchPanel.Select(r) end end
check(sp.qty.text == "12", "quantity filled in from the list: " .. sp.qty.text)

-- The Shopping list button: what Eye's list window says is left to buy (Eye takes off what you
-- own), nothing more is taken off here
browseSent = {}
EyeFeed.GetShoppingList = function() return { { rows = { { id = 2589, need = 25 } } } } end
EyeFeed.GetShoppingNeeds = function() return { { id = 2589, qty = 10 }, { id = 1200, qty = 0 } } end
GetItemCount = function(id) return id == 2589 and 20 or 0 end
check(ns.SearchPanel.RunShoppingList() and #browseSent == 1 and ns.SearchPanel.Need(2589) == 10, "searches what's left to buy: " .. tostring(ns.SearchPanel.Need(2589)))
EyeFeed.GetShoppingNeeds = function() return {} end
check(not ns.SearchPanel.RunShoppingList() and ns.SearchPanel.Status():find("everything", 1, true), "nothing left to buy")
EyeFeed.GetShoppingList = function() return {} end
check(not ns.SearchPanel.RunShoppingList() and ns.SearchPanel.Status():find("empty", 1, true), "empty list")
GetItemCount = nil
EyeFeed.GetShoppingList, EyeFeed.GetShoppingNeeds = nil, nil

-- Closing the AH closes the window and stops searches
fire("AUCTION_HOUSE_CLOSED")
check(not main.shown and not ns.Search.IsOpen(), "closes with the auction house")
check(AuctionHouseFrame.alpha == 1 and AuctionHouseFrame.scale == 1, "the game's window is put back")

-- Closing Hand while the game's window is hidden closes the auction house
local closedAH = false
C_AuctionHouse.CloseAuctionHouse = function() closedAH = true end
fire("AUCTION_HOUSE_SHOW")
main.scripts.OnHide(main)
check(closedAH and AuctionHouseFrame.alpha == 1, "closing Hand closes the auction house")
fire("AUCTION_HOUSE_CLOSED")

-- auxForever loaded: the game's window is left alone
aux_frame = newObject("aux"); aux_frame.shown = false
fire("AUCTION_HOUSE_SHOW")
check(AuctionHouseFrame.alpha == 1, "not hidden while auxForever is loaded")
fire("AUCTION_HOUSE_CLOSED")
aux_frame = nil
check(ns.Search.Queue({ 2589 }) == 0, "no searches while closed")
-- One queue for the shopping list and Hand: an item both ask for is searched once
fire("AUCTION_HOUSE_SHOW")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) -- whatever was waiting
local before = #sent
check(ns.Search.Queue({ 2589, 4306 }) == 2, "Hand queues two")
check(ns.LiveAH.Check({ { id = 2589, qty = 5 }, { id = 4306, qty = 2 } }) == 0, "the list's check adds nothing already queued")
check(#sent == before + 1 and sent[#sent] == 2589, "one search at a time")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
check(ns.Search.results[2589] and ns.LiveAH.results[2589] and ns.LiveAH.results[2589].need == 5, "one answer feeds both")
check(#sent == before + 2 and sent[#sent] == 4306, "then the next")
fire("AUCTION_HOUSE_CLOSED")
ns.LiveAH.ClearWants()


-- My Auctions: 3 Linen at 52c each (others sell at 50c), a Sword at 1000 (others at 900), one sold
local owned = {
  { auctionID = 501, itemKey = { itemID = 2589 }, quantity = 3, buyoutAmount = 52, status = 0, timeLeftSeconds = 7500 },
  { auctionID = 502, itemKey = { itemID = 1200 }, quantity = 1, buyoutAmount = 1000, status = 0, timeLeft = 3, itemLink = "[Sword]" },
  { auctionID = 503, itemKey = { itemID = 2589 }, quantity = 1, buyoutAmount = 60, status = 1 },
}
local ownedAsked, cancelled = 0, nil
C_AuctionHouse.QueryOwnedAuctions = function() ownedAsked = ownedAsked + 1 end
C_AuctionHouse.GetNumOwnedAuctions = function() return #owned end
C_AuctionHouse.GetOwnedAuctionInfo = function(i) return owned[i] end
C_AuctionHouse.CanCancelAuction = function() return true end
C_AuctionHouse.GetCancelCost = function() return 25 end
C_AuctionHouse.CancelAuction = function(id) cancelled = id end
itemResults = { { auctionID = 77, quantity = 1, buyoutAmount = 900 } }
timers = {}
chat = {}
fire("AUCTION_HOUSE_SHOW")
runTimers()
check(ownedAsked == 1, "your auctions are asked for when the AH opens")
fire("OWNED_AUCTIONS_UPDATED")
check(#ns.Owned.rows == 3 and ns.Owned.Checking(), "auctions read and being checked")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1200 })
local byID = {}
for _, r in ipairs(ns.Owned.rows) do byID[r.auctionID] = r end
check(byID[501].status.state == "undercut" and byID[501].status.by == 2, "linen undercut by 2c")
check(byID[502].status.state == "undercut" and byID[502].status.by == 100, "sword undercut by 1s")
check(byID[503].sold and not byID[503].status, "sold one left out")
local said = false
for _, m in ipairs(chat) do if m:find("2 of your 2 auctions are undercut", 1, true) then said = true end end
check(said, "chat says what is undercut: " .. tostring(chat[#chat]))
-- Results that come back after the report stopped waiting still update the statuses
ns.Owned.Refresh(true, true)
fire("OWNED_AUCTIONS_UPDATED")
runTimers(); runTimers()
local late = {}
for _, r in ipairs(ns.Owned.rows) do late[r.auctionID] = r end
check(not ns.Owned.Checking() and late[501].status.state ~= "undercut", "waiting gave up before the results came: " .. tostring(late[501].status.state))
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1200 })
check(late[501].status.state == "undercut" and late[502].status.state == "undercut", "late results still mark them undercut")
byID = late
ns.Window.Show("auctions")
local ap = ns.AuctionsPanel.Frame()
check(ap.shown and ap.rows[1].row and ap.rows[1].state.text:find("Undercut", 1, true), "tab lists undercut first")
check(ap.summary.text:find("2 up, 1 sold", 1, true), "summary: " .. tostring(ap.summary.text))
check(ap.rows[1].time.text ~= "", "time left shown")
ns.AuctionsPanel.SetFilter("SWO")
local fr = ns.AuctionsPanel.Rows()
check(#fr == 1 and fr[1].auctionID == 502 and ap.rows[1].row.auctionID == 502 and not ap.rows[2].row, "search narrows the list by name, any case")
ns.AuctionsPanel.SetFilter("zzz")
check(ap.empty.text:find("Nothing matches", 1, true), "says when nothing matches: " .. ap.empty.text)
ns.AuctionsPanel.SetFilter("")
ns.AuctionsPanel.Show("sold")
fr = ns.AuctionsPanel.Rows()
check(#fr == 1 and fr[1].auctionID == 503 and ap.shows.sold.text == "Sold (1)" and ap.shows.sold.selected, "Sold tab shows sold ones: " .. ap.shows.sold.text)
ns.AuctionsPanel.Show("undercut")
check(#ns.AuctionsPanel.Rows() == 2 and ap.shows.undercut.text == "Undercut (2)", "Undercut tab")
ns.AuctionsPanel.Show("all")
ns.AuctionsPanel.SortBy("each")
check(ns.AuctionsPanel.Rows()[1].unit == 52 and ap.heads.each.text.text:find("^Each"), "sort by price each")
ns.AuctionsPanel.SortBy("each")
check(ns.AuctionsPanel.Rows()[1].unit == 1000, "click again for highest first")
ns.AuctionsPanel.SortBy("status")
-- At your price: others listing at 52c now (6), against 2 when Hand posted yours: 4 newer sell first
do
  local saved = results[2589]
  results[2589] = { { unitPrice = 52, quantity = 9, numOwnerItems = 3 } }
  ns.Search.Queue({ 2589 }, true); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  ns.Poster.Remember({ id = 2589, unitPrice = 52, qty = 3, others = 2 })
  ns.Owned.Restatus()
  local r = byID[501]
  check(r.status.state == "tied" and r.below.units == 0 and r.below.same == 6 and r.below.newer == 4,
    "6 at your price, 4 posted after yours: " .. tostring(r.below.same) .. " " .. tostring(r.below.newer))
  check(ns.AuctionsPanel.SameText(r):find("4+ newer", 1, true), "At your price line: " .. ns.AuctionsPanel.SameText(r))
  check(ns.AuctionsPanel.StatusText(r):find("Tied: 4 newer sell first", 1, true), "tied status says newer ones sell first")
  local AP = ns.AuctionsPanel
  check(AP.AheadText({ below = { units = 0, same = 0 } }):find("none ahead", 1, true), "Sells through in: nothing ahead says so")
  check(AP.AheadText({ below = { units = 0, same = 6 } }):find("none cheaper", 1, true), "Sells through in: at your price, age unknown")
  check(AP.AheadText({}):find("--", 1, true) and AP.AheadText({ sold = true }) == "", "Sells through in: unchecked --, sold blank")
  check(AP.AheadText({ below = { units = 5, same = 0, perDay = 10, days = 0.5 } }):find("under a day", 1, true), "Sells through in: days")
  check(ns.Poster.RememberedFor(2589) == nil or ns.Poster.RememberedFor(2589).each, "a record without a deposit is not used as one")
  results[2589] = saved
  ns.Search.Queue({ 2589 }, true); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  ns.Owned.Restatus()
end
-- Repost threshold: undercuts smaller than it are shown but not counted
ns.hand.settings.watch.minPct = 5
ns.Owned.Restatus()
check(byID[501].status.state == "slight" and byID[502].status.state == "undercut", "2c on 52c is under 5%, 1s on 10s isn't")
check(#ns.Owned.Undercut() == 1 and ns.Owned.Undercut()[1].auctionID == 502, "Cancel next undercut skips the small one")
check(ns.AuctionsPanel.StatusText(byID[501]):find("small", 1, true), "shown as a small undercut")
ns.hand.settings.watch.minPct, ns.hand.settings.watch.minBy = 0, 200
ns.Owned.Restatus()
check(byID[501].status.state == "slight" and byID[502].status.state == "slight", "an amount works too")
ns.hand.settings.watch.minBy = 0
ns.Owned.Restatus()
check(byID[501].status.state == "undercut", "threshold off: back to undercut")
-- Undercut under your floor (what you paid, else the vendor price): a repost can't beat them
byID[501].floor = 51
ns.Owned.Restatus()
check(byID[501].status.state == "floor" and #ns.Owned.Undercut() == 1, "under your floor: shown, but not offered to cancel")
check(ns.AuctionsPanel.StatusText(byID[501]):find("floor", 1, true), "says under your floor")
check((select(2, ns.AuctionsPanel.LoseText(byID[501])) or ""):find("would not beat them", 1, true), "cancelling says a repost would not beat them")
check(ns.Reposts.PriceFor(byID[501], 50) == 51, "a repost is never priced under your floor")
byID[501].floor = false
ns.Owned.Restatus()
check(byID[501].status.state == "undercut", "no floor: back to undercut")
-- Right-click an auction: Search & Buy looks up the other sellers
local rb
for _, b in ipairs(ap.rows) do if b.row and b.row.auctionID == 502 then rb = b end end
rb.scripts.OnClick(rb, "RightButton")
check(ns.Window.Current() == "search" and _G.MerchantsHandSearch.box.text == "Sword/exact", "right-click searches the sword: " .. tostring(_G.MerchantsHandSearch.box and _G.MerchantsHandSearch.box.text))
ns.Browse.Stop()
ns.Window.Show("auctions")
ns.AuctionsPanel.Select(byID[501])
check(ap.detail.values[1].text == "3" and ap.detail.values[4].text ~= "", "detail shows the picked auction")
local dep, exact = ns.Owned.DepositFor(byID[501])
check(dep == 7 and not exact, "deposit worked out from the vendor price for its time left (2h5m left = an 8h post: 13c x 3 x 20%): " .. tostring(dep))
check(ap.detail.lose.text:find("Cancel to repost loses", 1, true) and ap.detail.lose.text:find("about", 1, true), "undercut auction shows the deposit a repost loses: " .. ap.detail.lose.text)
ns.Poster.Remember({ id = 2589, unitPrice = 52, qty = 6, deposit = 72 })
dep, exact = ns.Owned.DepositFor(byID[501])
check(dep == 36 and exact, "the deposit Hand paid is used when it posted it: " .. tostring(dep))
local gdep, gexact = ns.Owned.DepositFor(byID[502])
check(gdep and gdep > 0 and not gexact, "gear posted elsewhere: worked out from its vendor price: " .. tostring(gdep))
check(ap.worth.text:find("in deposits", 1, true), "totals say what reposting the undercut ones loses: " .. ap.worth.text)
check(ns.AuctionsPanel.SellMore() and ns.Window.Current() == "post" and ns.PostWindow.Selected().id == 2589, "Sell more opens it in the Sell tab")
ns.Window.Show("auctions")
ns.AuctionsPanel.Select(byID[502])
ns.AuctionsPanel.Cancel()
check(cancelled == nil and ap.cancel.text:find("Confirm", 1, true) and ap.cancel.text:find("fee", 1, true), "Cancel asks for Confirm with the fee: " .. ap.cancel.text)
ns.AuctionsPanel.Cancel()
check(cancelled == 502, "Confirm cancels the auction")
table.remove(owned, 2)
fire("AUCTION_CANCELED", 502)
fire("OWNED_AUCTIONS_UPDATED")
check(#ns.Owned.rows == 2 and ns.AuctionsPanel.Selected() == nil, "cancelled auction gone")

-- Cancel next undercut: one click each, the most undercut first; Cancel to repost queues it for the Sell tab
local savedUndercut = ns.hand.settings.post.undercut
ns.hand.settings.post.undercut = 1
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
ns.AuctionsPanel.Draw()
check(ns.Owned.Undercut()[1] and ns.Owned.Undercut()[1].auctionID == 501, "linen still undercut")
check(ap.cancelAll.text == "Cancel next undercut" and ap.nextUC.text:find("of 1", 1, true), "the undercut count sits on the line above the buttons: " .. ap.nextUC.text)
cancelled = nil
check(ns.AuctionsPanel.CancelNext(true) and cancelled == 501, "one click cancels it, no Confirm step")
check(#ns.Owned.Undercut() == 0 and ap.cancelAll.text == "Cancel next undercut", "and it's not offered again while cancelling")
check(not ns.AuctionsPanel.CancelNext(false), "nothing left to cancel")
fire("AUCTION_CANCELED", 501)
local rp = ns.Reposts.Get(2589)
check(rp and rp.qty == 3 and rp.unit == 50, "queued to repost 3 at the lowest (match by default): " .. tostring(rp and rp.unit))
ns.hand.settings.watch.repost = "match"
check(ns.Reposts.PriceFor({ unit = 52 }, 50) == 50 and ns.Reposts.PriceFor({ unit = 52 }, false) == 52, "match setting, and own price when nobody else sells it")
ns.hand.settings.watch.repost = "undercut"
ns.Window.Show("post")
local pw = _G.MerchantsHandPost
check(pw.list[1].head.text:find("To repost", 1, true) and pw.list[2].row and pw.list[2].row.id == 2589, "the Sell tab lists it first under To repost")
local srp = ns.PostWindow.SuggestFor(pw.list[2].row)
check(srp.repost and srp.qty == 3 and srp.price == 49, "priced to repost: " .. tostring(srp.price) .. " x" .. tostring(srp.qty))
ns.PostWindow.Select(pw.list[2].row)
check(pw.why.text:find("Reposting 3 you cancelled", 1, true), "says it's a repost: " .. pw.why.text)
ns.PostWindow.Post()
fire("AUCTION_HOUSE_AUCTION_CREATED")
check(ns.Reposts.Get(2589) == nil, "posting it clears the repost")
ns.hand.settings.post.undercut = savedUndercut
ns.Window.Show("auctions")
check(ns.Window.Frame().tabs.auctions.text == "My Auctions" and ns.Window.Frame().tabs.post.text == "Sell", "tabs named")
fire("AUCTION_HOUSE_CLOSED")
check(not ns.Owned.loaded and not ns.Owned.Checking(), "forgotten on close")

-- The game's own categories replace the built-in tree once its auction house has built them
AuctionCategories = { { name = "Weapons", filters = { { classID = 2 } }, subCategories = { { name = "Daggers", filters = { { classID = 2, subClassID = 15 } } } } },
  { name = "Consumables", filters = { { classID = 0 } }, subCategories = { { name = "Potions", filters = { { classID = 0, subClassID = 1 } } } } } }
fire("AUCTION_HOUSE_SHOW")
ns.Window.Show("search")
local spg = ns.SearchPanel.Frame()
check(spg.tree[1].node and spg.tree[1].node.label == "Weapons" and spg.tree[2].node.label == "Consumables", "game categories shown")
ns.SearchPanel.PickNode(spg.tree[2].node)
ns.SearchPanel.PickNode(spg.tree[3].node)
check(ns.SearchPanel.CategoryText() == "Consumables > Potions", "game subcategory picked: " .. ns.SearchPanel.CategoryText())
browseSent = {}
ns.SearchPanel.Run("")
check(browseSent[1] and browseSent[1].itemClassFilters[1].subClassID == 1, "game subcategory searched")
check(ns.SearchPanel.FullText() == "/in consumables > potions", "saved as a path: " .. ns.SearchPanel.FullText())
fire("AUCTION_HOUSE_CLOSED")
ns.Query.UseGameCategories(nil)

-- Settings page: registered with the game's settings window, every row works
local registered, opened
local sub
Settings = { RegisterCanvasLayoutCategory = function(panel, name) return { ID = name == "Merchant's Hand" and 42 or 41, name = name, panel = panel } end,
  RegisterCanvasLayoutSubcategory = function(parent, panel, name) sub = { ID = 42, name = name, parent = parent }; return sub end,
  RegisterAddOnCategory = function(c) registered = c end, OpenToCategory = function(id) opened = id end }
fire("PLAYER_LOGIN")
check(registered and registered.name == "Merchant's Eye", "Eye's settings registered under Options > AddOns")
check(sub and sub.name == "Merchant's Hand" and sub.parent == registered, "Hand's settings are a page under Merchant's Eye")
ns.HandSettings.Open()
check(opened == 42, "Settings opens the page")
ns.HandSettings.Update()
local byLabel = {}
for _, r in ipairs(ns.HandSettings.Rows()) do byLabel[r.item.label] = r end
local db = ns.hand.settings
-- The AH cut is set on Eye's page only; Hand's old row is gone, its saved value kept.
for label in pairs(byLabel) do check(not label:find("Auction house cut", 1, true), "no AH cut row on Hand's page: " .. label) end
check(db.post.cutBps ~= nil, "the old saved AH cut value is kept")
local mode = byLabel["Price new items by"]
check(db.post.mode == "undercut", "pricing set earlier in this test: " .. tostring(db.post.mode))
mode.button.scripts.OnClick(mode.button)
check(db.post.mode == "market" and mode.button.text == "Market price", "pricing cycles: " .. tostring(db.post.mode))
local uc = byLabel["Undercut by"]
uc.edit:SetText("2s"); uc.commit(uc.edit)
check(db.post.undercut == 200, "undercut set from money text")
local pct = byLabel["Percent of market (%)"]
pct.edit:SetText("5000"); pct.commit(pct.edit)
check(db.post.pct == 1000, "numbers clamped")
local dur = byLabel["Duration"]
dur.button.scripts.OnClick(dur.button)
check(db.post.duration == 1 and dur.button.text == ns.HandConfig.DURATIONS[1], "duration cycles back to 2h")
local w = byLabel["Check my auctions when the auction house opens"]
w.check.GetChecked = function() return false end
w.check.scripts.OnClick(w.check)
check(db.watch.onOpen == false, "watch switched off")
db.window = { point = "CENTER", x = 5 }
byLabel["Window position"].button.scripts.OnClick(byLabel["Window position"].button)
check(db.window.point == nil, "position reset")
check(ns.Window.Frame().settings and ns.Window.Frame().settings.scripts.OnClick ~= nil, "Settings button on the window")

-- Real tabs: the shown panel's tab is selected, the others not
ns.Window.Show("post")
local tabs = ns.Window.Frame().tabs
check(tabs.post.selected and not tabs.search.selected and not tabs.auctions.selected, "Sell tab selected")
ns.Window.Show("search")
check(tabs.search.selected and not tabs.post.selected, "Search & Buy tab selected")
local vt = ns.SearchPanel.Frame().viewTabs
ns.SearchPanel.ShowView("favorites")
check(vt.favorites.selected and not vt.results.selected, "Favorites tab selected")
ns.SearchPanel.ShowView("results")
check(vt.results.selected and not vt.favorites.selected, "Results tab selected")

-- Rows whose item data had not loaded get their names when it arrives
ns.Browse.rows = { { id = 4242, key = { itemID = 4242 }, name = "item 4242", unnamed = true } }
local oldInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if id == 4242 then return "Late Wand", "[Late Wand]", 2, 1, 1, "Weapon", "Wand", 1, "", 7, 99 end return oldInfo(id) end
local oldKeyInfo = C_AuctionHouse.GetItemKeyInfo
C_AuctionHouse.GetItemKeyInfo = function() return nil end
fire("GET_ITEM_INFO_RECEIVED", 4242)
C_AuctionHouse.GetItemKeyInfo = oldKeyInfo
check(ns.Browse.rows[1].name == "Late Wand" and not ns.Browse.rows[1].unnamed and ns.Browse.rows[1].icon == 7, "late names filled in")
-- and when no event says so, Hand asks again each second until they come
ns.Browse.rows = { { id = 4243, key = { itemID = 4243 }, name = "item 4243", unnamed = true } }
timers = {}
local asked = 0
C_AuctionHouse.GetItemKeyInfo = function() return nil end
C_Item.RequestLoadItemDataByID = function(id) if id == 4243 then asked = asked + 1 end end
ns.Browse.RetryNames()
runTimers()
check(asked >= 1 and ns.Browse.rows[1].unnamed, "still loading: asked again")
C_Item.GetItemInfo = function(id) if id == 4243 then return "Quiet Ring", "[Quiet Ring]", 3, 1, 1, "Armor", "Ring", 1, "", 8, 50 end return oldInfo(id) end
runTimers()
check(ns.Browse.rows[1].name == "Quiet Ring" and #timers == 0, "named on a retry, then it stops")
C_Item.RequestLoadItemDataByID = nil
C_AuctionHouse.GetItemKeyInfo = oldKeyInfo
C_Item.GetItemInfo = oldInfo
check(ns.Bags.NameFromLink("|cff1eff00|Hitem:1200::|h[Sword of Things]|h|r") == "Sword of Things", "name read from a link")
C_Item.GetItemInfo = oldInfo
ns.Browse.rows = {}
check(ns.Browse.MAX_PER_SEARCH >= 3000, "wide categories read far enough")

-- A big category comes in pages: the search waits for the throttle and isn't cut off mid-way
do
  fire("AUCTION_HOUSE_SHOW")
  local pages, more, ready = {}, 0, true
  local full = false
  local function result(id) return { itemKey = { itemID = id }, totalQuantity = 1, minPrice = id } end
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
  C_AuctionHouse.SendBrowseQuery = function() pages = { result(1200) } end
  C_AuctionHouse.GetBrowseResults = function() return pages end
  C_AuctionHouse.HasFullBrowseResults = function() return full end
  C_AuctionHouse.RequestMoreBrowseResults = function() more = more + 1 end
  timers = {}
  ns.Browse.Run(ns.Query.Parse("/weapon"))
  ready = false
  fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  check(more == 0 and ns.Browse.running, "waits for the throttle before the next page")
  ready = true
  fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  check(more == 1, "asks for the next page when ready")
  local stale = timers; timers = {}
  pages[#pages + 1] = result(1201)
  fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
  for _, fn in ipairs(stale) do fn() end
  check(ns.Browse.running, "an earlier page's timer doesn't end the search")
  full = true
  pages[#pages + 1] = result(1202)
  fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
  check(not ns.Browse.running and #ns.Browse.rows == 3, "all pages read: " .. #ns.Browse.rows)
  C_AuctionHouse.HasFullBrowseResults = function() return true end
  fire("AUCTION_HOUSE_CLOSED")
  ns.Browse.rows = {}
end

-- Right-clicking a bag item while Hand stands in for the game's window: it goes to Hand's Sell tab
do
  local hooks = {}
  function hooksecurefunc(obj, name, fn) hooks[#hooks + 1] = { obj = obj, name = name, fn = fn } end
  AuctionHouseFrame.SetPostItem = function() end
  AuctionHouseFrame.CommoditiesSellFrame = { SetItem = function() end }
  AuctionHouseFrame.ItemSellFrame = { SetItem = function() end }
  C_Item.GetItemID = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return i and i.itemID end
  fire("AUCTION_HOUSE_SHOW")
  check(#hooks == 3, "the game's sell frames are hooked: " .. #hooks)
  ns.Window.Show("search")
  local function rightClick(b, s)
    local loc = ItemLocation:CreateFromBagAndSlot(b, s)
    for _, h in ipairs(hooks) do if h.name == "SetPostItem" then h.fn(AuctionHouseFrame, loc) end end
  end
  local linenAt
  for k, v in pairs(bag) do if v.itemID == 2589 and not v.isBound then linenAt = k end end
  local b, s = linenAt:match("(%d+):(%d+)")
  rightClick(tonumber(b), tonumber(s))
  check(ns.Window.Current() == "post" and ns.PostWindow.Selected() and ns.PostWindow.Selected().id == 2589, "linen picked in the Sell tab")
  local swordAt
  for k, v in pairs(bag) do if v.itemID == 1200 then swordAt = k end end
  now = now + 1
  b, s = swordAt:match("(%d+):(%d+)")
  rightClick(tonumber(b), tonumber(s))
  check(AuctionHouseFrame.alpha == 0 and ns.PostWindow.Selected().uid == "i:" .. b .. ":" .. s, "gear is picked in the Sell tab too")
  bag["0:3"].isBound = true
  now = now + 1
  rightClick(0, 3)
  check(AuctionHouseFrame.alpha == 1, "something Hand can't post swaps to the game's window")
  ns.Window.Show("search")
  hooksecurefunc = nil
  fire("AUCTION_HOUSE_CLOSED")
end

-- Sell tab layout: quantity buttons, durations, listings table, totals
do
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("post")
  local pf = _G.MerchantsHandPost
  local r = ns.PostWindow.Refresh()
  ns.PostWindow.Select(r[1])
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  pf.max.scripts.OnClick(pf.max)
  check(pf.qty.text == "20", "Max puts everything up: " .. pf.qty.text)
  pf.minus.scripts.OnClick(pf.minus)
  check(pf.qty.text == "19", "minus one")
  check(pf.post.text == "Post 19 items", "Post says how many: " .. pf.post.text)
  check(pf.listings[1].cells[2].text ~= "" and pf.listings[1].unit == 50, "cheapest listing first")
  local mine = false
  for _, b in ipairs(pf.listings) do if b.cells[4].text:find("yours", 1, true) then mine = true end end
  check(mine, "your own listing marked")
  pf.listings[1].scripts.OnClick(pf.listings[1])
  check(pf.price.text == "50c", "clicking a listing uses its price: " .. pf.price.text)
  pf.durations[1].scripts.OnClick(pf.durations[1])
  check(ns.hand.settings.post.duration == 1 and pf.durations[1].lit.shown, "duration picked and lit")
  check(not pf.durations[2].text:find("|c", 1, true), "the other durations stay plain")
  check(pf.sum[3].text ~= "" and pf.sum[4].text ~= "", "you get and deposit shown")
  pf.modes[2].scripts.OnClick(pf.modes[2])
  check(ns.hand.settings.post.itemModes[2589] == "undercut", "pricing picked from the buttons")
  check(pf.modes[2].lit.shown and not pf.modes[1].lit.shown, "the picked pricing is lit")
  pf.modes[1].scripts.OnClick(pf.modes[1])
  ns.hand.settings.post.duration = 3
  fire("AUCTION_HOUSE_CLOSED")
end

-- Grouped item auctions: quantity is how many are up at that price, buyoutAmount is the price of one
do
  itemResults = { { auctionID = 90, quantity = 59, buyoutAmount = 2175 }, { auctionID = 91, quantity = 12, buyoutAmount = 1925 } }
  fire("AUCTION_HOUSE_SHOW")
  fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 1200 })
  local l = ns.Browse.listings[ns.Results.KeyString({ itemID = 1200 })]
  check(l and l[1].unit == 1925 and l[1].buyout == 1925 and l[2].unit == 2175, "grouped auctions priced per item, cheapest first")
  local readyNow = false
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return readyNow end
  local sentKeys = 0
  local oldSend = C_AuctionHouse.SendSearchQuery
  C_AuctionHouse.SendSearchQuery = function() sentKeys = sentKeys + 1 end
  local ok = ns.Browse.LoadItem({ itemID = 1200 })
  check(ok and sentKeys == 0 and ns.Browse.Waiting(), "busy: the item waits instead of failing")
  readyNow = true
  fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  check(sentKeys == 1 and not ns.Browse.Waiting(), "and loads when the auction house is ready")
  C_AuctionHouse.SendSearchQuery = oldSend
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
  fire("AUCTION_HOUSE_CLOSED")
end
-- Sell tab: right-click a bag item to favourite it (listed first) or hide it
do
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("post")
  local pw = _G.MerchantsHandPost
  local lr = ns.PostWindow.Refresh()
  ns.PostWindow.SetFavorite(2589, true)
  check(pw.list[1].head.text:find("Favourites", 1, true) and pw.list[2].row and pw.list[2].row.id == 2589, "favourite listed first")
  pw.list[2].scripts.OnClick(pw.list[2], "RightButton")
  local menu = _G.MerchantsHandMenu
  check(menu and menu.shown and menu.rows[1].text.text:find("Remove from favourites", 1, true), "right-click opens the menu")
  menu.rows[2].scripts.OnClick(menu.rows[2])
  check(ns.PostWindow.IsHidden(2589) and not ns.PostWindow.IsFavorite(2589), "hide from the menu")
  check(pw.list[1].row and pw.list[1].row.id == 1200 and pw.list[2].toggle and pw.list[2].head.text:find("Hidden: 1", 1, true)
    and not pw.list[3].row, "hidden items fold away at the end")
  pw.list[2].scripts.OnClick(pw.list[2], "LeftButton")
  check(pw.list[3].row and pw.list[3].row.id == 2589, "click to show them")
  ns.PostWindow.SetHidden(2589, false); ns.PostWindow.ShowHidden(false)
  check(pw.list[1].row and pw.list[1].row.id == 2589, "unhidden: back in the list")
  -- Sort titles: Kind groups (the default); the others list everything flat in that order
  local function ids()
    local out = {}
    for _, b in ipairs(pw.list) do if b.shown and b.row then out[#out + 1] = b.row.id end end
    return table.concat(out, ",")
  end
  check(ns.hand.settings.post.bagSort == "kind" and pw.bagHeads.kind.arrow.shown, "kind is the default, its title marked")
  pw.bagHeads.name.scripts.OnClick(pw.bagHeads.name)
  check(ns.hand.settings.post.bagSort == "name" and not pw.list[1].head.shown, "name: one flat list, no headings")
  local byName = ids()
  pw.bagHeads.name.scripts.OnClick(pw.bagHeads.name)
  check(ns.hand.settings.post.bagDesc and ids() ~= byName, "same title again reverses: " .. ids())
  pw.bagHeads.count.scripts.OnClick(pw.bagHeads.count)
  local first, second = pw.list[1].row, pw.list[2].row
  check(first and second and first.count >= second.count, "count: most first")
  pw.bagHeads.value.scripts.OnClick(pw.bagHeads.value)
  check(ns.hand.settings.post.bagSort == "value" and pw.list[1].price.text ~= "" and pw.bagHeads.value.arrow.shown, "value: the column shows the stack's worth, arrow on its title")
  pw.bagHeads.kind.scripts.OnClick(pw.bagHeads.kind)
  check(ns.hand.settings.post.bagSort == "kind", "back to kind")
end

-- A price addon's full scan (ReplicateItems) shows in Hand's title bar until the game says it's done
do
  local replicated = 0
  C_AuctionHouse.ReplicateItems = function() replicated = replicated + 1 end
  function hooksecurefunc(obj, name, fn)
    local orig = obj[name]
    obj[name] = function(...) local r = orig(...); fn(...); return r end
  end
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("search")
  local mf = ns.Window.Frame()
  check(mf.scan.text == nil or mf.scan.text == "", "no scan line before a scan")
  C_AuctionHouse.ReplicateItems()
  now = now + 4
  ns.Window.DrawScan()
  check(replicated == 1 and mf.scan.text:find("Scanning the auction house... 4s", 1, true), "scan shown with its time: " .. tostring(mf.scan.text))
  -- the server is busy with the scan and drops another addon's search: not a refusal
  fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
  ns.Window.DrawScan()
  check(not mf.scan.text:find("refused", 1, true) and mf.scan.text:find("Scanning", 1, true), "a dropped search during a scan is not called a refusal: " .. tostring(mf.scan.text))
  fire("REPLICATE_ITEM_LIST_UPDATE")
  check(mf.scan.text:find("reading the prices", 1, true), "the list arrived: Eye reads it: " .. tostring(mf.scan.text))
  fire("REPLICATE_ITEM_LIST_UPDATE") -- more item data loading: still the same scan
  check(ns.Scan.Running() == nil and ns.Scan.Reading(), "later updates do not restart it")
  ns.Scan.Read("new")
  check(mf.scan.text == "" or mf.scan.text:find("Last scan", 1, true), "and cleared once read: " .. tostring(mf.scan.text))
  -- the old list came back unchanged: the server refused it after all
  C_AuctionHouse.ReplicateItems()
  fire("REPLICATE_ITEM_LIST_UPDATE")
  ns.Scan.Read("same")
  check(mf.scan.text:find("refused", 1, true), "an unchanged list is a refusal: " .. tostring(mf.scan.text))
  now = now + ns.Scan.REFUSED_SHOWN + 1
  C_AuctionHouse.ReplicateItems()
  now = now + ns.Scan.LIMIT + 1
  check(ns.Scan.Running() == nil and not ns.Scan.Refused(), "a scan that never arrives is forgotten")
  -- one that never arrives after the server dropped a request was refused
  C_AuctionHouse.ReplicateItems()
  fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
  now = now + ns.Scan.LIMIT + 1
  check(ns.Scan.Running() == nil and ns.Scan.Refused(), "a dropped scan that never arrives is called refused")
  now = now + ns.Scan.REFUSED_SHOWN + 1
  -- asked for within 15 minutes of the last scan: the server will refuse it, and Hand says so
  local savedScan = ns.db.scan
  ns.db.scan = { at = time() - 240, rows = 1, items = {} }
  C_AuctionHouse.ReplicateItems()
  ns.Window.DrawScan()
  check(mf.scan.text:find("too soon", 1, true) and mf.scan.text:find("4 min ago", 1, true), "too-soon scan shown with the prices' age: " .. tostring(mf.scan.text))
  fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
  check(ns.Scan.Running() == nil and mf.scan.text:find("refused", 1, true), "a refused scan stops showing as running: " .. tostring(mf.scan.text))
  now = now + ns.Scan.REFUSED_SHOWN + 1
  ns.Window.DrawScan()
  check(not mf.scan.text:find("refused", 1, true) and mf.scan.text:find("Last scan", 1, true), "and the refusal clears after a while, back to the last scan's age: " .. tostring(mf.scan.text))
  ns.db.scan = savedScan
  hooksecurefunc = nil
end
check(#ns.Diagnostics.Errors() == 0, "no errors: " .. tostring(ns.Diagnostics.Errors()[1]))
for _, m in ipairs(chat) do print("  chat: " .. m) end
-- Sell tab: gear posts too, one piece at a time, priced from its own auctions
do
  bag["0:3"].isBound = true
  local AH = C_AuctionHouse
  local itemPosts, itemDep = {}, nil
  AH.GetItemKeyFromItem = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return { itemID = i.itemID, itemLevel = 30 } end
  AH.CalculateItemDeposit = function(loc, d, q) itemDep = loc; return 250 * d * q end
  AH.PostItem = function(loc, d, q, bid, buyout) itemPosts[#itemPosts + 1] = { loc = loc, d = d, q = q, bid = bid, buyout = buyout } end
  local oldLvl = C_Item.GetCurrentItemLevel
  C_Item.GetCurrentItemLevel = function() return 30 end
  local oldNum, oldInfo = AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo
  local gear = { { auctionID = 301, quantity = 1, buyoutAmount = 1500 }, { auctionID = 302, quantity = 1, buyoutAmount = 1800 } }
  AH.GetNumItemSearchResults = function() return #gear end
  AH.GetItemSearchResultInfo = function(_, i) return gear[i] end
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("post")
  local pw = _G.MerchantsHandPost
  local sword
  for _, r in ipairs(ns.PostWindow.Refresh()) do if r.item then sword = r end end
  check(sword and sword.ilvl == 30 and sword.key.itemLevel == 30, "the sword row has its item key and level")
  local sends = 0
  local oldSend = AH.SendSearchQuery
  AH.SendSearchQuery = function(key) sends = sends + 1; oldSend(key) end
  local oldUC = ns.hand.settings.post.undercut
  ns.hand.settings.post.undercut = 1
  ns.hand.settings.post.itemModes[1200] = "undercut"
  ns.PostWindow.Select(sword)
  check(sends == 1, "picking gear loads its auctions")
  check(pw.have.text:find("Item level 30", 1, true), "item level shown: " .. pw.have.text)
  fire("ITEM_SEARCH_RESULTS_UPDATED", sword.key)
  check(pw.listings[1].unit == 1500 and pw.price.text == "14s 99c", "priced 1c under the cheapest sword: " .. pw.price.text)
  local want = ns.Deposit.Formula(500, ns.hand.settings.post.duration, 1)
  check(pw.sum[4].text == "|cffff7755-" .. ns.Currency.Coins(want) .. "|r" and ns.Poster.Deposit(sword, ns.hand.settings.post.duration, 1) == want,
    "gear deposit from its vendor price, like the server charges: " .. pw.sum[4].text)
  local oldItemInfo = C_Item.GetItemInfo
  C_Item.GetItemInfo = function(id) if id == 1200 then return "Sword" end return oldItemInfo(id) end
  check(ns.Poster.Deposit(sword, 2, 1) == 500 and itemDep and itemDep.bag == sword.bag, "vendor price not known: the game's answer for the item's own location")
  C_Item.GetItemInfo = oldItemInfo
  ns.PostWindow.Post()
  check(#itemPosts == 1 and itemPosts[1].q == 1 and itemPosts[1].buyout == 1499 and itemPosts[1].bid == nil, "PostItem with a buyout and no bid")
  bag[sword.bag .. ":" .. sword.slot] = nil
  fire("AUCTION_HOUSE_AUCTION_CREATED", 9)
  check(ns.PostWindow.Status():find("Posted 1", 1, true) and not ns.PostWindow.Selected(), "posted: it leaves the list")
  ns.hand.settings.post.undercut = oldUC
  ns.hand.settings.post.itemModes[1200] = nil
  AH.SendSearchQuery = oldSend
  AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo = oldNum, oldInfo
  C_Item.GetCurrentItemLevel = oldLvl
  fire("AUCTION_HOUSE_CLOSED")
end

-- Several copies of the same gear: one Post per copy (the game posts one item auction per click),
-- each press posts the next copy at the same price, with a "Post 2 of 3" count, and the batch
-- stops at the end, on a failed post, and for one click when someone lists it cheaper meanwhile
do
  local AH = C_AuctionHouse
  local oldSlots = C_Container.GetContainerNumSlots
  C_Container.GetContainerNumSlots = function(b) return (b == 0 and 3) or (b == 1 and 3) or 0 end
  for s = 1, 3 do bag["1:" .. s] = { itemID = 1200, stackCount = 1 } end
  local itemPosts = {}
  local oldKey, oldPost = AH.GetItemKeyFromItem, AH.PostItem
  AH.GetItemKeyFromItem = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return { itemID = i.itemID, itemLevel = 30 } end
  AH.PostItem = function(loc, d, q, bid, buyout) itemPosts[#itemPosts + 1] = { loc = loc, q = q, buyout = buyout } end
  local oldNum, oldInfo = AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo
  local gear = { { auctionID = 301, quantity = 1, buyoutAmount = 1500 } }
  AH.GetNumItemSearchResults = function() return #gear end
  AH.GetItemSearchResultInfo = function(_, i) return gear[i] end
  local oldUC = ns.hand.settings.post.undercut
  ns.hand.settings.post.undercut = 1
  ns.hand.settings.post.itemModes[1200] = "undercut"
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("post")
  local pw = _G.MerchantsHandPost
  local first
  for _, r in ipairs(ns.PostWindow.Refresh()) do if r.item and not first then first = r end end
  ns.PostWindow.Select(first)
  fire("ITEM_SEARCH_RESULTS_UPDATED", first.key)
  check(pw.price.text == "14s 99c" and pw.post.text == "Post 1 of 3", "three swords: the button counts them: " .. pw.post.text)
  -- you pick your own price; the batch keeps it for every copy
  pw.price:SetText("16s"); ns.PostWindow.UpdateTotals()
  local function postOne(leaveBags)
    local was = ns.PostWindow.Selected()
    ns.PostWindow.Post()
    if leaveBags then bag[was.bag .. ":" .. was.slot] = nil end
    fire("AUCTION_HOUSE_AUCTION_CREATED", 9)
    return was
  end
  local p1 = postOne(false) -- the bag update comes after the auction is up
  local s2 = ns.PostWindow.Selected()
  check(#itemPosts == 1 and itemPosts[1].buyout == 1600 and itemPosts[1].q == 1, "first copy posted at your price")
  check(s2 and s2.uid ~= p1.uid and s2.id == 1200, "the next copy is picked")
  check(pw.price.text == ns.Currency.Format(1600) and pw.post.text == "Post 2 of 3", "same price, button says 2 of 3: " .. pw.price.text .. " / " .. pw.post.text)
  check(ns.PostWindow.Status():find("Posted 1 of 3", 1, true), "status counts: " .. ns.PostWindow.Status())
  bag[p1.bag .. ":" .. p1.slot] = nil
  fire("BAG_UPDATE_DELAYED")
  check(ns.PostWindow.Selected().uid == s2.uid and pw.post.text == "Post 2 of 3", "the bag update keeps the next copy picked")
  -- someone lists one cheaper before the second: the price updates and one click only says you saw it
  gear = { { auctionID = 303, quantity = 1, buyoutAmount = 1400 }, { auctionID = 301, quantity = 1, buyoutAmount = 1500 } }
  fire("ITEM_SEARCH_RESULTS_UPDATED", s2.key)
  check(pw.price.text == "13s 99c" and pw.post.text:find("New price", 1, true), "undercut mid-batch: new price shown: " .. pw.price.text .. " / " .. pw.post.text)
  local okP, whyP = ns.PostWindow.Post()
  check(not okP and whyP == "paused" and #itemPosts == 1 and pw.post.text == "Post 2 of 3", "that click posts nothing: " .. pw.post.text)
  postOne(true)
  check(#itemPosts == 2 and itemPosts[2].buyout == 1399, "second copy at the new price")
  check(pw.price.text == "13s 99c" and pw.post.text == "Post 3 of 3", "third keeps it: " .. pw.post.text)
  postOne(true)
  check(#itemPosts == 3 and not ns.PostWindow.Selected() and not ns.PostWindow.Batch(), "all posted: the batch ends")
  check(ns.PostWindow.Status():find("Posted all 3", 1, true), "says so: " .. ns.PostWindow.Status())
  -- a post the auction house never answers stops the batch
  for s = 1, 2 do bag["1:" .. s] = { itemID = 1200, stackCount = 1 } end
  fire("BAG_UPDATE_DELAYED")
  for _, r in ipairs(ns.PostWindow.Refresh()) do if r.item then ns.PostWindow.Select(r); break end end
  fire("ITEM_SEARCH_RESULTS_UPDATED", ns.PostWindow.Selected().key)
  postOne(true)
  check(ns.PostWindow.Batch() and pw.post.text == "Post 2 of 2", "a new batch of two: " .. pw.post.text)
  ns.PostWindow.Post()
  runTimers()
  check(not ns.PostWindow.Batch() and ns.PostWindow.Status():find("stopped after 1 of 2", 1, true), "no answer stops it: " .. ns.PostWindow.Status())
  for k in pairs(bag) do if k:match("^1:") then bag[k] = nil end end
  ns.hand.settings.post.undercut = oldUC
  ns.hand.settings.post.itemModes[1200] = nil
  AH.GetItemKeyFromItem, AH.PostItem = oldKey, oldPost
  AH.GetNumItemSearchResults, AH.GetItemSearchResultInfo = oldNum, oldInfo
  C_Container.GetContainerNumSlots = oldSlots
  fire("AUCTION_HOUSE_CLOSED")
  fire("BAG_UPDATE_DELAYED")
end

-- Low price guard: a price far under market (a typo) asks first; the next click posts
do
  fire("AUCTION_HOUSE_SHOW")
  ns.Window.Show("post")
  local pw = _G.MerchantsHandPost
  local linen = ns.PostWindow.Refresh()[1]
  ns.PostWindow.Select(linen)
  fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  local before = #posted
  pw.price:SetText("20c"); pw.qty:SetText("1")
  local ok1, why1 = ns.PostWindow.Post()
  check(not ok1 and why1 == "guard" and #posted == before, "20c of a 60c market is held back")
  check(ns.PostWindow.Status():find("33% of market", 1, true) and pw.post.text:find("Confirm low price", 1, true),
    "it says why and the button asks: " .. ns.PostWindow.Status() .. " / " .. pw.post.text)
  pw.price:SetText("21c")
  ns.PostWindow.UpdateTotals()
  check(not pw.post.text:find("Confirm low price", 1, true), "changing the price asks again")
  ns.PostWindow.Post()
  check(#posted == before, "and the new price is held too")
  check(ns.PostWindow.Post() and #posted == before + 1 and posted[#posted].price == 21, "the second click posts")
  fire("AUCTION_HOUSE_AUCTION_CREATED", 10)
  check(ns.PostWindow.GuardReason(linen, 41) and ns.PostWindow.GuardReason(linen, 41):find("floor", 1, true), "under the floor asks too")
  check(ns.PostWindow.GuardReason(linen, 50) == nil, "a normal price posts at once")
  ns.hand.settings.post.guardPct, ns.hand.settings.post.guardFloor = 0, false
  check(ns.PostWindow.GuardReason(linen, 1) == nil, "the guard can be turned off")
  ns.hand.settings.post.guardPct, ns.hand.settings.post.guardFloor = 50, true
  fire("AUCTION_HOUSE_CLOSED")
end

-- Not collected: pets, toys, mounts and appearances you don't have, recipes you haven't learned
do
  local K = ns.Collect
  local classes = { [301] = 9, [302] = 9, [303] = 4, [304] = 15 }
  C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, classes[id] end
  check(K.IsNew(301, { itemID = 301 }, { "Recipe: Tasty Stew", "Requires Cooking (50)" }), "a recipe you haven't learned")
  check(not K.IsNew(302, { itemID = 302 }, { "Recipe: Old Stew", "Already known" }), "a learned recipe isn't new")
  check(K.IsNew(303, { itemID = 303 }, { "Shiny Hat", "You haven't collected this appearance" }), "an appearance you don't have")
  check(not K.IsNew(303, { itemID = 303 }, { "Shiny Hat", "You haven't collected this appearance" }, true), "recipes only leaves it out")
  check(not K.IsNew(304, { itemID = 304 }, { "Rock" }), "a plain item isn't a collectible")
  C_PetJournal = { GetNumCollectedInfo = function(sp) return sp == 77 and 0 or 2 end }
  check(K.IsNew(82800, { itemID = 82800, battlePetSpeciesID = 77 }, nil), "a caged pet you don't have")
  check(not K.IsNew(82800, { itemID = 82800, battlePetSpeciesID = 78 }, nil), "a pet you have")
  C_ToyBox = { GetToyInfo = function(id) return id == 305 and id or nil end }
  PlayerHasToy = function() return false end
  check(K.IsNew(305, { itemID = 305 }, nil), "a toy you don't have")
  C_PetJournal, C_ToyBox, PlayerHasToy, C_Item.GetItemInfoInstant = nil, nil, nil, nil
end

-- Price history beside a picked result, from Merchant's Eye
do
  local oldQ = EyeFeed.GetQuote
  EyeFeed.GetQuote = function(id)
    if id == 2589 then return { median = 60, minBuyout = 50, median7d = 58, median30d = 62, low30d = 40, high30d = 90 } end
    return oldQ(id)
  end
  local h = ns.SearchPanel.HistoryText(2589)
  check(h:find("7 days", 1, true) and h:find("30 days", 1, true) and h:find("range", 1, true), "history line: " .. h)
  check(ns.SearchPanel.HistoryText(4242) == "", "nothing when Eye has no history")
  EyeFeed.GetQuote = oldQ
end

-- A button label too wide for its button is cut to the button instead of spilling over
do
  local b = ns.HandWidgets.Button(UIParent, "Go", 100, function() end)
  local fs = { w = 0, GetStringWidth = function(self) return self.w end, SetWidth = function(self, w) self.width = w end }
  b.GetFontString = function() return fs end
  fs.w = 140; b:SetText("Cancel to repost next (2)")
  check(b.cut and fs.width == 92, "long label: cut to the button")
  fs.w = 40; b:SetText("Go")
  check(not b.cut and fs.width == 92, "short label: not cut")
end

-- A random-suffix result's tooltip: the auction's own link when known, else the item-key
-- tooltip, else the item link plus a line naming what the suffix adds.
do
  local function fakeTip(withKey)
    local tip = { lines = {}, name = "FakeSuffixTip" }
    function tip:SetHyperlink(l) self.link = l; self.lines = { "Honed Stiletto", "Dagger" } end
    function tip:AddLine(t) self.lines[#self.lines + 1] = t end
    function tip:GetName() return self.name end
    function tip:NumLines() return #self.lines end
    if withKey then function tip:SetItemKey(id, lvl, sfx) self.key = { id, lvl, sfx } end end
    return tip
  end
  for i = 1, 4 do _G["FakeSuffixTipTextLeft" .. i] = { GetText = function() local t = _G.__fakeTip; return t and t.lines[i] end } end
  local row = { key = { itemID = 15242, itemLevel = 25, itemSuffix = 590 }, name = "Honed Stiletto of the Monkey" }
  local tip = fakeTip(false); _G.__fakeTip = tip
  check(ns.SearchPanel.ShowRowTooltip(tip, row) == "suffix", "no item-key tooltip: item link plus suffix line")
  check(tip.lines[3] and tip.lines[3]:find("Agility and Stamina", 1, true), "suffix line names agility and stamina: " .. tostring(tip.lines[3]))
  tip = fakeTip(true); _G.__fakeTip = tip
  check(ns.SearchPanel.ShowRowTooltip(tip, row) == "key" and tip.key[3] == 590, "the game's item-key tooltip is used when there is one")
  ns.Browse.listings[ns.Results.KeyString(row.key)] = { { link = "item:15242::::::590:12345" } }
  tip = fakeTip(true); _G.__fakeTip = tip
  check(ns.SearchPanel.ShowRowTooltip(tip, row) == "link" and tip.link == "item:15242::::::590:12345", "a real auction's link comes first")
  ns.Browse.listings[ns.Results.KeyString(row.key)] = nil
  _G.__fakeTip = nil
end

print(ok and "load test passed" or "load test FAILED")
os.exit(ok and 0 or 1)
