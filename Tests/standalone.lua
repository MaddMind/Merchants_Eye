-- Merchant's Eye on its own: loads the whole addon (the embedded libraries' .xml files too) on the
-- UI test's mock WoW with no other addon present (no AHledger, OneForAll, TSM, Auctionator, aux,
-- ForeverDB), and checks that what needs data from elsewhere still works from Eye's own:
-- the Professions tab and skill-up planner from the embedded recipe data, prices from Eye's own
-- scan, vendor flips without a sales-pace source, and Eye's own full scan (asked once, stepping
-- aside for another addon's scan).
--
-- Run from the addon folder: lua5.1 Tests/standalone.lua
local src = io.open("Tests/ui/run.lua"):read("*a")
local cut = src:find("-- Load the addon in .toc order", 1, true)
assert(cut, "Tests/ui/run.lua: load marker not found")
local M = assert(loadstring(src:sub(1, cut - 1) .. "\nreturn M", "ui prelude"))()

local failed, checks = 0, 0
local function check(cond, msg)
  checks = checks + 1
  if not cond then failed = failed + 1; print("FAIL " .. msg) end
end

-- No other addon: the UI test's stand-ins for them go.
AHledgerAPI, OneForAll_API, TSM_API, Auctionator, aux_frame, ForeverDB = nil, nil, nil, nil, nil, nil
MerchantsHandAPI, MerchantsHandDB, MerchantsEyeAPI, LibStub = nil, nil, nil, nil
C_AddOns = { GetAddOnMetadata = function() return "standalone-test" end, IsAddOnLoaded = function() return false end,
  GetAddOnInfo = function(name) return name, nil, nil, false, "MISSING" end }
-- The WoW: Forever client (the recipe data loads only for its interface number).
function GetBuildInfo() return "1.60.1", "70938", "Dec 1 2026", 16001 end
function GetLocale() return "enUS" end
-- Full scans: counts Eye's requests; another addon's request is a plain call.
local asked = 0
C_AuctionHouse = { ReplicateItems = function() asked = asked + 1 end }
function IsPlayerSpell() return false end

local ns = {}
local function load(path)
  path = path:gsub("\\", "/")
  if path:match("%.xml$") then
    local dir = path:match("^(.*)/") or "."
    for f in io.open(path):read("*a"):gmatch('<Script%s+file="([^"]+)"') do load(dir .. "/" .. f) end
  elseif path:match("%.lua$") then
    assert(loadfile(path))("MerchantsEye", ns)
  end
end
for line in io.open("MerchantsEye.toc"):read("*a"):gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.[lx][um][al]$") then load(line) end
end
MerchantsEyeDB = nil
M.FireEvent("ADDON_LOADED", "MerchantsEye")
M.FireEvent("PLAYER_LOGIN")
M.Settle()

-- Price sources: none loaded; Eye says it works from its own scans.
for _, id in ipairs({ "ahledger", "auctionator", "auxforever" }) do check(not ns.Sources.IsAvailable(id), id .. " not loaded") end
check(not ns.Sources.HasCap("pace", ns.db.settings.sources), "no source gives a sales pace")
check(rawget(_G, "TSM_API") ~= nil and TSM_API._standIn, "TSM stand-in present (it answers others; Eye needs nothing from TSM)")

-- Recipes: Eye's embedded data, with skill colours, no OneForAll.
local RB = ns.RecipeBook
check(not RB.HasOneForAll(), "no OneForAll")
check(RB.HasData(), "Eye has recipe data of its own")
local alch = RB.Recipes("Alchemy")
check(#alch >= 150, "Alchemy recipes from Eye's data: " .. #alch)
local str = RB.Get(2329)
check(str and str.name == "Elixir of Minor Strength" and str.yellow == 55 and str.green == 75 and str.grey == 95 and str.learnedAt == 15,
  "Elixir of Minor Strength: name and colours from the data")
check(str and str.itemID == 2454 and #str.reagents == 3 and str.from == "data", "its item and materials")
-- Forever-new recipes have no learn level in the data: guessed from yellow (Discolored Healing
-- Potion turns yellow at 135; its trainer asks 110), never "from skill 1".
local disc = RB.Get(1244646)
check(disc and disc.learnedAt > 100 and disc.learnedAt <= 135 and disc.learnedAtEstimated, "Discolored Healing Potion learn level guessed: " .. tostring(disc and disc.learnedAt))
-- A Cooking recipe saved under Alchemy (read while the window switched) stays out of Alchemy.
local cook
for _, r in ipairs(RB.Recipes("Cooking")) do if r.from == "data" then cook = r; break end end
ns.db.recipes = ns.db.recipes or {}
ns.db.recipes[cook.spellID] = { p = "Alchemy", n = cook.name, r = {} }
RB.Invalidate()
local strays = 0
for _, r in ipairs(RB.Recipes("Alchemy")) do if r.spellID == cook.spellID then strays = strays + 1 end end
check(RB.DataProfession(cook.spellID) == "Cooking" and strays == 0, "a Cooking recipe saved as Alchemy is not listed in Alchemy")
ns.db.recipes[cook.spellID] = nil; RB.Invalidate()
local profs = {}
for _, p in ipairs(RB.Professions()) do profs[p] = true end
for _, p in ipairs({ "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Leatherworking", "Tailoring", "Cooking", "First Aid" }) do
  check(profs[p], p .. " has recipes")
end
local spec, hidden = 0, 0
for _, r in ipairs(RB.Recipes("Leatherworking")) do if r.spec then spec = spec + 1 end end
check(spec > 0, "specialization recipes are marked: " .. spec)
local lib = LibStub("LibProfessionDB-1.0")
for id in pairs(lib:GetHiddenRecipes() or {}) do if RB.Get(id) and RB.Get(id).from == "data" then hidden = hidden + 1 end end
check(hidden == 0, "recipes the game never made obtainable are left out")
local est = 0
for _, r in ipairs(alch) do if r.learnedAtEstimated then est = est + 1 end end
check(est > 0 and est < #alch, "learn levels taken from vanilla are marked as estimates: " .. est)

-- The game's own profession window wins for materials and yield.
ns.db.recipes = ns.db.recipes or {}
RB.Remember(ns.db.recipes, { spellID = 2329, prof = "Alchemy", name = "Elixir of Minor Strength", itemID = 2454, count = 2,
  reagents = { { id = 765, qty = 2 } } })
RB.Invalidate()
check(RB.Get(2329).count == 2 and #RB.Get(2329).reagents == 1 and RB.Get(2329).yellow == 55, "seen recipe: game's materials and yield, data's colours")
ns.db.recipes = {}; RB.Invalidate()

-- Eye's own scan prices every Alchemy material.
local items, now = {}, time()
for _, r in ipairs(alch) do for _, m in ipairs(r.reagents) do items[m.id] = { 50, 120, 125 } end end
ns.db.scan = { at = now - 600, rows = 100, items = items }
ns.Market.Invalidate()
local q = ns.Market.Quote(765, now)
check(q and q.source == "scan" and q.buyEach == 125, "a price from Eye's own scan alone")

-- The skill-up planner (Aj's brother's case: Alchemy 102 of 150, no other addon).
local me = ns.LedgerRecorder.Who()
ns.Skills.SetLines(ns.db.profs, me, { { name = "Alchemy", skill = 102, max = 150 } }, now, {})
ns.Skills.SetKnown(ns.db.profs, me, "Alchemy", 102, 150, { [2329] = true, [2330] = true, [2331] = true, [2332] = true, [2334] = true, [3170] = true }, now)
ns.MainWindow.Open("professions")
ns.ProfessionsWindow.Page("Alchemy")
ns.ProfessionsWindow.Plan(true)
local plan = ns.PlanView.Current()
check(plan and #plan.steps > 0, "a skill-up plan for Alchemy 102 to 150 without other addons")
check(plan and plan.reached > 102, "the plan gains skill: reached " .. tostring(plan and plan.reached))
for _, st in ipairs(plan and plan.steps or {}) do
  check(not st.recipe.spec, "the plan uses no specialization recipe it cannot learn: " .. tostring(st.recipe.name))
end
local frameText = {}
for _, o in ipairs(M.all) do
  if o.IsVisible and o:IsVisible() and o.GetText then
    local t = o:GetText()
    if type(t) == "string" and t ~= "" then frameText[#frameText + 1] = M.Plain(t) end
  end
end
local shown = table.concat(frameText, "\n")
for _, name in ipairs({ "OneForAll", "AHledger", "TSM", "Auctionator", "auxForever", "ForeverDB" }) do
  check(not shown:find(name, 1, true), "the Professions tab names no other addon (" .. name .. ")")
end
check(not shown:find("Skill colours are not known", 1, true), "no 'colours not known' message")

-- Vendor flips without any sales-pace source: a profitable flip is still listed, its pace unknown.
local flip = ns.VendorDeals.Evaluate({ vendor = 10, quote = { minBuyout = 5000 }, feeBps = 500, minPerDay = 1 })
check(flip and flip.deal, "a flip with unknown pace is listed when no source gives paces")

-- Bag appraisal: unknown pace allowed without a pace source (asked of the same check).
check(ns.Sources.HasCap("pace") == false, "bag appraisal sees no pace source")

-- Full scans: asked once, on the first AH visit; nothing scans until the player answers.
ns.db.scan.at = now - 5 * 3600
M.FireEvent("AUCTION_HOUSE_SHOW")
check(ns.ScanChoice.IsShown(), "first AH visit: Eye asks who runs the scans")
M.Advance(ns.AutoScan.WAIT + 1)
check(asked == 0, "no scan before the player answers")
ns.ScanChoice.Choose("eye")
check(not ns.ScanChoice.IsShown() and ns.db.settings.scan.mode == "eye", "answer kept: Eye scans")
M.Advance(ns.AutoScan.WAIT + 1)
check(asked == 1, "Eye's scan after the wait, the last scan being 5 h old: " .. asked)
check(ns.db.replicateAt == time(), "the request time is noted (the server's 15-minute rule)")
M.FireEvent("REPLICATE_ITEM_LIST_UPDATE") -- the scan arrived
local ok, why = ns.AutoScan.Now("button")
check(not ok and why:find("15 minutes", 1, true), "a second scan within 15 minutes is not asked: " .. tostring(why))
M.FireEvent("AUCTION_HOUSE_CLOSED")
-- Next visit, 20 minutes on: another addon scans as the AH opens, so Eye stays out of it.
ns.db.replicateAt = time() - 1200
ns.db.scan.at = time() - 5 * 3600
M.FireEvent("AUCTION_HOUSE_SHOW")
check(not ns.ScanChoice.IsShown(), "asked only once")
C_AuctionHouse.ReplicateItems() -- another addon's scan
local before = asked
M.Advance(ns.AutoScan.WAIT + 1)
check(asked == before, "another addon scanned this visit: Eye does not scan too")
M.FireEvent("AUCTION_HOUSE_CLOSED")
-- A recent scan: Eye does not scan either.
ns.db.replicateAt = time() - 1200
ns.db.scan.at = time() - 1200
before = asked
M.FireEvent("AUCTION_HOUSE_SHOW"); M.Advance(ns.AutoScan.WAIT + 1)
check(asked == before, "last scan 20 min old (under 2 h): no scan")
M.FireEvent("AUCTION_HOUSE_CLOSED")
-- "Another addon scans": Eye never scans by itself.
ns.AutoScan.SetMode("others")
ns.db.replicateAt, ns.db.scan.at = time() - 9 * 3600, time() - 9 * 3600
before = asked
M.FireEvent("AUCTION_HOUSE_SHOW"); M.Advance(ns.AutoScan.WAIT + 1)
check(asked == before, "answer 'another addon': Eye does not scan")
ok = ns.AutoScan.Now("button")
check(ok and asked == before + 1, "the Scan button still asks for one by hand")
M.FireEvent("AUCTION_HOUSE_CLOSED")

-- Rules, pure.
local AS = ns.AutoScan
check(AS.ShouldAuto({ auto = true, hours = 2, lastScan = nil, wait = 0, now = 0 }), "never scanned: scan")
check(not AS.ShouldAuto({ auto = true, hours = 2, lastScan = 0, wait = 0, now = 3600 }), "1 h old with 2 h setting: no scan")
check(not AS.ShouldAuto({ auto = true, hours = 2, lastScan = 0, wait = 60, now = 9000 }), "server would refuse: no scan")
check(not AS.ShouldAuto({ auto = true, hours = 2, lastScan = 0, wait = 0, now = 9000, others = true }), "another addon scanned: no scan")

-- Errors recorded while all of this ran.
local errs = ns.Diagnostics and ns.Diagnostics.Errors and ns.Diagnostics.Errors() or {}
check(#errs == 0, "no errors recorded: " .. tostring(errs[1]))

print(checks .. " checks, " .. failed .. " failed")
if failed > 0 then print("standalone test FAILED"); os.exit(1) end
print("standalone test passed")
