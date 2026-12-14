# Merchant's Eye

<img src="docs/icon.png" width="96" alt="Merchant's Eye icon">

Market intelligence and crafting decision support for WoW: Forever. It shows prices where you
make decisions: recipe lists, the selected recipe, material shopping, tooltips and your bags.

It works on its own: no other addon is needed. Prices come from full auction house scans, which Eye
reads whichever addon runs them. On your first auction house visit Eye asks who should run them:
**Merchant's Eye** (it scans when no scan is recent, by default when the last is over 2 hours old,
waits a few seconds after the auction house opens and steps aside if another addon scans then, and
keeps to the server's one full scan every 15 minutes) or **another addon** (Eye only reads its
scans). Settings > Auction house scans changes it; `/meye scan` or the Scan button in Merchant's
Hand's title bar asks for one by hand.

Price addons you already run can add to that, through their public APIs, in the order you choose:

| Source | API used | What it supplies |
| --- | --- | --- |
| AHledger (default first) | `AHledgerAPI` v1 | median, lowest listing, listed quantity, 7/30-day history, sales pace, data age |
| Auctionator | `Auctionator.API.v1` | last scanned lowest price, days since seen |
| auxForever | `AuxForeverAPI` v1 | latest market value, usual price, days since seen |

If the first source has no price for an item, the next one is asked. A newer scan of Eye's own still
wins for what is listed now. Without a source that gives a sales pace, Vendor Flips and Bags still
list items, marked "Sales pace unknown", rather than hide them. A price always comes whole
from one source, so its age and market are consistent.

**Compatibility: when TradeSkillMaster is off or not installed, Eye answers other addons' TSM price
requests with its own auction house scan prices.** Some addons read auction prices only from
TradeSkillMaster. While TradeSkillMaster is not installed or is switched off, Eye defines a small stand-in `TSM_API`
whose `GetCustomPriceValue("DBMinBuyout" / "DBMarket" / "DBRecent", "i:<id>")` returns what buying a
few costs each from the last full auction house scan Eye read for your realm and faction (scans up
to 3 days old). Nothing is defined while the real TSM can load, so it never gets in TSM's way.
In addons that let you pick a price source, pick TSM. Off in Settings >
Window and other addons, "Answer TSM price requests with Eye's prices" (after /reload).
The stand-in is Merchant's Eye's own code, not TradeSkillMaster: it says so in `TSM_API._standIn`,
and problems with it belong in Eye's issues, not TSM's.

## Status

0.5: profit beside every recipe, and a panel docked to the profession window's right edge with
the selected recipe's full breakdown and material shopping (craft count, owned materials, what to
buy, cost), a saved shopping list grouped by recipe that buys from the auction house, and a
settings page under Options > AddOns. The panel collapses to a small tab. Merchant's Hand, the
auction house window, is part of this addon since 0.5.

In game:
- One Merchant's Eye window in Merchant's Hand's style, with tabs on its top edge: Shopping,
  Ledger, Restock, Vendor Flips, Bags, Inventory, Watchlist and Professions, plus a Settings button. Lists sit in boxes with their own tabs and
  counts, a search box, columns you click to sort, and a detail box for the row you pick.
  Open it with the minimap button (right-click: settings; drag to move it), the game's addon menu,
  or `/meye open`. It remembers the last tab and where you dragged it. The shopping list still
  opens by itself as its own window beside the auction house when it has items; its tab pulls it
  back into the main window.
- `/meye` (or Options > AddOns > Merchant's Eye) opens the settings page: every option below has a
  control there, and changes apply right away.
- `/meye list` opens the shopping list (also the "View list" button in the recipe panel, and it opens
  by itself beside the auction house when the list has items). The list is grouped by recipe: change a
  recipe's craft count and its materials follow. Buy (per material), a recipe's "Buy all", or the
  window's Buy all search the cheapest listings; Buy asks the auction house for the exact price and
  Confirm pays it. Purchases waiting in the mailbox count as owned. A material you can craft gets a Craft tick: ticked, the list shows that
  material's own materials (indented) to buy instead. It starts ticked when crafting it is cheaper
  than buying it, and your choice is remembered per recipe. `/meye list reset` forgets where you dragged it.
- Professions (`/meye professions`, or the Professions tab): a sidebar with an Overview and every
  profession. The Overview shows this character's professions (skill and recipes known), every
  profession with its recipe count and your best character in it, and the profession trainers you
  have visited, nearest first (click one for a map pin). A profession's page lists its recipes in
  your skill colour (Skill-up, Known, Not learned, All), with the materials' cost at today's prices,
  the profit a craft makes, and how it is learned: the trainer fee and trainer, or the vendors that
  sell the pattern and its AH price. Recipes and their skill thresholds come with Eye: the
  embedded LibProfessionDB-1.0 holds WoW: Forever's recipes from the game client's own data (learn
  levels it took from the original game are shown with a "~"; recipes that need a specialization
  you don't have are never planned). What your own profession windows list wins for materials and
  how many a craft makes. If OneForAll happens to be on, its public API fills anything missing. Skills are read at each login; known
  recipes when a profession window opens; trainer fees when a trainer's window opens.
  **Skill-up plan** (button on a profession's page): from your skill to a target (your cap by
  default), the recipe that costs least per skill point at each step at today's prices: a craft's
  cost over its chance of a point, plus a recipe's learning cost spread over the points it can still
  give. Steps show the skill range, crafts, cost and what to learn (trainer fee, vendor or AH
  pattern); the side shows totals, what the crafts sell for, what to buy after what you own, and the
  nearest place you know to learn each recipe, the gold needed up front, and how many crafts reach
  the target 9 times in 10. Tabs on the list pick the objective: **Lowest cost** (sales never
  counted), **Fastest** (fewest crafts), **Balanced** (counts sales only as far as the market takes
  them in about 3 days of half its pace, halved again when the price may not hold, less the AH cut
  and the deposits unsold posts lose, and covering at most 3/4 of a craft's materials, so a low
  skill-up chance still costs) and **Most profit** (the same sales counted in full, no 3/4 cap).
  On every tab, crafts past what the market takes count only at the vendor price. "Spend
  at most" keeps the gold up front under a limit, leaning towards the cheapest way only as far as
  needed, or says where the money runs out. Settings has the Working Overtime Legacy perk rank (+4%
  skill-up chance a rank on yellow and green recipes). "Add all to list" puts every step on the
  shopping list.
  The same plan sits beside the game's profession window, as the recipe panel's "Skill-up plan"
  tab: it follows your skill as you craft, with the steps, each step's materials in your bags, and
  Craft buttons.
- Crafting from Eye: "Craft" / "Craft N" on a recipe's details and the plan's steps while that
  profession's window is open; "Open <profession>" while it is closed (out of combat). Opened from
  the Professions tab, the game's window stays out of sight until you leave the tab (Settings).
  The first profession window you open asks once whether Eye should be your crafting window; if so,
  opening a profession any way shows Eye's own crafting window instead of the game's: the game's
  layout (skill bar, recipe list, the picked recipe, Craft buttons) in Eye's theme, with profit,
  margin, materials and the skill-up plan ("Game window" brings the game's back; Settings >
  Skill-up planner > Crafting window changes it).
- Watchlist (`/meye watch`, or the Watchlist tab): pick items and Eye records their lowest price and
  how many are listed at every auction house scan and every search of them. For each item it shows
  a weekday table (lowest price, listed, sold a day from drops in stock) and, after looks on at least
  4 different days, the day it sells most and when to list ("Sells most on Tuesday: list on Monday
  evening"). Add an item by shift-clicking or typing it into the box under the list, or with
  `/meye watch <item>` (again to stop). Kept eight weeks, per realm and faction.
- Each realm and faction is kept apart (Alliance and Horde, a normal and a PvP server), since each
  has its own auction house and mail. The ledger, gold log, version prices and purchases waiting in
  the mail belong to the realm and faction you are logged in on; the others are put aside until you
  log in a character there. The Inventory tab shows only characters on this realm and faction.
  AHledger already prices your own market. (Everything saved before this counts as Alliance on the
  realm your characters are on.) On WoW: Forever, where names are unique across the region and the
  game gives no realm name, the ruleset (PvE, PvP, RP, ...) stands in for the realm and characters
  are told apart by first name and surname ("Madd Hellequin-PvP"). `/meye status` shows the market
  Eye is on and the ones kept aside.
- Random-stat items ("... of the Eagle"): price sources give one price for every version, so the
  tooltip marks AH Price "(all versions)" and adds "This version:" with the lowest price that exact
  version was listed for when Eye last saw it at the auction house (from your searches and browsing,
  and from full scans other addons run). Shift shows the cheapest and dearest versions seen.
  Versions not seen for 60 days are forgotten.
- Tooltips use a table layout by default: one fact a line, a dim label on the left and the value
  on the right ("Lowest ... 9s 00c"), so the numbers line up in one column. Settings > Tooltips >
  Layout switches back to the compact block below.
- Item tooltips show one line by default, "AH Price:", placed right under the game's Sell Price
  line (or where it would be, for items vendors won't buy) with coin icons, so it reads as part of
  the tooltip: the recommended price (the lowest listing or the median,
  whichever is lower, held to the usual price when the listings spike, with a short note when the
  price spikes or few are listed). Hold Shift for the full Merchant's Eye block: lowest / median /
  listed, the 7-day trend, how fast it sells, the vendor price, the 30-day range, your ledger and
  what yours are worth; Alt adds the 7/30-day medians.
  `/meye tooltip` shows the settings; `/meye tooltip on|off`, `/meye tooltip <line> on|off`
  (market, trend, pace, vendor, freshness, owned, history),
  `/meye tooltip <reagent|equipment|consumable|other|crate> on|off`, `/meye tooltip more|history <shift|alt|ctrl|always|never>`,
  `/meye tooltip hints on|off`.
- At a merchant, items that flip at a profit on the auction house get a small green "+18s" over
  them: the lower of the lowest listing and the median, less the AH cut, minus the vendor price,
  per item. Only items that sell at least once a day and make at least 1s are marked (both set in
  Settings > Vendor flips; raise the minimum as small flips get crowded). Yellow means the market
  already has more than a week of listings. Hovering any merchant item shows the flip, even a
  losing one, and how many to list at a time (about a day's sales) so you are not undercut.
- The recipe panel also shows "Buying it instead" (the finished item's AH price against the
  materials, and which is cheaper), "Levelling" (the skill-up chance from the recipe's colour, and
  what each craft costs when it loses money) and "You can craft now" (crafts your bags cover).
- Waylaid crates: the tooltip lists each bundle that fills the crate with what it costs you
  (only what you still need to buy, at the lowest listing), and marks the cheapest. The Bags tab's
  "Crate fills to list" button (or `/meye crates`) puts the cheapest fill for every crate in your
  bags on the shopping list, one entry per crate type with the crate count.
- `/meye bags` (or "Appraise bags" under a merchant) sorts what you carry into Keep (your
  shopping list needs it), Sell on the auction house, Sell to a vendor and No sale value, with
  each group's worth (a tab per group, and the picked item's AH price, vendor price, sales pace
  and why in the detail box). An item goes to the AH only when it sells and beats the vendor by at least
  1s a stack (Settings > Bag appraisal). Gear worth more as enchanting materials goes to
  Disenchant (soulbound gear too). It never sells anything for you.
- Disenchant values: uncommon, rare and epic gear shows "Disenchant:" in the plain tooltip when
  disenchanting pays more than the AH or a vendor (Settings > Tooltips > Disenchant value: only
  then, on all gear, or off); Shift lists the expected dust, essences and shards with their
  chances and AH prices. Uses the standard pre-Outland disenchant tables by item level.
- `/meye inventory` (the Inventory tab) shows what you own across your characters: bags, bank,
  mail and your auctions, as last seen on each (bags always, the bank and mailbox when you open
  them, auctions when the AH lists them). Each item shows its count per place and its worth at
  the AH price after the cut, or the vendor price. Pick one for a per-character breakdown; the
  box underneath adds your gold on every character for your net worth.
- `/meye restock` lists your regular vendor flips (bought at a vendor and sold on the AH, from the
  ledger) with what you hold and how many to keep (a day's sales unless you set it). A merchant
  that sells one you are short of marks it "buy N" and names it under its window, and the tooltip
  says how many to buy. Its tabs are To buy, Stocked and Not tracked; pick an item to set how many
  to keep or to stop tracking it.
- `/meye flips` (the Vendor Flips tab) lists items that merchants you have visited sell for less
  than they make on the AH after the cut, by the same rules as the merchant markers, so while
  questing you can see which merchants in this zone are worth a stop. "This zone" (the default)
  or "All"; each row has the item, merchant, zone, profit each, sales a day and limited stock.
  The detail box has the merchant, its zone and coordinates ("Elwynn Forest 41.8, 65.6"), the
  prices, profit for the suggested amount, warnings, when you were last there and, where the
  game allows one, a "Set map pin" button. Merchants are saved (per faction) when you open their
  window; nothing is shipped with the addon. With the separate ForeverDB addon installed, merchants
  you haven't visited are added too (marked "from ForeverDB (not visited)"); it is optional and is
  only loaded the first time you open the tab.
- Some items show a vendor price that merchants refuse to pay (Blinding Powder shows 1s 25c). The
  game gives no way to tell these apart, so Eye keeps a short list of known ones, flags an item by
  itself when a merchant refuses it, and lets you flag one with `/meye nosell <item>` (again to
  undo; `/meye nosell` lists them). Flagged items count as worth nothing to a vendor everywhere:
  bag appraisal, inventory value, tooltips and Hand's posting floor.
- `/meye ledger` opens on a Summary of the period you pick at the top right (Today, 7 days,
  30 days, 90 days or All; it starts on 7 days): one sentence ("In the last 7 days, you made
  +12g 40s from 9 sales. Best item: ..."), profit, sales after the cut and what you spent, the
  sold items by profit (click one to open it on By item), where the profit came from, and the
  finer numbers with hover explanations. The Chart tab shows profit by day with the running total,
  or your gold over time across characters; it waits until there are 5 days of trading. The By
  item and History tabs list every purchase and sale, with a search and the picked item or trade
  in the detail box. Vendor buys and sales are recorded as you make them; auction house buys and
  sales come from their mail invoices, whichever addon made the trade, once you open the mailbox.
  Profit charges only the average cost of what you sold; "~" marks items you never bought
  (farmed or crafted), where it is just the sales after the cut. Item tooltips show "Vendor sells
  for", and "You bought N at X, sold N at Y" with your profit on them.
- Merchant's Hand, the auction house window (Search & Buy, Sell, My Auctions), is part of this
  addon since 0.5: `/mhand` as before; see [Hand/README.md](Hand/README.md). The shopping list's
  Buy buttons use Hand's buying, so they are there while Hand: Search & Buy is switched on.
- Modules: switch off the parts you don't use under Modules in settings, or with
  `/meye modules off <name>` (`/meye modules` lists them): tooltip, crafting, vendor, ledger, bags,
  shopping, watch, and Hand's buy, sell, auctions. A switched-off module does nothing (no tooltip lines, markers, tabs, recording or
  commands) and keeps what it recorded. Switches take effect after `/reload`.
- `/meye status` (was plain `/meye`) lists sources, the recipe column state, how the tooltip's AH
  Price line was drawn, and any errors.
- `/meye price <item id or link>` shows which source priced an item and how fresh it is.
- `/meye mode <percent|money|both|margin|pace|dot|hidden>` picks what the recipe column shows.
- `/meye pace on|off` adds a sales-pace column (units sold a day) beside any mode.
- `/meye offset <px>` moves the detail panel further right if something still overlaps it.

The column reads `--` when a price is missing, `?` when a recipe needs something we cannot price
(a currency), and a leading `~` when a material was priced at its median instead of a listing.
Vendor materials use the price you last saw at a merchant, once you have opened one that sells
them.

## Install

From CurseForge: install Merchant's Eye in the CurseForge app with your WoW: Forever instance
selected (files are tagged for the Forever flavor), or download the zip from the Files tab and
unzip it into `World of Warcraft\_forever_\Interface\AddOns`, so that
`AddOns\MerchantsEye\MerchantsEye.toc` exists. Then `/reload` or restart the game.

### From git (development)

1. Install Git for Windows from https://git-scm.com/download/win (the defaults are fine).
2. Delete any existing `MerchantsEye` folder in `Interface\AddOns`.
3. In Command Prompt run:
   `git clone https://github.com/MaddMind/Merchants_Eye.git "<WoW folder>\_forever_\Interface\AddOns\MerchantsEye"`
4. Right-click `Update-MerchantsEye.bat` in that folder, choose Show more options > Send to > Desktop (create shortcut).

After that, double-click the desktop shortcut to update. It says whether `/reload` is enough or WoW needs a restart.
A git checkout shows its version as "dev". `Tests\`, `docs\` and this script are not listed in the
`.toc`, so the game never loads them, and they are left out of the CurseForge zip.

## Bugs and ideas

Report bugs and request features at
https://github.com/MaddMind/Merchants_Eye/issues/new/choose (a bug form and a feature
form). CurseForge's Issues link points there too.

## Releasing

Add changes under `## Unreleased` at the top of `CHANGELOG.md` as they merge. To release, rename
that heading to the new version (`## 0.5.2`) and merge it to main: `.github/workflows/release.yml`
sees a top version with no tag yet, runs the tests, tags the commit `v0.5.2`, builds the zip with
the BigWigs packager (`.pkgmeta` lists what is left out), fills in the version, attaches the zip
to a GitHub release and uploads it to CurseForge as a Forever file. Pushing a `v*` tag yourself,
or publishing a GitHub release that creates one, does the same. A version with `-alpha` or `-beta`
makes an alpha or beta file. The upload needs the repository secret `CF_API_TOKEN` and
`## X-Curse-Project-ID` in the `.toc`. `CHANGELOG.md` becomes the release's changelog on CurseForge.

## Development

Layout: `Core/` is always on (settings, events, the module switches, prices and their sources in
`Core/Integrations/`, shared calculations in `Core/Services/`, the main window and settings in
`Core/UI/`). Each switchable module has its own folder under `Eye/`: `Tooltip`, `Crafting`,
`Vendor`, `Ledger`, `Bags`, `Shopping`. Merchant's Hand is in `Hand/` (its files register under the modules buy, sell, auctions, or "hand", which runs while any of those does).

The calculations use no WoW globals and run under plain Lua 5.1:

    lua5.1 Tests/run.lua    # calculations
    lua5.1 Tests/load.lua   # loads every file in .toc order against WoW stubs
    lua5.1 Tests/modules.lua # folder layout, and each module switched off really does nothing
    lua5.1 Hand/Tests/run.lua   # Merchant's Hand: calculations
    lua5.1 Hand/Tests/load.lua  # Merchant's Hand: every screen and click, against WoW stubs
    lua5.1 Hand/Tests/ui.lua    # Merchant's Hand: window layout
    lua5.1 Tests/ui/run.lua # opens every window with sample data and checks the layout
    node Tests/ui/render.js # (optional) draws those screens to Tests/ui/out/*.png

The UI test lays frames out the way the game does (anchors, sizes, text widths from a font a
little wider than the game's) and fails on text that is cut off, sticks out of its box, or sits
on other text, and on controls drawn over each other. It is an estimate, not the game: a near
miss is a warning, and the pictures are for a quick look, not pixel-exact.

GitHub Actions runs all of these Lua tests on every pull request.

A module's files take their event function from `local On = ns.Modules.On("<id>")` instead of
`ns.On`, so nothing in them runs while the module is off; see `Core/Modules.lua`.

Adapters in `Core/Integrations/` are the only code that reads other addons. See `docs/DECISIONS.md`.

Prices from AHledger (ahledger.com).

## License

Merchant's Eye is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License, version 3, as published by the Free Software Foundation. It is distributed in the hope that it will be
useful, but WITHOUT ANY WARRANTY; see [LICENSE](LICENSE) for the full text.

Recipe data: LibProfessionDB-1.0 by Pimptasty (MIT), embedded unchanged in
`Libs/LibProfessionDB-1.0` with its license; see [Libs/README.md](Libs/README.md).

Credits: prices from AHledger (ahledger.com) are shown with the credit line its API asks for
(`AHledgerAPI.CREDIT`); AHledger, Auctionator, auxForever, TradeSkillMaster, OneForAll and
ForeverDB are separate addons read at runtime through their public APIs, and none of their code is
included. Data from ForeverDB.net (https://foreverdb.net), when its addon is installed.

The minimap button is made by the standard libraries LibDBIcon-1.0, LibDataBroker-1.1,
CallbackHandler-1.0 and LibStub, embedded unchanged in `Libs/` under their own licenses (see
[Libs/README.md](Libs/README.md)).
