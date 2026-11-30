-- Notes what each random-stat version of an item is listed for, from what the auction house
-- already shows: browse results (one row per version, with its lowest price), item searches (every
-- listing of one version) and full scans (ReplicateItems, which AHledger, Hand and others run).
-- Reads only; it never searches or scans by itself. Your own auctions are left out.
local _, ns = ...
local VR = {}
ns.VersionRecorder = VR

local function store() return ns.db and ns.db.versions end
local function AH() return C_AuctionHouse end

-- A plain number, or nil for anything else, including values the game keeps secret.
local function num(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return type(v) == "number" and v or nil
end

local function suffixOf(key)
  local s = key and num(key.itemSuffix)
  if s and s ~= 0 then return s end
end

local function keyName(key)
  local a = AH()
  if not (a and a.GetItemKeyInfo) then return nil end
  local ok, info = pcall(a.GetItemKeyInfo, key)
  local n = ok and info and info.itemName
  return type(n) == "string" and not (issecretvalue and issecretvalue(n)) and n or nil
end

local function browse(results)
  local s, now = store(), time()
  if not s then return end
  for _, r in ipairs(results or {}) do
    local key = r.itemKey
    local id, suffix = key and num(key.itemID), suffixOf(key)
    local price = num(r.minPrice)
    -- A row whose only listing is yours says nothing about what others ask.
    local onlyMine = r.containsOwnerItem and num(r.totalQuantity) == 1
    if id and suffix and price and price > 0 and not onlyMine then
      ns.Versions.Record(s, id, suffix, price, now, keyName(key))
    end
  end
end

function VR.Browse()
  local a = AH()
  if not (a and a.GetBrowseResults) then return end
  local ok, results = pcall(a.GetBrowseResults)
  if ok then browse(results) end
end

function VR.ItemSearch(key)
  local a, s = AH(), store()
  local id = key and num(key.itemID)
  if not (a and s and id and a.GetNumItemSearchResults and a.GetItemSearchResultInfo) then return end
  local low = {} -- suffix -> { each, name }
  local n = num(a.GetNumItemSearchResults(key)) or 0
  for i = 1, n do
    local r = a.GetItemSearchResultInfo(key, i)
    if r and not r.containsOwnerItem then
      local link = type(r.itemLink) == "string" and not (issecretvalue and issecretvalue(r.itemLink)) and r.itemLink or nil
      local lid, lsuffix = ns.Versions.FromLink(link)
      local sfx = lsuffix or suffixOf(key)
      local each = num(r.buyoutAmount)
      if each and sfx and (not lid or lid == id) then
        each = each / math.max(1, num(r.quantity) or 1)
        local cur = low[sfx]
        if not cur or each < cur.each then low[sfx] = { each = each, name = link and link:match("%[(.-)%]") } end
      end
    end
  end
  local now = time()
  for sfx, v in pairs(low) do ns.Versions.Record(s, id, sfx, v.each, now, v.name or keyName(key)) end
end

-- A full scan can hold tens of thousands of auctions, so it is read a slice at a time.
VR.SLICE = 400
local scanGen = 0
function VR.Replicate()
  local a, s = AH(), store()
  if not (a and s and a.GetNumReplicateItems and a.GetReplicateItemInfo and a.GetReplicateItemLink) then return end
  scanGen = scanGen + 1
  local myGen, total, i = scanGen, num(a.GetNumReplicateItems()) or 0, 0
  local me = UnitName and UnitName("player")
  local low = {} -- "id:suffix" -> { id, suffix, each, name }
  local function step()
    if myGen ~= scanGen then return end
    local stop = math.min(total, i + VR.SLICE)
    while i < stop do
      local idx = i
      i = i + 1
      local ok, name, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, itemID = pcall(a.GetReplicateItemInfo, idx)
      buyout, count, itemID = ok and num(buyout), ok and num(count), ok and num(itemID)
      -- Random-stat gear never stacks; skipping stacks saves asking for most links.
      if buyout and buyout > 0 and count == 1 and itemID and owner ~= me then
        local lok, link = pcall(a.GetReplicateItemLink, idx)
        local id, suffix = ns.Versions.FromLink(lok and type(link) == "string" and link or nil)
        if id == itemID and suffix then
          local k = id .. ":" .. suffix
          local cur = low[k]
          if not cur or buyout < cur.each then
            low[k] = { id = id, suffix = suffix, each = buyout, name = type(name) == "string" and name or nil }
          end
        end
      end
    end
    if i < total then C_Timer.After(0, step); return end
    local now = time()
    for _, v in pairs(low) do ns.Versions.Record(s, v.id, v.suffix, v.each, now, v.name) end
    ns.Versions.Prune(s, now)
  end
  step()
end

local function safe(f, ...)
  local ok, err = pcall(f, ...)
  if not ok and ns.Diagnostics then ns.Diagnostics.Record("versions", err) end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function() safe(VR.Browse) end)
ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(_, added) safe(browse, added) end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(_, key) safe(VR.ItemSearch, key) end)
ns.On("REPLICATE_ITEM_LIST_UPDATE", function() safe(VR.Replicate) end)

return VR
