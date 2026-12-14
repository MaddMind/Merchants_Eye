-- Saved settings: defaults, versioned migration and per-module reset. Pure apart from the
-- SavedVariables table it is handed (MerchantsEyeDB). Never touches another addon's data.
local _, ns = ...
local Config = {}
ns.Config = Config

Config.SCHEMA = 5

-- Account-wide defaults, grouped by settings section so each can be reset on its own (Config.Reset).
Config.DEFAULTS = {
  -- Module switches (see Core/Modules.lua); every module on unless switched off.
  modules = { tooltip = true, crafting = true, vendor = true, ledger = true, bags = true, shopping = true,
    watch = true, professions = true, buy = true, sell = true, auctions = true },
  sources = {
    order = { "ahledger", "auctionator", "auxforever" },
    disabled = {},
    otherMarkets = false, -- other-region and other-market prices off unless asked for
  },
  profit = {
    feeBps = 500,          -- 5% AH commission (unverified on Forever)
    neutralFeeBps = 1500,  -- neutral auction house
    saleBasis = "minBuyout", -- or "median"
    craftIntermediates = true, -- price reagents you can craft at their material cost when cheaper
    listMode = "percent",  -- money, percent, margin, both, pace, dot, hidden
    showPace = false,      -- extra sales-pace column beside any mode
    showSupply = false,    -- Listed column (listed / days to sell) in Eye's crafting window and Professions tab
    compactList = true,    -- short numbers and narrow columns, so recipe names keep their room
    canMakeFrom = "alts",  -- "can make" counts materials in: bags, bank (bags + bank), alts (+ other characters)
  },
  -- Skill-up planner (Eye/Professions/Planner.lua): objective "cost" | "fast" | "balanced" | "net",
  -- limit = most gold to spend up front in copper (0 = none), overtime = Working Overtime rank 0-5.
  -- panel: a Skill-up plan tab on the recipe panel beside the game's profession window.
  -- hideGameWindow: a profession opened from Eye's Professions tab keeps the game's window out of
  -- sight (it stays open, so Craft works).
  -- craftWindow: "eye" = opening a profession any way shows Eye's Professions page instead of the
  -- game's window (which stays open, hidden); "game" = the game's own. No default: asked once, the
  -- first time a profession window opens (Eye/Professions/Craft.lua).
  planner = { objective = "cost", limit = 0, overtime = 0, panel = true, hideGameWindow = true },
  shopping = { missingOnly = true, excludeVendor = false, includeBank = true, openWithAH = true },
  appearance = { theme = "lantern", opacity = 1, panelWidth = 340, panelCollapsed = false, panelOffset = 0 },
  tooltip = {
    enabled = true,
    detailKey = "shift",   -- shift, alt, ctrl, always or never
    historyKey = "alt",
    hints = true,          -- "Shift: more   Alt: history" line
    layout = "table",      -- "table" (label left, value right, one fact a line) or "compact"
    hideWhenAHledgerTooltip = true,
    disenchant = "best",   -- "best" (only when disenchanting pays most), "always" or "off"
    lines = { market = true, trend = true, pace = true, vendor = true, ledger = true, freshness = true, owned = true, history = true },
    categories = { reagent = true, equipment = true, consumable = true, other = true, crate = true },
  },
  vendor = {
    markers = true,        -- "+18s" over merchant items that flip at a profit and sell
    tooltip = true,        -- flip lines in a merchant item's tooltip
    minProfit = 100,       -- copper per unit; 1s. Raise it as the small flips get crowded
    minPerDay = 1,         -- sales a day the market must show; 0 also marks unknown pace
  },
  -- who: "auto" (Bags and tooltips leave disenchanting out when none of your characters on this
  -- realm and faction has Enchanting) or "always" (shown anyway, e.g. for an enchanter alt Eye
  -- hasn't seen). /meye disenchant auto|always.
  disenchant = { who = "auto" },
  appraisal = { minGain = 100, allowUnknownPace = false, keepListItems = true, merchantButton = true, disenchant = true },
  restock = { enabled = true },
  -- Full auction house scans (Core/Integrations/AutoScan.lua). mode: nil until the player is asked
  -- (first AH visit), "eye" (Eye scans when no other addon has), "others" (another addon scans).
  scan = { hours = 2 },
  ledger = { record = true, tooltip = true, period = "7", scope = "all" }, -- period: all, 90, 30, 7, 1 (days); scope: all, char
  compatibility = { askScannerOnly = true, ahledgerDotWidth = 30,
    oneForAllPrices = true, -- answer TSM price requests while TSM is off (key name kept from 0.4 for saved settings) (Core/Integrations/TSMStandIn.lua)
  },
}

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- Fills missing keys from defaults without overwriting what the player set. Lists (arrays) are
-- taken whole: a saved source order is never merged element by element.
local function fill(into, defaults)
  for k, v in pairs(defaults) do
    if into[k] == nil then
      into[k] = copy(v)
    elseif type(v) == "table" and type(into[k]) == "table" and v[1] == nil then
      fill(into[k], v)
    end
  end
end
Config.Copy, Config.Fill = copy, fill -- also for Hand's settings (Hand/Core/Config.lua)

-- Migrations from schema N to N + 1, run in order. Each takes and returns the db.
Config.MIGRATIONS = {
  -- 2: panels became solid; the old 0.92 default let text behind them show through.
  [1] = function(db)
    local a = type(db.settings) == "table" and db.settings.appearance
    if type(a) == "table" and a.opacity == 0.92 then a.opacity = 1 end
    return db
  end,
  -- 3: Waylaid crates are priced by Merchant's Eye now (no longer left to auxForever).
  [2] = function(db)
    local t = type(db.settings) == "table" and db.settings.tooltip
    if type(t) == "table" and type(t.categories) == "table" then t.categories.crate = true end
    return db
  end,
  -- 4: Hand's Below Vendor tab is gone; full scans no longer keep the listings under vendor price.
  [3] = function(db)
    if type(db.scan) == "table" then db.scan.under = nil end
    for _, set in pairs(type(db.byMarket) == "table" and db.byMarket or {}) do
      if type(set) == "table" and type(set.scan) == "table" then set.scan.under = nil end
    end
    return db
  end,
  -- 5: the restyled recipe panel is wider so material names fit beside the count columns.
  [4] = function(db)
    local a = type(db.settings) == "table" and db.settings.appearance
    if type(a) == "table" and a.panelWidth == 300 then a.panelWidth = 340 end
    return db
  end,
}

-- Prepares the SavedVariables table. Returns the db (a new table when db is nil or corrupt).
function Config.Load(db)
  if type(db) ~= "table" then db = {} end
  db.schema = tonumber(db.schema) or Config.SCHEMA
  while db.schema < Config.SCHEMA do
    local step = Config.MIGRATIONS[db.schema]
    if step then db = step(db) or db end
    db.schema = db.schema + 1
  end
  db.settings = type(db.settings) == "table" and db.settings or {}
  fill(db.settings, Config.DEFAULTS)
  db.lists = type(db.lists) == "table" and db.lists or {}
  db.vendor = type(db.vendor) == "table" and db.vendor or {}
  db.merchants = type(db.merchants) == "table" and db.merchants or {} -- faction -> merchant key -> merchant
  db.mail = type(db.mail) == "table" and db.mail or {}
  db.restock = type(db.restock) == "table" and db.restock or {}
  db.gold = type(db.gold) == "table" and db.gold or {}
  db.crates = type(db.crates) == "table" and db.crates or {}
  db.ledger = type(db.ledger) == "table" and db.ledger or {}
  db.ledger.entries = type(db.ledger.entries) == "table" and db.ledger.entries or {}
  db.ledger.seen = type(db.ledger.seen) == "table" and db.ledger.seen or {}
  db.ledger.failed = type(db.ledger.failed) == "table" and db.ledger.failed or {}
  db.ledger.expenses = type(db.ledger.expenses) == "table" and db.ledger.expenses or {}
  db.names = type(db.names) == "table" and db.names or {}
  db.unsellable = type(db.unsellable) == "table" and db.unsellable or {} -- item ID -> flag (Core/Unsellable.lua)
  db.crafts = type(db.crafts) == "table" and db.crafts or {}
  db.holdings = type(db.holdings) == "table" and db.holdings or {}
  db.versions = type(db.versions) == "table" and db.versions or {}
  db.suffixNames = type(db.suffixNames) == "table" and db.suffixNames or {} -- suffix ID -> "of the Eagle" (Versions.lua)
  db.watchlist = type(db.watchlist) == "table" and db.watchlist or {}
  db.watchHist = type(db.watchHist) == "table" and db.watchHist or {}
  db.watchAlerts = type(db.watchAlerts) == "table" and db.watchAlerts or {}   -- item ID -> true: price alert on (off by default)
  db.watchAlerted = type(db.watchAlerted) == "table" and db.watchAlerted or {} -- item ID -> { t, lo } of its last alert
  -- Short scan history of the items you care about, and your Hand posts (Core/Services/Demand.lua).
  db.demand = type(db.demand) == "table" and db.demand or {}
  db.demand.pts = type(db.demand.pts) == "table" and db.demand.pts or {}
  db.demand.views = type(db.demand.views) == "table" and db.demand.views or {}
  db.posts = type(db.posts) == "table" and db.posts or {}
  db.profs = type(db.profs) == "table" and db.profs or {}       -- character -> professions (Eye/Professions/Skills.lua)
  db.recipes = type(db.recipes) == "table" and db.recipes or {} -- recipes seen in profession windows
  db.trainers = type(db.trainers) == "table" and db.trainers or {} -- faction -> trainer key -> trainer
  return db
end

-- Resets one settings module (e.g. "profit") to defaults. Lists and other modules are untouched.
function Config.Reset(db, module)
  if Config.DEFAULTS[module] == nil then return false end
  db.settings[module] = copy(Config.DEFAULTS[module])
  return true
end

return Config
