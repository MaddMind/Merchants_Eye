-- Professions tab: every profession, your characters' skill in each, and per profession the full
-- recipe list with each recipe's colour at your skill, what a craft costs and makes at today's AH
-- prices, and how it is learned (trainer fee, vendors that sell the pattern, the pattern's AH price).
-- A sidebar picks the page: Overview (your professions, all professions, nearest trainers you have
-- visited) or one profession. Recipes come from Eye/Professions/RecipeBook.lua, skills from
-- Eye/Professions/Skills.lua, trainers from Eye/Professions/Trainers.lua.
-- Opened by /meye professions and the main window's Professions tab.
local _, ns = ...
local W = ns.Widgets
local On = ns.Modules.On("professions")
local PW = {}
ns.ProfessionsWindow = PW

local WIDTH, HEIGHT = 860, 520
local SIDE_W = 132
local DETAIL_W = 240
local frame
local page, group, filter, sel = "overview", "skillup", "", nil
local planning = false -- the profession page shows the skill-up plan instead of the recipe list
-- All first (Aj): every recipe, then the narrower lists.
local GROUPS = { { "all", "All" }, { "skillup", "Skill-up" }, { "known", "Known" }, { "unlearned", "Not learned" } }
PW.GROUPS = GROUPS

local PI = function() return ns.ProfessionInfo end
local money = W.Money
local function dim(s) return "|cff888888" .. s .. "|r" end
local function rgb(c, s) return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, s) end
local C = ns.RowFormat and ns.RowFormat.COLORS or { good = { 0.3, 0.9, 0.3 }, bad = { 1, 0.3, 0.3 }, warn = { 1, 0.7, 0.2 } }
-- Short money for the list's narrow columns: copper left out from 1g ("2g 24s").
local function short(c) return ns.Currency.Coins(c, { compact = 1 }) end
local function signed(c, brief) if not c then return dim("?") end; return rgb(c >= 0 and C.good or C.bad, (c >= 0 and "+" or "-") .. (brief and short or money)(math.abs(c))) end

local function me() return ns.LedgerRecorder and ns.LedgerRecorder.Who() or nil end
local function market() return ns.Faction.CurrentKey() end
local function faction() return ns.Faction.Current() or "Neutral" end
-- Characters whose holdings and skills count here: the ones on this market (all while unknown).
local function sameMarket(_, c)
  local m = market()
  return not m or type(c) ~= "table" or not c.market or c.market == m
end

local function myProf(prof) return ns.Skills.Get(ns.db.profs, me(), prof) end
PW.Mine = myProf

-- The pricing and learning context for the profession views.
local function context(prof)
  local now = time()
  local mine = myProf(prof)
  local owned = {}
  for _, it in ipairs(ns.Holdings.Items(ns.db.holdings, function(who, c) return ns.Faction.Of(who, c) == market() or not market() end)) do
    owned[it.id] = it.bags + it.bank + it.mail
  end
  return {
    skill = mine and mine.skill or nil,
    known = mine and mine.known or nil,
    colours = mine and mine.colours or nil,
    prices = ns.Market.RecipePrices(now),
    feeBps = ns.Profit.FeeBps(),
    trainers = ns.Trainers.Known(ns.db, faction()),
    merchants = ns.Merchants.Known(),
    patternPrice = function(id) return ns.Market.BuyPrice(ns.Market.Quote(id, now)) end,
    -- for the planner's "balanced" objective (ProfessionView.Resale)
    quote = function(id) return ns.Market.Quote(id, now) end,
    demand = ns.DemandRecorder and function(id, sale) return ns.DemandRecorder.For(id, sale, now) end or nil,
    deposit = function(id, qty)
      local dur = ns.hand and ns.hand.settings and ns.hand.settings.post and ns.hand.settings.post.duration or 3
      return (ns.Deposit.Quote(id, dur, qty))
    end,
    sellPrice = function(id) return ns.Unsellable.SellPrice(id) end,
    owned = function(id) return owned[id] end,
    where = ns.Merchants.Where(),
    hasSpell = function(id)
      local f = rawget(_G, "IsPlayerSpell") or rawget(_G, "IsSpellKnown")
      if type(f) ~= "function" then return false end
      local ok, yes = pcall(f, id)
      return ok and yes and true or false
    end,
  }
end

PW.Context = context

-- Map pins: the same opt-in pin as the Vendor Flips tab; nothing points the way unless clicked.
local function canPin() return ns.FlipsWindow and ns.FlipsWindow.CanPin and ns.FlipsWindow.CanPin() end
local function pin(place, who)
  if not (place and place.map and place.x and place.y and canPin()) then return false end
  local ok = pcall(function()
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(place.map) then error("no pins on this map") end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.map, place.x, place.y))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
  end)
  ns.Print(ok and ("map pin set at " .. (who or "there") .. (place.zone and (", " .. place.zone) or "")) or "the game would not put a pin on that map")
  return ok
end

-- Pieces ------------------------------------------------------------------------------------------

-- A gold section title with a thin line under it (the main window's W.Heading when it has one).
local function heading(parent, text)
  if W.Heading then return W.Heading(parent, text) end
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(20)
  f.text = W.Text(f, "GameFontNormal"); f.text:SetPoint("LEFT", 2, 0); f.text:SetText(text)
  f.line = f:CreateTexture(nil, "ARTWORK"); f.line:SetColorTexture(W.C("divider", 0.35))
  f.line:SetPoint("BOTTOMLEFT", 0, 0); f.line:SetPoint("BOTTOMRIGHT", 0, 0); f.line:SetHeight(1)
  function f:SetText(t) self.text:SetText(t) end
  return f
end

-- A tile: icon, title and a grey line under it; click does onClick.
local function card(parent, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  W.Skin(b, W.T.card, W.T.cardEdge)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetPoint("TOPLEFT", 3, -3); b.hl:SetPoint("BOTTOMRIGHT", -3, 3)
  b.hl:SetColorTexture(W.C("hover"))
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(h - 12, h - 12); b.icon:SetPoint("LEFT", 6, 0)
  b.title = W.Text(b, "GameFontNormal"); b.title:SetPoint("TOPLEFT", h, -6); b.title:SetPoint("RIGHT", b, "RIGHT", -6, 0)
  b.sub = W.Text(b, "GameFontHighlightSmall"); b.sub:SetPoint("TOPLEFT", h, -22); b.sub:SetPoint("RIGHT", b, "RIGHT", -6, 0)
  b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
  function b:Set(icon, title, sub)
    self.icon:SetTexture(icon); W.Fit(self.title, title); W.Fit(self.sub, sub or "")
  end
  return b
end

-- The sidebar: Overview, then each profession; the picked one is lit.
local function navButton(parent, i, key, label, icon)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(22)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -8 - (i - 1) * 24)
  b:SetPoint("RIGHT", parent, "RIGHT", -6, 0)
  b.sel = b:CreateTexture(nil, "BACKGROUND"); b.sel:SetAllPoints(); b.sel:SetColorTexture(W.C("pick")); b.sel:Hide()
  b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints(); b.hl:SetColorTexture(W.C("rowHover"))
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 3, 0); b.icon:SetTexture(icon)
  b.text = W.Text(b, "GameFontHighlightSmall"); b.text:SetPoint("LEFT", 26, 0); b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
  b.text:SetText(label)
  b.key = key
  b:SetScript("OnClick", function() PW.Page(key) end)
  return b
end

-- The Overview page --------------------------------------------------------------------------------

local CARD_W, CARD_H, PER_ROW = 160, 40, 4
local function drawOverview()
  local o = frame.overview
  local who = me()
  local mine = {}
  local c = who and ns.db.profs[who]
  for name, p in pairs(c and c.list or {}) do mine[#mine + 1] = { name = name, p = p } end
  table.sort(mine, function(a, b)
    local x, y = PI().Get(a.name), PI().Get(b.name)
    return (x and x.order or 99) < (y and y.order or 99)
  end)
  o.mineHead:SetText(who and ("Your professions: " .. ns.Skills.Name(who)) or "Your professions")
  for i, b in ipairs(o.mine) do
    local m = mine[i]
    if m then
      local info = PI().Get(m.name)
      local n, k = ns.ProfessionView.Count(ns.RecipeBook.Recipes(m.name), m.p.known)
      local sub = "Skill " .. (m.p.skill or "?") .. "/" .. (m.p.max or "?")
      if info and info.kind ~= "gather" and m.p.known then sub = sub .. "  |  " .. k .. " known" end
      b:Set(info and info.icon, m.name, sub); b.key = m.name; b:Show()
    else b:Hide() end
  end
  o.none:SetShown(#mine == 0)
  local rows = math.max(1, math.ceil(#mine / PER_ROW))
  o.allHead:ClearAllPoints()
  o.allHead:SetPoint("TOPLEFT", o, "TOPLEFT", 0, -(28 + rows * (CARD_H + 6) + 8))
  o.allHead:SetPoint("RIGHT", o, "RIGHT", 0, 0)
  for i, b in ipairs(o.all) do
    local info = PI().LIST[i]
    local n = #ns.RecipeBook.Recipes(info.name)
    local best = ns.Skills.Who(ns.db.profs, info.name, sameMarket)[1]
    local bits = {}
    if n > 0 then bits[#bits + 1] = n .. (n == 1 and " recipe" or " recipes") end
    if best then bits[#bits + 1] = ns.Skills.Name(best.who) .. " " .. (best.skill or "?") end
    if #bits == 0 then bits[1] = info.kind == "gather" and "Gathering" or "No recipes yet" end
    b:Set(info.icon, info.name, table.concat(bits, "  |  ")); b.key = info.name
  end
  -- Trainers you have visited, nearest first.
  local near = ns.Trainers.Nearest(ns.Trainers.Known(ns.db, faction()), nil, ns.Merchants.Where())
  for i, r in ipairs(o.trainers) do
    local t = near[i] and near[i].trainer
    if t then
      local info = PI().Get(t.prof)
      r.icon:SetTexture(info and info.icon)
      W.Fit(r.text, (t.prof or "?") .. "  " .. dim((t.name or "?") .. (t.zone and (", " .. t.zone) or "")))
      r.place = t; r:Show()
    else r:Hide() end
  end
  o.noTrainers:SetShown(#near == 0)
end

local function buildOverview(parent)
  local o = CreateFrame("Frame", nil, parent)
  o:SetAllPoints()
  o.mineHead = heading(o, "Your professions")
  o.mineHead:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 0); o.mineHead:SetPoint("RIGHT", o, "RIGHT", 0, 0)
  o.mine = {}
  for i = 1, 8 do
    local b = card(o, CARD_W, CARD_H, function(self) PW.Page(self.key) end)
    b:SetPoint("TOPLEFT", o, "TOPLEFT", ((i - 1) % PER_ROW) * (CARD_W + 6), -28 - math.floor((i - 1) / PER_ROW) * (CARD_H + 6))
    o.mine[i] = b
  end
  o.none = W.Text(o, "GameFontDisableSmall"); o.none:SetPoint("TOPLEFT", o, "TOPLEFT", 4, -40)
  o.none:SetText("No professions seen on this character yet: they are read at login.")
  o.allHead = heading(o, "All professions")
  o.all = {}
  for i = 1, #ns.ProfessionInfo.LIST do
    local b = card(o, CARD_W, CARD_H, function(self) PW.Page(self.key) end)
    b:SetPoint("TOPLEFT", o.allHead, "BOTTOMLEFT", ((i - 1) % PER_ROW) * (CARD_W + 6), -8 - math.floor((i - 1) / PER_ROW) * (CARD_H + 6))
    o.all[i] = b
  end
  o.trainHead = heading(o, "Nearest trainers you have visited")
  o.trainHead:SetPoint("TOPLEFT", o.allHead, "BOTTOMLEFT", 0, -(8 + 3 * (CARD_H + 6) + 6))
  o.trainHead:SetPoint("RIGHT", o, "RIGHT", 0, 0)
  o.trainers = {}
  local half = math.floor((PER_ROW * (CARD_W + 6) - 6) / 2)
  for i = 1, 6 do
    local r = CreateFrame("Button", nil, o)
    r:SetSize(half - 4, 18)
    r:SetPoint("TOPLEFT", o.trainHead, "BOTTOMLEFT", ((i - 1) % 2) * half, -6 - math.floor((i - 1) / 2) * 20)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(W.C("rowHover"))
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 2, 0)
    r.text = W.Text(r, "GameFontHighlightSmall"); r.text:SetPoint("LEFT", 22, 0); r.text:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    r:SetScript("OnClick", function(self) pin(self.place, self.place and self.place.name) end)
    r:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.place and self.place.name or "?")
      if canPin() and self.place and self.place.x then GameTooltip:AddLine("Click: put a map pin here", 1, 1, 1) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    o.trainers[i] = r
  end
  o.noTrainers = W.Text(o, "GameFontDisableSmall")
  o.noTrainers:SetPoint("TOPLEFT", o.trainHead, "BOTTOMLEFT", 4, -8)
  o.noTrainers:SetText("None yet: open a profession trainer's window and Eye notes what it teaches and for how much.")
  return o
end

-- A profession page -------------------------------------------------------------------------------

local function recipeName(row)
  local r = row.recipe
  local c = row.colour and ns.ProfessionInfo.COLOURS[row.colour]
  local name = r.name or (r.itemID and ns.Items.Label(r.itemID)) or ("Recipe " .. r.spellID)
  if c then return rgb(c, name) end
  return name
end

local COLUMNS = {
  { key = "name", label = "Recipe", width = 110, fit = true, text = recipeName, sort = function(row) return (row.recipe.name or ""):lower() end },
  { key = "learn", label = "Lvl", tip = "The skill the recipe needs. ~ marks a level not yet confirmed for WoW: Forever (taken from the original game).", width = 28, justify = "RIGHT",
    text = function(row) local r = row.recipe; return r.learnedAt and ((r.learnedAtEstimated and "~" or "") .. r.learnedAt) or dim("?") end,
    sort = function(row) return row.recipe.learnedAt or 1e9 end },
  { key = "cost", label = "Cost", tip = "One craft's materials at today's prices.", width = 52, justify = "RIGHT", text = function(row) return row.cost and short(row.cost) or dim("?") end,
    sort = function(row) return row.cost or 1e12 end },
  { key = "profit", label = "Profit", tip = "What one craft should sell for after the AH cut, less its materials. An estimate from today's prices; a spiked or thin price is held to its usual level.", width = 58, justify = "RIGHT", text = function(row) return row.profit and signed(row.profit, true) or dim("--") end,
    sort = function(row) return row.profit or -1e12 end },
  { key = "margin", label = "Margin", tip = "Profit as a share of the sale price (before the AH cut). Pick a recipe for how it adds up.", width = 42, justify = "RIGHT",
    text = function(row)
      if not row.margin then return dim("--") end
      return rgb(C[ns.RowFormat.Tone(row.roi)] or { 1, 1, 1 }, ns.Currency.Percent(row.margin))
    end, sort = function(row) return row.margin or -1e12 end },
  { key = "pace", label = "Sells", tip = "About how many of the result sell on the AH a day. A profit means little if it never sells.", width = 36, justify = "RIGHT",
    text = function(row) return row.perDay and ns.RowFormat.PerDay(row.perDay) or dim("--") end, sort = function(row) return row.perDay or -1 end },
  -- Opt-in (Settings > Profession window): how many are listed and how long they take to sell, so a
  -- small profit on something with weeks of stock up stands out. The tooltip's figures (Market.Quote).
  { key = "supply", label = "Listed", width = 56, justify = "RIGHT",
    show = function() return ns.db and ns.db.settings.profit.showSupply and true or false end,
    tip = "How many are on the AH now, then about how many days the market takes to buy them all at its recent sales pace (the tooltip's \"clears in\"). Many days of stock means yours waits in line. 60d+: two months or more; never: no recent sales. Turn it off in Settings > Profession window.",
    text = function(row)
      if not row.listed then return dim("--") end
      return rgb(C[ns.RowFormat.PaceTone({ perDay = row.perDay, quantity = row.listed })] or { 1, 1, 1 }, ns.RowFormat.Supply(row.perDay, row.listed))
    end,
    sort = function(row) return ns.RowFormat.Days(row.perDay, row.listed) or (row.perDay and 1e8 or 1e9) end },
  -- how many your materials make (Settings: bags, bank, or with alts)
  { key = "make", label = "Make", tip = "How many crafts the materials you have make (Settings: bags, bank, or with alts).", width = 36, justify = "RIGHT",
    text = function(row) return row.make and row.make > 0 and tostring(row.make) or dim(row.make and "0" or "-") end,
    sort = function(row) return row.make or -1 end },
}

-- The list's columns by key, for Eye's crafting window (Eye/Professions/CraftWindow.lua).
function PW.Column(key) for _, c in ipairs(COLUMNS) do if c.key == key then return c end end end
PW.RecipeName = recipeName
PW.Signed = signed

local function drawDetail()
  local d = frame.detail
  local row = sel
  for _, r in ipairs(d.rows) do r:Hide() end
  d.add:SetShown(row ~= nil and #(row and row.recipe.reagents or {}) > 0)
  d.pin:Hide()
  PW.DrawCraft()
  frame.prof.overview:SetShown(row == nil)
  if not row then
    d.icon:SetTexture(nil); d.name:SetText(""); d.colours:SetText(""); d.status:SetText("")
    -- nothing picked: what this list holds, what your materials make, and the best earners
    local rows, canMake, best = frame.prof.rows or {}, 0, {}
    for _, r in ipairs(rows) do
      if (r.make or 0) > 0 then canMake = canMake + 1 end
      if r.profit and r.profit > 0 then best[#best + 1] = r end
    end
    table.sort(best, function(a, b) return a.profit > b.profit end)
    local top = {}
    for i = 1, math.min(5, #best) do top[i] = { best[i].recipe.itemID and W.Icon(best[i].recipe.itemID) or nil, recipeName(best[i]), signed(best[i].profit) } end
    frame.prof.overview:Set({ title = page, cards = {
        { "Interface\\Icons\\INV_Misc_Note_06", #rows .. (#rows == 1 and " recipe" or " recipes"), "in this list" },
        { "Interface\\Icons\\INV_Fabric_Linen_01", canMake .. (canMake == 1 and " recipe" or " recipes"), "your materials make now" },
      }, topTitle = "Most profit a craft", top = top,
      hint = "Pick a recipe for its costs, colours and where to learn it." })
    return
  end
  local r = row.recipe
  d.icon:SetTexture(r.itemID and W.Icon(r.itemID) or PI().Get(r.prof) and PI().Get(r.prof).icon)
  W.Fit(d.name, recipeName(row))
  local th = ns.ProfessionView.Thresholds(r)
  W.Fit(d.colours, th and ("Skill colours: " .. th) or dim("Skill colours not known"))
  -- How the profit adds up first (sale, cut, materials = profit), then what it rests on, then the
  -- materials one by one, then how the recipe is learned. Each line has a hover tip.
  local lines = {}
  local _, mats = ns.ProfessionView.Materials(r, frame.ctx)
  local b = ns.ProfessionView.Breakdown(r, frame.ctx, row.cost)
  local per = (r.count or 1) > 1 and (" (" .. r.count .. ")") or ""
  if r.itemID then
    lines[#lines + 1] = { "Sells for" .. per, b.sale and money(b.sale) or dim("no price"),
      tip = "What the craft should sell for on the AH at today's price" .. (b.held and ", held to its usual level: today's looks like a " .. (b.held == "spike" and "spike" or "thin market") or "") .. ". An estimate." }
    if b.fee then lines[#lines + 1] = { "AH cut", "-" .. money(b.fee), tip = "The auction house's share of the sale (Settings > Profit math)." } end
  end
  lines[#lines + 1] = { "Materials", row.cost and ("-" .. money(row.cost)) or dim("?"), tip = "One craft's materials at today's prices: the cheaper of the AH and a vendor for each." }
  if row.profit then
    lines[#lines + 1] = { "Profit a craft", signed(row.profit), gold = true, tip = "Sale after the AH cut, less the materials. An estimate: prices can move before you sell." }
    lines[#lines + 1] = { "Margin / return", ns.Currency.Percent(row.margin) .. " / " .. ns.Currency.Percent(row.roi), quiet = true,
      tip = "Margin: profit as a share of the sale. Return: profit as a share of what the materials cost." }
  end
  if r.itemID then
    lines[#lines + 1] = { "Sells a day", b.perDay and ns.RowFormat.PerDay(b.perDay) or dim("unknown"), quiet = true,
      tip = "About how many of the result sell on the AH a day, from the AH's sales data." }
    local q = frame.ctx.quote and frame.ctx.quote(r.itemID)
    local cob = ns.Crafting.CraftOrBuy({ materialCost = row.cost, items = r.count or 1 }, q and ns.Market.BuyPrice(q))
    if cob then
      lines[#lines + 1] = { "Buying it instead", short(cob.buyTotal) .. dim(cob.cheaper == "buy" and " (cheaper)" or (" (saves " .. short(cob.saving) .. ")")), quiet = true,
        tip = "What the finished item costs on the AH. \"(saves ...)\": what crafting it saves; \"(cheaper)\": buying beats crafting." }
    end
  end
  for i, m in ipairs(mats) do
    local nm = ns.Items.Label(m.id) or m.name or ("Item " .. m.id)
    local have = m.have and m.have > 0 and dim(" (" .. m.have .. ")") or ""
    lines[#lines + 1] = { m.qty .. "x " .. nm .. have, m.unit and money(m.unit * m.qty) or dim("?"), gap = i == 1, item = m.id, need = m.qty,
      tip = "Needed for one craft" .. (m.have and m.have > 0 and (", " .. m.have .. " owned (with alts)") or "") .. (m.how == "median" and ". Priced at its median: no current listing." or ".") }
  end
  if #mats == 0 then lines[#lines + 1] = { dim("Materials not known"), "", gap = true } end
  local learnAt = #lines + 1
  local l = row.learn
  if l.kind == "known" then
    lines[#lines + 1] = { "Learned", "yes" }
  elseif l.kind == "start" then
    lines[#lines + 1] = { "Learned", "from the start" }
  elseif l.kind == "spec" then
    lines[#lines + 1] = { "Learned", dim("needs a specialization") }
  elseif l.kind == "trainer" then
    lines[#lines + 1] = { "Trainer fee", l.cost and money(l.cost) or dim("visit a trainer") }
    if l.trainer then lines[#lines + 1] = { "At", (l.trainer.name or "?") .. (l.trainer.zone and (", " .. l.trainer.zone) or "") } end
  else
    if l.vendors and l.vendors[1] then
      local v = l.vendors[1]
      lines[#lines + 1] = { "Pattern at " .. (v.merchant.name or "?"), money(v.price) }
      if v.merchant.zone then lines[#lines + 1] = { "In", v.merchant.zone } end
    end
    lines[#lines + 1] = { "Pattern on the AH", l.ah and money(l.ah) or dim("none seen") }
  end
  local others = {}
  for _, w in ipairs(ns.Skills.Who(ns.db.profs, r.prof, sameMarket)) do
    local p = ns.Skills.Get(ns.db.profs, w.who, r.prof)
    if w.who ~= me() and p and p.known and p.known[r.spellID] then others[#others + 1] = ns.Skills.Name(w.who) end
  end
  if #others > 0 then lines[#lines + 1] = { "Also known by", table.concat(others, ", ") } end
  if lines[learnAt] then lines[learnAt].gap = true end -- learning starts its own block
  local y = -50
  for i, x in ipairs(lines) do
    local vr = d.rows[i]
    if vr then
      if x.gap then y = y - 6 end
      vr:ClearAllPoints(); vr:SetPoint("TOPLEFT", frame.prof.detailBox, "TOPLEFT", 10, y); vr:SetPoint("RIGHT", frame.prof.detailBox, "RIGHT", -10, 0)
      y = y - 17
      vr:Set(x[1], x[2])
      local c = x.gold and W.GOLD or x.quiet and W.TAN or nil
      if c then vr.label:SetTextColor(c[1], c[2], c[3]) else vr.label:SetTextColor(1, 1, 1) end
      vr.tipTitle, vr.tip = x.tip and x[1] or nil, x.tip
      vr.make:Set(x.item, x.need) -- "Make N" for a material this profession crafts
      vr:Show()
    end
  end
  -- A map pin to where it is learned, when that place is known (opt-in, on click).
  local place = (l.kind == "trainer" and l.trainer) or (l.vendors and l.vendors[1] and l.vendors[1].merchant) or nil
  if place and place.map and place.x and canPin() then
    d.pin.place = place; d.pin:Show()
  end
  d.status:SetText("")
end

local function drawProfession()
  local p = frame.prof
  local info = PI().Get(page)
  local mine = myProf(page)
  frame.ctx = context(page)
  p.icon:SetTexture(info and info.icon)
  p.name:SetText(page)
  local recipes = ns.RecipeBook.Recipes(page)
  local n, k = ns.ProfessionView.Count(recipes, mine and mine.known)
  local bits = {}
  if mine then
    local rank = ns.ProfessionInfo.RankFor(mine.max)
    bits[#bits + 1] = "Skill " .. (mine.skill or "?") .. "/" .. (mine.max or "?") .. (rank and (" (" .. rank.name .. ")") or "")
  else
    bits[#bits + 1] = "Not learned on this character"
  end
  if n > 0 then bits[#bits + 1] = (mine and mine.known and (k .. " of ") or "") .. n .. " recipes" end
  local also = {}
  for _, w in ipairs(ns.Skills.Who(ns.db.profs, page, sameMarket)) do
    if w.who ~= me() then also[#also + 1] = ns.Skills.Name(w.who) .. " " .. (w.skill or "?") end
  end
  if #also > 0 then bits[#bits + 1] = "Also: " .. table.concat(also, ", ") end
  W.Fit(p.sub, table.concat(bits, "  |  "))

  p.mode:SetText(planning and "Recipe list" or "Skill-up plan")
  p.list:SetShown(not planning); p.detailBox:SetShown(not planning); p.search:SetShown(not planning); p.plan:SetShown(planning)
  if planning then PW.DrawCraft(); return ns.PlanView.Draw(page, frame.ctx, mine) end

  local rows = ns.ProfessionView.Rows(recipes, frame.ctx)
  local have = {} -- one count per material for this redraw
  for _, row in ipairs(rows) do row.make = ns.Crafting.CanMakeNow(row.recipe.reagents, nil, have) end
  local shown, counts, picked = {}, {}, nil
  local needle = filter:lower()
  for _, g in ipairs(GROUPS) do counts[g[1]] = 0 end
  for _, row in ipairs(rows) do
    for _, g in ipairs(GROUPS) do if ns.ProfessionView.InGroup(row, g[1], frame.ctx.skill) then counts[g[1]] = counts[g[1]] + 1 end end
    if ns.ProfessionView.InGroup(row, group, frame.ctx.skill)
      and (needle == "" or (row.recipe.name or ""):lower():find(needle, 1, true)) then shown[#shown + 1] = row end
    if sel and sel.recipe.spellID == row.recipe.spellID then picked = row end
  end
  sel = picked
  for _, g in ipairs(GROUPS) do p.groups:Label(g[1], g[2] .. " (" .. counts[g[1]] .. ")") end
  p.groups:Select(group)
  local empty
  if #rows == 0 then
    empty = ns.RecipeBook.HasData() and "No recipes for this profession"
      or "No recipes seen yet: open its window once"
  elseif group == "skillup" and not mine then
    empty = "Not learned on this character"
  elseif filter ~= "" then
    empty = "Nothing matches \"" .. filter .. "\""
  else
    empty = "None here"
  end
  p.list:SetEmpty(empty)
  p.list:SetRows(shown)
  p.rows = shown
  drawDetail()
  return shown
end

local function buildProfession(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  p.icon = p:CreateTexture(nil, "ARTWORK"); p.icon:SetSize(30, 30); p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.name = W.Text(p, "GameFontNormalLarge"); p.name:SetPoint("TOPLEFT", p, "TOPLEFT", 38, 0)
  p.search = W.Search(p, 130, "Search recipes", function(t) PW.SetFilter(t) end)
  p.search:SetPoint("TOPRIGHT", p, "TOPRIGHT", -4, -2)
  p.sub = W.Text(p, "GameFontHighlightSmall"); p.sub:SetPoint("TOPLEFT", p, "TOPLEFT", 38, -18); p.sub:SetPoint("RIGHT", p.search, "LEFT", -10, 0)

  p.list = W.Table(p, { columns = COLUMNS, sort = "learn",
    icon = function(row) return row.recipe.itemID and W.Icon(row.recipe.itemID) or nil end,
    item = function(row) return row.recipe.itemID end,
    onClick = function(row) PW.Select(row) end,
    selected = function(row) return sel ~= nil and sel.recipe.spellID == row.recipe.spellID end })
  p.list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -62)
  p.list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -(DETAIL_W + 8), 0)
  p.groups = W.BoxTabs(p.list, GROUPS, 50, function(k) PW.Group(k) end)

  p.mode = W.Button(p, "Skill-up plan", 100, function() PW.Plan(not planning) end)
  p.mode:SetPoint("RIGHT", p.search, "LEFT", -10, 0)
  -- while the game's profession window is open out of sight: bring it back
  p.reveal = W.Button(p, "Show game window", 120, function() ns.Craft.UseGameWindow(); PW.DrawCraft() end)
  p.reveal:SetPoint("RIGHT", p.mode, "LEFT", -8, 0)
  W.Tip(p.reveal, "Show game window", "The game's profession window is open behind Eye, out of sight, so Craft works. This shows it again.")
  p.reveal:Hide()
  p.sub:SetPoint("RIGHT", p.mode, "LEFT", -10, 0)
  p.plan = ns.PlanView.Build(p, 40, DETAIL_W, function() PW.Refresh() end)
  p.plan:Hide()

  local db = W.Box(p)
  p.detailBox = db
  db:SetPoint("TOPLEFT", p.list, "TOPRIGHT", 8, 0)
  db:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local d = { rows = {} }
  frame.detail = d
  d.icon = db:CreateTexture(nil, "ARTWORK"); d.icon:SetSize(30, 30); d.icon:SetPoint("TOPLEFT", 10, -10)
  d.name = W.Text(db, "GameFontNormal"); d.name:SetPoint("TOPLEFT", 46, -12); d.name:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  d.colours = W.Text(db, "GameFontHighlightSmall"); d.colours:SetPoint("TOPLEFT", 46, -28); d.colours:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  for i = 1, 20 do
    local r = W.Tip(W.ValueRow(db))
    ns.Craft.MakeOnRow(r)
    r:SetPoint("TOPLEFT", db, "TOPLEFT", 10, -50 - (i - 1) * 17); r:SetPoint("RIGHT", db, "RIGHT", -10, 0)
    r:Hide(); d.rows[i] = r
  end
  d.add = W.Button(db, "Add to list", 100, function() PW.AddToList() end)
  d.add:SetPoint("BOTTOMLEFT", db, "BOTTOMLEFT", 10, 10)
  d.pin = W.Button(db, "Map pin", 80, function(self) pin(self.place, self.place and self.place.name) end)
  d.pin:SetPoint("BOTTOMRIGHT", db, "BOTTOMRIGHT", -10, 10)
  p.overview = W.Overview(db, 40, 2, 5)
  -- Craft / Craft N (the profession's window open), or Open <profession> (Eye/Professions/Craft.lua)
  d.craft = ns.Craft.Bar(db, { from = "tab" })
  d.craft:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  d.status = W.Text(db, "GameFontHighlightSmall"); d.status:SetPoint("BOTTOMLEFT", db, "BOTTOMLEFT", 12, 66)
  d.status:SetPoint("RIGHT", db, "RIGHT", -10, 0)
  return p
end

-- The craft buttons under the detail: for the picked recipe, or only Open <profession> with none
-- picked. Hidden for a profession this character doesn't have.
function PW.DrawCraft()
  if not frame then return end
  local d, row = frame.detail, sel
  local bar = d.craft
  local hidden = ns.Craft.Concealed()
  frame.prof.reveal:SetShown(hidden)
  frame.prof.sub:SetPoint("RIGHT", hidden and frame.prof.reveal or frame.prof.mode, "LEFT", -10, 0)
  bar:ClearAllPoints()
  bar:SetPoint("BOTTOMLEFT", frame.prof.detailBox, "BOTTOMLEFT", 10, row and 38 or 10)
  bar:SetPoint("RIGHT", frame.prof.detailBox, "RIGHT", -10, 0)
  if page == "overview" or not myProf(page) or (row and row.learn and row.learn.kind == "spec") then bar:Hide(); return end
  local r = row and row.recipe
  bar:Set(page, r and r.spellID, r and r.reagents)
end

-- Puts the picked recipe's materials for one craft on the shopping list.
function PW.AddToList()
  local row = sel
  if not (row and frame) then return end
  local r = row.recipe
  frame.detail.status:SetText((ns.ListWindow.AddRecipe({ recipeID = r.spellID, outputID = r.itemID, crafts = 1, reagents = r.reagents })))
end

-- Window ------------------------------------------------------------------------------------------

function PW.Refresh()
  if not frame then return end
  for _, b in ipairs(frame.nav) do b.sel:SetShown(b.key == page) end
  local overview = page == "overview"
  frame.overview:SetShown(overview)
  frame.prof:SetShown(not overview)
  if overview then return drawOverview() end
  return drawProfession()
end

function PW.Page(key)
  key = key or "overview"
  if key ~= "overview" and not PI().Get(key) then key = "overview" end
  if key ~= page then sel, filter = nil, ""; if frame then frame.prof.search:SetText("") end end
  page = key
  -- Every profession opens on All (Aj): the narrower lists are one tab away.
  if key ~= "overview" then group = "all" end
  if frame then frame.prof.list.offset = 0; PW.Refresh() end
end
function PW.Current() return page end
-- Shows the skill-up plan (on = true) or the recipe list on the profession page.
function PW.Plan(on) planning = on and true or false; if frame then PW.Refresh() end end
function PW.Select(row)
  sel = row
  if frame then frame.prof.list:Draw(); drawDetail() end
  -- Eye as the crafting window: the recipe panel beside Eye follows the pick, and so does the
  -- game's hidden window
  if row and ns.DetailPanel and ns.DetailPanel.Docked and ns.DetailPanel.Docked() then
    ns.Craft.Show(row.recipe.spellID)
    ns.DetailPanel.Select(row.recipe.spellID)
  end
end
function PW.Group(k) group = k or "all"; if frame then frame.prof.list.offset = 0; PW.Refresh() end end
function PW.SetFilter(t) filter = t or ""; if frame and page ~= "overview" then frame.prof.list.offset = 0; PW.Refresh() end end

local function build()
  frame = W.Window("MerchantsEyeProfessions", { width = WIDTH, height = HEIGHT })
  frame.close = W.CloseButton(frame)
  frame.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
  frame.title = W.Text(frame, "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -W.PAD)
  frame.title:SetText("Professions")

  local side = W.Box(frame)
  side:SetPoint("TOPLEFT", frame, "TOPLEFT", W.PAD, -14)
  side:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD, 30)
  side:SetWidth(SIDE_W)
  frame.nav = { navButton(side, 1, "overview", "Overview", "Interface\\Icons\\INV_Misc_Book_09") }
  for i, p in ipairs(ns.ProfessionInfo.LIST) do frame.nav[#frame.nav + 1] = navButton(side, i + 1, p.name, p.name, p.icon) end

  local body = CreateFrame("Frame", nil, frame)
  body:SetPoint("TOPLEFT", side, "TOPRIGHT", 10, 0)
  body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -W.PAD, 30)
  frame.overview = buildOverview(body)
  frame.prof = buildProfession(body)

  frame.sub = W.Text(frame, "GameFontDisableSmall")
  frame.sub:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", W.PAD + 4, 10)
  frame.sub:SetPoint("RIGHT", frame, "RIGHT", -W.PAD, 0)
  frame:SetScript("OnShow", function() PW.Refresh(); ns.Craft.Moved() end)

end

local function footer()
  if not frame then return end
  local src = ns.RecipeBook.HasData() and "Recipes and skill colours from WoW: Forever's game data and your profession windows"
    or "Recipes from your profession windows"
  frame.sub:SetText(src .. ". Costs at today's AH prices.")
end

function PW.Show()
  if not frame then build() end
  footer()
  frame:Show()
  local ok, err = pcall(PW.Refresh)
  if not ok then ns.Diagnostics.Record("professions", err) end
end
function PW.Hide() if frame then frame:Hide() end end
function PW.IsShown() return frame ~= nil and frame:IsShown() end
function PW._detail() return frame and frame.detail end
function PW._prof() return frame and frame.prof end
function PW.IsVisible() return frame ~= nil and frame:IsVisible() end
function PW.Toggle() if PW.IsShown() then PW.Hide() else PW.Show() end end

-- The craft buttons follow the game's profession window and your bags.
local function craftChanged()
  if not (PW.IsVisible() and page ~= "overview") then return end
  if planning then pcall(PW.DrawCraft) else pcall(drawDetail) end -- the details' Make buttons too
end
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED" }) do On(e, craftChanged) end

return PW
