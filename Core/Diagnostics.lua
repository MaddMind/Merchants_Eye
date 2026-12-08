-- Diagnostics: errors are recorded, not thrown at the player; /meye status reports state.
local _, ns = ...
local Diagnostics = {}
ns.Diagnostics = Diagnostics

local errors, seen = {}, {}

function Diagnostics.Record(where, err)
  local key = tostring(where) .. ":" .. tostring(err)
  if seen[key] then return end
  seen[key] = true
  errors[#errors + 1] = key
  if #errors > 20 then table.remove(errors, 1) end
end

function Diagnostics.Errors() return errors end

function Diagnostics.Status()
  local p = ns.Print
  p("version " .. tostring(ns.version) .. ", settings schema " .. tostring(ns.db and ns.db.schema))
  p("modules: " .. ns.Modules.Status())
  local others = {}
  for k in pairs(ns.db and type(ns.db.byMarket) == "table" and ns.db.byMarket or {}) do others[#others + 1] = ns.Faction.Label(k) end
  table.sort(others)
  p("market: " .. ns.Faction.Label(ns.db and ns.db.market) .. " as " .. tostring(ns.Faction.Who())
    .. (#others > 0 and ("; kept aside: " .. table.concat(others, ", ")) or ""))
  local s = ns.db.settings.sources
  for i, id in ipairs(ns.Sources.Ordered(s.order)) do
    local src = ns.Sources.Get(id)
    local state = s.disabled[id] and "off" or (ns.Sources.IsAvailable(id) and "ready" or "not loaded")
    p(string.format("source %d: %s (%s)", i, src.label, state))
  end
  local ahl = ns.Sources.Get("ahledger")
  if ahl and ns.Sources.IsAvailable("ahledger") then
    local info = ahl.Extra.TableInfo() or {}
    p(string.format("AHledger %s, market %s, %s items, updated %s%s, scanner only %s",
      tostring(ahl.Extra.Version()), tostring(info.market), tostring(info.count),
      ns.Freshness.Age(info.updated, time()), info.snapshot and " (shipped snapshot)" or "",
      ahl.Extra.IsScannerOnly() and "on" or "off"))
  end
  local blocked = not ns.Modules.IsOn("crafting") and "module off" or ns.RecipeColumn.Blocked()
  p("recipe column: " .. (blocked and ("off (" .. blocked .. ")") or ns.db.settings.profit.listMode))
  if ns.Tooltip and ns.Tooltip.inlineHow then p("tooltip AH Price drawn as: " .. ns.Tooltip.inlineHow) end
  if ns.Tooltip and ns.Tooltip.moneyFrames then p("tooltip money frames: " .. ns.Tooltip.moneyFrames) end
  if ns.Tooltip and ns.Tooltip.sellLine then p("tooltip Sell Price: " .. ns.Tooltip.sellLine) end
  p(#errors == 0 and "no errors" or (#errors .. " errors: " .. errors[#errors]))
end

function Diagnostics.Price(itemID)
  if not itemID then return ns.Print("usage: /meye price <item id or link>") end
  local q = ns.Market.Quote(itemID, time())
  if not q then return ns.Print("item " .. itemID .. ": no price from any enabled source") end
  local C = ns.Currency
  ns.Print(string.format("item %d from %s (%s, %s): median %s, lowest %s, listed %s, ~%s/day",
    itemID, q.source, q.state, ns.Freshness.Age(q.updated, time()), C.Format(q.median), C.Format(q.minBuyout),
    tostring(q.quantity or "--"), q.soldPerDay and string.format("%.0f", q.soldPerDay) or "--"))
  if q.fromScan then
    ns.Print(string.format("  lowest and listed from your last full scan; %s alone said lowest %s, listed %s",
      q.source, C.Format(q.sourceMinBuyout), tostring(q.sourceQuantity or "--")))
    if q.buyEach and q.buyEach ~= q.minBuyout then
      ns.Print(string.format("  buying %d costs about %s each (crafting and shopping use this)", ns.VersionRecorder.DEPTH, C.Format(q.buyEach)))
    end
  end
  local scan = ns.db and ns.db.scan
  ns.Print(scan and scan.at and string.format("  last full scan read by Eye: %s, %d auctions", ns.Freshness.Age(scan.at, time()), scan.rows or 0)
    or "  no full scan read by Eye yet")
end

return Diagnostics
