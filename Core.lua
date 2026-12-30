local _, ns = ...

local Theme = ns.Theme
local Killer = ns.Killer
local Importer = ns.Importer
local Card = ns.Card
local Items = ns.Items
local Arrow = ns.Arrow
local SettingsUI = ns.Settings
local MinimapUI = ns.Minimap

local events = CreateFrame("Frame")
local initialized = false

-- Register binding strings at addon load, before the keybinding UI builds its categories.
_G.BINDING_HEADER_BESTEDXP = ns.TITLE
_G.BINDING_HEADER_BESTEDXP_ACTIONS = "Guide Actions"
_G["BINDING_NAME_CLICK BestedXPItemButton1:LeftButton"] = "Use Active Quest Item 1"
_G["BINDING_NAME_CLICK BestedXPStepTarget:LeftButton"] = "Target and Mark Step NPC"
_G.BINDING_NAME_BESTEDXP_SKIP = "Skip Current Step"

local function queryInstanceState()
    if type(_G.IsInInstance) ~= "function" then
        return false, "none", nil
    end
    local inInst, instType = _G.IsInInstance()
    local mapID = nil
    if inInst and type(_G.GetInstanceInfo) == "function" then
        local _, _, _, _, _, _, _, id = _G.GetInstanceInfo()
        mapID = id
    end
    return inInst == true, instType or "none", mapID
end

function ns.ApplyVisibility()
    if ns.IsEffectivelyEnabled() then
        local inCombat = _G.InCombatLockdown and _G.InCombatLockdown() == true
        if inCombat and ns.db and ns.db.hideInCombat then
            Card.Hide()
        else
            Card.Show()
        end
    else
        Card.Hide()
    end
    Items.Refresh()
    ns.Targets.Refresh()
    Arrow.Refresh()
    if SettingsUI and SettingsUI.Refresh then
        SettingsUI.Refresh()
    end
end

function ns.UpdateInstanceVisibility()
    local inInst, instType, mapID = queryInstanceState()
    local inBgOrRaid = ns.IsBgOrRaidInstance(inInst, instType)
    local instKey = inBgOrRaid and (tostring(instType) .. ":" .. tostring(mapID or 0)) or nil

    if not inBgOrRaid then
        ns.runtime.instanceOverride = false
        ns.runtime.lastInstanceKey = nil
    elseif instKey ~= ns.runtime.lastInstanceKey then
        ns.runtime.instanceOverride = false
        ns.runtime.lastInstanceKey = instKey
    end

    local nextAutoHidden = ns.ShouldAutoHideInInstance(ns.db, inInst, instType, ns.runtime.instanceOverride)
    if nextAutoHidden ~= ns.runtime.instanceAutoHidden then
        ns.runtime.instanceAutoHidden = nextAutoHidden
        ns.ApplyVisibility()
    end
end

function ns.SetVisible(show, announce)
    if not ns.db then
        return
    end
    local inInst, instType, mapID = queryInstanceState()
    local inBgOrRaid = ns.IsBgOrRaidInstance(inInst, instType)
    if show then
        ns.db.enabled = true
        if inBgOrRaid then
            ns.runtime.instanceOverride = true
            ns.runtime.lastInstanceKey = tostring(instType) .. ":" .. tostring(mapID or 0)
            ns.runtime.instanceAutoHidden = false
        else
            ns.runtime.instanceOverride = false
            ns.runtime.instanceAutoHidden = false
        end
    else
        ns.db.enabled = false
        ns.runtime.instanceOverride = false
        ns.runtime.instanceAutoHidden = ns.ShouldAutoHideInInstance(ns.db, inInst, instType, false)
    end
    ns.ApplyVisibility()
    if announce then
        if show then
            ns.Print("Shown.")
        else
            ns.Print("Hidden. Click the minimap icon or type /bxp to reopen.")
        end
    end
end

function ns.ToggleVisible(announce)
    ns.SetVisible(not ns.IsEffectivelyEnabled(), announce)
end

function ns.SetHideInBgAndRaids(hide)
    if not ns.db then
        return
    end
    ns.db.hideInBgAndRaids = hide == true
    local inInst, instType, mapID = queryInstanceState()
    local inBgOrRaid = ns.IsBgOrRaidInstance(inInst, instType)
    if ns.db.hideInBgAndRaids and inBgOrRaid then
        ns.runtime.instanceOverride = false
        ns.runtime.lastInstanceKey = tostring(instType) .. ":" .. tostring(mapID or 0)
    elseif not ns.db.hideInBgAndRaids then
        ns.runtime.instanceOverride = false
    end
    ns.runtime.instanceAutoHidden = ns.ShouldAutoHideInInstance(ns.db, inInst, instType, ns.runtime.instanceOverride)
    ns.ApplyVisibility()
end

function ns.PrintPerf()
    local info = Killer.PerfSummary()
    local list = info.killedCount > 0 and table.concat(info.killed, ", ") or "none"
    ns.Print(string.format(
        "RXP attached=%s | UI killed=%s | Ticks=%d | Modules killed (%d): %s | Arrow ticking=%s | BestedXP mem=%.1f KB",
        tostring(info.attached),
        tostring(info.uiSuppressed),
        info.tickerAlive or 0,
        info.killedCount,
        list,
        tostring(Arrow.IsTicking()),
        info.memoryKB or 0
    ))
end

function ns.PrintBench()
    local P = _G.C_AddOnProfiler
    local M = _G.Enum and _G.Enum.AddOnProfilerMetric
    if UpdateAddOnMemoryUsage then
        pcall(UpdateAddOnMemoryUsage)
    end
    local rxpMem = (GetAddOnMemoryUsage and GetAddOnMemoryUsage("RXPGuides") or 0) / 1024
    local bxpMem = GetAddOnMemoryUsage and GetAddOnMemoryUsage(ns.ADDON) or 0
    if not (P and P.GetAddOnMetric and M) then
        ns.Print(string.format(
            "Profiler unavailable | RXPGuides mem=%.1f MB | BestedXP mem=%.1f KB | Killed=%d modules",
            rxpMem, bxpMem, Killer.killedCount
        ))
        return
    end
    local function read(addonName)
        local rec = P.GetAddOnMetric(addonName, M.RecentAverageTime) or 0
        local avg = P.GetAddOnMetric(addonName, M.SessionAverageTime) or 0
        local enc = P.GetAddOnMetric(addonName, M.EncounterAverageTime) or 0
        local pk = P.GetAddOnMetric(addonName, M.PeakTime) or 0
        local o5 = M.CountTimeOver5Ms and (P.GetAddOnMetric(addonName, M.CountTimeOver5Ms) or 0) or 0
        return rec, avg, enc, pk, o5
    end
    local r1, a1, e1, p1, o1 = read("RXPGuides")
    local r2, a2, e2, p2, o2 = read(ns.ADDON)
    ns.Print(string.format(
        "RXPGuides: recent=%.3fms avg=%.3fms combat=%.3fms peak=%.2fms >5ms=%d mem=%.1fMB",
        r1, a1, e1, p1, o1, rxpMem
    ))
    ns.Print(string.format(
        "BestedXP:  recent=%.3fms avg=%.3fms combat=%.3fms peak=%.2fms >5ms=%d mem=%.1fKB",
        r2, a2, e2, p2, o2, bxpMem
    ))
    ns.Print(string.format(
        "Combined:  recent=%.3fms avg=%.3fms combat=%.3fms | killed=%d modules | arrowTick=%s",
        r1 + r2, a1 + a2, e1 + e2, Killer.killedCount, tostring(Arrow.IsTicking())
    ))
end

function ns.PrintDebug()
    local rxp = Killer.GetRXP()
    local info = Killer.PerfSummary()
    if not rxp then
        ns.Print("Debug: RXP not found")
        return
    end
    local legacy = rxp.RXPFrame
    local csf = legacy and legacy.CurrentStepFrame
    local st = Killer.GetState()
    ns.Print(string.format(
        "Debug: inWorld=%s ticks=%d rxpHidden=%s v2=%s legShown=%s csfShown=%s updSteps=%s loadNext=%s step=%d/%d err=%s",
        tostring(info.inWorld),
        info.tickerAlive or 0,
        tostring(rxp.isHidden),
        tostring(rxp.v2 and ((rxp.v2.IsGuideWindowEnabled and rxp.v2:IsGuideWindowEnabled()) or (rxp.v2.IsEnabled and rxp.v2:IsEnabled()))),
        tostring(legacy and legacy:IsShown()),
        tostring(csf and csf:IsShown()),
        tostring(rxp.updateSteps),
        tostring(rxp.loadNextStep),
        st and st.currentStep or 0,
        st and st.totalSteps or 0,
        tostring(info.lastError or "none")
    ))
    local activeSteps = st and st.activeSteps
    if type(activeSteps) == "table" then
        for i = 1, #activeSteps do
            local step = activeSteps[i]
            if step and type(step.elements) == "table" then
                for j = 1, #step.elements do
                    local el = step.elements[j]
                    if el then
                        ns.Print(string.format(
                            "  S%s[%d] tag=%s done=%s skip=%s txtOnly=%s req=%s frame=%s",
                            tostring(step.index),
                            j,
                            tostring(el.tag),
                            tostring(el.completed),
                            tostring(el.skip),
                            tostring(el.textOnly),
                            tostring(el.requestFromServer),
                            tostring(el.frame ~= nil)
                        ))
                    end
                end
            end
        end
    end
end

local function printHelp()
    ns.Print("Commands: /bxp bench | perf | debug | settings | guides | import | party [minimal|tabs] | testparty | next | prev | skip | min | minimap | show | hide | toggle | move | lock | reset")
end

local function handleSlash(msg)
    local cmd, arg = string.lower(msg or ""):match("^%s*(%S*)%s*(%S*)")
    cmd = cmd or ""
    if cmd == "" then
        if not ns.IsEffectivelyEnabled() then
            ns.SetVisible(true, true)
        else
            ns.PrintPerf()
            printHelp()
        end
    elseif cmd == "help" then
        ns.PrintPerf()
        printHelp()
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        SettingsUI.Toggle()
    elseif cmd == "guides" or cmd == "guide" then
        Card.ToggleGuidePicker()
    elseif cmd == "import" or cmd == "importer" then
        if Importer then
            Importer.Toggle()
        end
    elseif cmd == "party" then
        local nextMode
        if arg == "minimal" or arg == "tabs" then
            nextMode = arg
        else
            nextMode = (ns.db.partyMode == "tabs") and "minimal" or "tabs"
        end
        ns.db.partyMode = nextMode
        Card.Refresh()
        SettingsUI.Refresh()
        ns.Print("Party mode set to: " .. (nextMode == "tabs" and "Tabbed" or "Minimalist Portraits"))
    elseif cmd == "testparty" or cmd == "debugparty" then
        local active = Killer.ToggleDebugParty()
        SettingsUI.Refresh()
        ns.Print(active and "Debug party preview enabled (3 mock teammates)." or "Debug party preview disabled.")
    elseif cmd == "bench" or cmd == "benchmark" then
        ns.PrintBench()
    elseif cmd == "debug" then
        ns.PrintDebug()
    elseif cmd == "perf" or cmd == "status" or cmd == "stats" then
        ns.PrintPerf()
    elseif cmd == "next" then
        Killer.StepDelta(1)
    elseif cmd == "prev" or cmd == "back" then
        Killer.StepDelta(-1)
    elseif cmd == "skip" then
        Killer.SkipCurrentStep()
    elseif cmd == "min" or cmd == "collapse" then
        Card.ToggleMinimized()
    elseif cmd == "minimap" then
        if ns.ToggleMinimapButton then
            ns.ToggleMinimapButton()
        end
    elseif cmd == "show" then
        ns.SetVisible(true)
    elseif cmd == "hide" then
        ns.SetVisible(false)
    elseif cmd == "toggle" then
        ns.ToggleVisible()
    elseif cmd == "move" or cmd == "unlock" or cmd == "mover" then
        if ns.Mover then
            ns.Mover.Toggle()
        end
    elseif cmd == "lock" then
        Card.ToggleLock()
    elseif cmd == "tracker" then
        ns.db.replaceQuestTracker = not ns.db.replaceQuestTracker
        Card.SyncQuestTracker()
        ns.Print(ns.db.replaceQuestTracker and "The guide replaces the quest tracker. Pick a guide with /bxp guides."
            or "Quest tracker replacement off.")
    elseif cmd == "reset" then
        if ns.Mover then
            ns.Mover.ResetAll()
        else
            Card.ResetPosition()
            Items.ResetPosition()
            ns.Targets.ResetPosition()
            Arrow.ResetPosition()
            ns.Print("BestedXP positions reset.")
        end
    elseif cmd == "kill" or cmd == "reattach" then
        Killer.Attach()
        ns.PrintPerf()
    else
        printHelp()
    end
end

local function bootstrap()
    if initialized then
        return
    end
    initialized = true

    _G.BestedXPDB = _G.BestedXPDB or {}
    ns.db = ns.ApplyDefaults(_G.BestedXPDB, ns.DEFAULTS)

    ns.UpdateInstanceVisibility()

    Theme.Load()
    Card.Init()
    Items.Init()
    ns.Targets.Init()
    Arrow.Init()
    if MinimapUI and MinimapUI.Init then
        MinimapUI.Init()
    end
    SettingsUI.RegisterNative()

    Killer.Attach()

    _G.BestedXP_SkipStep = function()
        Killer.SkipCurrentStep()
    end

    _G.SLASH_BESTEDXP1 = "/bxp"
    _G.SLASH_BESTEDXP2 = "/bestedxp"
    _G.SlashCmdList["BESTEDXP"] = handleSlash
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
events:RegisterEvent("BAG_UPDATE_COOLDOWN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("GROUP_LEFT")
events:RegisterEvent("UNIT_PORTRAIT_UPDATE")

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        bootstrap()
    elseif event == "PLAYER_ENTERING_WORLD" then
        bootstrap()
        Killer.SetInWorld(true)
        ns.UpdateInstanceVisibility()
        Killer.Attach()
        -- Daylight's Quests module may build its holders after our PLAYER_LOGIN.
        if Theme.daylight and ns.db.replaceQuestTracker then Card.SyncQuestTracker() end
        local hasPending = (type(ns.STAGED_IMPORT) == "string" and ns.STAGED_IMPORT ~= "")
            or (ns.db and type(ns.db.pendingImport) == "string" and ns.db.pendingImport ~= "")
        if C_Timer and C_Timer.After then
            -- Re-enforce after RXP's delayed 2s default-guide load timer.
            C_Timer.After(1.5, function()
                Killer.Attach()
            end)
            if Importer and hasPending then
                C_Timer.After(0.5, function()
                    Importer.CheckPendingImport()
                end)
            end
        elseif Importer and hasPending then
            Importer.CheckPendingImport()
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        Killer.SetInWorld(false)
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        if ns.db and ns.db.showZoneRares then ns.Targets.Refresh() end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        ns.Targets.Refresh()
        ns.UpdateInstanceVisibility()
        if Killer.inWorld then
            Arrow.Refresh()
        end
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        if Items.HasTrackedItems() then
            Killer.RequestRefresh(false, true, false, false)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        Items.OnItemInfoReceived(arg1)
    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" then
        Items.UpdateCooldowns()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.Mover then
            ns.Mover.OnCombatStart()
        end
        Card.SetCombatHidden(true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        Card.SetCombatHidden(false)
        Card.OnCombatEnd()
        Items.OnCombatEnd()
        Killer.OnTargetCombatEnd()
        ns.Targets.OnCombatEnd()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "GROUP_LEFT" then
        Killer.PrunePartyMembers()
    elseif event == "UNIT_PORTRAIT_UPDATE" then
        if type(arg1) == "string" and arg1:sub(1, 5) == "party" and Killer.HasPartyMembers() then
            Killer.RequestRefresh(false, false, false, false, true)
        end
    end
end)
