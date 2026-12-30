# MeFirst 1.5.0: testing notes

Thanks for testing MeFirst. It's an auction house helper for WoW: Forever that works next to your usual auction addon (Auctionator, TSM, aux or Blizzard's own window). Full instructions are in README.md and in game with `/mf help` (or `/mefirst help`).

## Install

1. Close the game.
2. Unzip so you end up with `World of Warcraft\_forever_\Interface\AddOns\MeFirst\MeFirst.toc` (no extra MeFirst folder inside MeFirst).
3. Start the game. At the character screen, click AddOns and check MeFirst is ticked. If it says "out of date", tick "Load out of date AddOns".
4. Log in. The setup opens once: it walks through every setting, step by step, with explanations. Set things the way you want and press Finish (or Skip to keep the defaults). Run it again any time with `/mf setup`.

## What to test

Tick each box and note anything odd.

**Basics**
- [ ] `/mf test` plays the sound, flashes the taskbar icon (if you're tabbed out), shows the banner and whispers you.
- [ ] The drawer slides out of the auction house's edge and back smoothly, and the tab rides along with it.
- [ ] Every page (Auctions, Alerts, Characters, Settings, Guide) is easy to read: nothing cut off, nothing overlapping.
- [ ] Click an item you're behind on: its repost page slides in. "< Auctions" goes back.
- [ ] With Questicus installed, MeFirst has the same colours and font. Pick another theme in Questicus, then reopen MeFirst: it follows.
- [ ] Open the auction house: a small MeFirst tab sits on its right edge. Click it: the window slides out and lists what you're selling. Click again: it tucks away.
- [ ] Hold Alt and the left mouse button on the tab and drag it to each side of the auction house. On the bottom it sits next to Buy, Sell and Auctions without covering them. The window always opens fully on screen, and the spot is remembered after `/reload`.
- [ ] Click the bell on an auction line: the bell gets a line through it, the item stops alerting and leaves the red number. Click again: alerts are back. A mute is remembered after `/reload`.
- [ ] Close and reopen the auction house: the tab is open or tucked away, the way you left it.
- [ ] When someone is ahead of you, the tab turns red with the number of items.
- [ ] Post something cheaper than an existing listing: the line shows FIRST in line.
- [ ] Have a friend (or alt on another account) post the same item at your price after you: within a minute you get "posted after you" and the line shows how many units are ahead.
- [ ] Have them post cheaper: you get "undercut you".

**Setup**
- [ ] The setup opens a few seconds after your first login, and every step makes sense.
- [ ] Changes you make in setup show up in `/mf settings`, and the last step's summary matches what you chose.
- [ ] Send a test whisper from the Whispers step reaches the character you typed.

**Spam protection**
- [ ] Have a friend post several stacks ahead of you, a few seconds apart. You get no alerts while they keep posting; the line says it's waiting.
- [ ] About a minute after their last stack you get ONE alert saying how many are ahead of you and that it should be safe to repost.
- [ ] Change the wait in Settings (or `/mf spam 10`) and check the alert comes after that long instead.
- [ ] Close the auction house while an alert is held: it arrives straight away.

**Repost to be first**
- [ ] With more of the item in your bags: click Repost on a line that's behind, then Post. You should go back to FIRST in line.
- [ ] With none in your bags: Repost shows Cancel my listing. After cancelling, the line says it's waiting for the mail; once you take the item from the mailbox, the line shows Post.
- [ ] Each click does exactly one thing (one post or one cancel). Nothing happens without a click.
- [ ] If the game asks you to confirm a post, MeFirst's button changes to Confirm post.

**Your characters**
- [ ] Log in on an alt with MeFirst once. That alt's auctions never show as competition for your main.
- [ ] Add a character on another account with `/mf alt First Last`, using the full two-part name (or the Characters page). Their auctions don't count either.
- [ ] A stranger who only shares your alt's first name still counts as competition.

**With other addons**
- [ ] Run your usual auction addon at the same time. Its scans and searches still work, and MeFirst keeps updating.
- [ ] If your auction addon replaces Blizzard's window, MeFirst still opens and scans.
- [ ] If another addon already uses `/mf`, MeFirst says it uses `/mefirst` instead.

**Settings**
- [ ] `/mf settings`: every option changes what it says (whisper target, sound, repeats, channel, flash, banner, chat, rescan time, repost price, repost duration).

## Things only the real game can tell us

Please report what you see for these:
- Does whispering yourself work?
- Whisper alerts to another character by their full two-part name (`/mf whisper First Last`): does it arrive? If not, what does chat say?
- After you target another player and press My target in Settings, does the box show both parts of their name (and no realm)?
- Does Escape close the MeFirst windows?
- Is gear grouped into one row per price in search results?
- After posting on the Sell screen, does MeFirst update straight away (without a delay)?
- Does the on-screen banner appear?
- Type `/dump MeFirstDB.priceMode` after a few scans and tell us what it says ("unit" or "stack").
- When you cancel an auction, do you lose the deposit?

## Reporting a problem

Send Fatedfr:
- what you did and what you expected,
- the exact text of any error (turn on Lua errors with `/console scriptErrors 1`),
- the MeFirst window line for the item, if it's about an alert.
