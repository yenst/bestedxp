local _, ns = ...

local Minimap = {}
ns.Minimap = Minimap

-- Minimap button through LibDataBroker + LibDBIcon (embedded by the
-- packager, or provided by RXPGuides / another addon). Without them
-- there's no button; typing /bxp still shows/hides BestedXP.
function Minimap.Init()
    if ns.launcher then
        return
    end
    local LibStub = _G.LibStub
    local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
    local icon = LibStub and LibStub("LibDBIcon-1.0", true)
    if not ldb then
        return
    end
    local launcher = ldb:NewDataObject("BestedXP", {
        type = "launcher",
        label = ns.TITLE,
        text = ns.TITLE,
        icon = ns.ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                if ns.Settings and ns.Settings.Toggle then
                    ns.Settings.Toggle()
                end
            elseif IsShiftKeyDown and IsShiftKeyDown() then
                if ns.Mover then
                    ns.Mover.Toggle()
                end
            else
                if ns.ToggleVisible then
                    ns.ToggleVisible()
                end
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(ns.TITLE, 1, 1, 1)
            if ns.IsEffectivelyEnabled and ns.IsEffectivelyEnabled() then
                tooltip:AddLine("Left-click to hide BestedXP", 0.7, 0.7, 0.7)
            elseif ns.IsInstanceAutoHidden and ns.IsInstanceAutoHidden() then
                tooltip:AddLine("Hidden in BG/Raid — left-click to show", 0.7, 0.7, 0.7)
            else
                tooltip:AddLine("Left-click to show BestedXP", 0.7, 0.7, 0.7)
            end
            tooltip:AddLine("Shift-click to move elements", 0.55, 0.55, 0.55)
            tooltip:AddLine("Right-click for Settings", 0.55, 0.55, 0.55)
        end,
    })
    -- The Daylight data bar can use this launcher even without LibDBIcon.
    ns.launcher = launcher
    if not icon then return end
    ns.db.minimap = ns.db.minimap or { hide = false }
    icon:Register("BestedXP", launcher, ns.db.minimap)
    ns.minimapIcon = icon
end

function ns.SetMinimapButton(show)
    if not ns.db then
        return false
    end
    ns.db.minimap = ns.db.minimap or {}
    ns.db.minimap.hide = not show
    local icon = ns.minimapIcon
    if icon then
        if ns.db.minimap.hide then
            icon:Hide("BestedXP")
        else
            icon:Show("BestedXP")
        end
    end
    return icon ~= nil
end

-- /bxp minimap
function ns.ToggleMinimapButton()
    local icon = ns.minimapIcon
    if not icon then
        ns.Print("The minimap button needs LibDBIcon, which isn't loaded.")
        return
    end
    local show = ns.db and ns.db.minimap and ns.db.minimap.hide == true
    ns.SetMinimapButton(show)
    if ns.Settings and ns.Settings.Refresh then
        ns.Settings.Refresh()
    end
    ns.Print("Minimap button " .. (show and "shown" or "hidden") .. ".")
end
