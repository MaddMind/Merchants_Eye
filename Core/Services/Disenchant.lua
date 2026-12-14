-- Disenchanting: what an item is expected to give, and what that is worth on the auction house.
-- Pure: the tables are game data (the standard pre-Outland disenchant tables, keyed by item
-- level), the prices are handed in. DE.ForItem does the in-game lookups.
--
-- Uncommon armour gives mostly dust and uncommon weapons mostly essence, with a small shard
-- chance; rares give a shard; epics give shards or a Nexus Crystal. The expected value of one
-- disenchant is sum(chance x average quantity x the material's AH price after the cut).
local _, ns = ...
local DE = {}
ns.Disenchant = DE

-- Materials: item ID -> name (names are fallbacks; the game's own name is used when known).
DE.MATS = {
  [10940] = "Strange Dust", [11083] = "Soul Dust", [11137] = "Vision Dust", [11176] = "Dream Dust", [16204] = "Illusion Dust",
  [10938] = "Lesser Magic Essence", [10939] = "Greater Magic Essence", [10998] = "Lesser Astral Essence",
  [11082] = "Greater Astral Essence", [11134] = "Lesser Mystic Essence", [11135] = "Greater Mystic Essence",
  [11174] = "Lesser Nether Essence", [11175] = "Greater Nether Essence", [16202] = "Lesser Eternal Essence",
  [16203] = "Greater Eternal Essence",
  [10978] = "Small Glimmering Shard", [11084] = "Large Glimmering Shard", [11138] = "Small Glowing Shard",
  [11139] = "Large Glowing Shard", [11177] = "Small Radiant Shard", [11178] = "Large Radiant Shard",
  [14343] = "Small Brilliant Shard", [14344] = "Large Brilliant Shard", [20725] = "Nexus Crystal",
}

-- { lowest item level, highest, { { material, chance 0-1, min, max }, ... } }
local function r(lo, hi, ...) return { lo, hi, { ... } } end
local function m(id, chance, lo, hi) return { id, chance, lo, hi or lo } end

DE.ARMOR = {
  r(5, 15, m(10940, .80, 1, 2), m(10938, .20, 1, 2)),
  r(16, 20, m(10940, .75, 2, 3), m(10939, .20, 1, 2), m(10978, .05, 1)),
  r(21, 25, m(10940, .75, 4, 6), m(10998, .15, 1, 2), m(10978, .10, 1)),
  r(26, 30, m(11083, .75, 1, 2), m(11082, .20, 1, 2), m(11084, .05, 1)),
  r(31, 35, m(11083, .75, 2, 5), m(11134, .20, 1, 2), m(11138, .05, 1)),
  r(36, 40, m(11137, .75, 1, 2), m(11135, .20, 1, 2), m(11139, .05, 1)),
  r(41, 45, m(11137, .75, 2, 5), m(11174, .20, 1, 2), m(11177, .05, 1)),
  r(46, 50, m(11176, .75, 1, 2), m(11175, .20, 1, 2), m(11178, .05, 1)),
  r(51, 55, m(11176, .75, 2, 5), m(16202, .20, 1, 2), m(14343, .05, 1)),
  r(56, 60, m(16204, .75, 1, 2), m(16203, .20, 1, 2), m(14344, .05, 1)),
  r(61, 65, m(16204, .75, 2, 5), m(16203, .20, 2, 3), m(14344, .05, 1)),
}
DE.WEAPON = {
  r(5, 15, m(10940, .20, 1, 2), m(10938, .80, 1, 2)),
  r(16, 20, m(10940, .20, 2, 3), m(10939, .75, 1, 2), m(10978, .05, 1)),
  r(21, 25, m(10940, .15, 4, 6), m(10998, .75, 1, 2), m(10978, .10, 1)),
  r(26, 30, m(11083, .20, 1, 2), m(11082, .75, 1, 2), m(11084, .05, 1)),
  r(31, 35, m(11083, .20, 2, 5), m(11134, .75, 1, 2), m(11138, .05, 1)),
  r(36, 40, m(11137, .20, 1, 2), m(11135, .75, 1, 2), m(11139, .05, 1)),
  r(41, 45, m(11137, .20, 2, 5), m(11174, .75, 1, 2), m(11177, .05, 1)),
  r(46, 50, m(11176, .20, 1, 2), m(11175, .75, 1, 2), m(11178, .05, 1)),
  r(51, 55, m(11176, .22, 2, 5), m(16202, .75, 1, 2), m(14343, .03, 1)),
  r(56, 60, m(16204, .22, 1, 2), m(16203, .75, 1, 2), m(14344, .03, 1)),
  r(61, 65, m(16204, .22, 2, 5), m(16203, .75, 2, 3), m(14344, .03, 1)),
}
DE.RARE = {
  r(1, 25, m(10978, 1, 1)), r(26, 30, m(11084, 1, 1)), r(31, 35, m(11138, 1, 1)), r(36, 40, m(11139, 1, 1)),
  r(41, 45, m(11177, 1, 1)), r(46, 50, m(11178, 1, 1)), r(51, 55, m(14343, 1, 1)),
  r(56, 65, m(14344, .995, 1), m(20725, .005, 1)),
}
DE.EPIC = {
  r(40, 45, m(11177, 1, 2, 4)), r(46, 50, m(11178, 1, 2, 4)), r(51, 55, m(14343, 1, 2, 4)),
  r(56, 60, m(20725, 1, 1)), r(61, 88, m(20725, 1, 1, 2)),
}

local NOT_DISENCHANTABLE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_AMMO = true, INVTYPE_THROWN = true }

-- What one disenchant gives: array of { id, name, chance, min, max, avg }, or nil when the item
-- can't be disenchanted. info = { quality (2 uncommon, 3 rare, 4 epic), ilvl, classID (2 weapon,
-- 4 armour), equipLoc }.
function DE.Yield(info)
  if not info or not info.ilvl or not info.quality then return nil end
  if info.classID ~= 2 and info.classID ~= 4 then return nil end
  if info.equipLoc and (info.equipLoc == "" or NOT_DISENCHANTABLE[info.equipLoc]) then return nil end
  local tbl
  if info.quality == 2 then tbl = info.classID == 2 and DE.WEAPON or DE.ARMOR
  elseif info.quality == 3 then tbl = DE.RARE
  elseif info.quality == 4 then tbl = DE.EPIC
  else return nil end
  for _, row in ipairs(tbl) do
    if info.ilvl >= row[1] and info.ilvl <= row[2] then
      local out = {}
      for _, mm in ipairs(row[3]) do
        out[#out + 1] = { id = mm[1], name = DE.MATS[mm[1]], chance = mm[2], min = mm[3], max = mm[4], avg = (mm[3] + mm[4]) / 2 }
      end
      return out
    end
  end
  return nil
end

-- Expected copper from one disenchant. priceOf(id) -> AH value per unit after the cut, or nil.
-- Returns value (nil when the most likely material has no price), and the yield with each
-- material's .unit and .worth filled in.
function DE.Value(yield, priceOf)
  if not yield then return nil end
  local total, main = 0, nil
  for _, y in ipairs(yield) do
    y.unit = priceOf(y.id)
    y.worth = y.unit and y.chance * y.avg * y.unit or nil
    if y.worth then total = total + y.worth end
    if not main or y.chance > main.chance then main = y end
  end
  if not (main and main.unit) then return nil, yield end
  return math.floor(total + 0.5), yield
end

-- Which pays most for one item: "disenchant", "ah" or "vendor", and by how much over the next
-- best. ah and vendor are per-unit values (AH after the cut); nil when that way is closed.
-- close = true when disenchanting is within 10% of the next best (call it about equal).
function DE.BestUse(de, ah, vendor)
  if not de or de <= 0 then return nil end
  local best, bestV, next = "disenchant", de, math.max(ah or 0, vendor or 0)
  if (ah or 0) > bestV then best, bestV = "ah", ah end
  if (vendor or 0) > bestV then best, bestV = "vendor", vendor end
  if best ~= "disenchant" then return best, bestV - de, false end
  return best, de - next, next > 0 and (de - next) < next * 0.10
end

-- In game: whether disenchanting is open to you: false only when Eye knows your characters on this
-- market (their professions as last seen) and none of them has Enchanting. Then Bags and the
-- tooltip leave disenchanting out.
-- The setting disenchant.who = "always" shows it anyway (for an enchanter alt Eye hasn't seen).
function DE.Able()
  local who = ns.db and ns.db.settings and ns.db.settings.disenchant and ns.db.settings.disenchant.who
  if who == "always" then return true end
  if not (ns.Skills and ns.db and ns.db.profs) then return true end
  return ns.Skills.Has(ns.db.profs, "Enchanting", ns.Faction and ns.Faction.CurrentKey and ns.Faction.CurrentKey()) ~= false
end

-- In game: the item's disenchant yield and value, or nil. Prices are the same AH sale price
-- vendor flips and bag appraisal use (spikes held to the usual price), less the AH cut.
function DE.ForItem(itemID, now)
  if not (C_Item and C_Item.GetItemInfo) then return nil end
  local _, _, quality, ilvl, _, _, _, _, equipLoc, _, _, classID = C_Item.GetItemInfo(itemID)
  if C_Item.GetDetailedItemLevelInfo then
    local eff = C_Item.GetDetailedItemLevelInfo(itemID)
    if eff and eff > 0 then ilvl = eff end
  end
  local yield = DE.Yield({ quality = quality, ilvl = ilvl, classID = classID, equipLoc = equipLoc })
  if not yield then return nil end
  local feeBps = ns.Profit.FeeBps()
  local value = DE.Value(yield, function(id) return (ns.VendorDeals.NetSale(ns.Market.Quote(id, now), feeBps)) end)
  for _, y in ipairs(yield) do y.name = (ns.Items and ns.Items.Name(y.id)) or y.name end
  return value, yield
end

return DE
