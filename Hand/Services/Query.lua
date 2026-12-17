-- Search text: several searches separated by ";", each a name followed by "/" filters.
--   linen cloth/exact; wool cloth/exact     two exact searches, results in one table
--   /rare/weapon/20-30                      rare weapons for levels 20-30, any name
--   silk/<1g/<80%                           under 1g each and at most 80% of the market price
-- Filters: exact, usable, a quality (poor common uncommon rare epic legendary), an item type
-- (consumable container weapon gem armor reagent trade enhancement recipe quest misc glyph pet),
-- a subtype (cloth leather mail plate shield, 1h 2h ranged, sword dagger staff bow ...), an armor
-- slot (head chest feet finger ...),
-- a level or level range (20, 20-30), a price cap (<1g 50s), a market cap (<80%) and stats read
-- from the tooltip (+agility, +shadow spell damage; every word on one tooltip line), and stats to
-- leave out (-holy spell damage: no tooltip line has them).
-- Pure: returns plain tables, no WoW calls.
local _, ns = ...
local Query = {}
ns.Query = Query

Query.QUALITIES = { poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }
Query.CLASSES = {
  consumable = 0, container = 1, bag = 1, weapon = 2, gem = 3, armor = 4, reagent = 5,
  trade = 7, tradegoods = 7, ["trade goods"] = 7, enhancement = 8, recipe = 9, quest = 12,
  misc = 15, miscellaneous = 15, glyph = 16, pet = 17, ammo = 6, projectile = 6, quiver = 11,
}
Query.MAX = 10 -- searches in one go

-- Subtypes: key -> { label, classID, subclass IDs }. A group (one-handed) covers several.
Query.SUBTYPES = {
  cloth = { "Cloth", 4, { 1 } }, leather = { "Leather", 4, { 2 } }, mail = { "Mail", 4, { 3 } },
  plate = { "Plate", 4, { 4 } }, shield = { "Shield", 4, { 6 } }, relic = { "Relic", 4, { 7, 8, 9, 10, 11 } },
  ["misc armor"] = { "Miscellaneous", 4, { 0 } },
  ["1h"] = { "One-Handed", 2, { 0, 4, 7, 13, 15 } }, ["2h"] = { "Two-Handed", 2, { 1, 5, 6, 8, 10 } },
  ranged = { "Ranged", 2, { 2, 3, 16, 18, 19 } },
  axe = { "Axe (1H)", 2, { 0 } }, ["2h axe"] = { "Axe (2H)", 2, { 1 } }, mace = { "Mace (1H)", 2, { 4 } },
  ["2h mace"] = { "Mace (2H)", 2, { 5 } }, sword = { "Sword (1H)", 2, { 7 } }, ["2h sword"] = { "Sword (2H)", 2, { 8 } },
  dagger = { "Dagger", 2, { 15 } }, fist = { "Fist", 2, { 13 } }, polearm = { "Polearm", 2, { 6 } },
  staff = { "Staff", 2, { 10 } }, bow = { "Bow", 2, { 2 } }, gun = { "Gun", 2, { 3 } },
  crossbow = { "Crossbow", 2, { 18 } }, thrown = { "Thrown", 2, { 16 } }, wand = { "Wand", 2, { 19 } },
}
Query.SUBTYPE_ALIASES = { ["one-handed"] = "1h", ["two-handed"] = "2h", ["1h axe"] = "axe", ["1h mace"] = "mace", ["1h sword"] = "sword" }
-- Armor slots: key -> { label, inventory types }.
Query.SLOTS = {
  head = { "Head", { 1 } }, neck = { "Neck", { 2 } }, shoulder = { "Shoulder", { 3 } }, back = { "Back", { 16 } },
  chest = { "Chest", { 5, 20 } }, shirt = { "Shirt", { 4 } }, tabard = { "Tabard", { 19 } }, wrist = { "Wrist", { 9 } },
  hands = { "Hands", { 10 } }, waist = { "Waist", { 6 } }, legs = { "Legs", { 7 } }, feet = { "Feet", { 8 } },
  finger = { "Finger", { 11 } }, trinket = { "Trinket", { 12 } }, ["off hand"] = { "Off Hand", { 23 } },
}

-- The item class filters for the auction house: class, subtype and slot combined.
-- Returns { {classID, subClassID, inventoryType} } (empty: any type).
function Query.ClassFilters(q)
  if q.filters then return q.filters end
  if q.path then
    local node = Query.FindPath(q.path)
    return node and Query.NodeFilters(node) or {}
  end
  local out = {}
  local sub = q.sub and Query.SUBTYPES[q.sub]
  local slot = q.slot and Query.SLOTS[q.slot]
  local class = (sub and sub[2]) or q.class or (slot and 4)
  if not class then return out end
  local subs = sub and sub[3] or { false }
  local invs = slot and slot[2] or { false }
  for _, sc in ipairs(subs) do
    for _, inv in ipairs(invs) do
      out[#out + 1] = { classID = class, subClassID = sc or nil, inventoryType = inv or nil }
    end
  end
  return out
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- A stat's words: a dropdown label ("shadow spell damage") or any words typed.
function Query.StatWords(stat)
  for _, st in ipairs(Query.STATS or {}) do
    if st[1]:lower() == stat then return st[2] end
  end
  local words = {}
  for w in stat:gmatch("%a+") do words[#words + 1] = w end
  return #words > 0 and words or nil
end

local function filter(q, tok)
  if tok == "exact" then q.exact = true; return true end
  if tok == "usable" then q.usable = true; return true end
  if tok == "vendor" then q.vendor = true; return true end
  if tok == "new" or tok == "uncollected" then q.new = true; return true end
  if tok == "unlearned" then q.unlearned = true; q.class = q.class or 9; return true end
  local path = tok:match("^in%s+(.+)$")
  if path then
    local node = Query.FindPath(path)
    if node then q.path = Query.NodePath(node); return true end
    return false
  end
  if tok == "any" then q.any = true; return true end
  local tip = tok:match("^tooltip%s+(.+)$") or tok:match("^has%s+(.+)$")
  if tip then q.tip = trim(tip); return true end
  local below = tok:match("^below%s+(.+)$")
  if below then
    local c = ns.Currency.Parse(below)
    if c then q.below = c; return true end
  end
  if Query.QUALITIES[tok] then q.qualities[#q.qualities + 1] = Query.QUALITIES[tok]; return true end
  local atLeast = tok:match("^(%a+)%+$")
  if atLeast and Query.QUALITIES[atLeast] then
    for n = Query.QUALITIES[atLeast], 5 do q.qualities[#q.qualities + 1] = n end
    return true
  end
  if Query.CLASSES[tok] then q.class = Query.CLASSES[tok]; return true end
  local subKey = Query.SUBTYPE_ALIASES[tok] or tok
  if Query.SUBTYPES[subKey] then q.sub = subKey; q.class = Query.SUBTYPES[subKey][2]; return true end
  if Query.SLOTS[tok] then q.slot = tok; q.class = q.class or 4; return true end
  local a, b = tok:match("^(%d+)%s*%-%s*(%d+)$")
  if a then
    a, b = tonumber(a), tonumber(b)
    q.minLevel, q.maxLevel = math.min(a, b), math.max(a, b)
    return true
  end
  local n = tok:match("^(%d+)$")
  if n then q.minLevel, q.maxLevel = tonumber(n), tonumber(n); return true end
  local sign, stat = tok:match("^([%+%-])%s*(%a.*)$")
  if stat then
    local words = Query.StatWords(stat)
    if words then
      local list = sign == "+" and q.stats or q.notStats
      list[#list + 1] = words
      return true
    end
  end
  local pct = tok:match("^<%s*(%d+)%s*%%$")
  if pct then q.maxPct = tonumber(pct); return true end
  local money = tok:match("^<%s*(.+)$")
  if money then
    local c = ns.Currency.Parse(money)
    if c then q.maxPrice = c; return true end
  end
  return false
end

-- Returns { {text, exact, usable, qualities = {}, class, minLevel, maxLevel, maxPrice, maxPct, source} }
-- or nil and a message saying what was not understood.
function Query.Parse(text)
  local out = {}
  for part in (tostring(text or "") .. ";"):gmatch("([^;]*);") do
    part = trim(part)
    if part ~= "" then
      local pieces = {}
      for p in (part .. "/"):gmatch("([^/]*)/") do pieces[#pieces + 1] = trim(p) end
      local q = { text = pieces[1], qualities = {}, stats = {}, notStats = {}, source = part }
      for i = 2, #pieces do
        local tok = pieces[i]:lower()
        if tok ~= "" and not filter(q, tok) then
          return nil, "Not a filter: /" .. pieces[i] .. "  (try exact, usable, rare, weapon, 20-30, <1g, <80%)"
        end
      end
      if q.text == "" and #q.qualities == 0 and not q.class and not q.path and not q.minLevel and not q.usable and #q.stats == 0 and #q.notStats == 0
        and not q.vendor and not q.tip and not q.new and not q.unlearned and not q.below and not q.maxPrice and not q.maxPct then
        return nil, "Type a name or a filter to search for"
      end
      if q.exact and q.text == "" then return nil, "/exact needs a name" end
      out[#out + 1] = q
      if #out > Query.MAX then return nil, "At most " .. Query.MAX .. " searches at once" end
    end
  end
  if #out == 0 then return nil, "Type something to search for" end
  return out
end

-- Whether an item's tooltip lines satisfy every stat filter: each filter's words must all start
-- words on one line ("+shadow spell damage" matches "damage done by Shadow spells").
local function lineHas(line, words)
  line = " " .. line:lower():gsub("[^%a]", " ") .. " "
  for _, w in ipairs(words) do
    if not line:find(" " .. w, 1, true) then return false end
  end
  return true
end

function Query.StatsMatch(stats, lines)
  for _, words in ipairs(stats or {}) do
    local found = false
    for _, l in ipairs(lines or {}) do
      if lineHas(l, words) then found = true; break end
    end
    if not found then return false end
  end
  return true
end

-- Whether no tooltip line has any of these stats (the "leave out" filters).
function Query.StatsNone(notStats, lines)
  for _, words in ipairs(notStats or {}) do
    if Query.StatsMatch({ words }, lines) then return false end
  end
  return true
end

-- Random-suffix items ("Honed Stiletto of the Monkey"): what each suffix adds, as tooltip-style
-- lines. The auction house hands back an item key, and the tooltip built from it can come without
-- the suffix's stats (seen on WoW Forever), so stat filters read the suffix from the name too.
-- Amounts depend on the item, so only the stats are named.
Query.SUFFIXES = {
  ["of the bear"] = { "Strength", "Stamina" }, ["of the boar"] = { "Strength", "Spirit" },
  ["of the eagle"] = { "Intellect", "Stamina" }, ["of the falcon"] = { "Agility", "Intellect" },
  ["of the gorilla"] = { "Strength", "Intellect" }, ["of the monkey"] = { "Agility", "Stamina" },
  ["of the owl"] = { "Intellect", "Spirit" }, ["of the tiger"] = { "Strength", "Agility" },
  ["of the whale"] = { "Stamina", "Spirit" }, ["of the wolf"] = { "Agility", "Spirit" },
  ["of agility"] = { "Agility" }, ["of strength"] = { "Strength" }, ["of stamina"] = { "Stamina" },
  ["of intellect"] = { "Intellect" }, ["of spirit"] = { "Spirit" }, ["of defense"] = { "Defense" },
  ["of power"] = { "Attack Power" }, ["of marksmanship"] = { "Ranged Attack Power" },
  ["of healing"] = { "Healing done by spells" }, ["of magic"] = { "Spell Damage and Healing done by spells" }, ["of concentration"] = { "Mana per 5 sec" },
  ["of regeneration"] = { "Health per 5 sec" },
  ["of arcane wrath"] = { "Damage done by Arcane spells" }, ["of fiery wrath"] = { "Damage done by Fire spells" },
  ["of frozen wrath"] = { "Damage done by Frost spells" }, ["of nature's wrath"] = { "Damage done by Nature spells" },
  ["of shadow wrath"] = { "Damage done by Shadow spells" }, ["of holy wrath"] = { "Damage done by Holy spells" },
  ["of arcane resistance"] = { "Arcane Resistance" }, ["of fire resistance"] = { "Fire Resistance" },
  ["of frost resistance"] = { "Frost Resistance" }, ["of nature resistance"] = { "Nature Resistance" },
  ["of shadow resistance"] = { "Shadow Resistance" },
}

-- The suffix an item name ends with and the stats it adds ({ "+ Agility", ... }), or nil.
function Query.SuffixStats(name)
  if type(name) ~= "string" then return nil end
  local lower = name:lower()
  local best
  for suffix in pairs(Query.SUFFIXES) do
    if #lower > #suffix and lower:sub(-#suffix - 1) == " " .. suffix and (not best or #suffix > #best) then best = suffix end
  end
  if not best then return nil end
  local out = {}
  for i, s in ipairs(Query.SUFFIXES[best]) do out[i] = "+ " .. s end
  return out, name:sub(-#best)
end

-- Tooltip lines plus what the name's suffix adds (a new table; lines may be nil).
function Query.WithSuffixStats(lines, name)
  local extra = Query.SuffixStats(name)
  if not extra then return lines end
  local out = {}
  for _, l in ipairs(lines or {}) do out[#out + 1] = l end
  for _, l in ipairs(extra) do out[#out + 1] = l end
  return out
end

-- Stats offered in the search panel's dropdown, as the words a tooltip line must hold.
Query.STATS = {
  { "Agility", { "agility" } }, { "Strength", { "strength" } }, { "Stamina", { "stamina" } },
  { "Intellect", { "intellect" } }, { "Spirit", { "spirit" } }, { "Armor", { "armor" } },
  { "Attack Power", { "attack", "power" } }, { "Spell Damage", { "damage", "spells" } },
  { "Healing", { "healing" } }, { "Shadow Spell Damage", { "shadow", "spell", "damage" } },
  { "Fire Spell Damage", { "fire", "spell", "damage" } }, { "Frost Spell Damage", { "frost", "spell", "damage" } },
  { "Arcane Spell Damage", { "arcane", "spell", "damage" } }, { "Nature Spell Damage", { "nature", "spell", "damage" } },
  { "Holy Spell Damage", { "holy", "spell", "damage" } }, { "Critical Strike", { "critical" } },
  { "Hit", { "chance", "hit" } }, { "Defense", { "defense" } }, { "Dodge", { "dodge" } },
  { "Block", { "block" } }, { "Mana Regen", { "mana", "per" } },
  { "Fire Resistance", { "fire", "resistance" } }, { "Frost Resistance", { "frost", "resistance" } },
  { "Shadow Resistance", { "shadow", "resistance" } }, { "Nature Resistance", { "nature", "resistance" } },
  { "Arcane Resistance", { "arcane", "resistance" } },
}

-- Words typed as a whole search that name a stat ("spell damage", "+10 int") -> the stat's words.
Query.STAT_ALIASES = {
  ["spell power"] = "spell damage", sp = "spell damage", ["spell dmg"] = "spell damage", spelldamage = "spell damage",
  int = "intellect", agi = "agility", str = "strength", stam = "stamina", sta = "stamina", spi = "spirit",
  ap = "attack power", mp5 = "mana regen", crit = "critical strike",
}
function Query.StatFromText(text)
  local t = trim(tostring(text or ""):lower()):gsub("^%+?%s*%d*%s*", "")
  t = Query.STAT_ALIASES[t] or t
  for _, st in ipairs(Query.STATS) do
    if st[1]:lower() == t then return st[2] end
  end
  return nil
end

local function copyQuery(q)
  local c = {}
  for k, v in pairs(q) do c[k] = v end
  c.qualities, c.stats, c.notStats = {}, {}, {}
  for i, n in ipairs(q.qualities or {}) do c.qualities[i] = n end
  for i, w in ipairs(q.stats or {}) do c.stats[i] = w end
  for i, w in ipairs(q.notStats or {}) do c.notStats[i] = w end
  return c
end

-- The name searches that find random-suffix gear for these stat filters: the suffixes whose stats
-- satisfy any filter ("spell damage" -> "of Magic" and every "... Wrath"). Suffixes sharing a last
-- word with another match ("wrath", "resistance") are searched by that word once; the stat filter
-- on each search drops other names that happen to hold it. Returns { {text, label} }.
-- A suffix whose stats are all left out (notStats) is not searched.
function Query.SuffixSearches(stats, notStats)
  local hit = {}
  for suffix, gives in pairs(Query.SUFFIXES) do
    local lines = {}
    for i, g in ipairs(gives) do lines[i] = "+ " .. g end
    if not Query.StatsNone(notStats, lines) then lines = {} end
    for _, words in ipairs(stats or {}) do
      if Query.StatsMatch({ words }, lines) then hit[#hit + 1] = suffix; break end
    end
  end
  local byLast = {}
  for _, s in ipairs(hit) do
    local last = s:match("(%S+)$")
    byLast[last] = byLast[last] or {}
    table.insert(byLast[last], s)
  end
  local out = {}
  for last, group in pairs(byLast) do
    if #group > 1 then out[#out + 1] = { text = last, label = "... " .. last }
    else out[#out + 1] = { text = group[1], label = group[1] } end
  end
  table.sort(out, function(a, b) return a.text < b.text end)
  return out
end

-- Stat searches also look for random-suffix gear. Random enchants ("Sword of Magic") carry their
-- stats in the suffix, which the auction house's name search and the item-key tooltip don't show,
-- so a stat search (a stat typed as the whole search, or /+stat with no name) adds a name search
-- per matching suffix, with the stat filter on it. A typed stat keeps its own name search too
-- ("healing" still finds Healing Potions). Returns a new list; qs is not changed.
function Query.WithSuffixSearches(qs)
  local out = {}
  for _, q in ipairs(qs or {}) do
    out[#out + 1] = q
    local typed = not q.exact and Query.StatFromText(q.text)
    if typed or ((q.text or "") == "" and q.stats and #q.stats > 0) then
      local base = copyQuery(q)
      base.text = ""
      if typed then base.stats[#base.stats + 1] = typed end
      for _, s in ipairs(Query.SuffixSearches(base.stats, base.notStats)) do
        local x = copyQuery(base)
        x.text, x.suffixSearch = s.text, true
        x.source = (q.source or "") .. " (" .. s.label .. ")"
        out[#out + 1] = x
      end
    end
  end
  return out
end

-- The category tree, like the game's auction house: { label, class, sub, slot, children }.
-- Armor types open into the slots they come in; jewelry and cloaks sit under Armor directly.
local ARMOR_SLOTS = { "head", "shoulder", "chest", "waist", "legs", "feet", "wrist", "hands" }
local function armorType(sub)
  local node = { label = Query.SUBTYPES[sub][1], class = 4, sub = sub, children = {} }
  for _, sl in ipairs(ARMOR_SLOTS) do
    node.children[#node.children + 1] = { label = Query.SLOTS[sl][1], class = 4, sub = sub, slot = sl }
  end
  return node
end
local function weaponType(sub) return { label = Query.SUBTYPES[sub][1], class = 2, sub = sub } end
-- A class with its subclasses: subs = { {label, subClassID} }.
local function withSubs(label, class, subs)
  local node = { label = label, class = class, children = {} }
  for _, sc in ipairs(subs) do
    node.children[#node.children + 1] = { label = sc[1], class = class, filters = { { classID = class, subClassID = sc[2] } } }
  end
  return node
end
Query.TREE = {
  { label = "Weapons", class = 2, children = {
    weaponType("1h"), weaponType("2h"), weaponType("ranged"), weaponType("axe"), weaponType("2h axe"),
    weaponType("bow"), weaponType("crossbow"), weaponType("dagger"), weaponType("fist"), weaponType("gun"),
    weaponType("mace"), weaponType("2h mace"), weaponType("polearm"), weaponType("staff"), weaponType("sword"),
    weaponType("2h sword"), weaponType("thrown"), weaponType("wand") } },
  { label = "Armor", class = 4, children = {
    armorType("cloth"), armorType("leather"), armorType("mail"), armorType("plate"),
    { label = "Shield", class = 4, sub = "shield" }, { label = "Relic", class = 4, sub = "relic" },
    { label = "Miscellaneous", class = 4, sub = "misc armor" },
    { label = "Back", class = 4, slot = "back" }, { label = "Neck", class = 4, slot = "neck" },
    { label = "Finger", class = 4, slot = "finger" }, { label = "Trinket", class = 4, slot = "trinket" },
    { label = "Off Hand", class = 4, slot = "off hand" } } },
  withSubs("Containers", 1, { { "Bag", 0 }, { "Soul Bag", 1 }, { "Herb Bag", 2 }, { "Enchanting Bag", 3 }, { "Engineering Bag", 4 } }),
  withSubs("Consumables", 0, { { "Food & Drink", 5 }, { "Potion", 1 }, { "Elixir", 2 }, { "Flask", 3 }, { "Bandage", 7 },
    { "Item Enhancement", 6 }, { "Scroll", 4 }, { "Other", 8 } }),
  withSubs("Trade Goods", 7, { { "Trade Goods", 0 }, { "Parts", 1 }, { "Explosives", 2 }, { "Devices", 3 }, { "Cloth", 5 },
    { "Leather", 6 }, { "Metal & Stone", 7 }, { "Meat", 8 }, { "Herb", 9 }, { "Elemental", 10 }, { "Enchanting", 12 }, { "Other", 11 } }),
  { label = "Reagents", class = 5 },
  withSubs("Ammo", 6, { { "Arrow", 2 }, { "Bullet", 3 } }),
  withSubs("Quivers", 11, { { "Quiver", 2 }, { "Ammo Pouch", 3 } }),
  withSubs("Recipes", 9, { { "Book", 0 }, { "Leatherworking", 1 }, { "Tailoring", 2 }, { "Engineering", 3 }, { "Blacksmithing", 4 },
    { "Cooking", 5 }, { "Alchemy", 6 }, { "First Aid", 7 }, { "Enchanting", 8 }, { "Fishing", 9 } }),
  { label = "Gems", class = 3 }, { label = "Enhancements", class = 8 },
  { label = "Quest Items", class = 12 },
  withSubs("Miscellaneous", 15, { { "Junk", 0 }, { "Reagent", 1 }, { "Companion Pets", 2 }, { "Holiday", 3 }, { "Other", 4 }, { "Mount", 5 } }),
}

-- Parent links, so a node knows its path.
local function link(nodes, parent)
  for _, n in ipairs(nodes) do
    n.parent = parent
    if n.children then link(n.children, n) end
  end
end
link(Query.TREE, nil)
Query.STATIC_TREE = Query.TREE

-- The item class filters for a tree node: its own list, or its class, subtype and slot.
function Query.NodeFilters(n)
  if n.filters then return n.filters end
  return Query.ClassFilters({ class = n.class, sub = n.sub, slot = n.slot })
end

-- "Armor > Cloth > Chest" for a node.
function Query.NodePath(n, sep)
  local parts = {}
  while n do table.insert(parts, 1, n.label); n = n.parent end
  return table.concat(parts, sep or " > ")
end

-- The node at a path ("armor>cloth>chest", case and spaces ignored), or nil.
function Query.FindPath(path, tree)
  local want = {}
  for p in (tostring(path) .. ">"):gmatch("([^>]*)>") do
    p = p:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if p ~= "" then want[#want + 1] = p end
  end
  local nodes, found = tree or Query.TREE, nil
  for _, label in ipairs(want) do
    found = nil
    for _, n in ipairs(nodes or {}) do
      if n.label:lower() == label then found = n; break end
    end
    if not found then return nil end
    nodes = found.children
  end
  return found
end

-- The game's own auction categories (the AuctionCategories table its auction house builds) as a
-- tree like Query.TREE, so the tree matches the game exactly. Categories with nothing to search
-- (no filters and no subcategories) are left out. Returns nil when there is nothing usable.
function Query.FromGameCategories(cats)
  if type(cats) ~= "table" then return nil end
  local function conv(list, parent)
    local out = {}
    for _, c in ipairs(list) do
      if type(c) == "table" and c.name then
        local n = { label = c.name, parent = parent }
        if c.filters and #c.filters > 0 then
          n.filters = {}
          for _, f in ipairs(c.filters) do
            n.filters[#n.filters + 1] = { classID = f.classID, subClassID = f.subClassID, inventoryType = f.inventoryType }
          end
          n.class = c.filters[1].classID
        end
        if c.subCategories and #c.subCategories > 0 then n.children = conv(c.subCategories, n) end
        if n.filters or n.children then out[#out + 1] = n end
      end
    end
    return out
  end
  local tree = conv(cats, nil)
  if #tree == 0 then return nil end
  return tree
end

-- Uses the game's categories when its auction house has built them, else the built-in tree.
function Query.UseGameCategories(cats)
  Query.TREE = Query.FromGameCategories(cats) or Query.STATIC_TREE
  return Query.TREE ~= Query.STATIC_TREE
end

-- The visible rows of the tree: open = { [node] = true }. Returns { {node, depth} }.
function Query.TreeRows(open)
  local out = {}
  local function walk(nodes, depth)
    for _, n in ipairs(nodes) do
      out[#out + 1] = { node = n, depth = depth }
      if n.children and open[n] then walk(n.children, depth + 1) end
    end
  end
  walk(Query.TREE, 0)
  return out
end

-- Item types offered in the dropdown, in menu order.
Query.CLASS_MENU = {
  { "Weapon", 2 }, { "Armor", 4 }, { "Container", 1 }, { "Consumable", 0 }, { "Trade Goods", 7 },
  { "Reagent", 5 }, { "Recipe", 9 }, { "Gem", 3 }, { "Enhancement", 8 }, { "Quest", 12 }, { "Miscellaneous", 15 },
}
Query.QUALITY_MENU = { { "Poor", 0 }, { "Common", 1 }, { "Uncommon", 2 }, { "Rare", 3 }, { "Epic", 4 }, { "Legendary", 5 } }

local function hasFilters(x)
  return x and ((x.qualities and #x.qualities > 0) or x.class or x.path or x.minLevel or x.maxLevel or x.usable
    or (x.stats and #x.stats > 0) or (x.notStats and #x.notStats > 0) or x.maxPrice or x.maxPct or x.below or x.vendor or x.new or (x.tip and x.tip ~= ""))
end

-- Parse plus the panel's dropdown choices (extra = the same fields a query has). A choice fills
-- in what a typed search did not set; stats add up. With no text, the choices alone are searched.
function Query.ParseWith(text, extra)
  local blank = tostring(text or ""):gsub("[%s;]", "") == ""
  local qs, why
  if blank and hasFilters(extra) then
    qs = { { text = "", qualities = {}, stats = {}, notStats = {}, source = "filters" } }
  else
    qs, why = Query.Parse(text)
    if not qs then return nil, why end
  end
  extra = extra or {}
  for _, q in ipairs(qs) do
    if #q.qualities == 0 and extra.qualities then for _, n in ipairs(extra.qualities) do q.qualities[#q.qualities + 1] = n end end
    if q.class == nil and q.path == nil then
      q.class, q.sub, q.slot, q.path, q.filters = extra.class, extra.sub, extra.slot, extra.path, extra.filters
    end
    if q.minLevel == nil and q.maxLevel == nil then q.minLevel, q.maxLevel = extra.minLevel, extra.maxLevel end
    q.exact = q.exact or (extra.exact and q.text ~= "") or nil
    q.usable = q.usable or extra.usable or nil
    q.maxPrice = q.maxPrice or extra.maxPrice
    q.maxPct = q.maxPct or extra.maxPct
    q.below = q.below or extra.below
    q.vendor = q.vendor or extra.vendor or nil
    q.new = q.new or extra.new or nil
    if not q.tip and extra.tip and extra.tip ~= "" then q.tip = extra.tip end
    q.any = q.any or extra.any or nil
    for _, st in ipairs(extra.stats or {}) do q.stats[#q.stats + 1] = st end
    q.notStats = q.notStats or {}
    for _, st in ipairs(extra.notStats or {}) do q.notStats[#q.notStats + 1] = st end
  end
  return qs
end

local CLASS_TOKEN = { [0] = "consumable", [1] = "container", [2] = "weapon", [3] = "gem", [4] = "armor",
  [5] = "reagent", [6] = "ammo", [7] = "trade", [8] = "enhancement", [9] = "recipe", [11] = "quiver", [12] = "quest", [15] = "misc" }
local QUALITY_TOKEN = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary" }

-- The dropdown choices written as typed filters, so a search can be saved as one line of text:
-- choice = { qualities = {n}, class, stats = {label}, minLevel, maxLevel, exact, usable }.
-- Each search in text gets the filters; with no text, the filters alone ("/rare/weapon").
function Query.ToText(text, choice)
  local f = {}
  if choice.minQuality and choice.minQuality > 0 then f[#f + 1] = QUALITY_TOKEN[choice.minQuality] .. "+" end
  for _, n in ipairs(choice.qualities or {}) do f[#f + 1] = QUALITY_TOKEN[n] end
  if choice.path then f[#f + 1] = "in " .. choice.path:lower()
  elseif choice.sub and Query.SUBTYPES[choice.sub] then f[#f + 1] = choice.sub
  elseif choice.class and CLASS_TOKEN[choice.class] then f[#f + 1] = CLASS_TOKEN[choice.class] end
  if not choice.path and choice.slot and Query.SLOTS[choice.slot] then f[#f + 1] = choice.slot end
  if choice.minLevel then
    f[#f + 1] = (choice.maxLevel and choice.maxLevel ~= choice.minLevel) and (choice.minLevel .. "-" .. choice.maxLevel) or tostring(choice.minLevel)
  end
  if choice.exact then f[#f + 1] = "exact" end
  if choice.usable then f[#f + 1] = "usable" end
  if choice.new then f[#f + 1] = "new" end
  for _, l in ipairs(choice.stats or {}) do f[#f + 1] = "+" .. l:lower() end
  for _, l in ipairs(choice.notStats or {}) do f[#f + 1] = "-" .. l:lower() end
  if choice.maxPrice then f[#f + 1] = "<" .. ns.Currency.Format(choice.maxPrice):gsub(" ", "") end
  if choice.maxPct then f[#f + 1] = "<" .. choice.maxPct .. "%" end
  if choice.below then f[#f + 1] = "below " .. ns.Currency.Format(choice.below):gsub(" ", "") end
  if choice.vendor then f[#f + 1] = "vendor" end
  if choice.tip and choice.tip ~= "" then f[#f + 1] = "tooltip " .. choice.tip:gsub("[/;]", " ") end
  if choice.any then f[#f + 1] = "any" end
  local suffix = #f > 0 and ("/" .. table.concat(f, "/")) or ""
  local parts = {}
  for part in (tostring(text or "") .. ";"):gmatch("([^;]*);") do
    part = trim(part)
    if part ~= "" then parts[#parts + 1] = part .. suffix end
  end
  if #parts == 0 then return suffix end
  return table.concat(parts, "; ")
end

-- One search in plain words, for the Filter panel's "In words" line:
--   Uncommon or better Cloth Chest items named "silk", level 20-30, with Agility,
--   where the price each is at most 1g or the vendor pays more than the price
local QUALITY_NAME = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local CLASS_NAME = { [6] = "Ammo", [11] = "Quiver" }
for _, m in ipairs(Query.CLASS_MENU) do CLASS_NAME[m[2]] = m[1] end

local function qualityWords(list)
  if not list or #list == 0 then return nil end
  local sorted = {}
  for _, n in ipairs(list) do sorted[#sorted + 1] = n end
  table.sort(sorted)
  local run = sorted[#sorted] == 5 and #sorted > 1
  for i = 2, #sorted do if sorted[i] ~= sorted[i - 1] + 1 then run = false end end
  if run then return QUALITY_NAME[sorted[1]] .. " or better" end
  local names = {}
  for _, n in ipairs(sorted) do names[#names + 1] = QUALITY_NAME[n] end
  return table.concat(names, " or ")
end

local function statName(words)
  for _, st in ipairs(Query.STATS) do
    if table.concat(st[2], " ") == table.concat(words, " ") then return st[1] end
  end
  return table.concat(words, " ")
end

-- The result conditions of a search, in words, in the order Results.Passes checks them.
function Query.ConditionWords(q)
  local C, out = ns.Currency, {}
  if q.maxPrice then out[#out + 1] = "the price each is at most " .. C.Format(q.maxPrice) end
  if q.maxPct then out[#out + 1] = "the price is at most " .. q.maxPct .. "% of market" end
  if q.below then out[#out + 1] = "the price is at least " .. C.Format(q.below) .. " below market" end
  if q.vendor then out[#out + 1] = "a vendor pays more than the price" end
  if q.tip then out[#out + 1] = 'the tooltip says "' .. q.tip .. '"' end
  return out
end

function Query.Words(q)
  local head = {}
  head[#head + 1] = qualityWords(q.qualities)
  if q.path then
    local parts = {}
    for p in (q.path .. ">"):gmatch("%s*([^>]-)%s*>") do if p ~= "" then parts[#parts + 1] = p end end
    -- The last part names it ("Wands"); an armor slot keeps its type ("Cloth Chest").
    local last = parts[#parts] or ""
    if #parts >= 3 and parts[1]:lower() == "armor" then last = parts[#parts - 1] .. " " .. last end
    head[#head + 1] = last
  elseif q.sub and Query.SUBTYPES[q.sub] then head[#head + 1] = Query.SUBTYPES[q.sub][1]
  elseif q.class and CLASS_NAME[q.class] then head[#head + 1] = CLASS_NAME[q.class] end
  if not q.path and q.slot and Query.SLOTS[q.slot] then head[#head + 1] = Query.SLOTS[q.slot][1] end
  -- "Wands", "Weapons": a plural category needs no "items" after it.
  local plural = q.path and tostring(head[#head]):match("s$")
  if not plural then head[#head + 1] = "items" end
  local s = table.concat(head, " ")
  if s == "items" then s = "Any items" end
  if q.text and q.text ~= "" then s = s .. (q.exact and ' called exactly "' or ' named "') .. q.text .. '"' end
  local extra = {}
  if q.minLevel then
    extra[#extra + 1] = (q.maxLevel and q.maxLevel ~= q.minLevel) and ("level " .. q.minLevel .. "-" .. q.maxLevel) or ("level " .. q.minLevel)
  end
  if q.usable then extra[#extra + 1] = "that you can use" end
  if q.unlearned then extra[#extra + 1] = "that you haven't learned"
  elseif q.new then extra[#extra + 1] = "that you haven't collected or learned" end
  if q.stats and #q.stats > 0 then
    local names = {}
    for _, w in ipairs(q.stats) do names[#names + 1] = statName(w) end
    extra[#extra + 1] = "with " .. table.concat(names, " and ")
  end
  if q.notStats and #q.notStats > 0 then
    local names = {}
    for _, w in ipairs(q.notStats) do names[#names + 1] = statName(w) end
    extra[#extra + 1] = "without " .. table.concat(names, " or ")
  end
  if #extra > 0 then s = s .. ", " .. table.concat(extra, ", ") end
  local conds = Query.ConditionWords(q)
  if #conds > 0 then s = s .. ", where " .. table.concat(conds, q.any and " or " or " and ") end
  return s
end

-- Keeps a search in a most-recent-first list without repeats (case ignored), at most `max`.
function Query.Remember(list, text, max)
  text = trim(tostring(text or ""))
  if text == "" then return list end
  for i = #list, 1, -1 do if list[i]:lower() == text:lower() then table.remove(list, i) end end
  table.insert(list, 1, text)
  while #list > (max or 10) do table.remove(list) end
  return list
end

return Query
