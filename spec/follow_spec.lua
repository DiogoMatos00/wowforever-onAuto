local wow = require("spec.support.wow")

local function loadFollow(failEvents)
    local registered, script = {}, nil
    local frame = {
        RegisterEvent = function(_, e)
            if failEvents and failEvents[e] then
                error("unknown event " .. e)
            end
            registered[e] = true
        end,
        UnregisterEvent = function(_, e) registered[e] = nil end,
        SetScript = function(_, _, fn) script = fn end,
    }
    _G.CreateFrame = function() return frame end
    local ns = { OnLogin = {}, state = {}, db = { showFollow = true } }
    ns.SetState = function(key, value) ns.state[key] = value end
    wow.loadAddonFile("Follow.lua", ns)
    return ns, registered, script
end

local ALL = { "AUTOFOLLOW_BEGIN", "AUTOFOLLOW_END", "PLAYER_LEAVING_WORLD", "PLAYER_DEAD", "PLAYER_CONTROL_LOST" }

describe("Follow", function()
    local ns, registered, script

    before_each(function()
        ns, registered, script = loadFollow()
    end)

    after_each(function()
        _G.CreateFrame = nil
    end)

    it("registers nothing at load", function()
        assert.is_nil(next(registered))
    end)

    it("registers every event when enabled", function()
        ns.Follow:SetEnabled(true)
        for _, e in ipairs(ALL) do
            assert.is_true(registered[e], e)
        end
    end)

    it("sets follow to the name on BEGIN", function()
        script(nil, "AUTOFOLLOW_BEGIN", "Thrall")
        assert.are.equal("Thrall", ns.state.follow)
    end)

    it("ignores a BEGIN without a usable name", function()
        script(nil, "AUTOFOLLOW_BEGIN", nil)
        script(nil, "AUTOFOLLOW_BEGIN", "")
        assert.is_nil(ns.state.follow)
    end)

    it("ignores a secret name", function()
        _G.issecretvalue = function() return true end
        script(nil, "AUTOFOLLOW_BEGIN", "Thrall")
        _G.issecretvalue = function() return false end
        assert.is_nil(ns.state.follow)
    end)

    for _, e in ipairs({ "AUTOFOLLOW_END", "PLAYER_LEAVING_WORLD", "PLAYER_DEAD", "PLAYER_CONTROL_LOST" }) do
        it("clears follow on " .. e, function()
            ns.state.follow = "Thrall"
            script(nil, e)
            assert.is_nil(ns.state.follow)
        end)
    end

    it("unregisters and clears when turned off", function()
        ns.Follow:SetEnabled(true)
        ns.state.follow = "Thrall"
        ns.Follow:SetEnabled(false)
        assert.is_nil(next(registered))
        assert.is_nil(ns.state.follow)
    end)

    it("stays unknown after turning back on", function()
        ns.Follow:SetEnabled(true)
        ns.Follow:SetEnabled(false)
        ns.Follow:SetEnabled(true)
        assert.is_nil(ns.state.follow)
        assert.is_true(registered.AUTOFOLLOW_BEGIN)
    end)

    it("applies showFollow at login", function()
        ns.OnLogin[1]()
        assert.is_true(registered.AUTOFOLLOW_BEGIN)
        ns.Follow:SetEnabled(false)
        ns.db.showFollow = false
        ns.OnLogin[1]()
        assert.is_nil(next(registered))
    end)

    it("survives events missing on the client", function()
        local ns2, reg2 = loadFollow({ PLAYER_CONTROL_LOST = true })
        assert.has_no.errors(function() ns2.Follow:SetEnabled(true) end)
        assert.is_true(reg2.AUTOFOLLOW_BEGIN)
        assert.is_nil(reg2.PLAYER_CONTROL_LOST)
    end)

    it("allocates nothing for an unchanged BEGIN", function()
        local real = ns.SetState
        ns.SetState = function(key, value)
            if ns.state[key] ~= value then real(key, value) end
        end
        wow.assertNoAllocations(function() script(nil, "AUTOFOLLOW_BEGIN", "Thrall") end)
        wow.assertNoAllocations(function() ns.Follow:OnEvent("AUTOFOLLOW_BEGIN", "Thrall") end)
    end)
end)

describe("Follow edge cases", function()
    local ns, script

    before_each(function()
        local _
        ns, _, script = loadFollow()
        _G.issecretvalue = function() return false end
    end)

    after_each(function()
        _G.CreateFrame = nil
        _G.issecretvalue = function() return false end
    end)

    it("ignores a BEGIN whose payload is not a string", function()
        script(nil, "AUTOFOLLOW_BEGIN", 42)
        script(nil, "AUTOFOLLOW_BEGIN", {})
        script(nil, "AUTOFOLLOW_BEGIN", true)
        assert.is_nil(ns.state.follow)
    end)

    it("keeps the current leader when a later BEGIN is secret", function()
        script(nil, "AUTOFOLLOW_BEGIN", "Thrall")
        _G.issecretvalue = function() return true end
        script(nil, "AUTOFOLLOW_BEGIN", "Jaina")
        assert.are.equal("Thrall", ns.state.follow)
    end)

    it("works on a client without issecretvalue", function()
        _G.issecretvalue = nil
        assert.has_no.errors(function() script(nil, "AUTOFOLLOW_BEGIN", "Thrall") end)
        assert.are.equal("Thrall", ns.state.follow)
    end)

    it("switches leader on a new BEGIN", function()
        script(nil, "AUTOFOLLOW_BEGIN", "Thrall")
        script(nil, "AUTOFOLLOW_BEGIN", "Jaina")
        assert.are.equal("Jaina", ns.state.follow)
    end)

    it("registers once when enabled twice", function()
        local calls = 0
        local frame = _G.CreateFrame()
        local real = frame.RegisterEvent
        frame.RegisterEvent = function(...) calls = calls + 1 return real(...) end
        ns.Follow:SetEnabled(true)
        ns.Follow:SetEnabled(true)
        assert.are.equal(5, calls)
    end)

    it("does not touch the state when disabled while already disabled", function()
        ns.state.follow = "Thrall"
        ns.Follow:SetEnabled(false)
        assert.are.equal("Thrall", ns.state.follow)
    end)

    it("refreshes the display only when the follow state changes", function()
        local refreshes = 0
        _G.CreateFrame = function()
            return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end }
        end
        _G.SlashCmdList = {}
        local core = wow.loadAddonFile("Core.lua", { L = {} })
        _G.SlashCmdList = nil
        _G.SLASH_ONAUTO1 = nil
        core.Display = { Refresh = function() refreshes = refreshes + 1 end }
        core.SetState("follow", "Thrall")
        core.SetState("follow", "Thrall")
        core.SetState("follow", nil)
        core.SetState("follow", nil)
        assert.are.equal(2, refreshes)
    end)

    it("allocates nothing for a clear event when already clear", function()
        ns.SetState = function(key, value)
            if ns.state[key] ~= value then ns.state[key] = value end
        end
        wow.assertNoAllocations(function() script(nil, "AUTOFOLLOW_END") end)
        wow.assertNoAllocations(function() script(nil, "PLAYER_LEAVING_WORLD") end)
    end)
end)
