local ADDON, ns = ...

ns.ADDON = ADDON
ns.TITLE = "BestedXP"
ns.VERSION = "0.1.4"

ns.CARD_MIN_WIDTH = 220
ns.CARD_MAX_WIDTH = 520
ns.CARD_DEFAULT_WIDTH = 300
ns.CARD_MIN_HEIGHT = 120
ns.CARD_MAX_HEIGHT = 680
ns.CARD_DEFAULT_MAX_HEIGHT = 340

ns.ITEM_MIN_SIZE = 24
ns.ITEM_MAX_SIZE = 52
ns.ITEM_DEFAULT_SIZE = 34

ns.ARROW_MIN_SCALE = 0.6
ns.ARROW_MAX_SCALE = 1.8
ns.ARROW_DEFAULT_SCALE = 1.0
ns.ARROW_TICK_INTERVAL = 0.04 -- 25 Hz

ns.DEFAULTS = {
    enabled = true,
    locked = false,
    minimized = false,
    hideInCombat = false,
    showUpcoming = true,
    autoFillUpcoming = true,
    expandUpwards = false,
    upcomingCount = 6,
    showItems = true,
    showArrow = true,
    progressBar = true,
    stepSound = false,
    replaceQuestTracker = false,
    width = ns.CARD_DEFAULT_WIDTH,
    maxHeight = ns.CARD_DEFAULT_MAX_HEIGHT,
    bgAlpha = 0.96,
    itemSize = ns.ITEM_DEFAULT_SIZE,
    arrowScale = ns.ARROW_DEFAULT_SCALE,
    killModules = {
        targeting = true,
        inventory = true,
        itemUpgrades = true,
        levelingTracker = true,
        communications = true,
        talents = true,
        tips = true,
        vendorTreasures = true,
    },
}

-- Readable flat-dark tuned colors for RXP semantic text tokens.
ns.RXP_TOKEN_COLORS = {
    RXP_FRIENDLY_ = "FF3EE07A",
    RXP_ENEMY_ = "FFFF6B57",
    RXP_LOOT_ = "FF38D4E8",
    RXP_WARN_ = "FFFFD646",
    RXP_PICK_ = "FFE07BFF",
    RXP_BUY_ = "FF59D96B",
}

local TOKEN_COLORS = ns.RXP_TOKEN_COLORS
local textCache = {}
local textCacheSize = 0
local TEXT_CACHE_MAX = 400

local function clamp(value, lo, hi)
    if value < lo then
        return lo
    end
    if value > hi then
        return hi
    end
    return value
end
ns.Clamp = clamp

function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

function ns.SafeString(value)
    if type(value) ~= "string" or ns.IsSecret(value) then
        return nil
    end
    return value
end

local function mergeDefaults(dst, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then
                dst[k] = {}
            end
            mergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

function ns.ApplyDefaults(dst, defaults)
    defaults = defaults or ns.DEFAULTS
    mergeDefaults(dst, defaults)
    -- Clean any stray non-boolean keys from killModules (from earlier recursive clamp).
    if type(dst.killModules) == "table" then
        for k, v in pairs(dst.killModules) do
            if type(v) ~= "boolean" then
                dst.killModules[k] = nil
            end
        end
    end
    dst.width = clamp(tonumber(dst.width) or ns.CARD_DEFAULT_WIDTH, ns.CARD_MIN_WIDTH, ns.CARD_MAX_WIDTH)
    dst.maxHeight = clamp(tonumber(dst.maxHeight) or ns.CARD_DEFAULT_MAX_HEIGHT, ns.CARD_MIN_HEIGHT, ns.CARD_MAX_HEIGHT)
    dst.bgAlpha = clamp(tonumber(dst.bgAlpha) or 0.96, 0, 1)
    dst.itemSize = clamp(tonumber(dst.itemSize) or ns.ITEM_DEFAULT_SIZE, ns.ITEM_MIN_SIZE, ns.ITEM_MAX_SIZE)
    dst.arrowScale = clamp(tonumber(dst.arrowScale) or ns.ARROW_DEFAULT_SCALE, ns.ARROW_MIN_SCALE, ns.ARROW_MAX_SCALE)
    dst.upcomingCount = clamp(math.floor(tonumber(dst.upcomingCount) or 6), 0, 20)
    return dst
end

local function replaceToken(token)
    return TOKEN_COLORS[token] or "FFFFFFFF"
end

-- Resolves RXP color tokens (|cRXP_ENEMY_...|r) and strips inline NPC IDs
-- (`Name::256966` and `npc:Name:123`), caching the result so steady-state
-- renders do zero regex or hidden tooltip scan work.
function ns.FormatRXPText(raw, replaceNpcIdsFn)
    if type(raw) ~= "string" or raw == "" then
        return ""
    end
    local cached = textCache[raw]
    if cached then
        return cached
    end
    local text = raw
    if text:find("RXP_", 1, true) then
        text = text:gsub("RXP_[A-Z]+_", replaceToken)
    end
    local hasNpcMarker = text:find("::", 1, true) ~= nil or text:find("npc:", 1, true) ~= nil
    if hasNpcMarker then
        local locale = GetLocale and GetLocale() or "enUS"
        if locale ~= "enUS" and locale ~= "enGB" and type(replaceNpcIdsFn) == "function" then
            local ok, replaced = pcall(replaceNpcIdsFn, text)
            if ok and type(replaced) == "string" then
                text = replaced
            end
        end
        if text:find("npc:", 1, true) then
            text = text:gsub("npc:(.-):%d+", "%1")
        end
        if text:find("::", 1, true) then
            text = text:gsub("::%d+", "")
        end
    end
    -- Strip leading/trailing whitespace.
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if textCacheSize >= TEXT_CACHE_MAX then
        for k in pairs(textCache) do
            textCache[k] = nil
        end
        textCacheSize = 0
    end
    textCache[raw] = text
    textCacheSize = textCacheSize + 1
    return text
end

function ns.ClearTextCache()
    for k in pairs(textCache) do
        textCache[k] = nil
    end
    textCacheSize = 0
end

-- Normalizes an angle difference to [0, 2*pi) and returns shortest angular distance.
local TWO_PI = math.pi * 2
function ns.AngleDelta(a, b)
    local d = (a - b) % TWO_PI
    if d > math.pi then
        d = TWO_PI - d
    end
    return d
end

-- Returns a single-line plain preview for a guide step (for upcoming steps list).
function ns.StepSummary(step, index, replaceNpcIdsFn)
    if not step then
        return "Step " .. tostring(index or 0)
    end
    if type(step.title) == "string" and step.title ~= "" then
        return (ns.FormatRXPText(step.title, replaceNpcIdsFn):gsub("[\r\n]+", " "))
    end
    local elements = step.elements
    if type(elements) == "table" then
        for i = 1, #elements do
            local el = elements[i]
            if el and not el.hideTooltip then
                local raw = el.text
                if type(raw) ~= "string" or raw == "" or raw == " " then
                    raw = el.rawtext or el.tooltipText
                end
                if type(raw) == "string" and raw ~= "" and raw ~= " " then
                    local formatted = ns.FormatRXPText(raw, replaceNpcIdsFn)
                    formatted = formatted:gsub("|T.-|t%s*", ""):gsub("[\r\n]+", " "):gsub("%s%s+", " ")
                    formatted = formatted:gsub("^%s+", ""):gsub("%s+$", "")
                    if formatted ~= "" then
                        return formatted
                    end
                end
            end
        end
    end
    return "Step " .. tostring(step.index or index or 0)
end

-- Determines whether a step element should be visible on the BestedXP card.
function ns.IsElementVisible(element, step)
    if not element then
        return false
    end
    if element.hideTooltip then
        return false
    end
    local text = element.text
    if type(text) ~= "string" or text == "" then
        return false
    end
    if step and (step.hidetip or step.hidewindow) then
        return false
    end
    return true
end

-- Computes step completion stats (done, total) ignoring textOnly/hidden lines.
function ns.StepProgress(step)
    local done, total = 0, 0
    if not step or type(step.elements) ~= "table" then
        return 0, 0
    end
    for i = 1, #step.elements do
        local el = step.elements[i]
        if el and not el.textOnly and not el.hideTooltip and el.text and el.text ~= "" then
            total = total + 1
            if el.completed or el.skip then
                done = done + 1
            end
        end
    end
    return done, total
end

-- Returns true if an upcoming step has meaningful visible content for the
-- preview list (filters out empty, level-gated, hidden, or skipped steps).
function ns.IsUpcomingStepVisible(step, playerLevel, stepSkip)
    if not step or step.hidetip or step.hidewindow or step.completed then
        return false
    end
    if stepSkip and step.index and stepSkip[step.index] then
        return false
    end
    if playerLevel and type(step.level) == "number" and step.level > playerLevel then
        return false
    end
    if type(step.title) == "string" and step.title ~= "" then
        return true
    end
    local elements = step.elements
    if type(elements) ~= "table" then
        return false
    end
    for i = 1, #elements do
        local el = elements[i]
        if el and not el.hideTooltip then
            local raw = el.text
            if type(raw) ~= "string" or raw == "" or raw == " " then
                raw = el.rawtext or el.tooltipText
            end
            if type(raw) == "string" and raw ~= "" and raw ~= " " then
                return true
            end
        end
    end
    return false
end

-- Sorts active steps into a caller-provided scratch array in ascending
-- step.index order (e.g. 31 above 32), preserving original order on ties.
local sortOrigIdx = {}
local function compareSteps(a, b)
    local ia = (a and a.index) or 999999
    local ib = (b and b.index) or 999999
    if ia ~= ib then
        return ia < ib
    end
    return (sortOrigIdx[a] or 0) < (sortOrigIdx[b] or 0)
end

function ns.SortActiveSteps(activeSteps, out)
    out = out or {}
    local n = 0
    if type(activeSteps) == "table" then
        for i = 1, #activeSteps do
            local st = activeSteps[i]
            if st and not st.hidetip and not st.hidewindow then
                n = n + 1
                out[n] = st
                sortOrigIdx[st] = i
            end
        end
    end
    for i = n + 1, #out do
        out[i] = nil
    end
    if n > 1 then
        table.sort(out, compareSteps)
    end
    for k in pairs(sortOrigIdx) do
        sortOrigIdx[k] = nil
    end
    return out, n
end

-- Converts any WoW anchor point into a top-anchored equivalent (TOPLEFT, TOP,
-- TOPRIGHT) for a frame of the given height so resizing height always grows
-- downward from a fixed header. Returns point, relPoint, x, y, changed.
local TOP_ANCHOR_MAP = {
    TOPLEFT = { point = "TOPLEFT", factor = 0 },
    TOP = { point = "TOP", factor = 0 },
    TOPRIGHT = { point = "TOPRIGHT", factor = 0 },
    LEFT = { point = "TOPLEFT", factor = 0.5 },
    CENTER = { point = "TOP", factor = 0.5 },
    RIGHT = { point = "TOPRIGHT", factor = 0.5 },
    BOTTOMLEFT = { point = "TOPLEFT", factor = 1 },
    BOTTOM = { point = "TOP", factor = 1 },
    BOTTOMRIGHT = { point = "TOPRIGHT", factor = 1 },
}

function ns.NormalizeTopAnchor(point, relPoint, x, y, height)
    local info = TOP_ANCHOR_MAP[point]
    local nx = math.floor((tonumber(x) or 0) + 0.5)
    local ny = tonumber(y) or 0
    if not info then
        return "TOPRIGHT", "TOPRIGHT", -32, -160, true
    end
    local nrp = relPoint or point
    if info.factor == 0 then
        return info.point, nrp, nx, math.floor(ny + 0.5), false
    end
    local h = tonumber(height) or 0
    return info.point, nrp, nx, math.floor(ny + (h * info.factor) + 0.5), true
end

-- Converts any WoW anchor point into a bottom-anchored equivalent (BOTTOMLEFT,
-- BOTTOM, BOTTOMRIGHT) for a frame of the given height so resizing height
-- always grows upward from a fixed bottom header. Returns point, relPoint, x, y, changed.
local BOTTOM_ANCHOR_MAP = {
    BOTTOMLEFT = { point = "BOTTOMLEFT", factor = 0 },
    BOTTOM = { point = "BOTTOM", factor = 0 },
    BOTTOMRIGHT = { point = "BOTTOMRIGHT", factor = 0 },
    LEFT = { point = "BOTTOMLEFT", factor = -0.5 },
    CENTER = { point = "BOTTOM", factor = -0.5 },
    RIGHT = { point = "BOTTOMRIGHT", factor = -0.5 },
    TOPLEFT = { point = "BOTTOMLEFT", factor = -1 },
    TOP = { point = "BOTTOM", factor = -1 },
    TOPRIGHT = { point = "BOTTOMRIGHT", factor = -1 },
}

function ns.NormalizeBottomAnchor(point, relPoint, x, y, height)
    local info = BOTTOM_ANCHOR_MAP[point]
    local nx = math.floor((tonumber(x) or 0) + 0.5)
    local ny = tonumber(y) or 0
    if not info then
        return "BOTTOMRIGHT", "BOTTOMRIGHT", -32, 160, true
    end
    local nrp = relPoint or point
    if info.factor == 0 then
        return info.point, nrp, nx, math.floor(ny + 0.5), false
    end
    local h = tonumber(height) or 0
    return info.point, nrp, nx, math.floor(ny + (h * info.factor) + 0.5), true
end

function ns.Print(msg)
    local line = "|cff5cc8ff" .. ns.TITLE .. "|r: " .. tostring(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    elseif print then
        print(line)
    end
end
