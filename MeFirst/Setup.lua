-- MeFirst: first-time setup. Opens once on first launch (and with /mf setup).
-- One step per group of settings: each step explains what the settings do and
-- why, with the real controls right there, so when setup is done every
-- setting has been seen, chosen and understood. Everything can be changed
-- later in /mf settings.

local _, ns = ...
local C = ns.C

local W, H = 560, 560
local s = ns.Window("MeFirstSetup", W, H, "")
s:SetPoint("CENTER")
s.step = 1
ns.setup = s

local refreshers = {}
local function Changed()
    for _, fn in ipairs(refreshers) do fn() end
    if ns.UpdateOptions then ns.UpdateOptions() end
    if ns.UpdateMain then ns.UpdateMain() end
end
s.Changed = Changed

s.body = ns.Label(s, "", "GameFontHighlight")
s.body:SetPoint("TOPLEFT", 16, -44)
s.body:SetWidth(W - 32)
s.body:SetJustifyH("LEFT")
s.body:SetJustifyV("TOP")
s.body:SetSpacing(3)

s.counter = ns.Label(s, "", "GameFontHighlightSmall")
s.counter:SetPoint("BOTTOM", 0, 18)

---------------------------------------------------------------------------
-- Controls (each step has its own panel; the panel sits under the text)
---------------------------------------------------------------------------

local function Panel()
    local p = CreateFrame("Frame", nil, s)
    p:SetSize(W - 32, 200)
    p:SetPoint("TOPLEFT", s.body, "BOTTOMLEFT", 0, -14)    -- right under the text, however long it runs
    p:Hide()
    return p
end

local function Check(p, text, key, x, y, after)
    local cb = ns.Switch(p)
    cb:SetPoint("TOPLEFT", x, y - 3)
    local fs = ns.Label(p, text)
    fs:SetPoint("LEFT", cb, "RIGHT", 9, 0)
    cb:SetScript("OnClick", function(self)
        ns.db[key] = self:GetChecked() and true or false
        if after then after() end
        Changed()
    end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(ns.db[key] and true or false) cb:Look() end
    cb.key = key
    return cb
end

local function Cycle(p, label, x, y, width, getList, key, after)
    local fs = ns.Label(p, label)
    fs:SetPoint("TOPLEFT", x, y - 5)
    local prev = ns.Button(p, "<", 24)
    prev:SetPoint("TOPLEFT", x + 120, y)
    local val = ns.Label(p, "", "GameFontHighlight")
    val:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    val:SetWidth(width)
    val:SetJustifyH("CENTER")
    local nxt = ns.Button(p, ">", 24)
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
        Changed()
    end
    prev:SetScript("OnClick", function() Step(-1) end)
    nxt:SetScript("OnClick", function() Step(1) end)
    refreshers[#refreshers + 1] = function() local i, list = Index() val:SetText(list[i].label) end
    nxt.prevButton = prev
    return nxt
end

local function Stepper(p, label, x, y, getText, onStep)
    local fs = ns.Label(p, label)
    fs:SetPoint("TOPLEFT", x, y - 5)
    local minus = ns.Button(p, "-", 24)
    minus:SetPoint("TOPLEFT", x + 120, y)
    local val = ns.Label(p, "", "GameFontHighlight")
    val:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    val:SetWidth(110)
    val:SetJustifyH("CENTER")
    local plus = ns.Button(p, "+", 24)
    plus:SetPoint("LEFT", val, "RIGHT", 4, 0)
    minus:SetScript("OnClick", function() onStep(-1) Changed() end)
    plus:SetScript("OnClick", function() onStep(1) Changed() end)
    refreshers[#refreshers + 1] = function() val:SetText(getText()) end
    plus.minus = minus
    return plus
end

local function Note(p, x, y, width)
    local fs = ns.Label(p, "", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width or (W - 40))
    fs:SetJustifyH("LEFT")
    return fs
end

local function NameBox(p, name, x, y, width)
    local box = ns.Input(p, name, width)
    box:SetPoint("TOPLEFT", x, y + 2)
    return box
end

local function OnOff(v) return v and (C.green .. "on" .. C.r) or (C.grey .. "off" .. C.r) end
local function Label(list, key)
    for _, it in ipairs(list) do if it.key == key then return it.label end end
    return tostring(key)
end

---------------------------------------------------------------------------
-- The steps
---------------------------------------------------------------------------

local STEPS = {}
local function Step(title, text, build)
    local st = { title = title, text = text, panel = Panel() }
    if build then build(st.panel, st) end
    STEPS[#STEPS + 1] = st
    return st
end

-- 1 -------------------------------------------------------------------------
Step("Welcome",
    "MeFirst watches your auctions and tells you when someone gets ahead of you in the sell queue.\n\n"
    .. "On WoW Forever the cheapest listing sells first, and at the same price the NEWEST listing sells first. So someone can pass you just by posting after you at your price. MeFirst checks your auctions while the auction house is open and warns you: by whisper, sound, a screen warning and a chat message.\n\n"
    .. "MeFirst works next to your other auction addons (Auctionator, TSM and so on). It doesn't change their prices or windows; it only watches and warns.\n\n"
    .. "This setup walks through every setting, one group at a time. Each step says what the setting does and why you'd want it. The defaults are already sensible, so if a step looks right, just press Next. You can change all of it later in " .. C.gold .. "/mf settings" .. C.r .. " and run this again with " .. C.gold .. "/mf setup" .. C.r .. ".")

-- 2 -------------------------------------------------------------------------
Step("Scanning",
    C.gold .. "Rescan automatically" .. C.r .. ": while the auction house is open, MeFirst checks your auctions on a timer. Turn it off if you'd rather press Scan now yourself.\n\n"
    .. C.gold .. "Every" .. C.r .. ": how often it checks (15 seconds to 10 minutes). Shorter catches people sooner; longer is lighter. 60 seconds suits most people. MeFirst also waits a few seconds whenever another addon searches, so it never gets in their way.\n\n"
    .. C.gold .. "Pause while I'm buying or selling" .. C.r .. ": automatic checks wait while you're on a Buy or Sell screen, so they don't change what you're looking at. They run as soon as you leave. Scan now always works.\n\n"
    .. C.gold .. "Keep MeFirst in a tab" .. C.r .. ": a small tab on the right edge of the auction house. Click it to open or close the MeFirst window. Hold Alt and drag it to put it on another side. It shows a red number when someone is ahead of you. Off: a normal window you can drag anywhere. " .. C.gold .. "Animations" .. C.r .. ": the drawer slides and pages glide in.",
    function(p)
        Check(p, "Rescan automatically", "auto", 0, -10, function() if ns.RestartTicker then ns.RestartTicker() end end)
        Stepper(p, "Every", 0, -42, function() return ns.db.interval .. " seconds" end, function(d)
            local v = ns.db.interval
            local step = (v > 120 or (v == 120 and d > 0)) and 30 or 15
            ns.SetInterval(v + d * step)
        end)
        Check(p, "Pause automatic checks while I'm buying or selling", "pauseBuying", 0, -74)
        Check(p, "Keep MeFirst in a tab on the auction house", "attach", 0, -104, function() ns.DockChanged() end)
        Check(p, "Animations", "animate", 0, -134)
    end)

-- 3 -------------------------------------------------------------------------
Step("What counts as getting ahead of you",
    "Pick one or both. Both is recommended.\n\n"
    .. C.gold .. "Someone undercuts me" .. C.r .. ": you're warned when someone lists cheaper than you.\n\n"
    .. C.gold .. "Someone posts after me" .. C.r .. ": you're warned when someone lists at your exact price after you did (on Forever they sell before you).\n\n"
    .. "The one you leave off still shows on the item's line, it just doesn't alert. One of them always stays on.\n\n"
    .. "Each new seller that gets ahead of you is reported once, so you aren't told the same thing every scan. Gear works by price only, because buyers pick gear by price, so for gear only undercuts alert.\n\n"
    .. "Your own characters never count as competition: you'll set those up in a later step.",
    function(p)
        local l = ns.Label(p, "Tell me when")
        l:SetPoint("TOPLEFT", 0, -10)
        local pick = ns.WhenChoice(p, 0, -34)
        ns.setupWhen = pick
        refreshers[#refreshers + 1] = pick.Update
    end)

-- 4 -------------------------------------------------------------------------
local whisperBox
Step("Whispers",
    C.gold .. "Whisper the alert" .. C.r .. ": each alert is sent as a whisper, so you see it even when the auction house is behind other windows.\n\n"
    .. C.gold .. "Whisper to" .. C.r .. ": leave it empty to whisper yourself. Or send alerts to another character, for example one you play on another WoW account, so you hear about it while you play there.\n\n"
    .. "Use the full WoW Forever name with both parts, like " .. C.gold .. "Saphira Oakhallow" .. C.r .. ", and no realm. The game only delivers whispers to the name alone. That character has to be online. If the game says they aren't, MeFirst tells you in chat.\n\n"
    .. "To stop flooding chat, at most 5 whispers go out per scan; anything more becomes one summary.",
    function(p)
        Check(p, "Whisper the alert", "whisper", 0, -6)
        local l = ns.Label(p, "Whisper to")
        l:SetPoint("TOPLEFT", 4, -42)
        whisperBox = NameBox(p, "MeFirstSetupWhisperBox", 90, -37, 170)
        local function save(self)
            local raw = self:GetText() or ""
            local n = ns.CleanName(raw)
            if raw:gsub("%s", "") ~= "" and n == "" then
                ns.Print("That doesn't look like a character name.")
            else
                ns.db.whisperTarget = n
                if n ~= "" then local hint = ns.OneNameHint(n) if hint ~= "" then ns.Print(n .. hint) end end
            end
            Changed()
        end
        whisperBox:SetScript("OnEnterPressed", function(self) self.handled = true self:ClearFocus() save(self) end)
        whisperBox:SetScript("OnEscapePressed", function(self) self.handled = true self:ClearFocus() Changed() end)
        whisperBox:HookScript("OnEditFocusLost", function(self)
            if self.handled then self.handled = nil return end
            save(self)
        end)
        local tgt = ns.Button(p, "My target", 80, function()
            if UnitExists("target") and UnitIsPlayer("target") then
                local n = ns.UnitFullName("target") or ""
                if n == "" then ns.Print("Couldn't read that player's name. Type it in the box instead.") else ns.db.whisperTarget = n end
            else
                ns.Print("Target a player first.")
            end
            Changed()
        end)
        tgt:SetPoint("LEFT", whisperBox, "RIGHT", 8, 0)
        local me = ns.Button(p, "Me", 44, function() ns.db.whisperTarget = "" Changed() end)
        me:SetPoint("LEFT", tgt, "RIGHT", 4, 0)
        local test = ns.Button(p, "Send a test whisper", 150, function()
            ns.Whisper("[MeFirst] Test whisper: this is where your alerts will arrive.")
        end)
        test:SetPoint("TOPLEFT", 0, -72)
        local who = Note(p, 0, -104)
        refreshers[#refreshers + 1] = function()
            whisperBox:SetText(ns.db.whisperTarget or "")
            local target, isMe = ns.WhisperTarget()
            if not ns.db.whisper then who:SetText(C.grey .. "Whisper alerts are off." .. C.r)
            elseif isMe then who:SetText(C.grey .. "Alerts will whisper you (" .. (target or "?") .. ")." .. C.r)
            else who:SetText(C.grey .. "Alerts will whisper " .. C.r .. C.gold .. target .. C.r .. C.grey .. ". They must be online." .. C.r) end
        end
    end)

-- 5 -------------------------------------------------------------------------
Step("Noisemaker",
    "A sound, so you notice an alert even while you're doing something else.\n\n"
    .. C.gold .. "Sound" .. C.r .. ": pick one; you'll hear it when you change it. " .. C.gold .. "Plays" .. C.r .. ": how many times in a row (1 to 5). "
    .. C.gold .. "Volume channel" .. C.r .. ": which of the game's volume sliders it follows. Master is loudest. Pick SFX or Dialog if you keep those louder than your music.\n\n"
    .. C.gold .. "Flash the WoW icon" .. C.r .. ": makes the game's taskbar icon blink, handy when you're tabbed out.",
    function(p)
        Check(p, "Play a sound", "noise", 0, -6)
        local nxt = Cycle(p, "Sound", 0, -38, 130, function() return ns.SOUNDS end, "sound", function()
            if ns.db.noise then local snd = ns.FindSound(ns.db.sound) PlaySound((SOUNDKIT and SOUNDKIT[snd.kit]) or snd.id, ns.db.channel) end
        end)
        local test = ns.Button(p, "Test sound", 90, function() ns.PlayNoise() end)
        test:SetPoint("LEFT", nxt, "RIGHT", 8, 0)
        Stepper(p, "Plays", 0, -70, function() return ns.db.repeats .. (ns.db.repeats == 1 and " time" or " times") end, function(d)
            ns.db.repeats = math.max(1, math.min(5, (ns.db.repeats or 1) + d))
        end)
        local channels = {}
        for _, c in ipairs(ns.CHANNELS) do channels[#channels + 1] = { key = c, label = c } end
        Cycle(p, "Volume channel", 0, -102, 130, function() return channels end, "channel")
        Check(p, "Flash the WoW icon on my taskbar", "flash", 0, -134)
    end)

-- 6 -------------------------------------------------------------------------
Step("Screen and chat",
    C.gold .. "Big warning on screen" .. C.r .. ": a raid-warning style message in the middle of the screen.\n\n"
    .. C.gold .. "Message in my chat" .. C.r .. ": the full alert in your chat window, with the item link. Useful to scroll back later.\n\n"
    .. "Press " .. C.gold .. "Test all alerts" .. C.r .. " to see and hear everything you've switched on so far, exactly as a real alert.",
    function(p)
        Check(p, "Big warning on screen", "banner", 0, -6)
        Check(p, "Message in my chat", "chat", 0, -36)
        local t = ns.Button(p, "Test all alerts", 130, function() ns.TestAlert() end)
        t:SetPoint("TOPLEFT", 0, -72)
    end)

-- 7 -------------------------------------------------------------------------
Step("Spam protection",
    "Some sellers (and posting addons) put up stack after stack, a few seconds apart. Without protection, every stack would be its own whisper and sound.\n\n"
    .. "With " .. C.gold .. "Spam protection" .. C.r .. " on, MeFirst holds the alert and keeps an eye on that item. Every new post ahead of you restarts the wait. Once nobody has posted ahead of you for the time below, you get ONE alert: how many are ahead of you now, and that it should be safe to repost.\n\n"
    .. "Why wait? On Forever the newest listing sells first, so reposting in the middle of someone's batch just puts you behind their next stack.\n\n"
    .. "The trade-off: even a single post ahead of you is reported only after the wait. Shorter = sooner, longer = calmer. If the auction house closes while an alert is held, it goes out straight away.",
    function(p)
        Check(p, "Spam protection", "spamGuard", 0, -10)
        Stepper(p, "Wait until quiet for", 0, -42, function() return ns.WaitText(ns.SpamWait()) end, function(d)
            local v = ns.SpamWait()
            local function step(x) return (x < 10 and 1) or (x < 60 and 5) or (x < 300 and 15) or 60 end
            ns.SetSpamWait(v + d * ((d > 0) and step(v) or step(v - 1)))
        end)
        local n = Note(p, 0, -76)
        n:SetText(C.grey .. "1 second up to 1 hour. Also: /mf spam 45, /mf spam off." .. C.r)
    end)

-- 8 -------------------------------------------------------------------------
Step("Repost to be first",
    "When someone is ahead of you, click the item in MeFirst to open its repost page. What it offers:\n\n"
    .. C.gold .. "Repost" .. C.r .. " (you have more in your bags): posts a new listing at the price below. The newest listing sells first, so that puts you back in front.\n"
    .. C.gold .. "Cancel" .. C.r .. " (none in your bags): cancels your listing so you can post it again. The item comes back by mail, which can take a while, and the game keeps the deposit. When it arrives, the line offers " .. C.gold .. "Post" .. C.r .. ".\n\n"
    .. "Every click does exactly one thing, and nothing is ever posted or cancelled without your click (the game requires that).\n\n"
    .. C.gold .. "Post at" .. C.r .. ": match the front price (you'll be newest at that price, so first), or go 1 copper under it. " .. C.gold .. "Lasts" .. C.r .. ": how long the new listing runs.",
    function(p)
        Cycle(p, "Post at", 0, -10, 220, function() return ns.REPOST_PRICES end, "repostPrice")
        Cycle(p, "Lasts", 0, -42, 220, function() return ns.DURATIONS end, "duration")
    end)

-- 9 -------------------------------------------------------------------------
local altBox, altList, addAlts
Step("Your characters",
    "Your own characters never count as competition, so your alts can post without setting off alerts.\n\n"
    .. "Every character that logs in with MeFirst on this WoW account is remembered by itself. Characters on " .. C.gold .. "another WoW account" .. C.r .. " can't be seen, so add them here: type the full two-part name (like " .. C.gold .. "Saphira Oakhallow" .. C.r .. ") and press Enter or Add. Several names: separate them with commas. Target one of them and press Add my target, if they're nearby.\n\n"
    .. "Names are matched without the realm, because Forever's realm label is different on every game client.",
    function(p)
        altBox = NameBox(p, "MeFirstSetupAltBox", 4, -10, 170)
        local function add()
            if not (altBox:GetText() or ""):find("%S") then altBox:ClearFocus() return end
            for part in (altBox:GetText() or ""):gmatch("[^,]+") do
                local n = ns.AddAlt(part)
                if not n then ns.Print("\"" .. part:gsub("^%s+", ""):gsub("%s+$", "") .. "\" doesn't look like a character name.")
                else local hint = ns.OneNameHint(n) if hint ~= "" then ns.Print(n .. hint) end end
            end
            altBox:SetText("")
            altBox:ClearFocus()
            Changed()
        end
        addAlts = add
        altBox:SetScript("OnEnterPressed", add)
        altBox:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
        local a = ns.Button(p, "Add", 48, add)
        a:SetPoint("LEFT", altBox, "RIGHT", 8, 0)
        local r = ns.Button(p, "Remove", 66, function()
            if not ns.RemoveAlt(altBox:GetText() or "") then ns.Print("Type one of the names from the list to remove it.") else altBox:SetText("") end
            altBox:ClearFocus()
            Changed()
        end)
        r:SetPoint("LEFT", a, "RIGHT", 4, 0)
        local t = ns.Button(p, "Add my target", 110, function()
            if UnitExists("target") and UnitIsPlayer("target") then
                if not ns.AddAlt(ns.UnitFullName("target") or "") then ns.Print("Couldn't read that player's name. Type it in the box instead.") end
            else
                ns.Print("Target your other character first.")
            end
            Changed()
        end)
        t:SetPoint("LEFT", r, "RIGHT", 4, 0)
        altList = Note(p, 4, -44)
        refreshers[#refreshers + 1] = function() altList:SetText(C.grey .. "Your characters: " .. ns.AltsText() .. C.r) end
    end)

-- 10 ------------------------------------------------------------------------
local summary
Step("All set",
    "Here's how MeFirst is set up. Open the auction house and it starts watching. Click the MeFirst tab on its edge to open the window, which shows each auction: " .. C.green .. "FIRST in line" .. C.r .. ", or how many are ahead of you. Click one you're behind on to repost it.\n\n"
    .. C.gold .. "/mf" .. C.r .. " opens the window, " .. C.gold .. "/mf settings" .. C.r .. " changes any of this, " .. C.gold .. "/mf help" .. C.r .. " opens the guide, and " .. C.gold .. "/mf setup" .. C.r .. " runs this again.",
    function(p)
        summary = Note(p, 0, -4)
        summary:SetJustifyV("TOP")
        local t = ns.Button(p, "Test all alerts", 130, function() ns.TestAlert() end)
        t:SetPoint("BOTTOMLEFT", 0, 0)
        refreshers[#refreshers + 1] = function()
            local db = ns.db
            local target, isMe = ns.WhisperTarget()
            local lines = {
                "Scanning: " .. OnOff(db.auto) .. ", every " .. db.interval .. " s; pauses while buying/selling: " .. OnOff(db.pauseBuying) .. "; tab on the AH: " .. OnOff(db.attach) .. "; animations: " .. OnOff(db.animate),
                "Alerts when: " .. Label(ns.MODES, db.alertMode),
                "Whisper: " .. OnOff(db.whisper) .. (db.whisper and (" to " .. (isMe and ("you (" .. (target or "?") .. ")") or (target or "?"))) or ""),
                "Sound: " .. OnOff(db.noise) .. (db.noise and (" (" .. ns.FindSound(db.sound).label .. ", " .. db.repeats .. "x, " .. db.channel .. ")") or "") .. "; taskbar flash: " .. OnOff(db.flash),
                "Screen warning: " .. OnOff(db.banner) .. "; chat message: " .. OnOff(db.chat),
                "Spam protection: " .. OnOff(db.spamGuard) .. (db.spamGuard and (", waits " .. ns.WaitText(ns.SpamWait()) .. " of quiet") or ""),
                "Repost: " .. Label(ns.REPOST_PRICES, db.repostPrice) .. ", lasts " .. Label(ns.DURATIONS, db.duration),
                "Your characters: " .. ns.AltsText(),
            }
            summary:SetText(table.concat(lines, "\n"))
        end
    end)

ns.SETUP_STEPS = STEPS

---------------------------------------------------------------------------
-- Moving through the steps
---------------------------------------------------------------------------

s.prev = ns.Button(s, "< Back", 90, function() s:Go(s.step - 1) end)
s.prev:SetPoint("BOTTOMLEFT", 12, 12)
s.next = ns.Button(s, "Next >", 90, function()
    if s.step >= #STEPS then s.finished = true s:Hide() else s:Go(s.step + 1) end
end)
s.next:SetPoint("BOTTOMRIGHT", -12, 12)
s.skip = ns.Button(s, "Skip setup", 100, function() s:Hide() end)
s.skip:SetPoint("RIGHT", s.next, "LEFT", -6, 0)

function s:Go(n)
    n = math.max(1, math.min(#STEPS, math.floor(tonumber(n) or 1)))
    -- a name typed but not yet saved with Enter is saved when you move on
    if whisperBox and whisperBox:HasFocus() then whisperBox:ClearFocus() end
    -- and a character typed but not yet added
    if addAlts then addAlts() end
    self.step = n
    for i, st in ipairs(STEPS) do if i == n then st.panel:Show() else st.panel:Hide() end end
    local st = STEPS[n]
    self.title:SetText("MeFirst setup: " .. st.title)
    self.body:SetText(st.text)
    self.counter:SetText(C.grey .. "Step " .. n .. " of " .. #STEPS .. C.r)
    self.prev:SetEnabled(n > 1)
    self.next:SetText(n >= #STEPS and "Finish" or "Next >")
    if n >= #STEPS then self.skip:Hide() else self.skip:Show() end
    Changed()
end

-- Closing setup in any way counts as done, so it never pops up by itself again.
s:SetScript("OnHide", function()
    if not ns.db then return end
    if addAlts then addAlts() end
    local first = not ns.db.setupDone
    ns.db.setupDone, ns.db.guideSeen = true, true
    if s.finished then
        ns.Print("Setup done. " .. C.gold .. "/mf settings" .. C.r .. " changes anything, " .. C.gold .. "/mf help" .. C.r .. " opens the guide.")
    elseif first then
        ns.Print("Setup skipped; the defaults are in use. Run it any time with " .. C.gold .. "/mf setup" .. C.r .. ".")
    end
    s.finished = nil
end)

function ns.ShowSetup(step)
    s:Go(step or 1)
    s:Show()
    s:Raise()
end
