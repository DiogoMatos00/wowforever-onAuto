local _, ns = ...

-- Walk mode indicator. The Run/Walk toggle has no query function, so the state
-- comes from the player's own speed (checked while moving, out of combat) and is
-- flipped at once by a post-hook on ToggleRun when it is already known.
--
-- Verified in the Forever UI source: GetUnitSpeed("player") returns
-- currentSpeed, runSpeed, flightSpeed, swimSpeed and is marked
-- SecretWhenUnitStatsRestricted; IsSwimming and IsFlying take an optional unit;
-- PLAYER_STARTED_MOVING and PLAYER_STOPPED_MOVING exist; the Run/Walk binding
-- calls the global ToggleRun().
-- Unverified on Forever: that runSpeed stays at the full run pace while walk
-- mode is on, and the walking speed ratio (see the ratios below). Tune from the
-- probe numbers by changing the two constants.

local Walk = {
    WALK_RATIO = 0.45, -- current <= reference * WALK_RATIO means walking
    RUN_RATIO = 0.85, -- current >= reference * RUN_RATIO means running
    TICK_SECONDS = 0.5,
}
ns.Walk = Walk

-------------------------------------------------------------------------------
-- Pure logic. No game calls.
-------------------------------------------------------------------------------

-- true = walking, false = running, nil = cannot tell. Callers must pass values
-- that are not secret.
function Walk.Classify(current, reference)
    if current == nil or reference == nil or reference <= 0 or current <= 0 then
        return nil
    end
    if current <= reference * Walk.WALK_RATIO then
        return true
    end
    if current >= reference * Walk.RUN_RATIO then
        return false
    end
    return nil -- backwards movement or a moderate snare: keep the last state
end

-- Picks the speed to compare against: swim while swimming, flight while
-- flying, run otherwise.
function Walk.Reference(swimming, flying, runSpeed, flightSpeed, swimSpeed)
    if swimming then
        return swimSpeed
    elseif flying then
        return flightSpeed
    end
    return runSpeed
end

-------------------------------------------------------------------------------
-- Secret-safe check
-------------------------------------------------------------------------------

-- True when the value may be compared. Runs before any comparison or arithmetic.
local function usable(value)
    if issecretvalue and issecretvalue(value) then
        return false
    end
    if canaccessvalue and not canaccessvalue(value) then
        return false
    end
    return true
end

-- Reads the speeds and updates the state. Does nothing in combat, when a value
-- is secret, or when the classifier cannot tell. Creates no tables or closures.
local function check()
    if InCombatLockdown() then
        return
    end
    local current, runSpeed, flightSpeed, swimSpeed = GetUnitSpeed("player")
    local reference = Walk.Reference(IsSwimming(), IsFlying(), runSpeed, flightSpeed, swimSpeed)
    if not usable(current) or not usable(reference) then
        return
    end
    local walking = Walk.Classify(current, reference)
    if walking ~= nil then
        ns.SetState("walk", walking)
    end
end
Walk.Check = check

-------------------------------------------------------------------------------
-- Ticker and events
-------------------------------------------------------------------------------

local enabled = false
local ticker -- the one 0.5 s ticker; nil while idle

local function startTicker()
    if not ticker then
        ticker = C_Timer.NewTicker(Walk.TICK_SECONDS, check)
    end
end

local function stopTicker()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local frame = CreateFrame("Frame")

frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_STARTED_MOVING" then
        if not InCombatLockdown() then
            check()
            startTicker()
        end
    elseif event == "PLAYER_STOPPED_MOVING" or event == "PLAYER_REGEN_DISABLED" then
        stopTicker()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Movement that began in combat sent no usable event: pick it up here.
        if IsPlayerMoving() then
            check()
            startTicker()
        end
    end
end)

-- Flips a known state when the player presses the Run/Walk key.
local function onToggleRun()
    if not enabled then
        return
    end
    local walking = ns.state.walk
    if walking ~= nil then
        ns.SetState("walk", not walking)
    end
end

local hooked = false

-- Turns the indicator on or off. Off: no events, no ticker, and the state is cleared.
-- luacheck: ignore 212/self
function Walk:SetEnabled(value)
    value = value and true or false
    if value == enabled then
        return
    end
    enabled = value
    if enabled then
        frame:RegisterEvent("PLAYER_STARTED_MOVING")
        frame:RegisterEvent("PLAYER_STOPPED_MOVING")
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        if not InCombatLockdown() and IsPlayerMoving() then
            check()
            startTicker()
        end
    else
        frame:UnregisterEvent("PLAYER_STARTED_MOVING")
        frame:UnregisterEvent("PLAYER_STOPPED_MOVING")
        frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
        frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        stopTicker()
        ns.SetState("walk", nil)
    end
end

ns.OnLogin[#ns.OnLogin + 1] = function()
    if not hooked and type(ToggleRun) == "function" then
        hooksecurefunc("ToggleRun", onToggleRun)
        hooked = true
    end
    Walk:SetEnabled(ns.db.showWalk == true)
end
