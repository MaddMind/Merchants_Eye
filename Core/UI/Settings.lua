-- The settings page: Options > AddOns > Merchant's Eye (the game's own settings window), also
-- opened with /meye or /meye settings. One scrolling canvas built from a declarative list, so
-- every slash-command switch has a control here. Changes apply at once.
local _, ns = ...
local W = ns.Widgets
local SP = {}
ns.SettingsPanel = SP

local ROW = 26
local KEYS = { "shift", "alt", "ctrl", "always", "never" }
local KEY_TEXT = { shift = "Shift", alt = "Alt", ctrl = "Ctrl", always = "Always", never = "Never" }
local MODE_TEXT = { percent = "Return %", money = "Profit (gold)", both = "Return % and profit", margin = "Margin %",
  pace = "Sales pace", dot = "Coloured dot", hidden = "Hidden" }
local LINE_TEXT = { market = "Lowest, median and listed", trend = "7-day trend", pace = "How fast it sells",
  vendor = "Vendor prices (sells for / pays)", ledger = "What you bought and sold it for", freshness = "How old the data is", owned = "What yours are worth (Shift)",
  history = "30-day range and medians (Shift / Alt)" }
local CAT_TEXT = { reagent = "Profession reagents", equipment = "Equipment", consumable = "Consumables", other = "Other items",
  crate = "Waylaid crates (cost to fill)" }

local function S() return ns.db.settings end

-- Everything that shows settings redraws.
local function applied()
  ns.Market.Invalidate()
  if ns.RecipeColumn then ns.RecipeColumn.Refresh(true) end
  if ns.DetailPanel then pcall(ns.DetailPanel.Refresh); pcall(ns.DetailPanel.Place) end
  if ns.MainWindow then ns.MainWindow.RefreshShown() end -- the open tab and the shopping list
  if ns.CraftWindow then pcall(ns.CraftWindow.Refresh) end -- Eye's crafting window
  if ns.VendorMarkers then pcall(ns.VendorMarkers.Update) end
end

local function entries()
  local e = {}
  local skipping = false -- inside the section of a switched-off module
  local function add(t) if not skipping then e[#e + 1] = t end end
  local function section(label, desc, module)
    skipping = module ~= nil and not ns.Modules.IsOn(module)
    add({ kind = "header", label = label, desc = desc })
  end
  local function check(label, tbl, key, tip)
    add({ kind = "check", label = label, tip = tip,
      get = function() return tbl()[key] and true or false end,
      set = function(v) tbl()[key] = v end })
  end
  local function cycle(label, values, text, tbl, key, tip)
    add({ kind = "cycle", label = label, values = values, text = text, tip = tip,
      get = function() return tbl()[key] end, set = function(v) tbl()[key] = v end })
  end
  -- A setting kept in copper, edited in silver.
  local function silver(label, tbl, key, tip)
    add({ kind = "number", label = label, unit = "silver", min = 0, max = 100000, tip = tip,
      get = function() return tbl()[key] / 100 end, set = function(v) tbl()[key] = math.floor(v * 100 + 0.5) end })
  end
  local function grid(label, keys, text, tbl)
    local items = {}
    for _, k in ipairs(keys) do
      items[#items + 1] = { label = text[k] or k, get = function() return tbl()[k] ~= false end, set = function(v) tbl()[k] = v end }
    end
    add({ kind = "grid", label = label, items = items })
  end
  local P = function() return S().profit end
  local SH = function() return S().shopping end
  local T = function() return S().tooltip end
  local TL = function() return S().tooltip.lines end
  local TC = function() return S().tooltip.categories end
  local A = function() return S().appearance end
  local CO = function() return S().compatibility end
  local V = function() return S().vendor end
  local LG = function() return S().ledger end
  local AP = function() return S().appraisal end
  local DS = function() return S().disenchant end
  local RS = function() return S().restock end

  section("Modules", "Switch off the parts you don't use: a switched-off part does nothing at all (no tooltip lines, markers, windows or recording). What they recorded is kept. Switching takes effect after a reload.")
  for _, def in ipairs(ns.Modules.LIST) do
    add({ kind = "check", label = def.label, tip = def.desc,
      get = function() return ns.Modules.Wanted(def.id) end,
      set = function(v) ns.Modules.Set(def.id, v); SP.Update() end })
  end
  -- Says whether a reload is waiting: lit with the button on when one is, greyed when not.
  add({ kind = "button", label = "Module changes apply after a reload", button = "Reload now",
    run = function() if ReloadUI then ReloadUI() end end,
    state = function()
      if ns.Modules.ReloadPending() then return "|cffffd100Reload to apply your module changes|r", true end
      return "|cff888888No module changes waiting|r", false
    end })

  section("Appearance", "How Merchant's Eye and Merchant's Hand windows look. A new theme shows after a reload.")
  local themeText = {}
  for k, t in pairs(W.THEMES) do themeText[k] = t.label end
  add({ kind = "cycle", label = "Theme", values = W.THEME_ORDER, text = themeText,
    tip = "Lantern Market: warm dark panels with gold edges. Night Slate (dark mode): flat charcoal with one amber accent",
    get = function() return A().theme or "lantern" end, set = function(v) A().theme = v; SP.Update() end })
  add({ kind = "button", label = "Theme changes apply after a reload", button = "Reload now",
    run = function() if ReloadUI then ReloadUI() end end,
    state = function()
      if (A().theme or "lantern") ~= W.theme then return "|cffffd100Reload to see the new theme|r", true end
      return "|cff888888Showing " .. W.T.label .. "|r", false
    end })

  section("Tooltips", "Item tooltips get an AH Price line under the game's Sell Price. Hold a key to see everything Merchant's Eye knows about the item.", "tooltip")
  check("Show the AH price in item tooltips", T, "enabled", "Turns all of Merchant's Eye's tooltip lines on or off")
  cycle("Show all the details while holding", KEYS, KEY_TEXT, T, "detailKey", "Lowest, median, listed, trend, sales pace, vendor prices and your trades")
  cycle("Add price history while holding", KEYS, KEY_TEXT, T, "historyKey", "The 30-day range and the 7 and 30-day medians")
  cycle("Details layout", { "table", "compact" }, { table = "Table (one fact a line)", compact = "Compact (fewer lines)" }, T, "layout")
  check("Remind me which key shows more", T, "hints", "A small \"Alt: history\" line in the details")
  if ns.Sources.IsAvailable("ahledger") then
    check("Stay hidden while AHledger shows its own prices", T, "hideWhenAHledgerTooltip", "So the same prices never show twice")
  end
  cycle("Disenchant value", { "best", "always", "off" }, { best = "Only when it pays most", always = "On all gear",
    off = "Off" }, T, "disenchant")
  cycle("Disenchanting without an enchanter", { "auto", "always" }, { auto = "Hide it", always = "Show it anyway" }, DS, "who",
    "Hide it: Bags and tooltips leave disenchanting out when none of your characters on this realm and faction has Enchanting. Show it anyway: for an enchanter alt Eye hasn't seen. Also /meye disenchant auto|always")
  grid("In the details, show", ns.TooltipLines.LINES, LINE_TEXT, TL)
  grid("Price these kinds of items", { "reagent", "equipment", "consumable", "other", "crate" }, CAT_TEXT, TC)

  section("Vendor flips", "At a merchant, items that sell on the auction house for more than the vendor asks get a small +profit marker.", "vendor")
  check("Mark profitable items in the merchant window", V, "markers", "A small +profit on items that sell on the AH, after its cut, for more than the merchant asks")
  check("Show the flip in merchant item tooltips", V, "tooltip", "Profit each, the AH price it is based on, and how many to list at a time")
  silver("Only mark flips that make at least", V, "minProfit", "Profit per item after the auction house cut")
  add({ kind = "number", label = "...and that sell at least", unit = "a day", min = 0, max = 100000,
    tip = "Skips items that would sit on the auction house", get = function() return V().minPerDay end, set = function(v) V().minPerDay = v end })

  section("Bag appraisal", "Sorts what you carry into keep, sell on the AH, sell to a vendor and no value. It never sells anything for you.", "bags")
  add({ kind = "button", label = "See where your bags are worth most", button = "Appraise bags", run = function() ns.AppraisalWindow.Show() end })
  silver("AH must beat the vendor by", AP, "minGain", "Per stack, after the auction house cut. Below that, the vendor is suggested")
  check("Keep what your shopping list needs", AP, "keepListItems", "Puts materials your list needs in Keep, so they are not counted as things to sell")
  check("Suggest disenchanting gear worth more as materials", AP, "disenchant", "Adds a Disenchant group, soulbound gear included")
  check("Count items with unknown sales pace as sellable", AP, "allowUnknownPace", "Off: items with no sales data go to the vendor")
  check("Show an \"Appraise bags\" button under merchants", AP, "merchantButton")

  section("Restock", "Vendor items you have flipped before. A merchant that sells one you are short of marks it \"buy N\".", "vendor")
  check("Mark items to restock at merchants", RS, "enabled", "\"buy N\" on items you flipped before and have fewer of than you keep on hand")
  add({ kind = "button", label = "Choose how many of each to keep", button = "Open restock", run = function() ns.RestockWindow.Show() end })

  section("Ledger", "Records what you buy and sell, at vendors and on the auction house, for the profit report.", "ledger")
  check("Record purchases and sales", LG, "record", "Vendor trades as they happen; auction house trades from their mail")
  check("Show what you paid and sold for in the details", LG, "tooltip", "Your average buying and selling price (after the AH cut) and your profit on the item, in its tooltip details")
  add({ kind = "button", label = "Profit report and history", button = "Open ledger", run = function() ns.LedgerWindow.Show() end })

  section("Shopping list", "The materials your listed recipes need. It opens beside the auction house when it has something on it.", "shopping")
  check("Open the list with the auction house", SH, "openWithAH", "Only when the list has something on it")
  check("Only list what I'm missing", SH, "missingOnly", "Subtracts what you own, and what is waiting in the mailbox")
  check("Count the bank as owned", SH, "includeBank", "Materials in your bank count as ones you have, so they are not bought again")
  check("Recipe panel: leave out vendor goods", SH, "excludeVendor",
    "Things a vendor sells, like thread and vials, in the recipe panel's materials. The shopping list always shows them, marked vendor, and never buys them on the auction house")
  add({ kind = "button", label = "Shopping list window", button = "Dock beside AH", run = function() ns.ListWindow.ResetPosition() end })

  section("Profession window", "The profit column in the recipe list, and the panel beside the selected recipe.", "crafting")
  cycle("Column shows", ns.RowFormat.MODES, MODE_TEXT, P, "listMode")
  check("Also show sales pace", P, "showPace", "Units the market sells a day, beside the column")
  check("Show listed and days to sell", P, "showSupply",
    "A Listed column in Eye's crafting window and the Professions tab: how many are on the AH, then about how many days they take to sell (\"120 \194\183 3d\"). The same figures as the tooltip details")
  cycle("Can make counts materials in", ns.Crafting.MAKE_FROM,
    { bags = "Bags only", bank = "Bags and bank", alts = "Bags, bank and alts" }, P, "canMakeFrom",
    "For the Professions tab's Make column and the recipe panel's \"You can craft now\". Alts: your other characters on this realm and faction, as last seen")
  check("Compact numbers (more room for recipe names)", P, "compactList", "Profit as +2.7s instead of +2s 70c")
  add({ kind = "number", label = "Move the recipe panel out by", unit = "px", min = -200, max = 400,
    tip = "Extra space between the profession window and our panel", get = function() return A().panelOffset end, set = function(v) A().panelOffset = math.floor(v) end })

  section("Skill-up planner", "The plan on a profession's page: the way to a skill, at today's prices.", "professions")
  add({ kind = "number", label = "Working Overtime rank (Legacy perk)", unit = "of 5", min = 0, max = ns.ProfessionInfo.OVERTIME_RANKS,
    tip = "Each rank adds 4% to the chance of a skill-up from yellow and green recipes, so fewer crafts are planned. Set the rank your account has (0 when you don't have it)",
    get = function() return S().planner.overtime end, set = function(v) S().planner.overtime = math.floor(v) end })
  local PLN = function() return S().planner end
  check("Skill-up plan beside the profession window", PLN, "panel",
    "A Skill-up plan tab on the recipe panel: the plan's steps while you craft, with Craft buttons. Off: the panel shows recipe details only")
  check("Open professions from Eye out of sight", PLN, "hideGameWindow",
    "Open <profession> in Eye's Professions tab opens Eye's crafting window, with the game's window hidden behind it (crafting needs it open)")
  add({ kind = "cycle", label = "Crafting window", values = { "eye", "game" },
    text = { eye = "Merchant's Eye", game = "The game's own" },
    tip = "Merchant's Eye: opening a profession any way (spellbook, action bar) shows Eye's crafting window, with profit, the skill-up plan and Craft buttons; the game's window stays open behind it, out of sight. \"Game window\" on it brings that back, and closing it closes the profession",
    get = function() return PLN().craftWindow or "game" end, set = function(v) PLN().craftWindow = v end })

  section("Profit math", "How profit is worked out everywhere: recipes, flips and bag appraisal.")
  cycle("Count sales at", { "minBuyout", "median" }, { minBuyout = "Lowest listing", median = "Market median" }, P, "saleBasis",
    "What a crafted item's sale is counted at: the lowest listing (what you would have to match) or the market median (steadier, but you may not get it)")
  add({ kind = "number", label = "Auction house cut", unit = "%", min = 0, max = 50,
    tip = "The share the auction house keeps from each sale. Every figure marked \"after the AH cut\" takes it off",
    get = function() return P().feeBps / 100 end, set = function(v) P().feeBps = math.floor(v * 100 + 0.5) end })
  check("Price materials you can craft at their own cost", P, "craftIntermediates",
    "When a recipe you know makes a material more cheaply than buying it (open the profession once so it is known)")

  section("Auction house scans", "Eye reads every full auction house scan, whichever addon runs it.")
  add({ kind = "cycle", label = "Who runs the scans", values = { "eye", "others" },
    text = { eye = "Merchant's Eye", others = "Another addon" },
    get = function() return (S().scan or {}).mode or "others" end, set = function(v) ns.AutoScan.SetMode(v) end,
    tip = "Another addon: Eye only reads its scans. Merchant's Eye: Eye waits a few seconds after the auction house opens and scans only if no other addon has, at most one every 15 minutes (the server's limit). /meye scan or the Scan button in Merchant's Hand asks for one by hand" })
  add({ kind = "number", label = "Scan when the last one is older than", unit = "h", min = 1, max = 48,
    tip = "Only with Merchant's Eye running the scans",
    get = function() local s = S().scan or {}; return s.hours or 2 end,
    set = function(v) local s = S(); s.scan = s.scan or {}; s.scan.hours = math.max(1, math.floor(v + 0.5)) end })

  section("Price sources", "Eye prices items from the auction house scans it reads. Price addons you have are listed here: the first with a price adds medians and sales history.")
  add({ kind = "sources" })

  section("Window and other addons")
  add({ kind = "check", label = "Minimap button", get = function() return ns.MainWindow.MinimapShown() end,
    set = function(v) ns.MainWindow.SetMinimapShown(v) end })
  add({ kind = "button", label = "Main window", button = "Reset position", run = function() ns.MainWindow.ResetPosition() end })
  if ns.Sources.IsAvailable("ahledger") then
    check("Ask AHledger to run as a scanner only (asks once)", CO, "askScannerOnly", "AHledger keeps collecting prices and hides its own displays. AHledger asks you this once")
  end
  check("Answer TSM price requests with Eye's prices while TSM is off", CO, "oneForAllPrices",
    "Some addons only read prices from TSM. While TSM is not installed or is off, Eye answers those requests with prices from your last full auction house scan. Never active while TSM is on. Takes effect after /reload")
  return e
end

-- Rows ----------------------------------------------------------------------------------------
local CONTROL_X = 300 -- where buttons and boxes line up, right of the labels

local function tip(frame, text)
  if not (text and frame and frame.SetScript) then return end
  frame:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(text, 1, 1, 1, 1, true); GameTooltip:Show() end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function newRow(parent, item)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(ROW)
  r.item = item
  if item.kind == "header" then
    -- A section: title, a line under it, and what the section is for in plain words.
    r.text = W.Text(r, "GameFontNormalLarge"); r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -14); r.text:SetText(item.label)
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetColorTexture(W.C("rule", 0.4)); r.rule:SetHeight(1)
    r.rule:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -4); r.rule:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    local h = 14 + 18 + 8
    if item.desc then
      r.desc = W.Text(r, "GameFontHighlightSmall")
      if r.desc.SetWordWrap then r.desc:SetWordWrap(true) end
      r.desc:SetTextColor(0.75, 0.75, 0.75)
      r.desc:SetPoint("TOPLEFT", r.rule, "BOTTOMLEFT", 0, -5); r.desc:SetPoint("RIGHT", r, "RIGHT", -8, 0)
      r.desc:SetText(item.desc)
      h = h + 30
    end
    r:SetHeight(h)
    r.Update = function() end
  elseif item.kind == "grid" then
    -- A group of switches in two columns, under a small label.
    r.text = W.Text(r, "GameFontNormal"); r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -6); r.text:SetText(item.label)
    r.checks = {}
    for i, it in ipairs(item.items) do
      local c = W.Check(r, it.label, function(self) it.set(self:GetChecked() and true or false); applied() end)
      local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
      c:SetPoint("TOPLEFT", r, "TOPLEFT", 16 + col * 260, -24 - line * 22)
      c.it = it
      r.checks[i] = c
    end
    r:SetHeight(30 + math.ceil(#item.items / 2) * 22)
    r.Update = function() for _, c in ipairs(r.checks) do c:SetChecked(c.it.get()) end end
  elseif item.kind == "check" then
    r.check = W.Check(r, item.label, function(self) item.set(self:GetChecked() and true or false); applied() end)
    r.check:SetPoint("LEFT", r, "LEFT", 4, 0)
    if r.check.label.SetFontObject then r.check.label:SetFontObject("GameFontHighlight") end
    tip(r.check, item.tip)
    r.Update = function() r.check:SetChecked(item.get()) end
  elseif item.kind == "cycle" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", r, "LEFT", 8, 0); r.label:SetText(item.label)
    r.button = W.Button(r, "", 180, function(_, mouse)
      local cur, n = item.get(), #item.values
      local i = 1
      for k, v in ipairs(item.values) do if v == cur then i = k end end
      i = (mouse == "RightButton") and ((i - 2) % n + 1) or (i % n + 1)
      item.set(item.values[i]); applied(); r.Update()
    end)
    if r.button.RegisterForClicks then r.button:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    r.button:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
    tip(r.button, item.tip)
    -- as wide as its longest choice, so no choice is ever cut
    local fs = r.button.GetFontString and r.button:GetFontString()
    if fs and fs.GetStringWidth then
      local widest = 0
      for _, v in ipairs(item.values) do fs:SetText(item.text[v] or tostring(v)); widest = math.max(widest, fs:GetStringWidth() or 0) end
      r.button:SetWidth(math.max(180, math.ceil(widest) + 28))
    end
    r.Update = function() local v = item.get(); r.button:SetText(item.text[v] or tostring(v)) end
  elseif item.kind == "number" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", r, "LEFT", 8, 0); r.label:SetText(item.label)
    r.edit = W.Edit(r)
    r.edit:SetSize(60, 20); r.edit:SetAutoFocus(false); r.edit:SetJustifyH("CENTER")
    r.edit:SetPoint("LEFT", r, "LEFT", CONTROL_X + 6, 0)
    tip(r.edit, item.tip)
    if item.unit then
      r.unit = W.Text(r, "GameFontHighlight"); r.unit:SetPoint("LEFT", r.edit, "RIGHT", 6, 0); r.unit:SetText(item.unit)
    end
    local function commit(self)
      local v = tonumber(self:GetText())
      if v then item.set(math.max(item.min, math.min(item.max, v))); applied() end
      r.Update()
    end
    r.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    r.edit:SetScript("OnEditFocusLost", commit)
    r.edit:SetScript("OnEscapePressed", function(self) r.Update(); self:ClearFocus() end)
    r.Update = function() if not r.edit:HasFocus() then r.edit:SetText(tostring(item.get())) end end
  elseif item.kind == "button" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", r, "LEFT", 8, 0); r.label:SetText(item.label)
    r.button = W.Button(r, item.button, 180, function() item.run() end)
    r.button:SetPoint("LEFT", r, "LEFT", CONTROL_X, 0)
    tip(r.button, item.tip)
    r.Update = function()
      if not item.state then return end
      local label, enabled = item.state()
      r.label:SetText(label)
      r.button:SetEnabled(enabled and true or false)
    end
  elseif item.kind == "sources" then
    -- One line per source: on/off, available or not, and up/down to change the order.
    r.lines = {}
    r.Update = function()
      local s = S().sources
      s.order = ns.Sources.Ordered(s.order)
      -- Only the price addons that are loaded are listed; the order of the rest is kept.
      local order, at = {}, {}
      for j, id in ipairs(s.order) do
        if ns.Sources.IsAvailable(id) then order[#order + 1] = id; at[#order] = j end
      end
      local function swap(a, b) local o = s.order; o[at[a]], o[at[b]] = o[at[b]], o[at[a]] end
      if not r.none then
        r.none = W.Text(r, "GameFontDisableSmall"); r.none:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -6)
        r.none:SetText("None loaded: Eye uses its own scans.")
      end
      r.none:SetShown(#order == 0)
      r:SetHeight(math.max(1, #order) * ROW)
      r.stackHeight = math.max(1, #order) * ROW
      for _, l in ipairs(r.lines) do l:Hide() end
      for i, id in ipairs(order) do
        local l = r.lines[i]
        if not l then
          l = CreateFrame("Frame", nil, r); l:SetHeight(ROW)
          l.check = W.Check(l, "", function(self) s.disabled[l.id] = not self:GetChecked() or nil; applied(); r.Update() end)
          l.check:SetPoint("LEFT", l, "LEFT", 4, 0)
          l.up = W.Button(l, "Up", 50, function() local j = l.index
            if j > 1 then l.swap(j, j - 1); applied(); r.Update() end end)
          l.down = W.Button(l, "Down", 56, function() local j = l.index
            if j < l.count then l.swap(j, j + 1); applied(); r.Update() end end)
          l.up:SetPoint("LEFT", l, "LEFT", CONTROL_X, 0); l.down:SetPoint("LEFT", l.up, "RIGHT", 4, 0)
          r.lines[i] = l
        end
        l.id, l.index, l.count, l.swap = id, i, #order, swap
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -(i - 1) * ROW)
        l:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -(i - 1) * ROW)
        local src = ns.Sources.Get(id)
        l.check.label:SetText(i .. ". " .. (src and src.label or id))
        l.check:SetChecked(not s.disabled[id])
        l.up:SetEnabled(i > 1); l.down:SetEnabled(i < #order)
        l:Show()
      end
    end
  end
  return r
end

-- Panel -----------------------------------------------------------------------------------------
local panel, content, rows
local function build()
  if panel then return end
  panel = CreateFrame("Frame", "MerchantsEyeSettings", UIParent)
  panel.name = ns.title
  panel:Hide()
  local title = W.Text(panel, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
  title:SetText(ns.title .. "  |cff888888" .. tostring(ns.version) .. "|r")
  local sub = W.Text(panel, "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  sub:SetText("Changes apply right away. Click a choice to step through it (right-click goes back). Hover anything for more.")
  local sf
  sf, content = W.Scroll(panel, 16, 56, 30, 12)
  panel.scroll = sf
  rows = {}
  for _, item in ipairs(entries()) do rows[#rows + 1] = newRow(content, item) end
  panel:SetScript("OnShow", function() SP.Update() end)
end

function SP.Update()
  if not panel then return end
  for _, r in ipairs(rows) do r.Update() end
  content:SetHeight(W.Stack(content, rows, 0, 0) + 12)
end

SP.Refresh = SP.Update

function SP._rows() return rows or {} end

local category
function SP.Register()
  build()
  if category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
  Settings.RegisterAddOnCategory(category)
end

function SP.Category() return category end

function SP.Open()
  SP.Register()
  if category and Settings.OpenToCategory then
    Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
  else
    -- No settings window in this client: show the page on its own.
    panel:SetParent(UIParent); panel:SetSize(560, 600); panel:ClearAllPoints(); panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG"); panel:Show()
  end
end

ns.On("PLAYER_LOGIN", function() local ok, err = pcall(SP.Register); if not ok then ns.Diagnostics.Record("settings", err) end end)

return SP
