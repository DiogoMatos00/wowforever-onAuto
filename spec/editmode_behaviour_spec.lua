local wow = require("spec.support.wow")

-- Drives Display.lua and EditMode.lua together with recording frames.
describe("Edit Mode behaviour", function()
    local ns, frames, combat, tooltip, callbacks, opened, writes

    local function noop() end

    local function newFrame(parent)
        local f = { scripts = {}, events = {}, parent = parent, mouse = {}, moving = false }
        local methods = {}
        setmetatable(f, { __index = function(_, name)
            if methods[name] then return methods[name] end
            if name:find("^%u") then return noop end
        end })
        methods.CreateTexture = function() return newFrame(f) end
        methods.CreateFontString = function() return newFrame(f) end
        methods.SetScript = function(self, n, fn) self.scripts[n] = fn end
        methods.RegisterEvent = function(self, e) self.events[e] = true end
        methods.UnregisterEvent = function(self, e) self.events[e] = nil end
        methods.SetMouseClickEnabled = function(self, v) self.mouse.click = v end
        methods.Show = function(self) self.shown = true end
        methods.Hide = function(self) self.shown = false end
        methods.StartMoving = function(self) self.moving = true end
        methods.StopMovingOrSizing = function(self) self.moving = false end
        methods.GetPoint = function() return "CENTER", _G.UIParent, "CENTER", 10, -20 end
        frames[#frames + 1] = f
        return f
    end

    local function anchor() return frames[1] end
    local function slot()
        for _, f in ipairs(frames) do
            if f.parent == anchor() and f.scripts.OnEnter and f.order == 1 then return f end
        end
    end
    local function enter() callbacks["EditMode.Enter"]() end
    local function exit() callbacks["EditMode.Exit"]() end
    local function regen(ev) anchor().scripts.OnEvent(anchor(), ev) end

    before_each(function()
        frames, combat, callbacks, opened, writes = {}, false, {}, 0, {}
        tooltip = { lines = {} }
        _G.UIParent = newFrame()
        frames = {}
        _G.CreateFrame = function(_, _, parent) return newFrame(parent) end
        _G.InCombatLockdown = function() return combat end
        _G.GameTooltip = {
            SetOwner = function() end,
            SetText = function(_, t) tooltip.lines = { t } end,
            AddLine = function(_, t) tooltip.lines[#tooltip.lines + 1] = t end,
            Show = function() end, Hide = function() end, GetOwner = function() end,
        }
        -- A strict registry: any write to it besides the method call is recorded.
        local registry = setmetatable({}, {
            __newindex = function(_, k) writes[#writes + 1] = k end,
        })
        rawset(registry, "RegisterCallback", function(_, event, func) callbacks[event] = func end)
        _G.EventRegistry = registry
        ns = { OnLogin = {}, state = {}, OpenOptions = function() opened = opened + 1 end }
        ns.SetState = function(k, v) ns.state[k] = v end
        for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Display.lua", "EditMode.lua" }) do
            wow.loadAddonFile(file, ns)
        end
        ns.db = ns.MergeDefaults({}, ns.DEFAULTS)
    end)

    after_each(function()
        _G.UIParent, _G.CreateFrame, _G.InCombatLockdown, _G.GameTooltip, _G.EventRegistry =
            nil, nil, nil, nil, nil
    end)

    local function login() for _, h in ipairs(ns.OnLogin) do h() end end

    it("shows the placeholders and the drag hint on Enter, hides them on Exit", function()
        login()
        assert.is_falsy(slot().shown)
        enter()
        assert.is_true(slot().shown)
        slot().scripts.OnEnter(slot())
        assert.are.equal(ns.L and ns.L["TIP_DRAG_HINT"] or tooltip.lines[#tooltip.lines], tooltip.lines[#tooltip.lines])
        assert.is_true(#tooltip.lines >= 2)
        exit()
        assert.is_false(slot().shown)
    end)

    it("allows a drag during Edit Mode and not after it", function()
        login()
        slot().scripts.OnDragStart(slot())
        assert.is_false(anchor().moving)
        enter()
        slot().scripts.OnDragStart(slot())
        assert.is_true(anchor().moving)
        exit()
        assert.is_false(anchor().moving)
        slot().scripts.OnDragStart(slot())
        assert.is_false(anchor().moving)
    end)

    it("stops a drag in progress and saves the position on Exit", function()
        login()
        enter()
        slot().scripts.OnDragStart(slot())
        exit()
        assert.is_false(anchor().moving)
        assert.are.same({ "CENTER", "CENTER", 10, -20 }, ns.db.position)
        -- a late drag-stop from the game saves nothing more
        ns.db.position = nil
        slot().scripts.OnDragStop(slot())
        assert.is_nil(ns.db.position)
    end)

    it("never writes db.locked", function()
        login()
        local real = ns.db
        local proxy = setmetatable({}, {
            __index = real,
            __newindex = function(_, k, v)
                assert.are_not.equal("locked", k)
                real[k] = v
            end,
        })
        ns.db = proxy
        enter(); exit(); enter(); exit()
        combat = true
        enter(); exit()
        combat = false
        regen("PLAYER_REGEN_ENABLED")
        assert.is_true(real.locked)
    end)

    it("writes no globals and nothing to EventRegistry", function()
        local before = {}
        for k in pairs(_G) do before[k] = true end
        login()
        enter(); exit()
        for k in pairs(_G) do
            assert.is_true(before[k], "new global: " .. tostring(k))
        end
        assert.are.same({}, writes)
    end)

    it("registers combat events only while unlocked by Edit Mode", function()
        login()
        assert.is_nil(anchor().events.PLAYER_REGEN_ENABLED)
        enter()
        assert.is_true(anchor().events.PLAYER_REGEN_ENABLED)
        exit()
        assert.is_nil(anchor().events.PLAYER_REGEN_ENABLED)
        assert.is_nil(anchor().events.PLAYER_REGEN_DISABLED)
    end)

    it("queues Enter in combat and applies it when combat ends", function()
        login()
        combat = true
        enter()
        assert.is_false(slot().mouse.click)
        assert.is_true(anchor().events.PLAYER_REGEN_ENABLED)
        combat = false
        regen("PLAYER_REGEN_ENABLED")
        assert.is_true(slot().mouse.click)
        assert.is_true(slot().shown)
    end)

    it("queues Exit in combat, then relocks when combat ends", function()
        login()
        enter()
        combat = true
        exit()
        assert.is_true(slot().mouse.click) -- not changed in combat
        combat = false
        regen("PLAYER_REGEN_ENABLED")
        assert.is_false(slot().mouse.click)
        assert.is_nil(anchor().events.PLAYER_REGEN_ENABLED)
    end)

    it("an Enter and Exit that both happen in combat end locked", function()
        login()
        combat = true
        enter(); exit()
        combat = false
        regen("PLAYER_REGEN_ENABLED")
        assert.is_false(slot().mouse.click)
        assert.is_nil(anchor().events.PLAYER_REGEN_ENABLED)
    end)

    it("a drag in progress stops when combat starts during Edit Mode", function()
        login()
        enter()
        slot().scripts.OnDragStart(slot())
        regen("PLAYER_REGEN_DISABLED")
        assert.is_false(anchor().moving)
        assert.is_not_nil(ns.db.position)
    end)

    it("right-click opens the options during Edit Mode only", function()
        login()
        local f = slot()
        f.scripts.OnMouseUp(f, "RightButton")
        assert.are.equal(0, opened)
        enter()
        f.scripts.OnMouseUp(f, "RightButton")
        assert.are.equal(1, opened)
    end)

    it("Enter and Exit repeated do not create frames or leak", function()
        login()
        local n = #frames
        enter(); exit()
        wow.assertNoAllocations(function() enter(); exit() end)
        assert.are.equal(n, #frames)
    end)
end)
