-- One event frame for the whole addon. Handlers run in pcall; failures are recorded, not thrown.
local _, ns = ...

local frame = CreateFrame("Frame")
local handlers = {}
local errors, seen = {}, {}

function ns.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    local ok, err = pcall(frame.RegisterEvent, frame, event) -- an event this client lacks
    if not ok then ns.RecordError("RegisterEvent " .. event, err) end
  end
  table.insert(handlers[event], fn)
end

function ns.RecordError(where, err)
  local key = tostring(where) .. ": " .. tostring(err)
  if seen[key] then return end
  seen[key] = true
  errors[#errors + 1] = key
  if #errors > 20 then table.remove(errors, 1) end
end

function ns.Errors() return errors end

frame:SetScript("OnEvent", function(_, event, ...)
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, event, ...)
    if not ok then ns.RecordError(event, err) end
  end
end)
