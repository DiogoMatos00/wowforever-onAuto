local wow = require("spec.support.wow")

-- A fake Settings API that records what the addon registers.
local function installSettings()
    local rec = { settings = {}, sliders = {}, checkboxes = {}, buttons = {}, opened = nil, registered = 0 }
    local layout = { AddInitializer = function(_, init) rec.buttons[#rec.buttons + 1] = init end }
    local category = { GetID = function() return 42 end }
    _G.Settings = {
        VarType = { Boolean = "boolean", Number = "number" },
        RegisterVerticalLayoutCategory = function(name)
            rec.categoryName = name
            return category, layout
        end,
        RegisterAddOnSetting = function(_, variable, key, tbl, vtype, name, default)
            local setting = { variable = variable, key = key, tbl = tbl, vtype = vtype, name = name, default = default }
            function setting:GetVariable() return self.variable end
            function setting:SetValueChangedCallback(fn) self.callback = fn end
            rec.settings[variable] = setting
            return setting
        end,
        CreateCheckbox = function(_, setting) rec.checkboxes[#rec.checkboxes + 1] = setting end,
        CreateSliderOptions = function(low, high, step)
            local o = { low = low, high = high, step = step }
            function o.SetLabelFormatter() end
            return o
        end,
        CreateSlider = function(_, setting, options) rec.sliders[#rec.sliders + 1] = { setting = setting, options = options } end,
        RegisterAddOnCategory = function() rec.registered = rec.registered + 1 end,
        OpenToCategory = function(id) rec.opened = id end,
    }
    _G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    _G.CreateSettingsButtonInitializer = function(name, text, click)
        return { name = name, text = text, click = click }
    end
    return rec
end

local function loadOptions()
    local ns = { OnLogin = {}, state = {} }
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Options.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
    local calls = {}
    ns.Display = {}
    for _, name in ipairs({ "Refresh", "ApplyLayout", "SetLocked", "ResetPosition" }) do
        ns.Display[name] = function(_, v) calls[#calls + 1] = { name, v } end
    end
    return ns, calls
end

describe("ParseCommand", function()
    local ns
    before_each(function() ns = loadOptions() end)

    it("opens the options for empty text", function()
        assert.are.equal("options", ns.ParseCommand(""))
        assert.are.equal("options", ns.ParseCommand("   "))
        assert.are.equal("options", ns.ParseCommand(nil))
    end)

    it("ignores case", function()
        assert.are.equal("lock", ns.ParseCommand("LOCK"))
        assert.are.equal("unlock", ns.ParseCommand("UnLock"))
        assert.are.equal("reset", ns.ParseCommand("Reset"))
    end)

    it("ignores extra spaces", function()
        assert.are.equal("lock", ns.ParseCommand("  lock  "))
        assert.are.equal("reset", ns.ParseCommand("\treset "))
    end)

    it("returns help for anything else", function()
        assert.are.equal("help", ns.ParseCommand("foo"))
        assert.are.equal("help", ns.ParseCommand("lock now"))
        assert.are.equal("help", ns.ParseCommand("lo ck"))
    end)
end)

describe("HandleSlash", function()
    local ns, calls, printed, realPrint, rec

    before_each(function()
        rec = installSettings()
        ns, calls = loadOptions()
        ns.OnLogin[1]()
        printed = {}
        realPrint = _G.print
        _G.print = function(msg) printed[#printed + 1] = msg end
    end)

    after_each(function()
        _G.print = realPrint
        _G.Settings, _G.MinimalSliderWithSteppersMixin, _G.CreateSettingsButtonInitializer = nil, nil, nil
    end)

    it("opens the category with no text and prints nothing", function()
        ns.HandleSlash("")
        assert.are.equal(42, rec.opened)
        assert.are.equal(0, #printed)
    end)

    it("locks, unlocks and resets with one line each", function()
        ns.HandleSlash("lock")
        ns.HandleSlash("unlock")
        ns.HandleSlash("reset")
        assert.are.same({ { "SetLocked", true }, { "SetLocked", false }, { "ResetPosition" } }, {
            calls[1], calls[2], { calls[3][1] } })
        assert.are.equal(3, #printed)
        assert.are.equal(ns.L["MSG_LOCKED"], printed[1])
        assert.are.equal(ns.L["MSG_UNLOCKED"], printed[2])
        assert.are.equal(ns.L["MSG_RESET"], printed[3])
    end)

    it("prints one help line for unknown text", function()
        ns.HandleSlash("what")
        assert.are.equal(1, #printed)
        assert.are.equal(ns.L["MSG_HELP"], printed[1])
        assert.are.equal(0, #calls)
    end)
end)

describe("settings panel", function()
    local ns, calls, rec

    before_each(function()
        rec = installSettings()
        ns, calls = loadOptions()
    end)

    after_each(function()
        _G.Settings, _G.MinimalSliderWithSteppersMixin, _G.CreateSettingsButtonInitializer = nil, nil, nil
    end)

    it("registers nothing until login, then one category once", function()
        assert.is_nil(rec.categoryName)
        ns.OnLogin[1]()
        ns.OnLogin[1]()
        assert.are.equal("OnAuto", rec.categoryName)
        assert.are.equal(1, rec.registered)
        assert.are.equal(42, ns.categoryID)
    end)

    it("creates five checkboxes, two sliders and a reset button bound to the saved table", function()
        ns.OnLogin[1]()
        assert.are.equal(5, #rec.checkboxes)
        assert.are.equal(2, #rec.sliders)
        assert.are.equal(1, #rec.buttons)
        for variable, setting in pairs(rec.settings) do
            assert.is_truthy(variable:find("^OnAuto_"))
            assert.are.equal(ns.db, setting.tbl)
            assert.are.equal(ns.DEFAULTS[setting.key], setting.default)
        end
        local scale = rec.sliders[1].options
        assert.are.same({ 0.5, 2.0, 0.05 }, { scale.low, scale.high, scale.step })
        local alpha = rec.sliders[2].options
        assert.are.same({ 0.2, 1.0, 0.05 }, { alpha.low, alpha.high, alpha.step })
    end)

    it("clamps hand-edited scale and opacity", function()
        ns.db.scale, ns.db.alpha = 9, 0
        ns.OnLogin[1]()
        assert.are.equal(2.0, ns.db.scale)
        assert.are.equal(0.2, ns.db.alpha)
        ns.db.scale, ns.db.alpha = nil, nil
        rec = installSettings()
        ns, calls = loadOptions()
        ns.db.scale, ns.db.alpha = 0 / 0, 0.5
        ns.OnLogin[1]()
        assert.are.equal(1.0, ns.db.scale)
        assert.are.equal(0.5, ns.db.alpha)
    end)

    it("calls the matching module, then refreshes, when an indicator toggle changes", function()
        local enabled = {}
        ns.AutoRun = { SetEnabled = function(_, v) enabled.AutoRun = v end }
        ns.Walk = { SetEnabled = function(_, v) enabled.Walk = v end }
        ns.OnLogin[1]()
        local s = rec.settings
        s.OnAuto_showAutorun:callback(false)
        s.OnAuto_showWalk:callback(true)
        s.OnAuto_showFollow:callback(false) -- no Follow module yet: must not fail
        s.OnAuto_showLeaderName:callback(false)
        assert.are.same({ AutoRun = false, Walk = true }, enabled)
        assert.are.equal(4, #calls)
        for i = 1, 4 do assert.are.equal("Refresh", calls[i][1]) end
    end)

    it("sends lock, layout and reset changes to the display", function()
        ns.OnLogin[1]()
        rec.settings.OnAuto_locked:callback(false)
        rec.settings.OnAuto_scale:callback(1.5)
        rec.settings.OnAuto_alpha:callback(0.5)
        rec.buttons[1].click()
        assert.are.same({ { "SetLocked", false }, { "ApplyLayout" }, { "ApplyLayout" }, { "ResetPosition" } }, {
            calls[1], { calls[2][1] }, { calls[3][1] }, { calls[4][1] } })
    end)

    it("allocates nothing in a value-changed callback", function()
        ns.OnLogin[1]()
        local setting = rec.settings.OnAuto_scale
        ns.Display.ApplyLayout = function() end
        wow.assertNoAllocations(function() setting:callback(1.5) end)
    end)

    it("OpenOptions does nothing before the panel exists", function()
        ns.OpenOptions()
        assert.is_nil(rec.opened)
        ns.OnLogin[1]()
        ns.OpenOptions()
        assert.are.equal(42, rec.opened)
    end)
end)
