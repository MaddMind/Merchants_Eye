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
  if ns.ListWindow and ns.ListWindow.IsShown() then ns.ListWindow.Refresh() end
  if ns.VendorMarkers then pcall(ns.VendorMarkers.Update) end
end

local function entries()
  local e = {}
  local function add(t) e[#e + 1] = t end
  local function check(label, tbl, key, tip)
    add({ kind = "check", label = label, tip = tip,
      get = function() return tbl()[key] and true or false end,
      set = function(v) tbl()[key] = v end })
  end
  local function cycle(label, values, text, tbl, key)
    add({ kind = "cycle", label = label, values = values, text = text,
      get = function() return tbl()[key] end, set = function(v) tbl()[key] = v end })
  end
  local P = function() return S().profit end
  local SH = function() return S().shopping end
  local T = function() return S().tooltip end
  local TL = function() return S().tooltip.lines end
  local TC = function() return S().tooltip.categories end
  local A = function() return S().appearance end
  local CO = function() return S().compatibility end

  add({ kind = "header", label = "Window" })
  add({ kind = "check", label = "Minimap button", get = function() return A().minimap ~= false end,
    set = function(v) ns.MainWindow.SetMinimapShown(v) end })
  add({ kind = "button", label = "Main window", button = "Reset position", run = function() ns.MainWindow.ResetPosition() end })
  add({ kind = "header", label = "Recipe list" })
  cycle("Column shows", ns.RowFormat.MODES, MODE_TEXT, P, "listMode")
  check("Also show sales pace", P, "showPace", "Units the market sells a day, beside the column")
  check("Compact numbers (more room for recipe names)", P, "compactList", "Profit as +2.7s instead of +2s 70c, in narrower columns")
  add({ kind = "header", label = "Profit" })
  cycle("Sell at", { "minBuyout", "median" }, { minBuyout = "Lowest listing", median = "Market median" }, P, "saleBasis")
  add({ kind = "number", label = "Auction house cut (%)", min = 0, max = 50,
    get = function() return P().feeBps / 100 end, set = function(v) P().feeBps = math.floor(v * 100 + 0.5) end })
  add({ kind = "header", label = "Shopping" })
  check("Only buy what I'm missing", SH, "missingOnly", "Subtracts what you own (and what is waiting in the mailbox)")
  check("Leave vendor goods off", SH, "excludeVendor")
  check("Count the bank as owned", SH, "includeBank")
  check("Open the list with the auction house", SH, "openWithAH", "Only when the list has something on it")
  add({ kind = "button", label = "Shopping list window", button = "Dock beside AH", run = function() ns.ListWindow.ResetPosition() end })
  add({ kind = "header", label = "Recipe panel" })
  add({ kind = "number", label = "Extra space from the profession window (px)", min = -200, max = 400,
    get = function() return A().panelOffset end, set = function(v) A().panelOffset = math.floor(v) end })
  add({ kind = "header", label = "Tooltips" })
  check("Show Merchant's Eye in item tooltips", T, "enabled")
  cycle("Layout", { "table", "compact" }, { table = "Table (one fact a line)", compact = "Compact (AHledger style)" }, T, "layout")
  check("Show the key hints line", T, "hints")
  cycle("More detail when holding", KEYS, KEY_TEXT, T, "detailKey")
  cycle("Price history when holding", KEYS, KEY_TEXT, T, "historyKey")
  check("Hide while AHledger shows its own tooltip", T, "hideWhenAHledgerTooltip")
  add({ kind = "label", label = "Lines" })
  for _, k in ipairs(ns.TooltipLines.LINES) do check(LINE_TEXT[k] or k, TL, k) end
  add({ kind = "label", label = "Items" })
  for _, k in ipairs({ "reagent", "equipment", "consumable", "other", "crate" }) do check(CAT_TEXT[k], TC, k) end
  local V = function() return S().vendor end
  add({ kind = "header", label = "Vendor flips" })
  check("Mark profitable flips on merchant items", V, "markers", "A small +profit over items that sell on the AH for more than the vendor asks")
  check("Show the flip in merchant item tooltips", V, "tooltip")
  add({ kind = "number", label = "Minimum profit per item (silver)", min = 0, max = 100000,
    get = function() return V().minProfit / 100 end, set = function(v) V().minProfit = math.floor(v * 100 + 0.5) end })
  add({ kind = "number", label = "Minimum sales a day", min = 0, max = 100000,
    get = function() return V().minPerDay end, set = function(v) V().minPerDay = v end })
  local LG = function() return S().ledger end
  add({ kind = "header", label = "Ledger" })
  check("Record purchases and sales", LG, "record", "Vendor trades as they happen; auction house trades from their mail")
  check("Show what you paid and sold for in tooltips", LG, "tooltip")
  add({ kind = "button", label = "Ledger window", button = "Open ledger", run = function() ns.LedgerWindow.Show() end })
  local AP = function() return S().appraisal end
  local RS = function() return S().restock end
  add({ kind = "header", label = "Bag appraisal" })
  add({ kind = "number", label = "AH must beat the vendor by (silver per stack)", min = 0, max = 100000,
    get = function() return AP().minGain / 100 end, set = function(v) AP().minGain = math.floor(v * 100 + 0.5) end })
  check("Count items with unknown sales pace as sellable", AP, "allowUnknownPace")
  check("Keep what your shopping list needs", AP, "keepListItems")
  check("\"Appraise bags\" button under merchants", AP, "merchantButton")
  add({ kind = "button", label = "Bag appraisal", button = "Appraise bags", run = function() ns.AppraisalWindow.Show() end })
  add({ kind = "header", label = "Restock" })
  check("Mark vendor flips to restock at merchants", RS, "enabled", "Items you bought at a vendor and sold on the AH, when you hold fewer than you want")
  add({ kind = "button", label = "Restock list", button = "Open restock", run = function() ns.RestockWindow.Show() end })
  add({ kind = "header", label = "Price sources (first available wins)" })
  add({ kind = "sources" })
  add({ kind = "header", label = "Other addons" })
  check("Ask AHledger to run as a scanner only (asks once)", CO, "askScannerOnly")
  return e
end

-- Rows ----------------------------------------------------------------------------------------
local function newRow(parent, item)
  local r = CreateFrame("Frame", nil, parent)
  r:SetHeight(item.kind == "header" and 34 or ROW)
  r.item = item
  if item.kind == "header" then
    r.text = W.Text(r, "GameFontNormalLarge"); r.text:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 4); r.text:SetText(item.label)
    r.Update = function() end
  elseif item.kind == "label" then
    r.text = W.Text(r, "GameFontNormal"); r.text:SetPoint("LEFT", r, "LEFT", 4, 0); r.text:SetText(item.label)
    r.Update = function() end
  elseif item.kind == "check" then
    r.check = W.Check(r, item.label, function(self) item.set(self:GetChecked() and true or false); applied() end)
    r.check:SetPoint("LEFT", r, "LEFT", 4, 0)
    if item.tip then
      r.check:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(item.tip, 1, 1, 1, 1, true); GameTooltip:Show() end)
      r.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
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
    r.button:SetPoint("LEFT", r, "LEFT", 260, 0)
    r.Update = function() local v = item.get(); r.button:SetText(item.text[v] or tostring(v)) end
  elseif item.kind == "number" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", r, "LEFT", 8, 0); r.label:SetText(item.label)
    r.edit = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
    r.edit:SetSize(60, 20); r.edit:SetAutoFocus(false); r.edit:SetJustifyH("CENTER")
    r.edit:SetPoint("LEFT", r, "LEFT", 266, 0)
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
    r.button:SetPoint("LEFT", r, "LEFT", 260, 0)
    r.Update = function() end
  elseif item.kind == "sources" then
    -- One line per source: on/off, available or not, and up/down to change the order.
    r.lines = {}
    r.Update = function()
      local s = S().sources
      local order = ns.Sources.Ordered(s.order)
      s.order = order
      r:SetHeight(#order * ROW)
      r.stackHeight = #order * ROW
      for i, id in ipairs(order) do
        local l = r.lines[i]
        if not l then
          l = CreateFrame("Frame", nil, r); l:SetHeight(ROW)
          l.check = W.Check(l, "", function(self) s.disabled[l.id] = not self:GetChecked() or nil; applied(); r.Update() end)
          l.check:SetPoint("LEFT", l, "LEFT", 4, 0)
          l.up = W.Button(l, "Up", 50, function() local o = s.order; local j = l.index
            if j > 1 then o[j], o[j - 1] = o[j - 1], o[j]; applied(); r.Update() end end)
          l.down = W.Button(l, "Down", 56, function() local o = s.order; local j = l.index
            if j < #o then o[j], o[j + 1] = o[j + 1], o[j]; applied(); r.Update() end end)
          l.up:SetPoint("LEFT", l, "LEFT", 260, 0); l.down:SetPoint("LEFT", l.up, "RIGHT", 4, 0)
          r.lines[i] = l
        end
        l.id, l.index = id, i
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -(i - 1) * ROW)
        l:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -(i - 1) * ROW)
        local src = ns.Sources.Get(id)
        local avail = ns.Sources.IsAvailable(id)
        l.check.label:SetText(i .. ". " .. (src and src.label or id) .. (avail and "" or "  |cff888888(not loaded)|r"))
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
  sub:SetText("Changes apply right away. Right-click a choice button to go back one.")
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

function SP._rows() return rows or {} end

local category
function SP.Register()
  build()
  if category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
  Settings.RegisterAddOnCategory(category)
end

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
