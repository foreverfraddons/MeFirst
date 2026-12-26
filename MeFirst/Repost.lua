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

local panel = ns.Window("MeFirstRepost", 330, 250, C.green .. "Repost" .. C.r .. " to be first")
ns.repost = panel
panel.item = ns.Label(panel, "", "GameFontHighlight")
panel.item:SetPoint("TOPLEFT", 12, -38)
panel.item:SetWidth(306)
panel.item:SetWordWrap(false)
panel.info = ns.Label(panel, "", "GameFontHighlightSmall")
panel.info:SetPoint("TOPLEFT", 12, -60)
panel.info:SetWidth(306)
panel.info:SetJustifyV("TOP")
panel.info:SetSpacing(3)

panel.qtyLabel = ns.Label(panel, "Quantity", "GameFontHighlight")
panel.qtyLabel:SetPoint("TOPLEFT", 12, -150)
panel.minus = ns.Button(panel, "-", 24, function() panel:SetQty(panel.qty - 1) end)
panel.minus:SetPoint("TOPLEFT", 110, -145)
panel.qtyText = ns.Label(panel, "", "GameFontHighlight")
panel.qtyText:SetPoint("LEFT", panel.minus, "RIGHT", 4, 0)
panel.qtyText:SetWidth(60)
panel.qtyText:SetJustifyH("CENTER")
panel.plus = ns.Button(panel, "+", 24, function() panel:SetQty(panel.qty + 1) end)
panel.plus:SetPoint("LEFT", panel.qtyText, "RIGHT", 4, 0)
panel.all = ns.Button(panel, "All", 44, function() panel:SetQty(panel.have or 1) end)
panel.all:SetPoint("LEFT", panel.plus, "RIGHT", 6, 0)

panel.warn = ns.Label(panel, "", "GameFontHighlightSmall")
panel.warn:SetPoint("TOPLEFT", 12, -178)
panel.warn:SetWidth(306)

panel.action = ns.Button(panel, "", 200, function() panel:DoAction() end)
panel.action:SetPoint("BOTTOMLEFT", 12, 12)
panel.forget = ns.Button(panel, "Forget", 90, function()
    if panel.key and ns.waiting[panel.key] then
        ns.waiting[panel.key] = nil
        ns.owned[panel.key] = nil
        ns.status[panel.key] = nil
        ns.Print("MeFirst stopped waiting for that item.")
    end
    panel:Hide()
    if ns.UpdateMain then ns.UpdateMain() end
end)
panel.forget:SetPoint("BOTTOMRIGHT", -12, 12)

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
    if not o then self:Hide() return end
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

    self.item:SetText(o.link or "?")
    local price = ns.RepostPrice(st)
    local fresh = st.at and (GetTime() - st.at) <= FRESH
    local lines = {}
    if st.mine then lines[#lines + 1] = "Your price: " .. Money(st.mine) end
    if st.front then lines[#lines + 1] = "Front price: " .. Money(st.front) end
    if price then
        lines[#lines + 1] = "Post at: " .. C.gold .. Money(price) .. C.r ..
            (ns.db.repostPrice == "under" and "  (1 copper under the front)" or "  (matches the front; newest sells first)")
    end
    lines[#lines + 1] = "In your bags: " .. have .. "   Duration: " .. DurationLabel()
    local mode = self:Mode()
    if mode == "post" or mode == "confirm" then
        local dep
        if kind == "commodity" and C_AuctionHouse.CalculateCommodityDeposit then
            dep = C_AuctionHouse.CalculateCommodityDeposit(o.itemKey.itemID, ns.db.duration, self.qty)
        elseif loc and C_AuctionHouse.CalculateItemDeposit then
            dep = C_AuctionHouse.CalculateItemDeposit(loc, ns.db.duration, 1)
        end
        if dep then lines[#lines + 1] = "Deposit: " .. Money(dep) end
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

    local showQty = (mode == "post") and kind == "commodity"
    for _, w in ipairs({ self.qtyLabel, self.minus, self.qtyText, self.plus, self.all }) do
        if showQty then w:Show() else w:Hide() end
    end
    self.qtyText:SetText(tostring(self.qty))

    local warn = ""
    if price and st.mine and price < st.mine / 2 then
        warn = C.red .. "The front price is under half of yours. Check before posting." .. C.r
    end
    if (mode == "post" or mode == "confirm") and not fresh then
        warn = C.grey .. "Checking the current price..." .. C.r
    end
    self.warn:SetText(warn)

    if mode == "confirm" then
        self.action:SetText("Confirm post")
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
    if o.waiting then self.forget:Show() else self.forget:Hide() end
end

-- The click: exactly one cancel, post or confirm.
function panel:DoAction()
    local key = self.key
    local o = key and ns.owned[key]
    if not o then return end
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
        self:Hide()
        if ns.RefreshAndCheck then ns.RefreshAndCheck() end
    end
end

-- the waiting line clears once the new auction shows up in my auction list
function panel:Posted()
    self:Hide()
end

function ns.ShowRepost(key)
    if panel.key ~= key then panel.confirm = nil panel.qty = nil end
    panel.key = key
    panel:ClearAllPoints()
    if ns.main and ns.main:IsShown() then
        panel:SetPoint("TOPLEFT", ns.main, "TOPRIGHT", 4, 0)
    else
        panel:SetPoint("CENTER")
    end
    panel:Show()
    panel:Raise()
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
    if panel:IsShown() then panel:Refresh() end
end

-- something worth offering a repost for: someone ahead, or a cancelled listing back in my bags
function ns.CanRepost(key)
    local st = ns.status[key]
    local o = ns.owned[key]
    if not (st and o) then return false end
    if o.waiting then return true end
    return (st.ahead or 0) > 0 and st.front ~= nil
end
