-- OllieLib.lua
-- Runtime: Roblox Luau (executor environment)
-- Purpose: Lightweight animated ImGui-style UI library
-- External: DrawingAPI (built-in executor), TweenService for spring anims

local OllieLib = {}
OllieLib.__index = OllieLib

-- ─────────────────────────────────────────────
-- Config
-- ─────────────────────────────────────────────
local CFG = {
    Font        = Drawing.Fonts.Plex,
    FontSize    = 14,
    WinBG       = Color3.fromRGB(18, 18, 24),
    WinBorder   = Color3.fromRGB(60, 60, 80),
    TabBG       = Color3.fromRGB(26, 26, 36),
    TabActive   = Color3.fromRGB(90, 60, 180),
    TabHover    = Color3.fromRGB(50, 40, 90),
    BtnBG       = Color3.fromRGB(40, 40, 60),
    BtnHover    = Color3.fromRGB(70, 60, 120),
    BtnActive   = Color3.fromRGB(100, 70, 200),
    ToggleOn    = Color3.fromRGB(90, 60, 180),
    ToggleOff   = Color3.fromRGB(50, 50, 70),
    SliderFill  = Color3.fromRGB(100, 70, 200),
    SliderBG    = Color3.fromRGB(35, 35, 50),
    Text        = Color3.fromRGB(220, 220, 240),
    TextDim     = Color3.fromRGB(130, 130, 160),
    Accent      = Color3.fromRGB(120, 80, 255),
    AnimSpeed   = 0.12,  -- lerp alpha per frame
    WinAlpha    = 0.97,
}

-- ─────────────────────────────────────────────
-- Drawing primitives (executor Drawing API)
-- ─────────────────────────────────────────────
local function mkRect(pos, size, color, alpha, filled, thickness)
    local r = Drawing.new("Square")
    r.Position  = pos
    r.Size      = size
    r.Color     = color
    r.Transparency = alpha or 1
    r.Filled    = filled ~= false
    r.Thickness = thickness or 1
    r.Visible   = true
    return r
end

local function mkText(pos, str, color, size, outline)
    local t = Drawing.new("Text")
    t.Position  = pos
    t.Text      = str
    t.Color     = color or CFG.Text
    t.Size      = size or CFG.FontSize
    t.Font      = CFG.Font
    t.Outline   = outline ~= false
    t.OutlineColor = Color3.fromRGB(0,0,0)
    t.Visible   = true
    return t
end

local function mkLine(from, to, color, thickness)
    local l = Drawing.new("Line")
    l.From      = from
    l.To        = to
    l.Color     = color or CFG.Accent
    l.Thickness = thickness or 1
    l.Visible   = true
    return l
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function lerpColor(a, b, t)
    return Color3.new(
        lerp(a.R, b.R, t),
        lerp(a.G, b.G, t),
        lerp(a.B, b.B, t)
    )
end

-- ─────────────────────────────────────────────
-- Input helpers
-- ─────────────────────────────────────────────
local UIS = game:GetService("UserInputService")

local function mousePos()
    local p = UIS:GetMouseLocation()
    return Vector2.new(p.X, p.Y)
end

local function inRect(pos, size, mp)
    mp = mp or mousePos()
    return mp.X >= pos.X and mp.X <= pos.X + size.X
       and mp.Y >= pos.Y and mp.Y <= pos.Y + size.Y
end

local function mouseDown()
    return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

local function mouseClicked()
    -- returns true the frame LMB releases inside a rect — polled externally
    return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
end

-- ─────────────────────────────────────────────
-- Window
-- ─────────────────────────────────────────────
local Window = {}
Window.__index = Window

function OllieLib.new(title, pos, size)
    local self = setmetatable({}, Window)
    self.title      = title
    self.pos        = pos  or Vector2.new(100, 100)
    self.size       = size or Vector2.new(420, 480)
    self.visible    = true
    self.dragging   = false
    self.dragOffset = Vector2.new(0, 0)
    self.tabs       = {}
    self.activeTab  = 1
    self.drawings   = {}
    self._alpha     = 0  -- animated open alpha
    self._targetA   = 1
    self._scaleY    = 0  -- animated open scaleY
    self._targetSY  = 1
    self._cursor    = Vector2.new(0, 0)  -- layout cursor

    -- base layers
    self._bg        = mkRect(self.pos, self.size, CFG.WinBG,     CFG.WinAlpha)
    self._border    = mkRect(self.pos, self.size, CFG.WinBorder, 1, false, 1.5)
    self._titleBG   = mkRect(self.pos, Vector2.new(self.size.X, 28), CFG.TabBG, 1)
    self._titleText = mkText(self.pos + Vector2.new(8, 7), title, CFG.Accent, 15)
    self._accentLine= mkLine(
        self.pos + Vector2.new(0, 28),
        self.pos + Vector2.new(self.size.X, 28),
        CFG.Accent, 1.5
    )

    table.insert(self.drawings, self._bg)
    table.insert(self.drawings, self._border)
    table.insert(self.drawings, self._titleBG)
    table.insert(self.drawings, self._titleText)
    table.insert(self.drawings, self._accentLine)

    return self
end

function Window:addTab(name)
    local tab = {
        name     = name,
        elements = {},
        _bg      = nil,
        _text    = nil,
        _active  = false,
        _hoverT  = 0,
    }
    table.insert(self.tabs, tab)
    return #self.tabs
end

function Window:_drawTabs()
    local tabW = self.size.X / math.max(#self.tabs, 1)
    for i, tab in ipairs(self.tabs) do
        local tx = self.pos.X + (i-1) * tabW
        local ty = self.pos.Y + 29
        local ts = Vector2.new(tabW, 24)
        local mp = mousePos()
        local hov = inRect(Vector2.new(tx, ty), ts, mp)
        tab._hoverT = lerp(tab._hoverT, hov and 1 or 0, CFG.AnimSpeed * 3)

        local isActive = (self.activeTab == i)
        local bgC = isActive and CFG.TabActive
            or lerpColor(CFG.TabBG, CFG.TabHover, tab._hoverT)

        if not tab._bg then
            tab._bg   = mkRect(Vector2.new(tx, ty), ts, bgC, 1)
            tab._text = mkText(
                Vector2.new(tx + tabW/2 - (#tab.name * 3.5), ty + 5),
                tab.name, CFG.Text, 13
            )
            table.insert(self.drawings, tab._bg)
            table.insert(self.drawings, tab._text)
        else
            tab._bg.Position = Vector2.new(tx, ty)
            tab._bg.Size     = ts
            tab._bg.Color    = bgC
            tab._text.Position = Vector2.new(tx + tabW/2 - (#tab.name * 3.5), ty + 5)
            tab._text.Color  = isActive and CFG.Accent or CFG.Text
        end

        if hov and mouseDown() and not self._tabClicked then
            self._tabClicked = true
            self.activeTab = i
        end
    end
    if not mouseDown() then self._tabClicked = false end
end

-- ─────────────────────────────────────────────
-- Elements — added per tab
-- ─────────────────────────────────────────────
function Window:button(tabIdx, label, callback)
    local tab = self.tabs[tabIdx]
    if not tab then return end
    local el = {
        type     = "button",
        label    = label,
        callback = callback,
        _bg      = nil,
        _text    = nil,
        _hoverT  = 0,
        _pressT  = 0,
    }
    table.insert(tab.elements, el)
end

function Window:toggle(tabIdx, label, default, callback)
    local tab = self.tabs[tabIdx]
    if not tab then return end
    local el = {
        type     = "toggle",
        label    = label,
        value    = default or false,
        callback = callback,
        _knobX   = 0,  -- animated knob position
        _bg      = nil,
        _knob    = nil,
        _text    = nil,
        _hoverT  = 0,
    }
    table.insert(tab.elements, el)
    return el  -- caller can read .value
end

function Window:slider(tabIdx, label, min, max, default, callback)
    local tab = self.tabs[tabIdx]
    if not tab then return end
    local el = {
        type     = "slider",
        label    = label,
        min      = min,
        max      = max,
        value    = default or min,
        callback = callback,
        _fillW   = 0,  -- animated fill width
        _bg      = nil,
        _fill    = nil,
        _knob    = nil,
        _text    = nil,
        _valText = nil,
        _dragging= false,
    }
    table.insert(tab.elements, el)
    return el
end

function Window:label(tabIdx, text, color)
    local tab = self.tabs[tabIdx]
    if not tab then return end
    table.insert(tab.elements, {
        type  = "label",
        label = text,
        color = color or CFG.TextDim,
        _text = nil,
    })
end

function Window:separator(tabIdx)
    local tab = self.tabs[tabIdx]
    if not tab then return end
    table.insert(tab.elements, { type = "sep", _line = nil })
end

-- ─────────────────────────────────────────────
-- Render loop — call every RenderStepped
-- ─────────────────────────────────────────────
function Window:render()
    if not self.visible then
        for _, d in ipairs(self.drawings) do d.Visible = false end
        return
    end

    -- open/close animation
    self._alpha  = lerp(self._alpha,  self._targetA,  CFG.AnimSpeed * 2)
    self._scaleY = lerp(self._scaleY, self._targetSY, CFG.AnimSpeed * 2)
    local animH  = self.size.Y * self._scaleY

    -- drag
    local mp = mousePos()
    if inRect(self.pos, Vector2.new(self.size.X, 28), mp) and mouseDown() and not self.dragging then
        self.dragging   = true
        self.dragOffset = self.pos - mp
    end
    if not mouseDown() then self.dragging = false end
    if self.dragging then
        self.pos = mp + self.dragOffset
    end

    -- base
    self._bg.Position      = self.pos
    self._bg.Size          = Vector2.new(self.size.X, animH)
    self._bg.Transparency  = self._alpha * CFG.WinAlpha
    self._bg.Visible       = true
    self._border.Position  = self.pos
    self._border.Size      = Vector2.new(self.size.X, animH)
    self._border.Visible   = true
    self._titleBG.Position = self.pos
    self._titleBG.Visible  = true
    self._titleText.Position = self.pos + Vector2.new(8, 7)
    self._titleText.Visible  = true
    self._accentLine.From  = self.pos + Vector2.new(0, 28)
    self._accentLine.To    = self.pos + Vector2.new(self.size.X, 28)
    self._accentLine.Visible = true

    self:_drawTabs()

    -- content area cursor
    local contentY   = self.pos.Y + 29 + 24 + 8
    local contentX   = self.pos.X + 10
    local contentW   = self.size.X - 20
    local elH        = 28
    local elPad      = 6

    local curTab = self.tabs[self.activeTab]
    if not curTab then return end

    -- hide all elements of non-active tabs
    for i, tab in ipairs(self.tabs) do
        if i ~= self.activeTab then
            for _, el in ipairs(tab.elements) do
                if el._bg   then el._bg.Visible   = false end
                if el._text then el._text.Visible  = false end
                if el._fill then el._fill.Visible  = false end
                if el._knob then el._knob.Visible  = false end
                if el._knob2 then el._knob2.Visible = false end
                if el._valText then el._valText.Visible = false end
                if el._line then el._line.Visible  = false end
            end
        end
    end

    for _, el in ipairs(curTab.elements) do
        local elY   = contentY
        local elPos = Vector2.new(contentX, elY)
        local elSize= Vector2.new(contentW, elH)
        local inW   = inRect(elPos, elSize, mp)
        local clip  = (elY + elH) <= (self.pos.Y + animH - 4)

        if el.type == "label" then
            if not el._text then
                el._text = mkText(elPos, el.label, el.color, 13)
                table.insert(self.drawings, el._text)
            end
            el._text.Position = elPos + Vector2.new(2, 7)
            el._text.Color    = el.color
            el._text.Visible  = clip
            contentY = contentY + 22 + elPad

        elseif el.type == "sep" then
            if not el._line then
                el._line = mkLine(
                    Vector2.new(contentX, contentY + 10),
                    Vector2.new(contentX + contentW, contentY + 10),
                    CFG.WinBorder, 1
                )
                table.insert(self.drawings, el._line)
            end
            el._line.From    = Vector2.new(contentX, contentY + 10)
            el._line.To      = Vector2.new(contentX + contentW, contentY + 10)
            el._line.Visible = clip
            contentY = contentY + 20 + elPad

        elseif el.type == "button" then
            el._hoverT = lerp(el._hoverT, inW and 1 or 0, CFG.AnimSpeed * 4)
            el._pressT = lerp(el._pressT, 0, CFG.AnimSpeed * 6)
            local bgC  = lerpColor(CFG.BtnBG, CFG.BtnHover, el._hoverT)

            if not el._bg then
                el._bg   = mkRect(elPos, elSize, bgC, 1)
                el._text = mkText(
                    elPos + Vector2.new(contentW/2 - #el.label * 3.5, 7),
                    el.label, CFG.Text, 13
                )
                table.insert(self.drawings, el._bg)
                table.insert(self.drawings, el._text)
            end
            el._bg.Position = elPos
            el._bg.Size     = elSize
            el._bg.Color    = bgC
            el._bg.Visible  = clip
            el._text.Position = elPos + Vector2.new(contentW/2 - #el.label * 3.5, 7)
            el._text.Visible  = clip

            if inW and mouseDown() and not el._held then
                el._held  = true
                el._pressT = 1
                el._bg.Color = CFG.BtnActive
                if el.callback then el.callback() end
            end
            if not mouseDown() then el._held = false end

            contentY = contentY + elH + elPad

        elseif el.type == "toggle" then
            local togW  = 36
            local togH  = 18
            local togPos= elPos + Vector2.new(contentW - togW - 4, (elH - togH)/2)
            local inTog = inRect(togPos, Vector2.new(togW, togH), mp)
            el._hoverT  = lerp(el._hoverT, inTog and 1 or 0, CFG.AnimSpeed * 4)

            local targetKnobX = el.value and (togW - togH - 2) or 2
            el._knobX = lerp(el._knobX or 2, targetKnobX, CFG.AnimSpeed * 5)
            local bgC = lerpColor(CFG.ToggleOff, CFG.ToggleOn, el.value and 1 or 0)

            if not el._bg then
                el._bg   = mkRect(togPos, Vector2.new(togW, togH), bgC, 1)
                el._knob = mkRect(
                    togPos + Vector2.new(el._knobX, 2),
                    Vector2.new(togH - 4, togH - 4),
                    Color3.new(1,1,1), 1
                )
                el._text = mkText(elPos + Vector2.new(2, 7), el.label, CFG.Text, 13)
                table.insert(self.drawings, el._bg)
                table.insert(self.drawings, el._knob)
                table.insert(self.drawings, el._text)
            end
            el._bg.Position   = togPos
            el._bg.Color      = bgC
            el._bg.Visible    = clip
            el._knob.Position = togPos + Vector2.new(el._knobX, 2)
            el._knob.Visible  = clip
            el._text.Position = elPos + Vector2.new(2, 7)
            el._text.Visible  = clip

            if inTog and mouseDown() and not el._held then
                el._held  = true
                el.value  = not el.value
                if el.callback then el.callback(el.value) end
            end
            if not mouseDown() then el._held = false end

            contentY = contentY + elH + elPad

        elseif el.type == "slider" then
            local sH    = 10
            local sPos  = elPos + Vector2.new(0, elH - sH - 4)
            local sSize = Vector2.new(contentW, sH)
            local inS   = inRect(sPos, sSize, mp)
            local t     = (el.value - el.min) / (el.max - el.min)
            local targetFW = t * contentW
            el._fillW   = lerp(el._fillW or 0, targetFW, CFG.AnimSpeed * 4)

            if not el._bg then
                el._bg   = mkRect(sPos, sSize, CFG.SliderBG, 1)
                el._fill = mkRect(sPos, Vector2.new(el._fillW, sH), CFG.SliderFill, 1)
                el._knob = mkRect(
                    sPos + Vector2.new(el._fillW - 5, -3),
                    Vector2.new(10, sH + 6), CFG.Accent, 1
                )
                el._text    = mkText(elPos + Vector2.new(2, 2), el.label, CFG.Text, 13)
                el._valText = mkText(
                    elPos + Vector2.new(contentW - 30, 2),
                    tostring(math.floor(el.value)), CFG.Accent, 13
                )
                table.insert(self.drawings, el._bg)
                table.insert(self.drawings, el._fill)
                table.insert(self.drawings, el._knob)
                table.insert(self.drawings, el._text)
                table.insert(self.drawings, el._valText)
            end

            if (inS or el._dragging) and mouseDown() then
                el._dragging = true
                local rx     = math.clamp(mp.X - sPos.X, 0, contentW)
                el.value     = el.min + (rx / contentW) * (el.max - el.min)
                el.value     = math.floor(el.value * 100) / 100
                if el.callback then el.callback(el.value) end
            end
            if not mouseDown() then el._dragging = false end

            el._bg.Position   = sPos
            el._bg.Visible    = clip
            el._fill.Position = sPos
            el._fill.Size     = Vector2.new(math.max(el._fillW, 0), sH)
            el._fill.Visible  = clip
            el._knob.Position = sPos + Vector2.new(el._fillW - 5, -3)
            el._knob.Visible  = clip
            el._text.Position = elPos + Vector2.new(2, 2)
            el._text.Visible  = clip
            el._valText.Text  = tostring(math.floor(el.value * 10) / 10)
            el._valText.Position = elPos + Vector2.new(contentW - 30, 2)
            el._valText.Visible  = clip

            contentY = contentY + elH + elPad
        end
    end
end

function Window:open()
    self.visible  = true
    self._targetA = 1
    self._targetSY= 1
end

function Window:close()
    self._targetA = 0
    self._targetSY= 0
    -- fully hide after animation; handled in render alpha check
    task.delay(0.4, function() if self._alpha < 0.05 then self.visible = false end end)
end

function Window:toggle_visible()
    if self.visible and self._targetA == 1 then
        self:close()
    else
        self:open()
    end
end

function Window:destroy()
    for _, d in ipairs(self.drawings) do
        d:Remove()
    end
    self.drawings = {}
end

return OllieLib
