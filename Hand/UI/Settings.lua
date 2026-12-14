-- The settings page: a page under Merchant's Eye in Options > AddOns (its own entry only if the
-- client cannot nest pages), also
-- opened with the Settings button in Hand's window or /mhand settings. Changes apply at once.
local _, ns = ...
local On = ns.Modules.On("hand")
local W, C = ns.HandWidgets, ns.Currency
local SP = {}
ns.HandSettings = SP

local ROW = 26
local function S() return ns.hand.settings end
local function post() return S().post end
local function watch() return S().watch end

local MODE_TEXT = {}
local MODE_KEYS = {}
for _, m in ipairs(ns.Pricing.MODES) do MODE_KEYS[#MODE_KEYS + 1] = m[1]; MODE_TEXT[m[1]] = m[2] end

-- Every redraw a setting can touch.
local function applied()
  if ns.Window.IsShown() then ns.Window.Show() end
end

-- The rows, top to bottom. kinds: header, check, cycle, money, number, button.
function SP.Entries()
  local e = {}
  local function add(t) e[#e + 1] = t end
  add({ kind = "header", label = "Window" })
  add({ kind = "check", label = "Open with the auction house", get = function() return post().autoOpen end,
    set = function(v) post().autoOpen = v end })
  add({ kind = "check", label = "Hide the game's auction house window while Hand is open",
    get = function() return S().hideGameAH end,
    set = function(v)
      S().hideGameAH = v
      -- only while Hand's window is up at the auction house; otherwise it applies when Hand opens
      if not v then ns.Window.ShowGameAH()
      elseif ns.Window.IsShown() and ns.Search.IsOpen() then ns.Window.HideGameAH() end
      ns.Window.DrawGameAHButton()
    end })
  add({ kind = "button", label = "Window position", button = "Reset position", run = function() ns.Window.ResetPosition() end })

  add({ kind = "header", label = "Selling" })
  add({ kind = "cycle", label = "Price new items by", values = MODE_KEYS, text = MODE_TEXT,
    get = function() return post().mode end, set = function(v) post().mode = v end })
  add({ kind = "money", label = "Undercut by", get = function() return post().undercut end, set = function(v) post().undercut = v end })
  add({ kind = "number", label = "Percent of market (%)", min = 1, max = 1000, get = function() return post().pct end,
    set = function(v) post().pct = v end })
  add({ kind = "number", label = "Margin over your cost (%)", min = 0, max = 1000, get = function() return post().margin end,
    set = function(v) post().margin = v end })
  add({ kind = "cycle", label = "Duration", values = { 1, 2, 3 }, text = ns.HandConfig.DURATIONS,
    get = function() return post().duration end, set = function(v) post().duration = v end })
  add({ kind = "number", label = "Ask before posting under % of market (0 = off)", min = 0, max = 100,
    get = function() return post().guardPct end, set = function(v) post().guardPct = math.floor(v) end })
  add({ kind = "check", label = "Ask before posting under your floor", get = function() return post().guardFloor end,
    set = function(v) post().guardFloor = v end })
  add({ kind = "cycle", label = "Floor for items you craft", values = { "materials", "vendor" },
    text = { materials = "Materials at AH prices", vendor = "Vendor price only" },
    get = function() return post().craftFloor end, set = function(v) post().craftFloor = v end })
  add({ kind = "button", label = "Items hidden in the Sell tab", button = "Show them all", run = function()
    post().hidden = {}; ns.HandPrint("hidden Sell tab items are shown again") end })
  add({ kind = "button", label = "Pricing picked per item", button = "Forget them", run = function()
    post().itemModes = {}; ns.HandPrint("forgot the pricing picked for each item") end })

  add({ kind = "header", label = "My Auctions" })
  add({ kind = "check", label = "Check my auctions when the auction house opens", get = function() return watch().onOpen end,
    set = function(v) watch().onOpen = v end })
  add({ kind = "check", label = "Only say something when one is undercut", get = function() return watch().quiet end,
    set = function(v) watch().quiet = v end })
  add({ kind = "cycle", label = "Repost cancelled auctions at", values = { "match", "undercut" },
    text = { undercut = "Undercut the lowest", match = "The lowest price" },
    get = function() return watch().repost end, set = function(v) watch().repost = v end })
  add({ kind = "money", label = "Only count undercuts of at least (amount)", get = function() return watch().minBy end,
    set = function(v) watch().minBy = v; ns.Owned.Restatus() end })
  add({ kind = "number", label = "Only count undercuts of at least (% of your price)", min = 0, max = 100,
    get = function() return watch().minPct end, set = function(v) watch().minPct = v; ns.Owned.Restatus() end })

  add({ kind = "header", label = "Search" })
  add({ kind = "button", label = "Recent searches", button = "Clear recent", run = function()
    if ns.hand.searches then ns.hand.searches.recent = {} end; ns.HandPrint("recent searches cleared") end })
  return e
end

local function newRow(parent, item)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(560, item.kind == "header" and 34 or ROW)
  r.item = item
  if item.kind == "header" then
    r.text = W.Text(r, "GameFontNormalLarge"); r.text:SetPoint("BOTTOMLEFT", 0, 4); r.text:SetText(item.label)
    r.Update = function() end
  elseif item.kind == "check" then
    r.check = W.Check(r, item.label, item.get, function(v) item.set(v); applied() end)
    r.check:SetPoint("LEFT", 4, 0)
    r.Update = function() r.check:Refresh() end
  elseif item.kind == "cycle" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", 8, 0); r.label:SetText(item.label)
    r.button = W.Button(r, "", 180, function()
      local cur, i = item.get(), 1
      for k, v in ipairs(item.values) do if v == cur then i = k end end
      item.set(item.values[i % #item.values + 1]); applied(); r.Update()
    end)
    r.button:SetPoint("LEFT", 330, 0)
    r.Update = function() local v = item.get(); r.button:SetText(item.text[v] or tostring(v)) end
  elseif item.kind == "number" or item.kind == "money" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", 8, 0); r.label:SetText(item.label)
    r.edit = W.Edit(r, item.kind == "money" and 100 or 60)
    r.edit:SetPoint("LEFT", 336, 0)
    local function commit(self)
      local text = self:GetText()
      if item.kind == "money" then
        local v = C.Parse(text)
        if v then item.set(v); applied() end
      else
        local v = tonumber(text)
        if v then item.set(math.max(item.min, math.min(item.max, v))); applied() end
      end
      r.Update()
    end
    r.commit = commit
    r.edit:SetScript("OnEnterPressed", function(self) self:ClearFocus(); commit(self) end)
    r.edit:SetScript("OnEditFocusLost", commit)
    r.edit:SetScript("OnEscapePressed", function(self) r.Update(); self:ClearFocus() end)
    r.Update = function()
      if r.edit.HasFocus and r.edit:HasFocus() then return end
      local v = item.get()
      r.edit:SetText(item.kind == "money" and C.Format(v) or tostring(v))
    end
  elseif item.kind == "button" then
    r.label = W.Text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", 8, 0); r.label:SetText(item.label)
    r.button = W.Button(r, item.button, 180, function() item.run() end)
    r.button:SetPoint("LEFT", 330, 0)
    r.Update = function() end
  end
  return r
end

local panel, rows, category
local function build()
  if panel then return end
  panel = CreateFrame("Frame", "MerchantsHandSettings", UIParent)
  panel.name = ns.handTitle
  panel:Hide()
  local title = W.Text(panel, "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 16, -16)
  title:SetText(ns.handTitle .. "  |cff888888" .. tostring(ns.version) .. "|r")
  local sub = W.Text(panel, "GameFontHighlightSmall"); sub:SetPoint("TOPLEFT", 16, -38)
  sub:SetText("Changes apply right away.")
  -- The rows scroll: there are more than fit the game's settings window.
  local scroll = CreateFrame("ScrollFrame", "MerchantsHandSettingsScroll", panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 0, -52); scroll:SetPoint("BOTTOMRIGHT", -28, 8)
  local content = CreateFrame("Frame", "MerchantsHandSettingsContent", scroll)
  content:SetWidth(560)
  rows = {}
  local y = 0
  for _, item in ipairs(SP.Entries()) do
    local r = newRow(content, item)
    r:SetPoint("TOPLEFT", 16, y)
    y = y - (item.kind == "header" and 34 or ROW)
    rows[#rows + 1] = r
  end
  content:SetHeight(-y + 8)
  scroll:SetScrollChild(content)
  panel:SetScript("OnShow", function() SP.Update() end)
end

function SP.Update()
  if not rows then return end
  for _, r in ipairs(rows) do r.Update() end
end

function SP.Rows() return rows or {} end

function SP.Register()
  build()
  if category or not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  -- A page under Merchant's Eye in Options > AddOns, or its own entry if the client can't nest.
  local parent = ns.SettingsPanel.Category and ns.SettingsPanel.Category()
  if parent and Settings.RegisterCanvasLayoutSubcategory then
    category = Settings.RegisterCanvasLayoutSubcategory(parent, panel, ns.handTitle)
  else
    category = Settings.RegisterCanvasLayoutCategory(panel, ns.handTitle)
    Settings.RegisterAddOnCategory(category)
  end
end

function SP.Open()
  SP.Register()
  if category and Settings.OpenToCategory then
    Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
  else
    -- No settings window in this client: show the page on its own.
    panel:SetParent(UIParent); panel:SetSize(600, 520); panel:ClearAllPoints(); panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG"); panel:Show()
  end
end

On("PLAYER_LOGIN", function()
  local ok, err = pcall(SP.Register)
  if not ok then ns.Diagnostics.Record("settings", err) end
end)

return SP
