local wow = require("spec.support.wow")

local function loadDisplay()
    local ns = { OnLogin = {}, state = {} }
    ns.SetState = function(key, value) ns.state[key] = value end
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Display.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    return ns
end

local function newDb(ns, overrides)
    local db = ns.MergeDefaults({}, ns.DEFAULTS)
    for k, v in pairs(overrides or {}) do
        db[k] = v
    end
    return db
end

describe("ComputeSlots", function()
    local ns, db, out

    before_each(function()
        ns = loadDisplay()
        db = newDb(ns)
        out = {}
    end)

    local function compute(state)
        return ns.ComputeSlots(state, db, out)
    end

    it("shows nothing when nothing is active", function()
        assert.are.equal(0, compute({}).count)
    end)

    it("treats unknown (nil) and false as hidden", function()
        assert.are.equal(0, compute({ autorun = nil, follow = nil, walk = nil }).count)
        assert.are.equal(0, compute({ autorun = false, follow = false, walk = false }).count)
    end)

    it("shows the run icon for auto-run", function()
        local r = compute({ autorun = true })
        assert.are.equal(1, r.count)
        assert.are.equal("autopilot", r[1].slot)
        assert.are.equal("run", r[1].icon)
        assert.is_false(r[1].badge)
        assert.are.equal("autorun", r[1].tooltip)
    end)

    it("shows the follow icon with the leader name", function()
        local r = compute({ follow = "Thrall" })
        assert.are.equal("follow", r[1].icon)
        assert.are.equal("Thrall", r[1].label)
        assert.are.equal("Thrall", r[1].name)
        assert.are.equal("follow", r[1].tooltip)
        assert.is_false(r[1].badge)
    end)

    it("hides the name under the icon when showLeaderName is off, not in the tooltip", function()
        db.showLeaderName = false
        local r = compute({ follow = "Thrall" })
        assert.is_false(r[1].label)
        assert.are.equal("Thrall", r[1].name)
    end)

    it("shows the follow icon with a run badge when both are on", function()
        local r = compute({ follow = "Thrall", autorun = true })
        assert.are.equal(1, r.count)
        assert.are.equal("follow", r[1].icon)
        assert.is_true(r[1].badge)
    end)

    it("shows the walk icon in the walk slot", function()
        local r = compute({ walk = true })
        assert.are.equal(1, r.count)
        assert.are.equal("walk", r[1].slot)
        assert.are.equal("walk", r[1].icon)
        assert.are.equal("walk", r[1].tooltip)
    end)

    it("orders autopilot before walk", function()
        local r = compute({ autorun = true, walk = true })
        assert.are.equal(2, r.count)
        assert.are.equal("autopilot", r[1].slot)
        assert.are.equal("walk", r[2].slot)
    end)

    it("leaves no gap when the autopilot slot is empty", function()
        local r = compute({ walk = true })
        assert.are.equal("walk", r[1].slot)
        assert.are.equal(1, r.count)
    end)

    it("hides each icon when its toggle is off, even if the state is on", function()
        db.showAutorun = false
        assert.are.equal(0, compute({ autorun = true }).count)
        db.showFollow = false
        assert.are.equal(0, compute({ follow = "Thrall" }).count)
        db.showWalk = false
        assert.are.equal(0, compute({ walk = true }).count)
    end)

    it("keeps follow when only showAutorun is off, and drops the badge", function()
        db.showAutorun = false
        local r = compute({ follow = "Thrall", autorun = true })
        assert.are.equal("follow", r[1].icon)
        assert.is_false(r[1].badge)
    end)

    it("falls back to auto-run when only showFollow is off", function()
        db.showFollow = false
        local r = compute({ follow = "Thrall", autorun = true })
        assert.are.equal("run", r[1].icon)
        assert.is_false(r[1].label)
    end)

    it("returns the table it was given", function()
        assert.are.equal(out, compute({}))
    end)

    it("clears fields left over from an earlier call", function()
        compute({ follow = "Thrall", autorun = true, walk = true })
        local r = compute({ walk = true })
        assert.are.equal(1, r.count)
        assert.are.equal("walk", r[1].slot)
        assert.is_false(r[1].badge)
        assert.is_false(r[1].label)
    end)

    it("allocates nothing after the first call, across changing states", function()
        local states = {
            {}, { autorun = true }, { follow = "Thrall" }, { follow = "Thrall", autorun = true },
            { walk = true }, { autorun = true, walk = true }, { follow = "Thrall", walk = true },
        }
        compute({})
        local i = 0
        wow.assertNoAllocations(function()
            i = i % #states + 1
            ns.ComputeSlots(states[i], db, out)
        end, 700)
    end)
end)

describe("EscapeText", function()
    it("doubles the escape character", function()
        local ns = loadDisplay()
        assert.are.equal("a||cffff0000b", ns.EscapeText("a|cffff0000b"))
        assert.are.equal("Thrall", ns.EscapeText("Thrall"))
    end)
end)

describe("IsValidPosition", function()
    local ns
    before_each(function() ns = loadDisplay() end)

    it("accepts a well-formed position", function()
        assert.is_true(ns.IsValidPosition({ "TOPRIGHT", "TOPRIGHT", -40, -210 }))
        assert.is_true(ns.IsValidPosition({ "CENTER", "BOTTOM", 0.5, 12 }))
    end)

    it("rejects anything else", function()
        assert.is_false(ns.IsValidPosition(nil))
        assert.is_false(ns.IsValidPosition("x"))
        assert.is_false(ns.IsValidPosition({}))
        assert.is_false(ns.IsValidPosition({ "NOWHERE", "CENTER", 0, 0 }))
        assert.is_false(ns.IsValidPosition({ "CENTER", "CENTER", "0", 0 }))
        assert.is_false(ns.IsValidPosition({ "CENTER", "CENTER", 0, 0 / 0 }))
        assert.is_false(ns.IsValidPosition({ "CENTER", "CENTER", 1e9, 0 }))
    end)
end)

-- A recording stand-in for the game's frames, enough to drive Display.lua.
describe("Display", function()
    local ns, frames, calls, combat, tooltip, events

    local function noop() calls = calls + 1 end

    local function newFrame(parent)
        local f = { children = {}, scripts = {}, parent = parent, mouse = {}, events = {}, moving = false }
        local methods = {}
        -- Unknown methods (capitalised names) count as a call; other keys are plain fields.
        setmetatable(f, { __index = function(_, name)
            if methods[name] then return methods[name] end
            if name:find("^%u") then return noop end
        end })
        local function count(fn)
            return function(...) calls = calls + 1; return fn and fn(...) end
        end
        methods.CreateTexture = count(function() return newFrame(f) end)
        methods.CreateFontString = count(function() return newFrame(f) end)
        methods.SetScript = count(function(self, name, fn) self.scripts[name] = fn end)
        methods.RegisterEvent = count(function(self, e) self.events[e] = true; events = events + 1 end)
        methods.UnregisterEvent = count(function(self, e) self.events[e] = nil end)
        methods.SetMouseClickEnabled = count(function(self, v) self.mouse.click = v end)
        methods.SetMouseMotionEnabled = count(function(self, v) self.mouse.motion = v end)
        methods.SetAlpha = count(function(self, v) self.alpha = v end)
        methods.SetScale = count(function(self, v) self.scale = v end)
        methods.Show = count(function(self) self.shown = true end)
        methods.Hide = count(function(self) self.shown = false end)
        methods.SetText = count(function(self, v) self.text = v end)
        methods.SetTexture = count(function(self, v) self.texture = v end)
        methods.ClearAllPoints = count()
        methods.SetPoint = count(function(self, ...) self.point = { ... } end)
        methods.StartMoving = count(function(self) self.moving = true end)
        methods.StopMovingOrSizing = count(function(self) self.moving = false end)
        methods.GetPoint = function()
            calls = calls + 1
            return "CENTER", UIParent, "CENTER", 10, -20
        end
        methods.SetClampedToScreen = count(function(self, v) self.clamped = v end)
        frames[#frames + 1] = f
        return f
    end

    local function login()
        for _, hook in ipairs(ns.OnLogin) do hook() end
    end

    local function anchorFrame() return frames[1] end
    local function slot(name) -- slot frames are the children created with the anchor as parent
        for _, f in ipairs(frames) do
            if f.parent == anchorFrame() and f.scripts.OnEnter then
                if (name == "autopilot") == (f.order == 1) then return f end
            end
        end
    end

    before_each(function()
        frames, calls, combat, events = {}, 0, false, 0
        ns = loadDisplay()
        ns.db = newDb(ns)
        ns.state = {}
        ns.SetState = function(key, value)
            ns.state[key] = value
            ns.Display:Refresh()
        end
        _G.UIParent = newFrame()
        frames = {}
        _G.CreateFrame = function(_, _, parent)
            local f = newFrame(parent)
            return f
        end
        _G.InCombatLockdown = function() return combat end
        tooltip = { lines = {} }
        _G.GameTooltip = {
            SetOwner = function(_, owner) tooltip.owner = owner end,
            SetText = function(_, text) tooltip.lines = { text } end,
            AddLine = function(_, text) tooltip.lines[#tooltip.lines + 1] = text end,
            Show = function() tooltip.shown = true end,
            Hide = function() tooltip.shown = false; tooltip.owner = nil end,
            GetOwner = function() return tooltip.owner end,
        }
    end)

    after_each(function()
        _G.UIParent, _G.CreateFrame, _G.InCombatLockdown, _G.GameTooltip = nil, nil, nil, nil
    end)

    it("is safe to call before login", function()
        assert.has_no.errors(function()
            ns.Display:Refresh()
            ns.Display:ApplyLayout()
            ns.Display:SetLocked(false)
            ns.Display:ResetPosition()
        end)
        assert.are.equal(0, #frames)
        assert.is_false(ns.db.locked)
    end)

    it("registers one login hook and creates the frames once", function()
        assert.are.equal(1, #ns.OnLogin)
        login()
        local created = #frames
        login()
        assert.are.equal(created, #frames)
        assert.is_true(anchorFrame().clamped)
    end)

    it("uses no OnUpdate script and no timers", function()
        login()
        for _, f in ipairs(frames) do
            assert.is_nil(f.scripts.OnUpdate)
        end
    end)

    it("applies the saved scale and alpha, clamped to a sane range", function()
        ns.db.scale, ns.db.alpha = 1.5, 0.5
        login()
        assert.are.equal(1.5, anchorFrame().scale)
        assert.are.equal(0.5, anchorFrame().alpha)
        ns.db.scale, ns.db.alpha = 99, -3
        ns.Display:ApplyLayout()
        assert.are.equal(3, anchorFrame().scale)
        assert.are.equal(0, anchorFrame().alpha)
    end)

    it("uses the default position, or the saved one", function()
        login()
        assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", -40, -210 }, anchorFrame().point)
        frames = {}
        ns = loadDisplay()
        ns.db = newDb(ns, { position = { "CENTER", "CENTER", 5, 6 } })
        login()
        assert.are.same({ "CENTER", UIParent, "CENTER", 5, 6 }, anchorFrame().point)
    end)

    it("falls back to the default on a corrupt position and clears it", function()
        ns.db.position = { "NOWHERE", 1, "x" }
        login()
        assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", -40, -210 }, anchorFrame().point)
        assert.is_nil(ns.db.position)
    end)

    it("shows nothing when locked and nothing is active", function()
        login()
        assert.is_false(slot("autopilot").shown or false)
        assert.is_false(slot("walk").shown or false)
    end)

    it("shows the active icons with no gap", function()
        login()
        ns.SetState("walk", true)
        assert.is_true(slot("walk").shown)
        assert.are.same({ "TOPLEFT", anchorFrame(), "TOPLEFT", 0, 0 }, slot("walk").point)
        assert.is_false(slot("autopilot").shown or false)
        ns.SetState("autorun", true)
        assert.are.same({ "TOPLEFT", anchorFrame(), "TOPLEFT", 0, 0 }, slot("autopilot").point)
        assert.are.same({ "TOPLEFT", anchorFrame(), "TOPLEFT", 36, 0 }, slot("walk").point)
    end)

    it("draws the leader name escaped", function()
        login()
        ns.SetState("follow", "A|cffff0000B")
        assert.are.equal("A||cffff0000B", slot("autopilot").label.text)
    end)

    it("changes no frame when the state is refreshed unchanged", function()
        login()
        ns.state.follow, ns.state.autorun, ns.state.walk = "Thrall", true, true
        ns.Display:Refresh()
        local before = calls
        for _ = 1, 10 do ns.Display:Refresh() end
        assert.are.equal(before, calls)
    end)

    it("allocates nothing on an unchanged refresh", function()
        login()
        ns.state.follow, ns.state.autorun = "Thrall", true
        ns.Display:Refresh()
        wow.assertNoAllocations(function() ns.Display:Refresh() end, 200)
    end)

    describe("tooltips", function()
        it("shows the state text on hover", function()
            login()
            ns.SetState("autorun", true)
            slot("autopilot").scripts.OnEnter(slot("autopilot"))
            assert.are.same({ "Auto-run is on" }, tooltip.lines)
            ns.SetState("follow", "Thrall")
            slot("autopilot").scripts.OnEnter(slot("autopilot"))
            assert.are.equal("Following Thrall", tooltip.lines[1])
            assert.are.equal("Auto-run is on", tooltip.lines[2])
            ns.SetState("walk", true)
            slot("walk").scripts.OnEnter(slot("walk"))
            assert.are.same({ "Walk mode is on" }, tooltip.lines)
        end)

        it("adds the drag hint only while unlocked", function()
            login()
            ns.SetState("walk", true)
            slot("walk").scripts.OnEnter(slot("walk"))
            assert.are.equal(1, #tooltip.lines)
            ns.Display:SetLocked(false)
            slot("walk").scripts.OnEnter(slot("walk"))
            assert.are.equal("Drag to move. Right-click for options.", tooltip.lines[2])
        end)

        it("hides on leave", function()
            login()
            ns.SetState("walk", true)
            slot("walk").scripts.OnEnter(slot("walk"))
            slot("walk").scripts.OnLeave(slot("walk"))
            assert.is_false(tooltip.shown)
        end)
    end)

    describe("lock and unlock", function()
        it("ignores clicks but keeps hover while locked", function()
            login()
            assert.is_false(slot("walk").mouse.click)
            assert.is_true(slot("walk").mouse.motion)
        end)

        it("shows faint placeholders for both slots when unlocked", function()
            login()
            ns.Display:SetLocked(false)
            assert.is_true(slot("autopilot").shown)
            assert.is_true(slot("walk").shown)
            assert.is_true(slot("walk").alpha < 1)
            assert.is_true(slot("walk").mouse.click)
            ns.SetState("walk", true)
            assert.are.equal(1, slot("walk").alpha)
            assert.are.same({ "TOPLEFT", anchorFrame(), "TOPLEFT", 36, 0 }, slot("walk").point)
        end)

        it("removes the placeholders when locked again", function()
            login()
            ns.Display:SetLocked(false)
            ns.Display:SetLocked(true)
            assert.is_false(slot("autopilot").shown)
            assert.is_true(ns.db.locked)
        end)
    end)

    describe("drag", function()
        local function unlock()
            login()
            ns.Display:SetLocked(false)
        end

        it("moves the anchor and saves the position", function()
            unlock()
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            assert.is_true(anchorFrame().moving)
            f.scripts.OnDragStop(f)
            assert.is_false(anchorFrame().moving)
            assert.are.same({ "CENTER", "CENTER", 10, -20 }, ns.db.position)
        end)

        it("does not start while locked", function()
            login()
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            assert.is_false(anchorFrame().moving)
        end)

        it("does not start in combat", function()
            unlock()
            combat = true
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            assert.is_false(anchorFrame().moving)
        end)

        it("stops and saves when combat starts mid-drag", function()
            unlock()
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_DISABLED")
            assert.is_false(anchorFrame().moving)
            assert.is_not_nil(ns.db.position)
        end)

        it("saves once when the stop arrives twice", function()
            unlock()
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_DISABLED")
            ns.db.position = nil
            f.scripts.OnDragStop(f)
            assert.is_nil(ns.db.position)
        end)
    end)

    describe("right-click", function()
        it("opens the options when unlocked and the function exists", function()
            login()
            local opened = 0
            ns.OpenOptions = function() opened = opened + 1 end
            local f = slot("walk")
            f.scripts.OnMouseUp(f, "RightButton")
            assert.are.equal(0, opened)
            ns.Display:SetLocked(false)
            f.scripts.OnMouseUp(f, "LeftButton")
            assert.are.equal(0, opened)
            f.scripts.OnMouseUp(f, "RightButton")
            assert.are.equal(1, opened)
        end)

        it("does nothing when ns.OpenOptions does not exist", function()
            login()
            ns.Display:SetLocked(false)
            local f = slot("walk")
            assert.has_no.errors(function() f.scripts.OnMouseUp(f, "RightButton") end)
        end)
    end)

    describe("reset", function()
        it("clears the saved position and returns to the default", function()
            ns.db.position = { "CENTER", "CENTER", 5, 6 }
            login()
            ns.Display:ResetPosition()
            assert.is_nil(ns.db.position)
            assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", -40, -210 }, anchorFrame().point)
        end)
    end)

    describe("combat", function()
        it("registers no combat events while locked with nothing queued", function()
            login()
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_ENABLED)
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_DISABLED)
        end)

        it("registers them while unlocked and drops them when locked", function()
            login()
            ns.Display:SetLocked(false)
            assert.is_true(anchorFrame().events.PLAYER_REGEN_ENABLED)
            assert.is_true(anchorFrame().events.PLAYER_REGEN_DISABLED)
            ns.Display:SetLocked(true)
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_ENABLED)
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_DISABLED)
        end)

        it("queues scale, position and lock changes until combat ends", function()
            login()
            combat = true
            ns.db.scale = 2
            ns.Display:ApplyLayout()
            ns.db.position = { "CENTER", "CENTER", 1, 2 }
            ns.Display:ResetPosition()
            ns.Display:SetLocked(false)
            assert.are.equal(1, anchorFrame().scale)
            assert.are.same({ "TOPRIGHT", UIParent, "TOPRIGHT", -40, -210 }, anchorFrame().point)
            assert.is_false(slot("walk").mouse.click)
            assert.is_false(ns.db.locked)
            assert.is_true(anchorFrame().events.PLAYER_REGEN_ENABLED)

            combat = false
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            assert.are.equal(2, anchorFrame().scale)
            assert.is_true(slot("walk").mouse.click)
            assert.is_true(slot("walk").shown)
            -- Still unlocked, so the events stay registered.
            assert.is_true(anchorFrame().events.PLAYER_REGEN_ENABLED)
        end)

        it("unregisters after the queue is applied on a locked anchor", function()
            login()
            combat = true
            ns.Display:ApplyLayout()
            assert.is_true(anchorFrame().events.PLAYER_REGEN_ENABLED)
            combat = false
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_ENABLED)
        end)

        it("still shows and hides icons in combat", function()
            login()
            combat = true
            ns.SetState("walk", true)
            assert.is_true(slot("walk").shown)
            ns.SetState("walk", nil)
            assert.is_false(slot("walk").shown)
        end)
    end)

    describe("debug cycle", function()
        it("steps through fake states and ends with everything off", function()
            login()
            for _ = 1, 6 do ns.Display:DebugCycle() end
            assert.is_nil(ns.state.follow)
            assert.is_false(ns.state.autorun)
            assert.is_false(ns.state.walk)
        end)
    end)
    describe("performance and persistence", function()
        it("starts no timers while idle, refreshing or handling combat events", function()
            local started = 0
            local saved = _G.C_Timer
            _G.C_Timer = {
                After = function() started = started + 1 end,
                NewTimer = function() started = started + 1 end,
                NewTicker = function() started = started + 1 end,
            }
            login()
            ns.Display:SetLocked(false)
            ns.SetState("walk", true)
            ns.SetState("follow", "Thrall")
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_DISABLED")
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            ns.Display:SetLocked(true)
            _G.C_Timer = saved
            assert.are.equal(0, started)
        end)

        it("registers the combat events once, however often the lock is applied", function()
            login()
            ns.Display:SetLocked(false)
            local registered = events
            ns.Display:SetLocked(false)
            ns.Display:ApplyLayout()
            ns.SetState("walk", true)
            assert.are.equal(registered, events)
        end)

        it("changes no frame and allocates nothing on an unchanged refresh while unlocked", function()
            login()
            ns.Display:SetLocked(false)
            ns.state.follow, ns.state.autorun = "Thrall", true
            ns.Display:Refresh()
            local before = calls
            ns.Display:Refresh()
            assert.are.equal(before, calls)
            wow.assertNoAllocations(function() ns.Display:Refresh() end, 200)
        end)

        it("queues alpha with scale and leaves it untouched until combat ends", function()
            login()
            combat = true
            ns.db.alpha = 0.4
            ns.Display:ApplyLayout()
            assert.are.equal(1, anchorFrame().alpha)
            combat = false
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            assert.are.equal(0.4, anchorFrame().alpha)
        end)

        it("does not redraw frames with a combat event when nothing is queued", function()
            login()
            ns.Display:SetLocked(false)
            local before = calls
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_DISABLED")
            assert.are.equal(before, calls)
        end)

        it("restores a dragged position after a reload", function()
            login()
            ns.Display:SetLocked(false)
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            f.scripts.OnDragStop(f)
            local saved, scale, alpha = ns.db.position, 1.7, 0.6
            ns.db.scale, ns.db.alpha = scale, alpha
            frames = {}
            ns = loadDisplay()
            ns.db = newDb(ns, { position = saved, scale = scale, alpha = alpha })
            ns.state = {}
            login()
            assert.are.same({ "CENTER", UIParent, "CENTER", 10, -20 }, anchorFrame().point)
            assert.are.equal(scale, anchorFrame().scale)
            assert.are.equal(alpha, anchorFrame().alpha)
        end)

        it("escapes the leader name in the tooltip", function()
            login()
            ns.SetState("follow", "A|cffff0000B")
            slot("autopilot").scripts.OnEnter(slot("autopilot"))
            assert.are.equal("Following A||cffff0000B", tooltip.lines[1])
        end)

        it("keeps a queued lock change applied by the latest value", function()
            login()
            combat = true
            ns.Display:SetLocked(false)
            ns.Display:SetLocked(true)
            combat = false
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            assert.is_false(slot("walk").mouse.click)
            assert.is_nil(anchorFrame().events.PLAYER_REGEN_ENABLED)
        end)
    end)
    describe("lock mid-drag, live tooltip and bad numbers", function()
        it("ends a drag and saves the spot when locked mid-drag", function()
            login()
            ns.Display:SetLocked(false)
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            ns.Display:SetLocked(true)
            assert.is_false(anchorFrame().moving)
            assert.are.same({ "CENTER", "CENTER", 10, -20 }, ns.db.position)
        end)

        it("ends the drag when a queued lock is applied after combat", function()
            login()
            ns.Display:SetLocked(false)
            local f = slot("autopilot")
            f.scripts.OnDragStart(f)
            combat = true
            ns.Display:SetLocked(true)
            combat = false
            anchorFrame().scripts.OnEvent(anchorFrame(), "PLAYER_REGEN_ENABLED")
            assert.is_false(anchorFrame().moving)
        end)

        it("does not touch the drag when unlocking", function()
            login()
            ns.Display:SetLocked(false)
            assert.is_nil(ns.db.position)
        end)

        it("updates an open tooltip when the hovered slot changes", function()
            login()
            ns.SetState("autorun", true)
            local f = slot("autopilot")
            f.scripts.OnEnter(f)
            assert.are.same({ "Auto-run is on" }, tooltip.lines)
            ns.SetState("follow", "Thrall")
            assert.are.equal("Following Thrall", tooltip.lines[1])
        end)

        it("hides an open tooltip when its slot disappears", function()
            login()
            ns.SetState("walk", true)
            local f = slot("walk")
            f.scripts.OnEnter(f)
            assert.is_true(tooltip.shown)
            ns.SetState("walk", nil)
            assert.is_false(tooltip.shown)
        end)

        it("leaves a tooltip owned by another frame alone", function()
            login()
            ns.SetState("walk", true)
            tooltip.owner, tooltip.shown, tooltip.lines = {}, true, { "other" }
            ns.SetState("walk", nil)
            assert.is_true(tooltip.shown)
            assert.are.same({ "other" }, tooltip.lines)
        end)

        it("falls back to 1 for NaN and non-number scale and alpha", function()
            login()
            for _, bad in ipairs({ 0 / 0, "big", true, {} }) do
                ns.db.scale, ns.db.alpha = bad, bad
                ns.Display:ApplyLayout()
                assert.are.equal(1, anchorFrame().scale)
                assert.are.equal(1, anchorFrame().alpha)
            end
            ns.db.scale, ns.db.alpha = nil, nil
            assert.has_no.errors(function() ns.Display:ApplyLayout() end)
        end)

        it("does not error at login with a bad scale", function()
            ns.db.scale = 0 / 0
            assert.has_no.errors(login)
            assert.are.equal(1, anchorFrame().scale)
        end)
    end)
end)
