-- MeFirst: shared widgets and the status window beside the auction house

local _, ns = ...
local C = ns.C

---------------------------------------------------------------------------
-- Shared look: black background, orc-green edge
---------------------------------------------------------------------------

function ns.Skin(f)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    f:SetBackdropColor(0.04, 0.05, 0.04, 1)
    f:SetBackdropBorderColor(0.25, 0.75, 0.25, 1)
    -- a solid layer of our own as well, so nothing behind shows through
    -- (on some clients the backdrop alone draws lighter than set)
    if not f.solid then
        f.solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        f.solid:SetPoint("TOPLEFT", 2, -2)
        f.solid:SetPoint("BOTTOMRIGHT", -2, 2)
        f.solid:SetColorTexture(0.04, 0.05, 0.04, 1)
    end
end

function ns.Window(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)        -- comes to the front when shown or clicked
    f:SetClampedToScreen(true)
    ns.Skin(f)
    f:Hide()
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText(title)
    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("TOPRIGHT", 2, 2)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if self.canMove ~= false then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() if self.OnMoved then self:OnMoved() end end)
    tinsert(UISpecialFrames, name) -- Escape closes it
    return f
end

function ns.Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 100, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function ns.Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

function ns.Tip(widget, text)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Status window
---------------------------------------------------------------------------

local ROWS = 12
local main = ns.Window("MeFirstFrame", 340, 330, C.green .. "MeFirst" .. C.r)
ns.main = main

main.state = ns.Label(main, "", "GameFontHighlightSmall")
main.state:SetPoint("TOPLEFT", main.title, "BOTTOMLEFT", 0, -4)
main.state:SetWidth(300)

main.lines, main.reposts = {}, {}
for i = 1, ROWS do
    local fs = ns.Label(main, "", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 12, -50 - (i - 1) * 19)
    fs:SetWidth(250)
    fs:SetWordWrap(false)
    main.lines[i] = fs
    -- one Repost button per line, shown when there's something to do
    local b = CreateFrame("Button", nil, main, "UIPanelButtonTemplate")
    b:SetSize(58, 18)
    b:SetPoint("TOPRIGHT", -8, -47 - (i - 1) * 19)
    b:SetText("Repost")
    b:Hide()
    b:SetScript("OnClick", function(self) if self.key then ns.ShowRepost(self.key) end end)
    ns.Tip(b, "Get back in front: post more at the front price, or cancel to repost. One click, one action.")
    main.reposts[i] = b
end

-- more items than lines: the mouse wheel scrolls the list
main.offset = 0
main:EnableMouseWheel(true)
main:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, math.min((self.total or 0) - ROWS, self.offset - delta))
    ns.UpdateMain()
end)

main.scan = ns.Button(main, "Scan now", 96, function() ns.StartScan(true) end)
main.scan:SetPoint("BOTTOMLEFT", 10, 10)
main.settings = ns.Button(main, "Settings", 96, function() ns.ShowOptions() end)
main.settings:SetPoint("LEFT", main.scan, "RIGHT", 6, 0)
main.help = ns.Button(main, "Guide", 96, function() ns.ShowGuide(1) end)
main.help:SetPoint("LEFT", main.settings, "RIGHT", 6, 0)

function main:OnMoved()
    local p, _, rp, x, y = self:GetPoint()
    ns.db.mainPos = { p, rp, x, y }
end

-- Other addons (Auctionator, TSM, sell helpers) often dock their own window
-- to the right of the auction house too. Find the windows already lined up
-- there and go after the last one, so MeFirst never sits on top of them.
-- If there's no room on the right, go to the left of the auction house.
-- a frame's edges in UIParent's units (each frame reports them in its own scale)
local function Edges(f)
    local ok, l, r, t, b, s = pcall(function() return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom(), f:GetEffectiveScale() end)
    if not ok or not (l and r and t and b) then return nil end
    local u = (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local k = ((type(s) == "number" and s > 0) and s or u) / ((u > 0) and u or 1)
    return l * k, r * k, t * k, b * k
end
ns.Edges = Edges
local function Docked(ah)
    local out = {}
    local ok, kids = pcall(function() return { UIParent:GetChildren() } end)
    if not ok then return out end
    local _, right, top, bottom = Edges(ah)
    if not right then return out end
    for _, f in ipairs(kids) do
        -- everything about another frame is checked inside pcall: a forbidden
        -- or odd frame must never stop MeFirst from opening
        local fine, use = pcall(function()
            if f == main or f == ah or (f.IsForbidden and f:IsForbidden()) or not f:IsShown() then return false end
            local l, r, t, b = Edges(f)
            if not l then return false end
            local w, h = r - l, t - b
            return w >= 120 and h >= 120 and w < 900 and l >= right - 40 and l <= right + 60 and t > bottom and b < top
        end)
        if fine and use then out[#out + 1] = f end
    end
    return out
end
function ns.FreeSpot()
    local ah = AuctionHouseFrame
    local anchor = ah
    -- follow the chain: a window beside the AH, then one beside that, and so on
    for _ = 1, 4 do
        local nextOne
        for _, f in ipairs(Docked(anchor)) do
            if not nextOne or (Edges(f) or 0) < (Edges(nextOne) or 0) then nextOne = f end
        end
        if not nextOne then break end
        anchor = nextOne
    end
    local screen = UIParent:GetRight() or (GetScreenWidth and GetScreenWidth()) or 0
    local _, aright = Edges(anchor)
    if anchor ~= ah and screen > 0 and (aright or 0) + 4 + (main:GetWidth() or 340) > screen then
        return ah, "left"
    end
    return anchor, "right"
end

function ns.PlaceMain()
    main:ClearAllPoints()
    -- beside Blizzard's window when it's showing; other AH addons may hide it,
    -- and then the window keeps its own spot
    if ns.db.attach and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
        main.canMove = false
        local okf, anchor, side = pcall(ns.FreeSpot)
        if not okf or not anchor then anchor, side = AuctionHouseFrame, "right" end
        if side == "left" then
            main:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -4, 0)
        else
            main:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
        end
    else
        main.canMove = true
        local pos = ns.db.mainPos
        if type(pos) == "table" and pos[1] then
            main:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        else
            main:SetPoint("CENTER", 300, 0)
        end
    end
end

-- keep "Last checked" current while the window is open
local clock
function ns.ShowMain()
    ns.PlaceMain() main:Show() main:Raise() ns.UpdateMain()
    for _, d in ipairs({ 0.3, 1.5 }) do
        C_Timer.After(d, function() if main:IsShown() and ns.db.attach then ns.PlaceMain() end end)
    end
    if not clock then clock = C_Timer.NewTicker(5, function() ns.UpdateMain() end) end
end
function ns.HideMain() main:Hide() end
main:SetScript("OnHide", function() if clock then clock:Cancel() clock = nil end end)
function ns.ToggleMain() if main:IsShown() then main:Hide() else ns.ShowMain() end end

local function Ago(t)
    if not t or not time then return "never" end
    local d = time() - t
    if d < 5 then return "just now" end
    if d < 60 then return d .. "s ago" end
    return math.floor(d / 60) .. "m ago"
end

function ns.UpdateMain()
    if ns.UpdateRepost then ns.UpdateRepost() end
    if not ns.db or not main:IsShown() then return end
    if not ns.AHOpen() then
        main.state:SetText(C.grey .. "Open the auction house to watch your auctions." .. C.r)
    elseif ns.IsScanning() then
        main.state:SetText(C.gold .. "Scanning... (" .. ns.QueueLeft() .. " left)" .. C.r)
    else
        local auto = ns.db.auto and ("auto every " .. ns.db.interval .. "s") or "auto off"
        main.state:SetText(C.grey .. "Last checked " .. Ago(ns.lastScan) .. "  |  " .. auto .. C.r)
    end

    local keys = {}
    for k in pairs(ns.owned) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local sa = ns.status[a] and ns.status[a].ahead or 0
        local sb = ns.status[b] and ns.status[b].ahead or 0
        if sa ~= sb then return sa > sb end
        return (ns.owned[a].link or a) < (ns.owned[b].link or b)
    end)

    main.total = #keys
    main.offset = math.max(0, math.min(math.max(0, #keys - ROWS), main.offset or 0))
    if #keys > ROWS then
        main.state:SetText(main.state:GetText() .. C.grey .. "  |  " .. (main.offset + 1) .. "-" .. math.min(#keys, main.offset + ROWS)
            .. " of " .. #keys .. " (scroll)" .. C.r)
    end
    for i, fs in ipairs(main.lines) do
        local k = keys[i + main.offset]
        local b = main.reposts[i]
        b.key = nil
        b:Hide()
        if k and ns.CanRepost and ns.CanRepost(k) then
            local o = ns.owned[k]
            if o.waiting then
                -- a cancelled listing: offer Post once it's back in the bags
                local have = ns.FindInBags(o, ns.kind[k] or "commodity")
                if have > 0 then b:SetText("Post") b.key = k b:Show() end
            else
                b:SetText("Repost") b.key = k b:Show()
            end
        end
        if k then
            local st = ns.status[k]
            fs:SetText((ns.owned[k].link or "?") .. "  " .. (st and st.text or (C.grey .. "not checked yet" .. C.r)))
        elseif i == 1 then
            fs:SetText(C.grey .. "No active auctions found." .. C.r)
        else
            fs:SetText("")
        end
    end
end
