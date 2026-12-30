local _, ns = ...
local UI = {}
ns.UI = UI

----------------------------------------------------------------------
-- Look: dark slate panels, thin gold edge, gold accents.
----------------------------------------------------------------------
UI.C = {
    bg       = { 0.065, 0.06, 0.085, 0.95 },
    bg2      = { 0.11, 0.10, 0.14, 0.95 },
    edge     = { 0.91, 0.69, 0.29, 0.55 },
    gold     = { 0.91, 0.69, 0.29 },
    goldL    = { 1.0, 0.87, 0.55 },
    text     = { 0.92, 0.90, 0.86 },
    dim      = { 0.60, 0.58, 0.55 },
    ready    = { 0.45, 0.85, 0.45 },
    almost   = { 1.0, 0.76, 0.25 },
    later    = { 0.95, 0.42, 0.35 },
    high     = { 0.50, 0.50, 0.50 },
    done     = { 0.40, 0.70, 0.95 },
    accept   = { 1.0, 0.82, 0.16 },
    turnin   = { 1.0, 0.82, 0.16 },
    ["do"]   = { 0.94, 0.47, 0.35 },
    talk     = { 0.75, 0.85, 1.0 },
    enter    = { 0.91, 0.69, 0.29 },
    walk     = { 0.80, 0.80, 0.80 },
    fly      = { 0.47, 0.78, 1.0 },
    boat     = { 0.47, 0.78, 1.0 },
    hearth   = { 0.55, 0.90, 0.55 },
}
local C = UI.C

function UI.Hex(c) return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end

UI.ICON = {
    accept = "icon_accept", turnin = "icon_turnin", ["do"] = "icon_do", talk = "icon_talk",
    enter = "icon_enter", walk = "icon_walk", fly = "icon_fly", boat = "icon_boat",
    zeppelin = "icon_zeppelin", tram = "icon_tram", airship = "icon_airship", hearth = "icon_hearth",
    lock = "icon_lock", check = "icon_check", warn = "icon_warn", levelup = "icon_levelup",
}

function UI.Icon(parent, size, kind)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    if kind then UI.SetIcon(t, kind) end
    return t
end

-- the icons are painted in full colour: no tint unless asked (e.g. greyed out)
function UI.SetIcon(tex, kind, color)
    tex:SetTexture(ns.MEDIA .. (UI.ICON[kind] or kind))
    local c = color or { 1, 1, 1 }
    tex:SetVertexColor(c[1], c[2], c[3])
end

local WHITE = "Interface\\Buttons\\WHITE8x8"
function UI.Backdrop(f, bg, edge)
    if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local b, e = bg or C.bg, edge or C.edge
    f:SetBackdropColor(b[1], b[2], b[3], b[4] or 1)
    f:SetBackdropBorderColor(e[1], e[2], e[3], e[4] or 1)
end

function UI.Text(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size or 12, flags or "")
    local c = color or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    return fs
end

-- Movable window with header, logo, title and close button
function UI.Window(name, w, h, title, keepOnEscape)
    local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(w, h)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.window[name] = { p, rp, x, y }
    end)
    local pos = ns.db.window[name]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    UI.Backdrop(f, { 0.05, 0.05, 0.07, 0.97 }, { C.gold[1], C.gold[2], C.gold[3], 0.7 })

    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetTexture(ns.MEDIA .. "panel_bg", "REPEAT", "REPEAT")
    bg:SetHorizTile(true)
    bg:SetVertTile(true)
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetAlpha(0.9)

    local head = f:CreateTexture(nil, "BORDER")
    head:SetTexture(ns.MEDIA .. "header")
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(36)
    f.head = head

    -- brass corners (the art is the top-left one, mirrored for the others)
    local function Corner(point, l, r, t, b, x, y)
        local c = f:CreateTexture(nil, "OVERLAY", nil, 2)
        c:SetTexture(ns.MEDIA .. "frame_corner")
        c:SetTexCoord(l, r, t, b)
        c:SetSize(22, 22)
        c:SetPoint(point, x, y)
    end
    Corner("BOTTOMLEFT", 0, 1, 1, 0, -3, -3)
    Corner("BOTTOMRIGHT", 1, 0, 1, 0, 3, -3)
    Corner("TOPRIGHT", 1, 0, 0, 1, 3, 3)

    local logo = f:CreateTexture(nil, "OVERLAY", nil, 3)
    logo:SetTexture(ns.MEDIA .. "logo")
    logo:SetSize(46, 46)
    logo:SetPoint("TOPLEFT", -12, 12)
    f.logo = logo

    f.title = UI.Text(f, 14, C.goldL, "OUTLINE")
    f.title:SetPoint("TOPLEFT", 40, -10)
    f.title:SetText(title)
    f.sub = UI.Text(f, 10, C.dim)
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, -1)

    -- close button: framed, kept clear of the brass corner
    local close = UI.HeadButton(f, "x", "Close", function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -26, -9)
    f.close = close
    if not keepOnEscape then tinsert(UISpecialFrames, name) end -- Escape closes it
    return f
end

-- Small framed header button (close, minimize): dark square, brass edge
-- small gear in the header: opens the settings
function UI.GearButton(parent)
    local b = UI.HeadButton(parent, "", "Settings", function() if ns.Options then ns.Options.Open() end end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    b.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetDesaturated(true)
    b:HookScript("OnEnter", function(self) self.icon:SetDesaturated(false) end)
    b:HookScript("OnLeave", function(self) self.icon:SetDesaturated(true) end)
    return b
end

-- a header button with an icon (Dungeons, Rep): the same size as the gear
function UI.IconHeadButton(parent, icon, tip, onClick)
    local b = UI.HeadButton(parent, "", tip, onClick)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(icon)
    b.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetDesaturated(true)
    b:HookScript("OnEnter", function(self) self.icon:SetDesaturated(false) end)
    b:HookScript("OnLeave", function(self) self.icon:SetDesaturated(true) end)
    return b
end

function UI.HeadButton(parent, glyph, tip, onClick)
    local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    b:SetSize(18, 18)
    UI.Backdrop(b, { 0.08, 0.07, 0.10, 0.9 }, { C.gold[1], C.gold[2], C.gold[3], 0.6 })
    b.t = UI.Text(b, 12, C.goldL, "OUTLINE")
    b.t:SetPoint("CENTER", 0, 1)
    b.t:SetJustifyH("CENTER")
    b.t:SetText(glyph)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(1, 0.87, 0.55, 1)
        self.t:SetTextColor(1, 1, 1)
        if tip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(tip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.6)
        self.t:SetTextColor(C.goldL[1], C.goldL[2], C.goldL[3])
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Vertical scrollbar for a ScrollFrame whose child height changes:
-- arrow buttons, a draggable brass handle, mouse wheel. Hidden when all fits.
function UI.ScrollBar(parent, scroll, child)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(14)
    local up = CreateFrame("Button", nil, bar)
    up:SetSize(14, 14)
    up:SetPoint("TOP")
    up:SetNormalTexture(ns.MEDIA .. "scroll_up")
    up:SetHighlightTexture(ns.MEDIA .. "scroll_up", "ADD")
    local down = CreateFrame("Button", nil, bar)
    down:SetSize(14, 14)
    down:SetPoint("BOTTOM")
    down:SetNormalTexture(ns.MEDIA .. "scroll_down")
    down:SetHighlightTexture(ns.MEDIA .. "scroll_down", "ADD")
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(ns.MEDIA .. "scroll_track")
    track:SetPoint("TOP", up, "BOTTOM", 0, -1)
    track:SetPoint("BOTTOM", down, "TOP", 0, 1)
    track:SetWidth(10)
    local thumb = CreateFrame("Button", nil, bar)
    thumb:SetWidth(12)
    thumb:SetFrameLevel(bar:GetFrameLevel() + 3)
    thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
    thumb.tex:SetTexture(ns.MEDIA .. "scroll_thumb")
    thumb.tex:SetAllPoints()

    local function Max() return math.max(0, child:GetHeight() - scroll:GetHeight()) end
    local function Usable() return math.max(1, bar:GetHeight() - 30) end
    local function Update()
        local max = Max()
        bar:SetShown(max > 1)
        if max <= 1 then scroll:SetVerticalScroll(0) return end
        local view = scroll:GetHeight()
        local h = math.max(28, math.min(90, Usable() * view / child:GetHeight()))
        thumb:SetHeight(h)
        local v = math.min(max, scroll:GetVerticalScroll())
        local y = (Usable() - h) * (v / max)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", up, "BOTTOM", 0, -1 - y)
    end
    local function ScrollTo(v)
        scroll:SetVerticalScroll(math.max(0, math.min(Max(), v)))
        Update()
    end
    local STEP = 50
    up:SetScript("OnClick", function() ScrollTo(scroll:GetVerticalScroll() - STEP) end)
    down:SetScript("OnClick", function() ScrollTo(scroll:GetVerticalScroll() + STEP) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) ScrollTo(scroll:GetVerticalScroll() - delta * STEP) end)
    -- drag the handle
    thumb:RegisterForDrag("LeftButton")
    -- drag only while the button is held: the drag ends when it is let go,
    -- wherever the mouse is then
    local function StopDrag(self) self:SetScript("OnUpdate", nil) end
    thumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local _, cy = GetCursorPosition()
        self.startY, self.startV = cy / self:GetEffectiveScale(), scroll:GetVerticalScroll()
        self:SetScript("OnUpdate", function(me)
            if not IsMouseButtonDown("LeftButton") then StopDrag(me) return end
            local _, y = GetCursorPosition()
            y = y / me:GetEffectiveScale()
            local range = Usable() - me:GetHeight()
            if range > 0 then ScrollTo(me.startV + (me.startY - y) / range * Max()) end
        end)
    end)
    thumb:SetScript("OnMouseUp", StopDrag)
    thumb:SetScript("OnHide", StopDrag)
    -- click on the groove above/below the handle: one page up/down
    local groove = CreateFrame("Button", nil, bar)
    groove:SetPoint("TOP", up, "BOTTOM", 0, -1)
    groove:SetPoint("BOTTOM", down, "TOP", 0, 1)
    groove:SetWidth(14)
    groove:SetFrameLevel(thumb:GetFrameLevel() - 1)
    groove:SetScript("OnClick", function()
        local _, cy = GetCursorPosition()
        cy = cy / groove:GetEffectiveScale()
        local page = scroll:GetHeight() - 20
        if cy > thumb:GetBottom() then ScrollTo(scroll:GetVerticalScroll() - page)
        else ScrollTo(scroll:GetVerticalScroll() + page) end
    end)
    bar.Update = Update
    bar.ScrollTo = ScrollTo
    return bar
end

-- Flat button
function UI.Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 22)
    b.face = b:CreateTexture(nil, "BACKGROUND")
    b.face:SetTexture(ns.MEDIA .. "button")
    b.face:SetAllPoints()
    b.face:SetVertexColor(0.85, 0.85, 0.85)
    b.text = UI.Text(b, 11, C.goldL)
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    b.text:SetText(text)
    b:SetScript("OnEnter", function(self)
        self.face:SetVertexColor(1.15, 1.1, 1)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.face:SetVertexColor(0.85, 0.85, 0.85)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", onClick)
    return b
end

-- Thin progress bar
function UI.Bar(parent, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(h or 6)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    bg:SetColorTexture(0, 0, 0, 0.55)
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(ns.MEDIA .. "bar_frame")
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMLEFT")
    function f:SetValue(v)
        v = math.max(0, math.min(1, v or 0))
        self.v = v
        local w = self:GetWidth()
        fill:SetWidth(math.max(0.01, w * v))
        fill:SetTexCoord(0, math.max(0.01, v), 0, 1) -- reveal, don't squash
        fill:SetShown(v > 0)
    end
    f:SetScript("OnSizeChanged", function(self) self:SetValue(self.v) end)
    return f
end

function UI.Divider(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(ns.MEDIA .. "divider")
    t:SetHeight(8)
    t:SetAlpha(0.9)
    return t
end
