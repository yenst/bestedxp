local _, ns = ...

-- Standalone Move Mode plus Daylight handles for the same elements.
-- Performance & safety:
--   * Zero OnUpdate scripts (overlays track target frames natively via SetAllPoints).
--   * Lazy frame creation (no frames built until Move Mode is opened).
--   * Combat-lockdown safe: refuses to enter in combat, auto-closes on
--     PLAYER_REGEN_DISABLED, and overlays live on UIParent (never mutating
--     secure button hierarchies during lockdown).

local Theme = ns.Theme
local W = ns.W

local Mover = {}
ns.Mover = Mover

local active = false
local elements = {}
local elementByKey = {}
local overlays = {}
local bar = nil

local FILL_ALPHA_IDLE = 0.16
local FILL_ALPHA_HOVER = 0.26
local FILL_ALPHA_DRAG = 0.34

local function inCombat()
    return _G.InCombatLockdown and _G.InCombatLockdown() == true
end

local function setOverlayTint(ov, alpha)
    if not ov or not ov.fill then
        return
    end
    ov.fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], alpha)
end

local function layoutPill(ov)
    if not (ov and ov.pill and ov.pill.text) then
        return
    end
    local textW = (ov.pill.text.GetStringWidth and ov.pill.text:GetStringWidth()) or 64
    local pillW = math.max(68, math.floor(textW + 16))
    local pillH = 18
    ov.pill:SetSize(pillW, pillH)
    ov.pill:ClearAllPoints()

    local target = ov._target
    local w = (target and target.GetWidth and target:GetWidth()) or (ov.GetWidth and ov:GetWidth()) or 0
    local h = (target and target.GetHeight and target:GetHeight()) or (ov.GetHeight and ov:GetHeight()) or 0
    if target and target.GetScale then
        local s = target:GetScale() or 1
        w = w * s
        h = h * s
    end
    if w >= (pillW + 10) and h >= 44 then
        ov.pill:SetPoint("CENTER", ov, "CENTER", 0, 0)
    else
        ov.pill:SetPoint("BOTTOM", ov, "TOP", 0, 3)
    end
end

local function showOverlayTooltip(owner, spec)
    if not (GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden())) then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(spec.label or spec.key, 1, 1, 1)
    GameTooltip:AddLine("Left-drag to move", 0.75, 0.75, 0.75)
    GameTooltip:AddLine(spec.resetHint or "Right-click to reset position", 0.55, 0.55, 0.55)
    GameTooltip:Show()
end

local function hideOverlayTooltip(owner)
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        if GameTooltip:GetOwner() == owner then
            GameTooltip:Hide()
        end
    end
end

local function attachInteractiveHandlers(widget, ov, spec)
    widget:EnableMouse(true)
    widget:RegisterForDrag("LeftButton")

    widget:SetScript("OnEnter", function(self)
        ov._hovered = true
        if not ov._dragging then
            setOverlayTint(ov, FILL_ALPHA_HOVER)
        end
        showOverlayTooltip(self, spec)
    end)

    widget:SetScript("OnLeave", function(self)
        ov._hovered = false
        if not ov._dragging then
            setOverlayTint(ov, FILL_ALPHA_IDLE)
        end
        hideOverlayTooltip(self)
    end)

    widget:SetScript("OnDragStart", function()
        if not active or inCombat() then
            return
        end
        local target = spec.getFrame and spec.getFrame()
        if not target then
            return
        end
        ov._dragging = true
        setOverlayTint(ov, FILL_ALPHA_DRAG)
        if spec.onDragStart then
            spec.onDragStart(target)
        else
            target:StartMoving()
        end
    end)

    widget:SetScript("OnDragStop", function()
        if not ov._dragging then
            return
        end
        ov._dragging = false
        setOverlayTint(ov, ov._hovered and FILL_ALPHA_HOVER or FILL_ALPHA_IDLE)
        local target = spec.getFrame and spec.getFrame()
        if target then
            target:StopMovingOrSizing()
        end
        if spec.onDragStop then
            spec.onDragStop(target)
        end
        Mover.SyncDaylight(spec.key)
        Mover.RefreshOverlays()
    end)

    widget:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" or not active or inCombat() then
            return
        end
        if spec.onReset then
            spec.onReset()
            Mover.SyncDaylight(spec.key, true)
        end
        Mover.RefreshOverlays()
    end)
end

local function ensureOverlay(spec)
    local ov = overlays[spec.key]
    if ov then
        return ov
    end

    ov = CreateFrame("Frame", "BestedXPMover_" .. spec.key, UIParent)
    ov:SetFrameStrata("HIGH")
    ov:Hide()

    ov.fill = ov:CreateTexture(nil, "BACKGROUND")
    ov.fill:SetAllPoints()
    setOverlayTint(ov, FILL_ALPHA_IDLE)

    ov.border = W.Border(ov, Theme.accent, "BORDER", 1)

    local pill = CreateFrame("Frame", nil, ov)
    pill:SetFrameStrata("HIGH")
    pill.bg = pill:CreateTexture(nil, "BACKGROUND")
    pill.bg:SetAllPoints()
    pill.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], 0.92)
    pill.border = W.Border(pill, Theme.accent, "BORDER", 1)
    pill.text = W.Text(pill, 10, Theme.text, "CENTER")
    pill.text:SetPoint("CENTER", 0, 0)
    pill.text:SetText(spec.label or spec.key)
    ov.pill = pill

    attachInteractiveHandlers(ov, ov, spec)
    attachInteractiveHandlers(pill, ov, spec)

    ov:SetScript("OnSizeChanged", function(self)
        layoutPill(self)
    end)

    overlays[spec.key] = ov
    return ov
end

local function ensureBar()
    if bar then
        return bar
    end

    bar = W.Panel(UIParent, Theme.bg, Theme.accent, "BestedXPMoverBar")
    bar:SetSize(372, 54)
    bar:SetPoint("TOP", UIParent, "TOP", 0, -24)
    bar:SetFrameStrata("DIALOG")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    bar:Hide()
    bar:SetScript("OnHide", function()
        if active then
            Mover.SetActive(false)
        end
    end)

    if type(_G.UISpecialFrames) == "table" then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "BestedXPMoverBar"
    end

    bar.accent = bar:CreateTexture(nil, "OVERLAY")
    bar.accent:SetHeight(2)
    bar.accent:SetPoint("TOPLEFT", bar, "TOPLEFT", 1, -1)
    bar.accent:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -1, -1)
    bar.accent:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)

    bar.title = W.Text(bar, 11, Theme.text, "LEFT")
    bar.title:SetPoint("TOPLEFT", bar, "TOPLEFT", 12, -10)
    bar.title:SetText(ns.TITLE .. " — Move Mode")

    bar.hint = W.Text(bar, 9, Theme.muted, "LEFT")
    bar.hint:SetPoint("TOPLEFT", bar.title, "BOTTOMLEFT", 0, -3)
    bar.hint:SetText("Drag any element · Right-click to reset")

    bar.doneBtn = W.Button(bar, "Done", 58, 22, function()
        Mover.SetActive(false)
    end)
    bar.doneBtn:SetPoint("RIGHT", bar, "RIGHT", -10, -1)
    bar.doneBtn:SetSelected(true, Theme.text)

    bar.resetBtn = W.Button(bar, "Reset All", 76, 22, function()
        Mover.ResetAll()
    end)
    bar.resetBtn:SetPoint("RIGHT", bar.doneBtn, "LEFT", -6, 0)

    return bar
end

local function applyTheme()
    for _, ov in pairs(overlays) do
        local alpha = ov._dragging and FILL_ALPHA_DRAG or (ov._hovered and FILL_ALPHA_HOVER or FILL_ALPHA_IDLE)
        setOverlayTint(ov, alpha)
        if ov.border and ov.border.SetColor then
            ov.border:SetColor(Theme.accent)
        end
        if ov.pill and ov.pill.border and ov.pill.border.SetColor then
            ov.pill.border:SetColor(Theme.accent)
        end
    end
    if bar then
        if bar.SetBorderColor then
            bar:SetBorderColor(Theme.accent)
        end
        if bar.accent then
            bar.accent:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)
        end
    end
end

-- The profile wins over the standalone location. The same mutable default
-- lets /bxp move work before Daylight has saved a spot for this piece.
local dayMovers = {}
local listening = false

local function capture(entry)
    local f = entry.frame
    local p, rel, rp, x, y = f:GetPoint(1)
    if not p then return false end
    local scale = f:GetScale() or 1
    local home = entry.home
    home[1], home[2], home[3] = p, rel or UIParent, rp or p
    home[4], home[5] = (x or 0) * scale, (y or 0) * scale
    return true
end

function Mover.InDaylight(key)
    return dayMovers[key] ~= nil
end

function Mover.SyncDaylight(key, reset)
    local entry = dayMovers[key]
    if not entry or inCombat() or not capture(entry) then return end
    local plugin = Theme.plugin
    if reset then
        if plugin.ResetMover then plugin.ResetMover(entry.id) end
    elseif plugin.SaveMover then
        plugin.SaveMover(entry.id)
    end
end

local function registerDaylight(spec)
    local plugin, api = Theme.plugin, Theme.daylight
    if not (plugin and plugin.RegisterMover and api.On and api.IsUnlocked) or inCombat() then return end
    local key = spec.key
    if dayMovers[key] then return end
    if not listening then
        listening = true
        api.On("UnlockChanged", function()
            local unlocked = api.IsUnlocked()
            if unlocked and active then Mover.SetActive(false, true) end
            for _, item in ipairs(elements) do
                -- Optional elements can be switched on after login.
                if unlocked and not dayMovers[item.key] then registerDaylight(item) end
                if dayMovers[item.key] and item.setUnlock then item.setUnlock(unlocked) end
            end
        end, ns.TITLE)
    end
    local f = spec.getFrame and spec.getFrame()
    if not f then return end
    local id = key == "BestedXP_PartySide" and "party" or key:gsub("^BestedXP_", ""):lower()
    local entry = { id = id, frame = f, home = {} }
    if not capture(entry) or not plugin.RegisterMover(f, id, ns.TITLE .. " " .. spec.label, entry.home) then return end
    dayMovers[key] = entry
    if f:GetScript("OnDragStop") then
        f:HookScript("OnDragStop", function() Mover.SyncDaylight(key) end)
    end
    if api.IsUnlocked() and spec.setUnlock then spec.setUnlock(true) end
end

-- Public API ----------------------------------------------------------------

function Mover.Register(spec)
    if type(spec) ~= "table" or type(spec.key) ~= "string" then
        return
    end
    if elementByKey[spec.key] then
        for i = 1, #elements do
            if elements[i].key == spec.key then
                elements[i] = spec
                break
            end
        end
    else
        elements[#elements + 1] = spec
    end
    elementByKey[spec.key] = spec
    registerDaylight(spec)
end

function Mover.IsActive()
    return active == true
end

function Mover.RefreshOverlays()
    if not active then
        return
    end
    for i = 1, #elements do
        local spec = elements[i]
        local ov = overlays[spec.key]
        local target = spec.getFrame and spec.getFrame()
        if ov and target then
            ov._target = target
            ov:ClearAllPoints()
            ov:SetAllPoints(target)
            layoutPill(ov)
            ov:Show()
        end
    end
end

function Mover.SetActive(enable, silent)
    local want = enable == true
    if want == active then
        return active
    end
    if want and listening and Theme.daylight.IsUnlocked() then
        if not silent then ns.Print("Daylight UI is already unlocked. Use /dui lock first.") end
        return false
    end
    if want and inCombat() then
        if not silent then
            ns.Print("Cannot enter Move Mode while in combat.")
        end
        return false
    end

    active = want

    if active then
        for i = 1, #elements do
            local spec = elements[i]
            if spec.setUnlock then
                spec.setUnlock(true)
            end
            local target = spec.getFrame and spec.getFrame()
            if target then
                local ov = ensureOverlay(spec)
                ov._target = target
                ov._dragging = false
                ov._hovered = false
                setOverlayTint(ov, FILL_ALPHA_IDLE)
                ov:ClearAllPoints()
                ov:SetAllPoints(target)
                layoutPill(ov)
                ov:Show()
            end
        end
        local b = ensureBar()
        applyTheme()
        b:Show()
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        if not silent then
            ns.Print("Move Mode enabled — drag any element to reposition, right-click to reset, or click Done.")
        end
    else
        for i = 1, #elements do
            local spec = elements[i]
            local ov = overlays[spec.key]
            if ov then
                if ov._dragging then
                    local target = spec.getFrame and spec.getFrame()
                    if target and target.StopMovingOrSizing then
                        pcall(target.StopMovingOrSizing, target)
                    end
                    ov._dragging = false
                end
                ov._hovered = false
                hideOverlayTooltip(ov)
                if ov.pill then
                    hideOverlayTooltip(ov.pill)
                end
                ov:Hide()
            end
            if spec.setUnlock then
                spec.setUnlock(false)
            end
        end
        if bar and bar:IsShown() then
            bar:Hide()
        end
        if ns.Settings and ns.Settings.Refresh then
            ns.Settings.Refresh()
        end
        if not silent then
            ns.Print("Move Mode disabled.")
        end
    end

    return active
end

function Mover.Toggle(silent)
    return Mover.SetActive(not active, silent)
end

function Mover.ResetAll()
    if inCombat() then
        ns.Print("Cannot reset positions while in combat.")
        return
    end
    for i = 1, #elements do
        local spec = elements[i]
        if spec.onReset then
            spec.onReset()
            Mover.SyncDaylight(spec.key, true)
        end
    end
    Mover.RefreshOverlays()
    ns.Print("BestedXP positions reset.")
end

function Mover.OnCombatStart()
    if active then
        Mover.SetActive(false, true)
        ns.Print("Move Mode closed (entered combat).")
    end
end

function Mover.OnEllesmereUnlock(euiActive)
    if euiActive and active then
        Mover.SetActive(false, true)
    end
end

function Mover.GetOverlay(key)
    return overlays[key]
end

function Mover.GetBar()
    return bar
end

Theme.OnChange(applyTheme)
