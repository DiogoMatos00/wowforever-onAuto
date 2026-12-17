local _, ns = ...

-- Auto-run indicator. The game has no "is auto-run on" query, so the state is
-- inferred: post-hooks on the key binding functions and a few safety-net events
-- feed a pure reducer. Display only: this file never starts or stops movement.

local AutoRun = {}
ns.AutoRun = AutoRun

-- Kill switch. Set to false to remove the whole indicator if in-game testing
-- shows it is unreliable. Nothing is hooked or registered while it is false.
AutoRun.ENABLED = true

-------------------------------------------------------------------------------
-- Reducer: pure, no WoW calls.
-------------------------------------------------------------------------------

-- Returns the new auto-run state (true, false or nil) for an input.
--   toggle:                    true -> false; otherwise true only if `moving`
--                              (in game the client can fire PLAYER_STOPPED_MOVING
--                              before the toggle hook, so a blind flip would turn
--                              the icon back on after the second press)
--   start:                     true
--   stop, forward, backward:   false (pressing forward or back cancels auto-run)
--   stopped_moving:            false
--   leaving_world, dead,
--   control_lost:              false
--   strafe, jump, unknown:     unchanged (auto-run continues)
function AutoRun.Reduce(current, input, moving)
    if input == "toggle" then
        if current == true then
            return false
        end
        return moving == true
    elseif input == "start" then
        return true
    elseif input == "stop" or input == "forward" or input == "backward"
        or input == "stopped_moving" or input == "leaving_world"
        or input == "dead" or input == "control_lost" then
        return false
    end
    return current
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------

local Reduce = AutoRun.Reduce

-- Global function name -> input name.
-- Verified in wow-ui-source (forever branch, Blizzard_FrameXML/Bindings_Camelot.xml):
-- the bindings call these globals by name.
-- Unverified on Forever: that the globals exist as hookable functions at login
-- (they are defined by the client, not by Lua in the UI source). Each hook is
-- guarded by an existence check, so a missing one is skipped.
local HOOKS = {
    ToggleAutoRun = "toggle",
    StartAutoRun = "start",
    StopAutoRun = "stop",
    MoveForwardStart = "forward",
    MoveBackwardStart = "backward",
    StrafeLeftStart = "strafe",
    StrafeRightStart = "strafe",
    JumpOrAscendStart = "jump",
}

-- Event name -> input name. All four are verified in the Forever API
-- documentation (Blizzard_APIDocumentationGenerated).
local EVENTS = {
    PLAYER_STOPPED_MOVING = "stopped_moving",
    PLAYER_LEAVING_WORLD = "leaving_world",
    PLAYER_DEAD = "dead",
    PLAYER_CONTROL_LOST = "control_lost",
}

local enabled = false -- true while the indicator is on
local hooksInstalled = false
local watching = false
local frame -- the event frame; nil until PLAYER_LOGIN

local function onEvent(_, event)
    if enabled then
        ns.SetState("autorun", Reduce(ns.state.autorun, EVENTS[event]))
    end
end

-- One function per input, created once at install time and reused for every call.
-- A hook runs after the original, so it can only observe.
local hookFunctions = {}
-- True only when the client says the player is moving. A missing function or
-- a secret return counts as not moving, so a toggle never shows an unconfirmed
-- icon. Called from the toggle hook only, after the client applied the toggle.
local function isMoving()
    if type(IsPlayerMoving) ~= "function" then
        return false
    end
    local moving = IsPlayerMoving()
    if issecretvalue and issecretvalue(moving) then
        return false
    end
    return moving == true
end

local function hookFor(input)
    local fn = hookFunctions[input]
    if not fn then
        if input == "toggle" then
            fn = function()
                if enabled then
                    ns.SetState("autorun", Reduce(ns.state.autorun, input, isMoving()))
                end
            end
        else
            fn = function()
                if enabled then
                    ns.SetState("autorun", Reduce(ns.state.autorun, input))
                end
            end
        end
        hookFunctions[input] = fn
    end
    return fn
end

local function installHooks()
    if hooksInstalled then
        return
    end
    hooksInstalled = true
    for name, input in pairs(HOOKS) do
        if type(_G[name]) == "function" then
            hooksecurefunc(name, hookFor(input))
        end
    end
end

local function watch(on)
    if not frame or on == watching then
        return
    end
    watching = on
    for event in pairs(EVENTS) do
        if on then
            frame:RegisterEvent(event)
        else
            frame:UnregisterEvent(event)
        end
    end
end

-- Turns the indicator on or off. The options panel calls this when showAutorun
-- changes. Hooks cannot be removed, so while off they return at once. Turning
-- off clears the state. Turning on starts from unknown (hidden).
-- luacheck: ignore 212/self
function AutoRun:SetEnabled(value)
    enabled = AutoRun.ENABLED and value == true
    watch(enabled)
    if not enabled then
        ns.SetState("autorun", nil)
    end
end

local function setup()
    if not AutoRun.ENABLED then
        return
    end
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", onEvent)
    installHooks()
    local db = ns.db
    AutoRun:SetEnabled(db ~= nil and db.showAutorun == true)
end

ns.OnLogin[#ns.OnLogin + 1] = setup
