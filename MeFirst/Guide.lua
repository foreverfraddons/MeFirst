-- MeFirst: the guide window. Opens once on first launch, then only when
-- asked (/mf help, or the Guide buttons).

local _, ns = ...
local C = ns.C

local g = ns.Window("MeFirstGuide", 520, 480, "")
g:SetPoint("CENTER")
g.page = 1

g.body = ns.Label(g, "", "GameFontHighlight")
g.body:SetPoint("TOPLEFT", 16, -44)
g.body:SetWidth(488)
g.body:SetJustifyV("TOP")
g.body:SetSpacing(3)

g.counter = ns.Label(g, "", "GameFontHighlightSmall")
g.counter:SetPoint("BOTTOM", 0, 18)

g.prev = ns.Button(g, "< Back", 90, function() g:Go(g.page - 1) end)
g.prev:SetPoint("BOTTOMLEFT", 12, 12)
g.next = ns.Button(g, "Next >", 90, function()
    if g.page >= #ns.DOCS then g:Hide() else g:Go(g.page + 1) end
end)
g.next:SetPoint("BOTTOMRIGHT", -12, 12)
g.settings = ns.Button(g, "Open settings", 120, function() g:Hide() ns.ShowOptions() end)
g.settings:SetPoint("RIGHT", g.next, "LEFT", -6, 0)

function g:Go(n)
    n = math.max(1, math.min(#ns.DOCS, math.floor(tonumber(n) or 1)))
    self.page = n
    local d = ns.DOCS[n]
    self.title:SetText(C.green .. "MeFirst" .. C.r .. "  " .. d.title)
    self.body:SetText(table.concat(d.body, d.compact and "\n" or "\n\n"))
    self.counter:SetText(C.grey .. "Page " .. n .. " of " .. #ns.DOCS .. "   |   /mf help " .. n .. " opens this page" .. C.r)
    self.prev:SetEnabled(n > 1)
    self.next:SetText(n >= #ns.DOCS and "Got it" or "Next >")
    if n >= #ns.DOCS then self.settings:Show() else self.settings:Hide() end
end

-- Closing the guide in any way counts as having seen it, so it never pops up again.
g:SetScript("OnHide", function()
    if ns.db and not ns.db.guideSeen then
        ns.db.guideSeen = true
        ns.Print("You can open this guide again any time with " .. C.gold .. "/mf help" .. C.r .. ".")
    end
end)

function ns.ShowGuide(page)
    g:Go(page or 1)
    g:Show()
    g:Raise()
end
ns.guide = g
