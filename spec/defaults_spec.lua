local wow = require("spec.support.wow")

local function loadAddon(ns)
    for _, file in ipairs({ "Locale.lua", "Defaults.lua" }) do
        wow.loadAddonFile(file, ns)
    end
    return ns
end

describe("Defaults", function()
    local ns

    before_each(function()
        ns = loadAddon({})
    end)

    it("holds every default value", function()
        local d = ns.DEFAULTS
        assert.is_true(d.showAutorun)
        assert.is_true(d.showFollow)
        assert.is_true(d.showLeaderName)
        assert.is_true(d.showWalk)
        assert.is_true(d.locked)
        assert.are.equal(1.0, d.scale)
        assert.are.equal(1.0, d.alpha)
        assert.is_nil(d.position)
        assert.are.equal(1, d.schemaVersion)
    end)

    it("fills a fresh table from the defaults", function()
        local db = ns.MergeDefaults(nil, ns.DEFAULTS)
        for key, value in pairs(ns.DEFAULTS) do
            assert.are.equal(value, db[key])
        end
    end)

    it("fills only the missing key and keeps existing values", function()
        local saved = { showAutorun = false, scale = 1.5, locked = false }
        local db = ns.MergeDefaults(saved, ns.DEFAULTS)
        assert.is_false(db.showAutorun)
        assert.are.equal(1.5, db.scale)
        assert.is_false(db.locked)
        assert.is_true(db.showWalk)
        assert.are.equal(1.0, db.alpha)
    end)

    it("replaces values of the wrong type", function()
        local saved = { scale = "big", locked = 1, showFollow = {} }
        local db = ns.MergeDefaults(saved, ns.DEFAULTS)
        assert.are.equal(1.0, db.scale)
        assert.is_true(db.locked)
        assert.is_true(db.showFollow)
    end)

    it("replaces a non-table saved value", function()
        assert.are.equal(true, ns.MergeDefaults("junk", ns.DEFAULTS).locked)
        assert.are.equal(true, ns.MergeDefaults(42, ns.DEFAULTS).locked)
    end)

    it("does not share tables with the defaults", function()
        local defaults = { nested = { list = { 1, 2 }, flag = true } }
        local db = ns.MergeDefaults({}, defaults)
        assert.are_not.equal(defaults.nested, db.nested)
        assert.are_not.equal(defaults.nested.list, db.nested.list)
        db.nested.list[1] = 99
        db.nested.flag = false
        assert.are.equal(1, defaults.nested.list[1])
        assert.is_true(defaults.nested.flag)
    end)

    it("repairs a nested table of the wrong type", function()
        local defaults = { nested = { flag = true } }
        local db = ns.MergeDefaults({ nested = "x" }, defaults)
        assert.is_true(db.nested.flag)
    end)

    it("migrates to the current schema version", function()
        local db = { schemaVersion = 0 }
        ns.Migrate(db)
        assert.are.equal(ns.SCHEMA_VERSION, db.schemaVersion)
    end)

    it("returns the key for a missing locale string", function()
        assert.are.equal("SOME_KEY", ns.L["SOME_KEY"])
    end)
end)
