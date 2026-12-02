-- What a crafted item cost you, from the recipe that makes it: the ledger never sees a craft, so
-- an item you made and sold has no purchase of its own and its whole sale read as profit.
-- Pure core (CC.Resolver works on what it is handed); CC.ForGame wires in Eye's recipes and prices.
--
-- A material's unit cost is what you paid for it on average according to the ledger's own buys
-- (AH or vendor, all time, so materials bought last week still count). A material you never bought
-- is priced the way the recipe panel prices it (lowest listing, median, vendor, or crafting it).
-- Cost per item = sum of qty x unit cost / the recipe's average yield. When the item has no known
-- recipe, or any material has no price at all, there is no cost (nil) and nothing changes.
local _, ns = ...
local CC = {}
ns.LedgerCraftCost = CC

local function key(name) return name and name:lower() or nil end

-- Everything ever bought, by item ID and by lowercased name: { bought, spent, key }.
function CC.Paid(ledger)
  local byId, byName = {}, {}
  for _, e in ipairs(ledger and ledger.entries or {}) do
    if e.kind == "buy" and e.qty and e.qty > 0 then
      local k = key(e.name)
      local p = k and byName[k]
      if k and not p then p = { bought = 0, spent = 0, key = k }; byName[k] = p end
      if p then
        p.bought, p.spent = p.bought + e.qty, p.spent + e.total
        if e.id then byId[e.id] = p end
      end
    end
  end
  return byId, byName
end

-- deps: {
--   recipeFor(itemID) -> recipeID or nil   (recipes you know, by what they make)
--   model(recipeID)   -> { outputMin, outputMax, reagents = { {id, qty} }, unsupported } or nil
--   price(itemID)     -> unit copper, how ("listing" | "median" | "vendor" | "craft") or nil
--   idByName(name)    -> itemID or nil      (sale mails carry names only)
--   name(itemID)      -> name or nil
-- }
-- Returns craftCost(id, name) -> unitCost, detail  (both nil when unknown), memoised per item.
-- detail = { recipeID, outputQty, total, materials = { { id, name, qty, unit, how, bought, key } } }
-- where how is "paid" (bought, unit = your average) or the market's how; key is the ledger name
-- key of a paid material (Report uses it to take used materials out of unsold stock).
function CC.Resolver(ledger, deps)
  local byId, byName
  local memo = {}
  return function(id, name)
    id = id or (name and deps.idByName and deps.idByName(name)) or nil
    if not id then return nil end
    if memo[id] ~= nil then return memo[id] and memo[id][1] or nil, memo[id] and memo[id][2] or nil end
    memo[id] = false
    local rid = deps.recipeFor and deps.recipeFor(id)
    local model = rid and deps.model and deps.model(rid)
    if not (model and not model.unsupported and model.reagents and #model.reagents > 0) then return nil end
    if not byId then byId, byName = CC.Paid(ledger) end
    local lo = math.max(1, model.outputMin or 1)
    local outQty = (lo + math.max(lo, model.outputMax or lo)) / 2
    local total, mats = 0, {}
    for _, r in ipairs(model.reagents) do
      local rname = deps.name and deps.name(r.id) or nil
      local p = byId[r.id] or (rname and byName[key(rname)]) or nil
      local m = { id = r.id, name = rname, qty = r.qty }
      if p and p.bought > 0 then
        m.unit, m.how, m.bought, m.key = p.spent / p.bought, "paid", p.bought, p.key
      else
        if deps.price then m.unit, m.how = deps.price(r.id) end
      end
      if not m.unit then return nil end -- one material without any price: no honest cost
      total = total + m.unit * r.qty
      m.unit = math.floor(m.unit + 0.5)
      mats[#mats + 1] = m
    end
    local unit = math.floor(total / outQty + 0.5)
    local detail = { recipeID = rid, outputQty = outQty, total = math.floor(total + 0.5), materials = mats }
    memo[id] = { unit, detail }
    return unit, detail
  end
end

-- The resolver for the game: recipes Eye learned from your profession windows (saved in
-- MerchantsEyeDB.crafts, so it works with the window closed), prices as the recipe panel has them.
function CC.ForGame(ledger, now)
  if not (ns.Professions and ns.Market and ns.Crafting and ns.db) then return nil end
  now = now or (time and time()) or 0
  local prices
  return CC.Resolver(ledger, {
    recipeFor = ns.Professions.RecipeFor,
    model = function(rid)
      local ok, m = pcall(ns.Professions.Model, rid)
      return ok and m or nil
    end,
    price = function(id)
      prices = prices or ns.Market.CraftPrices(now, ns.db.settings.profit.saleBasis, ns.Vendor and ns.Vendor.Price)
      return ns.Crafting.ReagentPrice(prices, id)
    end,
    idByName = ns.Items and ns.Items.IdByName,
    name = ns.Items and ns.Items.Name,
  })
end

-- Plain words for where a material's price came from.
local HOW = { paid = "you paid, on average", listing = "market, lowest listing", median = "market, usual price",
  vendor = "vendor price", craft = "your cost to craft it" }
function CC.HowText(how) return HOW[how] or "market" end

return CC
