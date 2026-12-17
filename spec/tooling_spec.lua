local wow = require("spec.support.wow")

local function fails(fn)
    return not pcall(wow.assertNoAllocations, fn, 100)
end

describe("assertNoAllocations, subtle cases", function()
    it("fails for a new string built by concatenation", function()
        local i = 0
        assert.is_true(fails(function() i = i + 1; return "key" .. i end))
    end)

    it("fails for a new closure", function()
        local i = 0
        assert.is_true(fails(function() i = i + 1; return function() return i end end))
    end)

    it("fails for a table built from varargs", function()
        assert.is_true(fails(function(...) return { ... } end))
    end)

    it("passes when a preallocated table is reused", function()
        local t = {}
        assert.is_false(fails(function() t[1] = (t[1] or 0) + 1 end))
    end)

    it("passes for a call to an existing function", function()
        local f = function(a, b) return a * b + 1 end
        assert.is_false(fails(function() return f(3, 4) end))
    end)

    it("passes for a value created once during the warm-up (interned string)", function()
        assert.is_false(fails(function() return "a" .. "b" end))
    end)

    it("passes the error from fn on and restarts the collector", function()
        local err = { code = 7 }
        local ok, got = pcall(wow.assertNoAllocations, function() error(err) end, 5)
        assert.is_false(ok)
        assert.equals(err, got)
        local before = collectgarbage("count")
        for _ = 1, 200000 do local _ = { 1, 2, 3 } end
        assert.is_true(collectgarbage("count") - before < 4000)
    end)

    it("restarts the collector after a failure", function()
        fails(function() return {} end)
        local before = collectgarbage("count")
        for _ = 1, 200000 do local _ = { 1, 2, 3 } end
        -- about 15 MB if the collector were still stopped
        assert.is_true(collectgarbage("count") - before < 4000)
    end)
end)

describe("scripts/check-perf.sh", function()
    local dir

    local function write(path, text)
        os.execute("mkdir -p '" .. dir .. "/" .. (path:match("^(.*)/[^/]+$") or "") .. "'")
        local f = assert(io.open(dir .. "/" .. path, "w"))
        f:write(text)
        f:close()
    end

    local function run()
        local ok = os.execute("sh '" .. dir .. "/scripts/check-perf.sh' >/dev/null 2>&1")
        return ok == true or ok == 0
    end

    before_each(function()
        dir = os.tmpname()
        os.remove(dir)
        os.execute("mkdir -p '" .. dir .. "/scripts'")
        os.execute("cp scripts/check-perf.sh '" .. dir .. "/scripts/'")
    end)

    after_each(function()
        os.execute("rm -rf '" .. dir .. "'")
    end)

    it("passes when no addon file uses OnUpdate", function()
        write("Core.lua", "local x = 1\n")
        assert.is_true(run())
    end)

    it("fails when an addon file uses OnUpdate", function()
        write("Core.lua", 'frame:SetScript("OnUpdate", f)\n')
        assert.is_false(run())
    end)

    it("fails for an addon file in a subfolder", function()
        write("modules/Move.lua", 'frame:SetScript("OnUpdate", f)\n')
        assert.is_false(run())
    end)

    it("ignores tools/, spec/ and scripts/", function()
        write("tools/probe/Probe.lua", "-- OnUpdate\n")
        write("spec/a_spec.lua", "-- OnUpdate\n")
        write("scripts/x.lua", "-- OnUpdate\n")
        assert.is_true(run())
    end)
end)
