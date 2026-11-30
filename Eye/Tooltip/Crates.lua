-- Waylaid crates: "Use: Fill the crate with any bundle from the following list:" followed by
-- lines like "- 40 Silk Cloth". Any ONE bundle fills a crate. This works out what each bundle
-- costs you (what you still have to buy, at the AH price) and which is cheapest. Pure.
local _, ns = ...
local Crates = {}
ns.Crates = Crates

-- Bundles from a crate's tooltip lines (texts may hold several lines each). Returns an array of
-- { qty, name } in tooltip order, or nil when the item is not a crate.
function Crates.Parse(texts)
  local isCrate, out = false, {}
  for _, t in ipairs(texts or {}) do
    if type(t) == "string" then
      for line in (t .. "\n"):gmatch("(.-)\n") do
        if line:lower():find("fill the crate", 1, true) then isCrate = true end
        local qty, name = line:match("^%s*%-%s*(%d+)%s*x?%s+(.-)%s*$")
        if isCrate and qty and name ~= "" then out[#out + 1] = { qty = tonumber(qty), name = name } end
      end
    end
  end
  if not isCrate or #out == 0 then return nil end
  return out
end

-- Prices the bundles for `crates` crates. lookups: id(name) -> itemID or nil, price(id) -> unit
-- copper or nil, owned(id) -> count. Returns { options = { {qty, name, id, unit, need, owned,
-- buy, cost} }, cheapest = index or nil }. cost is what the missing part costs (0 when you
-- already have enough); nil when the item or its price is unknown.
function Crates.Price(bundles, lookups, crates)
  crates = math.max(1, crates or 1)
  local res = { options = {} }
  local best
  for i, b in ipairs(bundles or {}) do
    local id = lookups.id(b.name)
    local unit = id and lookups.price(id) or nil
    local owned = id and lookups.owned and lookups.owned(id) or 0
    local need = b.qty * crates
    local buy = math.max(0, need - owned)
    local o = { qty = b.qty, name = b.name, id = id, unit = unit, need = need, owned = owned, buy = buy }
    if buy == 0 and id then o.cost = 0 elseif unit then o.cost = unit * buy end
    res.options[i] = o
    if o.cost and (not best or o.cost < res.options[best].cost) then best = i end
  end
  res.cheapest = best
  return res
end

return Crates
