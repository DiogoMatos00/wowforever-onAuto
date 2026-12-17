local wow = require("spec.support.wow")

local function load(withRegistry)
    local calls = {}
    _G.EventRegistry = nil
    if withRegistry then
        _G.EventRegistry = {
            RegisterCallback = function(_, event, func, owner)
                calls[#calls + 1] = { event = event, func = func, owner = owner }
            end,
        }
    end
    local ns = { OnLogin = {}, state = {} }
    ns.SetState = function(key, value) ns.state[key] = value end
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Display.lua", "EditMode.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    return ns, calls
end

local function runLogin(ns)
    for _, fn in ipairs(ns.OnLogin) do
        fn()
    end
end

describe("Edit Mode", function()
    local combat

    before_each(function()
        combat = false
        _G.InCombatLockdown = function() return combat end
    end)

    after_each(function()
        _G.EventRegistry = nil
    end)

    -- A frame stub that records what Display does.
    local function installFrames()
        local mt = {}
        mt.__index = function(t, k)
            if k == "GetPoint" then
                return function() return "CENTER", nil, "CENTER", 0, 0 end
            end
            local f = function() return t end
            rawset(t, k, f)
            return f
        end
        _G.UIParent = setmetatable({}, mt)
        _G.CreateFrame = function() return setmetatable({}, mt) end
        _G.GameTooltip = setmetatable({}, mt)
    end

    it("registers both callbacks once at login", function()
        local ns, calls = load(true)
        assert.are.equal(0, #calls)
        installFrames()
        ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
        runLogin(ns)
        assert.are.equal(2, #calls)
        assert.are.equal("EditMode.Enter", calls[1].event)
        assert.are.equal("EditMode.Exit", calls[2].event)
        assert.are.equal(calls[1].owner, calls[2].owner)
    end)

    it("does not error when EventRegistry is missing", function()
        local ns = load(false)
        installFrames()
        ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
        assert.has_no.errors(function() runLogin(ns) end)
    end)

    it("does not error when RegisterCallback is missing", function()
        local ns = load(false)
        _G.EventRegistry = {}
        installFrames()
        ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
        assert.has_no.errors(function() runLogin(ns) end)
    end)

    describe("with the callbacks fired", function()
        local ns, calls, mouseClick

        before_each(function()
            ns, calls = load(true)
            installFrames()
            mouseClick = {}
            local base = getmetatable(_G.CreateFrame()).__index
            _G.CreateFrame = function()
                local f = setmetatable({}, { __index = function(t, k)
                    if k == "SetMouseClickEnabled" then
                        return function(_, v) mouseClick[t] = v end
                    end
                    return base(t, k)
                end })
                return f
            end
            ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
            runLogin(ns)
        end)

        local function anyClickEnabled()
            for _, v in pairs(mouseClick) do
                if v then
                    return true
                end
            end
            return false
        end

        it("unlocks on Enter and relocks on Exit, keeping db.locked", function()
            assert.is_true(ns.db.locked)
            assert.is_false(anyClickEnabled())
            calls[1].func()
            assert.is_true(ns.db.locked)
            assert.is_true(anyClickEnabled())
            calls[2].func()
            assert.is_true(ns.db.locked)
            assert.is_false(anyClickEnabled())
        end)

        it("an Exit without an Enter is harmless", function()
            assert.has_no.errors(function() calls[2].func() end)
            assert.is_true(ns.db.locked)
            assert.is_false(anyClickEnabled())
        end)

        it("stays unlocked after Exit when the saved setting is unlocked", function()
            ns.Display:SetLocked(false)
            calls[1].func()
            calls[2].func()
            assert.is_false(ns.db.locked)
            assert.is_true(anyClickEnabled())
        end)

        it("queues the change while in combat", function()
            combat = true
            calls[1].func()
            assert.is_false(anyClickEnabled())
            assert.is_true(ns.db.locked)
        end)

        it("allocates nothing when the state does not change", function()
            wow.assertNoAllocations(function() ns.Display:SetEditMode(false) end)
        end)
    end)

    it("SetEditMode before login is applied at setup", function()
        local ns = load(true)
        installFrames()
        ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
        ns.Display:SetEditMode(true)
        assert.has_no.errors(function() runLogin(ns) end)
        assert.is_true(ns.db.locked)
    end)
end)
