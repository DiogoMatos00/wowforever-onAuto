local wow = require("spec.support.wow")

-- Loads every addon file in .toc order with recording stubs and fires the real
-- event sequence (ADDON_LOADED, PLAYER_LOGIN, then gameplay). Tests only how
-- the features work together: options, indicators, display and Edit Mode.
describe("integration: the whole addon", function()
    local RUN_SPEED = 7
    local ns, frames, anchor
    local combat, moving, speed, secret
    local printed, timers, tickers, hooks, touches, scriptNames
    local settings, categories, opened, callbacks, dbWrites, loginCalls
    local globalsBefore, saved
    local fileGlobals -- globals present before the first test of this file

    -- Globals the tests install. Their old values come back after each test.
    local STUBBED = {
        "CreateFrame", "UIParent", "C_Timer", "hooksecurefunc", "issecretvalue",
        "InCombatLockdown", "GetUnitSpeed", "IsPlayerMoving", "IsSwimming", "IsFlying",
        "GameTooltip", "EventRegistry", "Settings", "MinimalSliderWithSteppersMixin",
        "CreateSettingsButtonInitializer", "ToggleAutoRun", "StartAutoRun", "StopAutoRun",
        "MoveForwardStart", "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart",
        "JumpOrAscendStart", "ToggleRun", "SlashCmdList", "print", "OnAuto_DB", "SLASH_ONAUTO1",
    }

    ---------------------------------------------------------------------------
    -- Frame mock. Methods are shared and allocation-free, and every call counts.
    ---------------------------------------------------------------------------
    local methods, noops = {}, {}
    local function def(name, fn)
        methods[name] = function(...)
            touches = touches + 1
            return fn(...)
        end
    end
    local function noopFor(name)
        local fn = noops[name]
        if not fn then
            fn = function() touches = touches + 1 end
            noops[name] = fn
        end
        return fn
    end

    local function newFrame(parent)
        local f = { scripts = {}, events = {}, parent = parent, mouse = {} }
        return setmetatable(f, { __index = function(_, name)
            if methods[name] then return methods[name] end
            if type(name) == "string" and name:find("^%u") then return noopFor(name) end
        end })
    end

    def("CreateTexture", function(self) return newFrame(self) end)
    def("CreateFontString", function(self) return newFrame(self) end)
    def("SetScript", function(self, n, fn)
        self.scripts[n] = fn
        scriptNames[n] = true
    end)
    def("RegisterEvent", function(self, e) self.events[e] = true end)
    def("UnregisterEvent", function(self, e) self.events[e] = nil end)
    def("SetMouseClickEnabled", function(self, v) self.mouse.click = v end)
    def("Show", function(self) self.shown = true end)
    def("Hide", function(self) self.shown = false end)
    def("SetAlpha", function(self, a) self.alpha = a end)
    def("SetScale", function(self, s) self.scale = s end)
    def("SetTexture", function(self, t) self.texture = t end)
    def("SetText", function(self, t) self.text = t end)
    def("ClearAllPoints", function(self) self.px = nil end)
    def("SetPoint", function(self, _, _, _, x) self.px = x end)
    def("StartMoving", function(self) self.moving = true end)
    def("StopMovingOrSizing", function(self) self.moving = false end)
    def("GetPoint", function() return "CENTER", _G.UIParent, "CENTER", 10, -20 end)

    ---------------------------------------------------------------------------
    -- Environment
    ---------------------------------------------------------------------------
    local function fire(event, ...)
        local n = #frames
        for i = 1, n do
            local f = frames[i]
            if f.events[event] and f.scripts.OnEvent then
                f.scripts.OnEvent(f, event, ...)
            end
        end
    end

    local function installEnvironment()
        _G.UIParent = newFrame()
        _G.CreateFrame = function(_, _, parent)
            local f = newFrame(parent)
            frames[#frames + 1] = f
            return f
        end
        _G.C_Timer = {
            After = function() timers.after = timers.after + 1 end,
            NewTimer = function() timers.timer = timers.timer + 1; return { Cancel = function() end } end,
            NewTicker = function(_, fn)
                timers.ticker = timers.ticker + 1
                local t = { fn = fn, active = true }
                t.Cancel = function(self) self.active = false end
                tickers[#tickers + 1] = t
                return t
            end,
        }
        _G.hooksecurefunc = function(name, fn)
            local orig = _G[name]
            hooks[#hooks + 1] = name
            _G[name] = function(...)
                orig(...)
                fn(...)
            end
        end
        _G.issecretvalue = function() return secret end
        _G.InCombatLockdown = function() return combat end
        _G.GetUnitSpeed = function() return speed, RUN_SPEED, 14, 4.7 end
        _G.IsPlayerMoving = function() return moving end
        _G.IsSwimming = function() return false end
        _G.IsFlying = function() return false end
        _G.GameTooltip = {
            SetOwner = function() end, SetText = function() end, AddLine = function() end,
            Show = function() end, Hide = function() end, GetOwner = function() end,
        }
        _G.print = function(m) printed[#printed + 1] = m end
        for _, name in ipairs({ "ToggleAutoRun", "StartAutoRun", "StopAutoRun", "MoveForwardStart",
            "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart", "JumpOrAscendStart", "ToggleRun" }) do
            _G[name] = function() end
        end
        _G.SlashCmdList = {}
        _G.EventRegistry = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end }
        _G.MinimalSliderWithSteppersMixin = { Label = { Right = "right" } }
        _G.CreateSettingsButtonInitializer = function() return {} end
        _G.Settings = {
            VarType = { Boolean = "boolean", Number = "number" },
            RegisterVerticalLayoutCategory = function(name)
                local cat = { name = name, GetID = function() return 42 end }
                categories.created = categories.created + 1
                return cat, { AddInitializer = function() end }
            end,
            RegisterAddOnSetting = function(_, variable, key, tbl)
                local s = { variable = variable, key = key, tbl = tbl }
                function s:GetVariable() return self.variable end
                function s:SetValueChangedCallback(fn) self.callback = fn end
                settings[variable] = s
                return s
            end,
            CreateCheckbox = function() end,
            CreateSliderOptions = function() return { SetLabelFormatter = function() end } end,
            CreateSlider = function() end,
            RegisterAddOnCategory = function() categories.registered = categories.registered + 1 end,
            OpenToCategory = function(id) opened[#opened + 1] = id end,
        }
    end

    local function tocFiles()
        local files = {}
        for line in io.lines("OnAuto.toc") do
            if line:match("%S") and not line:find("^##") then
                files[#files + 1] = (line:gsub("%s+$", ""))
            end
        end
        return files
    end

    local function snapshotGlobals()
        local keys = {}
        for k in pairs(_G) do keys[k] = true end
        return keys
    end

    local function dbProxy(initial)
        local backing = initial or {}
        return setmetatable({}, {
            __index = backing,
            __newindex = function(_, k, v)
                dbWrites[#dbWrites + 1] = { k, v }
                backing[k] = v
            end,
        })
    end

    -- Loads all files in .toc order. `savedVars` is what the game puts in OnAuto_DB.
    local function boot(savedVars)
        if not saved then
            saved = {}
            for _, name in ipairs(STUBBED) do saved[name] = _G[name] end
        end
        _G.OnAuto_DB, _G.SLASH_ONAUTO1 = nil, nil
        frames, printed, hooks, settings, opened, callbacks = {}, {}, {}, {}, {}, {}
        dbWrites, loginCalls, tickers, scriptNames = {}, {}, {}, {}
        timers = { after = 0, timer = 0, ticker = 0 }
        categories = { created = 0, registered = 0 }
        touches, combat, moving, speed, secret = 0, false, false, 0, false
        installEnvironment()
        if savedVars then _G.OnAuto_DB = dbProxy(savedVars) end
        globalsBefore = snapshotGlobals()
        ns = {}
        for _, file in ipairs(tocFiles()) do
            wow.loadAddonFile(file, ns)
        end
        for i, hook in ipairs(ns.OnLogin) do
            ns.OnLogin[i] = function()
                loginCalls[#loginCalls + 1] = { index = i, hasDb = ns.db ~= nil, sameDb = ns.db == _G.OnAuto_DB }
                hook()
            end
        end
    end

    local function login()
        fire("ADDON_LOADED", "OnAuto")
        fire("PLAYER_LOGIN")
        for _, f in ipairs(frames) do
            if f.parent == _G.UIParent then anchor = f break end
        end
        dbWrites = {}
    end

    local function slotFrames()
        local list = {}
        for _, f in ipairs(frames) do
            if f.parent == anchor then list[#list + 1] = f end
        end
        return list[1], list[2] -- autopilot slot, walk slot
    end

    local function frameWithEvent(event)
        local found = {}
        for _, f in ipairs(frames) do
            if f.events[event] then found[#found + 1] = f end
        end
        return found
    end

    local function shown(f) return f.shown == true end

    -- What the player sees: texture, badge, label, x position, or nil if hidden.
    local function look(f)
        if not shown(f) then return nil end
        return { texture = f.icon.texture, badge = shown(f.badge), label = shown(f.label) and f.label.text or nil, x = f.px }
    end

    local function toggle(variable, value)
        local s = settings[variable]
        s.tbl[s.key] = value
        s.callback(s, value)
    end

    local function slash(msg) _G.SlashCmdList.ONAUTO(msg) end

    local function startAutoRun() _G.StartAutoRun() end
    local function follow(name) fire("AUTOFOLLOW_BEGIN", name) end
    local function startWalking()
        moving, speed = true, RUN_SPEED * 0.3
        fire("PLAYER_STARTED_MOVING")
    end
    local function activeTickers()
        local n = 0
        for _, t in ipairs(tickers) do if t.active then n = n + 1 end end
        return n
    end
    local function clicksEnabled()
        local a, w = slotFrames()
        return a.mouse.click == true and w.mouse.click == true
    end
    local function clicksDisabled()
        local a, w = slotFrames()
        return a.mouse.click == false and w.mouse.click == false
    end
    local function startCombat() combat = true; fire("PLAYER_REGEN_DISABLED") end
    local function endCombat() combat = false; fire("PLAYER_REGEN_ENABLED") end

    setup(function()
        fileGlobals = {}
        for k in pairs(_G) do fileGlobals[k] = true end
    end)

    before_each(function() boot() end)

    after_each(function()
        for _, name in ipairs(STUBBED) do _G[name] = saved[name] end
        saved = nil
    end)

    ---------------------------------------------------------------------------
    describe("loading and login", function()
        it("lists every Lua file of the addon once, and loads them in .toc order", function()
            local listed, count = {}, {}
            for _, file in ipairs(tocFiles()) do
                listed[#listed + 1] = file
                count[file] = (count[file] or 0) + 1
            end
            local p = io.popen("ls *.lua")
            local onDisk = {}
            for file in p:lines() do onDisk[#onDisk + 1] = file end
            p:close()
            table.sort(onDisk)
            local sortedListed = {}
            for i, f in ipairs(listed) do sortedListed[i] = f end
            table.sort(sortedListed)
            assert.are.same(onDisk, sortedListed)
            for file, n in pairs(count) do assert.are.equal(1, n, file) end
            local pos = {}
            for i, f in ipairs(listed) do pos[f] = i end
            -- Files that others use at load time come first.
            for _, later in ipairs({ "Display.lua", "Options.lua", "Follow.lua", "AutoRun.lua", "Walk.lua", "EditMode.lua" }) do
                assert.is_true(pos["Locale.lua"] < pos[later], later)
                assert.is_true(pos["Core.lua"] < pos[later], later)
            end
            assert.is_true(pos["Defaults.lua"] < pos["Core.lua"])
        end)

        it("does nothing with the saved data or the modules before ADDON_LOADED", function()
            assert.is_nil(ns.db)
            assert.are.equal(0, #loginCalls)
            assert.are.equal(0, #frameWithEvent("AUTOFOLLOW_BEGIN"))
            assert.are.equal(0, #hooks)
        end)

        it("ignores ADDON_LOADED of other addons", function()
            fire("ADDON_LOADED", "SomethingElse")
            assert.is_nil(ns.db)
            assert.is_nil(_G.OnAuto_DB)
            fire("ADDON_LOADED", "OnAuto")
            assert.is_table(ns.db)
        end)

        it("runs every module's OnLogin once, after ns.db is the saved table", function()
            login()
            assert.are.equal(6, #ns.OnLogin) -- Display, Options, Follow, AutoRun, Walk, EditMode
            assert.are.equal(6, #loginCalls)
            for i, c in ipairs(loginCalls) do
                assert.are.equal(i, c.index)
                assert.is_true(c.hasDb)
                assert.is_true(c.sameDb)
            end
            assert.are.equal(1, categories.created)
            assert.are.equal(1, categories.registered)
            assert.is_truthy(anchor) -- Display
            assert.are.equal(1, #frameWithEvent("AUTOFOLLOW_BEGIN")) -- Follow
            assert.are.equal(1, #frameWithEvent("PLAYER_STARTED_MOVING")) -- Walk
            assert.is_function(callbacks["EditMode.Enter"]) -- EditMode
            assert.is_function(callbacks["EditMode.Exit"])
            -- AutoRun: its hooks and its events are on
            assert.is_true(#hooks >= 8)
            assert.is_true(#frameWithEvent("PLAYER_STOPPED_MOVING") >= 1)
        end)

        it("does not run the login hooks again on a second PLAYER_LOGIN", function()
            login()
            fire("PLAYER_LOGIN")
            fire("ADDON_LOADED", "OnAuto")
            assert.are.equal(6, #loginCalls)
            assert.are.equal(1, categories.registered)
        end)

        it("registers one setting per option, bound to the right saved key", function()
            login()
            local expected = {
                OnAuto_showAutorun = "showAutorun", OnAuto_showFollow = "showFollow",
                OnAuto_showLeaderName = "showLeaderName", OnAuto_showWalk = "showWalk",
                OnAuto_locked = "locked", OnAuto_scale = "scale", OnAuto_alpha = "alpha",
            }
            for variable, key in pairs(expected) do
                assert.is_truthy(settings[variable], variable)
                assert.are.equal(key, settings[variable].key)
                assert.are.equal(ns.db, settings[variable].tbl)
            end
        end)

        it("shows nothing at first: all states unknown, all slots hidden", function()
            login()
            local a, w = slotFrames()
            assert.is_nil(look(a))
            assert.is_nil(look(w))
            assert.are.same({}, ns.state)
        end)

        it("keeps modules off at login when the saved settings are off", function()
            boot({ showAutorun = false, showFollow = false, showWalk = false })
            login()
            assert.are.equal(0, #frameWithEvent("AUTOFOLLOW_BEGIN"))
            assert.are.equal(0, #frameWithEvent("PLAYER_STOPPED_MOVING"))
            assert.are.equal(0, #frameWithEvent("PLAYER_STARTED_MOVING"))
            startAutoRun(); follow("Thrall"); startWalking()
            local a, w = slotFrames()
            assert.is_nil(look(a))
            assert.is_nil(look(w))
            assert.are.equal(0, activeTickers())
        end)

        it("repairs wrongly typed saved values before the modules read them", function()
            boot({ showFollow = "yes", showWalk = 1, scale = "big" })
            login()
            assert.is_true(ns.db.showFollow)
            assert.is_true(ns.db.showWalk)
            assert.are.equal(1, ns.db.scale)
            assert.are.equal(1, #frameWithEvent("AUTOFOLLOW_BEGIN"))
        end)
    end)

    ---------------------------------------------------------------------------
    describe("options reach the modules", function()
        local calls

        before_each(function()
            login()
            calls = { AutoRun = {}, Follow = {}, Walk = {} }
            for name, record in pairs(calls) do
                local module = ns[name]
                local real = module.SetEnabled
                module.SetEnabled = function(self, value)
                    record[#record + 1] = value
                    return real(self, value)
                end
            end
        end)

        it("maps each indicator toggle to its own module, with the new value", function()
            local map = { OnAuto_showAutorun = "AutoRun", OnAuto_showFollow = "Follow", OnAuto_showWalk = "Walk" }
            for variable, target in pairs(map) do
                toggle(variable, false)
                toggle(variable, true)
                for name, record in pairs(calls) do
                    if name == target then
                        assert.are.same({ false, true }, record, variable)
                    else
                        assert.are.same({}, record, variable .. " leaked into " .. name)
                    end
                end
                for _, record in pairs(calls) do
                    for i = #record, 1, -1 do record[i] = nil end
                end
            end
        end)

        it("showLeaderName only refreshes: no module is touched, the label follows", function()
            follow("Thrall")
            local a = slotFrames()
            assert.are.equal("Thrall", look(a).label)
            toggle("OnAuto_showLeaderName", false)
            assert.are.same({}, calls.AutoRun)
            assert.are.same({}, calls.Follow)
            assert.are.same({}, calls.Walk)
            assert.is_nil(look(a).label)
            assert.are.equal(ns.ICONS.follow, look(a).texture)
            toggle("OnAuto_showLeaderName", true)
            assert.are.equal("Thrall", look(a).label)
        end)

        it("follow toggle: icon hides, events go, and it comes back on the next follow", function()
            local a = slotFrames()
            follow("Thrall")
            assert.are.equal(ns.ICONS.follow, look(a).texture)
            toggle("OnAuto_showFollow", false)
            assert.is_nil(look(a))
            assert.are.equal(0, #frameWithEvent("AUTOFOLLOW_BEGIN"))
            assert.are.equal(0, #frameWithEvent("AUTOFOLLOW_END"))
            follow("Thrall") -- no frame listens, so nothing is delivered
            assert.is_nil(look(a))
            toggle("OnAuto_showFollow", true)
            assert.is_nil(look(a)) -- unknown until the next BEGIN
            follow("Jaina")
            assert.are.equal("Jaina", look(a).label)
        end)

        it("auto-run toggle: icon hides, the key hooks go inert, on again starts from unknown", function()
            local a = slotFrames()
            moving = true
            _G.ToggleAutoRun()
            assert.are.equal(ns.ICONS.run, look(a).texture)
            toggle("OnAuto_showAutorun", false)
            assert.is_nil(look(a))
            _G.ToggleAutoRun()
            startAutoRun()
            assert.is_nil(look(a))
            assert.is_nil(ns.state.autorun)
            toggle("OnAuto_showAutorun", true)
            assert.is_nil(look(a))
            _G.ToggleAutoRun()
            assert.are.equal(ns.ICONS.run, look(a).texture)
        end)

        it("auto-run key twice, client order: started, hook, stopped, hook (#20)", function()
            local a = slotFrames()
            moving = true
            fire("PLAYER_STARTED_MOVING")
            _G.ToggleAutoRun()
            assert.are.equal(ns.ICONS.run, look(a).texture)
            -- second press: the client stops the character first, then the hook runs
            moving = false
            fire("PLAYER_STOPPED_MOVING")
            _G.ToggleAutoRun()
            assert.is_nil(look(a))
            assert.is_false(ns.state.autorun)
        end)

        it("auto-run key twice, hook before the stop event (#20)", function()
            local a = slotFrames()
            moving = true
            _G.ToggleAutoRun()
            assert.are.equal(ns.ICONS.run, look(a).texture)
            -- the hook runs while the client still reports movement
            _G.ToggleAutoRun()
            assert.is_nil(look(a))
            moving = false
            fire("PLAYER_STOPPED_MOVING")
            assert.is_nil(look(a))
            assert.is_false(ns.state.autorun)
        end)

        it("auto-run key while not moving leaves the icon off (#20)", function()
            local a = slotFrames()
            moving = false
            _G.ToggleAutoRun()
            assert.is_nil(look(a))
            assert.is_false(ns.state.autorun)
        end)

        it("auto-run key with a secret movement value leaves the icon off (#20)", function()
            local a = slotFrames()
            moving, secret = true, true
            _G.ToggleAutoRun()
            assert.is_nil(look(a))
            assert.is_false(ns.state.autorun)
        end)

        it("walk toggle: icon and ticker go, and come back at once if still moving", function()
            local _, w = slotFrames()
            startWalking()
            assert.are.equal(ns.ICONS.walk, look(w).texture)
            assert.are.equal(1, activeTickers())
            toggle("OnAuto_showWalk", false)
            assert.is_nil(look(w))
            assert.are.equal(0, activeTickers())
            assert.are.equal(0, #frameWithEvent("PLAYER_STARTED_MOVING"))
            toggle("OnAuto_showWalk", true)
            assert.are.equal(ns.ICONS.walk, look(w).texture)
            assert.are.equal(1, activeTickers())
        end)

        it("turning one indicator off leaves the other two as they were", function()
            follow("Thrall"); startAutoRun(); startWalking()
            toggle("OnAuto_showAutorun", false)
            assert.are.equal("Thrall", ns.state.follow)
            assert.is_true(ns.state.walk)
            assert.is_nil(ns.state.autorun)
            local a, w = slotFrames()
            assert.is_false(look(a).badge)
            assert.are.equal(ns.ICONS.walk, look(w).texture)
        end)
    end)

    ---------------------------------------------------------------------------
    describe("shared display", function()
        before_each(login)

        it("auto-run alone: the run icon without a badge", function()
            startAutoRun()
            local a, w = slotFrames()
            assert.are.same({ texture = ns.ICONS.run, badge = false, x = 0 }, look(a))
            assert.is_nil(look(w))
        end)

        it("follow alone: the follow icon with the leader name", function()
            follow("Thrall")
            local a = slotFrames()
            assert.are.same({ texture = ns.ICONS.follow, badge = false, label = "Thrall", x = 0 }, look(a))
        end)

        it("follow plus auto-run: one follow icon with the run badge", function()
            follow("Thrall"); startAutoRun()
            local a, w = slotFrames()
            assert.are.same({ texture = ns.ICONS.follow, badge = true, label = "Thrall", x = 0 }, look(a))
            assert.is_nil(look(w))
        end)

        it("walk alone: sits first, with no gap", function()
            startWalking()
            local a, w = slotFrames()
            assert.is_nil(look(a))
            assert.are.same({ texture = ns.ICONS.walk, badge = false, x = 0 }, look(w))
        end)

        it("walk with auto-run or follow: walk takes the second slot", function()
            startWalking(); startAutoRun()
            local a, w = slotFrames()
            assert.are.equal(ns.ICONS.run, look(a).texture)
            assert.are.equal(36, look(w).x)
            follow("Thrall")
            assert.are.equal(ns.ICONS.follow, look(a).texture)
            assert.is_true(look(a).badge)
            assert.are.equal(36, look(w).x)
        end)

        it("closes the gap when the first indicator ends while walking", function()
            startWalking(); startAutoRun()
            local _, w = slotFrames()
            assert.are.equal(36, look(w).x)
            _G.StopAutoRun()
            assert.are.equal(0, look(w).x)
        end)

        it("clears follow and auto-run together on death, and the badge goes with them", function()
            follow("Thrall"); startAutoRun()
            fire("PLAYER_DEAD")
            local a = slotFrames()
            assert.is_nil(look(a))
            assert.is_nil(ns.state.follow)
            assert.is_false(ns.state.autorun)
        end)

        it("ends follow on AUTOFOLLOW_END but keeps auto-run as the run icon", function()
            follow("Thrall"); startAutoRun()
            fire("AUTOFOLLOW_END")
            local a = slotFrames()
            assert.are.same({ texture = ns.ICONS.run, badge = false, x = 0 }, look(a))
        end)

        it("treats unknown or invalid states as off", function()
            ns.SetState("follow", 42)
            ns.SetState("autorun", "yes")
            ns.SetState("walk", 1)
            local a, w = slotFrames()
            assert.is_nil(look(a))
            assert.is_nil(look(w))
        end)

        it("ignores an empty or secret leader name", function()
            follow("")
            assert.is_nil(ns.state.follow)
            secret = true
            follow("Thrall")
            assert.is_nil(ns.state.follow)
        end)

        it("escapes a leader name that holds a color code", function()
            follow("|cffff0000Evil")
            local a = slotFrames()
            assert.are.equal("||cffff0000Evil", look(a).label)
        end)

        it("hides the run badge when auto-run is switched off in the options while following", function()
            follow("Thrall"); startAutoRun()
            toggle("OnAuto_showAutorun", false)
            local a = slotFrames()
            assert.is_false(look(a).badge)
            assert.are.equal("Thrall", look(a).label)
        end)
    end)

    ---------------------------------------------------------------------------
    describe("walk ticker with the other modules", function()
        before_each(login)

        it("runs only while moving out of combat", function()
            assert.are.equal(0, activeTickers())
            startWalking()
            assert.are.equal(1, activeTickers())
            moving = false
            fire("PLAYER_STOPPED_MOVING")
            assert.are.equal(0, activeTickers())
        end)

        it("stops in combat and restarts after combat if still moving", function()
            startWalking()
            startCombat()
            assert.are.equal(0, activeTickers())
            endCombat()
            assert.are.equal(1, activeTickers())
        end)

        it("does not read the speed in combat, and the walk icon stays as it was", function()
            startWalking()
            startCombat()
            speed = RUN_SPEED
            for _, t in ipairs(tickers) do if t.active then t.fn() end end
            assert.is_true(ns.state.walk)
        end)

        it("never starts a second ticker for repeated movement events", function()
            startWalking(); startWalking(); startWalking()
            assert.are.equal(1, timers.ticker)
        end)

        it("auto-run and follow events never start a timer", function()
            startAutoRun(); follow("Thrall"); fire("AUTOFOLLOW_END"); fire("PLAYER_STOPPED_MOVING")
            assert.are.equal(0, timers.after + timers.timer + timers.ticker)
        end)
    end)

    ---------------------------------------------------------------------------
    describe("lock, Edit Mode and combat together", function()
        local function enter() callbacks["EditMode.Enter"]() end
        local function exit() callbacks["EditMode.Exit"]() end

        before_each(login)

        it("starts locked: clicks pass through and no combat events are watched", function()
            assert.is_true(ns.db.locked)
            assert.is_true(clicksDisabled())
            assert.is_nil(anchor.events.PLAYER_REGEN_ENABLED)
        end)

        it("/onauto unlock then lock, and the options checkbox, give the same states", function()
            slash("unlock")
            assert.is_false(ns.db.locked)
            assert.is_true(clicksEnabled())
            assert.is_true(anchor.events.PLAYER_REGEN_ENABLED)
            local a, w = slotFrames()
            assert.is_true(shown(a)); assert.is_true(shown(w)) -- placeholders
            assert.are.equal(0.35, a.alpha)
            slash("lock")
            assert.is_true(ns.db.locked)
            assert.is_true(clicksDisabled())
            assert.is_nil(anchor.events.PLAYER_REGEN_ENABLED)
            assert.is_false(shown(a)); assert.is_false(shown(w))

            toggle("OnAuto_locked", false)
            assert.is_false(ns.db.locked)
            assert.is_true(clicksEnabled())
            assert.is_true(shown(a)); assert.is_true(shown(w))
            toggle("OnAuto_locked", true)
            assert.is_true(clicksDisabled())
            assert.is_false(shown(a))
        end)

        it("placeholders keep fixed slots while unlocked, and active icons replace them", function()
            slash("unlock")
            local a, w = slotFrames()
            assert.are.equal(0, a.px)
            assert.are.equal(36, w.px)
            startWalking()
            assert.are.equal(0.35, a.alpha) -- autopilot slot is still a placeholder
            assert.are.equal(36, w.px) -- walk keeps its own slot, no jump
            assert.are.equal(1, w.alpha)
            follow("Thrall")
            assert.are.equal(1, a.alpha)
            assert.are.equal(ns.ICONS.follow, a.icon.texture)
            fire("AUTOFOLLOW_END")
            slash("lock")
            assert.are.equal(0, w.px) -- locked: no gaps
        end)

        it("Edit Mode enter and exit unlock and relock without writing db.locked", function()
            enter()
            assert.is_true(clicksEnabled())
            assert.is_true(ns.db.locked)
            assert.is_true(anchor.events.PLAYER_REGEN_ENABLED)
            local a, w = slotFrames()
            assert.is_true(shown(a)); assert.is_true(shown(w))
            exit()
            assert.is_true(clicksDisabled())
            assert.is_true(ns.db.locked)
            assert.is_nil(anchor.events.PLAYER_REGEN_ENABLED)
            assert.is_false(shown(a))
            for _, w2 in ipairs(dbWrites) do assert.are_not.equal("locked", w2[1]) end
        end)

        it("an Exit without an Enter changes nothing", function()
            exit()
            assert.is_true(clicksDisabled())
            assert.are.equal(0, #dbWrites)
        end)

        it("Edit Mode while saved unlocked: Exit leaves it unlocked", function()
            slash("unlock")
            enter()
            exit()
            assert.is_false(ns.db.locked)
            assert.is_true(clicksEnabled())
        end)

        it("/onauto lock while Edit Mode is open saves the lock but stays draggable until Exit", function()
            slash("unlock")
            enter()
            slash("lock")
            assert.is_true(ns.db.locked)
            assert.is_true(clicksEnabled())
            exit()
            assert.is_true(clicksDisabled())
        end)

        it("Edit Mode open, then /onauto lock and combat: queued, consistent after combat", function()
            enter()
            startCombat()
            slash("lock") -- saved at once, frames wait
            assert.is_true(ns.db.locked)
            assert.is_true(clicksEnabled())
            assert.is_truthy(printed[#printed]:find("Applies when combat ends", 1, true))
            exit() -- queued as well
            assert.is_true(clicksEnabled())
            endCombat()
            assert.is_true(clicksDisabled())
            assert.is_true(ns.db.locked)
            assert.is_nil(anchor.events.PLAYER_REGEN_ENABLED)
            for _, w in ipairs(dbWrites) do assert.are_not.equal(false, w[2]) end
        end)

        it("/onauto unlock in combat, Edit Mode enter and exit in combat: ends unlocked", function()
            startCombat()
            slash("unlock")
            assert.is_false(ns.db.locked)
            assert.is_true(clicksDisabled()) -- not applied yet
            enter()
            exit()
            assert.is_true(clicksDisabled())
            endCombat()
            assert.is_true(clicksEnabled())
            assert.is_false(ns.db.locked)
        end)

        it("Edit Mode opened in combat and still open when combat ends: unlocked", function()
            startCombat()
            enter()
            assert.is_true(clicksDisabled())
            endCombat()
            assert.is_true(clicksEnabled())
            assert.is_true(ns.db.locked)
            exit()
            assert.is_true(clicksDisabled())
        end)

        it("Edit Mode closed and reopened during one combat ends unlocked, not stuck locked", function()
            enter()
            startCombat()
            exit()
            enter()
            endCombat()
            assert.is_true(clicksEnabled())
            exit()
            assert.is_true(clicksDisabled())
            assert.is_true(ns.db.locked)
        end)

        it("the checkbox in combat queues like the slash command", function()
            startCombat()
            toggle("OnAuto_locked", false)
            assert.is_false(ns.db.locked)
            assert.is_true(clicksDisabled())
            endCombat()
            assert.is_true(clicksEnabled())
        end)

        it("never writes db.locked from Edit Mode in any combination", function()
            enter(); exit()
            startCombat(); enter(); exit(); enter(); endCombat(); exit()
            enter(); startCombat(); exit(); endCombat()
            for _, w in ipairs(dbWrites) do assert.are_not.equal("locked", w[1]) end
        end)

        it("a drag in Edit Mode saves the position when Edit Mode closes", function()
            local a = slotFrames()
            enter()
            a.scripts.OnDragStart(a)
            assert.is_true(anchor.moving)
            exit()
            assert.is_false(anchor.moving)
            assert.are.same({ "CENTER", "CENTER", 10, -20 }, ns.db.position)
        end)

        it("a drag is refused while locked, in combat, and after Edit Mode closes", function()
            local a = slotFrames()
            a.scripts.OnDragStart(a)
            assert.is_falsy(anchor.moving)
            enter()
            startCombat()
            a.scripts.OnDragStart(a)
            assert.is_falsy(anchor.moving)
            endCombat()
            exit()
            a.scripts.OnDragStart(a)
            assert.is_falsy(anchor.moving)
        end)

        it("right-click opens the options only while unlocked or in Edit Mode", function()
            local a = slotFrames()
            a.scripts.OnMouseUp(a, "RightButton")
            assert.are.equal(0, #opened)
            enter()
            a.scripts.OnMouseUp(a, "RightButton")
            assert.are.same({ 42 }, opened)
            exit()
            slash("")
            assert.are.same({ 42, 42 }, opened)
        end)

        it("/onauto reset in combat waits, and does not disturb the lock state", function()
            ns.db.position = { "CENTER", "CENTER", 5, 5 }
            startCombat()
            slash("reset")
            assert.is_nil(ns.db.position)
            enter()
            endCombat()
            assert.is_true(clicksEnabled())
        end)

        it("Edit Mode still works when options toggles change what is shown", function()
            enter()
            follow("Thrall")
            toggle("OnAuto_showFollow", false)
            local a, w = slotFrames()
            assert.is_true(shown(a)); assert.is_true(shown(w)) -- placeholders only
            assert.are.equal(0.35, a.alpha)
            exit()
            assert.is_false(shown(a))
        end)

        it("without EventRegistry the plain lock and unlock still work", function()
            boot()
            _G.EventRegistry = nil
            login()
            assert.is_nil(callbacks["EditMode.Enter"])
            slash("unlock")
            assert.is_true(clicksEnabled())
            slash("lock")
            assert.is_true(clicksDisabled())
        end)
    end)

    ---------------------------------------------------------------------------
    describe("globals", function()
        it("creates only OnAuto_DB, SLASH_ONAUTO1 and SlashCmdList.ONAUTO", function()
            login()
            follow("Thrall"); startAutoRun(); startWalking()
            slash("unlock"); slash("lock"); slash("reset"); slash("help")
            callbacks["EditMode.Enter"](); callbacks["EditMode.Exit"]()
            toggle("OnAuto_showWalk", false); toggle("OnAuto_showWalk", true)
            local added = {}
            local stubbed = {}
            for _, name in ipairs(STUBBED) do stubbed[name] = true end
            for k in pairs(_G) do
                -- compared with both the start of this file and the start of this test
                if not globalsBefore[k] or (not fileGlobals[k] and not stubbed[k]) then
                    added[#added + 1] = k
                end
            end
            table.sort(added)
            assert.are.same({ "OnAuto_DB", "SLASH_ONAUTO1" }, added)
            assert.are.equal("/onauto", _G.SLASH_ONAUTO1)
            assert.is_function(_G.SlashCmdList.ONAUTO)
            local keys = {}
            for k in pairs(_G.SlashCmdList) do keys[#keys + 1] = k end
            assert.are.same({ "ONAUTO" }, keys)
        end)

        it("the saved table is the same one the settings and the display use", function()
            login()
            assert.are.equal(_G.OnAuto_DB, ns.db)
            slash("unlock")
            assert.is_false(_G.OnAuto_DB.locked)
        end)

        it("/onauto with unknown text prints the help line and changes nothing", function()
            login()
            slash("frobnicate")
            assert.are.equal(ns.L["MSG_HELP"], printed[#printed])
            assert.is_true(ns.db.locked)
            assert.are.equal(0, #opened)
        end)
    end)

    ---------------------------------------------------------------------------
    describe("performance across the whole addon", function()
        it("scripts/check-perf.sh passes", function()
            local ok = os.execute("sh scripts/check-perf.sh >/dev/null 2>&1")
            assert.is_true(ok == true or ok == 0)
        end)

        it("sets no OnUpdate script on any frame", function()
            login()
            follow("Thrall"); startAutoRun(); startWalking()
            slash("unlock"); callbacks["EditMode.Enter"]()
            assert.is_nil(scriptNames.OnUpdate)
        end)

        it("creates no timer or ticker while idle, through login and every indicator", function()
            login()
            startAutoRun(); follow("Thrall"); fire("AUTOFOLLOW_END"); _G.StopAutoRun()
            slash("unlock"); slash("lock")
            callbacks["EditMode.Enter"](); callbacks["EditMode.Exit"]()
            toggle("OnAuto_showFollow", false); toggle("OnAuto_showFollow", true)
            toggle("OnAuto_showAutorun", false); toggle("OnAuto_showAutorun", true)
            toggle("OnAuto_showWalk", false); toggle("OnAuto_showWalk", true)
            assert.are.equal(0, timers.after + timers.timer + timers.ticker)
        end)

        it("watches the combat events only while unlocked, in Edit Mode, or with a change queued", function()
            login()
            assert.is_nil(anchor.events.PLAYER_REGEN_DISABLED)
            slash("unlock")
            assert.is_true(anchor.events.PLAYER_REGEN_DISABLED)
            slash("lock")
            assert.is_nil(anchor.events.PLAYER_REGEN_DISABLED)
            callbacks["EditMode.Enter"]()
            assert.is_true(anchor.events.PLAYER_REGEN_DISABLED)
            callbacks["EditMode.Exit"]()
            assert.is_nil(anchor.events.PLAYER_REGEN_DISABLED)
        end)

        it("registers no walk events while the walk indicator is off", function()
            boot({ showWalk = false })
            login()
            for _, e in ipairs({ "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }) do
                for _, f in ipairs(frameWithEvent(e)) do
                    assert.is_true(f.events.PLAYER_STOPPED_MOVING and not f.events.PLAYER_STARTED_MOVING,
                        "only the auto-run frame may hear stopped-moving")
                end
            end
            assert.are.equal(0, activeTickers())
        end)

        describe("allocations on unchanged state", function()
            local followFrame, autorunFrame, walkFrame, tickFn

            before_each(function()
                login()
                follow("Thrall"); startAutoRun(); startWalking()
                followFrame = frameWithEvent("AUTOFOLLOW_BEGIN")[1]
                walkFrame = frameWithEvent("PLAYER_STARTED_MOVING")[1]
                for _, f in ipairs(frameWithEvent("PLAYER_STOPPED_MOVING")) do
                    if f ~= walkFrame then autorunFrame = f end
                end
                for _, t in ipairs(tickers) do if t.active then tickFn = t.fn end end
            end)

            it("follow begin with the same leader, and the same state through SetState", function()
                wow.assertNoAllocations(function()
                    followFrame.scripts.OnEvent(followFrame, "AUTOFOLLOW_BEGIN", "Thrall")
                    ns.SetState("follow", "Thrall")
                    ns.SetState("autorun", true)
                    ns.SetState("walk", true)
                end)
            end)

            it("auto-run start hook while already on, and the redraw", function()
                wow.assertNoAllocations(function()
                    _G.StartAutoRun()
                    ns.Display:Refresh()
                end)
            end)

            it("auto-run stop-type inputs while already off", function()
                _G.StopAutoRun()
                wow.assertNoAllocations(function()
                    _G.StopAutoRun()
                    _G.MoveForwardStart()
                    _G.StrafeLeftStart()
                    _G.JumpOrAscendStart()
                    autorunFrame.scripts.OnEvent(autorunFrame, "PLAYER_STOPPED_MOVING")
                end)
            end)

            it("walk ticks and movement events that keep the same state", function()
                wow.assertNoAllocations(function()
                    tickFn()
                    walkFrame.scripts.OnEvent(walkFrame, "PLAYER_STARTED_MOVING")
                    walkFrame.scripts.OnEvent(walkFrame, "PLAYER_REGEN_ENABLED")
                end)
            end)

            it("touches no frame at all when nothing changed", function()
                local before = touches
                followFrame.scripts.OnEvent(followFrame, "AUTOFOLLOW_BEGIN", "Thrall")
                _G.StartAutoRun()
                tickFn()
                ns.Display:Refresh()
                assert.are.equal(before, touches)
            end)

            it("redraws with placeholders showing without allocating", function()
                slash("unlock")
                wow.assertNoAllocations(function()
                    ns.Display:Refresh()
                    _G.StartAutoRun()
                    tickFn()
                end)
            end)
        end)
    end)
end)
