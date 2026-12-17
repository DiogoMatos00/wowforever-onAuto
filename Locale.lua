local _, ns = ...

-- All user-facing strings live here. Missing keys fall back to the key itself.
local L = setmetatable({}, {
    __index = function(_, key)
        return key
    end,
})

L["TIP_AUTORUN"] = "Auto-run is on"
L["TIP_FOLLOW"] = "Following %s"
L["TIP_WALK"] = "Walk mode is on"
L["TIP_DRAG_HINT"] = "Drag to move. Right-click for options."
L["TIP_PLACEHOLDER_AUTOPILOT"] = "OnAuto: auto-run and follow icon"
L["TIP_PLACEHOLDER_WALK"] = "OnAuto: walk mode icon"

-- Options (#4)
L["OPT_SHOW_AUTORUN"] = "Show auto-run indicator"
L["OPT_SHOW_AUTORUN_TIP"] = "Show an icon while auto-run is on."
L["OPT_SHOW_FOLLOW"] = "Show follow indicator"
L["OPT_SHOW_FOLLOW_TIP"] = "Show an icon while you follow another player."
L["OPT_SHOW_LEADER"] = "Show leader name"
L["OPT_SHOW_LEADER_TIP"] = "Show the name of the player you follow under the icon."
L["OPT_SHOW_WALK"] = "Show walk mode indicator"
L["OPT_SHOW_WALK_TIP"] = "Show an icon while walk mode is on."
L["OPT_LOCK"] = "Lock position"
L["OPT_LOCK_TIP"] = "When unlocked, drag the icon to move it. Right-click it for these options."
L["OPT_SCALE"] = "Scale"
L["OPT_SCALE_TIP"] = "Size of the icons."
L["OPT_ALPHA"] = "Opacity"
L["OPT_ALPHA_TIP"] = "How see-through the icons are."
L["OPT_RESET_POSITION"] = "Position"
L["OPT_RESET_BUTTON"] = "Reset position"
L["OPT_RESET_TIP"] = "Move the icons back to the default place."
L["MSG_LOCKED"] = "OnAuto: position locked."
L["MSG_UNLOCKED"] = "OnAuto: position unlocked. Drag the icon to move it."
L["MSG_RESET"] = "OnAuto: position reset."
L["MSG_AFTER_COMBAT"] = "(Applies when combat ends.)"
L["MSG_HELP"] = "OnAuto: /onauto opens the options. /onauto lock, /onauto unlock, /onauto reset."

ns.L = L
