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
check(db.arrowStyle == "dynamic" and ns.ApplyDefaults({ arrowStyle = "unexpected" }).arrowStyle == "dynamic",
    "existing profiles and unknown styles use the original dynamic arrow")
for _, style in ipairs({ "fixed", "rxp" }) do
    check(ns.ApplyDefaults({ arrowStyle = style }).arrowStyle == style, style .. " arrow survives reload")
end
check(db.killModules.targeting == true, "default nested killModules preserved")
check(db.killModules.tips == false, "user nested killModules override preserved")
check(db.killModules.width == nil and db.killModules.maxHeight == nil, "ApplyDefaults does not pollute killModules with top-level clamps")
check(db.showUpcoming == true and db.showItems == true and db.showArrow == true and db.showPartySteps == true, "default toggles set")
check(db.partyMode == "minimal" and db.partyPortraitSide == "left", "party mode & portrait side defaults set")
check(ns.NormalizePartyMode("tabs") == "tabs" and ns.NormalizePartyMode("minimal") == "minimal" and ns.NormalizePartyMode("bogus") == "minimal", "NormalizePartyMode validates mode")
check(ns.NormalizePartyPortraitSide("right") == "right" and ns.NormalizePartyPortraitSide("left") == "left" and ns.NormalizePartyPortraitSide("top") == "left", "NormalizePartyPortraitSide validates side")
local dbTabs = ns.ApplyDefaults({ partyMode = "tabs", partyPortraitSide = "right", partySideWidth = 9999, fontSize = 99 })
check(dbTabs.partyMode == "tabs" and dbTabs.partyPortraitSide == "right", "partyMode & partyPortraitSide preserved")
check(db.partySideWidth == ns.PARTY_SIDE_DEFAULT_WIDTH and dbTabs.partySideWidth == ns.PARTY_SIDE_MAX_WIDTH, "partySideWidth defaults and clamps cleanly")
check(db.partyMatchWidth and ns.ApplyDefaults({ width = 490, partySideWidth = 228 }).partyMatchWidth,
    "new and legacy default pop-outs follow the main card")
check(not ns.ApplyDefaults({ partySideWidth = 280 }).partyMatchWidth, "existing custom pop-out widths stay independent")
check(not ns.ApplyDefaults({ partySideWidth = 228, partyMatchWidth = false }).partyMatchWidth,
    "explicit independent width survives reload even at the legacy default")
check(ns.ApplyDefaults({ partySideWidth = 280, partyMatchWidth = true }).partyMatchWidth,
    "relinking preserves the user's choice on reload")
check(db.fontSize == ns.FONT_DEFAULT_SIZE and dbTabs.fontSize == ns.FONT_MAX_SIZE, "fontSize defaults and clamps cleanly")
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

-- 6b. FindAdjacentStep skips sticky, hidewindow, hidetip, and level-gated steps
local navSteps = {
    { index = 1 },
    { index = 2, sticky = true },
    { index = 3, hidewindow = true },
    { index = 4, level = 60 },
    { index = 5 },
    { index = 6, hidetip = true },
    { index = 7 },
}
check(ns.FindAdjacentStep(navSteps, 7, -1, 50) == 5, "FindAdjacentStep(-1) skips hidetip step 6 and lands on 5")
check(ns.FindAdjacentStep(navSteps, 5, -1, 50) == 1, "FindAdjacentStep(-1) skips level-gated 4, hidewindow 3, sticky 2 and lands on 1")
check(ns.FindAdjacentStep(navSteps, 1, 1, 50) == 5, "FindAdjacentStep(+1) skips sticky/hidewindow/level-gated forward to 5")
check(ns.FindAdjacentStep(navSteps, 5, -1, 60) == 4, "FindAdjacentStep(-1) allows step 4 when player meets level requirement")
check(ns.FindAdjacentStep(navSteps, 1, -1, 50) == 1, "FindAdjacentStep clamps at step 1")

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

-- 10. Party step helpers: PartyPrimaryStep, FormatPartyStepText, IsPartyMemberSameGuide, ClassifyPartyMembers
local pSteps = {
    { index = 12, stepId = 50120, sticky = true, title = "Sticky Grind", text = "Kill |cRXP_ENEMY_Defias::99|r (4/8)" },
    { index = 14, stepId = 50140, sticky = false, title = "Westfall", text = "  Loot |cRXP_LOOT_Bandana|r (5/8)\n  Talk to |cRXP_FRIENDLY_Gryan|r" },
    { index = 15, stepId = 50150, hidewindow = true, text = "hidden" },
}
local pIdx, pTitle, pStepId = ns.PartyPrimaryStep(pSteps)
check(pIdx == 14 and pTitle == "Westfall" and pStepId == 50140, "PartyPrimaryStep picks highest non-sticky visible step and stepId")

local stickyOnlyIdx = ns.PartyPrimaryStep({ { index = 8, sticky = true }, { index = 11, sticky = true } })
check(stickyOnlyIdx == 11, "PartyPrimaryStep falls back to highest sticky step when no non-sticky step exists")

local formattedSingle = ns.FormatPartyStepText({ pSteps[2] })
check(formattedSingle == "Loot |cFF38D4E8Bandana|r (5/8)\nTalk to |cFF3EE07AGryan|r", "FormatPartyStepText cleans tokens and whitespace for single step")
local formattedMulti = ns.FormatPartyStepText(pSteps)
check(formattedMulti:find("Sticky Grind", 1, true) ~= nil and formattedMulti:find("Westfall", 1, true) ~= nil and not formattedMulti:find("hidden", 1, true),
    "FormatPartyStepText includes headers for multi-step payload and omits hidewindow steps")

do
    local hint = "Finish killing the Dalaran Humanoids. Loot them for their Worn Stone Tokens."
    local warning = "Be careful of Dalaran Shield Guards' glowing |cRXP_WARN_Violent Shield|r buff."
    local icon = "|TInterface/GossipFrame/HealerGossipIcon:0|t"
    local step = { index = 50, stepId = 12350, elements = {
        { text = hint, textOnly = true },
        { text = "Hidden", hideTooltip = true },
        { text = "7/10 Worn Stone Token", tag = "complete" },
    } }
    local state = { guide = { name = "31-32 Hillsbrad" }, activeSteps = { step }, rxp = { icons = { complete = icon } } }
    local raw = "   " .. hint .. "\n   " .. warning .. "\n   " .. icon .. "3/10 Worn Stone Token"
    local remote = { index = 53, stepId = 12350, text = raw }
    local rows = ns.SharedPartyRows(remote, nil, state)
    check(rows and #rows == 2 and rows[1].text == hint and rows[1].textOnly,
        "exact active step filters sender-only warning across class index drift")
    check(rows[2].text == icon .. " 3/10 Worn Stone Token" and not rows[2].textOnly,
        "objective keeps teammate count with matching icon spacing")
    check(ns.FormatPartyStepText({ remote }, nil, state.guide.name, state) == hint .. "\n" .. rows[2].text,
        "tooltip uses the same filtered rows")
    check(remote.text == raw and step.elements[3].text == "7/10 Worn Stone Token", "both original steps untouched")
    check(not ns.SharedPartyRows(remote, "Another guide", state), "conflicting guide keeps original text")
    remote.stepId = 12351
    check(not ns.SharedPartyRows(remote, nil, state), "nearest step never substitutes its text")
    remote.stepId, remote.index = nil, 50
    check(not ns.SharedPartyRows(remote, nil, state), "raw step number alone cannot filter party text")
    remote.stepId = 12350
    remote.text = raw:gsub("3/10", "3/12")
    check(not ns.SharedPartyRows(remote, nil, state), "objective totals must agree")
    remote.text = raw .. "\n4/5 Another item"
    check(not ns.SharedPartyRows(remote, nil, state), "extra teammate progress keeps full block")
    remote.text = raw .. "\n" .. icon .. "Turn in a different quest"
    check(not ns.SharedPartyRows(remote, nil, state), "extra action keeps full block")
    remote.text = raw .. "\n1/10 Worn Stone Token"
    check(not ns.SharedPartyRows(remote, nil, state), "duplicate objective labels are ambiguous")
    remote.text = raw .. "\nKobolds slain: 4/6"
    step.elements[4] = { text = "Kobolds slain: 1/6" }
    rows = ns.SharedPartyRows(remote, nil, state)
    check(rows and #rows == 3 and rows[3].text == "Kobolds slain: 4/6", "multiple objective counts remain independent")
    state.activeSteps = {}
    check(not ns.SharedPartyRows(remote, nil, state), "inactive step keeps full remote text")
end

local testGuide = {
    name = "10-14 Westfall",
    stepIds = { [10010] = 1, [10020] = 2, [10030] = 3, [10040] = 4, [10050] = 5, [10060] = 6, [10070] = 7, [10080] = 8, [10090] = 9 },
    steps = {
        { index = 1, stepId = 10010, title = "A" },
        { index = 2, stepId = 10020, title = "B" },
        { index = 3, stepId = 10030, title = "C" },
        { index = 4, stepId = 10040, title = "D" },
        { index = 5, stepId = 10050, title = "E" },
        { index = 6, stepId = 10060, title = "F" },
        { index = 7, stepId = 10070, title = "G" },
        { index = 8, stepId = 10080, title = "H" },
        { index = 9, stepId = 10090, title = "I" },
    },
}
check(ns.IsPartyMemberSameGuide({ guideName = "10-14 Westfall", primaryStep = 5 }, testGuide) == true, "Same guideName matches")
check(ns.IsPartyMemberSameGuide({ guideName = "1-6 Elwynn", primaryStep = 5 }, testGuide) == false, "Different guideName rejected")
check(ns.IsPartyMemberSameGuide({ primaryStep = 5, primaryTitle = "E" }, testGuide) == true, "Missing guideName matches when step title agrees")
check(ns.IsPartyMemberSameGuide({ primaryStep = 5, primaryTitle = "Unrelated Step" }, testGuide) == false, "Missing guideName rejected on conflicting step title")
check(ns.IsPartyMemberSameGuide({ primaryStep = 99 }, testGuide) == false, "Out-of-range step rejected")

-- Class-independent stepId resolution: Priest on raw step 80 with stepId 10050 maps to Druid's local step 5!
local mappedIdx, mappedSame = ns.ResolvePartyStepIndex({ guideName = "10-14 Westfall", primaryStep = 80, primaryStepId = 10050 }, testGuide)
check(mappedIdx == 5 and mappedSame == true, "ResolvePartyStepIndex maps class-drifted raw step 80 via stepId to local step 5")
-- Class-only step between shared steps (stepId 10053 between 10050 and 10060) interpolates to nearest local step (5)
local interpIdx, interpSame = ns.ResolvePartyStepIndex({ guideName = "10-14 Westfall", primaryStep = 81, primaryStepId = 10053 }, testGuide)
check(interpIdx == 5 and interpSame == true, "ResolvePartyStepIndex interpolates class-only stepId to nearest local step")
-- Different guide name rejected even if step index matches
local diffIdx, diffSame = ns.ResolvePartyStepIndex({ guideName = "1-6 Elwynn", primaryStep = 5, primaryStepId = 99999 }, testGuide)
check(diffIdx == nil and diffSame == false, "ResolvePartyStepIndex rejects different guideName")

local topOut, sameOut, byStepOut, activeNamesOut = {}, {}, {}, {}
local topCnt, sameCnt = ns.PartitionPartyMembers({
    { shortName = "PriestDrift", guideName = "10-14 Westfall", primaryStep = 80, primaryStepId = 10050 },
    { shortName = "Behind", guideName = "10-14 Westfall", primaryStep = 2, primaryStepId = 10020 },
    { shortName = "FarAhead", guideName = "10-14 Westfall", primaryStep = 12, primaryStepId = 10090 },
    { shortName = "Other", guideName = "1-6 Elwynn", primaryStep = 5 },
}, 4, testGuide, 5, 5, topOut, sameOut, byStepOut, activeNamesOut)
check(topCnt == 2 and sameCnt == 2, "PartitionPartyMembers splits top off-card vs same-guide candidates")
check(byStepOut[5] and #byStepOut[5] == 1 and byStepOut[5][1].shortName == "PriestDrift", "Class-drifted Priest (raw 80 -> local 5) bucketed under step 5")
check(byStepOut[9] and #byStepOut[9] == 1 and byStepOut[9][1].shortName == "FarAhead", "Class-drifted ahead teammate (raw 12 -> local 9) bucketed under step 9")
check(topOut[1].statusText == "Step 2 (-3)" and topOut[2].statusText == "Step 5 (Other)",
    "Top off-card status strings formatted cleanly")
check(ns.PartyOffCardStatus({ primaryStep = 12 }, 5, true, 9) == "Step 9 (+4)", "PartyOffCardStatus formats positive step delta using resolved local step")
check(ns.FormatMultilineRXPText("  Line 1  \n\n  |cRXP_ENEMY_Mob::12|r  ") == "Line 1\n|cFFFF6B57Mob|r",
    "FormatMultilineRXPText drops blank lines and cleans tokens")
check(activeNamesOut.PriestDrift and activeNamesOut.Behind and activeNamesOut.FarAhead and activeNamesOut.Other,
    "PartitionPartyMembers populates activeNames set")

-- 11. Guide Importer pure-Lua helpers (paste buffer, envelope, RC4, zlib header, Adler-32, null split)
local pb = ns.CreatePasteBuffer(64)
local samplePaste = string.rep("AbCd1234", 30) .. "XYZ" -- 243 bytes across 4 chunks
for i = 1, #samplePaste do
    pb:Push(samplePaste:sub(i, i))
end
check(pb:Length() == #samplePaste, "CreatePasteBuffer tracks exact byte length")
local flushed = pb:Flush()
check(flushed == samplePaste, "CreatePasteBuffer Flush reassembles exact multi-chunk string")
check(pb:Length() == 0 and pb:Flush() == "", "CreatePasteBuffer resets after Flush")
pb:Push("abc")
pb:Reset()
check(pb:Length() == 0 and pb:Flush() == "", "CreatePasteBuffer Reset clears buffered data")

local envStr, envGuides, envVer = ns.ParseImportEnvelope("  \n221|2052865974:AAAA%|40000\r\n  ", 40000)
check(envStr == "221|2052865974:AAAA%|40000" and envGuides == 221 and envVer == 40000,
    "ParseImportEnvelope trims noise and extracts guide count and version")
local negStr, negGuides = ns.ParseImportEnvelope("12|-12345:BBBB%|40000", 40000)
check(negStr ~= nil and negGuides == 12, "ParseImportEnvelope accepts negative hash")
local badVer, badVerErr = ns.ParseImportEnvelope("5|123:AAAA%|30000", 40000)
check(badVer == nil and badVerErr:find("Incompatible guide", 1, true) ~= nil, "ParseImportEnvelope rejects older version")
local badEnv = ns.ParseImportEnvelope("not-a-valid-guide")
check(badEnv == nil, "ParseImportEnvelope rejects malformed input")

local segs = ns.ExtractImportSegments("2|111:QWJD%|222:REVG%|40000")
check(#segs == 2 and segs[1].hash == 111 and segs[1].mode == 58 and segs[1].content == "QWJD"
    and segs[2].hash == 222 and segs[2].content == "REVG",
    "ExtractImportSegments extracts all segments cleanly")

-- Adler-32 RFC 1950 test vector ("Wikipedia" == 0x11E60398) + chunked large payload
check(ns.Adler32Chunked("") == 1, "Adler32Chunked empty string == 1")
check(ns.Adler32Chunked("Wikipedia") == 0x11E60398, "Adler32Chunked matches RFC 1950 vector for 'Wikipedia'")
local bigStr = string.rep("RestedXP Guide Step Line 1234567890\n", 1200) -- ~43 KB
local a32Yields = 0
local a32Chunked = ns.Adler32Chunked(bigStr, function() a32Yields = a32Yields + 1 end, 8192)
local a32Single = ns.Adler32Chunked(bigStr)
check(a32Chunked == a32Single and a32Yields >= 4, "Adler32Chunked matches single-pass and yields per chunk")

-- RC4 symmetry & non-mutation of keyS (tests both 8-byte unrolled loop & tail)
local keyS = {}
for i = 0, 255 do keyS[i] = (i * 17 + 43) % 256 end
local keyCopy = {}
for i = 0, 255 do keyCopy[i] = keyS[i] end
local plain = string.rep("Hello Forever Leveling Guide! ", 17) .. "tail!" -- 515 bytes (non-multiple of 8 & chunk)
local rc4Yields = 0
local cipher = ns.RC4DecryptChunked(plain, keyS, function() rc4Yields = rc4Yields + 1 end, 128)
check(cipher ~= plain and #cipher == #plain and rc4Yields >= 4, "RC4DecryptChunked encrypts and yields per chunk")
local roundtrip = ns.RC4DecryptChunked(cipher, keyS, nil, 128)
check(roundtrip == plain, "RC4DecryptChunked round-trips symmetrically")
local keyUnchanged = true
for i = 0, 255 do
    if keyS[i] ~= keyCopy[i] then keyUnchanged = false; break end
end
check(keyUnchanged, "RC4DecryptChunked does not mutate caller keyS")

-- ValidateZlibHeader: valid header + big-endian Adler-32 trailer (including negative hash mod 2^32)
local function makeTrailer(h)
    local u = h % 4294967296
    local b1 = math.floor(u / 0x1000000) % 256
    local b2 = math.floor(u / 0x10000) % 256
    local b3 = math.floor(u / 0x100) % 256
    local b4 = u % 256
    return string.char(b1, b2, b3, b4)
end
local validZlib = string.char(0x78, 0x9c) .. "payload" .. makeTrailer(0x11E60398)
check(ns.ValidateZlibHeader(validZlib, 0x11E60398) == true, "ValidateZlibHeader accepts valid zlib stream & hash")
local negHash = -123456789
local validNegZlib = string.char(0x78, 0x9c) .. "payload" .. makeTrailer(negHash)
check(ns.ValidateZlibHeader(validNegZlib, negHash) == true, "ValidateZlibHeader handles negative hash mod 2^32")
check(ns.ValidateZlibHeader(validZlib, 999999) == false, "ValidateZlibHeader rejects mismatched checksum")
check(ns.ValidateZlibHeader(string.char(0x78, 0xbb) .. "payload" .. makeTrailer(1), 1) == false, "ValidateZlibHeader rejects preset-dict flag")
check(ns.ValidateZlibHeader("short", 1) == false, "ValidateZlibHeader rejects too-short stream")

-- SplitNullDelimited
local splitYields = 0
local splitParts = ns.SplitNullDelimited("\0guide1\0\0guide2\0guide3\0", function() splitYields = splitYields + 1 end, 1)
check(#splitParts == 3 and splitParts[1] == "guide1" and splitParts[2] == "guide2" and splitParts[3] == "guide3" and splitYields == 3,
    "SplitNullDelimited skips empty segments and fires yield callback")

-- 10. Visibility defaults, BG/Raid instance checks, and effective enabled state
check(db.hideInBgAndRaids == true, "hideInBgAndRaids defaults to true")
check(type(db.minimap) == "table" and db.minimap.hide == false, "minimap defaults to shown")
local dbMini = ns.ApplyDefaults({ hideInBgAndRaids = false, minimap = { hide = true, minimapPos = 225 } })
check(dbMini.hideInBgAndRaids == false, "hideInBgAndRaids user false preserved")
check(dbMini.minimap.hide == true and dbMini.minimap.minimapPos == 225, "minimap user hide & LibDBIcon position preserved")

check(ns.IsBgOrRaidInstance(true, "pvp") == true, "pvp instance detected as BG/Raid")
check(ns.IsBgOrRaidInstance(true, "raid") == true, "raid instance detected as BG/Raid")
check(ns.IsBgOrRaidInstance(true, "party") == false, "5-man party dungeon is not BG/Raid")
check(ns.IsBgOrRaidInstance(true, "arena") == false, "arena is not BG/Raid")
check(ns.IsBgOrRaidInstance(false, "raid") == false, "non-instance is never BG/Raid")

check(ns.ShouldAutoHideInInstance({ hideInBgAndRaids = true }, true, "raid", false) == true, "auto-hides in raid by default")
check(ns.ShouldAutoHideInInstance({ hideInBgAndRaids = true }, true, "pvp", false) == true, "auto-hides in BG by default")
check(ns.ShouldAutoHideInInstance({ hideInBgAndRaids = true }, true, "raid", true) == false, "override disables instance auto-hide")
check(ns.ShouldAutoHideInInstance({ hideInBgAndRaids = false }, true, "raid", false) == false, "setting disabled skips instance auto-hide")

ns.db = { enabled = true }
ns.runtime.instanceAutoHidden = false
check(ns.IsEffectivelyEnabled() == true, "IsEffectivelyEnabled true when enabled and not auto-hidden")
ns.runtime.instanceAutoHidden = true
check(ns.IsEffectivelyEnabled() == false and ns.IsInstanceAutoHidden() == true, "IsEffectivelyEnabled false when instance auto-hidden")
ns.runtime.instanceAutoHidden = false
ns.db.enabled = false
check(ns.IsEffectivelyEnabled() == false, "IsEffectivelyEnabled false when manually disabled")
ns.db = nil

print(string.format("unit tests OK (%d assertions)", passed))
