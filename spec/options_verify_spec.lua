local wow = require("spec.support.wow")

local function readFile(path)
    local f = assert(io.open(path, "r"))
    local text = f:read("*a")
    f:close()
    return text
end

-- Fake Settings API that also records labels and tooltips.
local function installSettings()
    local rec = { settings = {}, checkboxes = {}, sliders = {}, buttons = {}, order = {} }
    local layout = { AddInitializer = function(_, init) rec.buttons[#rec.buttons + 1] = init end }
    local category = { GetID = function() return 7 end }
    _G.Settings = {
        VarType = { Boolean = "boolean", Number = "number" },
        RegisterVerticalLayoutCategory = function() return category, layout end,
        RegisterAddOnSetting = function(cat, variable, key, tbl, vtype, name, default)
            local s = { category = cat, variable = variable, key = key, tbl = tbl, vtype = vtype, name = name, default = default }
            function s:GetVariable() return self.variable end
            function s:SetValueChangedCallback(fn) self.callback = fn end
            rec.settings[variable] = s
            rec.order[#rec.order + 1] = variable
            return s
        end,
        CreateCheckbox = function(cat, setting, tip)
            rec.checkboxes[#rec.checkboxes + 1] = { category = cat, setting = setting, tip = tip }
        end,
        CreateSliderOptions = function(low, high, step)
            local o = { low = low, high = high, step = step }
            function o.SetLabelFormatter(_, kind, fmt) o.label, o.formatter = kind, fmt end
            return o
        end,
        CreateSlider = function(cat, setting, options, tip)
            rec.sliders[#rec.sliders + 1] = { category = cat, setting = setting, options = options, tip = tip }
        end,
        RegisterAddOnCategory = function() end,
        OpenToCategory = function(id) rec.opened = id end,
    }
    _G.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
    _G.CreateSettingsButtonInitializer = function(name, text, click, tip, tags)
        return { name = name, text = text, click = click, tip = tip, tags = tags }
    end
    return rec, category
end

local function loadOptions()
    local ns = { OnLogin = {}, state = {} }
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Options.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
    ns.calls = {}
    ns.Display = {}
    for _, name in ipairs({ "Refresh", "ApplyLayout", "SetLocked", "ResetPosition" }) do
        ns.Display[name] = function() ns.calls[#ns.calls + 1] = name end
    end
    return ns
end

local function cleanup()
    _G.Settings, _G.MinimalSliderWithSteppersMixin, _G.CreateSettingsButtonInitializer = nil, nil, nil
end

describe("ParseCommand edge cases", function()
    local ns
    setup(function() ns = loadOptions() end)

    it("trims tabs and newlines", function()
        assert.are.equal("lock", ns.ParseCommand("\n lock\t"))
    end)
    it("treats non-string input as the options command", function()
        assert.are.equal("options", ns.ParseCommand(42))
        assert.are.equal("options", ns.ParseCommand({}))
    end)
    it("sends unicode and long text to help", function()
        assert.are.equal("help", ns.ParseCommand("blokéer"))
        assert.are.equal("help", ns.ParseCommand(("lock "):rep(1000)))
    end)
    it("does not accept a prefix or a pipe escape", function()
        assert.are.equal("help", ns.ParseCommand("|cffff0000lock"))
        assert.are.equal("help", ns.ParseCommand("locked"))
    end)
end)

describe("settings panel wiring", function()
    local ns, rec, category
    before_each(function()
        rec, category = installSettings()
        ns = loadOptions()
        ns.OnLogin[1]()
    end)
    after_each(cleanup)

    it("puts every control in the OnAuto category", function()
        for _, s in pairs(rec.settings) do assert.are.equal(category, s.category) end
        for _, c in ipairs(rec.checkboxes) do assert.are.equal(category, c.category) end
        for _, c in ipairs(rec.sliders) do assert.are.equal(category, c.category) end
    end)

    it("uses the required types, keys and order", function()
        assert.are.same({ "OnAuto_showAutorun", "OnAuto_showFollow", "OnAuto_showLeaderName",
            "OnAuto_showWalk", "OnAuto_locked", "OnAuto_scale", "OnAuto_alpha" }, rec.order)
        for _, v in ipairs({ "showAutorun", "showFollow", "showLeaderName", "showWalk", "locked" }) do
            assert.are.equal("boolean", rec.settings["OnAuto_" .. v].vtype)
            assert.are.equal(v, rec.settings["OnAuto_" .. v].key)
        end
        for _, v in ipairs({ "scale", "alpha" }) do
            assert.are.equal("number", rec.settings["OnAuto_" .. v].vtype)
        end
    end)

    it("takes every label and tooltip from the locale table", function()
        local values = {}
        for k in pairs({ OPT_SHOW_AUTORUN = 1, OPT_SHOW_AUTORUN_TIP = 1, OPT_SHOW_FOLLOW = 1, OPT_SHOW_FOLLOW_TIP = 1,
            OPT_SHOW_LEADER = 1, OPT_SHOW_LEADER_TIP = 1, OPT_SHOW_WALK = 1, OPT_SHOW_WALK_TIP = 1, OPT_LOCK = 1,
            OPT_LOCK_TIP = 1, OPT_SCALE = 1, OPT_SCALE_TIP = 1, OPT_ALPHA = 1, OPT_ALPHA_TIP = 1,
            OPT_RESET_POSITION = 1, OPT_RESET_BUTTON = 1, OPT_RESET_TIP = 1 }) do
            assert.are_not.equal(k, ns.L[k], "missing translation for " .. k)
            values[ns.L[k]] = true
        end
        local function known(text)
            assert.is_true(values[text] == true, "not from the locale table: " .. tostring(text))
        end
        for _, s in pairs(rec.settings) do known(s.name) end
        for _, c in ipairs(rec.checkboxes) do known(c.tip) end
        for _, c in ipairs(rec.sliders) do known(c.tip) end
        local b = rec.buttons[1]
        known(b.text)
        known(b.tip)
        assert.is_true(b.tags)
    end)

    it("shows the slider value on the right", function()
        for _, s in ipairs(rec.sliders) do assert.are.equal(1, s.options.label) end
    end)

    it("formats slider values with two decimals", function()
        for _, s in ipairs(rec.sliders) do
            assert.are.equal("0.55", s.options.formatter(0.55000000000001))
            assert.are.equal("2.00", s.options.formatter(2))
            assert.are.equal("0.20", s.options.formatter(0.2))
        end
    end)

    it("ignores the stale module list when a module lacks SetEnabled", function()
        ns.AutoRun = {}
        assert.has_no.errors(function() rec.settings.OnAuto_showAutorun:callback(true) end)
        assert.are.same({ "Refresh" }, ns.calls)
    end)

    it("calls SetEnabled with the module as self, before Refresh", function()
        local order = {}
        ns.Follow = { SetEnabled = function(self, v) order[#order + 1] = { self == ns.Follow, v } end }
        ns.Display.Refresh = function() order[#order + 1] = "Refresh" end
        rec.settings.OnAuto_showFollow:callback(true)
        assert.are.same({ { true, true }, "Refresh" }, order)
    end)

    it("allocates nothing in the toggle and lock callbacks", function()
        ns.AutoRun = { SetEnabled = function() end }
        ns.Display.Refresh = function() end
        ns.Display.SetLocked = function() end
        wow.assertNoAllocations(function() rec.settings.OnAuto_showAutorun:callback(true) end)
        wow.assertNoAllocations(function() rec.settings.OnAuto_showLeaderName:callback(true) end)
        wow.assertNoAllocations(function() rec.settings.OnAuto_locked:callback(true) end)
    end)

    it("does not open the panel for a missing category", function()
        cleanup()
        local fresh = loadOptions()
        assert.has_no.errors(function() fresh.HandleSlash("") end)
        assert.is_nil(rec.opened)
    end)
end)

describe("registration is safe without the Settings API", function()
    it("does nothing when Settings is missing", function()
        cleanup()
        local ns = loadOptions()
        assert.has_no.errors(function() ns.OnLogin[1]() end)
        assert.is_nil(ns.categoryID)
    end)
    it("does nothing when the saved table is missing", function()
        installSettings()
        local ns = loadOptions()
        ns.db = nil
        assert.has_no.errors(function() ns.OnLogin[1]() end)
        assert.is_nil(ns.categoryID)
        cleanup()
    end)
end)

describe("Options.lua source rules", function()
    local source = readFile("Options.lua")

    it("has no per-frame or timer work and registers no events", function()
        for _, banned in ipairs({ "OnUpdate", "C_Timer", "NewTicker", "RegisterEvent", "SetScript", "CreateFrame" }) do
            assert.is_nil(source:find(banned, 1, true), banned)
        end
    end)

    it("does not touch protected frames or secure state", function()
        for _, banned in ipairs({ "SecureHandler", "_G%[", "setfenv", "ClearAllPoints" }) do
            assert.is_nil(source:find(banned), banned)
        end
    end)

    it("uses only locale keys that exist", function()
        local locale = readFile("Locale.lua")
        local missing = {}
        for key in source:gmatch('L%["([%w_]+)"%]') do
            if not locale:find('L%["' .. key .. '"%]%s*=') then missing[#missing + 1] = key end
        end
        assert.are.same({}, missing)
    end)

    it("has no leftover reference to the removed placeholder string", function()
        local all = readFile("Core.lua") .. readFile("Locale.lua") .. source
        assert.is_nil(all:find("OPTIONS_COMING_SOON", 1, true))
    end)
end)

describe("slash confirmations in and out of combat", function()
    local ns, printed, realPrint
    before_each(function()
        installSettings()
        ns = loadOptions()
        printed = {}
        realPrint = _G.print
        _G.print = function(m) printed[#printed + 1] = m end
    end)
    after_each(function()
        _G.print = realPrint
        _G.InCombatLockdown = nil
        cleanup()
    end)

    it("prints the plain line out of combat", function()
        _G.InCombatLockdown = function() return false end
        ns.HandleSlash("lock")
        ns.HandleSlash("unlock")
        ns.HandleSlash("reset")
        assert.are.same({ ns.L["MSG_LOCKED"], ns.L["MSG_UNLOCKED"], ns.L["MSG_RESET"] }, printed)
    end)

    it("adds the after-combat note in combat, still as one line", function()
        _G.InCombatLockdown = function() return true end
        ns.HandleSlash("lock")
        ns.HandleSlash("unlock")
        ns.HandleSlash("reset")
        assert.are.equal(3, #printed)
        assert.are.equal(ns.L["MSG_LOCKED"] .. " " .. ns.L["MSG_AFTER_COMBAT"], printed[1])
        assert.are.equal(ns.L["MSG_UNLOCKED"] .. " " .. ns.L["MSG_AFTER_COMBAT"], printed[2])
        assert.are.equal(ns.L["MSG_RESET"] .. " " .. ns.L["MSG_AFTER_COMBAT"], printed[3])
        assert.are.equal(3, #ns.calls)
    end)

    it("never adds the note to help or when the combat query is missing", function()
        _G.InCombatLockdown = function() return true end
        ns.HandleSlash("what")
        assert.are.same({ ns.L["MSG_HELP"] }, printed)
        _G.InCombatLockdown = nil
        printed = {}
        ns.HandleSlash("lock")
        assert.are.same({ ns.L["MSG_LOCKED"] }, printed)
    end)
end)
