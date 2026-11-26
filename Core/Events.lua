-- One event frame for the whole addon. Handlers run in pcall; failures go to Diagnostics.
local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}

-- ns.On("EVENT", fn): one frame, one registration per event, many handlers.
function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, event, ...)
    if not ok then ns.Diagnostics.Record(event, err) end
  end
end)

