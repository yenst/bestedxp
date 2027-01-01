local _, ns = ...

-- Ultra-lightweight Active Quest Item / Spell / Macro Bar.
-- Uses SecureActionButtonTemplate, respects combat lockdown (defers updates
-- to PLAYER_REGEN_ENABLED), updates cooldowns purely on WoW cooldown events
-- (zero OnUpdate!), and integrates cleanly with EllesmereUI Unlock Mode.

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local Items = {}
ns.Items = Items

local ITEM_GAP = 4
local BAR_PAD = 4
local PREVIEW_ICON = 134400 -- Question mark icon for Unlock Mode preview

local GetContainerNumSlots = C_Container and C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local GetContainerItemID = C_Container and C_Container.GetContainerItemID or _G.GetContainerItemID
local GetContainerItemCooldown = C_Container and C_Container.GetContainerItemCooldown or _G.GetContainerItemCooldown
local GetContainerItemInfo = C_Container and C_Container.GetContainerItemInfo or _G.GetContainerItemInfo
local GetItemInfo = C_Item and C_Item.GetItemInfo or _G.GetItemInfo
local GetItemIconByID = C_Item and C_Item.GetItemIconByID or _G.GetItemIcon
local GetItemCount = C_Item and C_Item.GetItemCount or _G.GetItemCount

local frame
local buttons = {}
local activeList = {}
local pendingCombatRefresh = false
local euiUnlockActive = false
local moveUnlockActive = false
local unlockActive = false
local pendingIconIDs = {}
local hasPendingIcons = false

local seenItems = {}
local seenSpells = {}
local seenMacros = {}
local EMPTY_LIST = {}

local function wipeTable(t)
    for k in pairs(t) do
        t[k] = nil
    end
end

function Items.HasTrackedItems()
    local rxp = Killer.GetRXP()
    if not rxp then
        return false
    end
    return (type(rxp.activeItems) == "table" and next(rxp.activeItems) ~= nil)
        or (type(rxp.activeSpells) == "table" and next(rxp.activeSpells) ~= nil)
        or (type(rxp.activeMacros) == "table" and next(rxp.activeMacros) ~= nil)
end

function Items.OnItemInfoReceived(itemID)
    if not (hasPendingIcons and itemID and pendingIconIDs[itemID]) then
        return
    end
    pendingIconIDs[itemID] = nil
    hasPendingIcons = next(pendingIconIDs) ~= nil
    Killer.RequestRefresh(false, true, false, false)
end

local function resolveItemIcon(id, bag, slot, invSlot)
    local tex
    if bag and slot and GetContainerItemInfo then
        local info = GetContainerItemInfo(bag, slot)
        if type(info) == "table" and info.iconFileID then
            tex = info.iconFileID
        elseif type(info) == "number" or type(info) == "string" then
            tex = info
        end
    end
    if not tex and invSlot and GetInventoryItemTexture then
        tex = GetInventoryItemTexture("player", invSlot)
    end
    if not tex and GetItemIconByID then
        tex = GetItemIconByID(id)
    end
    local name
    if GetItemInfo then
        local n, _, _, _, _, _, _, _, _, infoTex = GetItemInfo(id)
        name = n
        if not tex then
            tex = infoTex
        end
    end
    if not tex or tex == PREVIEW_ICON then
        pendingIconIDs[id] = true
        hasPendingIcons = true
    end
    return name, tex or PREVIEW_ICON
end

local function buttonSize()
    return ns.Clamp((ns.db and ns.db.itemSize) or ns.ITEM_DEFAULT_SIZE, ns.ITEM_MIN_SIZE, ns.ITEM_MAX_SIZE)
end

local function savePosition(point, relPoint, x, y)
    if not ns.db then
        return
    end
    ns.db.itemsPos = { point = point, relPoint = relPoint, x = x, y = y }
end

local function applyPosition()
    if not frame then
        return
    end
    frame:ClearAllPoints()
    local pos = ns.db and ns.db.itemsPos
    if pos and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -348, -160)
    end
end

local function resolveSpellInfo(rxp, spellId)
    if rxp and type(rxp.GetSpellInfo) == "function" then
        local name, _, icon = rxp.GetSpellInfo(spellId)
        return name, icon
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellId)
        if info then
            return info.name, info.iconID
        end
    elseif _G.GetSpellInfo then
        local name, _, icon = _G.GetSpellInfo(spellId)
        return name, icon
    end
    return nil, nil
end

-- Collects active spells, macros, equipped items, bag items, and toys from RXP.
-- Fast-paths with zero allocations when the current step has no active items.
function Items.Collect(rxp)
    rxp = rxp or Killer.GetRXP()
    if not rxp then
        return EMPTY_LIST
    end
    local hasSpells = type(rxp.activeSpells) == "table" and next(rxp.activeSpells) ~= nil
    local hasMacros = type(rxp.activeMacros) == "table" and next(rxp.activeMacros) ~= nil
    local hasItems = type(rxp.activeItems) == "table" and next(rxp.activeItems) ~= nil
    if not (hasSpells or hasMacros or hasItems) then
        return EMPTY_LIST
    end

    local list = {}
    wipeTable(seenItems)
    wipeTable(seenSpells)
    wipeTable(seenMacros)
    wipeTable(pendingIconIDs)
    hasPendingIcons = false

    if hasSpells then
        for spellId, arg in pairs(rxp.activeSpells) do
            local known = (type(rxp.IsPlayerSpell) == "function" and rxp.IsPlayerSpell(spellId)) or arg == "p"
            if known and not seenSpells[spellId] then
                seenSpells[spellId] = true
                local name, icon = resolveSpellInfo(rxp, spellId)
                list[#list + 1] = {
                    kind = "spell",
                    id = spellId,
                    name = name or tostring(spellId),
                    texture = icon or PREVIEW_ICON,
                }
            end
        end
    end

    if hasMacros then
        for id, arg in pairs(rxp.activeMacros) do
            if type(id) == "string" and not seenMacros[id] then
                seenMacros[id] = true
                local icon, name = id:match("(%d+):(.*)")
                local tex = tonumber(icon)
                if not tex or tex == 0 then
                    tex = PREVIEW_ICON
                end
                if name then
                    list[#list + 1] = {
                        kind = "macro",
                        id = id,
                        name = name,
                        macrotext = arg,
                        texture = tex,
                    }
                end
            end
        end
    end

    local activeItems = rxp.activeItems
    if hasItems then
        -- Equipped items
        local lastSlot = _G.INVSLOT_LAST_EQUIPPED or 19
        if GetInventoryItemID then
            for slot = 1, lastSlot do
                local id = GetInventoryItemID("player", slot)
                if id and activeItems[id] and not seenItems[id] then
                    seenItems[id] = true
                    local name, tex = resolveItemIcon(id, nil, nil, slot)
                    list[#list + 1] = {
                        kind = "item",
                        id = id,
                        invSlot = slot,
                        name = name,
                        texture = tex,
                    }
                end
            end
        end

        -- Bag items
        if GetContainerNumSlots and GetContainerItemID then
            local startBag = _G.KEYRING_CONTAINER or _G.BACKPACK_CONTAINER or 0
            local endBag = _G.NUM_BAG_FRAMES or 4
            for bag = startBag, endBag do
                local slots = GetContainerNumSlots(bag) or 0
                for slot = 1, slots do
                    local id = GetContainerItemID(bag, slot)
                    if id and activeItems[id] and not seenItems[id] then
                        seenItems[id] = true
                        local name, tex = resolveItemIcon(id, bag, slot, nil)
                        list[#list + 1] = {
                            kind = "item",
                            id = id,
                            bag = bag,
                            slot = slot,
                            name = name,
                            texture = tex,
                        }
                    end
                end
            end
        end

        -- Toys / persistent items
        for id, arg in pairs(activeItems) do
            if not seenItems[id] then
                local hasToy = C_ToyBox and PlayerHasToy and PlayerHasToy(id)
                if arg == "p" or hasToy then
                    seenItems[id] = true
                    local name, tex
                    if hasToy and C_ToyBox.GetToyInfo then
                        _, name, tex = C_ToyBox.GetToyInfo(id)
                    end
                    if not tex then
                        local rName, rTex = resolveItemIcon(id, nil, nil, nil)
                        name = name or rName
                        tex = rTex
                    end
                    list[#list + 1] = {
                        kind = "item",
                        id = id,
                        toy = hasToy == true,
                        name = name,
                        texture = tex,
                    }
                end
            end
        end
    end

    return list
end

-- Tooltip handlers ----------------------------------------------------------

local function onButtonEnter(self)
    self.border:SetColor(Theme.accent)
    if not (GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden())) then
        return
    end
    local entry = self.entry
    if not entry then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if entry.kind == "spell" and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(entry.id)
    elseif entry.kind == "macro" then
        GameTooltip:SetText(entry.name or "Macro", 1, 1, 1)
    elseif entry.bag and entry.slot and GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(entry.bag, entry.slot)
    elseif entry.invSlot and GameTooltip.SetInventoryItem then
        GameTooltip:SetInventoryItem("player", entry.invSlot)
    elseif entry.id and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(entry.id)
    end
    GameTooltip:Show()
end

local function onButtonLeave(self)
    self.border:SetColor(Theme.border)
    if GameTooltip and not (GameTooltip.IsForbidden and GameTooltip:IsForbidden()) then
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end
end

local function acquireButton(idx)
    local btn = buttons[idx]
    if btn then
        return btn
    end
    btn = CreateFrame("Button", "BestedXPItemButton" .. idx, frame, "SecureActionButtonTemplate")
    if btn.RegisterForClicks then
        btn:RegisterForClicks("AnyUp", "AnyDown")
    end
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(unpack(Theme.input))
    btn.border = W.Border(btn, Theme.border, "BORDER", 1)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 1, -1)
    btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    W.CropIcon(btn.icon)

    btn.count = W.Text(btn, 10, Theme.text, "RIGHT")
    btn.count:SetPoint("BOTTOMRIGHT", -2, 2)

    local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", 1, -1)
    cd:SetPoint("BOTTOMRIGHT", -1, 1)
    cd:Hide()
    btn.cooldown = cd

    btn:SetScript("OnEnter", onButtonEnter)
    btn:SetScript("OnLeave", onButtonLeave)

    buttons[idx] = btn
    return btn
end

-- Event-driven cooldown sync (zero OnUpdate) --------------------------------

function Items.UpdateCooldowns()
    if not frame or not frame:IsShown() then
        return
    end
    local rxp = Killer.GetRXP()
    for i = 1, #activeList do
        local btn = buttons[i]
        local entry = activeList[i]
        if btn and entry and btn.cooldown then
            local start, duration, enable = 0, 0, 0
            if entry.kind == "spell" and rxp and type(rxp.GetSpellCooldown) == "function" then
                start, duration, enable = rxp.GetSpellCooldown(entry.id)
            elseif entry.kind == "item" then
                if entry.bag and entry.slot and GetContainerItemCooldown then
                    start, duration, enable = GetContainerItemCooldown(entry.bag, entry.slot)
                elseif rxp and type(rxp.GetItemCooldown) == "function" then
                    start, duration, enable = rxp.GetItemCooldown(entry.id)
                end
            end
            if start and duration and duration > 0 and enable ~= 0 then
                if btn.cooldown.SetCooldown then
                    btn.cooldown:SetCooldown(start, duration)
                end
                btn.cooldown:Show()
            else
                btn.cooldown:Hide()
            end
        end
    end
end

-- Render bar (combat-lockdown safe) -----------------------------------------

function Items.Refresh()
    if not frame then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingCombatRefresh = true
        return
    end
    pendingCombatRefresh = false

    local enabled = ns.IsEffectivelyEnabled() and ((not ns.db) or ns.db.showItems ~= false)
    if not enabled and not unlockActive then
        frame:Hide()
        return
    end

    activeList = Items.Collect()
    local count = #activeList
    local sz = buttonSize()

    if count == 0 then
        if unlockActive then
            local btn = acquireButton(1)
            btn.entry = nil
            btn:SetSize(sz, sz)
            btn:ClearAllPoints()
            btn:SetPoint("LEFT", frame, "LEFT", BAR_PAD, 0)
            btn.icon:SetTexture(PREVIEW_ICON)
            btn.count:SetText("")
            btn.cooldown:Hide()
            btn:Show()
            for i = 2, #buttons do
                buttons[i]:Hide()
            end
            frame:SetSize(sz + BAR_PAD * 2, sz + BAR_PAD * 2)
            frame:Show()
        else
            for i = 1, #buttons do
                buttons[i]:Hide()
            end
            frame:Hide()
        end
        return
    end

    for i = 1, count do
        local entry = activeList[i]
        local btn = acquireButton(i)
        btn.entry = entry
        btn:SetSize(sz, sz)
        btn:ClearAllPoints()
        local x = BAR_PAD + (i - 1) * (sz + ITEM_GAP)
        btn:SetPoint("LEFT", frame, "LEFT", x, 0)

        if entry.kind == "macro" then
            btn:SetAttribute("type1", "macro")
            btn:SetAttribute("macrotext", entry.macrotext or "")
        elseif entry.kind == "spell" then
            btn:SetAttribute("type1", "spell")
            btn:SetAttribute("spell", entry.name or "")
        else
            btn:SetAttribute("type1", "item")
            btn:SetAttribute("item", string.format("item:%d", entry.id))
        end

        btn.icon:SetTexture(entry.texture or PREVIEW_ICON)
        local stack = (entry.kind == "item" and GetItemCount and GetItemCount(entry.id)) or 0
        if stack > 1 then
            btn.count:SetFormattedText("%d", stack)
        else
            btn.count:SetText("")
        end
        btn:Show()
    end

    for i = count + 1, #buttons do
        buttons[i]:Hide()
    end

    local totalW = BAR_PAD * 2 + count * sz + (count - 1) * ITEM_GAP
    frame:SetSize(totalW, sz + BAR_PAD * 2)
    frame:Show()
    Items.UpdateCooldowns()
end

function Items.OnCombatEnd()
    if pendingCombatRefresh then
        Items.Refresh()
    end
end

function Items.SetButtonSize(sz)
    if not ns.db then
        return
    end
    ns.db.itemSize = ns.Clamp(math.floor((tonumber(sz) or ns.ITEM_DEFAULT_SIZE) + 0.5), ns.ITEM_MIN_SIZE, ns.ITEM_MAX_SIZE)
    Items.Refresh()
end

function Items.ApplyBackgroundAlpha()
    if not frame or not frame.bgFrame then
        return
    end
    local a = ns.Clamp((ns.db and tonumber(ns.db.bgAlpha)) or 0.96, 0, 1)
    local bgf = frame.bgFrame
    if bgf.bg and bgf.bg.SetColorTexture then
        bgf.bg:SetColorTexture(Theme.bg[1], Theme.bg[2], Theme.bg[3], a)
    elseif bgf.SetAlpha then
        bgf:SetAlpha(a)
    end
    if bgf.border and bgf.border.SetColor then
        bgf.border:SetColor(Theme.border[1], Theme.border[2], Theme.border[3], a > 0.02 and a or 0)
    end
end

function Items.ResetPosition()
    if ns.db then
        ns.db.itemsPos = nil
    end
    applyPosition()
end

function Items.GetFrame()
    return frame
end

-- EllesmereUI Unlock Mode & Standalone Mover --------------------------------

local function syncUnlockState()
    local nextActive = euiUnlockActive or moveUnlockActive
    if nextActive == unlockActive then
        return
    end
    unlockActive = nextActive
    Items.Refresh()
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
        key = "BestedXP_Items",
        label = "Quest Items",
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
            Items.ResetPosition()
        end,
    })
end

local function registerWithEllesmere()
    local eui = _G.EllesmereUI
    if not (Theme.ellesmere and type(eui) == "table" and type(eui.RegisterUnlockElements) == "function") then
        return
    end
    local spec = {
        key = "BestedXP_Items",
        label = ns.TITLE .. " Quest Items",
        group = ns.TITLE,
        order = 911,
        noSpecLayout = true,
        getFrame = function() return frame end,
        getSize = function()
            local sz = buttonSize()
            local count = math.max(1, #activeList)
            return BAR_PAD * 2 + count * sz + (count - 1) * ITEM_GAP, sz + BAR_PAD * 2
        end,
        savePos = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPos = function() return ns.db and ns.db.itemsPos end,
        clearPos = function()
            if ns.db then ns.db.itemsPos = nil end
            applyPosition()
        end,
        applyPos = applyPosition,
        savePosition = function(_, point, relPoint, x, y)
            if not point then return end
            savePosition(point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5))
        end,
        loadPosition = function() return ns.db and ns.db.itemsPos end,
        clearPosition = function()
            if ns.db then ns.db.itemsPos = nil end
            applyPosition()
        end,
        applyPosition = applyPosition,
    }
    local elem = type(eui.MakeUnlockElement) == "function" and eui.MakeUnlockElement(spec) or spec
    pcall(eui.RegisterUnlockElements, eui, { elem }, ns.TITLE)
    if type(eui.RegisterUnlockModeListener) == "function" then
        pcall(eui.RegisterUnlockModeListener, eui, "BestedXP_Items", onUnlockModeChanged)
    end
end

-- Init ----------------------------------------------------------------------

function Items.Init()
    if frame then
        return frame
    end

    local sz = buttonSize()
    frame = W.Panel(UIParent, Theme.bg, Theme.border)
    frame:SetFrameStrata(W.HUD_STRATA)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetSize(sz + BAR_PAD * 2, sz + BAR_PAD * 2)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function()
        if (ns.db and ns.db.locked) or (InCombatLockdown and InCombatLockdown()) then return end
        frame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function()
        if InCombatLockdown and InCombatLockdown() then return end
        frame:StopMovingOrSizing()
        local point, _, relPoint, x, y = frame:GetPoint(1)
        if point then
            savePosition(point, relPoint or point, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5))
        end
    end)
    frame:Hide()

    Killer.On("items", Items.Refresh)
    Killer.On("steps", Items.Refresh)

    -- Pre-create BestedXPItemButton1 out of combat so the keybind
    -- `CLICK BestedXPItemButton1:LeftButton` always resolves cleanly.
    local firstBtn = acquireButton(1)
    firstBtn:Hide()

    applyPosition()
    Items.ApplyBackgroundAlpha()
    Theme.OnChange(Items.ApplyBackgroundAlpha)
    registerWithEllesmere()
    registerWithMover()
    Items.Refresh()
    return frame
end
