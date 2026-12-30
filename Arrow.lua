local _, ns = ...

-- Ultra-lightweight EUI-styled Waypoint Arrow.
-- Performance design:
--   * OnUpdate is COMPLETELY DETACHED (nil) when idle/hidden/in instances.
--   * Throttled to 25 Hz (ns.ARROW_TICK_INTERVAL) when active.
--   * Step label is resolved and cached ONCE per waypoint element (zero regex
--     or string concatenation per yard moved).
--   * Distance uses SetFormattedText("%d yd", dist) only when integer yards
--     change (zero Lua string allocation per frame).
--   * Rotation only updates when delta > 0.035 rad (~2 deg).
--   * Full EllesmereUI Unlock Mode positioning (BestedXP_Arrow).

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local Arrow = {}
ns.Arrow = Arrow

local floor = math.floor
local AngleDelta = ns.AngleDelta
local ARROW_TEXTURE = "Interface\\AddOns\\RXPGuides\\Textures\\rxp_navigation_arrow-1"
local FALLBACK_TEXTURE = "Interface\\Minimap\\MinimapArrow"
local ANGLE_EPSILON = 0.035 -- ~2 degrees
local BASE_WIDTH = 140
local BASE_HEIGHT = 68

local frame, arrowTex, titleText, distText
local hbd
local euiUnlockActive = false
local moveUnlockActive = false
local unlockActive = false
local elapsedAccum = 0
local lastElement = nil
local lastAngle = -999
local lastDist = -999
local lastWrongContinent = false
local lastTintState = nil -- "done" | "accent" | "warn"

local function getHBD()
    if hbd then
        return hbd
    end
    local libStub = _G.LibStub
    if type(libStub) == "table" or type(libStub) == "function" then
        local ok, lib = pcall(libStub, "HereBeDragons-2.0", true)
        if ok and lib then
            hbd = lib
            return lib
        end
    end
    return nil
end

local function arrowScale()
    return ns.Clamp((ns.db and ns.db.arrowScale) or ns.ARROW_DEFAULT_SCALE, ns.ARROW_MIN_SCALE, ns.ARROW_MAX_SCALE)
end

local function savePosition(point, relPoint, x, y)
    if not ns.db then
        return
    end
    ns.db.arrowPos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function applyPosition()
    if not frame then
        return
    end
    frame:ClearAllPoints()
    local pos = ns.db and ns.db.arrowPos
    if pos and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -90)
    end
end

local function resolveWaypointLabel(element, rxp)
    if not element then
        return ""
    end
    local replaceNpc = rxp and rxp.ReplaceNpcIds
    if type(element.title) == "string" and element.title ~= "" then
        return ns.FormatRXPText(element.title, replaceNpc)
    end
    local step = element.step
    if step then
        if type(step.arrowtext) == "string" and step.arrowtext ~= "" then
            return ns.FormatRXPText(step.arrowtext, replaceNpc)
        end
        if type(step.title) == "string" and step.title ~= "" then
            return ns.FormatRXPText(step.title, replaceNpc)
        end
        if step.index then
            return "Step " .. tostring(step.index)
        end
    end
    return "Waypoint"
end

local function applyArrowTint(state)
    if state == lastTintState then
        return
    end
    lastTintState = state
    local c = state == "done" and Theme.done
        or (state == "warn" and Theme.warn)
        or Theme.accent
    arrowTex:SetVertexColor(c[1], c[2], c[3], 1)
end

local function stopTicking()
    if frame and frame.SetScript then
        frame:SetScript("OnUpdate", nil)
    end
    elapsedAccum = 0
end

local function onTick(_, dt)
    elapsedAccum = elapsedAccum + (dt or 0)
    if elapsedAccum < ns.ARROW_TICK_INTERVAL then
        return
    end
    elapsedAccum = 0

    local rxp = Killer.GetRXP()
    local af = rxp and rxp.arrowFrame
    if not (rxp and af) or rxp.hideArrow then
        if not unlockActive then
            stopTicking()
            frame:Hide()
        end
        return
    end

    if af.wrongContinent then
        if not lastWrongContinent then
            lastWrongContinent = true
            lastAngle = 0
            lastDist = -1
            arrowTex:SetRotation(0)
            arrowTex:SetVertexColor(Theme.warn[1], Theme.warn[2], Theme.warn[3], 1)
            lastTintState = "warn"
            titleText:SetText("Different Zone")
            distText:SetText("~")
        end
        return
    end
    lastWrongContinent = false

    local element = af.element
    if not element or not element.wx or not element.wy then
        if not unlockActive then
            stopTicking()
            frame:Hide()
        end
        return
    end

    if element ~= lastElement then
        lastElement = element
        lastDist = -999
        lastAngle = -999
        titleText:SetText(resolveWaypointLabel(element, rxp))
    end

    local lib = getHBD()
    if not lib then
        return
    end
    local x, y, instance = lib:GetPlayerWorldPosition()
    local angle, dist = lib:GetWorldVector(instance, x, y, element.wx, element.wy)
    local facing = _G.GetPlayerFacing and _G.GetPlayerFacing()

    if not (angle and dist and facing) then
        if frame:GetAlpha() ~= 0 and not unlockActive then
            frame:SetAlpha(0)
        end
        return
    end
    if frame:GetAlpha() ~= 1 then
        frame:SetAlpha(1)
    end

    local orientation = angle - facing
    if AngleDelta(orientation, lastAngle) > ANGLE_EPSILON then
        lastAngle = orientation
        arrowTex:SetRotation(orientation)
        -- Green when aligned (~14 deg) or very close (<20 yd); soft red when
        -- walking the wrong way (>135 deg off); EllesmereUI accent otherwise.
        local delta = AngleDelta(orientation, 0)
        local tint = (delta < 0.25 or dist < 20) and "done"
            or (delta > 2.35 and "warn")
            or "accent"
        applyArrowTint(tint)
    end

    local yards = floor(dist + 0.5)
    if yards ~= lastDist then
        lastDist = yards
        distText:SetFormattedText("%d yd", yards)
    end
end

function Arrow.Refresh()
    if not frame then
        return
    end
    if not ns.Mover.InDaylight("BestedXP_Arrow") then frame:SetScale(arrowScale()) end

    local enabled = ns.IsEffectivelyEnabled() and ((not ns.db) or ns.db.showArrow ~= false)
    if not enabled and not unlockActive then
        stopTicking()
        frame:Hide()
        return
    end

    local rxp = Killer.GetRXP()
    local af = rxp and rxp.arrowFrame
    local hasElement = af and af.element and af.element.wx and af.element.wy

    -- Wrong continent: show static indicator with OnUpdate completely detached (0 CPU).
    if hasElement and af.wrongContinent then
        stopTicking()
        lastWrongContinent = true
        lastElement = nil
        lastAngle = 0
        lastDist = -1
        lastTintState = "warn"
        arrowTex:SetRotation(0)
        arrowTex:SetVertexColor(Theme.warn[1], Theme.warn[2], Theme.warn[3], 1)
        titleText:SetText("Different Zone")
        distText:SetText("~")
        frame:SetAlpha(1)
        frame:Show()
        return
    end

    local hasTarget = hasElement and not rxp.hideArrow

    if not hasTarget then
        stopTicking()
        if unlockActive then
            frame:SetAlpha(1)
            arrowTex:SetRotation(0)
            lastTintState = nil
            applyArrowTint("accent")
            titleText:SetText("Waypoint Arrow")
            distText:SetText("42 yd")
            frame:Show()
        else
            frame:Hide()
        end
        return
    end

    frame:SetAlpha(1)
    frame:Show()
    elapsedAccum = ns.ARROW_TICK_INTERVAL
    onTick(frame, ns.ARROW_TICK_INTERVAL)
    frame:SetScript("OnUpdate", onTick)
end

function Arrow.SetScale(scale)
    if not ns.db then
        return
    end
    ns.db.arrowScale = ns.Clamp(tonumber(scale) or ns.ARROW_DEFAULT_SCALE, ns.ARROW_MIN_SCALE, ns.ARROW_MAX_SCALE)
    if ns.Mover.InDaylight("BestedXP_Arrow") and Theme.plugin.SetMoverScale then
        Theme.plugin.SetMoverScale("arrow", ns.db.arrowScale)
    elseif frame then
        frame:SetScale(ns.db.arrowScale)
    end
end

function Arrow.ResetPosition()
    if ns.db then
        ns.db.arrowPos = nil
    end
    applyPosition()
end

function Arrow.IsTicking()
    return frame ~= nil and frame:GetScript("OnUpdate") ~= nil
end

function Arrow.GetFrame()
    return frame
end

-- EllesmereUI Unlock Mode & Standalone Mover --------------------------------

local function syncUnlockState()
    local nextActive = euiUnlockActive or moveUnlockActive
    if nextActive == unlockActive then
        return
    end
    unlockActive = nextActive
    Arrow.Refresh()
end

local function onUnlockModeChanged(active)
    euiUnlockActive = active == true
    if euiUnlockActive and ns.Mover then
        ns.Mover.OnEllesmereUnlock(true)
    end
    syncUnlockState()
end

local function registerWithMover()
    if not (ns.Mover and ns.Mover.Register) then
        return
    end
    ns.Mover.Register({
        key = "BestedXP_Arrow",
        label = "Waypoint Arrow",
        resetHint = "Right-click to reset position",
        getFrame = function() return frame end,
        setUnlock = function(on)
            moveUnlockActive = on == true
            syncUnlockState()
        end,
        onDragStop = function(target)
            if target and target.GetPoint then
                local point, _, relPoint, x, y = target:GetPoint(1)
                if point then
                    savePosition(point, relPoint or point, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5))
                end
            end
        end,
        onReset = function()
            Arrow.ResetPosition()
        end,
    })
end

local function registerWithEllesmere()
    local eui = _G.EllesmereUI
    if not (Theme.ellesmere and type(eui) == "table" and type(eui.RegisterUnlockElements) == "function") then
        return
    end
    local spec = {
        key = "BestedXP_Arrow",
        label = ns.TITLE .. " Arrow",
        group = ns.TITLE,
        order = 912,
        noSpecLayout = true,
        getFrame = function() return frame end,
        getSize = function() return BASE_WIDTH, BASE_HEIGHT end,
        savePos = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPos = function() return ns.db and ns.db.arrowPos end,
        clearPos = function()
            if ns.db then ns.db.arrowPos = nil end
            applyPosition()
        end,
        applyPos = applyPosition,
        savePosition = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPosition = function() return ns.db and ns.db.arrowPos end,
        clearPosition = function()
            if ns.db then ns.db.arrowPos = nil end
            applyPosition()
        end,
        applyPosition = applyPosition,
    }
    local elem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(spec) or spec
    pcall(eui.RegisterUnlockElements, eui, { elem }, ns.TITLE)
    if type(eui.RegisterUnlockModeListener) == "function" then
        pcall(eui.RegisterUnlockModeListener, eui, "BestedXP_Arrow", onUnlockModeChanged)
    end
end

-- Init ----------------------------------------------------------------------

function Arrow.Init()
    if frame then
        return frame
    end

    frame = CreateFrame("Frame", "BestedXPArrowFrame", UIParent)
    frame:SetSize(BASE_WIDTH, BASE_HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        if ns.db and ns.db.locked then return end
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, relPoint, x, y = frame:GetPoint(1)
        if point then
            savePosition(point, relPoint or point, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5))
        end
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not unlockActive then
            Killer.SkipActiveWaypoint()
        end
    end)
    frame:SetScript("OnEnter", function(self)
        if unlockActive then
            return
        end
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(titleText:GetText() or "Waypoint", 1, 1, 1)
            GameTooltip:AddLine("Right-click to skip waypoint", 0.65, 0.65, 0.65)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            if GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end
    end)

    arrowTex = frame:CreateTexture(nil, "ARTWORK")
    arrowTex:SetSize(34, 34)
    arrowTex:SetPoint("TOP", frame, "TOP", 0, 0)
    arrowTex:SetTexture(ARROW_TEXTURE)
    if not arrowTex:GetTexture() then
        arrowTex:SetTexture(FALLBACK_TEXTURE)
    end
    arrowTex:SetVertexColor(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)

    titleText = W.Text(frame, 11, Theme.text, "CENTER")
    W.SetFont(titleText, 11, "OUTLINE")
    titleText:SetPoint("TOP", arrowTex, "BOTTOM", 0, -2)
    titleText:SetWidth(BASE_WIDTH + 60)

    distText = W.Text(frame, 10, Theme.muted, "CENTER")
    W.SetFont(distText, 10, "OUTLINE")
    distText:SetPoint("TOP", titleText, "BOTTOM", 0, -1)

    frame:Hide()

    Theme.OnChange(function()
        lastTintState = nil
        applyArrowTint("accent")
    end)

    Killer.On("arrow", Arrow.Refresh)
    Killer.On("steps", Arrow.Refresh)

    applyPosition()
    registerWithEllesmere()
    registerWithMover()
    if ns.Mover.InDaylight("BestedXP_Arrow") and arrowScale() ~= 1 then
        local api = Theme.daylight
        local sizes = api.GetSetting and api.GetSetting("general", "frameScales")
        if not (sizes and sizes["plugin.BestedXP.arrow"]) then Arrow.SetScale(arrowScale()) end
    end
    Arrow.Refresh()
    return frame
end
