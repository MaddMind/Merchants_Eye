-- Copper arithmetic and formatting. Pure: no WoW globals. All amounts are integer copper.
local _, ns = ...
local Currency = {}
ns.Currency = Currency

local floor, abs = math.floor, math.abs

-- Rounds toward the nearest integer copper; .5 rounds away from zero.
function Currency.Round(x)
  if x >= 0 then return floor(x + 0.5) end
  local r = -floor(-x + 0.5)
  return r == 0 and 0 or r -- -0.4 rounds to 0, not -0 (which prints as "-0")
end

-- Splits copper into gold, silver, copper (all non-negative) and a sign (1 or -1).
function Currency.Split(copper)
  local sign = copper < 0 and -1 or 1
  copper = abs(copper)
  return floor(copper / 10000), floor(copper / 100) % 100, copper % 100, sign
end

-- "1g 03s 05c". Leading zero units are dropped; inner units are two-digit padded.
-- opts.compact drops copper once the amount reaches opts.compact gold (copper is kept by default).
-- nil formats as "--" so missing data never reads as zero.
function Currency.Format(copper, opts)
  if copper == nil then return "--" end
  opts = opts or {}
  local g, s, c, sign = Currency.Split(copper)
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if g > 0 or s > 0 then parts[#parts + 1] = (g > 0 and string.format("%02d", s) or tostring(s)) .. "s" end
  local dropCopper = opts.compact and g >= opts.compact
  if not dropCopper then
    if g > 0 or s > 0 then parts[#parts + 1] = string.format("%02d", c) .. "c"
    else parts[#parts + 1] = c .. "c" end
  end
  local text = table.concat(parts, " ")
  if sign < 0 and copper ~= 0 then text = "-" .. text end
  return text
end

-- Like Format, with the g/s/c letters in coin colours, as the game's own money text.
function Currency.Coins(copper, opts)
  local text = Currency.Format(copper, opts)
  if copper == nil then return text end
  local colour = { g = "ffd100", s = "c7c7cf", c = "eda55f" }
  text = text:gsub("(%d)([gsc])", function(d, u) return d .. "|cff" .. colour[u] .. u .. "|r" end)
  return text
end

-- Money as the game's own Sell Price line shows it: amount and coin icon per unit, zero units
-- left out ("4[s]", "1[s] 50[c]"). The coins are cut from the game's money icon sheet
-- (UI-MoneyIcons), the same art its money frames use. opts.size sets the icon size in pixels
-- (0 = the font's height); opts.compact drops copper from opts.compact gold up.
local SHEET = "Interface\\MoneyFrame\\UI-MoneyIcons"
local LEFT = { g = 0, s = 16, c = 32 }
function Currency.Icons(copper, opts)
  if copper == nil then return "--" end
  opts = opts or {}
  local size = opts.size or 0
  local function icon(u)
    return string.format("|T%s:%d:%d:2:0:64:16:%d:%d:0:16|t", SHEET, size, size, LEFT[u], LEFT[u] + 16)
  end
  local g, s, c, sign = Currency.Split(copper)
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. icon("g") end
  if s > 0 then parts[#parts + 1] = s .. icon("s") end
  if c > 0 and not (opts.compact and g >= opts.compact) or (g == 0 and s == 0) then parts[#parts + 1] = c .. icon("c") end
  local text = table.concat(parts, " ")
  if sign < 0 and copper ~= 0 then text = "-" .. text end
  return text
end

-- Money in the game's coin-atlas markup, as some clients draw their Sell Price line as text:
-- "1|A:coin-gold:14:14:2:0|a 42|A:coin-silver:14:14:2:0|a". opts.args is the ":w:h:x:y" part to
-- copy (default ":14:14:2:0"); opts.compact drops copper from opts.compact gold up.
function Currency.Atlas(copper, opts)
  if copper == nil then return "--" end
  opts = opts or {}
  local args = opts.args or ":14:14:2:0"
  local NAME = { g = "coin-gold", s = "coin-silver", c = "coin-copper" }
  local function icon(u) return "|A:" .. NAME[u] .. args .. "|a" end
  local g, s, c, sign = Currency.Split(copper)
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. icon("g") end
  if s > 0 then parts[#parts + 1] = s .. icon("s") end
  if c > 0 and not (opts.compact and g >= opts.compact) or (g == 0 and s == 0) then parts[#parts + 1] = c .. icon("c") end
  local text = table.concat(parts, " ")
  if sign < 0 and copper ~= 0 then text = "-" .. text end
  return text
end

-- A short amount for tight columns, one unit only: "45c", "2.7s", "27s", "1.2g", "12g", "1.2kg".
-- Rounded, so it is for scanning a list, not for exact sums. nil -> "--".
function Currency.Short(copper)
  if copper == nil then return "--" end
  local sign = copper < 0 and "-" or ""
  local a = math.abs(copper)
  local function trim(x) return (x:gsub("%.0$", "")) end
  local text
  if a < 100 then text = a .. "c"
  elseif a < 1000 then text = trim(string.format("%.1f", a / 100)) .. "s"
  elseif a < 10000 then text = string.format("%.0f", a / 100) .. "s"
  elseif a < 100000 then text = trim(string.format("%.1f", a / 10000)) .. "g"
  elseif a < 10000000 then text = string.format("%.0f", a / 10000) .. "g"
  else text = trim(string.format("%.1f", a / 10000000)) .. "kg" end
  return sign .. text
end

-- Percent with sign, rounded to whole numbers; nil -> "--".
function Currency.Percent(p)
  if p == nil then return "--" end
  local r = Currency.Round(p)
  if r > 0 then return "+" .. r .. "%" end
  return r .. "%"
end

-- Reads an amount typed by the player: "1g 2s 3c", "1g2s", "25s", "1.5g", "150" (copper).
-- Returns integer copper, or nil when the text is not an amount.
function Currency.Parse(text)
  text = tostring(text or ""):lower():gsub("%s+", "")
  if text == "" then return nil end
  if text:match("^%d+$") then return tonumber(text) end
  local total, rest = 0, text
  local units = { g = 10000, s = 100, c = 1 }
  while rest ~= "" do
    local num, unit, after = rest:match("^(%d+%.?%d*)([gsc])(.*)$")
    if not num then return nil end
    total = total + tonumber(num) * units[unit]
    rest = after
  end
  return math.floor(total + 0.5)
end

return Currency
