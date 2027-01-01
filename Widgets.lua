local _, ns = ...

-- Reusable flat UI primitives matching Raccoon & Marketplace's EllesmereUI look:
-- pixel-perfect 4-strip borders, neutral dark surfaces, slim draggable scrollbar,
-- rounded buttons and live EUI font/accent updates.
local Theme = ns.Theme
local W = {}
ns.W = W

W.FLAT = "Interface\\Buttons\\WHITE8X8"
-- Forever's World Refresh countdown and minimize button use LOW. Keep the
-- persistent guide widgets below both, including their clickable children.
W.HUD_STRATA = "BACKGROUND"
W.TITLE_BAR_HEIGHT = 25
W.LOGO_TEXTURE = "Interface\\AddOns\\BestedXP\\Media\\icon"
local euiIcons = {
    prev = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-left.png",
    next = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-right.png",
    guides = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-directions.png",
    import = "Interface\\AddOns\\EllesmereUI\\media\\icons\\import.png",
    collapse = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-up3.png",
    expand = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-arrow-down3.png",
    close = "Interface\\AddOns\\EllesmereUI\\media\\icons\\eui-close.png",
}

local ICON_CROP = 0.07
local CIRCLE_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local SCROLL_TRACK_WIDTH = 6
local SCROLL_THUMB_WIDTH = 4
local SCROLL_MIN_THUMB = 18

local trackedFonts = setmetatable({}, { __mode = "k" })
local trackedAccents = {}

local standaloneIcons = {}
for name in pairs(euiIcons) do
    standaloneIcons[name] = "Interface\\AddOns\\BestedXP\\Media\\Icons\\" .. name .. ".tga"
end

local function iconPath(name)
    return Theme.ellesmere and euiIcons[name] or standaloneIcons[name]
end

local function disablePixelSnap(tex)
    if tex.SetSnapToPixelGrid then
        tex:SetSnapToPixelGrid(false)
        tex:SetTexelSnappingBias(0)
    end
end

function W.PixelSize(frame)
    local _, ph = GetPhysicalScreenSize and GetPhysicalScreenSize()
    local perfect = (ph and ph > 0) and (768 / ph) or 1
    local es = (frame and frame.GetEffectiveScale and frame:GetEffectiveScale())
        or (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
        or 1
    if type(es) ~= "number" or es <= 0 then
        es = 1
    end
    return perfect / es
end

local function makeBorderStrip(parent, layer, sublevel, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetColorTexture(r, g, b, a)
    disablePixelSnap(tex)
    return tex
end

function W.Border(frame, color, layer, sublevel)
    local c = color or Theme.border
    local r, g, b, a = c[1], c[2], c[3], c[4] or 1
    layer = layer or "BORDER"
    sublevel = sublevel or 0

    local top = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local bottom = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local left = makeBorderStrip(frame, layer, sublevel, r, g, b, a)
    local right = makeBorderStrip(frame, layer, sublevel, r, g, b, a)

    local lastPx
    local function snap()
        local px = W.PixelSize(frame)
        if px == lastPx then
            return
        end
        lastPx = px
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        top:SetHeight(px)

        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        bottom:SetHeight(px)

        left:ClearAllPoints()
        left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -px)
        left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, px)
        left:SetWidth(px)

        right:ClearAllPoints()
        right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -px)
        right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, px)
        right:SetWidth(px)
    end

    snap()
    if frame.HookScript then
        frame:HookScript("OnShow", snap)
        frame:HookScript("OnSizeChanged", snap)
    end

    local border = { top = top, bottom = bottom, left = left, right = right }
    function border:SetColor(nr, ng, nb, na)
        if type(nr) == "table" then
            nr, ng, nb, na = nr[1], nr[2], nr[3], nr[4]
        end
        na = na or 1
        top:SetColorTexture(nr, ng, nb, na)
        bottom:SetColorTexture(nr, ng, nb, na)
        left:SetColorTexture(nr, ng, nb, na)
        right:SetColorTexture(nr, ng, nb, na)
    end
    function border:SetShown(shown)
        top:SetShown(shown)
        bottom:SetShown(shown)
        left:SetShown(shown)
        right:SetShown(shown)
    end
    return border
end

local function setBorderColor(target, r, g, b, a)
    if type(r) == "table" then
        r, g, b, a = r[1], r[2], r[3], r[4]
    end
    a = a or 1
    if Theme.daylight and not rawget(target, "border") then
        target.border = W.Border(target, { r, g, b, a }, "OVERLAY")
        return
    end
    if target.border and target.border.SetColor then
        target.border:SetColor(r, g, b, a)
        return
    end
    local eui = not Theme.daylight and _G.EllesmereUI
    local pp = eui and (eui.PanelPP or eui.PP)
    if pp and pp.SetBorderColor then
        pp.SetBorderColor(target, r, g, b, a)
    end
end

local function makeSolid(parent, layer, color, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    tex:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    tex:SetAllPoints()
    return tex
end

local function applyTextFont(fs, size, explicitFlags)
    local flags = explicitFlags ~= nil and explicitFlags or (Theme.fontFlags or "")
    local useShadow = flags == "" and Theme.fontShadow ~= false
    local eui = not Theme.daylight and _G.EllesmereUI
    if eui and type(eui.PrimeFontShadow) == "function" then
        pcall(eui.PrimeFontShadow, fs, useShadow)
    end
    fs:SetFont(Theme.font, size, flags)
    if not fs:GetFont() then
        fs:SetFont(STANDARD_TEXT_FONT, size, flags)
    end
    if fs.SetShadowOffset then
        if useShadow then
            fs:SetShadowOffset(1, -1)
            if fs.SetShadowColor then
                fs:SetShadowColor(0, 0, 0, 0.85)
            end
        else
            fs:SetShadowOffset(0, 0)
        end
    end
end

Theme.OnChange(function()
    for fs, info in pairs(trackedFonts) do
        applyTextFont(fs, info.size, info.flags)
    end
    for i = 1, #trackedAccents do
        pcall(trackedAccents[i])
    end
end)

function W.TrackAccent(fn)
    if type(fn) == "function" then
        trackedAccents[#trackedAccents + 1] = fn
    end
end

function W.SetFont(fontString, size, flags)
    trackedFonts[fontString] = { size = size, flags = flags }
    applyTextFont(fontString, size, flags)
end

function W.Text(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    W.SetFont(fs, size or 12)
    fs:SetTextColor(unpack(color or Theme.text))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

function W.Line(parent, color)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(unpack(color or Theme.hairline))
    line:SetHeight(W.PixelSize(parent))
    disablePixelSnap(line)
    return line
end

-- Daylight owns the shell. Keep our content, click handlers and dimensions.
local function daylightShell(frame, window)
    local skin = Theme.daylight.Skin
    local options = window and { window = true } or { borderPx = 1, noBevel = true }
    local function redraw()
        if (frame:GetWidth() or 0) > 0 and (frame:GetHeight() or 0) > 0 then skin(frame, options) end
    end
    frame:HookScript("OnSizeChanged", redraw)
    Theme.OnChange(redraw)
    redraw()
end

local PANEL_STYLES = {
    inset = { bg = "inset", border = "border", eui = { inset = true } },
    raised = { bg = "bgRaised", border = "border", eui = {} },
    input = { bg = "input", border = "border" },
}

function W.Panel(parent, styleOrBg, borderColor, frameName)
    local frame = CreateFrame("Frame", frameName, parent)
    local bgFrame = CreateFrame("Frame", nil, frame)
    bgFrame:SetAllPoints()
    if frame.GetFrameLevel and bgFrame.SetFrameLevel then
        bgFrame:SetFrameLevel(frame:GetFrameLevel() or 0)
    end
    frame.bgFrame = bgFrame

    local spec = type(styleOrBg) == "string" and PANEL_STYLES[styleOrBg] or nil
    local S = Theme.skin
    local window = frameName and styleOrBg == Theme.bg and borderColor == Theme.border
    if Theme.daylight and Theme.daylight.Skin and (window or (spec and spec.eui and not borderColor)) then
        daylightShell(bgFrame, window)
    elseif S and type(S.Panel) == "function" and spec and spec.eui and not borderColor then
        S.Panel(bgFrame, spec.eui)
    else
        local fill = (spec and Theme[spec.bg])
            or (type(styleOrBg) == "table" and styleOrBg)
            or Theme.bgRaised
        local edge = borderColor or (spec and Theme[spec.border]) or Theme.border
        bgFrame.bg = makeSolid(bgFrame, "BACKGROUND", fill, -6)
        bgFrame.border = W.Border(bgFrame, edge, "BORDER", -7)
    end

    function frame:SetBorderColor(r, g, b, a)
        setBorderColor(bgFrame, r, g, b, a)
    end
    return frame
end

-- Standalone equivalent of the skin's four-pixel control radius. The end
-- circles and two strips resize by anchoring, without a resize handler.
local function roundedLayer(parent, level, inset, radius)
    local parts = {}
    local function strip(left, top, right, bottom)
        local tex = parent:CreateTexture(nil, "BACKGROUND", nil, level)
        tex:SetPoint("TOPLEFT", left, -top)
        tex:SetPoint("BOTTOMRIGHT", -right, bottom)
        parts[#parts + 1] = tex
    end
    if parent.CreateMaskTexture then
        local edge = inset + radius
        strip(edge, inset, edge, inset)
        strip(inset, edge, inset, edge)
        for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
            local tex = parent:CreateTexture(nil, "BACKGROUND", nil, level)
            tex:SetSize(radius * 2, radius * 2)
            tex:SetPoint(corner, corner:find("LEFT") and inset or -inset, corner:find("TOP") and -inset or inset)
            local mask = parent:CreateMaskTexture()
            mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(tex)
            tex:AddMaskTexture(mask)
            parts[#parts + 1] = tex
        end
    else
        strip(inset, inset, inset, inset)
    end
    function parts:SetColor(color)
        -- Opaque pieces keep the overlapping joins invisible.
        for i = 1, #self do self[i]:SetColorTexture(color[1], color[2], color[3], 1) end
    end
    return parts
end

function W.Button(parent, label, width, height, onClick)
    if Theme.daylight and Theme.daylight.Button then
        local btn = Theme.daylight.Button(parent, "", height or 22)
        btn:SetWidth(width or 60)
        btn.label = W.Text(btn, 11, Theme.text, "CENTER")
        btn.label:SetPoint("CENTER")
        btn.label:SetText(label or "")
        local selected, normal = false, Theme.text
        local function paint()
            btn.label:SetTextColor(unpack(selected and Theme.accent or normal))
        end
        function btn:SetSelected(active, color)
            selected, normal = active == true, color or normal
            paint()
        end
        W.TrackAccent(paint)
        if onClick then btn:SetScript("OnClick", onClick) end
        return btn
    end
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 60, height or 22)
    btn.label = W.Text(btn, 11, Theme.text, "CENTER")
    btn.label:SetPoint("CENTER")
    btn.label:SetText(label or "")
    if onClick then btn:SetScript("OnClick", onClick) end
    local skin = Theme.skin
    if skin and skin.Button then
        skin.Button(btn)
    else
        btn.border = roundedLayer(btn, -4, 0, 4)
        btn.bg = roundedLayer(btn, -3, 1, 3)
    end
    btn._selected = false
    btn._unselectedText = Theme.text

    local function sync(self)
        if self.bg then
            self.bg:SetColor(self._hovered and Theme.bgHover or Theme.bgRaised)
            self.border:SetColor(self._selected and Theme.accent or Theme.borderControl)
        end
        self.label:SetTextColor(unpack(self._selected and Theme.accent or self._unselectedText))
    end

    function btn:SetSelected(active, unselectedTextColor)
        self._selected = active == true
        if unselectedTextColor then
            self._unselectedText = unselectedTextColor
        end
        sync(self)
    end

    if btn.bg then
        btn:SetScript("OnEnter", function(self) self._hovered = true; sync(self) end)
        btn:SetScript("OnLeave", function(self) self._hovered = false; sync(self) end)
    end
    sync(btn)
    W.TrackAccent(function() sync(btn) end)
    return btn
end

function W.HeaderButton(parent, label, size, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(size or 18, size or 18)
    btn.hover = makeSolid(btn, "BACKGROUND", Theme.hoverWash, -2)
    btn.hover:Hide()
    btn.label = W.Text(btn, 11, Theme.muted, "CENTER")
    btn.label:SetPoint("CENTER")
    btn.label:SetText(label or "")

    btn:SetScript("OnEnter", function(self)
        self.hover:Show()
        self.label:SetTextColor(unpack(Theme.text))
    end)
    btn:SetScript("OnLeave", function(self)
        self.hover:Hide()
        self.label:SetTextColor(unpack(Theme.muted))
    end)
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

function W.IconButton(parent, name, btnSize, iconSize, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(btnSize or 18, btnSize or 18)
    btn.hover = makeSolid(btn, "BACKGROUND", Theme.hoverWash, -2)
    btn.hover:Hide()

    local tex = btn:CreateTexture(nil, "OVERLAY")
    tex:SetSize(iconSize or 11, iconSize or 11)
    tex:SetPoint("CENTER")
    tex:SetVertexColor(1, 1, 1, 0.58)
    btn.icon = tex

    function btn:SetIcon(key)
        tex:SetTexture(iconPath(key))
    end
    btn:SetIcon(name)

    btn:SetScript("OnEnter", function(self)
        self.hover:Show()
        tex:SetVertexColor(1, 1, 1, 0.96)
    end)
    btn:SetScript("OnLeave", function(self)
        self.hover:Hide()
        tex:SetVertexColor(1, 1, 1, 0.58)
    end)
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

function W.CloseButton(parent, size, onClick)
    if Theme.daylight and Theme.daylight.Close then
        return Theme.daylight.Close(parent, onClick, size)
    end
    return W.IconButton(parent, "close", size, 10, onClick)
end

-- Circular orb close button (appears on header hover to completely hide BestedXP).
function W.CloseOrb(parent, size, onClick)
    local sz = size or 16
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(sz, sz)
    btn:RegisterForClicks("LeftButtonUp")

    local ring = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
    ring:SetAllPoints()
    ring:SetColorTexture(0.36, 0.36, 0.40, 0.96)
    btn.ring = ring

    local fill = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.08, 0.08, 0.09, 0.98)
    btn.fill = fill

    if btn.CreateMaskTexture and ring.AddMaskTexture then
        local ringMask = btn:CreateMaskTexture()
        ringMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        ringMask:SetAllPoints(ring)
        ring:AddMaskTexture(ringMask)
        btn.ringMask = ringMask

        local fillMask = btn:CreateMaskTexture()
        fillMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        fillMask:SetAllPoints(fill)
        fill:AddMaskTexture(fillMask)
        btn.fillMask = fillMask
    end

    local glyph = btn:CreateTexture(nil, "OVERLAY")
    local gsz = math.max(6, math.floor(sz * 0.5))
    glyph:SetSize(gsz, gsz)
    glyph:SetPoint("CENTER", 0, 0)
    btn.glyph = glyph

    glyph:SetTexture(iconPath("close"))
    glyph:SetVertexColor(1, 1, 1, 0.72)

    btn:SetScript("OnEnter", function()
        ring:SetColorTexture(Theme.warn[1], Theme.warn[2], Theme.warn[3], 1)
        fill:SetColorTexture(0.24, 0.09, 0.09, 0.98)
        glyph:SetVertexColor(1, 1, 1, 1)
    end)
    btn:SetScript("OnLeave", function()
        ring:SetColorTexture(0.36, 0.36, 0.40, 0.96)
        fill:SetColorTexture(0.08, 0.08, 0.09, 0.98)
        glyph:SetVertexColor(1, 1, 1, 0.72)
    end)
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

-- Flat 13x13 checkbox matching EllesmereUI's crisp check box aesthetic.
function W.Checkbox(parent, size, onClick, useAccent)
    local boxSize = size or 13
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(boxSize, boxSize)
    btn.bg = makeSolid(btn, "BACKGROUND", Theme.input, -2)
    btn.border = W.Border(btn, Theme.borderControl, "BORDER", -1)

    local fill = btn:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.95)
    fill:Hide()
    btn.fill = fill

    btn.checked = false
    function btn:SetChecked(checked)
        self.checked = checked == true
        if self.checked then
            local c = useAccent and Theme.accent or Theme.done
            self.fill:SetColorTexture(c[1], c[2], c[3], 0.92)
            self.fill:Show()
            self.border:SetColor(c[1], c[2], c[3], 0.85)
        else
            self.fill:Hide()
            self.border:SetColor(Theme.borderControl)
        end
    end

    btn:SetScript("OnEnter", function(self)
        self.border:SetColor(Theme.accent)
    end)
    btn:SetScript("OnLeave", function(self)
        if self.checked then
            local c = useAccent and Theme.accent or Theme.done
            self.border:SetColor(c[1], c[2], c[3], 0.85)
        else
            self.border:SetColor(Theme.borderControl)
        end
    end)
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

-- Flat labeled checkbox row (for Settings).
function W.SettingCheckbox(parent, label, onChange)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(22)
    local skin = Theme.skin
    local box
    if skin and skin.Checkbox then
        box = CreateFrame("CheckButton", nil, row)
        box:SetSize(14, 14)
        local mark = box:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", -3, 3)
        mark:SetColorTexture(1, 1, 1, 1)
        box:SetCheckedTexture(mark)
        skin.Checkbox(box)
    else
        box = W.Checkbox(row, 14, nil, true)
        W.TrackAccent(function() box:SetChecked(row.checked) end)
    end
    box:SetPoint("LEFT", 0, 0)
    box:EnableMouse(false)

    local text = W.Text(row, 12, Theme.text)
    text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    text:SetText(label or "")

    row.box = box
    row.text = text
    function row:SetChecked(v)
        self.checked = v == true
        box:SetChecked(self.checked)
    end
    function row:GetChecked()
        return self.checked
    end
    row:SetScript("OnEnter", function()
        if box.border then box.border:SetColor(Theme.accent) end
        text:SetTextColor(unpack(Theme.accent))
    end)
    row:SetScript("OnLeave", function()
        if box.border then box:SetChecked(row.checked) end
        text:SetTextColor(unpack(Theme.text))
    end)
    row:SetScript("OnClick", function(self)
        local nextVal = not self.checked
        self:SetChecked(nextVal)
        if onChange then
            onChange(nextVal)
        end
    end)
    return row
end

-- Flat horizontal slider (for Settings).
function W.Slider(parent, label, minVal, maxVal, step, formatFn, onChange)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(38)

    local title = W.Text(holder, 11, Theme.muted)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetText(label or "")

    local valText = W.Text(holder, 11, Theme.text, "RIGHT")
    valText:SetPoint("TOPRIGHT", 0, 0)

    local track = CreateFrame("Frame", nil, holder)
    track:SetHeight(6)
    track:SetPoint("TOPLEFT", 0, -18)
    track:SetPoint("TOPRIGHT", 0, -18)
    track.bg = makeSolid(track, "BACKGROUND", Theme.input, -2)
    track.border = W.Border(track, Theme.borderControl, "BORDER", -1)

    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.85)
    fill:SetWidth(1)

    local slider = CreateFrame("Slider", nil, track)
    slider:SetAllPoints()
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step or 1)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(10, 14)
    thumb:SetColorTexture(1, 1, 1, 0.92)
    slider:SetThumbTexture(thumb)

    local function syncVisual(v)
        local span = maxVal - minVal
        local frac = span > 0 and ((v - minVal) / span) or 0
        local tw = track:GetWidth() or 180
        fill:SetWidth(math.max(1, math.floor((tw - 2) * frac + 0.5)))
        fill:SetColorTexture(Theme.accent[1], Theme.accent[2], Theme.accent[3], 0.85)
        valText:SetText(formatFn and formatFn(v) or tostring(v))
    end

    slider:SetScript("OnValueChanged", function(_, v)
        if step and step >= 1 then
            v = math.floor(v + 0.5)
        elseif step and step > 0 then
            v = math.floor(v / step + 0.5) * step
        end
        syncVisual(v)
        if holder._ready and onChange then
            onChange(v)
        end
    end)
    track:HookScript("OnSizeChanged", function()
        syncVisual(slider:GetValue() or minVal)
    end)

    W.TrackAccent(function()
        syncVisual(slider:GetValue() or minVal)
    end)

    function holder:SetValue(v)
        holder._ready = false
        slider:SetValue(v)
        syncVisual(v)
        holder._ready = true
    end
    holder._ready = true
    return holder
end

-- Slim trackless scrollbar matching EllesmereUI's 4px translucent thumb.
function W.ScrollBar(parent, onScroll)
    local track = CreateFrame("Frame", nil, parent)
    track:SetWidth(SCROLL_TRACK_WIDTH)
    track:EnableMouse(true)

    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(SCROLL_THUMB_WIDTH)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex:SetAllPoints()
    thumb.tex:SetColorTexture(1, 1, 1, 0.25)

    local state = { offset = 0, maxOffset = 0, viewHeight = 1, contentHeight = 1 }
    local dragging = false
    local dragStartY, dragStartOffset = 0, 0

    local function updateThumb()
        local th = track:GetHeight() or 0
        if state.maxOffset <= 0 or th <= 0 then
            track:Hide()
            return
        end
        track:Show()
        local ratio = math.min(1, state.viewHeight / math.max(1, state.contentHeight))
        local thumbH = math.max(SCROLL_MIN_THUMB, math.floor(th * ratio + 0.5))
        local travel = math.max(1, th - thumbH)
        local y = math.floor((state.offset / state.maxOffset) * travel + 0.5)
        thumb:SetHeight(thumbH)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -y)
    end

    thumb:SetScript("OnEnter", function()
        thumb.tex:SetColorTexture(1, 1, 1, 0.45)
    end)
    thumb:SetScript("OnLeave", function()
        if not dragging then
            thumb.tex:SetColorTexture(1, 1, 1, 0.25)
        end
    end)
    thumb:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or state.maxOffset <= 0 then
            return
        end
        dragging = true
        local _, cy = GetCursorPosition()
        dragStartY = cy / (track:GetEffectiveScale() or 1)
        dragStartOffset = state.offset
        thumb:SetScript("OnUpdate", function()
            if not dragging then
                thumb:SetScript("OnUpdate", nil)
                return
            end
            local _, nowY = GetCursorPosition()
            local dy = dragStartY - (nowY / (track:GetEffectiveScale() or 1))
            local th = track:GetHeight() or 1
            local travel = math.max(1, th - (thumb:GetHeight() or SCROLL_MIN_THUMB))
            local nextOff = ns.Clamp(dragStartOffset + (dy / travel) * state.maxOffset, 0, state.maxOffset)
            if nextOff ~= state.offset then
                state.offset = nextOff
                updateThumb()
                if onScroll then
                    onScroll(nextOff)
                end
            end
        end)
    end)
    thumb:SetScript("OnMouseUp", function()
        dragging = false
        thumb:SetScript("OnUpdate", nil)
        thumb.tex:SetColorTexture(1, 1, 1, 0.25)
    end)

    function track:SetRange(viewH, contentH, offset)
        state.viewHeight = viewH or 1
        state.contentHeight = contentH or 1
        state.maxOffset = math.max(0, state.contentHeight - state.viewHeight)
        state.offset = ns.Clamp(offset or state.offset, 0, state.maxOffset)
        updateThumb()
        return state.offset, state.maxOffset
    end

    function track:GetOffset()
        return state.offset, state.maxOffset
    end

    track.thumb = thumb
    return track
end

function W.CropIcon(tex)
    tex:SetTexCoord(ICON_CROP, 1 - ICON_CROP, ICON_CROP, 1 - ICON_CROP)
end

local CLASS_ICON_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

function W.ClassColor(classToken)
    local colors = _G.RAID_CLASS_COLORS
    local c = classToken and colors and colors[classToken]
    if c and type(c.r) == "number" then
        return c.r, c.g, c.b
    end
    return Theme.accent[1], Theme.accent[2], Theme.accent[3]
end

-- Applies a live 2D unit portrait when in range, falling back cleanly to the
-- class icon or a class-colored initial letter when out of range/unknown.
function W.ApplyUnitPortrait(iconTex, initialFs, member)
    local r, g, b = W.ClassColor(member and member.class)
    local unit = member and member.unit
    local usedPortrait = false
    if unit and type(_G.SetPortraitTexture) == "function"
        and (not _G.UnitExists or _G.UnitExists(unit))
        and (not _G.UnitIsVisible or _G.UnitIsVisible(unit))
    then
        local ok = pcall(_G.SetPortraitTexture, iconTex, unit)
        if ok then
            iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            iconTex:Show()
            if initialFs then initialFs:Hide() end
            usedPortrait = true
        end
    end
    if not usedPortrait then
        local coords = member and member.class and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[member.class]
        if coords then
            iconTex:SetTexture(CLASS_ICON_TEXTURE)
            iconTex:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
            iconTex:Show()
            if initialFs then initialFs:Hide() end
        else
            iconTex:Hide()
            if initialFs then
                local ch = member and member.shortName and member.shortName:sub(1, 1):upper() or "?"
                initialFs:SetText(ch)
                initialFs:SetTextColor(r, g, b, 1)
                initialFs:Show()
            end
        end
    end
    return r, g, b
end

local topWindowLevel = 100

local function syncBgLevels(frame)
    if not frame then
        return
    end
    if frame.bgFrame and frame.GetFrameLevel and frame.bgFrame.SetFrameLevel then
        frame.bgFrame:SetFrameLevel(frame:GetFrameLevel() or 0)
    end
    if type(frame.GetChildren) == "function" then
        local children = { frame:GetChildren() }
        for i = 1, #children do
            local child = children[i]
            if child ~= frame.bgFrame then
                syncBgLevels(child)
            end
        end
    end
end

local function bringWindowToFront(win)
    if not win then
        return
    end
    topWindowLevel = topWindowLevel + 20
    if topWindowLevel > 9000 then
        topWindowLevel = 100
    end
    if win.SetFrameLevel then
        win:SetFrameLevel(topWindowLevel)
    end
    syncBgLevels(win)
    if win.Raise then
        win:Raise()
    end
end

-- Builds a clean flat window shell with header bar, title, close button, and drag-move.
function W.Window(name, width, height, titleText)
    local win = W.Panel(UIParent, Theme.bg, Theme.border, name)
    local skin = Theme.skin
    if skin and skin.Shell then
        skin.Shell(win.bgFrame, { noTopBar = true })
    end
    win:SetSize(width, height)
    win:SetFrameStrata("DIALOG")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)

    local header = CreateFrame("Frame", nil, win)
    header:SetHeight(W.TITLE_BAR_HEIGHT)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header.bg = makeSolid(header, "BACKGROUND", Theme.barBg, -2)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnMouseDown", function() bringWindowToFront(win) end)
    header:SetScript("OnDragStart", function()
        bringWindowToFront(win)
        win:StartMoving()
    end)
    header:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)

    win:HookScript("OnShow", function(self) bringWindowToFront(self) end)
    win:HookScript("OnMouseDown", function(self) bringWindowToFront(self) end)
    win.BringToFront = bringWindowToFront

    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(16, 16)
    logo:SetPoint("LEFT", 8, 0)
    logo:SetTexture(W.LOGO_TEXTURE)

    local title = W.Text(header, 12, Theme.text)
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    title:SetText(titleText or name or "")

    local close = W.CloseButton(header, 18, function() win:Hide() end)
    close:SetPoint("RIGHT", -4, 0)
    if skin and skin.CloseButton then skin.CloseButton(close) end

    local div = W.Line(win, Theme.hairline)
    div:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    div:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)

    win.header = header
    win.logo = logo
    win.title = title
    win.close = close
    return win
end
