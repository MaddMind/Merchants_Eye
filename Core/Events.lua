-- One event frame for the whole addon. Handlers run in pcall; failures go to Diagnostics.
-- Core handlers (ns.On) are registered at once. A module's handlers (ns.Modules.On) wait for
-- Activate, when the saved switches are known, and are only registered if their module is on;
-- an event the frame never registers costs nothing.
local _, ns = ...
local Events = {}
ns.Events = Events

local frame = CreateFrame("Frame")
local handlers = {}   -- event -> { { fn, module } }
local registered = {} -- event -> true once the frame listens for it
local isOn            -- module -> bool, set by Activate

local function register(event)
  if registered[event] then return end
  registered[event] = true
  local ok, err = pcall(frame.RegisterEvent, frame, event) -- an event this client lacks
  if not ok and ns.Diagnostics then ns.Diagnostics.Record("RegisterEvent " .. event, err) end
end

local function runs(h) return h.module == nil or (isOn ~= nil and isOn(h.module)) end

function Events.Add(event, fn, module)
  if not handlers[event] then handlers[event] = {} end
  local h = { fn = fn, module = module }
  table.insert(handlers[event], h)
  if runs(h) then register(event) end
end

-- ns.On("EVENT", fn): a core handler, always on.
function ns.On(event, fn) Events.Add(event, fn, nil) end

function Events.Activate(fn)
  isOn = fn
  for event, list in pairs(handlers) do
    for _, h in ipairs(list) do
      if runs(h) then register(event); break end
    end
  end
end

-- For tests and /meye status: whether the frame listens for an event, and who handles it.
function Events.IsRegistered(event) return registered[event] == true end
function Events.Handlers(event) return handlers[event] or {} end

frame:SetScript("OnEvent", function(_, event, ...)
  for _, h in ipairs(handlers[event] or {}) do
    if runs(h) then
      local ok, err = pcall(h.fn, event, ...)
      if not ok then ns.Diagnostics.Record(event, err) end
    end
  end
end)

return Events
