-- Runs the pure modules outside WoW: lua5.1 Tests/run.lua  (from the addon root)
local ns = {}
for _, f in ipairs({ "Core/Currency.lua", "Services/Pricing.lua" }) do assert(loadfile(f))("MerchantsHand", ns) end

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

-- Undercut by 1c, a day's sales
local s = P.Suggest({ tiers = tiers, have = 20, perDay = 5.4, cutBps = 500 })
eq(s.price, 499, "undercut lowest by 1c"); eq(s.basis, "undercut", "basis undercut")
eq(s.qty, 5, "about a day's sales"); eq(s.lowestQty, 3, "lowest quantity"); eq(s.cheaper, 0, "nothing cheaper")

-- Custom undercut
eq(P.Suggest({ tiers = tiers, have = 1, undercut = 100 }).price, 400, "undercut 1s")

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

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
