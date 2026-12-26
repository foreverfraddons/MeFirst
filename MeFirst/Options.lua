-- MeFirst: settings window (/mf settings)

local _, ns = ...
local C = ns.C

local opt = ns.Window("MeFirstOptions", 440, 790, C.green .. "MeFirst" .. C.r .. " settings")
opt:SetPoint("CENTER")
ns.options = opt
local refreshers = {}

local function OnChange()
    for _, fn in ipairs(refreshers) do fn() end
    if ns.UpdateMain then ns.UpdateMain() end
end

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------

local function Header(text, y)
    local fs = ns.Label(opt, C.gold .. text .. C.r, "GameFontNormal")
    fs:SetPoint("TOPLEFT", 14, y)
    local line = opt:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.25, 0.75, 0.25, 0.5)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 6, 0)
    line:SetPoint("RIGHT", opt, "RIGHT", -14, 0)
    return fs
end

local function Check(text, key, x, y, tip, after)
    local cb = CreateFrame("CheckButton", nil, opt, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local fs = ns.Label(opt, text)
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        if after then after() end
        OnChange()
    end)
    if tip then ns.Tip(cb, tip) end
    refreshers[#refreshers + 1] = function() cb:SetChecked(ns.db[key] and true or false) end
    return cb, fs
end

-- [<]  value  [>]  that steps through a list of { key, label }
local function Cycle(label, x, y, width, getList, key, after)
    local fs = ns.Label(opt, label)
    fs:SetPoint("TOPLEFT", x, y - 5)
    local prev = ns.Button(opt, "<", 24)
    prev:SetPoint("TOPLEFT", x + 100, y)
    local val = ns.Label(opt, "", "GameFontHighlight")
    val:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    val:SetWidth(width)
    val:SetJustifyH("CENTER")
    local nxt = ns.Button(opt, ">", 24)
    nxt:SetPoint("LEFT", val, "RIGHT", 4, 0)
    local function Index()
        local list = getList()
        for i, it in ipairs(list) do if it.key == ns.db[key] then return i, list end end
        return 1, list
    end
    local function Step(d)
        local i, list = Index()
        i = (i - 1 + d) % #list + 1
        ns.db[key] = list[i].key
        if after then after() end
        OnChange()
    end
    prev:SetScript("OnClick", function() Step(-1) end)
    nxt:SetScript("OnClick", function() Step(1) end)
    refreshers[#refreshers + 1] = function() local i, list = Index() val:SetText(list[i].label) end
    return nxt
end

-- [-]  value  [+]
local function Stepper(label, x, y, getText, onStep)
    local fs = ns.Label(opt, label)
    fs:SetPoint("TOPLEFT", x, y - 5)
    local minus = ns.Button(opt, "-", 24)
    minus:SetPoint("TOPLEFT", x + 100, y)
    local val = ns.Label(opt, "", "GameFontHighlight")
    val:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    val:SetWidth(90)
    val:SetJustifyH("CENTER")
    local plus = ns.Button(opt, "+", 24)
    plus:SetPoint("LEFT", val, "RIGHT", 4, 0)
    minus:SetScript("OnClick", function() onStep(-1) OnChange() end)
    plus:SetScript("OnClick", function() onStep(1) OnChange() end)
    refreshers[#refreshers + 1] = function() val:SetText(getText()) end
    return plus
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------

local y = -42
Header("Scanning", y)
Check("Rescan automatically", "auto", 14, y - 18, "Check your auctions again on a timer while the auction house is open.", ns.RestartTicker)
Stepper("Every", 220, y - 18, function() return ns.db.interval .. " seconds" end, function(d)
    -- 15 s steps up to 2 minutes, 30 s steps above
    local v = ns.db.interval
    local step = (v > 120 or (v == 120 and d > 0)) and 30 or 15
    ns.SetInterval(v + d * step)
end)
Check("Pause auto-rescan while I'm buying or selling", "pauseBuying", 14, y - 44,
    "Automatic rescans wait while you're on a Buy or Sell screen so they don't change what you're looking at. They run as soon as you leave it. Scan now always works.")
Cycle("Alert me when", 14, y - 72, 190, function() return ns.MODES end, "alertMode")
Check("Stick the status window to the auction house", "attach", 14, y - 98,
    "Off: you can drag the window anywhere and it remembers where you put it.", function() if ns.PlaceMain then ns.PlaceMain() end end)

---------------------------------------------------------------------------
-- Whisper
---------------------------------------------------------------------------

y = -172
Header("Whisper", y)
Check("Whisper the alert", "whisper", 14, y - 18, "Sends each alert as a whisper. Up to 5 whispers per scan, then one summary.")

local toLabel = ns.Label(opt, "Whisper to")
toLabel:SetPoint("TOPLEFT", 18, y - 52)
local box = CreateFrame("EditBox", "MeFirstWhisperBox", opt, "InputBoxTemplate")
box:SetSize(150, 22)
box:SetPoint("TOPLEFT", 118, y - 47)
box:SetAutoFocus(false)
box:SetMaxLetters(60)
ns.Tip(box, "Character that gets the whispers, for example one you play on another account. Use the full two-part name (\"Saphira Oakhallow\"), no realm. Leave empty for yourself. Press Enter to save.")

local function SaveBox(self)
    local raw = self:GetText() or ""
    local n = ns.CleanName(raw)
    if raw:gsub("%s", "") ~= "" and n == "" then
        ns.Print("That doesn't look like a character name. Whispers still go to " .. (ns.db.whisperTarget ~= "" and ns.db.whisperTarget or "you") .. ".")
    else
        ns.db.whisperTarget = n
        if n ~= "" then local hint = ns.OneNameHint(n) if hint ~= "" then ns.Print(n .. hint) end end
    end
    OnChange()
end
-- Enter saves, Escape puts the old name back, clicking away saves
box:SetScript("OnEnterPressed", function(self) self.handled = true self:ClearFocus() SaveBox(self) end)
box:SetScript("OnEscapePressed", function(self) self.handled = true self:ClearFocus() OnChange() end)
box:SetScript("OnEditFocusLost", function(self)
    if self.handled then self.handled = nil return end
    SaveBox(self)
end)

local useTarget = ns.Button(opt, "My target", 78, function()
    if UnitExists("target") and UnitIsPlayer("target") then
        local n = ns.UnitFullName("target") or ""
        if n == "" then
            ns.Print("Couldn't read that player's name. Type it in the box instead.")
        else
            ns.db.whisperTarget = n
        end
        OnChange()
    else
        ns.Print("Target a player first.")
    end
end)
useTarget:SetPoint("LEFT", box, "RIGHT", 6, 0)
ns.Tip(useTarget, "Use the player you have targeted.")
local meBtn = ns.Button(opt, "Me", 40, function() ns.db.whisperTarget = "" OnChange() end)
meBtn:SetPoint("LEFT", useTarget, "RIGHT", 4, 0)

local current = ns.Label(opt, "", "GameFontHighlightSmall")
current:SetPoint("TOPLEFT", 118, y - 74)
current:SetWidth(300)

local testWhisper = ns.Button(opt, "Test whisper", 110, function()
    ns.Whisper("[MeFirst] Test whisper: alerts will arrive like this.")
end)
testWhisper:SetPoint("TOPLEFT", 14, y - 94)

refreshers[#refreshers + 1] = function()
    if not box:HasFocus() then box:SetText(ns.db.whisperTarget or "") end
    local target, isMe = ns.WhisperTarget()
    if isMe then
        current:SetText(C.grey .. "Alerts whisper you (" .. (target or "?") .. ")." .. C.r)
    else
        current:SetText(C.grey .. "Alerts whisper " .. C.r .. C.gold .. target .. C.r .. C.grey .. ". They must be logged in." .. C.r)
    end
end

---------------------------------------------------------------------------
-- Noisemaker
---------------------------------------------------------------------------

y = -300
Header("Noisemaker", y)
Check("Play a sound", "noise", 14, y - 18)
local soundNext = Cycle("Sound", 14, y - 46, 120, function() return ns.SOUNDS end, "sound", function()
    if ns.db.noise then local s = ns.FindSound(ns.db.sound) PlaySound((SOUNDKIT and SOUNDKIT[s.kit]) or s.id, ns.db.channel) end
end)
local testSound = ns.Button(opt, "Test sound", 90, function() ns.PlayNoise() end)
testSound:SetPoint("LEFT", soundNext, "RIGHT", 8, 0)
Stepper("Plays", 14, y - 74, function() return ns.db.repeats .. (ns.db.repeats == 1 and " time" or " times") end, function(d)
    ns.db.repeats = math.max(1, math.min(5, (ns.db.repeats or 1) + d))
end)
local channels = {}
for _, c in ipairs(ns.CHANNELS) do channels[#channels + 1] = { key = c, label = c } end
Cycle("Volume channel", 14, y - 102, 120, function() return channels end, "channel")
Check("Flash the WoW icon on my taskbar", "flash", 14, y - 128, "Handy when you are tabbed out of the game.")

---------------------------------------------------------------------------
-- Other
---------------------------------------------------------------------------

y = -462
Header("Other alerts", y)
Check("Big warning on screen", "banner", 14, y - 18)
Check("Message in my chat", "chat", 220, y - 18)
Check("Spam protection", "spamGuard", 14, y - 44,
    "When someone batch-posts (stack after stack, ahead of you), wait until they stop, then send ONE alert with how many are ahead and that it's safe to repost. Reposting in the middle of a batch just puts you behind their next stack.")
ns.SpamStepper = Stepper("Wait until quiet", 14, y - 70, function() return ns.WaitText(ns.SpamWait()) end, function(d)
    -- 1 s steps to 10 s, 5 s to a minute, 15 s to 5 minutes, then a minute at a time
    local v = ns.SpamWait()
    local function step(x) return (x < 10 and 1) or (x < 60 and 5) or (x < 300 and 15) or 60 end
    local st = (d > 0) and step(v) or step(v - 1)
    ns.SetSpamWait(v + d * st)
end)

---------------------------------------------------------------------------
-- Repost and my characters
---------------------------------------------------------------------------

y = -600
Header("Repost to be first", y)
Cycle("Post at", 14, y - 22, 190, function() return ns.REPOST_PRICES end, "repostPrice")
Cycle("Lasts", 14, y - 50, 190, function() return ns.DURATIONS end, "duration")

local altLabel = ns.Label(opt, "My other characters")
altLabel:SetPoint("TOPLEFT", 18, y - 86)
ns.Tip(altLabel, "Characters on another WoW account. Characters that log in with MeFirst on this account are added by themselves. Their auctions never count as competition.")
local altBox = CreateFrame("EditBox", "MeFirstAltBox", opt, "InputBoxTemplate")
altBox:SetSize(110, 22)
altBox:SetPoint("TOPLEFT", 160, y - 81)
altBox:SetAutoFocus(false)
altBox:SetMaxLetters(60)
ns.Tip(altBox, "Type the full two-part name (\"Saphira Oakhallow\") and press Enter (or Add). Several names: separate them with commas.")
local function AddFromBox()
    local added = 0
    for part in (altBox:GetText() or ""):gmatch("[^,]+") do
        if ns.AddAlt(part) then added = added + 1 else ns.Print("\"" .. part:gsub("^%s+", ""):gsub("%s+$", "") .. "\" doesn't look like a character name.") end
    end
    altBox:SetText("")
    altBox:ClearFocus()
    OnChange()
    return added
end
altBox:SetScript("OnEnterPressed", AddFromBox)
altBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
local altAdd = ns.Button(opt, "Add", 48, AddFromBox)
altAdd:SetPoint("LEFT", altBox, "RIGHT", 6, 0)
local altRemove = ns.Button(opt, "Remove", 66, function()
    local t = altBox:GetText() or ""
    if ns.RemoveAlt(t) then altBox:SetText("") else ns.Print("Type one of the names from the list to remove it.") end
    altBox:ClearFocus()
    OnChange()
end)
altRemove:SetPoint("LEFT", altAdd, "RIGHT", 4, 0)
local altTarget = ns.Button(opt, "Add my target", 110, function()
    if UnitExists("target") and UnitIsPlayer("target") then
        local n = ns.AddAlt(ns.UnitFullName("target") or "")
        if not n then ns.Print("Couldn't read that player's name. Type it in the box instead.") end
    else
        ns.Print("Target your other character first.")
    end
    OnChange()
end)
altTarget:SetPoint("TOPLEFT", 14, y - 110)
local altList = ns.Label(opt, "", "GameFontHighlightSmall")
altList:SetPoint("TOPLEFT", 132, y - 114)
altList:SetWidth(290)
altList:SetJustifyV("TOP")
refreshers[#refreshers + 1] = function() altList:SetText(C.grey .. ns.AltsText() .. C.r) end

local testAll = ns.Button(opt, "Test all alerts", 120, function() ns.TestAlert() end)
testAll:SetPoint("BOTTOMLEFT", 12, 12)
local guide = ns.Button(opt, "Guide", 66, function() ns.ShowGuide(1) end)
guide:SetPoint("LEFT", testAll, "RIGHT", 6, 0)
local setupB = ns.Button(opt, "Setup", 66, function() opt:Hide() ns.ShowSetup(1) end)
setupB:SetPoint("LEFT", guide, "RIGHT", 6, 0)
ns.Tip(setupB, "Walk through every setting again, step by step, with explanations.")
local reset = ns.Button(opt, "Reset to defaults", 140, function()
    ns.ResetSettings()
    if ns.PlaceMain and ns.main:IsShown() then ns.PlaceMain() end
    OnChange()
    ns.Print("Settings reset to defaults.")
end)
reset:SetPoint("BOTTOMRIGHT", -12, 12)

local ver = ns.Label(opt, C.grey .. "v" .. ns.VERSION .. C.r, "GameFontHighlightSmall")
ver:SetPoint("TOPRIGHT", -30, -14)

opt:SetScript("OnShow", OnChange)

function ns.UpdateOptions() if opt:IsShown() then OnChange() end end
function ns.ShowOptions() opt:Show() opt:Raise() end

-- Also list MeFirst in the game's AddOns settings with a button that opens this window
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
