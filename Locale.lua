local _, ns = ...

-- All user-facing strings live here. Missing keys fall back to the key itself.
local L = setmetatable({}, {
    __index = function(_, key)
        return key
    end,
})

L["OPTIONS_COMING_SOON"] = "OnAuto: options coming soon."

L["TIP_AUTORUN"] = "Auto-run is on"
L["TIP_FOLLOW"] = "Following %s"
L["TIP_WALK"] = "Walk mode is on"
L["TIP_DRAG_HINT"] = "Drag to move. Right-click for options."
L["TIP_PLACEHOLDER_AUTOPILOT"] = "OnAuto: auto-run and follow icon"
L["TIP_PLACEHOLDER_WALK"] = "OnAuto: walk mode icon"

ns.L = L
