local _, ns = ...

-- Ultra-lightweight flat-dark Step Card matching Raccoon & Marketplace's
-- EllesmereUI style: recycled row pools, zero steady-state OnUpdate,
-- inline searchable guide picker, upwards collapse, and full EllesmereUI
-- Unlock Mode (move + width/max-height resize).

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local Card = {}
ns.Card = Card

local HEADER_HEIGHT = 30
local STEP_BANNER_HEIGHT = 18
local ELEMENT_MIN_HEIGHT = 18
local ELEMENT_PAD_Y = 4
local UPCOMING_ROW_HEIGHT = 20
local BODY_PAD_X = 8
local BODY_PAD_Y = 6
local SCROLL_STEP = 28

local frame
local header, titleText, stepBadge, prevBtn, nextBtn, guideBtn, minBtn
local headerLine, accentBar
local body, scrollClip, scrollContent, scrollBar, emptyText
local guidePopup, guideSearch, guideListContent, guideListScroll
local guideRows = {}
local cachedGuides = {}

local stepBannerPool = {}
local elementRowPool = {}
local upcomingRowPool = {}
local orderedSteps = {}
local upcomingDivider

local scrollOffset = 0
local contentHeight = 0
local unlockActive = false
local wasShownBeforeUnlock = false
local resizing = false
local resizeStartX, resizeStartY, resizeStartW, resizeStartH = 0, 0, 0, 0
local trackerSuppressed = false
local pendingTrackerSync = false
local inTrackerAlphaGuard = false
local hiddenTrackers = {}
local savedTrackerAlphas = {}
local TRACKER_NAMES = { "EUI_CustomQuestTracker", "ObjectiveTrackerFrame", "QuestWatchFrame" }

local function suppressTrackerInCombat(f)
    if not savedTrackerAlphas[f] and f.GetAlpha then
        local a = f:GetAlpha()
        savedTrackerAlphas[f] = (type(a) == "number" and a > 0) and a or 1
    end
    hiddenTrackers[f] = true
    pendingTrackerSync = true
    if f.SetAlpha then
        inTrackerAlphaGuard = true
        f:SetAlpha(0)
        inTrackerAlphaGuard = false
    end
end

local function hookTrackerFrame(f)
    if f._bxpTrackerHooked then
        return
    end
    f._bxpTrackerHooked = true
    if f.HookScript then
        f:HookScript("OnShow", function(self)
            if not trackerSuppressed then
                return
            end
            hiddenTrackers[self] = true
            if InCombatLockdown and InCombatLockdown() then
                suppressTrackerInCombat(self)
            else
                self:Hide()
            end
        end)
    end
    if type(_G.hooksecurefunc) == "function" and f.SetAlpha then
        _G.hooksecurefunc(f, "SetAlpha", function(self, alpha)
            if not inTrackerAlphaGuard and trackerSuppressed and type(alpha) == "number" and alpha > 0 then
                inTrackerAlphaGuard = true
                self:SetAlpha(0)
                inTrackerAlphaGuard = false
            end
        end)
    end
end

local function syncQuestTracker(hasGuide)
    if hasGuide == nil then
        local st = Killer.GetState()
        local g = st and st.guide
        hasGuide = g ~= nil and not g.empty and (st.totalSteps or 0) > 0
    end

    local shouldHide = (ns.db and ns.db.enabled ~= false and ns.db.replaceQuestTracker == true)
        and hasGuide == true
        and not unlockActive

    trackerSuppressed = shouldHide

    if InCombatLockdown and InCombatLockdown() then
        pendingTrackerSync = true
        if shouldHide then
            for i = 1, #TRACKER_NAMES do
                local f = _G[TRACKER_NAMES[i]]
                if f then
                    hookTrackerFrame(f)
                    if f.IsShown and f:IsShown() then
                        suppressTrackerInCombat(f)
                    end
                end
            end
        end
        return
    end
    pendingTrackerSync = false

    if shouldHide then
        for i = 1, #TRACKER_NAMES do
            local f = _G[TRACKER_NAMES[i]]
            if f and f.Hide then
                hookTrackerFrame(f)
                if f.IsShown and f:IsShown() then
                    if not savedTrackerAlphas[f] and f.GetAlpha then
                        local a = f:GetAlpha()
                        savedTrackerAlphas[f] = (type(a) == "number" and a > 0) and a or 1
                    end
                    hiddenTrackers[f] = true
                    if f.SetAlpha then
                        inTrackerAlphaGuard = true
                        f:SetAlpha(0)
                        inTrackerAlphaGuard = false
                    end
                    f:Hide()
                end
            end
        end
    else
        for f in pairs(hiddenTrackers) do
            hiddenTrackers[f] = nil
            local restoreA = savedTrackerAlphas[f] or 1
            savedTrackerAlphas[f] = nil
            if f and f.SetAlpha then
                inTrackerAlphaGuard = true
                f:SetAlpha(restoreA)
                inTrackerAlphaGuard = false
            end
            if f and f.Show then
                f:Show()
            end
        end
    end
end

function Card.SyncQuestTracker()
    syncQuestTracker(nil)
end

function Card.OnCombatEnd()
    if pendingTrackerSync then
        syncQuestTracker(nil)
    end
end

-- Dimension & position helpers ----------------------------------------------

local function cardWidth()
    return ns.Clamp((ns.db and ns.db.width) or ns.CARD_DEFAULT_WIDTH, ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH)
end

local function cardMaxHeight()
    return ns.Clamp((ns.db and ns.db.maxHeight) or ns.CARD_DEFAULT_MAX_HEIGHT, ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT)
end

local function bgAlpha()
    return ns.Clamp((ns.db and tonumber(ns.db.bgAlpha)) or 0.96, 0, 1)
end

local HEADER_SOLID_BG = { 0.035, 0.035, 0.035, 0.97 }

local function applyBackgroundAlpha()
    if not frame then
        return
    end
    local a = bgAlpha()
    local bgf = frame.bgFrame
    if bgf then
        if bgf.bg and bgf.bg.SetColorTexture then
            bgf.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], a)
        elseif bgf.SetAlpha then
            bgf:SetAlpha(a)
        end
        if bgf.border and bgf.border.SetColor then
            bgf.border:SetColor(Theme.border[1], Theme.border[2], Theme.border[3], a > 0.02 and a or 0)
        end
    end
    -- Keep header bar and its divider solid at the initial look regardless of body opacity.
    if header and header.bg then
        header.bg:SetColorTexture(HEADER_SOLID_BG[1], HEADER_SOLID_BG[2], HEADER_SOLID_BG[3], HEADER_SOLID_BG[4])
    end
    if headerLine then
        headerLine:SetColorTexture(Theme.hairline[1], Theme.hairline[2], Theme.hairline[3], Theme.hairline[4] or 0.08)
    end
    for i = 1, #stepBannerPool do
        local b = stepBannerPool[i]
        if b and b.bg then
            b.bg:SetColorTexture(1, 1, 1, 0.035 * a)
        end
    end
end

local lastExpandUpwards = nil

local function isExpandUpwards()
    return ns.db and ns.db.expandUpwards == true
end

local function normalizeAnchor(point, relPoint, x, y, height)
    if isExpandUpwards() then
        return ns.NormalizeBottomAnchor(point, relPoint, x, y, height)
    end
    return ns.NormalizeTopAnchor(point, relPoint, x, y, height)
end

local function applyChromeLayout()
    if not (frame and header and headerLine and body) then
        return
    end
    local up = isExpandUpwards()
    if lastExpandUpwards == up then
        return
    end
    lastExpandUpwards = up
    header:ClearAllPoints()
    headerLine:ClearAllPoints()
    body:ClearAllPoints()
    if up then
        header:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        header:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        headerLine:SetPoint("BOTTOMLEFT", header, "TOPLEFT", 0, 0)
        headerLine:SetPoint("BOTTOMRIGHT", header, "TOPRIGHT", 0, 0)
        body:SetPoint("TOPLEFT", frame, "TOPLEFT", BODY_PAD_X, -BODY_PAD_Y)
        body:SetPoint("BOTTOMRIGHT", header, "TOPRIGHT", -BODY_PAD_X, BODY_PAD_Y)
    else
        header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
        headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
        body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", BODY_PAD_X, -BODY_PAD_Y)
        body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BODY_PAD_X, BODY_PAD_Y)
    end
end

local function savePosition(point, relPoint, x, y)
    if not ns.db then
        return
    end
    ns.db.pos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function pinAnchorCorner()
    if not frame or not frame.GetLeft or not UIParent then
        return false
    end
    local left = frame:GetLeft()
    if not left then
        return false
    end
    local uiLeft = (UIParent.GetLeft and UIParent:GetLeft()) or 0
    local x = math.floor((left - uiLeft) + 0.5)
    if isExpandUpwards() then
        if not (frame.GetBottom and UIParent.GetBottom) then
            return false
        end
        local bottom, uiBottom = frame:GetBottom(), UIParent:GetBottom()
        if not (bottom and uiBottom) then
            return false
        end
        local y = math.floor((bottom - uiBottom) + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
        return true
    end
    if not (frame.GetTop and UIParent.GetTop) then
        return false
    end
    local top, uiTop = frame:GetTop(), UIParent:GetTop()
    if not (top and uiTop) then
        return false
    end
    local y = math.floor((top - uiTop) + 0.5)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
    return true
end

local function currentCardHeight()
    local h = frame and frame.GetHeight and frame:GetHeight()
    if type(h) ~= "number" or h <= 0 then
        return cardMaxHeight()
    end
    return h
end

local function saveCurrentPoint()
    if not frame then
        return
    end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if point then
        local np, nrp, nx, ny = normalizeAnchor(point, relPoint, x, y, currentCardHeight())
        savePosition(np, nrp, nx, ny)
    end
end

local function ensureAnchored(persist)
    if not frame or not frame.GetPoint then
        return false
    end
    local point, _, relPoint, x, y = frame:GetPoint(1)
    if not point then
        return false
    end
    local np, nrp, nx, ny, changed = normalizeAnchor(point, relPoint, x, y, currentCardHeight())
    if not changed then
        return false
    end
    frame:ClearAllPoints()
    frame:SetPoint(np, UIParent, nrp, nx, ny)
    if persist then
        savePosition(np, nrp, nx, ny)
    end
    return true
end

local function saveNormalizedPosition(point, relPoint, x, y, refHeight)
    if not point then
        return
    end
    local h = (type(refHeight) == "number" and refHeight > 0) and refHeight or currentCardHeight()
    local np, nrp, nx, ny = normalizeAnchor(point, relPoint, x, y, h)
    savePosition(np, nrp, nx, ny)
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint(np, UIParent, nrp, nx, ny)
    end
end

local function setCardHeight(h)
    if not frame then
        return
    end
    ensureAnchored(not unlockActive)
    frame:SetHeight(h)
end

local function applyPosition()
    if not frame then
        return
    end
    frame:ClearAllPoints()
    local pos = ns.db and ns.db.pos
    if pos and pos.point then
        local np, nrp, nx, ny, changed = normalizeAnchor(pos.point, pos.relPoint, pos.x, pos.y, cardMaxHeight())
        if changed then
            savePosition(np, nrp, nx, ny)
        end
        frame:SetPoint(np, UIParent, nrp, nx, ny)
    elseif isExpandUpwards() then
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -32, 160)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -32, -160)
    end
end

-- Pooled row constructors ---------------------------------------------------

local function acquireBanner(idx)
    local b = stepBannerPool[idx]
    if b then
        b:Show()
        return b
    end
    b = CreateFrame("Frame", nil, scrollContent)
    b:SetHeight(STEP_BANNER_HEIGHT)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0.035 * bgAlpha())

    b.pill = b:CreateTexture(nil, "ARTWORK")
    b.pill:SetPoint("TOPLEFT", 0, 0)
    b.pill:SetPoint("BOTTOMLEFT", 0, 0)
    b.pill:SetWidth(2)

    b.label = W.Text(b, 10, Theme.muted)
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -40, 0)

    b.tag = W.Text(b, 9, Theme.sticky, "RIGHT")
    b.tag:SetPoint("RIGHT", -6, 0)

    b.dismiss = W.IconButton(b, W.EUI_ICONS.close, "x", 14, 9, function(self)
        local parent = self:GetParent()
        if parent and parent.step then
            Killer.DismissStickyStep(parent.step)
        end
    end)
    b.dismiss:SetPoint("RIGHT", -2, 0)
    b.dismiss:HookScript("OnEnter", function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Dismiss sticky step", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b.dismiss:HookScript("OnLeave", function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            if GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end
    end)
    b.dismiss:Hide()

    stepBannerPool[idx] = b
    return b
end

local function onElementEnter(self)
    self.hover:Show()
    local el = self.element
    if not (el and type(el.tooltip) == "string" and el.tooltip ~= "") then
        return
    end
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(ns.FormatRXPText(el.tooltip), 1, 1, 1, true)
        GameTooltip:Show()
    end
end

local function onElementLeave(self)
    self.hover:Hide()
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end
end

local function onElementClick(self, button)
    local el = self.element
    if not el then
        return
    end
    if button == "LeftButton" and not el.textOnly then
        Killer.ToggleElement(el)
    elseif button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
        Killer.SkipCurrentStep()
    end
end

local function acquireElementRow(idx)
    local row = elementRowPool[idx]
    if row then
        row:Show()
        return row
    end
    row = CreateFrame("Button", nil, scrollContent)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(unpack(Theme.rowHover))
    row.hover:Hide()

    row.check = W.Checkbox(row, 12)
    row.check:SetPoint("TOPLEFT", 4, -3)
    row.check:EnableMouse(false)

    row.text = W.Text(row, 11, Theme.text)
    row.text:SetWordWrap(true)
    row.text:SetJustifyV("TOP")
    row.text:SetPoint("TOPLEFT", 22, -2)
    row.text:SetPoint("TOPRIGHT", -4, -2)

    row:SetScript("OnEnter", onElementEnter)
    row:SetScript("OnLeave", onElementLeave)
    row:SetScript("OnClick", onElementClick)

    elementRowPool[idx] = row
    return row
end

local function onUpcomingEnter(self)
    self.hover:Show()
    self.text:SetTextColor(unpack(Theme.text))
end

local function onUpcomingLeave(self)
    self.hover:Hide()
    self.text:SetTextColor(unpack(Theme.muted))
end

local function onUpcomingClick(self)
    if self.stepIndex then
        Killer.SetStep(self.stepIndex)
    end
end

local function acquireUpcomingRow(idx)
    local row = upcomingRowPool[idx]
    if row then
        row:Show()
        return row
    end
    row = CreateFrame("Button", nil, scrollContent)
    row:SetHeight(UPCOMING_ROW_HEIGHT)

    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(unpack(Theme.rowHover))
    row.hover:Hide()

    row.num = W.Text(row, 10, Theme.dim, "RIGHT")
    row.num:SetWidth(24)
    row.num:SetPoint("LEFT", 2, 0)

    row.text = W.Text(row, 11, Theme.muted)
    row.text:SetPoint("LEFT", row.num, "RIGHT", 6, 0)
    row.text:SetPoint("RIGHT", -4, 0)

    row:SetScript("OnEnter", onUpcomingEnter)
    row:SetScript("OnLeave", onUpcomingLeave)
    row:SetScript("OnClick", onUpcomingClick)

    upcomingRowPool[idx] = row
    return row
end

-- Scroll handling -----------------------------------------------------------

local function applyScroll(offset)
    local viewH = scrollClip and scrollClip:GetHeight() or 1
    local clamped = scrollBar:SetRange(viewH, contentHeight, offset)
    scrollOffset = clamped
    scrollContent:ClearAllPoints()
    scrollContent:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, scrollOffset)
    scrollContent:SetPoint("TOPRIGHT", scrollClip, "TOPRIGHT", 0, scrollOffset)
end

-- Guide Picker Popup (fast, flat, searchable) -------------------------------

local function refreshGuidePopup()
    if not guidePopup or not guidePopup:IsShown() then
        return
    end
    local filter = guideSearch and guideSearch:GetText() or ""
    filter = string.lower(filter:gsub("^%s+", ""):gsub("%s+$", ""))

    local filtered = {}
    for i = 1, #cachedGuides do
        local g = cachedGuides[i]
        if filter == ""
            or string.find(string.lower(g.displayName), filter, 1, true)
            or string.find(string.lower(g.group), filter, 1, true)
        then
            filtered[#filtered + 1] = g
        end
    end

    local state = Killer.GetState()
    local activeKey = state and state.guide and state.guide.key or nil
    local y = 0
    local lastGroup = nil
    local rowIdx = 0

    for i = 1, #filtered do
        local g = filtered[i]
        local groupLabel = g.subgroup and (g.group .. " - " .. g.subgroup) or g.group
        if groupLabel ~= lastGroup then
            lastGroup = groupLabel
            rowIdx = rowIdx + 1
            local hdr = guideRows[rowIdx]
            if not hdr then
                hdr = CreateFrame("Button", nil, guideListContent)
                hdr:SetHeight(20)
                hdr.hover = hdr:CreateTexture(nil, "BACKGROUND")
                hdr.hover:SetAllPoints()
                hdr.hover:SetColorTexture(unpack(Theme.rowHover))
                hdr.hover:Hide()
                hdr.label = W.Text(hdr, 11, Theme.text)
                hdr.label:SetPoint("LEFT", 8, 0)
                hdr.label:SetPoint("RIGHT", -8, 0)
                hdr:SetScript("OnEnter", function(self)
                    if self.entry then self.hover:Show() end
                end)
                hdr:SetScript("OnLeave", function(self) self.hover:Hide() end)
                hdr:SetScript("OnClick", function(self)
                    if self.entry then
                        Killer.LoadGuide(self.entry)
                        guidePopup:Hide()
                    end
                end)
                guideRows[rowIdx] = hdr
            end
            hdr.entry = nil
            hdr:EnableMouse(false)
            hdr.hover:Hide()
            hdr.label:SetText(groupLabel)
            hdr.label:SetTextColor(unpack(Theme.accent))
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", guideListContent, "TOPLEFT", 0, -y)
            hdr:SetPoint("TOPRIGHT", guideListContent, "TOPRIGHT", 0, -y)
            hdr:Show()
            y = y + 20
        end

        rowIdx = rowIdx + 1
        local row = guideRows[rowIdx]
        if not row then
            row = CreateFrame("Button", nil, guideListContent)
            row:SetHeight(20)
            row.hover = row:CreateTexture(nil, "BACKGROUND")
            row.hover:SetAllPoints()
            row.hover:SetColorTexture(unpack(Theme.rowHover))
            row.hover:Hide()
            row.label = W.Text(row, 11, Theme.text)
            row.label:SetPoint("LEFT", 14, 0)
            row.label:SetPoint("RIGHT", -8, 0)
            row:SetScript("OnEnter", function(self)
                if self.entry then self.hover:Show() end
            end)
            row:SetScript("OnLeave", function(self) self.hover:Hide() end)
            row:SetScript("OnClick", function(self)
                if self.entry then
                    Killer.LoadGuide(self.entry)
                    guidePopup:Hide()
                end
            end)
            guideRows[rowIdx] = row
        end
        row.entry = g
        row:EnableMouse(true)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", 14, 0)
        row.label:SetPoint("RIGHT", -8, 0)
        row.label:SetText(g.displayName)
        if activeKey and g.key == activeKey then
            row.label:SetTextColor(unpack(Theme.done))
        else
            row.label:SetTextColor(unpack(Theme.text))
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", guideListContent, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", guideListContent, "TOPRIGHT", 0, -y)
        row:Show()
        y = y + 20
    end

    for i = rowIdx + 1, #guideRows do
        guideRows[i]:Hide()
    end

    guideListContent:SetHeight(math.max(1, y))
    local clipH = guideListScroll:GetParent():GetHeight() or 200
    guideListScroll:SetRange(clipH, y, 0)
    guideListContent:ClearAllPoints()
    guideListContent:SetPoint("TOPLEFT", guideListScroll:GetParent(), "TOPLEFT", 0, 0)
    guideListContent:SetPoint("TOPRIGHT", guideListScroll:GetParent(), "TOPRIGHT", -8, 0)
end

local function ensureGuidePopup()
    if guidePopup then
        return guidePopup
    end
    guidePopup = W.Window("BestedXPGuidePicker", 320, 360, "Select Guide")
    guidePopup:SetPoint("CENTER")
    guidePopup:Hide()
    if type(_G.UISpecialFrames) == "table" then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "BestedXPGuidePicker"
    end

    local searchWrap = W.Panel(guidePopup, "input")
    searchWrap:SetHeight(24)
    searchWrap:SetPoint("TOPLEFT", guidePopup.header, "BOTTOMLEFT", 8, -8)
    searchWrap:SetPoint("TOPRIGHT", guidePopup.header, "BOTTOMRIGHT", -8, -8)

    local searchHint = W.Text(searchWrap, 11, Theme.dim)
    searchHint:SetPoint("LEFT", 7, 0)
    searchHint:SetText("Search guides...")

    guideSearch = CreateFrame("EditBox", nil, searchWrap)
    guideSearch:SetPoint("TOPLEFT", 6, -2)
    guideSearch:SetPoint("BOTTOMRIGHT", -6, 2)
    guideSearch:SetAutoFocus(false)
    W.SetFont(guideSearch, 11)
    guideSearch:SetTextColor(unpack(Theme.text))
    guideSearch:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    guideSearch:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        searchHint:SetShown(txt == "")
        refreshGuidePopup()
    end)

    local clip = CreateFrame("Frame", nil, guidePopup)
    clip:SetPoint("TOPLEFT", searchWrap, "BOTTOMLEFT", 0, -6)
    clip:SetPoint("BOTTOMRIGHT", guidePopup, "BOTTOMRIGHT", -8, 8)
    if clip.SetClipsChildren then
        clip:SetClipsChildren(true)
    end

    guideListContent = CreateFrame("Frame", nil, clip)
    guideListContent:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, 0)
    guideListContent:SetPoint("TOPRIGHT", clip, "TOPRIGHT", -8, 0)
    guideListContent:SetHeight(1)

    local popupScrollOffset = 0
    guideListScroll = W.ScrollBar(clip, function(off)
        popupScrollOffset = off
        guideListContent:ClearAllPoints()
        guideListContent:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, popupScrollOffset)
        guideListContent:SetPoint("TOPRIGHT", clip, "TOPRIGHT", -8, popupScrollOffset)
    end)
    guideListScroll:SetPoint("TOPRIGHT", clip, "TOPRIGHT", 0, 0)
    guideListScroll:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", 0, 0)

    clip:EnableMouseWheel(true)
    clip:SetScript("OnMouseWheel", function(_, delta)
        local off = guideListScroll:GetOffset()
        local clamped = guideListScroll:SetRange(clip:GetHeight() or 200, guideListContent:GetHeight() or 1, off - delta * 40)
        popupScrollOffset = clamped
        guideListContent:ClearAllPoints()
        guideListContent:SetPoint("TOPLEFT", clip, "TOPLEFT", 0, popupScrollOffset)
        guideListContent:SetPoint("TOPRIGHT", clip, "TOPRIGHT", -8, popupScrollOffset)
    end)

    return guidePopup
end

function Card.ToggleGuidePicker()
    local pop = ensureGuidePopup()
    if pop:IsShown() then
        pop:Hide()
        return
    end
    cachedGuides = Killer.ListGuides()
    if guideSearch then
        guideSearch:SetText("")
    end
    pop:Show()
    refreshGuidePopup()
end

-- Main render pass (coalesced, zero steady-state allocations) ---------------

local function hidePoolsFrom(bannerIdx, elemIdx, upIdx)
    for i = bannerIdx + 1, #stepBannerPool do
        stepBannerPool[i]:Hide()
    end
    for i = elemIdx + 1, #elementRowPool do
        elementRowPool[i]:Hide()
    end
    for i = upIdx + 1, #upcomingRowPool do
        upcomingRowPool[i]:Hide()
    end
end

local function renderLayout()
    if not frame then
        return
    end
    local w = cardWidth()
    local maxH = cardMaxHeight()
    local minimized = ns.db and ns.db.minimized == true
    local up = isExpandUpwards()
    applyChromeLayout()
    frame:SetWidth(w)
    if minimized then
        minBtn:SetIcon(up and W.EUI_ICONS.collapse or W.EUI_ICONS.expand, "+")
    else
        minBtn:SetIcon(up and W.EUI_ICONS.expand or W.EUI_ICONS.collapse, "-")
    end

    local state = Killer.GetState()
    local guide = state and state.guide
    local hasGuide = guide and not guide.empty and (state.totalSteps or 0) > 0
    syncQuestTracker(hasGuide)

    -- Update 2px header accent strip as a live guide progress bar (or full width if disabled).
    local barMaxW = math.max(1, w - 2)
    local barLeft = up and "BOTTOMLEFT" or "TOPLEFT"
    local barRight = up and "BOTTOMRIGHT" or "TOPRIGHT"
    if hasGuide and (not ns.db or ns.db.progressBar ~= false) then
        local frac = ns.Clamp((state.currentStep or 1) / math.max(1, state.totalSteps or 1), 0.04, 1)
        accentBar:ClearAllPoints()
        accentBar:SetPoint(barLeft, header, barLeft, 0, 0)
        accentBar:SetWidth(math.max(2, math.floor(barMaxW * frac + 0.5)))
    else
        accentBar:ClearAllPoints()
        accentBar:SetPoint(barLeft, header, barLeft, 0, 0)
        accentBar:SetPoint(barRight, header, barRight, 0, 0)
    end

    if hasGuide then
        local gname = guide.displayname or guide.name or "Guide"
        if state.rxp and type(state.rxp.GetGuideName) == "function" then
            local ok, n = pcall(state.rxp.GetGuideName, guide)
            if ok and type(n) == "string" and n ~= "" then
                gname = n
            end
        end
        titleText:SetText(gname)
        stepBadge:SetFormattedText("%d/%d", state.currentStep or 1, state.totalSteps or 0)
        stepBadge:Show()
    else
        titleText:SetText(ns.TITLE)
        stepBadge:SetText("")
        stepBadge:Hide()
    end

    if minimized then
        body:Hide()
        headerLine:Hide()
        setCardHeight(HEADER_HEIGHT + 2)
        return
    end

    body:Show()
    headerLine:Show()

    local bannerIdx, elemIdx, upIdx = 0, 0, 0
    local y = 0
    local innerW = w - (BODY_PAD_X * 2) - 8
    local textW = math.max(80, innerW - 28)

    if not hasGuide then
        hidePoolsFrom(0, 0, 0)
        upcomingDivider:Hide()
        emptyText:Show()
        if not Killer.GetRXP() then
            emptyText:SetText("RXPGuides not loaded.\nEnable RXPGuides to power BestedXP.")
        else
            emptyText:SetText("No active guide.\nClick [G] to pick a RestedXP guide.")
        end
        contentHeight = 44
        local h = ns.Clamp(HEADER_HEIGHT + BODY_PAD_Y * 2 + contentHeight + 4, HEADER_HEIGHT + 48, maxH)
        setCardHeight(h)
        applyScroll(0)
        return
    end

    emptyText:Hide()
    local activeSteps, activeCount = ns.SortActiveSteps(state.activeSteps, orderedSteps)
    local replaceNpc = state.replaceNpcIds

    if activeCount > 0 then
        for i = 1, activeCount do
            local step = activeSteps[i]
            if step then
                bannerIdx = bannerIdx + 1
                local banner = acquireBanner(bannerIdx)
                banner.step = step
                local pillColor = step.sticky and Theme.sticky or Theme.accent
                banner.pill:SetColorTexture(pillColor[1], pillColor[2], pillColor[3], 0.95)
                local title = step.title and ns.FormatRXPText(step.title, replaceNpc)
                    or ("Step " .. tostring(step.index or state.currentStep or i))
                banner.label:SetText(title)
                if step.sticky then
                    banner.dismiss:Show()
                    banner.tag:ClearAllPoints()
                    banner.tag:SetPoint("RIGHT", banner.dismiss, "LEFT", -4, 0)
                    banner.tag:SetText("STICKY")
                    banner.tag:SetTextColor(unpack(Theme.sticky))
                    banner.tag:Show()
                else
                    banner.dismiss:Hide()
                    banner.tag:ClearAllPoints()
                    banner.tag:SetPoint("RIGHT", -6, 0)
                    local done, total = ns.StepProgress(step)
                    if total > 0 then
                        banner.tag:SetFormattedText("%d/%d", done, total)
                        banner.tag:SetTextColor(unpack(done >= total and Theme.done or Theme.muted))
                        banner.tag:Show()
                    else
                        banner.tag:Hide()
                    end
                end
                banner:ClearAllPoints()
                banner:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -y)
                banner:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -y)
                y = y + STEP_BANNER_HEIGHT + 2

                local elements = step.elements
                if type(elements) == "table" then
                    for j = 1, #elements do
                        local el = elements[j]
                        if ns.IsElementVisible(el, step) then
                            elemIdx = elemIdx + 1
                            local row = acquireElementRow(elemIdx)
                            row.element = el
                            row:SetWidth(innerW)

                            local isDone = (el.completed or el.skip) == true
                            if el.textOnly then
                                row.check:Hide()
                                row.text:ClearAllPoints()
                                row.text:SetPoint("TOPLEFT", 6, -2)
                                row.text:SetPoint("TOPRIGHT", -4, -2)
                            else
                                row.check:Show()
                                row.check:SetChecked(isDone)
                                row.text:ClearAllPoints()
                                row.text:SetPoint("TOPLEFT", 22, -2)
                                row.text:SetPoint("TOPRIGHT", -4, -2)
                            end

                            row.text:SetWidth(el.textOnly and (innerW - 10) or textW)
                            local formatted = ns.FormatRXPText(el.text, replaceNpc)
                            if el.tag and state.rxp and state.rxp.icons and state.rxp.icons[el.tag] then
                                local iconStr = el.icon or state.rxp.icons[el.tag]
                                if type(iconStr) == "string" and iconStr ~= "" and not formatted:find("|T", 1, true) then
                                    formatted = iconStr .. " " .. formatted
                                end
                            end
                            row.text:SetText(formatted)
                            if isDone and not el.textOnly then
                                row.text:SetTextColor(unpack(Theme.dim))
                                row:SetAlpha(0.65)
                            else
                                row.text:SetTextColor(unpack(Theme.text))
                                row:SetAlpha(1)
                            end

                            local textH = row.text:GetStringHeight() or 12
                            local rowH = math.max(ELEMENT_MIN_HEIGHT, math.ceil(textH) + ELEMENT_PAD_Y)
                            row:SetHeight(rowH)
                            row:ClearAllPoints()
                            row:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -y)
                            row:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -y)
                            y = y + rowH + 1
                        end
                    end
                end
                y = y + 4
            end
        end
    end

    -- Optional compact upcoming steps preview list (filters out empty/hidden/level-gated steps).
    -- When autoFillUpcoming is enabled, dynamically fills the remaining space up to maxHeight.
    local showUp = ns.db and ns.db.showUpcoming ~= false
    local autoFill = not ns.db or ns.db.autoFillUpcoming ~= false
    local upCount
    if autoFill then
        local chromeH = HEADER_HEIGHT + (BODY_PAD_Y * 2) + 4
        local availH = maxH - chromeH - y - 5
        upCount = math.max(0, math.floor(availH / UPCOMING_ROW_HEIGHT))
    else
        upCount = (ns.db and ns.db.upcomingCount) or 6
    end
    local steps = guide.steps
    local cur = state.currentStep or 1

    if showUp and upCount > 0 and type(steps) == "table" and cur < #steps then
        local playerLevel = UnitLevel and UnitLevel("player") or nil
        local stepSkip = _G.RXPCData and _G.RXPCData.stepSkip or nil
        local startY = y
        local added = 0
        for sIdx = cur + 1, #steps do
            if added >= upCount then
                break
            end
            local st = steps[sIdx]
            if ns.IsUpcomingStepVisible(st, playerLevel, stepSkip) then
                if added == 0 then
                    upcomingDivider:ClearAllPoints()
                    upcomingDivider:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -y)
                    upcomingDivider:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -y)
                    upcomingDivider:Show()
                    y = y + 5
                end
                added = added + 1
                upIdx = upIdx + 1
                local row = acquireUpcomingRow(upIdx)
                row.stepIndex = sIdx
                row.num:SetFormattedText("%d", sIdx)
                row.text:SetText(ns.StepSummary(st, sIdx, replaceNpc))
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -y)
                y = y + UPCOMING_ROW_HEIGHT
            end
        end
        if added == 0 then
            upcomingDivider:Hide()
            y = startY
        end
    else
        upcomingDivider:Hide()
    end

    hidePoolsFrom(bannerIdx, elemIdx, upIdx)

    contentHeight = math.max(24, y)
    scrollContent:SetHeight(contentHeight)

    local desiredH = HEADER_HEIGHT + (BODY_PAD_Y * 2) + contentHeight + 4
    local finalH = unlockActive and maxH or ns.Clamp(desiredH, HEADER_HEIGHT + 44, maxH)
    setCardHeight(finalH)
    applyScroll(scrollOffset)
end

-- EllesmereUI Unlock Mode integration (exact Raccoon contract) --------------

local function onUnlockModeChanged(active)
    unlockActive = active == true
    if not frame then
        return
    end
    if unlockActive then
        wasShownBeforeUnlock = frame:IsShown() == true
        renderLayout()
        frame:Show()
        return
    end
    ensureAnchored(true)
    renderLayout()
    if not wasShownBeforeUnlock and ns.db and not ns.db.enabled then
        frame:Hide()
    end
end

local function registerWithEllesmere()
    local eui = _G.EllesmereUI
    if not (Theme.ellesmere and type(eui) == "table" and type(eui.RegisterUnlockElements) == "function") then
        return
    end
    local spec = {
        key = "BestedXP_Card",
        label = ns.TITLE .. " Steps",
        group = ns.TITLE,
        order = 910,
        noSpecLayout = true,
        getFrame = function() return frame end,
        getSize = function() return cardWidth(), cardMaxHeight() end,
        setWidth = function(_, w)
            if w then Card.SetWidth(w) end
        end,
        setHeight = function(_, h)
            if h then Card.SetMaxHeight(h) end
        end,
        savePos = function(_, point, relPoint, x, y)
            saveNormalizedPosition(point, relPoint, x, y, cardMaxHeight())
        end,
        loadPos = function() return ns.db and ns.db.pos end,
        clearPos = function()
            if ns.db then ns.db.pos = nil end
            applyPosition()
        end,
        applyPos = applyPosition,
        savePosition = function(_, point, relPoint, x, y)
            saveNormalizedPosition(point, relPoint, x, y, cardMaxHeight())
        end,
        loadPosition = function() return ns.db and ns.db.pos end,
        clearPosition = function()
            if ns.db then ns.db.pos = nil end
            applyPosition()
        end,
        applyPosition = applyPosition,
    }
    local elem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(spec) or spec
    pcall(eui.RegisterUnlockElements, eui, { elem }, ns.TITLE)
    if type(eui.RegisterUnlockModeListener) == "function" then
        pcall(eui.RegisterUnlockModeListener, eui, "BestedXP_Card", onUnlockModeChanged)
    end
end

-- Public API ----------------------------------------------------------------

function Card.Refresh()
    if not frame then
        return
    end
    renderLayout()
    if guidePopup and guidePopup:IsShown() then
        cachedGuides = Killer.ListGuides()
        refreshGuidePopup()
    end
end

function Card.SetWidth(w)
    if not ns.db then
        return
    end
    ns.db.width = ns.Clamp(math.floor((tonumber(w) or ns.CARD_DEFAULT_WIDTH) + 0.5), ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH)
    renderLayout()
end

function Card.SetMaxHeight(h)
    if not ns.db then
        return
    end
    ns.db.maxHeight = ns.Clamp(math.floor((tonumber(h) or ns.CARD_DEFAULT_MAX_HEIGHT) + 0.5), ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT)
    renderLayout()
end

function Card.SetBackgroundAlpha(alpha)
    if not ns.db then
        return
    end
    ns.db.bgAlpha = ns.Clamp(tonumber(alpha) or 0.96, 0, 1)
    applyBackgroundAlpha()
    if ns.Items and ns.Items.ApplyBackgroundAlpha then
        ns.Items.ApplyBackgroundAlpha()
    end
end

function Card.SetExpandUpwards(enabled)
    if not ns.db then
        return
    end
    local val = enabled == true
    if ns.db.expandUpwards == val then
        return
    end
    ns.db.expandUpwards = val
    if frame then
        ensureAnchored(true)
        renderLayout()
    end
end

function Card.ToggleMinimized()
    if not ns.db then
        return
    end
    ensureAnchored(true)
    ns.db.minimized = not ns.db.minimized
    renderLayout()
    saveCurrentPoint()
end

function Card.ToggleLock()
    if not ns.db then
        return
    end
    ns.db.locked = not ns.db.locked
    ns.Print(ns.db.locked and "Card locked." or "Card unlocked.")
end

function Card.ResetPosition()
    if ns.db then
        ns.db.pos = nil
    end
    applyPosition()
    renderLayout()
end

function Card.Show()
    if frame then
        frame:Show()
        renderLayout()
    end
end

function Card.Hide()
    if frame then
        frame:Hide()
    end
    syncQuestTracker(false)
end

function Card.SetCombatHidden(inCombat)
    if not frame or unlockActive then
        return
    end
    if ns.db and ns.db.hideInCombat and inCombat then
        frame:Hide()
    elseif ns.db and ns.db.enabled then
        frame:Show()
    end
end

function Card.GetFrame()
    return frame
end

-- Build frame once ----------------------------------------------------------

function Card.Init()
    if frame then
        return frame
    end

    frame = W.Panel(UIParent, Theme.bg, Theme.border)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetSize(cardWidth(), cardMaxHeight())

    header = CreateFrame("Frame", nil, frame)
    frame.header = header
    header:SetHeight(HEADER_HEIGHT)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header.bg = header:CreateTexture(nil, "BACKGROUND")
    header.bg:SetAllPoints()
    header.bg:SetColorTexture(unpack(HEADER_SOLID_BG))
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")

    -- Crisp 2px header accent bar (live guide progress bar on outer edge of header)
    accentBar = header:CreateTexture(nil, "OVERLAY")
    accentBar:SetHeight(2)
    accentBar:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
    accentBar:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 0)
    accentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)

    header:SetScript("OnDragStart", function()
        if ns.db and ns.db.locked then
            return
        end
        frame:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        pinAnchorCorner()
        saveCurrentPoint()
    end)

    -- Hold right-click drag on frame to resize width & maxHeight directly
    frame:SetScript("OnMouseDown", function(_, button)
        if button ~= "RightButton" or (ns.db and ns.db.locked) then
            return
        end
        resizing = true
        pinAnchorCorner()
        local cx, cy = GetCursorPosition()
        local s = frame:GetEffectiveScale() or 1
        resizeStartX, resizeStartY = cx / s, cy / s
        resizeStartW, resizeStartH = cardWidth(), cardMaxHeight()
        frame:SetScript("OnUpdate", function()
            if not resizing then
                frame:SetScript("OnUpdate", nil)
                return
            end
            local nx, ny = GetCursorPosition()
            local es = frame:GetEffectiveScale() or 1
            local dw = (nx / es) - resizeStartX
            local dh = isExpandUpwards() and ((ny / es) - resizeStartY) or (resizeStartY - (ny / es))
            Card.SetWidth(resizeStartW + dw)
            Card.SetMaxHeight(resizeStartH + dh)
        end)
    end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and resizing then
            resizing = false
            frame:SetScript("OnUpdate", nil)
            saveCurrentPoint()
        end
    end)

    local function attachHeaderTooltip(btn, text)
        btn:HookScript("OnEnter", function(self)
            if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(text, 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        btn:HookScript("OnLeave", function(self)
            if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
                if GameTooltip:GetOwner() == self then
                    GameTooltip:Hide()
                end
            end
        end)
    end

    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
    end)

    minBtn = W.IconButton(header, W.EUI_ICONS.collapse, "-", 18, 10, function() Card.ToggleMinimized() end)
    minBtn:SetPoint("RIGHT", -5, 0)
    attachHeaderTooltip(minBtn, "Collapse / Expand")

    guideBtn = W.IconButton(header, W.EUI_ICONS.guides, "G", 18, 12, function() Card.ToggleGuidePicker() end)
    guideBtn:SetPoint("RIGHT", minBtn, "LEFT", -2, 0)
    attachHeaderTooltip(guideBtn, "Select Guide")

    nextBtn = W.IconButton(header, W.EUI_ICONS.next, ">", 18, 10, function(_, button)
        if button == "RightButton" then
            Killer.SkipCurrentStep()
        else
            Killer.StepDelta(1)
        end
    end)
    nextBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    nextBtn:SetPoint("RIGHT", guideBtn, "LEFT", -2, 0)
    attachHeaderTooltip(nextBtn, "Next Step (Right-click: Skip)")

    prevBtn = W.IconButton(header, W.EUI_ICONS.prev, "<", 18, 10, function() Killer.StepDelta(-1) end)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -1, 0)
    attachHeaderTooltip(prevBtn, "Previous Step")

    stepBadge = W.Text(header, 10, Theme.accent, "RIGHT")
    stepBadge:SetPoint("RIGHT", prevBtn, "LEFT", -5, 0)

    local logoBtn = CreateFrame("Button", nil, header)
    logoBtn:SetSize(18, 18)
    logoBtn:SetPoint("LEFT", 7, 0)
    local logoTex = logoBtn:CreateTexture(nil, "ARTWORK")
    logoTex:SetAllPoints()
    logoTex:SetTexture(W.LOGO_TEXTURE)
    logoBtn:SetScript("OnClick", function() Card.ToggleMinimized() end)
    attachHeaderTooltip(logoBtn, ns.TITLE .. " (Click to collapse)")

    titleText = W.Text(header, 12, Theme.text)
    titleText:SetPoint("LEFT", logoBtn, "RIGHT", 6, 0)
    titleText:SetPoint("RIGHT", stepBadge, "LEFT", -6, 0)
    titleText:SetText(ns.TITLE)

    headerLine = W.Line(frame, Theme.hairline)
    headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)

    body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", BODY_PAD_X, -BODY_PAD_Y)
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BODY_PAD_X, BODY_PAD_Y)

    scrollClip = CreateFrame("Frame", nil, body)
    scrollClip:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    scrollClip:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -8, 0)
    if scrollClip.SetClipsChildren then
        scrollClip:SetClipsChildren(true)
    end

    scrollContent = CreateFrame("Frame", nil, scrollClip)
    scrollContent:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, 0)
    scrollContent:SetPoint("TOPRIGHT", scrollClip, "TOPRIGHT", 0, 0)
    scrollContent:SetHeight(1)

    scrollBar = W.ScrollBar(body, function(off)
        scrollOffset = off
        scrollContent:ClearAllPoints()
        scrollContent:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, scrollOffset)
        scrollContent:SetPoint("TOPRIGHT", scrollClip, "TOPRIGHT", 0, scrollOffset)
    end)
    scrollBar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    scrollBar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        applyScroll(scrollOffset - delta * SCROLL_STEP)
    end)

    upcomingDivider = W.Line(scrollContent, Theme.hairline)
    upcomingDivider:Hide()

    emptyText = W.Text(body, 11, Theme.muted, "CENTER")
    emptyText:SetWordWrap(true)
    emptyText:SetPoint("LEFT", 8, 0)
    emptyText:SetPoint("RIGHT", -8, 0)
    emptyText:SetPoint("CENTER", 0, 0)
    emptyText:Hide()

    Theme.OnChange(function()
        accentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)
        stepBadge:SetTextColor(unpack(Theme.accent))
        renderLayout()
    end)

    Killer.On("steps", function()
        scrollOffset = 0
        Card.Refresh()
    end)
    Killer.On("guides", function()
        scrollOffset = 0
        Card.Refresh()
    end)

    applyChromeLayout()
    applyPosition()
    applyBackgroundAlpha()
    registerWithEllesmere()
    renderLayout()

    if ns.db and not ns.db.enabled then
        frame:Hide()
    end

    return frame
end
