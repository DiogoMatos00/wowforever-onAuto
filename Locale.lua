local _, ns = ...

-- All user-facing strings live here. Missing keys fall back to the key itself.
local L = setmetatable({}, {
    __index = function(_, key)
        return key
    end,
})

L["OPTIONS_COMING_SOON"] = "OnAuto: options coming soon."

ns.L = L
