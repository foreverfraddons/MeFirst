-- MeFirst: the look (colours, font, rounded boxes, small controls, motion)
--
-- Matches the author's other addon, Questicus: flat dark panels, copper and
-- gold. With Questicus installed its current colours, font and corners are read
-- (never changed), so both follow the theme you picked there.

local _, ns = ...
local T = {}
ns.T = T
local WHITE = "Interface\\Buttons\\WHITE8x8"
T.MEDIA = "Interface\\AddOns\\MeFirst\\Media\\"

local function hex(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end
T.c = {
    bg = hex("131210"), bg2 = hex("1d1e20"), line = hex("3a3632"),
    accent = hex("e0a87f"), gold = hex("f0c060"), text = hex("ffffff"), dim = hex("a6a6a6"),
    good = hex("40ff59"), head1 = hex("0c0b0a"), head2 = hex("070707"),
    bad = hex("ff6152"), dark = hex("0a0a0a"), black = hex("000000"),
}
T.font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
T.corners = "slight"      -- or "round", "square": Questicus' own choice
T.lineAlpha = 1            -- 0: Questicus' borders are set to none
-- a corner's radius: r is the slight one
local function Radius(r)
    if T.corners == "square" then return 0 end
    if T.corners == "round" and r >= 4 then return r > 4 and 8 or 6 end
    return r
end

-- everything drawn in a theme colour keeps a painter, run again when the look changes
local painters = {}
function T.OnPaint(fn) painters[#painters + 1] = fn fn() return fn end
function T.Paint() for _, fn in ipairs(painters) do fn() end end

-- a colour: a name from T.c, { r, g, b } or a function that returns one
function T.Col(c)
    if type(c) == "function" then c = c() end
    if type(c) == "string" then c = T.c[c] end
    return c or T.c.text
end
-- a towards b
function T.Mix(a, b, p)
    a, b = T.Col(a), T.Col(b)
    return { a[1] + (b[1] - a[1]) * p, a[2] + (b[2] - a[2]) * p, a[3] + (b[3] - a[3]) * p }
end

-- take over Questicus' current look, if it's there; repaints only when something changed
function T.Sync()
    local changed = false
    pcall(function()
        local Q = rawget(_G, "Questicus")
        local q = type(Q) == "table" and Q.T
        if type(q) ~= "table" or type(q.c) ~= "table" then return end
        for _, k in ipairs({ "bg", "bg2", "line", "accent", "gold", "text", "dim", "good", "head1", "head2" }) do
            local v, own = q.c[k], T.c[k]
            if type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" and type(v[3]) == "number"
                and (v[1] ~= own[1] or v[2] ~= own[2] or v[3] ~= own[3]) then
                own[1], own[2], own[3], changed = v[1], v[2], v[3], true
            end
        end
        if type(q.FONT) == "string" and q.FONT ~= "" and q.FONT ~= T.font then T.font, changed = q.FONT, true end
        local a = type(q.c.line) == "table" and q.c.line[4] == 0 and 0 or 1
        if a ~= T.lineAlpha then T.lineAlpha, changed = a, true end
        local k = type(q.Corners) == "function" and q.Corners()
        if (k == "slight" or k == "round" or k == "square") and k ~= T.corners then T.corners, changed = k, true end
    end)
    if changed then T.Paint() end
    return changed
end

---------------------------------------------------------------------------
-- Boxes with rounded corners, drawn on whole screen pixels so every edge is
-- the same thickness at any UI scale. Media/corners holds each corner size
-- (1-16 pixels) in its own cell: filled, and as an arc 1-3 pixels thick.
---------------------------------------------------------------------------

local function ScaleOf(f)
    local s = f.GetEffectiveScale and f:GetEffectiveScale()
    return (type(s) == "number" and s > 0) and s or 1
end
-- one screen pixel in f's units
function T.Pixel(f)
    local _, h
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    return 768 / ((type(h) == "number" and h > 0) and h or 768) / ScaleOf(f)
end

local CORNERS = { TL = { 0, 0 }, TR = { 1, 0 }, BL = { 0, 1 }, BR = { 1, 1 } }
local function Pieces(f, layer, sub, fill)
    local p = {}
    for k in pairs(CORNERS) do p[k] = f:CreateTexture(nil, layer, nil, sub) p[k]:SetTexture(T.MEDIA .. "corners") end
    for _, k in ipairs(fill and { "C", "T", "B" } or { "T", "B", "L", "R" }) do
        p[k] = f:CreateTexture(nil, layer, nil, sub)
        p[k]:SetTexture(WHITE)
    end
    return p
end

local function Place(f, p, fill, thick, radius)
    local px = T.Pixel(f)
    local one = math.max(1, math.floor(1 / px + 0.5))            -- a thin line, in screen pixels
    local n = math.floor(Radius(radius) / px + 0.5)
    local w, h = f:GetWidth(), f:GetHeight()
    if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then n = math.min(n, math.floor(math.min(w, h) / 2 / px)) end
    local r, th = n * px, one * thick * px
    local cell = math.max(1, math.min(16, n))
    local row = fill and 0 or math.max(1, math.min(3, math.floor(one * thick * cell / math.max(1, n) + 0.5)))
    local u0, v0 = (cell - 1) * 16 / 256, row * 16 / 64
    local u1, v1 = u0 + cell / 256, v0 + cell / 64
    for k, flip in pairs(CORNERS) do
        local t = p[k]
        t:ClearAllPoints()
        if n > 0 then
            local a, b, c, d = u0, u1, v0, v1
            if flip[1] == 1 then a, b = b, a end
            if flip[2] == 1 then c, d = d, c end
            t:SetTexCoord(a, b, c, d)
            t:SetSize(r, r)
            local at = (flip[2] == 1 and "BOTTOM" or "TOP") .. (flip[1] == 1 and "RIGHT" or "LEFT")
            t:SetPoint(at, f, at, 0, 0)
            t:Show()
        else
            t:Hide()
        end
    end
    for _, k in ipairs({ "C", "T", "B", "L", "R" }) do if p[k] then p[k]:ClearAllPoints() end end
    if fill then
        p.C:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -r) p.C:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, r)
        for _, e in ipairs({ "T", "B" }) do
            local side = e == "T" and "TOP" or "BOTTOM"
            p[e]:SetPoint(side .. "LEFT", f, side .. "LEFT", r, 0) p[e]:SetPoint(side .. "RIGHT", f, side .. "RIGHT", -r, 0)
            p[e]:SetHeight(math.max(px, r))
            if n > 0 then p[e]:Show() else p[e]:Hide() end
        end
    else
        local v = math.max(r, th)
        p.T:SetPoint("TOPLEFT", f, "TOPLEFT", r, 0) p.T:SetPoint("TOPRIGHT", f, "TOPRIGHT", -r, 0) p.T:SetHeight(th)
        p.B:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", r, 0) p.B:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, 0) p.B:SetHeight(th)
        p.L:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -v) p.L:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, v) p.L:SetWidth(th)
        p.R:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -v) p.R:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, v) p.R:SetWidth(th)
    end
end

-- gives f a filled, bordered body. o = { fill, line, alpha, thick, radius }; line = false: no border.
-- Returns box:Set(fill, line) to recolour it.
function T.Box(f, o)
    o = o or {}
    local box = { fill = o.fill or "bg2", line = o.line == nil and "line" or o.line }
    local body = Pieces(f, "BACKGROUND", 0, true)
    local edge = o.line ~= false and Pieces(f, "BORDER", 5, false) or nil
    local function layout()
        Place(f, body, true, 1, o.radius or 4)
        if edge then Place(f, edge, false, o.thick or 1, o.radius or 4) end
    end
    local function paint()
        local c = T.Col(box.fill)
        for _, t in pairs(body) do t:SetVertexColor(c[1], c[2], c[3], o.alpha or 1) end
        if edge then
            c = T.Col(box.line)
            -- (a hover or a picked one still shows its accent border)
            local a = box.line == "line" and T.lineAlpha or 1
            for _, t in pairs(edge) do t:SetVertexColor(c[1], c[2], c[3], a) end
        end
    end
    function box:Set(fill, line)
        if fill then self.fill = fill end
        if line then self.line = line end
        paint()
    end
    box.Layout = layout
    T.OnPaint(function() layout() paint() end)
    if f.HookScript then f:HookScript("OnSizeChanged", layout) f:HookScript("OnShow", layout) end
    f.box = box
    return box
end

function T.Text(parent, size, color, flags)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    fs.color = color or "text"
    T.OnPaint(function()
        fs:SetFont(T.font, size or 13, flags or "")
        local c = T.Col(fs.color)
        fs:SetTextColor(c[1], c[2], c[3], 1)
    end)
    function fs:Tint(c)
        self.color = c
        c = T.Col(c)
        self:SetTextColor(c[1], c[2], c[3], 1)
    end
    return fs
end

-- one of MeFirst's own white icons, in a theme colour
function T.Icon(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(T.MEDIA .. name)
    t:SetSize(size, size)
    t.color = color or "text"
    local function paint() local c = T.Col(t.color) t:SetVertexColor(c[1], c[2], c[3], 1) end
    T.OnPaint(paint)
    function t:Tint(c) self.color = c paint() end
    return t
end

-- a plain strip of colour
function T.Fill(parent, color, layer, sub, alpha)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(WHITE)
    t.color = color
    local function paint() local c = T.Col(t.color) t:SetVertexColor(c[1], c[2], c[3], alpha or 1) end
    T.OnPaint(paint)
    function t:Tint(c) self.color = c paint() end
    return t
end

---------------------------------------------------------------------------
-- Motion: ns.Tween(key, seconds, step, done) calls step(0..1) every frame.
-- One hidden frame drives all of it and stops when nothing moves.
-- Animations off (Settings): everything is simply where it ends up.
---------------------------------------------------------------------------

T.OUT, T.BACK = 0.24, 0.2
local jobs = {}
local driver = CreateFrame("Frame", "MeFirstMotion", UIParent)
driver:Hide()
driver:SetScript("OnUpdate", function(self, el)
    el = math.min(el or 0, 0.05)      -- a slow frame isn't half the way
    local now = {}
    for k, j in pairs(jobs) do now[#now + 1] = { k, j } end
    for _, e in ipairs(now) do
        local k, j = e[1], e[2]
        if jobs[k] == j then
            j.t = j.t + el
            local p = math.min(1, j.t / j.dur)
            if p >= 1 then jobs[k] = nil end
            local q = 1 - p
            local ok, err = pcall(j.step, 1 - q * q * q)
            if ok and p >= 1 and j.done then ok, err = pcall(j.done) end
            if not ok then jobs[k] = nil if geterrorhandler then geterrorhandler()(err) end end
        end
    end
    if next(jobs) == nil then self:Hide() end
end)
function ns.Tween(key, dur, step, done)
    if not (ns.db and ns.db.animate) then
        jobs[key] = nil
        step(1)
        if done then done() end
        return
    end
    jobs[key] = { t = 0, dur = dur, step = step, done = done }
    driver:Show()
end
function ns.StopTween(key) jobs[key] = nil end

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------

function ns.Label(parent, text, font)
    local size, color = 13, "text"
    if font == "GameFontHighlightSmall" then size = 12
    elseif font == "GameFontNormalLarge" then size, color = 17, "accent"
    elseif font == "GameFontNormal" then size, color = 14, "gold" end
    local fs = T.Text(parent, size, color)
    fs:SetText(text or "")
    return fs
end

function ns.Tip(widget, text)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(text) == "function" and text(self) or text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function BtnFill() return T.Mix("bg2", "black", 0.15) end
local function SelFill() return T.Mix("bg2", "accent", 0.14) end
local function MainFill() return T.Mix("bg2", "accent", 0.26) end
T.SelFill = SelFill

-- o = { main = the page's one big action, size, h }
function ns.Button(parent, text, w, onClick, o)
    o = o or {}
    local b = CreateFrame("Button", nil, parent)
    b.mf = "button"
    b:SetSize(w or 100, o.h or 24)
    local rest, line = o.main and MainFill or BtnFill, o.main and "accent" or "line"
    local box = T.Box(b, { fill = rest, line = line })
    b.label = T.Text(b, o.size or 13, "gold")
    b.label:SetJustifyH("CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetWordWrap(false)
    b:SetFontString(b.label)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    local function calm() box:Set(b.sel and SelFill or rest, b.sel and "accent" or line) end
    b:HookScript("OnEnter", function() box:Set(nil, "accent") end)
    b:HookScript("OnLeave", calm)
    b:HookScript("OnDisable", function(self) self:SetAlpha(0.45) end)
    b:HookScript("OnEnable", function(self) self:SetAlpha(1) end)
    function b:SetSel(on) self.sel = on and true or false calm() end
    return b
end

-- a small square button with one of our icons
function ns.IconButton(parent, icon, size, onClick, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local box = T.Box(b, { fill = BtnFill })
    b.icon = T.Icon(b, icon, size - 10, "dim")
    b.icon:SetPoint("CENTER")
    b:SetScript("OnClick", onClick)
    b:HookScript("OnEnter", function() box:Set(nil, "accent") b.icon:Tint("text") end)
    b:HookScript("OnLeave", function() box:Set(nil, "line") b.icon:Tint("dim") end)
    if tip then ns.Tip(b, tip) end
    return b
end

-- on / off. A CheckButton underneath: OnClick sees the new state in GetChecked.
local switches = 0
function ns.Switch(parent)
    switches = switches + 1
    local id = "switch" .. switches
    local cb = CreateFrame("CheckButton", nil, parent)
    cb.mf = "switch"
    cb:SetSize(34, 18)
    local function on() return T.Mix("black", "accent", 0.75) end
    local box = T.Box(cb, { fill = "bg" })
    local knob = CreateFrame("Frame", nil, cb)
    knob:SetSize(12, 12)
    local face = T.Box(knob, { fill = "dim", line = false, radius = 3 })
    local at, target = 0, nil
    local function place(p) at = p knob:ClearAllPoints() knob:SetPoint("LEFT", cb, "LEFT", 3 + 16 * p, 0) end
    place(0)
    -- quietly: jump there (the page was just opened); else slide
    function cb:Look(quietly)
        local v = self:GetChecked() and 1 or 0
        if v == target then return end
        target = v
        box:Set(v == 1 and on or "bg")
        face:Set(v == 1 and "text" or "dim")
        local from = at
        if quietly then ns.StopTween(id) place(v) else ns.Tween(id, 0.15, function(p) place(from + (v - from) * p) end) end
    end
    cb:HookScript("OnEnter", function() box:Set(nil, "accent") end)
    cb:HookScript("OnLeave", function() box:Set(nil, "line") end)
    return cb
end

function ns.Input(parent, name, w)
    local e = CreateFrame("EditBox", name, parent)
    e.mf = "input"
    e:SetSize(w, 26)
    e:SetAutoFocus(false)
    e:SetMaxLetters(60)
    e:SetTextInsets(8, 8, 0, 0)
    local box = T.Box(e, { fill = "dark" })
    T.OnPaint(function()
        e:SetFont(T.font, 13, "")
        local c = T.c.text
        e:SetTextColor(c[1], c[2], c[3], 1)
    end)
    e:HookScript("OnEditFocusGained", function() box:Set(nil, "accent") end)
    e:HookScript("OnEditFocusLost", function() box:Set(nil, "line") end)
    return e
end
