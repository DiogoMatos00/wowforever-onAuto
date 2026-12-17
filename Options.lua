local _, ns = ...

local L = ns.L

local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2.0, 0.05
local MIN_ALPHA, MAX_ALPHA, ALPHA_STEP = 0.2, 1.0, 0.05

-- Indicator toggles: setting variable -> module that watches that mode.
local MODULES = {
    OnAuto_showAutorun = "AutoRun",
    OnAuto_showFollow = "Follow",
    OnAuto_showWalk = "Walk",
}

-------------------------------------------------------------------------------
-- Slash text. Pure, no frames. Runs only when the player types.
-------------------------------------------------------------------------------

-- Returns the command for the text typed after /onauto:
-- "options" (empty text), "lock", "unlock", "reset" or "help" (anything else).
-- Case and extra spaces do not matter.
function ns.ParseCommand(msg)
    if type(msg) ~= "string" then
        return "options"
    end
    local text = msg:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if text == "" then
        return "options"
    elseif text == "lock" or text == "unlock" or text == "reset" then
        return text
    end
    return "help"
end

-------------------------------------------------------------------------------
-- Value helpers
-------------------------------------------------------------------------------

local function clamp(value, low, high, default)
    if type(value) ~= "number" or value ~= value then
        return default
    end
    if value < low then
        return low
    elseif value > high then
        return high
    end
    return value
end

-------------------------------------------------------------------------------
-- Settings panel. Registered once, at login, when OnAuto_DB exists.
-------------------------------------------------------------------------------

local category

-- Opens the OnAuto category in the game's Settings panel.
function ns.OpenOptions()
    if not category then
        return
    end
    -- Unverified on Forever: opening the panel during combat (the panel is
    -- Blizzard's own, so this should not taint, but check it in game).
    Settings.OpenToCategory(ns.categoryID)
end

-- Value-changed callbacks. Each is created once at load and allocates nothing
-- when called.
local function onIndicatorChanged(setting, value)
    local name = MODULES[setting:GetVariable()]
    local module = name and ns[name]
    if module and module.SetEnabled then
        module:SetEnabled(value)
    end
    ns.Display:Refresh()
end

local function onLockChanged(_, value)
    ns.Display:SetLocked(value)
end

local function onLayoutChanged()
    ns.Display:ApplyLayout()
end

local function onResetClicked()
    ns.Display:ResetPosition()
end

-- Registers a checkbox bound to ns.db[key].
local function addCheckbox(variable, key, name, tooltip, callback)
    local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db,
        Settings.VarType.Boolean, name, ns.DEFAULTS[key])
    setting:SetValueChangedCallback(callback)
    Settings.CreateCheckbox(category, setting, tooltip)
end

local function formatValue(value)
    return string.format("%.2f", value)
end

local function addSlider(variable, key, name, tooltip, low, high, step)
    local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db,
        Settings.VarType.Number, name, ns.DEFAULTS[key])
    setting:SetValueChangedCallback(onLayoutChanged)
    local options = Settings.CreateSliderOptions(low, high, step)
    -- MinimalSliderWithSteppersMixin.Label.Right with a formatter is the pattern of
    -- Blizzard_ImplementationReadme.lua on the forever branch. Two decimals keep
    -- float steps such as 0.55 from showing as 0.5500000001.
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatValue)
    Settings.CreateSlider(category, setting, options, tooltip)
end

local function register()
    local db = ns.db
    if category or not db or not Settings then
        return
    end
    -- A hand-edited saved file may hold out-of-range values.
    db.scale = clamp(db.scale, MIN_SCALE, MAX_SCALE, ns.DEFAULTS.scale)
    db.alpha = clamp(db.alpha, MIN_ALPHA, MAX_ALPHA, ns.DEFAULTS.alpha)

    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("OnAuto")
    ns.categoryID = category:GetID()

    addCheckbox("OnAuto_showAutorun", "showAutorun", L["OPT_SHOW_AUTORUN"], L["OPT_SHOW_AUTORUN_TIP"], onIndicatorChanged)
    addCheckbox("OnAuto_showFollow", "showFollow", L["OPT_SHOW_FOLLOW"], L["OPT_SHOW_FOLLOW_TIP"], onIndicatorChanged)
    addCheckbox("OnAuto_showLeaderName", "showLeaderName", L["OPT_SHOW_LEADER"], L["OPT_SHOW_LEADER_TIP"], onIndicatorChanged)
    addCheckbox("OnAuto_showWalk", "showWalk", L["OPT_SHOW_WALK"], L["OPT_SHOW_WALK_TIP"], onIndicatorChanged)
    addCheckbox("OnAuto_locked", "locked", L["OPT_LOCK"], L["OPT_LOCK_TIP"], onLockChanged)
    addSlider("OnAuto_scale", "scale", L["OPT_SCALE"], L["OPT_SCALE_TIP"], MIN_SCALE, MAX_SCALE, SCALE_STEP)
    addSlider("OnAuto_alpha", "alpha", L["OPT_ALPHA"], L["OPT_ALPHA_TIP"], MIN_ALPHA, MAX_ALPHA, ALPHA_STEP)

    -- Unverified on Forever: the button initializer arguments follow
    -- Blizzard_SettingControls.lua (name, buttonText, click, tooltip, addSearchTags).
    layout:AddInitializer(CreateSettingsButtonInitializer(L["OPT_RESET_POSITION"],
        L["OPT_RESET_BUTTON"], onResetClicked, L["OPT_RESET_TIP"], true))

    Settings.RegisterAddOnCategory(category)
end

ns.OnLogin[#ns.OnLogin + 1] = register

-------------------------------------------------------------------------------
-- /onauto
-------------------------------------------------------------------------------

-- In combat the display queues the change, so say when it will apply.
local function printDone(message)
    if InCombatLockdown and InCombatLockdown() then
        print(message .. " " .. L["MSG_AFTER_COMBAT"])
    else
        print(message)
    end
end

-- Handles /onauto <msg>: opens the options, runs lock, unlock or reset, or
-- prints the help line.
function ns.HandleSlash(msg)
    local command = ns.ParseCommand(msg)
    if command == "options" then
        ns.OpenOptions()
    elseif command == "lock" then
        ns.Display:SetLocked(true)
        printDone(L["MSG_LOCKED"])
    elseif command == "unlock" then
        ns.Display:SetLocked(false)
        printDone(L["MSG_UNLOCKED"])
    elseif command == "reset" then
        ns.Display:ResetPosition()
        printDone(L["MSG_RESET"])
    else
        print(L["MSG_HELP"])
    end
end
