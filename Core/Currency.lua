-- Copper arithmetic and formatting. Pure: no WoW globals. All amounts are integer copper.
local _, ns = ...
local Currency = {}
ns.Currency = Currency

local floor, abs = math.floor, math.abs

-- Rounds toward the nearest integer copper; .5 rounds away from zero.
function Currency.Round(x)
  if x >= 0 then return floor(x + 0.5) end
  return -floor(-x + 0.5)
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

-- Like Format, with the game's coin icons in place of the letters ("1[s] 50[c]"), as its own
-- Sell Price line shows money. Only the texture paths are WoW's; the function stays pure.
local ICON = {
  g = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
  s = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
  c = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}
function Currency.Icons(copper, opts)
  local text = Currency.Format(copper, opts)
  if copper == nil then return text end
  return (text:gsub("(%d)([gsc])", function(d, u) return d .. ICON[u] end))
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

return Currency
