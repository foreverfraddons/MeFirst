-- MeFirst: the drawer on the auction house, its tab and its pages
--
-- One window holds everything: Auctions, Alerts, Characters, Settings, Guide.
-- It slides out of the auction house where its tab sits: any of the four edges
-- (Alt + drag moves the tab).
-- Without Blizzard's window to hold it (another auction addon hides it, or the
-- setting is off) the same drawer floats as a window you can drag.

local _, ns = ...
local C = ns.C
local T = ns.T

local W, H = 400, 560                 -- the drawer; docked it's as high as the auction house
local HEAD, NAV = 32, 50
local PAD = 14
local TAB_W, TAB_H, TAB_Y = 42, 118, -100
ns.PAGE_W = W - 2 * PAD

---------------------------------------------------------------------------
-- A plain window in the same look (the first-time setup)
---------------------------------------------------------------------------

local function HeadBand(f)
    local band = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    band:SetTexture("Interface\\Buttons\\WHITE8x8")
    band:SetPoint("TOPLEFT", 2, -2)
    band:SetPoint("TOPRIGHT", -2, -2)
    band:SetHeight(HEAD - 2)
    T.OnPaint(function()
        local a, b = T.c.head1, T.c.head2
        band:SetVertexColor(1, 1, 1, 1)
        if not (CreateColor and band.SetGradient and pcall(band.SetGradient, band, "VERTICAL", CreateColor(b[1], b[2], b[3], 1), CreateColor(a[1], a[2], a[3], 1))) then
            band:SetVertexColor(a[1], a[2], a[3], 1)
        end
    end)
    local line = T.Fill(f, "line", "BORDER", 1)
    line:SetPoint("TOPLEFT", 2, -HEAD)
    line:SetPoint("TOPRIGHT", -2, -HEAD)
    line:SetHeight(1)
end

function ns.Window(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)        -- comes to the front when shown or clicked
    f:SetClampedToScreen(true)
    T.Box(f, { fill = "bg", thick = 2, radius = 5 })
    HeadBand(f)
    f:Hide()
    f.title = T.Text(f, 14, "gold")
    f.title:SetPoint("TOPLEFT", PAD, -9)
    f.title:SetText(title)
    f.close = ns.IconButton(f, "cross", 22, function() f:Hide() end)
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:HookScript("OnShow", function() T.Sync() ns.Tween(name, 0.18, function(p) f:SetAlpha(p) end) end)
    tinsert(UISpecialFrames, name) -- Escape closes it
    return f
end

---------------------------------------------------------------------------
-- The drawer
---------------------------------------------------------------------------

-- holder: where the open drawer belongs. It clips, so the drawer slides out
-- from behind the auction house's edge instead of over it.
local holder = CreateFrame("Frame", "MeFirstHolder", UIParent)
holder:SetSize(W, H)
holder:SetFrameStrata("DIALOG")
holder:SetToplevel(true)
holder:SetClampedToScreen(true)
holder:SetMovable(true)
holder:EnableMouse(false)
if holder.SetClipsChildren then holder:SetClipsChildren(true) end
ns.holder = holder

local main = CreateFrame("Frame", "MeFirstFrame", holder)
ns.main = main
main:SetSize(W, H)
main:SetPoint("TOPLEFT")
main:EnableMouse(true)
T.Box(main, { fill = "bg", thick = 2, radius = 5 })
HeadBand(main)
main:Hide()

main.title = T.Text(main, 14, "gold")
main.title:SetPoint("TOPLEFT", PAD, -9)
main.title:SetText("MeFirst")
main.close = ns.IconButton(main, "cross", 22, function() ns.CloseMain(true) end, function()
    return ns.docked and "Tuck MeFirst away" or "Close"
end)
main.close:SetPoint("TOPRIGHT", -6, -6)
main.scan = ns.Button(main, "Scan now", 78, function() ns.StartScan(true) end, { h = 22, size = 12 })
main.scan:SetPoint("RIGHT", main.close, "LEFT", -6, 0)
main.state = T.Text(main, 12, "dim")
main.state:SetPoint("LEFT", main.title, "RIGHT", 10, 0)
main.state:SetPoint("RIGHT", main.scan, "LEFT", -8, 0)
main.state:SetWordWrap(false)

-- floating: drag it by its title bar
local grip = CreateFrame("Frame", nil, main)
grip:SetPoint("TOPLEFT")
grip:SetPoint("BOTTOMRIGHT", main.scan, "BOTTOMLEFT", -4, -4)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
grip:SetScript("OnDragStart", function() if main.canMove then holder:StartMoving() end end)
grip:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    -- fixed to the auction house it didn't move: keep the spot saved for when it floats
    if not main.canMove then return end
    local p, _, rp, x, y = holder:GetPoint()
    ns.db.mainPos = { p, rp, x, y }
end)
main.grip = grip

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

local host = CreateFrame("ScrollFrame", nil, main)
host:SetPoint("TOPLEFT", PAD, -(HEAD + NAV + 12))
host:SetPoint("BOTTOMRIGHT", -PAD, 10)
host:EnableMouseWheel(true)
local thumb = T.Fill(main, "line", "ARTWORK", 2)
thumb:SetWidth(3)
thumb:Hide()

local pages = {}
ns.pages = pages
ns.page = "auctions"

local function Scroll(to)
    local p = pages[ns.page]
    local view, all = host:GetHeight() or 0, p and p.h or 0
    if view <= 0 then view = all end
    local room = math.max(0, all - view)
    to = math.max(0, math.min(room, to or (host:GetVerticalScroll() or 0)))
    host:SetVerticalScroll(to)
    if room < 1 then thumb:Hide() return end
    local len = math.max(24, view * view / all)
    thumb:SetHeight(len)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", host, "TOPRIGHT", PAD - 5, -(view - len) * to / room)
    thumb:Show()
end
ns.Scroll = Scroll
host:SetScript("OnMouseWheel", function(_, d) Scroll((host:GetVerticalScroll() or 0) - d * 50) end)
host:HookScript("OnSizeChanged", function() Scroll() end)

-- A page is a stack of blocks. p:Add(height, { when = fn, gap = n }) makes one;
-- p:Layout() stacks the ones that apply right now.
function ns.NewPage(key, parentKey)
    local p = CreateFrame("Frame", nil, host)
    p:SetSize(ns.PAGE_W, 1)
    p:Hide()
    p.key, p.nav, p.blocks, p.h = key, parentKey or key, {}, 1
    pages[key] = p
    function p:Add(h, o)
        local b = CreateFrame("Frame", nil, self)
        b:SetSize(ns.PAGE_W, h)
        b.h, b.o = h, o or {}
        self.blocks[#self.blocks + 1] = b
        return b
    end
    function p:Title(text)
        local b = self:Add(22)
        b.text = T.Text(b, 17, "accent")
        b.text:SetPoint("LEFT")
        b.text:SetText(text)
        return b
    end
    function p:Layout()
        local y = 0
        for _, b in ipairs(self.blocks) do
            local on = not b.o.when or b.o.when()
            b:SetShown(on and true or false)
            if on then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -y)
                b:SetHeight(b.h)
                y = y + b.h + (b.o.gap or 10)
            end
        end
        self.h = math.max(1, y)
        self:SetHeight(self.h)
        if pages[ns.page] == self then Scroll() end      -- not by key: the repost page keeps its item in .key
    end
    return p
end

-- everything that shows a setting redraws through here
local refreshers = {}
function ns.OnRefresh(fn) refreshers[#refreshers + 1] = fn end
function ns.UpdateOptions(quietly)
    if not ns.db then return end
    for _, fn in ipairs(refreshers) do fn(quietly) end
    local p = pages[ns.page]
    if p and p.Layout then p:Layout() end
end
function ns.Changed() ns.UpdateOptions() ns.UpdateMain() end

local navs = {}
-- glide = how far, and from which side, the new page comes in
function ns.GoTo(key, glide)
    local p = pages[key]
    if not p then return end
    local same = ns.page == key and p:IsShown()
    ns.page = key
    for k, o in pairs(pages) do if k ~= key then o:Hide() end end
    p:Show()
    if host.SetScrollChild then host:SetScrollChild(p) end
    if p.Open then p:Open() end
    ns.UpdateOptions(true)
    if not same then Scroll(0) end
    for _, b in ipairs(navs) do b:Look() end
    ns.UpdateMain()
    if same then return end
    glide = glide or 14
    ns.Tween("page", 0.2, function(e)
        host:SetAlpha(e)
        host:ClearAllPoints()
        host:SetPoint("TOPLEFT", PAD + glide * (1 - e), -(HEAD + NAV + 12))
        host:SetPoint("BOTTOMRIGHT", -PAD + glide * (1 - e), 10)
    end)
end

local band = T.Fill(main, function() return T.Mix("bg", "black", 0.25) end, "BACKGROUND", 3)
band:SetPoint("TOPLEFT", 2, -(HEAD + 1))
band:SetPoint("TOPRIGHT", -2, -(HEAD + 1))
band:SetHeight(NAV)
local bandLine = T.Fill(main, "line", "BORDER", 1)
bandLine:SetPoint("TOPLEFT", 2, -(HEAD + NAV))
bandLine:SetPoint("TOPRIGHT", -2, -(HEAD + NAV))
bandLine:SetHeight(1)

local NAVS = { { "auctions", "Auctions" }, { "alerts", "Alerts" }, { "people", "Characters" }, { "settings", "Settings" }, { "guide", "Guide" } }
local nw = (W - 4) / #NAVS
for i, n in ipairs(NAVS) do
    local b = CreateFrame("Button", nil, main)
    b.key = n[1]
    b:SetSize(nw, NAV - 1)
    b:SetPoint("TOPLEFT", 2 + (i - 1) * nw, -(HEAD + 1))
    b.bg = T.Fill(b, T.SelFill, "BACKGROUND", 4)
    b.bg:SetAllPoints()
    b.mark = T.Fill(b, "accent", "ARTWORK", 3)
    b.mark:SetPoint("BOTTOMLEFT") b.mark:SetPoint("BOTTOMRIGHT") b.mark:SetHeight(2)
    b.icon = T.Icon(b, n[1], 18, "dim")
    b.icon:SetPoint("TOP", 0, -8)
    b.label = T.Text(b, 11, "dim")
    b.label:SetPoint("BOTTOM", 0, 7)
    b.label:SetText(n[2])
    function b:Look()
        local on = pages[ns.page] and pages[ns.page].nav == self.key
        self.on = on
        self.bg:SetShown(on or self.over or false)
        self.bg:SetAlpha(on and 1 or 0.5)
        self.mark:SetShown(on and true or false)
        self.icon:Tint((on or self.over) and "text" or "dim")
        self.label:Tint((on or self.over) and "text" or "dim")
    end
    b:SetScript("OnClick", function(self) ns.GoTo(self.key) end)
    b:SetScript("OnEnter", function(self) self.over = true self:Look() end)
    b:SetScript("OnLeave", function(self) self.over = false self:Look() end)
    navs[i] = b
end
ns.navs = navs

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

-- tab.edge = the auction house edge it sits on: right, left, top or bottom
-- tab.side = the way the drawer opens from there: right, left, up or down
local tab = CreateFrame("Button", "MeFirstTab", UIParent)
ns.tab = tab
tab.edge, tab.side = "right", "right"
tab:SetSize(TAB_W, TAB_H)
tab:SetFrameStrata("DIALOG")
tab:SetToplevel(true)
tab:SetClampedToScreen(true)
-- the body reaches past the edge the tab hangs from and is clipped there: no border
-- or round corners on that side, so the tab grows out of the auction house
if tab.SetClipsChildren then tab:SetClipsChildren(true) end
tab:Hide()
local body = CreateFrame("Frame", nil, tab)
body:SetPoint("TOPLEFT") body:SetPoint("BOTTOMRIGHT")
local tabBox = T.Box(body, { fill = "bg", thick = 2, radius = 6 })
tab.body, tab.box = body, tabBox
local face = CreateFrame("Frame", nil, tab)
face:SetAllPoints()
face:SetFrameLevel((body:GetFrameLevel() or 1) + 2)
tab.mark = T.Icon(face, "mark", 26, "text")
tab.mark:SetPoint("TOP", 0, -12)
tab.badge = CreateFrame("Frame", nil, face)
tab.badge:SetSize(24, 20)
T.Box(tab.badge, { fill = "bad", line = false })
tab.count = T.Text(tab.badge, 13, "black")
tab.count:SetPoint("CENTER")
tab.count:SetJustifyH("CENTER")
tab.check = T.Icon(face, "check", 18, "good")
tab.arrow = T.Icon(face, "arrow", 12, "gold")
tab.arrow:SetPoint("BOTTOM", 0, 11)
-- lying down (top and bottom edge) it reads "MeFirst", like the auction house's own tabs
tab.label = T.Text(face, 13, "dim")
tab.label:SetText("MeFirst")
tab.label:SetWordWrap(false)
tab.line = T.Fill(face, "accent", "ARTWORK", 3)
tab.line:SetHeight(2)

-- a frame's edges in UIParent's units (each frame reports them in its own scale)
local function Edges(f)
    local ok, l, r, t, b, s = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom(), f:GetEffectiveScale() end)
    if not ok or not (l and r and t and b) then return nil end
    local u = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local k = ((type(s) == "number" and s > 0) and s or u) / ((u > 0) and u or 1)
    return l * k, r * k, t * k, b * k
end
ns.Edges = Edges

-- is there an auction house window to hold the drawer? (setting on, and Blizzard's
-- window is there; addons like TSM hide it, and then MeFirst floats on its own)
local function Dockable()
    return ns.db and ns.db.attach and AuctionHouseFrame and AuctionHouseFrame:IsShown() and true or false
end

function ns.UpdateTab()
    if not ns.db then return end
    local behind, total, known, quiet = 0, 0, 0, 0
    for key, o in pairs(ns.owned) do
        total = total + 1
        local st = ns.status[key]
        if st and not o.waiting then
            if st.at then known = known + 1 end      -- really checked, not just asked
            if (st.ahead or 0) > 0 then
                if ns.IsMuted(key) then quiet = quiet + 1 else behind = behind + 1 end
            end
        end
    end
    tab.quiet = quiet      -- behind, but muted
    tab.behind, tab.total, tab.known = behind, total, known
    -- the arrow points the way the drawer will move
    local left = main.isOpen and true or false
    if tab.side == "left" then left = not left end
    tab.arrow.dir = left and "<" or ">"
    if left then tab.arrow:SetTexCoord(1, 0, 0, 1) else tab.arrow:SetTexCoord(0, 1, 0, 1) end
    tab.count:SetText(behind > 0 and tostring(behind) or "")
    tab.badge:SetShown(behind > 0)
    tab.check:SetShown(behind == 0 and known > 0)      -- only once something was really checked
    local flat = tab.edge == "top" or tab.edge == "bottom"
    local lit = tab.over or tab.moving
    tab.mark:SetShown(not flat)
    tab.arrow:SetShown(not flat)
    tab.label:SetShown(flat)
    tab.line:SetShown(flat and main.isOpen and true or false)
    tab.label:Tint((lit or main.isOpen) and "text" or "dim")
    tabBox:Set(nil, lit and "accent" or "line")
end

-- the look for the edge it's on
local function Dress()
    local e = tab.edge
    local flat = e == "top" or e == "bottom"
    local past = 12       -- more than the roundest corner
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", e == "right" and -past or 0, e == "bottom" and past or 0)
    body:SetPoint("BOTTOMRIGHT", e == "left" and past or 0, e == "top" and -past or 0)
    tab.badge:ClearAllPoints()
    tab.check:ClearAllPoints()
    tab.label:ClearAllPoints()
    tab.line:ClearAllPoints()
    if flat then
        tab.badge:SetSize(22, 18)
        tab.check:SetSize(14, 14)
        tab.label:SetPoint("LEFT", 14, 0)
        tab.badge:SetPoint("RIGHT", -8, 0)
        tab.check:SetPoint("RIGHT", -12, 0)
        local at = e == "bottom" and "BOTTOM" or "TOP"
        tab.line:SetPoint(at .. "LEFT", 2, 0)
        tab.line:SetPoint(at .. "RIGHT", -2, 0)
    else
        tab.badge:SetSize(24, 20)
        tab.check:SetSize(18, 18)
        tab.badge:SetPoint("CENTER", 0, -3)
        tab.check:SetPoint("CENTER", 0, -3)
    end
end
Dress()

tab:SetScript("OnClick", function(self)
    if self.dragged then self.dragged = nil return end      -- letting go after a move isn't a click
    ns.ToggleMain()
end)
tab:SetScript("OnEnter", function(self)
    self.over = true
    ns.UpdateTab()
    if self.moving then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local t
    if self.total == 0 then t = "No active auctions found."
    elseif self.behind == 0 and self.known == 0 then t = "Your auctions haven't been checked yet."
    elseif self.behind == 0 then t = self.quiet > 0 and "Nobody seen ahead of you, apart from muted items." or "Nobody seen ahead of you."
    else t = "Someone is ahead of you on " .. self.behind .. " of your " .. self.total .. (self.total == 1 and " item." or " items.") end
    GameTooltip:SetText("MeFirst\n" .. t .. "\nClick to " .. (main.isOpen and "tuck it away." or "open.") .. "\nAlt + hold left click to move this tab.", 1, 1, 1, 1, true)
    GameTooltip:Show()
end)
tab:SetScript("OnLeave", function(self) self.over = false ns.UpdateTab() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Where it all goes, and how far out the drawer is (0 = tucked away, 1 = open)
---------------------------------------------------------------------------

-- What already hangs from the auction house's bottom or sticks out of its top: its
-- own tabs and the ones other addons add. Returns { { left, right, top, bottom, frame } }.
local function Neighbours(edge, l, r, t, b)
    local list, seen = {}, 0
    local function look(f, depth)
        if seen > 400 or type(f) ~= "table" or f == tab or f == holder then return end
        seen = seen + 1
        if (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
        local fl, fr, ft, fb = Edges(f)
        if fl then
            local w, h = fr - fl, ft - fb
            local hangs
            if edge == "bottom" then hangs = fb < b - 10 and ft < b + 14 and ft > b - 14
            else hangs = ft > t + 10 and fb > t - 14 and fb < t + 14 end
            if hangs and h >= 14 and h <= 60 and w >= 20 and w <= 260 and fr > l and fl < r + 200 then
                list[#list + 1] = { fl, fr, ft, fb, f }
                return
            end
        end
        if depth < 2 and f.GetChildren then
            for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end
        end
    end
    pcall(look, AuctionHouseFrame, 0)
    return list
end

-- the free spot nearest to where you want it, w wide, between lo and hi
local GAP, SNAP = 3, 18
local function FreeSpot(want, w, lo, hi, list)
    local function free(x)
        for _, n in ipairs(list) do if x < n[2] + GAP - 0.5 and x + w > n[1] - GAP + 0.5 then return false end end
        return true
    end
    hi = hi - w
    if hi < lo then return nil end
    want = math.max(lo, math.min(hi, want))
    local best
    for _, n in ipairs(list) do
        for _, x in ipairs({ n[2] + GAP, n[1] - GAP - w }) do
            if x >= lo - 0.5 and x <= hi + 0.5 and free(x) and (not best or math.abs(x - want) < math.abs(best - want)) then best = x end
        end
    end
    -- close to another tab it lines up against it
    if free(want) and not (best and math.abs(best - want) <= SNAP) then return want end
    return best      -- nil: the row is full
end

-- where you put the tab: an edge, and how far along it (from the top or the left)
local EDGES = { right = true, left = true, top = true, bottom = true }
local function Spot()
    local s = ns.db.tabSpot
    if type(s) == "table" and EDGES[s.edge] and type(s.at) == "number" and s.at == s.at then return s.edge, s.at end
    return "right", -TAB_Y
end

local spot = { x = 0, y = TAB_Y, h = H }     -- worked out by PlaceMain, used by Pull
local out = 0
local function Pull(p)
    out = p
    main:ClearAllPoints()
    if not ns.docked then
        main:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
        main:SetAlpha(p)
        return
    end
    main:SetAlpha(1)
    local e, side, ah = tab.edge, tab.side, AuctionHouseFrame
    local awayX, awayY = W * (1 - p), spot.h * (1 - p)
    main:SetPoint("TOPLEFT", holder, "TOPLEFT", side == "right" and -awayX or side == "left" and awayX or 0,
        side == "up" and -awayY or side == "down" and awayY or 0)
    -- opening away from the auction house, the tab rides on the drawer's edge
    tab:ClearAllPoints()
    if e == "right" then tab:SetPoint("TOPLEFT", ah, "TOPRIGHT", (side == "right" and W * p or 0) - 2, spot.y)
    elseif e == "left" then tab:SetPoint("TOPRIGHT", ah, "TOPLEFT", 2 - (side == "left" and W * p or 0), spot.y)
    elseif e == "top" then tab:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", spot.x, (side == "up" and spot.h * p or 0) - 2)
    else tab:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", spot.x, spot.y) end
end

-- the tab on the auction house, and which way there's room for the drawer.
-- Returns the drawer's height.
local PlaceDocked
function PlaceDocked(full)
    local ah = AuctionHouseFrame
    local l, r, t, b = Edges(ah)
    local known = l ~= nil
    local sw, sh = UIParent:GetRight() or 0, UIParent:GetTop() or 0
    local h = known and math.max(420, math.min(760, t - b)) or H
    if sh > 0 then h = math.min(h, sh) end
    local edge, at = Spot()
    if full or (not known and edge ~= "right" and edge ~= "left") then edge, at = "right", -TAB_Y end
    tab.edge = edge
    spot.h = h
    if edge == "right" or edge == "left" then
        tab:SetSize(TAB_W, TAB_H)
        -- outward; over the auction house when the screen ends there
        if edge == "right" then tab.side = (known and sw > 0 and r + W + TAB_W > sw) and "left" or "right"
        else tab.side = (known and l - W - TAB_W < 0) and "right" or "left" end
        spot.x = 0
        spot.y = -math.max(0, math.min((known and math.min(t - b, h) or H) - TAB_H, at))
        if edge == "right" then
            -- at the very edge of the screen the tab is pushed in: leave it room
            if tab.side == "left" then holder:SetPoint("TOPRIGHT", ah, "TOPRIGHT", -math.max(0, r + TAB_W - 2 - sw), 0)
            else holder:SetPoint("TOPLEFT", ah, "TOPRIGHT", -1, 0) end
        elseif tab.side == "right" then holder:SetPoint("TOPLEFT", ah, "TOPLEFT", math.max(0, TAB_W - 2 - l), 0)
        else holder:SetPoint("TOPRIGHT", ah, "TOPLEFT", 1, 0) end
        return h
    end
    -- top or bottom: a tab in the row, as high as the others and in their font
    local list = Neighbours(edge, l, r, t, b)
    local tabH, size, font = 30, 13, nil
    spot.y = 2
    local own = type(ah.Tabs) == "table" and ah.Tabs[1] or ah.BuyTab
    local like = list[1]
    for _, n in ipairs(list) do if n[5] == own then like = n end end
    if like then
        tabH = math.max(22, math.min(40, like[3] - like[4]))
        if edge == "bottom" then spot.y = like[3] - b end
        pcall(function()
            local fs = like[5].Text or like[5]:GetFontString()
            local f, z = fs:GetFont()
            local u = UIParent:GetEffectiveScale() or 1
            if type(f) == "string" and type(z) == "number" and z > 0 then font, size = f, z * (fs:GetEffectiveScale() or u) / u end
        end)
    end
    if edge == "bottom" then tabH = tabH + math.max(0, 2 - spot.y) spot.y = math.max(2, spot.y) end
    tab.label:SetFont(font or T.font, math.max(10, math.min(16, size)), "")
    local tabW = math.ceil((tab.label:GetStringWidth() or 50) + 14 + 40)
    tab:SetSize(tabW, tabH)
    local lo, hi = math.max(l, 0), sw > 0 and sw or r
    -- in the row; past its end when it's full; and if the screen ends there too, back to the right edge
    local x0 = FreeSpot(l + at, tabW, lo, math.min(r, hi), list) or FreeSpot(r, tabW, lo, hi, list)
    if not x0 then return PlaceDocked(true) end
    spot.x = x0 - l
    -- up from the top edge when there's room; otherwise over the auction house, which
    -- keeps the other tabs in reach
    tab.side = edge == "bottom" and "up" or (sh > 0 and t + h + tabH <= sh) and "up" or "down"
    local x = l + spot.x + tabW / 2 - W / 2
    x = math.max(l, math.min(math.max(l, r - W), x))
    if sw > 0 then x = math.max(0, math.min(sw - W, x)) end
    -- (at the very edge of the screen the tab is pushed in: leave it room there too)
    if edge == "bottom" then
        local up = math.max(0, tabH - spot.y - b)
        if sh > 0 then h = math.min(h, sh - b - up) end
        holder:SetPoint("BOTTOMLEFT", ah, "BOTTOMLEFT", x - l, up)
    elseif tab.side == "up" then holder:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", x - l, -1)
    else
        local down = sh > 0 and math.max(0, t + tabH - 2 - sh) or 0
        h = math.min(h, t - down)
        holder:SetPoint("TOPLEFT", ah, "TOPLEFT", x - l, -down)
    end
    spot.h = h
    return h
end

function ns.PlaceMain()
    T.Sync()
    local was, side, edge = ns.docked, tab.side, tab.edge
    ns.docked = Dockable() and ns.AHOpen() and true or false
    holder:ClearAllPoints()
    local h = H
    if ns.docked then
        main.canMove = false
        h = PlaceDocked()
        if tab.edge ~= edge then Dress() end
        tab:Show()
    else
        main.canMove = true
        tab.side, tab.edge = "right", "right"
        if tab.edge ~= edge then Dress() end
        tab:Hide()
        local pos = ns.db.mainPos
        if type(pos) == "table" and pos[1] then holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        else holder:SetPoint("CENTER", 300, 0) end
    end
    holder:SetHeight(h)
    main:SetHeight(h)
    -- docked, or changed sides, while it's still: put it where it now belongs
    if was ~= ns.docked or side ~= tab.side or edge ~= tab.edge then
        ns.StopTween("drawer")
        Pull(main.isOpen and 1 or 0)
        if not main.isOpen then main:Hide() end      -- it was on its way out
    else Pull(out) end
    ns.UpdateTab()
end

---------------------------------------------------------------------------
-- Alt + hold left click moves the tab around the auction house. It follows the
-- mouse along the nearest edge; an open drawer waits and opens again at the new spot.
---------------------------------------------------------------------------

local function Cursor()
    local x, y = GetCursorPosition()
    local u = UIParent:GetEffectiveScale() or 1
    if type(x) ~= "number" or type(y) ~= "number" or u <= 0 then return nil end
    return x / u, y / u
end

local function Follow()
    local x, y = Cursor()
    local l, r, t, b = Edges(AuctionHouseFrame)
    if not x or not l then return end
    local m = tab.moving
    -- a still hand moves nothing
    if not m.going then
        if math.abs(x - m.x) < 4 and math.abs(y - m.y) < 4 then return end
        m.going = true
    end
    local function far(px, py) return math.sqrt((x - px) ^ 2 + (y - py) ^ 2) end
    local cx, cy = math.max(l, math.min(r, x)), math.max(b, math.min(t, y))
    local d = { right = far(r, cy), left = far(l, cy), top = far(cx, t), bottom = far(cx, b) }
    local now = tab.edge
    local best = now
    -- a little stickiness, so it doesn't flicker at a corner
    for e, v in pairs(d) do if v < d[best] - (best == now and 12 or 0) then best = e end end
    local at
    if best == "right" or best == "left" then at = (t - y) - TAB_H / 2
    else at = (x - l) - ((best == now and tab:GetWidth() or 90) or 90) / 2 end
    ns.db.tabSpot = { edge = best, at = math.floor(math.max(0, at) + 0.5) }
    ns.PlaceMain()
end

local function Drop()
    local m = tab.moving
    if not m then return end
    tab.moving = nil
    tab:SetScript("OnUpdate", nil)
    ns.UpdateTab()
    if m.reopen and tab:IsShown() and ns.docked then ns.ShowMain() end
end

tab:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    self.dragged = nil
    if not IsAltKeyDown() or not ns.docked then return end
    local x, y = Cursor()
    if not x then return end
    self.dragged = true
    self.moving = { x = x, y = y, reopen = main.isOpen }
    GameTooltip:Hide()
    if main:IsShown() then
        ns.StopTween("drawer")
        local page = ns.page
        main.isOpen = false
        Pull(0)
        main:Hide()
        if page ~= "repost" then ns.GoTo(page) end      -- come back to the same page
    end
    ns.UpdateTab()
    self:SetScript("OnUpdate", function()
        if not IsMouseButtonDown("LeftButton") then Drop() return end
        Follow()
    end)
end)
tab:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then Drop() end end)
tab:SetScript("OnHide", function()
    -- still shown means the whole interface was hidden (Alt-Z): then the drawer comes back
    if tab.moving then
        if not tab:IsShown() then tab.moving.reopen = false end
        Drop()
    end
end)

-- keep "Checked" current, and the drawer on the right side, while it's open
local clock
local function StartClock()
    if clock then return end
    clock = C_Timer.NewTicker(5, function()
        -- (not while the whole interface is hidden: the other tabs can't be seen then)
        if (ns.docked or Dockable()) and AuctionHouseFrame:IsVisible() then ns.PlaceMain() end
        ns.UpdateMain()
    end)
end

-- Escape closes this stand-in, which then tucks the drawer away with its slide
local esc = CreateFrame("Frame", "MeFirstEscape", UIParent)
esc:Hide()
tinsert(UISpecialFrames, "MeFirstEscape")
esc:SetScript("OnHide", function()
    if esc:IsShown() then return end      -- the whole interface was hidden (Alt-Z), not Escape
    if main.isOpen then ns.CloseMain() end
end)

function ns.ShowMain(page)
    if page or not (pages[ns.page] and pages[ns.page]:IsShown()) then ns.GoTo(page or ns.page) end
    ns.PlaceMain()
    if not main.isOpen then
        main.isOpen = true
        esc:Show()
        main:Show()
        local from = out
        ns.Tween("drawer", T.OUT, function(e) Pull(from + (1 - from) * e) end)
    end
    holder:Raise()
    StartClock()
    ns.UpdateOptions(true)
    ns.UpdateMain()
end

-- mine = you closed it yourself (tab, X or /mf): remembered for next time.
-- Escape and the auction house closing don't count.
function ns.CloseMain(mine)
    if mine and ns.docked then ns.db.collapsed = true end
    if not main.isOpen then return end
    main.isOpen = false
    esc:Hide()
    local from = out
    ns.Tween("drawer", T.BACK, function(e) Pull(from * (1 - e)) end, function() if not main.isOpen then main:Hide() end end)
    ns.UpdateTab()
end
-- put everything back for the next opening. Called by hand as well: a frame that's
-- hidden while the whole interface is (Alt-Z) gets no OnHide.
function ns.Tidy()
    if clock then clock:Cancel() clock = nil end
    ns.StopTween("drawer")
    main.isOpen, out = false, 0
    esc:Hide()
    -- next time it opens on your auctions, not halfway through something
    if ns.page ~= "auctions" then ns.GoTo("auctions") end
    ns.UpdateTab()
end
function ns.HideMain()
    main.isOpen = false
    main:Hide()
    ns.Tidy()
    tab:Hide()
end
main:SetScript("OnHide", function()
    if main:IsShown() then return end    -- the whole interface was hidden (Alt-Z), not the drawer
    ns.Tidy()
end)

function ns.ToggleMain()
    if main.isOpen then ns.CloseMain(true) return end
    if Dockable() then ns.db.collapsed = false end
    ns.ShowMain()
end

-- show MeFirst the way it's set up: tab only, drawer open, or floating
local lastDock
local openedAt = -1e9
local function Apply()
    lastDock = Dockable()
    if lastDock and ns.db.collapsed then
        if main:IsShown() then main:Hide() end
        ns.PlaceMain()
    else
        ns.ShowMain()
    end
end

-- another addon can show or hide Blizzard's window while the auction house is open
local hookedAH = false
local function HookAH()
    if hookedAH or not AuctionHouseFrame then return end
    hookedAH = true
    local function Changed()
        C_Timer.After(0.1, function()
            if not ns.AHOpen() or Dockable() == lastDock then return end
            if Dockable() then Apply() return end
            -- gone right after opening: that addon replaces Blizzard's window, so float
            if GetTime() - openedAt < 2 then Apply() return end
            lastDock = false
            ns.PlaceMain()
        end)
    end
    -- our own child frame hears the window come and go, even if another addon
    -- replaces the window's own scripts
    local watch = CreateFrame("Frame", nil, AuctionHouseFrame)
    watch:SetScript("OnShow", Changed)
    watch:SetScript("OnHide", Changed)
end

-- the auction house opened. Its window can appear a moment after the game's
-- event (the first time, it's still loading), so look again shortly.
function ns.OpenAtAH()
    HookAH()
    lastDock = nil
    openedAt = GetTime()
    if Dockable() or not ns.db.attach then Apply() end
    for _, d in ipairs({ 0.3, 1.5 }) do
        C_Timer.After(d, function()
            if not ns.AHOpen() then return end
            HookAH()
            if Dockable() ~= lastDock then Apply()
            elseif lastDock then ns.PlaceMain() end
        end)
    end
end

-- the "keep it on the auction house" setting was changed (from the open drawer, or
-- the setup): stay open where it now belongs
function ns.DockChanged()
    if main.isOpen then lastDock = Dockable() ns.PlaceMain()
    elseif ns.AHOpen() then Apply() end
end

---------------------------------------------------------------------------
-- The Auctions page
---------------------------------------------------------------------------

local auctions = ns.NewPage("auctions")
local head = auctions:Title("My auctions")
head.sum = T.Text(head, 12, "dim")
head.sum:SetPoint("RIGHT")
head.sum:SetJustifyH("RIGHT")
local empty = auctions:Add(60)
empty.text = T.Text(empty, 13, "dim")
empty.text:SetPoint("TOPLEFT", 0, -4)
empty.text:SetWidth(ns.PAGE_W)

local rows = {}
main.rows = rows
local ROW_H, STEP = 48, 54

local function ItemIcon(id)
    local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    local ok, tex
    if f and id then ok, tex = pcall(f, id) end
    return ok and tex or "Interface\\Icons\\INV_Misc_QuestionMark"
end
ns.ItemIcon = ItemIcon
-- "[Thorium Bar]" in its quality colour, without the brackets
function ns.ItemName(link) return ((link or "?"):gsub("|H.-|h", ""):gsub("|h", ""):gsub("%[(.-)%]", "%1")) end

-- a game icon with trimmed edges in a thin dark frame
function ns.GameIcon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    T.Box(f, { fill = "black", line = false, radius = 3 })
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return f
end

-- The game's own tooltip for one of my items, with MeFirst's lines under it.
-- extra() may return one more line.
function ns.ItemTip(owner, key, extra)
    local o, st = ns.owned[key], ns.status[key]
    if not o then return end
    local tip, k = GameTooltip, o.itemKey or {}
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local function try(fn, ...)
        if type(tip[fn]) ~= "function" then return false end
        return pcall(tip[fn], tip, ...) and (tip:NumLines() or 1) > 0
    end
    -- the full link has gear's exact stats; a name without one falls back to the item
    local shown = type(o.link) == "string" and o.link:find("|Hitem:", 1, true) and try("SetHyperlink", o.link)
    if not shown and k.itemID then
        shown = try("SetItemKey", k.itemID, k.itemLevel or 0, k.itemSuffix or 0) or try("SetHyperlink", "item:" .. k.itemID)
    end
    if shown then tip:AddLine(" ") else tip:SetText(ns.ItemName(o.link), 1, 1, 1) end
    local function line(t, tint) local c = T.Col(tint) tip:AddLine(t, c[1], c[2], c[3], true) end
    local behind = st and (st.ahead or 0) > 0
    line(st and st.text or (ns.Short(key)), behind and "bad" or "text")
    local left, soon, n, last = ns.TimeLeft(o)
    if left then
        line(n > 1 and left ~= last and (n .. " auctions up: first ends in " .. left .. ", last in " .. last)
            or n > 1 and (n .. " auctions up, time left: " .. left) or ("Time left: " .. left), soon and "gold" or "text")
    end
    if ns.IsMuted(key) then line("Muted: no alerts for this item.", "gold") end
    local more = extra and extra()
    if more then line(more, "dim") end
    tip:Show()
end

function ns.MuteTip(key)
    if ns.IsMuted(key) then return "Muted: this item doesn't alert you.\nClick to turn its alerts back on." end
    return "Mute this item.\nIt stays on the list and is still checked, but it won't alert you or count in the red number."
end

function ns.ShowMuteTip(owner, key)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.MuteTip(key), 1, 1, 1, 1, true)
    GameTooltip:Show()
end

local function NewRow(i)
    local r = CreateFrame("Button", nil, auctions)
    r:SetSize(ns.PAGE_W, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(32 + (i - 1) * STEP))
    local box = T.Box(r, { fill = "bg2" })
    r.icon = ns.GameIcon(r, 32)
    r.icon:SetPoint("LEFT", 9, 0)
    -- the bell: mute this item
    local bell = CreateFrame("Button", nil, r)
    r.bell = bell
    bell:SetSize(24, 22)
    bell.icon = T.Icon(bell, "alerts", 15, "dim")
    bell.icon:SetPoint("CENTER")
    function bell:Paint()
        local off = r.key and ns.IsMuted(r.key)
        self.icon:SetTexture(T.MEDIA .. (off and "mute" or "alerts"))
        self.icon:Tint(self.over and "text" or off and "gold" or "dim")
    end
    bell:SetScript("OnClick", function(self)
        if not r.key then return end
        ns.ToggleMute(r.key)
        self:GetScript("OnEnter")(self)
    end)
    bell:SetScript("OnEnter", function(self)
        self.over = r.key
        self:Paint()
        ns.ShowMuteTip(self, r.key)
    end)
    bell:SetScript("OnLeave", function(self) self.over = nil self:Paint() GameTooltip:Hide() end)
    r.act = T.Text(r, 12, "gold")
    r.act:SetPoint("TOPRIGHT", -32, -9)
    r.act:SetJustifyH("RIGHT")
    r.act:SetHeight(14)      -- also when empty: the texts beside it line up on it
    r.left = T.Text(r, 12, "dim")
    r.left:SetPoint("BOTTOMRIGHT", -10, 8)
    r.left:SetJustifyH("RIGHT")
    r.left:SetHeight(14)
    r.name = T.Text(r, 13, "text")
    r.name:SetPoint("TOPLEFT", 51, -8)
    r.name:SetPoint("RIGHT", r.act, "LEFT", -8, 0)
    r.name:SetWordWrap(false)
    r.sub = T.Text(r, 12, "dim")
    r.sub:SetPoint("BOTTOMLEFT", 51, 8)
    r.sub:SetPoint("RIGHT", r.left, "LEFT", -8, 0)
    r.sub:SetWordWrap(false)
    r:SetScript("OnClick", function(self) GameTooltip:Hide() if self.go then ns.ShowRepost(self.key) end end)
    r:SetScript("OnEnter", function(self)
        if self.go then box:Set(nil, "accent") end
        self.over = self.key
        ns.ItemTip(self, self.key, function() return self.go and "Click to see what you can do." end)
    end)
    r:SetScript("OnLeave", function(self) self.over = nil box:Set(nil, "line") GameTooltip:Hide() end)
    rows[i] = r
    return r
end

-- the state of an item in a few words, and its colour (the tooltip has all of it)
function ns.Short(key)
    local st, o = ns.status[key], ns.owned[key]
    if not st then return "Not checked yet", "dim" end
    if o and o.waiting then return "Cancelled, on its way back by mail", "dim" end
    if (st.ahead or 0) > 0 then
        local short = st.short or st.text or ""
        -- spam protection is holding the alert: they may still be posting
        if ns.held[key] then short = short:gsub(", front.*", "") .. ", waiting for them to stop" end
        if ns.IsMuted(key) then return short, "dim" end
        return short, function() return T.Mix("bad", "text", 0.25) end
    end
    return st.short or st.text or "", "dim"
end

local function DrawAuctions()
    local keys = {}
    for k in pairs(ns.owned) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local sa = ns.status[a] and ns.status[a].ahead or 0
        local sb = ns.status[b] and ns.status[b].ahead or 0
        if sa ~= sb then return sa > sb end
        return (ns.owned[a].link or a) < (ns.owned[b].link or b)
    end)
    for i, k in ipairs(keys) do
        local r = rows[i] or NewRow(i)
        local o, st = ns.owned[k], ns.status[k]
        r.key = k
        r.go = ns.CanRepost and ns.CanRepost(k) or false
        r.icon.tex:SetTexture(ItemIcon(o.itemKey and o.itemKey.itemID))
        r.name:SetText(ns.ItemName(o.link))
        local short, tint = ns.Short(k)
        r.sub:SetText(short)
        r.sub:Tint(tint)
        r.full = st and st.text or short
        local left, soon = ns.TimeLeft(o)
        r.left:SetText(left and (left .. " left") or "")
        r.left:Tint(soon and "gold" or "dim")
        r.act:ClearAllPoints()
        r.act:SetPoint(left and "TOPRIGHT" or "RIGHT", -32, left and -9 or 0)
        r.bell:ClearAllPoints()
        r.bell:SetPoint(left and "TOPRIGHT" or "RIGHT", -5, left and -5 or 0)
        r.bell:Paint()
        r.ready = false
        if o.waiting then
            -- a cancelled listing: offer Post once it's back in the bags
            r.ready = ns.FindInBags(o, ns.kind[k] or "commodity") > 0
            r.act:SetText(r.ready and "Post" or "In the mail")
            r.act:Tint(r.ready and "gold" or "dim")
        elseif r.go then
            r.ready = true
            r.act:SetText("Repost")
            r.act:Tint(ns.IsMuted(k) and "dim" or "gold")
        elseif st and st.mine and (st.ahead or 0) == 0 then
            r.act:SetText("First")
            r.act:Tint("good")
        else
            r.act:SetText("")
        end
        r:Show()
        -- the list moved under the mouse: the tooltip follows the item that's there now
        if r.over and r.over ~= k then r:GetScript("OnEnter")(r) end
        if r.bell.over and r.bell.over ~= k then r.bell:GetScript("OnEnter")(r.bell) end
    end
    for i = #keys + 1, #rows do rows[i].key = nil if rows[i].over or rows[i].bell.over then rows[i].over, rows[i].bell.over = nil, nil GameTooltip:Hide() end rows[i]:Hide() end
    if #keys == 0 then
        head.sum:SetText("")
        empty.text:SetText(ns.AHOpen() and "No active auctions found. Post something and it shows up here."
            or "Open the auction house and your auctions show up here.")
    else
        head.sum:SetText((tab.behind or 0) > 0 and ("Someone is ahead on " .. tab.behind .. " of " .. #keys) or (tab.known or 0) > 0 and ((tab.quiet or 0) > 0 and "Only muted items are behind" or "Nobody seen ahead of you") or "Not checked yet")
        empty.text:SetText("")
    end
    empty.h = #keys == 0 and 60 or #keys * STEP
    auctions:Layout()
end

local function Ago(t)
    if not t or not time then return "never" end
    local d = time() - t
    if d < 5 then return "just now" end
    if d < 60 then return d .. "s ago" end
    return math.floor(d / 60) .. "m ago"
end

function ns.UpdateMain()
    if ns.UpdateRepost then ns.UpdateRepost() end
    ns.UpdateTab()
    if not ns.db or not main:IsShown() then return end
    main.scan:SetEnabled(ns.AHOpen())
    if not ns.AHOpen() then main.state:SetText("")
    elseif ns.IsScanning() then main.state:SetText(C.gold .. "Checking, " .. ns.QueueLeft() .. " left" .. C.r)
    else main.state:SetText("Checked " .. Ago(ns.lastScan)) end
    if ns.page == "auctions" then DrawAuctions() end
end
