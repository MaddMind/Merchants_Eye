-- Sample game data for the UI test: a believable spread of items, prices and history, with some
-- deliberately long names and big amounts, so every window has something to lay out.
local D = {}

D.NOW = 1764200000 -- a fixed "now" so dates and periods are stable

-- id = { name, quality, ilvl, classID, equipLoc, stack, sellPrice, AH minBuyout, sold/day }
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
  local plan = {
    { 12958, "buy", "vendor", 1, 4000000 }, { 12958, "sell", "ah", 1, 4999900 },
    { 14047, "buy", "ah", 200, 760000 }, { 5000, "sell", "ah", 3, 183000 },
    { 13444, "sell", "ah", 5, 342500 }, { 13446, "sell", "ah", 10, 475000 },
    { 20725, "sell", "ah", 1, 1255000 }, { 16204, "sell", "ah", 40, 580000 },
    { 13463, "buy", "ah", 40, 448000 }, { 5001, "sell", "ah", 10, 399000 },
    { 15000, "sell", "vendor", 1, 2850 }, { 4338, "buy", "ah", 60, 87000 },
    { 13510, "sell", "ah", 1, 9876500 }, { 6001, "sell", "ah", 40, 140000 },
    { 16252, "buy", "vendor", 1, 120000000 }, { 16252, "sell", "ah", 1, 129999900 },
  }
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

return D
