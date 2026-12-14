-- Market data sources. Pure: no WoW globals; each source adapter supplies the WoW calls.
--
-- A source is a table registered with Sources.Register:
--   id          stable key saved in settings ("ahledger")
--   label       shown in settings ("AHledger")
--   credit      attribution line the source's terms require, or nil
--   caps        set of what it can supply: median, minBuyout, quantity, history, pace, age, disenchant
--   IsAvailable()          true when its addon is loaded and ready
--   GetQuote(itemID, now)  a Quote or nil (must never raise; Sources wraps it in pcall anyway)
--
-- A Quote is a plain table, every field optional except source:
--   source, median, minBuyout, quantity, median7d, median30d, low30d, high30d,
--   soldPerDay, updated (unix seconds), snapshot (bool), market, marketLabel
--
-- The user picks an order of sources. Lookup returns the first enabled, available source's
-- quote, so a missing price in AHledger can fall back to Auctionator, and so on. Fields are not
-- mixed across sources: one quote always comes from one source, so its age and market agree.
local _, ns = ...
local Sources = {}
ns.Sources = Sources

local registry, ids = {}, {}

function Sources.Register(source)
  assert(type(source) == "table" and type(source.id) == "string", "source needs an id")
  assert(type(source.GetQuote) == "function" and type(source.IsAvailable) == "function", "source needs GetQuote and IsAvailable")
  if not registry[source.id] then ids[#ids + 1] = source.id end
  registry[source.id] = source
end

function Sources.Get(id) return registry[id] end

-- Registered ids in registration order.
-- Settings order first, then any registered source the settings do not mention yet (so a newly
-- supported addon appears at the end instead of disappearing). Unknown ids are dropped.
function Sources.Ordered(order)
  local out, seen = {}, {}
  for _, id in ipairs(order or {}) do
    if registry[id] and not seen[id] then out[#out + 1] = id; seen[id] = true end
  end
  for _, id in ipairs(ids) do
    if not seen[id] then out[#out + 1] = id end
  end
  return out
end

local function safeCall(f, ...)
  local ok, a = pcall(f, ...)
  if ok then return a end
  return nil
end

function Sources.IsAvailable(id)
  local s = registry[id]
  return s ~= nil and safeCall(s.IsAvailable) == true
end

-- settings: { order = {ids}, disabled = { [id] = true } }
-- Returns quote, sourceId; or nil when no enabled source has the item.
function Sources.Lookup(itemID, settings, now)
  settings = settings or {}
  local disabled = settings.disabled or {}
  for _, id in ipairs(Sources.Ordered(settings.order)) do
    if not disabled[id] and Sources.IsAvailable(id) then
      local q = safeCall(registry[id].GetQuote, itemID, now)
      if type(q) == "table" then
        q.source = id
        return q, id
      end
    end
  end
  return nil
end

-- Credit lines for the sources that are enabled and available, in order.
function Sources.Credits(settings)
  local out, disabled = {}, (settings and settings.disabled) or {}
  for _, id in ipairs(Sources.Ordered(settings and settings.order)) do
    local s = registry[id]
    if s.credit and not disabled[id] and Sources.IsAvailable(id) then out[#out + 1] = s.credit end
  end
  return out
end

-- The credit lines as one line of text ("" when no source asks for one), for a window's header.
function Sources.CreditText(settings)
  return table.concat(Sources.Credits(settings), "  ")
end

-- Whether any enabled, available source can supply `cap` (e.g. "pace"). Without one, Eye works from
-- its own scans alone, and views that would need it (a sales-pace filter) must not hide everything.
function Sources.HasCap(cap, settings)
  local disabled = (settings and settings.disabled) or {}
  for _, id in ipairs(Sources.Ordered(settings and settings.order)) do
    local s = registry[id]
    if s and type(s.caps) == "table" and s.caps[cap] and not disabled[id] and Sources.IsAvailable(id) then return true end
  end
  return false
end

-- For tests.
function Sources._Reset() registry, ids = {}, {} end

return Sources
