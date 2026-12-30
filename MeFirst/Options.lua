-- MeFirst: the Alerts, Characters and Settings pages

local _, ns = ...
local C = ns.C
local T = ns.T
local W = ns.PAGE_W

---------------------------------------------------------------------------
-- Building blocks
---------------------------------------------------------------------------

local function Card(page, h, o)
    local b = page:Add(h, o)
    T.Box(b, { fill = "bg2" })
    return b
end

local function Rule(b, y)
    local l = T.Fill(b, "line", "ARTWORK", 1)
    l:SetPoint("TOPLEFT", 12, y)
    l:SetPoint("TOPRIGHT", -12, y)
    l:SetHeight(1)
end

-- a line in a card: what it is, what it means, and the switch
local function SwitchRow(b, y, title, about, key, after, color)
    local cb = ns.Switch(b)
    cb.key = key
    cb:SetPoint("TOPRIGHT", -12, y - 13)
    local name = T.Text(b, 13, color or "text")
    name:SetPoint("TOPLEFT", 12, y - 6)
    name:SetText(title)
    local fs = T.Text(b, 12, "dim")
    fs:SetPoint("TOPLEFT", 12, y - 23)
    fs:SetPoint("RIGHT", cb, "LEFT", -8, 0)
    fs:SetWordWrap(false)
    fs:SetText(about)
    cb:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        self:Look()
        if after then after() end
        ns.Changed()
    end)
    ns.OnRefresh(function(quietly) cb:SetChecked(ns.db[key] and true or false) cb:Look(quietly) end)
    return cb, fs
end

-- buttons side by side, one of them picked. list = { { key, label }, ... }
function ns.Choice(b, x, y, key, list, after)
    local all = {}
    for i, it in ipairs(list) do
        local btn = ns.Button(b, it.label, 10, function()
            ns.db[key] = it.key
            if after then after() end
            ns.Changed()
        end)
        btn:SetPoint("TOPLEFT", x, y)
        if all[i - 1] then btn:ClearAllPoints() btn:SetPoint("LEFT", all[i - 1], "RIGHT", 6, 0) end
        all[i] = btn
        T.OnPaint(function() btn:SetWidth(math.max(44, (btn.label:GetStringWidth() or 60) + 24)) end)
        ns.OnRefresh(function() btn:SetSel(ns.db[key] == it.key) end)
        btn.key = it.key
    end
    return all
end

-- The two reasons to alert, side by side: one or both can be on
function ns.WhenChoice(b, x, y)
    local all = {}
    for i, it in ipairs(ns.WHY) do
        local btn = ns.Button(b, it.label, 10, function() ns.ToggleWhy(it.key) ns.Changed() end)
        btn:SetPoint("TOPLEFT", x, y)
        if all[i - 1] then btn:ClearAllPoints() btn:SetPoint("LEFT", all[i - 1], "RIGHT", 6, 0) end
        all[i] = btn
        btn.key = it.key
        btn:SetWidth((W - 6) / 2)      -- half the page each, whatever the font
        ns.Tip(btn, it.tip)
    end
    function all.Update() for _, btn in ipairs(all) do btn:SetSel(ns.AlertsOn(btn.key)) end end
    ns.OnRefresh(all.Update)
    return all
end

-- [<]  value  [>]  and  [-]  value  [+]
local function Around(b, y, label, w, signs)
    local fs = T.Text(b, 13, "text")
    fs:SetPoint("TOPLEFT", 12, y - 5)
    fs:SetText(label)
    local more = ns.Button(b, signs[2], 26)
    more:SetPoint("TOPRIGHT", -12, y)
    local val = T.Text(b, 13, "text")
    val:SetPoint("RIGHT", more, "LEFT", -4, 0)
    val:SetWidth(w)
    val:SetJustifyH("CENTER")
    val:SetWordWrap(false)
    local less = ns.Button(b, signs[1], 26)
    less:SetPoint("RIGHT", val, "LEFT", -4, 0)
    more.less, more.value = less, val
    return more, less, val
end
local function Cycle(b, y, label, w, list, key, after)
    local more, less, val = Around(b, y, label, w, { "<", ">" })
    local function Index() for i, it in ipairs(list) do if it.key == ns.db[key] then return i end end return 1 end
    local function Step(d)
        ns.db[key] = list[(Index() - 1 + d) % #list + 1].key
        if after then after() end
        ns.Changed()
    end
    less:SetScript("OnClick", function() Step(-1) end)
    more:SetScript("OnClick", function() Step(1) end)
    ns.OnRefresh(function() val:SetText(list[Index()].label) end)
    return more
end
local function Stepper(b, y, label, w, getText, onStep)
    local more, less, val = Around(b, y, label, w, { "-", "+" })
    less:SetScript("OnClick", function() onStep(-1) ns.Changed() end)
    more:SetScript("OnClick", function() onStep(1) ns.Changed() end)
    ns.OnRefresh(function() val:SetText(getText()) end)
    return more
end

local function TargetName()
    if not (UnitExists("target") and UnitIsPlayer("target")) then return nil end
    return ns.UnitFullName("target") or ""
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------

local alerts = ns.NewPage("alerts")
alerts:Title("Alerts")

local when = alerts:Add(48)
local whenText = T.Text(when, 13, "text")
whenText:SetPoint("TOPLEFT")
whenText:SetText("Tell me when (pick one or both)")
ns.whenChoice = ns.WhenChoice(when, 0, -22)

-- whisper: who gets it shows while it's on
local wh = Card(alerts, 44)
SwitchRow(wh, 0, "Whisper", "To you, or to a character on another account", "whisper")
local who = CreateFrame("Frame", nil, wh)
who:SetPoint("TOPLEFT", 0, -46)
who:SetSize(W, 86)
local box = ns.Input(who, "MeFirstWhisperBox", 180)
box:SetPoint("TOPLEFT", 12, 0)
ns.Tip(box, "The character that gets the whispers. Use the full two-part name (\"Saphira Oakhallow\"), no realm. Leave it empty for yourself. Press Enter to save.")
local function SaveBox(self)
    local raw = self:GetText() or ""
    local n = ns.CleanName(raw)
    if raw:gsub("%s", "") ~= "" and n == "" then
        ns.Print("That doesn't look like a character name. Whispers still go to " .. (ns.db.whisperTarget ~= "" and ns.db.whisperTarget or "you") .. ".")
    else
        ns.db.whisperTarget = n
        if n ~= "" then local hint = ns.OneNameHint(n) if hint ~= "" then ns.Print(n .. hint) end end
    end
    ns.Changed()
end
-- Enter saves, Escape puts the old name back, clicking away saves
box:SetScript("OnEnterPressed", function(self) self.handled = true self:ClearFocus() SaveBox(self) end)
box:SetScript("OnEscapePressed", function(self) self.handled = true self:ClearFocus() ns.Changed() end)
box:HookScript("OnEditFocusLost", function(self)
    if self.handled then self.handled = nil return end
    SaveBox(self)
end)
local useTarget = ns.Button(who, "My target", 82, function()
    local n = TargetName()
    if not n then ns.Print("Target a player first.")
    elseif n == "" then ns.Print("Couldn't read that player's name. Type it in the box instead.")
    else ns.db.whisperTarget = n end
    ns.Changed()
end, { h = 26 })
useTarget:SetPoint("LEFT", box, "RIGHT", 6, 0)
ns.Tip(useTarget, "Use the player you have targeted.")
local meBtn = ns.Button(who, "Me", 44, function() ns.db.whisperTarget = "" ns.Changed() end, { h = 26 })
meBtn:SetPoint("LEFT", useTarget, "RIGHT", 6, 0)
local current = T.Text(who, 12, "dim")
current:SetPoint("TOPLEFT", 12, -34)
current:SetWidth(W - 24)
current:SetWordWrap(false)
local testWhisper = ns.Button(who, "Test whisper", 104, function()
    ns.Whisper("[MeFirst] Test whisper: alerts will arrive like this.")
end)
testWhisper:SetPoint("TOPLEFT", 12, -54)
ns.OnRefresh(function()
    who:SetShown(ns.db.whisper and true or false)
    wh.h = ns.db.whisper and 134 or 44
    if not box:HasFocus() then box:SetText(ns.db.whisperTarget or "") end
    local target, isMe = ns.WhisperTarget()
    if isMe then current:SetText("Alerts whisper you (" .. (target or "?") .. ").")
    else current:SetText("Alerts whisper " .. C.gold .. target .. C.r .. ". They must be logged in.") end
end)

-- sound: which one, how often and how loud show while it's on
local snd = Card(alerts, 44)
SwitchRow(snd, 0, "Sound", "So you notice while doing something else", "noise")
local how = CreateFrame("Frame", nil, snd)
how:SetPoint("TOPLEFT", 0, -46)
how:SetSize(W, 120)
ns.SoundCycle = Cycle(how, 0, "Which", 130, ns.SOUNDS, "sound", function()
    local s = ns.FindSound(ns.db.sound)
    PlaySound((SOUNDKIT and SOUNDKIT[s.kit]) or s.id, ns.db.channel)
end)
ns.PlaysStepper = Stepper(how, -30, "Plays", 130, function() return ns.db.repeats .. (ns.db.repeats == 1 and " time" or " times") end, function(d)
    ns.db.repeats = math.max(1, math.min(5, (ns.db.repeats or 1) + d))
end)
local channels = {}
for _, c in ipairs(ns.CHANNELS) do channels[#channels + 1] = { key = c, label = c } end
ns.ChannelCycle = Cycle(how, -60, "Volume follows", 130, channels, "channel")
local testSound = ns.Button(how, "Test sound", 96, function() ns.PlayNoise() end)
testSound:SetPoint("TOPLEFT", 12, -90)
ns.OnRefresh(function()
    how:SetShown(ns.db.noise and true or false)
    snd.h = ns.db.noise and 170 or 44
end)

local more = Card(alerts, 132)
SwitchRow(more, 0, "Big warning on screen", "Across the middle of the screen", "banner")
Rule(more, -44)
SwitchRow(more, -44, "Chat message", "In your chat window, with the item link", "chat")
Rule(more, -88)
SwitchRow(more, -88, "Flash the taskbar icon", "For when you're tabbed out of the game", "flash")

local spam = Card(alerts, 44)
SwitchRow(spam, 0, "Spam protection", "One alert per batch, once they stop posting", "spamGuard", nil, "gold")
local quiet = CreateFrame("Frame", nil, spam)
quiet:SetPoint("TOPLEFT", 0, -46)
quiet:SetSize(W, 74)
local why = T.Text(quiet, 12, "dim")
why:SetPoint("TOPLEFT", 12, 0)
why:SetWidth(W - 24)
why:SetText("Some sellers post stack after stack. Reposting mid-batch only puts you behind their next one, so MeFirst waits until nobody has posted ahead of you for this long.")
ns.SpamStepper = Stepper(quiet, -50, "Wait until quiet for", 80, function() return ns.WaitText(ns.SpamWait()) end, function(d)
    -- 1 s steps to 10 s, 5 s to a minute, 15 s to 5 minutes, then a minute at a time
    local v = ns.SpamWait()
    local function step(x) return (x < 10 and 1) or (x < 60 and 5) or (x < 300 and 15) or 60 end
    ns.SetSpamWait(v + d * ((d > 0) and step(v) or step(v - 1)))
end)
ns.OnRefresh(function()
    quiet:SetShown(ns.db.spamGuard and true or false)
    spam.h = ns.db.spamGuard and 130 or 44
end)

local testRow = alerts:Add(26)
local testAll = ns.Button(testRow, "Test all alerts", 116, function() ns.TestAlert() end)
testAll:SetPoint("LEFT")
ns.Tip(testAll, "Sends one of everything you've switched on, exactly like a real alert.")

---------------------------------------------------------------------------
-- Characters
---------------------------------------------------------------------------

local people = ns.NewPage("people")
people:Title("My characters")
local pText = people:Add(34)
local pt = T.Text(pText, 13, "dim")
pt:SetPoint("TOPLEFT")
pt:SetWidth(W)
pt:SetText("Their auctions never count as competition. Characters on this account add themselves when they log in.")

local list = Card(people, 38)
local lines = {}
local function Line(i)
    local l = CreateFrame("Frame", nil, list)
    l:SetSize(W, 36)
    l:SetPoint("TOPLEFT", 0, -1 - (i - 1) * 36)
    l.name = T.Text(l, 13, "text")
    l.name:SetPoint("LEFT", 12, 0)
    l.name:SetWidth(W - 130)
    l.name:SetWordWrap(false)
    l.note = T.Text(l, 12, "dim")
    l.note:SetPoint("RIGHT", -12, 0)
    l.drop = ns.Button(l, "Remove", 70, function(self) ns.RemoveAlt(self.who) ns.Changed() end, { h = 22, size = 12 })
    l.drop:SetPoint("RIGHT", -8, 0)
    if i > 1 then Rule(l, 0) end
    lines[i] = l
    return l
end
ns.alts = lines
ns.OnRefresh(function()
    local mine, typed = ns.CharLists()
    local n = 0
    local function put(name, note, who)
        n = n + 1
        local l = lines[n] or Line(n)
        l.name:SetText(name)
        l.name:Tint(note and who == nil and name == "" and "dim" or "text")
        l.note:SetText(note or "")
        l.drop.who = who
        l.drop:SetShown(who ~= nil)
        l:Show()
    end
    for _, name in ipairs(mine) do put(name, "This account") end
    for _, name in ipairs(typed) do put(name, nil, name) end
    if n == 0 then put("None yet") end
    for i = n + 1, #lines do lines[i]:Hide() end
    list.h = n * 36 + 2
end)

local add = people:Add(82)
local at = T.Text(add, 13, "text")
at:SetPoint("TOPLEFT")
at:SetText("Add one from another account")
local altBox = ns.Input(add, "MeFirstAltBox", W)
altBox:SetPoint("TOPLEFT", 0, -22)
ns.Tip(altBox, "Type the full two-part name (\"Saphira Oakhallow\") and press Enter. Several names: separate them with commas.")
local function AddFromBox()
    for part in (altBox:GetText() or ""):gmatch("[^,]+") do
        if part:find("%S") then
            local n = ns.AddAlt(part)
            if not n then ns.Print("\"" .. part:gsub("^%s+", ""):gsub("%s+$", "") .. "\" doesn't look like a character name.")
            else local hint = ns.OneNameHint(n) if hint ~= "" then ns.Print(n .. hint) end end
        end
    end
    altBox:SetText("")
    altBox:ClearFocus()
    ns.Changed()
end
altBox:SetScript("OnEnterPressed", AddFromBox)
altBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
local altAdd = ns.Button(add, "Add", 54, AddFromBox)
altAdd:SetPoint("TOPLEFT", 0, -56)
local altTarget = ns.Button(add, "Add my target", 112, function()
    local n = TargetName()
    if not n then ns.Print("Target your other character first.")
    elseif not ns.AddAlt(n) then ns.Print("Couldn't read that player's name. Type it in the box instead.") end
    ns.Changed()
end)
altTarget:SetPoint("LEFT", altAdd, "RIGHT", 6, 0)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local set = ns.NewPage("settings")
set:Title("Settings")

local scan = Card(set, 124)
SwitchRow(scan, 0, "Check automatically", "While the auction house is open", "auto", function() ns.RestartTicker() end)
ns.EveryStepper = Stepper(scan, -46, "Check every", 90, function() return ns.db.interval .. " seconds" end, function(d)
    -- 15 s steps up to 2 minutes, 30 s steps above
    local v = ns.db.interval
    local step = (v > 120 or (v == 120 and d > 0)) and 30 or 15
    ns.SetInterval(v + d * step)
end)
Rule(scan, -78)
SwitchRow(scan, -79, "Pause while I buy or sell", "Never changes the list you're looking at", "pauseBuying")

local rep = Card(set, 128)
local rt = T.Text(rep, 13, "gold")
rt:SetPoint("TOPLEFT", 12, -9)
rt:SetText("My usual repost")
local r1 = T.Text(rep, 12, "dim")
r1:SetPoint("TOPLEFT", 12, -30)
r1:SetText("Post at")
ns.Choice(rep, 12, -46, "repostPrice", ns.REPOST_SHORT)
local r2 = T.Text(rep, 12, "dim")
r2:SetPoint("TOPLEFT", 12, -78)
r2:SetText("Lasts")
ns.Choice(rep, 12, -94, "duration", ns.DURATIONS)

local look = Card(set, 88)
SwitchRow(look, 0, "Keep MeFirst in a tab on the auction house", "Alt + drag the tab to move it. Off: a free window", "attach", function() ns.DockChanged() end)
Rule(look, -44)
SwitchRow(look, -44, "Animations", "The drawer slides, pages glide in", "animate")

local foot = set:Add(26)
local setupB = ns.Button(foot, "Run setup again", 126, function() ns.ShowSetup(1) end)
setupB:SetPoint("LEFT")
ns.Tip(setupB, "Walk through every setting, step by step, with explanations.")
local reset = ns.Button(foot, "Reset to defaults", 132, function()
    ns.ResetSettings()
    ns.DockChanged()
    ns.Changed()
    ns.Print("Settings reset to defaults.")
end)
reset:SetPoint("LEFT", setupB, "RIGHT", 6, 0)
local ver = T.Text(foot, 12, "dim")
ver:SetPoint("RIGHT")
ver:SetText("v" .. ns.VERSION)

function ns.ShowOptions() ns.ShowMain("settings") end

-- Also list MeFirst in the game's AddOns settings with a button that opens this page
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local panel = CreateFrame("Frame")
    local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("MeFirst")
    local b = ns.Button(panel, "Open MeFirst settings", 180, function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        ns.ShowOptions()
    end)
    b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -12)
    pcall(function()
        local cat = Settings.RegisterCanvasLayoutCategory(panel, "MeFirst")
        Settings.RegisterAddOnCategory(cat)
    end)
end
