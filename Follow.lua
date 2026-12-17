local _, ns = ...

-- Follow indicator (#5): feeds ns.state.follow from the follow events.
-- Verified against the Forever UI source (Blizzard_APIDocumentationGenerated):
--   AUTOFOLLOW_BEGIN (payload: name, cstring), AUTOFOLLOW_END, PLAYER_DEAD,
--   PLAYER_CONTROL_LOST and PLAYER_LEAVING_WORLD, all without payload except BEGIN.
-- Unverified on Forever: that AUTOFOLLOW_END fires in every case (the
-- safety-net events below cover loading screens, death and loss of control),
-- and that the name payload is the plain character name.

local Follow = {}
ns.Follow = Follow

-- Events that clear the follow state. Registered only while the indicator is on.
local CLEAR_EVENTS = {
    "AUTOFOLLOW_END",
    "PLAYER_LEAVING_WORLD",
    "PLAYER_DEAD",
    "PLAYER_CONTROL_LOST",
}
local BEGIN_EVENT = "AUTOFOLLOW_BEGIN"

local frame = CreateFrame("Frame")
local enabled = false

-- A failed registration (event missing on this client) is ignored: the
-- indicator then never shows. pcall with arguments creates no closure.
local function register(event)
    pcall(frame.RegisterEvent, frame, event)
end

local function unregister(event)
    pcall(frame.UnregisterEvent, frame, event)
end

-- luacheck: ignore 212/self
-- Maps one event to a state change. Allocates nothing.
function Follow:OnEvent(event, name)
    if event == BEGIN_EVENT then
        -- A secret name cannot be compared or checked safely, so it is ignored.
        -- Check for a secret value before any comparison on it.
        if type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name ~= "" then
            ns.SetState("follow", name)
        end
    else
        ns.SetState("follow", nil)
    end
end

-- Registers the events and starts listening, or unregisters them and clears the
-- state. After turning on, the state stays unknown until the next BEGIN.
function Follow:SetEnabled(on)
    on = on and true or false
    if on == enabled then
        return
    end
    enabled = on
    if on then
        register(BEGIN_EVENT)
        for i = 1, #CLEAR_EVENTS do
            register(CLEAR_EVENTS[i])
        end
    else
        unregister(BEGIN_EVENT)
        for i = 1, #CLEAR_EVENTS do
            unregister(CLEAR_EVENTS[i])
        end
        ns.SetState("follow", nil)
    end
end

-- Handler created once at load and reused for every event.
frame:SetScript("OnEvent", function(_, event, name)
    Follow:OnEvent(event, name)
end)

ns.OnLogin[#ns.OnLogin + 1] = function()
    Follow:SetEnabled(ns.db.showFollow == true)
end
