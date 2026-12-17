local _, ns = ...

ns.SCHEMA_VERSION = 1

-- position = nil means the default position, so it has no entry here.
ns.DEFAULTS = {
    showAutorun = true,
    showFollow = true,
    showLeaderName = true,
    showWalk = true,
    locked = true,
    scale = 1.0,
    alpha = 1.0,
    schemaVersion = ns.SCHEMA_VERSION,
}

-- Fills missing keys of `saved` from `defaults`, keeps valid existing values and
-- replaces values of the wrong type. Nested tables are rebuilt key by key, so
-- no table is shared with `defaults`. Runs once per session. Returns `saved`
-- (or a fresh table if `saved` is not a table).
local function mergeDefaults(saved, defaults)
    if type(saved) ~= "table" then
        saved = {}
    end
    for key, default in pairs(defaults) do
        local current = saved[key]
        if type(default) == "table" then
            saved[key] = mergeDefaults(current, default)
        elseif type(current) ~= type(default) then
            saved[key] = default
        end
    end
    return saved
end

ns.MergeDefaults = mergeDefaults

-- Version 1 is the first schema, so there is nothing to convert yet.
function ns.Migrate(db)
    db.schemaVersion = ns.SCHEMA_VERSION
end
