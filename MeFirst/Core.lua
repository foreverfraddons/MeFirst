-- MeFirst: core (settings, alerts, auction scanning, events, slash commands)
--
-- WoW Forever sells cheapest first, and at the same price the NEWEST post
-- sells first. MeFirst treats an auction as "ahead of you" when it is
-- cheaper than yours, or the same price and posted after yours (newer
-- auctions have higher auction IDs).
--
-- The auction house only answers while its window is open, so MeFirst
-- scans while you are standing at the auctioneer.

local ADDON, ns = ...
ns.VERSION = "1.5.0"

ns.C = {
    green = "|cff3fbf3f", red = "|cffff4040", grey = "|cff9d9d9d",
    gold = "|cffffd100", white = "|cffffffff", r = "|r",
}
local C = ns.C

ns.DEFAULTS = {
    auto          = true,       -- rescan automatically while the AH is open
    interval      = 60,         -- seconds between automatic rescans
    pauseBuying   = true,       -- skip auto rescans while you are on a buy or sell screen
    alertMode     = "any",      -- "any" = both, "undercut" = cheaper only, "newer" = posted after you only
    whisper       = true,       -- whisper the alert
    whisperTarget = "",         -- "" = yourself, otherwise a character name (Name or Name-Realm)
    noise         = true,       -- noisemaker on
    sound         = "raid",     -- key into ns.SOUNDS
    repeats       = 2,          -- how many times the sound plays
    channel       = "Master",   -- sound channel
    flash         = true,       -- flash the WoW icon on the taskbar
    banner        = true,       -- centre-screen warning
    chat          = true,       -- print the alert in your chat window
    attach        = true,       -- live in a tab on the AH's edge (tabSpot: where, once moved)
    animate       = true,       -- the drawer slides, pages glide in
    collapsed     = true,       -- that tab is tucked away (remembered, not a setting)
    guideSeen     = false,      -- first-launch guide finished
    setupDone     = false,      -- first-time setup finished (or skipped)
    repostPrice   = "match",    -- "match" the front price, or "under" it by 1 copper
    duration      = 2,          -- repost duration: 1 = 12 h, 2 = 24 h, 3 = 48 h
    spamGuard     = true,       -- spam protection: hold alerts while someone batch-posts ahead of you
    spamWait      = 60,         -- ...until nobody has posted ahead for this many seconds
}

-- Noisemaker sounds. The name in SOUNDKIT is tried first, the number is a fallback.
ns.SOUNDS = {
    { key = "raid",    label = "Raid warning", kit = "RAID_WARNING",          id = 8959 },
    { key = "ready",   label = "Ready check",  kit = "READY_CHECK",           id = 8960 },
    { key = "alarm",   label = "Alarm clock",  kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    { key = "whisper", label = "Whisper ping", kit = "TELL_MESSAGE",          id = 3081 },
    { key = "mapping", label = "Map ping",     kit = "MAP_PING",              id = 3175 },
    { key = "ah",      label = "Auction bell", kit = "AUCTION_WINDOW_OPEN",   id = 5274 },
}
ns.CHANNELS = { "Master", "SFX", "Dialog" }
ns.REPOST_PRICES = {
    { key = "match", label = "Match the front price" },
    { key = "under", label = "1 copper under the front" },
}
ns.DURATIONS = {
    { key = 1, label = "12 hours" },
    { key = 2, label = "24 hours" },
    { key = 3, label = "48 hours" },
}
ns.MODES = {
    { key = "any",      label = "Undercut or posted after me" },
    { key = "undercut", label = "Someone undercuts me" },
    { key = "newer",    label = "Someone posts after me" },
}
-- the two reasons to alert, each on or off by itself
ns.WHY = {
    { key = "undercut", label = "Someone undercuts me", tip = "They list it cheaper than you." },
    { key = "newer", label = "Someone posts after me", tip = "They list it at your price after you did, so theirs sells first. Gear sells by price only, so for gear only undercuts alert." },
}
function ns.AlertsOn(why) return ns.db.alertMode ~= (why == "newer" and "undercut" or "newer") end
-- one always stays on: to stop alerts altogether there are the alert switches
function ns.ToggleWhy(why)
    local other = why == "newer" and "undercut" or "newer"
    if not ns.AlertsOn(why) then ns.db.alertMode = "any"
    elseif ns.AlertsOn(other) then ns.db.alertMode = other end
end
-- the same choices, short enough to sit side by side in the drawer
ns.REPOST_SHORT = { { key = "match", label = "Match the front" }, { key = "under", label = "1 copper under" } }

local MAX_WHISPERS_PER_SCAN = 5
local MIN_INTERVAL, MAX_INTERVAL = 15, 600

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(C.green .. "MeFirst:" .. C.r .. " " .. msg)
end
local Print = ns.Print

function ns.KeyStr(k)
    return table.concat({ k.itemID or 0, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0 }, ":")
end
local KeyStr = ns.KeyStr

-- Plain-text money (coin icons don't show inside whispers)
function ns.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, c) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return string.format("%dc", c)
end
local Money = ns.Money

-- Open/closed comes from the game's events, not from Blizzard's window being
-- visible: TSM, aux and others can hide Blizzard's window and show their own.
ns.ahOpen = false
function ns.AHOpen()
    return ns.ahOpen
end
local AHOpen = ns.AHOpen

-- WoW Forever name rules (learned by the Command Center addons):
-- * a character has two names, "Saphira Oakhallow", each part capitalised;
-- * the "-Realm" part is a label each game client makes up (two players see
--   different ones, and it can come through empty, "Saphira Oakhallow-"),
--   so it is never used to tell people apart;
-- * whispers go to the name alone: "Name-Realm" and "Name-" come back as
--   "No player named ... is currently playing".
-- So MeFirst keeps, shows, compares and whispers people by the name alone.

-- the name without its realm label: "Saphira Oakhallow-Realm9" -> "Saphira Oakhallow"
function ns.NameOnly(n)
    if type(n) ~= "string" or (issecretvalue and issecretvalue(n)) then return nil end
    -- names never hold a "-", so everything from the first one is the label
    -- (labels can hold one themselves: "-Azjol-Nerub")
    n = n:match("^([^%-]*)") or n
    return (n:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- lower case that also folds accented Latin capitals (À-Þ -> à-þ)
function ns.Lower(w)
    return (w:lower():gsub("\195([\128-\158])", function(c)
        if c == "\151" then return "\195" .. c end   -- × isn't a letter
        return "\195" .. string.char(c:byte() + 32)
    end))
end

-- Cleans a typed or game-given name: drops the realm label, tidies spaces
-- (underscores count as spaces) and capitalises each part. Returns "" when it
-- isn't a name (digits or punctuation).
function ns.CleanName(name)
    local n = ns.NameOnly(name)
    if not n then return "" end
    n = n:gsub("_", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if n == "" or n:find("[%d%p]") then return "" end
    -- capitalise each part; accented Latin letters (UTF-8 "\195" + byte) too
    n = n:gsub("(%S+)", function(w)
        w = ns.Lower(w)
        local a = w:sub(1, 1)
        if a:match("%a") then return a:upper() .. w:sub(2) end
        local b = w:byte(2)
        if a == "\195" and b and b >= 160 and b <= 190 and b ~= 183 then return "\195" .. string.char(b - 32) .. w:sub(3) end
        return w
    end)
    return n
end

-- one spelling to compare by: lower case, no spaces
function ns.NameKey(n)
    n = ns.CleanName(n)
    if n == "" then return nil end
    return (ns.Lower(n):gsub(" ", ""))
end

-- Same person? The whole name must match: two people can share a first
-- name ("Karl Felgrin", "Karl Ashby").
function ns.SameName(a, b)
    local ka, kb = ns.NameKey(a), ns.NameKey(b)
    return ka ~= nil and ka == kb
end
-- Is this seller one of my saved characters? Whole names only. One exception:
-- when the game gives the seller as a first name alone, it matches a saved
-- full name with that first name (the game hid the surname; there is no way to
-- tell, and my own characters must never count). A saved first name alone
-- never matches a seller who has a surname.
function ns.SellerIs(saved, seller)
    if ns.SameName(saved, seller) then return true end
    local cs, cr = ns.CleanName(saved), ns.CleanName(seller)
    if cs == "" or cr == "" or cr:find(" ", 1, true) or not cs:find(" ", 1, true) then return false end
    return ns.NameKey(cs:match("^(%S+)")) == ns.NameKey(cr)
end

-- A unit's full two-part name. The game may give the surname in several
-- places, so try them all (as Command Center does), but never the realm.
function ns.UnitFullName(unit)
    local function ok(v) return not (issecretvalue and issecretvalue(v)) and type(v) == "string" and v ~= "" end
    local main, second = UnitName(unit)
    if not ok(main) then return nil end
    local whole = ns.CleanName(main)
    if whole == "" then return nil end
    if whole:find(" ", 1, true) then return whole end
    local realm = (GetRealmName and GetRealmName()) or ""
    -- a surname is one clean word that isn't the realm label (labels like
    -- "CAMWOWUS2Realm10RPPvP" carry digits, so CleanName refuses them)
    local function surname(v)
        if not ok(v) or v == main or v:gsub("%s", "") == realm:gsub("%s", "") then return nil end
        local c = ns.CleanName(v)
        if c == "" or c:find(" ", 1, true) then return nil end
        return c
    end
    -- UnitName's second value is the realm for other players; only for me can it be the surname
    local cands = {}
    if unit == "player" then cands[1] = second end
    for _, fn in ipairs({ "UnitSecondaryName", "UnitSurname", "UnitLastName" }) do
        local f = _G[fn]
        if type(f) == "function" then local okc, v = pcall(f, unit) if okc then cands[#cands + 1] = v end end
    end
    if C_PlayerInfo and type(C_PlayerInfo.GetSecondaryName) == "function" then
        local okc, v = pcall(C_PlayerInfo.GetSecondaryName, unit) if okc then cands[#cands + 1] = v end
    end
    for _, v in ipairs(cands) do
        local sn = surname(v)
        if sn then return whole .. " " .. sn end
    end
    if GetUnitName then
        local okc, g = pcall(GetUnitName, unit, true)
        if okc and ok(g) then
            local c = ns.CleanName(g)
            if c:find(" ", 1, true) and ns.NameKey(c:match("^(%S+)")) == ns.NameKey(whole) then return c end
        end
    end
    return whole
end

-- my own name as the game spells it to others
function ns.MyName()
    local n = ns.UnitFullName("player")
    if n and n ~= "" then return n end
    n = ns.CleanName(UnitName("player"))
    return (n ~= "") and n or nil
end

-- the name to whisper: the name alone, never "Name-Realm"
function ns.WhisperTarget()
    local t = ns.db and ns.db.whisperTarget or ""
    if t == "" then return ns.MyName(), true end
    return ns.CleanName(t), false
end

-- a first name alone may not reach the player on Forever
function ns.OneNameHint(n)
    if type(n) == "string" and n ~= "" and not n:find(" ", 1, true) then
        return C.grey .. " (Forever names have two parts; add the surname, for example \"" .. n .. " Oakhallow\", if it has one.)" .. C.r
    end
    return ""
end

function ns.FindSound(key)
    for _, s in ipairs(ns.SOUNDS) do if s.key == key then return s end end
    return ns.SOUNDS[1]
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------

function ns.Whisper(msg)
    local target = ns.WhisperTarget()
    if not target or target == "" then
        if not ns.noTargetSaid then
            ns.noTargetSaid = true
            Print(C.red .. "Couldn't work out who to whisper. Set a name on the Alerts page." .. C.r)
        end
        return false
    end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    -- WoW refuses chat lines over 255 characters: drop the item link's colour
    -- codes first, then cut what's left
    -- colour codes that aren't part of a real item link (MeFirst's own name
    -- fallback, "item 1234") go: chat may refuse colour outside links
    msg = msg:gsub("|c(%x%x%x%x%x%x%x%x)(%[[^%]|]*%])|r", "%2"):gsub("|c%x%x%x%x%x%x%x%x(item %d+)|r", "%1")
    if #msg > 255 then msg = msg:gsub("|c%x%x%x%x%x%x%x%x|H.-|h(%[.-%])|h|r", "%1"):gsub("|cn[^:]*:|H.-|h(%[.-%])|h|r", "%1") end
    if #msg > 255 then
        -- still too long: remove every remaining escape so the cut can't break one
        msg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
        msg = msg:sub(1, 252) .. "..."
    end
    -- the game can lock addon chat (for example in some instanced content)
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        Print(C.grey .. "Chat is locked right now, so the whisper was skipped." .. C.r)
        return false
    end
    local ok = pcall(send, msg, "WHISPER", nil, target)
    if not ok then Print(C.red .. "Couldn't send the whisper to " .. target .. "." .. C.r) end
    if ok then
        -- remembered for a few seconds, oldest first, so a "No player named" line can be paired with it
        ns.sentWhispers = ns.sentWhispers or {}
        table.insert(ns.sentWhispers, { to = target, msg = msg, at = GetTime() })
        while #ns.sentWhispers > 20 do table.remove(ns.sentWhispers, 1) end
    end
    return ok
end

-- The game says "No player named 'X' is currently playing" right after our
-- whisper. If that person has whispered us in another spelling, try that one
-- once (Command Center's Messenger does the same); otherwise say why.
ns.rawNames = {}     -- NameKey -> the exact spelling the game last used for them
function ns.NoteRawName(sender)
    -- secret test first: comparing a secret value is itself an error
    if (issecretvalue and issecretvalue(sender)) or type(sender) ~= "string" or sender == "" then return end
    local k = ns.NameKey(sender)
    if k then ns.rawNames[k] = sender end
end
function ns.OnSystemMessage(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
    local list = ns.sentWhispers
    if not list or #list == 0 then return end
    local pat = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    local said = msg:match(pat)
    if not said then return end
    -- the oldest recent whisper to exactly that spelling (the game names what we sent)
    local now, w = GetTime(), nil
    for i = #list, 1, -1 do if now - list[i].at > 5 then table.remove(list, i) end end
    for i, x in ipairs(list) do
        if x.to == said or ns.Lower(x.to) == ns.Lower(said) then w = table.remove(list, i) break end
    end
    if not w then return end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local alt = ns.rawNames[ns.NameKey(w.to) or ""]
    if not w.retried and alt and alt ~= w.to and alt:sub(-1) ~= "-" and send then
        -- once, with the exact spelling the game last used for them (as Command Center does)
        if pcall(send, w.msg, "WHISPER", nil, alt) then
            table.insert(list, { to = alt, msg = w.msg, at = GetTime(), retried = true })
        end
        return
    end
    if (ns.notFoundSaid or 0) + 60 < now then
        ns.notFoundSaid = now
        local shown = ns.CleanName(w.to)
        local hint = shown:find(" ", 1, true) and "" or " WoW Forever names have two parts, for example \"Saphira Oakhallow\"; type the full name."
        Print(C.grey .. "The whisper didn't reach " .. shown .. ": the game says they aren't online." .. hint .. C.r)
    end
end


function ns.PlayNoise()
    local db = ns.db
    local s = ns.FindSound(db.sound)
    local id = (SOUNDKIT and SOUNDKIT[s.kit]) or s.id
    local times = math.max(1, math.min(5, db.repeats or 1))
    for i = 1, times do
        C_Timer.After((i - 1) * 0.7, function() PlaySound(id, db.channel or "Master") end)
    end
end

function ns.Flash()
    if FlashClientIcon then pcall(FlashClientIcon) end
end

-- alerts = list of { msg = "...", link = "..." } collected during one scan
function ns.SendAlerts(alerts)
    local db = ns.db
    if #alerts == 0 then return end
    if db.noise then ns.PlayNoise() end
    if db.flash then ns.Flash() end
    if db.banner then
        local what = (#alerts == 1) and (alerts[1].link or "an item") or (#alerts .. " items")
        local text = "MeFirst: someone is ahead of you on " .. what
        local color = ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.3, b = 0.1 }
        if RaidWarningUtil and RaidWarningUtil.AddMessage then
            pcall(RaidWarningUtil.AddMessage, text, color)
        elseif RaidNotice_AddMessage and RaidWarningFrame then
            pcall(RaidNotice_AddMessage, RaidWarningFrame, text, color)
        end
    end
    for i, a in ipairs(alerts) do
        if db.chat then Print(a.msg) end
        if db.whisper and i <= MAX_WHISPERS_PER_SCAN then ns.Whisper(a.msg) end
    end
    if db.whisper and #alerts > MAX_WHISPERS_PER_SCAN then
        ns.Whisper(string.format("[MeFirst] ...and %d more items have someone ahead of you.", #alerts - MAX_WHISPERS_PER_SCAN))
    end
end

---------------------------------------------------------------------------
-- Spam protection
-- Batch posters (and posting addons) put up stack after stack, one every few
-- seconds. Without this, each one would be its own whisper and sound. With it,
-- the first alert for an item is held; every new one restarts the wait; once
-- a check shows nobody has posted ahead of you for spamWait seconds, ONE alert
-- goes out saying how many units are ahead and that it's safe to repost now.
-- (Reposting in the middle of a batch would just put you behind the next stack.)
---------------------------------------------------------------------------
ns.SPAM_MIN, ns.SPAM_MAX = 1, 3600
ns.held = {}    -- item key -> { link, word, first, last, rises, ahead, front, mine, token }
function ns.SpamWait()
    return math.max(ns.SPAM_MIN, math.min(ns.SPAM_MAX, math.floor(tonumber(ns.db.spamWait) or 60)))
end
function ns.SetSpamWait(n)
    n = tonumber(n)
    if not n then return nil end
    ns.db.spamWait = math.max(ns.SPAM_MIN, math.min(ns.SPAM_MAX, math.floor(n)))
    return ns.db.spamWait
end
function ns.WaitText(sec)
    if sec < 60 then return sec .. " s" end
    local m, r = math.floor(sec / 60), sec % 60
    return (r == 0) and (m .. " min") or (m .. " min " .. r .. " s")
end

-- the one alert that goes out when the batch is over
local function ReleaseMsg(h, st, note)
    local ahead = (st and st.ahead) or h.ahead or 0
    local word = h.word or "unit"
    local front, mine = (st and st.front) or h.front, (st and st.mine) or h.mine
    local times = (h.rises > 1) and (" (seen " .. h.rises .. " times in a row)") or ""
    local msg = string.format("[MeFirst] %s: someone posted ahead of you%s. %s ahead of you now. %s",
        h.link or "item", times, ns.Count(ahead, word), note)
    if front and mine then msg = msg .. string.format(" Front: %s | Yours: %s", Money(front), Money(mine)) end
    return { msg = msg, link = h.link }
end

-- is a held alert still about a listing I have? (not sold, cancelled or cancelled-to-repost)
-- Muted items: still checked and shown, but they never alert. Kept until unmuted.
function ns.IsMuted(key)
    local m = ns.db and ns.db.muted
    return type(m) == "table" and m[key] == true
end
function ns.ToggleMute(key)
    if type(ns.db.muted) ~= "table" then ns.db.muted = {} end
    if ns.IsMuted(key) then ns.db.muted[key] = nil
    else
        ns.db.muted[key] = true
        ns.held[key] = nil      -- an alert that was waiting isn't wanted any more
    end
    ns.UpdateMain()
end

local function HoldGone(key)
    if ns.IsMuted(key) then return true end
    local o = ns.owned[key]
    if o then return o.waiting and true or false end
    -- an empty list only counts once the game has answered for my auctions
    -- this visit (before that it may just not have loaded)
    return next(ns.owned) ~= nil or ns.ownedAnswered == true
end
ns.HoldGone = HoldGone
-- is anybody ahead for a reason you want to hear about?
local function StillMatters(st, h)
    -- my listing is past the first results: go by what the alert was held for
    if st and st.unsure and h and h.why then
        return (h.why.undercut and ns.AlertsOn("undercut")) or (h.why.newer and ns.AlertsOn("newer")) or false
    end
    if not st or st.unsure or not (st.cheap or st.tied) then return true end      -- not known: better told than not
    return (ns.AlertsOn("undercut") and (st.cheap or 0) > 0) or (ns.AlertsOn("newer") and (st.tied or 0) > 0) or false
end
local MAX_EXTRA = 600   -- never hold longer than the wait plus 10 minutes

local function QuietCheck(key, token)
    local h = ns.held[key]
    if not h or h.token ~= token or not AHOpen() then return end
    if HoldGone(key) or not StillMatters(ns.status[key], h) then ns.held[key] = nil return end
    local now, wait = GetTime(), ns.SpamWait()
    local busy = ns.db.pauseBuying and ns.IsBusy()
    if (busy and now - h.last >= wait + 30) or now - h.first >= wait + MAX_EXTRA then
        -- can't look again (Buy/Sell screen, or the searches never come back): say so rather than wait for ever
        ns.held[key] = nil
        ns.SendAlerts({ ReleaseMsg(h, ns.status[key], "MeFirst couldn't check again" .. (busy and " while you're on a Buy or Sell screen" or "") .. ", so check before you repost.") })
        return
    end
    -- ask for a fresh look at just this item; if a scan is busy, try again shortly
    if not busy and ns.StartScan then ns.StartScan(false, { [key] = true }) end
    C_Timer.After(5, function() QuietCheck(key, token) end)
end

local function Hold(a)
    local now = GetTime()
    local h = ns.held[a.key]
    if not h then
        h = { first = now, rises = 0, token = 0, why = {} }
        ns.held[a.key] = h
    end
    if a.why then h.why[a.why] = true end
    h.last, h.rises, h.token = now, h.rises + 1, h.token + 1
    h.wall = time and time() or nil
    h.link, h.word, h.ahead, h.front, h.mine = a.link, a.word, a.ahead, a.front, a.mine
    local token = h.token
    C_Timer.After(ns.SpamWait(), function() QuietCheck(a.key, token) end)
end

-- called after every check of an item (from Analyse). Returns the release alert, if it's time.
local WAIT_NOTE = "  (spam protection: waiting for them to stop)"
function ns.SpamCheck(key, alert, st)
    local h = ns.held[key]
    if alert then
        -- this alert will be held (see Dispatch): say so on the line
        if st and ns.db.spamGuard and AHOpen() then st.text = (st.text or "") .. C.grey .. WAIT_NOTE .. C.r end
        return nil
    end
    if not h then return nil end
    if not st or (st.ahead or 0) == 0 or not StillMatters(st, h) then
        ns.held[key] = nil            -- first again (it sold, or you reposted), or not a reason to alert: nothing to say
        return nil
    end
    local wait = ns.SpamWait()
    local seen = st.at or GetTime()
    -- somebody is still posting ahead of you, for the reason you don't alert on: that
    -- isn't an alert, but it isn't quiet either
    if st.rise then h.last = math.max(h.last, seen) end
    if seen - h.last >= wait - 0.5 then
        ns.held[key] = nil
        return ReleaseMsg(h, st, "Nobody has posted it ahead of you for " .. ns.WaitText(wait) .. ", so it should be safe to repost.")
    end
    st.text = (st.text or "") .. C.grey .. WAIT_NOTE .. C.r
    return nil
end

-- the auction house closed: what's held goes out now, so nothing is lost
function ns.ReleaseHeld()
    local out = {}
    for key, h in pairs(ns.held) do
        local st = ns.status and ns.status[key]
        if not HoldGone(key) and StillMatters(st, h) and ((st and st.ahead) or h.ahead or 0) > 0 then
            out[#out + 1] = ReleaseMsg(h, st, "The auction house closed before MeFirst could see whether they stopped, so check before you repost.")
        end
    end
    wipe(ns.held)
    ns.SendAlerts(out)
end

function ns.Dispatch(alerts, isTest)
    -- every road an alert takes comes by here: leave out what was muted since it was found
    local heard = {}
    for _, a in ipairs(alerts) do if not (a.key and ns.IsMuted(a.key)) then heard[#heard + 1] = a end end
    alerts = heard
    if #alerts == 0 then return end
    if isTest or not ns.db.spamGuard or not AHOpen() then return ns.SendAlerts(alerts) end
    local now = {}
    for _, a in ipairs(alerts) do
        if a.key then Hold(a) else now[#now + 1] = a end
    end
    ns.SendAlerts(now)
end

function ns.TestAlert()
    ns.Dispatch({ { msg = "[MeFirst] Test alert: this is what a warning looks like.", link = "a test item" } }, true)
end

---------------------------------------------------------------------------
-- Scanning state
---------------------------------------------------------------------------

ns.owned     = {}  -- key -> { itemKey, link, prices = { [auctionID] = buyout }, newestCreated }
ns.status    = {}  -- key -> { text, ahead }
ns.track     = {}  -- key -> queue state for my listing (saved per character, see Judge)
ns.kind      = {}  -- key -> "commodity" / "item", learned from the first answer
ns.createdAt = {}  -- auctionID -> time() it was posted this session
ns.needCheck = {}  -- key -> true when a new post of mine hasn't been checked yet
ns.tries     = {}  -- key -> unanswered searches in a row
ns.waiting   = {}  -- key -> { itemKey, link, kind, at } listings cancelled to repost (saved per character)
ns.handled   = {}  -- key -> time() a check of new posts was done or given up
ns.createdAtG = {} -- auctionID -> GetTime() it was posted this session
ns.myPosts   = {}  -- key -> { price, qty } of the last post made from the Repost panel
ns.resultsAtKey = {} -- KeyStr(itemKey) -> GetTime() of the last answer for that exact gear key
ns.resultsAt = {}  -- itemID -> GetTime() of the last search answer the client got for it
local postedAtG = nil  -- GetTime() of the last post
local ownedAtG = nil   -- GetTime() my own auction list was last read
ns.lastScan  = nil

local QUERY_GAP = 1.0      -- seconds between searches (Blizzard allows 100 a minute, shared with the player)
local LATE = 90            -- a listing first checked more than this many seconds after posting is "checked late"
local deferred = false     -- an automatic scan waited for the player to leave a buy/sell screen
local lastFinishAt = nil
local lastPostAt = nil
local lastQueryAt = -QUERY_GAP
local queue, found, only = {}, {}, nil
local scanning, wantScan, pending, ticker, token = false, false, nil, nil, 0

local function PriceSort() return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } end
-- the sorts Blizzard's own UI uses for gear searches
local function BuyoutSort()
    local S = Enum.AuctionHouseSortOrder
    if not (S.Buyout and S.Bid) then return PriceSort() end
    return { { sortOrder = S.Buyout, reverseSort = false }, { sortOrder = S.Bid, reverseSort = false } }
end
local function NameSort()  return { { sortOrder = Enum.AuctionHouseSortOrder.Name,  reverseSort = false } } end

-- Sharing the auction house with other addons (Auctionator, TSM, aux...) and
-- Blizzard's own windows: every search that MeFirst didn't send is noted, and
-- MeFirst waits a few seconds after the last one before searching itself, so
-- it never cuts into their scans or eats into the shared search limit.
local FOREIGN_GAP = 5
local selfQuery = false
local lastForeignAt = nil
local function NoteForeign() if not selfQuery then lastForeignAt = GetTime() end end
if C_AuctionHouse and hooksecurefunc then
    for _, fn in ipairs({ "SendSearchQuery", "SendSellSearchQuery", "SendBrowseQuery", "RequestMoreBrowseResults",
        "RequestMoreCommoditySearchResults", "RequestMoreItemSearchResults", "ReplicateItems", "SearchForFavorites",
        "SearchForItemKeys" }) do
        if C_AuctionHouse[fn] then hooksecurefunc(C_AuctionHouse, fn, NoteForeign) end
    end
end
function ns.ForeignBusy() return lastForeignAt ~= nil and GetTime() - lastForeignAt < FOREIGN_GAP end
local function MySearch(itemKey, sorts)
    selfQuery = true
    local ok, err = pcall(C_AuctionHouse.SendSearchQuery, itemKey, sorts, true)
    selfQuery = false
    if not ok then error(err, 0) end
end

function ns.IsScanning() return scanning end
function ns.QueueLeft() return #queue end

local function Refresh() if ns.UpdateMain then ns.UpdateMain() end end

-- Is the player on a Blizzard buy or sell screen right now? Blizzard's own
-- lists on those screens refresh on every search result, so automatic scans
-- wait until the player moves on.
function ns.IsBusy()
    local M = AuctionHouseFrameDisplayMode
    if not (AuctionHouseFrame and AuctionHouseFrame.GetDisplayMode and M) then return false end
    local ok, mode = pcall(AuctionHouseFrame.GetDisplayMode, AuctionHouseFrame)
    if not ok or mode == nil then return false end
    return mode == M.CommoditiesBuy or mode == M.ItemBuy or mode == M.CommoditiesSell or mode == M.ItemSell
end
ns.IsBuying = ns.IsBusy

local function Bare(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end

-- My own characters: every character that logs in with MeFirst (account-wide
-- saved variables) plus the ones typed in for another WoW account. Kept and
-- compared by the name alone: Forever's realm label differs between clients.
function ns.IsMyChar(name)
    if not ns.db or not ns.CleanName(name):find("%S") then return false end
    for k, n in pairs(ns.db.chars or {}) do
        if n == true then n = k end   -- written by an older version (not migrated yet)
        if type(n) == "string" and ns.SellerIs(n, name) then return true end
    end
    for _, n in ipairs(ns.db.alts or {}) do if ns.SellerIs(n, name) then return true end end
    return false
end
-- is this seller me? (the client also writes the literal "player")
function ns.IsMe(name)
    return name == "player" or ns.SellerIs(ns.MyName(), name)
end
ns.Bare = Bare

-- characters on another WoW account, typed in by the player
function ns.AddAlt(name)
    local n = ns.CleanName(name)
    if n == "" then return nil end
    for i, x in ipairs(ns.db.alts) do
        if ns.NameKey(x) == ns.NameKey(n) then return x end
        -- a first name typed earlier, now with the surname: keep the full one
        if not x:find(" ", 1, true) and n:find(" ", 1, true) and ns.NameKey(n:match("^(%S+)")) == ns.NameKey(x) then ns.db.alts[i] = n return n end
    end
    table.insert(ns.db.alts, n)
    return n
end
function ns.RemoveAlt(name)
    local k = ns.NameKey(name)
    if not k then return false end
    for i, x in ipairs(ns.db.alts) do
        if ns.NameKey(x) == k then table.remove(ns.db.alts, i) return true end
    end
    return false
end
-- my characters: those on this account (sorted), and the ones typed in
function ns.CharLists()
    local list, seen = {}, {}
    for _, n in pairs(ns.db.chars or {}) do
        if type(n) == "string" and not seen[ns.NameKey(n) or ""] then seen[ns.NameKey(n) or ""] = true list[#list + 1] = n end
    end
    table.sort(list)
    local typed = {}
    for _, n in ipairs(ns.db.alts or {}) do typed[#typed + 1] = n end
    return list, typed
end
function ns.AltsText()
    local list, typed = ns.CharLists()
    local out = (#list > 0) and table.concat(list, ", ") or "none yet"
    if #typed > 0 then out = out .. "; other account: " .. table.concat(typed, ", ") end
    return out
end

-- Saved names from 1.3.0 and earlier were "Name-Realm" or a squashed
-- "SaphiraOakhallow": move them to the name alone.
function ns.MigrateNames()
    local db = ns.db
    local alts, seen = {}, {}
    for _, x in ipairs(db.alts or {}) do
        local n = ns.CleanName(x)
        if n ~= "" and not seen[ns.NameKey(n)] then seen[ns.NameKey(n)] = true alts[#alts + 1] = n end
    end
    db.alts = alts
    local chars = {}
    for k, v in pairs(type(db.chars) == "table" and db.chars or {}) do
        if v == true then       -- old: ["Name-Realm"] = true
            local n = ns.CleanName(k)
            if n ~= "" then chars["old:" .. ns.NameKey(n)] = n end
        elseif type(v) == "string" then chars[k] = v end
    end
    db.chars = chars
    if type(db.whisperTarget) == "string" and db.whisperTarget ~= "" then db.whisperTarget = ns.CleanName(db.whisperTarget) end
end

-- "1 unit", "5 units"
function ns.Count(n, word)
    return n .. " " .. word .. ((n == 1) and "" or "s")
end

-- The search rows for an item, cheapest first. On WoW Forever a row groups
-- every listing at one price, so a row can hold my units and other sellers'.
-- Each row: price, qty (units for commodities, listings for gear), others
-- (how much of the row is not mine), own (row holds some of mine), names (the
-- other sellers in the row) and namesComplete (the client listed them all).
-- onlyKey: drop rows for other variants of the item (Blizzard's gear Sell list
-- searches every level and suffix of an item ID at once)
function ns.CollectRows(kind, itemKey, onlyKey)
    local rows = {}
    local want = onlyKey and KeyStr(onlyKey)
    -- names = other sellers who aren't my characters; alts = my other characters
    local function sellers(r)
        local names, alts, n = {}, {}, 0
        for _, who in ipairs(r.owners or {}) do
            -- the client lists the player as the literal "player" (AuctionHouseUtil.lua:282)
            if type(who) == "string" and who ~= "" and not ns.IsMe(who) then
                local key = ns.NameKey(who) or who
                if ns.IsMyChar(who) then alts[#alts + 1] = key else names[#names + 1] = key end
            end
            n = n + 1
        end
        return names, alts, (r.totalNumberOfOwners == nil) or (n >= r.totalNumberOfOwners)
    end
    -- a row whose other sellers are all my characters is not competition
    local function altOnly(r, names, alts, complete, own)
        if complete and #names == 0 and #alts > 0 then return true end
        -- the client marks rows holding my account's items; one seller who isn't me = my alt
        if r.containsAccountItem and not own and (r.totalNumberOfOwners or 0) == 1 then return true end
        return false
    end
    if kind == "commodity" then
        local id = itemKey.itemID
        local n = C_AuctionHouse.GetNumCommoditySearchResults(id) or 0
        for i = 1, n do
            local r = C_AuctionHouse.GetCommoditySearchResultInfo(id, i)
            if r and r.unitPrice and (r.quantity or 0) > 0 then
                local qty = r.quantity
                local mineQty = r.containsOwnerItem and (r.numOwnerItems or qty) or 0
                local names, alts, complete = sellers(r)
                local mineOnly = altOnly(r, names, alts, complete, mineQty > 0)
                rows[#rows + 1] = { price = r.unitPrice, qty = qty, own = mineQty > 0, altOnly = mineOnly,
                    others = mineOnly and 0 or math.max(0, qty - mineQty), names = names, alts = alts, namesComplete = complete, idx = i }
            end
        end
    else
        local n = C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0
        for i = 1, n do
            local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
            -- buyoutAmount is the price of one purchase; Blizzard's own UI never divides it
            local variantOk = not (want and r and r.itemKey and KeyStr(r.itemKey) ~= want)
            if r and variantOk and r.buyoutAmount and r.buyoutAmount > 0 then
                local qty = (r.quantity and r.quantity > 0) and r.quantity or 1
                local names, alts, complete = sellers(r)
                local own = r.containsOwnerItem and true or false
                local mineOnly = altOnly(r, names, alts, complete, own)
                local others = qty
                if own then
                    -- gear rows don't say how many are mine; count the other sellers instead
                    others = math.max(0, (r.totalNumberOfOwners or 1) - 1 - (complete and #alts or 0))
                end
                if mineOnly then others = 0 end
                rows[#rows + 1] = { price = r.buyoutAmount, qty = qty, own = own, altOnly = mineOnly,
                    others = others, names = names, alts = alts, namesComplete = complete, idx = i }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.price ~= b.price then return a.price < b.price end
        return a.idx < b.idx
    end)
    return rows
end

-- Pure decision step, kept separate so it can be tested.
-- prev = what was kept for this item last time, or nil. opts:
--   mode      "any", "undercut" or "newer"
--   countTies false for gear (buyers pick gear by price, so a newer listing at
--             my price is shown as tied and never alerts)
--   unitWord  "unit" or "listing"
--   myAtOwned for gear: how many of my listings are at my price (from my own auction list)
--   late      this listing of mine was posted a while before this check
--   postedAtMine  a new auction of mine (not seen at the last check) is at my price
-- Returns: status, alert (or nil), state to keep.
--
-- Cheaper units always sell before mine. At my own price the newest post sells
-- first. When MeFirst sees a new front listing of mine (I posted at my price,
-- or my lowest price changed), the other sellers' units at that price are
-- behind me: that is the base. Anything above the base came later and is
-- ahead of me. The base only shrinks (sellers behind me cancel or run out).
-- The names of the sellers behind me are kept too, so a newcomer is still
-- seen when someone behind me cancels at the same moment.
function ns.Judge(rows, link, prev, opts)
    opts = opts or {}
    local mode, word = opts.mode or "any", opts.unitWord or "unit"
    local countTies = opts.countTies ~= false
    if #rows == 0 then
        return { text = C.grey .. "no listings returned" .. C.r, ahead = 0 }, nil, prev
    end
    local p = prev or {}

    local mine
    for _, r in ipairs(rows) do
        if r.own and (not mine or r.price < mine) then mine = r.price end
    end

    local cheaper, tie, front, myAt, tieNames, tieAlts, namesOk = 0, 0, nil, 0, {}, {}, true
    for _, r in ipairs(rows) do
        if mine and r.price == mine and r.own then myAt = myAt + (r.qty - r.others) end
        local othersHere = r.others
        if opts.myAtOwned and r.own and r.price == mine and not r.altOnly then
            -- gear: the row counts listings, and my own auction list says how many are mine
            othersHere = math.max(0, r.qty - opts.myAtOwned)
        end
        if othersHere > 0 then
            if not mine or r.price < mine then
                cheaper = cheaper + othersHere
                front = front or r.price
            elseif r.price == mine then
                tie = tie + othersHere
                for _, n in ipairs(r.names or {}) do tieNames[n] = true end
                for _, n in ipairs(r.alts or {}) do tieAlts[n] = true end
                if not r.namesComplete then namesOk = false end
            end
        end
    end
    if opts.myAtOwned then myAt = opts.myAtOwned end

    -- my listing isn't among the rows the client returned: everything returned is cheaper
    if not mine then
        local state = {}
        for k, v in pairs(p) do state[k] = v end
        state.missing = true
        if mode == "newer" then state.missAlerted = math.max(p.missAlerted or 0, cheaper) end   -- seen, not told
        local already = p.missAlerted or 0
        state.missPeak = math.max(p.missPeak or 0, cheaper)     -- the most seen, told or not
        local lowest
        for _, r in ipairs(rows) do if r.others > 0 then lowest = r.price break end end
        local st = { text = C.red .. "over " .. ns.Count(cheaper, word) .. " ahead" .. C.r .. C.grey .. "  your listing is past the first results" .. C.r,
            ahead = cheaper, front = lowest, cheap = cheaper, unsure = true, rise = cheaper > (p.missPeak or 0) }
        if mode ~= "newer" and not p.missing and cheaper > already then
            state.missAlerted = cheaper
            local msg = string.format("[MeFirst] %s: you've been undercut. Over %s are cheaper than yours.", link or "item", ns.Count(cheaper, word))
            return st, { msg = msg, link = link, why = "undercut" }, state
        end
        return st, nil, state
    end

    local fresh = p.mine == nil or mine ~= p.mine or myAt > (p.myAt or 0) or opts.postedAtMine == true
    local base, names, late, altsSeen
    local namesKnown
    if fresh then
        base, names, late, namesKnown, altsSeen = tie, tieNames, opts.late and true or false, namesOk, tieAlts
    else
        base, names, late, namesKnown, altsSeen = math.min(p.base or tie, tie), p.names or {}, p.late, p.namesKnown, p.alts or {}
    end
    -- names only help when the client listed every seller both times
    local namesUsable = not fresh and namesOk and namesKnown
    if namesUsable and tie > base then
        -- More units at my price, and the only new name is one of my own
        -- characters: those units are my alt's, not ahead of me. The client
        -- doesn't split units by seller, so if a seller already behind me adds
        -- more in the same moment, that goes unseen (a documented limit).
        local strangerNew, altNew = false, false
        for n in pairs(tieNames) do if not names[n] then strangerNew = true end end
        for n in pairs(tieAlts) do if not altsSeen[n] then altNew = true end end
        if altNew and not strangerNew then base = tie end
    end
    local newer, approx = tie - base, false
    if namesUsable then
        for n in pairs(tieNames) do
            if not names[n] and newer <= 0 then newer, approx = 1, true end
        end
    end
    local altsNow = {}
    for n in pairs(altsSeen) do altsNow[n] = true end
    for n in pairs(tieAlts) do altsNow[n] = true end

    local ac, an, af = 0, 0, nil
    if not fresh then ac, an, af = p.ac or 0, p.an or 0, p.af end
    local why
    local undercut = cheaper > 0 and (af == nil or front < af or cheaper > ac)
    local after = countTies and newer > an
    if undercut and mode ~= "newer" then why = "undercut you" end
    if not why and after and mode ~= "undercut" then why = "posted after you" end

    local tieAhead = countTies and newer or 0
    local ahead = cheaper + tieAhead
    local state = {
        mine = mine, myAt = myAt, base = base, names = names, alts = altsNow, namesKnown = namesKnown, late = late, missing = false, fresh = fresh,
        missAlerted = (not fresh) and p.missAlerted or nil,
        missPeak = (not fresh) and p.missPeak or nil,
        ac = (why or mode == "newer" or cheaper == 0) and cheaper or math.min(ac, cheaper),
        af = (cheaper > 0) and front or nil,
        an = (why or mode == "undercut" or not countTies) and newer or math.min(an, newer),
    }

    local notes = ""
    if not countTies and newer > 0 then
        notes = notes .. C.grey .. "  (" .. ns.Count(newer, opts.myAtOwned and "newer listing" or "newer seller") .. " at your price)" .. C.r
    end
    if late then notes = notes .. C.grey .. "  (first checked late, may be off)" .. C.r end
    local st
    if ahead == 0 then
        st = { text = C.green .. "FIRST in line" .. C.r .. " @ " .. Money(mine) .. notes, ahead = 0, mine = mine,
            short = "First in line at " .. Money(mine) .. (late and ", may be off" or "") }
    else
        local amount = approx and ("some " .. word .. "s") or ns.Count(ahead, word)
        local short = amount .. " ahead, front " .. Money(front or mine)
        st = { text = C.red .. amount .. " ahead" .. C.r .. "  front " .. Money(front or mine)
            .. " / you " .. Money(mine) .. notes, ahead = ahead, front = front or mine, mine = mine, short = short }
    end
    st.cheap, st.tied, st.rise = cheaper, tieAhead, undercut or after
    if why then
        local msg = string.format("[MeFirst] %s: someone %s. %s%s ahead of you. Front: %s | Yours: %s",
            link or "item", why, "", approx and ("Some " .. word .. "s") or ns.Count(ahead, word), Money(front or mine), Money(mine))
        return st, { msg = msg, link = link, why = (undercut and mode ~= "newer") and "undercut" or "newer" }, state
    end
    return st, nil, state
end

local function Finish()
    local full = only == nil
    scanning, pending, only = false, nil, nil
    if full then lastFinishAt = GetTime() end
    ns.lastScan = time and time() or nil
    local alerts = found
    found = {}
    ns.Dispatch(alerts)
    Refresh()
    -- something posted during the scan still needs its first check
    if ns.PostDuringScan() then ns.RefreshAndCheck()
    elseif next(ns.needCheck) then C_Timer.After(1, function() ns.CheckNewPosts() end) end
end

local RunNext

-- Reads the rows the client holds for an item and judges them. Returns the alert, if any.
-- passive = rows from somebody else's search: only used when they hold my listing.
-- Returns alert, judged.
local function Analyse(key, itemKey, kind, passive)
    local o = ns.owned[key]
    if not o then return end
    local rows = ns.CollectRows(kind, itemKey, (kind ~= "commodity") and o.itemKey or nil)
    if passive then
        local any = false
        for _, r in ipairs(rows) do if r.own then any = true break end end
        if not any then return nil, false end
    end
    local commodity = kind == "commodity"
    if o.waiting then
        -- a listing I cancelled to repost: only the current front price matters
        local front
        for _, r in ipairs(rows) do if r.others > 0 then front = r.price break end end
        ns.status[key] = { text = C.gold .. "cancelled to repost" .. C.r .. C.grey .. "  waiting for it to come back by mail" .. C.r,
            ahead = 0, waiting = true, front = front, at = GetTime() }
        ns.needCheck[key] = nil
        ns.held[key] = nil      -- I answered it by cancelling: nothing more to say
        return nil, true
    end
    local myAtOwned
    if not commodity then
        local mine
        for _, r in ipairs(rows) do if r.own and (not mine or r.price < mine) then mine = r.price end end
        if mine then
            local n = 0
            for _, price in pairs(o.prices or {}) do if price == mine then n = n + 1 end end
            if n > 0 then myAtOwned = n end
        end
    end
    -- did I post at my price since the last check? (a cancel and repost of the
    -- same amount leaves my unit count unchanged, so look at the auction IDs).
    -- Whether OwnedAuctionInfo.buyoutAmount is per unit or per stack for
    -- commodities is learned once from my own listings and then saved.
    local prev = ns.track[key]
    local mineNow
    local ownPrices = {}
    for _, r in ipairs(rows) do
        if r.own then
            ownPrices[r.price] = true
            if not mineNow or r.price < mineNow then mineNow = r.price end
        end
    end
    if commodity and not ns.db.priceMode and prev and prev.ids then
        for id, price in pairs(o.prices or {}) do
            local q = (o.qty and o.qty[id]) or 1
            -- learn only from listings an earlier check already saw, so an answer
            -- that was on its way during a post can't teach the wrong way
            if price and q > 1 and prev.ids[id] then
                if ownPrices[price] and not ownPrices[price / q] then ns.db.priceMode = "unit" break end
                if ownPrices[price / q] and not ownPrices[price] then ns.db.priceMode = "stack" break end
            end
        end
    end
    -- only a cancel and repost needs this: a plain extra post raises my units at
    -- my price (myAt), and a new ID that a Sell-list read already counted must
    -- not reset the line a second time
    local removed = false
    if prev and prev.ids then
        for id in pairs(prev.ids) do if not (o.prices or {})[id] then removed = true break end end
    end
    -- a cancel seen before the repost shows up in my auction list is remembered
    -- until the repost arrives (or the line starts over another way)
    local waiting = removed or (prev and prev.removedWait) or false
    local postedAtMine = false
    if waiting and prev and prev.ids and mineNow then
        for id, price in pairs(o.prices or {}) do
            if not prev.ids[id] and price then
                local q = (o.qty and o.qty[id]) or 1
                local mode = "unit"
                if commodity then mode = ns.db.priceMode end   -- nil = not learned yet
                if q == 1 or mode == "unit" then
                    if price == mineNow then postedAtMine = true end
                elseif mode == "stack" then
                    if price == mineNow * q then postedAtMine = true end
                end
                -- MeFirst's own Repost panel knows exactly what it posted
                local mp = ns.myPosts[key]
                if mp and mp.price == mineNow and mp.qty == q then postedAtMine = true end
            end
        end
    end
    if postedAtMine then ns.myPosts[key] = nil end
    local ids = {}
    for id in pairs(o.prices or {}) do ids[id] = true end
    local now = time()
    local recent = (o.newestCreated and now - o.newestCreated <= LATE) or (lastPostAt and now - lastPostAt <= LATE)
    local st, alert, state = ns.Judge(rows, o.link, prev, {
        mode = ns.db.alertMode, countTies = commodity, unitWord = commodity and "unit" or "listing",
        myAtOwned = myAtOwned, late = not recent, postedAtMine = postedAtMine,
    })
    if state then state.removedWait = waiting and not state.fresh or nil end
    -- My auction list from before the last post can't say which listings these
    -- rows hold: keep the old IDs and leave the post unchecked, so the next
    -- read of my auction list checks it again with the full picture.
    local ownedStale = postedAtG and (not ownedAtG or ownedAtG < postedAtG)
    if ownedStale then
        if state and prev then state.ids = prev.ids state.checkedAfter = prev.checkedAfter end
    else
        -- an answered check counts even with no rows (e.g. bid-only gear), so it can't loop
        ns.needCheck[key] = nil
        ns.handled[key] = now
        ns.tries[key] = nil
        if #rows > 0 and state then
            state.checkedAfter = now
            state.ids = ids
        end
    end
    -- how old the price is: when the game answered, not when MeFirst read it
    if st then
        st.at = (kind ~= "commodity" and ns.resultsAtKey[KeyStr(itemKey)]) or ns.resultsAt[o.itemKey.itemID] or GetTime()
    end
    if alert and st then
        alert.key, alert.ahead, alert.front, alert.mine = key, st.ahead, st.front, st.mine
        alert.word = (kind == "commodity") and "unit" or "listing"
    end
    if ns.IsMuted(key) then
        -- what's ahead is remembered as seen, so unmuting doesn't bring up old news
        alert = nil
        ns.held[key] = nil
    else
        local release = ns.SpamCheck(key, alert, st)
        if release then alert = release end
    end
    ns.status[key] = st
    ns.track[key] = state
    return alert, true
end

RunNext = function()
    if not AHOpen() then
        -- alerts already worked out still go out (their state is already saved)
        local alerts = found
        wipe(queue); found = {}
        scanning, pending, only = false, nil, nil
        ns.Dispatch(alerts)
        return Refresh()
    end
    local key = queue[1]
    if not key then return Finish() end

    local wait = QUERY_GAP - (GetTime() - lastQueryAt)
    if lastForeignAt then wait = math.max(wait, FOREIGN_GAP - (GetTime() - lastForeignAt)) end
    if wait > 0 or (C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady()) then
        C_Timer.After(math.max(wait, 0.5), function() if scanning and not pending then RunNext() end end)
        return
    end

    table.remove(queue, 1)
    local o = ns.owned[key]
    if not o then return RunNext() end

    token = token + 1
    local myToken = token
    pending = { key = key, itemKey = o.itemKey, token = myToken }
    lastQueryAt = GetTime()
    MySearch(o.itemKey, (ns.kind[key] == "item") and BuyoutSort() or PriceSort())
    Refresh()

    C_Timer.After(6, function()
        if pending and pending.token == myToken then
            -- keep what was last known: no answer doesn't mean I'm first again
            local was = ns.status[key] or {}
            -- ...unless I've posted since: then it's about my old place in line, and
            -- offering the same repost again could cost a second deposit
            local mineNow = ns.owned[key]
            if mineNow and (mineNow.newestCreatedG or 0) > (was.at or 0) then was = {} end
            ns.status[key] = { text = C.grey .. "no answer, will retry" .. C.r,
                ahead = was.ahead or 0, front = was.front, mine = was.mine, at = was.at, cheap = was.cheap, tied = was.tied, unsure = was.unsure, short = "No answer, will retry" }
            -- a new post that never gets an answer stops asking after two tries
            ns.tries[key] = (ns.tries[key] or 0) + 1
            if ns.tries[key] >= 2 then ns.needCheck[key] = nil ns.tries[key] = nil ns.handled[key] = time() end
            pending = nil
            RunNext()
        end
    end)
end

local function OnResults(kind, itemID, itemKey)
    if type(itemID) ~= "number" then return end   -- hidden or missing: nothing to file it under
    ns.resultsAt[itemID] = GetTime()
    -- gear: Blizzard's Sell list answers under a different key (level cleared),
    -- so each key keeps its own answer time
    if itemKey then ns.resultsAtKey[KeyStr(itemKey)] = GetTime() end
    if pending and pending.itemKey.itemID == itemID and (not itemKey or KeyStr(itemKey) == KeyStr(pending.itemKey)) then
        ns.kind[pending.key] = kind
        local p = pending
        pending = nil
        local alert = Analyse(p.key, p.itemKey, kind)
        if alert then found[#found + 1] = alert end
        return RunNext()
    end
    -- Somebody else's search (usually Blizzard's own Sell or Buy list) for an
    -- item I'm selling: the rows are the same, so read them too. This is how a
    -- post made on the Sell screen gets checked straight away.
    local key, rowsKey
    if itemKey then
        rowsKey = itemKey
        key = KeyStr(itemKey)
        if not ns.owned[key] then
            -- Blizzard's gear Sell list searches with the level and suffix cleared
            key = nil
            for k, o in pairs(ns.owned) do if o.itemKey.itemID == itemID and ns.kind[k] ~= "commodity" then key = k break end end
        end
    else
        for k, o in pairs(ns.owned) do if o.itemKey.itemID == itemID then key = k break end end
        rowsKey = key and ns.owned[key].itemKey
    end
    if not key or (pending and pending.key == key) then return end
    local alert, judged = Analyse(key, rowsKey, kind, true)
    if not judged then return end
    ns.kind[key] = kind
    if alert then
        if scanning then found[#found + 1] = alert else ns.Dispatch({ alert }) end
    end
    Refresh()
end

-- The item's name for my lines and alerts. Forever's owned-auction list
-- leaves itemLink out (Blizzard does that for commodities), so look it up:
-- the item's own link if the game has it cached, else the auction house's
-- name for the item key; if neither is loaded yet, ask the game to load it
-- and show "item 1234" until it arrives (ITEM_*_RECEIVED fills it in).
local QUALITY_COLOR = { [0] = "ff9d9d9d", "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee", "ffff8000", "ffe6cc80", "ff00ccff" }
ns.loadAsked = {}   -- itemID -> GetTime() of our last load request
function ns.ItemLink(itemKey, given, noRequest)
    if not (issecretvalue and issecretvalue(given)) and type(given) == "string" and given ~= "" then return given, true end
    local id = itemKey and itemKey.itemID
    if not id then return nil, false end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local ok, name, link = pcall(getInfo, id)
        if ok and type(link) == "string" and link ~= "" then return link, true end
    end
    if C_AuctionHouse.GetItemKeyInfo then
        local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, itemKey)
        if ok and type(info) == "table" and type(info.itemName) == "string" and info.itemName ~= "" then
            local color = QUALITY_COLOR[info.quality or 1] or "ffffffff"
            return "|c" .. color .. "[" .. info.itemName .. "]|r", true
        end
    end
    if not noRequest and C_Item and C_Item.RequestLoadItemDataByID and GetTime() - (ns.loadAsked[id] or -1e9) >= 60 then
        ns.loadAsked[id] = GetTime()
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return C.grey .. "item " .. id .. C.r, false
end

-- the game has loaded an item: fill in names that were still missing
function ns.FillNames(itemID)
    local changed = false
    for k, o in pairs(ns.owned) do
        if not o.named and o.itemKey and (not itemID or o.itemKey.itemID == itemID) then
            local link, ok = ns.ItemLink(o.itemKey, nil, true)
            if ok then
                o.link, o.named, changed = link, true, true
                -- a cancelled-to-repost line keeps its name in the saved entry
                if ns.waiting[k] then ns.waiting[k].link = link end
            end
        end
    end
    if changed and ns.UpdateMain then ns.UpdateMain() end
end

-- a plain number from the game, or nil (never touches a secret value)
local function PlainNumber(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == "number" and v or nil
end

-- "1h 5m", "42m"
function ns.Span(sec)
    local m = math.floor((sec or 0) / 60)
    if m < 1 then return "under 1m" end
    if m < 60 then return m .. "m" end
    return math.floor(m / 60) .. "h" .. (m % 60 > 0 and (" " .. m % 60 .. "m") or "")
end

-- How long my auctions of an item still run: the text for the soonest one, whether
-- that's under an hour, how many are up, and the text for the last one.
-- The game gives exact seconds, or only a rough band ("2h to 12h").
local BANDS = { [0] = "under 30m", [1] = "30m to 2h", [2] = "2h to 12h", [3] = "over 12h" }
function ns.TimeLeft(o)
    if not o or o.waiting then return nil end
    local n, first, last, low, high = 0, nil, nil, nil, nil
    for id in pairs(o.prices or {}) do
        n = n + 1
        local e, b = o.ends and o.ends[id], o.band and o.band[id]
        if e then first, last = math.min(first or e, e), math.max(last or e, e)
        elseif b then low, high = math.min(low or b, b), math.max(high or b, b) end
    end
    local now = GetTime()
    -- some exact and some rough: put them all in the rough words, so they can be ordered
    if low and first then
        local function Band(e) local s = e - now return s < 1800 and 0 or s < 7200 and 1 or s < 43200 and 2 or 3 end
        low, high = math.min(low, Band(first)), math.max(high, Band(last))
    end
    if low then return BANDS[low], low == 0, n, BANDS[high] end
    if not first then return nil end
    return ns.Span(first - now), first - now < 3600, n, ns.Span(last - now)
end

local function RebuildOwned()
    ownedAtG = GetTime()
    local list = C_AuctionHouse.GetOwnedAuctions and C_AuctionHouse.GetOwnedAuctions() or {}
    local active = (Enum.AuctionStatus and Enum.AuctionStatus.Active) or 0
    local fresh = {}
    for _, a in ipairs(list) do
        if a.itemKey and a.status == active then
            local k = KeyStr(a.itemKey)
            local o = fresh[k]
            if not o then
                local old = ns.owned[k]
                local link, named = ns.ItemLink(a.itemKey, a.itemLink)
                if not named and old and old.named then link, named = old.link, true end
                o = { itemKey = a.itemKey, link = link, named = named, prices = {} }
                fresh[k] = o
            end
            local id = tonumber(a.auctionID) or 0
            o.prices[id] = a.buyoutAmount
            o.qty = o.qty or {}
            o.qty[id] = a.quantity or 1
            local secs, band = PlainNumber(a.timeLeftSeconds), PlainNumber(a.timeLeft)
            if secs then
                -- the list can be an older copy: an auction never gets longer, so the earliest end is right
                local was = ns.owned[k] and ns.owned[k].ends and ns.owned[k].ends[id]
                o.ends = o.ends or {}
                o.ends[id] = math.min(was or math.huge, GetTime() + secs)
            elseif band and BANDS[band] then
                o.band = o.band or {}
                o.band[id] = band
            end
            local madeG = ns.createdAtG[id]
            if madeG and (not o.newestCreatedG or madeG > o.newestCreatedG) then o.newestCreatedG = madeG end
            local made = ns.createdAt[id]
            if made and (not o.newestCreated or made > o.newestCreated) then o.newestCreated = made end
        end
    end
    -- listings I cancelled to repost: kept on the list until they're posted again
    for k, w in pairs(ns.waiting) do
        local reposted = false
        if fresh[k] then
            -- only a different auction of it means it's been posted again; the
            -- cancelled one can still be listed for a moment after the cancel
            for id in pairs(fresh[k].prices) do if id ~= w.cancelledID then reposted = true end end
        end
        if reposted or (w.at and time() - w.at > 7 * 86400) then
            ns.waiting[k] = nil
        elseif fresh[k] then
            -- the cancelled auction still shows: leave the line as it is for now
        else
            local link, named = ns.ItemLink(w.itemKey, w.link and not w.link:find("item %d+") and w.link or nil)
            if named then w.link = link end
            fresh[k] = { itemKey = w.itemKey, link = link, named = named, prices = {}, waiting = true }
            if w.kind then ns.kind[k] = ns.kind[k] or w.kind end
        end
    end
    local postedRecently = lastPostAt and time() - lastPostAt <= 120
    for k, o in pairs(fresh) do
        local t = ns.track[k]
        local done = ns.handled[k]
        -- time() counts whole seconds: a check in the same second as a post doesn't cover it
        local unchecked = o.newestCreated and not (t and t.checkedAfter and t.checkedAfter > o.newestCreated)
            and not (done and done > o.newestCreated)
        -- the post event's ID may not match (or was missed): any auction of mine
        -- that the last check didn't see, shortly after a post, needs a check too
        if not unchecked and postedRecently and not (done and done > lastPostAt) then
            if not t then unchecked = true
            elseif t.ids then
                for id in pairs(o.prices) do if not t.ids[id] then unchecked = true break end end
            end
        end
        if unchecked then ns.needCheck[k] = true end
    end
    for k in pairs(ns.status) do if not fresh[k] then ns.status[k] = nil end end
    -- an empty list may just mean it hasn't loaded: keep the saved queue state then
    if next(fresh) then
        for k in pairs(ns.track) do if not fresh[k] then ns.track[k] = nil end end
    end
    for k in pairs(ns.needCheck) do if not fresh[k] then ns.needCheck[k] = nil end end
    -- the game has answered for my auctions: an empty list from now on is real
    if wantScan or next(fresh) then ns.ownedAnswered = true end
    if next(fresh) or ns.ownedAnswered then
        for k in pairs(ns.held) do if not fresh[k] or fresh[k].waiting then ns.held[k] = nil end end
    end
    ns.owned = fresh
end

local function BeginQueue()
    wantScan = false
    wipe(queue); found = {}
    for k in pairs(ns.owned) do
        if not only or only[k] then queue[#queue + 1] = k end
    end
    table.sort(queue)
    if #queue == 0 then return Finish() end
    scanning = true
    RunNext()
end

-- manual = true when the player asked for it (button, slash command)
-- keys = only these items (a set), or nil for everything
local ownedToken = 0
function ns.StartScan(manual, keys)
    if not AHOpen() or scanning or wantScan then return end
    if not manual and ns.db.pauseBuying and ns.IsBusy() then
        -- a check of new posts waits in needCheck; a full scan waits in deferred
        if not keys then deferred = true end
        return
    end
    if not keys then deferred = false end
    wantScan, only = true, keys
    ownedToken = ownedToken + 1
    local mine = ownedToken
    C_AuctionHouse.QueryOwnedAuctions(NameSort())
    -- if the owned list never comes back, don't stay stuck
    C_Timer.After(6, function() if wantScan and ownedToken == mine then wantScan, only = false, nil Refresh() end end)
    Refresh()
end

-- Blizzard's Sell list searches right after a post, often before my own
-- auction list has the new listing. Once it does, judge new posts from the
-- rows the client already holds, if those rows show my listing.
function ns.ReadHeldRows()
    local alerts = {}
    for k in pairs(ns.needCheck) do
        local o = ns.owned[k]
        -- only rows from an answer that came after the post can show it
        -- only for new posts (a Repost price check needs a real search), and only
        -- with rows the game sent after this item's own post
        local at = o and ns.resultsAt[o.itemKey.itemID]
        local since = o and (o.newestCreatedG or postedAtG)
        if o and ns.needCheck[k] ~= "panel" and at and since and at >= since then
            local id = o.itemKey.itemID
            local kind = ns.kind[k] or (((C_AuctionHouse.GetNumCommoditySearchResults(id) or 0) > 0) and "commodity" or "item")
            local alert, judged
            if kind == "commodity" then
                alert, judged = Analyse(k, o.itemKey, kind, true)
            else
                -- gear: the exact key and Blizzard's Sell-list key hold separate answers;
                -- use the newer one, and only if it came after the post
                local sellKey = { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = o.itemKey.battlePetSpeciesID or 0 }
                local tExact = ns.resultsAtKey[KeyStr(o.itemKey)] or -1
                local tSell = ns.resultsAtKey[KeyStr(sellKey)] or -1
                local first, firstT, second, secondT = o.itemKey, tExact, sellKey, tSell
                if tSell > tExact then first, firstT, second, secondT = sellKey, tSell, o.itemKey, tExact end
                if firstT >= since then alert, judged = Analyse(k, first, kind, true) end
                if not judged and secondT >= since then alert, judged = Analyse(k, second, kind, true) end
            end
            if judged then
                ns.kind[k] = kind
                if alert then alerts[#alerts + 1] = alert end
            end
        end
    end
    if #alerts > 0 then
        if scanning then for _, a in ipairs(alerts) do found[#found + 1] = a end else ns.Dispatch(alerts) end
    end
    Refresh()
end

-- automatic: skipped while busy, and not straight after a long scan
local function AutoScan()
    if ns.ForeignBusy() then return end
    if lastFinishAt and GetTime() - lastFinishAt < math.min(ns.db.interval, 30) / 2 then return end
    ns.StartScan(false)
end

-- New posts that no search has shown yet get a search of their own (only
-- those items). On a buy/sell screen it waits, because Blizzard's Sell list
-- usually shows the new listing by itself and MeFirst reads that.
function ns.CheckNewPosts()
    if not next(ns.needCheck) or scanning or wantScan then return end
    local keys = {}
    for k in pairs(ns.needCheck) do keys[k] = true end
    ns.StartScan(false, keys)
end

-- Auctions that are already on my list but were never checked: search them without
-- asking for the list again (that answer can come short first, and round it goes)
function ns.CheckLate()
    if not next(ns.needCheck) or scanning or wantScan or not AHOpen() then return end
    if ns.db.pauseBuying and ns.IsBusy() then return end
    local keys = {}
    for k in pairs(ns.needCheck) do keys[k] = true end
    only = keys
    BeginQueue()
end

-- After a post: refresh my own auction list (not a search, so it doesn't
-- touch Blizzard's lists), then check whatever is still unchecked.
local postToken, postDuringScan = 0, false
local function RefreshAndCheck()
    postToken = postToken + 1
    local mine = postToken
    C_Timer.After(1, function()
        if mine ~= postToken or not AHOpen() then return end
        if scanning or wantScan then postDuringScan = true return end
        C_AuctionHouse.QueryOwnedAuctions(NameSort())
        C_Timer.After(3, function() if mine == postToken then ns.CheckNewPosts() end end)
    end)
end
local function AfterPost(auctionID)
    lastPostAt = time()
    postedAtG = GetTime()
    if auctionID then ns.createdAt[auctionID] = lastPostAt ns.createdAtG[auctionID] = GetTime() end
    RefreshAndCheck()
end
ns.RefreshAndCheck = RefreshAndCheck
function ns.PostDuringScan() local v = postDuringScan postDuringScan = false return v end

-- when the player leaves a buy/sell screen, run the scan that waited
local hooked = false
local function HookDisplayMode()
    if hooked or not (AuctionHouseFrame and AuctionHouseFrame.SetDisplayMode and hooksecurefunc) then return end
    hooked = true
    hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function()
        if (deferred or next(ns.needCheck)) and not ns.IsBusy() then
            C_Timer.After(0.5, function() if deferred then ns.StartScan(false) else ns.CheckNewPosts() end end)
        end
    end)
end

function ns.RestartTicker()
    if ticker then ticker:Cancel() ticker = nil end
    if ns.db.auto and AHOpen() then
        ticker = C_Timer.NewTicker(ns.db.interval, AutoScan)
    end
end

function ns.SetInterval(n)
    n = math.floor(tonumber(n) or ns.DEFAULTS.interval)
    ns.db.interval = math.max(MIN_INTERVAL, math.min(MAX_INTERVAL, n))
    ns.RestartTicker()
    return ns.db.interval
end
ns.MIN_INTERVAL, ns.MAX_INTERVAL = MIN_INTERVAL, MAX_INTERVAL

function ns.ResetSettings()
    for k, v in pairs(ns.DEFAULTS) do
        if k ~= "guideSeen" and k ~= "setupDone" and k ~= "collapsed" then ns.db[k] = v end
    end
    ns.db.tabSpot = nil      -- the tab goes back to the right edge
    ns.RestartTicker()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local core = CreateFrame("Frame", "MeFirstCore")
ns.core = core
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
    "OWNED_AUCTIONS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_CANCELED", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "ITEM_KEY_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT",
    "CHAT_MSG_SYSTEM", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
    pcall(core.RegisterEvent, core, e)   -- an event this client lacks must not stop the others
end

-- WoW 12 can hand addons "secret" values (a whisper's sender, for example)
-- that can't be compared or read. Drop them before any handler sees them,
-- so no handler can trip over one: a nil just means "not known".
local function NoSecrets(...)
    local n = select("#", ...)
    if not issecretvalue or n == 0 then return ... end
    local t = { ... }
    for i = 1, n do if issecretvalue(t[i]) then t[i] = nil end end
    return unpack(t, 1, n)
end
ns.NoSecrets = NoSecrets

local OnEvent
core:SetScript("OnEvent", function(self, event, ...) return OnEvent(self, event, NoSecrets(...)) end)
OnEvent = function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        MeFirstDB = type(MeFirstDB) == "table" and MeFirstDB or {}
        ns.db = MeFirstDB
        ns.db.alts = type(ns.db.alts) == "table" and ns.db.alts or {}
        for k, v in pairs(ns.DEFAULTS) do
            if ns.db[k] == nil then ns.db[k] = v end
        end
        ns.db.interval = math.max(MIN_INTERVAL, math.min(MAX_INTERVAL, tonumber(ns.db.interval) or 60))
        ns.db.version = ns.VERSION

    elseif event == "PLAYER_LOGIN" then
        -- queue baselines are kept per character so a /reload doesn't forget them.
        -- Keyed by the character's GUID: Forever's realm label can change, and the
        -- surname isn't always known at login.
        ns.MigrateNames()
        local guid = UnitGUID and UnitGUID("player")
        local oldWho = (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "?")
        local who = (type(guid) == "string" and guid ~= "") and guid or oldWho
        ns.db.track = type(ns.db.track) == "table" and ns.db.track or {}
        ns.db.waiting = type(ns.db.waiting) == "table" and ns.db.waiting or {}
        if who ~= oldWho then
            if ns.db.track[who] == nil and type(ns.db.track[oldWho]) == "table" then ns.db.track[who] = ns.db.track[oldWho] end
            if ns.db.waiting[who] == nil and type(ns.db.waiting[oldWho]) == "table" then ns.db.waiting[who] = ns.db.waiting[oldWho] end
            ns.db.track[oldWho], ns.db.waiting[oldWho] = nil, nil
        end
        ns.db.track[who] = type(ns.db.track[who]) == "table" and ns.db.track[who] or {}
        ns.track = ns.db.track[who]
        ns.db.waiting[who] = type(ns.db.waiting[who]) == "table" and ns.db.waiting[who] or {}
        ns.waiting = ns.db.waiting[who]
        -- held alerts (spam protection) survive a /reload or disconnect: the item is
        -- already marked as reported, so a lost hold would never be told. Send them now.
        ns.db.held = type(ns.db.held) == "table" and ns.db.held or {}
        local saved = type(ns.db.held[who]) == "table" and ns.db.held[who] or {}
        ns.db.held[who] = {}
        ns.held = ns.db.held[who]
        local out = {}
        local nowWall = time and time() or 0
        for key, h in pairs(saved) do
            if type(h) == "table" and not ns.IsMuted(key) and (h.ahead or 0) > 0 and (not h.wall or nowWall - h.wall < 6 * 3600) then
                h.rises = h.rises or 1
                out[#out + 1] = ReleaseMsg(h, nil, "MeFirst was reloaded before it could see whether they stopped, so check before you repost.")
            end
        end
        if #out > 0 then C_Timer.After(5, function() ns.SendAlerts(out) end) end
        -- remember this character so its auctions never count as competition on my other characters
        ns.RememberMe = function()
            local me = ns.MyName()
            if not me or me == "" then return end
            local mine = "guid:" .. who
            ns.db.chars[mine] = me
            -- the same character saved by an older version, or before its surname was known
            for k, v in pairs(ns.db.chars) do
                if k ~= mine and k:sub(1, 4) == "old:" and (ns.SameName(v, me) or ns.NameKey(v) == ns.NameKey(me:match("^(%S+)") or me)) then ns.db.chars[k] = nil end
            end
        end
        ns.RememberMe()
        -- the surname can arrive a little after login
        C_Timer.After(10, ns.RememberMe)
        ns.ClaimShortSlash()
        if not ns.db.setupDone and not ns.db.guideSeen then
            -- first launch: the setup walks through every setting
            C_Timer.After(3, function() if ns.ShowSetup then ns.ShowSetup(1) end end)
        else
            local sl = ns.Slash()
            Print("v" .. ns.VERSION .. " loaded. " .. C.gold .. sl .. C.r .. " for the window, " .. C.gold .. sl .. " help" .. C.r .. " for the guide."
                .. (ns.shortSlash and "" or (C.grey .. " (another addon uses /mf, so MeFirst uses /mefirst)" .. C.r)))
            if not ns.db.setupDone and not ns.db.setupOffered then
                -- already using MeFirst from before setup existed: offer it once
                ns.db.setupOffered = true
                Print("New: " .. C.gold .. sl .. " setup" .. C.r .. " walks through every setting, including the new spam protection.")
            end
        end

    elseif event == "AUCTION_HOUSE_SHOW" then
        ns.ahOpen = true
        HookDisplayMode()
        if ns.OpenAtAH then ns.OpenAtAH() end
        ns.StartScan(true)
        ns.RestartTicker()

    elseif event == "AUCTION_HOUSE_CLOSED" then
        ns.ahOpen = false
        ns.ownedAnswered = false
        if ticker then ticker:Cancel() ticker = nil end
        local alerts = found
        wipe(queue); found = {}
        deferred = false
        ns.Dispatch(alerts)
        ns.ReleaseHeld()
        scanning, pending, wantScan = false, nil, false
        if ns.HideMain then ns.HideMain() end

    elseif event == "OWNED_AUCTIONS_UPDATED" then
        RebuildOwned()
        if not wantScan then ns.ReadHeldRows() end
        if wantScan then BeginQueue() else
            -- the first answer can be an empty or half list (the check then ran on that):
            -- whatever turns up afterwards gets its check now, not at the next round
            if ns.db.auto and (lastFinishAt or scanning) and AHOpen() then
                local late = false
                for k, o in pairs(ns.owned) do
                    if not o.waiting and not ns.status[k] then ns.needCheck[k] = true late = true end
                end
                if late then C_Timer.After(1, function() ns.CheckLate() end) end
            end
            Refresh()
        end

    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        OnResults("commodity", (...), nil)

    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        local itemKey = ...
        if type(itemKey) == "table" then OnResults("item", itemKey.itemID, itemKey) end

    elseif event == "AUCTION_CANCELED" then
        if ns.AHOpen() and ns.RefreshAndCheck then ns.RefreshAndCheck() end

    elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
        -- only items we still need a name for (these events fire a lot while browsing)
        local id = ...
        if type(id) ~= "number" then id = nil end
        ns.FillNames(id)
    elseif event == "CHAT_MSG_SYSTEM" then
        ns.OnSystemMessage((...))
    elseif event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
        -- remember how the game spells people we talk to (used to retry a failed whisper)
        ns.NoteRawName((select(2, ...)))
    elseif event == "BAG_UPDATE_DELAYED" then
        -- a cancelled item back from the mail shows its Post button
        if ns.AHOpen() then Refresh() end

    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        AfterPost(tonumber((...)))
    end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function OnOff(v) return v and (C.green .. "ON" .. C.r) or (C.red .. "OFF" .. C.r) end

SLASH_MEFIRST1 = "/mefirst"
-- /mf too, unless another addon already uses it
ns.shortSlash = false
function ns.ClaimShortSlash()
    if ns.shortSlash then return true end
    for name in pairs(SlashCmdList) do
        if name ~= "MEFIRST" then
            for i = 1, 10 do
                local cmd = _G["SLASH_" .. name .. i]
                if type(cmd) == "string" and cmd:lower() == "/mf" then return false end
            end
        end
    end
    SLASH_MEFIRST2 = "/mf"
    ns.shortSlash = true
    return true
end
function ns.Slash() return ns.shortSlash and "/mf" or "/mefirst" end
SlashCmdList.MEFIRST = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local db = ns.db

    if cmd == "" or cmd == "show" then
        if ns.ToggleMain then ns.ToggleMain() end
    elseif cmd == "scan" then
        if AHOpen() then ns.StartScan(true) else Print("Open the auction house first.") end
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        if ns.ShowOptions then ns.ShowOptions() end
    elseif cmd == "help" or cmd == "guide" then
        if ns.ShowGuide then ns.ShowGuide(tonumber(arg)) end
    elseif cmd == "test" then
        ns.TestAlert()
    elseif cmd == "auto" then
        db.auto = not db.auto
        ns.RestartTicker()
        Print("Auto rescan " .. OnOff(db.auto))
    elseif cmd == "setup" then
        if ns.ShowSetup then ns.ShowSetup(tonumber(arg) or 1) end
    elseif cmd == "spam" then
        local v = (arg or ""):lower()
        if v == "" then
            db.spamGuard = not db.spamGuard
        elseif v == "on" or v == "off" then
            db.spamGuard = (v == "on")
        elseif ns.SetSpamWait(v:match("^(%d+)")) then
            db.spamGuard = true
        else
            Print("Use /mf spam on, /mf spam off, or a number of seconds (" .. ns.SPAM_MIN .. "-" .. ns.SPAM_MAX .. "). Example: /mf spam 45")
            return
        end
        Print("Spam protection " .. OnOff(db.spamGuard) .. (db.spamGuard and (": alerts wait until nobody has posted ahead of you for " .. ns.WaitText(ns.SpamWait()) .. ".") or "."))
        if ns.UpdateOptions then ns.UpdateOptions() end
    elseif cmd == "interval" then
        if tonumber(arg) then
            Print("Rescanning every " .. ns.SetInterval(arg) .. " seconds.")
        else
            Print("Use a number of seconds (" .. MIN_INTERVAL .. "-" .. MAX_INTERVAL .. "). Example: /mf interval 45")
        end
    elseif cmd == "whisper" then
        if arg == "" then
            db.whisper = not db.whisper
            Print("Whisper alerts " .. OnOff(db.whisper))
        elseif arg:lower() == "me" or arg:lower() == "self" then
            db.whisperTarget = ""
            Print("Whispers will go to you.")
        else
            local n = ns.CleanName(arg)
            if n == "" then Print("That doesn't look like a character name.") else
                db.whisperTarget = n
                db.whisper = true
                Print("Whispers will go to " .. C.gold .. n .. C.r .. "." .. ns.OneNameHint(n))
            end
        end
    elseif cmd == "alt" then
        local sub, rest = (arg or ""):match("^(%S*)%s*(.-)$")
        if (sub or ""):lower() == "remove" then
            if ns.RemoveAlt(rest) then Print("Removed " .. C.gold .. ns.CleanName(rest) .. C.r .. " from your characters.")
            else Print("That name isn't in your list.") end
        else
            local n = ns.AddAlt(arg)
            if n then Print(C.gold .. n .. C.r .. "'s auctions won't count as competition." .. ns.OneNameHint(n))
            else Print("That doesn't look like a character name.") end
        end
    elseif cmd == "alts" then
        Print("Your characters: " .. ns.AltsText())
    elseif cmd == "noise" or cmd == "flash" or cmd == "banner" or cmd == "chat" then
        db[cmd] = not db[cmd]
        Print(cmd .. " " .. OnOff(db[cmd]))
    else
        local sl = ns.Slash()
        Print("commands (full list in " .. C.gold .. sl .. " help" .. C.r .. "):")
        Print(C.gold .. sl .. C.r .. " window   " .. C.gold .. sl .. " settings" .. C.r .. " settings   " .. C.gold .. sl .. " scan" .. C.r .. " check now")
        Print(C.gold .. sl .. " whisper Name" .. C.r .. " send alerts to another character   " .. C.gold .. sl .. " whisper me" .. C.r .. " back to you")
        Print(C.gold .. sl .. " alt Name" .. C.r .. " one of your characters on another account   " .. C.gold .. sl .. " alts" .. C.r .. " list them")
        Print(C.gold .. sl .. " test" .. C.r .. " test alert   " .. C.gold .. sl .. " help" .. C.r .. " guide")
    end
    Refresh()
    if ns.UpdateOptions then ns.UpdateOptions() end
end
