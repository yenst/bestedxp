-- Pure Lua 5.1 unit tests for BestedXP (no WoW UI dependencies).
local ns = {}
local chunk = assert(loadfile("Init.lua"))
chunk("BestedXP", ns)

local passed = 0
local function check(cond, msg)
    if not cond then
        error("FAIL: " .. tostring(msg), 2)
    end
    passed = passed + 1
end

-- 1. ApplyDefaults & clamping
local db = ns.ApplyDefaults({ width = 9999, maxHeight = 10, itemSize = 5, arrowScale = 9.0, killModules = { tips = false } })
check(db.width == ns.CARD_MAX_WIDTH, "width clamped to max")
check(db.maxHeight == ns.CARD_MIN_HEIGHT, "maxHeight clamped to min")
check(db.itemSize == ns.ITEM_MIN_SIZE, "itemSize clamped to min")
check(db.arrowScale == ns.ARROW_MAX_SCALE, "arrowScale clamped to max")
check(db.killModules.targeting == true, "default nested killModules preserved")
check(db.killModules.tips == false, "user nested killModules override preserved")
check(db.killModules.width == nil and db.killModules.maxHeight == nil, "ApplyDefaults does not pollute killModules with top-level clamps")
check(db.showUpcoming == true and db.showItems == true and db.showArrow == true, "default toggles set")
check(db.expandUpwards == false, "expandUpwards defaults to false")

-- 2. FormatRXPText token replacement, inline NPC ID stripping, and caching
local raw = "  Kill |cRXP_ENEMY_Skypriest Aanders::256966|r and talk to npc:Deputy Willem:823  "
local out1 = ns.FormatRXPText(raw)
check(out1 == "Kill |cFFFF6B57Skypriest Aanders|r and talk to Deputy Willem", "tokens & NPC IDs cleaned: " .. out1)

-- Non-English locale delegates to replaceNpcIdsFn and caches result
local npcCalls = 0
local function fakeReplaceNpc(s)
    npcCalls = npcCalls + 1
    return s:gsub("Prideclaws::251245", "Stolzklauen")
end
_G.GetLocale = function() return "deDE" end
local rawDe = "Kill |cRXP_ENEMY_Prideclaws::251245|r"
local outDe1 = ns.FormatRXPText(rawDe, fakeReplaceNpc)
check(outDe1 == "Kill |cFFFF6B57Stolzklauen|r" and npcCalls == 1, "non-English delegates to replaceNpcIdsFn: " .. outDe1)
local outDe2 = ns.FormatRXPText(rawDe, fakeReplaceNpc)
check(outDe2 == outDe1 and npcCalls == 1, "second FormatRXPText hit cache")
ns.ClearTextCache()
local outDe3 = ns.FormatRXPText(rawDe, fakeReplaceNpc)
check(outDe3 == outDe1 and npcCalls == 2, "ClearTextCache invalidated cache")
_G.GetLocale = nil

-- 3. AngleDelta wraparound
local eps = 1e-6
check(math.abs(ns.AngleDelta(0.1, math.pi * 2 - 0.1) - 0.2) < eps, "AngleDelta wraps across 2*pi")
check(math.abs(ns.AngleDelta(0, math.pi) - math.pi) < eps, "AngleDelta half-turn")
check(math.abs(ns.AngleDelta(1.5, 1.5)) < eps, "AngleDelta zero for equal angles")

-- 4. StepSummary, IsElementVisible, StepProgress
local step = {
    index = 7,
    elements = {
        { text = "|T123:0|t Talk to |cRXP_FRIENDLY_Marshal McBride|r", textOnly = true },
        { text = "Accept A Threat Within", completed = true },
        { text = "Kill 8 Kobolds", completed = false, skip = false },
        { text = "Hidden line", hideTooltip = true },
        { text = "" },
    },
}
check(ns.StepSummary(step, 7) == "Talk to |cFF3EE07AMarshal McBride|r", "StepSummary strips inline texture and formats tokens")
check(ns.IsElementVisible(step.elements[2], step) == true, "normal element visible")
check(ns.IsElementVisible(step.elements[4], step) == false, "hideTooltip element hidden")
check(ns.IsElementVisible(step.elements[5], step) == false, "empty element hidden")
local done, total = ns.StepProgress(step)
check(done == 1 and total == 2, "StepProgress counts only checkable visible elements: " .. done .. "/" .. total)

-- Inactive step falling back to rawtext/tooltipText and collapsing newlines
local rawStep = {
    index = 178,
    elements = {
        { hideTooltip = true, text = "skip me" },
        { rawtext = "Jump off tower\nand use |T132845:0|t[Walk on Air]" },
    },
}
check(ns.StepSummary(rawStep, 178) == "Jump off tower and use [Walk on Air]", "StepSummary reads rawtext and collapses newlines")

-- 5. Secret Values guard
_G.issecretvalue = function(v) return v == "SECRET_SENTINEL" end
check(ns.IsSecret("SECRET_SENTINEL") == true, "IsSecret detects secret value")
check(ns.SafeString("SECRET_SENTINEL") == nil, "SafeString returns nil on secret")
check(ns.SafeString("normal") == "normal", "SafeString returns plain string")
_G.issecretvalue = nil

-- 6. SortActiveSteps renders sticky/active steps in ascending step order (31 above 32)
local s32 = { index = 32, sticky = true }
local s31 = { index = 31, sticky = true }
local s33 = { index = 33, sticky = false }
local sHidden = { index = 30, hidetip = true }
local sHideWin = { index = 34, hidewindow = true, elements = { { text = "1" } } }
local ordered, cnt = ns.SortActiveSteps({ s32, sHidden, sHideWin, s33, s31 }, {})
check(cnt == 3 and ordered[1] == s31 and ordered[2] == s32 and ordered[3] == s33,
    "SortActiveSteps sorts ascending (31 -> 32 -> 33) and omits hidetip/hidewindow")

-- 7. IsUpcomingStepVisible filters empty, hidden, completed, skipped, and high-level steps
check(ns.IsUpcomingStepVisible({ index = 5, elements = { { text = "Accept Quest" } } }, 10, {}) == true, "normal upcoming step visible")
check(ns.IsUpcomingStepVisible({ index = 5, level = 20, elements = { { text = "Too high" } } }, 10, {}) == false, "level-gated upcoming step hidden")
check(ns.IsUpcomingStepVisible({ index = 5, elements = { { text = "Skipped" } } }, 10, { [5] = true }) == false, "stepSkip upcoming step hidden")
check(ns.IsUpcomingStepVisible({ index = 5, elements = { { hideTooltip = true, text = "Hidden" } } }, 10, {}) == false, "empty/hidden-only upcoming step hidden")
check(ns.IsUpcomingStepVisible({ index = 5, elements = { { rawtext = "Fallback raw" } } }, 10, {}) == true, "rawtext upcoming step visible")
check(ns.IsUpcomingStepVisible({ index = 39, hidewindow = true, elements = { { text = "1" } } }, 10, {}) == false, "hidewindow (#hidewindow +1) step hidden from upcoming list")

-- 8. NormalizeTopAnchor converts CENTER/LEFT/RIGHT/BOTTOM* into TOP* anchors
local p, rp, x, y, changed = ns.NormalizeTopAnchor("CENTER", "CENTER", 500, 100, 420)
check(p == "TOP" and rp == "CENTER" and x == 500 and y == 310 and changed == true, "CENTER converts to TOP shifted by +H/2")
p, rp, x, y, changed = ns.NormalizeTopAnchor("LEFT", "LEFT", 40, -20, 300)
check(p == "TOPLEFT" and rp == "LEFT" and x == 40 and y == 130 and changed == true, "LEFT converts to TOPLEFT shifted by +H/2")
p, rp, x, y, changed = ns.NormalizeTopAnchor("BOTTOMRIGHT", "BOTTOMRIGHT", -32, 80, 400)
check(p == "TOPRIGHT" and rp == "BOTTOMRIGHT" and x == -32 and y == 480 and changed == true, "BOTTOMRIGHT converts to TOPRIGHT shifted by +H")
p, rp, x, y, changed = ns.NormalizeTopAnchor("TOPRIGHT", "TOPRIGHT", -32, -160, 400)
check(p == "TOPRIGHT" and rp == "TOPRIGHT" and x == -32 and y == -160 and changed == false, "TOPRIGHT stays unchanged")
p, rp, x, y, changed = ns.NormalizeTopAnchor("TOP", "CENTER", 500, 310, 120)
check(p == "TOP" and rp == "CENTER" and x == 500 and y == 310 and changed == false, "TOP stays unchanged regardless of height")

-- 9. NormalizeBottomAnchor converts CENTER/LEFT/RIGHT/TOP* into BOTTOM* anchors
p, rp, x, y, changed = ns.NormalizeBottomAnchor("CENTER", "CENTER", 500, 100, 420)
check(p == "BOTTOM" and rp == "CENTER" and x == 500 and y == -110 and changed == true, "CENTER converts to BOTTOM shifted by -H/2")
p, rp, x, y, changed = ns.NormalizeBottomAnchor("LEFT", "LEFT", 40, -20, 300)
check(p == "BOTTOMLEFT" and rp == "LEFT" and x == 40 and y == -170 and changed == true, "LEFT converts to BOTTOMLEFT shifted by -H/2")
p, rp, x, y, changed = ns.NormalizeBottomAnchor("TOPRIGHT", "TOPRIGHT", -32, -160, 400)
check(p == "BOTTOMRIGHT" and rp == "TOPRIGHT" and x == -32 and y == -560 and changed == true, "TOPRIGHT converts to BOTTOMRIGHT shifted by -H")
p, rp, x, y, changed = ns.NormalizeBottomAnchor("BOTTOMRIGHT", "BOTTOMRIGHT", -32, 160, 400)
check(p == "BOTTOMRIGHT" and rp == "BOTTOMRIGHT" and x == -32 and y == 160 and changed == false, "BOTTOMRIGHT stays unchanged")
p, rp, x, y, changed = ns.NormalizeBottomAnchor("BOTTOM", "CENTER", 500, -110, 120)
check(p == "BOTTOM" and rp == "CENTER" and x == 500 and y == -110 and changed == false, "BOTTOM stays unchanged regardless of height")
-- Round-trip TOP <-> BOTTOM preserves exact coordinates
local bp, brp, bx, by = ns.NormalizeBottomAnchor("TOPRIGHT", "TOPRIGHT", -32, -160, 300)
local tp, trp, tx, ty = ns.NormalizeTopAnchor(bp, brp, bx, by, 300)
check(tp == "TOPRIGHT" and trp == "TOPRIGHT" and tx == -32 and ty == -160, "TOP -> BOTTOM -> TOP round-trip preserves exact position")

print(string.format("unit tests OK (%d assertions)", passed))
