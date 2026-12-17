-- Local stand-ins for the game API. Core.lua only needs these at load time.
local function loadCore()
    local events, scripts = {}, {}
    local frame = {
        RegisterEvent = function(_, e) events[e] = true end,
        UnregisterEvent = function(_, e) events[e] = nil end,
        SetScript = function(_, name, fn) scripts[name] = fn end,
    }
    _G.CreateFrame = function() return frame end
    _G.SlashCmdList = {}
    _G.OnAuto_DB = nil

    local ns = {}
    for _, file in ipairs({ "Locale.lua", "Defaults.lua", "Core.lua" }) do
        local chunk = assert(loadfile(file))
        chunk("OnAuto", ns)
    end
    return ns, frame, events, scripts
end

-- Counts memory growth over n calls with the collector stopped.
local function allocatedBytes(fn, n)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, n do fn() end
    local after = collectgarbage("count")
    collectgarbage("restart")
    return (after - before) * 1024
end

describe("Core", function()
    local ns, frame, events, scripts

    before_each(function()
        ns, frame, events, scripts = loadCore()
    end)

    after_each(function()
        _G.CreateFrame, _G.SlashCmdList, _G.OnAuto_DB = nil, nil, nil
        _G.SLASH_ONAUTO1 = nil
    end)

    describe("SetState", function()
        it("stores the value", function()
            ns.SetState("autorun", true)
            assert.is_true(ns.state.autorun)
            ns.SetState("follow", "Thrall")
            assert.are.equal("Thrall", ns.state.follow)
            ns.SetState("autorun", nil)
            assert.is_nil(ns.state.autorun)
        end)

        it("refreshes the display when the value changes", function()
            local calls = 0
            ns.Display = { Refresh = function() calls = calls + 1 end }
            ns.SetState("walk", true)
            assert.are.equal(1, calls)
        end)

        it("does nothing when the value is unchanged", function()
            local calls = 0
            ns.Display = { Refresh = function() calls = calls + 1 end }
            ns.SetState("walk", true)
            ns.SetState("walk", true)
            ns.SetState("follow", nil)
            assert.are.equal(1, calls)
        end)

        it("works without a display", function()
            ns.Display = nil
            assert.has_no.errors(function() ns.SetState("autorun", true) end)
        end)

        it("allocates nothing when the value is unchanged", function()
            ns.SetState("follow", "Thrall")
            local bytes = allocatedBytes(function() ns.SetState("follow", "Thrall") end, 1000)
            assert.are.equal(0, bytes)
        end)
    end)

    describe("events", function()
        it("registers only ADDON_LOADED and PLAYER_LOGIN", function()
            local count = 0
            for e in pairs(events) do
                assert.is_true(e == "ADDON_LOADED" or e == "PLAYER_LOGIN")
                count = count + 1
            end
            assert.are.equal(2, count)
            assert.is_nil(scripts.OnUpdate)
        end)

        it("ignores other addons", function()
            scripts.OnEvent(frame, "ADDON_LOADED", "Other")
            assert.is_nil(ns.db)
            assert.is_true(events.ADDON_LOADED)
        end)

        it("sets up the saved data and unregisters ADDON_LOADED", function()
            scripts.OnEvent(frame, "ADDON_LOADED", "OnAuto")
            assert.are.equal(_G.OnAuto_DB, ns.db)
            assert.is_true(ns.db.showWalk)
            assert.are.equal(1, ns.db.schemaVersion)
            assert.is_nil(events.ADDON_LOADED)
        end)

        it("keeps saved values and survives a corrupted table", function()
            _G.OnAuto_DB = { scale = 2, alpha = "x" }
            scripts.OnEvent(frame, "ADDON_LOADED", "OnAuto")
            assert.are.equal(2, ns.db.scale)
            assert.are.equal(1.0, ns.db.alpha)
            _G.OnAuto_DB = "garbage"
            assert.has_no.errors(function()
                scripts.OnEvent(frame, "ADDON_LOADED", "OnAuto")
            end)
            assert.is_true(ns.db.locked)
        end)

        it("runs the login hooks once and unregisters PLAYER_LOGIN", function()
            local ran = 0
            ns.OnLogin[1] = function() ran = ran + 1 end
            scripts.OnEvent(frame, "PLAYER_LOGIN")
            assert.are.equal(1, ran)
            assert.is_nil(events.PLAYER_LOGIN)
        end)
    end)

    describe("load footprint", function()
        it("creates only OnAuto_DB and SLASH_ONAUTO1 as globals", function()
            _G.SLASH_ONAUTO1, _G.OnAuto_DB = nil, nil
            local before = {}
            for k in pairs(_G) do before[k] = true end
            local ns2, frame2, _, scripts2 = loadCore()
            scripts2.OnEvent(frame2, "ADDON_LOADED", "OnAuto")
            scripts2.OnEvent(frame2, "PLAYER_LOGIN")
            local created = {}
            for k in pairs(_G) do
                if not before[k] then created[#created + 1] = k end
            end
            table.sort(created)
            assert.are.same({ "OnAuto_DB", "SLASH_ONAUTO1" }, created)
            local slash = {}
            for k in pairs(_G.SlashCmdList) do slash[#slash + 1] = k end
            assert.are.same({ "ONAUTO" }, slash)
            assert.is_not_nil(ns2.db)
        end)

        it("fills every default on a first load and keeps position unset", function()
            scripts.OnEvent(frame, "ADDON_LOADED", "OnAuto")
            for key, value in pairs(ns.DEFAULTS) do
                assert.are.equal(value, _G.OnAuto_DB[key])
            end
            assert.is_nil(_G.OnAuto_DB.position)
        end)

        it("replaces a non-table saved variable with a full default table", function()
            _G.OnAuto_DB = 42
            scripts.OnEvent(frame, "ADDON_LOADED", "OnAuto")
            assert.are.equal("table", type(_G.OnAuto_DB))
            assert.is_true(_G.OnAuto_DB.showLeaderName)
            assert.are.equal(1, _G.OnAuto_DB.schemaVersion)
        end)

        it("does not touch the saved data for other addons or on login", function()
            _G.OnAuto_DB = { scale = 3 }
            scripts.OnEvent(frame, "ADDON_LOADED", "Other")
            scripts.OnEvent(frame, "PLAYER_LOGIN")
            assert.are.same({ scale = 3 }, _G.OnAuto_DB)
        end)

        it("lists the files in load order in the .toc", function()
            local toc = assert(io.open("OnAuto.toc")):read("*a")
            assert.is_truthy(toc:find("## Interface: 16001", 1, true))
            assert.is_truthy(toc:find("## SavedVariables: OnAuto_DB", 1, true))
            local files = {}
            for line in toc:gmatch("[^\r\n]+") do
                if not line:find("^#") then files[#files + 1] = line end
            end
            assert.are.same({ "Locale.lua", "Defaults.lua", "Core.lua" }, files)
        end)
    end)

    describe("slash command", function()
        it("prints the placeholder line", function()
            assert.are.equal("/onauto", _G.SLASH_ONAUTO1)
            local printed
            local realPrint = _G.print
            _G.print = function(msg) printed = msg end
            _G.SlashCmdList.ONAUTO("")
            _G.print = realPrint
            assert.are.equal("OnAuto: options coming soon.", printed)
        end)
    end)
end)
