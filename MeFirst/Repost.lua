-- MeFirst: Repost to be first
--
-- On WoW Forever the newest listing at a price sells first, so getting back in
-- front only takes a new listing at the front price:
--   * more of the item in my bags  -> "Post N at <price>" (one click posts one listing)
--   * none in my bags              -> "Cancel my listing" (one click); the item comes
--                                     back by mail, and the line offers Post again
--                                     once it is back in my bags
-- Every cancel and post comes from a click on MeFirst's own button, one action
-- per click. MeFirst never changes another addon's or Blizzard's sell window.

local _, ns = ...
local C = ns.C
local Money = ns.Money

local FRESH = 60   -- seconds a price check stays good enough to post on

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- How many of this item I could post right now, and one bag slot that holds it.
function ns.FindInBags(o, kind)
    if not (C_Container and ItemLocation) then return 0, nil end
    local total, loc, lbag, lslot = 0, nil, nil, nil
    for bag = 0, LastBag() do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == o.itemKey.itemID and not info.isLocked then
                local l = ItemLocation:CreateFromBagAndSlot(bag, slot)
                local same = true
                if kind ~= "commodity" then
                    local k = C_AuctionHouse.GetItemKeyFromItem(l)
                    same = k and ns.KeyStr(k) == ns.KeyStr(o.itemKey)
                end
                if same and C_AuctionHouse.IsSellItemValid(l, false) then
                    total = total + (info.stackCount or 1)
                    if not loc then loc, lbag, lslot = l, bag, slot end
                end
            end
        end
    end
    -- commodities post from all stacks at once; the game says how many
    if loc and kind == "commodity" and C_AuctionHouse.GetAvailablePostCount then
        total = C_AuctionHouse.GetAvailablePostCount(loc) or total
    end
    return total, loc, lbag, lslot
end

-- The price a repost goes up at: the front price, or 1 copper under it.
function ns.RepostPrice(st)
    if not st or not st.front then return nil end
    local p = st.front
    if ns.db.repostPrice == "under" then p = p - 1 end
    return math.max(1, p)
end

-- My listing to cancel: the one at my lowest price (the newest of those).
-- Returns nil when it can't be told for sure; then nothing is cancelled.
function ns.FrontAuction(key)
    local o = ns.owned[key]
    local st = ns.status[key]
    if not o or o.waiting or not (st and st.mine) then return nil end
    local commodity = ns.kind[key] == "commodity"
    local mode = "unit"
    if commodity then mode = ns.db.priceMode end   -- nil = not learned yet
    local byUnit, byStack = {}, {}
    for id, price in pairs(o.prices or {}) do
        local q = (o.qty and o.qty[id]) or 1
        if price then
            if price == st.mine then byUnit[#byUnit + 1] = id end
            if commodity and q > 1 and price == st.mine * q then byStack[#byStack + 1] = id end
        end
    end
    local list
    if mode == "unit" then list = byUnit
    elseif mode == "stack" then list = byStack
    else
        -- the client's way of reporting prices isn't known yet: only a clear answer will do
        if #byUnit > 0 and #byStack == 0 then list = byUnit
        elseif #byStack > 0 and #byUnit == 0 then list = byStack
        else return nil end
    end
    local best
    for _, id in ipairs(list) do if not best or id > best then best = id end end
    return best
end

---------------------------------------------------------------------------
-- Panel
---------------------------------------------------------------------------

local T = ns.T
local W = ns.PAGE_W
local panel = ns.NewPage("repost", "auctions")
ns.repost = panel

local top = panel:Add(26)
panel.back = ns.Button(top, "< Auctions", 88, function() panel:Done() end)
panel.back:SetPoint("LEFT")
local title = T.Text(top, 17, "accent")
title:SetPoint("LEFT", panel.back, "RIGHT", 10, 0)
title:SetText("Repost to be first")
panel.mute = ns.Button(top, "Mute", 74, function(self)
    if not panel.key then return end
    ns.ToggleMute(panel.key)
    ns.ShowMuteTip(self, panel.key)      -- the words just changed
end)
panel.mute:SetPoint("RIGHT")
ns.Tip(panel.mute, function() return ns.MuteTip(panel.key) end)

local card = panel:Add(60)
T.Box(card, { fill = "bg2" })
panel.icon = ns.GameIcon(card, 40)
panel.icon:SetPoint("LEFT", 10, 0)
panel.item = T.Text(card, 15, "text")
panel.item:SetPoint("TOPLEFT", 62, -12)
panel.item:SetWidth(W - 74)
panel.item:SetWordWrap(false)
panel.place = T.Text(card, 12, "dim")
panel.place:SetPoint("BOTTOMLEFT", 62, 12)
panel.place:SetWordWrap(false)
panel.left = T.Text(card, 12, "dim")
panel.left:SetPoint("BOTTOMRIGHT", -12, 12)
panel.left:SetJustifyH("RIGHT")
panel.left:SetHeight(14)
panel.place:SetPoint("RIGHT", panel.left, "LEFT", -8, 0)
card:EnableMouse(true)
card:SetScript("OnEnter", function(self) if panel.key then ns.ItemTip(self, panel.key) end end)
card:SetScript("OnLeave", function() GameTooltip:Hide() end)
panel.card = card

local prices = panel:Add(50)
local function PriceCard(x, label)
    local f = CreateFrame("Frame", nil, prices)
    f:SetSize((W - 8) / 2, 50)
    f:SetPoint("TOPLEFT", x, 0)
    T.Box(f, { fill = "bg2" })
    local l = T.Text(f, 12, "dim")
    l:SetPoint("TOPLEFT", 12, -8)
    l:SetText(label)
    local v = T.Text(f, 16, "text")
    v:SetPoint("BOTTOMLEFT", 12, 8)
    return v
end
panel.front = PriceCard(0, "Front price")
panel.mine = PriceCard((W - 8) / 2 + 8, "Yours")

-- what you can choose only shows when there's something to post
-- (they stay where they are while the game asks to confirm, only switched off, so
-- nothing moves under your mouse between the two clicks)
local function Posting() local m = panel.key and panel:Mode() return m == "post" or m == "confirm" end
local function Again() panel.confirm, panel.note = nil, nil end
local at = panel:Add(46, { when = Posting })
local al = T.Text(at, 13, "text")
al:SetPoint("TOPLEFT")
al:SetText("Post at")
panel.priceChoice = ns.Choice(at, 0, -20, "repostPrice", ns.REPOST_SHORT, Again)
local lasts = panel:Add(46, { when = Posting })
local ll = T.Text(lasts, 13, "text")
ll:SetPoint("TOPLEFT")
ll:SetText("Lasts")
panel.lastsChoice = ns.Choice(lasts, 0, -20, "duration", ns.DURATIONS, Again)

local qty = panel:Add(26, { when = function() return Posting() and panel.kind == "commodity" end })
panel.qtyLabel = T.Text(qty, 13, "text")
panel.qtyLabel:SetPoint("LEFT")
panel.qtyLabel:SetText("How many")
panel.minus = ns.Button(qty, "-", 26, function() panel:SetQty(panel.qty - 1) end)
panel.minus:SetPoint("LEFT", 90, 0)
panel.qtyText = T.Text(qty, 13, "text")
panel.qtyText:SetPoint("LEFT", panel.minus, "RIGHT", 4, 0)
panel.qtyText:SetWidth(56)
panel.qtyText:SetJustifyH("CENTER")
panel.plus = ns.Button(qty, "+", 26, function() panel:SetQty(panel.qty + 1) end)
panel.plus:SetPoint("LEFT", panel.qtyText, "RIGHT", 4, 0)
panel.all = ns.Button(qty, "All", 44, function() panel:SetQty(panel.have or 1) end)
panel.all:SetPoint("LEFT", panel.plus, "RIGHT", 6, 0)

local act = panel:Add(36)
panel.action = ns.Button(act, "", W, function() panel:DoAction() end, { main = true, h = 36, size = 14 })
panel.action:SetPoint("LEFT")

-- the way out of a confirm (below the big button, so that one never moves)
local drop = panel:Add(26, { when = function() return panel.key ~= nil and panel:Mode() == "confirm" end })
panel.dont = ns.Button(drop, "Don't post", 96, function() panel.confirm, panel.note = nil, nil ns.UpdateMain() end)
panel.dont:SetPoint("LEFT")

local warnRow = panel:Add(18, { when = function() return (panel.warn:GetText() or "") ~= "" end })
panel.warn = T.Text(warnRow, 12, "dim")
panel.warn:SetPoint("TOPLEFT")
panel.warn:SetWidth(W)

local infoRow = panel:Add(60)
panel.info = T.Text(infoRow, 12, "dim")
panel.info:SetPoint("TOPLEFT")
panel.info:SetWidth(W)
panel.info:SetJustifyV("TOP")
panel.info:SetSpacing(3)

local last = panel:Add(26, { when = function() local o = ns.owned[panel.key or ""] return o ~= nil and o.waiting == true end })
panel.forget = ns.Button(last, "Stop waiting for it", 140, function()
    if panel.key and ns.waiting[panel.key] then
        ns.waiting[panel.key] = nil
        ns.owned[panel.key] = nil
        ns.status[panel.key] = nil
        ns.Print("MeFirst stopped waiting for that item.")
    end
    panel:Done()
end)
panel.forget:SetPoint("LEFT")

-- back to the list
function panel:Done()
    self.confirm, self.note = nil, nil
    if ns.page == "repost" then ns.GoTo("auctions", -60) end
end

function panel:SetQty(n)
    self.qty = math.max(1, math.min(self.have or 1, math.floor(n or 1)))
    self:Refresh()
end

local function DurationLabel()
    for _, d in ipairs(ns.DURATIONS) do if d.key == ns.db.duration then return d.label end end
    return "24 hours"
end

-- What the panel can do for this item right now.
function panel:Mode()
    local o = ns.owned[self.key]
    if not o then return "gone" end
    if self.confirm then return "confirm" end
    if (self.have or 0) > 0 then return "post" end
    if o.waiting then return "waiting" end
    return "cancel"
end

function panel:Refresh()
    local key = self.key
    local o = key and ns.owned[key]
    if not o then self:Done() return end
    local kind = ns.kind[key] or "commodity"
    local st = ns.status[key] or {}
    local have, loc, bag, slot = ns.FindInBags(o, kind)
    self.bag, self.slot = bag, slot
    -- what's in the bags changed (e.g. back from the mail): start from the default again
    if have ~= self.have then self.qty = nil end
    self.have, self.loc, self.kind = have, loc, kind
    if not self.qty or self.qty > math.max(1, have) then
        -- default: as many as my current listing, or all I have if that's less
        local mine = 0
        for _, q in pairs(o.qty or {}) do mine = math.max(mine, q) end
        self.qty = math.max(1, math.min(have > 0 and have or 1, mine > 0 and mine or have))
    end
    if kind ~= "commodity" then self.qty = 1 end

    self.item:SetText(ns.ItemName(o.link))
    self.icon.tex:SetTexture(ns.ItemIcon(o.itemKey.itemID))
    local short, tint = ns.Short(key)
    self.place:SetText(short)
    self.place:Tint(tint)
    local left, soon = ns.TimeLeft(o)
    self.left:SetText(left and (left .. " left") or "")
    self.mute:SetText(ns.IsMuted(self.key) and "Unmute" or "Mute")
    self.mute:SetSel(ns.IsMuted(self.key))
    self.left:Tint(soon and "gold" or "dim")
    self.front:SetText(st.front and Money(st.front) or "?")
    self.mine:SetText(st.mine and Money(st.mine) or "?")
    local price = ns.RepostPrice(st)
    local fresh = st.at and (GetTime() - st.at) <= FRESH
    local lines = {}
    -- a pending confirm is for one exact post: another price or duration since (picked
    -- here, on the Settings page, or a new front price) needs a new click on Post
    local c = self.confirm
    if self.note and price ~= self.notePrice then self.note = nil end     -- about an older price
    local why
    if not c then why = nil
    elseif price ~= c.price then
        why = (st.mine and (st.ahead or 0) == 0) and "You're first in line now, so nothing was posted."
            or "The price changed, so nothing was posted. Check it and click Post again."
    elseif c.duration ~= ns.db.duration then why = "You picked another duration, so nothing was posted. Click Post again."
    elseif c.kind == "commodity" and c.qty > have then why = "You have fewer in your bags now, so nothing was posted. Click Post again."
    elseif GetTime() - c.at > 30 then why = "That waited too long, so nothing was posted. Click Post again." end
    if why then self.confirm, self.note, self.notePrice = nil, why, price end
    local mode = self:Mode()
    if mode == "post" or mode == "confirm" then
        lines[#lines + 1] = "In your bags: " .. have .. ". One click posts one listing for " .. DurationLabel() .. "."
        local dep
        if kind == "commodity" and C_AuctionHouse.CalculateCommodityDeposit then
            dep = C_AuctionHouse.CalculateCommodityDeposit(o.itemKey.itemID, ns.db.duration, self.qty)
        elseif loc and C_AuctionHouse.CalculateItemDeposit then
            dep = C_AuctionHouse.CalculateItemDeposit(loc, ns.db.duration, 1)
        end
        if dep then lines[#lines + 1] = "Deposit: " .. Money(dep) .. "." end
        lines[#lines + 1] = ns.db.repostPrice == "under" and "That's 1 copper under the front price, so yours sells first."
            or "The newest listing at a price sells first, so this puts you back in front."
    elseif mode == "cancel" then
        local id = ns.FrontAuction(key)
        local cost = id and C_AuctionHouse.GetCancelCost and C_AuctionHouse.GetCancelCost(id)
        lines[#lines + 1] = "None in your bags. Cancelling loses the deposit" .. ((cost and cost > 0) and (" and costs " .. Money(cost)) or "") .. "."
        lines[#lines + 1] = "The item comes back by mail, which can take up to an hour."
        if not id then
            lines[#lines + 1] = C.red .. "MeFirst can't tell which listing is your front one yet. Cancel it in the Auctions tab." .. C.r
        end
    elseif mode == "waiting" then
        lines[#lines + 1] = "Waiting for it to come back by mail. Open this again once it's in your bags."
    end
    self.info:SetText(table.concat(lines, "\n"))
    infoRow.h = math.max(18, self.info:GetStringHeight() or 60)
    self.qtyText:SetText(tostring(self.qty))

    local warn = ""
    if price and st.mine and price < st.mine / 2 then
        warn = C.red .. "The front price is under half of yours. Check before posting." .. C.r
    end
    if (mode == "post" or mode == "confirm") and not fresh then
        warn = C.grey .. "Checking the current price..." .. C.r
    end
    if self.note then warn = C.gold .. self.note .. C.r .. (warn ~= "" and ("\n" .. warn) or "") end
    self.warn:SetText(warn)
    warnRow.h = math.max(18, self.warn:GetStringHeight() or 18)
    for _, list in ipairs({ self.priceChoice, self.lastsChoice, { self.minus, self.plus, self.all } }) do
        for _, b in ipairs(list) do b:SetEnabled(mode ~= "confirm") end
    end

    if mode == "confirm" then
        self.action:SetText("Confirm: post " .. self.confirm.qty .. " at " .. Money(self.confirm.price))
        self.action:SetEnabled(true)
    elseif mode == "post" then
        self.action:SetText("Post " .. self.qty .. " at " .. (price and Money(price) or "?"))
        self.action:SetEnabled(price ~= nil and fresh and ns.AHOpen())
    elseif mode == "cancel" then
        self.action:SetText("Cancel my listing")
        local id = ns.FrontAuction(key)
        self.action:SetEnabled(id ~= nil and ns.AHOpen() and (not C_AuctionHouse.CanCancelAuction or C_AuctionHouse.CanCancelAuction(id)))
    else
        self.action:SetText("Waiting for mail")
        self.action:SetEnabled(false)
    end
    self:Layout()
end

-- The click: exactly one cancel, post or confirm.
function panel:DoAction()
    local key = self.key
    local o = key and ns.owned[key]
    if not o then return end
    self.note = nil
    local mode = self:Mode()
    local st = ns.status[key] or {}
    if mode == "confirm" then
        local c = self.confirm
        self.confirm = nil
        -- the confirmation is for that item in that bag slot, a moment ago
        local info = c.bag and C_Container.GetContainerItemInfo(c.bag, c.slot)
        local sameKind = true
        if info and c.kind ~= "commodity" and ItemLocation then
            local k = C_AuctionHouse.GetItemKeyFromItem(ItemLocation:CreateFromBagAndSlot(c.bag, c.slot))
            sameKind = k ~= nil and ns.KeyStr(k) == ns.KeyStr(o.itemKey)
        end
        if GetTime() - c.at > 30 or not info or info.itemID ~= c.itemID or not sameKind then
            ns.Print("That post waited too long or the item moved. Check the price and click Post again.")
            self:Refresh()
            return
        end
        if c.kind == "commodity" then
            C_AuctionHouse.ConfirmPostCommodity(c.loc, c.duration, c.qty, c.price)
        else
            C_AuctionHouse.ConfirmPostItem(c.loc, c.duration, 1, nil, c.price)
        end
        self:Posted()
    elseif mode == "post" then
        local price = ns.RepostPrice(st)
        if not (price and self.loc) then return end
        local needs
        if self.kind == "commodity" then
            needs = C_AuctionHouse.PostCommodity(self.loc, ns.db.duration, self.qty, price)
        else
            needs = C_AuctionHouse.PostItem(self.loc, ns.db.duration, 1, nil, price)
        end
        ns.myPosts[key] = { price = price, qty = (self.kind == "commodity") and self.qty or 1 }
        if needs then
            -- the game wants a second click (price far from the usual); Blizzard's own
            -- popup can't confirm a post it didn't make, so MeFirst asks instead
            if StaticPopup_Hide then StaticPopup_Hide("AUCTION_HOUSE_POST_WARNING") end
            self.confirm = { kind = self.kind, loc = self.loc, duration = ns.db.duration, qty = self.qty, price = price,
                itemID = o.itemKey.itemID, at = GetTime(), bag = self.bag, slot = self.slot }
            self:Refresh()
        else
            self:Posted()
        end
    elseif mode == "cancel" then
        local id = ns.FrontAuction(key)
        if not id then return end
        C_AuctionHouse.CancelAuction(id)
        -- if that was my only listing of it, keep the line until it's posted again
        local others = 0
        for other in pairs(o.prices or {}) do if other ~= id then others = others + 1 end end
        if others == 0 then
            ns.waiting[key] = { itemKey = o.itemKey, link = o.link, kind = self.kind, at = time(), cancelledID = id }
        end
        ns.Print("Cancelled. " .. (o.link or "The item") .. " comes back by mail; MeFirst offers Post again once it's in your bags.")
        self:Done()
        if ns.RefreshAndCheck then ns.RefreshAndCheck() end
    end
end

-- the waiting line clears once the new auction shows up in my auction list
function panel:Posted()
    self:Done()
end

function ns.ShowRepost(key)
    panel.confirm, panel.note = nil, nil
    if panel.key ~= key then panel.qty = nil end
    panel.key = key
    if ns.main.isOpen then ns.GoTo("repost", 60) else ns.ShowMain("repost") end
    panel:Refresh()
    -- price older than a minute: check just this item again (it waits its turn)
    local st = ns.status[key]
    if not (st and st.at and GetTime() - st.at <= FRESH) and ns.StartScan then
        -- if a scan is running this waits for it, then checks the item
        if not ns.needCheck[key] then ns.needCheck[key] = "panel" end
        if not ns.IsScanning() then ns.StartScan(true, { [key] = true }) end
    end
end

function ns.UpdateRepost()
    if ns.page == "repost" and panel.key and ns.main:IsShown() then panel:Refresh() end
end

-- something worth offering a repost for: someone ahead, or a cancelled listing back in my bags
function ns.CanRepost(key)
    local st = ns.status[key]
    local o = ns.owned[key]
    if not (st and o) then return false end
    if o.waiting then return true end
    return (st.ahead or 0) > 0 and st.front ~= nil
end
