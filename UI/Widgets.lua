-- Small layout helpers shared by Merchant's Eye windows. Every element gets a parent and
-- explicit anchors; widths come from the parent so nothing is placed by absolute screen offsets.
local _, ns = ...
local W = {}
ns.Widgets = W

W.PAD = 12      -- inner padding of a panel
W.LINE = 16     -- height of one text row
W.GAP = 4       -- gap between columns

-- A panel with a solid background (opacity from settings, 1 = fully solid) and a tooltip border,
-- so names and text behind it never show through.
function W.Panel(name, parent)
  local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
  f:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.06, 0.06, 0.08, ns.db.settings.appearance.opacity or 1)
  f:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
  return f
end

function W.Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

-- A label on the left and a value on the right, sharing one line of the parent's width.
-- Returns a row object; row:Set(label, value, r, g, b) and row:SetShown(bool). Rows are stacked
-- with W.Stack so a hidden row gives its height back.
function W.ValueRow(parent)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(W.LINE)
  row.label = W.Text(row, "GameFontHighlightSmall", "LEFT")
  row.value = W.Text(row, "GameFontHighlightSmall", "RIGHT")
  row.value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
  row.label:SetPoint("RIGHT", row.value, "LEFT", -W.GAP, 0)
  function row:Set(label, value, r, g, b)
    self.label:SetText(label)
    self.value:SetText(value or "")
    self.value:SetTextColor(r or 1, g or 1, b or 1)
  end
  return row
end

-- Lays out children top to bottom inside parent at full width; hidden children take no space.
-- items: array of frames, each with a height (or .stackHeight). Returns the total height.
function W.Stack(parent, items, top, spacing)
  local y = top or 0
  spacing = spacing or 0
  for _, item in ipairs(items) do
    if item:IsShown() then
      item:ClearAllPoints()
      item:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
      item:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, -y)
      y = y + (item.stackHeight or item:GetHeight()) + spacing
    end
  end
  return y
end

function W.Button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetText(text)
  b:SetSize(width, 22)
  b:SetScript("OnClick", onClick)
  return b
end

function W.Check(parent, text, onClick)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = W.Text(c, "GameFontHighlightSmall")
  c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
  c.label:SetText(text)
  c:SetScript("OnClick", onClick)
  return c
end

-- A vertically scrolling content area filling `parent` inside the given insets. Returns
-- scrollFrame, content; set content's height after layout and the scrollbar appears only when
-- the content is taller than the view.
function W.Scroll(parent, left, top, right, bottom)
  local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", parent, "TOPLEFT", left, -top)
  sf:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -right, bottom)
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(1, 1)
  sf:SetScrollChild(content)
  sf:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
  return sf, content
end

return W
