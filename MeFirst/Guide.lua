-- MeFirst: the Guide pages (/mf help): a list of topics, and one topic at a time

local _, ns = ...
local T = ns.T
local W = ns.PAGE_W

local list = ns.NewPage("guide")
ns.guide = list
list:Title("Guide")
for i, d in ipairs(ns.DOCS) do
    local b = list:Add(36, { gap = 6 })
    local r = CreateFrame("Button", nil, b)
    r:SetAllPoints()
    local box = T.Box(r, { fill = "bg2" })
    r.text = T.Text(r, 13, "text")
    r.text:SetPoint("LEFT", 12, 0)
    r.text:SetText(d.title)
    local a = T.Icon(r, "arrow", 10, "dim")
    a:SetPoint("RIGHT", -12, 0)
    r:SetScript("OnClick", function() ns.ShowGuide(i, 60) end)
    r:SetScript("OnEnter", function() box:Set(nil, "accent") end)
    r:SetScript("OnLeave", function() box:Set(nil, "line") end)
    b.row = r
end

local topic = ns.NewPage("topic", "guide")
ns.topic = topic
topic.page = 1
local top = topic:Add(26)
topic.back = ns.Button(top, "< Guide", 74, function() ns.GoTo("guide", -60) end)
topic.back:SetPoint("LEFT")
topic.title = T.Text(top, 17, "accent")
topic.title:SetPoint("LEFT", topic.back, "RIGHT", 10, 0)
topic.title:SetPoint("RIGHT")
topic.title:SetWordWrap(false)
local text = topic:Add(100, { gap = 14 })
topic.body = T.Text(text, 13, "text")
topic.body:SetPoint("TOPLEFT")
topic.body:SetWidth(W)
topic.body:SetJustifyV("TOP")
topic.body:SetSpacing(3)
-- an address to copy (the game can't open a browser)
local link = topic:Add(48, { when = function() return ns.DOCS[topic.page].link ~= nil end })
topic.link = ns.Input(link, "MeFirstLinkBox", W)
topic.link:SetPoint("TOPLEFT")
local hint = T.Text(link, 12, "dim")
hint:SetPoint("TOPLEFT", 0, -31)
hint:SetText("Click it, then Ctrl + C to copy.")
topic.link:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
topic.link:HookScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
topic.link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
topic.link:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
topic.link:SetScript("OnTextChanged", function(self, byHand)
    if byHand then self:SetText(ns.DOCS[topic.page].link or "") self:HighlightText() end      -- only for copying
end)
local foot = topic:Add(26)
topic.prev = ns.Button(foot, "Back", 70, function() topic:Go(topic.page - 1) end)
topic.prev:SetPoint("LEFT")
topic.next = ns.Button(foot, "Next", 70, function()
    if topic.page >= #ns.DOCS then ns.GoTo("guide", -60) else topic:Go(topic.page + 1) end
end)
topic.next:SetPoint("RIGHT")
topic.counter = T.Text(foot, 12, "dim")
topic.counter:SetPoint("CENTER")

function topic:Go(n)
    n = math.max(1, math.min(#ns.DOCS, math.floor(tonumber(n) or 1)))
    self.page = n
    local d = ns.DOCS[n]
    self.title:SetText(d.title)
    self.body:SetText(table.concat(d.body, d.compact and "\n" or "\n\n"))
    text.h = math.max(40, self.body:GetStringHeight() or 100)
    self.link:ClearFocus()
    self.link:SetText(d.link or "")
    self.counter:SetText(n .. " of " .. #ns.DOCS)
    self.prev:SetEnabled(n > 1)
    self.next:SetText(n >= #ns.DOCS and "Done" or "Next")
    self:Layout()
    if ns.page == "topic" then ns.Scroll(0) end
end
-- the font can change with the look, and with it the height
T.OnPaint(function() if topic.body:GetText() and topic.body:GetText() ~= "" then topic:Go(topic.page) end end)

-- nil: the list of topics; a number: that topic
function ns.ShowGuide(page, glide)
    if page then
        topic:Go(page)
        if ns.main.isOpen then ns.GoTo("topic", glide or 14) else ns.ShowMain("topic") end
        topic:Go(page)
    else
        ns.ShowMain("guide")
    end
end
