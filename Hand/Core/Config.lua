-- Hand's saved settings (MerchantsEyeDB.hand, ns.hand): defaults filled in without overwriting what the player set.
-- Pure apart from the table it is handed.
local _, ns = ...
local Config = {}
ns.HandConfig = Config

Config.SCHEMA = 1

Config.DEFAULTS = {
  post = {
    mode = "undercut",     -- undercut, match, market, pct (of market), margin (over your cost)
    itemModes = {},        -- [itemID] = mode last picked for that item
    undercut = 1,          -- copper under the lowest other seller
    pct = 100,             -- percent of market for "pct"
    margin = 20,           -- percent over your cost for "margin"
    duration = 2,          -- 1 = 12h, 2 = 24h, 3 = 48h
    cutBps = 500,          -- AH cut when Merchant's Eye is not there to say (unverified on Forever)
    autoOpen = true,       -- open the post window with the auction house
    favorites = {},        -- [itemID] = true: listed first in the Sell tab
    hidden = {},           -- [itemID] = true: left out of the Sell tab
    guardPct = 50,         -- ask before posting under this percent of market (0 = never ask)
    guardFloor = true,     -- ask before posting under your floor
  },
  window = {},             -- saved position, when the player has moved it
  watch = { onOpen = true, quiet = false, -- check your auctions when the AH opens; quiet = only say when undercut
    repost = "undercut",                   -- repost cancelled ones 1 under the lowest ("undercut") or at it ("match")
    minBy = 0, minPct = 0 },               -- repost threshold: smaller undercuts aren't worth a cancel
  hideGameAH = true,       -- hide the game's auction house window while Hand is open (not with auxForever)
}

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

local function fill(into, defaults)
  for k, v in pairs(defaults) do
    if into[k] == nil then into[k] = copy(v)
    elseif type(v) == "table" and type(into[k]) == "table" then fill(into[k], v) end
  end
end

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

Config.DURATIONS = { [1] = "12h", [2] = "24h", [3] = "48h" }

return Config
