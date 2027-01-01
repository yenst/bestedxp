local _, ns = ...

-- Tabbed Settings UI shared across both the native Blizzard Options panel
-- (Options -> AddOns -> BestedXP) and the standalone /bxp settings window.
-- Organized into 4 clean sections: General, Widgets, Party, Performance.

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local SettingsUI = {}
ns.Settings = SettingsUI

local PAD = 16
local TAB_BAR_H = 26
local win
local categoryID = nil
local syncers = {}

local TABS = {
    { id = "general", label = "General" },
    { id = "widgets", label = "Widgets" },
    { id = "party", label = "Party" },
    { id = "performance", label = "Performance" },
}

local KILL_OPTIONS = {
    { key = "targeting", label = "Kill Targeting (proximity ticker + unitscan)" },
    { key = "inventory", label = "Kill InventoryManager (bag/loot/junk hooks)" },
    { key = "itemUpgrades", label = "Kill ItemUpgrades & AH Scanner" },
    { key = "levelingTracker", label = "Kill LevelingTracker (splits/inspect)" },
    { key = "communications", label = "Kill Communications (disables party step sync)" },
    { key = "talents", label = "Kill Talents overlay" },
    { key = "tips", label = "Kill Tips (movement/actionbar hooks)" },
    { key = "vendorTreasures", label = "Kill VendorTreasures scanner" },
}

local function addSync(fn)
    syncers[#syncers + 1] = fn
end

function SettingsUI.Refresh()
    if not ns.db then
        return
    end
    for i = 1, #syncers do
        pcall(syncers[i])
    end
    if ns.Mover and ns.Mover.IsActive() then
        ns.Mover.RefreshOverlays()
    end
end

local function addSlider(parent, x, y, width, label, minVal, maxVal, step, fmtFn, getVal, onChange)
    local s = W.Slider(parent, label, minVal, maxVal, step, fmtFn, function(v)
        onChange(v)
        SettingsUI.Refresh()
    end)
    s:SetWidth(width)
    s:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    addSync(function()
        s:SetValue(getVal())
    end)
    if ns.db then
        s:SetValue(getVal())
    end
    return s
end

local function addToggle(parent, x, y, width, label, getVal, onChange)
    local cb = W.SettingCheckbox(parent, label, function(v)
        onChange(v)
        SettingsUI.Refresh()
    end)
    cb:SetWidth(width)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    addSync(function()
        cb:SetChecked(getVal())
    end)
    if ns.db then
        cb:SetChecked(getVal())
    end
    return cb
end

local function addSectionHeader(parent, x, y, text)
    local hdr = W.Text(parent, 11, Theme.accent)
    hdr:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    hdr:SetText(text)
    addSync(function()
        hdr:SetTextColor(unpack(Theme.accent))
    end)
    return hdr
end

local function addSegmentedRow(parent, x, y, label, options, getSelected, onSelect)
    if label then
        local lbl = W.Text(parent, 11, Theme.text)
        lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
        lbl:SetText(label)
        x = x + 104
    end

    local prevBtn = nil
    for i = 1, #options do
        local opt = options[i]
        local btn = W.Button(parent, opt.label, opt.width or 82, 20, function()
            onSelect(opt.value)
            SettingsUI.Refresh()
        end)
        if prevBtn then
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        else
            btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        end
        addSync(function()
            btn:SetSelected(getSelected() == opt.value, Theme.muted)
        end)
        prevBtn = btn
    end
end

-- Tab page builders ---------------------------------------------------------

local function buildGeneralTab(page, colW)
    local leftX = 0
    local rightX = colW + 24
    local y = 0

    addSectionHeader(page, leftX, y, "Layout & Sizing")
    y = y - 18

    addSlider(page, leftX, y, colW, "Card Width", ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH, 10,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.width end,
        function(v) ns.Card.SetWidth(v) end)
    y = y - 38

    addSlider(page, leftX, y, colW, "Card Max Height", ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT, 10,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.maxHeight end,
        function(v) ns.Card.SetMaxHeight(v) end)
    y = y - 38

    addSlider(page, leftX, y, colW, "Font Size", ns.FONT_MIN_SIZE, ns.FONT_MAX_SIZE, 1,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.fontSize end,
        function(v) ns.Card.SetFontSize(v) end)
    y = y - 38

    addSlider(page, leftX, y, colW, "Background Opacity", 0, 100, 5,
        function(v) return tostring(v) .. "%" end,
        function() return math.floor(((ns.db.bgAlpha ~= nil and ns.db.bgAlpha or 0.96) * 100) + 0.5) end,
        function(v) ns.Card.SetBackgroundAlpha(v / 100) end)
    y = y - 38

    addSlider(page, leftX, y, colW, "Upcoming Steps Preview", 0, 20, 1,
        function(v) return tostring(v) end,
        function() return ns.db.upcomingCount end,
        function(v)
            ns.db.upcomingCount = v
            ns.Card.Refresh()
        end)
    y = y - 38

    local ry = 0
    addSectionHeader(page, rightX, ry, "Display & Feel")
    ry = ry - 18

    local toggles = {
        { "Show upcoming steps preview",
            function() return ns.db.showUpcoming ~= false end,
            function(v) ns.db.showUpcoming = v; ns.Card.Refresh() end },
        { "Auto-fill upcoming steps to card height",
            function() return ns.db.autoFillUpcoming ~= false end,
            function(v) ns.db.autoFillUpcoming = v; ns.Card.Refresh() end },
        { "Expand steps upwards from header",
            function() return ns.db.expandUpwards == true end,
            function(v) ns.Card.SetExpandUpwards(v) end },
        { "Show 2px header progress bar",
            function() return ns.db.progressBar ~= false end,
            function(v) ns.db.progressBar = v; ns.Card.Refresh() end },
        { "Play subtle sound on step advance",
            function() return ns.db.stepSound == true end,
            function(v) ns.db.stepSound = v end },
        { "Hide quest tracker while a guide is active",
            function() return ns.db.replaceQuestTracker == true end,
            function(v) ns.db.replaceQuestTracker = v; ns.Card.SyncQuestTracker() end },
        { "Hide step card in combat",
            function() return ns.db.hideInCombat == true end,
            function(v) ns.db.hideInCombat = v end },
        { "Hide in battlegrounds and raids",
            function() return ns.db.hideInBgAndRaids ~= false end,
            function(v)
                if ns.SetHideInBgAndRaids then
                    ns.SetHideInBgAndRaids(v)
                else
                    ns.db.hideInBgAndRaids = v
                end
            end },
        { "Show minimap icon",
            function() return not (ns.db.minimap and ns.db.minimap.hide == true) end,
            function(v)
                if ns.SetMinimapButton then
                    ns.SetMinimapButton(v)
                end
            end },
        { "Lock direct dragging",
            function() return ns.db.locked == true end,
            function(v) ns.db.locked = v end },
    }
    for i = 1, #toggles do
        local spec = toggles[i]
        addToggle(page, rightX, ry, colW, spec[1], spec[2], spec[3])
        ry = ry - 23
    end

    ry = ry - 8
    local guideBtn = W.Button(page, "Select Guide", 118, 22, function()
        ns.Card.ToggleGuidePicker()
    end)
    guideBtn:SetPoint("TOPLEFT", page, "TOPLEFT", rightX, ry)

    local importBtn = W.Button(page, "Import Guides", 118, 22, function()
        if ns.Importer then
            ns.Importer.Open()
        end
    end)
    importBtn:SetPoint("LEFT", guideBtn, "RIGHT", 8, 0)
    ry = ry - 28

    return math.max(-y, -ry)
end

local function buildWidgetsTab(page, colW)
    local leftX = 0
    local rightX = colW + 24
    local y = 0

    addSectionHeader(page, leftX, y, "Quest Items Bar")
    y = y - 20

    addToggle(page, leftX, y, colW, "Show quest items bar",
        function() return ns.db.showItems ~= false end,
        function(v) ns.db.showItems = v; ns.Items.Refresh() end)
    y = y - 28

    addSlider(page, leftX, y, colW, "Quest Item Size", ns.ITEM_MIN_SIZE, ns.ITEM_MAX_SIZE, 2,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.itemSize end,
        function(v) ns.Items.SetButtonSize(v) end)
    y = y - 46

    addSectionHeader(page, leftX, y, "Active Targets")
    y = y - 20
    addToggle(page, leftX, y, colW, "Use BestedXP Active Targets",
        function() return ns.db.showTargets == true end,
        function(v)
            ns.db.showTargets = v
            Killer.SyncTargetWindow()
            ns.Targets.Refresh()
        end)
    y = y - 24
    addToggle(page, leftX, y, colW, "Compact portrait buttons",
        function() return ns.db.targetIcons == true end,
        function(v) ns.db.targetIcons = v; ns.Targets.Refresh() end)
    y = y - 24
    addToggle(page, leftX, y, colW, "Include zone rares",
        function() return ns.db.showZoneRares == true end,
        function(v) ns.db.showZoneRares = v; ns.Targets.Refresh() end)
    y = y - 26

    local note = W.Text(page, 10, Theme.muted)
    note:SetWordWrap(true)
    note:SetWidth(colW)
    note:SetPoint("TOPLEFT", page, "TOPLEFT", leftX, y)
    note:SetText("Replaces the RXP window. Hover for names, click to target and mark. Turn off portraits for a list. Move and resize in EUI Unlock Mode. Rares may be absent.")
    y = y - 64

    addSectionHeader(page, leftX, y, "Keybindings & Positioning")
    y = y - 18

    local bindNote = W.Text(page, 10, Theme.muted)
    bindNote:SetWordWrap(true)
    bindNote:SetWidth(colW * 2 + 24)
    bindNote:SetPoint("TOPLEFT", page, "TOPLEFT", leftX, y)
    bindNote:SetText("Bind 'Target and Mark Step NPC', 'Use Active Quest Item 1' and 'Skip Current Step' under Options -> Keybindings -> BestedXP.")
    y = y - 34

    local moveBtn = W.Button(page, "Move Elements", 124, 22, function()
        if ns.Mover then
            ns.Mover.Toggle()
        end
    end)
    moveBtn:SetPoint("TOPLEFT", page, "TOPLEFT", leftX, y)
    addSync(function()
        local active = ns.Mover and ns.Mover.IsActive()
        moveBtn.label:SetText(active and "Done Moving" or "Move Elements")
        moveBtn:SetSelected(active == true, Theme.text)
    end)

    local resetBtn = W.Button(page, "Reset Positions", 124, 22, function()
        if ns.Mover then
            ns.Mover.ResetAll()
        else
            ns.Card.ResetPosition()
            ns.Items.ResetPosition()
            ns.Targets.ResetPosition()
            ns.Arrow.ResetPosition()
            ns.Print("BestedXP positions reset.")
        end
    end)
    resetBtn:SetPoint("LEFT", moveBtn, "RIGHT", 8, 0)
    y = y - 28

    local ry = 0
    addSectionHeader(page, rightX, ry, "Waypoint Arrow")
    ry = ry - 20

    addToggle(page, rightX, ry, colW, "Show waypoint arrow",
        function() return ns.db.showArrow ~= false end,
        function(v) ns.db.showArrow = v; ns.Arrow.Refresh() end)
    ry = ry - 28

    addSlider(page, rightX, ry, colW, "Arrow Scale", ns.ARROW_MIN_SCALE, ns.ARROW_MAX_SCALE, 0.1,
        function(v) return string.format("%.1fx", v) end,
        function() return ns.db.arrowScale end,
        function(v) ns.Arrow.SetScale(v) end)
    ry = ry - 46

    addSectionHeader(page, rightX, ry, "Arrow Style")
    ry = ry - 20
    addSegmentedRow(page, rightX, ry, nil, {
        { label = "Dynamic", value = "dynamic", width = 72 },
        { label = "Fixed color", value = "fixed", width = 80 },
        { label = "RestedXP", value = "rxp", width = 84 },
    }, function() return ns.db.arrowStyle end, function(style)
        ns.db.arrowStyle = style
        ns.Arrow.Refresh()
    end)
    ry = ry - 26

    local styleNote = W.Text(page, 10, Theme.muted)
    styleNote:SetWordWrap(true)
    styleNote:SetWidth(colW)
    styleNote:SetPoint("TOPLEFT", page, "TOPLEFT", rightX, ry)
    styleNote:SetText("Dynamic changes color with direction and distance. Fixed color keeps your UI accent. RestedXP uses its own arrow and labels. All three use BestedXP's 25 Hz updates.")
    ry = ry - 70

    return math.max(-y, -ry)
end

local function buildPartyTab(page, colW)
    local fullW = colW * 2 + 24
    local y = 0

    addSectionHeader(page, 0, y, "V2 Party Share")
    y = y - 18

    local statusText = W.Text(page, 10, Theme.muted)
    statusText:SetWordWrap(true)
    statusText:SetWidth(fullW)
    statusText:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    addSync(function()
        local killed = ns.db and ns.db.killModules and ns.db.killModules.communications ~= false
        if killed then
            statusText:SetText("Comms paused: uncheck 'Kill Communications' under Performance and /reload for live party sync.")
            statusText:SetTextColor(unpack(Theme.sticky))
        else
            statusText:SetText("Live party sync active (Communications enabled).")
            statusText:SetTextColor(unpack(Theme.done))
        end
    end)
    y = y - 28

    addToggle(page, 0, y, fullW, "Show party member progress",
        function() return ns.db.showPartySteps ~= false end,
        function(v)
            ns.db.showPartySteps = v
            if v and not Killer.IsDebugPartyActive() and ns.db.killModules and ns.db.killModules.communications ~= false then
                ns.Print("Tip: uncheck 'Kill Communications' under Performance and /reload to enable party step sync.")
            end
            ns.Card.Refresh()
        end)
    y = y - 30

    addToggle(page, 0, y, fullW, "Remember party pins by name across groups and reloads",
        function() return ns.db.rememberPartyPins == true end,
        function(v) ns.Card.SetRememberPartyPins(v) end)
    y = y - 30

    addToggle(page, 0, y, fullW, "Match party pop-out width to Step Card",
        function() return ns.db.partyMatchWidth ~= false end,
        function(v)
            ns.db.partyMatchWidth = v
            ns.Card.Refresh()
        end)
    y = y - 30

    addSegmentedRow(page, 0, y, "Party Style", {
        { label = "Minimalist", value = "minimal", width = 92 },
        { label = "Tabbed", value = "tabs", width = 84 },
    }, function()
        return ns.NormalizePartyMode(ns.db and ns.db.partyMode)
    end, function(val)
        if not ns.db then return end
        ns.db.partyMode = val
        ns.Card.Refresh()
    end)
    y = y - 30

    addSegmentedRow(page, 0, y, "Portrait Side", {
        { label = "Left Border", value = "left", width = 92 },
        { label = "Right Border", value = "right", width = 92 },
    }, function()
        return ns.NormalizePartyPortraitSide(ns.db and ns.db.partyPortraitSide)
    end, function(val)
        ns.Card.SetPartyPortraitSide(val)
    end)
    y = y - 34

    local hint = W.Text(page, 10, Theme.muted)
    hint:SetWordWrap(true)
    hint:SetWidth(fullW)
    hint:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    hint:SetText("Minimalist pins teammate portraits along the card border (hover for progress, click to pin side-by-side). Tabbed adds player tabs inside the card (drag or right-click a tab to pop it out to the side).")
    y = y - 40

    local testPartyBtn = W.Button(page, "Test Party", 124, 22, function()
        local active = Killer.ToggleDebugParty()
        SettingsUI.Refresh()
        ns.Print(active and "Debug party preview enabled (3 mock teammates)." or "Debug party preview disabled.")
    end)
    testPartyBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    addSync(function()
        local active = Killer.IsDebugPartyActive()
        testPartyBtn.label:SetText(active and "Stop Test Party" or "Test Party")
        testPartyBtn:SetSelected(active, Theme.text)
    end)
    y = y - 28

    return -y
end

local function buildPerformanceTab(page, colW)
    local fullW = colW * 2 + 24
    local y = 0

    addSectionHeader(page, 0, y, "RXP Runtime Module Killer")
    y = y - 16

    local sub = W.Text(page, 10, Theme.muted)
    sub:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    sub:SetText("Disables heavy RestedXP sidecar modules. Re-enabling a killed module requires /reload.")
    y = y - 20

    for i = 1, #KILL_OPTIONS do
        local opt = KILL_OPTIONS[i]
        addToggle(page, 0, y, fullW, opt.label,
            function() return (ns.db.killModules and ns.db.killModules[opt.key]) ~= false end,
            function(v)
                ns.db.killModules[opt.key] = v
                if v then
                    Killer.ApplyModuleKills()
                elseif opt.key == "targeting" then
                    ns.Print("Use /reload to restore RXP targeting. BestedXP Active Targets replaces its window when enabled.")
                elseif opt.key == "communications" then
                    ns.Print("Communications enabled — /reload to activate party step sync.")
                end
            end)
        y = y - 23
    end

    y = y - 10
    local benchBtn = W.Button(page, "Run Benchmark", 124, 22, function()
        ns.PrintBench()
    end)
    benchBtn:SetPoint("TOPLEFT", page, "TOPLEFT", 0, y)
    y = y - 28

    return -y
end

local TAB_BUILDERS = {
    general = buildGeneralTab,
    widgets = buildWidgetsTab,
    party = buildPartyTab,
    performance = buildPerformanceTab,
}

-- Shared tabbed container builder (used by both /bxp settings & Blizzard Options)
local function populateTabbedBody(parent, topY, colW)
    local skin = Theme.skin
    local themedTabs = skin and skin.Tab and skin.SetTabSelection
    local fullW = colW * 2 + 24
    local tabBar = CreateFrame("Frame", nil, parent)
    tabBar:SetHeight(TAB_BAR_H)
    tabBar:SetPoint("TOPLEFT", parent, "TOPLEFT", PAD, topY)
    tabBar:SetWidth(fullW)

    local tabLine = W.Line(parent, Theme.hairline)
    tabLine:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, 0)
    tabLine:SetPoint("TOPRIGHT", tabBar, "BOTTOMRIGHT", 0, 0)

    local pages = {}
    local tabButtons = {}
    local activeTabId = "general"
    local maxPageH = 220

    local function selectTab(id)
        activeTabId = id
        for i = 1, #TABS do
            local tid = TABS[i].id
            local isActive = (tid == activeTabId)
            local p = pages[tid]
            if p then
                p:SetShown(isActive)
            end
            local tb = tabButtons[tid]
            if tb then
                if themedTabs then
                    skin.SetTabSelection(tb, isActive)
                elseif isActive then
                    tb.label:SetTextColor(unpack(Theme.accent))
                    tb.bg:SetColorTexture(1, 1, 1, 0.05)
                    tb.underline:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)
                    tb.underline:Show()
                else
                    tb.label:SetTextColor(unpack(Theme.muted))
                    tb.bg:SetColorTexture(1, 1, 1, 0)
                    tb.underline:Hide()
                end
            end
        end
    end

    local tx = 0
    for i = 1, #TABS do
        local spec = TABS[i]
        local tb = CreateFrame("Button", nil, tabBar)
        local btnW = math.max(84, math.floor(fullW / #TABS) - 4)
        tb:SetSize(btnW, TAB_BAR_H)
        tb:SetPoint("TOPLEFT", tabBar, "TOPLEFT", tx, 0)
        tx = tx + btnW + 4

        tb.label = W.Text(tb, 11, Theme.muted, "CENTER")
        tb.label:SetPoint("CENTER", 0, 0)
        tb.label:SetText(spec.label)
        tb:SetScript("OnClick", function() selectTab(spec.id) end)
        if themedTabs then
            tb.Text = tb.label
            skin.Tab(tb)
        else
            tb.bg = tb:CreateTexture(nil, "BACKGROUND")
            tb.bg:SetAllPoints()
            tb.hover = tb:CreateTexture(nil, "HIGHLIGHT")
            tb.hover:SetAllPoints()
            tb.hover:SetColorTexture(unpack(Theme.hoverWash))
            tb.underline = tb:CreateTexture(nil, "OVERLAY")
            tb.underline:SetHeight(2)
            tb.underline:SetPoint("BOTTOMLEFT", 2, 0)
            tb.underline:SetPoint("BOTTOMRIGHT", -2, 0)
        end
        tabButtons[spec.id] = tb

        local page = CreateFrame("Frame", nil, parent)
        page:SetPoint("TOPLEFT", tabLine, "BOTTOMLEFT", 0, -14)
        page:SetWidth(fullW)
        local h = TAB_BUILDERS[spec.id](page, colW)
        page:SetHeight(math.max(180, h))
        page:Hide()
        pages[spec.id] = page
        if h > maxPageH then
            maxPageH = h
        end
    end

    addSync(function()
        selectTab(activeTabId)
    end)
    selectTab(activeTabId)

    return (-topY) + TAB_BAR_H + 14 + maxPageH + 18
end

local function buildWindow()
    if win then
        return win
    end
    local colW = 248
    local totalW = PAD * 2 + colW * 2 + 24
    win = W.Window("BestedXPSettings", totalW, 380, ns.TITLE .. " Settings")
    win:SetPoint("CENTER")
    win:Hide()
    if type(_G.UISpecialFrames) == "table" then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "BestedXPSettings"
    end

    local sub = W.Text(win, 11, Theme.muted)
    sub:SetWordWrap(true)
    sub:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -34)
    sub:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
    sub:SetText(Theme.daylight and "Use /dui unlock or /bxp move to reposition the guide and its controls."
        or Theme.ellesmere
        and "Use Move Mode (/bxp move) or EllesmereUI Unlock Mode to reposition all elements."
        or "Use Move Mode (/bxp move) to reposition all elements.")

    local neededH = populateTabbedBody(win, -56, colW)
    win:SetHeight(math.max(360, neededH))
    return win
end

function SettingsUI.Open()
    local f = buildWindow()
    SettingsUI.Refresh()
    f:Show()
end

function SettingsUI.Toggle()
    local f = buildWindow()
    if f:IsShown() then
        f:Hide()
    else
        SettingsUI.Refresh()
        f:Show()
    end
end

function SettingsUI.CategoryID()
    return categoryID
end

function SettingsUI.RegisterNative()
    local panel = CreateFrame("Frame")
    panel.name = ns.TITLE

    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(22, 22)
    logo:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -14)
    logo:SetTexture(W.LOGO_TEXTURE)

    local title = W.Text(panel, 16, Theme.text)
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    title:SetText(ns.TITLE)

    local desc = W.Text(panel, 11, Theme.muted)
    desc:SetWordWrap(true)
    desc:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -40)
    desc:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
    desc:SetText(Theme.daylight and "Use /dui unlock to position the guide and quest tracker. Pick a guide with /bxp guides."
        or Theme.ellesmere
        and "Ultra-lightweight EllesmereUI frontend & runtime module killer for RestedXP Guides. Use Move Mode (/bxp move) or EllesmereUI Unlock Mode to reposition elements."
        or "Ultra-lightweight frontend & runtime module killer for RestedXP Guides. Use Move Mode (/bxp move) to reposition all elements.")

    populateTabbedBody(panel, -74, 248)

    panel:HookScript("OnShow", function()
        SettingsUI.Refresh()
    end)

    if _G.Settings and type(_G.Settings.RegisterCanvasLayoutCategory) == "function" then
        local ok, cat = pcall(_G.Settings.RegisterCanvasLayoutCategory, panel, ns.TITLE)
        if ok and cat then
            pcall(_G.Settings.RegisterAddOnCategory, cat)
            categoryID = cat.GetID and cat:GetID() or nil
        end
    elseif type(_G.InterfaceOptions_AddCategory) == "function" then
        pcall(_G.InterfaceOptions_AddCategory, panel)
    end
end

Theme.OnChange(function()
    SettingsUI.Refresh()
end)
