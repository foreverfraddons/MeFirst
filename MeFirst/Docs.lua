-- MeFirst: the guide. These pages are shown on first launch and any time
-- with /mf help. README.md is generated from this same text, so the two
-- always match.

local _, ns = ...

ns.DOCS = {
    {
        title = "Welcome to MeFirst",
        body = {
            "MeFirst watches the auctions you have posted and tells you the moment someone else's auction gets ahead of yours in the sell queue, then helps you get back in front with one click.",
            "It's a helper that works alongside your auction addon (Auctionator, TSM, aux and the rest), not a replacement for it. Keep using yours for buying, pricing and posting.",
            "It alerts you four ways, and you pick which ones you want: a whisper (to yourself or to another character, like one you play on a second account), a noisemaker sound, a flashing WoW icon on your taskbar, and a big warning in the middle of the screen.",
            "Click Next to see how it works. You can open this guide again any time with /mf help.",
        },
    },
    {
        title = "How the sell queue works",
        body = {
            "On WoW Forever, buyers get the cheapest auction first. When several auctions have the same price, the one posted LAST sells first.",
            "So someone is ahead of you when they list cheaper than you, or list at your price after you did.",
            "The auction house shows all listings at one price as a single row, so MeFirst counts units: it remembers how many units other sellers had at your price when you posted, and anything above that was posted after you.",
            "Gear works a little differently: buyers pick gear by price, so for gear only cheaper listings count as ahead. Newer listings at your exact price are shown (\"3 newer listings at your price\") but don't alert you.",
            "If you would rather only hear about the first case, set Alert me when to \"Only when undercut\" in the settings.",
        },
    },
    {
        title = "Using it at the auction house",
        body = {
            "1. Post your auctions as normal.",
            "2. Keep the auction house window open. The MeFirst window appears beside it.",
            "3. Every item you are selling gets a line: green FIRST in line means you sell next, red \"25 units ahead\" means 25 units sell before yours (for gear it counts listings).",
            "4. MeFirst checks again on its own every 60 seconds (you can change this), and right after you post something. Scan now checks straight away.",
            "Items with someone ahead are listed at the top.",
        },
    },
    {
        title = "Alerts and whispering another character",
        body = {
            "Each new auction that gets ahead of you is reported once, so you aren't spammed. If you repost and get back to the front, you'll be warned again next time someone passes you.",
            "Whisper to another character: open Settings, type the name in Whisper to and press Enter (or use /mf whisper Name). Leave it empty, or type /mf whisper me, to whisper yourself.",
            "That character has to be logged in to receive it. Use the full two-part WoW Forever name, like Saphira Oakhallow, with no realm: the game only delivers whispers to the name alone. If the game says they aren't online, MeFirst tells you.",
            "Noisemaker: pick a sound, how many times it plays and which volume channel it uses. Use the Test buttons to hear it.",
            "Spam protection (on by default): some sellers, and posting addons, put up stack after stack, a few seconds apart. Without protection each stack would be its own whisper and sound. With it, MeFirst holds the alert and keeps watching that item. Every new post ahead of you restarts the wait. Once nobody has posted ahead of you for the time you set (60 seconds unless you change it), you get ONE alert: how many are ahead of you now, and that it should be safe to repost.",
            "Why wait? On WoW Forever the newest listing sells first, so reposting in the middle of someone's batch just puts you behind their next stack. Set the wait in Settings (1 second up to an hour) or with /mf spam 45. The cost: even a single post ahead of you is reported after that wait. If the auction house closes while an alert is held, it goes out right away so nothing is lost.",
        },
    },
    {
        title = "Repost to be first",
        body = {
            "When someone is ahead of you, the line gets a Repost button. It opens a small panel with your price, the front price and the price it will post at.",
            "If you have more of the item in your bags, click Post: a new listing goes up at the front price, and because the newest listing sells first, you're back in front. Your old listing stays up behind it.",
            "If you have none in your bags, the button is Cancel my listing. The deposit is lost, and the item comes back by mail, which can take up to an hour. Once it's back in your bags, the line shows Post.",
            "Every click does one thing: one post, one cancel or one confirm. MeFirst never posts or cancels by itself. In Settings you can choose to match the front price (the default) or go 1 copper under, and how long reposts last.",
        },
    },
    {
        title = "Your characters and other addons",
        body = {
            "Your own characters never count as competition. Every character that logs in with MeFirst is remembered automatically. For characters on another WoW account, add them in Settings (My other characters) or with /mf alt Name. Use the full two-part name; names are matched without the realm, because WoW Forever's realm label is different on every game client.",
            "MeFirst shares the auction house politely: when another addon or Blizzard's window searches, MeFirst waits a few seconds before its own next search, and it reads their results instead of searching again. It never changes another addon's prices or windows.",
            "If another addon already uses /mf, MeFirst leaves it alone and uses /mefirst instead.",
        },
    },
    {
        title = "Commands",
        compact = true,   -- one line each, no blank lines between
        body = {
            "/mf  show or hide the MeFirst window",
            "/mf settings  open the settings window",
            "/mf scan  check your auctions now",
            "/mf test  send a test alert with your current settings",
            "/mf whisper Name  send alerts to another character",
            "/mf whisper me  send alerts to yourself again",
            "/mf whisper  turn whisper alerts on or off",
            "/mf alt Name  one of your characters on another account (never counts as competition)",
            "/mf spam on|off|seconds  spam protection: wait until batch posting stops",
            "/mf setup  walk through every setting again, step by step",
            "/mf alt remove Name  take a character off that list",
            "/mf alts  list your characters",
            "/mf noise, /mf flash, /mf banner, /mf chat  turn each alert on or off",
            "/mf auto  turn automatic rescans on or off",
            "/mf interval 45  seconds between automatic rescans (15 to 600)",
            "/mf help  open this guide (/mf help 3 opens page 3)",
            "/mefirst works for all of these too.",
        },
    },
    {
        title = "Good to know",
        body = {
            "While you are on a Buy or Sell screen, automatic rescans pause so they don't change what you're looking at, and they run as soon as you leave it (you can turn this off in Settings). Scan now always works.",
            "If an item shows \"no answer, will retry\", the auction house was busy. It is checked again on the next scan.",
            "MeFirst checks one item per second, so a long list takes a little while. That keeps it well inside the auction house's search limit and leaves room for your own searches.",
            "Something wrong? Type /mf test to check your alerts, and send any error text to Fatedfr.",
        },
    },
    {
        title = "What MeFirst can't see",
        body = {
            "The game only lets addons check auctions while the auction house window is open, so MeFirst can't warn you while you are away from the auctioneer.",
            "MeFirst learns your place in line when it first sees a listing. If that is well after you posted (you posted before installing MeFirst, or closed the auction house straight after posting), the line says \"first checked late, may be off\": anyone who posted at your price in between is counted as behind you. Repost if you're not sure.",
            "If a seller behind you cancels at the same moment someone new posts at your price, the totals can cancel out. MeFirst still spots the new seller by name and shows \"some units ahead\", but it can't tell exactly how many.",
            "When one of your characters and a stranger sell at the same price, the game doesn't say how many units are whose, so that whole price counts as competition.",
        },
    },
}
