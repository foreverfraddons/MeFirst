-- A small fake WoW client: just enough of the API for MeFirst to load and run.
-- Every frame method that isn't modelled is a harmless no-op.

M = { T = 0, log = {}, chat = {}, whispers = {}, sounds = {}, flashes = 0, banners = {}, errors = {} }

function M.reset_logs()
    M.chat, M.whispers, M.sounds, M.banners, M.flashes = {}, {}, {}, {}, 0
end

---------------------------------------------------------------- clock / timers
local timers = {}
function time() return 1800000000 + math.floor(M.T) end
function GetTime() return M.T end
C_Timer = {}
function C_Timer.After(d, fn) timers[#timers + 1] = { at = M.T + d, fn = fn } end
function C_Timer.NewTicker(d, fn)
    local t = { cancelled = false }
    function t:Cancel() self.cancelled = true end
    local function tick() if not t.cancelled then fn() C_Timer.After(d, tick) end end
    C_Timer.After(d, tick)
    return t
end
local advanceTimers
-- frames with an OnUpdate run at 20 frames a second while shown
function M.advance(dt)
    local left = dt
    while left > 0 do
        local moving = {}
        for _, f in ipairs(M.frames()) do if f._scripts.OnUpdate and f._shown then moving[#moving + 1] = f end end
        if #moving == 0 then break end
        local step = math.min(0.05, left)
        advanceTimers(step)
        for _, f in ipairs(moving) do if f._shown then f._scripts.OnUpdate(f, step) end end
        left = left - step
    end
    if left > 0 then advanceTimers(left) end
end
function advanceTimers(dt)
    local target = M.T + dt
    while true do
        local best, bi
        for i, t in ipairs(timers) do if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end end
        if not best then break end
        table.remove(timers, bi)
        M.T = math.max(M.T, best.at)
        local ok, err = pcall(best.fn)
        if not ok then M.errors[#M.errors + 1] = err end
    end
    M.T = target
end
function M.pending_timers() return #timers end

---------------------------------------------------------------- widgets
function geterrorhandler() return function(e) M.errors[#M.errors + 1] = e end end
local frames = {}
local W = {}
W.__index = function(self, k)
    local m = rawget(W, k)
    if m then return m end
    if type(k) == "string" and k:match("^[A-Z]") then return function() end end
    return nil
end
local function widget(kind, name, parent)
    local w = setmetatable({ _kind = kind, _name = name, _parent = parent, _shown = true, _scripts = {}, _ev = {},
        _text = "", _checked = false, _enabled = true, _focus = false }, W)
    if name then _G[name] = w end
    if type(parent) == "table" then parent._children = parent._children or {} table.insert(parent._children, w) end
    return w
end
-- children hear their parent come and go, as in the game
local function tellChildren(self, what)
    for _, c in ipairs(self._children or {}) do
        if c._shown then if c._scripts[what] then c._scripts[what](c) end tellChildren(c, what) end
    end
end
function W:Show() local was = self._shown self._shown = true if not was then if self._scripts.OnShow then self._scripts.OnShow(self) end tellChildren(self, "OnShow") end end
function W:Hide() local was = self._shown self._shown = false if was then if self._scripts.OnHide then self._scripts.OnHide(self) end tellChildren(self, "OnHide") end end
function W:IsShown() return self._shown end
function W:IsVisible() return self._shown end
function W:SetShown(v) if v then self:Show() else self:Hide() end end
function W:SetText(t) self._text = t end
function W:GetText() return self._text end
function W:SetChecked(v) self._checked = v and true or false end
function W:GetChecked() return self._checked end
function W:SetEnabled(v) self._enabled = v and true or false end
function W:IsEnabled() return self._enabled end
function W:SetScript(k, fn) self._scripts[k] = fn end
function W:GetScript(k) return self._scripts[k] end
function W:HookScript(k, fn)
    local old = self._scripts[k]
    self._scripts[k] = function(...) if old then old(...) end fn(...) end
end
function W:RegisterEvent(e) self._ev[e] = true end
function W:UnregisterEvent(e) self._ev[e] = nil end
function W:CreateFontString() return widget("FontString", nil, self) end
function W:CreateTexture() return widget("Texture", nil, self) end
function W:HasFocus() return self._focus end
function W:SetFocus() self._focus = true end
function W:ClearFocus()
    if self._focus then self._focus = false if self._scripts.OnEditFocusLost then self._scripts.OnEditFocusLost(self) end end
end
function W:GetPoint() return "CENTER", UIParent, "CENTER", 10, 20 end
-- simple geometry for placement tests: M.geom(frame, left, top, width, height)
function M.geom(f, l, t, w, h) f._geom = { l = l, t = t, w = w, h = h } end
function W:GetLeft() return self._geom and self._geom.l end
function W:GetTop() return self._geom and self._geom.t end
function W:GetWidth() return (self._geom and self._geom.w) or self._w end
function W:GetHeight() return (self._geom and self._geom.h) or self._h end
function W:GetRight() return self._geom and (self._geom.l + self._geom.w) end
function W:GetBottom() return self._geom and (self._geom.t - self._geom.h) end
function W:GetEffectiveScale() return self._scale or 1 end
function W:GetChildren() return (table.unpack or unpack)(self._children or {}) end
function W:SetPoint(...) self._lastPoint = { ... } end
function W:SetAlpha(a) self._alpha = a end
function W:GetAlpha() return self._alpha or 1 end
function W:GetName() return self._name end
-- test helpers
-- a click is a hardware event: restricted auction calls are only allowed inside
-- one, and only one of them per click (as Blizzard enforces)
function W:Click()
    if self._scripts.OnClick then
        M.inClick, M.restrictedThisClick = true, 0
        local ok, err = pcall(self._scripts.OnClick, self, "LeftButton")
        M.inClick = false
        if not ok then error(err, 0) end
    end
end
function W:ClickCheck() self._checked = not self._checked self:Click() end

function CreateFrame(kind, name, parent, template)
    local f = widget(kind, name, parent)
    f._template = template
    frames[#frames + 1] = f
    return f
end
function M.frames() return frames end
function M.fire(ev, ...)
    for _, f in ipairs(frames) do
        if f._ev[ev] and f._scripts.OnEvent then
            local ok, err = pcall(f._scripts.OnEvent, f, ev, ...)
            if not ok then M.errors[#M.errors + 1] = ev .. ": " .. tostring(err) end
        end
    end
end

UIParent = widget("Frame", "UIParent")
M.geom(UIParent, 0, 1080, 1920, 1080)
UISpecialFrames = {}
SlashCmdList = {}
tinsert = table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
GameTooltip = widget("GameTooltip", "GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) M.chat[#M.chat + 1] = m end }
RaidWarningFrame = widget("Frame", "RaidWarningFrame")
ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.3, b = 0.1 } }
RaidWarningUtil = { AddMessage = function(msg) M.banners[#M.banners + 1] = msg end } -- Forever: RaidNotice_AddMessage is deprecated
function hooksecurefunc(t, name, fn)
    local old = t[name]
    t[name] = function(...) local r = { old(...) } fn(...) return unpack(r) end
end
SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960, TELL_MESSAGE = 3081, MAP_PING = 3175, AUCTION_WINDOW_OPEN = 5274 } -- ALARM missing on purpose
function PlaySound(id, ch) M.sounds[#M.sounds + 1] = { id = id, ch = ch } end
function FlashClientIcon() M.flashes = M.flashes + 1 end
function SendChatMessage(msg, kind, _, target)
    assert(kind == "WHISPER")
    assert(#msg <= 255, "whisper over 255 characters: " .. #msg)
    M.whispers[#M.whispers + 1] = { msg = msg, to = target }
end
C_ChatInfo = { InChatMessagingLockdown = function() return M.lockdown == true end }
function HideUIPanel(f) f:Hide() end

M.me = "Thrumgar"
M.target = nil
-- Forever: the surname may come as UnitName's second value (M.meSecond / M.targetSecond)
function UnitName(u) if u == "player" then return M.me, M.meSecond end if u == "target" and M.target then return M.target, M.targetSecond end end
function UnitGUID(u) if u == "player" then return M.guid or "Player-1-00000001" end end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
function GetUnitName(u, full) return UnitName(u) end
function UnitExists(u) return u == "player" or (u == "target" and M.target ~= nil) end
function UnitIsPlayer(u) return UnitExists(u) end

Settings = {
    RegisterCanvasLayoutCategory = function(panel, name) return { name = name } end,
    RegisterAddOnCategory = function(cat) M.settingsCat = cat end,
}

---------------------------------------------------------------- auction house
Enum = {
    AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Bid = 3, Buyout = 4 },
    AuctionStatus = { Active = 0, Sold = 1 },
}
AuctionHouseFrameDisplayMode = { Buy = "Buy", CommoditiesBuy = "CommoditiesBuy", ItemBuy = "ItemBuy", CommoditiesSell = "CommoditiesSell", ItemSell = "ItemSell", Auctions = "Auctions" }
-- the mouse
M.mouse = { x = 0, y = 0, down = false, alt = false }
function GetCursorPosition() return M.mouse.x, M.mouse.y end
function IsAltKeyDown() return M.mouse.alt end
function IsMouseButtonDown() return M.mouse.down end
-- press on a frame, go to each point, let go
function M.drag(f, alt, ...)
    local m, pts = M.mouse, { ... }
    m.x, m.y, m.alt, m.down = pts[1][1], pts[1][2], alt, true
    if f._scripts.OnMouseDown then f._scripts.OnMouseDown(f, "LeftButton") end
    for i = 2, #pts do m.x, m.y = pts[i][1], pts[i][2] if f._scripts.OnUpdate then f._scripts.OnUpdate(f, 0.02) end end
    m.down, m.alt = false, false
    if f._scripts.OnMouseUp then f._scripts.OnMouseUp(f, "LeftButton") end
    if f._scripts.OnClick then f._scripts.OnClick(f, "LeftButton") end
end
AuctionHouseFrame = widget("Frame", "AuctionHouseFrame")
AuctionHouseFrame._shown = false
AuctionHouseFrame._mode = AuctionHouseFrameDisplayMode.Buy
function AuctionHouseFrame:GetDisplayMode() return self._mode end
function AuctionHouseFrame:SetDisplayMode(m) self._mode = m end

AH = { items = {}, nextID = 1000, ready = true, silent = {}, queries = 0, ownedQueries = 0 }

local function key(k) return table.concat({ k.itemID or 0, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0 }, ":") end
function AH.item(itemID, kind, name, level)
    local k = { itemID = itemID, itemLevel = level or 0, itemSuffix = 0, battlePetSpeciesID = 0 }
    AH.items[key(k)] = { key = k, kind = kind, auctions = {}, level = level, link = "|cffffffff|Hitem:" .. itemID .. "::::::::60:::::::|h[" .. name .. "]|h|r" }
    return k
end
-- One auction per post. seller: true/"me" = the player, false/nil = a new
-- stranger each time, or a name string for a repeat seller.
-- price = unit price for commodities, the buyout of one listing for gear.
local strangers = 0
function AH.post(k, price, seller, qty)
    local it = AH.items[key(k)]
    if seller == true then seller = "me" elseif not seller then strangers = strangers + 1 seller = "seller" .. strangers end
    AH.nextID = AH.nextID + 1
    it.auctions[#it.auctions + 1] = { id = AH.nextID, price = price, seller = seller, qty = qty or 1 }
    return AH.nextID
end
function AH.cancelMine(k)
    local it = AH.items[key(k)]
    for i = #it.auctions, 1, -1 do if it.auctions[i].seller == "me" then table.remove(it.auctions, i) end end
end
-- buyers take units cheapest first, newest first at equal price (WoW Forever)
function AH.buy(k, units)
    local it = AH.items[key(k)]
    while units > 0 and #it.auctions > 0 do
        local best, bi
        for i, a in ipairs(it.auctions) do
            if not best or a.price < best.price or (a.price == best.price and a.id > best.id) then best, bi = a, i end
        end
        local take = math.min(units, best.qty)
        best.qty = best.qty - take
        units = units - take
        if best.qty == 0 then table.remove(it.auctions, bi) end
    end
end
-- what the client returns: one row per price, in no particular order
local function rowsOf(it)
    local byPrice, order = {}, {}
    for _, a in ipairs(it.auctions) do
        local r = byPrice[a.price]
        if not r then
            r = { price = a.price, qty = 0, mineQty = 0, sellers = {}, nsellers = 0, id = a.id }
            byPrice[a.price] = r
            order[#order + 1] = r
        end
        r.qty = r.qty + (it.kind == "commodity" and a.qty or 1)
        if a.seller == "me" then r.mineQty = r.mineQty + (it.kind == "commodity" and a.qty or 1) end
        if not r.sellers[a.seller] then
            r.sellers[a.seller] = true r.nsellers = r.nsellers + 1
            r.owners = r.owners or {}
            if not (M.ownersLimit and #r.owners >= M.ownersLimit) then
                r.owners[#r.owners + 1] = (a.seller == "me") and (M.playerName or "player") or a.seller
            end
        end
    end
    -- reverse so the code can't rely on the client's order
    local out = {}
    for i = #order, 1, -1 do out[#out + 1] = order[i] end
    return out
end
AH.rowsOf = rowsOf

C_AuctionHouse = {}
function C_AuctionHouse.IsThrottledMessageSystemReady() return AH.ready end
function C_AuctionHouse.QueryOwnedAuctions(sorts)
    assert(type(sorts) == "table")
    AH.ownedQueries = AH.ownedQueries + 1
    if AH.ownedSilent then return end
    C_Timer.After(0.1, function() M.fire("OWNED_AUCTIONS_UPDATED") end)
end
function C_AuctionHouse.GetOwnedAuctions()
    local out = {}
    for _, it in pairs(AH.items) do
        for _, a in ipairs(it.auctions) do
            if a.seller == "me" then
                -- M.ownedStackPrice = true makes the client report the whole stack's price
                local buy = (M.ownedStackPrice and it.kind == "commodity") and a.price * a.qty or a.price
                out[#out + 1] = { auctionID = a.id, itemKey = it.key, itemLink = (not M.noOwnedLinks) and it.link or nil, status = 0, quantity = a.qty, buyoutAmount = buy,
                    timeLeftSeconds = a.left, timeLeft = a.band }
            end
        end
    end
    return out
end
-- like the real client, search rows are a snapshot from the moment of the search
local function snap(it) it.snap = rowsOf(it) end
AH.snap = snap
function C_AuctionHouse.SendSearchQuery(k, sorts, separateOwner)
    assert(type(k) == "table" and type(sorts) == "table")
    AH.queries = AH.queries + 1
    AH.lastSorts = sorts
    AH.sortsBy = AH.sortsBy or {}
    AH.sortsBy[key(k)] = sorts
    AH.qlog = AH.qlog or {}
    AH.qlog[#AH.qlog + 1] = (AH.items[key(k)] and AH.items[key(k)].link:match("%[(.-)%]")) or "?"
    local it = AH.items[key(k)]
    if not it or AH.silent[key(k)] then return end
    C_Timer.After(0.1, function()
        snap(it)
        if it.kind == "commodity" then M.fire("COMMODITY_SEARCH_RESULTS_UPDATED", it.key.itemID)
        else M.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = it.key.itemID, itemLevel = it.key.itemLevel, itemSuffix = it.key.itemSuffix, battlePetSpeciesID = 0 }, nil) end
    end)
end
local function byID(itemID)
    for _, it in pairs(AH.items) do if it.key.itemID == itemID then return it end end
end
function C_AuctionHouse.GetNumCommoditySearchResults(itemID) local it = byID(itemID) return it and it.snap and #it.snap or 0 end
function C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    local it = byID(itemID)
    local r = it and it.snap and it.snap[i]
    if not r then return nil end
    return { itemID = itemID, quantity = r.qty, unitPrice = r.price, auctionID = r.id, owners = r.owners or {}, totalNumberOfOwners = r.nsellers,
        numOwnerItems = r.mineQty, containsOwnerItem = r.mineQty > 0, containsAccountItem = r.mineQty > 0 }
end
function C_AuctionHouse.GetNumItemSearchResults(k) local it = AH.items[key(k)] return it and it.snap and #it.snap or 0 end
function C_AuctionHouse.GetItemSearchResultInfo(k, i)
    local it = AH.items[key(k)]
    local r = it and it.snap and it.snap[i]
    if not r then return nil end
    -- gear rows: no numOwnerItems; buyoutAmount is the price of one listing (bid-only: none)
    return { itemKey = it.key, quantity = r.qty, buyoutAmount = (r.price > 0) and r.price or nil, minBid = 100, auctionID = r.id, owners = r.owners or {}, totalNumberOfOwners = r.nsellers,
        containsOwnerItem = r.mineQty > 0, containsAccountItem = r.mineQty > 0 }
end
function GetRealmName() return "Forever" end

-- Blizzard's own Sell/Buy list searching an item (not MeFirst's search)
function M.blizzardSearch(k)
    local it = AH.items[key(k)]
    snap(it)
    if it.kind == "commodity" then M.fire("COMMODITY_SEARCH_RESULTS_UPDATED", it.key.itemID)
    else M.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = it.key.itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, nil) end
end
-- Blizzard's gear Sell list: searches with the item level and suffix cleared
function M.blizzardSellSearch(k)
    local it = AH.items[key(k)]
    snap(it)
    local zero = { itemID = it.key.itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
    AH.items[key(zero)] = AH.items[key(zero)] or it
    M.fire("ITEM_SEARCH_RESULTS_UPDATED", zero, nil)
end
---------------------------------------------------------------- bags, posting, cancelling, mail
M.bags, M.mail, M.posts, M.cancels, M.confirms, M.popupsHidden = {}, {}, {}, {}, {}, {}
local function restricted(name)
    assert(M.inClick, name .. " called outside a click")
    M.restrictedThisClick = (M.restrictedThisClick or 0) + 1
    assert(M.restrictedThisClick == 1, "more than one restricted auction action in one click")
end
function M.giveBag(k, count, slot)
    M.bags[slot or (#M.bags + 1)] = { itemID = k.itemID, stackCount = count, key = k }
end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 4
C_Container = {}
function C_Container.GetContainerNumSlots(bag) return (bag == 0) and 40 or 0 end
function C_Container.GetContainerItemInfo(bag, slot)
    local b = (bag == 0) and M.bags[slot]
    if not b or b.stackCount <= 0 then return nil end
    return { itemID = b.itemID, stackCount = b.stackCount, isLocked = false, hyperlink = "x" }
end
ItemLocation = {}
function ItemLocation:CreateFromBagAndSlot(bag, slot) return { bag = bag, slot = slot } end
local function bagItem(loc) return M.bags[loc.slot] end
function C_AuctionHouse.GetItemKeyFromItem(loc) local b = bagItem(loc) return b and b.key end
function C_AuctionHouse.IsSellItemValid(loc, showError) return bagItem(loc) ~= nil end
function C_AuctionHouse.GetAvailablePostCount(loc)
    local id, n = bagItem(loc).itemID, 0
    for _, b in pairs(M.bags) do if b.itemID == id then n = n + b.stackCount end end
    return n
end
function C_AuctionHouse.CalculateCommodityDeposit(itemID, duration, qty) return 5 * qty * duration end
function C_AuctionHouse.CalculateItemDeposit(loc, duration, qty) return 100 * duration end
function C_AuctionHouse.GetCancelCost(id) return 0 end
function C_AuctionHouse.CanCancelAuction(id) return true end
local function takeFromBags(itemID, qty)
    for _, b in pairs(M.bags) do
        if b.itemID == itemID and qty > 0 then
            local t = math.min(b.stackCount, qty) b.stackCount = b.stackCount - t qty = qty - t
        end
    end
    assert(qty == 0, "posted more than the bags hold")
end
local function doPost(loc, duration, qty, price)
    local b = bagItem(loc)
    takeFromBags(b.itemID, qty)
    local id = AH.post(b.key, price, true, qty)
    M.posts[#M.posts + 1] = { id = id, itemID = b.itemID, qty = qty, price = price, duration = duration }
    C_Timer.After(0.1, function() M.fire("AUCTION_HOUSE_AUCTION_CREATED", id) end)
end
function C_AuctionHouse.PostCommodity(loc, duration, qty, unitPrice)
    restricted("PostCommodity")
    if M.needsConfirm then M.pendingConfirm = { loc, duration, qty, unitPrice } return true end
    doPost(loc, duration, qty, unitPrice) return false
end
function C_AuctionHouse.ConfirmPostCommodity(loc, duration, qty, unitPrice)
    restricted("ConfirmPostCommodity")
    M.confirms[#M.confirms + 1] = unitPrice
    doPost(loc, duration, qty, unitPrice)
end
function C_AuctionHouse.PostItem(loc, duration, qty, bid, buyout)
    restricted("PostItem")
    assert(qty == 1 and bid == nil and buyout, "gear posts one listing with a buyout")
    if M.needsConfirm then return true end
    doPost(loc, duration, 1, buyout) return false
end
function C_AuctionHouse.ConfirmPostItem(loc, duration, qty, bid, buyout)
    restricted("ConfirmPostItem")
    doPost(loc, duration, 1, buyout)
end
function C_AuctionHouse.CancelAuction(id)
    restricted("CancelAuction")
    for _, it in pairs(AH.items) do
        for i, a in ipairs(it.auctions) do
            if a.id == id then
                assert(a.seller == "me", "cancelled someone else's auction")
                table.remove(it.auctions, i)
                M.cancels[#M.cancels + 1] = id
                M.mail[#M.mail + 1] = { key = it.key, qty = a.qty }
                C_Timer.After(0.1, function() M.fire("AUCTION_CANCELED", id) end)
                return
            end
        end
    end
    error("no such auction " .. tostring(id))
end
function M.collectMail()
    for _, m in ipairs(M.mail) do M.giveBag(m.key, m.qty) end
    M.mail = {}
    M.fire("BAG_UPDATE_DELAYED")
end
function StaticPopup_Hide(which) M.popupsHidden[#M.popupsHidden + 1] = which end

function M.openAH() AuctionHouseFrame:Show() M.fire("AUCTION_HOUSE_SHOW") end
function M.closeAH() AuctionHouseFrame:Hide() M.fire("AUCTION_HOUSE_CLOSED") end
function M.slash(text) SlashCmdList.MEFIRST(text) end

-- item info, as the real client: not cached until loaded (M.uncached[itemID] = true)
M.uncached, M.loadRequests = {}, {}
C_Item = C_Item or {}
local function findItem(id) for _, it in pairs(AH.items) do if it.key.itemID == id then return it end end end
function C_Item.GetItemInfo(id)
    if M.uncached[id] then return nil end
    local it = findItem(id)
    if it then return it.name, it.link end
end
function C_Item.RequestLoadItemDataByID(id) M.loadRequests[#M.loadRequests + 1] = id end
function C_AuctionHouse.GetItemKeyInfo(k)
    if M.uncached[k.itemID] then return nil end
    local it = findItem(k.itemID)
    if it then return { itemName = it.name, quality = 1 } end
end
