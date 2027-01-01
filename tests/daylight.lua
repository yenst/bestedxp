-- Run the real TOC and login path with both suites available.
local callbacks, movers, saved, reset = {}, {}, {}, {}
local unlocked, accent, font = false, 0.4, "DaylightFont"
local buttons, shells, closes = 0, 0, 0
local tracker, view, header, box, controls, items, item
local plugin = {}

function plugin.RegisterMover(frame, id, label, home)
    assert(not movers[id] and label:find("BestedXP") and home[1])
    movers[id] = { frame = frame, home = home }
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "CENTER", id == "party" and 327 or 600, 125)
    if id == "arrow" then frame:SetScale(1.25) end
    return true
end
function plugin.ResetMover(id)
    reset[id] = true
    local entry = movers[id]
    entry.frame:ClearAllPoints()
    entry.frame:SetPoint(unpack(entry.home))
    return true
end
function plugin.SaveMover(id)
    assert(not InCombatLockdown())
    saved[id] = true
    return true
end
function plugin.SetMoverScale(id, size) movers[id].frame:SetScale(size) end

DaylightUI = { questsOwnTracker = true, API = {
    major = 1,
    Font = function() return font end,
    Accent = function() return accent, 0.3, 0.2 end,
    Colors = function() return { TEXT = { 0.9, 0.9, 0.8 }, GOOD = { 0.2, 0.8, 0.2 } } end,
    CardColors = function() return { window = { 0.1, 0.11, 0.12 } } end,
    GetFrame = function(name) if name == "questtracker" then return tracker end end,
    IsUnlocked = function() return unlocked end,
    For = function(name) assert(name == "BestedXP"); return plugin end,
    On = function(event, fn, name)
        assert(name == "BestedXP" and not callbacks[event])
        callbacks[event] = fn
    end,
    Button = function(parent)
        buttons = buttons + 1
        return CreateFrame("Button", nil, parent)
    end,
    Close = function(parent, click)
        closes = closes + 1
        local button = CreateFrame("Button", nil, parent)
        button:SetScript("OnClick", click)
        return button
    end,
    Skin = function(frame, opts)
        assert(opts.window or opts.noBevel)
        shells = shells + 1
        return frame
    end,
} }

-- The module claims the managed Blizzard frame before login, but may
-- create its own holders *after* BestedXP's PLAYER_LOGIN.
local function buildTracker(ns)
    assert(not ns.Card.DaylightTracker())
    assert(not ObjectiveTrackerFrame._bxpTrackerHooked and not EUI_CustomQuestTracker._bxpTrackerHooked)
    tracker = CreateFrame("Frame", "DaylightUIQuestTracker", UIParent)
    view = CreateFrame("ScrollFrame", nil, tracker)
    header = CreateFrame("Button", nil, view)
    box = CreateFrame("Frame", nil, tracker)
    controls = CreateFrame("Frame", nil, tracker)
    controls:Hide()
    items = CreateFrame("Frame", "DaylightUIQuestItems", UIParent)
    item = CreateFrame("Button", nil, items, "SecureActionButtonTemplate")
    tracker:SetAlpha(0.82)
    items:SetAlpha(0.73)
end

local function checkSlot(visible)
    assert(tracker:IsShown() and tracker:GetParent() == UIParent, "Daylight watchdog would reset tracker")
    assert(view:IsVisible() == visible and header:IsVisible() == visible and box:IsVisible() == visible)
    assert(item:IsVisible() == visible and items:IsVisible() == visible)
    assert(view:IsShown() and items:IsShown() and not controls:IsShown())
    assert(tracker:GetAlpha() == 0.82 and items:GetAlpha() == 0.73)
    assert(not ObjectiveTrackerFrame:IsShown() and EUI_CustomQuestTracker:IsShown())
    assert(not ObjectiveTrackerFrame._bxpTrackerHooked)
end

BestedXPDB = { showTargets = true, targetIcons = true, replaceQuestTracker = true, arrowStyle = "rxp" }
assert(loadfile("tests/smoke.lua"))(function(ns, brokers, eui, combat, flush)
    local theme = ns.Theme
    assert(theme.daylight and not theme.ellesmere and not next(eui))
    assert(theme.font == font and theme.bg[2] == 0.11 and theme.done[1] == 0.2)
    assert(brokers.BestedXP.label == ns.TITLE and brokers.BestedXP.type == "launcher")
    assert(movers.card.frame == ns.Card.GetFrame())
    assert(movers.party.frame == ns.Card.GetSidePanelFrame())
    assert(movers.arrow.frame == ns.Arrow.GetFrame())
    assert(movers.items.frame == ns.Items.GetFrame())
    assert(not ns.Targets or movers.targets)
    for key, mover in pairs(movers) do
        assert(mover.frame:GetFrameStrata() == "BACKGROUND", key .. " should stay below the World Refresh notice")
    end
    local arrow, title, distance = movers.arrow.frame:GetRegions()
    assert(arrow:GetTexture():find("rxp_navigation_arrow-1", 1, true) and arrow:GetWidth() == 32)
    assert(arrow._vc[1] == 1 and title._font == STANDARD_TEXT_FONT and distance._size == 9,
        "Saved stock style works before a RestedXP theme is available")
    local alias = theme.accent
    accent, font = 0.7, "NewFont"
    callbacks.StyleChanged()
    assert(theme.font == font and alias[1] == accent)
    assert(arrow._vc[1] == 1 and title._font == STANDARD_TEXT_FONT)
    ns.db.arrowStyle = "fixed"
    ns.Arrow.Refresh()
    assert(arrow._vc[1] == accent and title._font == font and distance._size == 10)
    accent = 0.5
    callbacks.StyleChanged()
    assert(arrow._vc[1] == accent and movers.arrow.frame:GetScale() == 1.25,
        "Fixed arrow follows live Daylight palette changes and keeps the mover scale")
    ns.Settings.Toggle()
    assert(shells > 0 and buttons > 0 and closes > 0)
    ns.Settings.Toggle()

    local card = ns.Card.GetFrame()
    local rxp = ns.Killer.GetRXP()
    local guide = rxp.currentGuide
    local function loadGuide(nextGuide)
        rxp.currentGuide = nextGuide
        ns.Killer.RequestRefresh(true, false, false, true)
        flush()
    end
    assert(ns.Card.DaylightTracker() == tracker and card:IsShown())
    checkSlot(false)
    local late = CreateFrame("Button", nil, items, "SecureActionButtonTemplate")
    assert(not late:IsVisible())
    SlashCmdList.BESTEDXP("tracker")
    checkSlot(true)
    assert(view:GetParent() == tracker and items:GetParent() == UIParent and late:IsVisible())
    SlashCmdList.BESTEDXP("tracker")
    checkSlot(false)
    ns.SetVisible(false)
    checkSlot(true)
    ns.SetVisible(true)
    checkSlot(false)

    -- Daylight's own visibility changes while parked survive release.
    items:Hide()
    box:Hide()
    ns.SetVisible(false)
    assert(not items:IsShown() and not box:IsShown() and header:IsVisible())
    box:Show()
    items:Show()
    ns.SetVisible(true)
    loadGuide(nil)
    checkSlot(true)
    assert(not card:IsShown() and ns.IsEffectivelyEnabled())
    SlashCmdList.BESTEDXP("guides")
    assert(BestedXPGuidePicker:IsVisible())
    SlashCmdList.BESTEDXP("guides")
    loadGuide({ empty = true, steps = {} })
    assert(not card:IsShown())
    SlashCmdList.BESTEDXP("tracker")
    assert(card:IsShown(), "normal empty card returns when replacement is disabled")
    SlashCmdList.BESTEDXP("tracker")
    assert(not card:IsShown())
    combat(true)
    loadGuide(guide)
    assert(not card:IsShown(), "new guide must wait for protected item swap")
    checkSlot(true)
    combat(false)
    assert(card:IsShown())
    checkSlot(false)
    combat(true)
    ns.SetVisible(false)
    checkSlot(false)
    combat(false)
    checkSlot(true)
    ns.SetVisible(true)
    checkSlot(false)
    assert(ns.Mover.SetActive(true, true))
    checkSlot(true)
    unlocked = true
    callbacks.UnlockChanged()
    assert(not ns.Mover.IsActive() and not ns.Mover.SetActive(true, true))
    for _, key in ipairs({ "card", "party", "items", "arrow" }) do assert(movers[key].frame:IsShown(), key) end
    assert(select(4, movers.party.frame:GetPoint()) == 327)
    assert(movers.arrow.frame:GetScale() == 1.25)
    combat(true)
    unlocked = false
    callbacks.UnlockChanged()
    ns.Mover.SyncDaylight("BestedXP_Items")
    assert(not saved.items)
    combat(false)
    checkSlot(false)
    ns.Mover.SyncDaylight("BestedXP_Items")
    assert(saved.items)
    ns.Arrow.SetScale(1.4)
    ns.Arrow.Refresh()
    assert(movers.arrow.frame:GetScale() == 1.4)
    ns.Mover.ResetAll()
    assert(reset.card and reset.items and reset.arrow and reset.party)
    assert(select(2, movers.party.frame:GetPoint()) == movers.card.frame)
    assert(not movers.items.frame:GetScript("OnUpdate") and not movers.card.frame:GetScript("OnUpdate"))
    print("BestedXP Daylight UI login, tracker swaps, palette, windows, mover and combat tests passed")
end, buildTracker)
