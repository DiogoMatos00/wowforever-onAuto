local _, ns = ...

-- Edit Mode (#8): while Blizzard's Edit Mode is open the anchor acts as
-- unlocked, without changing the saved lock setting. We only listen to the
-- callbacks Blizzard triggers; no Blizzard frame or table is written.
-- The names "EditMode.Enter" and "EditMode.Exit" and the call
-- EventRegistry:RegisterCallback(event, func, owner) match the Forever UI source
-- (EditModeManager.lua, EditModeDialogs.lua).
-- Unverified on Forever: that the callbacks fire in game (issue #1, check 9).

-- Created once at load and reused. The owner table identifies this addon.
local owner = {}

local function onEnter()
    ns.Display:SetEditMode(true)
end

local function onExit()
    ns.Display:SetEditMode(false)
end

local function register()
    local registry = EventRegistry
    if type(registry) ~= "table" or type(registry.RegisterCallback) ~= "function" then
        return -- nothing to listen to: plain lock and unlock still work
    end
    registry:RegisterCallback("EditMode.Enter", onEnter, owner)
    registry:RegisterCallback("EditMode.Exit", onExit, owner)
end

ns.OnLogin[#ns.OnLogin + 1] = register
