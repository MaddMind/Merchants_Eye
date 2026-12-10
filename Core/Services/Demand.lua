-- Demand: does the sales pace back the price you are looking at?
--
-- AHledger's "sold a day" is one number per item. Its server counts a listing as sold only when
-- nothing cheaper of that item was left behind, so every counted sale happened at the cheapest
-- price of its moment. The question "were those sales at this price?" is then "where was the
-- lowest price this week?", which Eye can answer from its own scans of the items you care about.
-- Without enough of your own scans, the 7-day and 30-day medians can still say the price has been
-- unsettled, in which case the pace is not tied to any one price.
--
-- Everything here is inferred, never proof of a sale, and says so in its wording. Pure: works on
-- the tables it is handed.
--   hist:  { pts = { [itemID] = "t:q:lo:be;..." oldest first }, views = { [itemID] = t } }
--          q listed, lo lowest each, be buy-a-few each (lo and be empty when none listed)
--   posts: array of { t, id, each, qty }, your posts (Merchant's Hand), oldest first
local _, ns = ...
local D = {}
ns.Demand = D

D.KEEP_SECONDS = 14 * 86400 -- history kept per item
D.MERGE_SECONDS = 1800      -- scans closer than this are one look (the last one wins)
D.MAX_ITEMS = 300           -- items tracked at once (see D.Tracked)
D.MAX_VIEWS = 200
D.WEEK = 7 * 86400
D.TOLERANCE = 0.95          -- a lowest within 5% under the price counts as at the price
D.MIN_LOOKS = 4             -- looks needed, over at least D.MIN_SPAN, before history speaks
D.MIN_SPAN = 86400
D.HELD, D.UNDER = 0.75, 0.25
D.UNSETTLED = 1.5           -- 7-day and 30-day medians this far apart: the price moved
D.PILE = 2.5                -- stock this many times its usual, at a lower price: a fresh pile
D.HIGH = 2                  -- stock this many times its usual for D.HIGH_SPAN: steady supply
D.HIGH_SPAN = 36 * 3600
D.POST_KEEP = 90 * 86400
D.MAX_POSTS = 500
D.OWN_DAYS = 90
D.MATCH_SECONDS = 3 * 86400 -- a returned auction matches a post at most this much older

-- ---------------------------------------------------------------------------------------------
-- History: one short line of numbers per item.
-- ---------------------------------------------------------------------------------------------
function D.Unpack(s)
  local out = {}
  if type(s) ~= "string" then return out end
  for t, q, lo, be in s:gmatch("(%d+):(%d*):(%d*):(%d*);") do
    out[#out + 1] = { tonumber(t), tonumber(q) or 0, tonumber(lo), tonumber(be) }
  end
  return out
end

function D.Pack(pts)
  local parts = {}
  for i, p in ipairs(pts) do
    parts[i] = string.format("%.0f:%.0f:%s:%s;", p[1], p[2] or 0, p[3] and string.format("%.0f", p[3]) or "", p[4] and string.format("%.0f", p[4]) or "")
  end
  return table.concat(parts)
end

function D.New(t)
  t = type(t) == "table" and t or {}
  t.pts = type(t.pts) == "table" and t.pts or {}
  t.views = type(t.views) == "table" and t.views or {}
  return t
end

-- One look at an item: listed, lowest each, buy-a-few each. Works on the packed line directly
-- (no unpacking): this runs for every tracked item after every scan.
D.MAX_BYTES = 1200 -- about 40 looks; the oldest go first past this
-- Where the last look starts in a packed line, and its time (a short walk back from the end:
-- patterns anchored only at the end would try every position of the line).
local SEMI = 59
local function lastLook(s)
  local pos = #s - 1
  while pos > 0 and s:byte(pos) ~= SEMI do pos = pos - 1 end
  return pos + 1, tonumber(s:match("^(%d+):", pos + 1))
end
D.LastLook = lastLook
function D.Record(hist, id, t, q, lo, be)
  if not (hist and hist.pts and id and t and q) then return end
  -- %.0f, not %d: the game's %d stops at 2^31 copper (214k gold), which a silly listing can pass
  local line = string.format("%.0f:%.0f:%s:%s;", t, q, lo and string.format("%.0f", lo) or "", be and string.format("%.0f", be) or "")
  local s = hist.pts[id]
  if type(s) ~= "string" or s == "" then hist.pts[id] = line; return end
  local start, lastT = lastLook(s)
  if lastT and t < lastT then return end -- older than what is kept: never overwrite a newer look
  if lastT and t - lastT < D.MERGE_SECONDS then s = s:sub(1, start - 1) .. line else s = s .. line end
  -- drop the oldest looks: past two weeks, or past the size cap
  while true do
    local firstT = tonumber(s:match("^(%d+):"))
    if not firstT or not (t - firstT > D.KEEP_SECONDS or #s > D.MAX_BYTES) then break end
    local cut = s:find(";", 1, true)
    if not cut or cut >= #s then break end
    s = s:sub(cut + 1)
  end
  hist.pts[id] = s
end

-- Drops items whose newest look is too old, then the least recently seen past D.MAX_ITEMS, and
-- views past their time or count.
function D.Prune(hist, now)
  if not hist then return end
  local live = {}
  for id, s in pairs(hist.pts or {}) do
    local newest = type(s) == "string" and s ~= "" and select(2, lastLook(s)) or nil
    if not newest or now - newest > D.KEEP_SECONDS then hist.pts[id] = nil else live[#live + 1] = { id, newest } end
  end
  if #live > D.MAX_ITEMS then
    table.sort(live, function(a, b) return a[2] > b[2] end)
    for i = D.MAX_ITEMS + 1, #live do hist.pts[live[i][1]] = nil end
  end
  local views = {}
  for id, t in pairs(hist.views or {}) do
    if now - t > D.KEEP_SECONDS then hist.views[id] = nil else views[#views + 1] = { id, t } end
  end
  if #views > D.MAX_VIEWS then
    table.sort(views, function(a, b) return a[2] > b[2] end)
    for i = D.MAX_VIEWS + 1, #views do hist.views[views[i][1]] = nil end
  end
end

-- An item you looked at closely (a tooltip's details, Hand's Sell tab): tracked for a while.
local newViews = 0
function D.View(hist, id, now)
  if not (hist and hist.views and type(id) == "number") then return end
  if not hist.views[id] then newViews = newViews + 1 end
  hist.views[id] = now
  if newViews > D.MAX_VIEWS then -- bounded between scans too
    newViews = 0
    local views = {}
    for vid, t in pairs(hist.views) do views[#views + 1] = { vid, t } end
    table.sort(views, function(a, b) return a[2] > b[2] end)
    for i = D.MAX_VIEWS + 1, #views do hist.views[views[i][1]] = nil end
  end
end

-- Which items to keep history for: the lists in the order given (most wanted first), each an
-- array of item IDs or a set { [id] = true }, without repeats, only what seen(id) allows, at most cap.
function D.Tracked(sources, seen, cap)
  cap = cap or D.MAX_ITEMS
  local out, have = {}, {}
  local function add(id)
    if #out < cap and type(id) == "number" and not have[id] and (not seen or seen(id)) then
      have[id] = true; out[#out + 1] = id
    end
  end
  for _, src in ipairs(sources or {}) do
    if type(src[1]) == "number" then -- an array of IDs (a set { [1] = true } has a boolean there)
      for _, id in ipairs(src) do add(id) end
    else
      local ids = {}
      for id in pairs(src) do ids[#ids + 1] = id end
      table.sort(ids) -- the same order every time, whatever pairs gives
      for _, id in ipairs(ids) do add(id) end
    end
  end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- Assessments
-- ---------------------------------------------------------------------------------------------
local function median(list)
  if #list == 0 then return nil end
  local s = {}
  for i, v in ipairs(list) do s[i] = v end
  table.sort(s)
  local m = math.floor((#s + 1) / 2)
  if #s % 2 == 0 then return math.floor((s[m] + s[m + 1]) / 2 + 0.5) end
  return s[m]
end
D.Median = median

-- Where the lowest price sat this week against `ask`, from your own looks. nil with too few.
-- { level = "held" | "mixed" | "under", above = looks at or above, looks }.
function D.PriceSupport(pts, ask, now)
  if not (pts and ask and ask > 0) then return nil end
  local above, looks, first, last = 0, 0, nil, nil
  for _, p in ipairs(pts) do
    if now - p[1] <= D.WEEK and p[3] then
      looks = looks + 1
      if p[3] >= ask * D.TOLERANCE then above = above + 1 end
      first, last = first or p[1], p[1]
    end
  end
  if looks < D.MIN_LOOKS or (last - first) < D.MIN_SPAN then return nil end
  local share = above / looks
  local level = share >= D.HELD and "held" or share <= D.UNDER and "under" or "mixed"
  return { level = level, above = above, looks = looks }
end

-- A sudden pile or a steady glut, from your own looks. nil when neither shows.
-- { kind = "pile" | "high", now = listed, usual = listed before }.
function D.Supply(pts, now)
  if not pts or #pts < 4 then return nil end
  local last = pts[#pts]
  if now - last[1] > D.WEEK then return nil end
  -- pile: the newest look against the week before it
  local q, lo = {}, {}
  for i = 1, #pts - 1 do
    local p = pts[i]
    if last[1] - p[1] <= D.WEEK then q[#q + 1] = p[2]; if p[3] then lo[#lo + 1] = p[3] end end
  end
  local uq, ulo = median(q), median(lo)
  if #q >= 3 and uq and uq >= 1 and last[2] >= uq * D.PILE and last[3] and ulo and last[3] < ulo * 0.8 then
    return { kind = "pile", now = last[2], usual = uq }
  end
  -- high: the looks of the last D.HIGH_SPAN and more all well above the ones before them
  local recent, older = {}, {}
  for _, p in ipairs(pts) do
    if last[1] - p[1] <= D.HIGH_SPAN then recent[#recent + 1] = p else older[#older + 1] = p[2] end
  end
  local uo = median(older)
  if #recent >= 3 and #older >= 3 and uo and uo >= 1 and (last[1] - recent[1][1]) >= D.HIGH_SPAN * 0.66 then
    for _, p in ipairs(recent) do if p[2] < uo * D.HIGH then return nil end end
    return { kind = "high", now = last[2], usual = uo }
  end
  return nil
end

-- The 7-day and 30-day medians far apart: the pace was measured while the price moved.
function D.Unsettled(q)
  local a, b = q and q.median7d, q and q.median30d
  if not (a and b and a > 0 and b > 0) then return nil end
  if math.max(a, b) / math.min(a, b) >= D.UNSETTLED then return { m7 = a, m30 = b } end
  return nil
end

-- One verdict for a price. q: market quote; pts: your looks (or nil); ask: the price in question.
-- Returns nil when there is nothing worth saying (no pace, or nothing unusual), else
-- { level = "held" | "mixed" | "under" | "unsettled", support, unsettled, supply }.
-- "under" and "unsettled" are the cautions consumers act on (see D.Caution).
function D.Assess(q, pts, ask, now)
  if not (q and q.soldPerDay and q.soldPerDay > 0) then return nil end
  local r = { support = D.PriceSupport(pts, ask, now), unsettled = D.Unsettled(q), supply = D.Supply(pts, now) }
  if r.support then r.level = r.support.level
  elseif r.unsettled then r.level = "unsettled" end
  if not (r.level or r.supply) then return nil end
  return r
end

function D.Caution(a) return a ~= nil and (a.level == "under" or a.level == "unsettled") end

-- What to list when the pace may not hold: half a day's sales, at least one (rounded).
function D.HalfDay(perDay) return math.max(1, math.floor(perDay / 2 + 0.5)) end

-- Plain words for an assessment: { text, tone } lines (tone as RowFormat.COLORS). money formats copper.
function D.Lines(a, money)
  local out = {}
  if not a then return out end
  local s = a.support
  if s then
    if a.level == "held" then
      out[#out + 1] = { text = "Your scans this week: lowest was near or above this price in " .. s.above .. " of " .. s.looks, tone = "good" }
    elseif a.level == "under" then
      out[#out + 1] = { text = "Your scans this week: lowest was under this price in " .. (s.looks - s.above) .. " of " .. s.looks
        .. ", so its sales were likely cheaper", tone = "bad" }
    else
      out[#out + 1] = { text = "Your scans this week: lowest was near or above this price in " .. s.above .. " of " .. s.looks, tone = "warn" }
    end
  elseif a.level == "unsettled" then
    local u = a.unsettled
    out[#out + 1] = { text = "Sales pace not tied to a price: 7-day median " .. money(u.m7) .. ", 30-day " .. money(u.m30), tone = "warn" }
  end
  local sup = a.supply
  if sup and sup.kind == "pile" then
    out[#out + 1] = { text = "Stock jumped to " .. sup.now .. " (usually about " .. sup.usual .. ") at a lower price: maybe one seller's pile", tone = "warn" }
  elseif sup and sup.kind == "high" then
    out[#out + 1] = { text = "Stock has stayed high: " .. sup.now .. " listed, usually about " .. sup.usual, tone = "warn" }
  end
  return out
end

-- The same as label / value rows for a tooltip: { {label, value, tone} }.
function D.Short(a)
  local out = {}
  if not a then return out end
  local s = a.support
  if s and a.level == "under" then
    out[#out + 1] = { "At this price", "sales likely cheaper (" .. (s.looks - s.above) .. " of " .. s.looks .. " scans lower)", "bad" }
  elseif s then
    out[#out + 1] = { "At this price", "lowest near or above in " .. s.above .. " of " .. s.looks .. " scans", a.level == "held" and "good" or "warn" }
  elseif a.level == "unsettled" then
    out[#out + 1] = { "Sales pace", "price unsettled this week", "warn" }
  end
  local sup = a.supply
  if sup and sup.kind == "pile" then out[#out + 1] = { "Stock", "jumped to " .. sup.now .. " (usually ~" .. sup.usual .. ")", "warn" }
  elseif sup and sup.kind == "high" then out[#out + 1] = { "Stock", "high for days (" .. sup.now .. ", usually ~" .. sup.usual .. ")", "warn" } end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- Your own auctions: what sold and at what price, what came back and what you had asked.
-- ---------------------------------------------------------------------------------------------
function D.LogPost(posts, p, now)
  if not (posts and p and p.id and p.each and p.each > 0 and p.qty and p.qty > 0) then return end
  posts[#posts + 1] = { t = p.t or now, id = p.id, each = math.floor(p.each), qty = p.qty }
  local cut = 0
  while posts[cut + 1] and (now - posts[cut + 1].t > D.POST_KEEP or #posts - cut > D.MAX_POSTS) do cut = cut + 1 end
  if cut > 0 then
    for i = 1, #posts - cut do posts[i] = posts[i + cut] end
    for i = #posts, #posts - cut + 1, -1 do posts[i] = nil end
  end
end

local function key(name) return type(name) == "string" and name:lower() or nil end

-- ledger: { entries, failed } (Eye's ledger); posts: D.LogPost's list. Since `since`.
-- Returns nil with nothing, else { sold (auctions), soldEach (median each), returned, askedEach
-- (median of what the returned ones had asked, when known), asked (how many of them known) }.
function D.Own(ledger, posts, id, name, since)
  if not ledger then return nil end
  local k = key(name)
  local function mine(e) return (id and e.id == id) or (k and key(e.name) == k) end
  local soldEach, sold = {}, 0
  for _, e in ipairs(ledger.entries or {}) do
    if e.kind == "sell" and e.src == "ah" and e.t >= since and mine(e) and e.qty and e.qty > 0 then
      sold = sold + 1
      soldEach[#soldEach + 1] = math.floor(e.total / e.qty + 0.5)
    end
  end
  local asked, returned, used = {}, 0, {}
  for _, f in ipairs(ledger.failed or {}) do
    if f.t >= since and mine(f) then
      returned = returned + 1
      -- the newest of your posts of this item that could be this auction
      -- (same count first; else a bigger post that partly sold)
      local best
      for pass = 1, 2 do
        for i = #(posts or {}), 1, -1 do
          local p = posts[i]
          local fits = pass == 1 and p.qty == (f.qty or 1) or pass == 2 and p.qty > (f.qty or 1)
          if not used[i] and fits and p.id == (id or f.id) and p.t <= f.t and f.t - p.t <= D.MATCH_SECONDS then best = i; break end
        end
        if best then break end
      end
      if best then used[best] = true; asked[#asked + 1] = posts[best].each end
    end
  end
  if sold == 0 and returned == 0 then return nil end
  return { sold = sold, soldEach = median(soldEach), returned = returned, askedEach = median(asked), asked = #asked }
end

-- "4 sold ~1g 70s, 2 came back (asked ~2g 10s)". Plain counts, no percentages.
function D.OwnText(o, money)
  if not o then return nil end
  local parts = {}
  if o.sold > 0 then parts[#parts + 1] = o.sold .. " sold ~" .. money(o.soldEach) end
  if o.returned > 0 then
    local s = o.returned .. " came back"
    if o.askedEach then
      s = s .. " (" .. (o.asked < o.returned and (o.asked .. " asked ") or "asked ") .. "~" .. money(o.askedEach) .. ")"
    end
    parts[#parts + 1] = s
  end
  return table.concat(parts, ", ")
end

return D
