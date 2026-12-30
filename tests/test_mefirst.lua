-- MeFirst tests. Run with: python3 tests/run.py
local ADDON_DIR = ADDON_DIR
local pass, fail = 0, 0
local function ok(cond, name)
    if cond then pass = pass + 1 else fail = fail + 1 print("  FAIL: " .. name) end
end
local function has(list, pat, field)
    for _, v in ipairs(list) do
        local s = field and v[field] or v
        if type(s) == "string" and s:find(pat, 1, true) then return true end
    end
    return false
end
local function section(n) print("- " .. n) end

-- load the addon files in .toc order, the way WoW does
local ns = {}
local order = {}
for line in io.lines(ADDON_DIR .. "/MeFirst.toc") do
    if line:match("%.lua%s*$") then order[#order + 1] = line:gsub("%s+$", "") end
end
for _, f in ipairs(order) do
    local chunk = assert(loadfile(ADDON_DIR .. "/" .. f))
    chunk("MeFirst", ns)
end
MF = ns
-- one rescan by the timer (scans are paced at one search a second, so allow time to finish)
local function tick() M.advance(60.5) M.advance(25) end
local function scan()
    M.advance(1.1) ns.StartScan(true) M.advance(1)
    for _ = 1, 400 do if not ns.IsScanning() then break end M.advance(1) end
    M.advance(1)
end

---------------------------------------------------------------------------
section("loading")
ok(#order == 8, "toc lists 8 lua files")
M.fire("ADDON_LOADED", "SomethingElse")
ok(ns.db == nil, "ignores other addons' ADDON_LOADED")
M.fire("ADDON_LOADED", "MeFirst")
ok(type(MeFirstDB) == "table" and ns.db == MeFirstDB, "saved variables created")
for k, v in pairs(ns.DEFAULTS) do ok(ns.db[k] == v, "default " .. k) end
ok(SlashCmdList.MEFIRST and SLASH_MEFIRST1 == "/mefirst", "slash command /mefirst")
ok(M.settingsCat and M.settingsCat.name == "MeFirst", "listed in game AddOns settings")
local special = table.concat(UISpecialFrames, ",")
ok(special:find("MeFirstEscape") and special:find("MeFirstSetup"), "Escape closes windows")
ok(ns.main:IsShown() == false and ns.tab:IsShown() == false and ns.setup:IsShown() == false, "windows start hidden")

section("first launch guide")
M.fire("PLAYER_LOGIN")
ns.db.animate = false     -- and windows open and close at once; motion has its own section too
ns.db.spamGuard = false   -- the older tests expect alerts at once; spam protection has its own section
ok(SLASH_MEFIRST2 == "/mf", "/mf claimed at login when free")
ok(not ns.setup:IsShown(), "setup waits a moment after login")
M.advance(3.1)
ok(ns.setup:IsShown() and not ns.main:IsShown(), "first launch opens the setup, not the guide")
local S = ns.setup
ok(S.step == 1 and S.title:GetText():find("Welcome") and not S.prev:IsEnabled(), "setup starts on Welcome, Back disabled")
ok(#ns.SETUP_STEPS == 10, "10 setup steps")
-- every setting appears in some step, with its controls
local function controls(st)
    local out = {}
    local function walk(f) for _, c in ipairs(f._children or {}) do out[#out + 1] = c walk(c) end end
    walk(st.panel)
    return out
end
local covered = {}
for _, st in ipairs(ns.SETUP_STEPS) do
    for _, c in ipairs(controls(st)) do if c.key then covered[c.key] = true end end
end
for _, k in ipairs({ "auto", "pauseBuying", "attach", "whisper", "noise", "flash", "banner", "chat", "spamGuard", "animate" }) do
    ok(covered[k], "setup has a checkbox for " .. k)
end
local function texts()
    local all = {}
    for _, st in ipairs(ns.SETUP_STEPS) do all[#all + 1] = st.text end
    return table.concat(all, " ")
end
for _, word in ipairs({ "Every", "Whisper to", "Sound", "Plays", "Volume channel", "Someone undercuts me", "Someone posts after me", "Spam protection", "Post at", "Lasts", "another WoW account", "Keep MeFirst in a tab" }) do
    ok(texts():find(word, 1, true) or texts():find(word:lower(), 1, true), "setup explains: " .. word)
end
-- walk it, changing settings on the way, like a new player would
local function stepButtons(n) local b = {} for _, c in ipairs(controls(ns.SETUP_STEPS[n])) do if c.GetText and c:GetText() and c.Click then b[c:GetText()] = b[c:GetText()] or {} table.insert(b[c:GetText()], c) end end return b end
local function stepChecks(n) local t = {} for _, c in ipairs(controls(ns.SETUP_STEPS[n])) do if c.key then t[c.key] = c end end return t end
S.next:Click() ok(S.step == 2 and S.title:GetText():find("Scanning"), "Next goes to Scanning")
stepButtons(2)["+"][1]:Click() ok(ns.db.interval == 75, "interval changed in setup (" .. ns.db.interval .. ")")
stepButtons(2)["-"][1]:Click() ok(ns.db.interval == 60, "and back")
S.next:Click() S.next:Click()
ok(S.title:GetText():find("Whispers"), "step 4 is Whispers")
local wb = MeFirstSetupWhisperBox
wb:SetFocus() wb:SetText("saphira oakhallow") wb._scripts.OnEnterPressed(wb)
ok(ns.db.whisperTarget == "Saphira Oakhallow", "whisper target set in setup")
M.reset_logs() stepButtons(4)["Send a test whisper"][1]:Click()
ok(M.whispers[1] and M.whispers[1].to == "Saphira Oakhallow", "test whisper goes to that name")
stepButtons(4)["Me"][1]:Click() ok(ns.db.whisperTarget == "", "Me sets it back to myself")
S.next:Click() ok(S.title:GetText():find("Noisemaker"), "step 5 Noisemaker")
stepChecks(5).flash:ClickCheck() ok(ns.db.flash == false, "flash switched off in setup")
stepChecks(5).flash:ClickCheck()
S.next:Click() S.next:Click() ok(S.title:GetText():find("Spam"), "step 7 spam protection")
stepButtons(7)["+"][1]:Click() ok(ns.db.spamWait == 75, "spam wait changed in setup (" .. ns.db.spamWait .. ")")
stepButtons(7)["-"][1]:Click()
S.next:Click() S.next:Click() ok(S.title:GetText():find("characters"), "step 9 your characters")
MeFirstSetupAltBox:SetText("zug ironhide, kael") MeFirstSetupAltBox._scripts.OnEnterPressed(MeFirstSetupAltBox)
ok(#MeFirstDB.alts == 2 and MeFirstDB.alts[1] == "Zug Ironhide", "other-account characters added in setup")
ok(has(M.chat, "Forever names have two parts"), "a one-word name gets the two-part hint")
MeFirstDB.alts = {}
S.next:Click() ok(S.step == 10 and S.next:GetText() == "Finish" and not S.skip:IsShown(), "last step: Finish, no Skip")
local sumText = ""
for _, c in ipairs(controls(ns.SETUP_STEPS[10])) do if c.GetText and c:GetText() and c:GetText():find("Spam protection:", 1, true) then sumText = c:GetText() end end
ok(sumText:find("every 60 s", 1, true) and sumText:find("Spam protection: ", 1, true) and sumText:find("Repost: Match", 1, true) and sumText:find("Your characters", 1, true), "the summary lists every setting (" .. sumText .. ")")
S.prev:Click() ok(S.step == 9, "Back works")
S:Go(99) ok(S.step == 10, "step clamps")
M.reset_logs() S.next:Click()
ok(not S:IsShown() and ns.db.setupDone and ns.db.guideSeen and has(M.chat, "Setup done"), "Finish closes and marks setup done")
-- the guide is still there with /mf help
local tp = ns.topic
M.slash("help")
ok(ns.main:IsShown() and ns.page == "guide", "/mf help opens the list of topics")
ns.guide.blocks[2].row:Click()
ok(ns.page == "topic" and tp.page == 1 and tp.title:GetText():find("Welcome"), "a topic opens from the list")
ok(not tp.prev:IsEnabled(), "Back disabled on topic 1")
for _ = 2, #ns.DOCS do tp.next:Click() end
ok(tp.page == #ns.DOCS and tp.next:GetText() == "Done", "last topic says Done")
tp.prev:Click() ok(tp.page == #ns.DOCS - 1, "Back works")
tp:Go(99) ok(tp.page == #ns.DOCS, "topic number clamps high")
tp:Go(-3) ok(tp.page == 1, "topic number clamps low")
tp:Go(#ns.DOCS) tp.next:Click() ok(ns.page == "guide", "Done goes back to the list")
ns.guide.blocks[4].row:Click() tp.back:Click() ok(ns.page == "guide", "so does the button at the top")
ns.main.close:Click() ok(not ns.main:IsShown(), "X closes the window")
M.reset_logs()
M.fire("PLAYER_LOGIN") M.advance(4)
ok(not ns.main:IsShown() and not ns.setup:IsShown(), "neither setup nor guide reappears on later logins")
ok(has(M.chat, "loaded"), "later logins print a short loaded line")
M.slash("help 3")
ok(ns.main:IsShown() and ns.page == "topic" and ns.topic.page == 3, "/mf help 3 opens topic 3")
ns.CloseMain()
ok(ns.db.guideSeen, "still seen")

---------------------------------------------------------------------------
section("first in line, no alert")
local cloth = AH.item(2589, "commodity", "Linen Cloth")
AH.post(cloth, 120, false, 20)            -- older competitor, same price
local myCloth = AH.post(cloth, 120, true, 20)  -- mine, newest
AH.post(cloth, 150, false, 5)             -- more expensive
M.reset_logs()
M.openAH()
ok(ns.tab:IsShown() and not ns.main:IsShown(), "the AH opens with MeFirst as a closed tab")
ns.tab:Click()
ok(ns.main:IsShown() and ns.db.collapsed == false, "clicking the tab opens the window")
M.advance(1)
local ck = ns.KeyStr(cloth)
ok(ns.status[ck] and ns.status[ck].text:find("FIRST"), "newest at lowest price = FIRST")
ok(#M.whispers == 0 and #M.sounds == 0 and M.flashes == 0, "no alert when first")
ok(ns.main.rows[1].name:GetText():find("Linen Cloth") and not ns.main.rows[1].name:GetText():find("[", 1, true), "the page lists the item, by its plain name")
ok(not ns.IsScanning(), "scan finished")

section("someone posts after me at the same price")
AH.post(cloth, 120, false, 10)
M.reset_logs()
tick()  -- auto rescan
ok(ns.status[ck].ahead == 10, "10 units ahead (got " .. tostring(ns.status[ck].ahead) .. ")")
ok(#M.whispers == 1 and M.whispers[1].to == "Thrumgar", "whisper sent to myself")
ok(M.whispers[1].msg:find("posted after you"), "message says posted after you")
ok(M.whispers[1].msg:find("Front: 1s 20c", 1, true) and M.whispers[1].msg:find("Yours: 1s 20c", 1, true), "message shows prices")
ok(#M.sounds == 2 and M.sounds[1].id == 8959 and M.sounds[1].ch == "Master", "noisemaker plays raid warning twice on Master")
ok(M.flashes == 1, "taskbar flash")
ok(#M.banners == 1 and M.banners[1]:find("Linen Cloth"), "banner names the item")
ok(has(M.chat, "posted after you"), "chat line")

section("no repeat for the same competitor")
M.reset_logs()
tick()
ok(#M.whispers == 0 and #M.sounds == 0, "no second alert for same auction")
ok(ns.status[ck].ahead == 10, "still shows 10 ahead")

section("undercut")
AH.post(cloth, 110, false, 3)
M.reset_logs()
tick()
ok(ns.status[ck].ahead == 13, "13 units ahead")
ok(#M.whispers == 1 and M.whispers[1].msg:find("undercut you"), "undercut whisper")
ok(M.whispers[1].msg:find("Front: 1s 10c", 1, true), "front price is the undercut")

section("repost puts me first again, then a new poster triggers a new alert")
AH.cancelMine(cloth)
local reID = AH.post(cloth, 110, true, 20)
M.fire("AUCTION_HOUSE_AUCTION_CREATED", reID)
M.reset_logs()
M.advance(8)
ok(ns.status[ck].text:find("FIRST"), "first after repost (rescan right after posting)")
ok(#M.whispers == 0, "no alert after repost")
AH.post(cloth, 110, false, 1)
M.reset_logs()
tick()
ok(#M.whispers == 1, "new competitor after repost alerts again")

section("whisper target: another character")
M.slash("whisper zugzug")
ok(ns.db.whisperTarget == "Zugzug", "name cleaned to Zugzug")
M.slash("whisper Bob 2")
ok(ns.db.whisperTarget == "Zugzug", "rejects a name with a digit")
M.slash("whisper thrall stormrage-CAMWOWUS2Realm9RPPvP")
ok(ns.db.whisperTarget == "Thrall Stormrage", "Forever: two-part name kept, realm label dropped (" .. ns.db.whisperTarget .. ")")
ok(ns.CleanName("  kael'thas ") == "", "apostrophes rejected (not valid in names)")
ok(ns.CleanName("Élise") == "Élise", "accented first letter left alone")
ok(ns.CleanName("") == "" and ns.CleanName(nil) == "", "empty and nil")
AH.post(cloth, 100, false, 1)
M.reset_logs()
tick()
ok(#M.whispers == 1 and M.whispers[1].to == "Thrall Stormrage", "alert whispers the name alone")
M.slash("whisper me")
ok(ns.db.whisperTarget == "" and select(2, ns.WhisperTarget()) == true, "whisper me resets to self")
M.slash("whisper")
ok(ns.db.whisper == false, "/mf whisper toggles off")
AH.post(cloth, 90, false, 1)
M.reset_logs()
tick()
ok(#M.whispers == 0 and #M.sounds == 2, "whisper off: no whisper, noisemaker still plays")
M.slash("whisper")
ok(ns.db.whisper == true, "back on")

section("alert mode: only when undercut")
ns.db.alertMode = "undercut"
AH.cancelMine(cloth) AH.post(cloth, 90, true, 20)
tick()

ok(ns.status[ck].text:find("FIRST"), "first again")
AH.post(cloth, 90, false, 1)
M.reset_logs()
tick()
ok(ns.status[ck].ahead == 1 and #M.whispers == 0, "same price newer: shown, but no alert in undercut mode")
AH.post(cloth, 80, false, 1)
M.reset_logs()
tick()
ok(#M.whispers == 1 and M.whispers[1].msg:find("undercut you"), "cheaper: alert in undercut mode")
ns.db.alertMode = "any"

section("gear: grouped rows, price not divided, ties don't alert")
local sword = AH.item(1234, "item", "Sword of Testing")
AH.post(sword, 50000, true)
AH.post(sword, 90000, false) AH.post(sword, 90000, false)   -- two dearer listings, grouped in one row
M.reset_logs()
scan()
local sk = ns.KeyStr(sword)
ok(ns.status[sk] and ns.status[sk].ahead == 0, "a 9g row of 2 listings is not 4g 50s each (no division)")
ok(not has(M.whispers, "Sword of Testing", "msg"), "no alert from dearer gear")
AH.post(sword, 50000, false)  -- same price, posted after me, lands in my row
M.reset_logs()
scan()
ok(ns.status[sk].ahead == 0 and ns.status[sk].text:find("1 newer listing at your price"), "gear tie is shown as tied")
ok(not has(M.whispers, "Sword of Testing", "msg"), "gear tie does not alert")
AH.post(sword, 45000, false)
M.reset_logs()
scan()
ok(ns.status[sk].ahead == 1, "cheaper gear listing is ahead")
ok(has(M.whispers, "Sword of Testing", "msg") and has(M.whispers, "1 listing ahead", "msg") and has(M.whispers, "4g 50s 0c", "msg"), "gear alert names listings and price")

section("commodity: someone else's units in MY row are seen")
local silk = AH.item(4306, "commodity", "Silk Cloth")
AH.post(silk, 300, false, 40)          -- there before me: behind me once I match it
AH.post(silk, 300, true, 20)
M.reset_logs() scan()
local slk = ns.KeyStr(silk)
ok(ns.status[slk].text:find("FIRST"), "matching an older price makes me first")
ok(not has(M.whispers, "Silk Cloth", "msg"), "no alert for the older seller I matched")
AH.post(silk, 300, false, 15)          -- after me, same price, same grouped row
M.reset_logs() scan()
ok(ns.status[slk].ahead == 15, "15 units posted after me are ahead (got " .. tostring(ns.status[slk].ahead) .. ")")
ok(has(M.whispers, "posted after you", "msg") and has(M.whispers, "15 units", "msg"), "alert says posted after you, 15 units")
AH.buy(silk, 15)                       -- buyers take the newer 15 first
M.reset_logs() scan()
ok(ns.status[slk].text:find("FIRST"), "first again once they sell")
AH.post(silk, 300, false, 5)
M.reset_logs() scan()
ok(ns.status[slk].ahead == 5 and has(M.whispers, "Silk Cloth", "msg"), "a later poster alerts again")
AH.buy(silk, 3)
M.reset_logs() scan()
ok(ns.status[slk].ahead == 2 and not has(M.whispers, "Silk Cloth", "msg"), "partial buy: 2 left ahead, no new alert")
AH.post(silk, 300, false, 2)
M.reset_logs() scan()
ok(ns.status[slk].ahead == 4 and has(M.whispers, "Silk Cloth", "msg"), "more posted after a partial buy alerts again")
AH.cancelMine(silk) AH.post(silk, 300, true, 20)   -- repost: newest again
M.reset_logs() scan()
ok(ns.status[slk].text:find("FIRST") and not has(M.whispers, "Silk Cloth", "msg"), "repost resets the line")

section("baseline survives a /reload")
local saved = MeFirstDB.track["Player-1-00000001"]
ok(type(saved) == "table" and saved[slk] and saved[slk].base == 44, "baseline saved per character (base " .. tostring(saved and saved[slk] and saved[slk].base) .. ")")

section("several alerts in one scan")
local names = {}
for i = 1, 7 do
    local k = AH.item(5000 + i, "commodity", "Herb " .. i)
    AH.post(k, 100, true, 1)
    names[i] = k
end
scan()
for i = 1, 7 do AH.post(names[i], 100, false, 1) end
M.reset_logs()
scan()
ok(#M.whispers == 6, "5 whispers + 1 summary (got " .. #M.whispers .. ")")
ok(M.whispers[6] and M.whispers[6].msg:find("2 more"), "summary counts the rest")
ok(#M.sounds == 2 and M.flashes == 1 and #M.banners == 1, "one noise/flash/banner for the whole scan")
ok(M.banners[1]:find("7 items"), "banner says 7 items")

section("pause while buying")
AuctionHouseFrame._mode = AuctionHouseFrameDisplayMode.CommoditiesBuy
local q = AH.ownedQueries
M.advance(60.5)
ok(AH.ownedQueries == q, "auto rescan skipped on a buy screen")
ns.main.scan:Click()
ok(AH.ownedQueries == q + 1, "Scan now still works on a buy screen")
M.advance(10)
ns.db.pauseBuying = false
q = AH.ownedQueries
M.advance(60.5)
ok(AH.ownedQueries == q + 1, "with pause off, auto rescan runs")
ns.db.pauseBuying = true
AuctionHouseFrame._mode = AuctionHouseFrameDisplayMode.Buy
M.advance(10)

section("auction house busy / silent")
ns.db.auto = false ns.RestartTicker()  -- keep the timer out of this section
AH.ready = false
ns.StartScan(true)
M.advance(2)
ok(ns.IsScanning(), "waits while throttled")
AH.ready = true
M.advance(10)
print("    after:", ns.IsScanning(), ns.QueueLeft(), M.pending_timers(), #M.errors, M.errors[1])
ok(not ns.IsScanning(), "continues once ready")
AH.silent[ck] = true
M.errors = {}
ns.StartScan(true)
M.advance(15)
ok(ns.status[ck].text:find("no answer"), "item with no answer is marked")
ok(not ns.IsScanning(), "scan still completes")
AH.silent[ck] = nil
AH.ownedSilent = true
ns.StartScan(true)
M.advance(7)
local q2 = AH.ownedQueries
ns.StartScan(true)
ok(AH.ownedQueries == q2 + 1, "owned-list timeout doesn't block later scans")
AH.ownedSilent = nil
M.advance(10)
ns.db.auto = true ns.RestartTicker()

section("my auction pushed off the results")
local ore = AH.item(2770, "commodity", "Copper Ore")
AH.post(ore, 10, false, 1) AH.post(ore, 11, false, 1)
-- mine exists in owned list but not in search results (simulate by marking it not mine in results)
local fake = AH.post(ore, 99, true, 1)
local saveInfo = C_AuctionHouse.GetCommoditySearchResultInfo
C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i)
    local r = saveInfo(id, i)
    if id == 2770 and r and r.auctionID == fake then return nil end
    return r
end
M.reset_logs()
scan()
local ok_ = ns.status[ns.KeyStr(ore)]
ok(ok_ and ok_.text:find("over 2 units ahead"), "shows over 2 ahead when mine isn't in results")
ok(has(M.whispers, "Copper Ore", "msg"), "and alerts")
C_AuctionHouse.GetCommoditySearchResultInfo = saveInfo

section("closing the AH mid-scan")
ns.StartScan(true)
M.advance(0.15)
M.closeAH()
M.errors = {}
M.advance(20)
ok(#M.errors == 0, "no errors after closing mid-scan")
ok(not ns.IsScanning() and not ns.main:IsShown(), "scan stopped and window hidden")
q = AH.queries
M.advance(120)
ok(AH.queries == q, "no scans while AH closed")
M.slash("scan")
ok(has(M.chat, "Open the auction house first"), "/mf scan explains when AH closed")

---------------------------------------------------------------------------
section("settings window")
M.openAH() M.advance(10)
M.slash("settings")
ok(ns.main:IsShown() and ns.page == "settings", "/mf settings opens it")
-- find widgets by walking everything inside the pages
local function widgets(page)
    local checks, buttons, boxes = {}, {}, {}
    local function walk(f)
        for _, c in ipairs(f._children or {}) do
            if c.mf == "switch" then checks[#checks + 1] = c
            elseif c.mf == "button" then buttons[c._text] = buttons[c._text] or {} table.insert(buttons[c._text], c)
            elseif c.mf == "input" then boxes[#boxes + 1] = c end
            walk(c)
        end
    end
    for _, k in ipairs(page and { page } or { "alerts", "people", "settings" }) do walk(ns.pages[k]) end
    return checks, buttons, boxes
end
local checks, buttons, boxes = widgets()
ok(#checks == 10, "10 switches (got " .. #checks .. ")")
ok(#boxes == 2, "whisper box and characters box")
-- the five page buttons
for i, k in ipairs({ "auctions", "alerts", "people", "settings", "guide" }) do
    ns.navs[i]:Click()
    ok(ns.page == k and ns.pages[k]:IsShown() and ns.navs[i].on, "page button opens " .. k)
    local n = 0 for _, p in pairs(ns.pages) do if p:IsShown() then n = n + 1 end end
    ok(n == 1, "and only that page shows")
end
-- every checkbox reflects and changes its setting
local keys = { "auto", "pauseBuying", "attach", "whisper", "noise", "flash", "banner", "chat" }
local before = {} for _, k in ipairs(keys) do before[k] = ns.db[k] end
for _, cb in ipairs(checks) do cb:ClickCheck() end
local flipped = 0
for _, k in ipairs(keys) do if ns.db[k] ~= before[k] then flipped = flipped + 1 end end
ok(flipped == #keys, "every checkbox flips its setting (" .. flipped .. "/" .. #keys .. ")")
for _, cb in ipairs(checks) do cb:ClickCheck() end
flipped = 0 for _, k in ipairs(keys) do if ns.db[k] ~= before[k] then flipped = flipped + 1 end end
ok(flipped == 0, "and back")
-- interval stepper
local plusB, minusB = ns.EveryStepper, ns.EveryStepper.less
for _ = 1, 100 do minusB:Click() end
ok(ns.db.interval == ns.MIN_INTERVAL, "interval floor 15")
for _ = 1, 100 do plusB:Click() end
ok(ns.db.interval == ns.MAX_INTERVAL, "interval ceiling 600")
ns.SetInterval(60)
-- repeats stepper
local rPlus, rMinus = ns.PlaysStepper, ns.PlaysStepper.less
for _ = 1, 10 do rPlus:Click() end ok(ns.db.repeats == 5, "repeats max 5")
for _ = 1, 10 do rMinus:Click() end ok(ns.db.repeats == 1, "repeats min 1")
ns.db.repeats = 2
ok(ns.whenChoice[1].key == "undercut" and ns.whenChoice[2].key == "newer", "two choices for when")
ok(ns.whenChoice[1].sel and ns.whenChoice[2].sel, "both are on at the same time by default")
ns.whenChoice[2]:Click() ok(ns.db.alertMode == "undercut" and ns.whenChoice[1].sel and not ns.whenChoice[2].sel, "only undercuts")
ns.whenChoice[1]:Click() ok(ns.db.alertMode == "undercut" and ns.whenChoice[1].sel, "the last one stays on")
ns.whenChoice[2]:Click() ok(ns.db.alertMode == "any" and ns.whenChoice[1].sel and ns.whenChoice[2].sel, "both again")
ns.whenChoice[1]:Click() ok(ns.db.alertMode == "newer" and not ns.whenChoice[1].sel and ns.whenChoice[2].sel, "only posted after me")
ns.setupWhen[1]:Click() ok(ns.db.alertMode == "any" and ns.setupWhen[1].sel and ns.whenChoice[1].sel, "the setup has the same two, in step")
M.reset_logs()
for _ = 1, #ns.SOUNDS do ns.SoundCycle:Click() end
ok(ns.db.sound == "raid", "sound list wraps")
ok(#M.sounds == #ns.SOUNDS, "each pick previews its sound")
ok(has({ tostring(M.sounds[2].id) }, "12889"), "missing SOUNDKIT name falls back to its number")
ns.ChannelCycle:Click() ok(ns.db.channel == "SFX", "channel cycles")
ns.ChannelCycle.less:Click() ok(ns.db.channel == "Master", "channel back")
-- whisper box
local box = MeFirstWhisperBox
box:SetFocus() box:SetText("  grommash ") box._scripts.OnEnterPressed(box)
ok(ns.db.whisperTarget == "Grommash", "Enter saves cleaned name")
ok(box:GetText() == "Grommash", "box shows cleaned name")
box:SetFocus() box:SetText("nonsense 123") box._scripts.OnEscapePressed(box)
ok(ns.db.whisperTarget == "Grommash" and box:GetText() == "Grommash", "Escape keeps old name")
box:SetFocus() box:SetText("Bad Name 2") box:ClearFocus()
ok(ns.db.whisperTarget == "Grommash", "invalid name on click-away is refused")
box:SetFocus() box:SetText("grommash hellscream") box:ClearFocus()
ok(ns.db.whisperTarget == "Grommash Hellscream", "a two-part name is accepted")
box:SetFocus() box:SetText("") box:ClearFocus()
ok(ns.db.whisperTarget == "", "empty box = whisper myself")
M.target = nil
buttons["My target"][1]:Click()
ok(has(M.chat, "Target a player first"), "My target without a target explains")
M.target = "Varok Saurfang"
buttons["My target"][1]:Click()
ok(ns.db.whisperTarget == "Varok Saurfang", "My target keeps both names")
M.target, M.targetSecond = "Varok", "CAMWOWUS2Realm10RPPvP"
UnitSecondaryName = function(u) if u == "target" then return "Saurfang" end end
buttons["My target"][1]:Click()
ok(ns.db.whisperTarget == "Varok Saurfang", "My target finds the surname, never the realm label (" .. ns.db.whisperTarget .. ")")
UnitSecondaryName = nil
M.targetSecond = "Stormreaver"
buttons["My target"][1]:Click()
ok(ns.db.whisperTarget == "Varok", "another player's second UnitName value (their realm) is never taken as a surname")
M.targetSecond = nil
buttons["Me"][1]:Click() ok(ns.db.whisperTarget == "", "Me button")
M.reset_logs()
buttons["Test whisper"][1]:Click()
ok(#M.whispers == 1 and M.whispers[1].to == "Thrumgar", "Test whisper")
ns.db.auto = false ns.RestartTicker() M.advance(30)
M.reset_logs()
buttons["Test sound"][1]:Click() M.advance(2)
ok(#M.sounds == 2, "Test sound plays repeats (" .. #M.sounds .. ")")
M.reset_logs()
buttons["Test all alerts"][1]:Click() M.advance(2)
ns.db.auto = true ns.RestartTicker()
ok(#M.whispers == 1 and #M.sounds == 2 and M.flashes == 1 and #M.banners == 1, "Test all alerts")
-- reset
ns.db.whisperTarget = "Zugzug" ns.db.noise = false ns.db.interval = 300
buttons["Reset to defaults"][1]:Click()
ok(ns.db.whisperTarget == "" and ns.db.noise == true and ns.db.interval == 60, "reset to defaults")
ns.db.animate = false
ok(ns.db.spamGuard == true and ns.db.spamWait == 60, "spam protection on by default, 60 s")
ns.db.spamGuard = false
ok(ns.db.guideSeen == true, "reset keeps the guide as seen")
-- attach off: window becomes movable and remembers its spot
ns.db.attach = false ns.PlaceMain()
ok(ns.main.canMove == true, "detached window can be dragged")
ns.main.grip._scripts.OnDragStop(ns.main.grip)
ok(type(ns.db.mainPos) == "table", "position saved")
ns.db.attach = true ns.PlaceMain()
ok(ns.main.canMove == false, "attached again")

---------------------------------------------------------------------------
section("slash commands match the guide")
local cmdPage
for _, p in ipairs(ns.DOCS) do if p.title == "Commands" then cmdPage = p end end
ok(cmdPage, "guide has a Commands page")
local tested = 0
for _, line in ipairs(cmdPage.body) do
    for cmd in line:gmatch("(/mf[^,]-)%s%s") do
        cmd = cmd:gsub("Name", "Testalt")
        M.reset_logs()
        M.slash(cmd:gsub("^/mf%s*", ""))
        ok(not has(M.chat, "commands (full list"), "documented command works: " .. cmd)
        tested = tested + 1
    end
    for cmd in line:gmatch("(/mf %a+)") do
        if line:find("^/mf noise") then
            M.reset_logs() M.slash(cmd:gsub("^/mf%s*", ""))
            ok(not has(M.chat, "commands (full list"), "documented toggle works: " .. cmd)
            M.slash(cmd:gsub("^/mf%s*", "")) -- flip back
        end
    end
end
ok(tested >= 10, "checked " .. tested .. " documented commands")
M.reset_logs() M.slash("nonsense")
ok(has(M.chat, "commands (full list"), "unknown command shows help")
ns.CloseMain()
ns.ResetSettings() -- the toggles above flipped some settings
ns.db.spamGuard, ns.db.animate = false, false

section("money and whisper length")
ok(ns.Money(1234567) == "123g 45s 67c" and ns.Money(5) == "5c" and ns.Money(250) == "2s 50c", "money text")
local long = AH.item(9999, "commodity", string.rep("Very Long Item Name ", 14))
AH.post(long, 999999999, true, 1) AH.post(long, 999999998, false, 1)
M.errors = {} M.reset_logs()
ns.db.whisperTarget = "Abcdefghijkl-Somerealmname"
scan()
ok(has(M.whispers, "[Very Long", "msg") and not has(M.whispers, "|Hitem:9999", "msg"), "over-long whisper drops the link colour codes")
ok(#M.errors == 0, "long item name whisper stays under 255 chars (errors: " .. table.concat(M.errors, " | ") .. ")")
ns.db.whisperTarget = ""


section("audit batch 2")
-- B1: an alert worked out just before the AH closes still goes out
local bolt = AH.item(4338, "commodity", "Bolt of Silk")
AH.post(bolt, 500, true, 5)
scan()
AH.post(bolt, 400, false, 1)
M.reset_logs()
ns.StartScan(true)
for _ = 1, 300 do M.advance(0.1) if ns.status[ns.KeyStr(bolt)] and ns.status[ns.KeyStr(bolt)].ahead > 0 then break end end
M.closeAH()
ok(has(M.whispers, "Bolt of Silk", "msg"), "alert found before the AH closed is still sent")
M.openAH() M.advance(30)
M.reset_logs() scan()
ok(not has(M.whispers, "Bolt of Silk", "msg"), "and not sent twice")
-- B3 / round 2: posting on the Sell screen never searches; Blizzard's own Sell list is read instead
ns.db.auto = false ns.RestartTicker()   -- only the post logic in this part
M.advance(30)
local wool = AH.item(2592, "commodity", "Wool Cloth")
AH.post(wool, 200, false, 30)                      -- there before me
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
local s0 = AH.queries
local w1 = AH.post(wool, 200, true, 10) M.fire("AUCTION_HOUSE_AUCTION_CREATED", w1) M.advance(1)
local w2 = AH.post(wool, 200, true, 10) M.fire("AUCTION_HOUSE_AUCTION_CREATED", w2) M.advance(6)
ok(AH.queries == s0, "no MeFirst search while on the Sell screen")
local wk = ns.KeyStr(wool)
ok(ns.needCheck[wk], "the new post waits for a check")
M.blizzardSearch(wool)                              -- Blizzard's Sell list refreshes after the post
ok(not ns.needCheck[wk] and ns.status[wk] and ns.status[wk].text:find("FIRST"), "Blizzard's own results give the first check")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions)
M.advance(5)
ok(AH.queries == s0, "nothing left to search after leaving")
-- without Blizzard's results: one search of just that item after leaving the screen
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
local w3 = AH.post(wool, 200, true, 5) M.fire("AUCTION_HOUSE_AUCTION_CREATED", w3) M.advance(6)
ok(AH.queries == s0 and ns.needCheck[wk], "still waiting on the Sell screen")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions)
M.advance(6)
ok(AH.queries == s0 + 1 and not ns.needCheck[wk], "one search of only the new item after leaving (" .. (AH.queries - s0) .. ")")
ok(not ns.status[wk].text:find("late"), "checked in time, so not marked late")
M.advance(25)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
ns.db.auto = true ns.RestartTicker()
-- B4: chat lockdown
M.lockdown = true M.reset_logs()
ok(ns.Whisper("[MeFirst] hi") == false and #M.whispers == 0 and has(M.chat, "Chat is locked"), "no whisper during chat lockdown")
M.lockdown = false
-- B5: a long message with no link is cut safely
M.reset_logs()
ns.Whisper(string.rep("x", 300) .. "|cffffffff")
ok(#M.whispers == 1 and #M.whispers[1].msg <= 255 and not M.whispers[1].msg:find("|c", 1, true), "long text cut without broken escapes")
-- B7: realm with spaces
ok(ns.CleanName("thrall stormrage-Stormrage Keep") == "Thrall Stormrage", "realm label dropped, even with spaces")
ok(ns.CleanName("Saphira Oakhallow-") == "Saphira Oakhallow", "empty realm label (\"Name-\") dropped")
ok(ns.CleanName("saphira_oakhallow") == "Saphira Oakhallow", "underscore counts as a space")
M.target = "123" ns.ShowOptions()
local mt
do local _, b = widgets("alerts") mt = b["My target"][1] end
M.reset_logs() mt:Click()
ok(has(M.chat, "Couldn't read"), "My target explains a name it can't use")
M.target = nil ns.CloseMain()
-- B8: "Last checked" keeps counting
if not ns.main:IsShown() then ns.ToggleMain() end
ns.db.auto = false ns.RestartTicker()
scan() M.advance(70)
ok(ns.main.state:GetText():find("1m ago"), "Last checked updates while open (" .. ns.main.state:GetText() .. ")")
ns.db.auto = true ns.RestartTicker()
-- B9: even interval steps
ns.SetInterval(120)
ns.EveryStepper.less:Click() ok(ns.db.interval == 105, "120 - step = 105")
ns.SetInterval(120) ns.EveryStepper:Click()
ok(ns.db.interval == 150, "120 + step = 150")
ns.SetInterval(60)
-- B10: gear is searched with Blizzard's gear sorts after the first answer
local helm = AH.item(7777, "item", "Helm of Sorting")
AH.post(helm, 10000, true)
scan()
scan()
ok(ns.kind[ns.KeyStr(helm)] == "item", "learned that the helm is gear")
local hs = AH.sortsBy[ns.KeyStr(helm)]
ok(hs and hs[1].sortOrder == Enum.AuctionHouseSortOrder.Buyout and hs[2].sortOrder == Enum.AuctionHouseSortOrder.Bid, "gear searched by Buyout then Bid, as Blizzard does")
ok(AH.sortsBy[ns.KeyStr(cloth)][1].sortOrder == Enum.AuctionHouseSortOrder.Price, "commodities still searched by Price")


section("independent review round 1 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
local function st(k) return ns.status[ns.KeyStr(k)] end
local function alerts(name) local n = 0 for _, w in ipairs(M.whispers) do if w.msg:find(name, 1, true) then n = n + 1 end end return n end
-- R1: a second stack of mine at a higher price keeps the line
local tin = AH.item(3576, "commodity", "Tin Bar")
AH.post(tin, 100, "Old", 40) AH.post(tin, 100, true, 10)
scan()
AH.post(tin, 100, "Late", 15)
M.reset_logs() scan()
ok(st(tin).ahead == 15 and alerts("Tin Bar") == 1, "15 ahead and alerted")
local hi = AH.post(tin, 130, true, 10) M.fire("AUCTION_HOUSE_AUCTION_CREATED", hi)
M.reset_logs() M.advance(10) scan()
ok(st(tin).ahead == 15, "posting a dearer stack doesn't reset the line (" .. st(tin).ahead .. ")")
ok(alerts("Tin Bar") == 0, "and doesn't re-alert")
-- R1: cancelling the older of my two same-price stacks keeps the line
local cop = AH.item(2840, "commodity", "Copper Bar")
AH.post(cop, 50, true, 5)
AH.post(cop, 50, "Old", 20)
AH.post(cop, 50, true, 5)
scan()
AH.post(cop, 50, "Late", 8)
M.reset_logs() scan()
ok(st(cop).ahead == 8, "8 ahead")
local it = AH.items[ns.KeyStr(cop)]
for i, a in ipairs(it.auctions) do if a.seller == "me" then table.remove(it.auctions, i) break end end
M.reset_logs() scan()
ok(st(cop).ahead == 8 and alerts("Copper Bar") == 0, "cancelling one of my stacks keeps 8 ahead, no new alert")
-- R1: the client may report my commodity price per stack: a repost is still recognised
M.ownedStackPrice = true ns.db.priceMode = nil  -- a different client: learn again
local lin = AH.item(2996, "commodity", "Bolt of Linen")
AH.post(lin, 70, true, 4) AH.post(lin, 70, "Other", 6)
scan()
AH.post(lin, 70, "Late", 3)
M.reset_logs() scan()
ok(st(lin).ahead == 3, "3 ahead")
AH.cancelMine(lin) AH.post(lin, 70, true, 4)   -- same price, same amount
M.reset_logs() scan()
ok(st(lin).text:find("FIRST"), "cancel + repost of the same amount puts me first (stack price)")
M.ownedStackPrice = nil ns.db.priceMode = nil
-- R3: an undercut after alerted ties sold still alerts
local ir = AH.item(3575, "commodity", "Iron Bar")
AH.post(ir, 200, true, 10) scan()
AH.post(ir, 200, "Late", 10)
M.reset_logs() scan()
ok(alerts("Iron Bar") == 1, "tie alert")
AH.buy(ir, 10) AH.post(ir, 190, "Cheap", 5)
M.reset_logs() scan()
ok(alerts("Iron Bar") == 1 and has(M.whispers, "undercut you", "msg"), "smaller undercut after the ties sold still alerts")
-- R3: switching modes doesn't repeat old alerts or hide a new undercut
local gold = AH.item(3577, "commodity", "Gold Bar")
AH.post(gold, 900, true, 2) scan()
AH.post(gold, 900, "Late", 4)
M.reset_logs() scan()
ok(alerts("Gold Bar") == 1, "tie alert in any mode")
ns.db.alertMode = "undercut" M.reset_logs() scan()
ns.db.alertMode = "any" M.reset_logs() scan()
ok(alerts("Gold Bar") == 0, "switching modes back doesn't repeat the tie alert")
ns.db.alertMode = "undercut"
AH.post(gold, 950, "Pricey", 1)
AH.post(gold, 880, "Cheap", 1)
M.reset_logs() scan()
ok(alerts("Gold Bar") == 1, "undercut mode still alerts for the first real undercut")
ns.db.alertMode = "any"
-- R2: posting during a long scan gets its first check soon after
for i = 1, 12 do local k = AH.item(6000 + i, "commodity", "Filler " .. i) AH.post(k, 100, true, 1) end
ns.StartScan(true) M.advance(2)
ok(ns.IsScanning(), "long scan running")
local mg = AH.item(2453, "commodity", "Mageroyal")
local mgid = AH.post(mg, 300, true, 20) M.fire("AUCTION_HOUSE_AUCTION_CREATED", mgid)
M.advance(40)
ok(ns.track[ns.KeyStr(mg)] ~= nil and not st(mg).text:find("late"), "a post during a scan is checked soon after the scan")
AH.post(mg, 300, "Late", 5)
M.reset_logs() scan()
ok(st(mg).ahead == 5, "and later posters are ahead")
-- R2: a post event with an ID that doesn't match still gets checked
local br = AH.item(2450, "commodity", "Briarthorn")
AH.post(br, 120, true, 5) M.fire("AUCTION_HOUSE_AUCTION_CREATED", 1)
M.advance(10)
ok(ns.track[ns.KeyStr(br)] ~= nil, "new listing found from my auction list after a post")
-- R4 (limit): a seller behind me cancels while a newcomer posts: still seen by name
local ks = AH.item(3820, "commodity", "Stranglekelp")
AH.post(ks, 30, "Behind", 10) AH.post(ks, 30, true, 5) scan()
local it2 = AH.items[ns.KeyStr(ks)]
for i, a in ipairs(it2.auctions) do if a.seller == "Behind" then table.remove(it2.auctions, i) break end end
AH.post(ks, 30, "Newcomer", 10)
M.reset_logs() scan()
ok(st(ks).ahead > 0 and alerts("Stranglekelp") == 1 and st(ks).text:find("some units ahead"), "net-zero swap is still noticed (amount unknown)")
-- R5: gear tie counts listings
local axe = AH.item(8888, "item", "Axe of Counting")
AH.post(axe, 30000, true) scan()
AH.post(axe, 30000, "Stack") AH.post(axe, 30000, "Stack") AH.post(axe, 30000, "Stack")
M.reset_logs() scan()
ok(st(axe).text:find("3 newer listings at your price") and alerts("Axe of Counting") == 0, "gear: 3 newer listings shown, no alert")
-- missing from results: alert once, not each time it drops out
local pe = AH.item(2447, "commodity", "Peacebloom")
AH.post(pe, 50, true, 5) AH.post(pe, 60, "X", 4) scan()
local real = C_AuctionHouse.GetCommoditySearchResultInfo
local hide = true
C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i) local r = real(id, i) if hide and r and r.containsOwnerItem then return nil end return r end
M.reset_logs() scan() local first = alerts("Peacebloom")
hide = false M.reset_logs() scan()
hide = true M.reset_logs() scan()
ok(first == 1 and alerts("Peacebloom") == 0, "dropping out of the results again doesn't re-alert")
C_AuctionHouse.GetCommoditySearchResultInfo = real
-- an empty owned list doesn't wipe saved queue state
local saveOwned = C_AuctionHouse.GetOwnedAuctions
C_AuctionHouse.GetOwnedAuctions = function() return {} end
M.fire("OWNED_AUCTIONS_UPDATED")
ok(ns.track[ns.KeyStr(tin)] ~= nil, "empty owned list keeps the saved baselines")
C_AuctionHouse.GetOwnedAuctions = saveOwned
M.fire("OWNED_AUCTIONS_UPDATED")
ns.db.auto = true ns.RestartTicker()


section("independent review round 2 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- F1: bid-only gear posted on its own can't make MeFirst loop
local staff = AH.item(9100, "item", "Staff of Bidding")
local sid = AH.post(staff, 0, true)       -- 0 = no buyout (bid only)
local q0 = AH.queries
M.fire("AUCTION_HOUSE_AUCTION_CREATED", sid)
M.advance(600)
ok(AH.queries - q0 <= 3, "bid-only gear: at most a couple of searches in 10 minutes (" .. (AH.queries - q0) .. ")")
ok(not ns.needCheck[ns.KeyStr(staff)], "and it stops waiting for a check")
-- F1: a new item that never gets an answer stops after two tries, and timer scans still run
local ghost = AH.item(9101, "commodity", "Ghost Dust")
local gid = AH.post(ghost, 10, true, 1)
AH.silent[ns.KeyStr(ghost)] = true
q0 = AH.queries
M.fire("AUCTION_HOUSE_AUCTION_CREATED", gid)
M.advance(120)
ok(AH.queries - q0 <= 4, "unanswered new item: only a few searches (" .. (AH.queries - q0) .. ")")
AH.silent[ns.KeyStr(ghost)] = nil
ns.db.auto = true ns.RestartTicker()
local o0 = AH.ownedQueries
M.advance(130)
ok(AH.ownedQueries > o0, "timer scans still run afterwards")
ns.db.auto = false ns.RestartTicker() M.advance(60)
-- F2: the first post of an item on the Sell screen is checked from Blizzard's own refresh,
-- even though that refresh arrives before MeFirst's own auction list has the new listing
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
local sage = AH.item(3355, "commodity", "Wild Steelbloom")
AH.post(sage, 400, false, 12)
local sg = AH.post(sage, 400, true, 6)
q0 = AH.queries
M.fire("AUCTION_HOUSE_AUCTION_CREATED", sg)
M.advance(0.2) M.blizzardSearch(sage)      -- Blizzard re-queries right after the post
M.advance(6)
ok(AH.queries == q0, "no MeFirst search on the Sell screen")
ok(ns.status[ns.KeyStr(sage)] and ns.status[ns.KeyStr(sage)].text:find("FIRST") and not ns.needCheck[ns.KeyStr(sage)], "first post of a new item checked from Blizzard's refresh")
AH.post(sage, 400, false, 4)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions)
M.reset_logs() scan()
ok(ns.status[ns.KeyStr(sage)].ahead == 4, "and the line is right afterwards (" .. ns.status[ns.KeyStr(sage)].ahead .. ")")
-- F2: gear posted on the Sell screen: Blizzard searches with level and suffix cleared
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.ItemSell)
local blade = AH.item(9200, "item", "Blade of Levels", 60)
local bl = AH.post(blade, 20000, true)
q0 = AH.queries
M.fire("AUCTION_HOUSE_AUCTION_CREATED", bl)
M.advance(2) M.blizzardSellSearch(blade)
M.advance(6)
ok(AH.queries == q0 and not ns.needCheck[ns.KeyStr(blade)] and ns.status[ns.KeyStr(blade)], "gear post checked from Blizzard's Sell list (level cleared)")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
M.advance(10)
-- F2: rows the client held from before a post are not used for it
local rose = AH.item(3356, "commodity", "Kingsblood")
AH.post(rose, 90, true, 3) scan()
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
AH.cancelMine(rose)
local rs = AH.post(rose, 80, true, 3)
M.fire("AUCTION_HOUSE_AUCTION_CREATED", rs) M.advance(6)
ok(ns.needCheck[ns.KeyStr(rose)], "rows from before the post don't count as its check")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
M.advance(10)
ok(not ns.needCheck[ns.KeyStr(rose)] and ns.status[ns.KeyStr(rose)].text:find("80c"), "checked by a search after leaving the Sell screen")
-- F3: the player shows as "player" in the owners list; MeFirst's split search vs Blizzard's grouped read
local thistle = AH.item(3357, "commodity", "Liferoot")
AH.post(thistle, 300, "Older", 40) AH.post(thistle, 300, true, 20)
scan()
M.reset_logs() M.blizzardSearch(thistle)
ok(not has(M.whispers, "Liferoot", "msg") and ns.status[ns.KeyStr(thistle)].text:find("FIRST"), "\"player\" in the sellers list is not a newcomer")
-- F3: a short sellers list at the first check means names aren't trusted later
M.ownersLimit = 1
local fade = AH.item(3358, "commodity", "Fadeleaf")
AH.post(fade, 70, "A", 5) AH.post(fade, 70, "B", 5) AH.post(fade, 70, true, 5)
scan()
M.ownersLimit = nil
M.reset_logs() scan()
ok(not has(M.whispers, "Fadeleaf", "msg") and ns.status[ns.KeyStr(fade)].text:find("FIRST"), "sellers who were behind me aren't taken for newcomers when the first list was short")
-- F4: a per-unit client: a dearer 2-unit stack whose price equals 2 x mine doesn't reset the line
ns.db.priceMode = nil
local dust = AH.item(3359, "commodity", "Goldthorn")
AH.post(dust, 50, true, 3) AH.post(dust, 50, "Old", 10)
scan()
AH.post(dust, 50, "Late", 15)
M.reset_logs() scan()
ok(ns.status[ns.KeyStr(dust)].ahead == 15, "15 ahead")
local d2 = AH.post(dust, 100, true, 2) M.fire("AUCTION_HOUSE_AUCTION_CREATED", d2)
M.advance(10) scan()
ok(ns.status[ns.KeyStr(dust)].ahead == 15, "a 2-unit stack at 1s doesn't reset the line (" .. ns.status[ns.KeyStr(dust)].ahead .. ")")
ok(ns.db.priceMode == "unit", "learned that this client reports per-unit prices")
-- F5: an empty passive read (Blizzard's Buy list with a level filter) doesn't overwrite the status
local before = ns.status[ns.KeyStr(dust)].text
local it3 = AH.items[ns.KeyStr(dust)]
it3.snap = {}
M.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3359)
ok(ns.status[ns.KeyStr(dust)].text == before, "empty foreign read leaves the status alone")
ns.db.auto = true ns.RestartTicker()


section("independent review round 3 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- #1: a second stack of an item I already sell, posted on the Sell screen, doesn't reset the line later
local mith = AH.item(3860, "commodity", "Mithril Bar")
AH.post(mith, 500, "Old", 10) AH.post(mith, 500, true, 5)
scan()
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
local m2 = AH.post(mith, 500, true, 5)
M.fire("AUCTION_HOUSE_AUCTION_CREATED", m2)
M.advance(0.2) M.blizzardSearch(mith)    -- read before my auction list has the new ID
M.advance(6)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions)
M.advance(100)
AH.post(mith, 500, "Late", 5)
M.reset_logs() scan()
ok(ns.status[ns.KeyStr(mith)].ahead == 5 and has(M.whispers, "Mithril Bar", "msg"), "5 posted later are ahead and alerted (" .. ns.status[ns.KeyStr(mith)].ahead .. ")")
-- #2: Blizzard's gear Sell list mixes variants; only my variant's rows count
local bear = AH.item(9300, "item", "Sword of the Bear", 60)
local monkey = { itemID = 9300, itemLevel = 60, itemSuffix = 7, battlePetSpeciesID = 0 }
AH.items[table.concat({ 9300, 60, 7, 0 }, ":")] = { key = monkey, kind = "item", auctions = {}, link = "|cffffffff|Hitem:9300::::::7::60:::::::|h[Sword of the Monkey]|h|r" }
AH.post(bear, 50000, true)
AH.post(monkey, 30000, false)
scan()
-- the Sell list answer: rows of both variants under the level-cleared key
local zero = { itemID = 9300, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
local mixed = {}
for _, r in ipairs(AH.rowsOf(AH.items[ns.KeyStr(bear)])) do mixed[#mixed + 1] = r r.variant = bear end
for _, r in ipairs(AH.rowsOf(AH.items[table.concat({ 9300, 60, 7, 0 }, ":")])) do mixed[#mixed + 1] = r r.variant = monkey end
local realInfo, realNum = C_AuctionHouse.GetItemSearchResultInfo, C_AuctionHouse.GetNumItemSearchResults
C_AuctionHouse.GetNumItemSearchResults = function(k) if ns.KeyStr(k) == ns.KeyStr(zero) then return #mixed end return realNum(k) end
C_AuctionHouse.GetItemSearchResultInfo = function(k, i)
    if ns.KeyStr(k) ~= ns.KeyStr(zero) then return realInfo(k, i) end
    local r = mixed[i]
    return r and { itemKey = r.variant, quantity = r.qty, buyoutAmount = r.price, auctionID = r.id, owners = r.owners or {}, totalNumberOfOwners = r.nsellers, containsOwnerItem = r.mineQty > 0 }
end
M.reset_logs()
M.fire("ITEM_SEARCH_RESULTS_UPDATED", zero, nil)
ok(not has(M.whispers, "Sword of the Bear", "msg") and ns.status[ns.KeyStr(bear)].ahead == 0, "another variant's cheaper row is not counted")
C_AuctionHouse.GetItemSearchResultInfo, C_AuctionHouse.GetNumItemSearchResults = realInfo, realNum
-- #3: a post in the same second as the last check still gets checked
local tb = AH.item(3861, "commodity", "Truesilver Bar")
local t1 = AH.post(tb, 900, true, 20) M.fire("AUCTION_HOUSE_AUCTION_CREATED", t1)
for _ = 1, 100 do M.advance(0.1) if ns.track[ns.KeyStr(tb)] then break end end
local t2 = AH.post(tb, 900, true, 20) M.fire("AUCTION_HOUSE_AUCTION_CREATED", t2)
M.advance(10)
ok(ns.track[ns.KeyStr(tb)] and ns.track[ns.KeyStr(tb)].myAt == 40, "a second post right after a check is checked too (" .. tostring(ns.track[ns.KeyStr(tb)] and ns.track[ns.KeyStr(tb)].myAt) .. ")")
-- price mode is never learned from an answer that was on its way during a post
ns.db.priceMode = nil
local sk2 = AH.item(3862, "commodity", "Thorium Bar")
AH.post(sk2, 100, true, 1) scan()
AH.snap(AH.items[ns.KeyStr(sk2)])
local sb = AH.post(sk2, 200, true, 2) M.fire("AUCTION_HOUSE_AUCTION_CREATED", sb)
M.advance(0.1) M.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 3862)
M.advance(5)
ok(ns.db.priceMode ~= "stack", "a stale answer doesn't teach per-stack prices")
ns.db.priceMode = nil
ns.db.auto = true ns.RestartTicker()


section("independent review round 4 fix")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- cancel + repost of the same amount, read from Blizzard's Sell list before my auction list catches up
local rune = AH.item(3863, "commodity", "Elemental Earth")
AH.post(rune, 300, "Oldie", 40)
local rx = AH.post(rune, 300, true, 20)
scan()
AH.post(rune, 300, "Late", 6)
M.reset_logs() scan()
ok(ns.status[ns.KeyStr(rune)].ahead == 6, "6 ahead before the repost")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesSell)
M.advance(math.ceil(M.T) + 0.9 - M.T)
local itr = AH.items[ns.KeyStr(rune)]
for i, a in ipairs(itr.auctions) do if a.id == rx then table.remove(itr.auctions, i) break end end
local ry = AH.post(rune, 300, true, 20) M.fire("AUCTION_HOUSE_AUCTION_CREATED", ry)
M.advance(0.2) M.blizzardSearch(rune)
M.advance(10)
ok(ns.status[ns.KeyStr(rune)].text:find("FIRST") and ns.track[ns.KeyStr(rune)].base == 46, "repost seen once my auction list catches up (base " .. ns.track[ns.KeyStr(rune)].base .. ")")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Auctions)
AH.post(rune, 300, "Later", 5)
M.reset_logs() scan()
ok(ns.status[ns.KeyStr(rune)].ahead == 5, "a newcomer after the repost is 5 ahead, not 11 (" .. ns.status[ns.KeyStr(rune)].ahead .. ")")
ns.db.auto = true ns.RestartTicker()


section("1.3.0: my other characters never count")
ns.db.auto = false ns.RestartTicker() M.advance(30)
local function stx(k) return ns.status[ns.KeyStr(k)] end
local function alertsFor(name) local n = 0 for _, w in ipairs(M.whispers) do if w.msg:find(name, 1, true) then n = n + 1 end end return n end
ok(MeFirstDB.chars and MeFirstDB.chars["guid:Player-1-00000001"] == "Thrumgar", "this character is remembered at login, by name alone")
MeFirstDB.chars["Grunthilda"] = true                         -- an alt on this account logged in before
local herb = AH.item(7001, "commodity", "Swiftthistle")
AH.post(herb, 100, "Old", 10) AH.post(herb, 100, true, 10)
scan()
AH.post(herb, 100, "Grunthilda", 8)                          -- my alt posts after me at my price
M.reset_logs() scan()
ok(stx(herb).ahead == 0 and alertsFor("Swiftthistle") == 0, "my alt posting after me isn't ahead (" .. stx(herb).ahead .. ")")
AH.post(herb, 90, "Grunthilda", 5)                           -- and cheaper, alone in its row
M.reset_logs() scan()
ok(stx(herb).ahead == 0 and alertsFor("Swiftthistle") == 0, "my alt's cheaper row isn't competition")
AH.post(herb, 100, "Stranger", 4)
M.reset_logs() scan()
ok(stx(herb).ahead == 4 and alertsFor("Swiftthistle") == 1, "a real newcomer is still caught (4 ahead)")
-- a character on another WoW account, typed in
M.slash("alt zuljin")
ok(ns.IsMyChar("Zuljin"), "/mf alt adds a character")
local bloom = AH.item(7002, "commodity", "Mountain Silversage")
AH.post(bloom, 500, true, 5) scan()
AH.post(bloom, 450, "Zuljin", 5)
M.reset_logs() scan()
ok(stx(bloom).ahead == 0 and alertsFor("Silversage") == 0, "a typed-in character's cheaper listing isn't competition")
M.slash("alt remove Zuljin")
ok(not ns.IsMyChar("Zuljin"), "/mf alt remove")
M.reset_logs() scan()
ok(stx(bloom).ahead == 5 and alertsFor("Silversage") == 1, "removed again: now it counts")
-- the client marks a row as my account's with no names listed
M.ownersLimit = 0
local ore2 = AH.item(7003, "commodity", "Dark Iron Ore")
AH.post(ore2, 700, true, 2) scan()
AH.post(ore2, 650, "Grunthilda", 3)
local realC = C_AuctionHouse.GetCommoditySearchResultInfo
C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i)
    local r = realC(id, i)
    if r and id == 7003 and r.unitPrice == 650 then r.containsAccountItem = true end
    return r
end
M.reset_logs() scan()
ok(stx(ore2).ahead == 0, "a single-seller row the client marks as my account's isn't competition")
C_AuctionHouse.GetCommoditySearchResultInfo = realC
M.ownersLimit = nil
-- a mixed row (my alt and a stranger at one price) still counts: the client doesn't split units by seller
local mix = AH.item(7004, "commodity", "Arthas' Tears")
AH.post(mix, 300, true, 2) scan()
AH.post(mix, 250, "Grunthilda", 3) AH.post(mix, 250, "Stranger2", 1)
M.reset_logs() scan()
ok(stx(mix).ahead == 4, "mixed row counts in full (documented limit)")
-- gear: my alt's listing at my price isn't a newer listing
local ring = AH.item(7005, "item", "Ring of Alts")
AH.post(ring, 9000, true) scan()
AH.post(ring, 9000, "Grunthilda")
M.reset_logs() scan()
ok(not stx(ring).text:find("newer"), "gear: my alt at my price isn't shown as newer (" .. stx(ring).text .. ")")

section("1.3.0: works alongside other auction addons")
-- another addon hides Blizzard's window: MeFirst still knows the AH is open
M.closeAH() M.advance(2)
M.fire("AUCTION_HOUSE_SHOW")                 -- the event, but Blizzard's frame stays hidden
M.advance(1)
ok(not ns.tab:IsShown(), "no tab without Blizzard's window")
ok(ns.AHOpen() and ns.main:IsShown(), "AH counts as open with Blizzard's window hidden; MeFirst window shown")
ok(ns.main.canMove == true, "window keeps its own spot when Blizzard's window is hidden")
local q0 = AH.queries
scan()
ok(AH.queries > q0, "scans run with another addon's AH window")
AuctionHouseFrame._shown = true
-- another addon searching: MeFirst waits for it
C_AuctionHouse.SendSearchQuery(ns.owned[ns.KeyStr(herb)].itemKey, {}, true)   -- e.g. Auctionator's search
local t0, q1 = M.T, AH.queries
ns.StartScan(true)
M.advance(4.5)
ok(AH.queries == q1, "no MeFirst search within 5 s of another addon's search")
M.advance(30)
ok(AH.queries > q1, "MeFirst searches again afterwards")
-- spacing: never within 5 s of a foreign search even mid-scan
local times = {}
local realSend = C_AuctionHouse.SendSearchQuery
ns.StartScan(true) M.advance(3)
C_AuctionHouse.SendSearchQuery(ns.owned[ns.KeyStr(herb)].itemKey, {}, true)
local foreignAt = M.T
local before = AH.queries
M.advance(4.9)
ok(AH.queries == before, "mid-scan: MeFirst pauses for another addon's search")
for _ = 1, 400 do if not ns.IsScanning() then break end M.advance(1) end
-- /mf already taken by another addon
SlashCmdList.OTHERADDON = function() end
_G.SLASH_OTHERADDON1 = "/mf"
ns.shortSlash = false SLASH_MEFIRST2 = nil
ok(ns.ClaimShortSlash() == false and SLASH_MEFIRST2 == nil, "/mf left to the addon that has it")
ok(ns.Slash() == "/mefirst", "MeFirst then points to /mefirst")
SlashCmdList.OTHERADDON = nil _G.SLASH_OTHERADDON1 = nil
ok(ns.ClaimShortSlash() == true and SLASH_MEFIRST2 == "/mf", "/mf claimed when free")

section("1.3.0: repost to be first")
-- the item's line on the Auctions page, when a click on it leads somewhere right now
local function lineButton(key)
    if not ns.main:IsShown() then ns.ShowMain() end
    ns.GoTo("auctions")
    for _, r in ipairs(ns.main.rows) do if r.key == key and r:IsShown() and r.ready then return r end end
end
local iron = AH.item(7100, "commodity", "Iron Ore")
AH.post(iron, 200, true, 10) scan()
AH.post(iron, 190, "Under", 6)
M.giveBag(iron, 25)
M.reset_logs() scan()
local ik = ns.KeyStr(iron)
ok(stx(iron).ahead == 6 and stx(iron).front == 190, "6 ahead, front 1s 90c")
local rb = lineButton(ik)
ok(rb and rb.act:GetText() == "Repost", "the line says Repost")
rb:Click()
local P = ns.repost
ok(P:IsShown() and P:Mode() == "post", "panel opens ready to post from the bags")
ok(P.qty == 10 and P.have == 25, "quantity defaults to my listing's size (" .. tostring(P.qty) .. ")")
ok(P.action:GetText():find("Post 10 at 1s 90c", 1, true) and P.action:IsEnabled(), "button: Post 10 at the front price")
ok(P.info:GetText():find("Deposit", 1, true), "deposit shown")
P.plus:Click() ok(P.qty == 11, "quantity +")
P.all:Click() ok(P.qty == 25, "All")
P.minus:Click() P.minus:Click() ok(P.qty == 23, "quantity -")
P:SetQty(10)
P.action:Click()
ok(#M.posts == 1 and M.posts[1].qty == 10 and M.posts[1].price == 190 and M.posts[1].duration == 2, "one click posted 10 at 1s 90c for 24 hours")
ok(not P:IsShown(), "panel closes after posting")
M.reset_logs() M.advance(10) scan()
ok(stx(iron).text:find("FIRST"), "back in front after the repost")
-- 1 copper under
ns.db.repostPrice = "under"
AH.post(iron, 185, "Under2", 2)
scan()
lineButton(ik):Click()
ok(P.action:GetText():find("1s 84c", 1, true), "1 copper under the front")
ns.db.repostPrice = "match"
P:Refresh()
-- the game asks for confirmation
M.needsConfirm = true
P.action:Click()
ok(#M.posts == 1 and P.action:GetText() == "Confirm: post 10 at 1s 85c", "needs confirmation: second click asked for")
ok(M.popupsHidden[#M.popupsHidden] == "AUCTION_HOUSE_POST_WARNING", "Blizzard's popup closed (it can't confirm MeFirst's post)")
M.needsConfirm = nil
P.action:Click()
ok(#M.posts == 2 and #M.confirms == 1 and M.posts[2].price == 185, "second click confirmed the post at 1s 85c")
M.advance(10)
-- price older than a minute: no posting until rechecked
AH.post(iron, 180, "Under3", 1)
scan()
M.advance(70)
local q2 = AH.queries
lineButton(ik):Click()
ok(not P.action:IsEnabled() and P.warn:GetText():find("Checking"), "stale price: Post waits for a fresh check")
for _ = 1, 30 do M.advance(1) end
ok(AH.queries > q2 and P.action:IsEnabled(), "after the check it can post")
-- below half my price: warning
AH.post(iron, 80, "Dumper", 1)
scan() lineButton(ik):Click()
ok(P.warn:GetText():find("under half"), "warning when the front is under half my price")
P:Done()
-- AH closed: nothing can be posted
M.closeAH()
ns.ShowRepost(ik)
ok(not P.action:IsEnabled(), "AH closed: Post disabled")
P:Done()
M.openAH() M.advance(30)

-- none in the bags: cancel, then post again when it's back from the mail
local gold2 = AH.item(7101, "commodity", "Gold Ore")
local myGold = AH.post(gold2, 400, true, 6) scan()
AH.post(gold2, 380, "Rival", 3)
M.reset_logs() scan()
local gk = ns.KeyStr(gold2)
lineButton(gk):Click()
ok(P:Mode() == "cancel" and P.action:GetText() == "Cancel my listing", "no bags: offers to cancel")
ok(P.info:GetText():find("loses the deposit", 1, true) and P.info:GetText():find("up to an hour", 1, true), "explains the deposit and the mail delay")
P.action:Click()
ok(#M.cancels == 1 and M.cancels[1] == myGold, "one click cancelled my listing")
ok(ns.waiting[gk], "remembered as waiting for the mail")
M.advance(10) scan()
ok(stx(gold2) and stx(gold2).waiting and stx(gold2).text:find("waiting"), "line shows it's waiting for the mail")
ok(not lineButton(gk), "no button while it's still in the mail")
M.collectMail()
M.advance(1)
local pb = lineButton(gk)
ok(pb and pb.act:GetText() == "Post", "Post button once it's back in the bags")
pb:Click()
for _ = 1, 30 do M.advance(1) if P.action:IsEnabled() then break end end
ok(P:Mode() == "post" and P.action:GetText():find("Post 6 at 3s 80c", 1, true), "posts all 6 at the front price")
P.action:Click()
M.advance(10) scan()
ok(not ns.waiting[gk] and stx(gold2).text:find("FIRST"), "posted again and first")
ok(MeFirstDB.waiting["Player-1-00000001"] == ns.waiting, "waiting list is saved per character")

-- gear: one listing per click with PostItem
local cloak = AH.item(7102, "item", "Cloak of Reposting", 40)
AH.post(cloak, 30000, true) scan()
AH.post(cloak, 28000, "Rival")
M.giveBag(cloak, 1)
M.reset_logs() scan()
lineButton(ns.KeyStr(cloak)):Click()
ok(P:Mode() == "post" and not P.minus._parent:IsShown(), "gear: no quantity picker")
P.action:Click()
ok(M.posts[#M.posts].price == 28000 and M.posts[#M.posts].qty == 1, "gear posted one listing at the front")
M.advance(10)

-- a cancelled item that never comes back is forgotten after 7 days, or with Forget
local silver = AH.item(7103, "commodity", "Silver Ore")
AH.post(silver, 100, true, 1) scan()
AH.post(silver, 90, "R", 1) scan()
lineButton(ns.KeyStr(silver)):Click() P.action:Click()
M.advance(5)
ns.ShowRepost(ns.KeyStr(silver))
ok(P:Mode() == "waiting" and P.forget:IsShown(), "waiting item can be forgotten")
P.forget:Click()
ok(not ns.waiting[ns.KeyStr(silver)], "Forget")
ns.db.auto = true ns.RestartTicker()


section("1.3.0 review round 1 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- Forever: the realm label is made up per client, so names match without it;
-- the whole two-part name must match, though
MeFirstDB.chars["guid:alt1"] = "Zug Ironhide"
local lin2 = AH.item(7200, "commodity", "Heavy Leather")
AH.post(lin2, 300, true, 20) scan()
AH.post(lin2, 250, "Zug Ashby", 5)
M.reset_logs() scan()
ok(stx(lin2).ahead == 5 and alertsFor("Heavy Leather") == 1, "a stranger Zug Ashby isn't my Zug Ironhide")
AH.post(lin2, 240, "Zug Ironhide-CAMWOWUS2Realm10RPPvP", 2)
M.reset_logs() scan()
ok(stx(lin2).ahead == 5, "my Zug Ironhide with another client's realm label doesn't count")
MeFirstDB.chars["guid:alt1"] = nil
-- which listing to cancel when the price style isn't known yet
M.ownedStackPrice = true ns.db.priceMode = nil
local felt = AH.item(7201, "commodity", "Rugged Leather")
local front = AH.post(felt, 300, true, 20) local dear = AH.post(felt, 400, true, 5)
scan()
AH.post(felt, 250, "Rival", 3) scan()
ns.db.priceMode = nil
ok(ns.FrontAuction(ns.KeyStr(felt)) == front, "the front stack, not the dearer one, with prices per stack")
M.ownedStackPrice = nil ns.db.priceMode = nil
local hide = AH.item(7202, "commodity", "Thick Leather")
local hfront = AH.post(hide, 50, true, 2) AH.post(hide, 100, true, 2)   -- a 2-stack at 1s: is 1s per unit, or 2 x 50c? ambiguous
scan() AH.post(hide, 40, "Rival", 1) scan()
ns.db.priceMode = nil
ok(ns.FrontAuction(ns.KeyStr(hide)) == nil, "ambiguous: nothing is picked to cancel")
lineButton(ns.KeyStr(hide)):Click()
ok(P:Mode() == "cancel" and not P.action:IsEnabled() and P.info:GetText():find("Auctions tab", 1, true), "Cancel disabled with an explanation")
P:Done()
-- the cancelled auction still listed for a moment: the waiting line stays
local wool2 = AH.item(7203, "commodity", "Mageweave Cloth")
local wid = AH.post(wool2, 600, true, 4) scan()
AH.post(wool2, 550, "Rival", 2) scan()
lineButton(ns.KeyStr(wool2)):Click() P.action:Click()
local wk2 = ns.KeyStr(wool2)
ok(ns.waiting[wk2] and ns.waiting[wk2].cancelledID == wid, "waiting remembers which auction was cancelled")
local saveOA = C_AuctionHouse.GetOwnedAuctions
C_AuctionHouse.GetOwnedAuctions = function()
    local t = saveOA()
    t[#t + 1] = { auctionID = wid, itemKey = AH.items[wk2].key, itemLink = AH.items[wk2].link, status = 0, quantity = 4, buyoutAmount = 600 }
    return t
end
M.fire("OWNED_AUCTIONS_UPDATED")
ok(ns.waiting[wk2], "an auction list that still shows the cancelled one doesn't drop the waiting line")
C_AuctionHouse.GetOwnedAuctions = saveOA
M.fire("OWNED_AUCTIONS_UPDATED")
ok(ns.owned[wk2] and ns.owned[wk2].waiting, "then it's shown as waiting")
-- Post doesn't clear the waiting line until the new auction is really there
M.collectMail() M.advance(1)
scan()
lineButton(wk2):Click()
for _ = 1, 30 do M.advance(1) if P.action:IsEnabled() then break end end
local realPC = C_AuctionHouse.PostCommodity
C_AuctionHouse.PostCommodity = function(...) M.restrictedThisClick = 1 return false end   -- the post fails server-side
P.action:Click()
C_AuctionHouse.PostCommodity = realPC
M.advance(10) M.fire("OWNED_AUCTIONS_UPDATED")
ok(ns.waiting[wk2], "a post that didn't happen leaves the waiting line in place")
lineButton(wk2):Click()
for _ = 1, 30 do M.advance(1) if P.action:IsEnabled() then break end end
P.action:Click()
M.advance(10) scan()
ok(not ns.waiting[wk2], "cleared once the new auction is listed")
-- the repost panel's price check waits for a running scan
local cot = AH.item(7204, "commodity", "Runecloth")
AH.post(cot, 700, true, 3) M.giveBag(cot, 5) scan()
AH.post(cot, 650, "Rival", 1) scan()
M.advance(70)
ns.StartScan(true) M.advance(1.5)
ok(ns.IsScanning(), "scan running")
ns.ShowRepost(ns.KeyStr(cot))
ok(not P.action:IsEnabled(), "price too old: waits")
for _ = 1, 120 do M.advance(1) if P.action:IsEnabled() then break end end
ok(P.action:IsEnabled(), "after the scan the item is checked and Post is ready")
-- a confirmation is only good for a short while and for the same item
M.needsConfirm = true
P.action:Click()
ok(P.action:GetText():find("Confirm: post", 1, true), "confirmation asked")
M.needsConfirm = nil
M.advance(36)
ok(P:Mode() == "post" and P.warn:GetText():find("waited too long", 1, true), "a confirmation older than 30 s isn't used, and the page says so")
P:Done()
ns.db.auto = true ns.RestartTicker()


section("1.3.0 review round 2 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- Repost's own cancel-and-repost of the same amount, price style not learned yet
ns.db.priceMode = nil
local ess = AH.item(7300, "commodity", "Essence of Earth")
AH.post(ess, 400, "Oldie", 10) AH.post(ess, 400, true, 10) scan()
AH.post(ess, 400, "Late", 4)
scan()
ok(stx(ess).ahead == 4, "4 ahead")
lineButton(ns.KeyStr(ess)):Click() P.action:Click()          -- cancel (none in bags)
M.advance(10) M.collectMail() M.advance(2)
ns.db.priceMode = nil
lineButton(ns.KeyStr(ess)):Click()
for _ = 1, 40 do M.advance(1) if P.action:IsEnabled() then break end end
P.action:Click()                                              -- post the same 10 at 4s
M.advance(10) scan()
ok(stx(ess).text:find("FIRST"), "the panel's own repost puts me first even before the price style is learned (" .. stx(ess).text .. ")")
-- a Repost price check isn't answered from old rows the client still holds
local fire2 = AH.item(7301, "commodity", "Elemental Fire")
AH.post(fire2, 190, true, 10) M.giveBag(fire2, 10) scan()
AH.post(fire2, 180, "Rival", 2) scan()
M.advance(90)
AH.post(fire2, 120, "Dumper", 100)                            -- the real front drops; the client hasn't searched since
ns.StartScan(true) M.advance(1.5)
ns.ShowRepost(ns.KeyStr(fire2))
M.fire("OWNED_AUCTIONS_UPDATED")                              -- e.g. Blizzard's Auctions tab refreshes my list
ok(not P.action:IsEnabled(), "old held rows don't make the panel's price count as fresh")
for _ = 1, 120 do M.advance(1) if P.action:IsEnabled() then break end end
ok(P.action:GetText():find("1s 20c", 1, true), "after a real search it posts at the true front (" .. P.action:GetText() .. ")")
P:Done()
-- a typed character is kept by its name alone
MeFirstDB.alts = {}
M.slash("alt zug ironhide-Realm9")
ok(MeFirstDB.alts[1] == "Zug Ironhide", "typed alt saved as the two-part name (" .. tostring(MeFirstDB.alts[1]) .. ")")
ok(ns.IsMyChar("Zug Ironhide-Anything") and ns.IsMyChar("zug ironhide") and not ns.IsMyChar("Zug Ashby"), "matches the whole name, any realm label")
ok(ns.IsMyChar("Zug"), "a first name alone (surname left off by the game) still matches")
M.slash("alt remove zug ironhide")
ok(#MeFirstDB.alts == 0, "remove by the two-part name")
MeFirstDB.alts = {}
ns.db.auto = true ns.RestartTicker()


section("1.3.0 review round 3 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
MeFirstDB.alts = {}
M.slash("alt Zug Ironhide-Azjol-Nerub")
ok(ns.IsMyChar("Zug Ironhide-AzjolNerub") and MeFirstDB.alts[1] == "Zug Ironhide", "hyphenated label dropped whole (" .. tostring(MeFirstDB.alts[1]) .. ")")
MeFirstDB.alts = {}
-- gear: older exact-key rows don't overwrite a fresher Sell-list reading
local bear = AH.item(7400, "item", "Sword of the Bear", 50)
AH.post(bear, 50000, true) scan()
AH.post(bear, 40000, "Rival")                                   -- undercut, no search since
M.advance(200)
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.ItemSell)
M.giveBag(bear, 1)
local nb = AH.post(bear, 50000, true) M.fire("AUCTION_HOUSE_AUCTION_CREATED", nb)
M.advance(0.2) M.blizzardSellSearch(bear)                     -- fresh rows, under the level-cleared key
ok(stx(bear).ahead == 1, "Sell-list read: 1 listing ahead")
M.advance(6)                                                   -- my auction list refreshes; old exact-key rows are still held
ok(stx(bear).ahead == 1, "old exact-key rows don't overwrite it (" .. stx(bear).text .. ")")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
ns.db.auto = true ns.RestartTicker()

section("1.3.1: WoW Forever name rules")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- saved names from 1.3.0 move to the name alone
MeFirstDB.alts = { "Zug-Forever", "Saphiraoakhallow-Forever", "Zug-Other" }
MeFirstDB.chars = { ["Grunthilda-Forever"] = true }
MeFirstDB.whisperTarget = "Thrall-Stormrage"
ns.MigrateNames()
ok(#MeFirstDB.alts == 2 and MeFirstDB.alts[1] == "Zug" and MeFirstDB.alts[2] == "Saphiraoakhallow", "old typed alts lose their realm, duplicates merged")
ok(MeFirstDB.chars["old:grunthilda"] == "Grunthilda" and ns.IsMyChar("Grunthilda-SomeLabel"), "old remembered characters still count")
ok(MeFirstDB.whisperTarget == "Thrall", "old whisper target loses its realm")
-- typing the surname later upgrades the first-name entry
M.slash("alt zug ironhide")
ok(#MeFirstDB.alts == 2 and MeFirstDB.alts[1] == "Zug Ironhide", "first name upgraded to the full name (" .. table.concat(MeFirstDB.alts, ", ") .. ")")
MeFirstDB.alts = {} MeFirstDB.chars = {}
-- my own two-part name, given as UnitName's second value
M.meSecond = "Spiritbane"
ok(ns.MyName() == "Thrumgar Spiritbane", "my name includes the surname (" .. tostring(ns.MyName()) .. ")")
ok(ns.IsMe("Thrumgar Spiritbane-CAMWOWUS2Realm9RPPvP") and ns.IsMe("player") and not ns.IsMe("Thrumgar Ashby"), "IsMe by the whole name, any realm label")
ns.RememberMe()
ok(MeFirstDB.chars["guid:Player-1-00000001"] == "Thrumgar Spiritbane", "remembered with the surname once it's known")
-- the realm never goes into a whisper; "whisper me" uses my full name
ns.db.whisperTarget = "" ns.db.whisper = true
M.reset_logs() ns.Whisper("hi")
ok(M.whispers[1] and M.whispers[1].to == "Thrumgar Spiritbane", "whisper to myself goes to my full name (" .. tostring(M.whispers[1] and M.whispers[1].to) .. ")")
M.meSecond = nil
-- "No player named" after a whisper: retry once with the spelling the game gave us
ns.db.whisperTarget = "Saphira Oakhallow"
M.fire("CHAT_MSG_WHISPER", "hey", "Saphira Oakhallow-CAMWOWUS2Realm10RPPvP")
M.reset_logs() ns.Whisper("alert")
M.fire("CHAT_MSG_SYSTEM", "No player named 'Saphira Oakhallow' is currently playing.")
ok(#M.whispers == 2 and M.whispers[2].to == "Saphira Oakhallow-CAMWOWUS2Realm10RPPvP", "retried once with the game's own spelling")
M.fire("CHAT_MSG_SYSTEM", "No player named 'Saphira Oakhallow-CAMWOWUS2Realm10RPPvP' is currently playing.")
ok(#M.whispers == 2 and has(M.chat, "aren't online"), "no second retry; says they aren't online")
-- a first name alone that doesn't arrive: explains Forever's two-part names
ns.notFoundSaid = nil ns.rawNames = {}
ns.db.whisperTarget = "Saphira"
M.reset_logs() ns.Whisper("alert")
M.fire("CHAT_MSG_SYSTEM", "No player named 'Saphira' is currently playing.")
ok(#M.whispers == 1 and has(M.chat, "two parts"), "a one-word name that fails gets the two-part hint")
-- other system lines and old whispers are ignored
ns.notFoundSaid = nil
M.reset_logs() ns.Whisper("alert") M.advance(10)
M.fire("CHAT_MSG_SYSTEM", "No player named 'Saphira' is currently playing.")
ok(not has(M.chat, "didn't reach"), "a 'no player' line long after the whisper is ignored")
M.fire("CHAT_MSG_SYSTEM", "You have been awarded 5 honor.")
ok(#M.errors == 0, "other system lines are harmless")
ns.db.whisperTarget = ""
M.target = nil
ns.db.auto = true ns.RestartTicker()

section("1.3.1 review round 1 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
-- s53: a saved first name alone must not hide a stranger with that first name
MeFirstDB.alts = { "Karl" } MeFirstDB.chars = {}
ok(not ns.IsMyChar("Karl Ashby") and ns.IsMyChar("Karl") and ns.IsMyChar("Karl-SomeLabel"), "saved 'Karl' matches 'Karl' only, not 'Karl Ashby'")
MeFirstDB.alts = { "Karl Felgrin" }
ok(ns.IsMyChar("Karl") and not ns.IsMyChar("Karl Ashby"), "saved full name: a first-name-only seller matches, another surname doesn't")
local kr = AH.item(7500, "commodity", "Copper Bar")
AH.post(kr, 100, true, 5) scan()
AH.post(kr, 95, "Karl Ashby", 5)
M.reset_logs() scan()
ok(stx(kr).ahead == 5 and alertsFor("Copper Bar") == 1, "stranger Karl Ashby undercutting is caught (" .. stx(kr).ahead .. ")")
MeFirstDB.alts = {}
-- s54: realm labels and digits never become a surname, and never ""
M.meSecond = "CAMWOWUS2Realm10RPPvP"
ok(ns.MyName() == "Thrumgar", "my own second value with a realm label is skipped (" .. tostring(ns.MyName()) .. ")")
M.meSecond = nil
ns.db.whisperTarget = "" M.reset_logs() ns.Whisper("x")
ok(M.whispers[1] and M.whispers[1].to == "Thrumgar", "self whisper still works")
-- s55: a not-found line for some other spelling (my own /w) doesn't resend an alert
ns.sentWhispers = {} ns.rawNames = {} ns.notFoundSaid = nil
ns.db.whisperTarget = "Zug Ironhide"
M.fire("CHAT_MSG_WHISPER", "hi", "Zug Ironhide-Label9")
M.reset_logs() ns.Whisper("alert")
M.fire("CHAT_MSG_SYSTEM", "No player named 'Zug-Nightfall' is currently playing.")
M.fire("CHAT_MSG_SYSTEM", "No player named 'Zug' is currently playing.")
ok(#M.whispers == 1 and not has(M.chat, "didn't reach"), "only the exact name we whispered counts")
-- a batch to an offline target: each not-found pairs with its own whisper
ns.rawNames = {} ns.sentWhispers = {} ns.notFoundSaid = nil
M.reset_logs() ns.Whisper("a1") ns.Whisper("a2") ns.Whisper("a3")
for _ = 1, 3 do M.fire("CHAT_MSG_SYSTEM", "No player named 'Zug Ironhide' is currently playing.") end
ok(#M.whispers == 3 and #ns.sentWhispers == 0, "three not-found lines use up three whispers, no resends")
ok(#(function() local n = {} for _, l in ipairs(M.chat) do if l:find("didn't reach", 1, true) then n[#n + 1] = l end end return n end)() == 1, "the hint is said once")
ns.db.whisperTarget = ""
-- s56: accented first letters match across case
MeFirstDB.alts = {} M.slash("alt élise morn")
ok(MeFirstDB.alts[1] == "Élise Morn" and ns.IsMyChar("ÉLISE MORN") and ns.IsMyChar("élise morn"), "accented names: one spelling, any case (" .. tostring(MeFirstDB.alts[1]) .. ")")
MeFirstDB.alts = {}
ns.db.auto = true ns.RestartTicker()

section("1.3.1: spam protection")
ns.db.auto = false ns.RestartTicker() M.advance(30)
ns.db.spamGuard, ns.db.spamWait, ns.db.whisper, ns.db.whisperTarget = true, 60, true, ""
local wool = AH.item(7600, "commodity", "Wool Cloth")
AH.post(wool, 100, true, 10) scan()
-- a batch: three stacks ahead of me, 20 s apart
M.reset_logs()
AH.post(wool, 95, "Batch Poster", 5) scan()
ok(alertsFor("Wool Cloth") == 0 and #M.sounds == 0, "first post ahead: alert held, no sound")
ok(stx(wool).text:find("spam protection", 1, true), "the status line says it's waiting")
M.advance(20) AH.post(wool, 94, "Batch Poster", 5) scan()
M.advance(20) AH.post(wool, 93, "Batch Poster", 5) scan()
ok(alertsFor("Wool Cloth") == 0, "still held while they keep posting")
for _ = 1, 100 do M.advance(1) if alertsFor("Wool Cloth") > 0 then break end end
ok(alertsFor("Wool Cloth") == 1, "one alert once they stopped (" .. alertsFor("Wool Cloth") .. ")")
local w = M.whispers[#M.whispers] and M.whispers[#M.whispers].msg or ""
ok(w:find("15 units ahead", 1, true) and w:find("safe to repost", 1, true) and w:find("1 min", 1, true), "says how many and that it's safe (" .. w .. ")")
ok(w:find("3 times", 1, true), "says it happened several times")
ok(not ns.held[ns.KeyStr(wool)], "nothing left held")
M.advance(120) M.reset_logs() scan()
ok(alertsFor("Wool Cloth") == 0, "no repeat for the same batch")
-- the held alert is dropped if I'm first again before they stop
local silk = AH.item(7601, "commodity", "Silk Cloth")
AH.post(silk, 100, true, 10) scan()
M.reset_logs()
AH.post(silk, 90, "Batch Poster", 3) scan()
AH.buy(silk, 3) M.advance(70)
for _ = 1, 20 do M.advance(1) end
ok(alertsFor("Silk Cloth") == 0 and not ns.held[ns.KeyStr(silk)], "they sold out before it went quiet: nothing to say")
-- a 1-second wait
ns.SetSpamWait(1)
local mage = AH.item(7602, "commodity", "Mageweave Cloth")
AH.post(mage, 100, true, 10) scan()
M.reset_logs()
AH.post(mage, 90, "Batch Poster", 2) scan()
for _ = 1, 20 do M.advance(1) if alertsFor("Mageweave Cloth") > 0 then break end end
ok(alertsFor("Mageweave Cloth") == 1 and M.whispers[#M.whispers].msg:find("for 1 s", 1, true), "a 1 second wait works")
-- the auction house closes while an alert is held: it goes out at once
ns.SetSpamWait(60)
local rune = AH.item(7603, "commodity", "Runecloth")
AH.post(rune, 100, true, 10) scan()
M.reset_logs()
AH.post(rune, 90, "Batch Poster", 4) scan()
ok(alertsFor("Runecloth") == 0, "held")
M.closeAH()
ok(alertsFor("Runecloth") == 1 and M.whispers[#M.whispers].msg:find("closed", 1, true), "released when the auction house closes")
M.openAH() M.advance(30)
-- the test alert is never held; spam protection off sends at once
M.reset_logs() ns.TestAlert()
ok(#M.whispers == 1, "Test alert isn't held")
-- settings and the command
ok(ns.SetSpamWait(0) == 1 and ns.SetSpamWait(99999) == 3600, "wait kept between 1 s and 1 hour")
M.slash("spam 45") ok(ns.db.spamGuard and ns.db.spamWait == 45, "/mf spam 45")
M.slash("spam off") ok(not ns.db.spamGuard, "/mf spam off")
M.slash("spam nonsense") ok(has(M.chat, "/mf spam 45"), "bad value explains")
ok(ns.WaitText(90) == "1 min 30 s" and ns.WaitText(5) == "5 s", "wait text")
ns.ShowOptions()
local before = ns.SpamWait()
ns.db.spamWait = 9 ns.UpdateOptions()
ns.SpamStepper:Click() ok(ns.SpamWait() == 10, "+ steps by 1 under 10 s (" .. ns.SpamWait() .. ")")
ns.SpamStepper:Click() ok(ns.SpamWait() == 15, "then by 5")
ns.db.spamWait = before ns.CloseMain()
ns.db.spamGuard = false
ns.db.auto = true ns.RestartTicker()

section("1.3.1: setup for people already using MeFirst")
ns.setup:Hide()
ns.db.setupDone, ns.db.setupOffered, ns.db.guideSeen = false, nil, true
M.reset_logs() M.fire("PLAYER_LOGIN") M.advance(4)
ok(not ns.setup:IsShown() and has(M.chat, "walks through every setting") and has(M.chat, "loaded"), "an existing user is offered setup once, not forced (" .. tostring(ns.setup:IsShown()) .. " " .. table.concat(M.chat, " || "):sub(1, 300) .. ")")
M.reset_logs() M.fire("PLAYER_LOGIN") M.advance(4)
ok(not has(M.chat, "walks through every setting"), "only once")
M.slash("setup") ok(ns.setup:IsShown() and ns.setup.step == 1, "/mf setup opens it")
M.reset_logs() ns.setup.skip:Click()
ok(not ns.setup:IsShown() and ns.db.setupDone and has(M.chat, "Setup skipped"), "Skip closes it and keeps the defaults")
ns.ShowOptions()
local sb
do local _, b = widgets("settings") sb = b["Run setup again"][1] end
sb:Click() ok(ns.setup:IsShown(), "Settings has a Setup button")
ns.setup:Hide()
ns.ResetSettings() ns.db.spamGuard, ns.db.animate = false, false
ok(ns.db.setupDone == true, "reset to defaults doesn't bring setup back")

section("1.3.1 review round 2 fixes")
ns.db.auto = false ns.RestartTicker() M.advance(30)
ns.db.spamGuard, ns.db.spamWait, ns.db.whisper, ns.db.whisperTarget = true, 60, true, ""
-- s60: the held listing sells / is cancelled elsewhere: the hold ends, no checking loop, no false alert
local lin = AH.item(7700, "commodity", "Linen Cloth")
AH.post(lin, 100, true, 10) scan()
M.reset_logs() AH.post(lin, 90, "Batch Poster", 5) scan()
ok(ns.held[ns.KeyStr(lin)], "held")
AH.cancelMine(lin) scan()
local q0 = AH.ownedQueries
M.advance(300)
ok(not ns.held[ns.KeyStr(lin)] and AH.ownedQueries - q0 <= 2, "gone listing: hold dropped, no 5-second loop (" .. (AH.ownedQueries - q0) .. " queries)")
M.closeAH() ok(alertsFor("Linen Cloth") == 0, "and no false alert when the AH closes") M.openAH() M.advance(30)
-- s57: a held listing I cancelled to repost: the hold ends
local wf = AH.item(7701, "commodity", "Wool Bolt")
AH.post(wf, 100, true, 10) scan()
M.reset_logs() AH.post(wf, 90, "Batch Poster", 5) scan()
ns.owned[ns.KeyStr(wf)].waiting = true
M.advance(70)
ok(not ns.held[ns.KeyStr(wf)], "cancelled-to-repost listing: hold dropped")
ns.owned[ns.KeyStr(wf)].waiting = nil
-- s61: on a Buy screen the check can't run: the alert still arrives, with a warning
local bx = AH.item(7702, "commodity", "Bolt of Silk")
AH.post(bx, 100, true, 10) scan()
M.reset_logs() AH.post(bx, 90, "Batch Poster", 5) scan()
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.CommoditiesBuy)
for _ = 1, 120 do M.advance(1) if alertsFor("Bolt of Silk") > 0 then break end end
ok(alertsFor("Bolt of Silk") == 1 and M.whispers[#M.whispers].msg:find("Buy or Sell screen", 1, true), "on a Buy screen the held alert still arrives, saying it couldn't check")
AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
-- s58: /reload with an alert held: it's sent after login, not lost
local rk = AH.item(7703, "commodity", "Bolt of Runecloth")
AH.post(rk, 100, true, 10) scan()
M.reset_logs() AH.post(rk, 90, "Batch Poster", 5) scan()
ok(MeFirstDB.held["Player-1-00000001"][ns.KeyStr(rk)], "the hold is in the saved variables")
M.fire("PLAYER_LOGIN") M.advance(6)
ok(alertsFor("Bolt of Runecloth") == 1 and M.whispers[#M.whispers].msg:find("reloaded", 1, true), "after a reload the held alert goes out")
ok(next(ns.held) == nil, "and nothing is held twice")
ns.db.spamGuard = false
-- s59: a character typed in setup but not added with Enter is added on Next
MeFirstDB.alts = {}
ns.ShowSetup(9) MeFirstSetupAltBox:SetText("zug ironhide") ns.setup.next:Click()
ok(MeFirstDB.alts[1] == "Zug Ironhide", "typed name added when moving on")
ns.setup:Go(9) MeFirstSetupAltBox:SetText("kael sunstrider") ns.setup:Hide()
ok(MeFirstDB.alts[2] == "Kael Sunstrider", "and when closing setup")
MeFirstDB.alts = {}
ns.db.auto = true ns.RestartTicker()

section("1.3.1 review round 3 fix")
ns.db.auto = false ns.RestartTicker() M.advance(30)
ns.db.spamGuard, ns.db.spamWait = true, 60
-- s62: my ONLY listing sells while its alert is held
for _, it in pairs(AH.items) do AH.cancelMine(it.key) end
scan()
local only1 = AH.item(7800, "commodity", "Silk Bolt")
AH.post(only1, 100, true, 10) scan()
M.reset_logs() AH.post(only1, 90, "Batch Poster", 5) scan()
ok(ns.held[ns.KeyStr(only1)], "held")
AH.cancelMine(only1) scan()
local q1 = AH.ownedQueries
M.advance(800)
ok(not ns.held[ns.KeyStr(only1)] and alertsFor("Silk Bolt") == 0 and AH.ownedQueries - q1 <= 2, "my last listing gone: hold dropped, no false alert (" .. (AH.ownedQueries - q1) .. " queries)")
-- an empty list straight after the AH opens doesn't drop a hold by itself
ns.db.spamGuard = false
ns.db.auto = true ns.RestartTicker()

section("1.3.2: item names when the auction list leaves the link out")
ns.db.auto = false ns.RestartTicker() M.advance(30)
M.noOwnedLinks = true
local nm = AH.item(7900, "commodity", "Thorium Bar")
AH.post(nm, 100, true, 10) scan()
ns.ShowMain()
local function lineText()
    for _, l in ipairs(ns.main.rows or {}) do local t = (l.name:GetText() or "") .. " " .. (l.full or "") if t:find("FIRST", 1, true) and (t:find("Thorium", 1, true) or t:find("7900", 1, true)) then return t end end
    return ""
end
ok(ns.owned[ns.KeyStr(nm)].link:find("Thorium Bar", 1, true), "name found without the auction's link (" .. tostring(ns.owned[ns.KeyStr(nm)].link) .. ")")
ok(not lineText():find("^%?"), "no ? on the line")
-- not loaded yet: a placeholder, then the real name when the game sends it
local nm2 = AH.item(7901, "commodity", "Arcanite Bar")
M.uncached[7901] = true
AH.post(nm2, 100, true, 10) scan()
ok(ns.owned[ns.KeyStr(nm2)].link:find("item 7901", 1, true) and M.loadRequests[#M.loadRequests] == 7901, "unloaded item: 'item 7901' and a load request")
M.uncached[7901] = nil
M.fire("GET_ITEM_INFO_RECEIVED", 7901, true)
ok(ns.owned[ns.KeyStr(nm2)].link:find("Arcanite Bar", 1, true), "the name fills in when the game loads it")
M.uncached[7901] = true scan() M.uncached[7901] = nil
ok(ns.owned[ns.KeyStr(nm2)].link:find("Arcanite Bar", 1, true), "a later rescan keeps the name it already had")
M.noOwnedLinks = nil
ns.db.auto = true ns.RestartTicker()

section("1.4.0: the tab on the auction house")
ok(ns.main.box ~= nil and ns.tab.box ~= nil, "drawer and tab have a solid body")
M.closeAH() M.advance(3)
ok(not ns.tab:IsShown() and not ns.main:IsShown(), "AH closed: tab and window gone")
ns.db.attach, ns.db.collapsed = true, true
M.geom(AuctionHouseFrame, 100, 900, 800, 600)           -- AH: x 100-900 of 1920
M.openAH() M.advance(3)
ok(ns.tab:IsShown() and not ns.main:IsShown(), "opens tucked away")
ok(ns.tab._lastPoint[2] == AuctionHouseFrame and ns.tab._lastPoint[3] == "TOPRIGHT", "tab sits on the AH's right edge")
ok(ns.tab.arrow.dir == ">", "arrow points out")
ns.tab:Click()
ok(ns.main:IsShown() and ns.holder._lastPoint[1] == "TOPLEFT" and ns.holder._lastPoint[2] == AuctionHouseFrame and ns.holder._lastPoint[3] == "TOPRIGHT" and ns.main._lastPoint[4] == 0, "drawer opens right beside the AH")
ok(ns.tab.arrow.dir == "<" and ns.main.canMove == false, "arrow points back; window fixed in place")
-- remembered across visits; Escape doesn't count as tucking away
MeFirstEscape:Hide()                                     -- what Escape does
ok(ns.tab.arrow.dir == ">" and ns.db.collapsed == false, "Escape hides it without changing what's remembered")
M.closeAH() M.advance(2) M.openAH() M.advance(2)
ok(ns.main:IsShown(), "left open: opens again next visit")
ns.main.close:Click()
ok(not ns.main:IsShown() and ns.tab:IsShown() and ns.db.collapsed, "X tucks it away, the tab stays")
M.closeAH() M.advance(2) M.openAH() M.advance(2)
ok(not ns.main:IsShown() and ns.tab:IsShown(), "left tucked away: stays so next visit")
M.slash("") ok(ns.main:IsShown() and not ns.db.collapsed, "/mf opens it")
M.slash("") ok(not ns.main:IsShown() and ns.db.collapsed, "/mf again tucks it away")
-- the red count, updated while tucked away
ns.db.auto = false ns.RestartTicker() M.advance(30) scan()
local before = ns.tab.behind
local tb = AH.item(7970, "commodity", "Felcloth")
AH.post(tb, 100, true, 5) scan()
ok(ns.tab.behind == before, "first in line: not counted")
AH.post(tb, 90, "Undercutter", 3) scan()
ok(ns.tab.behind == before + 1 and ns.tab.count:GetText():find(tostring(before + 1), 1, true), "someone ahead: counted on the closed tab")
ns.tab._scripts.OnEnter(ns.tab) ns.tab._scripts.OnLeave(ns.tab)
AH.buy(tb, 3) scan()
ok(ns.tab.behind == before, "first again: count drops")
-- no room on the right: opens over the auction house
M.geom(AuctionHouseFrame, 1000, 900, 800, 600)
ns.tab:Click()
ok(ns.holder._lastPoint[1] == "TOPRIGHT" and ns.holder._lastPoint[3] == "TOPRIGHT" and ns.tab.side == "left", "no room on the right: opens to the left")
ns.tab:Click()
-- a scaled AH window is measured in screen units (1000-1800 at 0.5 is 500-900)
AuctionHouseFrame._scale = 0.5 ns.PlaceMain()
ok(ns.tab.side == "right", "AH scale taken into account")
AuctionHouseFrame._scale = nil
M.geom(AuctionHouseFrame, 100, 900, 800, 600)
-- the setting: off gives a floating window at once, on brings the tab back
ns.db.attach = false ns.DockChanged()
ok(not ns.tab:IsShown() and ns.main:IsShown() and ns.main.canMove, "tab off: a window you can drag")
ns.main.close:Click()
ok(not ns.main:IsShown(), "closing the floating window works") ns.db.collapsed = true
ns.db.attach = true ns.DockChanged()
ok(ns.tab:IsShown() and not ns.main:IsShown(), "tab on again")
-- Blizzard's window shows up after the event (first visit, still loading)
M.closeAH() M.advance(2)
M.fire("AUCTION_HOUSE_SHOW")
ok(not ns.main:IsShown() and not ns.tab:IsShown(), "waits a moment for the AH window")
AuctionHouseFrame:Show() M.advance(0.4)
ok(ns.tab:IsShown() and not ns.main:IsShown(), "then the tab appears, no floating window")
-- another addon hides and shows Blizzard's window mid-visit
M.advance(3) AuctionHouseFrame:Hide() M.advance(3)
ok(not ns.tab:IsShown() and not ns.main:IsShown(), "AH window hidden by another addon: tab goes too")
AuctionHouseFrame:Show() M.advance(3)
ok(ns.tab:IsShown(), "and comes back with it")
-- closing within the first moments leaves nothing behind
M.closeAH() M.openAH() M.closeAH() M.advance(3)
ok(not ns.tab:IsShown() and not ns.main:IsShown(), "quick open and close leaves nothing on screen")
-- review round 1 --
-- s71: another addon hides Blizzard's window just after opening, at any moment: float
ns.db.collapsed = true
for _, d in ipairs({ 0, 0.05, 0.15, 0.25, 0.5, 1.4 }) do
    M.openAH() if d > 0 then M.advance(d) end AuctionHouseFrame:Hide() M.advance(3)
    ok(ns.main:IsShown() and ns.main.canMove and not ns.tab:IsShown(), "AH window replaced " .. d .. " s after opening: MeFirst floats")
    M.closeAH() M.advance(3)
end
-- s72: that addon replaces the window's own OnHide script
M.openAH() M.advance(3)
AuctionHouseFrame:SetScript("OnHide", nil)
AuctionHouseFrame:Hide() M.advance(1)
ok(not ns.tab:IsShown(), "still notices the window going away")
AuctionHouseFrame:Show() M.advance(1)
ok(ns.tab:IsShown(), "and coming back")
-- s74: dragging the docked window doesn't overwrite the floating spot
ns.tab:Click()
ns.db.mainPos = { "LEFT", "LEFT", 5, 5 }
ns.main.grip._scripts.OnDragStop(ns.main.grip)
ok(ns.db.mainPos[1] == "LEFT" and ns.db.mainPos[3] == 5, "saved floating position kept")
-- s76: the AH window moves while MeFirst is open
M.geom(AuctionHouseFrame, 1100, 900, 800, 600) M.advance(6)
ok(ns.tab.side == "left" and ns.holder._lastPoint[1] == "TOPRIGHT", "AH moved to the screen edge: MeFirst switches side")
M.geom(AuctionHouseFrame, 100, 900, 800, 600) M.advance(6)
ok(ns.tab.side == "right", "and back")
-- the repost page: from the list and back, in the same drawer
AH.post(tb, 100, true, 5) scan() AH.post(tb, 90, "Undercutter", 3) scan()
lineOf = function(k) for _, r in ipairs(ns.main.rows) do if r.key == k and r:IsShown() then return r end end end
ns.GoTo("auctions") lineOf(ns.KeyStr(tb)):Click()
ok(ns.page == "repost" and ns.navs[1].on and not ns.pages.auctions:IsShown(), "clicking an item slides over to its repost page; Auctions stays marked")
ns.repost.back:Click() ok(ns.page == "auctions", "and back to the list")
lineOf(ns.KeyStr(tb)):Click() ns.main.close:Click() ns.tab:Click()
ok(ns.page == "auctions", "reopening starts on the list, not halfway through a repost")
-- s73: a search that gets no answer keeps the red count
local red = ns.tab.behind
local realSend = C_AuctionHouse.SendSearchQuery
C_AuctionHouse.SendSearchQuery = function() end
ns.StartScan(true) M.advance(120)
ok(ns.status[ns.KeyStr(tb)].text:find("no answer", 1, true) and ns.tab.behind == red and red > 0, "no answer: count stays (" .. ns.tab.behind .. ")")
-- s82: posted since, then no answer: the old place in line isn't offered again
M.advance(5)
local np = AH.post(tb, 90, true, 5) M.fire("AUCTION_HOUSE_AUCTION_CREATED", type(np) == "table" and np.id or np)
ns.StartScan(true) M.advance(120)
ok(ns.status[ns.KeyStr(tb)].text:find("no answer", 1, true) and not ns.CanRepost(ns.KeyStr(tb)), "after my own repost, no answer doesn't offer another")
C_AuctionHouse.SendSearchQuery = realSend
scan()
M.closeAH() M.advance(3)
AuctionHouseFrame._geom = nil
ns.db.collapsed = false M.openAH() M.advance(3)

section("1.5.0: motion")
ns.db.animate, ns.db.collapsed, ns.db.attach = true, true, true
M.closeAH() M.advance(3)
M.geom(AuctionHouseFrame, 100, 900, 800, 600)
M.openAH() M.advance(3)
ns.tab:Click()
ok(ns.main:IsShown() and ns.main._lastPoint[4] == -400, "starts fully behind the AH's edge")
M.advance(0.1)
local x1, t1 = ns.main._lastPoint[4], ns.tab._lastPoint[4]
ok(x1 > -400 and x1 < 0 and math.abs((t1 + 2) - (400 + x1)) < 0.01, "slides out, the tab riding on its edge (" .. x1 .. ", " .. t1 .. ")")
M.advance(0.3)
ok(ns.main._lastPoint[4] == 0 and ns.tab._lastPoint[4] == 398 and not MeFirstMotion:IsShown(), "all the way out, and nothing keeps running")
-- turning round halfway
ns.tab:Click() M.advance(0.05) local x2 = ns.main._lastPoint[4]
ok(ns.main:IsShown() and not ns.main.isOpen and x2 < 0, "tucking away")
ns.tab:Click() M.advance(0.05)
ok(ns.main.isOpen and ns.main._lastPoint[4] > x2 - 200, "clicked again: turns round from where it is")
M.advance(0.4) ok(ns.main:IsShown() and ns.main._lastPoint[4] == 0, "and ends open")
MeFirstEscape:Hide() M.advance(0.05) ok(ns.main:IsShown(), "Escape slides it away too")
M.advance(0.4) ok(not ns.main:IsShown() and ns.tab._lastPoint[4] == -2, "gone, tab back on the AH")
-- the AH closes in the middle of a slide
ns.tab:Click() M.advance(0.05) M.closeAH()
ok(not ns.main:IsShown() and not ns.tab:IsShown(), "AH closed mid-slide: gone at once") M.advance(3)
ok(not ns.main:IsShown() and not ns.tab:IsShown() and not MeFirstMotion:IsShown(), "and stays gone")
-- Alt-Z hides the whole interface: frames hear OnHide but are still 'shown'
M.openAH() M.advance(3) if not ns.main.isOpen then ns.tab:Click() M.advance(1) end
MeFirstEscape._scripts.OnHide(MeFirstEscape) ns.main._scripts.OnHide(ns.main)
ok(ns.main.isOpen and ns.main:IsShown(), "Alt-Z doesn't close it")
-- pages glide in
ns.navs[2]:Click() M.advance(0.05)
ok(ns.page == "alerts" and MeFirstMotion:IsShown(), "pages glide in") M.advance(0.5)
-- switches slide
local _, _, bx = widgets("alerts")
ns.db.animate = false

section("1.5.0 review round 1 fixes")
do
-- s85: a pending confirm, then another price or duration on the Settings page
local lead = AH.item(7980, "commodity", "Dreamfoil") local lk = ns.KeyStr(lead)
AH.post(lead, 200, true, 10) M.giveBag(lead, 40) scan() AH.post(lead, 190, "Under", 5) scan()
ns.ShowRepost(lk) M.advance(3)
local n0 = #M.posts
M.needsConfirm = true ns.repost.action:Click() M.needsConfirm = nil
ok(ns.repost:Mode() == "confirm" and ns.repost.action:GetText():find("at 1s 90c", 1, true), "confirm says exactly what it posts (" .. ns.repost.action:GetText() .. ")")
ns.GoTo("settings") ns.db.repostPrice = "under" ns.Changed() ns.GoTo("auctions") ns.ShowRepost(lk)
ok(ns.repost:Mode() == "post" and ns.repost.action:GetText():find("1s 89c", 1, true), "another price: back to Post at the new price")
M.needsConfirm = true ns.repost.action:Click() M.needsConfirm = nil
ns.db.duration = 3 ns.Changed()
ok(ns.repost:Mode() == "post", "another duration too")
ok(#M.posts == n0, "nothing was posted along the way")
ok(ns.repost.warn:GetText():find("nothing was posted", 1, true), "and the page says so")
ns.db.duration, ns.db.repostPrice = 2, "match" ns.Changed() ns.repost.note = nil
-- while confirming the choices stay put, switched off
M.needsConfirm = true ns.repost.action:Click() M.needsConfirm = nil
ok(ns.repost:Mode() == "confirm" and ns.repost.priceChoice[1]._parent:IsShown() and not ns.repost.priceChoice[1]:IsEnabled(), "choices stay in place but off while confirming")
-- s92: the sellers ahead are gone before the second click
AH.buy(lead, 5) scan()
ok(ns.repost:Mode() == "post" and not ns.repost.action:IsEnabled(), "first again: the old low price can't be confirmed any more")
ok(ns.repost.warn:GetText():find("first in line now", 1, true), "and it says why")
ok(#M.posts == n0, "nothing was posted")
AH.post(lead, 150, "Again", 2) scan()
ok(not (ns.repost.warn:GetText() or ""):find("first in line now", 1, true), "undercut again: that note is gone")
-- the way out of a confirm
ns.ShowRepost(lk) M.advance(3) M.needsConfirm = true ns.repost.action:Click() M.needsConfirm = nil
ok(ns.repost:Mode() == "confirm" and ns.repost.dont._parent:IsShown(), "Don't post is offered while confirming")
-- the page gets shorter when the confirm goes: the scroll must follow
local host, at = ns.repost._parent, nil
host.GetHeight = function() return 100 end
host.GetVerticalScroll = function() return at or 0 end
host.SetVerticalScroll = function(_, v) at = v end
ns.Scroll(1e6)
local low, tall = at, ns.repost.h
ns.repost.dont:Click()
ok(low > 0 and ns.repost.h < tall and at == ns.repost.h - 100, "the repost page's scroll follows its height")
host.GetHeight, host.GetVerticalScroll, host.SetVerticalScroll = nil, nil, nil
ok(ns.repost:Mode() == "post" and ns.repost.priceChoice[1]:IsEnabled() and #M.posts == n0, "and backs out without posting")
M.needsConfirm = true ns.repost.action:Click() M.needsConfirm = nil
ns.repost.back:Click() ns.ShowRepost(lk)
ok(ns.repost:Mode() == "post", "leaving the page drops a confirm too")
ns.db.duration, ns.db.repostPrice = 2, "match" ns.GoTo("auctions")
-- s86: Blizzard's window hidden right as the drawer closes
ns.db.animate = true
ns.ShowMain() M.advance(1)
AuctionHouseFrame:Hide() M.advance(0.05) ns.CloseMain() M.advance(1)
ok(not ns.main:IsShown(), "a closing slide that's cut short still ends hidden")
AuctionHouseFrame:Show() M.advance(1)
-- s87: hidden while the whole interface is
ns.ShowMain("settings") M.advance(1)
local keep = ns.main._scripts.OnHide ns.main._scripts.OnHide = nil
ns.HideMain() ns.main._scripts.OnHide = keep
ok(ns.page == "auctions" and not MeFirstEscape:IsShown(), "closing without an OnHide still puts everything back")
ns.db.animate = false
M.closeAH() M.advance(3) M.openAH() M.advance(3) ns.ShowMain()
-- s88: nothing answered yet is not a green check
local own, sts = ns.owned, ns.status
ns.owned = { x = { itemKey = { itemID = 1 }, link = "[X]", prices = {} } } ns.status = { x = { text = "no answer", ahead = 0 } }
ns.UpdateTab() ok(not ns.tab.check:IsShown(), "no check mark before anything was really checked")
ns.status.x.at = GetTime() ns.UpdateTab() ok(ns.tab.check:IsShown(), "and one after")
ns.owned, ns.status = own, sts ns.UpdateTab()
end

section("1.5.0: the look follows Questicus")
Questicus = { T = { c = { bg = { 0.1, 0.2, 0.3 }, accent = { 0.5, 0.6, 0.7 }, line = "broken" }, FONT = "Fonts\\Other.ttf", Corners = function() return "square" end } }
ok(ns.T.Sync() and ns.T.c.bg[2] == 0.2 and ns.T.c.accent[1] == 0.5 and ns.T.font == "Fonts\\Other.ttf" and ns.T.corners == "square", "takes its colours, font and corners")
ok(ns.T.c.line[1] < 0.3, "a value it can't use is skipped")
ok(not ns.T.Sync(), "nothing to do when nothing changed")
Questicus.T.Corners = function() return "round" end Questicus.T.c.line = { 0.3, 0.3, 0.3, 0 }
ok(ns.T.Sync() and ns.T.corners == "round" and ns.T.lineAlpha == 0, "rounded corners and no borders are followed too")
Questicus = { T = "something else" } ok(not ns.T.Sync(), "an unexpected Questicus is ignored")
Questicus = nil

section("1.5.0: characters page")
ns.ShowMain("people")
MeFirstDB.alts = {} MeFirstAltBox:SetText("zug ironhide, kael sunstrider") MeFirstAltBox._scripts.OnEnterPressed(MeFirstAltBox)
ok(#MeFirstDB.alts == 2, "two names added at once")
local drop for _, l in ipairs(ns.alts) do if l:IsShown() and l.name:GetText() == "Zug Ironhide" then drop = l.drop end end
ok(drop and drop:IsShown(), "each typed name has its own Remove") drop:Click()
ok(#MeFirstDB.alts == 1 and MeFirstDB.alts[1] == "Kael Sunstrider", "which removes just that one")
MeFirstDB.alts = {}
ns.CloseMain() ns.db.collapsed = false
M.closeAH() M.advance(2) AuctionHouseFrame._geom = nil M.openAH() M.advance(2)

section("1.3.2 review round 1 fixes")
-- s65: name loading doesn't loop
M.noOwnedLinks = true M.uncached[7950] = true
ns.db.auto = false ns.RestartTicker() M.advance(30)
local nl = AH.item(7950, "commodity", "Mithril Bar")
AH.post(nl, 100, true, 10) scan()
local r0 = #M.loadRequests
for _ = 1, 60 do M.fire("GET_ITEM_INFO_RECEIVED", 7950, false) M.fire("GET_ITEM_INFO_RECEIVED", 12345, true) M.advance(1) end
scan()
ok(#M.loadRequests - r0 <= 2, "an item that never loads is asked for about once a minute (" .. (#M.loadRequests - r0) .. ")")
-- whispers carry the plain name, not colour codes without a link
ns.db.whisper, ns.db.whisperTarget = true, ""
M.reset_logs() ns.Whisper("[MeFirst] " .. "|cffffffff[Mithril Bar]|r" .. " and " .. "|cff999999item 7950|r")
M.uncached[7950] = nil
ok(M.whispers[1].msg == "[MeFirst] [Mithril Bar] and item 7950", "whisper has plain names (" .. M.whispers[1].msg .. ")")
-- s66: a cancelled-to-repost line gets its name when it loads
local wk = AH.item(7951, "commodity", "Truesilver Bar")
M.uncached[7951] = true
ns.waiting[ns.KeyStr(wk)] = { itemKey = wk, link = "|cff999999item 7951|r", kind = "commodity", at = time(), cancelledID = -1 }
scan()
ok(ns.owned[ns.KeyStr(wk)] and ns.owned[ns.KeyStr(wk)].link:find("item 7951", 1, true), "waiting line starts with the placeholder")
M.uncached[7951] = nil
M.fire("GET_ITEM_INFO_RECEIVED", 7951, true)
ok(ns.owned[ns.KeyStr(wk)].link:find("Truesilver", 1, true) and ns.waiting[ns.KeyStr(wk)].link:find("Truesilver", 1, true), "and gets the name, saved too")
ns.waiting[ns.KeyStr(wk)] = nil
M.noOwnedLinks = nil
ns.db.auto = true ns.RestartTicker()

section("1.3.3: secret values from events")
do
-- the mock marks these strings as secret, like WoW 12 does for a whisper's sender
local realSecret = issecretvalue
local secretSet = { ["Hidden Sender-Label9"] = true, ["Hidden Sender"] = true }
issecretvalue = function(v) return secretSet[v] == true end
local a, b, c = ns.NoSecrets("hi", "Hidden Sender-Label9", 5)
ok(a == "hi" and b == nil and c == 5, "NoSecrets drops only the secret value, keeps the rest in place")
ns.rawNames = {}
local okw = pcall(M.fire, "CHAT_MSG_WHISPER", "hello", "Hidden Sender-Label9")
ok(okw and next(ns.rawNames) == nil, "a whisper with a secret sender: no error, nothing stored")
okw = pcall(ns.NoteRawName, "Hidden Sender")
ok(okw and next(ns.rawNames) == nil, "NoteRawName checks for a secret before anything else")
okw = pcall(M.fire, "CHAT_MSG_SYSTEM", "Hidden Sender")
ok(okw, "a secret system message is ignored")
okw = pcall(M.fire, "GET_ITEM_INFO_RECEIVED", "Hidden Sender", true)
ok(okw, "a secret item id is ignored")
M.fire("CHAT_MSG_WHISPER", "hello", "Saphira Oakhallow-Label2")
ok(ns.rawNames["saphiraoakhallow"] == "Saphira Oakhallow-Label2", "a normal sender is still remembered")
local errs = #M.errors
okw = pcall(M.fire, "COMMODITY_SEARCH_RESULTS_UPDATED", "Hidden Sender")
ok(okw and #M.errors == errs, "search results with a secret item id are ignored")
issecretvalue = realSecret
end

section("alert mode: only when someone posts after me")
;(function()
    local cloth = AH.item(99950, "commodity", "Test Cloth") local ck = ns.KeyStr(cloth)
    local function tick() ns.StartScan(true) M.advance(60) end
    ns.db.spamGuard, ns.db.whisper = false, true ns.db.interval = 600 ns.RestartTicker()
    if not ns.AHOpen() then M.openAH() end
    ns.db.alertMode = "newer"
    AH.post(cloth, 70, true, 20) tick()
    AH.post(cloth, 60, false, 1) M.reset_logs() tick()
    ok(ns.status[ck].ahead == 1 and #M.whispers == 0, "cheaper: shown, but no alert")
    AH.post(cloth, 70, false, 1) M.reset_logs() tick()
    ok(#M.whispers == 1 and M.whispers[1].msg:find("posted after you"), "same price after me: alert")
    ns.db.alertMode = "any" M.reset_logs() tick()
    ok(#M.whispers == 0, "switching to both doesn't dig up the old undercut")
    AH.post(cloth, 50, false, 1) M.reset_logs() tick()
    ok(#M.whispers == 1 and M.whispers[1].msg:find("undercut you"), "but a new one alerts")
    local rows = { { price = 5, qty = 9, others = 9 } }
    local _, al, st = ns.Judge(rows, "x", { mine = 9 }, { mode = "newer" })
    ok(al == nil and st.missAlerted == 9, "pushed past the first results: quiet when only posted-after is on")
    AH.cancelMine(cloth) AH.post(cloth, 50, true, 20) tick()
end)()

section("1.5.1: item tooltip and time left")
;(function()
    local lines, how
    local G = GameTooltip
    G.SetOwner = function() lines, how = {}, nil end
    G.SetHyperlink = function(_, l) how = "link:" .. l lines[#lines + 1] = "ITEM" end
    G.SetItemKey = function(_, id) how = "key:" .. id lines[#lines + 1] = "ITEM" end
    G.SetText = function(_, t) lines = { t } how = "text" end
    G.AddLine = function(_, t) lines[#lines + 1] = t end
    G.NumLines = function() return #lines end
    local function all() return table.concat(lines, "\n") end
    ok(ns.Span(30) == "under 1m" and ns.Span(2520) == "42m" and ns.Span(3600) == "1h" and ns.Span(3900) == "1h 5m", "time left reads well")
    local k = AH.item(99901, "item", "Pattern: Invulnerable Mail", 60)
    local ks = ns.KeyStr(k)
    AH.post(k, 82020, true, 1)
    local it for _, x in pairs(AH.items) do if x.key == k then it = x end end
    it.auctions[1].left = 7500
    if not ns.AHOpen() then M.openAH() end
    ns.ShowMain("auctions") M.advance(40) ns.StartScan(true) M.advance(40)
    local function row() ns.UpdateMain() for _, r in ipairs(ns.main.rows) do if r.key == ks then return r end end end
    local r = row()
    ok(r and r.left:GetText():find("^2h %d*m? ?left") or r.left:GetText():find("^1h 5%dm left"), "the row shows the time left: " .. tostring(r and r.left:GetText()))
    -- an older copy of the list must not make it longer, and it counts down by itself
    M.advance(600) M.fire("OWNED_AUCTIONS_UPDATED")
    local a = ns.owned[ks].ends[it.auctions[1].id] - GetTime()
    ok(a < 7500 - 590, "a stale list doesn't add time back")
    r = row() r:GetScript("OnEnter")(r)
    ok(how:find("link:.*item:99901"), "hover shows the item's own tooltip")
    ok(all():find("Time left: 1h", 1, true) and all():find("FIRST", 1, true), "with the place in line and the time left")
    r:GetScript("OnLeave")(r)
    -- under an hour
    it.auctions[1].left = 1800 M.fire("OWNED_AUCTIONS_UPDATED") r = row()
    ok(r.left:GetText() == "30m left" and select(2, ns.TimeLeft(ns.owned[ks])) == true, "under an hour is marked")
    -- several up
    AH.post(k, 82020, true, 1) it.auctions[2].left = 90000 M.fire("OWNED_AUCTIONS_UPDATED") r = row() r:GetScript("OnEnter")(r)
    ok(r.left:GetText() == "30m left" and all():find("2 auctions up: first ends in 30m, last in 25h", 1, true), "several auctions: the first and the last to end")
    -- only a rough time for one of them
    it.auctions[2].left, it.auctions[2].band = nil, 3 ns.owned[ks].ends = nil M.fire("OWNED_AUCTIONS_UPDATED")
    ok(ns.TimeLeft(ns.owned[ks]) == "30m to 2h" and select(4, ns.TimeLeft(ns.owned[ks])) == "over 12h", "exact and rough together stay in order")
    -- nothing known, or secret
    it.auctions[1].left, it.auctions[2].band = nil, nil ns.owned[ks].ends = nil M.fire("OWNED_AUCTIONS_UPDATED") r = row()
    ok(ns.TimeLeft(ns.owned[ks]) == nil and r.left:GetText() == "", "no time from the game: nothing shown")
    local keep = issecretvalue issecretvalue = function(v) return v == 4321 end
    it.auctions[1].left = 4321
    ok(pcall(M.fire, "OWNED_AUCTIONS_UPDATED") and ns.TimeLeft(ns.owned[ks]) == nil, "a secret time is never touched")
    issecretvalue = keep it.auctions[1].left = nil
    -- no full link: by item, and if the game refuses that too, the name
    ns.owned[ks].link = "|cffffffff[Pattern: Invulnerable Mail]|r"
    ns.ItemTip(r, ks) ok(how == "key:99901", "no full link: the tooltip comes from the item itself")
    G.SetItemKey = function() error("no") end G.SetHyperlink = G.SetItemKey
    ns.ItemTip(r, ks) ok(how == "text" and all():find("Invulnerable", 1, true), "and otherwise it still shows the name")
    r:GetScript("OnLeave")(r)
    AH.cancelMine(k)
    for _, f in ipairs({ "SetOwner", "SetHyperlink", "SetItemKey", "SetText", "AddLine", "NumLines" }) do G[f] = nil end
end)()

section("1.6.0: spam protection with only one reason on")
;(function()
    ns.db.alertMode, ns.db.spamGuard, ns.db.spamWait, ns.db.whisper = "newer", true, 60, true
    if not ns.AHOpen() then M.openAH() end
    local a = AH.item(99960, "commodity", "Batch Ore") local ak = ns.KeyStr(a)
    AH.post(a, 100, true, 10) ns.StartScan(true) M.advance(60)
    AH.post(a, 100, "T1", 5) ns.StartScan(true) M.advance(10)
    ok(ns.held[ak] ~= nil, "a same-price post is held")
    M.reset_logs()
    for i = 1, 8 do AH.post(a, 100 - i, "Cheap", 5) ns.StartScan(true) M.advance(10) end
    ok(#M.whispers == 0 and ns.held[ak], "undercuts still coming in: not called safe to repost")
    M.advance(120)
    ok(#M.whispers == 1 and M.whispers[1].msg:find("safe to repost", 1, true), "told once it really is quiet")
    AH.post(a, 100, "T2", 5) ns.StartScan(true) M.advance(10) ns.db.alertMode = "undercut"
    ns.status[ak].cheap = 0 M.reset_logs() ns.ReleaseHeld()
    ok(#M.whispers == 0, "a held alert for a reason you switched off isn't told")
    ns.db.alertMode, ns.db.spamGuard = "any", false AH.cancelMine(a) ns.StartScan(true) M.advance(60)
end)()

section("1.6.0: held alerts while my listing is past the first results")
do
    local rows = { { price = 5, qty = 90, others = 90 } }
    local st, _, s = ns.Judge(rows, "x", { mine = 9 }, { mode = "any" })
    ok(st.rise, "pushed out: somebody is posting")
    rows[1].qty, rows[1].others = 95, 95 st, _, s = ns.Judge(rows, "x", s, { mode = "any" })
    ok(st.rise, "five more: still posting")
    st, _, s = ns.Judge(rows, "x", s, { mode = "any" })
    ok(not st.rise and st.unsure, "no change: quiet, and it can't say which kind is ahead")
    -- in and out of the first results with nobody posting isn't a rise
    local back = { { price = 5, qty = 95, others = 95 }, { price = 9, qty = 1, others = 0, own = true } }
    s.mine, s.myAt = 9, 1
    local _, _, s2 = ns.Judge(back, "x", s, { mode = "any" })
    st = ns.Judge(rows, "x", s2, { mode = "any" })
    ok(s2.missPeak == 95 and not st.rise, "back in and out again with nothing new: still quiet")
end

section("1.6.0: Alt + drag moves the tab around the auction house")
;(function()
    local tab, main, holder, AH_ = ns.tab, ns.main, ns.holder, AuctionHouseFrame
    local keepAnim, keepGeom = ns.db.animate, AH_._geom
    ns.db.animate, ns.db.attach, ns.db.tabSpot = false, true, nil
    M.geom(AH_, 500, 900, 800, 600)          -- 500-1300 across, 300-900 up
    if not ns.AHOpen() then M.openAH() end
    M.advance(3) ns.PlaceMain()
    if main.isOpen then tab:Click() end
    ok(tab.edge == "right" and tab._lastPoint[3] == "TOPRIGHT" and tab._lastPoint[5] == -100, "starts on the right edge")
    -- without Alt: a plain click, and nothing moves
    M.drag(tab, false, { 1310, 800 }, { 1310, 500 })
    ok(main.isOpen and ns.db.tabSpot == nil, "without Alt it's a normal click")
    ns.GoTo("alerts")
    -- Alt: along the edge; the open drawer comes back on its page
    M.drag(tab, true, { 1310, 800 }, { 1312, 600 }, { 1312, 500 })
    ok(ns.db.tabSpot.edge == "right" and tab._lastPoint[5] == -341 and main.isOpen and ns.page == "alerts" and not tab.moving, "slides along the edge, the open drawer returns on the same page")
    tab:Click() ok(not main.isOpen, "and the next click is a click again")
    M.drag(tab, true, { 1310, 500 }, { 1312, 501 })
    ok(tab._lastPoint[5] == -341 and not main.isOpen, "Alt + click without moving changes nothing")
    M.drag(tab, true, { 1310, 500 }, { 1312, 100 })
    ok(tab._lastPoint[5] == -482 or tab.edge == "bottom", "never past the end of the edge")
    -- left
    M.drag(tab, true, { 1310, 500 }, { 900, 600 }, { 480, 700 })
    ok(tab.edge == "left" and tab.side == "left" and tab._lastPoint[1] == "TOPRIGHT" and tab._lastPoint[3] == "TOPLEFT", "left edge")
    ok(tab.arrow.dir == "<", "the arrow points out")
    tab:Click() ok(holder._lastPoint[1] == "TOPRIGHT" and holder._lastPoint[3] == "TOPLEFT" and tab._lastPoint[4] == -398 and tab.arrow.dir == ">", "opens to the left, the tab rides along")
    M.geom(AH_, 100, 900, 800, 600) ns.PlaceMain()
    ok(tab.side == "right" and holder._lastPoint[1] == "TOPLEFT" and holder._lastPoint[3] == "TOPLEFT" and tab._lastPoint[4] == 2, "no room on the left: opens over the auction house")
    tab:Click() M.geom(AH_, 500, 900, 800, 600)
    -- bottom, next to the auction house's own tabs and another addon's
    local function hang(l, w) local f = CreateFrame("Button", nil, AH_) M.geom(f, l, 302, w, 32) return f end
    local t1, t2, t3, t4 = hang(520, 80), hang(600, 80), hang(680, 100), hang(785, 100)
    AH_.Tabs = { t1, t2, t3 }
    t1.Text = { GetFont = function() return "Fonts\\OTHER.TTF", 12 end, GetEffectiveScale = function() return 1 end }
    M.drag(tab, true, { 480, 700 }, { 620, 295 })
    ok(tab.edge == "bottom" and tab.side == "up" and tab._lastPoint[1] == "TOPLEFT" and tab._lastPoint[3] == "BOTTOMLEFT", "bottom edge")
    ok(tab._lastPoint[4] == 888 - 500 and tab._lastPoint[5] == 2, "dropped on the other tabs: it takes the first free place beside them (" .. tostring(tab._lastPoint[4]) .. ")")
    ok(tab.label:IsShown() and not tab.mark:IsShown() and not tab.arrow:IsShown(), "and looks like a tab in the row")
    tab:Click()
    local hp = holder._lastPoint
    ok(main.isOpen and hp[1] == "BOTTOMLEFT" and hp[3] == "BOTTOMLEFT" and hp[4] >= 0 and hp[4] <= 400 and tab._lastPoint[5] == 2, "opens upward inside the window, the tab stays in the row")
    ok(tab.line:IsShown(), "marked as the open one")
    tab:Click() ok(not tab.line:IsShown(), "and not when closed")
    -- another addon's tab turns up later on that very spot
    local t5 = hang(890, 60) ns.PlaceMain()
    ok(tab._lastPoint[4] == 953 - 500, "a new tab beside it: moves over instead of covering it")
    for _, f in ipairs({ t1, t2, t3, t4, t5 }) do f:Hide() end AH_.Tabs = nil
    -- a bottom drawer never leaves the screen
    M.geom(AH_, -200, 900, 800, 600) ns.db.tabSpot = { edge = "bottom", at = 0 } ns.PlaceMain()
    ok(-200 + holder._lastPoint[4] >= 0, "auction house half off the screen: the drawer stays on it")
    M.geom(AH_, 500, 900, 800, 600)
    -- top: up when there's room, else down
    M.drag(tab, true, { 520, 295 }, { 900, 905 })
    ok(tab.edge == "top" and tab.side == "down" and holder._lastPoint[1] == "TOPLEFT", "top edge without room above: opens downward")
    M.geom(AH_, 500, 440, 800, 430) ns.PlaceMain()
    ok(tab.side == "up" and holder._lastPoint[1] == "BOTTOMLEFT" and holder._lastPoint[3] == "TOPLEFT", "with room above: opens upward")
    M.geom(AH_, 500, 900, 800, 600) ns.PlaceMain()
    -- the auction house closes in the middle of a move
    M.mouse.alt, M.mouse.down, M.mouse.x, M.mouse.y = true, true, 900, 905
    tab._scripts.OnMouseDown(tab, "LeftButton") M.mouse.x = 1000 tab._scripts.OnUpdate(tab, 0.02)
    M.closeAH() M.mouse.alt, M.mouse.down = false, false
    ok(not tab.moving and not tab:IsShown() and not main:IsShown(), "auction house closed mid-move: all put away")
    M.advance(3) M.openAH() M.advance(3)
    ok(tab.edge == "top" and ns.db.tabSpot.edge == "top", "the spot is remembered")
    -- a full row: past its end; and with the screen ending there, back on the right edge
    local row = {}
    for i = 0, 8 do row[i] = hang(500 + i * 89, 88) end
    ns.db.tabSpot = { edge = "bottom", at = 300 } ns.PlaceMain()
    ok(tab.edge == "bottom" and tab._lastPoint[4] >= 803, "a full row: goes past its end, covers nothing")
    M.geom(AH_, 1120, 900, 800, 600) for i = 0, 8 do M.geom(row[i], 1120 + i * 89, 302, 88, 32) end ns.PlaceMain()
    ok(tab.edge == "right" and ns.db.tabSpot.edge == "bottom", "no room there either: the right edge for now, your spot is kept")
    for i = 0, 8 do row[i]:Hide() end
    -- the auction house at the screen's edge: the drawer leaves the tab its room
    M.geom(AH_, 16, 900, 800, 600) ns.db.tabSpot = { edge = "left", at = 100 } ns.PlaceMain()
    ok(tab.side == "right" and holder._lastPoint[4] == 24, "left edge near the screen's: drawer moved in beside the tab")
    M.geom(AH_, 500, 900, 800, 600) ns.db.tabSpot = nil ns.PlaceMain()
    -- a right click in the middle of a move changes nothing
    local mo = M.mouse
    if not main.isOpen then M.drag(tab, false, { 1310, 800 }) end
    mo.alt, mo.down, mo.x, mo.y = true, true, 1310, 800
    tab._scripts.OnMouseDown(tab, "LeftButton") mo.y = 600 tab._scripts.OnUpdate(tab, 0.02)
    tab._scripts.OnMouseDown(tab, "RightButton") tab._scripts.OnMouseUp(tab, "RightButton")
    ok(tab.moving, "a right click doesn't end the move")
    mo.down = false tab._scripts.OnMouseUp(tab, "LeftButton") tab._scripts.OnClick(tab, "LeftButton")
    ok(not tab.moving and main.isOpen and not ns.db.collapsed, "and letting go doesn't close the drawer")
    -- Alt-Z in the middle of a move: the drawer still comes back
    mo.down = true tab._scripts.OnMouseDown(tab, "LeftButton") mo.y = 500 tab._scripts.OnUpdate(tab, 0.02)
    tab._scripts.OnHide(tab) mo.down, mo.alt = false, false
    ok(not tab.moving and main.isOpen, "Alt-Z in the middle of a move: the drawer comes back")
    tab:Click()
    ns.db.tabSpot = { edge = "moon", at = "x" } ns.PlaceMain() ok(tab.edge == "right", "a broken saved spot falls back to the right edge")
    ns.db.tabSpot = nil ns.db.animate, AH_._geom = keepAnim, keepGeom ns.PlaceMain()
end)()

section("1.6.1: credits, and auctions that turn up after the first check")
do
    ns.ShowGuide(#ns.DOCS)
    ok(ns.topic.title:GetText() == "Credits and contact" and ns.topic.link:GetText() == "https://github.com/foreverfraddons/MeFirst/issues" and ns.topic.link._parent:IsShown(), "credits with an address to copy")
    ns.ShowGuide(1) ok(not ns.topic.link._parent:IsShown(), "only there")
    ns.GoTo("auctions") if ns.AHOpen() then M.closeAH() end M.advance(3)
    local k = AH.item(99970, "commodity", "Late Ore") AH.post(k, 100, true, 5)
    local real = C_AuctionHouse.GetOwnedAuctions
    ns.db.auto, ns.db.interval = true, 600 ns.RestartTicker()
    C_AuctionHouse.GetOwnedAuctions = function() return {} end
    M.openAH() M.advance(5)
    C_AuctionHouse.GetOwnedAuctions = real M.fire("OWNED_AUCTIONS_UPDATED")
    ok(ns.owned[ns.KeyStr(k)] and not ns.status[ns.KeyStr(k)], "the list arrives after an empty first check")
    M.advance(30)
    ok(ns.status[ns.KeyStr(k)] and ns.status[ns.KeyStr(k)].at, "and is checked within seconds, not at the next round")
    local q = AH.queries M.fire("OWNED_AUCTIONS_UPDATED") M.advance(20)
    ok(AH.queries == q, "checked ones aren't searched again")
    AH.cancelMine(k)
end

section("1.7.0: mute an item")
;(function()
    ns.db.alertMode, ns.db.spamGuard, ns.db.whisper, ns.db.interval = "any", false, true, 600 ns.RestartTicker()
    if not ns.AHOpen() then M.openAH() end
    local a = AH.item(99980, "commodity", "Quiet Ore") local ak = ns.KeyStr(a)
    local b = AH.item(99981, "commodity", "Loud Ore") local bk = ns.KeyStr(b)
    local function scan() ns.StartScan(true) M.advance(60) end
    AH.post(a, 100, true, 10) AH.post(b, 100, true, 10) scan()
    ns.ShowMain("auctions") ns.UpdateMain()
    local function row(k) ns.UpdateMain() for _, r in ipairs(ns.main.rows) do if r.key == k then return r end end end
    local before = ns.tab.behind
    local page = ns.page
    row(ak).bell:Click()
    ok(ns.IsMuted(ak) and not ns.IsMuted(bk) and ns.page == page, "the bell mutes that item only, and doesn't open its page")
    AH.post(a, 90, "X", 5) AH.post(b, 90, "X", 5) M.reset_logs() scan()
    ok(#M.whispers == 1 and M.whispers[1].msg:find("Loud Ore"), "only the other item alerts")
    ok(ns.status[ak].ahead == 5 and row(ak).sub:GetText():find("ahead"), "the muted one is still checked and shown")
    ok(ns.tab.behind == before + 1 and ns.tab.quiet == 1, "and isn't in the red number")
    ok(row(ak).go, "it can still be reposted")
    row(ak).bell:Click() M.reset_logs() scan()
    ok(not ns.IsMuted(ak) and #M.whispers == 0 and ns.tab.behind == before + 2, "unmuted: counted again, no old news")
    AH.post(a, 80, "X", 5) M.reset_logs() scan()
    ok(#M.whispers == 1, "and new ones alert")
    -- while an alert is held by spam protection
    ns.db.spamGuard, ns.db.spamWait = true, 60
    AH.post(a, 70, "X", 5) ns.StartScan(true) M.advance(20)
    ok(ns.held[ak], "held")
    ns.ShowRepost(ak) ok(ns.repost.mute:GetText() == "Mute", "the repost page has the button")
    M.reset_logs() ns.repost.mute:Click()
    ok(ns.repost.mute:GetText() == "Unmute" and not ns.held[ak], "muting drops the alert that was waiting")
    M.advance(120) scan() ns.ReleaseHeld()
    ok(#M.whispers == 0, "and it's never told")
    -- muted while its check is on the way
    ns.db.spamGuard = false ns.ToggleMute(ak) AH.post(a, 60, "X", 5) M.reset_logs()
    ns.StartScan(true) ns.ToggleMute(ak) M.advance(60)
    ok(#M.whispers == 0, "muted during a check: quiet")
    -- muted during a check, then the auction house closes before it ends
    ns.ToggleMute(ak) AH.post(a, 50, "X", 5) M.reset_logs() ns.StartScan(true)
    local tries = 0
    while tries < 60 and not (ns.status[ak] and ns.status[ak].front == 50) do M.advance(0.5) tries = tries + 1 end
    local running = ns.IsScanning()
    ns.ToggleMute(ak) M.closeAH() M.advance(5)
    ok(running and #M.whispers == 0, "muted, then the auction house closes in the middle of a check: quiet")
    M.openAH() M.advance(60) ns.ToggleMute(ak)
    ns.db.muted = "broken" ok(not ns.IsMuted(ak), "a broken saved value does no harm")
    ns.ToggleMute(ak) ok(ns.IsMuted(ak), "and muting works again") ns.ToggleMute(ak)
    ns.GoTo("auctions") AH.cancelMine(a) AH.cancelMine(b) scan()
end)()

section("no Lua errors anywhere")
ok(#M.errors == 0, "errors: " .. table.concat(M.errors, " | "))

print(string.format("\n%d passed, %d failed", pass, fail))
return fail
