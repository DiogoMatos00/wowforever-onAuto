local addonName, ns = ...

local L = ns.L

-- Current indicator state. nil means unknown.
--   autorun: boolean or nil
--   follow:  leader name (string) or nil
--   walk:    boolean or nil
ns.state = {}

-- Functions run once on PLAYER_LOGIN, in order. Later files append to this list.
ns.OnLogin = {}

-- Stores a state value and refreshes the display only when it changed.
-- Allocates nothing when the value is unchanged.
function ns.SetState(key, value)
    local state = ns.state
    if state[key] == value then
        return
    end
    state[key] = value
    local display = ns.Display
    if display then
        display:Refresh()
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")

frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        OnAuto_DB = ns.MergeDefaults(OnAuto_DB, ns.DEFAULTS)
        ns.Migrate(OnAuto_DB)
        ns.db = OnAuto_DB
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        local hooks = ns.OnLogin
        for i = 1, #hooks do
            hooks[i]()
        end
    end
end)

SLASH_ONAUTO1 = "/onauto"
SlashCmdList.ONAUTO = function()
    -- Replaced by the options panel in a later issue.
    print(L["OPTIONS_COMING_SOON"])
end
