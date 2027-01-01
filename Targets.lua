local _, ns = ...

-- Read guide data directly so click targeting works with RXP Targeting killed.
local Targets = {}
ns.Targets = Targets
local W, Theme, Killer = ns.W, ns.Theme, ns.Killer
local KEY, HEADER, ROW = "BestedXP_Targets", 24, 22
local TILE, GAP = 36, 4
local columns, watching, top, checkPlates
local frame, pending, pendingPosition
local accent, title, header, divider
local moving, unlocking = false, false
local buttons, seen = {}, {}
local stepButton, lastGuide, lastStep, lastIndex, selectedName
local colors = { mob = Theme.warn, friendly = Theme.done, unitscan = Theme.sticky, rare = Theme.sticky }

local function width()
    return ns.Clamp(tonumber(ns.db.targetsWidth) or ns.DEFAULTS.targetsWidth, 150, ns.CARD_MAX_WIDTH)
end

function Targets.ApplyStyle()
    if not frame then return end
    local a = ns.db.bgAlpha
    local bg = frame.bgFrame
    bg.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], a)
    bg.border:SetColor(Theme.border[1], Theme.border[2], Theme.border[3], a)
    accent:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.9)
    title:SetTextColor(unpack(Theme.accent))
    W.SetFont(title, ns.db.fontSize)
    for i = 1, #buttons do W.SetFont(buttons[i].label, ns.db.fontSize) end
end

local function applyPosition()
    if not frame then return end
    if InCombatLockdown() then
        pendingPosition = true
        return
    end
    pendingPosition = false
    frame:ClearAllPoints()
    local pos = ns.db.targetsPos
    if pos and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -348, -228)
    end
end

local function savePosition(_, point, relPoint, x, y)
    if point and not InCombatLockdown() then
        ns.db.targetsPos = { point = point, relPoint = relPoint or point,
            x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
    end
end

function Targets.ResetPosition()
    ns.db.targetsPos = nil
    applyPosition()
end

local function dragStop()
    local point, _, relPoint, x, y = frame:GetPoint(1)
    savePosition(nil, point, relPoint, x, y)
end

local function enter(btn)
    if not btn.targetName or not GameTooltip or (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then return end
    GameTooltip:SetOwner(btn, "ANCHOR_LEFT")
    GameTooltip:SetText(btn.targetName, 1, 1, 1)
    GameTooltip:AddLine("Click to target and mark", unpack(Theme.accent))
    if btn.kind == "rare" then GameTooltip:AddLine("Zone rare • Presence unknown") end
    GameTooltip:Show()
end

local function leave(btn)
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) and GameTooltip:GetOwner() == btn then
        GameTooltip:Hide()
    end
end

local function displayPortrait(btn)
    if btn.columns == 0 then return end
    btn.portrait:SetShown(btn.hasPortrait)
    btn.icon:ClearAllPoints()
    if btn.hasPortrait then
        btn.icon:SetSize(12, 12)
        btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        btn.icon:SetSize(20, 20)
        btn.icon:SetPoint("CENTER", 0, 0)
    end
end

-- Only read units already exposed by the client. Never change selection.
local function inspectUnit(unit, force, choose)
    if not unit or not UnitName then return end
    local name = UnitName(unit)
    if (issecretvalue and issecretvalue(name)) or not name then return end
    local btn = seen[name]
    if not btn or (UnitIsPlayer and UnitIsPlayer(unit)) then return end
    if choose and not selectedName and btn.primary and not (UnitIsDead and UnitIsDead(unit))
        and not (UnitIsUnit and UnitIsUnit(unit, "pet")) then
        selectedName = name
    end
    if not watching or not SetPortraitTexture or (btn.hasPortrait and not force) then return end
    local ok, result = pcall(SetPortraitTexture, btn.portrait, unit)
    if ok and result ~= false then
        btn.portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        btn.hasPortrait = true
        displayPortrait(btn)
    end
end

local function watchUnits(on)
    if watching == on then return end
    watching = on
    local update = on and frame.RegisterEvent or frame.UnregisterEvent
    update(frame, "PLAYER_TARGET_CHANGED")
    update(frame, "UPDATE_MOUSEOVER_UNIT")
    update(frame, "NAME_PLATE_UNIT_ADDED")
    update(frame, "UNIT_PORTRAIT_UPDATE")
    update(frame, "GOSSIP_SHOW")
    update(frame, "QUEST_DETAIL")
end

local function layout(btn, index)
    if btn.columns == columns and btn.index == index and btn.top == top then return end
    btn.columns, btn.index, btn.top = columns, index, top
    btn:ClearAllPoints()
    btn.icon:ClearAllPoints()
    if columns > 0 then
        local col, row = (index - 1) % columns, math.floor((index - 1) / columns)
        btn:SetSize(TILE, TILE)
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", GAP + col * (TILE + GAP), -top - GAP - row * (TILE + GAP))
        btn.label:Hide()
        displayPortrait(btn)
        btn.tile:Show()
        btn.fill:Show()
    else
        btn:SetHeight(ROW)
        local y = -HEADER - GAP - (index - 1) * ROW
        btn:SetPoint("TOPLEFT", frame, "TOPLEFT", GAP, y)
        btn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -GAP, y)
        btn.icon:SetSize(15, 15)
        btn.icon:SetPoint("LEFT", 3, 0)
        btn.label:Show()
        btn.portrait:Hide()
        btn.tile:Hide()
        btn.fill:Hide()
    end
end

local function acquire(index)
    if buttons[index] then return buttons[index] end
    local btn = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
    btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    btn.tile = btn:CreateTexture(nil, "BACKGROUND")
    btn.tile:SetAllPoints()
    btn.fill = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    btn.fill:SetPoint("TOPLEFT", 1, -1)
    btn.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.fill:SetColorTexture(unpack(Theme.bg))
    btn.portrait = btn:CreateTexture(nil, "ARTWORK")
    btn.portrait:SetPoint("TOPLEFT", 2, -2)
    btn.portrait:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.hasPortrait = false
    if btn.CreateMaskTexture and btn.portrait.AddMaskTexture then
        for _, tex in ipairs({ btn.tile, btn.fill, btn.portrait }) do
            local mask = btn:CreateMaskTexture()
            mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(tex)
            tex:AddMaskTexture(mask)
        end
    end
    local hover = btn:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(Theme.hoverWash))
    btn.icon = btn:CreateTexture(nil, "OVERLAY")
    btn.icon:SetSize(15, 15)
    btn.label = W.Text(btn, ns.db.fontSize)
    btn.label:SetPoint("LEFT", 24, 0)
    btn.label:SetPoint("RIGHT", -3, 0)
    btn:SetScript("OnEnter", enter)
    btn:SetScript("OnLeave", leave)
    buttons[index] = btn
    return btn
end

local function render(btn, index, name, kind, marker)
    if not btn:IsShown() and not btn.hasPortrait then checkPlates = true end
    layout(btn, index)
    if name then seen[name] = btn end
    if btn.targetName ~= name or btn.kind ~= kind then
        btn.hasPortrait = false
        btn.portrait:SetTexture(nil)
        displayPortrait(btn)
        checkPlates = true
        local c = colors[kind]
        btn.tile:SetColorTexture(c[1], c[2], c[3], 0.8)
    end
    if btn.targetName ~= name or btn.marker ~= marker or btn.kind ~= kind then
        btn.targetName, btn.marker, btn.kind = name, marker, kind
        btn.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. marker)
        btn.label:SetText(name or "Target preview")
        btn.label:SetTextColor(unpack(colors[kind]))
        -- Forever uses ! to keep an existing enemy marker on repeated clicks.
        local prefix = kind == "friendly" and "" or "!"
        btn:SetAttribute("type1", name and "macro" or nil)
        btn:SetAttribute("macrotext1", name and ("/cleartarget\n/targetexact " .. name .. "\n/tm " .. prefix .. marker) or nil)
    end
    btn:Show()
end

local count, mobs, friends
local entries = {}
local function addList(rxp, list, kind, primary)
    if type(list) ~= "table" then return end
    for i = 1, #list do
        local name = list[i]
        if type(name) == "string" then
            name = name:gsub("^%*", ""):gsub("::%d+$", "")
            if rxp.GetCreatureName then name = rxp.GetCreatureName(name) or name end
            -- Guide strings become macro arguments. Reject control characters,
            -- macro conditionals, extra clauses and unresolved numeric NPC IDs.
            if seen[name] then
                if primary then seen[name].primary = true end
            elseif name ~= "" and not name:find("[%c%[%];|]") and not tonumber(name) then
                local marker = 5
                if kind == "mob" then
                    marker = 8 - mobs % 3
                    mobs = mobs + 1
                elseif kind == "friendly" then
                    marker = 1 + friends % 4
                    friends = friends + 1
                end
                count = count + 1
                local entry = entries[count] or {}
                entries[count] = entry
                entry.name, entry.kind, entry.marker = name, kind, marker
                entry.primary = primary
                seen[name] = entry
            end
        end
    end
end

-- Forever requires a hardware action. Prepare one exact-name macro, never
-- invoke TargetUnit or synthesize a click from a step notification.
local function bindTarget(btn)
    local macro = btn and btn:GetAttribute("macrotext1")
    if stepButton:GetAttribute("macrotext1") ~= macro then
        stepButton:SetAttribute("macrotext1", macro)
        stepButton:SetAttribute("type1", macro and "macro" or nil)
    end
end

function Targets.Refresh()
    if not frame then return end
    if not ns.db.showTargets and not frame:IsShown() then return end
    if InCombatLockdown() then
        pending = true
        return
    end
    pending = false
    local preview = moving or unlocking
    if not ns.db.showTargets or (not preview and not ns.IsEffectivelyEnabled()) then
        bindTarget(nil)
        selectedName = nil
        watchUnits(false)
        frame:Hide()
        return
    end
    for name in pairs(seen) do seen[name] = nil end
    count, mobs, friends = 0, 0, 0
    columns = ns.db.targetIcons and math.floor((width() - GAP) / (TILE + GAP)) or 0
    top = columns > 0 and not preview and 2 or HEADER
    checkPlates = not watching
    local state = Killer.GetState()
    local rxp = state and state.rxp
    local steps = state and state.activeSteps
    local index, _, stepId = ns.PartyPrimaryStep(steps)
    index = index or (state and state.currentStep)
    local guide = state and state.guide
    local changed = guide ~= lastGuide or index ~= lastIndex or stepId ~= lastStep
    lastGuide, lastIndex, lastStep = guide, index, stepId
    if steps and rxp.currentGuide and not rxp.currentGuide.empty then
        for i = 1, #steps do
            local elements = steps[i].elements
            local primary = tonumber(steps[i].index) == index or (#steps == 1 and not steps[i].index)
            for j = 1, elements and #elements or 0 do
                local el = elements[j]
                addList(rxp, el.unitscan, "unitscan", primary)
                addList(rxp, el.mobs, "mob", primary)
                addList(rxp, el.targets, "friendly", primary)
            end
        end
    end
    if ns.db.showZoneRares and rxp and rxp.rares then
        local subzone = GetSubZoneText and GetSubZoneText()
        local zone = GetRealZoneText and GetRealZoneText()
        addList(rxp, rxp.rares[subzone] or rxp.rares[zone], "rare")
    end
    -- Reserve matching buttons before recycling any slots, so a reordered
    -- list keeps its portraits even after those units leave view.
    for i = 1, #buttons do
        local btn = buttons[i]
        local entry = seen[btn.targetName]
        btn.reserved = entry ~= nil
        if entry then entry.button = btn end
    end
    local realCount = count
    if count == 0 and preview then
        count = 1
        entries[1] = { kind = "mob", marker = 8 }
    end
    local free = 1
    local first
    for i = 1, count do
        local entry = entries[i]
        local btn = entry.button
        if not btn then
            while buttons[free] and buttons[free].reserved do free = free + 1 end
            btn = acquire(free)
            btn.reserved = true
            free = free + 1
        end
        entry.button = nil
        btn.primary = entry.primary
        if btn.primary and not first then first = entry.name end
        render(btn, i, entry.name, entry.kind, entry.marker)
    end
    for i = 1, #buttons do
        if not buttons[i].reserved then buttons[i]:Hide() end
    end
    watchUnits(realCount > 0 and columns > 0)
    if changed or not (seen[selectedName] and seen[selectedName].primary) then selectedName = nil end
    local choose = first ~= nil and not selectedName
    if watching or choose then
        inspectUnit("target", changed, choose)
        inspectUnit("mouseover", changed, choose)
        inspectUnit("npc", changed, choose)
        if (choose or (watching and checkPlates)) and C_NamePlate and C_NamePlate.GetNamePlates then
            local plates = C_NamePlate.GetNamePlates()
            for i = 1, plates and #plates or 0 do
                inspectUnit(plates[i].namePlateUnitToken, changed, choose)
            end
        end
    end
    selectedName = selectedName or first
    bindTarget(not preview and seen[selectedName] or nil)
    local compact = top ~= HEADER and count > 0
    header:SetShown(not compact)
    title:SetShown(not compact)
    divider:SetShown(not compact)
    frame:SetWidth(compact and math.min(count, columns) * (TILE + GAP) + GAP or width())
    if count == 0 then
        frame:Hide()
    else
        local height = columns > 0 and math.ceil(count / columns) * (TILE + GAP) - GAP or count * ROW
        frame:SetHeight(top + 2 * GAP + height)
        frame:Show()
    end
end

function Targets.OnCombatEnd()
    if pendingPosition then applyPosition() end
    if pending then Targets.Refresh() end
end

local function registerMovers()
    ns.Mover.Register({
        key = KEY, label = "Active Targets",
        getFrame = function() return ns.db.showTargets and frame or nil end,
        setUnlock = function(on)
            moving = on
            Targets.Refresh()
        end,
        onDragStop = dragStop, onReset = Targets.ResetPosition,
    })
    local eui = _G.EllesmereUI
    if not (Theme.ellesmere and eui and eui.RegisterUnlockElements) then return end
    local spec = {
        key = KEY, label = ns.TITLE .. " Active Targets", group = ns.TITLE, order = 913,
        noSpecLayout = true,
        isHidden = function() return not ns.db.showTargets end,
        getFrame = function() return frame end,
        getSize = function() return width(), frame:GetHeight() end,
        setWidth = function(_, value)
            if not tonumber(value) then return end
            ns.db.targetsWidth = ns.Clamp(math.floor(value + 0.5), 150, ns.CARD_MAX_WIDTH)
            Targets.Refresh()
        end,
        savePos = savePosition, loadPos = function() return ns.db.targetsPos end,
        clearPos = Targets.ResetPosition, applyPos = applyPosition,
    }
    spec.savePosition, spec.loadPosition = spec.savePos, spec.loadPos
    spec.clearPosition, spec.applyPosition = spec.clearPos, spec.applyPos
    local elem = eui.MakeUnlockElement and eui.MakeUnlockElement(spec) or spec
    pcall(eui.RegisterUnlockElements, eui, { elem }, ns.TITLE)
    if eui.RegisterUnlockModeListener then
        pcall(eui.RegisterUnlockModeListener, eui, KEY, function(on)
            unlocking = on
            if on then ns.Mover.OnEllesmereUnlock(true) end
            Targets.Refresh()
        end)
    end
end

function Targets.Init()
    if frame then return end
    stepButton = CreateFrame("Button", "BestedXPStepTarget", UIParent, "SecureActionButtonTemplate")
    stepButton:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    frame = W.Panel(UIParent, Theme.bg, Theme.border)
    frame:SetFrameStrata(W.HUD_STRATA)
    frame:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_TARGET_CHANGED" then
            inspectUnit("target")
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            inspectUnit("mouseover")
        elseif event == "GOSSIP_SHOW" or event == "QUEST_DETAIL" then
            inspectUnit("npc")
        else
            inspectUnit(unit, event == "UNIT_PORTRAIT_UPDATE")
        end
    end)
    frame:SetSize(width(), HEADER + 8 + ROW)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        if not ns.db.locked and not InCombatLockdown() then frame:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function()
        if InCombatLockdown() then return end
        frame:StopMovingOrSizing()
        dragStop()
    end)
    header = frame:CreateTexture(nil, "ARTWORK")
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER)
    header:SetColorTexture(0.035, 0.035, 0.035, 0.97)
    accent = frame:CreateTexture(nil, "OVERLAY")
    accent:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    accent:SetHeight(2)
    divider = W.Line(frame, Theme.hairline)
    divider:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    divider:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    title = W.Text(frame, ns.db.fontSize, Theme.accent)
    title:SetPoint("LEFT", header, "LEFT", 8, -1)
    title:SetText("Active Targets")
    Targets.ApplyStyle()
    Theme.OnChange(Targets.ApplyStyle)
    frame:Hide()
    applyPosition()
    registerMovers()
    Killer.On("steps", Targets.Refresh)
    Targets.Refresh()
end
