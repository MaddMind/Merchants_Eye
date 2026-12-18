-- Sample game data for the UI test: a believable spread of items, prices and history, with some
-- deliberately long names and big amounts, so every window has something to lay out.
local D = {}

D.NOW = 1764200000 -- a fixed "now" so dates and periods are stable

-- id = { name, quality, ilvl, classID, equipLoc, stack, sellPrice, AH minBuyout, sold/day[, listed] }
D.ITEMS = {
  [2589] = { "Linen Cloth", 1, 5, 7, "", 200, 13, 95, 40 },
  [2592] = { "Wool Cloth", 1, 15, 7, "", 200, 33, 240, 30 },
  [4306] = { "Silk Cloth", 1, 25, 7, "", 200, 150, 610, 25 },
  [4338] = { "Mageweave Cloth", 1, 35, 7, "", 200, 250, 1450, 22 },
  [14047] = { "Runecloth", 1, 50, 7, "", 200, 400, 3900, 60 },
  [14048] = { "Bolt of Runecloth", 1, 55, 7, "", 200, 1000, 41000, 20 },
  [10940] = { "Strange Dust", 1, 10, 7, "", 200, 0, 410, 12 },
  [11176] = { "Dream Dust", 1, 45, 7, "", 200, 0, 5200, 9 },
  [16204] = { "Illusion Dust", 1, 55, 7, "", 200, 0, 14500, 14 },
  [14344] = { "Large Brilliant Shard", 3, 60, 7, "", 200, 0, 129900, 3 },
  [20725] = { "Nexus Crystal", 4, 60, 7, "", 200, 0, 1255000, 1 },
  [12359] = { "Thorium Bar", 1, 50, 7, "", 200, 600, 7800, 18 },
  [12360] = { "Arcanite Bar", 2, 55, 7, "", 200, 0, 1975000, 2 },
  [13444] = { "Major Mana Potion", 1, 59, 0, "", 5, 1000, 68500, 7 },
  [13446] = { "Major Healing Potion", 1, 55, 0, "", 5, 1000, 47500, 8 },
  [13510] = { "Flask of the Titans", 1, 60, 0, "", 1, 0, 9876500, 1 },
  [13461] = { "Greater Arcane Protection Potion", 1, 58, 0, "", 5, 1500, 125000, 2 },
  [8831] = { "Purple Lotus", 1, 42, 7, "", 20, 300, 6400, 11 },
  [13463] = { "Dreamfoil", 1, 54, 7, "", 20, 500, 11200, 15 },
  [12958] = { "Recipe: Transmute Arcanite", 3, 55, 9, "", 1, 25000, 4999900, 0.2 },
  [16252] = { "Formula: Enchant Weapon - Crusader", 3, 65, 9, "", 1, 30000, 129999900, 0.1 },
  [15000] = { "Bracers of the Eagle", 2, 52, 4, "INVTYPE_WRIST", 1, 2850, 30500, 0.5 },
  [15001] = { "Bloodstained Greaves of the Monkey", 2, 47, 4, "INVTYPE_FEET", 1, 4200, 21000, 0.3 },
  [15002] = { "Glimmering Mithril Insignia", 3, 58, 4, "INVTYPE_TRINKET", 1, 9500, 450000, 0.2 },
  [15003] = { "Heavy Silithid Pike of the Bear", 2, 56, 2, "INVTYPE_2HWEAPON", 1, 16500, 99500, 0.4 },
  [5000] = { "Runecloth Bag", 2, 55, 1, "INVTYPE_BAG", 1, 2500, 61000, 4 },
  [5001] = { "Elixir of the Mongoose", 1, 46, 0, "", 5, 400, 39900, 9 },
  [5002] = { "Mooncloth Robe", 3, 61, 4, "INVTYPE_ROBE", 1, 12500, 890000, 0.3 },
  [6001] = { "Heavy Runecloth Bandage", 1, 58, 0, "", 20, 400, 3500, 25 },
}

-- Recipes: recipeID = { output, outputQty, { { reagent, qty }, ... }, difficulty }
D.RECIPES = {
  [77] = { 5000, 1, { { 14047, 5 }, { 4338, 2 } }, 1 },
  [78] = { 5002, 1, { { 14048, 4 }, { 13463, 2 }, { 12359, 2 } }, 2 },
  [81] = { 14048, 1, { { 14047, 4 } }, 0 },
  [79] = { 6001, 1, { { 14047, 2 } }, 0 },
  [80] = { 5001, 1, { { 8831, 1 }, { 13463, 2 } }, 1 },
}

-- Characters and what each holds: place = { id = count }
D.HOLDINGS = {
  ["Ajtrader-Nightslayer"] = { bags = { [14047] = 120, [2589] = 40, [15000] = 1, [15001] = 1, [13444] = 15, [12958] = 1 },
    bank = { [4338] = 200, [11176] = 37, [16204] = 112, [20725] = 3, [13510] = 2 }, mail = { [12360] = 4 }, ah = { [13446] = 20 } },
  ["Ajsbankalt-Nightslayer"] = { bags = { [4306] = 60 }, bank = { [14047] = 600, [13463] = 80, [16252] = 1 } },
  ["Ajthealtwithalongername-Nightslayer"] = { bags = { [2592] = 200 }, mail = { [8831] = 18 }, ah = { [5002] = 1 } },
}

-- Merchants seen while questing (saved per faction): two in Elwynn Forest that both sell Wool Cloth,
-- a quartermaster with a long name and limited stock, one with no coordinates and one with only a
-- name. Linen Cloth makes under the 1s minimum, so it never shows.
function D.Merchants()
  local seen = D.NOW - 2 * 86400
  return {
    ["295"] = { name = "Innkeeper Farley", npc = 295, zone = "Elwynn Forest", map = 1429, x = 0.4378, y = 0.6562, t = D.NOW - 3600,
      offers = { [2589] = { p = 10 }, [2592] = { p = 50 }, [4306] = { p = 200 } } },
    ["1351"] = { name = "Brother Danil", npc = 1351, zone = "Elwynn Forest", map = 1429, x = 0.4712, y = 0.4166, t = seen,
      offers = { [2592] = { p = 45 }, [6001] = { p = 900, limited = true, n = 4 } } },
    ["11536"] = { name = "Quartermaster Miranda Breechlock of the Argent Dawn", npc = 11536, zone = "Eastern Plaguelands", map = 1423,
      x = 0.7558, y = 0.5394, t = D.NOW - 9 * 86400,
      offers = { [13444] = { p = 40000, limited = true, n = 3 }, [13461] = { p = 60000, limited = true, n = 0 } } },
    ["1257"] = { name = "Keldric Boucher", npc = 1257, zone = "Stormwind City", map = 1453, t = seen,
      offers = { [8831] = { p = 2000 } } },
    ["Wandering Trader@"] = { name = "Wandering Trader", t = seen, offers = { [13463] = { p = 5000 } } },
  }
end

-- 40 days of trading: buys from vendors and the AH, sales on the AH and to vendors.
function D.Ledger(ledger, L)
  local day = 86400
  local t0 = D.NOW - 40 * day
  local plan = D.LEDGER_PLAN
  for d = 0, 39 do
    for i, p in ipairs(plan) do
      if (d + i) % 3 == 0 or (d > 32 and i % 2 == 0) then
        local it = D.ITEMS[p[1]]
        L.Add(ledger, { t = t0 + d * day + i * 600, kind = p[2], src = p[3], id = p[1], name = it[1], qty = p[4], total = p[5],
          fee = p[2] == "sell" and p[3] == "ah" and math.floor(p[5] * 0.05) or 0, deposit = 0 })
      end
    end
    if d % 5 == 0 then L.AddFailed(ledger, { t = t0 + d * day + 50, reason = d % 10 == 0 and "expired" or "cancelled", id = 13446, name = "Major Healing Potion", qty = 5 }) end
    if d % 4 == 0 then L.AddExpense(ledger, { t = t0 + d * day + 70, kind = ({ "repair", "postage", "flight" })[d % 3 + 1], total = 1250 + d * 37 }) end
  end
end

-- Buys and sells repeated over the 40 days: { item, kind, source, quantity, total }
-- The period the Ledger screens open on
D.LEDGER_PERIOD = "30"
D.LEDGER_PLAN = {
  { 12958, "buy", "vendor", 1, 4000000 }, { 12958, "sell", "ah", 1, 4999900 },
  { 14047, "buy", "ah", 200, 760000 }, { 5000, "sell", "ah", 3, 183000 },
  { 13444, "sell", "ah", 5, 342500 }, { 13446, "sell", "ah", 10, 475000 },
  { 20725, "sell", "ah", 1, 1255000 }, { 16204, "sell", "ah", 40, 580000 },
  { 13463, "buy", "ah", 40, 448000 }, { 5001, "sell", "ah", 10, 399000 },
  { 15000, "sell", "vendor", 1, 2850 }, { 4338, "buy", "ah", 60, 87000 },
  { 13510, "sell", "ah", 1, 9876500 }, { 6001, "sell", "ah", 40, 140000 },
  { 16252, "buy", "vendor", 1, 120000000 }, { 16252, "sell", "ah", 1, 129999900 },
}

-- The logged-in character and the game around it.
D.ME, D.REALM, D.FACTION = "Ajtrader", "Nightslayer", nil
D.ME_KEY = "Ajtrader-Nightslayer" -- whose bags the game shows
D.MONEY = 123456789
D.MARKET = { "forever/normal/alliance/us", "Normal Alliance (US)" } -- the price source's market
D.GOLD = { ["Ajtrader-Nightslayer"] = 123456789, ["Ajsbankalt-Nightslayer"] = 4567890123 }
function D.Icon() return 134400 end

-- The shopping list: recipes with craft counts (materials from D.RECIPES), and loose items.
D.LIST_RECIPES = { { 77, 12 }, { 78, 3 } }
D.LIST_ITEMS = { { id = 13461, buy = 20 } }
-- Vendor prices seen (a vendor good on a recipe, with a big price to test its width).
D.VENDOR = { [12359] = { p = 123456, who = "Kuna Thunderhorn the Wanderer" } }

-- Watchlist: three items, two weeks of looks for one of them (Tuesdays busy, Mondays dear).
D.WATCH_IDS = { 14047, 13463, 15002 }
D.WATCH_PICK = 14047 -- the one picked
function D.WatchHistory(W, hist)
  local base = D.NOW - 14 * 86400
  for d = 0, 13 do
    local wd = tonumber(os.date("%w", base + d * 86400))
    W.Record(hist, 14047, base + d * 86400, wd == 2 and 40 or 220 + d, wd == 1 and 4600 or 3900)
  end
  W.Record(hist, 13463, D.NOW - 3600, 1250, 11200)
end

-- Professions (OneForAll's recipe API shape): this character has Tailoring and First Aid, an alt
-- has more Tailoring; two trainers visited (one with a long name).
D.PROF_RECIPES = {
  { profession = "Tailoring", spellID = 9001, name = "Bolt of Runecloth", itemID = 14048, count = 1, learnedAt = 250, yellow = 255, green = 257, grey = 260,
    reagents = { { itemID = 14047, count = 4, name = "Runecloth" } } },
  { profession = "Tailoring", spellID = 9002, name = "Runecloth Bag", itemID = 5000, count = 1, learnedAt = 260, yellow = 275, green = 282, grey = 290,
    reagents = { { itemID = 14047, count = 5 }, { itemID = 4338, count = 2 } }, recipeItemID = 12958 },
  { profession = "Tailoring", spellID = 9003, name = "Mooncloth Robe of the Unusually Long Recipe Name", itemID = 5002, count = 1, learnedAt = 270, yellow = 285, green = 292, grey = 300,
    reagents = { { itemID = 14048, count = 4 }, { itemID = 13463, count = 2 }, { itemID = 12359, count = 2 } } },
  { profession = "Tailoring", spellID = 9004, name = "Bolt of Wool", itemID = 2592, count = 1, learnedAt = 75, yellow = 90, green = 97, grey = 105,
    reagents = { { itemID = 2592, count = 3 } }, knownFromStart = true },
  { profession = "First Aid", spellID = 9101, name = "Heavy Runecloth Bandage", itemID = 6001, count = 1, learnedAt = 290, yellow = 290, green = 297, grey = 300,
    reagents = { { itemID = 14047, count = 2 } } },
}
D.PROF_LINES = { { name = "Tailoring", skill = 268, max = 300 }, { name = "First Aid", skill = 291, max = 300 } }
D.PROF_KNOWN = { [9001] = true, [9004] = true } -- this character's Tailoring recipes
D.ALT = { who = "Ajthealtwithalongername-Nightslayer", lines = { { name = "Tailoring", skill = 300, max = 300 }, { name = "Mining", skill = 120, max = 150 } },
  known = { [9001] = true, [9003] = true } }
function D.Trainers()
  return {
    ["1346"] = { name = "Georgio Bolero", npc = 1346, prof = "Tailoring", zone = "Elwynn Forest", map = 1429, x = 0.43, y = 0.66, t = D.NOW,
      teaches = { ["mooncloth robe of the unusually long recipe name"] = { name = "x", cost = 45000, skill = 270 } } },
    ["5150"] = { name = "Nissa Firestone the Extraordinarily Patient First Aid Trainer", npc = 5150, prof = "First Aid", zone = "Ironforge", t = D.NOW,
      teaches = { ["heavy runecloth bandage"] = { name = "Heavy Runecloth Bandage", cost = 20000, skill = 290 } } },
  }
end
-- The profession window's side of those recipes: which are learned, how many you can make now,
-- and the game's category for each.
D.CRAFT = { [9001] = { learned = true, available = 7, category = 21 }, [9004] = { learned = true, category = 22 },
  [9002] = { learned = false, category = 21 } }
D.CATEGORIES = { [21] = { categoryID = 21, name = "Cloth", uiOrder = 1 }, [22] = { categoryID = 22, name = "Reagents", uiOrder = 2 } }

-- Merchant's Hand: Search & Buy results { id, name, quality, quantity, price } and the listings
-- of the first one { quantity, price each }.
D.HAND_ROWS = { { 14047, "Runecloth", 1, 840, 1300 }, { 12359, "Thorium Bar", 1, 76, 2400 },
  { 13926, "Golden Pearl", 2, 12, 98000 }, { 1200, "Blade of the Wandering Ancient Monkey King", 4, 1, 1543210 } }
D.HAND_TIERS = { { 4, 1150 }, { 44, 1200 }, { 44, 1240 }, { 89, 1250 }, { 51, 1260 }, { 20, 1270 }, { 80, 1280 },
  { 548, 1300 }, { 190, 1310 }, { 94, 1330 }, { 212, 1350 }, { 300, 1430 } }

-- Sell tab: the bag item picked (Major Mana Potion: a stack)
D.SELL_PICK = 13444

-- Maps: where you stand, and each map's name, parent and spot in world yards (continent, offset):
-- Eastern Kingdoms maps (Elwynn, Plaguelands) on continent 0, Tanaris on 1.
D.HERE = { map = 1429, x = 0.42, y = 0.65 }
D.MAPS = { [1429] = { name = "Elwynn Forest", parent = 1415, continent = 0, at = 0 },
  [1446] = { name = "Tanaris", parent = 1414, continent = 1, at = 0 }, [1423] = { continent = 0, at = 30000 } }

return D
