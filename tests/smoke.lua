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
    function t:AddMaskTexture(m) self._masks = self._masks or {}; self._masks[#self._masks + 1] = m end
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
    function fs:ClearAllPoints() self._point = nil end
    function fs:SetPoint(...) self._point = { ... } end
    function fs:Show() self._shown = true end
    function fs:Hide() self._shown = false end
    function fs:SetShown(v) self._shown = v == true end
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
        _children = {},
        _regions = {},
    }
    if parent and type(parent._children) == "table" then
        parent._children[#parent._children + 1] = f
    end
    if name then
        _G[name] = f
    end
    local function addRegion(region)
        f._regions[#f._regions + 1] = region
        return region
    end
    function f:CreateTexture() return addRegion(makeTexture()) end
    function f:CreateMaskTexture() return makeTexture() end
    function f:CreateFontString() return addRegion(makeFontString()) end
    function f:GetRegions() return unpack(self._regions) end
    function f:IsMouseOver() return self._mouseOver == true end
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
    function f:GetFrameStrata() return self._strata or (self._parent and self._parent:GetFrameStrata()) or "MEDIUM" end
    function f:SetFrameLevel(l) self._level = l end
    function f:GetFrameLevel() return self._level or 1 end
    function f:SetToplevel(v) self._toplevel = v end
    function f:Raise() self._raised = (self._raised or 0) + 1 end
    function f:GetChildren() return unpack(self._children) end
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
    function f:SetParent(owner)
        assert(not inCombat, "frame reparented during combat")
        local old = self._parent
        if old then
            for i, child in ipairs(old._children) do
                if child == self then table.remove(old._children, i) break end
            end
        end
        self._parent = owner
        if owner then owner._children[#owner._children + 1] = self end
    end
    function f:IsVisible() return self._shown and (not self._parent or self._parent:IsVisible()) end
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
    function f:SetCheckedTexture(tex) self._checkTexture = tex end
    function f:SetChecked(value) self._checked = value end
    function f:GetAttribute(k) return self._attrs[k] end
    -- EditBox / Slider / Cooldown extras
    function f:SetAutoFocus() end
    function f:ClearFocus() end
    function f:SetMultiLine(v) self._multiline = v end
    function f:SetMaxBytes(n) self._maxBytes = n end
    function f:SetCountInvisibleLetters(v) self._countInvis = v end
    function f:HighlightText() end
    function f:SetCursorPosition() end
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
local mockInInstance, mockInstanceType, mockInstanceMapID = false, "none", 0
_G.IsInInstance = function() return mockInInstance, mockInstanceType end
_G.GetInstanceInfo = function() return "TestInstance", mockInstanceType, 1, "Normal", 40, 0, false, mockInstanceMapID end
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
    GetWorldVector = function(_, _, x, y, wx, wy)
        local dx, dy = wx - x, wy - y
        local dist = math.sqrt(dx * dx + dy * dy)
        local angle = math.atan2(dx, dy) % (2 * math.pi)
        return angle, dist
    end,
}

local ldbObjects = {}
local mockLDB = {
    NewDataObject = function(_, name, obj)
        ldbObjects[name] = obj
        return obj
    end,
}
local dbIconRegistered = {}
local dbIconShown = {}
local mockDBIcon = {
    Register = function(_, name, obj, db)
        dbIconRegistered[name] = { obj = obj, db = db }
        dbIconShown[name] = not (db and db.hide == true)
    end,
    Show = function(_, name) dbIconShown[name] = true end,
    Hide = function(_, name) dbIconShown[name] = false end,
}

_G.LibStub = setmetatable({}, {
    __call = function(_, lib)
        if lib == "AceAddon-3.0" then
            return { GetAddon = function(_, name) return name == "RXPGuides" and mockRXP or nil end }
        elseif lib == "HereBeDragons-2.0" then
            return mockHBD
        elseif lib == "LibDataBroker-1.1" then
            return mockLDB
        elseif lib == "LibDBIcon-1.0" then
            return mockDBIcon
        end
    end,
})

-- Load files strictly in BestedXP.toc order ---------------------------------

-- tests/daylight.lua injects optional checks into the shared mock login.
local daylight, afterLogin = ...
if type(daylight) ~= "function" then daylight = nil end
local ns = {}
local tocFiles = {}
local tocXmlFiles = {}
for line in io.lines("BestedXP.toc") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and not trimmed:match("^#") then
        local norm = trimmed:gsub("\\", "/")
        if norm:match("%.xml$") then
            tocXmlFiles[#tocXmlFiles + 1] = norm
        else
            tocFiles[#tocFiles + 1] = norm
        end
    end
end
check(#tocXmlFiles == 1 and tocXmlFiles[1] == "embeds.xml", "BestedXP.toc references embeds.xml")
local embedsHandle = io.open(tocXmlFiles[1], "r")
check(embedsHandle ~= nil, "embeds.xml exists on disk")
if embedsHandle then embedsHandle:close() end
check(#tocFiles == 13, "BestedXP.toc lists strictly 13 existing Lua files (no missing optional files)")

for i = 1, #tocFiles do
    local chunk = assert(loadfile(tocFiles[i]))
    chunk("BestedXP", ns)
end

check(BINDING_HEADER_BESTEDXP == "BestedXP" and BINDING_HEADER_BESTEDXP_ACTIONS == "Guide Actions",
    "Keybinding category and header available before PLAYER_LOGIN")
-- Fire the skin callback only in the EllesmereUI suite.
if daylight then
    check(skinCallback == nil, "only one UI suite owns the skin")
else
    check(type(skinCallback) == "function", "registered with EllesmereUI.RegisterSkin")
    skinCallback({
        Button = function(btn) btn._skinButton = true end,
        Shell = function(frame) frame._skinShell = true end,
        CloseButton = function(btn) btn._skinClose = true end,
        Checkbox = function(box) box._skinCheckbox = true end,
        Tab = function(tab) tab._skinTab = tab.Text:GetText() end,
        SetTabSelection = function(tab, value) tab._skinSelected = value end,
        GetAccentColor = function() return currentAccent[1], currentAccent[2], currentAccent[3] end,
        GetFont = function() return "Fonts\\CUSTOM.TTF", "OUTLINE" end,
        OnLooksChanged = function(cb) looksChangedCb = cb end,
    })
end

-- Simulate PLAYER_LOGIN (still on loading screen -> headless ticker must stay paused)
local eventFrame = allFrames[#allFrames]
local onEvent = eventFrame:GetScript("OnEvent")
check(type(onEvent) == "function", "Core event handler registered")
onEvent(eventFrame, "PLAYER_LOGIN")
flushTimers()
if not daylight then
    local general, widgets, toggle, action
    for _, f in ipairs(allFrames) do
        if f._skinTab == "General" then general = f end
        if f._skinTab == "Widgets" then widgets = f end
        if f.box and f.box._skinCheckbox then toggle = f end
        if f._skinButton then action = f end
    end
    check(general._skinSelected and not widgets._skinSelected, "EUI settings tabs start on General")
    widgets:GetScript("OnClick")(widgets)
    check(widgets._skinSelected and not general._skinSelected, "EUI selection tracks tab clicks")
    general:GetScript("OnClick")(general)
    check(toggle.box._checkTexture and toggle.box._checked == toggle:GetChecked(), "EUI checkbox tracks option")
    check(action and not action.bg and action.label, "EUI button owns its chrome and keeps its label")
end
check(ns.Killer.inWorld == false, "inWorld stays false before PLAYER_ENTERING_WORLD")
newTickers[1].fn()
check(mockRXP.updateBottomFrame == true, "headless ticker does NOT run during loading screen")
if daylight and afterLogin then afterLogin(ns) end
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.Killer.inWorld == true, "inWorld becomes true on PLAYER_ENTERING_WORLD")

if daylight then
    return daylight(ns, ldbObjects, unlockElements, function(on)
        inCombat = on
        onEvent(eventFrame, on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end, flushTimers)
end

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
check(not RXPTargetFrame:IsShown(), "Module kill hides native targets with the widget disabled")
do
    -- Simulate a profile with RXP automation left running.
    local native = makeFrame("Frame")
    local saved = mockRXP.targeting
    local live = {
        activeTargetWindow = { frame = native },
        UpdateTargetFrame = function() native:Show() end,
    }
    mockRXP.targeting = live
    ns.Killer.killedModules.Targeting = nil
    BestedXPDB.killModules.targeting = false
    ns.Killer.SyncTargetWindow()
    check(native:IsShown(), "RXP window remains available when both settings are off")
    BestedXPDB.showTargets = true
    ns.Killer.SyncTargetWindow()
    live:UpdateTargetFrame()
    check(not native:IsShown(), "BestedXP suppresses native re-shows without killing automation")
    inCombat = true
    native:Show()
    check(native:IsShown(), "Native secure frame remains untouched in combat")
    inCombat = false
    onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    check(not native:IsShown(), "Native suppression resumes after lockdown")
    BestedXPDB.showTargets = false
    ns.Killer.SyncTargetWindow()
    check(native:IsShown(), "Turning off the replacement restores live RXP targeting")
    mockRXP.targeting = saved
    ns.Killer.killedModules.Targeting = true
    BestedXPDB.killModules.targeting = true
    ns.Killer.SyncTargetWindow()
end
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

-- 3. Verify EllesmereUI Unlock Mode registration and persistent frame layers
check(unlockElements["BestedXP_Card"] ~= nil, "Card registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_PartySide"] ~= nil, "Party Pop-Out registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_Items"] ~= nil, "Quest Items registered with EllesmereUI Unlock Mode")
check(unlockElements["BestedXP_Arrow"] ~= nil, "Arrow registered with EllesmereUI Unlock Mode")
check(unlockListeners["BestedXP_Card"] ~= nil and unlockListeners["BestedXP_PartySide"] ~= nil and unlockListeners["BestedXP_Items"] ~= nil and unlockListeners["BestedXP_Arrow"] ~= nil,
    "All 4 elements registered distinct Unlock Mode listeners without key collision")
for _, widget in ipairs({ "Card", "PartySide", "Items", "Targets", "Arrow" }) do
    local root = unlockElements["BestedXP_" .. widget].getFrame()
    check(root:GetFrameStrata() == "BACKGROUND" and (not root.bgFrame or root.bgFrame:GetFrameStrata() == "BACKGROUND"),
        widget .. " stays below the LOW World Refresh notice and minimize button")
end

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

-- Opt-in Active Targets uses active step data even when RXP Targeting is killed.
do
    local spec = unlockElements.BestedXP_Targets
    local targets = spec.getFrame()
    local el = legacyFrame.activeSteps[1].elements[1]
    el.mobs = { "*Kobold::123", "Kobold", "Bad\n/run something", "123" }
    el.targets = { "Willem" }
    el.unitscan = { "Hogger" }
    local oldName, oldPortrait = UnitName, SetPortraitTexture
    _G.UnitName = function(unit)
        if unit == "nameplate1" then return "Kobold Vermin" end
        if unit == "nameplate2" then return "Willem" end
    end
    local plateReads = 0
    _G.C_NamePlate = { GetNamePlates = function()
        plateReads = plateReads + 1
        return { { namePlateUnitToken = "nameplate2" } }
    end }
    _G.SetPortraitTexture = function(texture, unit) texture:SetTexture("portrait-" .. unit) end
    mockRXP.GetCreatureName = function(name) return name == "Kobold" and "Kobold Vermin" or name end
    ns.Targets.Refresh()
    check(spec.isHidden() and not targets:IsShown(), "Active Targets is opt-in")
    BestedXPDB.showTargets = true
    ns.Killer.RequestRefresh(true)
    flushTimers()
    local _, scan, mob, friendly, extra = targets:GetChildren()
    check(targets:IsShown() and not targets:GetScript("OnUpdate") and not extra,
        "Targets deduplicate localized names and reject unsafe or unresolved entries without polling")
    check(mob._template == "SecureActionButtonTemplate" and mob:GetAttribute("type1") == "macro"
        and mob:GetAttribute("macrotext1") == "/cleartarget\n/targetexact Kobold Vermin\n/tm !8",
        "Secure mob click targets by exact name and keeps skull on repeated clicks")
    check(scan:GetAttribute("macrotext1"):find("/tm !5", 1, true) and friendly:GetAttribute("macrotext1"):find("/tm 1", 1, true),
        "Unitscan and friendly targets use moon and star")
    check(not mob.portrait:IsShown() and mob.icon:GetWidth() == 20 and friendly.portrait:GetTexture() == "portrait-nameplate2"
        and friendly.icon:GetWidth() == 12 and targets._events.NAME_PLATE_UNIT_ADDED,
        "Existing plates provide portraits immediately and missing units use a centered marker")
    check(targets:GetWidth() == 124 and targets:GetHeight() == 46, "Compact frame fits three portraits")
    ns.Targets.Refresh()
    check(plateReads == 1, "Identical refresh avoids another nameplate walk")
    local shortcut = _G.BestedXPStepTarget
    check(shortcut:GetAttribute("macrotext1") == friendly:GetAttribute("macrotext1"),
        "Step shortcut chooses a visible match over a missing first entry")
    local active = legacyFrame.activeSteps[1]
    local oldStepId = active.stepId
    active.stepId = 987654
    _G.C_NamePlate.GetNamePlates = function()
        plateReads = plateReads + 1
        return { { namePlateUnitToken = "nameplate1" } }
    end
    ns.Killer.RequestRefresh(true)
    ns.Killer.RequestRefresh(true)
    flushTimers()
    ns.Targets.Refresh()
    check(plateReads == 2 and shortcut:GetAttribute("macrotext1") == mob:GetAttribute("macrotext1"),
        "New step ID with identical names triggers exactly one fresh pass and changes the secure action")
    active.stepId = oldStepId
    targets:GetScript("OnEvent")(targets, "NAME_PLATE_UNIT_ADDED", "nameplate1")
    check(mob.portrait:GetTexture() == "portrait-nameplate1" and not scan.hasPortrait,
        "Only the matching NPC gains a portrait")
    el.unitscan = nil
    ns.Targets.Refresh()
    check(mob.index == 1 and mob.hasPortrait and mob.portrait:IsShown() and targets:GetWidth() == 84,
        "Reordering retains portraits and removes empty space")
    el.unitscan = { "Hogger" }
    _G.C_NamePlate = nil
    el.mobs = { "Wolf", "Bear", "Boar", "Rat" }
    spec.setWidth(spec.key, 150)
    check(targets:GetHeight() == 86 and not mob.portrait:IsShown() and not mob.hasPortrait,
        "Grid wraps at the selected width and pooled tiles clear stale portraits")
    spec.setWidth(spec.key, 255)
    check(targets:GetHeight() == 46, "Wider EUI frame fits six portraits on one line")
    BestedXPDB.targetIcons = false
    ns.Targets.Refresh()
    check(mob.label:IsShown() and not mob.portrait:IsShown() and not targets._events.NAME_PLATE_UNIT_ADDED
        and mob:GetAttribute("macrotext1") == "/cleartarget\n/targetexact Wolf\n/tm !8",
        "Named rows detach portrait events and preserve click actions")
    BestedXPDB.targetIcons = true
    ns.Targets.Refresh()
    _G.UnitName, _G.SetPortraitTexture = oldName, oldPortrait
    spec.savePos(spec.key, "CENTER", "CENTER", 7, 45)
    spec.applyPos()
    check(spec.loadPos().x == 7 and targets:GetPoint(1) == "CENTER", "EUI restores target position")
    spec.setWidth(spec.key, 255)
    check(targets:GetWidth() == 244 and spec.getSize() == 255 and BestedXPDB.targetsWidth == 255,
        "EUI resizes Active Targets independently and saves width")
    ns.Card.SetFontSize(13)
    check(mob.label._size == 13, "Active Targets tracks Step Card font size")
    ns.Card.SetFontSize(ns.FONT_DEFAULT_SIZE)
    inCombat = true
    spec.setWidth(spec.key, 192)
    check(targets:GetWidth() == 244, "Target resize waits for combat to end")
    el.targets, el.mobs, el.unitscan = nil, nil, nil
    targetingMod:UpdateUnitList()
    flushTimers()
    spec.clearPos()
    check(targets:IsShown() and mob:IsShown() and targets:GetPoint(1) == "CENTER",
        "Combat defers target refresh and movement")
    check(shortcut:GetAttribute("type1") == "macro", "Combat keeps the previously prepared step action")
    inCombat = false
    onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
    check(not targets:IsShown() and not mob:IsShown() and targets:GetPoint(1) == "TOPRIGHT",
        "Target reset and clearing run after combat")
    check(targets:GetWidth() == 192, "Deferred target width applied")
    check(not shortcut:GetAttribute("type1") and not shortcut:GetAttribute("macrotext1"),
        "Empty step clears the secure action after combat")
    check(not targets._events.PLAYER_TARGET_CHANGED and not targets._events.UPDATE_MOUSEOVER_UNIT,
        "Empty target grid stops listening for portraits")
    unlockListeners.BestedXP_Targets(true)
    check(targets:IsShown() and not scan:GetAttribute("type1"), "Empty target preview has no macro")
    unlockListeners.BestedXP_Targets(false)
    check(not targets:IsShown(), "Closing EUI hides the empty preview")
    mockRXP.rares = { Elwynn = { "Fedfennel" } }
    _G.GetRealZoneText = function() return "Elwynn" end
    BestedXPDB.showZoneRares = true
    onEvent(eventFrame, "ZONE_CHANGED")
    check(targets:IsShown() and scan:GetAttribute("macrotext1") == "/cleartarget\n/targetexact Fedfennel\n/tm !5",
        "Optional zone rares provide manual buttons")
    check(not shortcut:GetAttribute("type1"), "Zone rares never take over the step shortcut")
    _G.GetRealZoneText, mockRXP.rares, mockRXP.GetCreatureName = nil, nil, nil
    onEvent(eventFrame, "ZONE_CHANGED")
    check(not targets:IsShown(), "Leaving zone clears stale rares")
    BestedXPDB.showZoneRares, BestedXPDB.showTargets = false, false
end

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
check(unlockElements["BestedXP_PartySide"].getSize() == BestedXPDB.width, "Party preview inherits main card width")
unlockElements["BestedXP_PartySide"].savePos("BestedXP_PartySide", "CENTER", "CENTER", 200, 100)
check(BestedXPDB.partySidePos and BestedXPDB.partySidePos.point == "TOP" and BestedXPDB.partySidePos.x == 200,
    "Party Pop-Out Unlock Mode savePos normalizes to TOP anchor")
unlockElements["BestedXP_PartySide"].setWidth("BestedXP_PartySide", 260)
check(BestedXPDB.partySideWidth == 260, "Party Pop-Out Unlock Mode setWidth updates BestedXPDB.partySideWidth")
check(not BestedXPDB.partyMatchWidth, "resizing pop-out independently unlinks width")
unlockElements["BestedXP_PartySide"].clearPos("BestedXP_PartySide")
check(BestedXPDB.partySidePos == nil, "Party Pop-Out Unlock Mode clearPos re-docks beside Step Card")
for _, fn in pairs(unlockListeners) do fn(false) end
check(itemsFrame:IsShown() == false, "Exiting unlock mode re-hides empty Items bar")
check(ns.Card.IsSidePanelShown() == false, "Exiting unlock mode re-hides empty Party Pop-Out panel")

-- 6. Verify Waypoint Arrow throttling & idle OnUpdate detachment ------------
local arrowFrame = ns.Arrow.GetFrame()
check(arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == true, "Arrow active and ticking with waypoint")

do
    local icon, title, distance = arrowFrame:GetRegions()
    local waypoint = rxpArrow.element
    local function tick(dt)
        arrowFrame:GetScript("OnUpdate")(arrowFrame, dt or ns.ARROW_TICK_INTERVAL)
    end
    local function tinted(c)
        return icon._vc[1] == c[1] and icon._vc[2] == c[2] and icon._vc[3] == c[3] and icon._vc[4] == 1
    end
    local function choose(label, style)
        local buttons = {}
        for _, f in ipairs(allFrames) do
            if f._skinButton and f.label and f.label:GetText() == label then buttons[#buttons + 1] = f end
        end
        check(#buttons == 2, label .. " is available in both settings panels")
        buttons[1]:GetScript("OnClick")(buttons[1])
        check(BestedXPDB.arrowStyle == style and buttons[1]._selected and buttons[2]._selected,
            label .. " updates both panels and the saved style")
    end
    ns.Settings.Open()
    ns.Settings.Toggle()
    local initialTexture = icon:GetTexture()
    local rotations, formats, labels = icon._rotCalls, distance._fmtCalls, title._setTextCalls
    playerX, playerY = waypoint.wx, waypoint.wy + 40
    tick(0.01)
    check(icon._rotCalls == rotations and distance._fmtCalls == formats, "Arrow skips work before 40 ms")
    tick(0.03)
    check(icon._rotCalls == rotations + 1 and distance:GetText() == "40 yd" and tinted(ns.Theme.warn),
        "Dynamic arrow updates at 25 Hz and warns when facing away")
    playerY = waypoint.wy + 20.25
    tick()
    formats = distance._fmtCalls
    playerY = waypoint.wy + 19.75
    tick()
    check(tinted(ns.Theme.done) and icon._rotCalls == rotations + 1 and distance._fmtCalls == formats,
        "Crossing 20 yards changes tint even when rotation and rounded yards are unchanged")
    check(title._setTextCalls == labels, "Moving leaves the waypoint label cached")

    choose("Fixed color", "fixed")
    check(tinted(ns.Theme.accent) and icon:GetWidth() == 34 and icon:GetTexture() == initialTexture,
        "Fixed color immediately restores the BestedXP accent without changing the icon")
    local fixedTint = icon._vc
    playerY = waypoint.wy - 42.75
    tick()
    playerY = waypoint.wy + 42.75
    tick()
    check(icon._vc == fixedTint and distance:GetText() == "43 yd" and title._setTextCalls == labels,
        "Fixed color keeps rotating and counting down without tint or label writes")
    choose("Dynamic", "dynamic")
    check(tinted(ns.Theme.warn), "Switching back to dynamic recomputes the tint without turning")
    looksChangedCb()
    check(tinted(ns.Theme.warn), "Live skin changes preserve the current directional state")

    rxpArrow.texture:SetTexture("StockGreenArrow")
    mockRXP.settings = { profile = { arrowText = 12 } }
    mockRXP.font = "StockFont"
    mockRXP.activeTheme = { textColor = { 0.8, 0.9, 0.7 } }
    mockRXP.guideTextColors = { RXP_FRIENDLY_ = "FF123456" }
    choose("RestedXP", "rxp")
    local white = { 1, 1, 1 }
    check(icon:GetTexture() == "StockGreenArrow" and icon:GetWidth() == 32 and tinted(white),
        "Stock style uses the unmodified RestedXP texture at its default size")
    check(title._font == "StockFont" and title._size == 12 and distance._size == 12 and distance._flags == "OUTLINE"
        and distance._color[2] == 0.9 and title._point[5] == -5 and title._w == 0 and distance:GetText() == "(42yd)",
        "RestedXP font, label spacing and floored yard format apply while stationary")
    check(title:GetText() == "Go to |cFF123456Willem|r" and waypoint.title == "Go to |cRXP_FRIENDLY_Willem|r",
        "Stock token colors do not mutate the source waypoint")
    looksChangedCb()
    check(tinted(white) and title._font == "StockFont", "Skin changes leave the stock look intact")
    local stockTint = icon._vc
    formats, labels = distance._fmtCalls, title._setTextCalls
    playerY = waypoint.wy - 42.25
    tick()
    check(icon._vc == stockTint and icon._rot == 0 and distance._fmtCalls == formats,
        "Stock arrow rotates without recoloring or reformatting unchanged yards")
    playerY = waypoint.wy - 11.25
    tick()
    check(distance:GetText() == "(11yd)" and title._setTextCalls == labels and icon._vc == stockTint,
        "Stock movement updates only the integer distance")

    mockRXP.settings.profile.enableV2Interface = true
    mockRXP.v2.GetTheme = function() return { navigationArrow = "StockV2Arrow" } end
    mockRXP.SetupArrow()
    mockRXP.UpdateArrowData()
    flushTimers()
    check(icon:GetTexture() == "StockV2Arrow" and not mockRXP.v2:IsEnabled() and not rxpArrow:GetScript("OnUpdate")
        and not rxpArrow.texture:IsShown() and ns.Arrow.IsTicking(),
        "V2 theme works without restarting either suppressed RXP renderer")

    rxpArrow.element = { wx = waypoint.wx, wy = waypoint.wy }
    tick()
    check(title:GetText() == "" and distance._point[2] == icon, "Untitled RXP waypoints show only the distance")
    rxpArrow.element = nil
    unlockListeners.BestedXP_Arrow(true)
    check(not ns.Arrow.IsTicking() and distance:GetText() == "(42yd)" and tinted(white), "Stock mover preview is static")
    rxpArrow.element = waypoint
    unlockListeners.BestedXP_Arrow(false)
    check(distance:GetText() == "(11yd)" and title:GetText() == "Go to |cFF123456Willem|r", "Preview restores real labels")

    rxpArrow.wrongContinent = true
    tick()
    check(not ns.Arrow.IsTicking() and title:GetText() == "" and distance:GetText() == "~" and tinted(white),
        "A cross-zone transition between refreshes detaches the stock arrow")
    choose("Fixed color", "fixed")
    check(tinted(ns.Theme.accent) and title:GetText() == "Different Zone" and not ns.Arrow.IsTicking(),
        "Fixed cross-zone indicator keeps its accent and stays idle")
    local originalGoto = mockRXP.UpdateGotoSteps
    mockRXP.UpdateGotoSteps = function() rxpArrow.wrongContinent = false end
    newTickers[1].fn()
    newTickers[1].fn()
    flushTimers()
    mockRXP.UpdateGotoSteps = originalGoto
    check(ns.Arrow.IsTicking() and distance:GetText() == "11 yd" and title:GetText() == "Go to |cFF3EE07AWillem|r",
        "Returning via UpdateGotoSteps alone wakes the arrow and restores BestedXP labels")
    choose("Dynamic", "dynamic")
    check(tinted(ns.Theme.done) and title._font == ns.Theme.font and title._w == 200 and distance._size == 10,
        "Aligned dynamic arrow and theme fonts restored")
    UIParent:Hide()
    arrowFrame:GetScript("OnHide")(arrowFrame)
    check(not ns.Arrow.IsTicking(), "Hiding the UI detaches the arrow")
    UIParent:Show()
    arrowFrame:GetScript("OnShow")(arrowFrame)
    check(ns.Arrow.IsTicking(), "Showing the UI resumes a live arrow")
    local facing = _G.GetPlayerFacing
    _G.GetPlayerFacing = function() return nil end
    tick()
    check(not arrowFrame:IsShown() and not ns.Arrow.IsTicking(), "Unavailable player facing hides and detaches the arrow")
    _G.GetPlayerFacing = facing
    newTickers[1].fn()
    newTickers[1].fn()
    flushTimers()
    check(ns.Arrow.IsTicking() and arrowFrame:IsShown() and #newTickers == 1,
        "The existing waypoint check recovers from missing position data without another timer")
    local active, ghost = mockRXP.activeWaypoints, _G.UnitIsGhost
    mockRXP.activeWaypoints = {}
    rxpArrow:Hide()
    mockRXP.UpdateArrowData()
    flushTimers()
    check(not ns.Arrow.IsTicking() and not arrowFrame:IsShown(), "A cleared map cannot retain a stale arrow element")
    _G.UnitIsGhost = function() return true end
    rxpArrow.element = { wx = waypoint.wx, wy = waypoint.wy, title = "Corpse" }
    mockRXP.UpdateArrowData()
    flushTimers()
    check(ns.Arrow.IsTicking() and title:GetText() == "Corpse", "Ghost navigation can run without a guide waypoint list")
    rxpArrow.element.title = "Spirit Healer"
    formats = distance._fmtCalls
    mockRXP.UpdateArrowData()
    flushTimers()
    check(title:GetText() == "Spirit Healer" and distance._fmtCalls == formats,
        "Reusing the ghost waypoint updates its title without reformatting the distance")
    rxpArrow.element = waypoint
    mockRXP.activeWaypoints, _G.UnitIsGhost = active, ghost
    rxpArrow:Show()
    rxpArrow.texture:SetTexture(nil)
    mockRXP.settings, mockRXP.activeTheme, mockRXP.font, mockRXP.guideTextColors, mockRXP.v2.GetTheme = nil, nil, nil, nil, nil
    playerX, playerY = 0, 0
end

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
do
    local count = 0
    for line in io.lines("Bindings.xml") do
        if line:find("<Binding ") then
            count = count + 1
            check(_G[line:match('category="([^"]+)"')] == "BestedXP", "Binding resolves to the dedicated BestedXP section")
        end
    end
    check(count == 3, "All three BestedXP bindings are present")
end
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
do
    local oldWidth, oldSize = BestedXPDB.width, BestedXPDB.fontSize
    ns.Card.SetWidth(490)
    check(ns.Card.GetSidePanelFrame():GetWidth() == 260, "independent pop-out keeps custom width")
    ns.Settings.Refresh()
    local toggle
    for _, f in ipairs(allFrames) do
        if f.box and f.text and f.text._text == "Match party pop-out width to Step Card" then toggle = f end
    end
    check(toggle and not toggle:GetChecked(), "party settings reflect independent resize")
    toggle:GetScript("OnClick")(toggle)
    check(BestedXPDB.partyMatchWidth and ns.Card.GetSidePanelFrame():GetWidth() == 490,
        "party settings relink to main card above the old 420px limit")
    local elements = sampleGuide.steps[1].elements
    local orig = elements[2].text
    elements[2].text = "7/10 Worn Stone Token"
    local icon = mockRXP.icons.accept
    mockRXP._decodedPayloads.P_SHARED = { { index = 4, stepId = 10010,
        text = elements[1].text .. "\nMelee warning\n" .. icon .. "3/10 Worn Stone Token" } }
    mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_SHARED", "Tharok-Realm")
    flushTimers()
    local sc, instruction, objective
    for _, f in ipairs(allFrames) do
        if f.rows and f.hdrBg and f:IsShown() then sc = f end
        if f.element == elements[1] then instruction = f.text end
        if f.element == elements[2] then objective = f.text end
    end
    check(sc and #sc.rows == 2 and sc.rows[1]._text == instruction._text and sc.rows[2]._text == icon .. " 3/10 Worn Stone Token",
        "pinned card uses local instructions and sender's count")
    ns.Card.SetWidth(320)
    ns.Card.SetFontSize(15)
    check(ns.Card.GetSidePanelFrame():GetWidth() == 320 and sc.rows[1]._w == instruction._w and sc.rows[2]._w == objective._w,
        "pinned text and objective widths match the main card after resize")
    check(sc.rows[1]._size == 15 and sc.rows[2]._size == objective._size, "pinned rows follow live font changes")
    elements[2].text = orig
    mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP1", "Tharok-Realm")
    flushTimers()
    check(sc.rows[1]._text:find("Wolf Meat", 1, true) and not sc.rows[2]:IsShown(),
        "fallback restores sender's block and hides unused pooled rows")
    ns.Card.SetWidth(oldWidth)
    ns.Card.SetFontSize(oldSize)
end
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

-- A transient roster gap can move the same player to another unit slot.
do
    local function rosterGap()
        partyRoster = { { name = "Lyra", class = "MAGE" } }
        onEvent(eventFrame, "GROUP_ROSTER_UPDATE")
        flushTimers()
        check(not ns.Card.IsSidePanelShown(), "Missing teammate hides the panel without pinning their replacement")
        partyRoster[2] = { name = "Tharok", class = "WARRIOR" }
        onEvent(eventFrame, "GROUP_ROSTER_UPDATE")
        mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP3", "Tharok")
        flushTimers()
    end
    ns.Card.TogglePartyExpanded("Tharok")
    check(not BestedXPDB.partyPins.Tharok, "Pins are temporary by default")
    rosterGap()
    check(not ns.Card.IsSidePanelShown(), "Default behavior drops the pin when a member disappears")
    ns.Card.TogglePartyExpanded("Tharok")
    ns.Card.SetRememberPartyPins(true)
    check(BestedXPDB.partyPins.Tharok, "Opting in remembers currently pinned teammates")
    rosterGap()
    check(ns.Card.IsSidePanelShown(), "Fresh progress restores a remembered pin")
    check(not ns.Card.TogglePartyExpanded("Tharok") and not BestedXPDB.partyPins.Tharok,
        "Explicit unpin forgets a restored teammate")
end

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
check(not ns.Card.IsSidePanelShown() and BestedXPDB.partyPins.Tharok,
    "Preview teammates do not inherit real pins with matching names")
ns.Card.TogglePartyExpanded("Lyra")
check(ns.Card.IsSidePanelShown() and not BestedXPDB.partyPins.Lyra, "Preview pins stay out of saved settings")
ns.Card.TogglePartyExpanded("Lyra")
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

-- The tabbed pin survives a full group leave and a preview in another display mode.
BestedXPDB.killModules.communications = false
for attempt = 1, 2 do
    partyRoster = { { name = "Tharok", class = "WARRIOR" } }
    onEvent(eventFrame, "GROUP_ROSTER_UPDATE")
    mockRXP.v2.events:Trigger("UpdateActiveSteps", "P_STEP1", "Tharok-Realm")
    flushTimers()
    if attempt == 1 then
        check(ns.Card.IsSidePanelShown(), "Rejoining restores the tabbed pop-out in minimalist mode")
        ns.Card.TogglePartyExpanded("Tharok")
    else
        check(ns.Killer.HasPartyMembers() and not ns.Card.IsSidePanelShown(), "Explicit unpin survives the next rejoin")
        ns.Card.TogglePartyExpanded("Tharok")
        ns.Card.SetRememberPartyPins(false)
        check(ns.Card.IsSidePanelShown() and not next(BestedXPDB.partyPins),
            "Opting out clears saved pins and keeps the current panel open")
    end
    partyRoster = {}
    onEvent(eventFrame, "GROUP_LEFT")
    flushTimers()
end
BestedXPDB.killModules.communications = true

-- 10. Verify Non-Blocking Guide Importer Wrapper -----------------------------
local simClockMs = 1000
_G.debugprofilestop = function()
    simClockMs = simClockMs + 4 -- advance 4ms per call to trigger multi-frame coroutine yielding
    return simClockMs
end

-- Simple deterministic base64 encoder/decoder + mock zlib wrapper for smoke test
local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local b64lookup = {}
for idx = 1, #b64chars do b64lookup[b64chars:sub(idx, idx)] = idx - 1 end
local function b64encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = b64chars:sub(c1 + 1, c1 + 1)
            .. b64chars:sub(c2 + 1, c2 + 1)
            .. (b and b64chars:sub(c3 + 1, c3 + 1) or "=")
            .. (c and b64chars:sub(c4 + 1, c4 + 1) or "=")
    end
    return table.concat(out)
end
local function b64decode(str)
    local out = {}
    str = str:gsub("[^A-Za-z0-9%+%/%=]", "")
    for i = 1, #str, 4 do
        local a = b64lookup[str:sub(i, i)] or 0
        local b = b64lookup[str:sub(i + 1, i + 1)] or 0
        local ch3, ch4 = str:sub(i + 2, i + 2), str:sub(i + 3, i + 3)
        local c = b64lookup[ch3] or 0
        local d = b64lookup[ch4] or 0
        local n = a * 262144 + b * 4096 + c * 64 + d
        out[#out + 1] = string.char(math.floor(n / 65536) % 256)
        if ch3 ~= "=" then out[#out + 1] = string.char(math.floor(n / 256) % 256) end
        if ch4 ~= "=" then out[#out + 1] = string.char(n % 256) end
    end
    return table.concat(out)
end

local mockKeyS = {}
for i = 0, 255 do mockKeyS[i] = (i * 13 + 7) % 256 end

_G.C_EncodingUtil = {
    DecodeBase64 = function(s) return b64decode(s) end,
    DecompressString = function(compressed, method)
        check(method == 1, "DecompressString called with Zlib method 1")
        -- Strip 2-byte zlib header & 4-byte Adler-32 trailer (identity mock payload)
        return compressed:sub(3, -5)
    end,
}

mockRXP.version = 40000
mockRXP.db = { profile = { guides = {} } }
mockRXP.settings = { profile = {} }
mockRXP.emptyGuide = { empty = true, steps = {} }
mockRXP.ReadCacheData = function(mode)
    if mode == "buffer" then return mockKeyS end
    return "12345"
end
local importedMockCount = 0
mockRXP.ImportGuide = function(guideText)
    importedMockCount = importedMockCount + 1
    local name = guideText:match("#name%s+([^\n]+)") or ("Imported " .. importedMockCount)
    local group = guideText:match("#group%s+([^\n]+)") or "Forever Leveling"
    local key = group .. "||" .. name
    local g = {
        name = name,
        displayname = name,
        group = group,
        key = group .. "||" .. name,
        version = 1,
        imported = true,
        steps = { { index = 1, elements = { { text = "Step 1" } } } },
    }
    -- Use standard RXP 3-part key format (group|subgroup|name)
    g.key = group .. "||" .. name
    if not guideText:find("<< Horde", 1, true) then mockRXP.guides[key] = g end
    mockRXP.db.profile.guides[g.key .. "|" .. importedMockCount] = { key = g.key, cache = true }
    return g
end

local function buildEncodedImport(guideTexts, hashOverride)
    local joined = table.concat(guideTexts, "\0")
    local h = hashOverride or ns.Adler32Chunked(joined)
    local u = h % 4294967296
    local trailer = string.char(
        math.floor(u / 0x1000000) % 256,
        math.floor(u / 0x10000) % 256,
        math.floor(u / 0x100) % 256,
        u % 256
    )
    local zlibMock = string.char(0x78, 0x9c) .. joined .. trailer
    local encrypted = ns.RC4DecryptChunked(zlibMock, mockKeyS)
    local b64 = b64encode(encrypted)
    return string.format("%d|%d:%s%%|40000", #guideTexts, h, b64)
end

-- Idle worker must have zero OnUpdate
check(ns.Importer.IsWorkerTicking() == false and ns.Importer.IsImporting() == false,
    "Importer worker has zero steady-state OnUpdate when idle")

-- /bxp import opens globally-named EllesmereUI importer window
_G.SlashCmdList["BESTEDXP"]("import")
check(_G.BestedXPImporter ~= nil and _G.BestedXPImporter:IsShown() == true,
    "/bxp import opens BestedXPImporter window")

-- Simulate fast chunked paste via OnEditFocusGained -> OnChar -> OnUpdate flush
local sampleEncoded = buildEncodedImport({
    "#group Forever Leveling\n#name 01-06 Northshire",
    "#group Forever Leveling\n#name 06-11 Elwynn Forest",
    "#group Forever Leveling\n#name 11-14 Westfall",
    "#group Forever Leveling\n#name 14-18 Redridge",
    "#group Forever Leveling\n#name 18-22 Duskwood",
})
local eb = ns.Importer.GetPasteEditBox()
check(eb ~= nil, "Importer created paste EditBox")
eb:GetScript("OnEditFocusGained")(eb)
check(eb._maxBytes == 1, "Paste EditBox sets MaxBytes=1 on focus to avoid WoW glyph layout freeze")
local onChar = eb:GetScript("OnChar")
for idx = 1, #sampleEncoded do
    onChar(eb, sampleEncoded:sub(idx, idx))
end
local pasteUpd = eb:GetScript("OnUpdate")
check(type(pasteUpd) == "function", "OnChar attaches temporary paste-completion OnUpdate")
pasteUpd(eb) -- frame 1: seq changed
pasteUpd(eb) -- frame 2: idle 1
pasteUpd(eb) -- frame 3: idle 2 -> flushes & detaches OnUpdate
check(eb:GetScript("OnUpdate") == nil, "Paste EditBox detaches OnUpdate immediately after paste flush")
check(#eb:GetText() <= 123, "Paste EditBox displays truncated preview instead of full megabyte string")

-- Run non-blocking coroutine import across frames
local okStart = ns.Importer.StartImport()
check(okStart == true and ns.Importer.IsImporting() == true and ns.Importer.IsWorkerTicking() == true,
    "Importer.StartImport launches non-blocking worker coroutine")
local worker = ns.Importer.GetWorkerFrame()
local frames = 0
while ns.Importer.IsImporting() and frames < 200 do
    frames = frames + 1
    worker:GetScript("OnUpdate")(worker)
end
flushTimers()
local impState, impFrac, impMsg = ns.Importer.GetStatus()
check(impState == "done" and impFrac == 1 and ns.Importer.IsWorkerTicking() == false,
    "Importer completes smoothly across multiple frames and detaches OnUpdate (" .. tostring(impMsg) .. ")")
check(frames >= 2, "Importer yielded across multiple frames (" .. tostring(frames) .. " frames)")
local importedList = ns.Importer.ListImportedGuides()
check(#importedList == 5, "All 5 imported guides registered and listed (" .. tostring(#importedList) .. ")")

-- Re-importing the same pack deduplicates rxp.db.profile.guides (stays at 5, not 10)
check(ns.Importer.StartImport(sampleEncoded) == true, "Starts second import of same pack")
frames = 0
while ns.Importer.IsImporting() and frames < 200 do
    frames = frames + 1
    worker:GetScript("OnUpdate")(worker)
end
flushTimers()
local cachedDbCount = 0
for _ in pairs(mockRXP.db.profile.guides) do cachedDbCount = cachedDbCount + 1 end
check(cachedDbCount == 5, "Re-importing same pack deduplicates rxp.db.profile.guides (count=" .. tostring(cachedDbCount) .. ")")

-- Account mismatch rejected cleanly before decompression
local badEncoded = buildEncodedImport({ "#group Bad\n#name WrongAcct" }, 12345)
-- Corrupt the hash in the envelope so trailer doesn't match
local mismatchEncoded = badEncoded:gsub("^1|12345:", "1|99999:")
check(ns.Importer.StartImport(mismatchEncoded) == true, "Starts mismatch validation")
frames = 0
while ns.Importer.IsImporting() and frames < 50 do
    frames = frames + 1
    worker:GetScript("OnUpdate")(worker)
end
local badState, _, badMsg = ns.Importer.GetStatus()
check(badState == "error" and badMsg:find("Account mismatch", 1, true) ~= nil and ns.Importer.IsWorkerTicking() == false,
    "Account mismatch caught cleanly and worker OnUpdate detached")

-- Delete single imported guide cleans both rxp.guides and rxp.db.profile.guides
local delKey = importedList[1].key
check(ns.Importer.DeleteImportedGuide(delKey) == true, "DeleteImportedGuide removes single guide")
check(#ns.Importer.ListImportedGuides() == 4, "4 imported guides remain after deleting 1")

-- Purge all imported guides
check(ns.Importer.PurgeImportedGuides() == true, "PurgeImportedGuides clears all imported guides")
check(#ns.Importer.ListImportedGuides() == 0, "0 imported guides remain after purge")

-- RXP accepts the entire pack but only loads character-compatible guides.
do
    local pack = {}
    for i = 1, 225 do
        pack[i] = "#group Mixed\n#name Guide " .. i .. (i > 101 and "\n<< Horde" or "")
    end
    pack[226] = pack[225]
    check(ns.Importer.StartImport(buildEncodedImport(pack)), "Starts mixed-character import")
    for i = 1, 500 do
        if not ns.Importer.IsImporting() then break end
        worker:GetScript("OnUpdate")(worker)
    end
    flushTimers()
    local state, _, message = ns.Importer.GetStatus()
    local guides = ns.Importer.ListImportedGuides()
    local loaded = 0
    for _, guide in ipairs(guides) do
        if guide.loaded then loaded = loaded + 1 end
    end
    check(state == "done" and message:find("Imported 225 guides", 1, true) and #guides == 225 and loaded == 101,
        "225 unique imports listed, 101 loaded for this character")
    check(ns.Importer.DeleteImportedGuide("Mixed||Guide 225") and #ns.Importer.ListImportedGuides() == 224,
        "Saved-only guide can be deleted")
    ns.Importer.PurgeImportedGuides()
    check(#ns.Importer.ListImportedGuides() == 0, "Purge clears saved-only guides too")
end

-- Staged file import (ns.STAGED_IMPORT) runs once and deduplicates on reload
ns.STAGED_IMPORT = sampleEncoded
check(ns.Importer.CheckPendingImport() == true, "CheckPendingImport consumes ns.STAGED_IMPORT")
check(ns.STAGED_IMPORT == nil, "ns.STAGED_IMPORT cleared immediately from memory")
frames = 0
while ns.Importer.IsImporting() and frames < 200 do
    frames = frames + 1
    worker:GetScript("OnUpdate")(worker)
end
flushTimers()
check(#ns.Importer.ListImportedGuides() == 5 and type(BestedXPDB.lastStagedImportSig) == "string",
    "Staged file import completed and recorded deduplication signature")
ns.STAGED_IMPORT = sampleEncoded
check(ns.Importer.CheckPendingImport() == false and ns.Importer.IsWorkerTicking() == false,
    "Duplicate staged file ignored on subsequent reload")

-- 11. Regression: Killer.ListGuides skips RXP guideList metadata keys (names_, weight_, sorted_)
mockRXP.guideList["*RestedXP Forever Guide (H)"] = {
    names_ = { { name = "01-06 Durotar", group = "RestedXP Forever Guide (H)" } },
    weight_ = 1,
    sorted_ = true,
    ["01-06 Northshire"] = "Forever Leveling||01-06 Northshire",
}
local listedGuides = ns.Killer.ListGuides()
local foundNamesMeta = false
for i = 1, #listedGuides do
    if listedGuides[i].name == "names_" or listedGuides[i].displayName == "names_" then
        foundNamesMeta = true
    end
end
check(foundNamesMeta == false, "Killer.ListGuides never exposes RXP internal names_ metadata as a guide")

-- 12. Regression: W.Window raises Z-order and syncs bgFrame levels on Show
ns.Settings.Open()
local settingsLvl = _G.BestedXPSettings:GetFrameLevel()
check(BestedXPSettings.bgFrame._skinShell and BestedXPSettings.close._skinClose,
    "EUI skins window backdrops and close buttons")
check(_G.BestedXPSettings._toplevel == true and _G.BestedXPSettings:GetFrameStrata() == "DIALOG"
    and _G.BestedXPSettings.bgFrame:GetFrameLevel() == settingsLvl,
    "BestedXPSettings is toplevel with synced bgFrame level")
_G.BestedXPGuidePicker:Hide()
ns.Card.ToggleGuidePicker()
local pickerLvl = _G.BestedXPGuidePicker:GetFrameLevel()
check(pickerLvl > settingsLvl and _G.BestedXPGuidePicker.bgFrame:GetFrameLevel() == pickerLvl,
    "Opening Select Guide raises it cleanly above BestedXPSettings with synced bgFrame")
ns.Importer.Open()
local impLvl = _G.BestedXPImporter:GetFrameLevel()
check(impLvl > pickerLvl and _G.BestedXPImporter.bgFrame:GetFrameLevel() == impLvl,
    "Opening Importer raises it cleanly above Select Guide with synced bgFrame")

-- 13. Regression: Previous Step (<) works on completed/sticky guides (e.g. Onyxia 54/54) without bouncing back
local onyGuide = {
    name = "Onyxia Attunement (H)",
    displayname = "Onyxia Attunement (H)",
    group = "Attunements",
    steps = {
        { index = 1, completed = true, elements = { { text = "Talk to Warlord Goretooth", completed = true, skip = true } } },
        { index = 2, completed = true, sticky = true, elements = { { text = "Sticky reminder", completed = true } } },
        { index = 3, completed = true, hidewindow = true, elements = {} },
    },
}
local onyCur = 3
local origGetProg = mockRXP.GetGuideProgress
local origSetStepFn = mockRXP.SetStep
local origUpdComp = mockRXP.UpdateStepCompletion
local origGuide = mockRXP.currentGuide

mockRXP.currentGuide = onyGuide
mockRXP.GetGuideProgress = function() return onyCur end
-- Simulate real RXP SetStep: bounces forward if target is sticky or still marked completed!
mockRXP.SetStep = function(n)
    local st = onyGuide.steps[n]
    if st and (st.sticky or st.completed) and n < #onyGuide.steps then
        onyCur = n + 1
        mockRXP.RXPFrame.activeSteps = { onyGuide.steps[onyCur] }
        return
    end
    onyCur = n
    mockRXP.RXPFrame.activeSteps = { st }
    mockRXP.updateSteps = true
end
mockRXP.UpdateStepCompletion = function()
    local st = onyGuide.steps[onyCur]
    if st and onyCur < #onyGuide.steps then
        local done, tot = ns.StepProgress(st)
        if tot == 0 or done >= tot then
            st.completed = true
            mockRXP.loadNextStep = true
        end
    end
end

ns.Killer.StepDelta(-1)
flushTimers()
check(onyCur == 1, "Previous Step skips sticky step 2, clears completed/skip on step 1, and lands on step 1 (got " .. tostring(onyCur) .. ")")
check(onyGuide.steps[1].elements[1].skip == nil, "Previous Step clears manual skip flag on target step elements")
-- Simulate headless ticks (including async QUEST_LOG_UPDATE setting updateSteps = true): must NOT bounce back to 3!
mockRXP.updateSteps = true
newTickers[1].fn()
newTickers[1].fn()
flushTimers()
check(onyCur == 1, "Manual Previous Step holds steady on already-completed step without auto-bouncing forward")

-- Stepping forward (>) releases manual hold
ns.Killer.StepDelta(1)
flushTimers()
check(onyCur == 3, "Next Step advances forward normally and releases manual hold (got " .. tostring(onyCur) .. ")")

mockRXP.currentGuide = origGuide
mockRXP.GetGuideProgress = origGetProg
mockRXP.SetStep = origSetStepFn
mockRXP.UpdateStepCompletion = origUpdComp

-- 14. Hover close orb, minimap icon, /bxp reopen, and BG/Raid auto-hide ------
mockRXP.activeItems = { [6948] = true }
ns.Items.Refresh()
ns.Arrow.Refresh()
local cardFrame = ns.Card.GetFrame()
local itemsFrame = ns.Items.GetFrame()
local arrowFrame = ns.Arrow.GetFrame()
local header = cardFrame.header
local closeOrb = cardFrame.closeOrb
check(itemsFrame:IsShown() == true and arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == true,
    "Items bar and Arrow active before visibility tests")

-- Minimap icon registered cleanly via LibDataBroker + LibDBIcon
check(dbIconRegistered["BestedXP"] ~= nil and ldbObjects["BestedXP"] ~= nil,
    "Minimap launcher registered via LibDataBroker-1.1 and LibDBIcon-1.0")
check(ldbObjects["BestedXP"].icon == ns.ICON, "Minimap icon uses BestedXP Media\\icon")
check(dbIconShown["BestedXP"] == true, "Minimap icon shown by default")
local tipLines = {}
ldbObjects["BestedXP"].OnTooltipShow({ AddLine = function(_, line) tipLines[#tipLines + 1] = line end })
check(#tipLines >= 2, "Minimap tooltip renders title and click hints")

_G.SlashCmdList["BESTEDXP"]("minimap")
check(dbIconShown["BestedXP"] == false and BestedXPDB.minimap.hide == true, "/bxp minimap hides minimap icon")
_G.SlashCmdList["BESTEDXP"]("minimap")
check(dbIconShown["BestedXP"] == true and BestedXPDB.minimap.hide == false, "/bxp minimap restores minimap icon")

-- Close orb appears only on header hover, hides on leave, zero OnUpdate
check(closeOrb ~= nil and closeOrb:IsShown() == false, "Header close orb starts hidden")
header._mouseOver = true
header:GetScript("OnEnter")(header)
check(closeOrb:IsShown() == true, "Hovering top bar reveals the close orb")
check(cardFrame:GetScript("OnUpdate") == nil, "Header hover orb adds zero OnUpdate on Step Card")

-- Moving from header onto orb keeps orb visible
header._mouseOver = false
closeOrb._mouseOver = true
header:GetScript("OnLeave")(header)
flushTimers()
check(closeOrb:IsShown() == true, "Close orb stays visible while mouse is over the orb")

-- Leaving both header and orb hides the orb
closeOrb._mouseOver = false
closeOrb:GetScript("OnLeave")(closeOrb)
for i = 1, #(closeOrb._hooks.OnLeave or {}) do closeOrb._hooks.OnLeave[i](closeOrb) end
flushTimers()
check(closeOrb:IsShown() == false, "Close orb hides after leaving top bar and orb")

-- Clicking close orb completely hides Card, Items, Arrow (detaching OnUpdate), and restores quest tracker
BestedXPDB.replaceQuestTracker = true
ns.Card.SyncQuestTracker()
check(_G.EUI_CustomQuestTracker:IsShown() == false, "Quest tracker suppressed before closing BestedXP")
header._mouseOver = true
header:GetScript("OnEnter")(header)
check(closeOrb:IsShown() == true, "Close orb shown before clicking")
closeOrb:GetScript("OnClick")(closeOrb, "LeftButton")
check(BestedXPDB.enabled == false, "Clicking close orb disables BestedXP")
check(cardFrame:IsShown() == false and closeOrb:IsShown() == false, "Card and close orb hidden after close")
check(itemsFrame:IsShown() == false, "Quest Items bar hidden after close")
check(arrowFrame:IsShown() == false and ns.Arrow.IsTicking() == false, "Arrow hidden and OnUpdate detached after close")
check(_G.EUI_CustomQuestTracker:IsShown() == true, "Quest tracker restored when BestedXP is closed")

-- Typing /bxp (bare command) while hidden makes BestedXP reappear
_G.SlashCmdList["BESTEDXP"]("")
check(BestedXPDB.enabled == true and cardFrame:IsShown() == true, "Typing /bxp reopens BestedXP when hidden")
check(itemsFrame:IsShown() == true and arrowFrame:IsShown() == true and ns.Arrow.IsTicking() == true,
    "Typing /bxp restores Quest Items bar and Waypoint Arrow")

-- Minimap left-click toggles completely hidden <-> visible; right-click toggles Settings
ldbObjects["BestedXP"].OnClick(nil, "LeftButton")
check(BestedXPDB.enabled == false and cardFrame:IsShown() == false and ns.Arrow.IsTicking() == false,
    "Minimap left-click hides BestedXP completely")
ldbObjects["BestedXP"].OnClick(nil, "LeftButton")
check(BestedXPDB.enabled == true and cardFrame:IsShown() == true and ns.Arrow.IsTicking() == true,
    "Minimap left-click reopens BestedXP completely")

_G.BestedXPSettings:Hide()
ldbObjects["BestedXP"].OnClick(nil, "RightButton")
check(_G.BestedXPSettings:IsShown() == true, "Minimap right-click opens Settings")
_G.BestedXPSettings:Hide()

-- Auto-hide in Battlegrounds & Raids (enabled by default)
check(BestedXPDB.hideInBgAndRaids == true, "hideInBgAndRaids defaults to true")
mockInInstance, mockInstanceType, mockInstanceMapID = true, "raid", 409
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.IsInstanceAutoHidden() == true and BestedXPDB.enabled == true,
    "Entering a Raid auto-hides without clearing user enabled preference")
check(cardFrame:IsShown() == false and itemsFrame:IsShown() == false and arrowFrame:IsShown() == false and ns.Arrow.IsTicking() == false,
    "Entering a Raid hides Card, Items, and detaches Arrow OnUpdate")
check(_G.EUI_CustomQuestTracker:IsShown() == true, "Quest tracker restored while auto-hidden in Raid")

-- Leaving combat while auto-hidden in Raid must NOT resurrect the Step Card
BestedXPDB.hideInCombat = true
inCombat = true
onEvent(eventFrame, "PLAYER_REGEN_DISABLED")
inCombat = false
onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
check(cardFrame:IsShown() == false, "PLAYER_REGEN_ENABLED does not show Card while auto-hidden in Raid")
BestedXPDB.hideInCombat = false

-- Clicking minimap icon inside Raid temporarily overrides auto-hide for that instance
ldbObjects["BestedXP"].OnClick(nil, "LeftButton")
check(cardFrame:IsShown() == true and ns.IsInstanceAutoHidden() == false,
    "Clicking minimap icon inside Raid reopens BestedXP for current raid")
-- Subzone change inside the same Raid keeps override intact
onEvent(eventFrame, "ZONE_CHANGED_NEW_AREA")
check(cardFrame:IsShown() == true, "Subzone change inside same Raid preserves manual show override")

-- Entering a Battleground clears prior raid override and auto-hides again
mockInInstance, mockInstanceType, mockInstanceMapID = true, "pvp", 489
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.IsInstanceAutoHidden() == true and cardFrame:IsShown() == false and ns.Arrow.IsTicking() == false,
    "Entering a Battleground auto-hides BestedXP")

-- Unchecking hideInBgAndRaids while inside BG immediately restores UI
ns.SetHideInBgAndRaids(false)
check(BestedXPDB.hideInBgAndRaids == false and cardFrame:IsShown() == true and ns.IsInstanceAutoHidden() == false,
    "Disabling hideInBgAndRaids inside BG restores BestedXP immediately")
-- Re-enabling hideInBgAndRaids while inside BG immediately hides UI
ns.SetHideInBgAndRaids(true)
check(BestedXPDB.hideInBgAndRaids == true and cardFrame:IsShown() == false and ns.IsInstanceAutoHidden() == true,
    "Re-enabling hideInBgAndRaids inside BG hides BestedXP immediately")

-- Leaving BG back to open world automatically restores BestedXP
mockInInstance, mockInstanceType, mockInstanceMapID = false, "none", 0
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.IsInstanceAutoHidden() == false and cardFrame:IsShown() == true and itemsFrame:IsShown() == true and ns.Arrow.IsTicking() == true,
    "Leaving BG back to open world automatically restores BestedXP")

-- Entering a 5-man dungeon ("party") does NOT auto-hide
mockInInstance, mockInstanceType, mockInstanceMapID = true, "party", 36
onEvent(eventFrame, "PLAYER_ENTERING_WORLD")
flushTimers()
check(ns.IsInstanceAutoHidden() == false and cardFrame:IsShown() == true,
    "Entering a 5-man dungeon keeps BestedXP visible")
mockInInstance, mockInstanceType, mockInstanceMapID = false, "none", 0
BestedXPDB.replaceQuestTracker = false

-- Exercise both icon sets, including the card's runtime direction changes.
do
    local button = ns.W.IconButton(UIParent, "collapse")
    check(button.icon:GetTexture() == "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-up3.png",
        "EllesmereUI keeps its own icons")
    local savedTheme = ns.Theme.ellesmere
    ns.Theme.ellesmere = false
    local skin = ns.Theme.skin
    ns.Theme.skin = nil
    local standalone = ns.W.Button(UIParent, "Action")
    check(standalone.bg[3]._masks and standalone.border[3]._masks and not standalone._skinButton,
        "Standalone controls have rounded fill and outline")
    standalone:SetSelected(true)
    standalone:GetScript("OnEnter")(standalone)
    standalone:GetScript("OnLeave")(standalone)
    check(standalone.label._color[1] == ns.Theme.accent[1] and standalone.border[1]._color[1] == ns.Theme.accent[1],
        "Standalone selected button retains its accent after hover")
    local toggle = ns.W.SettingCheckbox(UIParent, "Toggle")
    toggle:GetScript("OnClick")(toggle)
    check(toggle:GetChecked() and toggle.box.fill:IsShown(), "Standalone checkbox retains click behavior")
    ns.Theme.skin = skin
    local base = "Interface\\AddOns\\BestedXP\\Media\\Icons\\"
    for _, name in ipairs({"collapse", "expand", "prev", "next", "guides", "import", "close"}) do
        button:SetIcon(name)
        check(button.icon:GetTexture() == base .. name .. ".tga", "Standalone texture for " .. name)
        local file = assert(io.open("Media/Icons/" .. name .. ".tga", "rb"))
        check(file:seek("end") == 18 + 32*32*4, "Complete standalone TGA for " .. name)
        file:close()
    end
    check(ns.W.CloseButton(UIParent).icon:GetTexture() == base .. "close.tga", "Standalone window close")
    check(ns.W.CloseOrb(UIParent).glyph:GetTexture() == base .. "close.tga", "Standalone card close")
    ns.Theme.ellesmere = savedTheme
end

-- 15. Standalone Move Mode (all 4 elements, EllesmereUI disabled & enabled) -
check(ns.Mover ~= nil, "Mover module loaded")
check(ns.Mover.IsActive() == false and ns.Mover.GetBar() == nil,
    "Move Mode starts inactive with zero lazily created frames")

-- Simulate EllesmereUI disabled, empty items/arrow/party, and direct dragging locked
local savedEllesmereFlag = ns.Theme.ellesmere
local savedActiveItems = mockRXP.activeItems
local savedArrowElem = rxpArrow.element
ns.Theme.ellesmere = false
mockRXP.activeItems = {}
rxpArrow.element = nil
ns.Items.Refresh()
ns.Arrow.Refresh()
ns.Card.Refresh()
BestedXPDB.locked = true
check(itemsFrame:IsShown() == false and arrowFrame:IsShown() == false and ns.Card.IsSidePanelShown() == false,
    "Empty Quest Items, Arrow, and Party Pop-Out are hidden before Move Mode")

-- Toggle Move Mode on via /bxp move
BestedXPDB.showTargets = true
_G.SlashCmdList["BESTEDXP"]("move")
check(ns.Mover.IsActive() == true, "/bxp move enables standalone Move Mode without EllesmereUI")
local moverBar = ns.Mover.GetBar()
check(moverBar ~= nil and moverBar:IsShown() == true, "Move Mode control bar shown")
check(moverBar:GetScript("OnUpdate") == nil, "Move Mode control bar has zero OnUpdate")
check(cardFrame:IsShown() == true and ns.Card.IsSidePanelShown() == true and itemsFrame:IsShown() == true and arrowFrame:IsShown() == true,
    "Move Mode displays the default elements including previews when empty")
check(ns.Arrow.IsTicking() == false, "Move Mode Arrow preview keeps OnUpdate detached (0 CPU)")

local ovCard = ns.Mover.GetOverlay("BestedXP_Card")
local ovParty = ns.Mover.GetOverlay("BestedXP_PartySide")
local ovItems = ns.Mover.GetOverlay("BestedXP_Items")
local ovArrow = ns.Mover.GetOverlay("BestedXP_Arrow")
check(ovCard and ovCard:IsShown() and ovCard._strata == "HIGH" and ovCard:GetScript("OnUpdate") == nil,
    "Step Card mover overlay shown at HIGH strata with zero OnUpdate")
check(ovParty and ovParty:IsShown() and ovParty._strata == "HIGH",
    "Party Pop-Out mover overlay shown at HIGH strata")
check(ovItems and ovItems:IsShown() and ovItems._strata == "HIGH",
    "Quest Items mover overlay shown at HIGH strata (above SecureActionButton children)")
check(ovArrow and ovArrow:IsShown() and ovArrow._strata == "HIGH",
    "Waypoint Arrow mover overlay shown at HIGH strata")

-- Dragging each element works even while BestedXPDB.locked == true
do
    local overlay = ns.Mover.GetOverlay("BestedXP_Targets")
    local panel = unlockElements.BestedXP_Targets.getFrame()
    check(overlay and overlay:IsShown() and panel:IsShown(), "Move Mode previews enabled Active Targets")
    overlay:GetScript("OnDragStart")(overlay)
    panel:SetPoint("TOP", UIParent, "TOP", 40, -60)
    overlay:GetScript("OnDragStop")(overlay)
    check(BestedXPDB.targetsPos.x == 40 and BestedXPDB.targetsPos.y == -60,
        "Standalone target mover saves position while locked")
end
BestedXPDB.pos = nil
ovCard:GetScript("OnDragStart")(ovCard)
cardFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 120, -220)
ovCard:GetScript("OnDragStop")(ovCard)
check(BestedXPDB.pos ~= nil and BestedXPDB.pos.point == "TOPLEFT",
    "Dragging Step Card overlay saves position even when direct dragging is locked")

BestedXPDB.partySidePos = nil
ovParty:GetScript("OnDragStart")(ovParty)
ns.Card.GetSidePanelFrame():SetPoint("CENTER", UIParent, "CENTER", 140, 80)
ovParty:GetScript("OnDragStop")(ovParty)
check(BestedXPDB.partySidePos ~= nil and BestedXPDB.partySidePos.point == "TOP",
    "Dragging Party Pop-Out overlay saves normalized TOP position")

BestedXPDB.itemsPos = nil
ovItems:GetScript("OnDragStart")(ovItems)
itemsFrame:SetPoint("CENTER", UIParent, "CENTER", 55, -140)
ovItems:GetScript("OnDragStop")(ovItems)
check(BestedXPDB.itemsPos ~= nil and BestedXPDB.itemsPos.point == "CENTER" and BestedXPDB.itemsPos.x == 55 and BestedXPDB.itemsPos.y == -140,
    "Dragging Quest Items overlay saves itemsPos")

BestedXPDB.arrowPos = nil
ovArrow:GetScript("OnDragStart")(ovArrow)
arrowFrame:SetPoint("TOP", UIParent, "TOP", 12, -180)
ovArrow:GetScript("OnDragStop")(ovArrow)
check(BestedXPDB.arrowPos ~= nil and BestedXPDB.arrowPos.point == "TOP" and BestedXPDB.arrowPos.x == 12 and BestedXPDB.arrowPos.y == -180,
    "Dragging Waypoint Arrow overlay saves arrowPos")

-- Right-clicking individual overlays resets/redocks just that element
ovItems:GetScript("OnMouseUp")(ovItems, "RightButton")
check(BestedXPDB.itemsPos == nil and BestedXPDB.arrowPos ~= nil,
    "Right-clicking Quest Items overlay resets only Quest Items")
ovParty:GetScript("OnMouseUp")(ovParty, "RightButton")
check(BestedXPDB.partySidePos == nil and BestedXPDB.pos ~= nil,
    "Right-clicking Party Pop-Out overlay redocks only Party Pop-Out")

-- Reset All button resets remaining positions
moverBar.resetBtn:GetScript("OnClick")(moverBar.resetBtn)
check(BestedXPDB.pos == nil and BestedXPDB.arrowPos == nil and BestedXPDB.itemsPos == nil and BestedXPDB.partySidePos == nil,
    "Move Mode Reset All clears default element positions")
check(BestedXPDB.targetsPos == nil, "Reset All clears the target position")

-- Esc (hiding UISpecialFrames BestedXPMoverBar) exits Move Mode and restores hidden previews
moverBar:Hide()
check(ns.Mover.IsActive() == false, "Hiding BestedXPMoverBar (Esc) exits Move Mode")
check(ovCard:IsShown() == false and ovParty:IsShown() == false and ovItems:IsShown() == false and ovArrow:IsShown() == false,
    "Exiting Move Mode hides default overlays")
check(not ns.Mover.GetOverlay("BestedXP_Targets"):IsShown() and not unlockElements.BestedXP_Targets.getFrame():IsShown(),
    "Exiting Move Mode hides target overlay and preview")
BestedXPDB.showTargets = false
check(itemsFrame:IsShown() == false and arrowFrame:IsShown() == false and ns.Card.IsSidePanelShown() == false,
    "Exiting Move Mode re-hides empty preview elements")
check(BestedXPDB.locked == true, "Exiting Move Mode preserves user's Lock direct dragging preference")

-- Combat lockdown safety: refuse entering in combat & auto-close when entering combat
inCombat = true
_G.SlashCmdList["BESTEDXP"]("move")
check(ns.Mover.IsActive() == false, "Move Mode refuses to activate during combat lockdown")
inCombat = false

_G.SlashCmdList["BESTEDXP"]("unlock")
check(ns.Mover.IsActive() == true and itemsFrame:IsShown() == true, "/bxp unlock alias activates Move Mode")
inCombat = true
onEvent(eventFrame, "PLAYER_REGEN_DISABLED")
check(ns.Mover.IsActive() == false and moverBar:IsShown() == false and ovItems:IsShown() == false,
    "Entering combat automatically closes Move Mode and hides overlays immediately")
inCombat = false
onEvent(eventFrame, "PLAYER_REGEN_ENABLED")
check(itemsFrame:IsShown() == false, "Deferred Items refresh cleans up preview cleanly on PLAYER_REGEN_ENABLED")

-- Shift-click minimap button toggles Move Mode
local prevShift = _G.IsShiftKeyDown
_G.IsShiftKeyDown = function() return true end
ldbObjects["BestedXP"].OnClick(nil, "LeftButton")
check(ns.Mover.IsActive() == true, "Shift-clicking minimap button enables Move Mode")
ldbObjects["BestedXP"].OnClick(nil, "LeftButton")
check(ns.Mover.IsActive() == false, "Shift-clicking minimap button again disables Move Mode")
_G.IsShiftKeyDown = prevShift

-- Coexistence with EllesmereUI Unlock Mode: standalone Move Mode yields cleanly
ns.Theme.ellesmere = savedEllesmereFlag
ns.Mover.SetActive(true, true)
check(ns.Mover.IsActive() == true, "Standalone Move Mode activates cleanly with EllesmereUI present")
for _, fn in pairs(unlockListeners) do fn(true) end
check(ns.Mover.IsActive() == false and ovItems:IsShown() == false,
    "EllesmereUI Unlock Mode automatically closes standalone Move Mode to avoid duplicate overlays")
check(itemsFrame:IsShown() == true and arrowFrame:IsShown() == true and ns.Card.IsSidePanelShown() == true,
    "EllesmereUI Unlock Mode keeps previews active after standalone Move Mode yields")
for _, fn in pairs(unlockListeners) do fn(false) end
check(itemsFrame:IsShown() == false and arrowFrame:IsShown() == false and ns.Card.IsSidePanelShown() == false,
    "Exiting EllesmereUI Unlock Mode re-hides empty previews cleanly")

-- Restore state
BestedXPDB.locked = false
mockRXP.activeItems = savedActiveItems
rxpArrow.element = savedArrowElem
ns.Items.Refresh()
ns.Arrow.Refresh()
ns.Card.Refresh()

print(string.format("smoke tests OK (%d assertions)", passed))
