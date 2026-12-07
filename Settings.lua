local _, ns = ...

-- Native Blizzard Options -> AddOns -> BestedXP settings panel AND flat-dark
-- standalone settings window (/bxp settings), sharing a single synced control
-- registry so changes in either view update both immediately.

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local SettingsUI = {}
ns.Settings = SettingsUI

local PAD = 16
local win
local categoryID = nil
local syncers = {}

local KILL_OPTIONS = {
    { key = "targeting", label = "Kill Targeting (proximity ticker + unitscan)" },
    { key = "inventory", label = "Kill InventoryManager (bag/loot/junk hooks)" },
    { key = "itemUpgrades", label = "Kill ItemUpgrades & AH Scanner" },
    { key = "levelingTracker", label = "Kill LevelingTracker (splits/inspect)" },
    { key = "communications", label = "Kill Communications (party sync/comms)" },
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

-- Populates both columns (twoColumn=true for native WoW Options canvas,
-- twoColumn=false for compact /bxp settings popup).
local function populateBody(parent, topY, colW, twoColumn)
    local leftX = PAD
    local y = topY

    local layoutHdr = W.Text(parent, 11, Theme.accent)
    layoutHdr:SetPoint("TOPLEFT", parent, "TOPLEFT", leftX, y)
    layoutHdr:SetText("Layout & Sizing")
    y = y - 18

    addSlider(parent, leftX, y, colW, "Card Width", ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH, 10,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.width end,
        function(v) ns.Card.SetWidth(v) end)
    y = y - 40

    addSlider(parent, leftX, y, colW, "Card Max Height", ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT, 10,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.maxHeight end,
        function(v) ns.Card.SetMaxHeight(v) end)
    y = y - 40

    addSlider(parent, leftX, y, colW, "Background Opacity", 0, 100, 5,
        function(v) return tostring(v) .. "%" end,
        function() return math.floor(((ns.db.bgAlpha ~= nil and ns.db.bgAlpha or 0.96) * 100) + 0.5) end,
        function(v) ns.Card.SetBackgroundAlpha(v / 100) end)
    y = y - 40

    addSlider(parent, leftX, y, colW, "Upcoming Steps Preview", 0, 20, 1,
        function(v) return tostring(v) end,
        function() return ns.db.upcomingCount end,
        function(v)
            ns.db.upcomingCount = v
            ns.Card.Refresh()
        end)
    y = y - 40

    addSlider(parent, leftX, y, colW, "Quest Item Size", ns.ITEM_MIN_SIZE, ns.ITEM_MAX_SIZE, 2,
        function(v) return tostring(v) .. " px" end,
        function() return ns.db.itemSize end,
        function(v) ns.Items.SetButtonSize(v) end)
    y = y - 40

    addSlider(parent, leftX, y, colW, "Arrow Scale", ns.ARROW_MIN_SCALE, ns.ARROW_MAX_SCALE, 0.1,
        function(v) return string.format("%.1fx", v) end,
        function() return ns.db.arrowScale end,
        function(v) ns.Arrow.SetScale(v) end)
    y = y - 44

    local feelHdr = W.Text(parent, 11, Theme.accent)
    feelHdr:SetPoint("TOPLEFT", parent, "TOPLEFT", leftX, y)
    feelHdr:SetText("Display & Feel")
    y = y - 18

    local displayToggles = {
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
        { "Show quest items bar",
            function() return ns.db.showItems ~= false end,
            function(v) ns.db.showItems = v; ns.Items.Refresh() end },
        { "Show waypoint arrow",
            function() return ns.db.showArrow ~= false end,
            function(v) ns.db.showArrow = v; ns.Arrow.Refresh() end },
        { "Play subtle sound on step advance",
            function() return ns.db.stepSound == true end,
            function(v) ns.db.stepSound = v end },
        { "Hide quest tracker while a guide is active",
            function() return ns.db.replaceQuestTracker == true end,
            function(v) ns.db.replaceQuestTracker = v; ns.Card.SyncQuestTracker() end },
        { "Hide step card in combat",
            function() return ns.db.hideInCombat == true end,
            function(v) ns.db.hideInCombat = v end },
        { "Lock direct dragging",
            function() return ns.db.locked == true end,
            function(v) ns.db.locked = v end },
    }
    for i = 1, #displayToggles do
        local spec = displayToggles[i]
        addToggle(parent, leftX, y, colW, spec[1], spec[2], spec[3])
        y = y - 22
    end

    local rightX = twoColumn and (leftX + colW + 28) or leftX
    local ry = twoColumn and topY or (y - 10)

    local kHdr = W.Text(parent, 11, Theme.accent)
    kHdr:SetPoint("TOPLEFT", parent, "TOPLEFT", rightX, ry)
    kHdr:SetText("RXP Runtime Module Killer")
    ry = ry - 14

    local kSub = W.Text(parent, 10, Theme.muted)
    kSub:SetPoint("TOPLEFT", parent, "TOPLEFT", rightX, ry)
    kSub:SetText("Re-enabling a killed module requires /reload.")
    ry = ry - 18

    for i = 1, #KILL_OPTIONS do
        local opt = KILL_OPTIONS[i]
        addToggle(parent, rightX, ry, colW, opt.label,
            function() return (ns.db.killModules and ns.db.killModules[opt.key]) ~= false end,
            function(v)
                ns.db.killModules[opt.key] = v
                if v then
                    Killer.ApplyModuleKills()
                end
            end)
        ry = ry - 22
    end

    ry = ry - 12
    local bindNote = W.Text(parent, 10, Theme.muted)
    bindNote:SetWordWrap(true)
    bindNote:SetWidth(colW)
    bindNote:SetPoint("TOPLEFT", parent, "TOPLEFT", rightX, ry)
    bindNote:SetText("Keybinds: Bind 'Use Quest Item 1' and 'Skip Current Step' under Options -> Keybindings -> AddOns -> BestedXP.")
    ry = ry - 34

    local resetBtn = W.Button(parent, "Reset Positions", 112, 22, function()
        ns.Card.ResetPosition()
        ns.Items.ResetPosition()
        ns.Arrow.ResetPosition()
        ns.Print("Positions reset.")
    end)
    resetBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", rightX, ry)

    local benchBtn = W.Button(parent, "Run Benchmark", 112, 22, function()
        ns.PrintBench()
    end)
    benchBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)

    local guideBtn = W.Button(parent, "Select Guide", 112, 22, function()
        ns.Card.ToggleGuidePicker()
    end)
    guideBtn:SetPoint("TOPLEFT", resetBtn, "BOTTOMLEFT", 0, -8)

    local minY = math.min(y, ry - 36)
    return -minY + 20
end

local function buildWindow()
    if win then
        return win
    end
    local colW = 280
    local totalW = PAD * 2 + colW * 2 + 28
    win = W.Window("BestedXPSettings", totalW, 470, ns.TITLE .. " Settings")
    win:SetPoint("CENTER")
    win:Hide()
    if type(_G.UISpecialFrames) == "table" then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "BestedXPSettings"
    end

    local sub = W.Text(win, 11, Theme.muted)
    sub:SetWordWrap(true)
    sub:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -34)
    sub:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
    sub:SetText("Position & size are also adjustable in EllesmereUI Unlock Mode.")

    local neededH = populateBody(win, -56, colW, true)
    win:SetHeight(math.max(440, neededH))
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
    desc:SetText("Ultra-lightweight EllesmereUI frontend & runtime module killer for RestedXP Guides. Position & size are also adjustable in EllesmereUI Unlock Mode.")

    populateBody(panel, -76, 270, true)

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
