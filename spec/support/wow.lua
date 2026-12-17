-- Test helpers: a loader that runs addon files like the game does, a few
-- minimal WoW stubs, and an allocation check. Not part of the addon (not in the .toc).
local M = {}

-- Runs an addon file with the arguments the game passes (addon name, shared table).
function M.loadAddonFile(path, ns)
    ns = ns or {}
    local chunk, err = loadfile(path)
    if not chunk then
        error(err, 2)
    end
    chunk("OnAuto", ns)
    return ns
end

-- Minimal stubs: enough for files whose top level only defines functions.
function M.installStubs()
    _G.CreateFrame = function()
        local frame = {}
        function frame.RegisterEvent() end
        function frame.UnregisterEvent() end
        function frame.UnregisterAllEvents() end
        function frame.SetScript() end
        function frame.Show() end
        function frame.Hide() end
        return frame
    end
    _G.C_Timer = {
        After = function() end,
        NewTimer = function() return { Cancel = function() end } end,
        NewTicker = function() return { Cancel = function() end } end,
    }
    _G.hooksecurefunc = function() end
    _G.print = _G.print or function() end
    _G.issecretvalue = function() return false end
end

-- Calls fn n times after one warm-up call with the collector stopped, and fails
-- if the memory in use grew.
function M.assertNoAllocations(fn, n)
    n = n or 100
    -- Collect, then stop the collector before the warm-up call, so anything
    -- the warm-up creates once (interned strings, caches) stays alive and is
    -- not counted again in the measured calls.
    collectgarbage("collect")
    collectgarbage("stop")
    local ok, err = pcall(function()
        fn()
        local before = collectgarbage("count")
        for _ = 1, n do
            fn()
        end
        return collectgarbage("count") - before
    end)
    collectgarbage("restart")
    if not ok then
        error(err, 2)
    end
    local grown = err
    if grown > 0 then
        error(string.format("allocated %.3f KB over %d calls", grown, n), 2)
    end
end

M.installStubs()

return M
