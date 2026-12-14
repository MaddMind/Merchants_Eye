-- Feeds the watchlist: each full scan Eye reads, and each auction house search of a watched item
-- (yours, Hand's or another addon's). Reads only.
local _, ns = ...
local On = ns.Modules.On("watch")
local WR = {}
ns.WatchRecorder = WR

local function list() return ns.db and ns.db.watchlist end
local function hist() return ns.db and ns.db.watchHist end
local function num(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return type(v) == "number" and v or nil
end
-- An opt-in price alert for a watched item (ns.db.watchAlerts[id] = true, the Alert box).
function WR.Check(id, lo, now)
  local on = ns.db and ns.db.watchAlerts
  if not (on and on[id] and lo) then return end
  ns.db.watchAlerted = ns.db.watchAlerted or {}
  local usual = ns.Watch.ShouldAlert(hist() and hist()[id], lo, now, ns.db.watchAlerted[id])
  if not usual then return end
  ns.db.watchAlerted[id] = { t = now, lo = lo }
  ns.Print(ns.Items.Label(id) .. " is " .. ns.Currency.Format(lo) .. " on the AH, usually about " .. ns.Currency.Format(usual)
    .. " (watchlist alert)")
end

local function changed() if ns.WatchWindow and ns.WatchWindow.IsShown() then pcall(ns.WatchWindow.Refresh) end end

-- A full scan: every watched item gets a point, 0 listed when the scan did not see it.
function WR.FromScan(items, now)
  local l, h = list(), hist()
  if not (l and h) then return end
  for id in pairs(l) do
    local it = items[id]
    ns.Watch.Record(h, id, now, it and it[1] or 0, it and it[2] or nil)
    WR.Check(id, it and it[2] or nil, now)
  end
  changed()
end

function WR.Commodity(id)
  local AH = C_AuctionHouse
  if not (id and ns.Watch.Has(list(), id) and AH and AH.GetNumCommoditySearchResults) then return end
  -- Only a complete look counts: a partly loaded list would look like a sell-off.
  if AH.HasFullCommoditySearchResults and not AH.HasFullCommoditySearchResults(id) then return end
  local qty, lo = 0, nil
  for i = 1, num(AH.GetNumCommoditySearchResults(id)) or 0 do
    local r = AH.GetCommoditySearchResultInfo(id, i)
    local q, p = r and num(r.quantity), r and num(r.unitPrice)
    if q then
      qty = qty + q
      local others = q - (num(r.numOwnerItems) or 0)
      if p and others > 0 and (not lo or p < lo) then lo = p end
    end
  end
  local now = time()
  ns.Watch.Record(hist(), id, now, qty, lo)
  WR.Check(id, lo, now)
  changed()
end

function WR.Item(key)
  local AH = C_AuctionHouse
  local id = key and num(key.itemID)
  if not (id and ns.Watch.Has(list(), id) and AH and AH.GetNumItemSearchResults) then return end
  if AH.HasFullItemSearchResults and not AH.HasFullItemSearchResults(key) then return end
  local qty, lo = 0, nil
  for i = 1, num(AH.GetNumItemSearchResults(key)) or 0 do
    local r = AH.GetItemSearchResultInfo(key, i)
    local q, p = r and (num(r.quantity) or 1), r and num(r.buyoutAmount)
    if q then
      qty = qty + q
      if p and not r.containsOwnerItem and (not lo or p < lo) then lo = p end
    end
  end
  local now = time()
  ns.Watch.Record(hist(), id, now, qty, lo)
  WR.Check(id, lo, now)
  changed()
end

local function safe(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and ns.Diagnostics then ns.Diagnostics.Record("watchlist", err) end
end

On("PLAYER_LOGIN", function()
  local VR = ns.VersionRecorder
  if VR then VR.listeners[#VR.listeners + 1] = WR.FromScan end
end)
On("COMMODITY_SEARCH_RESULTS_UPDATED", function(_, id) safe(WR.Commodity, id) end)
On("ITEM_SEARCH_RESULTS_UPDATED", function(_, key) safe(WR.Item, key) end)

return WR
