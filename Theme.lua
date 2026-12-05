local _, ns = ...

-- Neutral dark surfaces, crisp pixel-perfect borders, and live EllesmereUI
-- integration via EllesmereUI.RegisterSkin. Matches Raccoon & Marketplace.
local Theme = {
    bg = { 0.067, 0.067, 0.067, 0.96 },
    barBg = { 0, 0, 0, 0.48 },
    bgRaised = { 0.08, 0.08, 0.08, 0.92 },
    bgHover = { 0.13, 0.13, 0.13, 0.96 },
    inset = { 0.04, 0.04, 0.04, 0.85 },
    input = { 0.02, 0.02, 0.02, 1 },
    rowHover = { 1, 1, 1, 0.05 },
    hoverWash = { 1, 1, 1, 0.06 },
    border = { 0.20, 0.20, 0.20, 1 },
    borderControl = { 0.25, 0.25, 0.25, 1 },
    hairline = { 1, 1, 1, 0.08 },
    text = { 0.95, 0.95, 0.95, 1 },
    muted = { 1, 1, 1, 0.55 },
    dim = { 1, 1, 1, 0.35 },
    accent = { 0.36, 0.78, 1.00, 1 },
    done = { 0.24, 0.86, 0.48, 1 },
    sticky = { 0.98, 0.78, 0.28, 1 },
    warn = { 0.95, 0.42, 0.34, 1 },
    font = STANDARD_TEXT_FONT,
    fontFlags = "",
    fontShadow = true,
    ellesmere = false,
    skin = nil,
}
ns.Theme = Theme

local listeners = {}
local skinRegistered = false

local function readColor(color)
    if type(color) ~= "table" then
        return nil
    end
    local r, g, b = color.r or color[1], color.g or color[2], color.b or color[3]
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
end

local function notifyListeners()
    for i = 1, #listeners do
        pcall(listeners[i])
    end
end

local function syncFromSkin(S)
    if type(S) ~= "table" then
        return
    end
    Theme.ellesmere = true
    if type(S.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(S.GetAccentColor)
        if ok and type(r) == "number" then
            Theme.accent = { r, g, b, 1 }
        end
    end
    if type(S.GetPanelColor) == "function" then
        local ok, r, g, b, a = pcall(S.GetPanelColor)
        if ok and type(r) == "number" then
            Theme.bgRaised = { r, g, b, a or 0.92 }
        end
    end
    if type(S.GetFont) == "function" then
        local ok, path, flags = pcall(S.GetFont)
        if ok and type(path) == "string" and path ~= "" then
            Theme.font = path
            Theme.fontFlags = type(flags) == "string" and flags or ""
            Theme.fontShadow = Theme.fontFlags == ""
        end
    end
end

local function syncFromCore()
    local eui = _G.EllesmereUI
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI")
    if not (loaded and type(eui) == "table") then
        return
    end
    Theme.ellesmere = true
    local r, g, b = readColor(eui.ELLESMERE_GREEN)
    if r then
        Theme.accent = { r, g, b, 1 }
    end
    if type(eui.GetFontPath) == "function" then
        local ok, path = pcall(eui.GetFontPath, "blizzardSkin")
        if not (ok and type(path) == "string" and path ~= "") then
            ok, path = pcall(eui.GetFontPath, "BestedXP")
        end
        if ok and type(path) == "string" and path ~= "" then
            Theme.font = path
        end
    end
    if type(eui.GetFontOutlineFlag) == "function" then
        local ok, flags = pcall(eui.GetFontOutlineFlag, "blizzardSkin")
        if ok and type(flags) == "string" then
            Theme.fontFlags = flags
            Theme.fontShadow = flags == ""
        end
    end
end

local function onSkinReady(S)
    Theme.skin = S
    syncFromSkin(S)
    if type(S.OnLooksChanged) == "function" then
        S.OnLooksChanged(function()
            syncFromSkin(S)
            notifyListeners()
        end)
    end
    notifyListeners()
end

function Theme.OnChange(fn)
    if type(fn) == "function" then
        listeners[#listeners + 1] = fn
    end
end

function Theme.RegisterSkin()
    if skinRegistered then
        return
    end
    local eui = _G.EllesmereUI
    if type(eui) == "table" and type(eui.RegisterSkin) == "function" then
        skinRegistered = true
        eui.RegisterSkin("BestedXP", onSkinReady)
    end
end

function Theme.Load()
    Theme.RegisterSkin()
    if Theme.skin then
        syncFromSkin(Theme.skin)
    else
        syncFromCore()
    end
    notifyListeners()
end

Theme.RegisterSkin()

function Theme.Hex(color)
    color = color or Theme.text
    return string.format("|cff%02x%02x%02x",
        math.floor((color[1] or 1) * 255 + 0.5),
        math.floor((color[2] or 1) * 255 + 0.5),
        math.floor((color[3] or 1) * 255 + 0.5))
end
