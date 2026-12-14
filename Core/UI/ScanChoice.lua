-- Asked once, on the first auction house visit: should Merchant's Eye run full auction house scans
-- itself, or does another addon already do that? The answer is settings.scan.mode (AutoScan.SetMode);
-- Settings > Auction house scans changes it later. Until it is answered Eye only reads others' scans.
local _, ns = ...
local SC = {}
ns.ScanChoice = SC

local W = ns.Widgets
local frame

SC.TEXT = "Merchant's Eye prices items from full auction house scans. It can run one itself when"
  .. " none is recent: at most one every few hours, and never when another addon has just scanned."
  .. "\n\nIf another addon already scans the auction house for you, Eye just reads its scans."
SC.EYE, SC.OTHERS = "Merchant's Eye scans", "Another addon scans"

-- The player's answer, as either button gives it.
function SC.Choose(mode)
  ns.AutoScan.SetMode(mode)
  if frame then frame:Hide() end
  ns.Print(mode == "eye" and "Merchant's Eye will scan the auction house when no scan is recent (Settings to change)."
    or "Merchant's Eye will only read other addons' scans (Settings to change).")
end

local function build()
  frame = W.Panel("MerchantsEyeScanChoice", UIParent)
  frame:SetSize(400, 196)
  frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  local h = W.Header(frame, 40, { title = "Auction house scans", emblem = 24, emblemX = 22, textX = 40, textY = 13,
    onClose = function() frame:Hide() end })
  frame.header = h
  frame.text = W.Text(frame, "GameFontHighlight")
  frame.text:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -52)
  frame.text:SetPoint("RIGHT", frame, "RIGHT", -18, 0)
  frame.text:SetJustifyH("LEFT")
  if frame.text.SetWordWrap then frame.text:SetWordWrap(true) end
  frame.text:SetText(SC.TEXT)
  local pick = SC.Choose
  frame.eye = W.Button(frame, SC.EYE, 170, function() pick("eye") end)
  frame.eye:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 16)
  frame.others = W.Button(frame, SC.OTHERS, 170, function() pick("others") end)
  frame.others:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -18, 16)
  frame.note = W.Text(frame, "GameFontDisableSmall")
  frame.note:SetPoint("BOTTOM", frame, "BOTTOM", 0, 46)
  frame.note:SetText("You can change this later in Settings.")
end

function SC.Show()
  if not frame then build() end
  frame:Show()
end
function SC.Hide() if frame then frame:Hide() end end
function SC.IsShown() return frame ~= nil and frame:IsShown() end

return SC
