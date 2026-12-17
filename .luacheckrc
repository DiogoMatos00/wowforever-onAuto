std = "lua51"
max_line_length = false
exclude_files = { ".worktrees/", ".release/" }

-- Globals the addon is allowed to write.
globals = {
    "OnAuto_DB",
    "SLASH_ONAUTO1",
    "SlashCmdList",
}

-- WoW API the addon reads. Keep this list short so typos in API names are flagged.
read_globals = {
    "CreateFrame", "UIParent", "GameTooltip", "hooksecurefunc", "InCombatLockdown",
    "GetUnitSpeed", "IsPlayerMoving", "IsMounted", "IsSwimming", "IsFlying", "IsFalling",
    "C_Timer", "C_AddOns", "C_AddOnProfiler", "Enum", "Settings",
    "CreateSettingsButtonInitializer", "EventRegistry", "issecretvalue", "canaccessvalue",
    "GetBuildInfo", "UpdateAddOnMemoryUsage", "GetAddOnMemoryUsage",
    "ToggleAutoRun", "StartAutoRun", "StopAutoRun", "ToggleRun",
    "MoveForwardStart", "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart", "JumpOrAscendStart",
    "UnitIsDeadOrGhost", "UnitOnTaxi",
    "print", "date", "time", "GetTime", "strtrim", "strsplit", "format", "wipe",
    "tinsert", "tremove", "MinimalSliderWithSteppersMixin",
}

-- The probe tool registers its own slash command.
files["tools/probe/"] = {
    globals = { "SLASH_ONAUTOPROBE1" },
}

-- Test files get the busted globals; the helpers install WoW stubs.
files["spec/"] = {
    std = "+busted",
    globals = {
        "CreateFrame", "C_Timer", "hooksecurefunc", "print", "issecretvalue",
        "InCombatLockdown", "UIParent", "GameTooltip", "Settings",
        "CreateSettingsButtonInitializer", "MinimalSliderWithSteppersMixin",
        "GetUnitSpeed", "IsSwimming", "IsFlying", "IsPlayerMoving", "canaccessvalue", "ToggleRun",
        "EventRegistry",
    },
}
