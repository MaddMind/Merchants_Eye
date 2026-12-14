-- Hand's saved settings (MerchantsEyeDB.hand, ns.hand): defaults filled in without overwriting what the player set.
-- Pure apart from the table it is handed.
local _, ns = ...
local Config = {}
ns.HandConfig = Config

Config.SCHEMA = 1

Config.DEFAULTS = {
  post = {
    mode = "match",        -- match, undercut, market, pct (of market), margin (over your cost). Match: at the same price the newest sells first
    itemModes = {},        -- [itemID] = mode last picked for that item
    undercut = 1,          -- copper under the lowest other seller
    pct = 100,             -- percent of market for "pct"
    margin = 20,           -- percent over your cost for "margin"
    duration = 2,          -- 1 = 2h, 2 = 8h, 3 = 24h (WoW Forever's auction house)
    cutBps = 500,          -- no longer read: the AH cut is Eye's (Profit math). Kept so saved data is unchanged
    autoOpen = true,       -- open the post window with the auction house
    favorites = {},        -- [itemID] = true: listed first in the Sell tab
    hidden = {},           -- [itemID] = true: left out of the Sell tab
    guardPct = 50,         -- ask before posting under this percent of market (0 = never ask)
    guardFloor = true,     -- ask before posting under your floor
    craftFloor = "materials", -- an item you craft (never bought): floor at its materials' AH cost, or "vendor" price only
    bagSort = "kind",      -- the Sell tab's bag list: kind (grouped), name, count, each (price each) or value (the stack after the cut)
    bagDesc = false,       -- that sort reversed
  },
  window = {},             -- saved position, when the player has moved it
  watch = { onOpen = true, quiet = false, -- check your auctions when the AH opens; quiet = only say when undercut
    repost = "match",                      -- repost cancelled ones at the lowest ("match": the newest sells first) or 1 under it ("undercut")
    minBy = 0, minPct = 0 },               -- repost threshold: smaller undercuts aren't worth a cancel
  hideGameAH = true,       -- hide the game's auction house window while Hand is open (not with auxForever)
}

-- Eye's deep copy and default fill (Core/Config.lua): a saved list is kept whole, never merged.
local function copy(v) return ns.Config.Copy(v) end
local function fill(into, defaults) return ns.Config.Fill(into, defaults) end

function Config.Load(db)
  if type(db) ~= "table" then db = {} end
  db.schema = tonumber(db.schema) or Config.SCHEMA
  if type(db.settings) ~= "table" then db.settings = {} end
  fill(db.settings, Config.DEFAULTS)
  db.schema = Config.SCHEMA
  return db
end

-- Copies the retired Merchant's Hand addon's saved data (MerchantsHandDB) into hand, once: settings,
-- saved searches, max prices, repost plans and deposits. Copies, never deletes. Returns true when
-- it copied something.
function Config.Import(hand, old)
  if type(hand) ~= "table" or type(old) ~= "table" or hand.imported then return false end
  local copied = false
  for k, v in pairs(old) do
    if k ~= "schema" and k ~= "imported" then hand[k] = copy(v); copied = true end
  end
  hand.imported = true
  Config.Load(hand)
  return copied
end

-- What the game's duration 1, 2, 3 mean on WoW Forever: 2, 8 and 24 hours (not retail's 12/24/48).
Config.DURATIONS = { [1] = "2h", [2] = "8h", [3] = "24h" }
Config.DURATION_HOURS = { [1] = 2, [2] = 8, [3] = 24 }

return Config
