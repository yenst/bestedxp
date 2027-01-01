local _, ns = ...

-- One waypoint renderer for every arrow style.
-- Performance design:
--   * OnUpdate is COMPLETELY DETACHED (nil) when idle/hidden/in instances.
--   * Throttled to 25 Hz (ns.ARROW_TICK_INTERVAL) when active.
--   * Step label is resolved and cached ONCE per waypoint element (zero regex
--     or string concatenation per yard moved).
--   * Distance uses SetFormattedText only when integer yards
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
local WHITE = { 1, 1, 1, 1 }
local ANGLE_EPSILON = 0.035 -- ~2 degrees
local BASE_WIDTH = 140
local BASE_HEIGHT = 68

local frame, arrowTex, titleText, distText
local hbd
local euiUnlockActive = false
local moveUnlockActive = false
local unlockActive = false
local elapsedAccum = 0
local lastElement, lastTitle, lastAngle, lastDist, lastNear, lastTint
local style, lastTheme, lastTexture, lastTextSize, lastFont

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

local function resolveWaypointLabel(element, rxp, label)
    local step = element.step
    if step and (not label or label == "") then
        label = ns.SafeString(step.arrowtext)
        if not label or label == "" then label = ns.SafeString(step.title) end
        if (not label or label == "") and step.index then
            local translate = style == "rxp" and rxp.locale and rxp.locale.Get
            return (translate and translate("Step ") or "Step ") .. tostring(step.index)
        end
    end
    if not label or label == "" then return style == "rxp" and "" or "Waypoint" end
    -- Resolve the stock palette before BestedXP's cached text cleanup. Never
    -- rewrite the source element, which is also used by the card and map.
    if style == "rxp" and rxp.guideTextColors and label:find("RXP_", 1, true) then
        label = label:gsub("RXP_[A-Z]+_", rxp.guideTextColors)
    end
    return ns.FormatRXPText(label, rxp.ReplaceNpcIds)
end

local function setLabel(label)
    titleText:SetText(label)
    distText:ClearAllPoints()
    if label == "" then
        distText:SetPoint("TOP", arrowTex, "BOTTOM", 0, -5)
    else
        distText:SetPoint("TOP", titleText, "BOTTOM", 0, style == "rxp" and 0 or -1)
    end
end

local function updateWaypointLabel(rxp, element)
    -- RXP reuses one element for the corpse and Spirit Healer. Check its
    -- title on refresh, never on every movement tick.
    local title = ns.SafeString(element.title)
    if element == lastElement and title == lastTitle then return end
    lastTitle = title
    setLabel(resolveWaypointLabel(element, rxp, title))
end

local function applyArrowTint(color)
    local c = style == "rxp" and WHITE or (style == "fixed" and Theme.accent) or color
    if c == lastTint then return end
    lastTint = c
    arrowTex:SetVertexColor(c[1], c[2], c[3], 1)
end

local function rxpTexture(rxp, profile)
    -- Killer suppresses v2:IsEnabled(), so use the player's actual preference.
    if profile and profile.enableV2Interface and rxp.v2 and rxp.v2.GetTheme then
        local ok, theme = pcall(rxp.v2.GetTheme, rxp.v2)
        if ok and theme and theme.navigationArrow then return theme.navigationArrow end
    end
    local texture = rxp.arrowFrame and rxp.arrowFrame.texture
    return (texture and texture.GetTexture and texture:GetTexture())
        or (rxp.GetV1Texture and rxp.GetV1Texture("rxp_navigation_arrow-1"))
end

-- Only inspect RXP styling on refresh. Its original frame remains suppressed.
local function syncStyle(rxp)
    local nextStyle = ns.db and ns.db.arrowStyle or "dynamic"
    local stock = nextStyle == "rxp"
    local theme = stock and rxp and rxp.activeTheme
    local profile = stock and rxp and rxp.settings and rxp.settings.profile
    local font = stock and ((rxp and rxp.font) or (theme and theme.font) or STANDARD_TEXT_FONT) or Theme.font
    local size = stock and ns.Clamp(tonumber(profile and profile.arrowText) or 9, 5, 20)
    local texture = stock and rxp and rxpTexture(rxp, profile) or ARROW_TEXTURE
    if style == nextStyle and theme == lastTheme and texture == lastTexture
        and size == lastTextSize and font == lastFont then
        return false
    end

    if stock ~= (style == "rxp") or theme ~= lastTheme then lastElement = nil end
    style, lastTheme, lastTexture, lastTextSize, lastFont = nextStyle, theme, texture, size, font
    lastTint = nil

    local iconSize = stock and 32 or 34
    arrowTex:SetSize(iconSize, iconSize)
    arrowTex:SetTexture(texture)
    if not arrowTex:GetTexture() then arrowTex:SetTexture(ARROW_TEXTURE) end
    if not arrowTex:GetTexture() then arrowTex:SetTexture(FALLBACK_TEXTURE) end
    if style ~= "dynamic" then applyArrowTint(Theme.accent) end
    titleText:ClearAllPoints()
    titleText:SetPoint("TOP", arrowTex, "BOTTOM", 0, stock and -5 or -2)
    titleText:SetWidth(stock and 0 or BASE_WIDTH + 60)
    if stock then
        local color = theme and theme.textColor or WHITE
        color = color.common or color
        titleText:SetFont(font, size, "OUTLINE")
        distText:SetFont(font, size, "OUTLINE")
        titleText:SetTextColor(unpack(color))
        distText:SetTextColor(unpack(color))
    else
        W.SetFont(titleText, 11, "OUTLINE")
        W.SetFont(distText, 10, "OUTLINE")
        titleText:SetTextColor(unpack(Theme.text))
        distText:SetTextColor(unpack(Theme.muted))
    end
    return true
end

local function activeWaypoint(rxp)
    local af = rxp and rxp.arrowFrame
    local element = af and af.element
    if not (element and element.wx and element.wy) then return end
    -- RXP can hide its frame after clearing the map but leave element set.
    -- Corpse and spirit healer waypoints are independent of the guide list.
    local waypoints = rxp.activeWaypoints
    if waypoints and not waypoints[1] and af.IsShown and not af:IsShown()
        and not (UnitIsGhost and UnitIsGhost("player")) then return end
    if af.wrongContinent then return nil, true end
    if not rxp.hideArrow then return element end
end

local function drawWaypoint(rxp, element)
    local lib = getHBD()
    local angle, dist
    if lib then
        local x, y, instance = lib:GetPlayerWorldPosition()
        angle, dist = lib:GetWorldVector(instance, x, y, element.wx, element.wy)
    end
    local facing = _G.GetPlayerFacing and _G.GetPlayerFacing()

    if not (angle and dist and facing) then
        -- During zoning, wait for the next existing RXP waypoint check.
        Killer.arrowNeedsPosition = true
        frame:Hide()
        return false
    end
    if element ~= lastElement then
        updateWaypointLabel(rxp, element)
        lastElement = element
        lastDist, lastAngle = nil, nil
    end

    local orientation = angle - facing
    local rotated = not lastAngle or AngleDelta(orientation, lastAngle) > ANGLE_EPSILON
    if rotated then
        lastAngle = orientation
        arrowTex:SetRotation(orientation)
    end
    -- Walking straight can cross the proximity threshold without a rotation.
    local near = dist < 20
    if style == "dynamic" and (rotated or near ~= lastNear or not lastTint) then
        lastNear = near
        local delta = AngleDelta(orientation, 0)
        applyArrowTint((near or delta < 0.25) and Theme.done
            or (delta > 2.35 and Theme.warn) or Theme.accent)
    end

    local yards = style == "rxp" and floor(dist) or floor(dist + 0.5)
    if yards ~= lastDist then
        lastDist = yards
        distText:SetFormattedText(style == "rxp" and "(%dyd)" or "%d yd", yards)
    end
    return true
end

local function onTick(_, dt)
    elapsedAccum = elapsedAccum + (dt or 0)
    if elapsedAccum < ns.ARROW_TICK_INTERVAL then return end
    elapsedAccum = 0

    local rxp = Killer.GetRXP()
    local element = activeWaypoint(rxp)
    if element then
        drawWaypoint(rxp, element)
    else
        -- RXP can invalidate a target between coalesced refreshes.
        Arrow.Refresh()
    end
end

-- A hidden UIParent also pauses the arrow. OnShow resumes live waypoints
-- without attaching a handler to the static cross-zone or mover displays.
local function syncTicking()
    local handler = lastElement and frame:IsVisible() and onTick or nil
    if frame:GetScript("OnUpdate") ~= handler then
        elapsedAccum = 0
        frame:SetScript("OnUpdate", handler)
    end
end

local function showArrow()
    if frame:IsShown() then syncTicking() else frame:Show() end
end

function Arrow.Refresh()
    if not frame then
        return
    end
    if not ns.Mover.InDaylight("BestedXP_Arrow") then frame:SetScale(arrowScale()) end

    Killer.arrowNeedsPosition = false
    local enabled = ns.IsEffectivelyEnabled() and ((not ns.db) or ns.db.showArrow ~= false)
    if not enabled and not unlockActive then
        frame:Hide()
        return
    end

    local rxp = Killer.GetRXP()
    local changed = syncStyle(rxp)
    local element, wrongContinent = activeWaypoint(rxp)
    if element then
        if element == lastElement then
            updateWaypointLabel(rxp, element)
            if not changed and frame:GetScript("OnUpdate") then return end
        end
        if drawWaypoint(rxp, element) then showArrow() end
        return
    end

    lastElement = nil
    if not wrongContinent and not unlockActive then
        frame:Hide()
        return
    end

    -- Cross-zone indicator and move-mode preview are both static.
    arrowTex:SetRotation(0)
    applyArrowTint(wrongContinent and Theme.warn or Theme.accent)
    if wrongContinent then
        setLabel(style == "rxp" and "" or "Different Zone")
        distText:SetText("~")
    else
        setLabel("Waypoint Arrow")
        distText:SetText(style == "rxp" and "(42yd)" or "42 yd")
    end
    showArrow()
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
    frame:SetFrameStrata(W.HUD_STRATA)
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
            local label = titleText:GetText()
            GameTooltip:SetText(label and label ~= "" and label or "Waypoint", 1, 1, 1)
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
    arrowTex:SetPoint("TOP", frame, "TOP", 0, 0)

    titleText = W.Text(frame, 11, Theme.text, "CENTER")
    W.SetFont(titleText, 11, "OUTLINE")

    distText = W.Text(frame, 10, Theme.muted, "CENTER")
    W.SetFont(distText, 10, "OUTLINE")

    frame:SetScript("OnHide", syncTicking)
    frame:SetScript("OnShow", syncTicking)
    frame:Hide()

    Theme.OnChange(function()
        -- The widget skin reapplies fonts, and some palettes update in place.
        lastTexture = nil
        Arrow.Refresh()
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
