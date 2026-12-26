-- Runs the pure modules outside WoW: lua5.1 Tests/run.lua  (from the addon root)
local ns = {}
for _, f in ipairs({ "Core/Currency.lua", "Core/Sources.lua", "Core/Config.lua", "Core/Faction.lua", "Core/Deposit.lua", "Core/Services/Profit.lua",
  "Core/Services/Shopping.lua", "Core/Services/Depth.lua", "Core/Services/Freshness.lua", "Core/Services/Market.lua",
  "Core/Services/Crafting.lua", "Core/Services/Demand.lua", "Eye/Shopping/Lists.lua", "Eye/Tooltip/TooltipLines.lua", "Core/Services/VendorDeals.lua", "Eye/Ledger/Ledger.lua", "Eye/Bags/Appraisal.lua", "Eye/Vendor/Restock.lua", "Eye/Vendor/Flips.lua", "Eye/Vendor/ForeverDB.lua", "Eye/Ledger/Report.lua", "Eye/Ledger/CraftCost.lua", "Eye/Tooltip/Crates.lua", "Core/Services/Disenchant.lua", "Eye/Bags/Holdings.lua", "Core/Services/Versions.lua", "Eye/Watch/Watch.lua", "Core/UI/RowFormat.lua", "Core/Integrations/TSMStandIn.lua",
  "Eye/Professions/ProfessionInfo.lua", "Eye/Professions/RecipeBook.lua", "Eye/Professions/Skills.lua", "Eye/Professions/ProfessionView.lua",
  "Eye/Professions/Planner.lua", "Eye/Vendor/Merchants.lua", "Eye/Professions/Trainers.lua" }) do
  ns.Modules = ns.Modules or { On = function() return function() end end }
  assert(loadfile(f))("MerchantsEye", ns)
end

local passed, failed = 0, 0
local function eq(a, b, msg)
  if a == b then passed = passed + 1
  else failed = failed + 1; print("FAIL " .. msg .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end
end
local function near(a, b, msg) eq(a and math.floor(a * 100 + 0.5) / 100, b, msg) end

local C, P, S, D, F = ns.Currency, ns.Profit, ns.Shopping, ns.Depth, ns.Freshness

-- Currency
eq(C.Format(0), "0c", "zero")
eq(C.Format(92), "92c", "copper only")
eq(C.Format(2385), "23s 85c", "silver")
eq(C.Format(10305), "1g 03s 05c", "gold pads")
eq(C.Format(-647), "-6s 47c", "negative")
eq(C.Format(nil), "--", "nil is not zero")
eq(C.Format(123456789), "12345g 67s 89c", "large")
eq(C.Icons(150), "1|TInterface\\MoneyFrame\\UI-MoneyIcons:0:0:2:0:64:16:16:32:0:16|t 50|TInterface\\MoneyFrame\\UI-MoneyIcons:0:0:2:0:64:16:32:48:0:16|t", "coin icons from the game's sheet")
eq(C.Icons(400, { size = 14 }), "4|TInterface\\MoneyFrame\\UI-MoneyIcons:14:14:2:0:64:16:16:32:0:16|t", "coin icons: zero units left out, sized")
eq((C.Icons(0):gsub("|T.-|t", "c")), "0c", "coin icons: zero shows copper")
eq((C.Icons(12345, { compact = 100 }):gsub("|T.-:64:16:(%d+):.-|t", { ["0"] = "G", ["16"] = "S", ["32"] = "C" })), "1G 23S 45C", "coin icons: copper kept under 100g")
eq(C.Icons(nil), "--", "coin icons: no value")
eq(C.Format(123456789, { compact = 10 }), "12345g 67s", "compact drops copper")
eq(C.Percent(-27.4), "-27%", "pct neg"); eq(C.Percent(15.5), "+16%", "pct round"); eq(C.Percent(0), "0%", "pct zero")
eq(C.Percent(nil), "--", "pct nil")
eq(C.Percent(-0.4), "0%", "pct: a loss under half a percent rounds to 0%, not -0%"); eq(C.Percent(-0.5), "-1%", "pct: half rounds away")

-- Profit: spec example (Red Woolen Bag): cost 23s85c (22s50c AH + 1s35c vendor), sale 18s30c
local bag = P.Compute({ reagents = {
  { id = 1, qty = 1, unitCost = 2250 }, { id = 2, qty = 1, unitCost = 135, vendor = true } },
  unitSale = 1830, feeBps = 500 })
eq(bag.status, "ok", "bag status")
eq(bag.materialCost, 2385, "bag cost"); eq(bag.auctionMaterials, 2250, "bag ah"); eq(bag.vendorMaterials, 135, "bag vendor")
eq(bag.fee, 91, "bag fee floor(1830*5%)")
eq(bag.netProfit, 1830 - 91 - 2385, "bag profit")
near(bag.roi, -27.09, "bag roi"); near(bag.margin, -35.3, "bag margin")

-- output quantity multiplies revenue
local multi = P.Compute({ reagents = { { id = 1, qty = 2, unitCost = 100 } }, outputQty = 5, unitSale = 100, feeBps = 0 })
eq(multi.revenue, 500, "multi revenue"); eq(multi.netProfit, 300, "multi profit"); near(multi.roi, 150, "multi roi")

-- ROI and margin differ
near(multi.margin, 60, "margin differs from roi")

-- zero denominators
local free = P.Compute({ reagents = {}, unitSale = 100, feeBps = 0 })
eq(free.roi, nil, "roi nil at zero cost"); eq(free.netProfit, 100, "free profit")
local zeroSale = P.Compute({ reagents = { { id = 1, qty = 1, unitCost = 10 } }, unitSale = 0 })
eq(zeroSale.margin, nil, "margin nil at zero revenue"); eq(zeroSale.netProfit, -10, "zero sale profit")

-- missing prices never read as zero
local miss = P.Compute({ reagents = { { id = 1, qty = 1, unitCost = 10 }, { id = 2, qty = 1 } }, unitSale = 100 })
eq(miss.status, "missing_materials", "missing status"); eq(miss.netProfit, nil, "missing profit nil")
eq(miss.partialMaterialCost, 10, "partial cost"); eq(miss.missing[1], 2, "missing id")
local nosale = P.Compute({ reagents = { { id = 1, qty = 1, unitCost = 10 } } })
eq(nosale.status, "no_sale_price", "no sale status"); eq(nosale.materialCost, 10, "no sale keeps cost")

-- economic cost vs out of pocket: own 20s worth, buy 5s more
local oop = { { id = 1, qty = 5, unitCost = 500, owned = 4 }, { id = 2, qty = 1, unitCost = 500, owned = 0 } }
eq(P.MaterialCost(oop).cost, 3000, "economic cost counts owned")
eq(P.OutOfPocket(oop), 1000, "out of pocket only buys")
eq(P.OutOfPocket({ { id = 1, qty = 2, owned = 2 } }), 0, "owned unpriced is fine")
eq(P.OutOfPocket({ { id = 1, qty = 2, owned = 1 } }), nil, "unpriced to buy is nil")

-- Shopping
eq(S.CraftsFor(5, 1), 5, "crafts 1:1"); eq(S.CraftsFor(5, 2), 3, "crafts ceil"); eq(S.CraftsFor(0, 2), 0, "crafts none")
-- Red Woolen Bag x5: 5 bolts each (25), 1 dye, 1 thread; own 2 bolts; dye+thread vendor
local rows = S.Plan({ { crafts = 5, reagents = { { id = 10, qty = 5 }, { id = 20, qty = 1 }, { id = 30, qty = 1 } } } },
  { [10] = 2 }, { [30] = true }, { missingOnly = true })
eq(#rows, 3, "rows"); eq(rows[1].need, 25, "bolt need"); eq(rows[1].buy, 23, "bolt buy"); eq(rows[3].vendor, true, "thread vendor")
local noV = S.Plan({ { crafts = 5, reagents = { { id = 10, qty = 5 }, { id = 30, qty = 1 } } } }, {}, { [30] = true }, { excludeVendor = true })
eq(#noV, 1, "exclude vendor")
local full = S.Plan({ { crafts = 1, reagents = { { id = 10, qty = 5 } } } }, { [10] = 9 }, {}, { missingOnly = false })
eq(full[1].buy, 5, "missingOnly off buys full need")
-- multi-recipe: shared reagent merged and owned subtracted once
local set = S.Plan({
  { crafts = 1, reagents = { { id = 10, qty = 4 }, { id = 40, qty = 1 } } },
  { crafts = 2, reagents = { { id = 10, qty = 3 } } } }, { [10] = 5 }, {}, {})
eq(set[1].id, 10, "merged id"); eq(set[1].need, 10, "merged need"); eq(set[1].buy, 5, "owned once")
local ah, vend = S.Split(rows)
eq(#ah, 2, "split ah"); eq(#vend, 1, "split vendor")

-- Depth: spec example, 20 Silk Cloth
local w = D.Walk({ { unitPrice = 600, quantity = 20 }, { unitPrice = 200, quantity = 1 }, { unitPrice = 500, quantity = 10 } }, 20)
eq(w.total, 10600, "depth total 1g 06s"); eq(w.effectiveUnit, 530, "depth unit 5s 30c"); eq(w.sufficient, true, "depth ok")
eq(#w.steps, 3, "depth steps"); eq(w.steps[3].take, 9, "depth last take")
local short = D.Walk({ { unitPrice = 100, quantity = 1 } }, 2)
eq(short.sufficient, false, "insufficient"); eq(short.bought, 1, "insufficient bought")
eq(D.Walk({}, 3).effectiveUnit, nil, "no listings")

-- Freshness
local now = 1000000
eq(F.State({ hasPrice = false }, now), "none", "none")
eq(F.State({ hasPrice = true, live = true }, now), "live", "live")
eq(F.State({ hasPrice = true, updated = now - 300 }, now), "recent", "recent")
eq(F.State({ hasPrice = true, updated = now - 5 * 3600 }, now), "stale", "stale")
eq(F.State({ hasPrice = true, updated = now - 3 * 86400 }, now), "historical", "old")
eq(F.State({ hasPrice = true, updated = now, snapshot = true }, now), "historical", "snapshot")
eq(F.Age(now - 300, now), "5 min ago", "age")

-- Crafting: vendor vs AH reagent prices, output quantity, missing and unsupported
local Cr, RF = ns.Crafting, ns.RowFormat
local book = { buy = { [1] = 2250, [2] = 200, [3] = 50 }, how = { [3] = "median" }, vendor = { [2] = 135 }, sale = { [100] = 1830, [200] = 100 } }
local prices = {
  buy = function(id) return book.buy[id], book.buy[id] and (book.how[id] or "listing") or nil end,
  vendor = function(id) return book.vendor[id] end,
  sale = function(id) return book.sale[id] end,
  pace = function(id) if id == 100 then return { perDay = 508, quantity = 1000 } end end,
}
local bagModel = { outputItemID = 100, outputMin = 1, reagents = { { id = 1, qty = 1 }, { id = 2, qty = 1 } } }
local r = Cr.Evaluate(bagModel, prices, { feeBps = 500 })
eq(r.status, "ok", "craft ok"); eq(r.materialCost, 2385, "vendor cheaper wins"); eq(r.vendorMaterials, 135, "vendor split")
eq(r.reagents[2].how, "vendor", "reagent source"); eq(r.estimated, false, "not estimated")
local u, how = Cr.ReagentPrice(prices, 9); eq(u, nil, "unpriced reagent")
book.vendor[4] = 30; u, how = Cr.ReagentPrice(prices, 4); eq(how, "vendor", "vendor only item")
local est = Cr.Evaluate({ outputItemID = 200, outputMin = 2, outputMax = 4, reagents = { { id = 3, qty = 1 } } }, prices, { feeBps = 0 })
eq(est.estimated, true, "median reagent marks estimate"); eq(est.revenue, 200, "guaranteed yield"); eq(est.variableYield, true, "variable yield")
eq(Cr.Evaluate({ outputItemID = 100, unsupported = "needs a currency" }, prices).status, "unsupported", "unsupported")
eq(Cr.Evaluate({ reagents = {} }, prices).status, "no_output", "no output")
eq(Cr.Evaluate({ outputItemID = 999, reagents = { { id = 1, qty = 1 } } }, prices).status, "no_sale_price", "no sale")

-- RowFormat
local t, tone = RF.Text(r, "percent"); eq(t, "-27%", "row percent"); eq(tone, "bad", "row tone -27 is heavy loss")
t = RF.Text(r, "money"); eq(t, "-6s 46c", "row money")
t = RF.Text(r, "margin"); eq(t, "-35%", "row margin")
t = RF.Text(r, "both"); eq(t, "-6s 46c -27%", "row both")
t, tone = RF.Text(r, "pace"); eq(t, "508/d", "row pace steady"); eq(tone, "neutral", "pace tone")
eq(RF.Text(r, "hidden"), "", "row hidden")
t, tone = RF.Text(est, "percent"); eq(t:sub(1, 1), "~", "estimate marked")
eq(RF.Text({ status = "no_sale_price" }, "percent"), "--", "missing is --")
eq(RF.Text({ status = "unsupported" }, "percent"), "?", "unsupported is ?")
eq(RF.Text({ status = "ok", roi = 0, netProfit = 0, margin = 0 }, "percent"), "0%", "zero is 0%")
eq(RF.Tone(10), "good", "tone good"); eq(RF.Tone(0), "neutral", "tone neutral"); eq(RF.Tone(-10), "warn", "tone warn"); eq(RF.Tone(nil), "missing", "tone missing")
eq(RF.PaceTier({ perDay = 0 }), "none", "pace none"); eq(RF.PaceTier({ perDay = 10, quantity = 5 }), "fast", "pace fast")
eq(RF.PaceTier({ perDay = 1, quantity = 100 }), "barely", "pace barely"); eq(RF.PaceTier(nil), nil, "pace unknown")
-- days of stock (one sum for the tooltip's "clears in", the tiers and the Listed column)
eq(RF.Days(4, 48), 12, "days: 48 listed at 4 a day"); eq(RF.Days(0, 5), nil, "days: nothing sells"); eq(RF.Days(nil, 5), nil, "days: no pace")
eq(RF.DaysShort(4, 48), "12d", "days short"); eq(RF.DaysShort(10, 5), "<1d", "days short under a day"); eq(RF.DaysShort(1, 500), "60d+", "days short months")
eq(RF.DaysShort(0, 5), "never", "days short no sales"); eq(RF.DaysShort(nil, 5), "--", "days short no pace")
eq(RF.Supply(4, 48), "48 \194\183 12d", "supply text"); eq(RF.Supply(8000, 15901), "16k \194\183 2d", "supply big count")
eq(RF.Supply(4, nil), "--", "supply no count"); eq(RF.Supply(nil, 7), "7 \194\183 --", "supply no pace")
eq(RF.PerDay(0.5), "<1/d", "perday small"); eq(RF.PerDay(1234), "1.2k/d", "perday k"); eq(RF.PerDay(19161), "19k/d", "perday big")
eq(RF.PerDay(0), "0/d", "perday zero"); eq(RF.PerDay(nil), "--", "perday nil"); eq(RF.PaceTone(nil), "missing", "pacetone nil")
eq(RF.Pace(7129.7), "7,100", "pace: AHledger's 7129.7 a day reads 7,100"); eq(RF.Pace(12.5), "13", "pace: whole from 10"); eq(RF.Pace(2.5), "2.5", "pace: one decimal under 10")
eq(RF.Pace(3), "3", "pace: no .0"); eq(RF.Pace(0.4), "under 1", "pace: under one"); eq(RF.Pace(0), "0", "pace: none"); eq(RF.Pace(nil), nil, "pace: unknown")
eq(RF.Pace(456), "460", "pace: 10s from 100"); eq(RF.Pace(1234567), "1,234,600", "pace: thousands separated")
-- Scale: totals multiply, ratios stay, sell time from pace
local sc = Cr.Scale(r, 5)
eq(sc.materialCost, 2385 * 5, "scaled cost"); eq(sc.netProfit, r.netProfit * 5, "scaled profit"); eq(sc.fee, r.fee * 5, "scaled fee")
eq(sc.roi, r.roi, "roi unchanged"); eq(sc.items, 5, "items"); eq(sc.sellDays, 5 / 508, "sell days")
eq(r.materialCost, 2385, "scale does not mutate"); eq(Cr.Scale(r, 0).crafts, 1, "scale floors at 1")
eq(Cr.Scale({ status = "no_sale_price", partialMaterialCost = 10 }, 3).partialMaterialCost, 30, "partial scaled")
local big = { status = "ok", roi = 50, netProfit = 1234567, margin = 30 }
eq(RF.Text(big, "money"), "+123g 45s", "big money compact")

-- Lists
local L = ns.Lists
local lists = {}
local nm, added = L.Add(lists, nil, { { id = 5, buy = 3 }, { id = 6, buy = 0 }, { id = 7, buy = 2 } }, 1)
eq(nm, "Shopping", "default list"); eq(added, 5, "added units")
L.Add(lists, "Shopping", { { id = 5, buy = 4 } }, 2)
local its = L.Items(lists, "Shopping")
eq(#its, 2, "merged items"); eq(its[1].qty, 7, "merged qty"); eq(its[2].id, 7, "order kept")
L.Set(lists, "Shopping", 5, 0); eq(#L.Items(lists, "Shopping"), 1, "set 0 removes")
eq(L.CleanName("a:b|c,d"), "a b c d", "name cleaned of separators")
eq(L.CleanName(string.rep("x", 50)):len(), 40, "name max 40")
L.Add(lists, "Big", { { id = 1, buy = 99999 } }); eq(L.Items(lists, "Big")[1].qty, 10000, "qty capped")
L.Clear(lists, "Big"); eq(#L.Items(lists, "Big"), 0, "clear empties list"); eq(#L.Items(lists, "Shopping"), 1, "clear leaves other lists")
-- Recipe groups: crafts add up, rescale materials, owned stock counted once across groups
local gl = {}
local gname, gc = L.AddRecipe(gl, nil, { recipeID = 77, outputID = 500, crafts = 2, reagents = { { id = 1, qty = 3 }, { id = 2, qty = 1 } } }, 5)
eq(gname, "Shopping", "recipe group default list"); eq(gc, 2, "crafts stored")
_, gc = L.AddRecipe(gl, nil, { recipeID = 77, outputID = 500, crafts = 3, reagents = { { id = 1, qty = 3 }, { id = 2, qty = 1 } } }, 6)
eq(gc, 5, "same recipe adds crafts"); eq(#L.Groups(gl, nil), 1, "one group per recipe")
L.AddRecipe(gl, nil, { recipeID = 88, outputID = 600, crafts = 1, reagents = { { id = 1, qty = 4 }, { id = 3, qty = 2 } } }, 7)
L.Add(gl, nil, { { id = 9, buy = 6 } }, 8)
local gp, needs = L.Plan(gl, nil, { [1] = 17, [3] = 1 }, { [2] = true }, { missingOnly = true })
eq(#gp, 3, "two recipes and loose items")
eq(gp[1].rows[1].need, 15, "5 crafts x 3"); eq(gp[1].rows[1].buy, 0, "owned covers first group")
eq(#gp[1].rows, 2, "a vendor good stays on the recipe"); eq(gp[1].rows[2].vendor and gp[1].rows[2].buy, 5, "vendor row: 5 to buy at a vendor")
eq(gp[2].rows[1].owned, 2, "only the leftover stock counts for the second group"); eq(gp[2].rows[1].buy, 2, "second group buys the rest")
eq(gp[2].rows[2].buy, 1, "item 3: need 2, own 1"); eq(gp[3].recipeID, nil, "loose group last"); eq(gp[3].rows[1].buy, 6, "loose qty")
eq(needs[1], 2, "merged need item 1"); eq(needs[9], 6, "merged loose"); eq(needs[2], nil, "vendor not needed")
local merged = L.Needs(gp, needs)
eq(#merged, 3, "merged needs"); eq(merged[1].id, 1, "first-seen order")
local _, n2 = L.Plan(gl, nil, {}, {}, { missingOnly = false })
eq(n2[1], 19, "all needed without missing only"); eq(n2[2], 5, "item 2 when not skipped")
L.SetCrafts(gl, nil, 77, 10); eq(L.Groups(gl, nil)[1].crafts, 10, "set crafts")
local gp2 = L.Plan(gl, nil, {}, {}, {}); eq(gp2[1].rows[1].need, 30, "materials follow crafts")
L.SetCrafts(gl, nil, 77, 0); eq(#L.Groups(gl, nil), 1, "0 crafts removes the recipe")
eq(select(2, L.AddRecipe(gl, nil, { recipeID = 5, crafts = 0 }, 9)), 0, "zero crafts not added")
L.Clear(gl, nil); eq(#L.Groups(gl, nil), 0, "clear removes groups")
-- A live walk for the whole list's quantity is shared out across rows
local sh = L.Cost({ { id = 1, qty = 3 }, { id = 1, qty = 1 } }, { [1] = { total = 400, bought = 4, need = 4, sufficient = true, at = 0 } }, function() end, 0, { [1] = 4 })
eq(sh[1].cost, 300, "shared live cost"); eq(sh[2].cost, 100, "shared live cost 2")
-- Short amounts for the compact recipe column
local Cc = ns.Currency
eq(Cc.Short(45), "45c", "short copper"); eq(Cc.Short(275), "2.8s", "short silver one decimal"); eq(Cc.Short(200), "2s", "short trims .0")
eq(Cc.Short(2750), "28s", "short silver whole"); eq(Cc.Short(12345), "1.2g", "short gold one decimal"); eq(Cc.Short(1234567), "123g", "short gold whole")
eq(Cc.Short(-275), "-2.8s", "short negative"); eq(Cc.Short(nil), "--", "short nil"); eq(Cc.Short(123456789), "12.3kg", "short thousands of gold")
eq(ns.RowFormat.Text({ status = "ok", netProfit = 275, roi = 138, margin = 50 }, "money", true), "+2.8s", "compact money column")
-- Tooltip lines: the compact block
local TL = ns.TooltipLines
local function plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local tq = { minBuyout = 130, median = 159, quantity = 15901, soldPerDay = 13000, median7d = 157, median30d = 150,
  low30d = 110, high30d = 205, updated = 1000 - 13 * 60, marketLabel = "Normal Alliance (US)" }
local function texts(lines) local o = {} for _, l in ipairs(lines) do o[#o + 1] = plain(l.left) .. (l.right and ("=" .. plain(l.right)) or "") end return table.concat(o, "|") end
local basic = texts(TL.Build(tq, { level = "basic", lines = {}, now = 1000, vendorSell = 33, hints = { detail = "Shift", history = "Alt" }, credit = "Prices from X" }))
eq(basic, "Merchant's Eye \194\183 Normal Alliance (US)=13 min ago|Lowest 1s 30c   median 1s 59c   15901 listed|7 days: up 1% from 1s 57c|Sells steadily: ~13k a day, clears in about a day|Vendor pays 33c|30 days: 1s 10c to 2s 05c|Alt: history|Prices from X",
  "the block is always the details (the plain view is one AH Price line)")
eq(texts(TL.Build(nil, { level = "basic", lines = {}, now = 1000, noVendor = true })):find("Vendors won't buy it", 1, true) ~= nil, true,
  "an item vendors refuse says so")
local detail = texts(TL.Build(tq, { level = "detail", lines = { vendor = false }, now = 1000, owned = 20 }))
eq(detail, "Merchant's Eye \194\183 Normal Alliance (US)=13 min ago|Lowest 1s 30c   median 1s 59c   15901 listed|7 days: up 1% from 1s 57c|Sells steadily: ~13k a day, clears in about a day|30 days: 1s 10c to 2s 05c|Your 20 are worth 24s 80c after the AH cut", "detail tooltip")
-- what you own is worth what the Inventory window says: 1s 30c less the 5% cut (6c) = 1s 24c each
eq(TL.OwnedEach(tq, { feeBps = 500 }), 124, "owned: after the cut, per one")
eq(TL.OwnedEach({ minBuyout = 5000, median = 5000, quantity = 50, median7d = 1000 }, { feeBps = 0 }), 1000, "owned: a spike is held to the usual price")
local hist = texts(TL.Build(tq, { level = "history", lines = { pace = false, trend = false }, now = 1000 }))
eq(hist, "Merchant's Eye \194\183 Normal Alliance (US)=13 min ago|Lowest 1s 30c   median 1s 59c   15901 listed|30 days: 1s 10c to 2s 05c|7-day median 1s 57c   30-day 1s 50c", "history tooltip")
eq(texts(TL.Build(nil, { level = "basic", lines = {}, now = 0, credit = "C" })), "Merchant's Eye|No market price for this item", "no price, no credit")
eq(texts(TL.Build({ median = 99, snapshot = true }, { level = "basic", lines = {}, now = 0, sourceLabel = "Auctionator" })),
  "Merchant's Eye=Auctionator, shipped snapshot|median 99c", "median only, snapshot, source named")
local cm = function(c) return C.Format(c) end
eq(plain(TL.Inline(tq, cm).left), "AH Price: 1s 30c", "inline: one AH Price line")
eq(plain(TL.Inline({ minBuyout = 1000, quantity = 2, median7d = 1000 }, cm).left), "AH Price: 10s 00c  (only 2 listed)", "inline: thin market noted")
eq(plain(TL.Inline({ minBuyout = 5000, quantity = 50, median7d = 1000 }, cm).left), "AH Price: 10s 00c  (spike, usual price)", "inline: spike held to usual")
eq(TL.Inline(nil, cm), nil, "inline: nothing without a price")
local st20 = TL.Inline(tq, cm, 20)
eq(plain(st20.left), "AH Price: 26s 00c  (1s 30c each)", "inline: a stack shows its total and the price of one")
eq(st20.money, 2600, "inline: stack money is the total")
eq(TL.Inline(tq, cm, 1).money, 130, "inline: a single item is unchanged")
eq(TL.Count(950), "950", "count"); eq(TL.Count(1234), "1.2k", "count k"); eq(TL.Count(13456), "13k", "count 13k"); eq(TL.Count(2000), "2k", "count trims")
eq(TL.Count(999600), "1m", "count: just under a million reads 1m, not 1000k"); eq(TL.Count(999400), "999k", "count: 999k")
eq(TL.PaceText(10, 5), "Sells fast: ~10 a day, clears in under a day", "fast pace text")
eq(TL.PaceText(2, 20), "Sells slowly: ~2 a day, clears in about 10 days", "slow pace text")
eq(TL.PaceText(0, 4), "No recent sales", "no sales")
eq((TL.TrendText(100, 120, tostring)), "7 days: down 17% from 120", "trend down")
eq((TL.TrendText(100, 100, tostring)), "7 days: steady at 100", "trend steady")
eq(plain(ns.Currency.Coins(13063)), "1g 30s 63c", "coin colours strip back to the plain amount")
eq(ns.Currency.Coins(130), "1|cffc7c7cfs|r 30|cffeda55fc|r", "coin letters coloured")
eq(TL.Level({ shift = true }, "shift", "alt"), "detail", "shift = detail"); eq(TL.Level({ shift = true, alt = true }, "shift", "alt"), "history", "alt wins")
eq(TL.Level({}, "always", "alt"), "detail", "always detail"); eq(TL.Level({ alt = true }, "shift", "never"), "basic", "never")
eq(TL.Category(7), "reagent", "trade goods"); eq(TL.Category(4), "equipment", "armor"); eq(TL.Category(nil), "other", "unknown class")
eq(TL.IsCrate({ "Waylaid Supplies", "Use: Fill the crate with any bundle" }), true, "crate found"); eq(TL.IsCrate({ "Silk Cloth" }), false, "not a crate")
-- Mail receipts: bought units count until they reach the bags
local mail = {}
L.AddReceipt(mail, 7, 10, 3, 100)
eq(L.InMail(mail, 7, 3, 200), 10, "all still in the mail")
L.AddReceipt(mail, 7, 5, 99, 150)
eq(mail[7].qty, 15, "receipts stack"); eq(mail[7].bagBefore, 3, "oldest bag count kept")
eq(L.InMail(mail, 7, 13, 200), 5, "10 arrived, 5 still in the mail")
eq(L.InMail(mail, 7, 18, 200), 0, "all arrived"); eq(mail[7], nil, "receipt dropped")
L.AddReceipt(mail, 8, 2, 0, 0)
eq(L.InMail(mail, 8, 0, 31 * 86400), 0, "old receipt expires")
eq(L.InMail(mail, 9, 5, 0), 0, "no receipt")
-- Costing a list: fresh live walk for the same quantity wins, else estimate, else unknown
local cl = {}
L.Add(cl, nil, { { id = 1, buy = 10 }, { id = 2, buy = 4 }, { id = 3, buy = 5 }, { id = 4, buy = 2 } }, 0)
local live = {
  [1] = { total = 1234, bought = 10, need = 10, sufficient = true, at = 1000 },
  [2] = { total = 300, bought = 3, need = 4, sufficient = false, at = 1000 },
  [3] = { total = 1, bought = 5, need = 99, sufficient = true, at = 1000 }, -- other quantity: ignored
  [4] = { total = 1, bought = 2, need = 2, sufficient = true, at = 1000 - L.LIVE_TTL - 1 }, -- stale
}
local est = function(id) if id == 3 then return 20, "listing" elseif id == 4 then return 7, "median" end end
local crow, ctotal, clive, cunk = L.Cost(L.Items(cl, "Shopping"), live, est, 1000)
eq(crow[1].how, "live", "live used"); eq(crow[1].cost, 1234, "live total")
eq(crow[2].short, 1, "short of listings"); eq(crow[2].cost, 300, "partial live cost")
eq(crow[3].how, "listing", "different qty falls back"); eq(crow[3].cost, 100, "estimate x qty")
eq(crow[4].how, "median", "stale live falls back"); eq(crow[4].cost, 14, "median x qty")
eq(ctotal, 1234 + 300 + 100 + 14, "list total"); eq(clive, 2, "live count"); eq(cunk, 0, "none unknown")
local _, t2, _, u2 = L.Cost({ { id = 9, qty = 1 } }, {}, function() end, 0)
eq(t2, 0, "unknown adds nothing"); eq(u2, 1, "unknown counted")

-- Sources: priority order, fallback, disabled, errors contained
local Src = ns.Sources
local function fake(id, avail, prices, opts)
  opts = opts or {}
  return { id = id, label = id, credit = opts.credit,
    IsAvailable = function() if opts.raiseAvail then error("boom") end return avail end,
    GetQuote = function(itemID) if opts.raise then error("boom") end return prices[itemID] and { minBuyout = prices[itemID] } or nil end }
end
Src.Register(fake("a", true, { [1] = 100 }, { credit = "Prices from A" }))
Src.Register(fake("b", true, { [1] = 200, [2] = 50 }))
Src.Register(fake("c", false, { [3] = 9 }))
Src.Register(fake("d", true, {}, { raise = true }))
local q, id = Src.Lookup(1, { order = { "a", "b" } }, 0)
eq(id, "a", "first source wins"); eq(q.minBuyout, 100, "first price"); eq(q.source, "a", "quote names source")
q, id = Src.Lookup(2, { order = { "a", "b" } }, 0)
eq(id, "b", "falls back to next source")
q, id = Src.Lookup(1, { order = { "b", "a" } }, 0)
eq(id, "b", "user order respected")
q, id = Src.Lookup(1, { order = { "a", "b" }, disabled = { a = true } }, 0)
eq(id, "b", "disabled skipped")
eq(Src.Lookup(3, {}, 0), nil, "unavailable source skipped")
eq(Src.Lookup(9, { order = { "d" } }, 0), nil, "raising source contained")
local ord = Src.Ordered({ "zz", "c", "a" })
eq(table.concat(ord, ","), "c,a,b,d", "unknown dropped, new appended")
eq(table.concat(Src.Credits({ order = { "a" } }), "|"), "Prices from A", "credits of used sources")
eq(#Src.Credits({ disabled = { a = true } }), 0, "no credit when disabled")
eq(Src.CreditText({ order = { "a" } }), "Prices from A", "credit text for a window header")
eq(Src.CreditText({ disabled = { a = true } }), "", "no credit text when no source asks for one")

-- Market: sale and buy basis, cache
ns.db = { settings = { sources = { order = { "a", "b" }, disabled = {} } } }
local M = ns.Market
local mq = M.Quote(2, 1000)
eq(mq.source, "b", "market quote source"); eq(mq.state, "historical", "no update time is historical")
eq(M.SalePrice({ minBuyout = 5, median = 7 }, "median"), 7, "sale median"); eq(M.SalePrice({ median = 7 }, "minBuyout"), 7, "sale fallback")
local bp, how = M.BuyPrice({ median = 7 }); eq(bp, 7, "buy median"); eq(how, "median", "buy labelled estimate")
eq(M.BuyPrice(nil), nil, "buy nil")
eq(M.Quote("x", 0), nil, "non-number id")

-- Config: defaults, keeps player choices, reset per module, corrupt db
local Cfg = ns.Config
local db = Cfg.Load(nil)
eq(db.schema, Cfg.SCHEMA, "schema set"); eq(db.settings.profit.feeBps, 500, "default fee")
db.settings.profit.feeBps = 1500; db.settings.sources.order = { "auctionator" }
db = Cfg.Load(db)
eq(db.settings.profit.feeBps, 1500, "player value kept"); eq(#db.settings.sources.order, 1, "order not merged")
eq(db.settings.profit.listMode, "percent", "missing key filled")
eq(Cfg.Reset(db, "profit"), true, "reset ok"); eq(db.settings.profit.feeBps, 500, "reset restores"); eq(#db.settings.sources.order, 1, "reset leaves other modules")
eq(Cfg.Reset(db, "nope"), false, "reset unknown")
eq(type(Cfg.Load("garbage").settings), "table", "corrupt db replaced")
local old = Cfg.Load({ schema = 1, settings = { appearance = { opacity = 0.92 } } })
eq(old.settings.appearance.opacity, 1, "old see-through default migrated to solid"); eq(old.schema, Cfg.SCHEMA, "schema bumped")
local sv = Cfg.Load({ schema = 3, scan = { at = 1, items = {}, under = { [7] = { 1, 2, 3 } } },
  byMarket = { ["PvP/Horde"] = { scan = { at = 2, under = {} } } } })
eq(sv.scan.under, nil, "old under-vendor listings dropped"); eq(sv.scan.at, 1, "rest of the scan kept")
eq(sv.byMarket["PvP/Horde"].scan.under, nil, "dropped in other markets too")
eq(old.settings.tooltip.categories.crate, true, "crates priced by us now")
eq(Cfg.Load({ schema = 1, settings = { appearance = { opacity = 0.5 } } }).settings.appearance.opacity, 0.5, "chosen opacity kept")
eq(Cfg.Load({ schema = 4, settings = { appearance = { panelWidth = 300 } } }).settings.appearance.panelWidth, 340, "old recipe panel width widened")
eq(Cfg.Load({ schema = 4, settings = { appearance = { panelWidth = 360 } } }).settings.appearance.panelWidth, 360, "other panel width kept")
Cfg.DEFAULTS.profit.feeBps = 500; eq(Cfg.DEFAULTS.sources.order[1], "ahledger", "defaults not mutated")

-- Adapters against stubbed addon APIs
Src._Reset()
_G.AHledgerAPI = { VERSION = 1, CREDIT = "Prices from AHledger (ahledger.com)",
  GetMarket = function() return "forever/pvp/horde/us" end, GetMarketLabel = function() return "PvP Horde (US)" end,
  GetPrice = function(id) if id == 2589 then return { median = 220, minBuyout = 205, quantity = 384, soldPerDay = 600, updated = 900, snapshot = false, market = "forever/pvp/horde/us" } end end }
_G.Auctionator = { API = { v1 = {
  GetAuctionPriceByItemID = function(caller, id) if type(id) ~= "number" then error("usage") end return id == 4306 and 333 or nil end,
  GetAuctionAgeByItemID = function(caller, id) return 2 end } } }
_G.AuxForeverAPI = { version = 1, IsReady = function() return true end,
  GetLatestPrice = function(id) if id == 2592 then return 150, 0 end end, GetUsualPrice = function(id) if id == 2592 then return 140, 1 end end }
for _, f in ipairs({ "Core/Integrations/AHledgerSource.lua", "Core/Integrations/AuctionatorSource.lua", "Core/Integrations/AuxForeverSource.lua" }) do
  assert(loadfile(f))("MerchantsEye", ns)
end
local s = { order = { "ahledger", "auctionator", "auxforever" } }
q, id = Src.Lookup(2589, s, 1000)
eq(id, "ahledger", "ahl adapter"); eq(q.quantity, 384, "ahl qty"); eq(q.marketLabel, "PvP Horde (US)", "ahl label")
q, id = Src.Lookup(4306, s, 1000000)
eq(id, "auctionator", "atr fallback"); eq(q.minBuyout, 333, "atr price"); eq(q.updated, 1000000 - 2 * 86400, "atr age")
q, id = Src.Lookup(2592, s, 1000000)
eq(id, "auxforever", "aux fallback"); eq(q.median, 150, "aux latest"); eq(q.median7d, 140, "aux usual")
_G.AHledgerAPI.VERSION = 2
eq(Src.IsAvailable("ahledger"), false, "unknown AHledger API version refused")
_G.AHledgerAPI = nil
eq(Src.IsAvailable("ahledger"), false, "missing AHledger")
eq(Src.Lookup(2589, s, 0), nil, "no ahl, no price")


-- Vendor flips: shaped like Aj's throwing axe (bought cheap at a vendor, sold for 9s 90c each).
do
  local VD = ns.VendorDeals
  local axe = VD.Evaluate({ vendor = 20, quote = { minBuyout = 990, median = 1100, soldPerDay = 3, quantity = 4 },
    feeBps = 500, minProfit = 100, minPerDay = 1, stack = 1 })
  eq(axe.sale, 990, "flip sells at the lower of lowest and median")
  eq(axe.fee, 49, "flip cut 5%")
  eq(axe.profit, 990 - 49 - 20, "flip profit per unit")
  eq(axe.deal, true, "axe is a deal")
  eq(axe.suggest, 1, "suggest capped by stack size")
  eq(axe.crowded, false, "4 listed at 3 a day is not crowded")
  local med = VD.Evaluate({ vendor = 20, quote = { minBuyout = 5000, median = 600, soldPerDay = 10 }, feeBps = 0 })
  eq(med.sale, 600, "median used when below a high lowest listing")
  eq(med.suggest, 10, "suggest a day's sales")
  local small = VD.Evaluate({ vendor = 100, quote = { minBuyout = 150, soldPerDay = 50 }, feeBps = 500, minProfit = 100 })
  eq(small.deal, nil, "under 1s profit is not marked"); eq(small.why, "under the minimum profit", "why small")
  eq(small.profit, 150 - 7 - 100, "small profit still computed for the tooltip")
  local slow = VD.Evaluate({ vendor = 10, quote = { minBuyout = 5000, soldPerDay = 0.2 }, feeBps = 500, minPerDay = 1 })
  eq(slow.deal, nil, "slow seller not marked"); eq(slow.suggest, 1, "slow seller: list one")
  local unknown = VD.Evaluate({ vendor = 10, quote = { minBuyout = 5000 }, feeBps = 500, minPerDay = 1, paceless = false })
  eq(unknown.why, "sales pace unknown", "unknown pace not marked when a source gives paces")
  local alone = VD.Evaluate({ vendor = 10, quote = { minBuyout = 5000 }, feeBps = 500, minPerDay = 1, paceless = true })
  eq(alone.deal, true, "no pace source at all: an unknown pace is not held against a flip")
  eq(alone.suggest, nil, "no pace source: no quantity suggested")
  local any = VD.Evaluate({ vendor = 10, quote = { minBuyout = 5000 }, feeBps = 500, minPerDay = 0 })
  eq(any.deal, true, "minPerDay 0 accepts unknown pace")
  local crowd = VD.Evaluate({ vendor = 10, quote = { minBuyout = 5000, soldPerDay = 2, quantity = 40 }, feeBps = 500 })
  eq(crowd.crowded, true, "40 listed at 2 a day is crowded")
  local loss = VD.Evaluate({ vendor = 1000, quote = { minBuyout = 500, soldPerDay = 5 }, feeBps = 500 })
  eq(loss.profit < 0 and loss.deal == nil, true, "loss not marked")
  eq(VD.Evaluate({ vendor = 10, quote = nil }), nil, "no quote, no flip")
  eq(VD.Evaluate({ vendor = nil, quote = { minBuyout = 5 } }), nil, "no vendor price, no flip")
  local m = function(c) return C.Format(c) end
  local L = VD.Lines(axe, m, 5)
  eq(L[1].left .. "=" .. L[1].right, "Flip on the AH=+9s 21c each", "flip line")
  eq(L[2].left, "Sells at 9s 90c, less 49c cut (5%)", "flip detail line")
  eq(L[3].left, "List about 1 at a time", "flip quantity line")
  eq(VD.Lines(crowd, m)[3].left, "List about 2 at a time (crowded: 40 listed)", "crowded line")
  eq(VD.Lines(loss, m)[1].right, "-5s 25c each", "loss line"); eq(VD.Lines(loss, m)[1].tone, "bad", "loss tone")
  eq(VD.Lines(unknown, m)[3].left, "Sales pace unknown: list one and see", "unknown pace line")
  -- Aj's trap: the cheap listings sold out, two overpriced ones are left
  local spike = VD.Evaluate({ vendor = 100, quote = { minBuyout = 5000, median = 5200, median7d = 900, quantity = 2, soldPerDay = 6 },
    feeBps = 500, minProfit = 100 })
  eq(spike.sale, 900, "spike priced at the 7-day median"); eq(spike.warn, "spike", "spike warned")
  eq(spike.profit, 900 - 45 - 100, "spike profit at the usual price")
  local SL = VD.Lines(spike, m, 5)
  eq(SL[2].left, "Price spike: listed 50s 00c, usually 9s 00c", "spike line"); eq(SL[2].tone, "bad", "spike tone")
  local thin = VD.Evaluate({ vendor = 100, quote = { minBuyout = 1000, median30d = 1100, quantity = 2, soldPerDay = 6 }, feeBps = 500 })
  eq(thin.warn, "thin", "thin market warned"); eq(thin.sale, 1000, "thin keeps the lower listing")
  eq(VD.Lines(thin, m)[2].left, "Only 2 listed: one sale can move the price", "thin line")
  local fine = VD.Evaluate({ vendor = 100, quote = { minBuyout = 1000, median7d = 950, quantity = 40, soldPerDay = 60 }, feeBps = 500 })
  eq(fine.warn, nil, "normal market, no warning"); eq(fine.sale, 1000, "normal price")
  local up = VD.Evaluate({ vendor = 100, quote = { minBuyout = 1000, median7d = 600, quantity = 40, soldPerDay = 60 }, feeBps = 500 })
  eq(up.warn, "spike", "spike with plenty listed still warned"); eq(up.sale, 600, "held to the usual")
end

-- Vendor flips at merchants you have visited (Vendor Flips tab)
do
  local VF = ns.VendorFlips
  -- id -> quote: wool sells 30 a day, silk 25, linen makes under 1s, the bandage barely sells
  local quotes = {
    [2592] = { minBuyout = 240, median = 250, soldPerDay = 30, quantity = 100 },
    [4306] = { minBuyout = 610, median = 640, soldPerDay = 25, quantity = 300 },
    [2589] = { minBuyout = 95, median = 100, soldPerDay = 40, quantity = 900 },
    [6001] = { minBuyout = 3500, median = 3600, soldPerDay = 0.5, quantity = 20 },
    [13444] = { minBuyout = 68500, median = 70000, soldPerDay = 7, quantity = 40 },
  }
  local merchants = {
    farley = { name = "Innkeeper Farley", zone = "Elwynn Forest", map = 1429, x = 0.4378, y = 0.6562, t = 100,
      offers = { [2589] = { p = 10 }, [2592] = { p = 50 }, [4306] = { p = 200 }, [9999] = { p = 5 } } },
    danil = { name = "Brother Danil", zone = "Elwynn Forest", map = 1429, x = 0.47, y = 0.41,
      offers = { [2592] = { p = 45 }, [6001] = { p = 900 } } },
    qm = { name = "Quartermaster", zone = "Eastern Plaguelands", map = 1423,
      offers = { [13444] = { p = 40000, limited = true, n = 3 } } },
    soldout = { name = "Sold Out", zone = "Eastern Plaguelands",
      offers = { [13444] = { p = 41000, limited = true, n = 0 } } },
    nowhere = { name = "Wandering Trader", offers = { [4306] = { p = 300 } } },
    broken = { name = "Old row" },
  }
  local opts = { quote = function(id) return quotes[id] end, feeBps = 500, minProfit = 100, minPerDay = 1,
    stack = function(id) return id == 13444 and 5 or 200 end }
  local rows = VF.List(merchants, opts)
  eq(#rows, 6, "flips: every merchant's passing offers, nothing for linen, the slow bandage or unpriced items")
  local function find(list, who, id) for _, r in ipairs(list) do if r.merchant == who and r.id == id then return r end end end
  eq(find(rows, "Innkeeper Farley", 2589), nil, "flips: under the minimum profit left out")
  eq(find(rows, "Brother Danil", 6001), nil, "flips: a slow seller left out")
  local w1, w2 = find(rows, "Innkeeper Farley", 2592), find(rows, "Brother Danil", 2592)
  eq(w1 ~= nil and w2 ~= nil, true, "flips: two merchants selling wool are two rows")
  eq(w1.profit, 240 - 12 - 50, "flips: profit after the cut at Farley"); eq(w2.profit, 240 - 12 - 45, "flips: cheaper at Danil")
  eq(w1.qty, 30, "flips: list a day's sales"); eq(w1.value, (240 - 12 - 50) * 30, "flips: a day's worth")
  eq(w1.key ~= w2.key, true, "flips: each merchant's row has its own key")
  eq(rows[1].merchant, "Quartermaster", "flips: biggest day's worth first")
  local qm = find(rows, "Quartermaster", 13444)
  eq(qm.limited, true, "flips: limited stock kept"); eq(qm.stock, 3, "flips: stock left")
  eq(qm.qty, 3, "flips: no more than the merchant had (5 a day, 3 in stock)")
  local so = find(rows, "Sold Out", 13444)
  eq(so.stock, 0, "flips: sold out still listed"); eq(so.qty, 1, "flips: sold out counts one")
  for i = 2, #rows do
    if rows[i - 1].value < rows[i].value then eq(false, true, "flips: sorted by a day's worth") end
  end
  -- What you already have up comes off the quantity to buy
  local lrows = VF.List(merchants, { quote = opts.quote, feeBps = 500, minProfit = 100, minPerDay = 1, stack = opts.stack,
    listed = function(id) return id == 2592 and 12 or id == 4306 and 40 or 0 end })
  local lw = find(lrows, "Innkeeper Farley", 2592)
  eq(lw.qty, 18, "flips: a day's sales (30) less the 12 you have up"); eq(lw.mine, 12, "flips: your listed count kept")
  eq(lw.value, (240 - 12 - 50) * 18, "flips: the day's worth counts only what to buy")
  local ls = find(lrows, "Innkeeper Farley", 4306)
  eq(ls.qty, 0, "flips: more than a day's sales up: none to buy")
  local found = false
  for _, t in ipairs(VF.Warnings(ls, function(v) return tostring(v) end)) do if t:find("already have 40", 1, true) then found = true end end
  eq(found, true, "flips: says you already have some up")
  -- Old prices: a quote whose listings are over a day old is still a flip, but says so
  local oldQ = { minBuyout = 240, median = 250, soldPerDay = 30, quantity = 100, state = "historical", updated = 1 }
  local od = ns.VendorDeals.Evaluate({ vendor = 50, quote = oldQ, feeBps = 500 })
  eq(od.deal, true, "old prices: still a deal"); eq(od.old, true, "old prices: marked")
  eq(ns.VendorDeals.OldText(od):find("^Prices from") ~= nil, true, "old prices: says how old")
  eq(ns.VendorDeals.OldText({ old = true }), "Prices are an old snapshot", "old snapshot without a time")
  eq(ns.VendorDeals.Evaluate({ vendor = 50, quote = quotes[2592], feeBps = 500 }).old, nil, "fresh quote: not marked")
  -- This zone
  local here = VF.List(merchants, { quote = opts.quote, feeBps = 500, minProfit = 100, minPerDay = 1, here = { map = 1429, zone = "Elwynn Forest" } })
  eq(#here, 3, "flips: this zone only (Farley's wool and silk, Danil's wool)")
  eq(VF.InZone(merchants.soldout, { map = 1423, zone = "eastern plaguelands" }), true, "flips: no map saved, zone name decides")
  eq(VF.InZone(merchants.qm, { map = 1429, zone = "Eastern Plaguelands" }), false, "flips: map IDs decide when both have one")
  eq(VF.InZone(merchants.nowhere, { map = 1429, zone = "Elwynn Forest" }), false, "flips: a merchant with no place is in no zone")
  eq(VF.InZone(merchants.farley, {}), false, "flips: the player's zone unknown")
  eq(#VF.List(merchants, { quote = opts.quote, here = { zone = "Nowhere" } }), 0, "flips: nothing in another zone")
  eq(#VF.List({}, opts), 0, "flips: no merchants, no rows")
  -- Places and warnings
  eq(VF.Place(w1), "Elwynn Forest 43.8, 65.6", "flips: zone and coordinates")
  eq(VF.Place(so), "Eastern Plaguelands", "flips: no coordinates, the zone alone")
  eq(VF.Place(find(rows, "Wandering Trader", 4306)), nil, "flips: no place at all")
  local m = function(c) return C.Format(c) end
  eq(table.concat(VF.Warnings(qm, m), "|"), "Limited stock: 3 left when you were there.", "flips: stock warning")
  eq(VF.Warnings(so, m)[1], "Limited stock: sold out when you were there. It comes back over time.", "flips: sold out warning")
  eq(#VF.Warnings(w1, m), 0, "flips: nothing to warn about")
  local spiky = VF.List({ s = { name = "S", offers = { [1] = { p = 100 } } } },
    { quote = function() return { minBuyout = 5000, median = 5200, median7d = 900, quantity = 2, soldPerDay = 6 } end, feeBps = 500 })[1]
  eq(VF.Warnings(spiky, m)[1], "Price spike: listed at 50s 00c, usually 9s 00c. Profit is counted at the usual price.", "flips: spike warning")
  local unknown = VF.List({ u = { name = "U", offers = { [1] = { p = 100 } } } },
    { quote = function() return { minBuyout = 5000 } end, feeBps = 500, minPerDay = 0 })[1]
  eq(unknown.qty, 1, "flips: unknown pace lists one"); eq(VF.Warnings(unknown, m)[1], "Sales pace unknown: list one and see.", "flips: unknown pace warning")
end
-- ForeverDB as a source of merchants not visited yet (hand-written fixture in its table shapes)
do
  local FM, VF = ns.ForeverMerchants, ns.VendorFlips
  local D = {
    vend = { [2592] = { 295, 1351, 3000 }, [4306] = { 295, 4000 }, [8831] = { 295 }, [999] = { 1351 } },
    vp = { [295] = { [2592] = { 100, 2 } } },                      -- 1s for 2: 50c each
    vendx = { [1351] = { [2592] = { p = 9, s = 200 } }, [5000] = { [4306] = { p = 150, s = 1 } } },
    npc = { [295] = { "Innkeeper Farley", "Innkeeper", 30, 30, 0 }, [1351] = { "Brother Danil" }, [3000] = { "Horde Trader" },
      [4000] = { "Wanderer" }, [5000] = { "Far Trader" } },
    nfac = { [295] = "A", [1351] = "AH", [3000] = "H", [4000] = "AH", [5000] = "A" },
    spm = { c295 = { [1453] = { 100, 200 }, [1429] = { 438, 656, 440, 660 } }, c1351 = { [1453] = { 500, 500 } } },
    spw = { c4000 = { { 0, -9000, 400 } } },
    umap = { [1429] = { "Elwynn Forest", 1415, 3 }, [1453] = { "Stormwind City", 1415, 3 }, [77] = { "Converted", 1415, 3 } },
  }
  local recorded = { [4306] = 210 }
  local opts = { faction = "Alliance", price = function(id) return recorded[id] end, here = { map = 1429 } }
  local fm = FM.Merchants(D, opts)
  local keys = {}
  for k in pairs(fm) do keys[#keys + 1] = k end
  table.sort(keys)
  eq(table.concat(keys, ","), "1351,295,4000,5000", "fdb: merchants friendly to the faction only")
  eq(fm["295"].name, "Innkeeper Farley", "fdb: name"); eq(fm["295"].npc, 295, "fdb: npc id")
  eq(fm["295"].offers[2592].p, 50, "fdb: vp price per unit"); eq(fm["1351"].offers[2592].p, 1, "fdb: vendx price per unit, rounded up")
  eq(fm["295"].offers[4306].p, 210, "fdb: no listed price: the one you recorded elsewhere")
  eq(fm["295"].offers[8831], nil, "fdb: no price anywhere: left out")
  eq(fm["1351"].offers[999], nil, "fdb: unpriced item left out")
  eq(fm["5000"].offers[4306].p, 150, "fdb: a vendx merchant missing from vend still counts")
  eq(fm["295"].offers[2592].src, "foreverdb", "fdb: offers marked")
  eq(fm["295"].map, 1429, "fdb: the spot in this zone first"); eq(fm["295"].x, 0.438, "fdb: 0-1000 scale"); eq(fm["295"].y, 0.656, "fdb: y")
  eq(fm["295"].zone, "Elwynn Forest", "fdb: zone name from its map table")
  eq(fm["1351"].map, 1453, "fdb: else its only map"); eq(fm["4000"].map, nil, "fdb: world spot without the game's converter: no place")
  eq(fm["4000"].t, nil, "fdb: never visited")
  local far = FM.Merchants(D, { faction = "Alliance", price = opts.price, here = { map = 1 },
    mapName = function(m) return m == 77 and "Converted Zone" or nil end,
    worldToMap = function(c, x, y) if c == 0 and x == -9000 then return 77, 0.25, 0.75 end end })
  eq(far["295"].map, 1429, "fdb: elsewhere, the lowest-numbered map")
  eq(far["4000"].map, 77, "fdb: world spot converted"); eq(far["4000"].zone, "Converted Zone", "fdb: the game's map name first")
  eq(far["4000"].x, 0.25, "fdb: converted x")
  eq(next(FM.Merchants(D, { faction = "Neutral" })), nil, "fdb: no faction, nothing")
  eq(next(FM.Merchants(nil, opts)), nil, "fdb: no table, nothing")
  eq(FM.Merchants(D, { faction = "Horde", price = function() return 40 end })["3000"] ~= nil, true, "fdb: Horde sees the Horde trader")
  -- Merging with what you recorded: your offers win item by item, ForeverDB's others stay.
  local visited = {
    ["295"] = { name = "Innkeeper Farley", npc = 295, t = 100, offers = { [2592] = { p = 60 }, [13444] = { p = 40000, limited = true, n = 2 } } },
    ["Brother Danil@1453"] = { name = "Brother Danil", zone = "Stormwind City", map = 1453, t = 200, offers = { [2592] = { p = 3 } } },
    ["777"] = { name = "Elsewhere", npc = 777, t = 300, offers = { [1] = { p = 1 } } },
  }
  local all = FM.Merge(visited, fm)
  local f = all["295"]
  eq(f.offers[2592].p, 60, "merge: your price wins"); eq(f.offers[2592].src, nil, "merge: and is yours")
  eq(f.offers[4306].src, "foreverdb", "merge: ForeverDB's other items stay"); eq(f.offers[13444].limited, true, "merge: your stock kept")
  eq(f.t, 100, "merge: visited"); eq(f.map, 1429, "merge: no place of yours: ForeverDB's")
  eq(all["1351"], nil, "merge: matched by name and zone, ForeverDB's copy dropped")
  eq(all["Brother Danil@1453"].offers[2592].p, 3, "merge: by name, your price"); eq(all["Brother Danil@1453"].npc, 1351, "merge: gains the NPC ID")
  eq(all["777"].name, "Elsewhere", "merge: merchants only you know stay"); eq(all["4000"].name, "Wanderer", "merge: ForeverDB-only merchants stay")
  eq(fm["295"].offers[13444], nil, "merge: ForeverDB's table untouched")
  local rows = VF.List(all, { quote = function(id) return ({ [2592] = { minBuyout = 240, soldPerDay = 30, quantity = 100 },
    [4306] = { minBuyout = 610, soldPerDay = 25, quantity = 100 } })[id] end, feeBps = 500 })
  local marks = {}
  for _, r in ipairs(rows) do marks[#marks + 1] = r.merchant .. ":" .. r.id .. (r.fdb and "*" or "") end
  table.sort(marks)
  eq(table.concat(marks, ","), "Brother Danil:2592,Far Trader:4306*,Innkeeper Farley:2592,Innkeeper Farley:4306*,Wanderer:4306*",
    "flips: rows from ForeverDB marked")
end

-- Ledger: two axes bought at a vendor for 1s each and sold on the AH for 19s 80c (98c cut)
do
  local LG = ns.Ledger
  local led = LG.New({})
  LG.Add(led, { t = 100, kind = "buy", src = "vendor", id = 7, name = "Weighted Throwing Axe", qty = 2, total = 200 })
  LG.Add(led, { t = 200, kind = "sell", src = "ah", name = "Weighted Throwing Axe", qty = 2, total = 1980, fee = 98 })
  LG.Add(led, { t = 300, kind = "sell", src = "ah", name = "Linen Cloth", qty = 20, total = 400, fee = 20 })
  eq(LG.Add(led, { t = 1, kind = "buy", name = "x", qty = 0, total = 5 }), nil, "zero quantity refused")
  local sum = LG.Summary(led)
  eq(#sum, 2, "two items"); eq(sum[1].name, "Linen Cloth", "newest first")
  local axe = LG.ForItem(led, 7)
  eq(axe.bought, 2, "axe bought"); eq(axe.spent, 200, "axe spent"); eq(axe.sold, 2, "axe sold")
  eq(axe.avgCost, 100, "axe avg cost"); eq(axe.avgSale, 990, "axe avg sale")
  eq(axe.profit, 1980 - 98 - 200, "axe profit"); eq(axe.costKnown, true, "axe cost known")
  eq(LG.ForItem(led, nil, "weighted throwing axe").id, 7, "found by name, id from the vendor buy")
  local linen = LG.ForItem(led, nil, "Linen Cloth")
  eq(linen.costKnown, false, "farmed: no cost"); eq(linen.profit, 380, "farmed profit is net sales")
  local tot = LG.Totals(sum)
  eq(tot.spent, 200, "total spent"); eq(tot.earned, 1882 + 380, "total earned"); eq(tot.profit, 1682 + 380, "total profit")
  eq(#LG.Summary(led, 250), 1, "period filter")
  -- a period that starts after the buy still charges it: the axes cost 1s each whenever bought
  do
    local lp = LG.New({})
    LG.Add(lp, { t = 100, kind = "buy", src = "vendor", id = 7, name = "Weighted Throwing Axe", qty = 2, total = 200 })
    LG.Add(lp, { t = 1000, kind = "sell", src = "ah", name = "Weighted Throwing Axe", qty = 2, total = 1980, fee = 98 })
    local p = LG.Summary(lp, 500)[1]
    eq(p.bought, 0, "period: nothing bought in it"); eq(p.costKnown, true, "period: cost known from the earlier buy")
    eq(p.avgCost, 100, "period: average paid, all buys"); eq(p.profit, 1980 - 98 - 200, "period: profit 16s 82c, not the whole 18s 82c sale")
    eq(LG.Totals(LG.Summary(lp, 500)).profit, ns.Report.Build(lp, { from = 500, to = 2000 }).totals.profit, "period: By item totals agree with the Summary tab")
    -- bought at two prices: 2 at 1s, then 2 at 2s; one sold in the period costs the 1s 50c average
    LG.Add(lp, { t = 1100, kind = "buy", src = "vendor", id = 7, name = "Weighted Throwing Axe", qty = 2, total = 400 })
    LG.Add(lp, { t = 1200, kind = "sell", src = "ah", name = "Weighted Throwing Axe", qty = 1, total = 990, fee = 49 })
    local q = LG.Summary(lp, 1150)[1]
    eq(q.avgCost, 150, "period: average over every buy"); eq(q.profit, 990 - 49 - 150, "period: one sold at the average cost")
  end
  eq(LG.History(led)[1].name, "Linen Cloth", "history newest first"); eq(#LG.History(led, nil, 2), 2, "history limit")
  -- partly sold: cost of only what was sold
  LG.Add(led, { t = 400, kind = "buy", src = "vendor", id = 7, name = "Weighted Throwing Axe", qty = 2, total = 200 })
  eq(LG.ForItem(led, 7).profit, 1980 - 98 - 200, "unsold stock not charged against profit")
  eq(LG.ForItem(led, 99, "nothing"), nil, "unknown item")
  -- ForItem sums only the asked item's trades: the same figures as the whole ledger's Summary,
  -- by id, by name in any case, and on one character's view (costs still from every character)
  do
    local big = LG.New({})
    for i = 1, 300 do
      local n = (i * 7) % 13
      big.entries[#big.entries + 1] = { t = i, kind = i % 3 == 0 and "sell" or "buy", src = i % 2 == 0 and "ah" or "vendor",
        id = n > 0 and n or nil, name = (i % 5 == 0 and "ITEM" or "Item") .. n, qty = 1 + i % 4, total = 10 * i, fee = i % 3 == 0 and i or 0,
        who = i % 2 == 0 and "A-PvE" or "B-PvE" }
    end
    big.failed[1] = { t = 301, reason = "expired", id = 4, name = "item4", qty = 1, deposit = 5, who = "A-PvE" }
    local same = true
    for _, l in ipairs({ big, LG.View(big, "A-PvE") }) do
      local by = {}
      for _, s in ipairs(LG.Summary(l)) do by[s.name:lower()] = s end
      for n = 0, 12 do
        local want, got = by["item" .. n], LG.ForItem(l, nil, "item" .. n)
        for _, f in ipairs({ "bought", "spent", "sold", "revenue", "fees", "profit", "avgCost", "failed", "saleRate", "last" }) do
          if (want and want[f]) ~= (got and got[f]) then same = false end
        end
        if n > 0 and (LG.ForItem(l, n) or {}).profit ~= (want and want.profit) then same = false end
      end
    end
    eq(same, true, "ForItem over only its own trades matches the whole Summary")
  end
  -- auctions that came back: kept apart, counted in the sale rate, never as money
  LG.AddFailed(led, { t = 500, reason = "expired", name = "Weighted Throwing Axe", qty = 1 })
  LG.AddFailed(led, { t = 510, reason = "cancelled", name = "Weighted Throwing Axe" })
  eq(LG.AddFailed(led, { t = 1, reason = "lost", name = "x" }), nil, "unknown reason refused")
  local ax2 = LG.ForItem(led, 7)
  eq(ax2.failed, 2, "two came back"); eq(ax2.expired, 1, "one expired"); eq(ax2.ahSales, 1, "one AH sale")
  eq(math.floor(ax2.saleRate * 100 + 0.5), 33, "sold 1 of 3"); eq(ax2.profit, 1980 - 98 - 200, "failed auctions cost no profit")
  eq(#LG.Failed(led, 505), 1, "failed since"); eq(LG.Failed(led)[1].reason, "cancelled", "failed newest first")
  local frep = ns.Report.Build(led, { from = 0, to = 600 })
  eq(LG.AddExpense(led, { t = 1, kind = "bribe", total = 5 }), nil, "unknown expense refused")
  LG.AddExpense(led, { t = 550, kind = "repair", total = 400 }); LG.AddExpense(led, { t = 560, kind = "postage", total = 30 })
  local ex = LG.Expenses(led, 555)
  eq(ex.total, 30, "expenses since"); eq(LG.Expenses(led).repair, 400, "repairs total")
  eq(frep.totals.depositsLost, 0, "no deposit known on those: nothing counted lost")
  LG.AddFailed(led, { t = 520, reason = "expired", name = "Weighted Throwing Axe", qty = 1, deposit = 35, depositExact = true })
  eq(LG.ForItem(led, 7).depositsLost, 35, "item: deposit lost on what came back")
  eq(LG.ForItem(led, 7).profit, 1980 - 98 - 200, "item profit is still what the sales made")
  eq(ns.Report.Build(led, { from = 0, to = 600 }).totals.depositsLost, 35, "report: deposits lost")
  eq(ns.Report.Build(led, { from = 0, to = 600 }).totals.deposits, LG.ForItem(led, 7).deposits, "report: deposits paid back with sales kept apart")
  local wrep = ns.Report.Build(led, { from = 0, to = 600 })
  local wf = ns.Report.Waterfall(wrep.totals, LG.Expenses(led, 0, 600))
  eq(wf.gross - wf.cut - wf.costOfSold, wf.trading, "waterfall: gross less cut and cost is the profit on items sold")
  eq(wf.trading - wf.expenses - wf.depositsLost, wf.net, "waterfall: net is after expenses and lost deposits")
  eq(wf.expenses, 430, "waterfall: repairs and postage"); eq(wf.depositsLost, 35, "waterfall: deposits lost")
  eq(wf.gross - wf.costs, wf.net, "waterfall: costs are everything between gross and net")
  eq(ns.Report.Waterfall(wrep.totals, nil).net, wrep.totals.profit - 35, "waterfall: no expenses")
  led.failed[#led.failed] = nil
  eq(frep.totals.expired, 1, "report counts expired"); eq(frep.totals.cancelled, 1, "report counts cancelled"); eq(frep.totals.ahSales, 2, "report AH sales")
  -- mail invoices are counted once
  local base = LG.InvoiceBase("seller", "Weighted Throwing Axe", 1980, 2)
  eq(base, "seller|weighted throwing axe|1980|2", "invoice key leaves the buyer out")
  eq(LG.FirstSight(led, base, 10000, 20000), true, "first sight")
  eq(LG.FirstSight(led, base, 10300, 20100), false, "same mail seen again")
  eq(LG.FirstSight(led, base, 10300, 20100, 1), false, "same mail, the only copy in the mailbox")
  eq(LG.FirstSight(led, base, 10600, 20100, 2), true, "a second identical invoice in the mailbox is its own trade")
  eq(LG.FirstSight(led, base, 10600, 20300, 2), false, "and is not counted again on the next read")
  eq(LG.FirstSight(led, base, 10000 + 3 * 3600, 20200), true, "identical sale hours later is a new mail")
  eq(LG.FirstSight(led, base, 10000, 10000 + 40 * 86400), true, "seen marks expire")

  -- ledgers from before: a blank buyer read and a named read of one mail made two entries
  local function sale(t, name, total) return { t = t, kind = "sell", src = "ah", name = name, qty = 1, total = total, fee = 1, deposit = 1 } end
  local old = LG.New({ entries = { sale(100, "Stiletto", 3035), sale(5000, "Stiletto", 3035), sale(5000, "Stiletto", 3035),
      sale(9000, "Cutlass", 6999), sale(9000, "Cutlass", 6999), sale(20000, "Jambiya", 4699), sale(30000, "Lexicon", 33), sale(31007, "Lexicon", 33),
      { t = 5000, kind = "buy", src = "vendor", name = "Stiletto", qty = 1, total = 401 } },
    seen = { ["seller|stiletto|Bile Bank|3035|1"] = { 100 }, ["seller|stiletto|Hogcraynk Guunhowl|3035|1"] = { 5000 },
      ["seller|stiletto||3035|1"] = { 5000 }, ["seller|cutlass|Abusada Mente|6999|1"] = { 9000 }, ["seller|cutlass||6999|1"] = { 9010 },
      ["seller|jambiya||4699|1"] = { 20000 }, ["seller|lexicon||33|1"] = { 30000 }, ["seller|lexicon|Michael Myers|33|1"] = { 31007 },
      ["fail|expired|banded buckler|1"] = { 7000 } } })
  eq(LG.RepairInvoices(old), 2, "two doubled trades removed")
  eq(#old.entries, 7, "the rest kept")
  local n = 0
  for _, e in ipairs(old.entries) do if e.name == "Stiletto" and e.src == "ah" then n = n + 1 end end
  eq(n, 2, "two Stiletto sales left")
  eq(#old.seen["seller|stiletto|3035|1"], 2, "remembered Stiletto invoices merged")
  eq(old.seen["seller|stiletto||3035|1"], nil, "old keys gone")
  eq(#old.seen["seller|jambiya|4699|1"], 1, "a blank read with no named twin is kept")
  eq(#old.seen["seller|lexicon|33|1"], 2, "reads far apart are separate mails")
  eq(#old.seen["fail|expired|banded buckler|1"], 1, "returned-auction marks untouched")
  eq(LG.RepairInvoices(old), 0, "runs once")
  eq(LG.FirstSight(old, LG.InvoiceBase("seller", "Stiletto", 3035, 1), 5000, 6000), false, "repaired marks still stop a recount")
  -- tooltip lines
  local plainT = function(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local lines = ns.TooltipLines.Build({ minBuyout = 990, updated = 1 }, { level = "detail", now = 1, vendorBuy = 100, vendorSell = 25, trades = axe,
    lines = {}, money = function(c) return C.Format(c) end })
  local all = {}
  for _, l in ipairs(lines) do all[#all + 1] = plainT(l.left) end
  all = table.concat(all, "|")
  eq(all:find("Vendor sells for 1s 00c   pays 25c", 1, true) ~= nil, true, "vendor sells-for line: " .. all)
  eq(all:find("You bought 2 at 1s 00c, sold 2 at 9s 90c", 1, true) ~= nil, true, "ledger line: " .. all)
  eq(all:find("Your profit on them: +16s 82c", 1, true) ~= nil, true, "ledger profit line: " .. all)
  local farmed = ns.TooltipLines.Build(nil, { level = "detail", now = 1, trades = linen, lines = {}, money = function(c) return C.Format(c) end })
  local f = {}
  for _, l in ipairs(farmed) do f[#f + 1] = plainT(l.left) end
  eq(table.concat(f, "|"):find("You sold 20 at 20c|Your sales after the cut: +3s 80c", 1, true) ~= nil, true, "farmed lines: " .. table.concat(f, "|"))
end


-- Craft or buy, skill-ups, crafts you can make now
do
  local CR = ns.Crafting
  local cob = CR.CraftOrBuy({ materialCost = 1000, items = 5 }, 500)
  eq(cob.buyTotal, 2500, "buy total"); eq(cob.saving, 1500, "crafting saves"); eq(cob.cheaper, "craft", "craft cheaper")
  eq(CR.CraftOrBuy({ materialCost = 1000, items = 1 }, 400).cheaper, "buy", "buying cheaper")
  eq(CR.CraftOrBuy({ partialMaterialCost = 10 }, 400), nil, "no craft-or-buy on a partial cost")
  eq(CR.CraftOrBuy({ materialCost = 10 }, nil), nil, "no craft-or-buy without a buy price")
  eq(CR.SkillUp(0), "Skill-up every craft (orange)", "orange"); eq(select(2, CR.SkillUp(3)), "missing", "gray tone")
  eq(CR.SkillUp(nil), nil, "no difficulty")
  eq(CR.CanMake({ { id = 1, qty = 2 }, { id = 2, qty = 1 } }, { [1] = 7, [2] = 5 }), 3, "can make limited by the scarcest")
  eq(CR.CanMake({ { id = 1, qty = 2 } }, {}), 0, "can make none"); eq(CR.CanMake({}, {}), nil, "no reagents")
end


-- Bag appraisal
do
  local AP = ns.Appraisal
  local o = { feeBps = 500, minGain = 100 }
  local ah = AP.Classify({ id = 1, name = "Ore", count = 20, sell = 5, quote = { minBuyout = 100, median = 120, soldPerDay = 50 } }, o)
  eq(ah.group, "ah", "sells on the AH"); eq(ah.ahUnit, 95, "AH unit after cut"); eq(ah.value, 1900, "AH stack value")
  local close = AP.Classify({ id = 2, name = "Cloth", count = 1, sell = 90, quote = { minBuyout = 100, soldPerDay = 50 } }, o)
  eq(close.group, "vendor", "AH barely beats the vendor"); eq(close.value, 90, "vendor value"); eq(close.why, "AH barely beats the vendor", "why close")
  eq(AP.Classify({ id = 3, name = "Sword", count = 1, sell = 500, bound = true, quote = { minBuyout = 9000, soldPerDay = 5 } }, o).group, "vendor", "soulbound goes to the vendor")
  eq(AP.Classify({ id = 4, name = "Rock", count = 1 }, o).group, "none", "no value anywhere")
  eq(AP.Classify({ id = 5, name = "Gem", count = 1, sell = 1, quote = { minBuyout = 9000, soldPerDay = 0 } }, o).why, "no recent sales", "dead market")
  eq(AP.Classify({ id = 5, name = "Gem", count = 1, sell = 1, quote = { minBuyout = 9000 } }, o).group, "vendor", "unknown pace not sold by default")
  eq(AP.Classify({ id = 5, name = "Gem", count = 1, sell = 1, quote = { minBuyout = 9000 } }, { allowUnknownPace = true }).group, "ah", "unknown pace allowed")
  eq(AP.Classify({ id = 6, name = "Herb", count = 3, sell = 2, keep = true, quote = { minBuyout = 50 } }, o).group, "keep", "list items kept")
  local slow = AP.Classify({ id = 7, name = "Bolt", count = 200, sell = 5, quote = { minBuyout = 100, soldPerDay = 4, quantity = 50 } }, o)
  eq(slow.group, "ah", "slow stack still worth most on the AH"); eq(slow.slowDays, 50, "but takes ~50 days of sales")
  eq(slow.why:find("about 50 days of sales", 1, true) ~= nil, true, "and says so")
  eq(AP.Classify({ id = 7, name = "Bolt", count = 20, sell = 5, quote = { minBuyout = 100, soldPerDay = 4, quantity = 50 } }, o).slowDays, nil, "five days of sales is fine")
  local old = AP.Classify({ id = 1, name = "Ore", count = 20, sell = 5, quote = { minBuyout = 100, median = 120, soldPerDay = 50, state = "historical", updated = 1 } }, o)
  eq(old.why:find("prices from", 1, true) ~= nil, true, "old prices said in the why")
  local all = AP.Appraise({ { id = 1, name = "Ore", count = 20, sell = 5, quote = { minBuyout = 100, soldPerDay = 50 } },
    { id = 2, name = "Cloth", count = 1, sell = 90, quote = { minBuyout = 100, soldPerDay = 50 } },
    { id = 7, name = "Junk", count = 2, sell = 300 } }, o)
  eq(#all.groups.ah, 1, "one AH item"); eq(#all.groups.vendor, 2, "two vendor items")
  eq(all.groups.vendor[1].item.name, "Junk", "sorted by value"); eq(all.totals.vendor, 690, "vendor total")
end

-- Restock: vendor flips from the ledger
do
  local RS, LG = ns.Restock, ns.Ledger
  local led = LG.New({})
  LG.Add(led, { t = 1, kind = "buy", src = "vendor", id = 7, name = "Weighted Throwing Axe", qty = 2, total = 200 })
  LG.Add(led, { t = 2, kind = "sell", src = "ah", name = "Weighted Throwing Axe", qty = 2, total = 1980, fee = 98 })
  LG.Add(led, { t = 3, kind = "buy", src = "ah", id = 8, name = "Copper Ore", qty = 10, total = 100 })
  LG.Add(led, { t = 4, kind = "sell", src = "ah", id = 8, name = "Copper Ore", qty = 10, total = 300 })
  local flips = RS.Flips(led)
  eq(#flips, 1, "only vendor-bought, AH-sold items are flips"); eq(flips[1].profit, 1682, "flip profit")
  local deal = { profit = 900, suggest = 3 }
  local list = RS.List(led, { have = function() return 1 end, deal = function() return deal end })
  eq(list[1].target, 3, "target from a day's sales"); eq(list[1].need, 2, "need = target - have"); eq(list[1].due, true, "due")
  list = RS.List(led, { have = function() return 0 end, deal = function() return nil end })
  eq(list[1].target, 1, "default target 1"); eq(list[1].due, false, "not due without a vendor price")
  list = RS.List(led, { have = function() return 0 end, deal = function() return { profit = -5 } end })
  eq(list[1].due, false, "not due when the flip no longer pays")
  list = RS.List(led, { have = function() return 0 end, deal = function() return { profit = 900, perDay = 0 } end })
  eq(list[1].due, false, "not due when it no longer sells"); eq(list[1].unsold, true, "marked as not selling")
  list = RS.List(led, { have = function() return 0 end, deal = function() return { profit = 900 } end })
  eq(list[1].due, true, "unknown pace still due (the merchant marks say list one and see)")
  local ov = { ["weighted throwing axe"] = { target = 10 } }
  eq(RS.List(led, { overrides = ov, have = function() return 4 end, deal = function() return deal end })[1].need, 6, "own target")
  ov["weighted throwing axe"].off = true
  eq(#RS.List(led, { overrides = ov }), 0, "hidden flip left off"); eq(#RS.List(led, { overrides = ov, includeOff = true }), 1, "hidden flip listed when asked")
  -- Some up on the AH: a merchant that always has it is not due; a limited-stock one still is.
  local on = function() return 2 end
  list = RS.List(led, { have = function() return 0 end, deal = function() return deal end, listed = on })
  eq(list[1].due, false, "not due while listed on the AH"); eq(list[1].onAH, true, "marked as on the AH"); eq(list[1].listed, 2, "listed count")
  list = RS.List(led, { have = function() return 0 end, deal = function() return deal end, listed = on, limited = function() return true end })
  eq(list[1].due, true, "limited stock stays due while listed"); eq(list[1].onAH, nil, "limited not marked on AH")
  list = RS.List(led, { have = function() return 0 end, deal = function() return deal end, listed = function() return 0 end })
  eq(list[1].due, true, "due with nothing listed")
  list = RS.List(led, { have = function() return 5 end, deal = function() return deal end, listed = on })
  eq(list[1].onAH, nil, "stocked items are not marked on AH")
  -- Listed: this market's characters, auctions seen within a day
  local H = { ["A-PvP"] = { market = "PvP/Horde", seen = { ah = 1000 }, ah = { [7] = 2, [9] = 1 } },
    ["B-PvP"] = { market = "PvP/Horde", seen = { ah = 2000 }, ah = { [7] = 3 } },
    ["C-PvE"] = { market = "PvE/Alliance", seen = { ah = 2000 }, ah = { [7] = 10 } },
    ["D-PvP"] = { market = "PvP/Horde", seen = { ah = 2000 - 2 * 86400 }, ah = { [7] = 50 } } }
  local l = RS.Listed(H, "PvP/Horde", 3000)
  eq(l[7], 5, "listed across this market's characters"); eq(l[9], 1, "other items counted")
  eq(RS.Listed(H, nil, 3000)[7], 15, "every market without one"); eq(next(RS.Listed(nil, "x", 1)), nil, "no holdings")
end


-- Financial report
do
  local RP, LG = ns.Report, ns.Ledger
  local D = 86400
  local led = LG.New({})
  LG.Add(led, { t = 10 * D + 100, kind = "buy", src = "vendor", id = 7, name = "Axe", qty = 4, total = 400 })
  LG.Add(led, { t = 11 * D + 100, kind = "sell", src = "ah", name = "Axe", qty = 2, total = 1980, fee = 98 })
  LG.Add(led, { t = 11 * D + 200, kind = "buy", src = "ah", id = 8, name = "Ore", qty = 10, total = 1000 })
  LG.Add(led, { t = 12 * D + 100, kind = "sell", src = "ah", id = 8, name = "Ore", qty = 10, total = 800, fee = 40 })
  LG.Add(led, { t = 12 * D + 200, kind = "sell", src = "ah", id = 9, name = "Linen", qty = 20, total = 400, fee = 20 })
  LG.Add(led, { t = 12 * D + 300, kind = "sell", src = "vendor", id = 10, name = "Junk", qty = 1, total = 50 })
  local r = RP.Build(led, { to = 12 * D + 1000 })
  eq(#r.days, 3, "three days from the first trade")
  eq(r.days[1].spent, 400, "day 1 spent"); eq(r.days[1].profit, 0, "nothing sold day 1")
  eq(r.days[2].income, 1882, "day 2 sales after cut"); eq(r.days[2].profit, 1882 - 200, "day 2 profit charges cost of 2 axes")
  eq(r.days[2].spent, 1000, "day 2 spent")
  eq(r.days[3].profit, (760 - 1000) + 380 + 50, "day 3 profit: ore loss, linen and junk")
  eq(r.days[3].running, 1682 - 240 + 430, "running total")
  local t = r.totals
  eq(t.spent, 1400, "total spent includes what sold"); eq(t.income, 1882 + 760 + 380 + 50, "total sales after cut")
  eq(t.costOfSold, 1200, "cost of what sold"); eq(t.profit, 1682 - 240 + 380 + 50, "total profit"); eq(t.fees, 158, "fees")
  near(t.margin, (1682 - 240 + 380 + 50) / 1200 * 100, "return on cost")
  eq(r.stock, 200, "two unsold axes at cost")
  eq(r.kinds.flips.profit, 1682, "flip profit"); eq(r.kinds.resale.profit, -240, "resale loss")
  eq(r.kinds.farmed.profit, 380, "farmed"); eq(r.kinds.vendor.profit, 50, "vendor sales")
  eq(r.top[1].name, "Axe", "best item"); eq(r.worst[1].name, "Ore", "worst item")
  eq(t.bestDay.day, 11, "best day")
  eq(#RP.Build(led, { from = 12 * D, to = 12 * D + 1000 }).days, 1, "period: one day")
  eq(RP.Build(led, { from = 12 * D, to = 12 * D + 1000 }).totals.spent, 0, "period excludes earlier buys from spent")
  eq(RP.Build(led, { from = 12 * D, to = 12 * D + 1000 }).totals.costOfSold, 1000, "but still charges their cost when sold")
  eq(RP.Day(3600, -7200), -1, "local day with a time zone")
  -- gold log
  local log = {}
  eq(RP.RecordGold(log, "A", 10000, 1000), true, "first reading")
  eq(RP.RecordGold(log, "A", 10500, 1500), false, "small change inside the hour updates the last reading")
  eq(log.A[1].m, 10500, "updated in place")
  eq(RP.RecordGold(log, "A", 50000, 1600), true, "big change is a new reading")
  RP.RecordGold(log, "A", 60000, D + 100); RP.RecordGold(log, "B", 5000, D + 200)
  local g = RP.GoldSeries(log, nil, 0, 2 * D + 10)
  eq(g[1].money, 50000, "end of day 0"); eq(g[2].money, 65000, "day 1 sums characters"); eq(g[3].money, 65000, "carried forward")
  eq(RP.GoldSeries(log, "B", 0, 2 * D)[1].money, nil, "no reading yet")
  local gh = RP.GoldSeries(log, nil, 0, 3600 + 10, nil, 3600)
  eq(#gh, 2, "gold by the hour: two hours"); eq(gh[1].money, 50000, "hour 0 ends on the last reading in it")
  -- a day's report by the hour (Today's chart)
  local hr = RP.Build(led, { from = 12 * D, to = 12 * D + 2 * 3600 + 5, hours = true })
  eq(#hr.hours, 3, "three hour buckets"); eq(hr.hours[1].trades, 3, "this morning's trades in the first hour")
  eq(hr.hours[1].running, hr.hours[1].profit, "running total starts at the first hour's profit")
  eq(hr.hours[3].running, hr.totals.profit, "running total ends at the day's profit")
  eq(RP.Build(led, { from = 12 * D, to = 12 * D + 1000 }).hours, nil, "no hours unless asked")
  local ls = LG.LastSold(led)
  eq(ls[8], 12 * D + 100, "last sale of Ore"); eq(ls[7], nil, "Axe sold without an id: not keyed"); eq(ls[10], 12 * D + 300, "vendor sale counts")
  eq(next(LG.LastSold(nil)), nil, "no ledger")
  -- CSV export: oldest first, quoted names, copper, returned auctions and expenses included
  local csvLed = LG.New({})
  LG.Add(csvLed, { t = 200, kind = "sell", src = "ah", id = 8, name = 'Ore, "rich"', qty = 10, total = 800, fee = 40, deposit = 12 })
  LG.Add(csvLed, { t = 100, kind = "buy", src = "vendor", id = 7, name = "Axe", qty = 4, total = 400 })
  LG.AddFailed(csvLed, { t = 300, reason = "expired", name = "Axe", id = 7, qty = 1, deposit = 30 })
  LG.AddExpense(csvLed, { t = 400, kind = "repair", total = 990 })
  local csv, rows = LG.CSV(csvLed, nil, function(t) return "T" .. t end)
  local lines = {}
  for l in csv:gmatch("[^\n]+") do lines[#lines + 1] = l end
  eq(rows, 4, "four rows"); eq(lines[1], LG.CSV_HEADER, "header first")
  eq(lines[2], "T100,buy,vendor,Axe,7,4,400,0,0,", "buy row (no character: recorded before trades were tagged)")
  eq(lines[3], 'T200,sell,auction house,"Ore, ""rich""",8,10,800,40,12,', "quoted name with comma and quotes")
  eq(lines[4], "T300,expired,auction house,Axe,7,1,0,0,30,", "returned auction")
  eq(lines[5], "T400,repair,,Repairs,,,990,0,0,", "expense")
  eq(select(2, LG.CSV(csvLed, 250, function(t) return t end)), 2, "since cuts earlier rows")

  -- One character's view: an alt buys, the main sells; old untagged trades only under all
  local A, M = "Bow Zangas-PvE", "Madd Mind-PvE"
  local cl = LG.New({})
  LG.Add(cl, { t = 10, kind = "buy", src = "vendor", id = 5, name = "Thread", qty = 10, total = 100, who = A })
  LG.Add(cl, { t = 20, kind = "sell", src = "ah", id = 5, name = "Thread", qty = 10, total = 300, fee = 15, who = M })
  LG.Add(cl, { t = 30, kind = "sell", src = "vendor", id = 6, name = "Linen", qty = 1, total = 50 }) -- untagged, older data
  LG.AddFailed(cl, { t = 40, reason = "expired", name = "Thread", id = 5, qty = 1, deposit = 7, who = M })
  LG.AddExpense(cl, { t = 50, kind = "repair", total = 90, who = A })
  LG.AddExpense(cl, { t = 60, kind = "postage", total = 30, who = M })
  eq(LG.View(cl, nil), cl, "no character: the whole ledger")
  local vm, va = LG.View(cl, M), LG.View(cl, A)
  eq(#vm.entries, 1, "main: only its sale"); eq(#vm.failed, 1, "main: its returned auction"); eq(#vm.expenses, 1, "main: its postage")
  eq(#va.entries, 1, "alt: only its buy"); eq(#LG.CostEntries(vm), 3, "cost basis: every character's trades")
  eq(LG.Untagged(cl), 1, "one trade from before tagging")
  local sm = LG.Summary(vm)
  eq(#sm, 1, "main's summary: one item"); eq(sm[1].sold, 10, "main sold 10"); eq(sm[1].bought, 0, "main bought none")
  eq(sm[1].costKnown, true, "cost known from the alt's buy"); eq(sm[1].profit, 300 - 15 - 100, "profit charges the alt's price")
  eq(sm[1].failed, 1, "main's returned auction on the item")
  eq(LG.Summary(va)[1].sold, 0, "alt sold nothing")
  eq(LG.Expenses(vm).total, 30, "main's expenses"); eq(LG.Expenses(cl).total, 120, "all expenses")
  local rm = RP.Build(vm, { from = 0, to = 100 })
  eq(rm.totals.sales, 1, "main's report: one sale"); eq(rm.totals.buys, 0, "no buys on main")
  eq(rm.totals.profit, 185, "main's report charges the alt's cost"); eq(rm.kinds.flips.sales, 1, "alt's vendor buy makes it a flip")
  eq(rm.totals.expired, 1, "main's report counts its returned auction")
  eq(RP.Build(cl, { from = 0, to = 100 }).totals.sales, 2, "all characters: both sales, old one too")
  local mcsv, mrows = LG.CSV(vm, nil, function(t) return t end)
  eq(mrows, 3, "main's CSV: sale, returned auction, postage")
  eq(mcsv:match("\n([^\n]+)"), "20,sell,auction house,Thread,5,10,300,15,0,Madd Mind-PvE", "character column")
end


-- Crafted items costed from their materials (Azure gloves from Heavy Leather bought on the AH)
do
  local LG, RP, CC = ns.Ledger, ns.Report, ns.LedgerCraftCost
  local D = 86400
  local names = { [10] = "Heavy Leather", [11] = "Fine Thread", [20] = "Azure Gloves", [30] = "Heavy Armor Kit",
    [40] = "Mystery Trinket", [50] = "Bag of Odd Things" }
  local ids = {}
  for id, n in pairs(names) do ids[n:lower()] = id end
  local recipes = { [20] = 200, [30] = 300, [50] = 500 }
  local models = {
    [200] = { outputMin = 1, outputMax = 1, reagents = { { id = 10, qty = 6 }, { id = 11, qty = 2 } } },
    [300] = { outputMin = 1, outputMax = 3, reagents = { { id = 10, qty = 5 } } }, -- makes 1-3, 2 on average
    [500] = { outputMin = 1, outputMax = 1, reagents = { { id = 10, qty = 1 }, { id = 99, qty = 1 } } }, -- 99 has no price
  }
  local market = { [10] = { 500, "listing" }, [11] = { 50, "vendor" } }
  local deps = { recipeFor = function(id) return recipes[id] end, model = function(rid) return models[rid] end,
    price = function(id) local m = market[id]; if m then return m[1], m[2] end end,
    idByName = function(n) return ids[n:lower()] end, name = function(id) return names[id] end }
  local led = LG.New({})
  -- 12 Heavy Leather bought last week on the AH (300c and 340c each: 320c average); thread never bought
  LG.Add(led, { t = 1 * D, kind = "buy", src = "ah", name = "Heavy Leather", qty = 6, total = 1800 })
  LG.Add(led, { t = 2 * D, kind = "buy", src = "ah", id = 10, name = "Heavy Leather", qty = 6, total = 2040 })
  -- sale mails carry the name only
  LG.Add(led, { t = 9 * D, kind = "sell", src = "ah", name = "Azure Gloves", qty = 2, total = 10000, fee = 500 })
  LG.Add(led, { t = 9 * D + 10, kind = "sell", src = "ah", name = "Heavy Armor Kit", qty = 4, total = 8000, fee = 400 })
  LG.Add(led, { t = 9 * D + 20, kind = "sell", src = "ah", name = "Mystery Trinket", qty = 1, total = 3000, fee = 150 })
  LG.Add(led, { t = 9 * D + 30, kind = "sell", src = "ah", name = "Bag of Odd Things", qty = 1, total = 900, fee = 45 })
  local cc = CC.Resolver(led, deps)
  local unit, detail = cc(nil, "Azure Gloves")
  eq(unit, 6 * 320 + 2 * 50, "gloves: leather at what you paid, thread at the vendor price")
  eq(detail.materials[1].how, "paid", "leather price is what you paid"); eq(detail.materials[1].unit, 320, "average paid over both buys")
  eq(detail.materials[1].bought, 12, "all leather bought counts"); eq(detail.materials[2].how, "vendor", "thread falls back to the vendor")
  eq(detail.materials[1].key, "heavy leather", "paid material carries its ledger key")
  eq((cc(30)), math.floor(5 * 320 / 2 + 0.5), "multi-output: materials split over the average yield")
  eq(select(2, cc(30)).outputQty, 2, "average of 1 to 3")
  eq(cc(40, "Mystery Trinket"), nil, "no known recipe: no cost")
  eq(cc(nil, "Bag of Odd Things"), nil, "a material without any price: no cost")
  eq(cc(nil, "Nothing Known"), nil, "unknown name: no cost")
  market[10] = { 700, "listing" }
  local fresh = LG.New({})
  LG.Add(fresh, { t = 1, kind = "sell", src = "ah", name = "Azure Gloves", qty = 1, total = 10000, fee = 500 })
  eq((CC.Resolver(fresh, deps)(nil, "Azure Gloves")), 6 * 700 + 2 * 50, "never bought leather: market price")
  eq(select(2, CC.Resolver(fresh, deps)(nil, "Azure Gloves")).materials[1].how, "listing", "market how kept")
  market[10] = { 500, "listing" }
  -- the summary: a period after the leather was bought still charges it
  local sum = LG.Summary(led, 8 * D, { craftCost = CC.Resolver(led, deps) })
  local by = {}
  for _, s in ipairs(sum) do by[s.name] = s end
  local g = by["Azure Gloves"]
  eq(g.costFrom, "materials", "gloves cost from materials"); eq(g.costKnown, false, "still not a cost you paid for the item")
  eq(g.costEach, 2020, "gloves cost each"); eq(g.profit, 9500 - 2 * 2020, "gloves profit less materials")
  eq(#g.materials, 2, "materials listed")
  eq(by["Heavy Armor Kit"].profit, 7600 - 4 * 800, "kits: multi-output cost")
  eq(by["Mystery Trinket"].costFrom, nil, "unknown recipe unchanged"); eq(by["Mystery Trinket"].profit, 2850, "unknown recipe: whole sale")
  eq(by["Bag of Odd Things"].profit, 855, "unpriced material: unchanged")
  eq(LG.Summary(led, 8 * D)[1].costFrom, nil, "no resolver: as before")
  -- an item bought before the period is not costed from materials, even with a recipe
  local early = LG.New({})
  LG.Add(early, { t = 1, kind = "buy", src = "ah", id = 20, name = "Azure Gloves", qty = 1, total = 4000 })
  LG.Add(early, { t = 9 * D, kind = "sell", src = "ah", name = "Azure Gloves", qty = 1, total = 5000, fee = 250 })
  local ep = LG.Summary(early, 8 * D, { craftCost = CC.Resolver(early, deps) })[1]
  eq(ep.costFrom, "paid", "bought before the period: its price paid, not materials")
  eq(ep.profit, 5000 - 250 - 4000, "bought before the period: what you paid is still taken off")
  local all = LG.Summary(led, nil, { craftCost = CC.Resolver(led, deps) })
  for _, s in ipairs(all) do if s.name == "Heavy Leather" then eq(s.costFrom, "paid", "bought item: cost paid"); eq(s.costEach, 320, "paid each") end end
  local tot = LG.Totals(sum)
  eq(tot.profit, (9500 - 4040) + (7600 - 3200) + 2850 + 855, "totals use the materials cost")
  eq(LG.ForItem(led, nil, "azure gloves", { craftCost = CC.Resolver(led, deps) }).profit, 5460, "for item: costed")
  eq(LG.ForItem(led, 20, nil, { craftCost = CC.Resolver(led, deps) }), nil, "for item by an id the ledger never saw")
  -- the report: same profit, its own kind, and used leather leaves unsold stock
  local r = RP.Build(led, { from = 0, to = 10 * D, craftCost = CC.Resolver(led, deps) })
  eq(r.kinds.crafted.profit, 5460 + 4400, "crafted kind"); eq(r.kinds.crafted.sales, 2, "two crafted sales")
  eq(r.kinds.farmed.profit, 2850 + 855, "no known cost stays farmed")
  eq(r.totals.profit, 5460 + 4400 + 2850 + 855, "report profit matches the summary")
  eq(r.totals.costOfSold, 4040 + 3200, "materials counted as the cost of what sold")
  -- profit per day over a 7-day period: 7s over 7 days is 1s a day, though the period touches 8 calendar days
  do
    local pd = LG.New({})
    local now = 20 * D + 3600
    LG.Add(pd, { t = now - D, kind = "sell", src = "ah", name = "Linen Cloth", qty = 1, total = 700, fee = 0 })
    local w = RP.Build(pd, { from = now - 7 * D, to = now })
    eq(#w.days, 8, "a 7-day period spans 8 day rows"); eq(w.totals.avgDaily, 100, "profit a day: 700 / 7 days, not / 8")
    eq(RP.Build(pd, { from = now - 30 * D, to = now }).totals.avgDaily, 23, "30 days: 700 / 30 = 23")
    eq(RP.Build(pd, { from = now - 3600, to = now }).totals.avgDaily, 0, "a period under a day counts as one day")
  end
  eq(r.totals.spent, 3840, "spending is still the leather bought, once")
  -- 12 leather bought; 2 gloves used 12, 4 kits used 10 (5 per craft of 2): nothing left on hand
  eq(r.stock, 0, "used materials are not unsold stock")
  local plainItems = {}
  for _, it in ipairs(r.items) do plainItems[it.name] = it end
  eq(plainItems["Azure Gloves"].costFrom, "materials", "report item marked")
  local before = RP.Build(led, { from = 0, to = 10 * D })
  eq(before.totals.profit, 9500 + 7600 + 2850 + 855, "no resolver: report as before")
  eq(before.stock, 3840, "no resolver: all leather in stock")
  -- tooltip label
  local plainT = function(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local tl = ns.TooltipLines.Build(nil, { level = "detail", now = 1, trades = g, lines = {}, money = function(c) return C.Format(c) end })
  local f = {}
  for _, l in ipairs(tl) do f[#f + 1] = plainT(l.left) end
  eq(table.concat(f, "|"):find("Your profit, less materials: +54s 60c", 1, true) ~= nil, true, "crafted tooltip line: " .. table.concat(f, "|"))
  eq(CC.HowText("paid"), "you paid, on average", "plain how text")
end

-- Waylaid crates
do
  local CR = ns.Crates
  local b = CR.Parse({ "Waylaid Crate: Journeyman Textiles",
    "Use: Fill the crate with any bundle from the following list:\n- 20 Wool Cloth\n- 40 Silk Cloth\n- 20 Medium Leather", "Requires Level 10" })
  eq(#b, 3, "three bundles"); eq(b[2].qty, 40, "bundle qty"); eq(b[2].name, "Silk Cloth", "bundle name")
  local sep = CR.Parse({ "Use: Fill the crate with any bundle from the following list:", "- 4 Greater Astral Essence", "- 2 Large Glowing Shard" })
  eq(#sep, 2, "bundles on separate lines"); eq(sep[1].name, "Greater Astral Essence", "multi-word name")
  eq(CR.Parse({ "- 20 Wool Cloth" }), nil, "a list without the crate text is not a crate")
  local ids = { ["Wool Cloth"] = 1, ["Silk Cloth"] = 2 }
  local prices = { [1] = 30, [2] = 10 }
  local have = { [1] = 5 }
  local L = { id = function(n) return ids[n] end, price = function(id) return prices[id] end, owned = function(id) return have[id] or 0 end }
  local r = CR.Price(b, L, 1)
  eq(r.options[1].cost, 15 * 30, "wool: 15 to buy"); eq(r.options[2].cost, 400, "silk 40 x 10"); eq(r.options[3].cost, nil, "leather unknown")
  eq(r.cheapest, 2, "silk is cheapest")
  have[1] = 20
  eq(CR.Price(b, L, 1).cheapest, 1, "a bundle you already have costs nothing")
  local two = CR.Price(b, L, 2)
  eq(two.options[1].need, 40, "two crates need double"); eq(two.options[1].cost, 20 * 30, "buy the rest for two crates")
end


-- Tooltip table layout
do
  local plainT = function(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  local q = { minBuyout = 900, median = 1595, quantity = 1100, median7d = 2259, soldPerDay = 1100, updated = 1, low30d = 100, high30d = 3367 }
  local lines = ns.TooltipLines.Build(q, { layout = "table", now = 1, lines = {}, level = "detail", vendorSell = 25, money = function(c) return C.Format(c) end })
  local all = {}
  for _, l in ipairs(lines) do all[#all + 1] = plainT(l.left) .. (l.right and ("=" .. plainT(l.right)) or "") end
  local s = table.concat(all, "|")
  eq(s:find("|Lowest=9s 00c|Median=15s 95c|Listed=1.1k|", 1, true) ~= nil, true, "one fact a line: " .. s)
  eq(s:find("7-day trend=down 29% from 22s 59c", 1, true) ~= nil, true, "trend row: " .. s)
  eq(s:find("Sells steadily=~1.1k a day, clears about a day", 1, true) ~= nil, true, "pace row: " .. s)
  eq(s:find("Vendor pays=25c", 1, true) ~= nil, true, "vendor row"); eq(s:find("30-day range=1s 00c - 33s 67c", 1, true) ~= nil, true, "range row: " .. s)
  eq(lines[2].r, 0.62, "labels are dim"); eq(lines[2].rr, 1, "values are bright")
end
-- Disenchanting
do
  local DE = ns.Disenchant
  local y = DE.Yield({ quality = 2, ilvl = 18, classID = 4, equipLoc = "INVTYPE_CHEST" })
  eq(#y, 3, "uncommon armour ilvl 18: dust, essence, shard")
  eq(y[1].id, 10940, "mostly Strange Dust"); eq(y[1].chance, 0.75, "75% dust"); eq(y[1].avg, 2.5, "2-3 dust")
  local w = DE.Yield({ quality = 2, ilvl = 18, classID = 2, equipLoc = "INVTYPE_WEAPON" })
  eq(w[2].id, 10939, "weapons: essence"); eq(w[2].chance, 0.75, "weapons: 75% essence")
  eq(DE.Yield({ quality = 3, ilvl = 33, classID = 4, equipLoc = "INVTYPE_FINGER" })[1].id, 11138, "rare ring: Small Glowing Shard")
  eq(DE.Yield({ quality = 4, ilvl = 60, classID = 2, equipLoc = "INVTYPE_2HWEAPON" })[1].id, 20725, "epic 60: Nexus Crystal")
  eq(DE.Yield({ quality = 2, ilvl = 18, classID = 4, equipLoc = "INVTYPE_BODY" }), nil, "shirts can't be disenchanted")
  eq(DE.Yield({ quality = 1, ilvl = 18, classID = 4, equipLoc = "INVTYPE_CHEST" }), nil, "white items can't")
  eq(DE.Yield({ quality = 2, ilvl = 18, classID = 7 }), nil, "trade goods can't")
  -- 75% x 2.5 x 40c + 20% x 1.5 x 100c + 5% x 1 x 200c = 75 + 30 + 10
  local prices = { [10940] = 40, [10939] = 100, [10978] = 200 }
  eq(DE.Value(y, function(id) return prices[id] end), 115, "expected value")
  eq(DE.Value(y, function(id) return id ~= 10940 and prices[id] or nil end), nil, "no value without the main material's price")
  eq(DE.BestUse(115, 50, 20), "disenchant", "disenchant pays most")
  local _, gain, close = DE.BestUse(115, 110, 20); eq(gain, 5, "gain over the AH"); eq(close, true, "within 10% is about equal")
  eq(DE.BestUse(115, 300, 20), "ah", "AH pays more")
  local AP = ns.Appraisal
  local o = { feeBps = 500, minGain = 100 }
  local g = AP.Classify({ id = 9, name = "Bracers", count = 1, sell = 50, bound = true, de = 400 }, o)
  eq(g.group, "disenchant", "soulbound gear worth more as materials"); eq(g.value, 400, "disenchant value")
  eq(AP.Classify({ id = 9, name = "Bracers", count = 1, sell = 50, bound = true, de = 120 }, o).group, "vendor", "not worth it under minGain")
  eq(AP.Classify({ id = 9, name = "Bracers", count = 1, sell = 50, bound = true, de = 400 }, { minGain = 100, disenchant = false }).group, "vendor", "disenchant suggestions off")
end

-- Intermediates you can craft are priced at their material cost when cheaper
do
  local CR = ns.Crafting
  local prices = { buy = function(id) return ({ [1] = 100, [2] = 500, [3] = 10 })[id] end,
    craft = function(id) return id == 2 and 300 or nil end }
  local u, how = CR.ReagentPrice(prices, 2); eq(u, 300, "crafting it is cheaper"); eq(how, "craft", "how: craft")
  eq(select(2, CR.ReagentPrice(prices, 1)), nil, "no recipe: AH price kept")
  eq(CR.UnitCost({ outputMin = 2, reagents = { { id = 3, qty = 5 }, { id = 1, qty = 1 } } }, prices), 75, "unit cost per item made")
  eq(CR.UnitCost({ outputMin = 1, reagents = { { id = 9, qty = 1 } } }, prices), nil, "unpriced material: no cost")
  -- Market.CraftPrices: Bolt (2) made from 2 Cloth (3) per bolt; Shirt needs a Bolt
  local oldProf, oldQuote = ns.Professions, ns.Market.Quote
  ns.Professions = { RecipeFor = function(id) return id == 2 and 77 or (id == 4 and 78) or nil end,
    Model = function(rid) if rid == 77 then return { outputMin = 1, reagents = { { id = 3, qty = 2 } } } end
      if rid == 78 then return { outputMin = 1, reagents = { { id = 4, qty = 1 } } } end end }
  ns.Market.Quote = function(id) return ({ [2] = { minBuyout = 500 }, [3] = { minBuyout = 10 }, [4] = { minBuyout = 50 } })[id] end
  ns.db = { settings = { profit = {} } }
  local mp = ns.Market.CraftPrices(0, "minBuyout", function() return nil end)
  eq(mp.craft(2), 20, "bolt crafted from cloth: 2 x 10c")
  eq(select(2, CR.ReagentPrice(mp, 2)), "craft", "bolt priced at craft cost")
  eq(mp.craft(4), 50, "a recipe needing its own output stops, priced at the AH")
  -- the sale price crafting counts on: a spike or a thin market is held to the usual price
  eq(ns.Market.CraftSale({ minBuyout = 900, median7d = 400 }, "minBuyout"), 400, "craft sale: spike held to the 7-day median")
  eq(select(2, ns.Market.CraftSale({ minBuyout = 900, median7d = 400 }, "minBuyout")), "spike", "craft sale: says why")
  eq(ns.Market.CraftSale({ minBuyout = 500, median = 480, quantity = 3 }, "minBuyout"), 500, "craft sale: thin without a usual price keeps your setting")
  eq(ns.Market.CraftSale({ minBuyout = 500, quantity = 2, median7d = 450 }, "minBuyout"), 450, "craft sale: thin held to the usual price")
  eq(ns.Market.CraftSale({ minBuyout = 500, median = 520, quantity = 50, median7d = 500 }, "median"), 520, "craft sale: a normal market keeps your setting")
  ns.Market.Quote = function(id) return ({ [5] = { minBuyout = 5000, median7d = 1000, quantity = 1 } })[id] end
  local spiked = CR.Evaluate({ outputItemID = 5, outputMin = 1, reagents = {} }, ns.Market.CraftPrices(0, "minBuyout"), { feeBps = 0 })
  eq(spiked.revenue, 1000, "craft profit counted at the usual price, not one spiked listing"); eq(spiked.saleWarn, "spike", "and marked")
  ns.db.settings.profit.craftIntermediates = false
  eq(ns.Market.CraftPrices(0, "minBuyout").craft, nil, "setting off: no craft pricing")
  ns.Professions, ns.Market.Quote, ns.db = oldProf, oldQuote, nil
end

-- Holdings: what you own across characters
do
  local H, db = ns.Holdings, {}
  H.Set(db, "Aj-Realm", "bags", { [10] = 3, [11] = 0 }, 5)
  H.Set(db, "Aj-Realm", "bank", { [10] = 2 }, 5)
  H.Set(db, "Alt-Realm", "mail", { [10] = 4, [12] = 1 }, 6)
  H.Set(db, "Alt-Realm", "ah", { [12] = 2 }, 6)
  H.Set(db, "Alt-Realm", "nowhere", { [99] = 1 }, 6)
  eq(db["Aj-Realm"].bags[11], nil, "zero counts are dropped")
  eq(db["Alt-Realm"].nowhere, nil, "unknown places are ignored")
  local items = H.Items(db)
  table.sort(items, function(a, b) return a.id < b.id end)
  eq(#items, 2, "two items across characters")
  eq(items[1].total, 9, "item 10: 3 bags + 2 bank + 4 mail")
  eq(items[1].bags .. "/" .. items[1].bank .. "/" .. items[1].mail, "3/2/4", "item 10 per place")
  eq(items[1].chars["Alt-Realm"].mail, 4, "per character breakdown")
  eq(items[2].ah, 2, "item 12 on the AH")
  local total, where = H.Where(db, 10, "Aj-Realm")
  eq(total, 9, "where: total over all characters")
  eq(where, "Alt: 4 mail", "where names only the other characters")
  eq(select(2, H.Where(db, 10, "Nobody")), "Aj: 3 bags, 2 bank; Alt: 4 mail", "where for a stranger names everyone")
  H.Set(db, "Aj-Realm", "bags", {}, 7)
  eq(H.Items(db)[1] and #H.Items(db), 2, "a place set empty replaces its counts")
  H.Forget(db, "Alt-Realm")
  eq(db["Alt-Realm"], nil, "forget a character")
end

-- Coin-atlas money text, as Forever's Sell Price line draws it
do
  eq(ns.Currency.Atlas(4200), "42|A:coin-silver:14:14:2:0|a", "silver only")
  eq(ns.Currency.Atlas(10199, { args = ":12:12:0:0" }), "1|A:coin-gold:12:12:0:0|a 1|A:coin-silver:12:12:0:0|a 99|A:coin-copper:12:12:0:0|a", "all coins with copied size")
  eq(ns.Currency.Atlas(1230000, { compact = 100 }), "123|A:coin-gold:14:14:2:0|a", "compact drops copper and zero silver")
  eq(ns.Currency.Atlas(0), "0|A:coin-copper:14:14:2:0|a", "zero shows 0 copper")
end

-- Shopping list: a material you can craft can go on the list as its own materials
do
  local Lists, lists = ns.Lists, {}
  -- a robe needs 3 bolts (woolen bolt 2997 = 3 wool cloth 2592) and 1 thread (vendor)
  Lists.AddRecipe(lists, nil, { recipeID = 9, outputID = 2582, crafts = 2, reagents = { { id = 2997, qty = 3 }, { id = 2320, qty = 1 } } }, 1)
  local recipeOf = function(id) if id == 2997 then return { outputQty = 1, reagents = { { id = 2592, qty = 3 } } } end end
  local cheaper = true
  local opts = { recipeOf = recipeOf, craftCheaper = function() return cheaper end }
  local groups, needs = Lists.Plan(lists, nil, { [2997] = 1, [2592] = 2 }, { [2320] = true }, opts)
  local rows = groups[1].rows
  eq(#rows, 3, "crafted bolt row, its wool row, and the vendor thread")
  eq(rows[3].id == 2320 and rows[3].vendor and rows[3].buy, 2, "thread shown, to buy at a vendor"); eq(needs[2320], nil, "thread never in the AH needs")
  eq(rows[1].crafting and rows[1].make, 5, "6 bolts needed, 1 owned: make 5")
  eq(rows[1].buy, 0, "a crafted material is not bought")
  eq(rows[2].id == 2592 and rows[2].sub and rows[2].need, 15, "5 bolts need 15 wool")
  eq(rows[2].buy, 13, "2 wool owned: buy 13")
  eq(needs[2592], 13, "wool in the list's needs"); eq(needs[2997], nil, "bolts not in the needs")
  cheaper = false
  rows = Lists.Plan(lists, nil, { [2997] = 1 }, {}, opts)[1].rows
  eq(rows[1].craftable and not rows[1].crafting and rows[1].buy, 5, "dearer to craft: bought, marked craftable")
  Lists.SetCraft(lists, nil, 9, 2997, true)
  rows = Lists.Plan(lists, nil, {}, {}, opts)[1].rows
  eq(rows[1].crafting and rows[2].need, 18, "your choice to craft wins over price")
  cheaper = true; Lists.SetCraft(lists, nil, 9, 2997, false)
  rows = Lists.Plan(lists, nil, {}, {}, opts)[1].rows
  eq(rows[1].crafting, nil, "your choice to buy wins over price")
  eq(rows[1].buy, 6, "buy all 6 bolts")
  -- a recipe making 2 at a time: 5 needed -> 3 crafts
  local opts2 = { recipeOf = function(id) if id == 2997 then return { outputQty = 2, reagents = { { id = 2592, qty = 3 } } } end end }
  Lists.SetCraft(lists, nil, 9, 2997, true)
  rows = Lists.Plan(lists, nil, { [2997] = 1 }, {}, opts2)[1].rows
  eq(rows[1].crafts .. "/" .. rows[2].need, "3/9", "makes 2 per craft: 3 crafts, 9 wool")
end



-- Versions: random-stat items priced per suffix
do
  local V, st = ns.Versions, {}
  local id, sfx = V.FromLink("|cff1eff00|Hitem:15211::::::-19:12345:15:::::|h[Militant Shortsword of the Eagle]|h|r")
  eq(id, 15211, "version link item"); eq(sfx, -19, "version link suffix (negative)")
  local id2, sfx2 = V.FromLink("|Hitem:2589::::::::15:::::|h[Linen Cloth]|h")
  eq(id2, 2589, "plain link item"); eq(sfx2, nil, "plain link has no suffix")
  eq(select(2, V.FromLink("item:15211:0:0:0:0:0:42:0")), 42, "item string suffix")
  eq(V.FromLink(nil), nil, "no link")
  eq(select(2, V.FromLink("item:15211")), nil, "item string with no suffix field")
  -- suffix names kept once (O3)
  local names, bases = {}, { [15211] = "Militant Shortsword", [7] = "Seven" }
  V.Use(names, function(id) return bases[id] end)
  local vst = {}
  V.Record(vst, 15211, -19, 500, 1000, "Militant Shortsword of the Eagle")
  eq(vst[15211]["-19"].n, nil, "suffix name not kept in the entry"); eq(names["-19"], "of the Eagle", "kept once by suffix")
  eq(V.List(vst, 15211)[1].n, "Militant Shortsword of the Eagle", "full name rebuilt")
  V.Record(vst, 7, -19, 500, 1000, "Seven of the Owl")
  eq(vst[7]["-19"].n, "Seven of the Owl", "a different name for the same suffix stays with its entry")
  V.Record(vst, 99, 5, 500, 1000, "Unknown of the Bear")
  eq(vst[99]["5"].n, "Unknown of the Bear", "no base name yet: kept in the entry")
  bases[99] = "Unknown"
  eq(V.Compact(vst), 1, "compact slims entries once the base name is known"); eq(vst[99]["5"].n, nil, "slimmed")
  V.Use(nil, nil)
  V.Record(st, 15211, -19, 5000, 1000, "Militant Shortsword of the Eagle")
  V.Record(st, 15211, -19, 4000, 1500)
  eq(V.Get(st, 15211, -19).p, 4000, "same look keeps the lowest")
  V.Record(st, 15211, -19, 9000, 1500 + V.MERGE_SECONDS + 1)
  eq(V.Get(st, 15211, -19).p, 9000, "a later look replaces")
  eq(V.Get(st, 15211, -19).n, "Militant Shortsword of the Eagle", "name kept")
  V.Record(st, 15211, 7, 300, 2000, "Militant Shortsword of the Monkey")
  local l = V.List(st, 15211)
  eq(#l, 2, "two versions"); eq(l[1].suffix, 7, "cheapest first")
  eq(V.SuffixName("Militant Shortsword of the Monkey", "Militant Shortsword"), "of the Monkey", "suffix name")
  eq(V.Age(1000, 1000 + 86400 * 3), "3 days ago", "age")
  V.Prune(st, 4000 + V.KEEP_SECONDS)
  eq(st[15211], nil, "old versions pruned")
end


-- Markets (realm and faction): each one's ledger, gold, version prices and mail receipts kept apart
do
  local F = ns.Faction
  local db = { ledger = { entries = { 1, 2 } }, gold = { ["Aj-Normal"] = {} }, holdings = { ["Aj-Normal"] = {}, ["Alt-Normal"] = {} },
    versions = { [5] = {} }, mail = { x = 1 }, lists = { keep = true }, faction = "Alliance", byFaction = { Horde = { ledger = { entries = { 7 } } } } }
  eq(F.LegacyRealm(db), "Normal", "old data's realm from the characters seen")
  eq(F.Use(db, "Normal/Alliance"), false, "old data is this realm's Alliance: no swap")
  eq(db.market, "Normal/Alliance", "market noted"); eq(db.byFaction, nil, "faction-only stash moved")
  eq(db.byMarket["Normal/Horde"].ledger.entries[1], 7, "set-aside Horde ledger kept for its realm")
  eq(F.Use(db, "PvP/Alliance"), true, "another realm swaps")
  eq(db.ledger, nil, "PvP starts with no ledger"); eq(db.lists.keep, true, "lists are shared")
  db.ledger = { entries = { 9 } }
  eq(F.Use(db, "Normal/Horde"), true, "Horde on the normal realm")
  eq(db.ledger.entries[1], 7, "its own ledger")
  eq(F.Use(db, "Normal/Alliance"), true, "back to Alliance")
  eq(#db.ledger.entries, 2, "Alliance ledger back"); eq(db.byMarket["PvP/Alliance"].ledger.entries[1], 9, "PvP ledger set aside")
  eq(F.Use(db, nil), false, "unknown market changes nothing")
  eq(F.Of("Old-Normal", {}), "Normal/Alliance", "untagged character: its realm, Alliance")
  local H, hd = ns.Holdings, {}
  H.Set(hd, "A-Normal", "bags", { [1] = 2 }, 0, "Normal/Alliance"); H.Set(hd, "H-Normal", "bags", { [1] = 5 }, 0, "Normal/Horde")
  H.Set(hd, "Old-Normal", "bags", { [1] = 1 }, 0); H.Set(hd, "P-PvP", "bags", { [1] = 50 }, 0, "PvP/Alliance")
  local items = H.Items(hd, function(who, c) return F.Of(who, c) == "Normal/Alliance" end)
  eq(items[1].total, 3, "this market's holdings only")
  eq(H.Items(hd, function(who, c) return F.Of(who, c) == "Normal/Horde" end)[1].total, 5, "Horde holdings")
end


-- WoW Forever 1.60.1: no realm name, first names only; the ruleset is the realm
do
  local F = ns.Faction
  local saved = { GetRealmName, UnitName, UnitFullName, UnitGUID, RegionalUniqueNamesEnabled, C_GameRules, Enum, UnitFactionGroup }
  GetRealmName = function() return "" end
  UnitName = function() return "Madd", "Hellequin" end
  UnitFullName = function() return "Madd", "Hellequin" end
  UnitGUID = function() return "Player-6934-0A1B2C3D" end
  RegionalUniqueNamesEnabled = function() return true end
  local pvp = true
  Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2, HardcoreRuleset = 3 } }
  C_GameRules = { IsGameRuleActive = function(r) return r == 1 and pvp end }
  UnitFactionGroup = function() return "Horde" end
  eq(F.Realm(), "PvP", "ruleset stands in for the realm"); eq(F.Who(), "Madd Hellequin-PvP", "full name and ruleset")
  eq(F.CurrentKey(), "PvP/Horde", "market"); eq(F.Label("PvP/Horde"), "PvP Horde", "label")
  pvp = false
  eq(F.CurrentKey(), "PvE/Horde", "normal ruleset")
  C_GameRules, RegionalUniqueNamesEnabled = nil, nil
  UnitName = function() return "Madd" end
  eq(F.Realm(), "#6934", "server number when nothing else"); eq(F.Who(), "Madd-#6934", "no surname without regional names")
  GetRealmName = function() return "Stormrage" end
  eq(F.Who(), "Madd-Stormrage", "realms where they exist")
  GetRealmName, UnitName, UnitFullName, UnitGUID, RegionalUniqueNamesEnabled, C_GameRules, Enum, UnitFactionGroup = unpack(saved, 1, 8)

  eq(F.NoRealm("Madd-"), true, "empty realm key"); eq(F.NoRealm("Madd-PvP"), false, "full key")
  local log = { ["Madd-"] = { { t = 1, m = 5 } }, ["Bow-"] = { { t = 1, m = 7 } }, ["Madd Hellequin-PvP"] = { { t = 9, m = 6 } } }
  eq(F.ClaimLegacy(log, "Madd Hellequin-PvP"), true, "first-name gold log claimed")
  eq(log["Madd-"], nil, "old key gone"); eq(#log["Madd Hellequin-PvP"], 2, "history joined"); eq(log["Madd Hellequin-PvP"][2].t, 9, "in time order")
  eq(F.ClaimLegacy(log, "Madd Hellequin-PvP"), false, "only once"); eq(log["Bow-"][1].m, 7, "other names untouched")

  -- The mixed set saved while the realm was empty is split at the cut-over
  local cut = F.NO_REALM_CUT
  local db = { faction = "Horde",
    ledger = { entries = { { t = cut - 10, name = "pve" }, { t = cut + 10, name = "pvp" } }, expenses = { { t = cut - 1 } },
      failed = { { id = 1 } }, seen = { s = { cut - 5, cut + 5 } } },
    gold = { ["Madd-"] = { { t = cut - 3, m = 1 }, { t = cut + 3, m = 2 } }, ["Bow-"] = { { t = cut - 4, m = 3 } } },
    versions = { [7] = { [0] = { t = cut + 1, p = 5 } }, [8] = { [0] = { t = cut - 1, p = 6 } } },
    scan = { at = cut + 100, items = {} }, watchHist = { [7] = { { cut - 2, 1, 1 }, { cut + 2, 2, 2 } } }, mail = {},
    holdings = { ["Madd-"] = {}, ["Bow-"] = {} },
    byFaction = { Alliance = { ledger = { entries = { { t = 5, name = "old" } } }, gold = { ["Bow-"] = { { t = 5, m = 9 } } } } } }
  eq(F.Use(db, "PvP/Horde"), false, "repaired set is PvP Horde: no swap")
  eq(db.market, "PvP/Horde", "market"); eq(db.byFaction, nil, "faction stash gone"); eq(db.faction, nil, "faction note gone")
  eq(#db.ledger.entries, 1, "PvP keeps its part"); eq(db.ledger.entries[1].name, "pvp", "PvP sale")
  eq(#db.ledger.seen.s, 1, "seen split"); eq(db.versions[7] and db.versions[7][0].p, 5, "new prices stay"); eq(db.versions[8], nil, "old prices go")
  eq(db.scan.at, cut + 100, "newer scan stays"); eq(#db.watchHist[7], 1, "watch history split"); eq(next(db.holdings), nil, "merged holdings dropped")
  local pve = db.byMarket["PvE/Alliance"]
  eq(#pve.ledger.entries, 2, "Alliance: set aside + before the cut"); eq(pve.ledger.entries[1].name, "old", "oldest first")
  eq(#pve.gold["Bow-"], 2, "gold joined"); eq(#pve.ledger.failed, 1, "undated failures stay with the old part")
  eq(F.Use(db, "PvE/Alliance"), true, "Alliance login swaps"); eq(#db.ledger.entries, 2, "Alliance ledger in place")
  eq(F.RepairNoRealm({ faction = "Horde", gold = { ["Madd-PvP"] = {} } }), false, "no empty-realm keys: no repair")
end

-- A newer full scan's count and lowest price beat the source's
do
  local M = ns.Market
  local scan = { at = 1000, items = { [7] = { 212, 1400 } } }
  local q = M.WithScan({ source = "ahledger", quantity = 37, minBuyout = 1800, median = 1800, updated = 990 }, scan, 7)
  eq(q.quantity, 212, "scan count"); eq(q.minBuyout, 1400, "scan lowest"); eq(q.median, 1800, "median kept")
  eq(q.sourceQuantity, 37, "source count kept aside"); eq(q.updated, 1000, "age is the scan's")
  local newer = M.WithScan({ quantity = 5, updated = 2000 }, scan, 7)
  eq(newer.quantity, 5, "a clearly newer source wins")
  eq(M.WithScan({ quantity = 5, updated = 900 }, scan, 8).quantity, 5, "items the scan did not see keep the source")
  eq(M.WithScan(nil, scan, 7).source, "scan", "scan alone prices an item")
  eq(M.WithScan({ quantity = 4, updated = 900 }, { at = 1000, items = { [7] = { 2 } } }, 7).minBuyout, nil, "only own listings: no lowest")
  eq(q.buyEach, 1400, "no depth figure: buying costs the lowest")
  local deep = M.WithScan(nil, { at = 1000, items = { [7] = { 30, 100, 204 } } }, 7)
  eq(deep.minBuyout, 100, "lowest stays the price to undercut")
  eq(M.BuyPrice(deep), 204, "buying uses what the cheapest few cost each")
  eq(M.BuyPrice({ minBuyout = 9 }), 9, "a source without the scan: lowest listing")
end



-- Watchlist: points per look, weekday pattern, advice
do
  local WL, list, hist = ns.Watch, {}, {}
  eq(WL.Toggle(list, hist, 17029), true, "watch on"); eq(WL.Has(list, 17029), true, "watched")
  local DAY = 86400
  -- day 0 is a Sunday; stock drops most on Tuesdays (day 2, 9), price highest on Mondays
  local t0 = 0
  local pts = {
    { 0, 200, 1500 }, { 1, 210, 1800 }, { 2, 60, 1600 }, { 3, 50, 1500 },
    { 7, 220, 1500 }, { 8, 230, 1900 }, { 9, 80, 1700 }, { 10, 70, 1500 },
  }
  for _, p in ipairs(pts) do WL.Record(hist, 17029, t0 + p[1] * DAY, p[2], p[3]) end
  WL.Record(hist, 17029, t0 + 10 * DAY + 60, 65, 1400)
  eq(#hist[17029], 8, "a look minutes later merges")
  eq(hist[17029][8][2], 65, "merged point takes the latest count"); eq(hist[17029][8][3], 1400, "and the lowest price")
  local wday = function(t) return math.floor(t / DAY) % 7 + 1 end
  local key = function(t) return math.floor(t / DAY) end
  local days, totals = WL.Pattern(hist[17029], wday, key)
  eq(totals.points, 8, "points"); eq(totals.dates, 8, "dates")
  eq(days[3].sold, 150, "Tuesday sells 150 a day"); eq(days[2].price, 1850, "Monday average lowest")
  local peaks = WL.Peaks(days, totals)
  eq(peaks.busiest, 3, "busiest Tuesday"); eq(peaks.priciest, 2, "priciest Monday"); eq(peaks.enough, true, "enough days")
  -- Sunday to Wednesday only: Thursday to Saturday unseen, so Tuesday can't be called the busiest
  eq(peaks.clear, false, "four weekdays seen: no clear busiest day"); eq(WL.Advice(peaks), nil, "no advice yet")
  eq(WL.NoAdvice(peaks):find("No day stands out", 1, true) ~= nil, true, "says why")
  -- two full weeks, Tuesday selling 150 and the other days 30: Tuesday stands out
  local function weeks(n, dropOf)
    local out, c = {}, 5000
    for d = 0, n * 7 - 1 do
      if d > 0 then c = c - dropOf(d % 7) end
      out[#out + 1] = { d * DAY, c, 1500 }
    end
    return out
  end
  local two = weeks(2, function(wd) return wd == 2 and 150 or 30 end)
  local tp = WL.Peaks(WL.Pattern(two, wday, key))
  eq(tp.clear, true, "two weeks: Tuesday stands out")
  eq(WL.Advice(tp), "Sells most on Tuesday: list on Monday evening", "advice")
  eq(WL.NoAdvice(tp), nil, "no excuse when there is advice")
  eq(WL.Advice(WL.Peaks(WL.Pattern(weeks(1, function(wd) return wd == 2 and 150 or 30 end), wday, key))), nil,
    "one week: one Tuesday is chance, no advice")
  eq(WL.Advice(WL.Peaks(WL.Pattern(weeks(2, function(wd) return wd == 2 and 34 or 30 end), wday, key))), nil,
    "a busiest day only a little above the rest: no advice")
  eq(WL.Advice(WL.Peaks(WL.Pattern({ { 0, 5 } }, wday, key))), nil, "too few days: no advice")
  eq(WL.NoAdvice(WL.Peaks(WL.Pattern({ { 0, 5 } }, wday, key))):find("at least 4", 1, true) ~= nil, true, "too few days: says so")
  -- price alerts: usual = median lowest of the last two weeks (not the last half hour)
  local now = 20 * DAY
  local looks = { { now - 5 * DAY, 10, 1000 }, { now - 4 * DAY, 10, 1100 }, { now - 3 * DAY, 10, 900 }, { now - 2 * DAY, 10, 1000 },
    { now - 30 * DAY, 10, 50 }, { now - 60, 10, 10 } }
  eq(WL.Usual(looks, now), 1000, "usual lowest: two weeks, last half hour left out")
  eq(WL.AlertPrice(looks, now), 850, "alert 15% under it")
  eq(WL.Usual({ { now - DAY, 1, 1000 } }, now), nil, "too few looks: no usual")
  eq(WL.ShouldAlert(looks, 900, now), nil, "900 isn't far enough under")
  eq(WL.ShouldAlert(looks, 800, now), 1000, "800 alerts, says the usual")
  eq(WL.ShouldAlert(looks, 800, now, { t = now - 3600, lo = 800 }), nil, "not again within hours")
  eq(WL.ShouldAlert(looks, 700, now, { t = now - 3600, lo = 800 }), 1000, "again when it falls well further")
  eq(WL.ShouldAlert(looks, 800, now, { t = now - 7 * 3600, lo = 800 }), 1000, "again after six hours")
  eq(WL.ShouldAlert(looks, nil, now), nil, "none listed: no alert")
  -- day by day (price history chart): a gap day stays empty; lowest price and most listed per day
  local mid = function(t) return math.floor(t / DAY) * DAY end
  local daily = WL.Daily({ { DAY + 10, 50, 900 }, { DAY + 500, 60, 800 }, { 3 * DAY + 5, 40, nil } }, mid)
  eq(#daily, 3, "three calendar days"); eq(daily[1].price, 800, "lowest that day"); eq(daily[1].listed, 60, "most listed that day")
  eq(daily[2].looks, 0, "a day without looks"); eq(daily[2].price, nil, "no price on it"); eq(daily[3].price, nil, "seen without a price")
  eq(#WL.Daily(nil, mid), 0, "no history")
  WL.Record(hist, 17029, t0 + 100 * DAY, 10, nil)
  eq(#hist[17029], 1, "old points dropped after eight weeks")
  WL.Remove(list, hist, 17029); eq(hist[17029], nil, "removing forgets its history")
end

-- TSM stand-in for addons that ask TSM: Eye's own scan, by TSM's call shape
do
  local T = ns.TSMStandIn
  local scan = { at = 1000, items = { [2589] = { 447, 28 }, [17029] = { 10, nil }, [4306] = { 5, 0 } } }
  eq(T.ItemID("i:2589"), 2589, "stand-in: TSM item string")
  eq(T.ItemID("i:2589::i1"), 2589, "stand-in: item string with extras")
  eq(T.ItemID("|cff|Hitem:2589::::|h[Linen Cloth]|h|r"), 2589, "stand-in: item link")
  eq(T.ItemID(2589), 2589, "stand-in: number")
  eq(T.Price("DBMinBuyout", "i:2589", scan, 2000), 28, "stand-in: lowest buyout")
  eq(T.Price("DBMarket", "i:2589", scan, 2000), 28, "stand-in: market falls to the same lowest buyout")
  eq(T.Price("dbmarket", "i:2589", scan, 2000), 28, "stand-in: source names ignore case, as TSM's do (Syndicator)")
  eq(T.Price(nil, "i:2589", scan, 2000), nil, "stand-in: no source gives nil")
  eq(T.Price("DBRegionSoldPerDay", "i:2589", scan, 2000), nil, "stand-in: sources Eye cannot answer give nil")
  eq(T.Price("DBMinBuyout", "i:17029", scan, 2000), nil, "stand-in: only own listings seen gives nil")
  eq(T.Price("DBMinBuyout", "i:4306", scan, 2000), nil, "stand-in: zero is not a price")
  eq(T.Price("DBMinBuyout", "i:9999", scan, 2000), nil, "stand-in: item not in the scan")
  eq(T.Price("DBMinBuyout", "i:2589", scan, 1000 + T.MAX_AGE + 1), nil, "stand-in: old scan not handed out")
  eq(T.Price("DBMinBuyout", "i:2589", nil, 2000), nil, "stand-in: no scan yet")
  eq(T.Price("DBMinBuyout", "i:2589", { at = 1000, items = { [2589] = { 40, 28, 35 } } }, 2000), 35, "stand-in: what buying a few costs")
end

-- Professions ------------------------------------------------------------------------------------
do
  local PI, RB, SK, PV, TR = ns.ProfessionInfo, ns.RecipeBook, ns.Skills, ns.ProfessionView, ns.Trainers
  local r = { learnedAt = 50, yellow = 60, green = 65, grey = 70 }
  eq(PI.Colour(40, r), "red", "colour: below learn level")
  eq(PI.Colour(55, r), "orange", "colour: orange"); eq(PI.Colour(60, r), "yellow", "colour: yellow from its threshold")
  eq(PI.Colour(66, r), "green", "colour: green"); eq(PI.Colour(70, r), "grey", "colour: grey")
  eq(PI.Colour(55, { yellow = 60 }), nil, "colour: unknown without thresholds")
  eq(PI.Chance(55, r), 1, "chance: orange is certain"); near(PI.Chance(65, r), 0.5, "chance: half way yellow to grey")
  eq(PI.Chance(70, r), 0, "chance: none at grey"); eq(PI.Chance(40, r), 0, "chance: none before learning")
  near(PI.CraftsFor(58, 62, r), 4.11, "crafts: two orange, then 1/chance each")
  eq(PI.CraftsFor(68, 71, r), nil, "crafts: recipe goes grey before the target")
  eq(PI.Get("First Aid").kind, "secondary", "profession by name"); eq(PI.Get(171).name, "Alchemy", "profession by skill line")
  eq(PI.Get("Swords"), nil, "a weapon skill is no profession")
  eq(PI.RankFor(150).name, "Journeyman", "rank by cap"); eq(PI.NextRank(150).name, "Expert", "next rank"); eq(PI.NextRank(300), nil, "top rank")

  -- OneForAll's shape, converted; and the game's own recipes merged in.
  local ofa = RB.FromOneForAll("Alchemy", { profession = "Alchemy", spellID = 1, name = "Minor Healing Potion", itemID = 118, count = 1,
    learnedAt = 1, yellow = 55, green = 75, grey = 95, reagents = { { itemID = 765, count = 1, name = "Silverleaf" }, { itemID = 2447, count = 1 }, { itemID = "x" } },
    recipeItemID = nil, knownFromStart = true })
  eq(ofa.from, "oneforall", "ofa: tagged"); eq(#ofa.reagents, 2, "ofa: bad reagent rows dropped"); eq(ofa.reagents[1].id, 765, "ofa: reagent id")
  eq(ofa.knownFromStart, true, "ofa: known from start"); eq(RB.FromOneForAll("Alchemy", { name = "no id" }), nil, "ofa: needs a spell id")
  local store = {}
  RB.Remember(store, { spellID = 2, prof = "Alchemy", name = "Seen Potion", itemID = 119, count = 2, reagents = { { id = 765, qty = 3 } } })
  RB.Remember(store, { spellID = 1, prof = "Alchemy", name = "Minor Healing Potion", itemID = 118, reagents = { { id = 765, qty = 2 } } })
  local seen = RB.FromSeen(2, store[2])
  eq(seen.prof, "Alchemy", "seen: profession"); eq(seen.count, 2, "seen: count"); eq(seen.reagents[1].qty, 3, "seen: materials")
  local had = OneForAll_API
  OneForAll_API = { version = 1, GetProfessions = function() return { "Alchemy" } end,
    GetRecipes = function() return { { profession = "Alchemy", spellID = 1, name = "Minor Healing Potion", itemID = 118, learnedAt = 1, yellow = 55, grey = 95,
      reagents = { { itemID = 765, count = 1 } }, recipeItemID = 3000 } } end }
  local oldDb = ns.db
  ns.db = { recipes = store }
  RB.Invalidate()
  local list = RB.Recipes("Alchemy")
  eq(#list, 2, "book: OneForAll's and the seen recipe together")
  eq(list[1].spellID, 1, "book: learn level first, unknown last")
  eq(RB.Get(1).reagents[1].qty, 2, "book: the game's own materials win")
  eq(RB.TaughtBy(3000).spellID, 1, "book: recipe by its pattern"); eq(RB.Named("Alchemy", "MINOR healing potion").spellID, 1, "book: by trainer name")
  eq(RB.Making(119).spellID, 2, "book: recipe by what it makes")
  OneForAll_API = nil; RB.Invalidate()
  eq(#RB.Recipes("Alchemy"), 2, "book: without OneForAll, the seen recipes alone")
  eq(RB.Get(1).yellow, nil, "book: no thresholds without OneForAll")
  OneForAll_API = { version = 1, GetRecipes = function() error("boom") end }; RB.Invalidate()
  eq(#RB.Recipes("Alchemy"), 2, "book: an error in OneForAll is survived")
  OneForAll_API = had; RB.Invalidate(); ns.db = oldDb

  -- Characters' skills
  local profs = {}
  SK.SetLines(profs, "Ann Smith-PvP", { { name = "Alchemy", skill = 120, max = 150 }, { name = "Herbalism", skill = 140, max = 150 } }, 10, { market = "PvP/Horde" })
  SK.SetKnown(profs, "Ann Smith-PvP", "Alchemy", 121, 150, { [1] = true, [2] = true }, 11)
  SK.SetLines(profs, "Bo Jones-PvP", { { name = "Alchemy", skill = 200, max = 225 } }, 10)
  eq(SK.Get(profs, "Ann Smith-PvP", "Alchemy").skill, 121, "skills: window reading updates skill")
  eq(profs["Ann Smith-PvP"].market, "PvP/Horde", "skills: market kept")
  local who = SK.Who(profs, "Alchemy")
  eq(who[1].who, "Bo Jones-PvP", "skills: best skill first"); eq(who[2].known, 2, "skills: known count"); eq(who[1].known, nil, "skills: never opened")
  SK.SetLines(profs, "Ann Smith-PvP", { { name = "Alchemy", skill = 125, max = 150 } }, 12)
  eq(SK.Get(profs, "Ann Smith-PvP", "Herbalism"), nil, "skills: an unlearned profession goes")
  eq(SK.Get(profs, "Ann Smith-PvP", "Alchemy").known[2], true, "skills: known recipes kept across logins")
  eq(SK.KnownBy(profs, "Alchemy", 2), "Ann Smith-PvP", "skills: who knows a recipe")
  eq(#SK.Who(profs, "Alchemy", function(w) return w == "Bo Jones-PvP" end), 1, "skills: filtered")
  eq(SK.Name("Madd Hellequin-PvP"), "Madd Hellequin", "skills: shown name")

  -- Trainers: fees and nearest
  local trainers = {
    a = { name = "A", prof = "Alchemy", map = 1, zone = "Here", x = 0.5, y = 0.5, teaches = { ["minor healing potion"] = { cost = 100, skill = 1 } } },
    b = { name = "B", prof = "Alchemy", map = 1, zone = "Here", x = 0.9, y = 0.9, teaches = { ["minor healing potion"] = { cost = 90, skill = 1 } } },
    c = { name = "C", prof = "Alchemy", map = 2, zone = "Away", teaches = {} },
    d = { name = "D", prof = "Mining", map = 1, zone = "Here", x = 0.1, y = 0.1, teaches = {} },
  }
  eq(TR.Fee(trainers, "Alchemy", "Minor Healing Potion").cost, 90, "trainer: cheapest fee");
  trainers.e = { name = "E", prof = "Alchemy", map = 2, zone = "Away", teaches = { ["minor healing potion"] = { cost = 90 } } }
  eq(TR.Fee(trainers, "Alchemy", "Minor Healing Potion", { map = 2, zone = "Away" }).trainer.name, "E", "trainer: at the same fee, the nearest")
  eq(TR.Fee(trainers, "Alchemy", "Minor Healing Potion", { map = 1, zone = "Here", x = 0.8, y = 0.8 }).trainer.name, "B", "trainer: nearest on your map")
  trainers.e = nil; eq(TR.Fee(trainers, "Alchemy", "Nope"), nil, "trainer: not taught")
  local near = TR.Nearest(trainers, "Alchemy", { map = 1, zone = "Here", x = 0.45, y = 0.45 })
  eq(near[1].trainer.name, "A", "trainer: nearest first"); eq(near[3].trainer.name, "C", "trainer: other zones last"); eq(#near, 3, "trainer: one profession")
  eq(#TR.Nearest(trainers, nil, {}), 4, "trainer: all professions")
  local list2 = { x = { name = "T", npc = 9, prof = "Alchemy", teaches = { old = { cost = 1 } } } }
  list2.x = nil; list2["9"] = { name = "T", npc = 9, prof = "Alchemy", teaches = { old = { cost = 1 } } }
  TR.Save(list2, { name = "T", npc = 9, prof = "Alchemy", teaches = { new = { cost = 2 } } })
  eq(list2["9"].teaches.old.cost, 1, "trainer: services hidden by the filter are kept"); eq(list2["9"].teaches.new.cost, 2, "trainer: new ones added")
  -- Learn levels: a trainer's "Requires Alchemy (110)" wins; a placeholder 1 is guessed from yellow.
  local tdb = { trainers = { Horde = { r = { prof = "Alchemy", teaches = { ["discolored healing potion"] = { cost = 900, skill = 110 } } } },
    Alliance = { s = { prof = "Tailoring", teaches = { ["discolored healing potion"] = { skill = 300 } } } } } }
  eq(TR.Requires(tdb, "Alchemy", "Discolored Healing Potion"), 110, "trainer requires: the listed skill (any case)")
  eq(TR.Requires(tdb, "Alchemy", "Nope"), nil, "trainer requires: nil when no trainer listed it"); eq(TR.Requires(nil, "Alchemy", "x"), nil, "trainer requires: no db")
  local lib = { IsBorrowed = function() return false end }
  local real = RB.FromData("Alchemy", 10, { name = "Real", requiredSkill = 50, difficulty = { 50, 65, 80, 95 } }, lib)
  local real2 = RB.FromData("Alchemy", 11, { name = "Real2", requiredSkill = 60, difficulty = { 60, 85, 90, 95 } }, lib)
  local disc = RB.FromData("Alchemy", 1244646, { name = "Discolored Healing Potion", difficulty = { 1, 135, 155, 175 } }, lib)
  local great = RB.FromData("Alchemy", 1244647, { name = "Greater Discolored Healing Potion", difficulty = { 1, 175, 195, 215 } }, lib)
  local low = RB.FromData("Alchemy", 1245246, { name = "Starter", difficulty = { 1, 10, 12, 15 } }, lib)
  eq(RB.TypicalGap({ real, real2, disc }), 15, "learn levels: typical gap below yellow from recipes with a real level")
  RB.FixLearnLevels("Alchemy", { real, real2, disc, great, low }, tdb)
  eq(disc.learnedAt, 110, "learn levels: the trainer's requirement replaces the placeholder"); eq(disc.learnedAtEstimated, false, "learn levels: trainer word is not an estimate")
  eq(great.learnedAt, 160, "learn levels: placeholder 1 guessed as yellow less the gap"); eq(great.learnedAtEstimated, true, "learn levels: the guess is marked ~")
  eq(low.learnedAt, 1, "learn levels: never below 1"); eq(real.learnedAt, 50, "learn levels: a real level stays")
  eq(PI.Chance(105, disc), 0, "learn levels: no skill-up chance below the trainer's requirement")
  local Lw = { spellID = 21, name = "Filler", learnedAt = 90, yellow = 115, green = 125, grey = 135, reagents = { { id = 1, qty = 1 } } }
  local pd = ns.Planner.Plan({ Lw, disc }, 102, 130, { known = { [21] = true }, cost = function(r) return r.spellID == 21 and 500 or 10 end,
    learn = function(r) return r.spellID == 21 and { kind = "known" } or { kind = "trainer", cost = 90 } end })
  eq(pd.steps[1].recipe.spellID, 21, "plan: 102-110 uses a recipe learnable now"); eq(pd.steps[1].to, 110, "plan: until the cheaper one can be learned")
  eq(pd.steps[2].recipe.spellID, 1244646, "plan: the trainer recipe starts at its requirement"); eq(pd.steps[2].from, 110, "plan: from 110, not 102")

  -- A profession's rows: cost, value, profit and how each is learned
  local prices = { buy = function(id) return ({ [765] = 10, [2447] = 20 })[id], "listing" end, vendor = function() return nil end,
    sale = function(id) return ({ [118] = 100 })[id] end }
  local recipes = {
    { spellID = 1, prof = "Alchemy", name = "Minor Healing Potion", itemID = 118, count = 1, learnedAt = 1, yellow = 55, green = 75, grey = 95,
      reagents = { { id = 765, qty = 1 }, { id = 2447, qty = 2 } } },
    { spellID = 2, prof = "Alchemy", name = "Patterned", itemID = 119, count = 1, learnedAt = 60, yellow = 80, grey = 100, recipeItemID = 3000,
      reagents = { { id = 9999, qty = 1 } } },
    { spellID = 3, prof = "Alchemy", name = "Starter", knownFromStart = true, reagents = {} },
  }
  local ctx = { skill = 60, known = { [1] = true }, prices = prices, feeBps = 500,
    trainers = trainers, merchants = { m = { name = "Vendor", offers = { [3000] = { p = 500 } } } },
    patternPrice = function(id) return id == 3000 and 400 or nil end, owned = function() return 3 end }
  local rows = PV.Rows(recipes, ctx)
  eq(rows[1].cost, 50, "view: materials cost"); eq(rows[1].value, 95, "view: value after the AH cut"); eq(rows[1].profit, 45, "view: profit")
  eq(rows[1].colour, "yellow", "view: colour at your skill"); eq(rows[1].learn.kind, "known", "view: known")
  eq(rows[2].cost, nil, "view: an unpriced material leaves cost unknown"); eq(rows[2].learn.cost, 400, "view: pattern at the cheaper of vendor and AH")
  eq(rows[2].learn.vendors[1].price, 500, "view: vendor selling the pattern")
  eq(rows[3].learn.kind, "start", "view: starts known"); eq(rows[3].cost, nil, "view: no materials, no cost")
  eq(PV.InGroup(rows[1], "skillup"), true, "group: yellow gives points"); eq(PV.InGroup(rows[2], "skillup"), true, "group: orange gives points")
  eq(PV.InGroup(rows[1], "unlearned"), false, "group: known is not unlearned")
  local _, mats = PV.Materials(recipes[1], ctx)
  eq(mats[2].have, 3, "view: owned count on a material")
  eq(select(2, PV.Count(recipes, ctx.known)), 1, "view: known count")
  local t2 = { spellID = 4, prof = "Alchemy", name = "Minor Healing Potion" }
  eq(PV.Learn(t2, ctx).cost, 90, "view: trainer fee from a visited trainer")
end

-- Skill-up planner
do
  local PL = ns.Planner
  local A = { spellID = 1, name = "Cheap", learnedAt = 1, yellow = 10, green = 15, grey = 20, reagents = { { id = 1, qty = 1 } } }
  local B = { spellID = 2, name = "Pricey", learnedAt = 1, yellow = 30, green = 35, grey = 40, reagents = { { id = 2, qty = 2 } } }
  local Cr = { spellID = 3, name = "Later", learnedAt = 15, yellow = 30, green = 35, grey = 40, reagents = { { id = 1, qty = 2 } } }
  local cost = { [1] = 10, [2] = 100, [3] = 30 }
  local opts = { known = { [1] = true, [2] = true }, cost = function(r) return cost[r.spellID] end,
    learn = function(r) return r.spellID == 3 and { kind = "trainer", cost = 50 } or { kind = "known" } end }
  local plan = PL.Plan({ A, B, Cr }, 1, 25, opts)
  eq(plan.reached, 25, "plan: reaches the target")
  eq(plan.steps[1].recipe.spellID, 1, "plan: cheapest recipe first"); eq(plan.steps[1].from, 1, "plan: from the current skill")
  eq(plan.steps[2].recipe.spellID, 3, "plan: switches to the newly learnable cheaper one when the first fades")
  eq(plan.steps[2].learn.cost, 50, "plan: learning cost on the step that first needs it"); eq(plan.learnCost, 50, "plan: learn total")
  eq(plan.steps[1].to, 18, "plan: keeps the cheap one while it is cheaper per point"); eq(plan.steps[1].crafts, 24, "plan: orange crafts one each, then 1/chance (rounded up)")
  local total = 0
  for _, st in ipairs(plan.steps) do total = total + st.cost end
  eq(plan.cost, total, "plan: cost is the steps' sum")
  local stuck = PL.Plan({ A }, 1, 30, opts)
  eq(stuck.stuck, 20, "plan: stuck where nothing gives points"); eq(stuck.reached, 20, "plan: reached that far")
  local noPrice = PL.Plan({ A, B }, 1, 5, { known = opts.known, cost = function(r) return r.spellID == 2 and 100 or nil end })
  eq(noPrice.steps[1].recipe.spellID, 2, "plan: an unpriced recipe is skipped")
  local dropped = PL.Plan({ Cr }, 15, 20, { cost = function() return 1 end, learn = function() return { kind = "pattern" } end })
  eq(#dropped.steps, 0, "plan: a pattern with no price is not planned on")
  -- The player's own plan: a swap (pin) for some points, a recipe left out, the planner fills the rest.
  local pinned = PL.Plan({ A, B, Cr }, 1, 25, (function() local t = {}; for k, v in pairs(opts) do t[k] = v end
    t.pins = { { spell = 2, from = 1, to = 10 } }; return t end)())
  eq(pinned.steps[1].recipe.spellID, 2, "custom: the swapped recipe is used for its points"); eq(pinned.steps[1].to, 10, "custom: only for those points")
  eq(pinned.steps[1].pinned, true, "custom: the step is marked as the player's"); eq(pinned.steps[2].recipe.spellID, 1, "custom: the planner fills the rest")
  eq(pinned.steps[2].pinned, nil, "custom: a filled step is not marked"); eq(pinned.reached, 25, "custom: still reaches the target")
  local left = PL.Plan({ A, B, Cr }, 1, 25, (function() local t = {}; for k, v in pairs(opts) do t[k] = v end
    t.out = { [1] = true }; return t end)())
  for _, st in ipairs(left.steps) do if st.recipe.spellID == 1 then eq(true, false, "custom: a left-out recipe is never planned") end end
  eq(left.steps[1].recipe.spellID, 2, "custom: the next best takes a left-out recipe's points")
  local greyPin = PL.Plan({ A, B, Cr }, 15, 25, (function() local t = {}; for k, v in pairs(opts) do t[k] = v end
    t.pins = { { spell = 1, from = 15, to = 25 } }; return t end)())
  eq(greyPin.steps[1].to, 20, "custom: a swap stops where its recipe turns grey"); eq(greyPin.reached, 25, "custom: then the planner goes on")
  local opt = PL.Options({ A, B, Cr }, 1, 10, (function() local t = {}; for k, v in pairs(opts) do t[k] = v end
    t.out = { [2] = true }; return t end)())
  eq(#opt, 2, "options: recipes that give a point at the step's start (Later needs 15)")
  eq(opt[1].recipe.spellID, 1, "options: cheapest a point first"); eq(opt[1].crafts, 9, "options: crafts for the step's points")
  eq(opt[2].out, true, "options: a left-out recipe is listed, marked"); eq(opt[1].cost, 90, "options: crafts x materials")
  local opt2 = PL.Options({ A, B, Cr }, 15, 25, opts)
  local byId = {}
  for _, o in ipairs(opt2) do byId[o.recipe.spellID] = o end
  eq(byId[1].to, 20, "options: where a recipe turns grey"); eq(byId[3].cost, byId[3].crafts * 30 + 50, "options: learning counted when not known")
  eq(PL.Options({ Cr }, 15, 25, opts, { [3] = true })[1].cost, byId[3].crafts * 30, "options: not paid again when an earlier step learns it")
  local unknownFee = PL.Plan({ Cr }, 15, 20, { cost = function() return 1 end, learn = function() return { kind = "trainer" } end })
  eq(unknownFee.steps[1].learn.kind, "trainer", "plan: a trainer recipe with an unknown fee is still planned")
  -- Objectives. At skill 20: O is orange (a point a craft), G is green (1 in 4) and sells for twice
  -- its cost, P is orange and sells well. The old sales switch let G's profit make it free, so
  -- the lowest chance won (Alchemy 102-150: 140 green Elixirs of Minor Agility for 18 points).
  local O = { spellID = 11, name = "Orange", learnedAt = 1, yellow = 30, green = 35, grey = 40, reagents = { { id = 1, qty = 1 } } }
  local G = { spellID = 12, name = "Green", learnedAt = 1, yellow = 5, green = 10, grey = 25, reagents = { { id = 2, qty = 1 } } }
  local P = { spellID = 13, name = "Orange seller", learnedAt = 1, yellow = 30, green = 35, grey = 40, reagents = { { id = 3, qty = 1 } } }
  local ocost = { [11] = 90, [12] = 100, [13] = 120 }
  local oval = { [11] = 50, [12] = 200, [13] = 300 }
  local units = { [11] = 100, [12] = 100, [13] = 100 }
  local function o(objective, extra)
    local t = { known = { [11] = true, [12] = true, [13] = true }, cost = function(r) return ocost[r.spellID] end,
      value = function(r) return oval[r.spellID] end,
      resale = function(r) return { each = oval[r.spellID], units = units[r.spellID] } end, objective = objective }
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
  end
  eq(ns.ProfessionInfo.Chance(20, G), 0.25, "chance: green falls towards grey")
  local pc = PL.Plan({ O, G }, 20, 25, o("cost"))
  eq(pc.steps[1].recipe.spellID, 11, "objective cost: the orange recipe"); eq(pc.crafts, 5, "objective cost: a craft a point"); eq(pc.credit, 0, "objective cost: no sales counted")
  eq(pc.value, 250, "objective cost: what the crafts sell for is still shown")
  local pn = PL.Plan({ O, G }, 20, 25, o("net"))
  eq(pn.steps[1].recipe.spellID, 12, "objective net: full resale picks the profitable low-chance recipe")
  eq(pn.crafts > 20, true, "objective net: and many more crafts")
  local pb = PL.Plan({ O, G }, 20, 25, o("balanced"))
  eq(pb.steps[1].recipe.spellID, 11, "objective balanced: profit covers at most 3/4 of materials, so the chance still counts")
  eq(pb.credit, 5 * 50, "objective balanced: the orange crafts' sales counted")
  eq(PL.Plan({ O, G }, 20, 25, o(nil, { net = true })).objective, "balanced", "objective: the old sales switch means balanced")
  -- profitable leveling stays: an orange recipe that sells well wins under balanced, not under cost
  eq(PL.Plan({ O, P }, 20, 25, o("balanced")).steps[1].recipe.spellID, 13, "objective balanced: a profitable recipe is preferred")
  eq(PL.Plan({ O, P }, 20, 25, o("cost")).steps[1].recipe.spellID, 11, "objective cost: the cheaper materials")
  -- the market only takes so many: past them nothing is credited
  units[13] = 2
  local pa = PL.Plan({ O, P }, 20, 25, o("balanced"))
  eq(pa.steps[1].recipe.spellID, 13, "absorption: the seller first"); eq(pa.steps[1].to, 22, "absorption: until the market's share is used")
  eq(pa.steps[2].recipe.spellID, 11, "absorption: then the cheaper one"); eq(pa.steps[1].credited, 2, "absorption: crafts credited")
  units[13] = 100
  -- 80 robes of an item the market takes 18 of: never counted as 80 sales, on any objective
  units[12] = 6
  local flood = PL.Plan({ O, G }, 20, 25, o("net", { resale = function(r) return { each = oval[r.spellID], units = units[r.spellID], vendor = 10 } end }))
  local gSold, gVal = 0, 0
  for _, st in ipairs(flood.steps) do if st.recipe.spellID == 12 then gSold = gSold + st.sold end end
  eq(gSold <= 6, true, "most profit: no more AH sales of an item than the market takes: " .. gSold)
  eq(flood.value <= 6 * 200 + 100 * 50, true, "most profit: AH sales value capped")
  eq(flood.vendorValue, flood.over * 10, "most profit: the rest at vendor price")
  local floodCost = PL.Plan({ O, G }, 20, 25, o("cost"))
  eq(floodCost.sold <= 100, true, "lowest cost: the sell figure is capped too")
  local gOnly = PL.Plan({ G }, 20, 25, o("net", { resale = function(r) return { each = oval[r.spellID], units = units[r.spellID], vendor = 10 } end }))
  eq(gOnly.sold, 6, "one recipe: 6 sold"); eq(gOnly.over, gOnly.crafts - 6, "and the rest past the market")
  eq(gOnly.value, 6 * 200, "only the sold ones at the AH price")
  units[12] = 100
  local noPace = PL.Plan({ O, P }, 20, 25, o("balanced", { resale = function(r) return { each = oval[r.spellID] } end }))
  eq(noPace.steps[1].recipe.spellID, 11, "absorption: an unknown pace counts no sales")
  local pf = PL.Plan({ O, G, P }, 20, 25, o("fast"))
  eq(pf.crafts, 5, "objective fast: fewest crafts"); eq(pf.steps[1].recipe.spellID, 11, "objective fast: the cheapest of the fastest")
  -- Working Overtime: +4% a rank on yellow and green, never on grey
  eq(ns.ProfessionInfo.OvertimeBonus(5), 0.2, "overtime: five ranks"); eq(ns.ProfessionInfo.OvertimeBonus(9), 0.2, "overtime: capped")
  eq(ns.ProfessionInfo.Chance(20, G, 0.2), 0.45, "overtime: added to a green chance")
  eq(ns.ProfessionInfo.Chance(25, G, 0.2), 0, "overtime: grey stays grey"); eq(ns.ProfessionInfo.Chance(4, G, 0.2), 1, "overtime: orange stays certain")
  local slow, quick = PL.Plan({ G }, 20, 25, o("cost")), PL.Plan({ G }, 20, 25, o("cost", { bonus = 0.2 }))
  eq(quick.crafts < slow.crafts, true, "overtime: fewer crafts planned")
  eq(slow.safe > slow.crafts, true, "safe: luck can cost more crafts on green"); eq(pc.safe, pc.crafts, "safe: none needed on orange")
  -- upfront gold, spending limits
  local price = function(id) return ({ [1] = 90, [2] = 100, [3] = 120 })[id] end
  local own = function(id) return id == 1 and 2 or 0 end
  eq((PL.Cash(pc, own, price)), 3 * 90, "cash: what is owned is not bought")
  local cash = function(p) return (PL.Cash(p, nil, price)) end
  local fits = PL.Within({ O, G }, 20, 25, o("net"), 100000, cash)
  eq(fits.within, "fits", "limit: fits"); eq(fits.steps[1].recipe.spellID, 12, "limit: objective kept when it fits")
  local leaned = PL.Within({ O, G }, 20, 25, o("net"), 600, cash)
  eq(leaned.within, "leaned", "limit: leaned towards cost"); eq(cash(leaned) <= 600, true, "limit: kept under it")
  eq(leaned.objective, "net", "limit: still says its objective")
  local cut = PL.Within({ O, G }, 20, 25, o("cost"), 200, cash, nil, price)
  eq(cut.within, "cut", "limit: cut where the money runs out"); eq(cut.reached, 22, "limit: two crafts' worth"); eq(cut.crafts, 2, "limit: crafts cut")
  eq(PL.Within({ O }, 20, 25, o("cost"), nil, cash).within, nil, "limit: none set")
  local mixed = PL.Plan({ O, G }, 20, 25, o("cost", { known = { [12] = true }, learn = function(r) return r.spellID == 11 and { kind = "trainer", cost = 1000 } or { kind = "known" } end }))
  local mcut = PL.Cut(mixed, 150, nil, price)
  eq(mcut.reached < mixed.reached, true, "cut: stops early"); eq(mcut.learnCost <= 150, true, "cut: learning counted")
  -- Resale (ProfessionView.Resale): lower of lowest and median, the cut, a day's sales a day, deposits
  local rctx = { feeBps = 500, prices = { sale = function() return 1000 end, pace = function() return { perDay = 4 } end },
    quote = function() return { minBuyout = 1000, median = 900 } end, deposit = function() return 40 end }
  local rs = ns.ProfessionView.Resale({ itemID = 5, count = 1 }, rctx)
  eq(rs.value, 855, "resale: the lower of lowest and median, less the cut"); eq(rs.each, 845, "resale: a quarter of posts lose the deposit")
  eq(rs.units, 2 * PL.ABSORB_DAYS, "resale: a few days of your share (half) of the sales")
  eq(rs.vendor, 0, "resale: no vendor price known")
  rctx.sellPrice = function() return 30 end
  eq(ns.ProfessionView.Resale({ itemID = 5, count = 2 }, rctx).vendor, 60, "resale: what a vendor pays for the craft's output")
  rctx.demand = function() return { level = "under", support = { above = 0, looks = 5 } } end
  local rc = ns.ProfessionView.Resale({ itemID = 5, count = 2 }, rctx)
  eq(rc.caution, true, "resale: price may not hold"); eq(rc.units, math.floor(1 * PL.ABSORB_DAYS / 2), "resale: half your share, in crafts of two")
  rctx.prices.pace = function() return nil end
  eq(ns.ProfessionView.Resale({ itemID = 5 }, rctx).units, nil, "resale: unknown pace, no units")
  local mats = PL.Materials(plan, function(id) return id == 1 and 5 or 0 end)
  eq(mats[1].id, 1, "materials: most needed first"); eq(mats[1].missing, mats[1].qty - 5, "materials: what you own is taken off")
  eq(PL.Target(30, 75), 75, "target: the cap"); eq(PL.Target(75, 75), 100, "target: 25 more at the cap")
end

-- Demand: does the sales pace back a price (Core/Services/Demand.lua)
do
  local DM = ns.Demand
  local money = function(c) return C.Format(c) end
  local H = DM.New()
  local day, t0 = 86400, 1800000000
  -- history: packed, merged, kept short
  DM.Record(H, 7, t0, 10, 500, 520)
  DM.Record(H, 7, t0 + 600, 12, 480, nil) -- within the merge window: replaces the last look
  local pts = DM.Unpack(H.pts[7])
  eq(#pts, 1, "demand: looks closer than the merge window are one"); eq(pts[1][2], 12, "demand: the last of them wins")
  eq(pts[1][3], 480, "demand: lowest kept"); eq(pts[1][4], nil, "demand: missing buy-a-few stays empty")
  DM.Record(H, 7, t0 + 3600, 0, nil, nil)
  eq(DM.Unpack(H.pts[7])[2][3], nil, "demand: nothing listed has no lowest")
  for i = 1, 80 do DM.Record(H, 8, t0 + i * 3600, i, 10000, 10000) end
  local kept = DM.Unpack(H.pts[8])
  eq(#H.pts[8] <= DM.MAX_BYTES, true, "demand: an item's line stays under the size cap")
  eq(kept[#kept][2], 80, "demand: the newest look kept"); eq(kept[1][2] > 1, true, "demand: the oldest dropped first")
  DM.Record(H, 8, t0 + 20 * day, 1, 100, 100)
  eq(#DM.Unpack(H.pts[8]), 1, "demand: looks older than two weeks dropped")
  eq(DM.Pack(DM.Unpack("5:1:2:;")), "5:1:2:;", "demand: pack and unpack round trip")
  local big = DM.New(); DM.Record(big, 1, t0, 1, 3000000000, 3000000000)
  eq(DM.Unpack(big.pts[1])[1][3], 3000000000, "demand: prices past 2^31 copper kept")
  DM.Record(big, 1, t0 - 7200, 9, 5, 5)
  eq(DM.Unpack(big.pts[1])[1][2], 1, "demand: an older look never overwrites a newer one")
  -- prune: stale items and too many items go; views too
  local P2 = DM.New()
  P2.pts[1] = DM.Pack({ { t0, 1, 1, 1 } }); P2.pts[2] = DM.Pack({ { t0 + 15 * day, 1, 1, 1 } })
  P2.views[3] = t0; P2.views[4] = t0 + 15 * day
  DM.Prune(P2, t0 + 16 * day)
  eq(P2.pts[1], nil, "demand: an item not seen for two weeks is dropped"); eq(P2.pts[2] ~= nil, true, "demand: a recent item stays")
  eq(P2.views[3], nil, "demand: old views dropped"); eq(P2.views[4], t0 + 15 * day, "demand: recent views kept")
  local old = DM.MAX_ITEMS; DM.MAX_ITEMS = 1
  P2.pts[5] = DM.Pack({ { t0 + 15.5 * day, 1, 1, 1 } }); DM.Prune(P2, t0 + 16 * day)
  eq(P2.pts[2], nil, "demand: past the cap the least recently seen goes"); eq(P2.pts[5] ~= nil, true, "demand: the newest stays")
  DM.MAX_ITEMS = old
  -- tracked: order, no repeats, seen filter, cap
  local tr = DM.Tracked({ { [5] = true, [3] = true }, { 3, 9, 4 }, { [1] = true } }, function(id) return id ~= 4 end, 4)
  eq(table.concat(tr, ","), "3,5,9,1", "demand: tracked in order, deduplicated, filtered, capped")
  -- price support from your own looks (lowest at the moment = where AHledger's counted sales were)
  local function looks(list) local out = {} for i, lo in ipairs(list) do out[i] = { t0 + (i - 1) * 8 * 3600, 5, lo, lo } end return out end
  local now = t0 + 3 * day
  local held = DM.PriceSupport(looks({ 400, 420, 410, 380, 405 }), 400, now)
  eq(held.level, "held", "demand: lowest at or above the price in most looks"); eq(held.above, 5, "demand: 380 is within 5% of 400")
  eq(DM.PriceSupport(looks({ 90, 100, 95, 400, 110 }), 165, now).level, "under", "demand: mostly lower: sales likely cheaper")
  eq(DM.PriceSupport(looks({ 90, 400, 95, 400, 410 }), 165, now).level, "mixed", "demand: half and half")
  eq(DM.PriceSupport(looks({ 400, 400, 400 }), 400, now), nil, "demand: too few looks say nothing")
  local tight = { { t0, 5, 400 }, { t0 + 60, 5, 400 }, { t0 + 120, 5, 400 }, { t0 + 180, 5, 400 } }
  eq(DM.PriceSupport(tight, 400, t0 + 200), nil, "demand: looks within one hour are not a week")
  eq(DM.PriceSupport(looks({ 400, 400, 400, 400 }), 400, t0 + 30 * day), nil, "demand: only this week's looks count")
  -- unsettled: Black Rose, 7-day 4g 08s against 30-day 1g 12s
  local rose = { soldPerDay = 5.2, median = 16500, minBuyout = 16500, quantity = 3, median7d = 40874, median30d = 11240 }
  local a = DM.Assess(rose, nil, 16500, now)
  eq(a.level, "unsettled", "demand: medians far apart, no own looks: unsettled"); eq(DM.Caution(a), true, "demand: unsettled is a caution")
  eq(DM.Lines(a, money)[1].text, "Sales pace not tied to a price: 7-day median 4g 08s 74c, 30-day 1g 12s 40c", "demand: unsettled wording")
  eq(DM.Assess({ soldPerDay = 5, median7d = 100, median30d = 120 }, nil, 100, now), nil, "demand: steady medians, no looks: nothing to say")
  eq(DM.Assess({ median7d = 100, median30d = 400 }, nil, 100, now), nil, "demand: no pace, no verdict")
  local b = DM.Assess(rose, looks({ 40000, 39000, 41000, 40500 }), 16500, now)
  eq(b.level, "held", "demand: your looks beat the medians: the lowest sat at 4g all week")
  eq(DM.Caution(b), false, "demand: held is no caution")
  local c = DM.Assess(rose, looks({ 9000, 9500, 40000, 8000 }), 16500, now)
  eq(c.level, "under", "demand: lowest under 1g 65s in 3 of 4 looks")
  eq(DM.Lines(c, money)[1].text, "Your scans this week: lowest was under this price in 3 of 4, so its sales were likely cheaper", "demand: under wording")
  eq(DM.Short(c)[1][2], "sales likely cheaper (3 of 4 scans lower)", "demand: short tooltip wording")
  -- supply: a fresh pile at a lower price, and stock that stays high
  local pile = { { t0, 10, 500 }, { t0 + 3600 * 8, 12, 510 }, { t0 + 3600 * 16, 9, 490 }, { t0 + 3600 * 24, 40, 300 } }
  local sp = DM.Supply(pile, t0 + 3600 * 25)
  eq(sp and sp.kind, "pile", "demand: stock jumped at a lower price"); eq(sp and sp.usual, 10, "demand: the usual stock")
  local samePrice = { { t0, 10, 500 }, { t0 + 3600 * 8, 12, 510 }, { t0 + 3600 * 16, 9, 490 }, { t0 + 3600 * 24, 40, 500 } }
  eq(DM.Supply(samePrice, t0 + 3600 * 25), nil, "demand: more stock at the same price is no pile")
  local high = {}
  for i = 0, 5 do high[#high + 1] = { t0 + i * 6 * 3600, 10, 500 } end
  for i = 0, 3 do high[#high + 1] = { t0 + 3 * day + i * 12 * 3600, 30, 500 } end
  local sh = DM.Supply(high, t0 + 5 * day)
  eq(sh and sh.kind, "high", "demand: stock well above usual for a day and a half")
  eq(DM.Assess({ soldPerDay = 3 }, high, 500, t0 + 5 * day).supply.kind, "high", "demand: supply alone still reported")
  -- your own auctions: sold prices from mail, asked prices from Hand's posts
  local posts = {}
  DM.LogPost(posts, { t = t0, id = 3420, each = 17000, qty = 1 }, t0)
  DM.LogPost(posts, { t = t0 + 10, id = 3420, each = 21000, qty = 2 }, t0 + 10)
  DM.LogPost(posts, { t = t0 + 20, id = 99, each = 5, qty = 1 }, t0 + 20)
  DM.LogPost(posts, { id = 1, each = 0, qty = 1 }, t0 + 30)
  eq(#posts, 3, "demand: posts logged, a zero price ignored")
  local ledger = { entries = {
    { t = t0 + 3600, kind = "sell", src = "ah", id = 3420, name = "Black Rose", qty = 1, total = 17000 },
    { t = t0 + 7200, kind = "sell", src = "ah", name = "Black Rose", qty = 2, total = 34000 },
    { t = t0 + 7300, kind = "sell", src = "vendor", id = 3420, name = "Black Rose", qty = 1, total = 50 },
    { t = t0 - 100 * day, kind = "sell", src = "ah", id = 3420, name = "Black Rose", qty = 1, total = 1 } },
    failed = { { t = t0 + day, reason = "expired", id = 3420, name = "Black Rose", qty = 2 } } }
  local o = DM.Own(ledger, posts, 3420, "Black Rose", t0 - 90 * day + 50 * day)
  eq(o.sold, 2, "own: AH sales by ID or name, vendor sales and old ones left out"); eq(o.soldEach, 17000, "own: median price each")
  eq(o.returned, 1, "own: the expired auction"); eq(o.askedEach, 21000, "own: its post asked 2g 10s")
  eq(DM.OwnText(o, money), "2 sold ~1g 70s 00c, 1 came back (asked ~2g 10s 00c)", "own: wording")
  eq(DM.Own({ entries = {}, failed = {} }, posts, 3420, "Black Rose", 0), nil, "own: nothing to say")
  eq(DM.OwnText({ sold = 0, returned = 5, askedEach = 20000, asked = 1 }, money), "5 came back (1 asked ~2g 00s 00c)", "own: only the matched ones say what they asked")
  local exact = { { t = t0, id = 5, each = 900, qty = 20 }, { t = t0 + 5, id = 5, each = 100, qty = 1 } }
  local one = DM.Own({ entries = {}, failed = { { t = t0 + 60, reason = "expired", id = 5, name = "x", qty = 1 } } }, exact, 5, "x", 0)
  eq(one.askedEach, 100, "own: the post of the same count matched first")
  local late = { entries = {}, failed = { { t = t0 + 10 * day, reason = "expired", id = 3420, name = "Black Rose", qty = 1 } } }
  eq(DM.Own(late, posts, 3420, "Black Rose", 0).askedEach, nil, "own: a post too long before is not matched")
  -- flips and appraisal: a caution halves the quantity and says why; no demand changes nothing
  local q = { minBuyout = 16500, median = 16500, quantity = 3, soldPerDay = 5.2, median7d = 40874, median30d = 11240 }
  local plain = ns.VendorDeals.Evaluate({ vendor = 5000, quote = q, feeBps = 500, minProfit = 100, minPerDay = 1 })
  eq(plain.suggest, 5, "flip: a day's sales without the demand check"); eq(plain.caution, nil, "flip: no caution without it")
  local cr = ns.VendorDeals.Evaluate({ vendor = 5000, quote = q, feeBps = 500, minProfit = 100, minPerDay = 1,
    demand = function(sale) return DM.Assess(q, nil, sale, now) end })
  eq(cr.deal, true, "flip: still a deal"); eq(cr.caution, true, "flip: but with a caution"); eq(cr.suggest, 3, "flip: half a day's sales, rounded")
  local found = false
  for _, l in ipairs(ns.VendorDeals.Lines(cr, money, 5)) do if l.left:find("price unsettled", 1, true) then found = true end end
  eq(found, true, "flip lines say why")
  local ap = ns.Appraisal.Classify({ id = 3420, count = 3, sell = 12, quote = q }, { feeBps = 500, minGain = 100,
    demand = function(id, sale) return DM.Assess(q, nil, sale, now) end })
  eq(ap.group, "ah", "appraisal: still the AH"); eq(ap.why, "few listed: price may move; price unsettled this week", "appraisal: says the pace may not hold"); eq(ap.caution, true, "appraisal: caution flag")
end

-- Deposits (Core/Deposit.lua): one rule for posting, cancelling and the ledger
do
  local DP = ns.Deposit
  eq(DP.Formula(1250, 3, 1), 750, "Black Rose (12s 50c), 24h: 7s 50c, what the server charged and the sale mail paid back")
  eq(DP.Formula(1250, 2, 1), 250, "8h is 20% of the vendor price"); eq(DP.Formula(1250, 1, 1), 62, "2h is 5%, rounded down")
  eq(DP.Formula(1250, 3, 20), 15000, "a stack pays for every unit")
  eq(DP.Formula(1, 3, 18), 10, "the whole stack is rounded once (18 at 1c for 24h: 10c, as a sale mail showed)")
  eq(DP.Formula(0, 3, 1), 1, "1c minimum"); eq(DP.Formula(3, 1, 1), 1, "minimum for a cheap short post")
  eq(DP.Formula(nil, 3, 1), nil, "vendor price not known"); eq(DP.Formula(100, 4, 1), nil, "no such duration"); eq(DP.Formula(100, 3, 0), nil, "nothing posted")
  local oldInfo = C_Item
  C_Item = { GetItemInfo = function(id)
    if id == 3420 then return "Black Rose", nil, 1, 1, 1, "Trade Goods", "Herb", 20, "", 1, 1250 end
    if id == 77 then return "Odd" end
  end }
  eq(DP.SellPrice(3420), 1250, "vendor price from the item data"); eq(DP.SellPrice(77), nil, "not loaded yet")
  -- the game's client answer is only a fallback: it said 1c for Black Rose while the server took 7s 50c
  C_AuctionHouse = { CalculateCommodityDeposit = function() return 1 end }
  local q, how = DP.Quote(3420, 3, 1)
  eq(q, 750, "quote: the vendor-price rule wins over a wrong client answer"); eq(how, "vendor", "quote: says where it came from")
  q, how = DP.Quote(77, 3, 2)
  eq(q, 1, "quote: the client's answer when the vendor price is not known"); eq(how, "game", "quote: from the game")
  C_AuctionHouse = nil
  eq(DP.Quote(77, 3, 2), nil, "quote: nothing to go on")
  -- an auction that is up: what cancelling (or letting it expire) loses
  local up = { id = 3420, qty = 1, timeLeftSeconds = 20 * 3600 }
  local d, exact = DP.ForAuction(up)
  eq(d, 750, "auction up: worked out for the 24h post its time left fits"); eq(exact, false, "auction up: an estimate")
  d, exact = DP.ForAuction({ id = 3420, qty = 2, timeLeftSeconds = 3 * 3600 })
  eq(d, 500, "3h left fits an 8h post (2 x 2s 50c)")
  eq(DP.ForAuction({ id = 3420, qty = 1, timeLeft = 3 }), 750, "time-left band 3 is a 24h post")
  d, exact = DP.ForAuction({ id = 3420, qty = 3, timeLeftSeconds = 600 }, { each = 750 })
  eq(d, 2250, "what Hand paid, per unit, for what is left"); eq(exact, true, "exact when Hand posted it")
  eq(DP.ForAuction({ id = 3420, qty = 1, sold = true }), nil, "sold: the deposit came back, nothing to lose")
  eq(DP.ForAuction(nil), nil, "no auction")
  -- an auction that came back by mail
  d, exact = DP.Forfeited(3420, 2, nil, 3)
  eq(d, 1500, "came back: worked out at the duration guessed"); eq(exact, false, "came back: an estimate")
  d, exact = DP.Forfeited(3420, 2, { each = 250 }, 3)
  eq(d, 500, "came back: what Hand paid"); eq(exact, true, "came back: exact")
  eq(DP.Forfeited(77, 1, nil, 3), nil, "came back: not known")
  -- /meye deposits
  local lines = DP.Report(3420, 1)
  eq(lines[1]:find("vendor price", 1, true) ~= nil, true, "report: vendor price line")
  eq(lines[4], "  24h: 7s 50c from the vendor price, game says ?", "report: each duration")
  ns.hand = { depositChecks = {} }
  for i = 1, 25 do DP.AddCheck(ns.hand.depositChecks, { id = 3420, name = "Black Rose", qty = 1, duration = 3, quoted = 750, game = 1, measured = 750 + i - i }) end
  eq(#ns.hand.depositChecks, DP.KEEP_CHECKS, "checks kept to the last few")
  eq(DP.CheckText(ns.hand.depositChecks[1]), "Black Rose x1, 24h: took 7s 50c (Hand worked out 7s 50c, game said 1c)", "check line")
  eq(#DP.Report(nil), 6, "report without an item: the last 5 checks under a heading")
  ns.hand = nil
  C_Item = oldInfo
end

-- Does anyone on this market have a profession? (Bags and the tooltip skip disenchanting when not)
do
  local SK = ns.Skills
  local profs = { ["A-PvP"] = { market = "PvP/Horde", list = { Alchemy = { skill = 100 } } },
    ["B-PvE"] = { market = "PvE/Alliance", list = { Enchanting = { skill = 50 } } } }
  eq(SK.Has(profs, "Enchanting", "PvP/Horde"), false, "nobody on PvP Horde enchants")
  eq(SK.Has(profs, "Enchanting", "PvE/Alliance"), true, "an Alliance enchanter")
  eq(SK.Has(profs, "Enchanting", nil), true, "any market")
  eq(SK.Has({}, "Enchanting", "PvP/Horde"), nil, "no characters recorded: can't say")
  eq(SK.Has(profs, "Enchanting", "PvE/Horde"), nil, "no character on that market: can't say")
end

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
