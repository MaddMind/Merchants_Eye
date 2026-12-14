-- A one-time question with two answers, asked in a small window of Eye's style (title bar, a few
-- lines of text, two buttons, "You can change this later in Settings."). Used for the first auction
-- house visit (Core/UI/ScanChoice.lua: who runs the scans) and the first profession window
-- (Eye/Professions/Craft.lua: Eye or the game as the crafting window).
-- Choice.New(name, { title, text, a = { key, label }, b = { key, label }, height, onPick(key) })
-- returns { Show, Hide, IsShown, Pick(key), frame }.
local _, ns = ...
local Choice = {}
ns.Choice = Choice

function Choice.New(name, o)
  local c = {}
  local W = ns.Widgets
  local frame
  local function build()
    -- a question to answer: Escape leaves it up
    frame = W.Window(name, { width = o.width or 400, height = o.height or 196, strata = "DIALOG",
      point = { "TOP", UIParent, "TOP", 0, -140 }, escape = false })
    frame.header = W.Header(frame, 40, { title = o.title, emblem = 24, emblemX = 22, textX = 40, textY = 13,
      onClose = function() frame:Hide() end })
    frame.text = W.Text(frame, "GameFontHighlight")
    frame.text:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -52)
    frame.text:SetPoint("RIGHT", frame, "RIGHT", -18, 0)
    frame.text:SetJustifyH("LEFT")
    if frame.text.SetWordWrap then frame.text:SetWordWrap(true) end
    frame.text:SetText(o.text)
    frame.a = W.Button(frame, o.a[2], 170, function() c.Pick(o.a[1]) end)
    frame.a:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 16)
    frame.b = W.Button(frame, o.b[2], 170, function() c.Pick(o.b[1]) end)
    frame.b:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 16)
    frame.note = W.Text(frame, "GameFontDisableSmall")
    frame.note:SetPoint("BOTTOM", frame, "BOTTOM", 0, 46)
    frame.note:SetText("You can change this later in Settings.")
    c.frame = frame
  end
  function c.Pick(key)
    if frame then frame:Hide() end
    o.onPick(key)
  end
  function c.Show() if not frame then build() end; frame:Show() end
  function c.Hide() if frame then frame:Hide() end end
  function c.IsShown() return frame ~= nil and frame:IsShown() end
  return c
end

return Choice
