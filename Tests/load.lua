-- Loads every file in the .toc order against minimal WoW stubs and drives the main events, to
-- catch load-order and nil errors outside the game. It does not prove anything renders.
--   lua5.1 Tests/load.lua  (from the addon root)
local handler
local Stub = {}
local function newObject(kind)
  return setmetatable({ kind = kind, shown = true, text = "", enabled = true }, Stub)
end
Stub.__index = function(o, k)
  local m = rawget(Stub, k)
  if m then return m end
  if type(k) == "string" and k:match("^%u") then return function() end end -- any other widget method
  return nil
end
function Stub.SetScript(o, name, fn) local sc = rawget(o, "scripts") or {}; rawset(o, "scripts", sc); sc[name] = fn; if name == "OnEvent" then handler = fn end end
function Stub.CreateFontString() return newObject("FontString") end
function Stub.CreateTexture() return newObject("Texture") end
function Stub.SetText(o, t) o.text = t end
function Stub.GetText(o) return o.text end
function Stub.Show(o) o.shown = true end
function Stub.Hide(o) o.shown = false end
function Stub.IsShown(o) return o.shown end
function Stub.Enable(o) o.enabled = true end
function Stub.Disable(o) o.enabled = false end
function Stub.GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
function CreateFrame(kind, name) local f = newObject(kind); if name then _G[name] = f end; return f end

local now = 1000000
function time() return now end
function GetTime() return now end
function GetMoney() return 1000000 end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function runTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
UIParent = newObject("UIParent"); UISpecialFrames = {}; GameTooltip = newObject("GameTooltip")
AuctionHouseFrame = newObject("AuctionHouseFrame")
C_AddOns = { GetAddOnMetadata = function() return "test" end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) chat[#chat + 1] = m end }
SlashCmdList = {}
Enum = { AuctionHouseSortOrder = { Price = 0 }, ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 } }

-- Bags: 20 Linen Cloth (2589) in two stacks, a soulbound item, and a sword that is not a commodity.
local bag = {
  ["0:1"] = { itemID = 2589, stackCount = 12, hyperlink = "[Linen Cloth]" },
  ["0:2"] = { itemID = 2589, stackCount = 8 },
  ["0:3"] = { itemID = 777, stackCount = 1, isBound = true },
  ["1:1"] = { itemID = 1200, stackCount = 1 },
}
C_Container = {
  GetContainerNumSlots = function(b) return (b == 0 and 3) or (b == 1 and 1) or 0 end,
  GetContainerItemInfo = function(b, s) return bag[b .. ":" .. s] end,
}
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
C_Item = { GetItemInfo = function(id)
  if id == 2589 then return "Linen Cloth", "[Linen Cloth]", 1, 1, 1, "Trade Goods", "Cloth", 200, "", 132889, 13 end
  if id == 1200 then return "Sword", "[Sword]", 1, 1, 1, "Weapon", "Sword", 1, "", 1, 500 end
end }

-- The auction house: other sellers at 50c (x4) and 55c (x100); 3 of ours at 52c.
local sent, posted = {}, {}
local results = {
  [2589] = { { unitPrice = 50, quantity = 4, numOwnerItems = 0 }, { unitPrice = 52, quantity = 3, numOwnerItems = 3 },
             { unitPrice = 55, quantity = 100, numOwnerItems = 0 } },
}
C_AuctionHouse = {
  IsThrottledMessageSystemReady = function() return true end,
  MakeItemKey = function(id) return { itemID = id } end,
  SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
  GetNumCommoditySearchResults = function(id) return results[id] and #results[id] or 0 end,
  GetCommoditySearchResultInfo = function(id, i) return results[id][i] end,
  HasFullCommoditySearchResults = function() return true end,
  GetItemCommodityStatus = function(loc) local i = bag[loc.bag .. ":" .. loc.slot]; return i and i.itemID == 1200 and 1 or 2 end,
  IsSellItemValid = function() return true end,
  CalculateCommodityDeposit = function(_, d, q) return 3 * q * d end,
  PostCommodity = function(loc, d, q, p) posted[#posted + 1] = { loc = loc, duration = d, qty = q, price = p } end,
}

-- Merchant's Eye: Linen sells 6 a day, median 60c, you paid 40c.
MerchantsEyeAPI = { VERSION = 1,
  GetQuote = function(id) if id == 2589 then return { median = 60, minBuyout = 50, soldPerDay = 6 } end end,
  GetSoldPerDay = function(id) if id == 2589 then return 6 end end,
  GetCostBasis = function(id) if id == 2589 then return 40 end end,
  GetAuctionCutBps = function() return 500 end,
}

local ns = {}
local toc = io.open("MerchantsHand.toc"):read("*a")
for line in toc:gmatch("[^\r\n]+") do
  if not line:match("^##") and line:match("%.lua$") then
    assert(loadfile((line:gsub("\\", "/"))))("MerchantsHand", ns)
  end
end
local function fire(e, ...) handler(nil, e, ...) end
local ok = true
local function check(cond, msg) if not cond then ok = false; print("FAIL " .. msg) end end

fire("ADDON_LOADED", "MerchantsHand")
check(MerchantsHandDB and MerchantsHandDB.settings.post.undercut == 1, "settings loaded with defaults")
check(MerchantsHandAPI and MerchantsHandAPI.VERSION == 1, "MerchantsHandAPI published")

-- Opening the AH opens the window, listing the cloth only (bound item and sword left out)
fire("AUCTION_HOUSE_SHOW")
local f = _G.MerchantsHandPost
check(f and f.shown, "post window opens with the auction house")
local rows = ns.PostWindow.Refresh()
check(#rows == 1 and rows[1].id == 2589 and rows[1].count == 20, "one postable commodity, both stacks counted: " .. #rows)
check(rows[1].vendorSell == 13, "vendor price kept")

-- Pick it: a search goes out; results come back; suggestion fills in
ns.PostWindow.Select(rows[1])
check(sent[1] == 2589, "search sent for the picked item")
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local s, res = ns.PostWindow.SuggestFor(rows[1])
check(res.ownQty == 3 and res.ownLowest == 52, "own auctions kept apart")
check(res.tiers[1].unitPrice == 50 and res.tiers[1].quantity == 4, "cheapest other seller first")
check(s.price == 49 and s.basis == "undercut", "1c under the lowest other seller: " .. tostring(s.price))
check(s.qty == 3, "a day's sales (6) minus the 3 listed: " .. tostring(s.qty))
check(s.floor == 42, "floor from your 40c cost after the 5% cut: " .. tostring(s.floor))
check(f.price.text == "49c" and f.qty.text == "3", "price and quantity filled in: " .. f.price.text .. " / " .. f.qty.text)
check(f.post.enabled, "post enabled")
check(f.totals.text:find("deposit", 1, true), "totals show the deposit: " .. f.totals.text)

-- A typed price is kept across refreshes
f.price.scripts.OnTextChanged(f.price, true)
f.price.text = "2s"; f.price.scripts.OnTextChanged(f.price, true)
ns.PostWindow.Refresh()
check(f.price.text == "2s", "typed price survives a refresh")

-- Post
local okPost = ns.PostWindow.Post()
check(okPost and #posted == 1, "posted")
check(posted[1].qty == 3 and posted[1].price == 200 and posted[1].duration == 2, "post arguments")
check(posted[1].loc.bag == 0 and posted[1].loc.slot == 1, "posted from the item's bag slot")
local again, why = ns.PostWindow.Post()
check(not again and why:find("last post"), "one post at a time")
fire("AUCTION_HOUSE_AUCTION_CREATED", 1)
check(ns.PostWindow.Status():find("Posted 3", 1, true), "posted status: " .. ns.PostWindow.Status())
check(sent[#sent] == 2589, "re-searched after posting")

-- Unanswered post times out
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
ns.PostWindow.Post()
runTimers()
check(not ns.Poster.Busy() and ns.PostWindow.Status():find("No answer", 1, true), "unanswered post reported: " .. ns.PostWindow.Status())

-- The game warns about an unusual price: the second click confirms
fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local confirmed
C_AuctionHouse.ConfirmPostCommodity = function(loc, d, q, p) confirmed = { qty = q, price = p } end
local w1, w2 = ns.PostWindow.Post()
check(w1, "post before the warning: " .. tostring(w2))
fire("AUCTION_HOUSE_POST_WARNING")
check(f.post.text == "Confirm" and ns.Poster.Warned(), "warning turns Post into Confirm")
ns.PostWindow.Post()
check(confirmed and confirmed.price == 49 and confirmed.qty == 3, "Confirm sends the same post")
fire("AUCTION_HOUSE_AUCTION_CREATED", 2)
check(f.post.text == "Post" and not ns.Poster.Busy(), "back to Post after it went through")

-- Refusals
f.qty.text = "50"
local okBig, whyBig = ns.PostWindow.Post()
check(not okBig and whyBig:find("only have"), "cannot post more than you have")

-- Without Merchant's Eye: live listings only, pace unknown -> everything
local eye = MerchantsEyeAPI; MerchantsEyeAPI = nil
fire("AUCTION_HOUSE_SHOW"); fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local s2 = ns.PostWindow.SuggestFor(rows[1])
check(s2.price == 49 and s2.qty == 20 and s2.floor == 14, "works without Eye: " .. tostring(s2.qty) .. " " .. tostring(s2.floor))
MerchantsEyeAPI = { VERSION = 2 }
check(not ns.Eye.Available(), "unknown Eye API version ignored")
MerchantsEyeAPI = eye

-- Slash commands
SlashCmdList.MERCHANTSHAND("undercut 1s")
check(MerchantsHandDB.settings.post.undercut == 100, "undercut setting")
SlashCmdList.MERCHANTSHAND("duration 48")
check(MerchantsHandDB.settings.post.duration == 3, "duration setting")
SlashCmdList.MERCHANTSHAND("status")

-- Closing the AH closes the window and stops searches
fire("AUCTION_HOUSE_CLOSED")
check(not f.shown and not ns.Search.IsOpen(), "closes with the auction house")
check(ns.Search.Queue({ 2589 }) == 0, "no searches while closed")

check(#ns.Errors() == 0, "no errors: " .. tostring(ns.Errors()[1]))
for _, m in ipairs(chat) do print("  chat: " .. m) end
print(ok and "load test passed" or "load test FAILED")
os.exit(ok and 0 or 1)
