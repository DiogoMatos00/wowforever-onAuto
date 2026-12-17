local wow = require("spec.support.wow")

local BINDING_NAMES = {
    "ToggleAutoRun", "StartAutoRun", "StopAutoRun", "MoveForwardStart",
    "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart", "JumpOrAscendStart",
}

local frame, hooked, setStateCalls
local playerMoving, secretFlag, moveCalls, secretChecked
local savedGlobals = {}
local STUBBED = { "IsPlayerMoving", "issecretvalue" }

before_each(function()
    for _, k in ipairs(STUBBED) do savedGlobals[k] = _G[k] end
end)
after_each(function()
    for _, k in ipairs(STUBBED) do _G[k] = savedGlobals[k] end
end)

local function load(opts)
    opts = opts or {}
    hooked = {}
    setStateCalls = 0
    playerMoving, secretFlag, moveCalls, secretChecked = true, false, 0, 0
    _G.IsPlayerMoving = function()
        moveCalls = moveCalls + 1
        return playerMoving
    end
    _G.issecretvalue = function()
        secretChecked = secretChecked + 1
        return secretFlag
    end
    frame = { events = {}, registered = 0 }
    function frame:RegisterEvent(e)
        if not self.events[e] then
            self.events[e] = true
            self.registered = self.registered + 1
        end
    end
    function frame:UnregisterEvent(e)
        if self.events[e] then
            self.events[e] = nil
            self.registered = self.registered - 1
        end
    end
    function frame:SetScript(_, fn) self.onEvent = fn end
    _G.CreateFrame = function() return frame end
    _G.hooksecurefunc = function(name, fn) hooked[name] = fn end
    for _, name in ipairs(BINDING_NAMES) do
        if opts.missing and opts.missing[name] then
            _G[name] = nil
        else
            _G[name] = function() end
        end
    end

    local ns = { OnLogin = {}, state = {} }
    ns.SetState = function(key, value)
        setStateCalls = setStateCalls + 1
        ns.state[key] = value
    end
    if not opts.nodb then
        ns.db = { showAutorun = opts.show ~= false }
    end
    for _, file in ipairs({ "Locale.lua", "Defaults.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    ns.AutoRun = nil
    wow.loadAddonFile("AutoRun.lua", ns)
    if opts.kill then
        ns.AutoRun.ENABLED = false
    end
    for _, fn in ipairs(ns.OnLogin) do
        fn()
    end
    return ns
end

describe("AutoRun.Reduce", function()
    local Reduce
    before_each(function()
        Reduce = load().AutoRun.Reduce
    end)

    it("toggle turns on only when moving, from nil and false", function()
        assert.is_true(Reduce(nil, "toggle", true))
        assert.is_true(Reduce(false, "toggle", true))
    end)

    it("toggle while on always turns off, whatever moving says", function()
        for _, moving in ipairs({ true, false }) do
            assert.is_false(Reduce(true, "toggle", moving))
        end
        assert.is_false(Reduce(true, "toggle"))
    end)

    it("toggle while not moving stays off", function()
        for _, cur in ipairs({ false, true }) do
            assert.is_false(Reduce(cur, "toggle", false))
        end
        assert.is_false(Reduce(nil, "toggle", false))
        assert.is_false(Reduce(nil, "toggle"))
        assert.is_false(Reduce(false, "toggle", "yes"))
    end)

    it("start gives true from every state", function()
        for _, cur in ipairs({ true, false }) do
            assert.is_true(Reduce(cur, "start"))
        end
        assert.is_true(Reduce(nil, "start"))
    end)

    for _, input in ipairs({ "stop", "forward", "backward", "stopped_moving",
        "leaving_world", "dead", "control_lost" }) do
        it(input .. " gives false from every state", function()
            assert.is_false(Reduce(true, input))
            assert.is_false(Reduce(false, input))
            assert.is_false(Reduce(nil, input))
        end)
    end

    for _, input in ipairs({ "strafe", "jump", "something_else" }) do
        it(input .. " leaves the state unchanged", function()
            assert.is_true(Reduce(true, input))
            assert.is_false(Reduce(false, input))
            assert.is_nil(Reduce(nil, input))
        end)
    end
end)

describe("AutoRun wiring", function()
    it("hooks every binding function that exists, and skips missing ones", function()
        load({ missing = { StopAutoRun = true, JumpOrAscendStart = true } })
        for _, name in ipairs(BINDING_NAMES) do
            if name == "StopAutoRun" or name == "JumpOrAscendStart" then
                assert.is_nil(hooked[name])
            else
                assert.is_function(hooked[name])
            end
        end
    end)

    it("starts hidden and drives the state from the hooks", function()
        local ns = load()
        assert.is_nil(ns.state.autorun)
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
        hooked.StrafeLeftStart()
        hooked.JumpOrAscendStart()
        assert.is_true(ns.state.autorun)
        hooked.MoveForwardStart()
        assert.is_false(ns.state.autorun)
        hooked.StartAutoRun()
        assert.is_true(ns.state.autorun)
        hooked.StopAutoRun()
        assert.is_false(ns.state.autorun)
        hooked.ToggleAutoRun()
        hooked.MoveBackwardStart()
        assert.is_false(ns.state.autorun)
    end)

    it("registers the four events only while enabled", function()
        local ns = load()
        assert.are.equal(4, frame.registered)
        ns.AutoRun:SetEnabled(false)
        assert.are.equal(0, frame.registered)
        ns.AutoRun:SetEnabled(true)
        assert.are.equal(4, frame.registered)
        for _, e in ipairs({ "PLAYER_STOPPED_MOVING", "PLAYER_LEAVING_WORLD",
            "PLAYER_DEAD", "PLAYER_CONTROL_LOST" }) do
            assert.is_true(frame.events[e])
        end
    end)

    it("events clear the state", function()
        local ns = load()
        for _, e in ipairs({ "PLAYER_STOPPED_MOVING", "PLAYER_LEAVING_WORLD",
            "PLAYER_DEAD", "PLAYER_CONTROL_LOST" }) do
            hooked.ToggleAutoRun()
            assert.is_true(ns.state.autorun)
            frame.onEvent(frame, e)
            assert.is_false(ns.state.autorun)
        end
    end)

    it("stays off at login when showAutorun is off, and ignores hooks", function()
        local ns = load({ show = false })
        assert.are.equal(0, frame.registered)
        local calls = setStateCalls
        hooked.ToggleAutoRun()
        assert.is_nil(ns.state.autorun)
        assert.are.equal(calls, setStateCalls)
    end)

    it("clears the state and ignores hooks once disabled", function()
        local ns = load()
        hooked.ToggleAutoRun()
        ns.AutoRun:SetEnabled(false)
        assert.is_nil(ns.state.autorun)
        local calls = setStateCalls
        hooked.ToggleAutoRun()
        frame.onEvent(frame, "PLAYER_DEAD")
        assert.are.equal(calls, setStateCalls)
        ns.AutoRun:SetEnabled(true)
        assert.is_nil(ns.state.autorun)
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
    end)

    it("event order from the game: started, hook, stopped, hook (#20)", function()
        local ns = load()
        playerMoving = true
        frame.onEvent(frame, "PLAYER_STOPPED_MOVING") -- nothing to clear yet
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
        -- second press: stop event first, then the hook after the client applied it
        playerMoving = false
        frame.onEvent(frame, "PLAYER_STOPPED_MOVING")
        assert.is_false(ns.state.autorun)
        hooked.ToggleAutoRun()
        assert.is_false(ns.state.autorun)
    end)

    it("hook before the stop event: icon off after the hook and stays off", function()
        local ns = load()
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
        hooked.ToggleAutoRun() -- client still reports movement
        assert.is_false(ns.state.autorun)
        playerMoving = false
        frame.onEvent(frame, "PLAYER_STOPPED_MOVING")
        assert.is_false(ns.state.autorun)
    end)

    it("toggle while on turns off even if the client reports no movement", function()
        local ns = load()
        hooked.ToggleAutoRun()
        playerMoving = false
        hooked.ToggleAutoRun()
        assert.is_false(ns.state.autorun)
    end)

    it("toggle while not moving stays off", function()
        local ns = load()
        playerMoving = false
        hooked.ToggleAutoRun()
        assert.is_false(ns.state.autorun)
        hooked.ToggleAutoRun()
        assert.is_false(ns.state.autorun)
    end)

    it("a missing IsPlayerMoving counts as not moving", function()
        local ns = load()
        _G.IsPlayerMoving = nil
        assert.has_no.errors(function() hooked.ToggleAutoRun() end)
        assert.is_false(ns.state.autorun)
    end)

    it("a secret IsPlayerMoving result counts as not moving and is checked first", function()
        local ns = load()
        -- the value would read as true if it were compared before the secret check
        playerMoving, secretFlag = true, true
        assert.has_no.errors(function() hooked.ToggleAutoRun() end)
        assert.is_false(ns.state.autorun)
        assert.is_true(secretChecked > 0)
        assert.are.equal(1, moveCalls)
    end)

    it("works when issecretvalue does not exist", function()
        local ns = load()
        _G.issecretvalue = nil
        hooked.ToggleAutoRun()
        assert.is_true(ns.state.autorun)
    end)

    it("the other hooks do not ask whether the player is moving", function()
        load()
        hooked.StartAutoRun()
        hooked.MoveForwardStart()
        hooked.StrafeLeftStart()
        assert.are.equal(0, moveCalls)
    end)

    it("allocates nothing when the toggle hook leaves the state unchanged", function()
        local ns = load()
        playerMoving = false
        hooked.ToggleAutoRun()
        assert.is_false(ns.state.autorun)
        local calls = setStateCalls
        wow.assertNoAllocations(function()
            hooked.ToggleAutoRun()
        end)
        assert.is_true(setStateCalls > calls)
    end)

    it("does not hook or register anything when the kill switch is off", function()
        local ns = load({ kill = true })
        assert.are.equal(0, frame.registered)
        assert.is_nil(next(hooked))
        ns.AutoRun:SetEnabled(true)
        assert.are.equal(0, frame.registered)
    end)

    it("survives a missing db at login", function()
        local ns = load({ nodb = true })
        assert.are.equal(0, frame.registered)
        hooked.ToggleAutoRun()
        assert.is_nil(ns.state.autorun)
    end)

    it("allocates nothing on unchanged state", function()
        load()
        hooked.ToggleAutoRun()
        wow.assertNoAllocations(function()
            hooked.StrafeLeftStart()
            hooked.JumpOrAscendStart()
            frame.onEvent(frame, "PLAYER_LEAVING_WORLD")
            hooked.StopAutoRun()
        end)
    end)
end)
