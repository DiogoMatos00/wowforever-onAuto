-- OnAutoProbe: throwaway probe. Prints events, hook calls and speed readings.
-- It never replaces a Blizzard function and never compares or does arithmetic
-- on a value that could be secret: those are only passed to tostring.
local addonName = ...

local PREFIX = "|cff33ff99OnAutoProbe|r "
local ticker -- the only timer the probe owns

local function out(msg)
    print(PREFIX .. msg)
end

-- Timestamp: wall clock plus GetTime (GetTime is never secret).
local function stamp()
    local clock = date and date("%H:%M:%S") or "?"
    local t = GetTime and string.format("%.3f", GetTime()) or "?"
    return clock .. " t=" .. t
end

local function line(msg)
    out("[" .. stamp() .. "] " .. msg)
end

-- Call a global function by name, or print "missing: <name>".
local function missing(name)
    out("missing: " .. name)
end

local function secretInfo(v)
    local s = "secret=" .. (issecretvalue and tostring(issecretvalue(v)) or "n/a")
    local c = "access=" .. (canaccessvalue and tostring(canaccessvalue(v)) or "n/a")
    return s .. " " .. c
end

local function fmt(label, v)
    return label .. "=" .. tostring(v) .. " (" .. secretInfo(v) .. ")"
end

-- IsPlayerMoving, IsMounted, IsSwimming, InCombatLockdown and GetUnitSpeed
-- are documented in the Forever source.
local function speedLine()
    if not GetUnitSpeed then
        missing("GetUnitSpeed")
        return
    end
    local cur, run, flight, swim = GetUnitSpeed("player")
    local parts = {
        fmt("current", cur),
        fmt("run", run),
        fmt("flight", flight),
        fmt("swim", swim),
    }
    local fns = {
        { "IsPlayerMoving", IsPlayerMoving },
        { "IsMounted", IsMounted },
        { "IsSwimming", IsSwimming },
        { "InCombatLockdown", InCombatLockdown },
    }
    for _, f in ipairs(fns) do
        if f[2] then
            parts[#parts + 1] = f[1] .. "=" .. tostring(f[2]())
        else
            missing(f[1])
        end
    end
    line(table.concat(parts, " | "))
end

local function perfLine()
    local P = C_AddOnProfiler
    if P and P.IsEnabled then
        out("C_AddOnProfiler.IsEnabled()=" .. tostring(P.IsEnabled()))
    else
        missing("C_AddOnProfiler.IsEnabled")
    end
    if UpdateAddOnMemoryUsage then
        UpdateAddOnMemoryUsage()
    else
        missing("UpdateAddOnMemoryUsage")
    end
    local names = { "OnAutoProbe", "OnAuto" }
    for _, name in ipairs(names) do
        -- C_AddOns.IsAddOnLoaded: unverified on Forever.
        local loaded
        if C_AddOns and C_AddOns.IsAddOnLoaded then
            loaded = C_AddOns.IsAddOnLoaded(name)
        else
            missing("C_AddOns.IsAddOnLoaded")
        end
        if name == addonName or loaded then
            if GetAddOnMemoryUsage then
                out(name .. " memory(KB)=" .. tostring(GetAddOnMemoryUsage(name)))
            else
                missing("GetAddOnMemoryUsage")
            end
            if P and P.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric then
                local m = Enum.AddOnProfilerMetric
                out(name .. " RecentAverageTime(ms)=" .. tostring(P.GetAddOnMetric(name, m.RecentAverageTime))
                    .. " PeakTime(ms)=" .. tostring(P.GetAddOnMetric(name, m.PeakTime)))
            else
                missing("C_AddOnProfiler.GetAddOnMetric / Enum.AddOnProfilerMetric")
            end
        else
            out(name .. " not loaded")
        end
    end
end

-- Ticker body: prints only while the player moves. IsPlayerMoving might
-- return a secret value, which must not be branched on, so check first.
local function onTick()
    if not IsPlayerMoving then
        missing("IsPlayerMoving")
        return
    end
    local moving = IsPlayerMoving()
    if issecretvalue and issecretvalue(moving) then
        speedLine()
    elseif moving then
        speedLine()
    end
end

local function toggleWatch()
    if ticker then
        ticker:Cancel()
        ticker = nil
        out("watch off")
        return
    end
    if not (C_Timer and C_Timer.NewTicker) then
        missing("C_Timer.NewTicker")
        return
    end
    ticker = C_Timer.NewTicker(0.5, onTick)
    out("watch on (0.5 s, prints only while moving)")
end

local function help()
    out("commands:")
    out("/probe speed  - print GetUnitSpeed and state flags once")
    out("/probe watch  - toggle a 0.5 s ticker that prints while moving")
    out("/probe perf   - print profiler status, memory and metrics")
end

-- Events
local frame = CreateFrame("Frame")
local events = {
    "AUTOFOLLOW_BEGIN",
    "AUTOFOLLOW_END",
    "PLAYER_STARTED_MOVING",
    "PLAYER_STOPPED_MOVING",
}
for _, e in ipairs(events) do
    frame:RegisterEvent(e)
end
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "AUTOFOLLOW_BEGIN" then
        line(event .. " name=" .. tostring((...)))
    else
        line(event)
    end
end)

-- Post-hooks only. hooksecurefunc never replaces the Blizzard function.
local hooked = { "ToggleAutoRun", "StartAutoRun", "StopAutoRun", "ToggleRun" }
for _, fname in ipairs(hooked) do
    if not hooksecurefunc then
        missing("hooksecurefunc")
        break
    elseif _G[fname] then
        hooksecurefunc(fname, function()
            line("hook " .. fname .. "()")
        end)
    else
        missing(fname)
    end
end

-- Edit Mode callbacks. EventRegistry.RegisterCallback is the documented
-- mixin call; it is used with the colon form as in the Blizzard source.
local owner = {}
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Enter", function()
        line("EditMode.Enter")
    end, owner)
    EventRegistry:RegisterCallback("EditMode.Exit", function()
        line("EditMode.Exit")
    end, owner)
else
    missing("EventRegistry:RegisterCallback")
end

SLASH_ONAUTOPROBE1 = "/probe"
SlashCmdList.ONAUTOPROBE = function(msg)
    local cmd = string.lower(string.match(msg or "", "^%s*(.-)%s*$"))
    if cmd == "speed" then
        speedLine()
    elseif cmd == "watch" then
        toggleWatch()
    elseif cmd == "perf" then
        perfLine()
    else
        help()
    end
end

-- Load messages. Interface is the 4th return of GetBuildInfo (documented in
-- BuildDocumentation.lua of the Forever source).
out("OnAutoProbe loaded")
-- Helpers used inside other lines; report once at load if any is absent.
for _, name in ipairs({ "issecretvalue", "canaccessvalue", "GetTime", "date" }) do
    if not _G[name] then
        missing(name)
    end
end
if GetBuildInfo then
    out("Interface: " .. tostring((select(4, GetBuildInfo()))))
else
    missing("GetBuildInfo")
end
