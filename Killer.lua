local _, ns = ...

-- Performance Engine: RXPGuides Module Killer & Coalesced Bridge.
-- Keeps RXP's core quest/step/waypoint evaluator running headlessly while:
--   1. Killing RXP's legacy & V2 AceGUI windows, item window, target window,
--      and unthrottled per-frame arrow OnUpdate.
--   2. Neutering optional heavy sidecar modules (Targeting proximity ticker,
--      InventoryManager bag/loot hooks, ItemUpgrades AH scanner, LevelingTracker,
--      Communications, Talents, Tips, VendorTreasures).
--   3. Coalescing bursty RXP step/item/arrow refreshes into at most 1 UI pass
--      per frame via a single C_Timer.After(0) flush.

local Killer = {
    rxp = nil,
    attached = false,
    inWorld = false,
    killedModules = {},
    killedCount = 0,
    uiSuppressed = false,
    arrowNeedsPosition = false,
}
ns.Killer = Killer

function Killer.SetInWorld(flag)
    Killer.inWorld = flag == true
end

local listeners = {
    steps = {},
    items = {},
    arrow = {},
    guides = {},
    party = {},
}

local dirtySteps = false
local dirtyItems = false
local dirtyArrow = false
local dirtyGuides = false
local dirtyParty = false
local flushScheduled = false

local partyMembers = {}
local partyListOut = {}
local announcedMeta = {}
local lastBroadcastPayload = nil
local debugPartyActive = false
local debugPartyOut = {}
local debugCacheGuide, debugCacheCur, debugCacheTotal = nil, nil, nil

local NOOP = function() end
local FALSE_FN = function() return false end

local function shortNameOf(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    return name:match("^([^%-]+)") or name
end

local function isCommsKilled()
    local cfg = (ns.db and ns.db.killModules) or ns.DEFAULTS.killModules
    return cfg.communications ~= false
end

local function onGuideLoaded(rxp)
    ns.ClearTextCache()
    lastBroadcastPayload = nil
    manualHoldStep = nil
    if not isCommsKilled() and rxp and rxp.comms and type(rxp.comms.AnnounceSelf) == "function" then
        pcall(rxp.comms.AnnounceSelf, rxp.comms, "ANNOUNCE")
    end
    Killer.RequestRefresh(true, true, true, true)
end

local function findPartyUnit(sender)
    local wantShort = shortNameOf(sender)
    if not wantShort or not UnitName then
        return nil, nil
    end
    for i = 1, 4 do
        local unit = "party" .. i
        local uName = UnitName(unit)
        if type(uName) == "string" and uName ~= "" then
            if uName == sender or shortNameOf(uName) == wantShort then
                local cls = (UnitClassBase and UnitClassBase(unit))
                    or (UnitClass and select(2, UnitClass(unit)))
                    or nil
                return unit, cls
            end
        end
    end
    return nil, nil
end

local function broadcastOwnSteps(rxp, steps)
    rxp = rxp or Killer.rxp
    if not rxp or isCommsKilled() then
        return false
    end
    local grouping = rxp.comms and rxp.comms.grouping
    if not (grouping and type(grouping.CanBroadcastCurrentStep) == "function"
        and type(grouping.BroadcastCurrentStep) == "function")
    then
        return false
    end
    local okCan, can = pcall(grouping.CanBroadcastCurrentStep, grouping)
    if not (okCan and can) then
        return false
    end
    local v2 = rxp.v2
    if not (type(v2) == "table" and type(v2.EncodePlayerActiveSteps) == "function") then
        return false
    end
    steps = steps or (rxp.RXPFrame and rxp.RXPFrame.activeSteps)
    if type(steps) ~= "table" or #steps == 0 then
        return false
    end
    if type(v2.GetActiveStepText) == "function" then
        for i = 1, #steps do
            local st = steps[i]
            if st and not st.hidewindow and not st.hidetip then
                local okTxt, txt = pcall(v2.GetActiveStepText, v2, st)
                if not (okTxt and txt) then
                    return false
                end
            end
        end
    end
    local okEnc, encoded = pcall(v2.EncodePlayerActiveSteps, v2, steps)
    if not (okEnc and type(encoded) == "string" and encoded ~= "") then
        return false
    end
    if encoded == lastBroadcastPayload then
        return false
    end
    local okSend, sent = pcall(grouping.BroadcastCurrentStep, grouping, encoded)
    if okSend and sent then
        lastBroadcastPayload = encoded
        return true
    end
    return false
end

-- Event bus -----------------------------------------------------------------

function Killer.On(kind, fn)
    local list = listeners[kind]
    if list and type(fn) == "function" then
        list[#list + 1] = fn
    end
end

local function emit(kind)
    local list = listeners[kind]
    if not list then
        return
    end
    for i = 1, #list do
        pcall(list[i])
    end
end

local function flushDirty()
    flushScheduled = false
    local s, it, a, g, p = dirtySteps, dirtyItems, dirtyArrow, dirtyGuides, dirtyParty
    dirtySteps, dirtyItems, dirtyArrow, dirtyGuides, dirtyParty = false, false, false, false, false
    if s or g then
        broadcastOwnSteps(Killer.rxp)
    end
    if g then
        emit("guides")
    end
    if s then
        emit("steps")
    end
    if p and not s and not g then
        emit("party")
    end
    if it then
        emit("items")
    end
    if a then
        emit("arrow")
    end
end

function Killer.RequestRefresh(steps, items, arrow, guides, party)
    if steps then dirtySteps = true end
    if items then dirtyItems = true end
    if arrow then dirtyArrow = true end
    if guides then dirtyGuides = true end
    if party then dirtyParty = true end
    if flushScheduled then
        return
    end
    flushScheduled = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0, flushDirty)
    else
        flushDirty()
    end
end

-- Safe helpers --------------------------------------------------------------

local function silenceModule(mod)
    if type(mod) ~= "table" then
        return false
    end
    if type(mod.UnregisterAllEvents) == "function" then
        pcall(mod.UnregisterAllEvents, mod)
    end
    if type(mod.UnregisterAllMessages) == "function" then
        pcall(mod.UnregisterAllMessages, mod)
    end
    if type(mod.CancelAllTimers) == "function" then
        pcall(mod.CancelAllTimers, mod)
    end
    if type(mod.Disable) == "function" then
        pcall(mod.Disable, mod)
    end
    return true
end

local function hideFrameHard(f)
    if not f then
        return
    end
    if f.SetScript then
        pcall(f.SetScript, f, "OnUpdate", nil)
    end
    if f.EnableMouse then
        pcall(f.EnableMouse, f, false)
    end
    if f.SetAlpha then
        pcall(f.SetAlpha, f, 0)
    end
    if f.Hide then
        pcall(f.Hide, f)
    end
    if f.HookScript and not f._bxpHideHooked then
        f._bxpHideHooked = true
        f:HookScript("OnShow", function(self)
            if Killer.uiSuppressed then
                self:Hide()
            end
        end)
    end
end

-- Locate RXPGuides AceAddon table -------------------------------------------

function Killer.GetRXP()
    if Killer.rxp then
        return Killer.rxp
    end
    local libStub = _G.LibStub
    if type(libStub) == "table" or type(libStub) == "function" then
        local ok, aceAddon = pcall(libStub, "AceAddon-3.0", true)
        if ok and aceAddon and type(aceAddon.GetAddon) == "function" then
            local ok2, rxp = pcall(aceAddon.GetAddon, aceAddon, "RXPGuides", true)
            if ok2 and type(rxp) == "table" then
                Killer.rxp = rxp
                return rxp
            end
        end
    end
    return nil
end

-- 1. Suppress RXP UI without breaking RXP's headless step/event engine ------

local function suppressLegacyFrame(rxp)
    local legacy = rxp.RXPFrame
    if not legacy then
        return
    end

    -- Keep RXPFrame logically "shown" so RXPGuides.lua line 1810
    -- (`addon.isHidden = ... or not (addon.RXPFrame and addon.RXPFrame:IsShown())`)
    -- stays false and step/element event watchers keep firing!
    if legacy.SetClampedToScreen then
        legacy:SetClampedToScreen(false)
    end
    legacy:SetAlpha(0)
    legacy:EnableMouse(false)
    if legacy.SetScale then
        legacy:SetScale(0.01)
    end
    if legacy.ClearAllPoints and UIParent then
        legacy:ClearAllPoints()
        legacy:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 20000, -20000)
    end
    if legacy.SetScript then
        legacy:SetScript("OnUpdate", nil)
        legacy:SetScript("OnMouseDown", nil)
        legacy:SetScript("OnMouseUp", nil)
    end
    -- Ensure RXPFrame itself is logically shown (invisible & offscreen) so
    -- RXP's `addon.isHidden` stays false and step auto-skip/completion runs.
    if legacy.Show then
        legacy:Show()
    end
    rxp.isHidden = false

    local childKeys = { "BottomFrame", "GuideName", "Footer", "ScrollFrame", "ScrollChild", "TitleFrame" }
    for i = 1, #childKeys do
        hideFrameHard(legacy[childKeys[i]])
    end

    -- Keep active elementFrames and their stepframe/CurrentStepFrame/RXPFrame
    -- ancestors logically shown (alpha=0, offscreen) so WoW fires OnUpdate
    -- callbacks attached to elementFrames (e.g. .home CONFIRM_BINDER and
    -- .deathskip Spirit Healer confirmation). GuideWindow.lua hides pooled
    -- elementFrames on shorter steps and relies on UpdateText to re-Show them.
    local function ensureActiveElementFramesVisible()
        if legacy.Show and (not legacy.IsShown or not legacy:IsShown()) then
            legacy:Show()
        end
        local csf = legacy.CurrentStepFrame
        if csf and csf.Show and (not csf.IsShown or not csf:IsShown()) then
            csf:Show()
        end
        local activeSteps = legacy.activeSteps
        if type(activeSteps) ~= "table" then
            return
        end
        for i = 1, #activeSteps do
            local step = activeSteps[i]
            local elements = step and step.elements
            if type(elements) == "table" then
                for j = 1, #elements do
                    local el = elements[j]
                    local ef = el and el.frame
                    if ef then
                        local parent = ef.GetParent and ef:GetParent()
                        if parent and parent.Show and step.active and (not parent.IsShown or not parent:IsShown()) then
                            parent:Show()
                        end
                        if ef.Show and (not ef.IsShown or not ef:IsShown()) then
                            ef:Show()
                        end
                    end
                end
            end
        end
    end

    -- Replace heavy legacy text/layout redraw with a zero-layout fast path.
    if legacy.CurrentStepFrame then
        local csf = legacy.CurrentStepFrame
        csf:SetAlpha(0)
        csf:EnableMouse(false)
        if csf.Show then
            csf:Show()
        end
        csf.UpdateText = function()
            rxp.updateStepText = false
            ensureActiveElementFramesVisible()
            local activeSteps = legacy.activeSteps
            if type(activeSteps) == "table" then
                for i = 1, #activeSteps do
                    local step = activeSteps[i]
                    local elements = step and step.elements
                    if type(elements) == "table" then
                        for j = 1, #elements do
                            local el = elements[j]
                            if el then
                                if el.textOnly or not el.text then
                                    el.completed = true
                                elseif el.text == " " then
                                    el.requestFromServer = true
                                end
                            end
                        end
                    end
                end
            end
            Killer.RequestRefresh(true, false, false, false)
        end
        ensureActiveElementFramesVisible()
    end

    -- Kill BottomFrame scroll/layout rebuilds & SetStepFrameAnchor completely.
    legacy.SetStepFrameAnchor = NOOP
    if legacy.BottomFrame then
        legacy.BottomFrame.UpdateFrame = function()
            rxp.updateBottomFrame = false
        end
        legacy.BottomFrame.StepScroll = NOOP
    end
end

-- Replace RXP's 75ms LegacyUpdateLoop (which spawns up to 10 C_Timer closures
-- per tick for legacy BottomFrame /istep updates and concatenates debug strings)
-- with a lean 150ms zero-allocation headless engine ticker.
local headlessTicker = nil
local headlessTickCount = 0
local inHeadlessTick = false
local lastTickError = nil
local manualHoldStep = nil

-- Logic-only replacement for BottomFrame.UpdateFrame's WindowUpdate pass:
-- resolves delayed server quest/item data (requestFromServer) and keepUpdating
-- elements without creating or laying out any legacy frames.
local function refreshPendingStepElements(rxp, includeUpcoming)
    local guide = rxp.currentGuide
    local funcs = rxp.functions
    if not (guide and not guide.empty and type(funcs) == "table") then
        return
    end
    local steps = guide.steps
    if type(steps) ~= "table" or #steps == 0 then
        return
    end
    local cur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress(guide)) or 1
    local updatedAny = false

    local function checkStep(step, forceActiveTag)
        if not step or type(step.elements) ~= "table" then
            return
        end
        for i = 1, #step.elements do
            local el = step.elements[i]
            local fn = el and el.tag and funcs[el.tag]
            if type(fn) == "function" and (el.requestFromServer or el.keepUpdating or forceActiveTag) then
                local wasPending = el.requestFromServer == true
                el.element = el
                if type(rxp.Call) == "function" then
                    rxp.Call(el.tag, fn, el, "WindowUpdate")
                else
                    pcall(fn, el, "WindowUpdate")
                end
                if wasPending and not el.requestFromServer then
                    updatedAny = true
                end
            end
        end
    end

    local activeSteps = rxp.RXPFrame and rxp.RXPFrame.activeSteps
    if type(activeSteps) == "table" then
        for i = 1, #activeSteps do
            checkStep(activeSteps[i], includeUpcoming)
        end
    end
    if includeUpcoming then
        local lastIdx = math.min(#steps, cur + 6)
        for sIdx = cur, lastIdx do
            checkStep(steps[sIdx], false)
        end
    end
    if updatedAny then
        rxp.updateStepText = true
        rxp.updateSteps = true
        Killer.RequestRefresh(true, false, false, false)
    end
end

local function runHeadlessBody(rxp)
    headlessTickCount = headlessTickCount + 1

    local activeQuestUpdate = 0
    if not rxp.loadNextStep and type(rxp.updateActiveQuest) == "table" then
        for ref, func in pairs(rxp.updateActiveQuest) do
            rxp.updateActiveQuest[ref] = nil
            activeQuestUpdate = activeQuestUpdate + 1
            if type(rxp.Call) == "function" then
                rxp.Call("updateQuest", func, ref)
            elseif type(func) == "function" then
                pcall(func, ref)
            end
        end
    end

    if rxp.nextStep then
        local target = rxp.nextStep
        rxp.nextStep = false
        rxp.updateBottomFrame = false
        rxp.questAutoAccept = true
        if type(rxp.SetStep) == "function" then
            rxp.SetStep(target)
        end
    elseif rxp.loadNextStep then
        rxp.loadNextStep = false
        rxp.updateBottomFrame = false
        local cur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress()) or 1
        if manualHoldStep and cur == manualHoldStep then
            -- User explicitly stepped backward onto an already-completed step;
            -- hold here instead of bouncing straight back forward.
            return
        end
        manualHoldStep = nil
        rxp.questAutoAccept = true
        if type(rxp.SetStep) == "function" then
            rxp.SetStep(cur + 1)
        end
    elseif activeQuestUpdate == 0 then
        if rxp.updateSteps and type(rxp.UpdateStepCompletion) == "function" then
            local cur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress()) or 1
            if manualHoldStep and cur == manualHoldStep then
                local st = rxp.currentGuide and rxp.currentGuide.steps and rxp.currentGuide.steps[cur]
                local done, total = ns.StepProgress(st)
                if total == 0 or done >= total then
                    rxp.updateSteps = false
                else
                    manualHoldStep = nil
                    rxp.UpdateStepCompletion()
                end
            else
                manualHoldStep = nil
                rxp.UpdateStepCompletion()
            end
        elseif rxp.updateStepText then
            rxp.updateStepText = false
            rxp.updateTipWindow = false
            if type(rxp.stepUpdateList) == "table" then
                table.wipe(rxp.stepUpdateList)
            end
            if rxp.RXPFrame and rxp.RXPFrame.CurrentStepFrame and rxp.RXPFrame.CurrentStepFrame.UpdateText then
                rxp.RXPFrame.CurrentStepFrame.UpdateText()
            end
        elseif rxp.updateBottomFrame then
            rxp.updateBottomFrame = false
            refreshPendingStepElements(rxp, true)
        end
    end

    local mod2 = headlessTickCount % 2
    if mod2 == 0 then
        if type(rxp.UpdateGotoSteps) == "function" then
            local aw = rxp.activeWaypoints
            if (type(aw) == "table" and #aw > 0) or (UnitIsGhost and UnitIsGhost("player")) then
                -- RXP can change continents without calling UpdateArrowData.
                -- Also retry a waypoint that temporarily lost player coordinates.
                local af = rxp.arrowFrame
                local wasWrong = af and af.wrongContinent
                rxp.UpdateGotoSteps()
                if Killer.arrowNeedsPosition or (af and af.wrongContinent ~= wasWrong) then
                    Killer.RequestRefresh(false, false, true)
                end
            end
        end
    elseif headlessTickCount % 3 == 0 then
        if rxp.questAutoAccept then
            rxp.questAutoAccept = false
            if type(rxp.QuestAutomation) == "function" then
                rxp.QuestAutomation()
            end
        end
        if rxp.updateMap and type(rxp.UpdateMap) == "function" then
            rxp.UpdateMap(true)
        end
    elseif headlessTickCount % 4 == 1 then
        if type(rxp.ProcessMessageQueue) == "function" and rxp.ProcessMessageQueue() then
            return
        end
        if type(rxp.UpdateScheduledTasks) == "function" then
            rxp.UpdateScheduledTasks()
        end
        if type(rxp.ClearQuestCache) == "function" then
            rxp.ClearQuestCache()
        end
    elseif headlessTickCount % 8 == 7 then
        refreshPendingStepElements(rxp, false)
    elseif headlessTickCount % 16 == 3 then
        local inactive = rxp.updateInactiveQuest
        if type(inactive) == "table" and #inactive > 0 and type(rxp.UpdateQuestCompletionData) == "function" then
            local n = math.min(3, #inactive)
            for i = 1, n do
                rxp.UpdateQuestCompletionData(inactive[i])
            end
            for i = n, 1, -1 do
                table.remove(inactive, i)
            end
        end
    end
end

local function replaceLegacyTicker(rxp)
    if type(rxp.tickers) ~= "table" then
        return
    end
    if rxp.tickers.legacy and rxp.tickers.legacy ~= headlessTicker
        and type(rxp.tickers.legacy.Cancel) == "function"
    then
        pcall(rxp.tickers.legacy.Cancel, rxp.tickers.legacy)
        rxp.tickers.legacy = nil
    end
    rxp.tickers.SetupTickerLoops = NOOP
    rxp.LegacyUpdateLoop = NOOP

    if headlessTicker then
        rxp.tickers.legacy = headlessTicker
        return
    end
    if not (C_Timer and C_Timer.NewTicker) then
        return
    end

    local function headlessTick()
        if not Killer.inWorld or inHeadlessTick then
            return
        end
        if ns.db and ns.db.enabled ~= false and rxp.isHidden then
            rxp.isHidden = false
        end
        if rxp.isHidden then
            return
        end
        inHeadlessTick = true
        local ok, err = pcall(runHeadlessBody, rxp)
        inHeadlessTick = false
        if not ok and err ~= lastTickError then
            lastTickError = err
            ns.Print("Tick error: " .. tostring(err))
        end
    end

    headlessTicker = C_Timer.NewTicker(0.15, headlessTick)
    rxp.tickers.legacy = headlessTicker
end

local function suppressV2UI(rxp)
    if type(rxp.v2) ~= "table" then
        return false
    end
    local wasEnabled = (type(rxp.v2.IsGuideWindowEnabled) == "function"
            and select(2, pcall(rxp.v2.IsGuideWindowEnabled, rxp.v2)) == true)
        or (type(rxp.v2.IsEnabled) == "function"
            and select(2, pcall(rxp.v2.IsEnabled, rxp.v2)) == true)
    rxp.v2.IsGuideWindowEnabled = FALSE_FN
    rxp.v2.IsEnabled = FALSE_FN
    rxp.v2.UpdateGuideWindow = NOOP
    rxp.v2.UpdateActiveStepsFrame = function(_, steps)
        broadcastOwnSteps(rxp, steps)
    end
    rxp.v2.UpdateActivePartyStepsFrame = function(_, encodedPayload, player)
        Killer.OnPartyStepPayload(encodedPayload, player)
    end
    rxp.v2.HideUnusedActiveStepFrames = function()
        Killer.PrunePartyMembers()
    end
    rxp.v2.SetActiveStepsFrameAnchor = NOOP
    if type(rxp.v2.ClearActiveStepEventWatchers) == "function" then
        pcall(rxp.v2.ClearActiveStepEventWatchers, rxp.v2)
    end
    if rxp.v2.events then
        silenceModule(rxp.v2.events)
        rxp.v2.events.Trigger = function(_, key, arg1, arg2)
            if key ~= "UpdateActiveSteps" or type(arg2) ~= "string" then
                return
            end
            local myName = (rxp.player and rxp.player.name) or (UnitName and UnitName("player"))
            if myName and (arg2 == myName or shortNameOf(arg2) == shortNameOf(myName)) then
                broadcastOwnSteps(rxp, arg1)
            else
                Killer.OnPartyStepPayload(arg1, arg2)
            end
        end
    end
    local v2win = _G.RXPV2GuideWindow
    if v2win then
        hideFrameHard(v2win.frame or v2win)
    end
    local v2party = _G.RXPActivePartyStepsFrame
    if v2party then
        hideFrameHard(v2party.frame or v2party)
    end
    if type(rxp.v2.GetGuideWindow) == "function" then
        local ok, gw = pcall(rxp.v2.GetGuideWindow, rxp.v2)
        if ok and gw then
            hideFrameHard(gw.frame or gw)
        end
    end
    if rxp.v2.state then
        if rxp.v2.state.guideWindow then
            hideFrameHard(rxp.v2.state.guideWindow.frame or rxp.v2.state.guideWindow)
        end
        if rxp.v2.state.activePartyStepFrame then
            hideFrameHard(rxp.v2.state.activePartyStepFrame.frame or rxp.v2.state.activePartyStepFrame)
        end
        -- Import any party step payloads buffered before BestedXP attached.
        if type(rxp.v2.state.player) == "table" and not isCommsKilled() then
            local myName = (rxp.player and rxp.player.name) or (UnitName and UnitName("player"))
            for player, pdata in pairs(rxp.v2.state.player) do
                if type(player) == "string" and player ~= myName and type(pdata) == "table" then
                    if pdata.pendingActivePartySteps then
                        Killer.OnPartyStepPayload(pdata.pendingActivePartySteps, player, pdata.pendingActivePartyPayload)
                    elseif type(pdata.pendingActivePartyPayload) == "string" then
                        Killer.OnPartyStepPayload(pdata.pendingActivePartyPayload, player)
                    end
                end
            end
        end
    end
    return wasEnabled
end

local function suppressItemAndArrowUI(rxp)
    -- Kill RXP's ActiveItemFrame UI and reroute updates to BestedXP.Items.
    if rxp.activeItemWindow then
        hideFrameHard(rxp.activeItemWindow.frame or rxp.activeItemWindow)
    end
    if _G.RXPItemFrame then
        hideFrameHard(_G.RXPItemFrame)
    end
    rxp.UpdateItemFrame = function()
        if _G.RXPItemFrame and _G.RXPItemFrame.Hide then
            _G.RXPItemFrame:Hide()
        end
        if rxp.activeItemWindow and rxp.activeItemWindow.Hide then
            rxp.activeItemWindow:Hide()
        end
        Killer.RequestRefresh(false, true, false, false)
    end

    -- Kill RXP's unthrottled per-frame DrawArrow OnUpdate completely.
    -- Keep UpdateArrowData & UpdateGotoSteps running so RXP still computes
    -- af.element, af.wrongContinent, and waypoint arrival triggers!
    local af = rxp.arrowFrame
    if af then
        if af.SetScript then
            af:SetScript("OnUpdate", nil)
        end
        af:SetAlpha(0)
        af:EnableMouse(false)
        if af.texture and af.texture.Hide then
            af.texture:Hide()
        end
        if af.text and af.text.Hide then
            af.text:Hide()
        end
        if af.SetClampedToScreen then
            af:SetClampedToScreen(false)
        end
        if af.ClearAllPoints and UIParent then
            af:ClearAllPoints()
            af:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 20000, -20000)
        end
    end
    rxp.SetupArrow = function()
        if rxp.arrowFrame and rxp.arrowFrame.SetScript then
            rxp.arrowFrame:SetScript("OnUpdate", nil)
        end
        Killer.RequestRefresh(false, false, true, false)
    end
    rxp.DrawArrow = NOOP

    if type(rxp.UpdateArrowData) == "function" and not rxp._bxpArrowHooked then
        rxp._bxpArrowHooked = true
        local origUpdateArrow = rxp.UpdateArrowData
        rxp.UpdateArrowData = function(...)
            local res = origUpdateArrow(...)
            if rxp.arrowFrame then
                rxp.arrowFrame:SetAlpha(0)
                if rxp.arrowFrame.SetScript then
                    rxp.arrowFrame:SetScript("OnUpdate", nil)
                end
            end
            Killer.RequestRefresh(false, false, true, false)
            return res
        end
    end

    -- Hook SetStep & LoadGuide so BestedXP always refreshes cleanly.
    if type(rxp.SetStep) == "function" and not rxp._bxpSetStepHooked then
        rxp._bxpSetStepHooked = true
        local origSetStep = rxp.SetStep
        rxp.SetStep = function(...)
            local res = origSetStep(...)
            Killer.RequestRefresh(true, true, true, false)
            return res
        end
    end

    if type(rxp.LoadGuide) == "function" and not rxp._bxpLoadGuideHooked then
        rxp._bxpLoadGuideHooked = true
        local origLoadGuide = rxp.LoadGuide
        rxp.LoadGuide = function(...)
            local res = origLoadGuide(...)
            onGuideLoaded(rxp)
            return res
        end
    end
end

-- 2. Sidecar Module Killer --------------------------------------------------

local function recordKilled(name)
    if not Killer.killedModules[name] then
        Killer.killedModules[name] = true
        Killer.killedCount = Killer.killedCount + 1
    end
end

-- Hide the native window independently of the optional automation module.
-- Hiding its parent also removes the secure buttons from hit testing.
local nativeTargetFrame, nativeSuppressed, nativePending
local function hideNativeTargets(frame)
    if not nativeSuppressed or frame ~= nativeTargetFrame then return end
    if InCombatLockdown() then
        nativePending = true
    elseif frame:IsShown() then
        frame:Hide()
    end
end

function Killer.SyncTargetWindow()
    local rxp = Killer.GetRXP()
    local t = rxp and rxp.targeting
    local window = t and (t.activeTargetWindow or t.activeTargetFrame)
    local frame = (window and (window.frame or window)) or _G.RXPTargetFrame
    if not frame then return end
    local suppress = Killer.killedModules.Targeting or ns.db.showTargets
    if InCombatLockdown() then
        nativePending = true
        return
    end
    nativePending = false
    local restore = nativeSuppressed and not suppress
    nativeSuppressed = suppress
    if frame ~= nativeTargetFrame then
        nativeTargetFrame = frame
        frame:HookScript("OnShow", hideNativeTargets)
    end
    if suppress then
        hideNativeTargets(frame)
    elseif restore and t and t.UpdateTargetFrame then
        t:UpdateTargetFrame()
    end
end

function Killer.OnTargetCombatEnd()
    if nativePending then Killer.SyncTargetWindow() end
end

function Killer.ApplyModuleKills(rxp)
    rxp = rxp or Killer.GetRXP()
    if not rxp then
        return 0
    end
    local cfg = (ns.db and ns.db.killModules) or ns.DEFAULTS.killModules

    -- Targeting (C_Timer.NewTicker proximity unitscan + nameplate/mouseover events)
    if cfg.targeting and rxp.targeting then
        local t = rxp.targeting
        if t.ticker and type(t.ticker.Cancel) == "function" then
            pcall(t.ticker.Cancel, t.ticker)
            t.ticker = nil
        end
        silenceModule(t)
        -- RXP schedules this when a parent objective adds/removes targets
        -- without changing steps. Re-read active elements on the next flush.
        t.UpdateUnitList = function()
            if ns.db and ns.db.showTargets then
                Killer.RequestRefresh(true)
            end
        end
        t.UpdateEnemyList = NOOP
        t.UpdateTargetList = NOOP
        t.CheckNameplates = NOOP
        t.CheckTargetProximity = NOOP
        t.UpdateTargetFrame = NOOP
        -- Restore Blizzard's ADDON_ACTION_FORBIDDEN handler if RXP unregistered it.
        if UIParent and UIParent.RegisterEvent then
            pcall(UIParent.RegisterEvent, UIParent, "ADDON_ACTION_FORBIDDEN")
        end
        recordKilled("Targeting")
    end
    Killer.SyncTargetWindow()

    -- InventoryManager (BAG_UPDATE_DELAYED, LOOT_READY, MERCHANT_SHOW, DeleteJunk OnUpdate)
    if cfg.inventory and rxp.inventoryManager then
        local inv = rxp.inventoryManager
        silenceModule(inv)
        if inv.DeleteJunkFrame then
            hideFrameHard(inv.DeleteJunkFrame)
        end
        inv.IsFeatureEnabled = FALSE_FN
        inv.OpenItems = NOOP
        inv.UpdateBagList = NOOP
        recordKilled("InventoryManager")
    end

    -- ItemUpgrades + Auction House scanner
    if cfg.itemUpgrades and rxp.itemUpgrades then
        silenceModule(rxp.itemUpgrades)
        if rxp.itemUpgrades.AH then
            silenceModule(rxp.itemUpgrades.AH)
        end
        recordKilled("ItemUpgrades")
    end

    -- LevelingTracker (XP/inspect/time-played tracking + splits UI)
    if cfg.levelingTracker and rxp.tracker then
        silenceModule(rxp.tracker)
        if rxp.tracker.window then
            hideFrameHard(rxp.tracker.window.frame or rxp.tracker.window)
        end
        recordKilled("LevelingTracker")
    end

    -- Communications (party sync / XP broadcasts; preserve PrettyPrint/PrettyDebug)
    if cfg.communications and rxp.comms then
        silenceModule(rxp.comms)
        rxp.comms.PrettyDebug = NOOP
        rxp.comms.AnnounceStepEvent = NOOP
        rxp.comms.SendStepUpdate = NOOP
        Killer.ClearPartyMembers()
        recordKilled("Communications")
    elseif rxp.comms and type(rxp.comms.HandleAnnounce) == "function" and not rxp.comms._bxpAnnounceHooked then
        rxp.comms._bxpAnnounceHooked = true
        local origAnnounce = rxp.comms.HandleAnnounce
        rxp.comms.HandleAnnounce = function(self, data, ...)
            if type(data) == "table" and type(data.player) == "table" and type(data.player.name) == "string" then
                local key = shortNameOf(data.player.name)
                if key then
                    local meta = announcedMeta[key]
                    if not meta then
                        meta = {}
                        announcedMeta[key] = meta
                    end
                    if type(data.player.class) == "string" then
                        meta.class = data.player.class
                    end
                    if type(data.guide) == "table" and type(data.guide.name) == "string" then
                        meta.guideName = data.guide.name
                    end
                    local existing = partyMembers[key]
                    if existing then
                        local changed = false
                        if meta.class and existing.class ~= meta.class then
                            existing.class = meta.class
                            changed = true
                        end
                        if meta.guideName and existing.guideName ~= meta.guideName then
                            existing.guideName = meta.guideName
                            changed = true
                        end
                        if changed then
                            Killer.RequestRefresh(false, false, false, false, true)
                        end
                    end
                end
            end
            return origAnnounce(self, data, ...)
        end
    end

    -- Talents guide overlay
    if cfg.talents and rxp.talents then
        silenceModule(rxp.talents)
        recordKilled("Talents")
    end

    -- Tips (PLAYER_STARTED_MOVING, ACTIONBAR_SLOT_CHANGED, UNIT_INVENTORY_CHANGED, MIRROR_TIMER)
    if cfg.tips and rxp.tips then
        silenceModule(rxp.tips)
        rxp.tips.EnableDangerWarning = NOOP
        rxp.tips.ShowTips = NOOP
        recordKilled("Tips")
    end

    -- CptStadicsVendorTreasures (addon.VendorTreasures capital V)
    if cfg.vendorTreasures then
        local vt = rxp.VendorTreasures or rxp.vendorTreasures
            or (type(rxp.GetModule) == "function" and select(2, pcall(rxp.GetModule, rxp, "VendorTreasures", true)))
        if type(vt) == "table" then
            silenceModule(vt)
            recordKilled("VendorTreasures")
        end
    end

    return Killer.killedCount
end

-- Attach entrypoint ---------------------------------------------------------

function Killer.Attach()
    local rxp = Killer.GetRXP()
    if not rxp then
        return false
    end

    Killer.uiSuppressed = true
    local v2WasEnabled = suppressV2UI(rxp)
    suppressLegacyFrame(rxp)
    suppressItemAndArrowUI(rxp)
    replaceLegacyTicker(rxp)
    Killer.ApplyModuleKills(rxp)

    local needsRebind = v2WasEnabled
    if not needsRebind and rxp.RXPFrame and type(rxp.RXPFrame.activeSteps) == "table" then
        local firstStep = rxp.RXPFrame.activeSteps[1]
        local firstEl = firstStep and firstStep.elements and firstStep.elements[1]
        if firstEl and not firstEl.frame then
            needsRebind = true
        end
    end
    if needsRebind and rxp.currentGuide and not rxp.currentGuide.empty then
        local st = Killer.GetState()
        if st and st.currentStep and st.totalSteps > 0 then
            Killer.SetStep(st.currentStep)
        end
    end

    if not Killer.attached then
        Killer.attached = true
        -- Also listen to RXP's AceEvent messages if available.
        if type(rxp.RegisterMessage) == "function" then
            local function onStepMsg()
                Killer.RequestRefresh(true, true, true, false)
            end
            pcall(rxp.RegisterMessage, rxp, "RXP_STEP_ACTIVATED", onStepMsg)
            pcall(rxp.RegisterMessage, rxp, "RXP_STEP_COMPLETE", function()
                if ns.db and ns.db.stepSound and _G.PlaySound then
                    local kit = _G.SOUNDKIT and (_G.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or _G.SOUNDKIT.IG_QUEST_LIST_OPEN)
                    if kit then
                        pcall(_G.PlaySound, kit)
                    end
                end
                Killer.RequestRefresh(true, true, true, false)
            end)
            pcall(rxp.RegisterMessage, rxp, "RXP_GUIDE_LOADED", function()
                ns.ClearTextCache()
                Killer.RequestRefresh(true, true, true, true)
            end)
        end
    end

    Killer.RequestRefresh(true, true, true, true)
    return true
end

-- Read-only Bridge helpers for UI modules -----------------------------------

local stateOut = {}

function Killer.GetState()
    local rxp = Killer.GetRXP()
    if not rxp then
        return nil
    end
    local guide = rxp.currentGuide
    stateOut.rxp = rxp
    stateOut.guide = guide
    stateOut.activeSteps = rxp.RXPFrame and rxp.RXPFrame.activeSteps or nil
    stateOut.currentStep = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress(guide))
        or (_G.RXPCData and _G.RXPCData.currentStep)
        or 1
    stateOut.totalSteps = (guide and guide.steps and #guide.steps) or 0
    stateOut.replaceNpcIds = rxp.ReplaceNpcIds
    return stateOut
end

function Killer.IsPartySyncEnabled()
    if isCommsKilled() then
        return false
    end
    if ns.db and ns.db.showPartySteps == false then
        return false
    end
    if IsInRaid and IsInRaid() then
        return false
    end
    return true
end

function Killer.HasPartyMembers()
    for _ in pairs(partyMembers) do
        return true
    end
    return false
end

function Killer.ClearPartyMembers()
    local hadAny = false
    for k in pairs(partyMembers) do
        partyMembers[k] = nil
        hadAny = true
    end
    for i = 1, #partyListOut do
        partyListOut[i] = nil
    end
    lastBroadcastPayload = nil
    if hadAny then
        Killer.RequestRefresh(false, false, false, false, true)
    end
end

function Killer.PrunePartyMembers()
    if (IsInRaid and IsInRaid()) or (GetNumGroupMembers and GetNumGroupMembers() <= 1) then
        Killer.ClearPartyMembers()
        return
    end
    local rosterUnits = {}
    local rosterClass = {}
    if UnitName then
        for i = 1, 4 do
            local unit = "party" .. i
            local uName = UnitName(unit)
            local sk = shortNameOf(uName)
            if sk then
                rosterUnits[sk] = unit
                rosterClass[sk] = (UnitClassBase and UnitClassBase(unit))
                    or (UnitClass and select(2, UnitClass(unit)))
                    or nil
            end
        end
    end
    local changed = false
    for k, entry in pairs(partyMembers) do
        if UnitName and not rosterUnits[k] then
            partyMembers[k] = nil
            changed = true
        else
            local newUnit = rosterUnits[k]
            local newClass = rosterClass[k]
            if newUnit and entry.unit ~= newUnit then
                entry.unit = newUnit
                changed = true
            end
            if newClass and entry.class ~= newClass then
                entry.class = newClass
                changed = true
            end
        end
    end
    if changed then
        Killer.RequestRefresh(false, false, false, false, true)
    end
end

function Killer.OnPartyStepPayload(payload, sender, rawEncoded)
    if isCommsKilled() then
        return false
    end
    if IsInRaid and IsInRaid() then
        Killer.ClearPartyMembers()
        return false
    end
    local shortName = shortNameOf(sender)
    if not shortName then
        return false
    end
    local rxp = Killer.GetRXP()
    local myName = (rxp and rxp.player and rxp.player.name) or (UnitName and UnitName("player"))
    if myName and (sender == myName or shortName == shortNameOf(myName)) then
        return false
    end

    local entry = partyMembers[shortName]
    local encodedStr = type(payload) == "string" and payload or (type(rawEncoded) == "string" and rawEncoded or nil)
    if encodedStr and entry and entry.encodedPayload == encodedStr then
        return false
    end

    local steps
    if type(payload) == "table" then
        steps = payload
    elseif type(payload) == "string" and rxp and rxp.v2 and type(rxp.v2.DecodePlayerActiveSteps) == "function" then
        local ok, decoded = pcall(rxp.v2.DecodePlayerActiveSteps, rxp.v2, payload)
        if ok and type(decoded) == "table" then
            steps = decoded
        end
    end
    if type(steps) ~= "table" or #steps == 0 then
        return false
    end

    local primaryStep, primaryTitle, primaryStepId = ns.PartyPrimaryStep(steps)
    local unit, unitClass = findPartyUnit(sender)
    local meta = announcedMeta[shortName]
    local rxpPlayer = rxp and rxp.comms and rxp.comms.players and (rxp.comms.players[sender] or rxp.comms.players[shortName])

    if not entry then
        entry = {}
        partyMembers[shortName] = entry
    end
    entry.name = sender
    entry.shortName = shortName
    entry.encodedPayload = encodedStr
    entry.steps = steps
    entry.primaryStep = primaryStep
    entry.primaryTitle = primaryTitle
    entry.primaryStepId = primaryStepId
    entry.unit = unit or entry.unit
    entry.class = unitClass or (meta and meta.class) or (rxpPlayer and rxpPlayer.class) or entry.class
    entry.guideName = (meta and meta.guideName) or entry.guideName
    entry.updatedAt = GetTime and GetTime() or 0

    Killer.RequestRefresh(false, false, false, false, true)
    return true
end

local function sortPartyMembers(a, b)
    return (a.shortName or "") < (b.shortName or "")
end

local function extractDebugStepText(step, fallback)
    if type(step) == "table" and type(step.elements) == "table" then
        local lines = {}
        for i = 1, #step.elements do
            local el = step.elements[i]
            if el and not el.hideTooltip then
                local raw = el.text
                if type(raw) ~= "string" or raw == "" or raw == " " then
                    raw = el.rawtext or el.tooltipText
                end
                if type(raw) == "string" and raw ~= "" and raw ~= " " then
                    lines[#lines + 1] = raw
                    if #lines >= 3 then
                        break
                    end
                end
            end
        end
        if #lines > 0 then
            return table.concat(lines, "\n")
        end
    end
    if type(step) == "table" and type(step.title) == "string" and step.title ~= "" then
        return step.title
    end
    return fallback
end

local function buildDebugPartyMembers()
    local state = Killer.GetState()
    local guide = state and state.guide
    local steps = guide and type(guide.steps) == "table" and guide.steps or nil
    local guideName = (guide and (guide.name or guide.displayname)) or "Demo Guide"
    local total = (steps and #steps > 0 and #steps) or (state and state.totalSteps and state.totalSteps > 0 and state.totalSteps) or 20
    local cur = (state and state.currentStep and state.currentStep > 0) and state.currentStep or 1

    -- Prefer the actual active non-sticky step index if available.
    local activeStepObj = steps and steps[cur] or nil
    local activeSteps = state and state.activeSteps
    if type(activeSteps) == "table" then
        for i = #activeSteps, 1, -1 do
            local st = activeSteps[i]
            if st and not st.sticky and not st.hidewindow and not st.hidetip and type(st.index) == "number" then
                cur = st.index
                activeStepObj = st
                break
            end
        end
    end

    if debugCacheGuide == guideName and debugCacheCur == cur and debugCacheTotal == total and debugPartyOut[1] then
        return debugPartyOut, 3
    end
    debugCacheGuide, debugCacheCur, debugCacheTotal = guideName, cur, total

    local playerLevel = UnitLevel and UnitLevel("player") or nil
    local stepSkip = _G.RXPCData and _G.RXPCData.stepSkip or nil

    -- Pick a real visible upcoming step (prefer 2nd visible upcoming step, fallback to 1st)
    local aheadStep = math.min(total, cur + 2)
    local aheadObj = steps and steps[aheadStep] or nil
    if steps then
        local found = 0
        for sIdx = cur + 1, #steps do
            if ns.IsUpcomingStepVisible(steps[sIdx], playerLevel, stepSkip) then
                found = found + 1
                aheadStep = sIdx
                aheadObj = steps[sIdx]
                if found >= 2 then
                    break
                end
            end
        end
    end

    -- Pick a real step behind the player (or far ahead if near step 1)
    local offStep = cur > 2 and (cur - 2) or math.min(total, cur + 10)
    local offObj = steps and steps[offStep] or nil
    local offSameGuide = cur > 2
    if steps and cur > 1 then
        for sIdx = cur - 1, 1, -1 do
            local st = steps[sIdx]
            if st and not st.hidetip and not st.hidewindow then
                offStep = sIdx
                offObj = st
                offSameGuide = true
                if (cur - sIdx) >= 2 then
                    break
                end
            end
        end
    end

    local curTitle = (activeStepObj and type(activeStepObj.title) == "string" and activeStepObj.title ~= "" and activeStepObj.title)
        or ("Step " .. tostring(cur))
    local curText = extractDebugStepText(activeStepObj, "Current guide objective (5/8)")
    local stickyObj = steps and cur > 1 and steps[cur - 1] or nil
    local stickyText = extractDebugStepText(stickyObj, "Bonus side objective (3/5)")

    local m1 = debugPartyOut[1] or {}
    m1.name = "Tharok"
    m1.shortName = "Tharok"
    m1.class = "WARRIOR"
    m1.unit = "player"
    m1.guideName = guideName
    m1.primaryStep = cur
    m1.primaryTitle = activeStepObj and activeStepObj.title or nil
    m1.primaryStepId = activeStepObj and activeStepObj.stepId or nil
    m1.steps = {
        {
            index = math.max(1, cur - 1),
            sticky = true,
            title = "Sticky Objective",
            text = stickyText,
        },
        {
            index = cur,
            stepId = activeStepObj and activeStepObj.stepId or nil,
            sticky = false,
            title = curTitle,
            text = curText,
        },
    }
    debugPartyOut[1] = m1

    local aheadTitle = (aheadObj and type(aheadObj.title) == "string" and aheadObj.title ~= "" and aheadObj.title)
        or ("Step " .. tostring(aheadStep))
    local aheadText = extractDebugStepText(aheadObj, "Upcoming guide objective")

    local m2 = debugPartyOut[2] or {}
    m2.name = "Lyra"
    m2.shortName = "Lyra"
    m2.class = "MAGE"
    m2.unit = nil
    m2.guideName = guideName
    m2.primaryStep = aheadStep
    m2.primaryTitle = aheadObj and aheadObj.title or nil
    m2.primaryStepId = aheadObj and aheadObj.stepId or nil
    m2.steps = {
        {
            index = aheadStep,
            stepId = aheadObj and aheadObj.stepId or nil,
            sticky = false,
            title = aheadTitle,
            text = aheadText,
        },
    }
    debugPartyOut[2] = m2

    local offTitle = (offObj and type(offObj.title) == "string" and offObj.title ~= "" and offObj.title)
        or ("Step " .. tostring(offStep))
    local offText = extractDebugStepText(offObj, "Earlier guide objective (2/8)")

    local m3 = debugPartyOut[3] or {}
    m3.name = "Bram"
    m3.shortName = "Bram"
    m3.class = "PRIEST"
    m3.unit = nil
    m3.guideName = offSameGuide and guideName or "Other Guide"
    m3.primaryStep = offStep
    m3.primaryTitle = offObj and offObj.title or nil
    m3.primaryStepId = offSameGuide and offObj and offObj.stepId or nil
    m3.steps = {
        {
            index = offStep,
            stepId = offSameGuide and offObj and offObj.stepId or nil,
            sticky = false,
            title = offTitle,
            text = offText,
        },
    }
    debugPartyOut[3] = m3

    return debugPartyOut, 3
end

function Killer.IsDebugPartyActive()
    return debugPartyActive == true
end

function Killer.SetDebugParty(enabled)
    local nextVal = enabled == true
    if debugPartyActive == nextVal then
        return debugPartyActive
    end
    debugPartyActive = nextVal
    Killer.RequestRefresh(false, false, false, false, true)
    return debugPartyActive
end

function Killer.ToggleDebugParty()
    return Killer.SetDebugParty(not debugPartyActive)
end

function Killer.GetPartyMembers()
    if debugPartyActive and (not ns.db or ns.db.showPartySteps ~= false) then
        return buildDebugPartyMembers()
    end
    local n = 0
    if Killer.IsPartySyncEnabled() then
        for _, entry in pairs(partyMembers) do
            if entry and type(entry.steps) == "table" and #entry.steps > 0 then
                n = n + 1
                partyListOut[n] = entry
            end
        end
    end
    for i = n + 1, #partyListOut do
        partyListOut[i] = nil
    end
    if n > 1 then
        table.sort(partyListOut, sortPartyMembers)
    end
    return partyListOut, n
end

function Killer.ToggleElement(element)
    local rxp = Killer.GetRXP()
    if not (rxp and element) then
        return
    end
    manualHoldStep = nil
    local nextSkip = not (element.completed or element.skip)
    if nextSkip and type(element.OnComplete) == "function" and not element.skip then
        pcall(element.OnComplete, element)
    end
    element.skip = nextSkip
    if not nextSkip then
        element.completed = false
    end
    rxp.updateSteps = true
    if type(rxp.UpdateStepCompletion) == "function" then
        pcall(rxp.UpdateStepCompletion)
    end
    if rxp.loadNextStep and type(rxp.SetStep) == "function" then
        rxp.loadNextStep = false
        rxp.updateBottomFrame = false
        rxp.questAutoAccept = true
        local cur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress()) or 1
        pcall(rxp.SetStep, cur + 1)
    end
    if type(rxp.UpdateMap) == "function" then
        pcall(rxp.UpdateMap)
    end
    Killer.RequestRefresh(true, true, true, false)
end

local function resetStepForManualVisit(step, stepIndex, clearSkips)
    if not step then
        return
    end
    step.completed = nil
    if _G.RXPCData and type(_G.RXPCData.stepSkip) == "table" and stepIndex then
        _G.RXPCData.stepSkip[stepIndex] = nil
    end
    if clearSkips and type(step.elements) == "table" then
        for i = 1, #step.elements do
            local el = step.elements[i]
            if el then
                el.skip = nil
            end
        end
    end
end

function Killer.SetStep(stepIndex, holdIfCompleted)
    local rxp = Killer.GetRXP()
    if not (rxp and rxp.currentGuide and rxp.currentGuide.steps) then
        return
    end
    local steps = rxp.currentGuide.steps
    local total = #steps
    if total == 0 then
        return
    end
    local target = ns.Clamp(stepIndex, 1, total)
    resetStepForManualVisit(steps[target], target, holdIfCompleted == true)
    if holdIfCompleted then
        manualHoldStep = target
    else
        manualHoldStep = nil
    end
    if type(rxp.SetStep) == "function" then
        pcall(rxp.SetStep, target)
    end
    if holdIfCompleted then
        rxp.loadNextStep = false
        local done, checkTotal = ns.StepProgress(steps[target])
        if checkTotal == 0 or done >= checkTotal then
            rxp.updateSteps = false
            manualHoldStep = target
        else
            manualHoldStep = nil
        end
    end
    Killer.RequestRefresh(true, true, true, false)
end

function Killer.StepDelta(delta)
    local state = Killer.GetState()
    if not state or not state.guide or state.totalSteps == 0 then
        return
    end
    local rxp = state.rxp
    local steps = state.guide.steps
    local cur = state.currentStep or 1
    local playerLevel = UnitLevel and UnitLevel("player") or nil
    local goingBack = (tonumber(delta) or 0) < 0

    local target = ns.FindAdjacentStep(steps, cur, delta, playerLevel)
    if not target then
        return
    end

    if goingBack then
        -- If RXP's SetStep bounces forward (e.g. unfulfilled #requires),
        -- walk backwards until we actually land on an earlier step.
        local attempts = 0
        while target >= 1 and attempts < 20 do
            attempts = attempts + 1
            Killer.SetStep(target, true)
            local afterCur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress(state.guide))
                or (_G.RXPCData and _G.RXPCData.currentStep)
                or target
            if afterCur <= target or target <= 1 then
                break
            end
            local prevTarget = ns.FindAdjacentStep(steps, target, -1, playerLevel)
            if not prevTarget or prevTarget >= target then
                break
            end
            target = prevTarget
        end
    else
        Killer.SetStep(target, false)
    end
end

function Killer.SkipCurrentStep()
    local state = Killer.GetState()
    if not state or not state.guide or state.totalSteps == 0 then
        return
    end
    manualHoldStep = nil
    local step = state.guide.steps and state.guide.steps[state.currentStep]
    if step and type(step.elements) == "table" then
        for i = 1, #step.elements do
            local el = step.elements[i]
            if el and not el.textOnly then
                el.skip = true
            end
        end
    end
    Killer.SetStep((state.currentStep or 1) + 1)
end

function Killer.DismissStickyStep(step)
    local rxp = Killer.GetRXP()
    if not (rxp and step and step.index) then
        return
    end
    if _G.RXPCData and type(_G.RXPCData.stepSkip) == "table" then
        _G.RXPCData.stepSkip[step.index] = true
    end
    if type(step.elements) == "table" then
        for i = 1, #step.elements do
            local el = step.elements[i]
            if el and not el.textOnly then
                el.skip = true
            end
        end
    end
    step.active = nil
    local cur = (type(rxp.GetGuideProgress) == "function" and rxp.GetGuideProgress()) or 1
    if type(rxp.SetStep) == "function" then
        pcall(rxp.SetStep, cur)
    end
    Killer.RequestRefresh(true, true, true, false)
end

function Killer.SkipActiveWaypoint()
    local rxp = Killer.GetRXP()
    local af = rxp and rxp.arrowFrame
    local el = af and af.element
    if not (rxp and el) then
        return false
    end
    el.skip = true
    if not el.textOnly then
        el.completed = true
    end
    if _G.RXPCData and type(_G.RXPCData.completedWaypoints) == "table" and el.wpHash and el.step then
        local key = el.step.index or "tip"
        _G.RXPCData.completedWaypoints[key] = _G.RXPCData.completedWaypoints[key] or {}
        _G.RXPCData.completedWaypoints[key][el.wpHash] = true
    end
    rxp.updateSteps = true
    if type(rxp.UpdateMap) == "function" then
        pcall(rxp.UpdateMap)
    end
    Killer.RequestRefresh(true, false, true, false)
    return true
end

function Killer.ListGuides()
    local rxp = Killer.GetRXP()
    local out = {}
    if not rxp then
        return out
    end
    local seen = {}
    local function pushGuide(guide)
        if type(guide) ~= "table" or guide.empty or guide.disabled then
            return
        end
        local key = guide.key or ((guide.group or "") .. "|" .. (guide.name or ""))
        if seen[key] then
            return
        end
        seen[key] = true
        local displayName = guide.displayname or guide.name or "Untitled"
        if type(rxp.GetGuideName) == "function" then
            local ok, n = pcall(rxp.GetGuideName, guide)
            if ok and type(n) == "string" and n ~= "" then
                displayName = n
            end
        end
        out[#out + 1] = {
            key = key,
            group = guide.group or "Guides",
            subgroup = guide.subgroup,
            name = guide.name or displayName,
            displayName = displayName,
            guide = guide,
        }
    end

    if type(rxp.guides) == "table" then
        for i = 1, #rxp.guides do
            pushGuide(rxp.guides[i])
        end
        for _, g in pairs(rxp.guides) do
            pushGuide(g)
        end
    end
    if type(rxp.guideList) == "table" then
        for groupName, groupTbl in pairs(rxp.guideList) do
            if type(groupTbl) == "table" then
                for guideName, entry in pairs(groupTbl) do
                    -- Skip RXP internal metadata keys (names_, weight_, sorted_, etc.)
                    if type(guideName) == "string" and guideName:sub(-1) ~= "_" then
                        if type(entry) == "string" and type(rxp.guides) == "table" then
                            pushGuide(rxp.guides[entry])
                        elseif type(entry) == "table" and (type(entry.name) == "string" or type(entry.key) == "string" or type(entry.steps) == "table") then
                            if not entry.group then entry.group = groupName end
                            if not entry.name then entry.name = guideName end
                            pushGuide(entry)
                        end
                    end
                end
            end
        end
    end

    table.sort(out, function(a, b)
        if a.group ~= b.group then
            return a.group < b.group
        end
        return a.displayName < b.displayName
    end)
    return out
end

function Killer.LoadGuide(entry)
    local rxp = Killer.GetRXP()
    if not (rxp and entry) then
        return false
    end
    if type(rxp.LoadGuideTable) == "function" and entry.group and entry.name then
        local ok = pcall(rxp.LoadGuideTable, rxp, entry.group, entry.name)
        if ok then
            onGuideLoaded(rxp)
            return true
        end
    end
    if type(rxp.LoadGuide) == "function" and entry.guide then
        local ok = pcall(rxp.LoadGuide, rxp, entry.guide)
        if ok then
            onGuideLoaded(rxp)
            return true
        end
    end
    return false
end

function Killer.PerfSummary()
    local names = {}
    for name in pairs(Killer.killedModules) do
        names[#names + 1] = name
    end
    table.sort(names)
    local memKB = 0
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
        memKB = GetAddOnMemoryUsage(ns.ADDON) or 0
    end
    return {
        attached = Killer.attached,
        uiSuppressed = Killer.uiSuppressed,
        inWorld = Killer.inWorld,
        tickerAlive = headlessTicker ~= nil and headlessTickCount or 0,
        lastError = lastTickError,
        killed = names,
        killedCount = #names,
        memoryKB = memKB,
    }
end
