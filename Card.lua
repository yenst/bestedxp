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
local PARTY_BADGE_SIZE = 18
local PARTY_PILL_HEIGHT = 20
local PARTY_TAB_BAR_HEIGHT = 24
local PARTY_SIDE_HEADER_H = HEADER_HEIGHT
local PARTY_SIDE_GAP = 14
local BODY_PAD_X = 8
local BODY_PAD_Y = 6
local SCROLL_STEP = 28

local frame
local header, titleText, stepBadge, prevBtn, nextBtn, guideBtn, importBtn, minBtn, closeOrb
local headerLine, accentBar
local headerHoverToken = 0
local partyTabBar, partyTabLine, partyGuideSubText
local sideFrame, sideHeader, sideAccentBar, sideHeaderLine, sideIconBg, sideIcon, sideInitial, sideTitle, sideDockBtn, sideCloseBtn
local sideBody, sideScrollClip, sideScrollContent, sideScrollBar, sidePreviewText
local body, scrollClip, scrollContent, scrollBar, emptyText
local guidePopup, guideSearch, guideListContent, guideListScroll
local guideRows = {}
local cachedGuides = {}

local stepBannerPool = {}
local elementRowPool = {}
local upcomingRowPool = {}
local partyBadgePool = {}
local partyPillPool = {}
local partyTabPool = {}
local partyStepCardPool = {}
local sideMemberHdrPool = {}
local sideStepCardPool = {}
local orderedSteps = {}
local previewPartyPins = {}
local temporaryPartyPins = {}
local expandedParty = temporaryPartyPins
local pinnedMembersOut = {}
local activePartyTab = nil
local upcomingDivider

local scrollOffset = 0
local contentHeight = 0
local sideScrollOffset = 0
local sideContentHeight = 0
local lastSideCardCount = 0
local euiSideUnlockActive = false
local moveSideUnlockActive = false
local sideUnlockActive = false
local euiUnlockActive = false
local moveUnlockActive = false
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

function Card.DaylightTracker()
    local api = Theme.daylight
    return api and api.GetFrame and api.GetFrame("questtracker")
end

-- Daylight 3.5 has no quest StandIn. Its tracker setting selects a provider
-- at login. Its watchdog requires the tracker root to stay under UIParent
-- and shown. Park its contents (including the header) and the separate
-- secure item holder. A hidden parent preserves the native shown state,
-- alpha, anchors and mouse flags even while Daylight refreshes its rows.
local parkedList, parkedItems, waitingForGuide
local parked, storage = {}, {}

local function park(f, parent)
    local under = storage[parent]
    if not under then
        under = CreateFrame("Frame", nil, parent)
        under:Hide()
        under:SetAllPoints(parent)
        under:SetFrameLevel(parent:GetFrameLevel())
        storage[parent] = under
    end
    parked[f] = parent
    f:SetParent(under)
end

local function parkDaylight(list, combat)
    local items = list and _G.DaylightUIQuestItems
    if list == parkedList and items == parkedItems then return list ~= nil end
    if combat then return false end
    for f, parent in pairs(parked) do
        parked[f] = nil
        if f:GetParent() == storage[parent] then f:SetParent(parent) end
    end
    parkedList, parkedItems = nil, nil
    if not list or not list.GetChildren then return false end
    -- Snapshot before reparenting. Later rows are children of the scroll
    -- view and new secure buttons belong to the same item holder.
    local children = { list:GetChildren() }
    for i = 1, #children do
        local child = children[i]
        if child ~= storage[list] and not (child.IsForbidden and child:IsForbidden()) then
            park(child, list)
        end
    end
    if items and items:GetParent() == UIParent then park(items, UIParent) end
    parkedList, parkedItems = list, items
    return true
end

local function syncQuestTracker(hasGuide)
    local list = Card.DaylightTracker()
    local combat = InCombatLockdown and InCombatLockdown()
    local replace = ns.IsEffectivelyEnabled() and ns.db and ns.db.replaceQuestTracker == true
        and not unlockActive and frame and (frame:IsShown() or waitingForGuide)
    local active = replace and hasGuide
    local parkedNow = parkDaylight(active and list or nil, combat)
    -- In the shared slot a placeholder would cover the quest list. If the
    -- guide first loads during combat, wait until we can take both holders.
    local wait = replace and list and (not hasGuide or (combat and not parkedNow))
    -- Daylight claims the game's managed frame at ADDON_LOADED, before
    -- its own list exists. Do not hide, hook or fade that empty frame.
    local owns = list or (Theme.daylight and _G.DaylightUI and _G.DaylightUI.questsOwnTracker)
    local shouldHide = active and not owns

    trackerSuppressed = shouldHide

    if combat then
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
        return wait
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
    return wait
end

function Card.SyncQuestTracker()
    if frame and (frame:IsShown() or waitingForGuide) then
        Card.Refresh()
    else
        syncQuestTracker(false)
    end
end

function Card.OnCombatEnd()
    if pendingTrackerSync then
        Card.SyncQuestTracker()
    end
end

-- Dimension & position helpers ----------------------------------------------

local function cardWidth()
    return ns.Clamp((ns.db and ns.db.width) or ns.CARD_DEFAULT_WIDTH, ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH)
end

local function cardMaxHeight()
    return ns.Clamp((ns.db and ns.db.maxHeight) or ns.CARD_DEFAULT_MAX_HEIGHT, ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT)
end

local function sidePanelWidth()
    if not ns.db or ns.db.partyMatchWidth ~= false then return cardWidth() end
    return ns.Clamp((ns.db and ns.db.partySideWidth) or ns.PARTY_SIDE_DEFAULT_WIDTH, ns.PARTY_SIDE_MIN_WIDTH, ns.PARTY_SIDE_MAX_WIDTH)
end

local function bgAlpha()
    return ns.Clamp((ns.db and tonumber(ns.db.bgAlpha)) or 0.96, 0, 1)
end

local function bodyFontSize()
    return ns.Clamp(math.floor((ns.db and tonumber(ns.db.fontSize) or ns.FONT_DEFAULT_SIZE) + 0.5), ns.FONT_MIN_SIZE, ns.FONT_MAX_SIZE)
end

local function bannerHeight()
    return math.max(STEP_BANNER_HEIGHT, bodyFontSize() + 7)
end

local function upcomingRowHeight()
    return math.max(UPCOMING_ROW_HEIGHT, bodyFontSize() + 9)
end

local function partyPillHeight()
    return math.max(PARTY_PILL_HEIGHT, bodyFontSize() + 9)
end

local function applyFontSizes()
    local fs = bodyFontSize()
    local bH = bannerHeight()
    local uH = upcomingRowHeight()
    local pH = partyPillHeight()
    if titleText then
        W.SetFont(titleText, math.max(9, fs + 1))
    end
    if stepBadge then
        W.SetFont(stepBadge, math.max(8, fs - 1))
    end
    if emptyText then
        W.SetFont(emptyText, fs)
    end
    for i = 1, #stepBannerPool do
        local b = stepBannerPool[i]
        if b then
            b:SetHeight(bH)
            W.SetFont(b.label, math.max(9, fs - 1))
            W.SetFont(b.tag, math.max(8, fs - 2))
        end
    end
    for i = 1, #elementRowPool do
        local r = elementRowPool[i]
        if r and r.text then
            W.SetFont(r.text, fs)
        end
    end
    for i = 1, #upcomingRowPool do
        local r = upcomingRowPool[i]
        if r then
            r:SetHeight(uH)
            W.SetFont(r.num, math.max(8, fs - 1))
            W.SetFont(r.text, fs)
        end
    end
    for i = 1, #partyPillPool do
        local p = partyPillPool[i]
        if p then
            p:SetHeight(pH)
            W.SetFont(p.name, math.max(9, fs - 1))
            W.SetFont(p.status, math.max(8, fs - 2))
        end
    end
    if partyGuideSubText then
        W.SetFont(partyGuideSubText, math.max(8, fs - 2))
    end
    if sideTitle then
        W.SetFont(sideTitle, math.max(9, fs))
    end
    for i = 1, #partyTabPool do
        local t = partyTabPool[i]
        if t and t.label then
            W.SetFont(t.label, math.max(9, fs - 1))
        end
    end
    local function resizePartyCards(pool)
        for i = 1, #pool do
            local sc = pool[i]
            sc.hdrBg:SetHeight(bH)
            W.SetFont(sc.title, math.max(9, fs - 1))
            W.SetFont(sc.tag, math.max(8, fs - 2))
            for j = 1, #sc.rows do W.SetFont(sc.rows[j], fs) end
        end
    end
    resizePartyCards(partyStepCardPool)
    resizePartyCards(sideStepCardPool)
    for i = 1, #sideMemberHdrPool do
        local mh = sideMemberHdrPool[i]
        if mh and mh.label then
            W.SetFont(mh.label, math.max(9, fs - 1))
        end
    end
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
    for i = 1, #partyPillPool do
        local p = partyPillPool[i]
        if p and p.bg then
            p.bg:SetColorTexture(1, 1, 1, 0.03 * a)
        end
    end
    if sideFrame then
        local sbg = sideFrame.bgFrame
        if sbg then
            if sbg.bg and sbg.bg.SetColorTexture then
                sbg.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], a)
            elseif sbg.SetAlpha then
                sbg:SetAlpha(a)
            end
            if sbg.border and sbg.border.SetColor then
                sbg.border:SetColor(Theme.border[1], Theme.border[2], Theme.border[3], a > 0.02 and a or 0)
            end
        end
        if sideHeader and sideHeader.bg then
            sideHeader.bg:SetColorTexture(HEADER_SOLID_BG[1], HEADER_SOLID_BG[2], HEADER_SOLID_BG[3], HEADER_SOLID_BG[4])
        end
        if sideHeaderLine then
            sideHeaderLine:SetColorTexture(Theme.hairline[1], Theme.hairline[2], Theme.hairline[3], Theme.hairline[4] or 0.08)
        end
    end
    for i = 1, #sideStepCardPool do
        local sc = sideStepCardPool[i]
        if sc then
            if sc.bg then
                sc.bg:SetColorTexture(Theme.inset[1], Theme.inset[2], Theme.inset[3], 0.72 * a)
            end
            if sc.hdrBg then
                sc.hdrBg:SetColorTexture(1, 1, 1, 0.035 * a)
            end
        end
    end
    if partyTabBar and partyTabBar.bg then
        partyTabBar.bg:SetColorTexture(HEADER_SOLID_BG[1], HEADER_SOLID_BG[2], HEADER_SOLID_BG[3], 0.92)
    end
    if partyTabLine then
        partyTabLine:SetColorTexture(Theme.hairline[1], Theme.hairline[2], Theme.hairline[3], Theme.hairline[4] or 0.08)
    end
    for i = 1, #partyStepCardPool do
        local sc = partyStepCardPool[i]
        if sc then
            if sc.bg then
                sc.bg:SetColorTexture(Theme.inset[1], Theme.inset[2], Theme.inset[3], 0.72 * a)
            end
            if sc.hdrBg then
                sc.hdrBg:SetColorTexture(1, 1, 1, 0.035 * a)
            end
        end
    end
end

local lastExpandUpwards = nil
local lastTabBarShown = nil

local function isExpandUpwards()
    return ns.db and ns.db.expandUpwards == true
end

local function normalizeAnchor(point, relPoint, x, y, height)
    if isExpandUpwards() then
        return ns.NormalizeBottomAnchor(point, relPoint, x, y, height)
    end
    return ns.NormalizeTopAnchor(point, relPoint, x, y, height)
end

local function positionCloseOrb(up)
    if not (closeOrb and header) then
        return
    end
    closeOrb:ClearAllPoints()
    if up then
        closeOrb:SetPoint("CENTER", header, "BOTTOMRIGHT", 2, -2)
    else
        closeOrb:SetPoint("CENTER", header, "TOPRIGHT", 2, 2)
    end
end

local function isMouseOverHeaderArea()
    if header and header.IsMouseOver and header:IsMouseOver() then
        return true
    end
    if closeOrb and closeOrb:IsShown() and closeOrb.IsMouseOver and closeOrb:IsMouseOver() then
        return true
    end
    return false
end

local function hideCloseOrbImmediately()
    headerHoverToken = headerHoverToken + 1
    if closeOrb then
        closeOrb:Hide()
    end
end

local function showCloseOrb()
    if not closeOrb or unlockActive or resizing then
        return
    end
    headerHoverToken = headerHoverToken + 1
    closeOrb:Show()
end

local function scheduleHideCloseOrb()
    if not closeOrb or not closeOrb:IsShown() then
        return
    end
    headerHoverToken = headerHoverToken + 1
    local token = headerHoverToken
    if C_Timer and C_Timer.After then
        C_Timer.After(0.08, function()
            if token ~= headerHoverToken then
                return
            end
            if closeOrb and not isMouseOverHeaderArea() then
                closeOrb:Hide()
            end
        end)
    elseif not isMouseOverHeaderArea() then
        closeOrb:Hide()
    end
end

local function applyChromeLayout(showTabBar)
    if not (frame and header and headerLine and body) then
        return
    end
    local up = isExpandUpwards()
    local tabs = showTabBar == true
    if lastExpandUpwards == up and lastTabBarShown == tabs then
        return
    end
    lastExpandUpwards = up
    lastTabBarShown = tabs
    header:ClearAllPoints()
    headerLine:ClearAllPoints()
    if partyTabBar then partyTabBar:ClearAllPoints() end
    if partyTabLine then partyTabLine:ClearAllPoints() end
    body:ClearAllPoints()

    if up then
        header:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        header:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        headerLine:SetPoint("BOTTOMLEFT", header, "TOPLEFT", 0, 0)
        headerLine:SetPoint("BOTTOMRIGHT", header, "TOPRIGHT", 0, 0)
        if tabs and partyTabBar and partyTabLine then
            partyTabBar:SetPoint("BOTTOMLEFT", headerLine, "TOPLEFT", 0, 0)
            partyTabBar:SetPoint("BOTTOMRIGHT", headerLine, "TOPRIGHT", 0, 0)
            partyTabLine:SetPoint("BOTTOMLEFT", partyTabBar, "TOPLEFT", 0, 0)
            partyTabLine:SetPoint("BOTTOMRIGHT", partyTabBar, "TOPRIGHT", 0, 0)
            partyTabBar:Show()
            partyTabLine:Show()
            body:SetPoint("TOPLEFT", frame, "TOPLEFT", BODY_PAD_X, -BODY_PAD_Y)
            body:SetPoint("BOTTOMRIGHT", partyTabLine, "TOPRIGHT", -BODY_PAD_X, BODY_PAD_Y)
        else
            if partyTabBar then partyTabBar:Hide() end
            if partyTabLine then partyTabLine:Hide() end
            body:SetPoint("TOPLEFT", frame, "TOPLEFT", BODY_PAD_X, -BODY_PAD_Y)
            body:SetPoint("BOTTOMRIGHT", header, "TOPRIGHT", -BODY_PAD_X, BODY_PAD_Y)
        end
    else
        header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
        headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
        if tabs and partyTabBar and partyTabLine then
            partyTabBar:SetPoint("TOPLEFT", headerLine, "BOTTOMLEFT", 0, 0)
            partyTabBar:SetPoint("TOPRIGHT", headerLine, "BOTTOMRIGHT", 0, 0)
            partyTabLine:SetPoint("TOPLEFT", partyTabBar, "BOTTOMLEFT", 0, 0)
            partyTabLine:SetPoint("TOPRIGHT", partyTabBar, "BOTTOMRIGHT", 0, 0)
            partyTabBar:Show()
            partyTabLine:Show()
            body:SetPoint("TOPLEFT", partyTabLine, "BOTTOMLEFT", BODY_PAD_X, -BODY_PAD_Y)
            body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BODY_PAD_X, BODY_PAD_Y)
        else
            if partyTabBar then partyTabBar:Hide() end
            if partyTabLine then partyTabLine:Hide() end
            body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", BODY_PAD_X, -BODY_PAD_Y)
            body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -BODY_PAD_X, BODY_PAD_Y)
        end
    end
    positionCloseOrb(up)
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
    local fs = bodyFontSize()
    b:SetHeight(bannerHeight())
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0.035 * bgAlpha())

    b.pill = b:CreateTexture(nil, "ARTWORK")
    b.pill:SetPoint("TOPLEFT", 0, 0)
    b.pill:SetPoint("BOTTOMLEFT", 0, 0)
    b.pill:SetWidth(2)

    b.label = W.Text(b, math.max(9, fs - 1), Theme.muted)
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -40, 0)

    b.tag = W.Text(b, math.max(8, fs - 2), Theme.sticky, "RIGHT")
    b.tag:SetPoint("RIGHT", -6, 0)

    b.dismiss = W.IconButton(b, "close", 14, 9, function(self)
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

    row.text = W.Text(row, bodyFontSize(), Theme.text)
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
    local fs = bodyFontSize()
    row:SetHeight(upcomingRowHeight())

    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints()
    row.hover:SetColorTexture(unpack(Theme.rowHover))
    row.hover:Hide()

    row.num = W.Text(row, math.max(8, fs - 1), Theme.dim, "RIGHT")
    row.num:SetWidth(24)
    row.num:SetPoint("LEFT", 2, 0)

    row.text = W.Text(row, fs, Theme.muted)
    row.text:SetPoint("LEFT", row.num, "RIGHT", 6, 0)
    row.text:SetPoint("RIGHT", -4, 0)

    row:SetScript("OnEnter", onUpcomingEnter)
    row:SetScript("OnLeave", onUpcomingLeave)
    row:SetScript("OnClick", onUpcomingClick)

    upcomingRowPool[idx] = row
    return row
end

-- Party member portrait badges, off-card pills, and inline detail boxes -----

local renderLayout -- forward declaration for click handlers

local function showPartyTooltip(owner, member, replaceNpc)
    if not (member and GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden())) then
        return
    end
    local r, g, b = W.ClassColor(member.class)
    local side = ns.NormalizePartyPortraitSide(ns.db and ns.db.partyPortraitSide)
    GameTooltip:SetOwner(owner, side == "right" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    local title = member.shortName or member.name or "Party"
    local dispStep = member.resolvedStep or member.primaryStep
    if dispStep then
        title = title .. "  ·  Step " .. tostring(dispStep)
    end
    GameTooltip:AddLine(title, r, g, b)
    if type(member.guideName) == "string" and member.guideName ~= "" then
        GameTooltip:AddLine(member.guideName, 0.65, 0.65, 0.72)
    end
    local body = ns.FormatPartyStepText(member.steps, replaceNpc, member.guideName, Killer.GetState())
    if body ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(body, 0.95, 0.95, 0.95, true)
    end
    local pinned = member.shortName and expandedParty[member.shortName] == true
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(pinned and "Click to unpin from side" or "Click to pin to side", 0.55, 0.55, 0.6)
    GameTooltip:Show()
end

local function hidePartyTooltip(owner)
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        if GameTooltip:GetOwner() == owner then
            GameTooltip:Hide()
        end
    end
end

local function togglePartyMember(member)
    if not (member and member.shortName) then
        return
    end
    if expandedParty[member.shortName] then
        expandedParty[member.shortName] = nil
    else
        expandedParty[member.shortName] = true
    end
    if renderLayout then
        renderLayout()
    end
end

local function acquirePartyBadge(idx)
    local b = partyBadgePool[idx]
    if b then
        b:Show()
        return b
    end
    -- Parent to `body` (unclipped, auto-hides when minimized) so badges can
    -- straddle the outer left/right border of `frame` cleanly.
    b = CreateFrame("Button", nil, body)
    b:SetSize(PARTY_BADGE_SIZE, PARTY_BADGE_SIZE)
    b:RegisterForClicks("LeftButtonUp")

    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)

    b.initial = W.Text(b, 9, Theme.text, "CENTER")
    b.initial:SetPoint("CENTER", 0, 0)
    b.initial:Hide()

    b.hover = b:CreateTexture(nil, "OVERLAY")
    b.hover:SetAllPoints()
    b.hover:SetColorTexture(1, 1, 1, 0.18)
    b.hover:Hide()

    b.border = W.Border(b, Theme.accent, "OVERLAY", 2)

    b:SetScript("OnEnter", function(self)
        self.hover:Show()
        showPartyTooltip(self, self.member, self.replaceNpc)
    end)
    b:SetScript("OnLeave", function(self)
        self.hover:Hide()
        hidePartyTooltip(self)
    end)
    b:SetScript("OnClick", function(self)
        togglePartyMember(self.member)
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self then
            showPartyTooltip(self, self.member, self.replaceNpc)
        end
    end)

    partyBadgePool[idx] = b
    return b
end

local function acquirePartyPill(idx)
    local p = partyPillPool[idx]
    if p then
        p:Show()
        return p
    end
    p = CreateFrame("Button", nil, scrollContent)
    local fs = bodyFontSize()
    p:SetHeight(partyPillHeight())
    p:RegisterForClicks("LeftButtonUp")

    p.bg = p:CreateTexture(nil, "BACKGROUND")
    p.bg:SetAllPoints()
    p.bg:SetColorTexture(1, 1, 1, 0.03 * bgAlpha())

    p.hover = p:CreateTexture(nil, "BACKGROUND", nil, 1)
    p.hover:SetAllPoints()
    p.hover:SetColorTexture(unpack(Theme.rowHover))
    p.hover:Hide()

    p.bar = p:CreateTexture(nil, "ARTWORK")
    p.bar:SetPoint("TOPLEFT", 0, 0)
    p.bar:SetPoint("BOTTOMLEFT", 0, 0)
    p.bar:SetWidth(2)

    p.iconBg = CreateFrame("Frame", nil, p)
    p.iconBg:SetSize(14, 14)
    p.iconBg:SetPoint("LEFT", 6, 0)
    p.icon = p.iconBg:CreateTexture(nil, "ARTWORK")
    p.icon:SetAllPoints()
    p.initial = W.Text(p.iconBg, 8, Theme.text, "CENTER")
    p.initial:SetPoint("CENTER", 0, 0)
    p.initial:Hide()

    p.pin = W.Text(p, 10, Theme.dim, "RIGHT")
    p.pin:SetWidth(12)
    p.pin:SetPoint("RIGHT", -6, 0)

    p.status = W.Text(p, math.max(8, fs - 2), Theme.muted, "RIGHT")
    p.status:SetPoint("RIGHT", p.pin, "LEFT", -4, 0)

    p.name = W.Text(p, math.max(9, fs - 1), Theme.text)
    p.name:SetPoint("LEFT", 7, 0)
    p.name:SetPoint("RIGHT", p.status, "LEFT", -6, 0)

    p:SetScript("OnEnter", function(self)
        self.hover:Show()
        showPartyTooltip(self, self.member, self.replaceNpc)
    end)
    p:SetScript("OnLeave", function(self)
        self.hover:Hide()
        hidePartyTooltip(self)
    end)
    p:SetScript("OnClick", function(self)
        togglePartyMember(self.member)
        if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self then
            showPartyTooltip(self, self.member, self.replaceNpc)
        end
    end)

    partyPillPool[idx] = p
    return p
end

local function popOutPartyTab(shortName, startDragging)
    if type(shortName) ~= "string" or shortName == "" then
        return
    end
    expandedParty[shortName] = true
    if activePartyTab == shortName then
        activePartyTab = nil
    end
    if renderLayout then
        renderLayout()
    end
    if startDragging and sideFrame and sideFrame:IsShown() and not (ns.db and ns.db.locked) then
        sideFrame:StartMoving()
    end
end

local function acquirePartyTab(idx)
    local t = partyTabPool[idx]
    if t then
        t:Show()
        return t
    end
    t = CreateFrame("Button", nil, partyTabBar)
    t:SetHeight(PARTY_TAB_BAR_HEIGHT - 1)
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    t:RegisterForDrag("LeftButton")

    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    t.bg:SetColorTexture(1, 1, 1, 0)

    t.hover = t:CreateTexture(nil, "BACKGROUND", nil, 1)
    t.hover:SetAllPoints()
    t.hover:SetColorTexture(unpack(Theme.hoverWash))
    t.hover:Hide()

    t.underline = t:CreateTexture(nil, "OVERLAY")
    t.underline:SetHeight(2)
    t.underline:SetPoint("BOTTOMLEFT", 2, 0)
    t.underline:SetPoint("BOTTOMRIGHT", -2, 0)
    t.underline:Hide()

    t.iconBg = CreateFrame("Frame", nil, t)
    t.iconBg:SetSize(13, 13)
    t.iconBg:SetPoint("LEFT", 5, 0)
    t.icon = t.iconBg:CreateTexture(nil, "ARTWORK")
    t.icon:SetAllPoints()
    t.initial = W.Text(t.iconBg, 8, Theme.text, "CENTER")
    t.initial:SetPoint("CENTER", 0, 0)
    t.initial:Hide()

    t.label = W.Text(t, math.max(9, bodyFontSize() - 1), Theme.muted)
    t.label:SetPoint("LEFT", t.iconBg, "RIGHT", 4, 0)

    t:SetScript("OnEnter", function(self)
        self.hover:Show()
        if self.tabKey and GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local pinned = expandedParty[self.tabKey] == true
            GameTooltip:SetText(pinned and "Click to view · Right-click to unpin side card" or "Click to view · Drag or Right-click to pop out to side", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    t:SetScript("OnLeave", function(self)
        self.hover:Hide()
        hidePartyTooltip(self)
    end)
    t:SetScript("OnClick", function(self, button)
        local target = self.tabKey
        if button == "RightButton" and target then
            if expandedParty[target] then
                expandedParty[target] = nil
            else
                expandedParty[target] = true
                if activePartyTab == target then
                    activePartyTab = nil
                end
            end
            renderLayout()
            return
        end
        if activePartyTab ~= target then
            activePartyTab = target
            scrollOffset = 0
            renderLayout()
        end
    end)
    t:SetScript("OnDragStart", function(self)
        if self.tabKey then
            self._poppedDrag = true
            popOutPartyTab(self.tabKey, true)
        end
    end)
    t:SetScript("OnDragStop", function(self)
        if self._poppedDrag and sideFrame then
            self._poppedDrag = nil
            sideFrame:StopMovingOrSizing()
            if sideFrame.GetPoint then
                local p, _, rp, x, y = sideFrame:GetPoint(1)
                if p and ns.db then
                    local np, nrp, nx, ny = ns.NormalizeTopAnchor(p, rp, x, y, sideFrame:GetHeight())
                    ns.db.partySidePos = { point = np, relPoint = nrp, x = nx, y = ny }
                end
            end
            ns.Mover.SyncDaylight("BestedXP_PartySide")
            renderLayout()
        end
    end)

    partyTabPool[idx] = t
    return t
end

local function acquirePartyStepCard(pool, parent, idx)
    local sc = pool[idx]
    if sc then
        sc:Show()
        return sc
    end
    sc = CreateFrame("Frame", nil, parent)
    local fs = bodyFontSize()
    local bH = bannerHeight()

    sc.bg = sc:CreateTexture(nil, "BACKGROUND")
    sc.bg:SetAllPoints()
    sc.bg:SetColorTexture(Theme.inset[1], Theme.inset[2], Theme.inset[3], 0.72 * bgAlpha())

    sc.hdrBg = sc:CreateTexture(nil, "BACKGROUND", nil, 1)
    sc.hdrBg:SetPoint("TOPLEFT", 0, 0)
    sc.hdrBg:SetPoint("TOPRIGHT", 0, 0)
    sc.hdrBg:SetHeight(bH)
    sc.hdrBg:SetColorTexture(1, 1, 1, 0.035 * bgAlpha())

    sc.pill = sc:CreateTexture(nil, "ARTWORK")
    sc.pill:SetPoint("TOPLEFT", 0, 0)
    sc.pill:SetPoint("BOTTOMLEFT", 0, 0)
    sc.pill:SetWidth(2)

    sc.title = W.Text(sc, math.max(9, fs - 1), Theme.text)
    sc.title:SetPoint("TOPLEFT", 7, -3)
    sc.title:SetPoint("TOPRIGHT", -44, -3)

    sc.tag = W.Text(sc, math.max(8, fs - 2), Theme.sticky, "RIGHT")
    sc.tag:SetPoint("TOPRIGHT", -6, -4)

    sc.rows = {}
    pool[idx] = sc
    return sc
end

-- Keep the same text column, including the checkbox gutter, in every view.
local function layoutElementText(text, textOnly, innerW, y)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", textOnly and 6 or 22, -y - 2)
    text:SetPoint("TOPRIGHT", -4, -y - 2)
    text:SetWidth(textOnly and (innerW - 10) or math.max(80, innerW - 28))
end

local function renderPartyRows(sc, st, member, state, innerW, bH)
    local rows = ns.SharedPartyRows(st, member.guideName, state)
    local count = rows and #rows or 1
    local y = bH + 2
    for i = 1, count do
        local text = sc.rows[i]
        if not text then
            text = W.Text(sc, bodyFontSize(), Theme.text)
            text:SetWordWrap(true)
            text:SetJustifyV("TOP")
            sc.rows[i] = text
        end
        local row = rows and rows[i]
        local formatted = row and row.text or ns.FormatMultilineRXPText(st.text, state and state.replaceNpcIds)
        layoutElementText(text, not row or row.textOnly, innerW, y)
        text:SetText(formatted ~= "" and formatted or " ")
        text:Show()
        y = y + math.max(ELEMENT_MIN_HEIGHT, math.ceil(text:GetStringHeight() or 12) + ELEMENT_PAD_Y) + 1
    end
    for i = count + 1, #sc.rows do sc.rows[i]:Hide() end
    return y + 4
end

-- Scroll handling -----------------------------------------------------------

local lastPartyBadgeCount = 0
local lastPartyPillCount = 0
local lastPartyDetailCount = 0
local lastPartyTabCount = 0
local lastPartyStepCardCount = 0

local function updatePartyBadgePositions()
    if lastPartyBadgeCount <= 0 or not (body and scrollClip) then
        return
    end
    local side = ns.NormalizePartyPortraitSide(ns.db and ns.db.partyPortraitSide)
    local extraChromeH = lastTabBarShown and (PARTY_TAB_BAR_HEIGHT + 1) or 0
    local estViewH = math.max(0, (frame and frame:GetHeight() or 0) - HEADER_HEIGHT - extraChromeH - (BODY_PAD_Y * 2))
    local viewH = math.max(scrollClip:GetHeight() or 0, estViewH)
    if viewH <= 1 then
        viewH = math.max(1, contentHeight)
    end
    local step = PARTY_BADGE_SIZE + 2
    for i = 1, lastPartyBadgeCount do
        local b = partyBadgePool[i]
        if b and b.contentY then
            local visY = b.contentY - scrollOffset
            if visY >= -4 and visY <= (viewH + 4) then
                local slot = b.borderSlot or 0
                b:ClearAllPoints()
                if side == "right" then
                    b:SetPoint("CENTER", body, "TOPRIGHT", BODY_PAD_X + slot * step, -visY)
                else
                    b:SetPoint("CENTER", body, "TOPLEFT", -BODY_PAD_X - slot * step, -visY)
                end
                b:Show()
            else
                b:Hide()
            end
        end
    end
end

local function applyScroll(offset)
    local viewH = scrollClip and scrollClip:GetHeight() or 1
    local clamped = scrollBar:SetRange(viewH, contentHeight, offset)
    scrollOffset = clamped
    scrollContent:ClearAllPoints()
    scrollContent:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, scrollOffset)
    scrollContent:SetPoint("TOPRIGHT", scrollClip, "TOPRIGHT", 0, scrollOffset)
    updatePartyBadgePositions()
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
    searchWrap:SetPoint("TOPRIGHT", guidePopup.header, "BOTTOMRIGHT", -76, -8)

    local importGuideBtn = W.Button(guidePopup, "Import", 62, 24, function()
        guidePopup:Hide()
        if ns.Importer then
            ns.Importer.Open()
        end
    end)
    importGuideBtn:SetPoint("LEFT", searchWrap, "RIGHT", 6, 0)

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

local function hidePoolsFrom(bannerIdx, elemIdx, upIdx, badgeIdx, pillIdx, detailIdx, tabIdx, pCardIdx)
    for i = bannerIdx + 1, #stepBannerPool do
        stepBannerPool[i]:Hide()
    end
    for i = elemIdx + 1, #elementRowPool do
        elementRowPool[i]:Hide()
    end
    for i = upIdx + 1, #upcomingRowPool do
        upcomingRowPool[i]:Hide()
    end
    badgeIdx = badgeIdx or 0
    pillIdx = pillIdx or 0
    detailIdx = detailIdx or 0
    tabIdx = tabIdx or 0
    pCardIdx = pCardIdx or 0
    for i = badgeIdx + 1, #partyBadgePool do
        partyBadgePool[i]:Hide()
    end
    for i = pillIdx + 1, #partyPillPool do
        partyPillPool[i]:Hide()
    end
    for i = tabIdx + 1, #partyTabPool do
        partyTabPool[i]:Hide()
    end
    for i = pCardIdx + 1, #partyStepCardPool do
        partyStepCardPool[i]:Hide()
    end
    lastPartyBadgeCount = badgeIdx
    lastPartyPillCount = pillIdx
    lastPartyDetailCount = detailIdx
    lastPartyTabCount = tabIdx
    lastPartyStepCardCount = pCardIdx
end

-- Side-pinned party companion panel (docked beside Step Card or dragged free)

local function applySideScroll(offset)
    if not (sideScrollClip and sideScrollBar and sideScrollContent) then
        return
    end
    local viewH = sideScrollClip:GetHeight() or 1
    local clamped = sideScrollBar:SetRange(viewH, sideContentHeight, offset)
    sideScrollOffset = clamped
    sideScrollContent:ClearAllPoints()
    sideScrollContent:SetPoint("TOPLEFT", sideScrollClip, "TOPLEFT", 0, sideScrollOffset)
    sideScrollContent:SetPoint("TOPRIGHT", sideScrollClip, "TOPRIGHT", 0, sideScrollOffset)
end

local function positionSidePanel(redock)
    if not (sideFrame and frame) then
        return
    end
    if not redock and ns.Mover.InDaylight("BestedXP_PartySide") then
        local _, parent = sideFrame:GetPoint(1)
        if parent == UIParent then
            if sideDockBtn then sideDockBtn:Show() end
            return
        end
    end
    sideFrame:ClearAllPoints()
    local pos = ns.db and ns.db.partySidePos
    if pos and pos.point then
        sideFrame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
        if sideDockBtn then sideDockBtn:Show() end
        return
    end
    if sideDockBtn then sideDockBtn:Hide() end
    local side = ns.NormalizePartyPortraitSide(ns.db and ns.db.partyPortraitSide)
    local up = isExpandUpwards()
    if side == "right" then
        if up then
            sideFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", PARTY_SIDE_GAP, 0)
        else
            sideFrame:SetPoint("TOPLEFT", frame, "TOPRIGHT", PARTY_SIDE_GAP, 0)
        end
    else
        if up then
            sideFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -PARTY_SIDE_GAP, 0)
        else
            sideFrame:SetPoint("TOPRIGHT", frame, "TOPLEFT", -PARTY_SIDE_GAP, 0)
        end
    end
end

local function ensureSidePanel()
    if sideFrame then
        return sideFrame
    end
    sideFrame = W.Panel(UIParent, Theme.bg, Theme.border)
    sideFrame:SetFrameStrata(W.HUD_STRATA)
    sideFrame:SetClampedToScreen(true)
    sideFrame:SetMovable(true)
    sideFrame:EnableMouse(true)
    sideFrame:SetSize(sidePanelWidth(), 140)
    sideFrame:Hide()

    sideHeader = CreateFrame("Frame", nil, sideFrame)
    sideHeader:SetHeight(PARTY_SIDE_HEADER_H)
    sideHeader:SetPoint("TOPLEFT", 1, -1)
    sideHeader:SetPoint("TOPRIGHT", -1, -1)
    sideHeader.bg = sideHeader:CreateTexture(nil, "BACKGROUND")
    sideHeader.bg:SetAllPoints()
    sideHeader.bg:SetColorTexture(unpack(HEADER_SOLID_BG))
    sideHeader:EnableMouse(true)
    sideHeader:RegisterForDrag("LeftButton")

    sideAccentBar = sideHeader:CreateTexture(nil, "OVERLAY")
    sideAccentBar:SetHeight(2)
    sideAccentBar:SetPoint("TOPLEFT", sideHeader, "TOPLEFT", 0, 0)
    sideAccentBar:SetPoint("TOPRIGHT", sideHeader, "TOPRIGHT", 0, 0)
    sideAccentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)

    sideHeader:SetScript("OnDragStart", function()
        if ns.db and ns.db.locked then return end
        sideFrame:StartMoving()
    end)
    sideHeader:SetScript("OnDragStop", function()
        sideFrame:StopMovingOrSizing()
        if sideFrame.GetPoint and ns.db then
            local p, _, rp, x, y = sideFrame:GetPoint(1)
            if p then
                local np, nrp, nx, ny = ns.NormalizeTopAnchor(p, rp, x, y, sideFrame:GetHeight())
                ns.db.partySidePos = { point = np, relPoint = nrp, x = nx, y = ny }
            end
        end
        positionSidePanel()
        ns.Mover.SyncDaylight("BestedXP_PartySide")
    end)

    sideCloseBtn = W.IconButton(sideHeader, "close", 16, 9, function()
        -- Closing this panel should leave absent teammates' pins alone.
        for i = 1, #pinnedMembersOut do
            expandedParty[pinnedMembersOut[i].shortName] = nil
        end
        renderLayout()
    end)
    sideCloseBtn:SetPoint("RIGHT", -4, 0)

    sideDockBtn = W.IconButton(sideHeader, "prev", 16, 9, function()
        Card.RedockSidePanel()
    end)
    sideDockBtn:SetPoint("RIGHT", sideCloseBtn, "LEFT", -2, 0)
    sideDockBtn:HookScript("OnEnter", function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Dock next to Step Card", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    sideDockBtn:HookScript("OnLeave", function(self) hidePartyTooltip(self) end)
    sideDockBtn:Hide()

    sideIconBg = CreateFrame("Frame", nil, sideHeader)
    sideIconBg:SetSize(14, 14)
    sideIconBg:SetPoint("LEFT", 6, 0)
    sideIcon = sideIconBg:CreateTexture(nil, "ARTWORK")
    sideIcon:SetAllPoints()
    sideInitial = W.Text(sideIconBg, 8, Theme.text, "CENTER")
    sideInitial:SetPoint("CENTER", 0, 0)
    sideInitial:Hide()

    sideTitle = W.Text(sideHeader, math.max(9, bodyFontSize()), Theme.text)
    sideTitle:SetPoint("LEFT", sideIconBg, "RIGHT", 5, 0)
    sideTitle:SetPoint("RIGHT", sideDockBtn, "LEFT", -4, 0)

    sideHeaderLine = W.Line(sideFrame, Theme.hairline)
    sideHeaderLine:SetPoint("TOPLEFT", sideHeader, "BOTTOMLEFT", 0, 0)
    sideHeaderLine:SetPoint("TOPRIGHT", sideHeader, "BOTTOMRIGHT", 0, 0)

    sideBody = CreateFrame("Frame", nil, sideFrame)
    sideBody:SetPoint("TOPLEFT", sideHeader, "BOTTOMLEFT", BODY_PAD_X, -BODY_PAD_Y)
    sideBody:SetPoint("BOTTOMRIGHT", sideFrame, "BOTTOMRIGHT", -BODY_PAD_X, BODY_PAD_Y)

    sideScrollClip = CreateFrame("Frame", nil, sideBody)
    sideScrollClip:SetPoint("TOPLEFT", sideBody, "TOPLEFT", 0, 0)
    sideScrollClip:SetPoint("BOTTOMRIGHT", sideBody, "BOTTOMRIGHT", -8, 0)
    if sideScrollClip.SetClipsChildren then
        sideScrollClip:SetClipsChildren(true)
    end

    sideScrollContent = CreateFrame("Frame", nil, sideScrollClip)
    sideScrollContent:SetPoint("TOPLEFT", sideScrollClip, "TOPLEFT", 0, 0)
    sideScrollContent:SetPoint("TOPRIGHT", sideScrollClip, "TOPRIGHT", 0, 0)
    sideScrollContent:SetHeight(1)

    sideScrollBar = W.ScrollBar(sideBody, function(off)
        sideScrollOffset = off
        sideScrollContent:ClearAllPoints()
        sideScrollContent:SetPoint("TOPLEFT", sideScrollClip, "TOPLEFT", 0, sideScrollOffset)
        sideScrollContent:SetPoint("TOPRIGHT", sideScrollClip, "TOPRIGHT", 0, sideScrollOffset)
    end)
    sideScrollBar:SetPoint("TOPRIGHT", sideBody, "TOPRIGHT", 0, 0)
    sideScrollBar:SetPoint("BOTTOMRIGHT", sideBody, "BOTTOMRIGHT", 0, 0)

    sideBody:EnableMouseWheel(true)
    sideBody:SetScript("OnMouseWheel", function(_, delta)
        applySideScroll(sideScrollOffset - delta * SCROLL_STEP)
    end)

    sidePreviewText = W.Text(sideBody, 10, Theme.muted, "CENTER")
    sidePreviewText:SetWordWrap(true)
    sidePreviewText:SetPoint("LEFT", 8, 0)
    sidePreviewText:SetPoint("RIGHT", -8, 0)
    sidePreviewText:SetPoint("CENTER", 0, 0)
    sidePreviewText:SetText("Party Pop-Out\nPinned teammates appear here.\nReset position to dock beside Step Card.")
    sidePreviewText:Hide()

    applyBackgroundAlpha()
    return sideFrame
end

local function acquireSideMemberHdr(idx)
    local h = sideMemberHdrPool[idx]
    if h then
        h:Show()
        return h
    end
    h = CreateFrame("Frame", nil, sideScrollContent)
    h:SetHeight(18)

    h.iconBg = CreateFrame("Frame", nil, h)
    h.iconBg:SetSize(13, 13)
    h.iconBg:SetPoint("LEFT", 2, 0)
    h.icon = h.iconBg:CreateTexture(nil, "ARTWORK")
    h.icon:SetAllPoints()
    h.initial = W.Text(h.iconBg, 8, Theme.text, "CENTER")
    h.initial:SetPoint("CENTER", 0, 0)
    h.initial:Hide()

    h.close = W.IconButton(h, "close", 14, 8, function(self)
        local parent = self:GetParent()
        if parent and parent.shortName then
            expandedParty[parent.shortName] = nil
            renderLayout()
        end
    end)
    h.close:SetPoint("RIGHT", -2, 0)

    h.label = W.Text(h, math.max(9, bodyFontSize() - 1), Theme.text)
    h.label:SetPoint("LEFT", h.iconBg, "RIGHT", 5, 0)
    h.label:SetPoint("RIGHT", h.close, "LEFT", -4, 0)

    sideMemberHdrPool[idx] = h
    return h
end

local function hideSidePanel()
    lastSideCardCount = 0
    if sideFrame and not sideUnlockActive then
        sideFrame:Hide()
    end
end

local function renderSidePanel(partyList, partyCount, state, maxH)
    local replaceNpc = state and state.replaceNpcIds
    local pinnedCount = 0
    for i = 1, partyCount do
        local m = partyList[i]
        if m and m.shortName and expandedParty[m.shortName] then
            pinnedCount = pinnedCount + 1
            pinnedMembersOut[pinnedCount] = m
        end
    end
    for i = pinnedCount + 1, #pinnedMembersOut do
        pinnedMembersOut[i] = nil
    end

    local previewOnly = (pinnedCount == 0 and sideUnlockActive)
    if (pinnedCount == 0 and not previewOnly)
        or (not previewOnly and ((frame and not frame:IsShown()) or not ns.IsEffectivelyEnabled()))
    then
        hideSidePanel()
        return
    end

    ensureSidePanel()
    local sw = sidePanelWidth()
    sideFrame:SetWidth(sw)
    sideAccentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)

    if previewOnly then
        sideIconBg:Hide()
        sideTitle:ClearAllPoints()
        sideTitle:SetPoint("LEFT", 8, 0)
        sideTitle:SetPoint("RIGHT", sideDockBtn, "LEFT", -4, 0)
        sideTitle:SetText("Party Pop-Out")
        sideTitle:SetTextColor(unpack(Theme.text))
        for i = 1, #sideMemberHdrPool do sideMemberHdrPool[i]:Hide() end
        for i = 1, #sideStepCardPool do sideStepCardPool[i]:Hide() end
        lastSideCardCount = 0
        if sidePreviewText then sidePreviewText:Show() end
        sideContentHeight = 64
        sideFrame:SetHeight(110)
        positionSidePanel()
        sideFrame:Show()
        applySideScroll(0)
        return
    end

    if sidePreviewText then sidePreviewText:Hide() end

    if pinnedCount == 1 then
        local m = pinnedMembersOut[1]
        sideIconBg:Show()
        local r, g, b = W.ApplyUnitPortrait(sideIcon, sideInitial, m)
        local dispStep = m.resolvedStep or m.primaryStep
        local hdr = m.shortName or m.name or "Party"
        if dispStep then
            hdr = hdr .. " · Step " .. tostring(dispStep)
        end
        sideTitle:ClearAllPoints()
        sideTitle:SetPoint("LEFT", sideIconBg, "RIGHT", 5, 0)
        sideTitle:SetPoint("RIGHT", sideDockBtn, "LEFT", -4, 0)
        sideTitle:SetText(hdr)
        sideTitle:SetTextColor(r, g, b, 1)
    else
        sideIconBg:Hide()
        sideTitle:ClearAllPoints()
        sideTitle:SetPoint("LEFT", 8, 0)
        sideTitle:SetPoint("RIGHT", sideDockBtn, "LEFT", -4, 0)
        sideTitle:SetFormattedText("Pinned Party (%d)", pinnedCount)
        sideTitle:SetTextColor(unpack(Theme.text))
    end

    local sy = 0
    local hdrIdx, cardIdx = 0, 0
    local innerW = sw - (BODY_PAD_X * 2) - 8
    local bH = bannerHeight()

    for pIdx = 1, pinnedCount do
        local m = pinnedMembersOut[pIdx]
        local r, g, b = W.ClassColor(m.class)
        if pinnedCount > 1 then
            hdrIdx = hdrIdx + 1
            local mh = acquireSideMemberHdr(hdrIdx)
            mh.shortName = m.shortName
            W.ApplyUnitPortrait(mh.icon, mh.initial, m)
            local dispStep = m.resolvedStep or m.primaryStep
            local lbl = m.shortName or m.name or "Party"
            if dispStep then
                lbl = lbl .. " · Step " .. tostring(dispStep)
            end
            mh.label:SetText(lbl)
            mh.label:SetTextColor(r, g, b, 1)
            mh:ClearAllPoints()
            mh:SetPoint("TOPLEFT", sideScrollContent, "TOPLEFT", 0, -sy)
            mh:SetPoint("TOPRIGHT", sideScrollContent, "TOPRIGHT", 0, -sy)
            sy = sy + 20
        end

        local steps = m.steps
        if type(steps) == "table" then
            for sIdx = 1, #steps do
                local st = steps[sIdx]
                if type(st) == "table" and not st.hidewindow and not st.hidetip then
                    cardIdx = cardIdx + 1
                    local sc = acquirePartyStepCard(sideStepCardPool, sideScrollContent, cardIdx)
                    local pillR, pillG, pillB = r, g, b
                    if st.sticky then
                        pillR, pillG, pillB = Theme.sticky[1], Theme.sticky[2], Theme.sticky[3]
                        sc.tag:SetText("STICKY")
                        sc.tag:SetTextColor(unpack(Theme.sticky))
                        sc.tag:Show()
                    else
                        sc.tag:Hide()
                    end
                    sc.pill:SetColorTexture(pillR, pillG, pillB, 0.95)
                    local stepNum = (not st.sticky and m.resolvedStep) or st.index
                    local title = (type(st.title) == "string" and st.title ~= "" and ns.FormatRXPText(st.title, replaceNpc))
                        or (stepNum and ("Step " .. tostring(stepNum)))
                        or ("Step " .. tostring(sIdx))
                    sc.title:SetText(title)
                    sc.title:SetTextColor(st.sticky and Theme.sticky[1] or r, st.sticky and Theme.sticky[2] or g, st.sticky and Theme.sticky[3] or b, 1)

                    local boxH = renderPartyRows(sc, st, m, state, innerW, bH)
                    sc:SetHeight(boxH)
                    sc:ClearAllPoints()
                    sc:SetPoint("TOPLEFT", sideScrollContent, "TOPLEFT", 0, -sy)
                    sc:SetPoint("TOPRIGHT", sideScrollContent, "TOPRIGHT", 0, -sy)
                    sy = sy + boxH + 4
                end
            end
        end
        if pIdx < pinnedCount then
            sy = sy + 3
        end
    end

    for i = hdrIdx + 1, #sideMemberHdrPool do
        sideMemberHdrPool[i]:Hide()
    end
    for i = cardIdx + 1, #sideStepCardPool do
        sideStepCardPool[i]:Hide()
    end
    lastSideCardCount = cardIdx

    sideContentHeight = math.max(24, sy)
    sideScrollContent:SetHeight(sideContentHeight)
    local desiredH = PARTY_SIDE_HEADER_H + 14 + sideContentHeight
    local finalH = ns.Clamp(desiredH, PARTY_SIDE_HEADER_H + 44, maxH)
    sideFrame:SetHeight(finalH)
    positionSidePanel()
    sideFrame:Show()
    applySideScroll(sideScrollOffset)
end

local partyByStep = {}
local partyPlaced = {}
local partyTopOffCard = {}
local partyBottomOffCard = {}
local partySameGuide = {}
local partyActiveNames = {}

-- Reused layout pass cursor so render helpers do zero per-frame allocations.
local ctx = {
    y = 0,
    innerW = 260,
    guide = nil,
    replaceNpc = nil,
    bannerIdx = 0,
    elemIdx = 0,
    upIdx = 0,
    badgeIdx = 0,
    pillIdx = 0,
    detailIdx = 0,
}

local function renderHeaderBar(w, up, state, guide, hasGuide)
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
end

local function placeBorderPartyBadge(member, centerY, slotIdx)
    partyPlaced[member] = true
    ctx.badgeIdx = ctx.badgeIdx + 1
    local badge = acquirePartyBadge(ctx.badgeIdx)
    badge.member = member
    badge.replaceNpc = ctx.replaceNpc
    badge.contentY = centerY
    badge.borderSlot = slotIdx or 0
    if badge.SetFrameLevel then
        badge:SetFrameLevel((frame and frame.GetFrameLevel and frame:GetFrameLevel() or 2) + 8)
    end
    local r, g, b = W.ApplyUnitPortrait(badge.icon, badge.initial, member)
    if expandedParty[member.shortName] then
        badge.border:SetColor(Theme.accent[1], Theme.accent[2], Theme.accent[3], 1)
    else
        badge.border:SetColor(r, g, b, 0.9)
    end
    return badge
end

local function placeRowPartyBadges(members, centerY)
    for idx = 1, #members do
        placeBorderPartyBadge(members[idx], centerY, idx - 1)
    end
end

local function renderPartyPill(item)
    local m = item.member
    ctx.pillIdx = ctx.pillIdx + 1
    local p = acquirePartyPill(ctx.pillIdx)
    local pH = partyPillHeight()
    p.member = m
    p.replaceNpc = ctx.replaceNpc
    p.iconBg:Hide()
    local r, g, b = W.ClassColor(m.class)
    p.bar:SetColorTexture(r, g, b, 0.95)
    p.name:SetText(m.shortName or m.name or "Party")
    p.name:SetTextColor(r, g, b, 1)
    p.status:SetText(item.statusText or "")
    local pinned = expandedParty[m.shortName] == true
    p.pin:SetText(pinned and "-" or "+")
    p.pin:SetTextColor(unpack(pinned and Theme.accent or Theme.dim))
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
    p:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)
    placeBorderPartyBadge(m, ctx.y + (pH * 0.5), 0)
    ctx.y = ctx.y + pH + 2
end

local function renderActiveSteps(activeSteps, activeCount, state)
    local bH = bannerHeight()
    for i = 1, activeCount do
        local step = activeSteps[i]
        if step then
            ctx.bannerIdx = ctx.bannerIdx + 1
            local banner = acquireBanner(ctx.bannerIdx)
            banner.step = step
            local pillColor = step.sticky and Theme.sticky or Theme.accent
            banner.pill:SetColorTexture(pillColor[1], pillColor[2], pillColor[3], 0.95)
            local title = step.title and ns.FormatRXPText(step.title, ctx.replaceNpc)
                or ("Step " .. tostring(step.index or state.currentStep or i))
            banner.label:SetText(title)

            local rightAnchor = nil
            if step.sticky then
                banner.dismiss:Show()
                banner.tag:ClearAllPoints()
                banner.tag:SetPoint("RIGHT", banner.dismiss, "LEFT", -4, 0)
                banner.tag:SetText("STICKY")
                banner.tag:SetTextColor(unpack(Theme.sticky))
                banner.tag:Show()
                rightAnchor = banner.tag
            else
                banner.dismiss:Hide()
                banner.tag:ClearAllPoints()
                banner.tag:SetPoint("RIGHT", -6, 0)
                local done, total = ns.StepProgress(step)
                if total > 0 then
                    banner.tag:SetFormattedText("%d/%d", done, total)
                    banner.tag:SetTextColor(unpack(done >= total and Theme.done or Theme.muted))
                    banner.tag:Show()
                    rightAnchor = banner.tag
                else
                    banner.tag:Hide()
                end
            end

            banner:ClearAllPoints()
            banner:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
            banner:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)

            local stepParty = step.index and partyByStep[step.index] or nil
            banner.label:ClearAllPoints()
            banner.label:SetPoint("LEFT", 6, 0)
            banner.label:SetPoint("RIGHT", -40, 0)
            if stepParty and #stepParty > 0 then
                placeRowPartyBadges(stepParty, ctx.y + (bH * 0.5))
            end
            ctx.y = ctx.y + bH + 2

            local elements = step.elements
            if type(elements) == "table" then
                for j = 1, #elements do
                    local el = elements[j]
                    if ns.IsElementVisible(el, step) then
                        ctx.elemIdx = ctx.elemIdx + 1
                        local row = acquireElementRow(ctx.elemIdx)
                        row.element = el
                        row:SetWidth(ctx.innerW)

                        local isDone = (el.completed or el.skip) == true
                        if el.textOnly then
                            row.check:Hide()
                        else
                            row.check:Show()
                            row.check:SetChecked(isDone)
                        end
                        layoutElementText(row.text, el.textOnly, ctx.innerW, 0)
                        row.text:SetText(ns.CardElementText(el, state))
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
                        row:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
                        row:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)
                        ctx.y = ctx.y + rowH + 1
                    end
                end
            end
            ctx.y = ctx.y + 4
        end
    end
end

local function renderUpcomingSteps(guide, cur, maxH)
    local showUp = ns.db and ns.db.showUpcoming ~= false
    local autoFill = not ns.db or ns.db.autoFillUpcoming ~= false
    local upRowH = upcomingRowHeight()
    local upCount
    if autoFill then
        local chromeH = HEADER_HEIGHT + (BODY_PAD_Y * 2) + 4
        local availH = maxH - chromeH - ctx.y - 5
        upCount = math.max(0, math.floor(availH / upRowH))
    else
        upCount = (ns.db and ns.db.upcomingCount) or 6
    end

    local steps = guide.steps
    if not (showUp and upCount > 0 and type(steps) == "table" and cur < #steps) then
        upcomingDivider:Hide()
        return
    end

    local playerLevel = UnitLevel and UnitLevel("player") or nil
    local stepSkip = _G.RXPCData and _G.RXPCData.stepSkip or nil
    local startY = ctx.y
    local added = 0
    for sIdx = cur + 1, #steps do
        if added >= upCount then
            break
        end
        local st = steps[sIdx]
        if ns.IsUpcomingStepVisible(st, playerLevel, stepSkip) then
            if added == 0 then
                upcomingDivider:ClearAllPoints()
                upcomingDivider:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
                upcomingDivider:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)
                upcomingDivider:Show()
                ctx.y = ctx.y + 5
            end
            added = added + 1
            ctx.upIdx = ctx.upIdx + 1
            local row = acquireUpcomingRow(ctx.upIdx)
            row.stepIndex = sIdx
            row.num:SetFormattedText("%d", sIdx)
            row.text:SetText(ns.StepSummary(st, sIdx, ctx.replaceNpc))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
            row:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)

            local rowParty = partyByStep[sIdx]
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row.num, "RIGHT", 6, 0)
            row.text:SetPoint("RIGHT", -4, 0)
            if rowParty and #rowParty > 0 then
                placeRowPartyBadges(rowParty, ctx.y + (upRowH * 0.5))
            end

            ctx.y = ctx.y + upRowH
        end
    end
    if added == 0 then
        upcomingDivider:Hide()
        ctx.y = startY
    end
end

local function renderBottomOffCardParty(sameGuideCount, cur)
    local bottomCount = 0
    for i = 1, sameGuideCount do
        local m = partySameGuide[i]
        if m and not partyPlaced[m] then
            bottomCount = bottomCount + 1
            local slot = partyBottomOffCard[bottomCount]
            if not slot then
                slot = {}
                partyBottomOffCard[bottomCount] = slot
            end
            slot.member = m
            slot.statusText = ns.PartyOffCardStatus(m, cur, true, m.resolvedStep)
        end
    end
    if bottomCount > 0 then
        ctx.y = ctx.y + 3
        for i = 1, bottomCount do
            renderPartyPill(partyBottomOffCard[i])
        end
    end
end

local function renderPartyTabBar(w, partyList, partyCount)
    local totalTabs = 1 + partyCount
    local availW = math.max(80, w - 10)
    local maxSingleW = math.max(44, math.floor(availW / totalTabs) - 2)
    local tx = 4
    local activeMember = nil

    -- Tab 1: "You" (player's own steps)
    local youTab = acquirePartyTab(1)
    youTab.tabKey = nil
    youTab.iconBg:Hide()
    youTab.label:ClearAllPoints()
    youTab.label:SetPoint("CENTER", 0, 0)
    youTab.label:SetWidth(0)
    youTab.label:SetText("You")
    local youW = ns.Clamp(math.ceil(youTab.label:GetStringWidth() or 24) + 14, 34, maxSingleW)
    youTab:SetWidth(youW)
    if activePartyTab == nil then
        youTab.label:SetTextColor(unpack(Theme.accent))
        youTab.bg:SetColorTexture(1, 1, 1, 0.045)
        youTab.underline:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)
        youTab.underline:Show()
    else
        youTab.label:SetTextColor(unpack(Theme.muted))
        youTab.bg:SetColorTexture(1, 1, 1, 0)
        youTab.underline:Hide()
    end
    youTab:ClearAllPoints()
    youTab:SetPoint("BOTTOMLEFT", partyTabBar, "BOTTOMLEFT", tx, 0)
    tx = tx + youW + 2

    -- Tabs 2..N: Party members
    for i = 1, partyCount do
        local m = partyList[i]
        local tab = acquirePartyTab(i + 1)
        tab.tabKey = m.shortName
        local isActive = (activePartyTab ~= nil and activePartyTab == m.shortName)
        if isActive then
            activeMember = m
        end
        tab.iconBg:Show()
        local r, g, b = W.ApplyUnitPortrait(tab.icon, tab.initial, m)
        tab.label:ClearAllPoints()
        tab.label:SetPoint("LEFT", tab.iconBg, "RIGHT", 4, 0)
        tab.label:SetWidth(0)
        tab.label:SetText(m.shortName or m.name or "Party")
        local textW = math.ceil(tab.label:GetStringWidth() or 36)
        local tabW = ns.Clamp(26 + textW, 46, maxSingleW)
        tab:SetWidth(tabW)
        tab.label:SetWidth(math.max(14, tabW - 26))
        if isActive then
            tab.label:SetTextColor(r, g, b, 1)
            tab.bg:SetColorTexture(1, 1, 1, 0.045)
            tab.underline:SetColorTexture(r, g, b, 0.95)
            tab.underline:Show()
        else
            tab.label:SetTextColor(unpack(Theme.muted))
            tab.bg:SetColorTexture(1, 1, 1, 0)
            tab.underline:Hide()
        end
        tab:ClearAllPoints()
        tab:SetPoint("BOTTOMLEFT", partyTabBar, "BOTTOMLEFT", tx, 0)
        tx = tx + tabW + 2
    end

    if activePartyTab ~= nil and not activeMember then
        activePartyTab = nil
        youTab.label:SetTextColor(unpack(Theme.accent))
        youTab.bg:SetColorTexture(1, 1, 1, 0.045)
        youTab.underline:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)
        youTab.underline:Show()
    end
    return totalTabs, activeMember
end

local function renderPartyMemberView(member, state)
    local myGuideName = state and state.guide and state.guide.name
    if type(member.guideName) == "string" and member.guideName ~= "" and member.guideName ~= myGuideName then
        partyGuideSubText:SetText(member.guideName)
        partyGuideSubText:ClearAllPoints()
        partyGuideSubText:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 2, -ctx.y)
        partyGuideSubText:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", -2, -ctx.y)
        partyGuideSubText:Show()
        ctx.y = ctx.y + 15
    else
        partyGuideSubText:Hide()
    end

    local cardIdx = 0
    local steps = member.steps
    local r, g, b = W.ClassColor(member.class)
    local bH = bannerHeight()
    if type(steps) == "table" then
        for i = 1, #steps do
            local st = steps[i]
            if type(st) == "table" and not st.hidewindow and not st.hidetip then
                cardIdx = cardIdx + 1
                local sc = acquirePartyStepCard(partyStepCardPool, scrollContent, cardIdx)
                local pillR, pillG, pillB = r, g, b
                if st.sticky then
                    pillR, pillG, pillB = Theme.sticky[1], Theme.sticky[2], Theme.sticky[3]
                    sc.tag:SetText("STICKY")
                    sc.tag:SetTextColor(unpack(Theme.sticky))
                    sc.tag:Show()
                else
                    sc.tag:Hide()
                end
                sc.pill:SetColorTexture(pillR, pillG, pillB, 0.95)
                local title = (type(st.title) == "string" and st.title ~= "" and ns.FormatRXPText(st.title, ctx.replaceNpc))
                    or (st.index and ("Step " .. tostring(st.index)))
                    or ("Step " .. tostring(i))
                sc.title:SetText(title)
                sc.title:SetTextColor(st.sticky and Theme.sticky[1] or r, st.sticky and Theme.sticky[2] or g, st.sticky and Theme.sticky[3] or b, 1)

                local boxH = renderPartyRows(sc, st, member, state, ctx.innerW, bH)
                sc:SetHeight(boxH)
                sc:ClearAllPoints()
                sc:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 0, -ctx.y)
                sc:SetPoint("TOPRIGHT", scrollContent, "TOPRIGHT", 0, -ctx.y)
                ctx.y = ctx.y + boxH + 5
            end
        end
    end
    return cardIdx
end

renderLayout = function()
    if not frame then
        return
    end
    local w = cardWidth()
    local maxH = cardMaxHeight()
    local minimized = ns.db and ns.db.minimized == true
    local up = isExpandUpwards()

    local state = Killer.GetState()
    local guide = state and state.guide
    local hasGuide = guide and not guide.empty and (state.totalSteps or 0) > 0
    local partyList, partyCount = Killer.GetPartyMembers()
    -- Saved pins use the same short names as the party cache. Only teammates
    -- with current step data render, and preview clicks never affect real pins.
    if Killer.IsDebugPartyActive() then
        expandedParty = previewPartyPins
    elseif ns.db.rememberPartyPins == true then
        expandedParty = ns.db.partyPins
    else
        expandedParty = temporaryPartyPins
        if next(temporaryPartyPins) then
            for k in pairs(partyActiveNames) do partyActiveNames[k] = nil end
            for i = 1, partyCount do
                partyActiveNames[partyList[i].shortName] = true
            end
            for k in pairs(temporaryPartyPins) do
                if not partyActiveNames[k] then temporaryPartyPins[k] = nil end
            end
        end
    end
    local tabMode = ns.db and ns.db.partyMode == "tabs"
    local showTabBar = (not minimized) and tabMode and partyCount > 0

    applyChromeLayout(showTabBar)
    frame:SetWidth(w)
    if minimized then
        minBtn:SetIcon(up and "collapse" or "expand")
    else
        minBtn:SetIcon(up and "expand" or "collapse")
    end

    if syncQuestTracker(hasGuide) then
        waitingForGuide = true
        hideCloseOrbImmediately()
        frame:Hide()
        hideSidePanel()
        return
    elseif waitingForGuide then
        waitingForGuide = false
        frame:Show()
    end
    renderHeaderBar(w, up, state, guide, hasGuide)

    if minimized then
        body:Hide()
        headerLine:Hide()
        if partyTabBar then partyTabBar:Hide() end
        if partyTabLine then partyTabLine:Hide() end
        if sideUnlockActive then
            renderSidePanel(partyList, partyCount, state, maxH)
        else
            hideSidePanel()
        end
        setCardHeight(HEADER_HEIGHT + 2)
        return
    end

    body:Show()
    headerLine:Show()

    for i = 1, partyCount do
        local m = partyList[i]
        if m and m.shortName then
            local resolvedIdx = ns.ResolvePartyStepIndex(m, guide)
            m.resolvedStep = resolvedIdx
        end
    end

    local tabIdx, viewedMember = 0, nil
    if showTabBar then
        tabIdx, viewedMember = renderPartyTabBar(w, partyList, partyCount)
    else
        activePartyTab = nil
    end
    local extraChromeH = showTabBar and (PARTY_TAB_BAR_HEIGHT + 1) or 0

    ctx.y = 0
    ctx.innerW = w - (BODY_PAD_X * 2) - 8
    ctx.guide = guide
    ctx.replaceNpc = state and state.replaceNpcIds
    ctx.bannerIdx, ctx.elemIdx, ctx.upIdx = 0, 0, 0
    ctx.badgeIdx, ctx.pillIdx, ctx.detailIdx = 0, 0, 0

    -- Tabbed mode viewing a teammate's active steps inside the same card
    if viewedMember then
        emptyText:Hide()
        upcomingDivider:Hide()
        local pCardIdx = renderPartyMemberView(viewedMember, state)
        hidePoolsFrom(0, 0, 0, 0, 0, 0, tabIdx, pCardIdx)
        contentHeight = math.max(24, ctx.y)
        scrollContent:SetHeight(contentHeight)
        local desiredH = HEADER_HEIGHT + extraChromeH + (BODY_PAD_Y * 2) + contentHeight + 4
        local finalH = unlockActive and maxH or ns.Clamp(desiredH, HEADER_HEIGHT + extraChromeH + 44, maxH)
        setCardHeight(finalH)
        applyScroll(scrollOffset)
        renderSidePanel(partyList, partyCount, state, maxH)
        return
    end

    if partyGuideSubText then partyGuideSubText:Hide() end

    if not hasGuide then
        hidePoolsFrom(0, 0, 0, 0, 0, 0, tabIdx, 0)
        upcomingDivider:Hide()
        emptyText:Show()
        if not Killer.GetRXP() then
            emptyText:SetText("RXPGuides not loaded.\nEnable RXPGuides to power BestedXP.")
        else
            emptyText:SetText("No active guide.\nClick [G] to pick a RestedXP guide.")
        end
        contentHeight = 44
        local h = ns.Clamp(HEADER_HEIGHT + extraChromeH + BODY_PAD_Y * 2 + contentHeight + 4, HEADER_HEIGHT + extraChromeH + 48, maxH)
        setCardHeight(h)
        applyScroll(0)
        renderSidePanel(partyList, partyCount, state, maxH)
        return
    end

    emptyText:Hide()
    local activeSteps, activeCount = ns.SortActiveSteps(state.activeSteps, orderedSteps)
    local cur = state.currentStep or 1

    local minActiveIdx = cur
    for i = 1, activeCount do
        local stIdx = activeSteps[i] and activeSteps[i].index
        if type(stIdx) == "number" and stIdx < minActiveIdx then
            minActiveIdx = stIdx
        end
    end

    for k in pairs(partyPlaced) do partyPlaced[k] = nil end
    local minList, minCount = nil, 0
    if not tabMode then
        minList, minCount = partyList, partyCount
    end
    local topOffCount, sameGuideCount = ns.PartitionPartyMembers(
        minList, minCount, guide, cur, minActiveIdx,
        partyTopOffCard, partySameGuide, partyByStep
    )

    if topOffCount > 0 then
        for i = 1, topOffCount do
            renderPartyPill(partyTopOffCard[i])
        end
        ctx.y = ctx.y + 3
    end

    if activeCount > 0 then
        renderActiveSteps(activeSteps, activeCount, state)
    end
    renderUpcomingSteps(guide, cur, maxH - extraChromeH)
    renderBottomOffCardParty(sameGuideCount, cur)

    hidePoolsFrom(ctx.bannerIdx, ctx.elemIdx, ctx.upIdx, ctx.badgeIdx, ctx.pillIdx, ctx.detailIdx, tabIdx, 0)

    if ctx.bannerIdx == 0 and ctx.elemIdx == 0 and ctx.upIdx == 0 and ctx.pillIdx == 0 then
        emptyText:Show()
        emptyText:SetText("Guide complete.\nUse < to review steps or pick another guide.")
        contentHeight = 44
    else
        contentHeight = math.max(24, ctx.y)
    end
    scrollContent:SetHeight(contentHeight)

    local desiredH = HEADER_HEIGHT + extraChromeH + (BODY_PAD_Y * 2) + contentHeight + 4
    local finalH = unlockActive and maxH or ns.Clamp(desiredH, HEADER_HEIGHT + extraChromeH + 44, maxH)
    setCardHeight(finalH)
    applyScroll(scrollOffset)
    renderSidePanel(partyList, partyCount, state, maxH)
end

-- EllesmereUI Unlock Mode & Standalone Mover integration --------------------

local function syncUnlockState()
    local nextActive = euiUnlockActive or moveUnlockActive
    if nextActive == unlockActive then
        return
    end
    unlockActive = nextActive
    if not frame then
        return
    end
    if unlockActive then
        wasShownBeforeUnlock = frame:IsShown() == true
        hideCloseOrbImmediately()
        renderLayout()
        frame:Show()
        return
    end
    ensureAnchored(true)
    renderLayout()
    if not wasShownBeforeUnlock and not ns.IsEffectivelyEnabled() then
        frame:Hide()
    end
end

local function syncSideUnlockState()
    local nextActive = euiSideUnlockActive or moveSideUnlockActive
    if nextActive == sideUnlockActive then
        return
    end
    sideUnlockActive = nextActive
    if not frame then
        return
    end
    renderLayout()
end

local function onUnlockModeChanged(active)
    euiUnlockActive = active == true
    if euiUnlockActive and ns.Mover then
        ns.Mover.OnEllesmereUnlock(true)
    end
    syncUnlockState()
end

local function onSideUnlockModeChanged(active)
    euiSideUnlockActive = active == true
    if euiSideUnlockActive and ns.Mover then
        ns.Mover.OnEllesmereUnlock(true)
    end
    syncSideUnlockState()
end

local function registerWithMover()
    if not (ns.Mover and ns.Mover.Register) then
        return
    end
    ns.Mover.Register({
        key = "BestedXP_Card",
        label = "Step Card",
        resetHint = "Right-click to reset position",
        getFrame = function() return frame end,
        setUnlock = function(on)
            moveUnlockActive = on == true
            syncUnlockState()
        end,
        onDragStart = function(target)
            hideCloseOrbImmediately()
            target:StartMoving()
        end,
        onDragStop = function()
            pinAnchorCorner()
            saveCurrentPoint()
            positionSidePanel()
        end,
        onReset = function()
            if ns.db then
                ns.db.pos = nil
            end
            applyPosition()
            renderLayout()
        end,
    })
    ns.Mover.Register({
        key = "BestedXP_PartySide",
        label = "Party Pop-Out",
        resetHint = "Right-click to dock beside Step Card",
        getFrame = function() return ensureSidePanel() end,
        setUnlock = function(on)
            moveSideUnlockActive = on == true
            syncSideUnlockState()
        end,
        onDragStop = function(target)
            if target and target.GetPoint and ns.db then
                local p, _, rp, x, y = target:GetPoint(1)
                if p then
                    local np, nrp, nx, ny = ns.NormalizeTopAnchor(p, rp, x, y, target:GetHeight())
                    ns.db.partySidePos = { point = np, relPoint = nrp, x = nx, y = ny }
                end
            end
            positionSidePanel()
        end,
        onReset = function()
            Card.RedockSidePanel()
        end,
    })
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
    local function saveSidePos(_, point, relPoint, x, y)
        if not ns.db then return end
        local h = (sideFrame and sideFrame:GetHeight()) or 110
        local np, nrp, nx, ny = ns.NormalizeTopAnchor(point, relPoint, x, y, h)
        ns.db.partySidePos = { point = np, relPoint = nrp, x = nx, y = ny }
        positionSidePanel()
    end
    local sideSpec = {
        key = "BestedXP_PartySide",
        label = ns.TITLE .. " Party Pop-Out",
        group = ns.TITLE,
        order = 915,
        noSpecLayout = true,
        getFrame = function() return ensureSidePanel() end,
        getSize = function() return sidePanelWidth(), (sideFrame and sideFrame:GetHeight()) or 110 end,
        setWidth = function(_, w)
            if w then Card.SetSidePanelWidth(w) end
        end,
        savePos = saveSidePos,
        loadPos = function() return ns.db and ns.db.partySidePos end,
        clearPos = function() Card.RedockSidePanel() end,
        applyPos = positionSidePanel,
        savePosition = saveSidePos,
        loadPosition = function() return ns.db and ns.db.partySidePos end,
        clearPosition = function() Card.RedockSidePanel() end,
        applyPosition = positionSidePanel,
    }
    local elem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(spec) or spec
    local sideElem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(sideSpec) or sideSpec
    pcall(eui.RegisterUnlockElements, eui, { elem, sideElem }, ns.TITLE)
    if type(eui.RegisterUnlockModeListener) == "function" then
        pcall(eui.RegisterUnlockModeListener, eui, "BestedXP_Card", onUnlockModeChanged)
        pcall(eui.RegisterUnlockModeListener, eui, "BestedXP_PartySide", onSideUnlockModeChanged)
    end
end

-- Public API ----------------------------------------------------------------

function Card.Refresh()
    if not frame then
        return
    end
    if not frame:IsShown() and not waitingForGuide and not unlockActive and not sideUnlockActive then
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
    ns.Targets.ApplyStyle()
end

function Card.SetFontSize(size)
    if not ns.db then
        return
    end
    ns.db.fontSize = ns.Clamp(math.floor((tonumber(size) or ns.FONT_DEFAULT_SIZE) + 0.5), ns.FONT_MIN_SIZE, ns.FONT_MAX_SIZE)
    applyFontSizes()
    ns.Targets.ApplyStyle()
    renderLayout()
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
        ns.db.partySidePos = nil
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
    waitingForGuide = false
    hideCloseOrbImmediately()
    if guidePopup and guidePopup:IsShown() then
        guidePopup:Hide()
    end
    if frame then
        frame:Hide()
    end
    hideSidePanel()
    syncQuestTracker(false)
end

function Card.SetCombatHidden(inCombat)
    if not frame or unlockActive then
        return
    end
    if ns.db and ns.db.hideInCombat and inCombat then
        waitingForGuide = false
        hideCloseOrbImmediately()
        frame:Hide()
        hideSidePanel()
        syncQuestTracker(false)
    elseif ns.IsEffectivelyEnabled() then
        frame:Show()
        renderLayout()
    end
end

function Card.GetFrame()
    return frame
end

function Card.GetSidePanelFrame()
    return sideFrame
end

function Card.IsSidePanelShown()
    return sideFrame ~= nil and sideFrame:IsShown() == true
end

function Card.RedockSidePanel()
    if ns.db then
        ns.db.partySidePos = nil
    end
    positionSidePanel(true)
    ns.Mover.SyncDaylight("BestedXP_PartySide", true)
end

function Card.SetSidePanelWidth(w)
    if not ns.db then
        return
    end
    ns.db.partyMatchWidth = false
    ns.db.partySideWidth = ns.Clamp(math.floor((tonumber(w) or ns.PARTY_SIDE_DEFAULT_WIDTH) + 0.5), ns.PARTY_SIDE_MIN_WIDTH, ns.PARTY_SIDE_MAX_WIDTH)
    renderLayout()
end

function Card.SetRememberPartyPins(enabled)
    if not ns.db then return end
    enabled = enabled == true
    if ns.db.rememberPartyPins == enabled then return end
    -- Transfer the live selection so toggling the setting leaves the current
    -- panel intact. The next layout prunes absent names in temporary mode.
    if enabled then
        ns.db.partyPins = temporaryPartyPins
        temporaryPartyPins = {}
    else
        temporaryPartyPins = ns.db.partyPins
        ns.db.partyPins = {}
    end
    ns.db.rememberPartyPins = enabled
    renderLayout()
end

function Card.TogglePartyExpanded(shortName)
    if type(shortName) ~= "string" or shortName == "" then
        return false
    end
    if expandedParty[shortName] then
        expandedParty[shortName] = nil
    else
        expandedParty[shortName] = true
    end
    renderLayout()
    return expandedParty[shortName] == true
end

function Card.GetPartyUIStats()
    return lastPartyBadgeCount, lastPartyPillCount, lastSideCardCount
end

function Card.SelectPartyTab(shortName)
    if shortName == nil or shortName == "" or shortName == "You" then
        activePartyTab = nil
    else
        activePartyTab = shortName
    end
    scrollOffset = 0
    renderLayout()
    return activePartyTab
end

function Card.GetActivePartyTab()
    return activePartyTab
end

function Card.GetPartyTabStats()
    return lastPartyTabCount, lastPartyStepCardCount
end

function Card.SetPartyPortraitSide(side)
    if not ns.db then
        return
    end
    ns.db.partyPortraitSide = ns.NormalizePartyPortraitSide(side)
    renderLayout()
end

function Card.GetPartyPortraitSide()
    return ns.NormalizePartyPortraitSide(ns.db and ns.db.partyPortraitSide)
end

-- Build frame once ----------------------------------------------------------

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

local function bindHeaderHover(target)
    target:HookScript("OnEnter", showCloseOrb)
    target:HookScript("OnLeave", scheduleHideCloseOrb)
end

local function buildHeaderBar()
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
        hideCloseOrbImmediately()
        frame:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        pinAnchorCorner()
        saveCurrentPoint()
        ns.Mover.SyncDaylight("BestedXP_Card")
    end)
    header:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and ns.Settings and ns.Settings.Toggle then
            ns.Settings.Toggle()
        end
    end)
    header:SetScript("OnEnter", showCloseOrb)
    header:SetScript("OnLeave", scheduleHideCloseOrb)

    minBtn = W.IconButton(header, "collapse", 18, 10, function() Card.ToggleMinimized() end)
    minBtn:SetPoint("RIGHT", -5, 0)
    attachHeaderTooltip(minBtn, "Collapse / Expand")
    bindHeaderHover(minBtn)

    importBtn = W.IconButton(header, "import", 18, 11, function()
        if ns.Importer then
            ns.Importer.Toggle()
        end
    end)
    importBtn:SetPoint("RIGHT", minBtn, "LEFT", -2, 0)
    attachHeaderTooltip(importBtn, "Import Guides")
    bindHeaderHover(importBtn)

    guideBtn = W.IconButton(header, "guides", 18, 12, function() Card.ToggleGuidePicker() end)
    guideBtn:SetPoint("RIGHT", importBtn, "LEFT", -2, 0)
    attachHeaderTooltip(guideBtn, "Select Guide")
    bindHeaderHover(guideBtn)

    nextBtn = W.IconButton(header, "next", 18, 10, function(_, button)
        if button == "RightButton" then
            Killer.SkipCurrentStep()
        else
            Killer.StepDelta(1)
        end
    end)
    nextBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    nextBtn:SetPoint("RIGHT", guideBtn, "LEFT", -2, 0)
    attachHeaderTooltip(nextBtn, "Next Step (Right-click: Skip)")
    bindHeaderHover(nextBtn)

    prevBtn = W.IconButton(header, "prev", 18, 10, function() Killer.StepDelta(-1) end)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -1, 0)
    attachHeaderTooltip(prevBtn, "Previous Step")
    bindHeaderHover(prevBtn)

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
    bindHeaderHover(logoBtn)

    closeOrb = W.CloseOrb(header, 16, function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            if GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end
        hideCloseOrbImmediately()
        if ns.SetVisible then
            ns.SetVisible(false, true)
        else
            if ns.db then
                ns.db.enabled = false
            end
            Card.Hide()
        end
    end)
    frame.closeOrb = closeOrb
    closeOrb:SetFrameLevel((header:GetFrameLevel() or 1) + 6)
    closeOrb:Hide()
    closeOrb:HookScript("OnEnter", function(self)
        showCloseOrb()
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Close " .. ns.TITLE, 1, 1, 1)
            GameTooltip:AddLine("Click minimap icon or type /bxp to reopen", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
    end)
    closeOrb:HookScript("OnLeave", function(self)
        if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
            if GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
        end
        scheduleHideCloseOrb()
    end)

    titleText = W.Text(header, 12, Theme.text)
    titleText:SetPoint("LEFT", logoBtn, "RIGHT", 6, 0)
    titleText:SetPoint("RIGHT", stepBadge, "LEFT", -6, 0)
    titleText:SetText(ns.TITLE)
end

function Card.Init()
    if frame then
        return frame
    end

    frame = W.Panel(UIParent, Theme.bg, Theme.border)
    frame:SetFrameStrata(W.HUD_STRATA)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetSize(cardWidth(), cardMaxHeight())

    buildHeaderBar()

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
            ns.Mover.SyncDaylight("BestedXP_Card")
        end
    end)

    headerLine = W.Line(frame, Theme.hairline)
    headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)

    partyTabBar = CreateFrame("Frame", nil, frame)
    partyTabBar:SetHeight(PARTY_TAB_BAR_HEIGHT)
    partyTabBar.bg = partyTabBar:CreateTexture(nil, "BACKGROUND")
    partyTabBar.bg:SetAllPoints()
    partyTabBar.bg:SetColorTexture(HEADER_SOLID_BG[1], HEADER_SOLID_BG[2], HEADER_SOLID_BG[3], 0.92)
    partyTabBar:Hide()

    partyTabLine = W.Line(frame, Theme.hairline)
    partyTabLine:Hide()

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
        updatePartyBadgePositions()
    end)
    scrollBar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
    scrollBar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        applyScroll(scrollOffset - delta * SCROLL_STEP)
    end)

    upcomingDivider = W.Line(scrollContent, Theme.hairline)
    upcomingDivider:Hide()

    partyGuideSubText = W.Text(scrollContent, math.max(8, bodyFontSize() - 2), Theme.dim)
    partyGuideSubText:Hide()

    emptyText = W.Text(body, 11, Theme.muted, "CENTER")
    emptyText:SetWordWrap(true)
    emptyText:SetPoint("LEFT", 8, 0)
    emptyText:SetPoint("RIGHT", -8, 0)
    emptyText:SetPoint("CENTER", 0, 0)
    emptyText:Hide()

    Theme.OnChange(function()
        accentBar:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)
        stepBadge:SetTextColor(unpack(Theme.accent))
        applyBackgroundAlpha()
        renderLayout()
    end)

    Killer.On("steps", function()
        scrollOffset = 0
        Card.Refresh()
    end)
    Killer.On("guides", function()
        scrollOffset = 0
        Card.Refresh()
        if guidePopup and guidePopup:IsShown() then
            cachedGuides = Killer.ListGuides()
            refreshGuidePopup()
        end
    end)
    Killer.On("party", function()
        Card.Refresh()
    end)

    applyChromeLayout()
    applyPosition()
    ensureSidePanel()
    if Theme.daylight then positionSidePanel() end
    applyBackgroundAlpha()
    applyFontSizes()
    registerWithEllesmere()
    registerWithMover()
    renderLayout()

    if not ns.IsEffectivelyEnabled() then
        frame:Hide()
        hideSidePanel()
        syncQuestTracker(false)
    end

    return frame
end
