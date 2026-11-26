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

-- Percent with sign, rounded to whole numbers; nil -> "--".
function Currency.Percent(p)
  if p == nil then return "--" end
  local r = Currency.Round(p)
  if r > 0 then return "+" .. r .. "%" end
  return r .. "%"
end

return Currency
