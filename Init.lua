local ADDON, ns = ...

ns.ADDON = ADDON
ns.TITLE = "BestedXP"
ns.VERSION = "0.2.1"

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

ns.FONT_MIN_SIZE = 9
ns.FONT_MAX_SIZE = 18
ns.FONT_DEFAULT_SIZE = 11

ns.PARTY_SIDE_MIN_WIDTH = 180
ns.PARTY_SIDE_MAX_WIDTH = 420
ns.PARTY_SIDE_DEFAULT_WIDTH = 228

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
    showPartySteps = true,
    partyMode = "minimal",
    partyPortraitSide = "left",
    progressBar = true,
    stepSound = false,
    replaceQuestTracker = false,
    width = ns.CARD_DEFAULT_WIDTH,
    maxHeight = ns.CARD_DEFAULT_MAX_HEIGHT,
    partySideWidth = ns.PARTY_SIDE_DEFAULT_WIDTH,
    fontSize = ns.FONT_DEFAULT_SIZE,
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

function ns.NormalizePartyMode(mode)
    if mode == "tabs" then
        return "tabs"
    end
    return "minimal"
end

function ns.NormalizePartyPortraitSide(side)
    if side == "right" then
        return "right"
    end
    return "left"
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
    dst.partySideWidth = clamp(tonumber(dst.partySideWidth) or ns.PARTY_SIDE_DEFAULT_WIDTH, ns.PARTY_SIDE_MIN_WIDTH, ns.PARTY_SIDE_MAX_WIDTH)
    dst.partyMode = ns.NormalizePartyMode(dst.partyMode)
    dst.partyPortraitSide = ns.NormalizePartyPortraitSide(dst.partyPortraitSide)
    dst.fontSize = clamp(math.floor((tonumber(dst.fontSize) or ns.FONT_DEFAULT_SIZE) + 0.5), ns.FONT_MIN_SIZE, ns.FONT_MAX_SIZE)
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

-- Extracts the primary (current non-sticky) step index, title, and
-- class-independent stepId from a decoded RXP V2 party activeSteps payload.
function ns.PartyPrimaryStep(steps)
    if type(steps) ~= "table" or #steps == 0 then
        return nil, nil, nil
    end
    local bestNonSticky, bestNonStickyIdx = nil, -1
    local bestAny, bestAnyIdx = nil, -1
    for i = 1, #steps do
        local st = steps[i]
        if type(st) == "table" and not st.hidewindow and not st.hidetip then
            local idx = tonumber(st.index)
            if idx then
                if idx >= bestAnyIdx then
                    bestAnyIdx = idx
                    bestAny = st
                end
                if not st.sticky and idx >= bestNonStickyIdx then
                    bestNonStickyIdx = idx
                    bestNonSticky = st
                end
            elseif not bestAny then
                bestAny = st
            end
        end
    end
    local chosen = bestNonSticky or bestAny
    if not chosen then
        return nil, nil, nil
    end
    local title = type(chosen.title) == "string" and chosen.title ~= "" and chosen.title or nil
    local stepId = (type(chosen.stepId) == "number" or type(chosen.stepId) == "string") and chosen.stepId or nil
    return tonumber(chosen.index), title, stepId
end

-- Formats a newline-delimited RXP text string, cleaning tokens/NPC IDs and
-- dropping blank lines.
function ns.FormatMultilineRXPText(raw, replaceNpcIdsFn)
    if type(raw) ~= "string" or raw == "" then
        return ""
    end
    local lines = {}
    for line in (raw .. "\n"):gmatch("(.-)\n") do
        local cleaned = ns.FormatRXPText(line, replaceNpcIdsFn)
        if cleaned ~= "" then
            lines[#lines + 1] = cleaned
        end
    end
    return table.concat(lines, "\n")
end

-- Formats a teammate's decoded active steps into a clean read-only text block.
function ns.FormatPartyStepText(steps, replaceNpcIdsFn)
    if type(steps) ~= "table" or #steps == 0 then
        return ""
    end
    local blocks = {}
    local visibleCount = 0
    for i = 1, #steps do
        local st = steps[i]
        if type(st) == "table" and not st.hidewindow and not st.hidetip then
            visibleCount = visibleCount + 1
        end
    end
    for i = 1, #steps do
        local st = steps[i]
        if type(st) == "table" and not st.hidewindow and not st.hidetip then
            local body = ns.FormatMultilineRXPText(st.text, replaceNpcIdsFn)
            if visibleCount > 1 then
                local hdr = (type(st.title) == "string" and st.title ~= "" and ns.FormatRXPText(st.title, replaceNpcIdsFn))
                    or (st.index and ("Step " .. tostring(st.index)))
                    or nil
                if hdr and body ~= "" then
                    blocks[#blocks + 1] = "|cff8899aa" .. hdr .. "|r\n" .. body
                elseif body ~= "" then
                    blocks[#blocks + 1] = body
                elseif hdr then
                    blocks[#blocks + 1] = "|cff8899aa" .. hdr .. "|r"
                end
            elseif body ~= "" then
                blocks[#blocks + 1] = body
            end
        end
    end
    return table.concat(blocks, "\n\n")
end

-- Determines whether a party member appears to be on the same guide as the player.
function ns.IsPartyMemberSameGuide(member, currentGuide)
    if not (member and currentGuide) then
        return false
    end
    local myName = currentGuide.name
    if type(member.guideName) == "string" and member.guideName ~= "" and type(myName) == "string" and myName ~= "" then
        return member.guideName == myName
    end
    local idx = member.primaryStep
    local steps = currentGuide.steps
    if type(idx) ~= "number" or type(steps) ~= "table" or idx < 1 or idx > #steps then
        return false
    end
    local localStep = steps[idx]
    if not localStep then
        return false
    end
    if type(member.primaryTitle) == "string" and member.primaryTitle ~= ""
        and type(localStep.title) == "string" and localStep.title ~= ""
        and member.primaryTitle ~= localStep.title
    then
        return false
    end
    return true
end

-- Resolves a party member's step into the player's local guide step index.
-- Uses RXP's class-independent `stepId` (`linenumber + guide.guideId`) first so
-- two classes with different step numbering (e.g. Druid step 77 vs Priest step
-- 80) map to the exact same step, with nearest-stepId interpolation when a
-- teammate is momentarily on a class-only step filtered out of the player's log.
function ns.ResolvePartyStepIndex(member, currentGuide)
    if not (member and currentGuide) then
        return nil, false
    end
    local myName = currentGuide.name
    local hasGuideNames = type(member.guideName) == "string" and member.guideName ~= ""
        and type(myName) == "string" and myName ~= ""
    if hasGuideNames and member.guideName ~= myName then
        return nil, false
    end

    local steps = currentGuide.steps
    local stepId = member.primaryStepId
    if stepId ~= nil then
        -- 1. Fast O(1) lookup via RXP's guide.stepIds map
        if type(currentGuide.stepIds) == "table" then
            local mapped = currentGuide.stepIds[stepId]
            if type(mapped) == "number" and mapped >= 1 then
                return mapped, true
            end
        end
        -- 2. Scan guide.steps for exact stepId match (or nearest numeric stepId
        --    when teammate is on a class-only step between two shared steps)
        if type(steps) == "table" and #steps > 0 then
            local firstId, lastId = nil, nil
            local nearestIdx, nearestDist = nil, nil
            local isNum = type(stepId) == "number"
            for i = 1, #steps do
                local st = steps[i]
                local sid = st and st.stepId
                if sid == stepId then
                    return i, true
                end
                if isNum and type(sid) == "number" then
                    if not firstId or sid < firstId then firstId = sid end
                    if not lastId or sid > lastId then lastId = sid end
                    local dist = math.abs(sid - stepId)
                    if not nearestDist or dist < nearestDist then
                        nearestDist = dist
                        nearestIdx = i
                    end
                end
            end
            if nearestIdx and firstId and lastId then
                local withinGuideSpan = stepId >= firstId and stepId <= lastId
                local sameNamed = hasGuideNames and member.guideName == myName
                if withinGuideSpan or (sameNamed and nearestDist <= 500) then
                    return nearestIdx, true
                end
            end
        end
    end

    -- 3. Fallback to raw step.index when stepId isn't available
    if ns.IsPartyMemberSameGuide(member, currentGuide) and type(member.primaryStep) == "number" then
        return member.primaryStep, true
    end
    return nil, false
end

-- Formats a compact status badge string for an off-card teammate pill.
function ns.PartyOffCardStatus(member, currentStep, sameGuide, resolvedStep)
    local stepIdx = resolvedStep or (member and member.primaryStep)
    if not sameGuide then
        return stepIdx and ("Step " .. tostring(stepIdx) .. " (Other)") or "Other guide"
    end
    if not stepIdx then
        return "In party"
    end
    local delta = stepIdx - (tonumber(currentStep) or 1)
    if delta < 0 then
        return string.format("Step %d (%d)", stepIdx, delta)
    elseif delta > 0 then
        return string.format("Step %d (+%d)", stepIdx, delta)
    end
    return string.format("Step %d", stepIdx)
end

-- Partitions party members into top off-card pills (behind minActiveIdx or on
-- another guide) vs same-guide candidates bucketed by resolved local step index.
-- Reuses caller-provided scratch tables to avoid steady-state allocations.
function ns.PartitionPartyMembers(members, memberCount, currentGuide, currentStep, minActiveIdx, outTop, outSame, outByStep, outActiveNames)
    outTop = outTop or {}
    outSame = outSame or {}
    outByStep = outByStep or {}
    for k, list in pairs(outByStep) do
        for i = 1, #list do list[i] = nil end
        outByStep[k] = nil
    end
    if outActiveNames then
        for k in pairs(outActiveNames) do outActiveNames[k] = nil end
    end
    local topCount, sameCount = 0, 0
    local n = memberCount or (type(members) == "table" and #members or 0)
    local cur = tonumber(currentStep) or 1
    local minIdx = tonumber(minActiveIdx) or cur

    for i = 1, n do
        local m = members[i]
        if m then
            if outActiveNames and m.shortName then
                outActiveNames[m.shortName] = true
            end
            local localIdx, same = ns.ResolvePartyStepIndex(m, currentGuide)
            m.resolvedStep = localIdx
            if (not same) or (not localIdx) or (localIdx < minIdx) then
                topCount = topCount + 1
                local slot = outTop[topCount]
                if not slot then
                    slot = {}
                    outTop[topCount] = slot
                end
                slot.member = m
                slot.sameGuide = same
                slot.statusText = ns.PartyOffCardStatus(m, cur, same, localIdx)
            else
                sameCount = sameCount + 1
                outSame[sameCount] = m
                local bucket = outByStep[localIdx]
                if not bucket then
                    bucket = {}
                    outByStep[localIdx] = bucket
                end
                bucket[#bucket + 1] = m
            end
        end
    end
    for i = topCount + 1, #outTop do outTop[i] = nil end
    for i = sameCount + 1, #outSame do outSame[i] = nil end
    return topCount, sameCount
end

function ns.Print(msg)
    local line = "|cff5cc8ff" .. ns.TITLE .. "|r: " .. tostring(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(line)
    elseif print then
        print(line)
    end
end
