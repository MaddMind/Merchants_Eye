-- Runs Merchant's Hand's pure modules outside WoW: lua5.1 Hand/Tests/run.lua  (from the addon root)
local ns = {}
for _, f in ipairs({ "Core/Currency.lua", "Core/Services/Profit.lua", "Hand/Services/Pricing.lua", "Hand/Services/Query.lua", "Hand/Services/Results.lua", "Hand/Services/Undercut.lua" }) do assert(loadfile(f))("MerchantsEye", ns) end

local passed, failed = 0, 0
local function eq(a, b, msg)
  if a == b then passed = passed + 1
  else failed = failed + 1; print("FAIL " .. msg .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end
end
local C, P = ns.Currency, ns.Pricing

-- Parse
eq(C.Parse("1g 2s 3c"), 10203, "parse full"); eq(C.Parse("1g02s03c"), 10203, "parse packed")
eq(C.Parse("25s"), 2500, "parse silver"); eq(C.Parse("1.5g"), 15000, "parse decimal gold")
eq(C.Parse("150"), 150, "parse bare copper"); eq(C.Parse(""), nil, "parse empty")
eq(C.Parse("abc"), nil, "parse junk"); eq(C.Parse("5x"), nil, "parse bad unit")
eq(C.Parse(C.Format(123456)), 123456, "parse round trip")

-- Net and floor (5% cut)
local net, cut = P.Net(1000, 3, 500); eq(net, 2850, "net"); eq(cut, 150, "cut")
eq(P.Floor(nil, nil, 500), 1, "floor without data")
eq(P.Floor(950, nil, 500), 999, "floor returns your cost after the cut")
eq(P.Floor(nil, 95, 500), 101, "floor beats the vendor after the cut")
eq(P.Floor(950, 2000, 500), 2106, "higher of cost and vendor")

local tiers = { { unitPrice = 500, quantity = 3 }, { unitPrice = 520, quantity = 40 } }

-- Match the lowest by default (the newest sells first at the same price), a day's sales
local s = P.Suggest({ tiers = tiers, have = 20, perDay = 5.4, cutBps = 500 })
eq(s.price, 500, "matches the lowest by default"); eq(s.basis, "match", "basis match")
eq(s.qty, 5, "about a day's sales"); eq(s.lowestQty, 3, "lowest quantity"); eq(s.cheaper, 0, "nothing cheaper")
eq(s.same, 3, "the lowest seller's 3 are at your price, not ahead")
s = P.Suggest({ tiers = tiers, have = 20, perDay = 5.4, cutBps = 500, mode = "undercut" })
eq(s.price, 499, "undercut lowest by 1c"); eq(s.basis, "undercut", "basis undercut"); eq(s.same, 0, "nobody at 1c under")

-- Your place in line: only cheaper stock is ahead; at your price is competition; dearer ignored
local q = P.Queue({ { unitPrice = 90, quantity = 5 }, { price = 95, quantity = 3 }, { unitPrice = 100, quantity = 6 }, { unitPrice = 120, quantity = 9 } }, 100)
eq(q.cheaper, 8, "queue: only cheaper is ahead"); eq(q.same, 6, "queue: six at your price"); eq(q.cost, 90 * 5 + 95 * 3, "queue: cost of the cheaper")
eq(q.cheapest, 90, "queue: cheapest"); eq(P.Queue({}, nil), nil, "queue: no price")
eq(P.Queue({ { unitPrice = 100 } }, 100).same, 1, "queue: quantity defaults to one")

-- Custom undercut
eq(P.Suggest({ tiers = tiers, have = 1, undercut = 100, mode = "undercut" }).price, 400, "undercut 1s")

-- Already listed a day's worth
s = P.Suggest({ tiers = tiers, have = 20, perDay = 5, ownQty = 5 })
eq(s.qty, 0, "nothing more when a day's sales are listed")
s = P.Suggest({ tiers = tiers, have = 20, perDay = 5, ownQty = 2 })
eq(s.qty, 3, "tops up to a day's sales")

-- Capped by what you have; slow sellers still get one
eq(P.Suggest({ tiers = tiers, have = 2, perDay = 9 }).qty, 2, "capped at bags")
eq(P.Suggest({ tiers = tiers, have = 10, perDay = 0.2 }).qty, 1, "slow seller posts one")

-- Pace unknown: everything
s = P.Suggest({ tiers = tiers, have = 7 }); eq(s.qty, 7, "unknown pace posts all")

-- Floor: lowest seller is under your cost
s = P.Suggest({ tiers = tiers, have = 5, cost = 570, cutBps = 500 })
eq(s.basis, "floor", "basis floor"); eq(s.price, 599, "posts at the floor"); eq(s.cheaper, 43, "units cheaper than you")

-- Nobody listing: market, else none
s = P.Suggest({ tiers = {}, have = 5, market = 800 }); eq(s.price, 800, "market price"); eq(s.basis, "market", "basis market")
s = P.Suggest({ tiers = {}, have = 5 }); eq(s.price, nil, "no price"); eq(s.basis, "none", "basis none")
s = P.Suggest({ tiers = {}, have = 5, market = 50, vendorSell = 80 }); eq(s.price, 85, "market raised to the vendor floor")

-- Never below 1c
eq(P.Suggest({ tiers = { { unitPrice = 1, quantity = 1 } }, have = 1 }).price, 1, "1c minimum")

-- Pricing modes
local m = { tiers = tiers, have = 5, market = 600, cost = 400, cutBps = 500 }
local function with(t) local x = {}; for k, v in pairs(m) do x[k] = v end; for k, v in pairs(t) do x[k] = v end; return P.Suggest(x) end
eq(with({ mode = "match" }).price, 500, "match the lowest")
eq(with({ mode = "market" }).price, 600, "market")
eq(with({ mode = "pct", pct = 90 }).price, 540, "90% of market")
local mg = with({ mode = "margin", margin = 25 }); eq(mg.basis, "margin", "margin basis")
eq(P.Net(mg.price, 1, 500) >= 500 and P.Net(mg.price - 1, 1, 500) < 500, true, "cost + 25% after the cut: " .. mg.price)
eq(with({ mode = "margin", cost = false }).basis, "match", "no cost: margin falls back to matching the lowest")
eq(with({ mode = "market", market = false }).price, 500, "no market: falls back to the lowest price")
eq(with({ mode = "pct", pct = 50 }).basis, "floor", "half of market is under the cost floor")
eq(with({ mode = "match", tiers = {} }).price, 600, "nobody listing: match falls back to market")

-- Query
local Q, R = ns.Query, ns.Results
local qs = Q.Parse("linen cloth/exact; wool cloth/EXACT")
eq(#qs, 2, "two searches"); eq(qs[1].text, "linen cloth", "name kept"); eq(qs[1].exact, true, "exact")
eq(qs[2].exact, true, "filters ignore case")
qs = Q.Parse("/rare/epic/weapon/30-20/usable")
eq(qs[1].text, "", "no name"); eq(#qs[1].qualities, 2, "two qualities"); eq(qs[1].qualities[1], 3, "rare")
eq(qs[1].class, 2, "weapon"); eq(qs[1].minLevel, 20, "level range ordered"); eq(qs[1].maxLevel, 30, "max level")
eq(qs[1].usable, true, "usable")
qs = Q.Parse("silk/<1g 50s/<80%")
eq(qs[1].maxPrice, 15000, "price cap"); eq(qs[1].maxPct, 80, "market cap")
eq(Q.Parse("bolt/25")[1].minLevel, 25, "single level")
eq(Q.Parse("x/trade")[1].class, 7, "trade goods")
eq(Q.Parse("/new")[1].new, true, "not collected filter"); eq(Q.Parse("x/uncollected")[1].new, true, "uncollected alias")
eq(Q.Parse("/unlearned")[1].unlearned, true, "unlearned recipes"); eq(Q.Parse("/unlearned")[1].class, 9, "unlearned means recipes")
eq(Q.ToText("pet", { new = true }), "pet/new", "not collected written out")
eq(Q.Words(Q.Parse("/unlearned")[1]):find("haven't learned", 1, true) ~= nil, true, "unlearned in words")
local bad, why = Q.Parse("linen/shiny"); eq(bad, nil, "unknown filter refused"); eq(why:find("/shiny", 1, true) ~= nil, true, "says which")
eq(Q.Parse(""), nil, "empty refused"); eq(Q.Parse(" ; ; "), nil, "only separators refused")
eq(Q.Parse("/<5g")[1].maxPrice, 50000, "a price cap alone is a search (as from the Filter panel)")
eq(Q.Parse("/any"), nil, "match any alone is not a search")
eq(Q.Parse("/exact"), nil, "exact needs a name")
eq(#Q.Parse("a;b;;c"), 3, "empty parts skipped")
-- Stat filters: every word on one tooltip line
qs = Q.Parse("/armor/+shadow spell damage/+agility")
eq(#qs[1].stats, 2, "two stat filters"); eq(qs[1].stats[1][1], "shadow", "stat words")
eq(Q.Parse("/+agility") ~= nil, true, "a stat alone is a search")
eq(Q.StatsMatch(qs[1].stats, { "Leather", "+5 Agility", "Equip: Increases damage done by Shadow spells and effects by up to 7." }), true, "both stats found")
eq(Q.StatsMatch(qs[1].stats, { "+5 Agility", "+7 Shadow Resistance" }), false, "resistance is not spell damage")
eq(Q.StatsMatch(Q.Parse("/+shadow spell damage")[1].stats, { "+7 Shadow Spell Damage" }), true, "suffix wording")
eq(Q.StatsMatch(Q.Parse("/+agi")[1].stats, { "+5 Agility" }), true, "word starts match")
eq(Q.StatsMatch(Q.Parse("/+int")[1].stats, { "Requires Level 20, Paint" }), false, "no match inside a word")
-- random suffixes: the name counts when the item-key tooltip lacks the suffix's stats
local sfx, sname = Q.SuffixStats("Honed Stiletto of the Monkey")
eq(sfx and table.concat(sfx, ","), "+ Agility,+ Stamina", "of the Monkey adds agility and stamina")
eq(sname, "of the Monkey", "suffix as written")
eq(Q.SuffixStats("Monkey Wrench"), nil, "no suffix")
eq(Q.SuffixStats("Bracers of Fire Resistance") and Q.SuffixStats("Bracers of Fire Resistance")[1], "+ Fire Resistance", "single-stat suffix")
local bare = { "Honed Stiletto", "One-Hand", "Dagger", "15 - 29 Damage" }
eq(Q.StatsMatch(Q.Parse("/+agility")[1].stats, bare), false, "bare tooltip has no agility")
eq(Q.StatsMatch(Q.Parse("/+agility")[1].stats, Q.WithSuffixStats(bare, "Honed Stiletto of the Monkey")), true, "suffix name supplies agility")
eq(Q.StatsMatch(Q.Parse("/+intellect")[1].stats, Q.WithSuffixStats(bare, "Honed Stiletto of the Monkey")), false, "but not intellect")
eq(#Q.WithSuffixStats(bare, "Honed Stiletto"), 4, "no suffix: lines unchanged")
eq(Q.StatsMatch(Q.Parse("/+spell damage")[1].stats, Q.WithSuffixStats({}, "Robe of Shadow Wrath")), true, "wrath suffix is spell damage")
eq(Q.StatsMatch({}, {}), true, "no stat filters keep everything")
-- stat searches also look for random-suffix gear by name
eq(Q.StatsMatch(Q.Parse("/+spell damage")[1].stats, Q.WithSuffixStats({}, "Jagged Dagger of Magic")), true, "of Magic is spell damage")
eq(Q.StatsMatch(Q.Parse("/+healing")[1].stats, Q.WithSuffixStats({}, "Jagged Dagger of Magic")), true, "of Magic is healing too")
eq(Q.StatFromText("spell damage")[1], "damage", "typed stat recognised")
eq(Q.StatFromText("+10 Spell Damage") ~= nil, true, "amount and plus ignored")
eq(Q.StatFromText("int")[1], "intellect", "short name")
eq(Q.StatFromText("linen cloth"), nil, "a name is not a stat")
local texts = {}
for _, s in ipairs(Q.SuffixSearches({ { "damage", "spells" } })) do texts[#texts + 1] = s.text end
eq(table.concat(texts, ","), "of magic,wrath", "spell damage -> of Magic and the wraths, wraths searched once")
local ex = Q.WithSuffixSearches(Q.Parse("spell damage/weapon"))
eq(#ex, 3, "typed stat: its own name search plus two suffix searches")
eq(ex[1].text, "spell damage", "own name search kept"); eq(#ex[1].stats, 0, "and unfiltered")
eq(ex[2].text, "of magic", "suffix search"); eq(ex[2].class, 2, "keeps filters"); eq(#ex[2].stats, 1, "carries the stat")
eq(ex[2].suffixSearch, true, "marked")
ex = Q.WithSuffixSearches(Q.Parse("/+agility"))
local agi = {}
for i = 2, #ex do agi[#agi + 1] = ex[i].text end
eq(table.concat(agi, ","), "of agility,of the falcon,of the monkey,of the tiger,of the wolf", "agility suffixes")
eq(#Q.WithSuffixSearches(Q.Parse("sword/+agility")), 1, "a named search stays as typed")
eq(#Q.WithSuffixSearches(Q.Parse("spell damage/exact")), 1, "exact stays as typed")
eq(#Q.WithSuffixSearches(Q.Parse("linen cloth")), 1, "plain names untouched")
-- stats to leave out
local nq = Q.Parse("/+spell damage/-holy spell damage/-frost spell damage")[1]
eq(#nq.notStats, 2, "two left-out stats")
local generic = { "+ Spell Damage and Healing done by spells" }
local holy = { "Equip: Increases damage done by Holy spells and effects by up to 7." }
eq(Q.StatsMatch(nq.stats, holy) and Q.StatsNone(nq.notStats, holy), false, "holy spell damage left out")
eq(Q.StatsMatch(nq.stats, generic) and Q.StatsNone(nq.notStats, generic), true, "plain spell damage kept")
eq(Q.StatsNone({}, holy), true, "nothing left out keeps everything")
eq(Q.Parse("/-agility") ~= nil, true, "a left-out stat alone is a search")
eq(Q.Parse("20-30")[1].text, "20-30", "a level-looking name is still a name")
eq(Q.Parse("/20-30")[1].minLevel, 20, "level range unaffected")
local only = Q.Parse("spell damage/-holy spell damage/-frost spell damage/-fire spell damage/-arcane spell damage/-nature spell damage/-shadow spell damage")
local st = {}
for _, x in ipairs(Q.WithSuffixSearches(only)) do st[#st + 1] = x.text end
eq(table.concat(st, ","), "spell damage,of magic", "every school left out: no wrath search")
eq(Q.ToText("", { notStats = { "Holy Spell Damage" } }), "/-holy spell damage", "left-out stat written as -")
eq(Q.Words(nq):find("without Holy Spell Damage or Frost Spell Damage", 1, true) ~= nil, true, "in words")
local merged = Q.ParseWith("", { notStats = { { "holy", "spell", "damage" } } })
eq(merged and #merged[1].notStats, 1, "panel's left-out stats join the search")
local recent = { "Wool", "Silk" }
Q.Remember(recent, "silk"); eq(recent[1], "silk", "recent moves to front"); eq(#recent, 2, "no repeat")
for i = 1, 12 do Q.Remember(recent, "q" .. i, 10) end; eq(#recent, 10, "recent capped")

-- Dropdown choices
local pw = Q.ParseWith("", { qualities = { 3 }, class = 2 })
eq(#pw, 1, "dropdowns alone search"); eq(pw[1].class, 2, "type from dropdown"); eq(pw[1].qualities[1], 3, "quality from dropdown")
pw = Q.ParseWith("sword/epic", { qualities = { 3 }, class = 2, stats = { { "agility" } }, minLevel = 10, maxLevel = 20, exact = true })
eq(pw[1].qualities[1], 4, "typed quality wins"); eq(#pw[1].qualities, 1, "not mixed"); eq(pw[1].minLevel, 10, "level from dropdown")
eq(#pw[1].stats, 1, "stat from dropdown"); eq(pw[1].exact, true, "exact from toggle")
eq(Q.ParseWith("", {}), nil, "nothing at all refused")
eq(Q.ParseWith("/+agility", { stats = { { "stamina" } } })[1].stats[2][1], "stamina", "stats add up")

-- Saving dropdown choices as text
eq(Q.ToText("sword", { qualities = { 3 }, class = 2, stats = { "Shadow Spell Damage" }, minLevel = 20, maxLevel = 30, exact = true }),
  "sword/rare/weapon/20-30/exact/+shadow spell damage", "choices written as filters")
eq(Q.ToText("a; b", { usable = true }), "a/usable; b/usable", "each search gets them")
eq(Q.ToText("", { class = 4, stats = { "Agility" } }), "/armor/+agility", "filters alone")
eq(Q.ToText("linen", {}), "linen", "no choices")
local rt = Q.Parse(Q.ToText("", { qualities = { 3, 4 }, class = 2, stats = { "Mana Regen" }, minLevel = 25 }))
eq(rt[1].class, 2, "round trip type"); eq(#rt[1].qualities, 2, "round trip qualities"); eq(rt[1].minLevel, 25, "round trip level")
eq(rt[1].stats[1][2], "per", "a dropdown stat typed back keeps its words")

-- Subtypes and slots
local cf = Q.ClassFilters(Q.Parse("/cloth/chest")[1])
eq(#cf, 2, "cloth chest and robe"); eq(cf[1].classID, 4, "armor"); eq(cf[1].subClassID, 1, "cloth"); eq(cf[2].inventoryType, 20, "robes count as chest")
cf = Q.ClassFilters(Q.Parse("/1h")[1]); eq(#cf, 5, "one-handed covers five weapon types"); eq(cf[1].classID, 2, "weapon")
eq(Q.Parse("/one-handed")[1].sub, "1h", "alias"); eq(Q.Parse("/2h sword")[1].sub, "2h sword", "two words")
cf = Q.ClassFilters(Q.Parse("/weapon")[1]); eq(#cf, 1, "type alone"); eq(cf[1].subClassID, nil, "any subtype")
eq(#Q.ClassFilters(Q.Parse("linen")[1]), 0, "no type: no class filter")
eq(Q.ClassFilters(Q.Parse("/feet")[1])[1].classID, 4, "a slot alone is armor")
eq(Q.ToText("", { class = 4, sub = "leather", slot = "feet" }), "/leather/feet", "subtype and slot written out")
local pw2 = Q.ParseWith("", { class = 2, sub = "dagger" }); eq(pw2[1].sub, "dagger", "subtype from dropdown")

-- Rarity at least, the tree
local rq = Q.Parse("/uncommon+")[1].qualities; eq(#rq, 4, "uncommon and better"); eq(rq[1], 2, "from uncommon")
eq(Q.ToText("", { minQuality = 3, class = 4 }), "/rare+/armor", "rarity at least written out")
local tr = Q.TreeRows({}); eq(tr[1].node.label, "Weapons", "tree starts closed"); eq(#tr, #Q.TREE, "top level only")
local open = { [Q.TREE[2]] = true }; open[Q.TREE[2].children[1]] = true
tr = Q.TreeRows(open); eq(tr[3].node.label, "Cloth", "armor opens to cloth"); eq(tr[4].depth, 2, "cloth opens to slots")
eq(tr[4].node.slot, "head", "first slot"); eq(Q.ClassFilters(tr[6].node)[1].inventoryType, 5, "chest node filters chest")
eq(Q.Parse("/ammo")[1].class, 6, "ammo")

eq(Q.ToText("silk", { maxPrice = 15000, maxPct = 80 }), "silk/<1g50s00c/<80%", "price caps written out")
eq(Q.Parse("silk/<1g50s00c/<80%")[1].maxPrice, 15000, "and read back")

-- Result conditions: below market, vendor pays more, tooltip says, match any
local cq = Q.Parse("/vendor/below 50s/tooltip Unique/any")[1]
eq(cq.vendor, true, "vendor token"); eq(cq.below, 5000, "below token"); eq(cq.tip, "unique", "tooltip token"); eq(cq.any, true, "any token")
eq(Q.Parse("/has bind on equip")[1].tip, "bind on equip", "has is tooltip too")
eq(Q.Parse("/below xyz"), nil, "below needs money")
eq(Q.ToText("", { below = 5000, vendor = true, tip = "unique", any = true }), "/below 50s00c/vendor/tooltip unique/any", "conditions written out")
local back = Q.Parse(Q.ToText("silk", { below = 5000, vendor = true, tip = "Unique", any = true }))[1]
eq(back.below, 5000, "below read back"); eq(back.vendor, true, "vendor read back"); eq(back.tip, "unique", "tip read back"); eq(back.any, true, "any read back")
local pw = Q.ParseWith("", { vendor = true, tip = "unique", below = 100, any = true })
eq(#pw, 1, "conditions alone search"); eq(pw[1].vendor and pw[1].tip and pw[1].below and pw[1].any and true, true, "conditions merged")
eq(Q.ParseWith("", { tip = "" }), nil, "empty tooltip text is no filter")

-- Passes
local P_ = R.Passes
eq(P_({ price = 90, market = 100 }, nil), true, "no query passes")
eq(P_({ price = 90, market = 100 }, {}), true, "no conditions pass")
eq(P_({ price = 90, market = 100 }, { below = 10 }), true, "10 below market")
eq(P_({ price = 91, market = 100 }, { below = 10 }), false, "only 9 below")
eq(P_({ price = 91 }, { below = 10 }), false, "no market: below fails")
eq(P_({ price = 90, vendor = 95 }, { vendor = true }), true, "vendor pays more")
eq(P_({ price = 95, vendor = 95 }, { vendor = true }), false, "vendor pays the same")
eq(P_({ price = 95 }, { vendor = true }), false, "no vendor price")
eq(P_({ price = 1 }, { tip = "unique" }, { "Thing", "Unique-Equipped" }), true, "tooltip says, case ignored")
eq(P_({ price = 1 }, { tip = "unique" }, { "Thing" }), false, "tooltip lacks it")
eq(P_({ price = 1 }, { tip = "unique" }), false, "no tooltip lines")
eq(P_({ price = 200, vendor = 300, market = 100 }, { maxPrice = 100, vendor = true }), false, "all: one fails")
eq(P_({ price = 200, vendor = 300, market = 100 }, { maxPrice = 100, vendor = true, any = true }), true, "any: one holds")
eq(P_({ price = 200, market = 100 }, { maxPrice = 100, maxPct = 80, any = true }), false, "any: none hold")
eq(#R.Collect({}, {}, { { key = 1, price = 10, vendor = 20 }, { key = 2, price = 30, vendor = 20 } }, { vendor = true }), 1, "collect uses conditions")

-- In words
eq(Q.Words(Q.Parse("silk/uncommon+/cloth/chest/20-30/usable/+agility/<1g/vendor/any")[1]),
  'Uncommon or better Cloth Chest items named "silk", level 20-30, that you can use, with Agility, where the price each is at most 1g 00s 00c or a vendor pays more than the price',
  "in words")
eq(Q.Words(Q.Parse("linen cloth/exact")[1]), 'Any items called exactly "linen cloth"', "exact in words")
eq(Q.Words(Q.Parse("/rare/epic/weapon/<80%/below 1g")[1]),
  "Rare or Epic Weapon items, where the price is at most 80% of market and the price is at least 1g 00s 00c below market", "conditions joined with and")
eq(Q.Words(Q.Parse("/+fire spell damage/+shadow spell damage/15")[1]), "Any items, level 15, with Fire Spell Damage and Shadow Spell Damage", "stats by name")

-- Results
eq(R.KeyString({ itemID = 5, itemLevel = 10 }), "5:10:0:0", "key string")
eq(R.Pct(80, 100), 80, "pct"); eq(R.Pct(80, nil), nil, "pct without market")
local rows, seen = {}, {}
R.Collect(rows, seen, { { key = { itemID = 1 }, name = "B", price = 90, market = 100 },
  { key = { itemID = 2 }, name = "A", price = 50, market = 100 }, { key = { itemID = 3 }, name = "C" } })
R.Collect(rows, seen, { { key = { itemID = 1 }, name = "B again", price = 1 } })
eq(#rows, 3, "repeats dropped"); eq(rows[1].pct, 90, "pct added")
R.Sort(rows, "price"); eq(rows[1].name, "A", "sort by price"); eq(rows[3].name, "C", "no price last")
R.Sort(rows, "price", true); eq(rows[1].name, "B", "sort descending"); eq(rows[3].name, "C", "no price still last")
R.Sort(rows, "name"); eq(rows[1].name, "A", "sort by name")
local capped = R.Collect({}, {}, { { key = 1, price = 90, market = 100 }, { key = 2, price = 70, market = 100 }, { key = 3, price = 10 } }, { maxPct = 80 })
eq(#capped, 1, "market cap drops dear and unknown"); eq(capped[1].price, 70, "cheap kept")
eq(#R.Collect({}, {}, { { key = 1, price = 90 }, { key = 2, price = 200 } }, { maxPrice = 100 }), 1, "price cap")
local w = R.Walk({ { unitPrice = 10, quantity = 3 }, { unitPrice = 12, quantity = 5 } }, 5)
eq(w.total, 54, "walk total"); eq(w.top, 12, "walk top price"); eq(w.enough, true, "enough")
eq(R.Walk({ { unitPrice = 10, quantity = 3 } }, 5).got, 3, "walk short")

-- Duration hint: only when the chosen duration likely runs out before these sell
eq(P.DurationHint(24, 0, 5, 8), nil, "sells in 5 h: nothing said for 8h")
local dh = P.DurationHint(3, 0, 1, 2)
eq(dh and dh.better, 8, "1 at 3/day takes 8 h: 2h too short, 8h fits")
eq(dh.detail, "Sells in about 8 h at 3.0/day: 2h likely comes back mostly unsold, 8h suits it", "duration hint detail")
eq(dh.text, "2h likely ends unsold: 8h suits it", "duration hint text")
eq(P.DurationHint(6, 0, 3, 8), nil, "a day's sales at 8h: most sells in time, nothing said")
local far = P.DurationHint(1, 10, 2, 24)
eq(far.better, nil, "nothing fits 12 days"); eq(far.detail:find("of cheaper stock ahead", 1, true) ~= nil, true, "cheaper stock ahead first")
eq(P.DurationHint(2, 1, 3, 24), nil, "two days of stock at 24h: half sells, nothing said")
local some = P.DurationHint(2, 1, 5, 24)
eq(some.detail:find("most likely back unsold", 1, true) ~= nil, true, "starts selling in time, but most comes back")
eq(some.text, "Too many for 24h: likely back unsold", "short text when most comes back")
eq(P.DurationHint(nil, 0, 5, 2), nil, "pace unknown: nothing said"); eq(P.DurationHint(0, 0, 5, 2), nil, "no sales: nothing said (the pace line says it)")

-- Undercut
local U = ns.Undercut
eq(U.Status(100, 90).state, "undercut", "cheaper other seller"); eq(U.Status(100, 90).by, 10, "by how much")
eq(U.Status(100, 100).state, "tied", "same price"); eq(U.Status(100, 120).state, "lowest", "still lowest")
eq(U.Status(100, false).state, "alone", "nobody else"); eq(U.Status(100, nil).state, "unknown", "not checked")
eq(U.Status(nil, 90).state, "unknown", "bid only")
eq(U.Status(100, 98, 5).state, "slight", "under the amount threshold"); eq(U.Status(100, 98, 5).by, 2, "slight by")
eq(U.Status(100, 95, 5).state, "undercut", "at the amount threshold")
eq(U.Status(100, 97, 0, 5).state, "slight", "under the percent threshold"); eq(U.Status(100, 95, 0, 5).state, "undercut", "at the percent threshold")
-- undercut under your floor: a repost can't beat them, so it isn't "undercut" (no cancel to repost)
eq(U.Status(100, 70, 0, 0, 80).state, "floor", "under your floor"); eq(U.Status(100, 70, 0, 0, 80).floor, 80, "floor kept")
eq(U.Status(100, 85, 0, 0, 80).state, "undercut", "above your floor: still undercut")
eq(U.Status(100, 120, 0, 0, 150).state, "lowest", "floor doesn't matter when you are lowest")
local urows = { { name = "A", buyout = 500, status = { state = "undercut", by = 2 } }, { name = "B", buyout = 300, status = { state = "lowest" } },
  { name = "C", sold = true, buyout = 100 } }
local sum = U.Summary(urows)
eq(sum.active, 2, "active"); eq(sum.undercut, 1, "undercut count"); eq(sum.value, 800, "value"); eq(sum.sold, 1, "sold")
eq(U.TimeText(7500), "2h 5m", "exact time"); eq(U.TimeText(30), "1m", "under a minute"); eq(U.TimeText(nil, 3), "> 8h", "band")
eq(U.TimeText(nil, nil), "?", "nothing known")
local line, n = U.Report(urows, function(c) return c .. "c" end)
eq(line, "A (by 2c)", "report"); eq(n, 1, "report count")
eq(U.Report({ urows[2] }, tostring), nil, "nothing undercut")
local many = {}
for i = 1, 7 do many[i] = { name = "I" .. i, status = { state = "undercut", by = 1 } } end
eq(select(1, U.Report(many, tostring, 2)), "I1 (by 1), I2 (by 1) and 5 more", "report caps names")
-- Stock under your price, and how long it takes to sell through
local bl = U.Below({ { price = 90, quantity = 5 }, { price = 95, quantity = 3 }, { price = 100, quantity = 9 }, { price = 120, quantity = 1 } }, 100)
eq(bl.units, 8, "only cheaper than you counts (ties don't)"); eq(bl.cost, 90 * 5 + 95 * 3, "cost to buy them all")
eq(bl.cheapest, 90, "cheapest under you")
eq(U.Below({ { price = 110, quantity = 2 } }, 100).units, 0, "nothing under you")
eq(bl.same, 9, "the nine at your price are counted apart, not under you")
eq(U.Newer(9, 6), 3, "three posted after yours at your price"); eq(U.Newer(4, 6), 0, "never below none")
eq(U.Newer(9, nil), nil, "newer unknown without the count at posting")
eq(U.DaysText({ units = 0, newer = 4, perDay = 2, days = 2 }), "~2 days at 2.0/day", "newer ones count toward what sells first")
eq(U.DaysText({ units = 0, newer = 0 }), nil, "nothing ahead: no text")
local to = U.TieOrder({ { auctionID = 9, unit = 100 }, { auctionID = 7, unit = 100 }, { auctionID = 3, unit = 100 },
  { auctionID = 4, unit = 120 }, { auctionID = 8, unit = 120 }, { auctionID = 5, unit = 130 },
  { auctionID = 6, unit = 140 }, { auctionID = 2, unit = 140 }, { auctionID = 10, unit = 140 } })
eq(to.newest, 1, "tie order: falling IDs at a price = newest first"); eq(to.oldest, 1, "tie order: rising = oldest first")
eq(to.mixed, 1, "tie order: both = mixed"); eq(U.TieOrder(nil).newest, 0, "tie order: nothing seen")
eq(U.Below(nil, 100), nil, "not checked"); eq(U.Below({}, nil), nil, "bid only")
eq(U.Below({ { price = 50 } }, 100).units, 1, "quantity defaults to one")
eq(U.BelowText(bl), "8 under you", "below text"); eq(U.BelowText({ units = 8, partial = true }), "8+ under you", "partial list")
eq(U.BelowText({ units = 0 }), nil, "no text when none")
eq(U.DaysText({ units = 40, perDay = 20, days = 2 }), "~2 days at 20/day", "days to sell through")
eq(U.DaysText({ units = 30, perDay = 20, days = 1.5 }), "~1.5 days at 20/day", "part days")
eq(U.DaysText({ units = 20, perDay = 20, days = 1 }), "~1 day at 20/day", "one day")
eq(U.DaysText({ units = 5, perDay = 2.5, days = 2 }), "~2 days at 2.5/day", "slow pace keeps a decimal")
eq(U.DaysText({ units = 3, perDay = 40, days = 0.075 }), "under a day at 40/day", "under a day")
eq(U.DaysText({ units = 300, perDay = 12, days = 25 }), "~25 days at 12/day", "many days rounded")
eq(U.DaysText({ units = 3 }), "--", "pace unknown"); eq(U.DaysText({ units = 0 }), nil, "nothing under you, no days")
local ul = U.Report({ { name = "A", status = { state = "undercut", by = 2 }, below = { units = 40 } } }, function(c) return c .. "c" end)
eq(ul, "A (by 2c, 40 under you)", "report says how many are under you")

-- Category paths and subcategories
local chest = Q.FindPath("armor > cloth > chest")
eq(chest and chest.label, "Chest", "path found, case and spaces ignored")
eq(Q.NodePath(chest), "Armor > Cloth > Chest", "node path")
eq(Q.FindPath("armor>nothing"), nil, "unknown path")
local potion = Q.FindPath("Consumables>Potion")
eq(potion and Q.NodeFilters(potion)[1].classID, 0, "potion class"); eq(Q.NodeFilters(potion)[1].subClassID, 1, "potion subclass")
eq(#Q.NodeFilters(chest), 2, "cloth chest: chest and robe")
for _, top in ipairs({ "Containers", "Consumables", "Trade Goods", "Ammo", "Quivers", "Recipes", "Miscellaneous" }) do
  local n = Q.FindPath(top)
  eq(n and n.children and #n.children > 1, true, top .. " has subcategories")
end
local pq = Q.Parse("/in trade goods > herb/uncommon")[1]
eq(pq.path, "Trade Goods > Herb", "in token keeps the path"); eq(Q.ClassFilters(pq)[1].subClassID, 9, "and searches its filters")
eq(Q.Parse("/in nowhere"), nil, "unknown category refused")
eq(Q.ToText("", { path = "Trade Goods > Herb" }), "/in trade goods > herb", "path written out")
eq(Q.Words(pq), "Uncommon Herb items", "path in words")
eq(Q.Words(Q.Parse("/in armor>cloth>chest")[1]), "Cloth Chest items", "deep path in words")
local pw2 = Q.ParseWith("silk", { path = "Trade Goods > Cloth", filters = { { classID = 7, subClassID = 5 } } })[1]
eq(pw2.path, "Trade Goods > Cloth", "panel path merged"); eq(Q.ClassFilters(pw2)[1].subClassID, 5, "panel filters used")
eq(Q.ParseWith("silk/weapon", { path = "Trade Goods > Cloth", filters = {} })[1].path, nil, "typed type wins over the panel")

-- The game's own categories
local game = {
  { name = "Weapons", filters = { { classID = 2 } }, subCategories = {
    { name = "One-Handed", filters = { { classID = 2, subClassID = 0 }, { classID = 2, subClassID = 7 } } } } },
  { name = "WoW Token" },
  { name = "Consumables", filters = { { classID = 0 } }, subCategories = { { name = "Potions", filters = { { classID = 0, subClassID = 1 } } } } },
}
local gt = Q.FromGameCategories(game)
eq(#gt, 2, "empty categories left out"); eq(gt[1].children[1].label, "One-Handed", "subcategories kept")
eq(#Q.NodeFilters(gt[1].children[1]), 2, "game filters kept"); eq(Q.NodePath(gt[2].children[1]), "Consumables > Potions", "game paths")
eq(Q.FromGameCategories({}), nil, "nothing usable"); eq(Q.FromGameCategories(nil), nil, "no table")
eq(Q.UseGameCategories(game), true, "game tree used")
eq(Q.FindPath("consumables > potions").label, "Potions", "paths resolve in the game tree")
eq(Q.UseGameCategories(nil), false, "back to the built-in tree")
eq(Q.TREE, Q.STATIC_TREE, "built-in tree restored")

eq(Q.Words({ path = "Weapons > One-Handed > Wands", qualities = {}, stats = { { "damage", "spells" } } }), "Wands, with Spell Damage", "plural category reads plainly")
eq(Q.Words(Q.Parse("/in weapons")[1]), "Weapons", "top category alone")
-- Eye's demand check: a caution halves the day's sales; none changes nothing
do
  local base = { tiers = { { unitPrice = 500, quantity = 3 } }, have = 20, perDay = 6, cutBps = 500 }
  local plainS = P.Suggest(base)
  eq(plainS.qty, 6, "demand: a day's sales without the check")
  local asked
  base.demandFor = function(price) asked = price; return { caution = true, level = "unsettled", lines = {} } end
  local cs = P.Suggest(base)
  eq(asked, 500, "demand: asked about the suggested price"); eq(cs.qty, 3, "demand: half a day's sales")
  eq(cs.notes[1], "Half a day's sales: the pace may not hold at this price", "demand: says why")
  base.demandFor = function() return { caution = false, level = "held", lines = {} } end
  eq(P.Suggest(base).qty, 6, "demand: held keeps a day's sales")
  base.demandFor = function() return nil end
  eq(P.Suggest(base).qty, 6, "demand: no answer keeps a day's sales")
end

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
