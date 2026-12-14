-- Asked once, on the first auction house visit: should Merchant's Eye run full auction house scans
-- itself, or does another addon already do that? The answer is settings.scan.mode (AutoScan.SetMode);
-- Settings > Auction house scans changes it later. Until it is answered Eye only reads others' scans.
local _, ns = ...
local SC = {}
ns.ScanChoice = SC

SC.TEXT = "Merchant's Eye prices items from full auction house scans. It can run one itself when"
  .. " none is recent: at most one every few hours, and never when another addon has just scanned."
  .. "\n\nIf another addon already scans the auction house for you, Eye just reads its scans."
SC.EYE, SC.OTHERS = "Merchant's Eye scans", "Another addon scans"

-- The player's answer, as either button gives it.
function SC.Choose(mode)
  ns.AutoScan.SetMode(mode)
  SC.Hide()
  ns.Print(mode == "eye" and "Merchant's Eye will scan the auction house when no scan is recent (Settings to change)."
    or "Merchant's Eye will only read other addons' scans (Settings to change).")
end

local dialog
local function get()
  dialog = dialog or ns.Choice.New("MerchantsEyeScanChoice", { title = "Auction house scans", text = SC.TEXT,
    a = { "eye", SC.EYE }, b = { "others", SC.OTHERS }, onPick = function(k) SC.Choose(k) end })
  return dialog
end
function SC.Show() get().Show() end
function SC.Hide() if dialog then dialog.Hide() end end
function SC.IsShown() return dialog ~= nil and dialog.IsShown() end

return SC
