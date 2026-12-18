-- Showcase data for the UI renders (EYE_UI_DATA=showcase lua5.1 Tests/ui/run.lua): the test data
-- (Tests/ui/data.lua) with believable prices and amounts, plain invented names, and drawn stand-ins
-- for the game's icons (Blizzard's icon art can't be used outside the game). For the screenshots
-- on the addon's store page; the layout checks are written for the test data, not this.
local D = dofile("Tests/ui/data.lua")
local DAY = 86400

-- Items: { name, quality, ilvl, classID, equipLoc, stack, sellPrice, AH lowest, sold/day }
local function item(name, q, ilvl, class, loc, stack, vendor, ah, perDay)
  return { name, q, ilvl, class, loc, stack, vendor, ah, perDay }
end
D.ITEMS = {
  [2589] = item("Linen Cloth", 1, 5, 7, "", 200, 13, 120, 40),
  [2592] = item("Wool Cloth", 1, 15, 7, "", 200, 33, 420, 30),
  [4306] = item("Silk Cloth", 1, 25, 7, "", 200, 150, 1150, 25),
  [4305] = item("Bolt of Silk Cloth", 1, 35, 7, "", 200, 600, 4900, 9),
  [4338] = item("Mageweave Cloth", 1, 35, 7, "", 200, 250, 1800, 22),
  [4339] = item("Bolt of Mageweave", 1, 40, 7, "", 200, 1000, 8400, 8),
  [14047] = item("Runecloth", 1, 50, 7, "", 200, 400, 2600, 60),
  [14048] = item("Bolt of Runecloth", 1, 55, 7, "", 200, 1000, 13500, 20),
  [14256] = item("Felcloth", 1, 50, 7, "", 200, 2000, 12000, 6),
  [14342] = item("Mooncloth", 1, 55, 7, "", 200, 4000, 41000, 5),
  [14341] = item("Rune Thread", 1, 50, 7, "", 200, 1250, 9200, 30),
  [8343] = item("Heavy Silken Thread", 1, 40, 7, "", 200, 500, 3600, 14),
  [4342] = item("Purple Dye", 1, 35, 7, "", 200, 625, 5200, 4),
  [2325] = item("Black Dye", 1, 25, 7, "", 200, 250, 2400, 6),
  [8925] = item("Crystal Vial", 1, 40, 7, "", 200, 100, 1100, 35),
  [4470] = item("Simple Wood", 1, 5, 7, "", 200, 9, 180, 18),
  [10940] = item("Strange Dust", 1, 10, 7, "", 200, 0, 1200, 12),
  [11176] = item("Dream Dust", 1, 45, 7, "", 200, 0, 3800, 9),
  [16204] = item("Illusion Dust", 1, 55, 7, "", 200, 0, 9500, 14),
  [14344] = item("Large Brilliant Shard", 3, 60, 7, "", 200, 0, 28000, 3),
  [20725] = item("Nexus Crystal", 4, 60, 7, "", 200, 0, 160000, 1),
  [12359] = item("Thorium Bar", 1, 50, 7, "", 200, 600, 3800, 18),
  [12360] = item("Arcanite Bar", 2, 55, 7, "", 200, 0, 220000, 2),
  [13444] = item("Major Mana Potion", 1, 59, 0, "", 5, 1000, 21000, 7),
  [13446] = item("Major Healing Potion", 1, 55, 0, "", 5, 1000, 14000, 8),
  [13510] = item("Flask of the Titans", 1, 60, 0, "", 1, 0, 480000, 1),
  [13461] = item("Greater Arcane Protection Potion", 1, 58, 0, "", 5, 1500, 32000, 2),
  [8831] = item("Purple Lotus", 1, 42, 7, "", 20, 300, 2200, 11),
  [13463] = item("Dreamfoil", 1, 54, 7, "", 20, 500, 3400, 15),
  [12958] = item("Recipe: Transmute Arcanite", 3, 55, 9, "", 1, 25000, 350000, 0.2),
  [16252] = item("Formula: Enchant Weapon - Crusader", 3, 65, 9, "", 1, 30000, 1800000, 0.1),
  [14526] = item("Pattern: Mooncloth", 2, 55, 9, "", 1, 1000, 85000, 0.5),
  [15000] = item("Bracers of the Eagle", 2, 52, 4, "INVTYPE_WRIST", 1, 2850, 34000, 0.5),
  [15001] = item("Bloodstained Greaves of the Monkey", 2, 47, 4, "INVTYPE_FEET", 1, 4200, 47500, 0.3),
  [15002] = item("Glimmering Mithril Insignia", 3, 58, 4, "INVTYPE_TRINKET", 1, 9500, 90000, 0.2),
  [15003] = item("Heavy Silithid Pike of the Bear", 2, 56, 2, "INVTYPE_2HWEAPON", 1, 16500, 99500, 0.4),
  [5000] = item("Runecloth Bag", 2, 55, 1, "INVTYPE_BAG", 1, 2500, 51000, 4),
  [5001] = item("Elixir of the Mongoose", 1, 46, 0, "", 5, 400, 18500, 9),
  [5002] = item("Mooncloth Robe", 3, 61, 4, "INVTYPE_ROBE", 1, 12500, 240000, 0.3),
  [13856] = item("Runecloth Belt", 2, 55, 4, "INVTYPE_WAIST", 1, 1900, 38000, 0.8),
  [13858] = item("Runecloth Robe", 2, 56, 4, "INVTYPE_ROBE", 1, 2600, 64000, 0.6),
  [6001] = item("Heavy Runecloth Bandage", 1, 58, 0, "", 20, 400, 4200, 25),
  [13926] = item("Golden Pearl", 2, 50, 7, "", 20, 2500, 98000, 1),
}

-- Recipes (the game's profession window): recipeID = { output, outputQty, reagents, difficulty }
D.RECIPES = {
  [77] = { 5000, 1, { { 14047, 5 }, { 14341, 1 } }, 1 },
  [78] = { 5002, 1, { { 14048, 4 }, { 14342, 4 }, { 14341, 2 } }, 2 },
  [81] = { 14048, 1, { { 14047, 4 } }, 0 },
  [79] = { 6001, 1, { { 14047, 1 } }, 0 },
  [80] = { 5001, 1, { { 8831, 1 }, { 13463, 2 } }, 1 },
}

-- Three characters on the PvE ruleset (Forever has no realm names), Alliance.
D.ME, D.REALM, D.RULESET, D.FACTION = "Brindle", "", "PvE", "Alliance"
D.MARKET = { "forever/pve/alliance/us", "PvE Alliance (US)" }
local ME, BANK, ALT = "Brindle-PvE", "Copperpot-PvE", "Thessaly-PvE"
D.HOLDINGS = {
  [ME] = { bags = { [14047] = 120, [14048] = 12, [14341] = 8, [8925] = 20, [15000] = 1, [15001] = 1, [13444] = 15, [2589] = 40, [15003] = 1 },
    bank = { [4338] = 200, [11176] = 37, [16204] = 112, [20725] = 3, [13510] = 2 }, mail = { [12360] = 4 }, ah = { [13446] = 20, [5000] = 3 } },
  [BANK] = { bags = { [4306] = 60 }, bank = { [14047] = 600, [13463] = 80, [16252] = 1 } },
  [ALT] = { bags = { [2592] = 200 }, mail = { [8831] = 18 }, ah = { [5002] = 1 } },
}
D.ME_KEY = ME
D.MONEY = 12845000
D.GOLD = { [ME] = 12845000, [BANK] = 35600000 }

-- 40 days of trading: crafts and potions on the AH, vendor goods resold, materials bought.
D.LEDGER_PLAN = {
  { 14341, "buy", "vendor", 20, 25000 }, { 14341, "sell", "ah", 20, 184000 },
  { 14047, "buy", "ah", 200, 490000 }, { 5000, "sell", "ah", 3, 153000 },
  { 13444, "sell", "ah", 5, 105000 }, { 13446, "sell", "ah", 10, 140000 },
  { 20725, "sell", "ah", 1, 160000 }, { 16204, "sell", "ah", 20, 190000 },
  { 13463, "buy", "ah", 20, 64000 }, { 5001, "sell", "ah", 5, 92500 },
  { 15000, "sell", "vendor", 1, 2850 }, { 8925, "buy", "vendor", 40, 4000 },
  { 8925, "sell", "ah", 40, 44000 }, { 6001, "sell", "ah", 20, 84000 },
  { 13510, "sell", "ah", 1, 480000 }, { 14526, "buy", "vendor", 1, 40000 }, { 14526, "sell", "ah", 1, 85000 },
}

-- The shopping list: a dozen bags and three robes to craft, and potions to buy.
D.LIST_RECIPES = { { 77, 12 }, { 78, 3 } }
D.LIST_ITEMS = { { id = 13461, buy = 10 } }
D.VENDOR = { [14341] = { p = 1250, who = "Hollis Brandt" }, [8925] = { p = 100, who = "Hollis Brandt" } }

-- Merchants visited: two in Elwynn Forest (where you stand), one far off with limited stock, one
-- in Stormwind with no spot recorded, and a wandering one.
function D.Merchants()
  local seen = D.NOW - 2 * DAY
  return {
    ["7001"] = { name = "Hollis Brandt", npc = 7001, zone = "Elwynn Forest", map = 1429, x = 0.4215, y = 0.6731, t = D.NOW - 3600,
      offers = { [14341] = { p = 5000 }, [8925] = { p = 400 }, [4342] = { p = 2500 } } },
    ["7002"] = { name = "Marla Fennick", npc = 7002, zone = "Elwynn Forest", map = 1429, x = 0.4712, y = 0.4166, t = seen,
      offers = { [4470] = { p = 38 }, [8343] = { p = 2000 } } },
    ["7003"] = { name = "Quartermaster Edda Vane", npc = 7003, zone = "Eastern Plaguelands", map = 1423, x = 0.7558, y = 0.5394, t = D.NOW - 9 * DAY,
      offers = { [14526] = { p = 40000, limited = true, n = 1 }, [13444] = { p = 12000, limited = true, n = 3 } } },
    ["7004"] = { name = "Keldric Boucher", npc = 7004, zone = "Stormwind City", map = 1453, t = seen,
      offers = { [2325] = { p = 1000 } } },
    ["Wandering Trader@"] = { name = "Wandering Trader", t = seen, offers = { [13463] = { p = 1500 } } },
  }
end

D.MAPS[1453] = { name = "Stormwind City", parent = 1415, continent = 0, at = 1500 }

-- Watchlist: Runecloth sells most on Tuesdays and is dearest on Mondays.
D.WATCH_IDS = { 14047, 13463, 15002 }
function D.WatchHistory(W, hist)
  local base = D.NOW - 14 * DAY
  for d = 0, 13 do
    local wd = tonumber(os.date("%w", base + d * DAY))
    W.Record(hist, 14047, base + d * DAY, wd == 2 and 180 or 520 + (d * 37) % 90, wd == 1 and 2950 or 2550 + (d * 13) % 120)
    W.Record(hist, 13463, base + d * DAY, 140 + (d * 23) % 60, 3300 + (d * 41) % 250)
  end
end

-- Tailoring at 268 of 300: what this character knows, two more to learn (a pattern from the AH and
-- a trainer recipe), and First Aid.
local function recipe(spell, name, out, at, y, g, grey, reagents, extra)
  local r = { profession = "Tailoring", spellID = spell, name = name, itemID = out, count = 1, learnedAt = at, yellow = y, green = g, grey = grey, reagents = {} }
  for _, x in ipairs(reagents) do r.reagents[#r.reagents + 1] = { itemID = x[1], count = x[2] } end
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
D.PROF_RECIPES = {
  recipe(9001, "Bolt of Runecloth", 14048, 250, 255, 257, 260, { { 14047, 4 } }),
  recipe(9005, "Runecloth Belt", 13856, 255, 270, 277, 285, { { 14048, 3 }, { 14341, 1 } }),
  recipe(9006, "Runecloth Robe", 13858, 260, 275, 282, 290, { { 14048, 5 }, { 14341, 1 } }),
  recipe(9007, "Mooncloth", 14342, 250, 270, 275, 280, { { 14256, 2 } }),
  recipe(9002, "Runecloth Bag", 5000, 260, 275, 282, 290, { { 14047, 5 }, { 14341, 1 } }, { recipeItemID = 14526 }),
  recipe(9003, "Mooncloth Robe", 5002, 270, 285, 292, 300, { { 14048, 4 }, { 14342, 4 }, { 14341, 2 } }),
  recipe(9004, "Bolt of Mageweave", 4339, 175, 180, 182, 185, { { 4338, 5 } }, { knownFromStart = true }),
  recipe(9008, "Bolt of Silk Cloth", 4305, 125, 135, 140, 145, { { 4306, 4 } }, { knownFromStart = true }),
  { profession = "First Aid", spellID = 9101, name = "Heavy Runecloth Bandage", itemID = 6001, count = 1, learnedAt = 290, yellow = 290, green = 297, grey = 300,
    reagents = { { itemID = 14047, count = 1 } } },
}
D.PROF_LINES = { { name = "Tailoring", skill = 268, max = 300 }, { name = "First Aid", skill = 291, max = 300 } }
D.PROF_KNOWN = { [9001] = true, [9004] = true, [9005] = true, [9006] = true, [9007] = true, [9008] = true }
D.ALT = { who = ALT, lines = { { name = "Tailoring", skill = 300, max = 300 }, { name = "Mining", skill = 145, max = 150 } },
  known = { [9001] = true, [9003] = true, [9007] = true } }
function D.Trainers()
  return {
    ["1346"] = { name = "Georgio Bolero", npc = 1346, prof = "Tailoring", zone = "Stormwind City", t = D.NOW,
      teaches = { ["mooncloth robe"] = { name = "Mooncloth Robe", cost = 45000, skill = 270 } } },
    ["5150"] = { name = "Nissa Firestone", npc = 5150, prof = "First Aid", zone = "Ironforge", t = D.NOW,
      teaches = { ["heavy runecloth bandage"] = { name = "Heavy Runecloth Bandage", cost = 20000, skill = 290 } } },
  }
end
D.CRAFT = {
  [9001] = { learned = true, available = 30, category = 23 }, [9007] = { learned = true, category = 23 },
  [9005] = { learned = true, available = 4, category = 21 }, [9006] = { learned = true, available = 2, category = 21 },
  [9004] = { learned = true, available = 40, category = 23 }, [9008] = { learned = true, available = 15, category = 23 },
  [9002] = { learned = false, category = 22 }, [9003] = { learned = false, category = 21 },
}
D.CATEGORIES = { [21] = { categoryID = 21, name = "Armor", uiOrder = 1 }, [22] = { categoryID = 22, name = "Bags", uiOrder = 2 },
  [23] = { categoryID = 23, name = "Cloth", uiOrder = 3 } }

-- Merchant's Hand: a Runecloth search, and the Runecloth listings cheapest first.
D.HAND_ROWS = { { 14047, "Runecloth", 1, 1239, 2450 }, { 14048, "Bolt of Runecloth", 1, 86, 13500 },
  { 14341, "Rune Thread", 1, 240, 9200 }, { 5000, "Runecloth Bag", 2, 7, 51000 }, { 13856, "Runecloth Belt", 2, 3, 38000 },
  { 13858, "Runecloth Robe", 2, 2, 64000 } }
D.HAND_TIERS = { { 12, 2450 }, { 40, 2480 }, { 20, 2500 }, { 60, 2550 }, { 35, 2590 }, { 120, 2600 }, { 80, 2620 },
  { 200, 2650 }, { 150, 2700 }, { 90, 2750 }, { 212, 2800 }, { 300, 2900 } }

-- Stand-in icons: each item (and each icon the addon names) gets a drawn tile in a colour for its
-- kind with a simple shape on it. Item icons are numbers 9000000 + item id.
function D.Icon(id) return 9000000 + (tonumber(id) or 0) end
local SHAPE = {
  potion = '<circle cx="8" cy="10" r="4.2"/><rect x="6.6" y="2.6" width="2.8" height="4"/><rect x="5.8" y="2" width="4.4" height="1.4" rx=".6"/>',
  flask = '<path d="M6.3 2h3.4v4.2l3.6 6.3a1.3 1.3 0 0 1-1.1 2H3.8a1.3 1.3 0 0 1-1.1-2l3.6-6.3z"/>',
  cloth = '<path d="M2.5 5.5c2-1.5 4-1.5 5.5 0s3.5 1.5 5.5 0v6c-2 1.5-4 1.5-5.5 0s-3.5-1.5-5.5 0z"/>',
  bolt = '<rect x="2.5" y="4" width="11" height="8.5" rx="1.6"/><path d="M2.5 7h11M2.5 9.6h11" stroke="rgba(0,0,0,.35)" stroke-width=".8"/>',
  thread = '<rect x="5" y="2.5" width="6" height="11" rx="1"/><path d="M5 5h6M5 7h6M5 9h6M5 11h6" stroke="rgba(0,0,0,.35)" stroke-width=".7"/>',
  bar = '<path d="M2.5 11.5l2.2-5.5h6.6l2.2 5.5z"/><path d="M4.7 6l.8-1.6h5l.8 1.6z" opacity=".7"/>',
  dust = '<circle cx="5" cy="10" r="2.4"/><circle cx="10.5" cy="9.5" r="2.8"/><circle cx="8" cy="5.2" r="2.2"/>',
  gem = '<path d="M8 1.8l4.6 5L8 14.2 3.4 6.8z"/><path d="M3.4 6.8h9.2" stroke="rgba(0,0,0,.3)" stroke-width=".7"/>',
  scroll = '<rect x="4" y="3" width="8" height="10" rx=".8"/><rect x="3" y="2" width="10" height="2.2" rx="1.1"/><rect x="3" y="11.8" width="10" height="2.2" rx="1.1"/>',
  bag = '<path d="M3.6 6.5h8.8l1 7.5H2.6z"/><path d="M6 6.5V5a2 2 0 0 1 4 0v1.5" fill="none" stroke-width="1.3"/>',
  coin = '<circle cx="8" cy="8" r="5.5"/><circle cx="8" cy="8" r="3.4" fill="none" stroke="rgba(0,0,0,.35)" stroke-width=".9"/>',
  book = '<rect x="3.5" y="2.5" width="9" height="11" rx=".8"/><rect x="3.5" y="2.5" width="2" height="11" opacity=".6"/>',
  crate = '<rect x="2.8" y="3.5" width="10.4" height="9.5" rx=".6"/><path d="M2.8 3.5l10.4 9.5M13.2 3.5L2.8 13" stroke="rgba(0,0,0,.35)" stroke-width="1"/>',
  note = '<rect x="3.5" y="2.5" width="9" height="11" rx=".6"/><path d="M5.3 5.5h5.4M5.3 7.7h5.4M5.3 9.9h3.6" stroke="rgba(0,0,0,.4)" stroke-width=".8"/>',
  glass = '<rect x="1.8" y="6.6" width="12.4" height="2.8" rx="1" transform="rotate(-35 8 8)"/><circle cx="12.3" cy="4.9" r="1.9"/>',
  sword = '<path d="M12.8 2.2l1 1-7.6 7.6-1-1z"/><path d="M3.6 9.4l3 3M4.3 12.7l-1.8 1.8" stroke-width="1.5" stroke-linecap="round"/>',
  armor = '<path d="M8 2l5 2v4.2c0 3-2.2 5-5 5.8-2.8-.8-5-2.8-5-5.8V4z"/>',
  robe = '<path d="M5.5 2.5h5l3 4-1.8 1.1-.7-1v7.9H5V6.6l-.7 1-1.8-1.1z"/>',
  trinket = '<circle cx="8" cy="9.5" r="3.6"/><path d="M8 5.9V2.5" fill="none" stroke-width="1.1"/>',
  leaf = '<path d="M3 13c0-6 4-10 10-10 0 6-4 10-10 10z"/><path d="M3 13l7-7" stroke="rgba(0,0,0,.35)" stroke-width=".8"/>',
  bandage = '<rect x="2.5" y="5" width="11" height="6" rx="2"/><path d="M8 6.4v3.2M6.4 8h3.2" stroke="rgba(160,30,30,.8)" stroke-width="1.1"/>',
  hammer = '<rect x="3" y="3" width="7" height="3.6" rx=".6"/><rect x="6.4" y="6.6" width="2" height="7.4" rx=".6"/>',
  gear = '<circle cx="8" cy="8" r="4.2"/><path d="M8 1.8v2.4M8 11.8v2.4M1.8 8h2.4M11.8 8h2.4M3.6 3.6l1.7 1.7M10.7 10.7l1.7 1.7M3.6 12.4l1.7-1.7M10.7 5.3l1.7-1.7" stroke-width="1.6"/>',
  hide = '<path d="M4 3l2.5 1.5h3L12 3l1 4-1.5 2 .5 4-4 1.2L4 13l.5-4L3 7z"/>',
  pot = '<path d="M3 7h10l-1 6H4z"/><rect x="2" y="5.6" width="12" height="1.6" rx=".6"/>',
  hook = '<path d="M10 2.5v7a3 3 0 0 1-6 0V8" fill="none" stroke-width="1.6" stroke-linecap="round"/>',
  wood = '<rect x="2.5" y="5" width="11" height="6" rx="3"/><circle cx="12" cy="8" r="2" fill="rgba(0,0,0,.25)"/>',
  vial = '<path d="M6.5 2.5h3v3l2.4 7a1 1 0 0 1-1 1.3H5.1a1 1 0 0 1-1-1.3l2.4-7z"/>',
  dye = '<path d="M5 5h6v8.5H5z"/><rect x="6.2" y="2.5" width="3.6" height="2.5"/>',
}
-- { word, shape, tile colour, shape colour }: the first word found in the item's name or the icon's
-- path wins, so the more particular words come first.
local KINDS = {
  { "Shield", "armor", "#4a4a52", "#e0e0e8" }, { "Shirt", "robe", "#6a4a2a", "#f4d2b0" }, { "Dress", "robe", "#5a5a6a", "#ffffff" },
  { "Lexicon", "book", "#3a4a6a", "#dce4ff" }, { "Cookbook", "book", "#6a4a2a", "#f4d2b0" }, { "Expert", "book", "#3a5a4a", "#c8f0dc" },
  { "Candle", "vial", "#6a6046", "#fff0b0" }, { "Rose", "leaf", "#6a2430", "#ff9aa4" }, { "Wildflowers", "leaf", "#5a3a6a", "#f0c8ff" },
  { "Swiftthistle", "leaf", "#2f5a3a", "#b8f0c0" }, { "Mushroom", "leaf", "#5a4430", "#e8c898" }, { "Water", "potion", "#2a4a6a", "#cfe6ff" },
  { "Cutlass", "sword", "#4a4a52", "#e8e8f0" }, { "Jambiya", "sword", "#4a4a52", "#e8e8f0" }, { "Staff", "sword", "#5a4430", "#e8c898" },
  { "Stiletto", "sword", "#4a4a52", "#e8e8f0" }, { "Knife", "sword", "#4a4a52", "#e8e8f0" }, { "Poniard", "sword", "#4a4a52", "#e8e8f0" },
  { "Dirk", "sword", "#4a4a52", "#e8e8f0" }, { "Broadsword", "sword", "#4a4a52", "#e8e8f0" }, { "Sword", "sword", "#4a4a52", "#e8e8f0" }, { "Scimitar", "sword", "#4a4a52", "#e8e8f0" },
  { "Blade", "sword", "#4a4a52", "#e8e8f0" }, { "Tabar", "sword", "#4a4a52", "#e8e8f0" }, { "Mace", "hammer", "#4a4a52", "#e0d0a8" },
  { "Blunderbuss", "sword", "#5a4430", "#e8c898" }, { "Bow", "sword", "#5a4430", "#e8c898" }, { "Axe", "sword", "#4a4a52", "#e8e8f0" },
  { "Armor", "armor", "#5a4a3a", "#f0dcc0" }, { "Boots", "armor", "#5a4a3a", "#f0dcc0" }, { "Gloves", "armor", "#5a4a3a", "#f0dcc0" },
  { "Recipe", "scroll", "#6a5530", "#f4e2b0" }, { "Formula", "scroll", "#3a4a7a", "#dce4ff" }, { "Pattern", "scroll", "#5a3a5a", "#f2d6f2" },
  { "Bag", "bag", "#6a4a2a", "#f0cc98" }, { "Belt", "armor", "#40506a", "#d6e4ff" }, { "Robe", "robe", "#3d4a7a", "#e0e6ff" },
  { "Bracers", "armor", "#3a5a4a", "#c8f0dc" }, { "Greaves", "armor", "#5a4a3a", "#f0dcc0" }, { "Bandage", "bandage", "#6a6050", "#fff8ea" },
  { "Vial", "vial", "#3a5a6a", "#d8f4ff" }, { "Thread", "thread", "#5a5a6a", "#f0f0ff" }, { "Mana", "potion", "#24457a", "#9ac2ff" },
  { "Flask", "flask", "#3c5a8a", "#cfe0ff" }, { "Bolt of", "bolt", "#5b4a7a", "#e2d4ff" }, { "Potion", "potion", "#7a2430", "#ff9aa4" },
  { "Elixir", "potion", "#2f6a3a", "#a8f0b4" }, { "Cloth", "cloth", "#6a5a46", "#f2e6cc" }, { "Runecloth", "cloth", "#40506a", "#d6e4ff" },
  { "Mooncloth", "cloth", "#3d5a6a", "#e8fbff" }, { "Bar", "bar", "#4a4a52", "#e0d0a8" }, { "Dust", "dust", "#4a3a6a", "#d8c0ff" },
  { "Shard", "gem", "#3a3a7a", "#c8d0ff" }, { "Crystal", "gem", "#5a2a6a", "#f0b8ff" }, { "Pearl", "gem", "#5a5a5a", "#fff4d8" },
  { "Insignia", "trinket", "#3a4a6a", "#e6eeff" }, { "Pike", "sword", "#5a4a3a", "#e8e8f0" }, { "Lotus", "leaf", "#5a3a6a", "#e8c8ff" },
  { "Dreamfoil", "leaf", "#2f5a3a", "#b8f0c0" }, { "Dye", "dye", "#4a3a5a", "#e0c8ff" }, { "Wood", "wood", "#5a4430", "#e8c898" },
  { "Book_09", "book", "#6a3a2a", "#f4d2b0" }, { "Note", "note", "#6a6046", "#fff4d8" }, { "Crate", "crate", "#6a4a2a", "#f0cc98" },
  { "Coin", "coin", "#6a5420", "#ffe08a" }, { "Misc_Bag", "bag", "#6a4a2a", "#f0cc98" }, { "Box", "crate", "#5a4a3a", "#f0dcc0" },
  { "Spyglass", "glass", "#4a4a5a", "#e8e0c8" }, { "Alchemy", "flask", "#2f6a3a", "#a8f0b4" }, { "BlackSmithing", "hammer", "#4a4a52", "#e0d0a8" },
  { "Engraving", "gem", "#4a3a6a", "#d8c0ff" }, { "Enchant", "dust", "#4a3a6a", "#d8c0ff" }, { "Engineering", "gear", "#4a4a52", "#f0e0b0" },
  { "LeatherWorking", "hide", "#6a4a2a", "#f0cc98" }, { "Tailoring", "cloth", "#40506a", "#d6e4ff" }, { "Nature", "leaf", "#2f5a3a", "#b8f0c0" },
  { "Mining", "bar", "#4a4a52", "#e0d0a8" }, { "Pelt", "hide", "#5a4430", "#e8c898" }, { "Food", "pot", "#6a4a2a", "#f4d2b0" },
  { "Sacrifice", "bandage", "#6a6050", "#fff8ea" }, { "Fishing", "hook", "#2a4a6a", "#cfe6ff" },
}
local function kindOf(text)
  for _, k in ipairs(KINDS) do if text:find(k[1], 1, true) then return k end end
end
function D.DrawIcon(file, x, y, w, h, alpha)
  local n = tonumber(file)
  local text = n and n > 9000000 and D.ITEMS[n - 9000000] and D.ITEMS[n - 9000000][1] or (not n and tostring(file)) or nil
  if not text or text:find("MerchantsEye", 1, true) or not text:find("%a") then return nil end
  if not n and not text:find("Icons", 1, true) then return nil end
  local k = kindOf(text) or { "", "coin", "#5a4a3a", "#f0dcc0" }
  local s = math.min(w, h)
  return string.format('<g transform="translate(%.1f %.1f)" opacity="%.2f">'
    .. '<rect width="%.1f" height="%.1f" rx="%.1f" fill="%s" stroke="#1a140c" stroke-width="1"/>'
    .. '<rect x="1" y="1" width="%.1f" height="%.1f" rx="%.1f" fill="rgba(255,255,255,.08)"/>'
    .. '<g transform="translate(%.1f %.1f) scale(%.3f)" fill="%s" stroke="%s" stroke-width="0">%s</g></g>',
    x, y, alpha, w, h, s * 0.12, k[3], w - 2, (h - 2) / 2, s * 0.1,
    (w - s) / 2 + s * 0.1, (h - s) / 2 + s * 0.1, s * 0.8 / 16, k[4], k[4], SHAPE[k[2]])
end

-- EYE_SHOWCASE_EXTRA=<file>: a Lua file returning function(D) that changes this data further, e.g.
-- with a player's own prices and trades (kept out of the repository).
local extra = os.getenv("EYE_SHOWCASE_EXTRA")
if extra and extra ~= "" then assert(loadfile(extra))()(D) end

return D
