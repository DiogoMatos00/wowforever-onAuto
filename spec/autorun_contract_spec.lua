local wow = require("spec.support.wow")

local NAMES = {
    "ToggleAutoRun", "StartAutoRun", "StopAutoRun", "MoveForwardStart",
    "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart", "JumpOrAscendStart",
}
local EVENT_NAMES = { "PLAYER_STOPPED_MOVING", "PLAYER_LEAVING_WORLD", "PLAYER_DEAD", "PLAYER_CONTROL_LOST" }

local frame, hooked, hookCalls, originals, registerCalls, unregisterCalls

-- Loads Core.lua (real SetState) and AutoRun.lua. Runs the login list once.
local function load(opts)
    opts = opts or {}
    hooked, hookCalls, originals = {}, 0, {}
    registerCalls, unregisterCalls = 0, 0
    frame = { events = {} }
    function frame:RegisterEvent(e) registerCalls = registerCalls + 1; self.events[e] = true end
    function frame:UnregisterEvent(e) unregisterCalls = unregisterCalls + 1; self.events[e] = nil end
    function frame:SetScript(_, fn) self.onEvent = fn end
    _G.SlashCmdList = {}
    _G.CreateFrame = function()
        return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end }
    end
    _G.hooksecurefunc = function(name, fn)
        hookCalls = hookCalls + 1
        hooked[name] = fn
    end
    for _, name in ipairs(NAMES) do
        originals[name] = function() end
        _G[name] = originals[name]
    end
    _G.IsPlayerMoving = function() return true end
    _G.issecretvalue = function() return false end
    local ns = {}
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Core.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    _G.CreateFrame = function() return frame end
    ns.db = { showAutorun = opts.show ~= false }
    ns.Display = { refreshes = 0, Refresh = function(self) self.refreshes = self.refreshes + 1 end }
    wow.loadAddonFile("AutoRun.lua", ns)
    if not opts.noLogin then
        for _, fn in ipairs(ns.OnLogin) do fn() end
    end
    return ns
end

local function readSource()
    local f = assert(io.open("AutoRun.lua", "r"))
    local s = f:read("*a")
    f:close()
    return s
end

describe("AutoRun contract (#6)", function()
    local savedMoving, savedSecret
    before_each(function() savedMoving, savedSecret = _G.IsPlayerMoving, _G.issecretvalue end)
    after_each(function() _G.IsPlayerMoving, _G.issecretvalue = savedMoving, savedSecret end)

    it("installs nothing before login", function()
        load({ noLogin = true })
        assert.are.equal(0, hookCalls)
        assert.are.equal(0, registerCalls)
    end)

    it("installs each hook exactly once, even if the login list runs twice", function()
        local ns = load()
        assert.are.equal(#NAMES, hookCalls)
        for _, fn in ipairs(ns.OnLogin) do fn() end
        assert.are.equal(#NAMES, hookCalls)
    end)

    it("never replaces the Blizzard functions", function()
        load()
        for _, name in ipairs(NAMES) do
            assert.are.equal(originals[name], _G[name])
        end
    end)

    it("the source never assigns a global, calls a movement function or uses timers", function()
        local src = readSource():gsub("%-%-[^\n]*", "")
        assert.is_nil(src:find("OnUpdate", 1, true))
        assert.is_nil(src:find("C_Timer", 1, true))
        assert.is_nil(src:find("_G%s*%[[^%]]+%]%s*=[^=]"))
        assert.is_nil(src:find("_G%.[%w_]+%s*=[^=]"))
        assert.is_nil(src:find("setglobal", 1, true))
        for _, name in ipairs(NAMES) do
            -- only allowed use of the names is as keys in the HOOKS table
            assert.is_nil(src:find(name .. "%s*%("), name .. " is called")
        end
        for _, name in ipairs({ "SetBinding", "RunBinding", "MoveForwardStop", "FollowUnit", "ToggleRun" }) do
            assert.is_nil(src:find(name, 1, true), name .. " used")
        end
    end)

    it("hook bodies read no globals, except IsPlayerMoving in the toggle hook", function()
        local ns = load()
        _G.IsPlayerMoving, _G.issecretvalue = nil, nil
        local seen = {}
        setmetatable(_G, { __index = function(_, k) seen[#seen + 1] = tostring(k) end })
        local ok, err = pcall(function()
            hooked.MoveForwardStart()
            hooked.StrafeLeftStart()
            hooked.StartAutoRun()
            frame.onEvent(frame, "PLAYER_DEAD")
        end)
        setmetatable(_G, nil)
        assert.is_true(ok, err)
        assert.are.same({}, seen)
        assert.is_false(ns.state.autorun)

        seen = {}
        setmetatable(_G, { __index = function(_, k) seen[#seen + 1] = tostring(k) end })
        ok, err = pcall(function() hooked.ToggleAutoRun() end)
        setmetatable(_G, nil)
        assert.is_true(ok, err)
        assert.are.same({ "IsPlayerMoving" }, seen)
        assert.is_false(ns.state.autorun)
    end)

    it("the toggle hook reads only IsPlayerMoving and issecretvalue", function()
        local ns = load()
        local seen = {}
        setmetatable(_G, { __index = function(_, k) seen[#seen + 1] = tostring(k) end })
        _G.IsPlayerMoving = function() seen[#seen + 1] = "IsPlayerMoving()" return true end
        local ok, err = pcall(function() hooked.ToggleAutoRun() end)
        setmetatable(_G, nil)
        assert.is_true(ok, err)
        assert.are.same({ "IsPlayerMoving()" }, seen) -- issecretvalue exists, so no lookup miss
        assert.is_true(ns.state.autorun)
    end)

    it("allocates nothing across real state changes through Core.SetState", function()
        local ns = load()
        wow.assertNoAllocations(function()
            hooked.ToggleAutoRun()
            hooked.ToggleAutoRun()
            hooked.StartAutoRun()
            hooked.MoveBackwardStart()
            frame.onEvent(frame, "PLAYER_STOPPED_MOVING")
        end)
        assert.is_true(ns.Display.refreshes > 0)
    end)

    it("refreshes the display only when the state changes", function()
        local ns = load()
        hooked.ToggleAutoRun()
        assert.are.equal(1, ns.Display.refreshes)
        hooked.StartAutoRun()
        hooked.StrafeRightStart()
        assert.are.equal(1, ns.Display.refreshes)
        hooked.StopAutoRun()
        assert.are.equal(2, ns.Display.refreshes)
    end)

    it("ignores unknown events", function()
        local ns = load()
        hooked.ToggleAutoRun()
        frame.onEvent(frame, "SOMETHING_ELSE")
        assert.is_true(ns.state.autorun)
    end)

    it("a stale 'on' after a reload is cleared by PLAYER_STOPPED_MOVING", function()
        local ns = load()
        assert.is_nil(ns.state.autorun)
        -- auto-run was on before the reload; the toggle actually stops it
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
        frame.onEvent(frame, "PLAYER_STOPPED_MOVING")
        assert.is_false(ns.state.autorun)
    end)

    it("does not register or unregister again when the setting does not change", function()
        local ns = load()
        local r, u = registerCalls, unregisterCalls
        ns.AutoRun:SetEnabled(true)
        assert.are.equal(r, registerCalls)
        ns.AutoRun:SetEnabled(false)
        assert.are.equal(r, registerCalls)
        assert.are.equal(u + #EVENT_NAMES, unregisterCalls)
        local u2 = unregisterCalls
        ns.AutoRun:SetEnabled(false)
        assert.are.equal(u2, unregisterCalls)
    end)

    it("treats anything but true as off", function()
        local ns = load()
        for _, v in ipairs({ "yes", 1 }) do
            ns.AutoRun:SetEnabled(v)
            assert.is_nil(next(frame.events))
            assert.is_nil(ns.state.autorun)
        end
        ns.AutoRun:SetEnabled(nil)
        assert.is_nil(next(frame.events))
    end)

    it("kill switch flipped after load still stops SetEnabled from turning on", function()
        local ns = load({ show = false })
        ns.AutoRun.ENABLED = false
        ns.AutoRun:SetEnabled(true)
        assert.is_nil(next(frame.events))
        hooked.ToggleAutoRun()
        assert.is_nil(ns.state.autorun)
    end)

    it("toc lists AutoRun.lua after Core.lua and Display.lua", function()
        local f = assert(io.open("OnAuto.toc", "r"))
        local toc = f:read("*a")
        f:close()
        local core, disp, ar = toc:find("Core.lua", 1, true), toc:find("Display.lua", 1, true), toc:find("AutoRun.lua", 1, true)
        assert.is_truthy(ar)
        assert.is_true(ar > core and ar > disp)
    end)
end)
