local _, ns = ...

local L = ns.L

-- Texture paths in one table. All are unverified on Forever: confirm each one
-- in game (they must exist and look right) or pick others.
ns.ICONS = {
    run = "Interface\\Icons\\Ability_Rogue_Sprint", -- verify in game
    follow = "Interface\\Icons\\Ability_Tracking", -- verify in game
    walk = "Interface\\Icons\\Spell_Nature_Slow", -- verify in game
}

-- Relative to UIParent, just below the minimap. Tune in game in both presets.
ns.DEFAULT_POSITION = { "TOPRIGHT", "TOPRIGHT", -40, -210 }

local SLOT_SIZE = 32
local SLOT_STEP = 36 -- slot size plus a 4 px gap
local BADGE_SIZE = 14
local PLACEHOLDER_ALPHA = 0.35
local MIN_SCALE, MAX_SCALE = 0.5, 3

local POINTS = {
    TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
    RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

-- Escapes the "|" escape character so a name can never act as a color or
-- texture code in a font string or tooltip.
local function escape(text)
    return (text:gsub("|", "||"))
end
ns.EscapeText = escape

-------------------------------------------------------------------------------
-- Logic: which icons show, in which order. Pure, no frames.
-------------------------------------------------------------------------------

-- Fills `out` with the visible slots in display order and returns it.
--   out.count: number of visible slots (0, 1 or 2)
--   out[i]: { slot, icon, badge, label, tooltip, name }, reused between calls.
--     slot:    "autopilot" or "walk"
--     icon:    "follow", "run" or "walk" (a key of ns.ICONS)
--     badge:   true when the run badge shows on the follow icon
--     label:   leader name to draw under the icon, or false
--     tooltip: "autorun", "follow" or "walk"
--     name:    leader name for the tooltip, or false
-- Unused fields hold false, not nil, so the tables never grow after the first call.
-- Unknown (nil) states count as off. After the first call it creates no tables.
function ns.ComputeSlots(state, db, out)
    local first, second = out[1], out[2]
    if not first then
        first = { slot = false, icon = false, badge = false, label = false, tooltip = false, name = false }
        second = { slot = false, icon = false, badge = false, label = false, tooltip = false, name = false }
        out[1], out[2] = first, second
    end

    local count = 0
    local autorun = state.autorun == true and db.showAutorun == true
    local leader = state.follow
    local follow = type(leader) == "string" and db.showFollow == true

    if follow or autorun then
        count = 1
        first.slot = "autopilot"
        if follow then
            first.icon = "follow"
            first.badge = autorun
            first.label = db.showLeaderName == true and leader or false
            first.tooltip = "follow"
            first.name = leader
        else
            first.icon = "run"
            first.badge = false
            first.label = false
            first.tooltip = "autorun"
            first.name = false
        end
    end

    if state.walk == true and db.showWalk == true then
        count = count + 1
        local e = count == 1 and first or second
        e.slot = "walk"
        e.icon = "walk"
        e.badge = false
        e.label = false
        e.tooltip = "walk"
        e.name = false
    end

    out.count = count
    return out
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------

local Display = {}
ns.Display = Display

local slots = { count = 0 } -- reused by every Refresh
local anchor -- the movable frame; nil until PLAYER_LOGIN
local slotFrames = {} -- slotFrames.autopilot, slotFrames.walk
local slotList = {} -- the same two frames in order
local appliedLocked = true -- the lock state the frames show right now
local pendingLayout, pendingPosition, pendingLock = false, false, false
local watching = false -- true while the combat events are registered
local dragging = false
local showTooltip -- defined below; refresh() re-draws an open tooltip
local editMode = false -- true while Edit Mode is open: acts as unlocked

-- Fixed entries for the faint icons shown while unlocked.
local PLACEHOLDERS = {
    autopilot = { icon = "follow", badge = false, label = false, tooltip = "placeholder_autopilot", name = false },
    walk = { icon = "walk", badge = false, label = false, tooltip = "placeholder_walk", name = false },
}

local function isValidPosition(p)
    if type(p) ~= "table" then
        return false
    end
    local point, relPoint, x, y = p[1], p[2], p[3], p[4]
    return type(point) == "string" and POINTS[point] == true
        and type(relPoint) == "string" and POINTS[relPoint] == true
        and type(x) == "number" and x == x and x > -100000 and x < 100000
        and type(y) == "number" and y == y and y > -100000 and y < 100000
end
ns.IsValidPosition = isValidPosition

local function applyPosition()
    local p = ns.db.position
    if p ~= nil and not isValidPosition(p) then
        ns.db.position = nil -- corrupted: fall back to the default
        p = nil
    end
    if p == nil then
        p = ns.DEFAULT_POSITION
    end
    anchor:ClearAllPoints()
    anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function savePosition()
    -- GetPoint on a frame anchored to UIParent: point, relativeTo, relativePoint, x, y.
    local point, _, relPoint, x, y = anchor:GetPoint(1)
    if not point then
        return
    end
    local p = ns.db.position
    if type(p) ~= "table" then
        p = {}
        ns.db.position = p
    end
    p[1], p[2], p[3], p[4] = point, relPoint, x, y
end

local function applyLayout()
    local db = ns.db
    local scale = db.scale
    if type(scale) ~= "number" or scale ~= scale then
        scale = 1 -- hand-edited or corrupted value
    end
    if scale < MIN_SCALE then
        scale = MIN_SCALE
    elseif scale > MAX_SCALE then
        scale = MAX_SCALE
    end
    local alpha = db.alpha
    if type(alpha) ~= "number" or alpha ~= alpha then
        alpha = 1 -- hand-edited or corrupted value
    end
    if alpha < 0 then
        alpha = 0
    elseif alpha > 1 then
        alpha = 1
    end
    anchor:SetScale(scale)
    anchor:SetAlpha(alpha)
end

-- Registers the combat events only while the anchor is unlocked or a change waits.
local function updateEvents()
    local need = (not appliedLocked) or pendingLayout or pendingPosition or pendingLock
    if need and not watching then
        anchor:RegisterEvent("PLAYER_REGEN_DISABLED")
        anchor:RegisterEvent("PLAYER_REGEN_ENABLED")
        watching = true
    elseif not need and watching then
        anchor:UnregisterEvent("PLAYER_REGEN_DISABLED")
        anchor:UnregisterEvent("PLAYER_REGEN_ENABLED")
        watching = false
    end
end

-- Draws one slot with an entry (or a placeholder entry). Touches the frame only
-- for the parts that differ from what it already shows.
local function paint(f, entry, ordinal, state)
    local x = (ordinal - 1) * SLOT_STEP
    if f.x ~= x then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, 0)
        f.x = x
    end
    local icon = entry.icon
    if f.iconKey ~= icon then
        f.icon:SetTexture(ns.ICONS[icon])
        f.iconKey = icon
    end
    local badge = entry.badge
    if f.badgeOn ~= badge then
        if badge then
            f.badge:Show()
        else
            f.badge:Hide()
        end
        f.badgeOn = badge
    end
    local label = entry.label
    if f.labelRaw ~= label then
        if label then
            f.label:SetText(escape(label))
            f.label:Show()
        else
            f.label:Hide()
        end
        f.labelRaw = label
    end
    -- The tooltip reads these when the player hovers.
    f.tip, f.tipName, f.tipBadge = entry.tooltip, entry.name, entry.badge
    if f.state ~= state then
        f.state = state
        f:SetAlpha(state == "active" and 1 or PLACEHOLDER_ALPHA)
        f:Show()
    end
end

local function hideSlot(f)
    if f.state ~= nil then
        f.state = nil
        f.tip = nil
        f:Hide()
    end
end

local function refresh()
    local unlocked = not appliedLocked
    local count = ns.ComputeSlots(ns.state, ns.db, slots).count
    for j = 1, 2 do
        slotList[j].wanted = false
    end
    for i = 1, count do
        local e = slots[i]
        local f = slotFrames[e.slot]
        f.wanted = true
        -- Unlocked: fixed positions so the placeholders do not jump around.
        -- Locked: no gaps, the first visible icon sits at the anchor.
        paint(f, e, unlocked and f.order or i, "active")
    end
    for j = 1, 2 do
        local f = slotList[j]
        if not f.wanted then
            if unlocked then
                paint(f, PLACEHOLDERS[f.slotName], f.order, "empty")
            else
                hideSlot(f)
            end
        end
    end
    -- Keep an open tooltip in step with the slot under the cursor.
    local owner = GameTooltip and GameTooltip:GetOwner()
    if owner and (owner == slotList[1] or owner == slotList[2]) then
        if owner.tip then
            showTooltip(owner)
        else
            GameTooltip:Hide()
        end
    end
end

local function stopDrag()
    if dragging then
        dragging = false
        anchor:StopMovingOrSizing()
        savePosition()
    end
end

local function applyLock()
    pendingLock = false
    appliedLocked = ns.db.locked and not editMode
    if appliedLocked then
        stopDrag() -- locking mid-drag ends the drag and keeps the spot
    end
    for j = 1, 2 do
        -- Locked: clicks pass through to the world, hover still shows the tooltip.
        -- Unverified on Forever: SetMouseClickEnabled(false) together with
        -- SetMouseMotionEnabled(true) must keep OnEnter/OnLeave working.
        slotList[j]:SetMouseClickEnabled(not appliedLocked)
        slotList[j]:SetMouseMotionEnabled(true)
    end
    refresh()
    updateEvents()
end

function showTooltip(f)
    local kind = f.tip
    if not kind then
        return
    end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    if kind == "follow" then
        GameTooltip:SetText(L["TIP_FOLLOW"]:format(escape(f.tipName)))
        if f.tipBadge then
            GameTooltip:AddLine(L["TIP_AUTORUN"], 1, 1, 1)
        end
    elseif kind == "autorun" then
        GameTooltip:SetText(L["TIP_AUTORUN"])
    elseif kind == "walk" then
        GameTooltip:SetText(L["TIP_WALK"])
    elseif kind == "placeholder_autopilot" then
        GameTooltip:SetText(L["TIP_PLACEHOLDER_AUTOPILOT"])
    else
        GameTooltip:SetText(L["TIP_PLACEHOLDER_WALK"])
    end
    if not appliedLocked then
        GameTooltip:AddLine(L["TIP_DRAG_HINT"], 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

local function createSlot(slotName, order)
    local f = CreateFrame("Frame", nil, anchor)
    f:SetSize(SLOT_SIZE, SLOT_SIZE)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f.slotName, f.order = slotName, order

    -- Thin dark border: a black square with the icon inset by one pixel.
    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 1)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local badge = f:CreateTexture(nil, "OVERLAY")
    badge:SetSize(BADGE_SIZE, BADGE_SIZE)
    badge:SetPoint("BOTTOMRIGHT", 2, -2)
    badge:SetTexture(ns.ICONS.run)
    badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    badge:Hide()
    f.badge = badge

    -- Unverified on Forever: the font object name "GameFontNormalSmall".
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOP", f, "BOTTOM", 0, -2)
    label:Hide()
    f.label = label

    f.iconKey, f.badgeOn, f.labelRaw, f.x, f.state = nil, false, false, nil, nil

    f:SetScript("OnEnter", showTooltip)
    f:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)
    f:SetScript("OnDragStart", function()
        if appliedLocked or InCombatLockdown() then
            return
        end
        dragging = true
        anchor:StartMoving()
    end)
    f:SetScript("OnDragStop", stopDrag)
    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not appliedLocked and ns.OpenOptions then
            ns.OpenOptions()
        end
    end)
    f:Hide()
    return f
end

local function onEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- A drag in progress stops and saves when combat starts.
        stopDrag()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingLayout then
            pendingLayout = false
            applyLayout()
        end
        if pendingPosition then
            pendingPosition = false
            applyPosition()
        end
        if pendingLock then
            applyLock()
        end
        updateEvents()
    end
end

local function setup()
    if anchor or not ns.db then
        return
    end
    anchor = CreateFrame("Frame", nil, UIParent)
    anchor:SetSize(SLOT_SIZE, SLOT_SIZE)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    anchor:SetScript("OnEvent", onEvent)

    slotFrames.autopilot = createSlot("autopilot", 1)
    slotFrames.walk = createSlot("walk", 2)
    slotList[1], slotList[2] = slotFrames.autopilot, slotFrames.walk

    applyLayout()
    applyPosition()
    applyLock()
end

ns.OnLogin[#ns.OnLogin + 1] = setup

-------------------------------------------------------------------------------
-- Public methods, called with a colon. All are safe to call before setup.
-- luacheck: ignore 212/self
-------------------------------------------------------------------------------

-- Redraws the icons. Changes a frame only when what it shows has changed.
function Display:Refresh()
    if anchor then
        refresh()
    end
end

-- Applies scale and alpha from ns.db. Queued while in combat.
function Display:ApplyLayout()
    if not anchor then
        return
    end
    if InCombatLockdown() then
        pendingLayout = true
        updateEvents()
    else
        applyLayout()
    end
end

-- Stores the lock setting and applies it. The frames change after combat if needed.
function Display:SetLocked(locked)
    if not ns.db then
        return
    end
    ns.db.locked = locked and true or false
    if not anchor then
        return
    end
    if InCombatLockdown() then
        pendingLock = true
        updateEvents()
    else
        applyLock()
    end
end

-- Edit Mode (#8): unlocks the anchor temporarily without changing ns.db.locked.
-- On exit a drag in progress stops and the position is saved. Queued in combat.
function Display:SetEditMode(active)
    active = active and true or false
    if editMode == active then
        return
    end
    editMode = active
    if not anchor then
        return -- setup reads the flag
    end
    if InCombatLockdown() then
        pendingLock = true
        updateEvents()
    else
        if not active then
            stopDrag()
        end
        applyLock()
    end
end

-- Clears the saved position and returns to the default. Queued while in combat.
function Display:ResetPosition()
    if not ns.db then
        return
    end
    ns.db.position = nil
    if not anchor then
        return
    end
    if InCombatLockdown() then
        pendingPosition = true
        updateEvents()
    else
        applyPosition()
    end
end

-- For in-game checking only: each call moves to the next fake state. Nothing
-- calls it yet; the options issue adds a hook.
local DEBUG_STEPS = {
    { autorun = true, follow = false, walk = false },
    { autorun = false, follow = "Thrall", walk = false },
    { autorun = true, follow = "Thrall", walk = false },
    { autorun = false, follow = false, walk = true },
    { autorun = true, follow = "Thrall", walk = true },
    { autorun = false, follow = false, walk = false },
}
local debugStep = 0
function Display:DebugCycle()
    debugStep = debugStep % #DEBUG_STEPS + 1
    local step = DEBUG_STEPS[debugStep]
    ns.SetState("autorun", step.autorun)
    ns.SetState("follow", step.follow or nil)
    ns.SetState("walk", step.walk)
end
