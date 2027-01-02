# Merchant's Eye

## Unreleased

- My Auctions: "Sells through in" was blank when nothing sells before yours. It now says
  "none ahead", or "none cheaper" when others list at your price and their age isn't known.
- Inventory: the picked item says "you never sold one" / "you last sold one 3 days ago" (was
  "never sold", which read like nobody buys it), and wraps instead of running past the box.
- A craft that loses under half a percent shows "0%" instead of "-0%".
- Counts just under a million read "1m" instead of "1000k".
- Faster with a long ledger: the Sell tab, My Auctions and Shift tooltips look up one item's
  trades instead of adding up the whole ledger for every row (about 3x quicker per item).
- Auction house windows fit long names better. Sell and My Auctions cut long item names neatly
  instead of running into the next column, the Sell window's time-to-sell hint is one short line
  (the full reason is on hover) so it no longer covers the Post button, and My Auctions' "what you
  lose by cancelling" line stays on one line with its reason in the tip.
- Value rows (Bags, Inventory, detail boxes) always show the whole amount; a long label is cut
  instead of the money.
- "Sells under 1 a day" (was "Sells about under 1 a day").

- Leave stats out of a search. In Search & Buy's Filter panel, click a stat once for "with it",
  again for "without it" (marked with a red -), and a third time to clear it. So Spell Damage
  without Holy, Frost, Fire, ... Spell Damage finds only the all-schools gear ("of Magic") and
  skips the "... Wrath" searches. Typed searches take it too: `/-holy spell damage`.

## 0.8.1

- Stat searches find random-enchant gear. Typing a stat as the search ("spell damage", "+10 int",
  "agility") or using a stat filter with no name now also searches the auction house for every
  suffix that gives it ("of Magic" and the "... Wrath" suffixes for spell damage, "of the Monkey"
  and friends for agility), with the stat filter on, so "Sword of Magic" shows up. The typed
  words still get their own name search too. Added the "of Magic" suffix (spell damage and
  healing).
- Optional Listed column for recipe lists (asked for by a player). Turn on "Show listed and days to
  sell" in Settings > Profession window, and Eye's crafting window and the Professions tab show
  how many of each result are on the auction house and about how many days they take to sell
  ("40 · 10d"), coloured from quick to slow. Off by default; the same figures as the tooltip
  details (Shift). Sorting by it puts the quickest sellers first.

## 0.8.0

- Selling knows your place in line. On WoW Forever's auction house the cheapest listing sells
  first and, at the same price, the newest one does. So the Sell tab no longer counts listings at
  your price as "ahead of you": only cheaper stock is, and the hours-to-sell warning uses only
  that. Listings at your price show as competition ("None cheaper. 6 others at your price"), with
  a hover tip. Gear is listed newest first at the same price too (seen in play); `/meye tieorder` shows
  which way your auction house lists gear, and Merchant's Hand now keeps that order when buying.
- Match is now the default pricing, for new posts and reposts: matching the lowest price puts
  yours at the front without lowering it. Undercut is still there if you prefer it.
- My Auctions shows "At your price": others at exactly your price, and how many of them were
  posted after yours ("2+ newer"), which sell first. A tied auction with newer ones says so, and
  "Sells through in" counts them. Newer is a lower bound, worked out from what was listed when
  Merchant's Hand posted yours.

- The Ledger is now the first tab and the one Eye opens on. Eye still reopens on the last tab you
  used, except an empty shopping list, so you no longer open to a blank page.
- Merchant's Hand's scan line is accurate: it says "Scanning" while a scan runs (even another
  addon's, such as AHledger's), "Scan arrived: reading the prices" once it lands, then the new
  scan's age. It no longer claims the server refused a scan that went through; it says refused
  only when the scan was asked too soon, came back unchanged, or never arrived.
- Skill-up plan: make it your own. Click a step and the new Swap tab shows every recipe that
  could make those points instead (crafts and cost for each); click one to use it. "Leave out"
  drops a recipe from the plan, and "Reset plan" goes back to the suggested one. The planner fills
  the rest around your choices, they are saved per character and profession, and your swaps are
  marked "(yours)" in the plan and in the panel beside the profession window.
- Crafting window: the recipe search moved out of the title bar onto its own row over the recipe
  list, with "Show unlearned" beside it. The title bar keeps only the window's own buttons.
- Crafting window: Craft and Craft N moved from under the recipe list into the recipe panel, on the
  Recipe and Profit tabs just above Add to list, where you're already reading about the recipe (the
  Skill-up plan tab keeps its own on the step).
- Crafting window: a Track check on the recipe, like the game's "Track recipe": it uses the game's
  own tracking, so the objective tracker lists the materials and either window shows the same state.

## 0.7.2

- Eye's windows remember where you drag them, across reloads (the crafting window, Restock, Vendor
  Flips, Ledger and the rest; the main window, shopping list and Hand already did). The crafting
  window now opens left of centre by default.
- Fixed: K opened the last profession you used instead of the Professions overview. The game's
  window reopens the profession tab it showed last; Eye now clears that when the window closes, so
  K always lands on the overview.
- Fixed: with Eye as your crafting window, picking a profession in the game's overview or its side
  tabs opened the game's window, while the spellbook opened Eye's, so it looked random. Every
  profession you open now opens Eye's window, every time (Eye no longer waits for the profession's
  spell, which sometimes came after the window). "Game window" keeps the game's until you close it.
- The game's profession window now has an "Eye window" button (with Eye as your crafting window),
  so after "Game window" you can switch back.
- Fixed: recipes from one profession could show in another (Cooking recipes in Alchemy's "Not
  learned"). They were read while the game's window was still switching professions.

- Fixed: the skill-up planner could plan a recipe below the skill a trainer needs to teach it
  (Discolored Healing Potion from 102, when the trainer asks for Alchemy 110). Recipes new to
  Forever carry no learn level in the data, so Eye counted them from skill 1. Now a trainer you
  visited sets the level ("Requires Alchemy (110)"), and until you visit one, Eye guesses from where
  the recipe turns yellow, shown as "~". The plan fills the skill before that with what you can
  learn now.

- Fixed: the game's Professions overview (K) opened Eye's recipe panel beside it, showing an empty
  skill-up plan. The panel now comes only with a profession's own page, and goes when you switch
  to the overview.

## 0.7.1

- Fixed: with Eye as your crafting window, the K key (the game's Professions window) opened Eye's
  crafting window for your last profession. Eye now takes over only a profession you open yourself
  (spellbook, action bar); K and switching professions inside the game's window stay the game's.
- Vendor Flips: a Distance column shows how far each merchant is from where you stand, in yards as
  the crow flies ("elsewhere" on another continent), updating as you move while the tab is open.
  It sorts like any column. A new "Near me" tab lists only flips within 500 yards, so sorting it by
  Profit each answers "the best flip close by". A picked flip also shows what every flip at that
  merchant adds up to, as one trip buys them all. The Stock column made room; limited stock is still
  in the picked flip's notes. Nothing points the way: it is information only.
- Hand's Sell tab: the "Your bags" list can be sorted. Click Kind (grouped, as before), Name, Qty,
  Each (the price Hand would post at) or Value (what the whole stack brings after the AH cut); click
  again to reverse. With Value on, the right column shows each stack's worth. The choice is
  remembered. Search & Buy's column titles now show the same sort arrow.

## 0.7.0

### Works on its own
- Merchant's Eye no longer needs any other addon. The Professions tab and skill-up planner carry
  WoW: Forever's recipes and skill colours (embedded LibProfessionDB, MIT), so OneForAll is no
  longer needed. Learn levels not yet confirmed for Forever show with a "~".
- Eye can run the full auction house scans itself. On your first AH visit it asks whether Eye or
  another addon should scan. Eye scans only when the last scan is over 2 hours old, steps aside if
  another addon scans, and keeps to the server's one scan every 15 minutes. There's a Scan button in
  Merchant's Hand's title bar, and `/meye scan`.
- Without a price addon that gives sales paces, Vendor Flips, the merchant marks and Bags show
  profitable items as "Sales pace unknown" instead of hiding them. Settings only name addons you have.

### A crafting window of its own
- Eye can be your crafting window. The first time you open a profession it asks once; Settings >
  Skill-up planner > Crafting window changes the answer. Eye's window is laid out like the game's
  (skill bar, recipes grouped under the game's categories, search, Craft / Craft all), with Profit,
  Margin and how many you can make added. "Show unlearned" adds the rest for planning, and "Game
  window" switches back to the game's own window.
- The picked recipe shows as the game shows it: what it makes, its tools, cooldown and every reagent
  with how many you hold. The profit breakdown, material shopping and the skill-up plan are on the
  next tabs.
- Craft and "Craft N" buttons on the Professions tab and on the plan's steps. "Make N" buttons
  appear next to materials you can craft yourself (like Bolt of Linen Cloth) when your bags are short.
- The recipe panel beside the game's window has a "Skill-up plan" tab that follows your skill as you
  craft.
- The Professions tab's recipe lists open on All, with new Margin and Sells (a day) columns.

### Skill-up planner
- "Full resale" is now "Most profit", and it no longer counts more sales than the market takes. It
  counts about 3 days of half the item's daily sales, and crafts past that at the vendor price, so a
  plan won't promise profit on 80 robes when the market buys 12 a day.
- The plan leads with gold up front and crafts. Cost, materials and where to learn are on the side
  box's tabs.

### Merchant's Hand
- Search & Buy now shows as much as the Sell tab. Pick a result to see how many you own (hover for
  bags, bank and alts) and what your list needs. Every listing is shown with what buying down to
  that row costs; the rows Buy would take are lit, and clicking a row buys that many. The money lines
  lead with You pay, then the average each against the market, what one sells back for after the AH
  cut and what a vendor pays.
- Sell warns when the chosen duration is likely too short, and names one that suits.
- Crafted items you never bought are floored at what their materials cost today (Settings > Selling
  can switch back to the vendor price).
- My Auctions: an undercut below your floor is "Under your floor" and isn't offered to cancel.
- Sales pace reads "Sells about 7,100 a day" instead of "7129.7".

### Ledger
- New "All characters / This character" toggle. It narrows every tab, the chart and the CSV export
  to the character you're logged in on. New trades record which character made them (older ones show
  under All characters only).

### Clearer at a glance
- Figures lead with the one that matters, with the details one click away and a hover tip on every
  line and column title: the recipe panel's profit, Vendor Flips, the planner, Inventory (net worth
  first, one Where column), Bags (best value first), Watchlist (advice first, then the chart), the
  shopping list's money box and Restock.

### Watchlist
- Price alerts you can tick per item. Eye tells you in chat when a scan or search finds the item 15%
  or more under its usual lowest, at most every six hours.
- "Sells most on..." advice now waits for enough days of data and a day that clearly stands out.

### Fixes
- Windows no longer draw through each other, and the shopping list no longer stays above everything.
  The window you last opened, clicked or moved is on top.
- Showing the game's profession window from Eye no longer brings it back broken.
- Crafting profit no longer trusts a single spiked or thin listing; it uses the usual price, as
  flips and Bags already did.
- Vendor flips, merchant marks and Bags say when prices are over a day old. Flips' "how many to buy"
  takes off what you already have listed. Restock says "Not selling" instead of "Buy N" for a flip
  that isn't selling.
- Ledger profit for Today/7/30/90 days now matches the Summary (cost from all your buys, not only
  the period's). Profit per day no longer reads about 12% low, and vendor stacks (200 arrows for
  10c) record their real price.
- Random-stat gear prices from a search, the tooltip's "Your N are worth" (now after the AH cut, as
  Inventory shows it) and Restock's expected profit are fixed.
- Disenchanting is left out when none of your characters on this realm and faction enchants
  (`/meye disenchant always` shows it anyway).

## 0.6.1

- The Ledger's Summary is easier to read. The top reads left to right as Sales (before the AH cut),
  minus Costs, equals Net profit, and the sentence gives the net after every cost. The box on the right
  starts on "How it adds up": sales, AH cut, what the sold items cost, profit on items sold,
  repairs/postage/flights, lost deposits, then net profit. Gold spent buying and unsold stock sit
  apart under "Not counted in profit". Profit by kind and the activity numbers (sale rate, best
  day, each cost) moved behind the box's By kind and Activity tabs. Every line has a hover tip.
- Clearer Ledger labels elsewhere: "Spent buying", "Sales, after the AH cut", "Profit on items
  sold" on By item, and "before cut"/"after cut" on every sale figure.

## 0.6.0

- Polish: with nothing picked, the Ledger's By item, Resales and History, Vendor Flips and each
  profession's recipe list show an overview (counts and the best earners) instead of an empty
  "Pick an item" box. Night Slate's gold labels use its amber accent. Hand's My Auctions search
  box matches Eye's. Small wording fixes ("1 look on 1 day", "1 material to buy").
- The Ledger has an Export CSV button: the period's purchases, sales, auctions that came back and
  expenses as CSV text, selected in a window ready to copy (Ctrl+C) into a spreadsheet. Money is
  in copper.
- The Watchlist shows a picked item's price history: how many were listed each day (bars) and the
  lowest price (line), over the eight weeks it keeps. It is drawn from the looks already recorded,
  so nothing more is saved.
- The Professions tab's recipe lists have a "Make" column: how many your materials make. A new
  setting (Settings > Profession window) picks where it counts materials: bags only, bags and bank,
  or also your alts on this realm and faction (as last seen). The recipe panel's "You can craft
  now" line follows the same setting.
- Inventory has a "Last sold" column (from the ledger) so stock that sits can be spotted: sort by
  it, and anything not sold in 30 days or more, or never, is dimmed. A picked item says when it
  last sold.
- The Ledger's Chart on Today shows each hour's profit (and gold on hand by the hour) instead of
  asking you to pick 7 days.
- New Theme setting (Settings > Appearance): Lantern Market, the warm gold look, stays the
  default, and Night Slate is a dark mode with flat charcoal panels and an amber accent. A theme
  change shows after a /reload.
- The recipe panel beside the game's profession window has the same look as the main window now:
  title bar with the Eye emblem, settings and close buttons, the recipe with its icon, and boxed
  Profit and Material shopping sections with item icons. It is a little wider so material names
  fit beside the Need, Own, Buy and Cost columns.
- Text boxes (search, counts, settings numbers) are drawn in the window's own style instead of the
  game's plain box.
- Merchant's Hand's auction house window now follows the theme too: the same title bar, boxes,
  buttons and text boxes as Eye's windows (no more red game buttons), and a picked choice (Exact,
  a duration, a pricing mode) is lit instead of turning its label green. Its dropdown menus and
  the filter panel match, as do the Professions tab's cards and the list and ledger row colours.
- Selling a bagful at once (a junk seller addon, or quick right-clicks) when a merchant refuses
  one item no longer flags the wrong item as unsellable or takes back the wrong sale. Eye now
  flags only the item still left in your bags, and says so instead when it can't tell.
- Postage is counted in the ledger only once the mail actually goes. A mail the server refuses
  (no such player) no longer counts as an expense.
- The shopping list's live prices and Hand's searches now share one auction house search queue,
  so they no longer send searches over each other, and an item both want is searched once.
- On a client without a reagent bag, bag 5 (your first bank bag) is no longer counted as carried
  by bag appraisal, crate fills or the Sell tab while the bank is open.
- `/meye price` takes an item name or link as well as an item ID, like the other item commands.
- Under the hood: the AH cut, the after-cut sale price, item parsing, quality colours and the bag
  walk each live in one shared place now, so every window works them out the same way.
- Merchant's Hand's Below Vendor tab is gone. What it found was nearly always bought out already
  or not worth the trip, and full scans no longer collect listings under vendor price.
- The minimap button no longer ends up inside the minimap when an addon makes the minimap bigger
  or square (OpenMap, EllesmereUI and the like). It is now a standard LibDBIcon button, like most
  addons' buttons: it sits on the minimap's real edge, follows its shape, and minimap and button
  tray addons (EnhanceQoL's tray, for one) place or collect it like the others. Its place and the
  Minimap button setting are kept. A tray that remembered the old button by name sees it as a new
  one ("MerchantsEye").
- The TSM stand-in setting is now "Answer TSM price requests with Eye's prices while TSM is off".
  It works for any addon that asks TSM for prices.
  Your existing choice is kept, and it still never runs while TradeSkillMaster is on.
- Baganator's auction value (through Syndicator) now gets Eye's prices too when TSM is off: Eye
  answered only TSM price names written exactly as OneForAll writes them, and Syndicator writes
  them in lower case.
- Sell tab: posting several copies of the same gear (10 maces, say) is now one click each on the
  same button. The game only lets an addon post one item auction per click, so after each mace
  goes up Hand picks the next one at the same price and duration, and the button reads
  "Post 4 of 10". It stops when they are all up or a post fails. If someone lists one cheaper
  partway through, the price updates and the next click only confirms you saw it.
- Found a bug or have an idea? Report it at
  https://github.com/MaddMind/Merchants_Eye/issues/new/choose (also the Issues link on
  CurseForge).

## 0.5.2

- Skill-up planner: "Count what the crafts sell for" is replaced by four objectives on the plan's
  tabs: Lowest cost, Fastest, Balanced and Full resale. Counting sales no longer makes a profitable
  recipe free, which had the planner pick low-chance green crafts (Alchemy 102-150: 140 Elixirs of
  Minor Agility for 18 points). Balanced counts only what the market takes in a few days, less the
  AH cut and deposit risk, and never more than 3/4 of the materials.
- Optional spending limit for the plan, the gold needed up front after what you own, and a
  "to be safe" craft count for bad luck on yellow and green recipes.
- Working Overtime (Legacy perk) rank in Settings raises the planned skill-up chance.
- Shopping list: a recipe now shows all its materials. Goods a merchant always stocks (thread,
  dyes, vials) used to be dropped silently, so Red Linen Robe showed only its cloth; they now show
  under the recipe marked Vendor with the vendor's price, and are still never bought or searched
  on the auction house (nor counted in its total).
- One shared way to add a recipe to the list (game profession window, Professions tab, skill-up
  planner) and one shared set of recipe prices for every crafting view, so the Professions tab,
  the game's profession window, the list and the ledger agree on costs. The AH cut is worked out
  in one place too.

## 0.5.1

- Auction deposits are worked out one way everywhere (posting, cancelling, the ledger), from the
  vendor price as WoW: Forever charges them. Fixes the Sell tab showing 1c for an item that cost
  7s 50c to post.
- The ledger counts deposits lost on auctions that expired or were cancelled (deposits on auctions
  that sold come back with the sale). New `/meye deposits [item]` shows the deposit at each
  duration and what your last posts really cost.
- Merchant's Hand's auction house window shows Merchant's Eye's round emblem in place of the old
  hand icon.

## 0.5.0

First release on CurseForge, for WoW: Forever.

- Profit beside every recipe, and a recipe panel with the full cost breakdown and material shopping.
- Shopping list grouped by recipe that buys from the auction house (Merchant's Hand).
- Merchant's Hand: auction house window to search and buy, sell and post, watch your auctions and
  find items listed below vendor price.
- Ledger, Restock, Vendor Flips, Bags, Inventory, Watchlist and Professions tabs, with a skill-up planner.
- Prices from AHledger, Auctionator or auxForever (your choice of order), and Eye's own full
  auction house scans.
