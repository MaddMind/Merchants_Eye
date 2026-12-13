-- Saved shopping lists. Pure: works on the table it is given (MerchantsEyeDB.lists).
--   lists[name] = {
--     groups = { { recipeID, outputID, crafts, reagents = { {id, qty per craft} },
--                  craft = { [reagentID] = true | false } } }, -- per recipe; craft = your choice
--                  to craft a material from its own materials (nil = whichever is cheaper)
--     items = { [itemID] = qty }, order = { itemID, ... },  -- loose items ("Other items")
--     updated = unix seconds }
-- A recipe group keeps its materials per craft, so changing its craft count rescales them.
local _, ns = ...
local Lists = {}
ns.Lists = Lists

Lists.DEFAULT = "Shopping"
Lists.MAX_QTY = 10000

function Lists.CleanName(name)
  name = tostring(name or ""):gsub("[|:,%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
  if #name > 40 then name = name:sub(1, 40):match("^(.-)%s*$") end
  return name ~= "" and name or Lists.DEFAULT
end

local function get(lists, name)
  name = Lists.CleanName(name)
  local l = lists[name]
  if type(l) ~= "table" then
    l = { items = {}, order = {} }
    lists[name] = l
  end
  l.items, l.order = l.items or {}, l.order or {}
  l.groups = l.groups or {}
  return l, name
end

Lists.MAX_CRAFTS = 10000

local function findGroup(l, recipeID)
  for i, g in ipairs(l.groups) do if g.recipeID == recipeID then return g, i end end
end

-- Adds crafts of a recipe: entry = { recipeID, outputID, crafts, reagents = { {id, qty} } }
-- (qty per craft). Crafts of a recipe already on the list add up; its materials are refreshed.
-- Returns the list name and the recipe's craft count now.
function Lists.AddRecipe(lists, name, entry, now)
  local l
  l, name = get(lists, name)
  local crafts = math.max(0, math.floor(entry.crafts or 1))
  if not entry.recipeID or crafts == 0 then return name, 0 end
  local reagents = {}
  for _, r in ipairs(entry.reagents or {}) do
    if r.id and (r.qty or 0) > 0 then reagents[#reagents + 1] = { id = r.id, qty = r.qty } end
  end
  local g = findGroup(l, entry.recipeID)
  if g then
    g.crafts = math.min(Lists.MAX_CRAFTS, g.crafts + crafts)
    g.reagents, g.outputID = reagents, entry.outputID or g.outputID
  else
    g = { recipeID = entry.recipeID, outputID = entry.outputID, crafts = math.min(Lists.MAX_CRAFTS, crafts), reagents = reagents }
    l.groups[#l.groups + 1] = g
  end
  l.updated = now
  return name, g.crafts
end

-- Sets a recipe's craft count (0 removes the recipe from the list).
function Lists.SetCrafts(lists, name, recipeID, crafts)
  local l = get(lists, name)
  local g, i = findGroup(l, recipeID)
  if not g then return end
  crafts = math.floor(tonumber(crafts) or 0)
  if crafts <= 0 then table.remove(l.groups, i) else g.crafts = math.min(Lists.MAX_CRAFTS, crafts) end
end

-- Chooses to craft (on = true) or buy (false) one of a recipe's materials; nil goes back to
-- whichever is cheaper.
function Lists.SetCraft(lists, name, recipeID, itemID, on)
  local g = findGroup(get(lists, name), recipeID)
  if not g then return end
  g.craft = g.craft or {}
  g.craft[itemID] = on
end

function Lists.Groups(lists, name)
  local l = lists[Lists.CleanName(name)]
  return l and l.groups or {}
end

-- What to buy, by group. owned: id -> count; skip: id -> true for vendor goods, which stay as rows
-- with vendor = true (bought at a vendor, so never in needs);
-- opts.missingOnly subtracts owned stock, handed out to the groups in list order so a stack
-- you own is counted once. Loose items are bought as listed.
-- Materials you can craft: opts.recipeOf(id) -> { outputQty, reagents = { {id, qty} } } or nil,
-- and opts.craftCheaper(id) -> true when crafting it costs less than buying it (the default when
-- the group has no choice saved). A crafted material's row has buy 0, make = how many to craft
-- (after what you own) and crafts = recipe runs; its own materials follow it as rows with
-- sub = true and parent = its id. A craftable row that is bought has craftable = true.
-- Returns groups { {recipeID, outputID, crafts, rows = { {id, need, owned, buy} }} } (loose items
-- last, recipeID nil) and needs { [id] = total to buy } across the list.
function Lists.Plan(lists, name, owned, skip, opts)
  owned, skip, opts = owned or {}, skip or {}, opts or {}
  local missingOnly = opts.missingOnly ~= false
  local left = {}
  local function take(id, need)
    if not missingOnly then return 0 end
    if left[id] == nil then left[id] = owned[id] or 0 end
    local t = math.min(left[id], need)
    left[id] = left[id] - t
    return t
  end
  local out, needs = {}, {}
  local function add(row)
    if row.buy > 0 then needs[row.id] = (needs[row.id] or 0) + row.buy end
  end
  for _, g in ipairs(Lists.Groups(lists, name)) do
    local grp = { recipeID = g.recipeID, outputID = g.outputID, crafts = g.crafts, rows = {} }
    for _, r in ipairs(g.reagents) do
      if skip[r.id] then
        -- A vendor good stays on the list so the recipe shows all its materials, but it is
        -- bought at a vendor: it is not in needs (nothing searches the AH for it).
        local need = r.qty * g.crafts
        local have = take(r.id, need)
        grp.rows[#grp.rows + 1] = { id = r.id, need = need, owned = have, buy = need - have, vendor = true }
      else
        local need = r.qty * g.crafts
        local have = take(r.id, need)
        local recipe = opts.recipeOf and opts.recipeOf(r.id)
        local choice = g.craft and g.craft[r.id]
        local crafting = recipe ~= nil and (choice == true or (choice == nil and opts.craftCheaper and opts.craftCheaper(r.id) or false))
        if crafting then
          local make = need - have
          local runs = math.ceil(make / math.max(1, recipe.outputQty or 1))
          grp.rows[#grp.rows + 1] = { id = r.id, need = need, owned = have, buy = 0, make = make, crafts = runs, craftable = true, crafting = true }
          for _, sr in ipairs(recipe.reagents or {}) do
            if (sr.qty or 0) > 0 then
              local sneed = sr.qty * runs
              local shave = take(sr.id, sneed)
              local row = { id = sr.id, need = sneed, owned = shave, buy = sneed - shave, sub = true, parent = r.id,
                vendor = skip[sr.id] or nil }
              grp.rows[#grp.rows + 1] = row
              if not row.vendor then add(row) end
            end
          end
        else
          local row = { id = r.id, need = need, owned = have, buy = need - have, craftable = recipe ~= nil }
          grp.rows[#grp.rows + 1] = row
          add(row)
        end
      end
    end
    out[#out + 1] = grp
  end
  local loose = Lists.Items(lists, name)
  if #loose > 0 then
    local grp = { rows = {} }
    for _, it in ipairs(loose) do
      local row = { id = it.id, need = it.qty, owned = 0, buy = it.qty, loose = true }
      grp.rows[#grp.rows + 1] = row
      add(row)
    end
    out[#out + 1] = grp
  end
  return out, needs
end

-- The total to buy as { {id, qty} } in first-seen order, for buying.
function Lists.Needs(groups, needs)
  local out, seen = {}, {}
  for _, g in ipairs(groups) do
    for _, r in ipairs(g.rows) do
      if needs[r.id] and not seen[r.id] then seen[r.id] = true; out[#out + 1] = { id = r.id, qty = needs[r.id] } end
    end
  end
  return out
end

-- Adds quantities to a list, merging items already on it. rows: { {id, buy} } (Shopping rows).
-- Returns the list name used and how many units were added.
function Lists.Add(lists, name, rows, now)
  local l
  l, name = get(lists, name)
  local added = 0
  for _, row in ipairs(rows) do
    local qty = row.buy or row.qty or 0
    if row.id and qty > 0 then
      if not l.items[row.id] then l.order[#l.order + 1] = row.id end
      l.items[row.id] = math.min(Lists.MAX_QTY, (l.items[row.id] or 0) + qty)
      added = added + qty
    end
  end
  l.updated = now
  return name, added
end

-- Sets one item's remaining quantity (0 removes it).
function Lists.Set(lists, name, itemID, qty)
  local l = get(lists, name)
  if qty <= 0 then
    l.items[itemID] = nil
    for i, id in ipairs(l.order) do if id == itemID then table.remove(l.order, i) break end end
  else
    if not l.items[itemID] then l.order[#l.order + 1] = itemID end
    l.items[itemID] = math.min(Lists.MAX_QTY, qty)
  end
end

-- Items in the order they were added: { {id, qty} }.
function Lists.Items(lists, name)
  local l = lists[Lists.CleanName(name)]
  local out = {}
  if not l then return out end
  for _, id in ipairs(l.order) do
    if l.items[id] then out[#out + 1] = { id = id, qty = l.items[id] } end
  end
  return out
end

-- Removes every item from a list (the list itself stays).
function Lists.Clear(lists, name)
  local l = get(lists, name)
  l.items, l.order, l.groups = {}, {}, {}
end

Lists.LIVE_TTL = 15 * 60 -- a live auction house walk counts as current for 15 minutes

-- Costs a list. items: Lists.Items(...). live[id] = { total, bought, need, sufficient, at } from
-- Depth.Walk over live auction listings; estimate(id) returns (unitPrice, "listing"|"median") or nil.
-- A live walk is used only while fresh and for the same quantity. Returns
--   rows  { {id, qty, cost, how = "live"|"listing"|"median"|nil, short = units not covered,
--           partial = true when the listings were not all loaded, so short may be unloaded} }
--   total (copper, rows with a cost), liveCount, unknown (rows without any price).
-- needOf (optional) maps id -> the whole list's quantity when one item is split across rows;
-- a live walk for that total is then shared out by quantity.
function Lists.Cost(items, live, estimate, now, needOf)
  local out, total, liveCount, unknown = {}, 0, 0, 0
  for _, it in ipairs(items) do
    local r = { id = it.id, qty = it.qty }
    local w = live and live[it.id]
    local whole = needOf and needOf[it.id] or it.qty
    if it.qty <= 0 then
      r.cost = 0
    elseif w and w.need == whole and whole > 0 and now - (w.at or 0) <= Lists.LIVE_TTL then
      r.cost, r.how = math.floor(w.total * it.qty / whole + 0.5), "live"
      if not w.sufficient then r.short, r.partial = whole - w.bought, w.partial end
      liveCount = liveCount + 1
    else
      local unit, how = estimate(it.id)
      if unit then r.cost, r.how = unit * it.qty, how end
    end
    if r.cost then total = total + r.cost else unknown = unknown + 1 end
    out[#out + 1] = r
  end
  return out, total, liveCount, unknown
end

-- Purchases waiting in the mailbox. mail[id] = { qty, bagBefore, at }: bought qty while the
-- bags held bagBefore. Stacking receipts keep the oldest bag count.
function Lists.AddReceipt(mail, id, qty, bagBefore, now)
  local r = mail[id]
  if r then r.qty = r.qty + qty else mail[id] = { qty = qty, bagBefore = bagBefore or 0, at = now } end
end

-- Units of a receipt not yet in the bags (bagNow: the bag and bank count now). A receipt whose
-- items have all arrived is removed. Items used meanwhile make this an overestimate until the
-- receipt is dropped (30 days, when the game returns unopened mail).
Lists.MAIL_DAYS = 30
function Lists.InMail(mail, id, bagNow, now)
  local r = mail[id]
  if not r then return 0 end
  local arrived = math.max(0, bagNow - r.bagBefore)
  local left = r.qty - arrived
  if left <= 0 or (now and r.at and now - r.at > Lists.MAIL_DAYS * 86400) then
    mail[id] = nil
    return 0
  end
  return left
end

return Lists
