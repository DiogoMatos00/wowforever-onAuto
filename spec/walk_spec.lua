local wow = require("spec.support.wow")

-- Walk.lua against stubbed game functions.
local env

local function setup()
    env = {
        combat = false, moving = false, swimming = false, flying = false,
        speeds = { 7, 7, 14, 4.7 }, -- current, run, flight, swim
        tickers = {}, hookCalls = 0, hooked = nil,
        events = {}, states = {}, secret = {},
    }
    local frame = {
        RegisterEvent = function(_, e) env.events[e] = true end,
        UnregisterEvent = function(_, e) env.events[e] = nil end,
        SetScript = function(_, name, fn) env[name] = fn end,
    }
    _G.CreateFrame = function() return frame end
    _G.InCombatLockdown = function() return env.combat end
    _G.IsPlayerMoving = function() return env.moving end
    _G.IsSwimming = function() return env.swimming end
    _G.IsFlying = function() return env.flying end
    _G.GetUnitSpeed = function()
        local s = env.speeds
        return s[1], s[2], s[3], s[4]
    end
    _G.issecretvalue = function(v) return env.secret[v] == true end
    _G.canaccessvalue = nil
    _G.ToggleRun = function() end
    _G.hooksecurefunc = function(name, fn)
        env.hooked = fn
        env.hookCalls = env.hookCalls + 1
        assert.are.equal("ToggleRun", name)
    end
    _G.C_Timer = {
        NewTicker = function(seconds, fn)
            local t = { seconds = seconds, fn = fn, cancelled = false }
            t.Cancel = function(self) self.cancelled = true end
            env.tickers[#env.tickers + 1] = t
            return t
        end,
    }
    local ns = { OnLogin = {}, state = {}, db = { showWalk = true } }
    ns.SetState = function(key, value)
        ns.state[key] = value
    end
    wow.loadAddonFile("Walk.lua", ns)
    return ns
end

local function fire(event)
    env.OnEvent(nil, event)
end

local function live()
    local n = 0
    for _, t in ipairs(env.tickers) do
        if not t.cancelled then
            n = n + 1
        end
    end
    return n
end

describe("Walk", function()
    local ns

    before_each(function()
        ns = setup()
    end)

    after_each(function()
        for _, name in ipairs({ "CreateFrame", "InCombatLockdown", "IsPlayerMoving", "IsSwimming",
            "IsFlying", "GetUnitSpeed", "canaccessvalue", "ToggleRun", "C_Timer" }) do
            _G[name] = nil
        end
        wow.installStubs()
    end)

    describe("Classify", function()
        it("calls a speed at or under 45% of the reference walking", function()
            assert.is_true(ns.Walk.Classify(9, 20))
            assert.is_true(ns.Walk.Classify(3.1, 7))
        end)

        it("calls a speed at or over 85% of the reference running", function()
            assert.is_false(ns.Walk.Classify(17, 20))
            assert.is_false(ns.Walk.Classify(7, 7))
            assert.is_false(ns.Walk.Classify(14, 7))
        end)

        it("cannot tell between the two ratios", function()
            assert.is_nil(ns.Walk.Classify(9.01, 20))
            assert.is_nil(ns.Walk.Classify(16.99, 20))
        end)

        it("keeps the last state for backwards movement (about 0.64)", function()
            assert.is_nil(ns.Walk.Classify(7 * 0.64, 7))
        end)

        it("cannot tell when standing still", function()
            assert.is_nil(ns.Walk.Classify(0, 7))
        end)

        it("cannot tell with missing or non-positive values", function()
            assert.is_nil(ns.Walk.Classify(nil, 7))
            assert.is_nil(ns.Walk.Classify(3, nil))
            assert.is_nil(ns.Walk.Classify(3, 0))
            assert.is_nil(ns.Walk.Classify(3, -1))
            assert.is_nil(ns.Walk.Classify(-1, 7))
        end)

        it("reads the ratios from the constants", function()
            ns.Walk.WALK_RATIO = 0.7
            assert.is_true(ns.Walk.Classify(0.64 * 7, 7))
        end)
    end)

    describe("Reference", function()
        it("uses swim speed while swimming", function()
            assert.are.equal(3, ns.Walk.Reference(true, false, 1, 2, 3))
            assert.are.equal(3, ns.Walk.Reference(true, true, 1, 2, 3))
        end)

        it("uses flight speed while flying", function()
            assert.are.equal(2, ns.Walk.Reference(false, true, 1, 2, 3))
        end)

        it("uses run speed otherwise", function()
            assert.are.equal(1, ns.Walk.Reference(false, false, 1, 2, 3))
        end)
    end)

    describe("Check", function()
        it("sets walking and running from the speeds", function()
            env.speeds = { 3, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_true(ns.state.walk)
            env.speeds = { 7, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_false(ns.state.walk)
        end)

        it("compares against swim speed while swimming", function()
            env.swimming = true
            env.speeds = { 4.7, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_false(ns.state.walk)
        end)

        it("compares against flight speed while flying", function()
            env.flying = true
            env.speeds = { 6, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_true(ns.state.walk)
        end)

        it("keeps the last state when the classifier cannot tell", function()
            ns.state.walk = true
            env.speeds = { 4.5, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_true(ns.state.walk)
        end)

        it("does nothing in combat", function()
            env.combat = true
            ns.Walk.Check()
            assert.is_nil(ns.state.walk)
        end)

        local function sentinel()
            local boom = function() error("secret value was used") end
            return setmetatable({}, {
                __lt = boom, __le = boom, __eq = boom, __add = boom, __sub = boom,
                __mul = boom, __div = boom, __unm = boom, __concat = boom,
            })
        end

        it("skips a secret current speed without touching it", function()
            local s = sentinel()
            env.secret[s] = true
            env.speeds = { s, 7, 14, 4.7 }
            ns.state.walk = true
            assert.has_no.errors(ns.Walk.Check)
            assert.is_true(ns.state.walk)
        end)

        it("skips a secret reference speed without touching it", function()
            local s = sentinel()
            env.secret[s] = true
            env.speeds = { 3, s, 14, 4.7 }
            ns.state.walk = false
            assert.has_no.errors(ns.Walk.Check)
            assert.is_false(ns.state.walk)
        end)

        it("only checks the chosen reference", function()
            local s = sentinel()
            env.secret[s] = true
            env.swimming = true
            env.speeds = { 4.7, s, s, 4.7 } -- run and flight secret, swim readable
            assert.has_no.errors(ns.Walk.Check)
            assert.is_false(ns.state.walk)
        end)

        it("skips values canaccessvalue refuses", function()
            local s = sentinel()
            _G.canaccessvalue = function(v) return v ~= s end
            env.speeds = { s, 7, 14, 4.7 }
            assert.has_no.errors(ns.Walk.Check)
            assert.is_nil(ns.state.walk)
        end)

        it("works when issecretvalue does not exist", function()
            _G.issecretvalue = nil
            env.speeds = { 3, 7, 14, 4.7 }
            ns.Walk.Check()
            assert.is_true(ns.state.walk)
        end)
    end)

    describe("SetEnabled", function()
        it("registers the four events and nothing else while on", function()
            ns.Walk:SetEnabled(true)
            local n = 0
            for _ in pairs(env.events) do n = n + 1 end
            assert.are.equal(4, n)
            assert.is_true(env.events.PLAYER_STARTED_MOVING)
            assert.is_true(env.events.PLAYER_REGEN_ENABLED)
        end)

        it("registers nothing and starts no timer while off", function()
            assert.is_nil(next(env.events))
            assert.are.equal(0, #env.tickers)
        end)

        it("clears events, ticker and state when turned off", function()
            ns.Walk:SetEnabled(true)
            ns.state.walk = true
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(1, live())
            ns.Walk:SetEnabled(false)
            assert.are.equal(0, live())
            assert.is_nil(next(env.events))
            assert.is_nil(ns.state.walk)
        end)

        it("starts at once when enabled while moving", function()
            env.moving = true
            env.speeds = { 3, 7, 14, 4.7 }
            ns.Walk:SetEnabled(true)
            assert.are.equal(1, live())
            assert.is_true(ns.state.walk)
        end)

        it("does not start when enabled in combat", function()
            env.moving, env.combat = true, true
            ns.Walk:SetEnabled(true)
            assert.are.equal(0, #env.tickers)
        end)

        it("enables from the login hook and installs the hook once", function()
            ns.OnLogin[1]()
            assert.is_true(env.events.PLAYER_STARTED_MOVING)
            assert.are.equal(1, env.hookCalls)
            ns.OnLogin[1]()
            assert.are.equal(1, env.hookCalls)
        end)

        it("stays off at login when showWalk is off", function()
            ns.db.showWalk = false
            ns.OnLogin[1]()
            assert.is_nil(next(env.events))
        end)

        it("skips the hook when ToggleRun does not exist", function()
            _G.ToggleRun = nil
            ns.OnLogin[1]()
            assert.are.equal(0, env.hookCalls)
        end)

        it("starts with an unknown state", function()
            ns.OnLogin[1]()
            assert.is_nil(ns.state.walk)
        end)
    end)

    describe("ticker lifecycle", function()
        before_each(function()
            ns.Walk:SetEnabled(true)
        end)

        it("checks once and starts a 0.5 s ticker on moving", function()
            env.speeds = { 3, 7, 14, 4.7 }
            fire("PLAYER_STARTED_MOVING")
            assert.is_true(ns.state.walk)
            assert.are.equal(1, #env.tickers)
            assert.are.equal(0.5, env.tickers[1].seconds)
        end)

        it("never runs more than one ticker", function()
            fire("PLAYER_STARTED_MOVING")
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(1, live())
        end)

        it("cancels on stopping", function()
            fire("PLAYER_STARTED_MOVING")
            fire("PLAYER_STOPPED_MOVING")
            assert.are.equal(0, live())
        end)

        it("starts a new ticker for the next movement", function()
            fire("PLAYER_STARTED_MOVING")
            fire("PLAYER_STOPPED_MOVING")
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(1, live())
            assert.are.equal(2, #env.tickers)
        end)

        it("cancels when combat starts and keeps the last state", function()
            env.speeds = { 3, 7, 14, 4.7 }
            fire("PLAYER_STARTED_MOVING")
            env.combat = true
            fire("PLAYER_REGEN_DISABLED")
            assert.are.equal(0, live())
            assert.is_true(ns.state.walk)
        end)

        it("does not start while in combat", function()
            env.combat = true
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(0, #env.tickers)
        end)

        it("resumes after combat only if still moving", function()
            fire("PLAYER_REGEN_ENABLED")
            assert.are.equal(0, #env.tickers)
            env.moving = true
            fire("PLAYER_REGEN_ENABLED")
            assert.are.equal(1, live())
        end)

        it("the ticker updates the state from new speeds", function()
            env.speeds = { 7, 7, 14, 4.7 }
            fire("PLAYER_STARTED_MOVING")
            assert.is_false(ns.state.walk)
            env.speeds = { 3, 7, 14, 4.7 }
            env.tickers[1].fn()
            assert.is_true(ns.state.walk)
        end)
    end)

    describe("ToggleRun hook", function()
        before_each(function()
            ns.OnLogin[1]()
        end)

        it("flips true and false", function()
            ns.state.walk = true
            env.hooked()
            assert.is_false(ns.state.walk)
            env.hooked()
            assert.is_true(ns.state.walk)
        end)

        it("leaves an unknown state unknown", function()
            env.hooked()
            assert.is_nil(ns.state.walk)
        end)

        it("returns at once while the indicator is off", function()
            ns.state.walk = true
            ns.Walk:SetEnabled(false)
            ns.state.walk = true
            env.hooked()
            assert.is_true(ns.state.walk)
        end)
    end)

    describe("performance", function()
        it("allocates nothing per tick", function()
            env.speeds = { 7, 7, 14, 4.7 }
            wow.assertNoAllocations(ns.Walk.Check, 200)
            env.speeds = { 3, 7, 14, 4.7 }
            wow.assertNoAllocations(ns.Walk.Check, 200)
        end)
    end)

    describe("verification: boundaries, secrets and lifecycle edges", function()
        local function sentinel()
            local boom = function() error("secret value was used") end
            return setmetatable({}, {
                __lt = boom, __le = boom, __eq = boom, __add = boom, __sub = boom,
                __mul = boom, __div = boom, __unm = boom, __concat = boom,
                __call = boom, __index = boom,
            })
        end

        it("classifies the exact ratio boundaries with the reference computed the same way", function()
            for _, ref in ipairs({ 7, 14, 4.7, 20, 2.5, 100 }) do
                assert.is_true(ns.Walk.Classify(ref * ns.Walk.WALK_RATIO, ref))
                assert.is_false(ns.Walk.Classify(ref * ns.Walk.RUN_RATIO, ref))
            end
        end)

        it("treats just outside the boundaries as unknown", function()
            assert.is_nil(ns.Walk.Classify(7 * 0.45 + 1e-6, 7))
            assert.is_nil(ns.Walk.Classify(7 * 0.85 - 1e-6, 7))
        end)

        it("skips a secret reference when swimming, even if the run speed is readable", function()
            local s = sentinel()
            env.secret[s] = true
            env.swimming = true
            env.speeds = { 4.7, 7, 14, s }
            ns.state.walk = true
            assert.has_no.errors(ns.Walk.Check)
            assert.is_true(ns.state.walk)
        end)

        it("skips a secret flight speed while flying", function()
            local s = sentinel()
            env.secret[s] = true
            env.flying = true
            env.speeds = { 14, 7, s, 4.7 }
            assert.has_no.errors(ns.Walk.Check)
            assert.is_nil(ns.state.walk)
        end)

        it("skips when canaccessvalue refuses only the reference", function()
            local s = sentinel()
            _G.canaccessvalue = function(v) return v ~= s end
            env.speeds = { 3, s, 14, 4.7 }
            assert.has_no.errors(ns.Walk.Check)
            assert.is_nil(ns.state.walk)
        end)

        it("skips when both values are secret", function()
            local a, b = sentinel(), sentinel()
            env.secret[a], env.secret[b] = true, true
            env.speeds = { a, b, b, b }
            assert.has_no.errors(ns.Walk.Check)
            assert.is_nil(ns.state.walk)
        end)

        it("does not read the speeds in combat", function()
            local reads = 0
            _G.GetUnitSpeed = function() reads = reads + 1 return 3, 7, 14, 4.7 end
            env.combat = true
            ns.Walk.Check()
            assert.are.equal(0, reads)
        end)

        it("a ticker tick in combat changes nothing", function()
            ns.Walk:SetEnabled(true)
            env.speeds = { 3, 7, 14, 4.7 }
            fire("PLAYER_STARTED_MOVING")
            env.combat = true
            env.speeds = { 7, 7, 14, 4.7 }
            env.tickers[1].fn()
            assert.is_true(ns.state.walk)
        end)

        it("the ticker runs the one shared check function, not a per-tick closure", function()
            ns.Walk:SetEnabled(true)
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(ns.Walk.Check, env.tickers[1].fn)
        end)

        it("does not start a second ticker when combat ends while one runs", function()
            ns.Walk:SetEnabled(true)
            env.moving = true
            fire("PLAYER_STARTED_MOVING")
            fire("PLAYER_REGEN_ENABLED")
            assert.are.equal(1, live())
            assert.are.equal(1, #env.tickers)
        end)

        it("stopping without a ticker is harmless", function()
            ns.Walk:SetEnabled(true)
            assert.has_no.errors(function() fire("PLAYER_STOPPED_MOVING") end)
            assert.has_no.errors(function() fire("PLAYER_REGEN_DISABLED") end)
        end)

        it("enabling twice registers once and starts one ticker", function()
            env.moving = true
            ns.Walk:SetEnabled(true)
            ns.Walk:SetEnabled(true)
            assert.are.equal(1, #env.tickers)
        end)

        it("turning off in combat still clears everything", function()
            ns.Walk:SetEnabled(true)
            fire("PLAYER_STARTED_MOVING")
            ns.state.walk = true
            env.combat = true
            ns.Walk:SetEnabled(false)
            assert.are.equal(0, live())
            assert.is_nil(ns.state.walk)
            assert.is_nil(next(env.events))
        end)

        it("can be turned on again after off and starts a fresh ticker", function()
            ns.Walk:SetEnabled(true)
            fire("PLAYER_STARTED_MOVING")
            ns.Walk:SetEnabled(false)
            ns.Walk:SetEnabled(true)
            fire("PLAYER_STARTED_MOVING")
            assert.are.equal(1, live())
            assert.are.equal(2, #env.tickers)
        end)

        it("an event arriving after turn-off does not restart anything", function()
            ns.Walk:SetEnabled(true)
            ns.Walk:SetEnabled(false)
            ns.state.walk = nil
            fire("PLAYER_STOPPED_MOVING")
            assert.are.equal(0, live())
        end)

        it("the hook does nothing after being turned off and works again once on", function()
            ns.OnLogin[1]()
            ns.state.walk = true
            ns.Walk:SetEnabled(false)
            ns.state.walk = false
            env.hooked()
            assert.is_false(ns.state.walk)
            ns.Walk:SetEnabled(true)
            env.hooked()
            assert.is_true(ns.state.walk)
        end)

        it("allocates nothing per tick when a value is secret", function()
            local s = sentinel()
            env.secret[s] = true
            env.speeds = { s, 7, 14, 4.7 }
            wow.assertNoAllocations(ns.Walk.Check, 200)
        end)

        it("allocates nothing per tick in combat", function()
            env.combat = true
            wow.assertNoAllocations(ns.Walk.Check, 200)
        end)
    end)
end)
