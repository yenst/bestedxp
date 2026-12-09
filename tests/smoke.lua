-- Mocked WoW Forever (16001) + RXPGuides + EllesmereUI smoke tests for BestedXP.
-- Loads every file strictly in BestedXP.toc order.

local passed = 0
local function check(cond, msg)
    if not cond then
        error("SMOKE FAIL: " .. tostring(msg), 2)
    end
    passed = passed + 1
end

-- Minimal WoW Frame/Texture/FontString mock ---------------------------------

local allFrames = {}
local pendingTimers = {}
local inCombat = false

local function makeTexture()
    local t = { _shown = true, _alpha = 1, _rot = 0, _tex = nil }
    function t:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
    function t:SetTexture(path) self._tex = path end
    function t:GetTexture() return self._tex end
    function t:SetAtlas(a) self._atlas = a end
    function t:SetVertexColor(r, g, b, a) self._vc = { r, g, b, a } end
    function t:SetTexCoord(...) self._tc = { ... } end
    function t:SetRotation(r) self._rot = r; self._rotCalls = (self._rotCalls or 0) + 1 end
    function t:SetAllPoints() end
    function t:ClearAllPoints() end
    function t:SetPoint(...) end
    function t:SetSize(w, h) self._w, self._h = w, h end
    function t:SetWidth(w) self._w = w end
    function t:SetHeight(h) self._h = h end
    function t:GetWidth() return self._w or 16 end
    function t:GetHeight() return self._h or 16 end
    function t:Show() self._shown = true end
    function t:Hide() self._shown = false end
    function t:IsShown() return self._shown end
    function t:SetShown(v) self._shown = v == true end
    function t:SetSnapToPixelGrid() end
    function t:SetTexelSnappingBias() end
    return t
end

local function makeFontString()
    local fs = { _text = "", _shown = true, _w = 180 }
    function fs:SetFont(f, sz, fl) self._font, self._size, self._flags = f, sz, fl end
    function fs:GetFont() return self._font, self._size, self._flags end
    function fs:SetTextColor(r, g, b, a) self._color = { r, g, b, a } end
    function fs:SetJustifyH(j) self._jh = j end
    function fs:SetJustifyV(j) self._jv = j end
    function fs:SetWordWrap(v) self._wrap = v end
    function fs:SetShadowOffset() end
    function fs:SetShadowColor() end
    function fs:SetText(s) self._text = tostring(s or ""); self._setTextCalls = (self._setTextCalls or 0) + 1 end
    function fs:SetFormattedText(fmt, ...) self._text = string.format(fmt, ...); self._fmtCalls = (self._fmtCalls or 0) + 1 end
    function fs:GetText() return self._text end
    function fs:GetStringHeight() return 14 end
    function fs:GetStringWidth() return #self._text * 6 end
    function fs:SetWidth(w) self._w = w end
    function fs:ClearAllPoints() end
    function fs:SetPoint(...) end
    function fs:Show() self._shown = true end
    function fs:Hide() self._shown = false end
    function fs:IsShown() return self._shown end
    return fs
end

local function makeFrame(ftype, name, parent, template)
    local f = {
        _type = ftype,
        _name = name,
        _parent = parent,
        _template = template,
        _shown = true,
        _alpha = 1,
        _scale = 1,
        _w = 200,
        _h = 200,
        _scripts = {},
        _hooks = {},
        _events = {},
        _attrs = {},
        _points = {},
    }
    if name then
        _G[name] = f
    end
    function f:CreateTexture() return makeTexture() end
    function f:CreateFontString() return makeFontString() end
    function f:SetSize(w, h) self._w, self._h = w, h end
    function f:SetWidth(w) self._w = w end
    function f:SetHeight(h) self._h = h end
    function f:GetWidth() return self._w end
    function f:GetHeight() return self._h end
    function f:GetLeft() return 100 end
    function f:GetTop() return 600 end
    function f:GetBottom() return 600 - (self._h or 200) end
    function f:SetScale(s) self._scale = s end
    function f:GetScale() return self._scale end
    function f:GetEffectiveScale() return self._scale end
    function f:SetAlpha(a) self._alpha = a end
    function f:GetAlpha() return self._alpha end
    function f:SetFrameStrata(s) self._strata = s end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level or 1 end
    function f:SetClampedToScreen(v) self._clamped = v end
    function f:SetClipsChildren(v) self._clips = v end
    function f:SetMovable(v) self._movable = v end
    function f:EnableMouse(v) self._mouse = v end
    function f:EnableMouseWheel(v) self._wheel = v end
    function f:RegisterForDrag(...) self._drag = { ... } end
    function f:RegisterForClicks(...) self._clicks = { ... } end
    function f:StartMoving() end
    function f:StopMovingOrSizing() end
    function f:ClearAllPoints() self._points = {} end
    function f:SetPoint(p, rel, rp, x, y) self._points[1] = { p, rel, rp, x, y } end
    function f:GetPoint(i)
        local pt = self._points[i or 1]
        if pt then return pt[1], pt[2], pt[3], pt[4], pt[5] end
    end
    function f:SetAllPoints() end
    function f:GetParent() return self._parent end
    function f:Show()
        self._shown = true
        if self._scripts.OnShow then self._scripts.OnShow(self) end
        if self._hooks.OnShow then
            for i = 1, #self._hooks.OnShow do self._hooks.OnShow[i](self) end
        end
    end
    function f:Hide()
        self._shown = false
        if self._scripts.OnHide then self._scripts.OnHide(self) end
    end
    function f:IsShown() return self._shown end
    function f:SetShown(v) if v then self:Show() else self:Hide() end end
    function f:SetScript(ev, fn) self._scripts[ev] = fn end
    function f:GetScript(ev) return self._scripts[ev] end
    function f:HookScript(ev, fn)
        self._hooks[ev] = self._hooks[ev] or {}
        self._hooks[ev][#self._hooks[ev] + 1] = fn
    end
    function f:RegisterEvent(ev) self._events[ev] = true end
    function f:UnregisterEvent(ev) self._events[ev] = nil end
    function f:SetAttribute(k, v) self._attrs[k] = v end
    function f:GetAttribute(k) return self._attrs[k] end
    -- EditBox / Slider / Cooldown extras
    function f:SetAutoFocus() end
    function f:ClearFocus() end
    function f:SetFont(p, sz, fl) self._font, self._fontSize, self._fontFlags = p, sz, fl end
    function f:GetFont() return self._font, self._fontSize, self._fontFlags end
    function f:SetTextColor(r, g, b, a) self._textColor = { r, g, b, a } end
    function f:SetText(s) self._text = tostring(s or "") end
    function f:GetText() return self._text or "" end
    function f:SetOrientation() end
    function f:SetMinMaxValues(lo, hi) self._lo, self._hi = lo, hi end
    function f:SetValueStep(st) self._step = st end
    function f:SetObeyStepOnDrag() end
    function f:SetThumbTexture(t) self._thumb = t end
    function f:SetValue(v)
        self._val = v
        if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
    end
    function f:GetValue() return self._val or self._lo or 0 end
    function f:SetCooldown(start, dur) self._cdStart, self._cdDur = start, dur end
    function f:Clear() self._cdStart, self._cdDur = nil, nil end
    allFrames[#allFrames + 1] = f
    return f
end

-- WoW Globals ---------------------------------------------------------------

_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.UIParent = makeFrame("Frame", "UIParent")
_G.UIParent._h = 1080
_G.UIParent.GetTop = function() return 1080 end
_G.UIParent.GetBottom = function() return 0 end
_G.UISpecialFrames = {}
_G.UnitIsGhost = function() return false end
_G.UnitLevel = function() return 10 end
_G.RXPCData = { stepSkip = {}, completedWaypoints = {} }
_G.IsShiftKeyDown = function() return false end
_G.CreateFrame = makeFrame
_G.GetPhysicalScreenSize = function() return 1920, 1080 end
_G.GetCursorPosition = function() return 500, 500 end
_G.InCombatLockdown = function() return inCombat end
_G.GetPlayerFacing = function() return 0 end
_G.Enum = {
    AddOnProfilerMetric = {
        SessionAverageTime = 1,
        RecentAverageTime = 2,
        EncounterAverageTime = 3,
        PeakTime = 4,
        CountTimeOver5Ms = 5,
    },
}
_G.C_AddOnProfiler = {
    GetAddOnMetric = function(name, metric)
        if name == "RXPGuides" then
            return metric == 4 and 45.2 or 0.03
        end
        return metric == 4 and 1.2 or 0.0
    end,
}
_G.UpdateAddOnMemoryUsage = function() end
_G.GetAddOnMemoryUsage = function() return 42.5 end
_G.SlashCmdList = {}
_G.DEFAULT_CHAT_FRAME = { messages = {}, AddMessage = function(self, m) self.messages[#self.messages + 1] = m end }
_G.GameTooltip = {
    IsForbidden = function() return false end,
    SetOwner = function(self, o) self._owner = o end,
    GetOwner = function(self) return self._owner end,
    ClearLines = function() end,
    AddLine = function() end,
    SetText = function() end,
    SetBagItem = function() end,
    SetItemByID = function() end,
    SetSpellByID = function() end,
    Show = function(self) self._shown = true end,
    Hide = function(self) self._shown = false end,
}

local newTickers = {}
_G.C_Timer = {
    After = function(delay, fn)
        pendingTimers[#pendingTimers + 1] = { delay = delay, fn = fn }
    end,
    NewTicker = function(interval, fn)
        local t = { interval = interval, fn = fn, cancelled = false }
        function t:Cancel() self.cancelled = true end
        newTickers[#newTickers + 1] = t
        return t
    end,
}

local function flushTimers()
    local safety = 0
    while #pendingTimers > 0 and safety < 20 do
        safety = safety + 1
        local batch = pendingTimers
        pendingTimers = {}
        for i = 1, #batch do
            batch[i].fn()
        end
    end
end

_G.C_AddOns = {
    IsAddOnLoaded = function(name)
        return name == "EllesmereUI" or name == "RXPGuides"
    end,
}

_G.C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
    GetContainerItemID = function(bag, slot)
        if bag == 0 and slot == 1 then return 6948 end
        if bag == 0 and slot == 2 then return 99999 end
        return nil
    end,
    GetContainerItemInfo = function(bag, slot)
        if bag == 0 and slot == 2 then return { iconFileID = 537768 } end
        return nil
    end,
    GetContainerItemCooldown = function() return 100, 60, 1 end,
}
_G.C_Item = {
    GetItemInfo = function(id)
        if id == 6948 then
            return "Hearthstone", nil, 1, 1, 1, "Misc", "Misc", 1, "", 134414
        end
        -- 99999 intentionally uncached in GetItemInfo (custom Forever quest item)
    end,
    GetItemIconByID = function(id)
        if id == 6948 then return 134414 end
        return nil
    end,
    GetItemCount = function(id) return (id == 6948 or id == 99999) and 1 or 0 end,
}
_G.GetInventoryItemID = function() return nil end
_G.INVSLOT_LAST_EQUIPPED = 19
_G.BACKPACK_CONTAINER = 0
_G.NUM_BAG_FRAMES = 4

_G.Settings = {
    categories = {},
    RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
    RegisterAddOnCategory = function(cat) _G.Settings.categories[#_G.Settings.categories + 1] = cat end,
}

-- Mock EllesmereUI ----------------------------------------------------------

local unlockElements = {}
local unlockListeners = {}
local skinCallback = nil
local looksChangedCb = nil
local currentAccent = { 0.12, 0.85, 0.65 }

_G.EllesmereUI = {
    ELLESMERE_GREEN = { r = 0.12, g = 0.85, b = 0.65 },
    RegisterSkin = function(name, cb)
        if name == "BestedXP" then
            skinCallback = cb
        end
    end,
    MakeUnlockElement = function(spec) return spec end,
    RegisterUnlockElements = function(_, elems)
        for i = 1, #elems do
            unlockElements[elems[i].key] = elems[i]
        end
    end,
    RegisterUnlockModeListener = function(_, key, fn)
        unlockListeners[key or (#unlockListeners + 1)] = fn
    end,
}

-- Mock RXPGuides + HereBeDragons --------------------------------------------

local function makeMockModule()
    local m = { _unregEvents = false, _disabled = false }
    function m:UnregisterAllEvents() self._unregEvents = true end
    function m:UnregisterAllMessages() self._unregMsgs = true end
    function m:CancelAllTimers() self._cancelledTimers = true end
    function m:Disable() self._disabled = true end
    return m
end

local tickerCancelled = false
local targetingMod = makeMockModule()
targetingMod.ticker = { Cancel = function() tickerCancelled = true end }
targetingMod.UpdateEnemyList = function() error("should be stubbed") end

local invMod = makeMockModule()
invMod.DeleteJunkFrame = makeFrame("Frame", "RXPDeleteJunkFrame")
invMod.DeleteJunkFrame:SetScript("OnUpdate", function() end)

local upgradesMod = makeMockModule()
upgradesMod.AH = makeMockModule()

local trackerMod = makeMockModule()
trackerMod.window = { frame = makeFrame("Frame", "RXPTrackerWin") }

local commsMod = makeMockModule()
commsMod.PrettyPrint = function() end
commsMod.players = {}
commsMod.HandleAnnounce = function() end
local broadcastedPayloads = {}
commsMod.grouping = {
    CanBroadcastCurrentStep = function() return _G.GetNumGroupMembers and _G.GetNumGroupMembers() > 1 end,
    BroadcastCurrentStep = function(_, payload)
        broadcastedPayloads[#broadcastedPayloads + 1] = payload
        return true
    end,
}
local talentsMod = makeMockModule()
local tipsMod = makeMockModule()
local vendorMod = makeMockModule()

local sampleGuide = {
    key = "Forever|1-6 Northshire",
    group = "RestedXP Forever Guide (A)",
    name = "1-6 Northshire",
    displayname = "1-6 Northshire",
    steps = {
        {
            index = 1,
            stepId = 10010,
            active = true,
            title = "Start Northshire",
            elements = {
                { text = "Talk to |cRXP_FRIENDLY_Deputy Willem|r", textOnly = true },
                { text = "Accept A Threat Within", completed = false, skip = false, tag = "accept" },
            },
        },
        { index = 2, stepId = 10020, title = "Kill Kobolds", elements = { { text = "Kill |cRXP_ENEMY_Kobold Vermin|r" } } },
        { index = 3, stepId = 10030, title = "Turn in Kobolds", elements = { { text = "Turn in Kobold Camp Cleanup" } } },
        { index = 4, stepId = 10040, title = "Wolves", elements = { { text = "Kill Young Wolves" } } },
        { index = 5, stepId = 10050, title = "Brotherhood", elements = { { text = "Investigate Echo Ridge" } } },
        { index = 6, stepId = 10060, title = "Vineyard", elements = { { text = "Clear Northshire Vineyards" } } },
        { index = 7, stepId = 10070, title = "Milly's Harvest", elements = { { text = "Collect Milly's Harvest" } } },
        { index = 8, stepId = 10080, title = "Goldshire", elements = { { text = "Run to Goldshire" } } },
        { index = 9, stepId = 10090, title = "Innkeeper", elements = { { text = "Set Hearthstone" } } },
        { index = 10, stepId = 10100, title = "Fargodeep", elements = { { text = "Scout Fargodeep Mine" } } },
    },
    stepIds = {
        [10010] = 1, [10020] = 2, [10030] = 3, [10040] = 4, [10050] = 5,
        [10060] = 6, [10070] = 7, [10080] = 8, [10090] = 9, [10100] = 10,
    },
}

local legacyFrame = makeFrame("Frame", "RXPFrame")
legacyFrame:Hide()
legacyFrame.BottomFrame = makeFrame("Frame", "RXPFrame_bottomFrame", legacyFrame)
legacyFrame.BottomFrame.UpdateFrame = function() end
legacyFrame.BottomFrame.StepScroll = function() end
legacyFrame.GuideName = makeFrame("Frame", "RXPFrameGuideName", legacyFrame)
legacyFrame.CurrentStepFrame = makeFrame("Frame", "RXPCurrentStepFrame", legacyFrame)
legacyFrame.CurrentStepFrame:Hide()
legacyFrame.CurrentStepFrame.UpdateText = function() end
legacyFrame.activeSteps = { sampleGuide.steps[1] }

local rxpArrow = makeFrame("Frame", "RXPG_ARROW")
rxpArrow.texture = makeTexture()
rxpArrow.text = makeFontString()
rxpArrow:SetScript("OnUpdate", function() end)
rxpArrow.element = { wx = 100, wy = 200, title = "Go to |cRXP_FRIENDLY_Willem|r", step = sampleGuide.steps[1] }

_G.RXPItemFrame = makeFrame("Frame", "RXPItemFrame")
_G.RXPTargetFrame = makeFrame("Frame", "RXPTargetFrame")
_G.RXPV2GuideWindow = { frame = makeFrame("Frame", "RXPV2GuideWindowFrame") }
_G.RXPActivePartyStepsFrame = { frame = makeFrame("Frame", "RXPActivePartyStepsFrameInner") }
_G.EUI_CustomQuestTracker = makeFrame("Frame", "EUI_CustomQuestTracker")
_G.ObjectiveTrackerFrame = makeFrame("Frame", "ObjectiveTrackerFrame")
_G.ObjectiveTrackerFrame:Hide() -- EUI custom tracker already hid Blizzard's tracker

local stepCompletionCalls = 0
local mapUpdateCalls = 0
local loadedGuideArg = nil

local legacyTickerCancelled = false
local v2WatchersCleared = false
local gotoStepCalls = 0
local windowUpdateCalls = 0
local mockRXP
mockRXP = {
    isHidden = true,
    functions = {
        accept = function(el, ev)
            if ev == "WindowUpdate" then
                windowUpdateCalls = windowUpdateCalls + 1
                el.requestFromServer = false
            end
        end,
    },
    RXPFrame = legacyFrame,
    arrowFrame = rxpArrow,
    activeItemWindow = makeFrame("Frame"),
    currentGuide = sampleGuide,
    guides = { sampleGuide },
    guideList = { ["RestedXP Forever Guide (A)"] = { ["1-6 Northshire"] = sampleGuide } },
    activeItems = { [6948] = true },
    activeSpells = { [1234] = "p" },
    activeMacros = { ["134400:Wave"] = "/wave" },
    icons = { accept = "|T132049:0|t" },
    hideArrow = false,
    activeWaypoints = { rxpArrow.element },
    updateBottomFrame = true,
    tickers = {
        legacy = { Cancel = function() legacyTickerCancelled = true end },
        SetupTickerLoops = function() error("SetupTickerLoops should be stubbed") end,
    },
    LegacyUpdateLoop = function() error("LegacyUpdateLoop should be replaced") end,
    UpdateGotoSteps = function() gotoStepCalls = gotoStepCalls + 1 end,
    v2 = {
        IsEnabled = function() return true end,
        IsGuideWindowEnabled = function() return true end,
        ClearActiveStepEventWatchers = function() v2WatchersCleared = true end,
        events = makeMockModule(),
        UpdateGuideWindow = function() error("v2 should be suppressed") end,
        GetActiveStepText = function(_, step) return step.title or "Step text" end,
        EncodePlayerActiveSteps = function(_, steps)
            return "ENC:" .. tostring(steps[1] and steps[1].index or 0)
        end,
        DecodePlayerActiveSteps = function(_, payload)
            return mockRXP._decodedPayloads and mockRXP._decodedPayloads[payload] or nil
        end,
    },
    targeting = targetingMod,
    inventoryManager = invMod,
    itemUpgrades = upgradesMod,
    tracker = trackerMod,
    comms = commsMod,
    talents = talentsMod,
    tips = tipsMod,
    VendorTreasures = vendorMod,
    GetGuideProgress = function() return 1 end,
    GetGuideName = function(g) return g.displayname or g.name end,
    IsPlayerSpell = function() return true end,
    GetSpellInfo = function() return "Frost Armor", nil, 135843 end,
    GetSpellCooldown = function() return 0, 0, 1 end,
    GetItemCooldown = function() return 0, 0, 1 end,
    UpdateStepCompletion = function() stepCompletionCalls = stepCompletionCalls + 1 end,
    UpdateMap = function() mapUpdateCalls = mapUpdateCalls + 1 end,
    UpdateArrowData = function() end,
    UpdateItemFrame = function() end,
    SetStep = function(n)
        mockRXP._lastSetStep = n
        legacyFrame.activeSteps = { sampleGuide.steps[n] or sampleGuide.steps[1] }
    end,
    LoadGuideTable = function(_, grp, name)
        loadedGuideArg = grp .. "|" .. name
    end,
    RegisterMessage = function() end,
}

local playerX, playerY = 0, 0
local mockHBD = {
    GetPlayerWorldPosition = function() return playerX, playerY, 0 end,
    GetWorldVector = function(_, _, _, wx, wy)
        local dx, dy = wx - playerX, wy - playerY
        local dist = math.sqrt(dx * dx + dy * dy)
        local angle = math.atan2(dy, dx)
        return angle, dist
    end,
}

_G.LibStub = setmetatable({}, {
    __call = function(_, lib)
        if lib == "AceAddon-3.0" then
            return { GetAddon = function(_, name) return name == "RXPGuides" and mockRXP or nil end }
        elseif lib == "HereBeDragons-2.0" then
            return mockHBD
        end
    end,
})

-- Load files strictly in BestedXP.toc order ---------------------------------

local ns = {}
local tocFiles = {}
for line in io.lines("BestedXP.toc") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and not trimmed:match("^#") then
        tocFiles[#tocFiles + 1] = trimmed:gsub("\\", "/")
    end
end
check(#tocFiles == 9, "BestedXP.toc lists 9 Lua files")

for i = 1, #tocFiles do
    local chunk = assert(loadfile(tocFiles[i]))
    chunk("BestedXP", ns)
end

-- Fire EllesmereUI skin callback
check(type(skinCallback) == "function", "registered with EllesmereUI.RegisterSkin")
skinCallback({
    GetAccentColor = function() return currentAccent[1], currentAccent[2], currentAccent[3] end,
    GetFont = function() return "Fonts\\CUSTOM.TTF", "OUTLINE" end,
    OnLooksChanged = function(cb) looksChangedCb = cb end,
})

-- Simulate PLAYER_LOGIN (still on loading screen -> headless ticker must stay paused)
local eventFrame = allFrames[#allFrames]
local onEvent = eventFrame:GetScript("OnEvent")
check(type(onEvent) == "function", "Core event handler registered")
onEvent(eventFrame, "PLAYER_LOGIN")
flushTimers()
check(ns.Killer.inWorld == false, "inWorld stays false before PLAYER_ENTERING_WORLD")
newTickers[1].fn()
check(mockRXP.updateBottomFrame == true, "headless ticker does NOT run during loading screen")
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.Killer.inWorld == true, "inWorld becomes true on PLAYER_ENTERING_WORLD")

-- 1. Verify Module Killer & UI Suppression ----------------------------------
check(ns.Killer.attached == true, "Killer attached to RXPGuides")
check(ns.Killer.uiSuppressed == true, "RXP UI marked suppressed")
check(mockRXP.v2:IsEnabled() == false and mockRXP.v2:IsGuideWindowEnabled() == false, "RXP V2 UI force-disabled (IsEnabled & IsGuideWindowEnabled)")
check(v2WatchersCleared == true, "RXP V2 active step event watchers cleared on attach")
check(_G.RXPV2GuideWindow.frame:IsShown() == false, "RXP V2 window hidden")
check(_G.RXPActivePartyStepsFrame.frame:IsShown() == false, "RXP V2 native party steps frame hidden")
check(legacyFrame:IsShown() == true, "legacy RXPFrame stays logically shown so RXP.isHidden stays false")
check(legacyFrame.CurrentStepFrame:IsShown() == true, "legacy CurrentStepFrame stays logically shown so child element OnUpdates fire")
check(mockRXP.isHidden == false, "Killer clears rxp.isHidden so RXP auto-skip/completion runs")
check(legacyFrame:GetAlpha() == 0, "legacy RXPFrame invisible (alpha=0)")
check(legacyFrame.BottomFrame:IsShown() == false, "legacy BottomFrame hidden")
check(rxpArrow:GetScript("OnUpdate") == nil, "RXP unthrottled arrow OnUpdate stripped")
check(_G.RXPItemFrame:IsShown() == false, "RXPItemFrame hidden")
check(tickerCancelled == true, "Targeting proximity ticker cancelled")
check(targetingMod._unregEvents == true, "Targeting events unregistered")
check(_G.UIParent._events["ADDON_ACTION_FORBIDDEN"] == true, "ADDON_ACTION_FORBIDDEN restored on UIParent")
check(invMod._unregEvents == true and invMod.DeleteJunkFrame:GetScript("OnUpdate") == nil, "InventoryManager killed")
check(upgradesMod._unregEvents == true and upgradesMod.AH._unregEvents == true, "ItemUpgrades + AH killed")
check(trackerMod._unregEvents == true and trackerMod.window.frame:IsShown() == false, "LevelingTracker killed")
check(commsMod._unregEvents == true, "Communications killed")
check(talentsMod._unregEvents == true, "Talents killed")
check(tipsMod._unregEvents == true, "Tips killed")
check(vendorMod._unregEvents == true, "VendorTreasures killed")
check(ns.Killer.killedCount == 8, "all 8 sidecar modules killed (got " .. tostring(ns.Killer.killedCount) .. ")")
check(legacyTickerCancelled == true, "RXP 75ms legacy ticker cancelled")
check(#newTickers == 1 and newTickers[1].interval == 0.15, "lean 150ms headless ticker installed")
-- Re-attaching (PLAYER_ENTERING_WORLD + 1.5s pass) must NEVER cancel our own headlessTicker!
ns.Killer.Attach()
check(newTickers[1].cancelled == false, "repeated Killer.Attach() preserves live headlessTicker")
sampleGuide.steps[1].elements[2].requestFromServer = true
newTickers[1].fn()
check(mockRXP.updateBottomFrame == false, "headless ticker cleared updateBottomFrame")
check(windowUpdateCalls >= 1 and sampleGuide.steps[1].elements[2].requestFromServer == false, "headless WindowUpdate resolved requestFromServer element")
newTickers[1].fn()
check(gotoStepCalls == 1, "headless ticker ran UpdateGotoSteps on even cycle")
check(invMod.IsFeatureEnabled() == false, "InventoryManager feature disabled")
check(ns.Killer.GetState() == ns.Killer.GetState(), "Killer.GetState reuses single table")

-- 2. Verify legacy UpdateText hook preserves textOnly completion, re-shows
-- pooled elementFrames (so .home CONFIRM_BINDER OnUpdate runs), & coalesces
local renderCount = 0
ns.Killer.On("steps", function() renderCount = renderCount + 1 end)
local mockStepFrame = makeFrame("Frame", nil, legacyFrame.CurrentStepFrame)
mockStepFrame:Hide()
local mockHomeElFrame = makeFrame("Frame", nil, mockStepFrame)
mockHomeElFrame:Hide()
sampleGuide.steps[1].elements[2].frame = mockHomeElFrame
sampleGuide.steps[1].elements[1].completed = nil
for _ = 1, 10 do
    legacyFrame.CurrentStepFrame.UpdateText()
end
check(sampleGuide.steps[1].elements[1].completed == true, "textOnly element marked completed by fast hook")
check(mockStepFrame:IsShown() == true and mockHomeElFrame:IsShown() == true, "UpdateText re-shows pooled elementFrame and parent stepframe for OnUpdate directives (.home)")
check(renderCount == 0, "burst updates deferred until timer flush")
flushTimers()
check(renderCount == 1, "10 burst UpdateText calls coalesced into exactly 1 UI render")

-- 3. Verify EllesmereUI Unlock Mode registration for all 4 elements ---------
check(unlockElements["BestedXP_Card"] ~= nil, "Card registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_PartySide"] ~= nil, "Party Pop-Out registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_Items"] ~= nil, "Quest Items registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_Arrow"] ~= nil, "Arrow registered with EllesmereUI Unlock Mode")
check(unlockListeners["BestedXP_Card"] ~= nil and unlockListeners["BestedXP_PartySide"] ~= nil and unlockListeners["BestedXP_Items"] ~= nil and unlockListeners["BestedXP_Arrow"] ~= nil,
    "All 4 elements registered distinct Unlock Mode listeners without key collision")

unlockElements["BestedXP_Card"].setWidth("BestedXP_Card", 360)
unlockElements["BestedXP_Card"].setHeight("BestedXP_Card", 420)
check(BestedXPDB.width == 360 and BestedXPDB.maxHeight == 420, "EllesmereUI resize updates BestedXPDB")
local tallH = ns.Card.GetFrame():GetHeight()
ns.Card.SetMaxHeight(180)
local shortH = ns.Card.GetFrame():GetHeight()
check(tallH > shortH, "Auto-fill upcoming steps dynamically grows card to render more steps at larger height")
ns.Card.SetMaxHeight(420)

-- Card saved with CENTER anchor from Unlock Mode must normalize to TOP so the header stays fixed as height changes
unlockElements["BestedXP_Card"].savePos("BestedXP_Card", "CENTER", "CENTER", 500, 100)
check(BestedXPDB.pos.point == "TOP" and BestedXPDB.pos.relPoint == "CENTER" and BestedXPDB.pos.x == 500 and BestedXPDB.pos.y == 310,
    "Unlock Mode CENTER savePos normalizes to TOP anchor at top of maxHeight box")
local cardFrame = ns.Card.GetFrame()
local pBefore, _, rpBefore, xBefore, yBefore = cardFrame:GetPoint(1)
ns.Card.SetMaxHeight(180)
local pAfter, _, rpAfter, xAfter, yAfter = cardFrame:GetPoint(1)
check(pBefore == "TOP" and pAfter == "TOP" and rpBefore == rpAfter and xBefore == xAfter and yBefore == yAfter,
    "Shrinking/growing step list keeps TOP anchor and header coordinates unchanged")
-- Even if an external caller leaves Card on a CENTER anchor, Card.Refresh normalizes to TOP before resizing
cardFrame:ClearAllPoints()
cardFrame:SetPoint("CENTER", UIParent, "CENTER", 450, 50)
local hBeforeCenterFix = cardFrame:GetHeight()
ns.Card.SetMaxHeight(420)
local pFixed, _, rpFixed, xFixed, yFixed = cardFrame:GetPoint(1)
check(pFixed == "TOP" and rpFixed == "CENTER" and xFixed == 450 and yFixed == math.floor(50 + hBeforeCenterFix * 0.5 + 0.5),
    "Card.Refresh converts live CENTER anchor to TOP before changing height")

-- Expand steps upwards mode: bottom-anchored header, steps grow upwards from header
local hBeforeUp = cardFrame:GetHeight()
local _, _, rpUpStart, xUpStart, yUpStart = cardFrame:GetPoint(1)
ns.Card.SetExpandUpwards(true)
local pUp, _, rpUp, xUp, yUp = cardFrame:GetPoint(1)
check(BestedXPDB.expandUpwards == true, "SetExpandUpwards(true) updates BestedXPDB.expandUpwards")
check(pUp == "BOTTOM" and rpUp == rpUpStart and xUp == xUpStart and yUp == math.floor(yUpStart - hBeforeUp + 0.5),
    "SetExpandUpwards(true) converts TOP anchor to BOTTOM without moving card on screen")
local hdrPoint = cardFrame.header and cardFrame.header:GetPoint(1)
check(hdrPoint == "BOTTOMLEFT" or hdrPoint == "BOTTOMRIGHT", "Header moves to bottom of card in expandUpwards mode")
ns.Card.SetMaxHeight(180)
local pUpShrink, _, rpUpShrink, xUpShrink, yUpShrink = cardFrame:GetPoint(1)
check(pUpShrink == "BOTTOM" and rpUpShrink == rpUp and xUpShrink == xUp and yUpShrink == yUp,
    "Shrinking/growing card in expandUpwards mode keeps BOTTOM anchor and header fixed")
ns.Card.ToggleMinimized()
local pUpMin, _, rpUpMin, xUpMin, yUpMin = cardFrame:GetPoint(1)
check(BestedXPDB.minimized == true and pUpMin == "BOTTOM" and rpUpMin == rpUp and xUpMin == xUp and yUpMin == yUp,
    "Minimizing in expandUpwards mode collapses downwards into fixed bottom header")
ns.Card.ToggleMinimized()
check(BestedXPDB.minimized == false, "Unminimizing in expandUpwards mode restores expanded state")
unlockElements["BestedXP_Card"].savePos("BestedXP_Card", "CENTER", "CENTER", 500, 100)
check(BestedXPDB.pos.point == "BOTTOM" and BestedXPDB.pos.relPoint == "CENTER" and BestedXPDB.pos.x == 500 and BestedXPDB.pos.y == 10,
    "Unlock Mode CENTER savePos normalizes to BOTTOM anchor in expandUpwards mode")
ns.Card.SetMaxHeight(420)
local hBeforeDown = cardFrame:GetHeight()
local _, _, rpDownStart, xDownStart, yDownStart = cardFrame:GetPoint(1)
ns.Card.SetExpandUpwards(false)
local pDown, _, rpDown, xDown, yDown = cardFrame:GetPoint(1)
check(BestedXPDB.expandUpwards == false and pDown == "TOP" and rpDown == rpDownStart and xDown == xDownStart and yDown == math.floor(yDownStart + hBeforeDown + 0.5),
    "SetExpandUpwards(false) restores TOP anchor without moving card on screen")
local hdrPointDown = cardFrame.header and cardFrame.header:GetPoint(1)
check(hdrPointDown == "TOPLEFT" or hdrPointDown == "TOPRIGHT", "Header moves back to top of card when expandUpwards disabled")

ns.Card.SetBackgroundAlpha(0.5)
check(BestedXPDB.bgAlpha == 0.5, "SetBackgroundAlpha updates BestedXPDB.bgAlpha")
ns.Card.SetBackgroundAlpha(0.96)

ns.Card.SetFontSize(14)
check(BestedXPDB.fontSize == 14, "SetFontSize updates BestedXPDB.fontSize")
ns.Card.SetFontSize(99)
check(BestedXPDB.fontSize == ns.FONT_MAX_SIZE, "SetFontSize clamps to FONT_MAX_SIZE")
ns.Card.SetFontSize(ns.FONT_DEFAULT_SIZE)

-- Live skin change propagation
currentAccent = { 0.9, 0.2, 0.4 }
looksChangedCb()
check(ns.Theme.accent[1] == 0.9, "OnLooksChanged updated Theme.accent live")

-- 4. Verify Step Card interaction & Guide Picker ----------------------------
local prevStepCalls, prevMapCalls = stepCompletionCalls, mapUpdateCalls
ns.Killer.ToggleElement(sampleGuide.steps[1].elements[2])
check(sampleGuide.steps[1].elements[2].skip == true, "ToggleElement sets skip=true")
check(stepCompletionCalls == prevStepCalls + 1 and mapUpdateCalls == prevMapCalls + 1, "ToggleElement triggers RXP step completion & map update")

local guides = ns.Killer.ListGuides()
check(#guides == 1 and guides[1].name == "1-6 Northshire", "ListGuides returns registered RXP guides")
ns.Killer.LoadGuide(guides[1])
check(loadedGuideArg == "RestedXP Forever Guide (A)|1-6 Northshire", "LoadGuide delegates to RXP.LoadGuideTable")

-- 5. Verify Quest Items bar & combat lockdown deferral ----------------------
local itemsFrame = ns.Items.GetFrame()
check(itemsFrame:IsShown() == true, "Items bar shown with active items/spells/macros")
check(_G.BestedXPItemButton1:GetAttribute("type1") ~= nil, "SecureActionButton attributes set")

inCombat = true
mockRXP.activeItems = {}
mockRXP.activeSpells = {}
mockRXP.activeMacros = {}
ns.Items.Refresh()
check(itemsFrame:IsShown() == true, "Items bar did NOT touch secure frames during combat lockdown")
inCombat = false
onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
check(itemsFrame:IsShown() == false, "Items bar flushed deferred update on PLAYER_REGEN_ENABLED")

-- Verify uncached custom quest item resolves icon via GetContainerItemInfo().iconFileID
mockRXP.activeItems = { [99999] = true }
local collected = ns.Items.Collect()
check(#collected == 1 and collected[1].texture == 537768, "uncached quest item resolves icon via C_Container.GetContainerItemInfo")
mockRXP.activeItems = {}

-- Unlock mode shows preview even when items & party pop-out are empty
for _, fn in pairs(unlockListeners) do fn(true) end
check(itemsFrame:IsShown() == true, "Unlock mode displays Items preview when empty")
check(ns.Card.IsSidePanelShown() == true, "Unlock mode displays Party Pop-Out preview when empty")
unlockElements["BestedXP_PartySide"].savePos("BestedXP_PartySide", "CENTER", "CENTER", 200, 100)
check(BestedXPDB.partySidePos and BestedXPDB.partySidePos.point == "TOP" and BestedXPDB.partySidePos.x == 200,
    "Party Pop-Out Unlock Mode savePos normalizes to TOP anchor")
unlockElements["BestedXP_PartySide"].setWidth("BestedXP_PartySide", 260)
check(BestedXPDB.partySideWidth == 260, "Party Pop-Out Unlock Mode setWidth updates BestedXPDB.partySideWidth")
unlockElements["BestedXP_PartySide"].clearPos("BestedXP_PartySide")
check(BestedXPDB.partySidePos == nil, "Party Pop-Out Unlock Mode clearPos re-docks beside Step Card")
for _, fn in pairs(unlockListeners) do fn(false) end
check(itemsFrame:IsShown() == false, "Exiting unlock mode re-hides empty Items bar")
check(ns.Card.IsSidePanelShown() == false, "Exiting unlock mode re-hides empty Party Pop-Out panel")

-- 6. Verify Waypoint Arrow throttling & idle OnUpdate detachment ------------
local arrowFrame = ns.Arrow.GetFrame()
check(arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == true, "Arrow active and ticking with waypoint")

-- Throttled tick: tiny dt (< 0.04) should skip work cleanly
local onUpdate = arrowFrame:GetScript("OnUpdate")
onUpdate(arrowFrame, 0.01)
onUpdate(arrowFrame, 0.05)

-- Wrong continent shows static indicator with OnUpdate detached (0 CPU)
rxpArrow.wrongContinent = true
mockRXP.hideArrow = true
ns.Arrow.Refresh()
check(arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == false, "Wrong continent shows static arrow with OnUpdate detached")
rxpArrow.wrongContinent = false
mockRXP.hideArrow = false
ns.Arrow.Refresh()
check(arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == true, "Returning to continent resumes throttled arrow")

-- Clear waypoint -> Arrow must hide AND detach OnUpdate completely (0 CPU idle!)
rxpArrow.element = nil
ns.Arrow.Refresh()
check(arrowFrame:IsShown() == false and ns.Arrow.IsTicking() == false, "Arrow detaches OnUpdate completely when idle")

-- Verify sticky step dismiss, waypoint skip, keybind globals, and native Settings panel
local stickyStep = { index = 31, sticky = true, active = true, elements = { { text = "Sticky kill", skip = false } } }
ns.Killer.DismissStickyStep(stickyStep)
check(_G.RXPCData.stepSkip[31] == true and stickyStep.elements[1].skip == true, "DismissStickyStep marks RXPCData.stepSkip and skips elements")

local wpEl = { wx = 50, wy = 60, wpHash = "wp1", step = sampleGuide.steps[1], textOnly = false }
rxpArrow.element = wpEl
check(ns.Killer.SkipActiveWaypoint() == true and wpEl.skip == true and wpEl.completed == true, "SkipActiveWaypoint marks active waypoint skipped/completed")

check(_G.BINDING_HEADER_BESTEDXP == "BestedXP" and type(_G.BestedXP_SkipStep) == "function", "Bindings.xml header & skip global registered")
check(_G.BestedXPItemButton1 ~= nil, "BestedXPItemButton1 pre-created for keybind")
check(#_G.Settings.categories == 1 and _G.Settings.categories[1].name == "BestedXP", "Full native WoW Settings category registered")

-- Verify replaceQuestTracker hides EUI_CustomQuestTracker while guide is active,
-- blocks re-Show attempts, restores ONLY the tracker we hid, and never touches Blizzard's already-hidden tracker.
check(_G.EUI_CustomQuestTracker:IsShown() == true, "EUI_CustomQuestTracker shown by default")
BestedXPDB.replaceQuestTracker = true
ns.Card.SyncQuestTracker()
check(_G.EUI_CustomQuestTracker:IsShown() == false, "EUI_CustomQuestTracker hidden when guide active and setting enabled")
_G.EUI_CustomQuestTracker:Show()
check(_G.EUI_CustomQuestTracker:IsShown() == false, "OnShow hook keeps tracker hidden while suppressed")
-- Re-show during combat lockdown must keep tracker invisible (alpha=0) and hide cleanly on PLAYER_REGEN_ENABLED
inCombat = true
_G.EUI_CustomQuestTracker:Show()
check(_G.EUI_CustomQuestTracker:GetAlpha() == 0, "combat re-show keeps tracker invisible at alpha=0")
inCombat = false
onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
check(_G.EUI_CustomQuestTracker:IsShown() == false, "combat end hides deferred tracker cleanly")
BestedXPDB.replaceQuestTracker = false
ns.Card.SyncQuestTracker()
check(_G.EUI_CustomQuestTracker:IsShown() == true and _G.EUI_CustomQuestTracker:GetAlpha() == 1, "EUI_CustomQuestTracker restored with full alpha when setting turned off")
check(_G.ObjectiveTrackerFrame:IsShown() == false, "already-hidden ObjectiveTrackerFrame stays untouched on restore")

-- Verify PLAYER_LEAVING_WORLD pauses ticker again
onEvent(eventFrame, "PLAYER_LEAVING_WORLD")
check(ns.Killer.inWorld == false, "PLAYER_LEAVING_WORLD pauses headless ticker")
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
_G.SlashCmdList["BESTEDXP"]("guides")
check(_G.BestedXPGuidePicker ~= nil, "Guide picker named globally for UISpecialFrames")

-- 7. Verify Slash Commands --------------------------------------------------
check(type(_G.SlashCmdList["BESTEDXP"]) == "function", "/bxp slash command registered")
_G.SlashCmdList["BESTEDXP"]("perf")
check(#_G.DEFAULT_CHAT_FRAME.messages >= 1, "/bxp perf printed summary")
local beforeBench = #_G.DEFAULT_CHAT_FRAME.messages
_G.SlashCmdList["BESTEDXP"]("bench")
check(#_G.DEFAULT_CHAT_FRAME.messages == beforeBench + 3, "/bxp bench printed RXP, BestedXP, and Combined profiler lines")
_G.SlashCmdList["BESTEDXP"]("min")
check(BestedXPDB.minimized == true, "/bxp min collapsed card")
_G.SlashCmdList["BESTEDXP"]("min")
check(BestedXPDB.minimized == false, "/bxp min expanded card")
_G.SlashCmdList["BESTEDXP"]("settings")
_G.SlashCmdList["BESTEDXP"]("reset")

-- 8. Verify V2 Party Share (portrait-on-step, off-card pills, click-to-expand, broadcast)
local partyRoster = {}
local inRaid = false
local portraitCalls = 0
_G.IsInRaid = function() return inRaid end
_G.GetNumGroupMembers = function() return 1 + #partyRoster end
_G.UnitName = function(unit)
    if unit == "player" then return "SelfPlayer" end
    local idx = tonumber(unit:match("^party(%d+)$"))
    return idx and partyRoster[idx] and partyRoster[idx].name or nil
end
_G.UnitClassBase = function(unit)
    local idx = tonumber(unit:match("^party(%d+)$"))
    return idx and partyRoster[idx] and partyRoster[idx].class or nil
end
_G.UnitExists = function(unit) return _G.UnitName(unit) ~= nil end
_G.UnitIsVisible = function(unit) return _G.UnitName(unit) ~= nil end
_G.SetPortraitTexture = function() portraitCalls = portraitCalls + 1 end
_G.RAID_CLASS_COLORS = {
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
    MAGE = { r = 0.25, g = 0.78, b = 0.92 },
}
_G.CLASS_ICON_TCOORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 },
    MAGE = { 0.25, 0.5, 0, 0.25 },
}

mockRXP._decodedPayloads = {
    -- Simulates class step-number drift: teammate is on raw step 4 with stepId 10010 (= player's local Step 1!)
    ["P_STEP1"] = { { index = 4, stepId = 10010, title = "Start Northshire", text = "Loot |cRXP_LOOT_Wolf Meat|r (3/6)" } },
    ["P_STEP3"] = { { index = 6, stepId = 10030, title = "Turn in Kobolds", text = "Turn in Kobold Camp Cleanup" } },
    ["P_OTHER"] = { { index = 5, stepId = 99999, title = "Goldshire Inn", text = "Set Hearthstone in Goldshire" } },
}

-- While Kill Communications is true (default), incoming STEP payloads are ignored
partyRoster = { { name = "Tharok", class = "WARRIOR" } }
mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP1", "Tharok-Realm")
flushTimers()
local _, pCntKilled = ns.Killer.GetPartyMembers()
check(pCntKilled == 0, "Party payloads ignored when killModules.communications is true")

-- Disable Kill Communications and re-attach: party sync + broadcasting activate
BestedXPDB.killModules.communications = false
ns.Killer.Attach()
flushTimers()
check(#broadcastedPayloads == 1 and broadcastedPayloads[1] == "ENC:1", "Own active step broadcast when comms enabled and in party")
-- Duplicate step refresh does not spam identical broadcast
ns.Killer.RequestRefresh(true, false, false, false)
flushTimers()
check(#broadcastedPayloads == 1, "Identical step payload deduplicated (no duplicate party broadcast)")

-- Teammate on same active step (raw step 4, stepId 10010 -> player's local Step 1) -> 1 border portrait badge on Step 1
mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP1", "Tharok-Realm")
flushTimers()
local pList, pCnt = ns.Killer.GetPartyMembers()
check(pCnt == 1 and pList[1].shortName == "Tharok" and pList[1].primaryStep == 4 and pList[1].primaryStepId == 10010 and pList[1].resolvedStep == 1 and pList[1].unit == "party1",
    "Incoming V2 STEP payload maps class-drifted step 4 via stepId 10010 to local Step 1")
local bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 1 and pillCnt == 0 and detCnt == 0 and portraitCalls >= 1,
    "Same-step teammate renders 1 portrait badge on active step banner")

-- Click/toggle pin -> side-by-side pinned party panel appears docked beside Step Card, with zero OnUpdate
check(ns.Card.TogglePartyExpanded("Tharok") == true, "TogglePartyExpanded pins teammate to side panel")
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 1 and detCnt == 1 and ns.Card.IsSidePanelShown() == true, "Pinned teammate opens side-by-side party panel")
check(ns.Card.GetSidePanelFrame():GetScript("OnUpdate") == nil, "Side-pinned party panel maintains zero steady-state OnUpdate")
-- Detach & redock side panel cleanly
BestedXPDB.partySidePos = { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 }
ns.Card.RedockSidePanel()
check(BestedXPDB.partySidePos == nil, "RedockSidePanel clears detached position and snaps back beside Step Card")
check(ns.Card.TogglePartyExpanded("Tharok") == false, "Second toggle unpins teammate and hides side panel")
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(detCnt == 0 and ns.Card.IsSidePanelShown() == false, "Unpinned teammate hides side-by-side party panel")

-- Teammate advances to upcoming step (Step 3) -> portrait badge moves onto upcoming row 3
mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP3", "Tharok-Realm")
flushTimers()
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 1 and pillCnt == 0, "Teammate on visible upcoming step renders portrait badge on upcoming row")

-- Player advances to Step 5 while teammate is behind on Step 3 -> teammate moves to off-card pill + border portrait
mockRXP.GetGuideProgress = function() return 5 end
ns.Killer.SetStep(5)
flushTimers()
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 1 and pillCnt == 1, "Teammate behind current step renders compact off-card pill with aligned border portrait")
check(#broadcastedPayloads == 2 and broadcastedPayloads[2] == "ENC:5", "Advancing step broadcasts updated step to party")

-- Second teammate announces a different guide -> off-card pill + border portrait even when step.index matches player's Step 5
partyRoster = { { name = "Tharok", class = "WARRIOR" }, { name = "Lyra", class = "MAGE" } }
commsMod:HandleAnnounce({ player = { name = "Lyra", class = "MAGE" }, guide = { name = "1-6 Dun Morogh" } })
mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_OTHER", "Lyra")
flushTimers()
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 2 and pillCnt == 2, "Different-guide teammate placed in off-card pill with aligned border portrait")

-- Verify portrait border side setting switches cleanly between Left and Right
ns.Card.SetPartyPortraitSide("right")
check(BestedXPDB.partyPortraitSide == "right" and ns.Card.GetPartyPortraitSide() == "right", "SetPartyPortraitSide switches to right border")
ns.Card.SetPartyPortraitSide("left")
check(BestedXPDB.partyPortraitSide == "left" and ns.Card.GetPartyPortraitSide() == "left", "SetPartyPortraitSide switches back to left border")

-- Card frame must still have zero steady-state OnUpdate
check(ns.Card.GetFrame():GetScript("OnUpdate") == nil, "Step Card maintains zero steady-state OnUpdate with active party sync")
local tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(tabCnt == 0 and stepCardCnt == 0, "In-window party tabs stay hidden in minimalist mode")

-- Switch to Tabbed mode (/bxp party tabs) -> tabs render inside the SAME Step Card (You + 2 teammates)
_G.SlashCmdList["BESTEDXP"]("party tabs")
check(BestedXPDB.partyMode == "tabs", "/bxp party tabs sets partyMode to tabs")
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt == 0 and pillCnt == 0 and detCnt == 0, "Minimalist party badges/pills hidden when partyMode == tabs")
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(tabCnt == 3 and stepCardCnt == 0 and ns.Card.GetActivePartyTab() == nil,
    "Tabbed mode renders You + 2 teammate tabs inside Step Card defaulting to You")
check(ns.Card.SelectPartyTab("Tharok") == "Tharok" and ns.Card.GetActivePartyTab() == "Tharok",
    "Selecting a teammate tab switches the Step Card body to that teammate")
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(tabCnt == 3 and stepCardCnt == 1, "Viewing teammate tab renders their active step card inside the Step Card")
check(ns.Card.SelectPartyTab("You") == nil and ns.Card.GetActivePartyTab() == nil,
    "Selecting You tab returns the Step Card body to player's own steps")
-- Popping out a teammate in Tabbed mode opens the side-by-side panel alongside You tab
check(ns.Card.TogglePartyExpanded("Tharok") == true and ns.Card.IsSidePanelShown() == true,
    "Popping out a teammate in Tabbed mode displays them in the side-by-side panel")
check(ns.Card.GetFrame():GetScript("OnUpdate") == nil, "Step Card maintains zero steady-state OnUpdate in tabbed mode")

-- Leaving group prunes all party UI cleanly, hides in-window tab bar, and hides side panel
partyRoster = {}
onEvent(eventFrame, "GROUP_LEFT")
flushTimers()
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(bCnt == 0 and pillCnt == 0 and detCnt == 0 and tabCnt == 0 and stepCardCnt == 0 and ns.Card.IsSidePanelShown() == false and ns.Killer.HasPartyMembers() == false,
    "GROUP_LEFT clears all party members and hides all party UI elements, tabs, and side panel")

-- 9. Verify Debug / Test Party preview works solo & pulls real steps from current guide
BestedXPDB.killModules.communications = true
_G.SlashCmdList["BESTEDXP"]("testparty")
flushTimers()
check(ns.Killer.IsDebugPartyActive() == true, "/bxp testparty enables debug party preview")
local dbgMembers, dbgCount = ns.Killer.GetPartyMembers()
check(dbgCount == 3 and dbgMembers[1].guideName == sampleGuide.name and dbgMembers[1].steps[2].text:find("Echo Ridge", 1, true) ~= nil,
    "Debug party members pull real step text and guide name from the currently selected guide")
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(tabCnt == 4, "Debug party preview populates You + 3 mock teammate tabs inside Step Card")
ns.Card.SelectPartyTab("Tharok")
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(tabCnt == 4 and stepCardCnt == 2, "Selecting mock teammate Tharok shows both sticky and active step cards")

-- Switching to Minimalist while Test Party is active hides tab bar & shows portrait pins + off-card pills
_G.SlashCmdList["BESTEDXP"]("party minimal")
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(BestedXPDB.partyMode == "minimal" and tabCnt == 0 and ns.Card.GetActivePartyTab() == nil,
    "/bxp party minimal hides tab bar and resets to player view")
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
check(bCnt >= 1 and pillCnt >= 1, "Debug party preview populates portrait badges and off-card pill in Minimalist mode")

-- Turning off Test Party clears preview completely
_G.SlashCmdList["BESTEDXP"]("testparty")
flushTimers()
bCnt, pillCnt, detCnt = ns.Card.GetPartyUIStats()
tabCnt, stepCardCnt = ns.Card.GetPartyTabStats()
check(ns.Killer.IsDebugPartyActive() == false and bCnt == 0 and pillCnt == 0 and tabCnt == 0,
    "Toggling /bxp testparty off clears all debug party UI")

print(string.format("smoke tests OK (%d assertions)", passed))
