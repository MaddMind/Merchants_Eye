# Merchant's Eye

## Unreleased

- Search & Buy now shows as much as the Sell tab. Pick a result and you get the item's heading
  with how many you own (hover for bags, bank and alts) and what the shopping list still needs; the
  full listing ladder, with what buying down to each row costs and the rows Buy would take lit
  (click a row to buy that many); and the money lines, led by You pay, with the average each
  against the market, what one sells back for after the AH cut, what a vendor pays and what you
  paid before. The sales pace, how old the market price is and the 7/30-day history are kept. The
  Sell tab's heading, ladder and money lines are now the same shared pieces.
- Sales pace reads sensibly: "Sells about 7,100 a day", not "7129.7". (That Briarthorn figure is
  AHledger's own estimate for the server, which counts a listing gone between scans as sold; it is
  in line with its other herbs, so Eye now rounds it instead of showing false precision.)
- Fixed: the shopping list (and the main window) stayed above every other window. All windows
  now share one layer: the one you last opened, clicked or moved is on top, and clicking another
  brings that one up. Only questions waiting for an answer sit above.
- Fixed: two open windows (the crafting window and Hand's auction window, for one) could draw
  through each other, their lists and buttons mixed together. Every Eye and Hand window is now
  made the same one way: the one you open or click comes fully on top.
- Crafting window: the recipe list is grouped under the game's categories again (Camping,
  Reagents, Potions, Elixirs...), in the game's order, each sorted by the column you pick. Click a
  heading to fold it. Unlearned recipes (Show unlearned) come last under their own heading.
- Fixed: "Game window" / "Show game window" brought the game's profession window back broken
  (no reagents, no Create buttons, cut short). While Eye's crafting window is up, the game's window
  is now kept at its real size off the screen instead of shrunk, so its own layout stays intact and
  it comes back exactly where and as it was.
- Crafting window, closer to the game's: the list shows only the recipes you know (All and
  Skill-up), with "Show unlearned" on All to add the rest for planning. The right side opens on the
  recipe itself as the game shows it: what it makes, its description, tools and cooldown, and every
  reagent with how many your bags hold (vendor goods like Empty Vial included), with Eye's profit
  line and Make buttons as accents. Profit, material shopping and the skill-up plan are the next
  tabs; the shopping list's filters no longer hide reagents from the recipe.
- Skill-up planner: the "Full resale" tab counted every craft as sold at today's AH price, so a
  plan could show 80 robes as a big profit when the market buys about 12 a day. The tab is now
  "Most profit". It counts only the sales the market takes in about 3 days, and only half of each
  item's daily sales (other sellers sell to the same buyers), less again when the price may not
  hold. Crafts past that count only at the vendor price, so the plan moves on to other recipes once
  an item's market is used up. Balanced uses the same share. The side panel's "If you sell the
  crafts" totals do this on every tab: AH sales for what sells, then "N more than sells: vendor".

- Eye's own crafting window: with Eye as your crafting window, opening a profession now shows a
  compact window laid out like the game's (skill bar, recipe list with search, the picked recipe's
  details, Craft / Craft all at the bottom) in Eye's theme, instead of the whole Merchant's Eye
  window. The list adds Profit, Margin and how many you can make; the right side is the recipe
  panel (profit breakdown, material shopping with Make buttons, add to list) with its Skill-up plan
  tab. "Game window" switches to the game's own window. Closing it closes the profession.
- Profession recipe lists (Professions tab and the crafting window) now open on All; Skill-up is
  the second tab.
- Materials you craft yourself get a "Make N" button wherever materials are listed (the
  Professions tab's recipe details, the recipe panel's material shopping, the skill-up plan's step):
  when the open profession window can make it (Bolt of Linen Cloth for Tailoring) and your bags hold
  less than needed, one click crafts the shortfall. Its tip says how many and why.
- Ledger: "All characters / This character" toggle at the bottom left. This character narrows every
  tab, the chart (gold on hand too) and the CSV export to the character you're logged in on. New
  trades, returned auctions, repairs, postage and flights now record which character made them, and
  the CSV has a character column. Auction house trades count for the character whose mailbox the
  mail reaches (the one who bought or posted). An item's cost is still what you paid on any
  character, since items move between them by mail. Trades recorded before this update aren't tied
  to a character, so they show under All characters only.
- Professions tab recipe list: new Margin (profit as a share of the sale, coloured like the profit
  column in the game's window) and Sells (sales a day) columns, both sortable, with short money so
  recipe names keep their room. A picked recipe's details now lead with how the profit adds up
  (sells for, AH cut, materials, profit a craft), then margin and return, sales a day and what
  buying it instead costs, then the materials and how it is learned. Every line has a hover tip,
  and the sale is held to its usual price on a spike or a thin market, as everywhere else.
- Skill-up plan beside the profession window: the recipe panel has a new "Skill-up plan" tab
  (next to "Recipe") with the same plan as the Professions tab, worked out from the skill the window
  shows, so it moves on as you craft. It leads with crafts left and gold up front, lists the steps
  (the one you're on first, with how many crafts your bags make), and shows the picked step's
  materials in your bags against what it needs, with Craft buttons. "Full plan" opens the
  Professions tab for the objective, spending limit and target. Settings > Skill-up planner can
  turn the tab off.
- Craft from Eye: "Craft" and "Craft N" buttons on the Professions tab's recipe details and on the
  plan's steps, while that profession's window is open (one click crafts one, or N in a row; moving
  stops it). With the window closed, the button says "Open <profession>" and opens it. In combat
  it waits, as the game only allows that out of combat.
- A profession opened from Eye's Professions tab keeps the game's window out of sight (it has to
  stay open for crafting), and leaving the tab closes it. Opening a profession any other way shows
  the window as usual. Settings > Skill-up planner > "Open professions from Eye out of sight" turns
  this off.
- Eye as the crafting window: the first time you open a profession, Eye asks once whether it
  should be your crafting window (like the auction house scan question). If you pick Merchant's
  Eye, opening a profession any way (spellbook, action bar) shows its page in Eye's Professions tab
  instead, with the game's window open behind it out of sight. "Show game window" on the page
  brings it back; closing Eye closes the profession. Settings > Skill-up planner > Crafting window
  changes the answer.
- With Eye as the crafting window (or a profession opened from the Professions tab), the recipe
  panel comes along: it docks beside Eye's window instead of the hidden game window, with its
  Recipe tab (profit, selling, making, material shopping and Add to list) and its Skill-up plan
  tab, and it follows the recipe you pick in Eye's list. Showing the game window moves it back.
- Merchant's Eye now works fully on its own, with no other addon installed:
  - The Professions tab and skill-up planner carry WoW: Forever's recipes and skill colours with
    them (the embedded LibProfessionDB, MIT), so planning no longer needs OneForAll. Learn levels
    not yet confirmed for Forever show with a "~", and recipes that need a specialization you don't
    have are never planned. Your own profession windows still win for materials and yield.
  - Full auction house scans: on your first auction house visit Eye asks whether it should run the
    scans or another addon already does. If Eye does, it scans only when the last scan is over 2
    hours old (Settings), waits a few seconds and steps aside if another addon scans, and keeps to
    the server's one scan every 15 minutes. A Scan button in Merchant's Hand's title bar and
    `/meye scan` ask for one by hand; the title bar shows the last scan's age.
  - Without a price addon that gives sales paces, Vendor Flips, the merchant marks and Bags list
    profitable items marked "Sales pace unknown" instead of hiding them all.
  - Settings and windows only name other addons you actually have (AHledger options, price
    sources); the Vendor Flips tab no longer suggests installing anything.
- Hand's Sell tab warns when the chosen duration is likely too short: when none of what you post
  would sell before the auction ends, or most of it would come back (losing its share of the
  deposit), from the day's sales and the cheaper stock ahead of you. It names a longer duration when
  one suits ("Sells in about 14 h at 3.0/day: 8h likely comes back mostly unsold, 24h suits it").
  Otherwise it says nothing.
- Watchlist price alerts: a new Alert box on each watchlist row, off until you tick it. Then a scan
  or search that finds the item 15% or more under its usual lowest (the middle of your looks over
  the last two weeks) says so in chat, at most once every six hours unless it falls further.
- Disenchanting is left out of Bags and the tooltip when Eye knows your characters on this realm
  and faction and none of them has Enchanting. Settings > Tooltips > "Disenchanting without an
  enchanter" (or /meye disenchant always) shows it anyway, for an enchanter alt Eye hasn't seen;
  /meye disenchant auto goes back.
- Watchlist "Sells most" column and its overview follow the stricter advice rule (a day that clearly
  stands out).

- Checked the logic behind every suggestion and fixed the ones that could mislead:
  - Crafting profit (recipe panel, recipe lists, Professions tab, the planner's figures) counted a
    single spiked or thin listing as the sale price, so a craft could look very profitable on one
    silly listing. It now holds the price to its usual level, as vendor flips and Bags already did,
    and the recipe panel says so.
  - Vendor flips, the merchant "+18s" marks and Bags now say when the prices are over a day old
    ("Prices from 3 d ago"), and the marks turn yellow: the lowest price and the count may have moved.
  - Vendor Flips' "how many to buy" now takes off what you already have up on the AH, as Hand's Sell
    tab does (a day's sales less your own listings). It says when you already have a day's sales up.
  - Restock no longer says "Buy N" for a flip that has had no recent sales on the AH: it shows
    "Not selling" instead.
  - The watchlist's "list on Monday evening" advice spoke after 4 days of looks, so one busy
    Tuesday was enough. It now needs most weekdays seen, the busiest on two dates, and that day
    clearly above the rest; until then it says why there is no advice yet.
  - Bags says when a stack would take more than a week of sales to sell on the AH ("about 50 days of
    sales at 4/day").
  - My Auctions: an undercut by someone selling under your floor (what you paid, else the vendor
    price) is now "Under your floor", not "Undercut". It isn't offered to cancel, since a repost
    couldn't beat them without a loss and cancelling loses the deposit. A repost is never priced
    under your floor.

- Selling something you craft (never bought): Hand's price floor and "Your cost plus margin" now
  count what its materials cost at today's AH prices (the recipe panel's figure, from recipes Eye
  has seen in your profession windows), so the suggested price never goes under your materials.
  The floor line says "(materials ...)". Settings > Selling > "Floor for items you craft" switches
  back to the vendor price only. Items you bought still use what you paid; nothing goes under the
  vendor price.
- Fixed wrong figures found by a check of every computed number:
  - Ledger By item, Resales and their totals for Today, 7, 30 or 90 days only charged what you
    bought inside the period. An item bought before the period and sold in it counted its whole
    sale as profit, so these tabs disagreed with the Summary tab. Profit now takes off your average
    price paid over all your buys of it, as the Summary does, and Resales lists everything you
    bought and then sold in the period.
  - Ledger Summary's "Profit per day" divided by the calendar days the period touches (8 for 7
    days, 31 for 30), so it read about 12% low on 7 days. It now divides by the period's length.
  - Vendor purchases of goods sold in stacks were recorded at the rounded-up price of one times the
    count: 200 arrows for 10c went in the ledger as 2s. They now record the stack's real price.
  - "This version" prices of random-stat gear from an auction house search divided the price of
    one by how many identical auctions were grouped at it (three at 40s each read as 13s 33c).
  - The detailed tooltip's "Your N are worth" used the lowest listing before the AH cut, while
    Inventory and Bags value the same items after the cut (spikes held to the usual price). It now
    gives the Inventory figure and says it is after the cut.
  - The shopping list's total tip said it included vendor goods; it doesn't (they show on their
    rows), and now says so. Restock's Have tip now says it counts the bank too, as it always did.

- Clearer at a glance, starting with the recipe panel and Vendor Flips (the Ledger Summary's approach
  carried further). The recipe panel's Profit box opens on how the profit adds up: the sale before
  the AH cut, the cut, the materials, then the profit after the cut. Sales pace, margin and buying
  it instead are one click away on its Selling tab; what you can craft, levelling and the AH/vendor
  split of the materials on Making. A picked vendor flip leads with its profit each (after the AH
  cut), then the sum that makes it, then the rest under "Good to know". Every line has a hover tip,
  and so do Vendor Flips' column titles.
- The skill-up planner leads with two figures, gold up front and crafts (with the skill range).
  What it costs (materials, recipes, total), the materials to get and where to learn moved behind
  the side box's Cost, Materials and Learn tabs. What the crafts sell for sits apart as "If you
  sell the crafts".
- Inventory leads with your net worth, and its All tab shows one "Where" column (bags, bank, mail,
  AH) in place of four count columns; each place's tab shows that place's count. Items, gold and
  net worth at the bottom read as a sum.
- Bags leads with "Best value, all of it", and the totals at the bottom add up to it (AH after the
  cut, vendor, disenchant).
- A picked Watchlist item leads with its advice ("Sells most on Tuesday..."), then the price chart,
  with the day-by-day table on a By weekday tab.
- The shopping list's money box reads as a sum (your gold, the list's cost, left after buying).
- Hover tips on the column titles of Inventory, Bags, Watchlist and the planner, and on overview
  cards.
- Restock: the overview's expected flip profit counted each item's whole flipping history for
  every one still to buy; it now uses the profit per item (all sales together, divided by how many
  sold). The list's and detail box's "Flip profit" was that whole-history figure, so it now says
  "Profit so far" with how many sold. The picked item's long names are cut to fit.
- Hover tips on the column titles of Restock, the Ledger's By item, Resales and History tabs and the
  profession recipe lists (before or after the AH cut, actual or estimate).
- Merchant's Hand: Sell's money column reads as a sum (Buyers pay, AH cut, then You get in gold
  with a line above it); the deposit sits apart. My Auctions no longer shows empty labels with
  nothing picked, its picked auction's lines have tips, and the bottom's worth says it is at buyout,
  before the AH cut. Search & Buy's "Mkt" column is now "% of market". Every one of these has a
  hover tip.
- Settings: hover tips added to the options that had none (the AH cut, what sales count at, the
  merchant markers, restock marks, the bank as owned, keeping list items).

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
