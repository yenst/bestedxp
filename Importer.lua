local _, ns = ...

-- Non-blocking, EllesmereUI-styled RestedXP Guide Importer wrapper.
-- Eliminates RXP's three major import bottlenecks:
--   1. Paste capture: zero GetTime() calls and zero O(log N) `#t` lookups inside
--      OnChar, flushing 4096-char chunks so the scratch table stays ~64 KB.
--   2. Decode / RC4 / Adler-32: time-budgeted coroutine (~7 ms/frame) using
--      allocation-lean chunked RC4 & Adler-32 while preserving RXP's exact
--      account-bound integrity verification.
--   3. Guide loading: time-budgeted per-guide ImportGuide loop with zero
--      per-guide AceGUI dropdown rebuilds; refreshes BestedXP once at the end.
-- Zero steady-state OnUpdate when idle.

local Theme = ns.Theme
local W = ns.W
local Killer = ns.Killer

local Importer = {}
ns.Importer = Importer

local FRAME_BUDGET_MS = 7
local PASTE_PREVIEW_CHARS = 80
local PAD = 10
local WIN_W = 380
local WIN_H = 386
local ROW_H = 20

local workerFrame = CreateFrame("Frame")
workerFrame:Hide()

local activeCo = nil
local activeStagedSig = nil
local importStartMs = 0
local progressFrac = 0
local progressText = ""
local progressState = "idle" -- "idle" | "working" | "done" | "error"
local stagedString = ""
local stagedGuideCount = nil

-- Lazy UI references
local win = nil
local pasteEditBox = nil
local pasteHint = nil
local importBtn = nil
local progressFill = nil
local progressBar = nil
local progressLabel = nil
local listHeaderLabel = nil
local purgeBtn = nil
local listSearch = nil
local listSearchHint = nil
local listClip = nil
local listContent = nil
local listScroll = nil
local listRows = {}
local emptyListLabel = nil
local cachedImported = {}
local purgeConfirmArmed = false
local purgeConfirmToken = 0

local PASTE_CHUNK = 4096
local pBuf = {}
local pN = 0
local pChunks = {}
local pCn = 0
local tconcat = table.concat
local pastePending = false
local pasteSeq = 0
local pasteLastSeq = -1
local pasteIdleFrames = 0

local function resetPasteBuffer()
    for i = 1, pN do pBuf[i] = nil end
    for i = 1, pCn do pChunks[i] = nil end
    pN = 0
    pCn = 0
end

local function flushPasteBuffer()
    if pN > 0 then
        pCn = pCn + 1
        pChunks[pCn] = tconcat(pBuf, "", 1, pN)
        for i = 1, pN do pBuf[i] = nil end
        pN = 0
    end
    local out = pCn > 0 and tconcat(pChunks, "", 1, pCn) or ""
    for i = 1, pCn do pChunks[i] = nil end
    pCn = 0
    return out
end

local function nowMs()
    if type(_G.debugprofilestop) == "function" then
        return _G.debugprofilestop()
    end
    if type(_G.GetTime) == "function" then
        return _G.GetTime() * 1000
    end
    return 0
end

local function formatBytes(n)
    if n >= 1048576 then
        return string.format("%.2f MB", n / 1048576)
    elseif n >= 1024 then
        return string.format("%.1f KB", n / 1024)
    end
    return string.format("%d B", n)
end

-- RXP bridge helpers --------------------------------------------------------

local function getRXP()
    return Killer.GetRXP()
end

local function getKeyBuffer(rxp)
    if not rxp then
        return nil
    end
    if type(rxp.ReadCacheData) == "function" then
        local ok, buf = pcall(rxp.ReadCacheData, "buffer")
        if ok and type(buf) == "table" then
            return buf
        end
    end
    if rxp.guideImporter and type(rxp.guideImporter.CheckBattleNet) == "function" then
        pcall(rxp.guideImporter.CheckBattleNet, rxp.guideImporter)
        if type(rxp.ReadCacheData) == "function" then
            local ok, buf = pcall(rxp.ReadCacheData, "buffer")
            if ok and type(buf) == "table" then
                return buf
            end
        end
    end
    return nil
end

local function decodeBase64(rxp, content)
    if _G.C_EncodingUtil and type(_G.C_EncodingUtil.DecodeBase64) == "function" then
        local ok, decoded, err = pcall(_G.C_EncodingUtil.DecodeBase64, content)
        if not ok then
            return nil, tostring(decoded)
        end
        return decoded, err
    end
    if rxp and type(rxp.read) == "function" then
        local ok, decoded, err = pcall(rxp.read, content)
        if not ok then
            return nil, tostring(decoded)
        end
        return decoded, err
    end
    return nil, "Base64 decoder unavailable"
end

local function decompressZlib(compressed)
    if _G.C_EncodingUtil and type(_G.C_EncodingUtil.DecompressString) == "function" then
        local ok, decompressed, err = pcall(_G.C_EncodingUtil.DecompressString, compressed, 1)
        if not ok then
            return nil, tostring(decompressed)
        end
        return decompressed, err
    end
    local libStub = _G.LibStub
    if type(libStub) == "table" or type(libStub) == "function" then
        local ok, libDeflate = pcall(libStub, "LibDeflate", true)
        if ok and libDeflate and type(libDeflate.DecompressZlib) == "function" then
            local ok2, decompressed = pcall(libDeflate.DecompressZlib, libDeflate, compressed)
            if ok2 and decompressed then
                return decompressed
            end
        end
    end
    return nil, "Zlib decompressor unavailable"
end

local function cachedGuideKey(pk, entry)
    if type(entry) ~= "table" then return end
    if type(entry.key) == "string" and entry.key ~= "" then return entry.key end
    if type(pk) == "string" then return pk:match("^[^|]+|[^|]-|[^|]+") end
end

function Importer.ListImportedGuides()
    local rxp = getRXP()
    local out = {}
    if not rxp then
        return out
    end
    local seen = {}
    local function consider(guide, key, loaded)
        if guide.empty or guide.group == "RXPGuides" then return end
        if seen[key] then
            return
        end
        seen[key] = true
        local group, subgroup, name = key:match("^(.*)|(.*)|(.*)")
        if group == "RXPGuides" then return end
        group = (group and group ~= "") and group or (guide.group or "Guides")
        if subgroup and subgroup ~= "" then
            group = group .. "/" .. subgroup
        end
        name = (name and name ~= "") and name or (guide.displayname or guide.name or "Untitled")
        local version = guide.version and tostring(guide.version) or "0"
        out[#out + 1] = {
            loaded = loaded,
            key = key,
            group = group,
            name = name,
            version = version,
            label = string.format("%s / %s (v%s)", group, name, version),
        }
    end
    -- RXP caches guides for other characters without adding them to rxp.guides.
    -- Prefer live metadata when a key exists in both places.
    if type(rxp.guides) == "table" then
        for _, guide in pairs(rxp.guides) do
            if type(guide) == "table" and (guide.imported or guide.cache) then
                local key = guide.key
                if type(key) ~= "string" or key == "" then
                    key = string.format("%s|%s|%s", guide.group or "", guide.subgroup or "", guide.name or "")
                end
                consider(guide, key, true)
            end
        end
    end
    local saved = rxp.db and rxp.db.profile and rxp.db.profile.guides
    if type(saved) == "table" then
        for pk, entry in pairs(saved) do
            local key = cachedGuideKey(pk, entry)
            if key then consider(entry, key, false) end
        end
    end
    table.sort(out, function(a, b)
        return a.label < b.label
    end)
    return out
end

function Importer.DeleteImportedGuide(guideKey)
    local rxp = getRXP()
    if not (rxp and type(guideKey) == "string" and guideKey ~= "") then
        return false
    end
    local removed = false
    if type(rxp.RemoveGuide) == "function" then
        local ok, res = pcall(rxp.RemoveGuide, guideKey)
        if ok and res then
            removed = true
        end
    end
    -- Also clean string-keyed rxp.guides & rxp.guideList entries (RXP's
    -- RemoveGuide scans with ipairs, which skips string-keyed entries).
    if type(rxp.guides) == "table" then
        for k, g in pairs(rxp.guides) do
            if type(g) == "table" and g.key == guideKey then
                if rxp.currentGuide == g and rxp.emptyGuide and type(rxp.LoadGuide) == "function" then
                    pcall(rxp.LoadGuide, rxp, rxp.emptyGuide)
                end
                local grp = g.group
                local list = grp and rxp.guideList and rxp.guideList[grp]
                if type(list) == "table" then
                    if g.name then
                        list[g.name] = nil
                    end
                    if type(list.names_) == "table" then
                        for i = #list.names_, 1, -1 do
                            local item = list.names_[i]
                            if item == g.name or (type(item) == "table" and item.name == g.name) then
                                table.remove(list.names_, i)
                            end
                        end
                    end
                end
                rxp.guides[k] = rxp.emptyGuide or nil
                removed = true
            end
        end
    end
    local dbGuides = rxp.db and rxp.db.profile and rxp.db.profile.guides
    if type(dbGuides) == "table" then
        for pk, entry in pairs(dbGuides) do
            if pk == guideKey or cachedGuideKey(pk, entry) == guideKey then
                dbGuides[pk] = nil
                removed = true
            end
        end
    end
    if removed then
        if type(rxp.ScheduleTask) == "function" and rxp.RXPFrame and rxp.RXPFrame.GenerateMenuTable then
            pcall(rxp.ScheduleTask, rxp, rxp.RXPFrame.GenerateMenuTable)
        end
        Killer.RequestRefresh(true, true, true, true)
    end
    return removed
end

function Importer.PurgeImportedGuides()
    local rxp = getRXP()
    if not rxp then
        return false
    end
    if rxp.db and rxp.db.profile then
        rxp.db.profile.guides = {}
        rxp.db.profile.guideId = nil
        rxp.db.profile.guideLength = nil
        rxp.db.profile.guideContent = nil
    end
    if rxp.settings and rxp.settings.profile then
        rxp.settings.profile.skipQuest = {}
        rxp.settings.profile.questPrio = {}
        rxp.settings.profile.questPrioIndex = {}
    end
    if type(rxp.guides) == "table" then
        for k, g in pairs(rxp.guides) do
            if type(g) == "table" and (g.imported or g.cache) and g.group ~= "RXPGuides" then
                if rxp.currentGuide == g and rxp.emptyGuide and type(rxp.LoadGuide) == "function" then
                    pcall(rxp.LoadGuide, rxp, rxp.emptyGuide)
                end
                local grp = g.group
                local list = grp and rxp.guideList and rxp.guideList[grp]
                if type(list) == "table" then
                    if g.name then
                        list[g.name] = nil
                    end
                    if type(list.names_) == "table" then
                        for i = #list.names_, 1, -1 do
                            local item = list.names_[i]
                            if item == g.name or (type(item) == "table" and item.name == g.name) then
                                table.remove(list.names_, i)
                            end
                        end
                    end
                end
                rxp.guides[k] = rxp.emptyGuide or nil
            end
        end
    end
    if type(rxp.CreateMetaDataTable) == "function" then
        pcall(rxp.CreateMetaDataTable, rxp, true)
    end
    if type(rxp.ScheduleTask) == "function" and rxp.RXPFrame and rxp.RXPFrame.GenerateMenuTable then
        pcall(rxp.ScheduleTask, rxp, rxp.RXPFrame.GenerateMenuTable)
    end
    Killer.RequestRefresh(true, true, true, true)
    return true
end

-- UI sync helpers -----------------------------------------------------------

local function syncProgressUI()
    if not win then
        return
    end
    local color = Theme.accent
    if progressState == "done" then
        color = Theme.done
    elseif progressState == "error" then
        color = Theme.warn
    end
    if progressFill and progressBar then
        local w = (progressBar:GetWidth() or (WIN_W - PAD * 2)) - 2
        local clamped = ns.Clamp(progressFrac or 0, 0, 1)
        if clamped <= 0 then
            progressFill:Hide()
        else
            progressFill:SetColorTexture(color[1], color[2], color[3], 0.85)
            progressFill:SetWidth(math.max(1, math.floor(w * clamped + 0.5)))
            progressFill:Show()
        end
    end
    if progressLabel then
        progressLabel:SetText(progressText or "")
        if progressState == "error" then
            progressLabel:SetTextColor(unpack(Theme.warn))
        elseif progressState == "done" then
            progressLabel:SetTextColor(unpack(Theme.done))
        else
            progressLabel:SetTextColor(unpack(Theme.text))
        end
    end
    if importBtn then
        if activeCo then
            importBtn.label:SetText("Cancel")
            importBtn:SetSelected(false, Theme.warn)
        else
            importBtn.label:SetText("Import")
            local ready = #stagedString > 0
            importBtn:SetSelected(ready, ready and Theme.text or Theme.dim)
        end
    end
end

local function refreshImportedList()
    if not (win and listContent and listScroll) then
        return
    end
    cachedImported = Importer.ListImportedGuides()
    if listHeaderLabel then
        local loaded = 0
        for _, item in ipairs(cachedImported) do
            if item.loaded then loaded = loaded + 1 end
        end
        listHeaderLabel:SetText(string.format("Imported (%d)   %d loaded", #cachedImported, loaded))
    end

    local query = listSearch and (listSearch:GetText() or ""):lower() or ""
    local y = 0
    local rowIdx = 0
    local lastGroup = nil

    local function acquireRow()
        rowIdx = rowIdx + 1
        local row = listRows[rowIdx]
        if not row then
            row = CreateFrame("Frame", nil, listContent)
            row:SetHeight(ROW_H)

            row.hover = row:CreateTexture(nil, "BACKGROUND")
            row.hover:SetAllPoints()
            row.hover:SetColorTexture(unpack(Theme.rowHover))
            row.hover:Hide()

            row.delBtn = W.CloseButton(row, 16, function(self)
                local entry = self._parentRow and self._parentRow.entry
                if entry and Importer.DeleteImportedGuide(entry.key) then
                    progressState = "idle"
                    progressFrac = 0
                    progressText = "Removed " .. entry.name
                    syncProgressUI()
                    refreshImportedList()
                end
            end)
            row.delBtn._parentRow = row
            row.delBtn:SetPoint("RIGHT", -2, 0)

            row.label = W.Text(row, 11, Theme.text)
            row.label:SetPoint("LEFT", 12, 0)
            row.label:SetPoint("RIGHT", row.delBtn, "LEFT", -4, 0)

            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                if self.entry then self.hover:Show() end
            end)
            row:SetScript("OnLeave", function(self) self.hover:Hide() end)

            listRows[rowIdx] = row
        end
        return row
    end

    for i = 1, #cachedImported do
        local item = cachedImported[i]
        if query == "" or item.label:lower():find(query, 1, true) then
            if item.group ~= lastGroup then
                lastGroup = item.group
                local hdr = acquireRow()
                hdr.entry = nil
                hdr:EnableMouse(false)
                hdr.hover:Hide()
                hdr.delBtn:Hide()
                hdr.label:ClearAllPoints()
                hdr.label:SetPoint("LEFT", 4, 0)
                hdr.label:SetPoint("RIGHT", -4, 0)
                hdr.label:SetText(item.group)
                hdr.label:SetTextColor(unpack(Theme.accent))
                hdr:ClearAllPoints()
                hdr:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -y)
                hdr:SetPoint("TOPRIGHT", listContent, "TOPRIGHT", 0, -y)
                hdr:Show()
                y = y + ROW_H
            end

            local row = acquireRow()
            row.entry = item
            row:EnableMouse(true)
            row.delBtn:Show()
            row.label:ClearAllPoints()
            row.label:SetPoint("LEFT", 14, 0)
            row.label:SetPoint("RIGHT", row.delBtn, "LEFT", -4, 0)
            row.label:SetText(item.loaded and item.name or item.name .. " (saved only)")
            row.label:SetTextColor(unpack(item.loaded and Theme.text or Theme.muted))
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", listContent, "TOPRIGHT", 0, -y)
            row:Show()
            y = y + ROW_H
        end
    end

    for i = rowIdx + 1, #listRows do
        listRows[i]:Hide()
    end

    if emptyListLabel then
        if rowIdx == 0 then
            emptyListLabel:SetText(#cachedImported == 0 and "None" or "No matches")
            emptyListLabel:Show()
            y = ROW_H
        else
            emptyListLabel:Hide()
        end
    end

    listContent:SetHeight(math.max(1, y))
    local clipH = (listClip and listClip:GetHeight()) or 140
    listScroll:SetRange(clipH, y, 0)
    listContent:ClearAllPoints()
    listContent:SetPoint("TOPLEFT", listClip, "TOPLEFT", 0, 0)
    listContent:SetPoint("TOPRIGHT", listClip, "TOPRIGHT", -8, 0)
end

-- Worker coroutine ----------------------------------------------------------

local function stopWorker()
    activeCo = nil
    workerFrame:SetScript("OnUpdate", nil)
    workerFrame:Hide()
end

local function finishError(msg)
    stopWorker()
    activeStagedSig = nil
    progressState = "error"
    progressFrac = 1
    progressText = tostring(msg or "Import failed")
    syncProgressUI()
    ns.Print("Import failed: " .. progressText)
end

-- Prunes older duplicate entries stacked in rxp.db.profile.guides when the
-- same guide pack is imported multiple times (RXP keys cache entries by
-- `key .. "|" .. ncache`), keeping the newest entry per guide key.
function Importer.DeduplicateCachedGuides(rxp)
    rxp = rxp or getRXP()
    local dbGuides = rxp and rxp.db and rxp.db.profile and rxp.db.profile.guides
    if type(dbGuides) ~= "table" then
        return 0
    end
    local bestKey = {}
    local bestSeq = {}
    local stale = {}
    local staleCount = 0
    for pk, entry in pairs(dbGuides) do
        local gKey = cachedGuideKey(pk, entry) or tostring(pk)
        local seq = (type(pk) == "string" and tonumber(pk:match("|(%d+)$"))) or 0
        local prevPk = bestKey[gKey]
        if not prevPk then
            bestKey[gKey] = pk
            bestSeq[gKey] = seq
        elseif seq >= bestSeq[gKey] then
            staleCount = staleCount + 1
            stale[staleCount] = prevPk
            bestKey[gKey] = pk
            bestSeq[gKey] = seq
        else
            staleCount = staleCount + 1
            stale[staleCount] = pk
        end
    end
    for i = 1, staleCount do
        dbGuides[stale[i]] = nil
    end
    return staleCount
end

local function finishSuccess(importedCount, totalProcessed)
    stopWorker()
    if activeStagedSig and ns.db then
        ns.db.lastStagedImportSig = activeStagedSig
    end
    activeStagedSig = nil
    local elapsedSec = math.max(0.01, (nowMs() - importStartMs) / 1000)
    stagedString = ""
    stagedGuideCount = nil
    if pasteEditBox then
        pasteEditBox:SetMaxBytes(0)
        pasteEditBox:SetText("")
        if pasteHint then
            pasteHint:Show()
        end
    end
    progressState = "done"
    progressFrac = 1
    progressText = string.format("Imported %d guides (%.2fs)", importedCount, elapsedSec)
    syncProgressUI()

    local rxp = getRXP()
    local pruned = Importer.DeduplicateCachedGuides(rxp)
    if rxp and type(rxp.ScheduleTask) == "function" and rxp.RXPFrame and rxp.RXPFrame.GenerateMenuTable then
        pcall(rxp.ScheduleTask, rxp, rxp.RXPFrame.GenerateMenuTable)
    end
    Killer.RequestRefresh(true, true, true, true)
    refreshImportedList()

    local suffix = pruned > 0 and string.format(" (pruned %d old duplicates)", pruned) or ""
    if totalProcessed and totalProcessed > importedCount then
        ns.Print(string.format("Imported %d/%d guides in %.2fs%s.", importedCount, totalProcessed, elapsedSec, suffix))
    else
        ns.Print(string.format("Imported %d guides in %.2fs%s.", importedCount, elapsedSec, suffix))
    end
end

local function createImportCoroutine(rawStr)
    return coroutine.create(function()
        local frameStart = nowMs()
        local function maybeYield(label, frac)
            if label then progressText = label end
            if frac then progressFrac = frac end
            if (nowMs() - frameStart) >= FRAME_BUDGET_MS then
                coroutine.yield()
                frameStart = nowMs()
            end
        end

        local rxp = getRXP()
        if not rxp then
            return false, "RestedXP Guides (RXPGuides) not found"
        end
        local importFn = rxp.ImportGuide or (_G.RXPGuides and _G.RXPGuides.ImportGuide)
        if type(importFn) ~= "function" then
            return false, "RXPGuides.ImportGuide is unavailable"
        end

        -- 1. Validate envelope & version
        local trimmed, expectedGuidesOrErr = ns.ParseImportEnvelope(rawStr, rxp.version)
        if not trimmed then
            return false, expectedGuidesOrErr
        end
        local expectedGuides = expectedGuidesOrErr

        local keyS = getKeyBuffer(rxp)
        if not keyS then
            return false, "Battle.net cache unavailable — restart client and try again"
        end

        local segments = ns.ExtractImportSegments(trimmed)
        if #segments == 0 then
            return false, "Incomplete or invalid encoded string"
        end

        local guideStrings = {}
        local gCount = 0
        local segTotal = #segments

        -- 2. Decode, RC4 decrypt, zlib decompress, verify Adler-32, split guides
        for sIdx = 1, segTotal do
            local seg = segments[sIdx]
            if seg.mode ~= 58 then
                return false, "Failed integrity check"
            end

            progressText = string.format("Decoding segment %d/%d...", sIdx, segTotal)
            progressFrac = 0.04
            coroutine.yield()
            frameStart = nowMs()

            local decoded, decErr = decodeBase64(rxp, seg.content)
            if not decoded or decErr then
                return false, decErr or "Failed integrity check"
            end
            maybeYield("Decrypting...", 0.08)

            local compressed = ns.RC4DecryptChunked(decoded, keyS, function(doneBytes, totalBytes)
                local frac = 0.08 + 0.24 * (doneBytes / math.max(1, totalBytes))
                local pct = math.floor((doneBytes / math.max(1, totalBytes)) * 100 + 0.5)
                maybeYield(string.format("Decrypting... %d%%", pct), frac)
            end, 4096)

            local okHdr, hdrErr = ns.ValidateZlibHeader(compressed, seg.hash)
            if not okHdr then
                return false, hdrErr
            end

            progressText = "Decompressing..."
            progressFrac = 0.34
            coroutine.yield()
            frameStart = nowMs()

            local decompressed, zErr = decompressZlib(compressed)
            compressed = nil
            decoded = nil
            if not decompressed then
                return false, zErr or "Failed integrity check"
            end
            maybeYield("Verifying checksum...", 0.38)

            local actualHash = ns.Adler32Chunked(decompressed, function(doneBytes, totalBytes)
                local frac = 0.38 + 0.06 * (doneBytes / math.max(1, totalBytes))
                maybeYield("Verifying checksum...", frac)
            end, 16384)
            if actualHash ~= (seg.hash % 4294967296) then
                return false, "Account mismatch, import string does not apply to current account"
            end

            local parts = ns.SplitNullDelimited(decompressed, function()
                maybeYield("Splitting guides...", 0.45)
            end, 32)
            decompressed = nil
            for p = 1, #parts do
                gCount = gCount + 1
                guideStrings[gCount] = parts[p]
            end
        end

        if gCount == 0 then
            return false, string.format("Incomplete or invalid encoded string (0/%d)", expectedGuides or 0)
        end

        -- 3. Time-budgeted per-guide ImportGuide pass (no AceGUI dropdown rebuilds!)
        local importedCount = 0
        local importedKeys = {}
        for i = 1, gCount do
            local gStr = guideStrings[i]
            guideStrings[i] = nil -- release string immediately for GC
            local okCall, parsed = pcall(importFn, gStr)
            if not okCall then
                return false, tostring(parsed)
            end
            if type(parsed) ~= "table" or not parsed.name then
                return false, string.format("Error parsing guide (%d/%d)", i, gCount)
            end
            if parsed.imported and not importedKeys[parsed.key] then
                if parsed.key then importedKeys[parsed.key] = true end
                importedCount = importedCount + 1
            end
            local frac = 0.46 + 0.54 * (i / gCount)
            maybeYield(string.format("%d / %d", i, gCount), frac)
        end

        if importedCount == 0 then
            return false, "No compatible guides found in import string"
        end
        return true, importedCount, gCount
    end)
end

local function onWorkerUpdate()
    if not activeCo then
        stopWorker()
        return
    end
    local ok, statusOrErr, countOrMsg, totalGuides = coroutine.resume(activeCo)
    if not ok then
        finishError(statusOrErr)
        return
    end
    if coroutine.status(activeCo) ~= "dead" then
        syncProgressUI()
        return
    end
    if statusOrErr == true then
        finishSuccess(countOrMsg or 0, totalGuides or countOrMsg or 0)
    else
        finishError(countOrMsg or "Import failed")
    end
end

function Importer.StartImport(rawStr)
    if activeCo then
        return false, "Import already in progress"
    end
    local payload = (type(rawStr) == "string" and rawStr ~= "") and rawStr or stagedString
    if type(payload) ~= "string" or payload == "" then
        progressState = "error"
        progressFrac = 0
        progressText = "Paste a guide string first"
        syncProgressUI()
        return false, progressText
    end
    importStartMs = nowMs()
    progressState = "working"
    progressFrac = 0.02
    progressText = "Starting import..."
    activeCo = createImportCoroutine(payload)
    syncProgressUI()
    workerFrame:SetScript("OnUpdate", onWorkerUpdate)
    workerFrame:Show()
    return true
end

function Importer.Cancel()
    if not activeCo then
        return false
    end
    stopWorker()
    activeStagedSig = nil
    progressState = "idle"
    progressFrac = 0
    progressText = "Import cancelled"
    syncProgressUI()
    return true
end

function Importer.IsImporting()
    return activeCo ~= nil
end

function Importer.IsWorkerTicking()
    return workerFrame:GetScript("OnUpdate") ~= nil
end

function Importer.GetStatus()
    return progressState, progressFrac, progressText
end

-- Fast chunked paste capture (zero GetTime / zero #t in OnChar) -------------

local function finishPasteCapture(eb)
    if eb then
        eb:SetScript("OnUpdate", nil)
    end
    pastePending = false
    pasteIdleFrames = 0
    stagedString = flushPasteBuffer()
    stagedGuideCount = tonumber(stagedString:match("^%D*(%d+)|"))

    local len = #stagedString
    if eb then
        eb:SetMaxBytes(0)
        if len > PASTE_PREVIEW_CHARS then
            eb:SetText(stagedString:sub(1, PASTE_PREVIEW_CHARS) .. "...")
        else
            eb:SetText(stagedString)
        end
        eb:ClearFocus()
    end
    if pasteHint then
        pasteHint:SetShown(len == 0)
    end
    if len > 0 then
        progressState = "idle"
        progressFrac = 0
        if stagedGuideCount then
            progressText = string.format("%s · %d guides", formatBytes(len), stagedGuideCount)
        else
            progressText = formatBytes(len)
        end
    else
        progressState = "idle"
        progressFrac = 0
        progressText = ""
    end
    syncProgressUI()
end

local function onPasteUpdate(eb)
    if pasteSeq ~= pasteLastSeq then
        pasteLastSeq = pasteSeq
        pasteIdleFrames = 0
        return
    end
    pasteIdleFrames = pasteIdleFrames + 1
    if pasteIdleFrames >= 2 then
        finishPasteCapture(eb)
    end
end

-- Window construction (lazy, EllesmereUI flat dark styling) -----------------

local function buildWindow()
    if win then
        return win
    end
    win = W.Window("BestedXPImporter", WIN_W, WIN_H, "Import Guides")
    win:SetPoint("CENTER")
    win:Hide()
    if type(_G.UISpecialFrames) == "table" then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "BestedXPImporter"
    end

    local bodyW = WIN_W - PAD * 2
    local y = -(W.TITLE_BAR_HEIGHT + 8)

    -- Paste row: input box + Import button (matches Select Guide header row)
    local pasteWrap = W.Panel(win, "input")
    pasteWrap:SetHeight(24)
    pasteWrap:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    pasteWrap:SetPoint("TOPRIGHT", win, "TOPRIGHT", -(PAD + 74), y)

    pasteHint = W.Text(pasteWrap, 11, Theme.dim)
    pasteHint:SetPoint("LEFT", 7, 0)
    pasteHint:SetText("Paste guide string (Ctrl+V)...")

    pasteEditBox = CreateFrame("EditBox", "BestedXPImporterEditBox", pasteWrap)
    pasteEditBox:SetPoint("TOPLEFT", 6, -2)
    pasteEditBox:SetPoint("BOTTOMRIGHT", -6, 2)
    pasteEditBox:SetAutoFocus(false)
    if pasteEditBox.SetCountInvisibleLetters then pasteEditBox:SetCountInvisibleLetters(false) end
    W.SetFont(pasteEditBox, 10)
    pasteEditBox:SetTextColor(unpack(Theme.text))

    pasteEditBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    pasteEditBox:SetScript("OnEditFocusGained", function(self)
        if activeCo then
            self:ClearFocus()
            return
        end
        resetPasteBuffer()
        stagedString = ""
        stagedGuideCount = nil
        pastePending = false
        pasteSeq = 0
        pasteLastSeq = -1
        pasteIdleFrames = 0
        self:SetScript("OnUpdate", nil)
        self:SetText("")
        if self.SetMaxBytes then self:SetMaxBytes(1) end
        pasteWrap:SetBorderColor(Theme.accent)
        pasteHint:Hide()
        progressState = "idle"
        progressFrac = 0
        progressText = ""
        syncProgressUI()
    end)
    pasteEditBox:SetScript("OnEditFocusLost", function()
        pasteWrap:SetBorderColor(Theme.border)
        if not pastePending and #stagedString == 0 then
            pasteHint:Show()
        end
    end)
    -- Hot path: inlined local-upvalue chunked capture (zero GetTime, zero #t,
    -- zero method lookup or extra Lua function calls per pasted character).
    pasteEditBox:SetScript("OnChar", function(self, char)
        if activeCo then
            return
        end
        pN = pN + 1
        pBuf[pN] = char
        if pN == PASTE_CHUNK then
            pCn = pCn + 1
            pChunks[pCn] = tconcat(pBuf, "", 1, PASTE_CHUNK)
            pN = 0
        end
        pasteSeq = pasteSeq + 1
        if not pastePending then
            pastePending = true
            pasteLastSeq = -1
            pasteIdleFrames = 0
            self:SetScript("OnUpdate", onPasteUpdate)
        end
    end)

    importBtn = W.Button(win, "Import", 68, 24, function()
        if activeCo then
            Importer.Cancel()
        else
            Importer.StartImport()
        end
    end)
    importBtn:SetPoint("LEFT", pasteWrap, "RIGHT", 6, 0)
    y = y - 30

    -- Slim progress / status bar
    progressBar = W.Panel(win, "inset")
    progressBar:SetHeight(16)
    progressBar:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    progressBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)

    progressFill = progressBar:CreateTexture(nil, "ARTWORK")
    progressFill:SetPoint("TOPLEFT", 1, -1)
    progressFill:SetPoint("BOTTOMLEFT", 1, 1)
    progressFill:SetWidth(1)
    progressFill:Hide()

    progressLabel = W.Text(progressBar, 10, Theme.muted, "LEFT")
    progressLabel:SetPoint("LEFT", 6, 0)
    progressLabel:SetPoint("RIGHT", -6, 0)
    y = y - 24

    local div = W.Line(win, Theme.hairline)
    div:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    div:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)
    y = y - 8

    -- Imported header + Reload / Purge
    listHeaderLabel = W.Text(win, 11, Theme.accent)
    listHeaderLabel:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y - 3)
    listHeaderLabel:SetText("Imported (0)")

    purgeBtn = W.Button(win, "Purge", 62, 20, function(self)
        if activeCo then
            return
        end
        if not purgeConfirmArmed then
            purgeConfirmArmed = true
            purgeConfirmToken = purgeConfirmToken + 1
            local tok = purgeConfirmToken
            self.label:SetText("Confirm?")
            self:SetSelected(false, Theme.warn)
            if C_Timer and C_Timer.After then
                C_Timer.After(4, function()
                    if purgeConfirmArmed and purgeConfirmToken == tok then
                        purgeConfirmArmed = false
                        self.label:SetText("Purge")
                        self:SetSelected(false, Theme.text)
                    end
                end)
            end
            return
        end
        purgeConfirmArmed = false
        self.label:SetText("Purge")
        self:SetSelected(false, Theme.text)
        if Importer.PurgeImportedGuides() then
            progressState = "idle"
            progressFrac = 0
            progressText = "Purged"
            syncProgressUI()
            refreshImportedList()
        end
    end)
    purgeBtn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)

    local reloadBtn = W.Button(win, "Reload", 56, 20, function()
        if type(_G.ReloadUI) == "function" then
            _G.ReloadUI()
        end
    end)
    reloadBtn:SetPoint("RIGHT", purgeBtn, "LEFT", -6, 0)
    y = y - 26

    -- Search box for imported guides
    local searchWrap = W.Panel(win, "input")
    searchWrap:SetHeight(22)
    searchWrap:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    searchWrap:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, y)

    listSearchHint = W.Text(searchWrap, 10, Theme.dim)
    listSearchHint:SetPoint("LEFT", 7, 0)
    listSearchHint:SetText("Search...")

    listSearch = CreateFrame("EditBox", nil, searchWrap)
    listSearch:SetPoint("TOPLEFT", 6, -2)
    listSearch:SetPoint("BOTTOMRIGHT", -6, 2)
    listSearch:SetAutoFocus(false)
    W.SetFont(listSearch, 10)
    listSearch:SetTextColor(unpack(Theme.text))
    listSearch:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    listSearch:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        listSearchHint:SetShown(txt == "")
        refreshImportedList()
    end)
    y = y - 28

    -- Scrollable imported guides panel
    local listPanel = W.Panel(win, "inset")
    listPanel:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, y)
    listPanel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, PAD)

    listClip = CreateFrame("Frame", nil, listPanel)
    listClip:SetPoint("TOPLEFT", 4, -4)
    listClip:SetPoint("BOTTOMRIGHT", -4, 4)
    if listClip.SetClipsChildren then
        listClip:SetClipsChildren(true)
    end

    listContent = CreateFrame("Frame", nil, listClip)
    listContent:SetPoint("TOPLEFT", listClip, "TOPLEFT", 0, 0)
    listContent:SetPoint("TOPRIGHT", listClip, "TOPRIGHT", -8, 0)
    listContent:SetHeight(1)

    emptyListLabel = W.Text(listContent, 11, Theme.dim)
    emptyListLabel:SetPoint("TOPLEFT", 6, -4)
    emptyListLabel:SetPoint("TOPRIGHT", -6, -4)
    emptyListLabel:Hide()

    local listScrollOffset = 0
    listScroll = W.ScrollBar(listClip, function(off)
        listScrollOffset = off
        listContent:ClearAllPoints()
        listContent:SetPoint("TOPLEFT", listClip, "TOPLEFT", 0, listScrollOffset)
        listContent:SetPoint("TOPRIGHT", listClip, "TOPRIGHT", -8, listScrollOffset)
    end)
    listScroll:SetPoint("TOPRIGHT", listClip, "TOPRIGHT", 0, 0)
    listScroll:SetPoint("BOTTOMRIGHT", listClip, "BOTTOMRIGHT", 0, 0)

    listClip:EnableMouseWheel(true)
    listClip:SetScript("OnMouseWheel", function(_, delta)
        local off = listScroll:GetOffset()
        local clamped = listScroll:SetRange(listClip:GetHeight() or 140, listContent:GetHeight() or 1, off - delta * 44)
        listScrollOffset = clamped
        listContent:ClearAllPoints()
        listContent:SetPoint("TOPLEFT", listClip, "TOPLEFT", 0, listScrollOffset)
        listContent:SetPoint("TOPRIGHT", listClip, "TOPRIGHT", -8, listScrollOffset)
    end)

    Theme.OnChange(function()
        if listHeaderLabel then
            listHeaderLabel:SetTextColor(unpack(Theme.accent))
        end
        syncProgressUI()
        if win and win:IsShown() then
            refreshImportedList()
        end
    end)

    win._bodyW = bodyW
    return win
end

function Importer.GetFrame()
    return win
end

function Importer.GetWorkerFrame()
    return workerFrame
end

function Importer.GetPasteEditBox()
    return pasteEditBox
end

function Importer.Open()
    local f = buildWindow()
    syncProgressUI()
    refreshImportedList()
    f:Show()
    return f
end

function Importer.Toggle()
    local f = buildWindow()
    if f:IsShown() then
        f:Hide()
    else
        syncProgressUI()
        refreshImportedList()
        f:Show()
    end
end

-- Checks staged guide imports from StagedImport.lua (written by tools/import.sh
-- for 0ms clipboard-free /reload import) or BestedXPDB.pendingImport.
function Importer.CheckPendingImport()
    if activeCo then
        return false
    end
    local staged = ns.STAGED_IMPORT
    if type(staged) == "string" and staged ~= "" then
        ns.STAGED_IMPORT = nil
        local sig = string.format("%d:%s:%s", #staged, staged:sub(1, 24), staged:sub(-16))
        if ns.db and ns.db.lastStagedImportSig == sig then
            return false
        end
        activeStagedSig = sig
        Importer.Open()
        ns.Print(string.format("Importing staged guide file (%s) in background...", formatBytes(#staged)))
        return Importer.StartImport(staged)
    end
    local pending = ns.db and ns.db.pendingImport
    if type(pending) == "string" and pending ~= "" then
        ns.db.pendingImport = nil
        Importer.Open()
        ns.Print(string.format("Importing staged guide (%s) in background...", formatBytes(#pending)))
        return Importer.StartImport(pending)
    end
    return false
end
