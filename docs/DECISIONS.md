# Architecture decisions

Newest first. Discovery report: https://claude.ai/artifact/6AeNecHgrh61B7JssJoZcd

## 2026-12-03 Vendor Flips: ForeverDB as an optional source of unvisited merchants
The owner chose to add merchants not visited yet from ForeverDB (a separate LoadOnDemand data
addon, ~12 MB, global ForeverDB, plain tables, no API). Never a dependency: not in ## Dependencies
or ## OptionalDeps (OptionalDeps would load it at login). Eye/Vendor/ForeverDB.lua loads it with
C_AddOns.LoadAddOn (or LoadAddOn) the first time the Vendor Flips tab opens, once per session, and
only when C_AddOns.GetAddOnInfo lists it and it is not disabled; if another addon already loaded
it, its table is used as is. Missing or switched off: the footer says what installing / turning
it on adds. Nothing of ForeverDB is copied into the repo or saved; tests use a few hand-written
entries in its shapes.
Read: vend (item -> NPCs), vp / vendx (price for a stack), npc (name), nfac (only NPCs friendly to
the player's faction), spm (map spots 0-1000, the current zone's first, else the lowest map ID),
else spw (world spots, through C_Map.GetMapPosFromWorldPos when the game has it, else no place),
umap (map name when the game has none). Price per unit: ForeverDB's own, else the price Eye
recorded for the item at any merchant (db.vendor), else the item is left out (never guessed from
the sell price). No stock data. Merge: a visited merchant matches by NPC ID, else by name in the
same zone; what you recorded there wins item by item, ForeverDB's other items stay, marked, and
its place fills in a missing one. Rows from it: grey merchant name, "not visited", and a line in
the detail box. Built per faction and zone, cached until a merchant visit.
Not verified in game: that ForeverDB loads on demand on Forever with GetAddOnInfo's reason for a
LoadOnDemand addon, the frame hitch of loading 12 MB, and GetMapPosFromWorldPos's argument order.

## 2026-12-03 Vendor Flips tab: merchants you have visited
Aj asked to see, while questing, which vendors in the current zone sell something that flips at
a profit on the AH. Opening a merchant now also saves the merchant itself in
MerchantsEyeDB.merchants[faction][key] (key: NPC ID from UnitGUID("npc"), else "name@map"):
name, npc, zone, map (uiMapID), x, y (0-1), t, and its gold offers { [itemID] = { p, limited, n } }
(n = stock left when limited). Additive: db.vendor rows are unchanged, no migration. Keyed per
faction, not per realm/faction market like the ledger (Core/Faction.lua's SPLIT): db.vendor is
account-wide, and merchants are the same world on every realm but differ by faction (faction
unknown is saved as "Neutral"). The place is the player's own position while the window is open;
a cave or building map (mapType above Zone) is climbed to its zone, so "This zone" and the
coordinates use the map people know. Every map call is guarded (missing function or error: the
part is left out, the merchant keeps the place saved before, or is kept by name only).
Flips are worked out when the tab draws (Eye/Vendor/Flips.lua, pure) with VendorDeals.Evaluate on
today's quotes and the vendor settings' minimums, one row per merchant and item; sorted by profit
each x how many to list (about a day's sales, at most the stock left when limited, one when sold
out). Part of the vendor module: nothing is saved and the tab is gone while it is off. Main window
tabs are 112 wide so seven fit. W.Fit cuts long names in table cells and the detail box with
"...", as the game does by itself, so the UI test sees the same cut.
Not verified in game: C_Map.GetBestMapForUnit / GetMapInfo / GetPlayerMapPosition and
C_Map.SetUserWaypoint + UiMapPoint + C_SuperTrack on Forever (no button without them), the GUID
format for merchants, and that ZONE_CHANGED_NEW_AREA fires on Forever.

## 2026-12-02 Crafted items are costed from their materials in the ledger
Aj sold Azure gloves crafted from Heavy Leather bought on the AH, and the ledger showed the whole
sale as profit: it never links materials to the item made from them. Now a sold item with no
purchase of its own (at any time) that Eye knows a recipe for (MerchantsEyeDB.crafts, learned from
the profession window and saved, so it works with the window closed) costs, per item, the sum of
material qty x unit cost / the recipe's average yield ((min + max) / 2). A material's unit cost is
your average paid price from the ledger's own buys, all time (AH or vendor; by ID, else by name),
else the recipe panel's price (Crafting.ReagentPrice over Market.CraftPrices: lowest listing,
median, vendor price, or your craft cost). One material with no price at all means no cost: the
item stays as before. Market prices are today's, not the day of the sale.
Ledger.lua stays pure: the resolver (Eye/Ledger/CraftCost.lua, ns.LedgerCraftCost) is handed in
as opts.craftCost to Ledger.Summary / ForItem and Report.Build. costKnown still means "you bought
it"; the new costFrom is "paid", "materials" or nil, with costEach and the materials detail. The
By item list marks such profit with * (~ stays "nothing bought, whole sale"), the detail box says
"Cost: made from materials, X each" and lists each material with where its price came from, the
tooltip says "Your profit, less materials", MerchantsEyeAPI.GetTrades adds costFrom and costEach,
and the Summary's "where the profit came from" has its own "Crafted, less materials" row.
No double count: the report's profit is realised profit per sale, not cash flow; buying is only
ever "spent". Charging the materials to the crafted item moves them into "what the sold items
cost you", and materials used by crafted items that sold come out of "bought, not sold yet".
No saved data changes and no new setting (on by default). Not verified in game: that
C_TradeSkillUI.GetRecipeSchematic answers with the profession window closed on Forever (the
recipe panel's intermediate pricing already relies on it; if it fails the item is left as before).

## 2026-12-02 Fixes from the independent review of parts A and B
One count of what is left to buy: the list counts every purchase, its own or Hand's, in its
Buy.Watch, which runs first (Buy now tells watchers before the window that started the purchase).
A recipe material (including one set to Craft, bought finished) becomes a mail receipt, same
MerchantsEyeDB.mail format; the rest comes off the "Other items" row, which never counted
receipts. Hand lowers what the list asked for by what was bought, capped at the list's own "left
to buy", after every purchase. A non-commodity buyout counts 1 (the order carries qty), not the
group of identical auctions. Receipts are not dropped by Clear: they are mail still on its way.
Stuck states: a warned post is given up when its price, quantity or duration changes (Confirm
never posts values no longer shown); the popup redraws when a stopped purchase fails and moves on
when Hand bought its material; Hand's waiting price goes with Hand's window; Buy's price timer no
longer ends a purchase confirmed meanwhile (found by the new timer mock); the list's status says
when Hand is buying or the old Hand addon blocks it. Edit boxes note their row on focus and save
only a changed number; the recipe panel keeps a count being typed but +/- always rewrite it and
another recipe picked saves the typed count for its own recipe first. MerchantsEyeAPI stays
VERSION 1: additions are additive, callers check that a function exists. The test mock now has
real focus, ignores clicks on disabled buttons and runs long timers (M.Advance). Not changed: the
scan banner hook stays at login (module gating; only the banner is at stake).

## 2026-12-02 Small UX wins from the review (part B)
Plain fixes with no product trade-off; owner decisions (docking and strata at the AH, naming
"Hand" in Eye's text, one window, slash command habits, confirm-flow rule) stay recommendations.
Sell tab: the picked duration and pricing are green, as Hand's toggles are when on. The list says
buying is off (and the buy module's description names the list's Buy buttons). The vendor-goods
setting says it is the recipe panel's; the list always leaves vendor goods off and now says how
many. The settings' reload row follows Modules.ReloadPending(). Money is coin-coloured in the
list, its buy popup and the recipe panel too; "AH cut" everywhere. "Stop watching" takes two
clicks since the price history goes with it. An empty list says how to fill it. /mhand's
switched-off line carries Hand's prefix (Modules.Guard takes a printer). New harness screens for
the hand-off states: list buy popup (quote and Confirm), list while buying, list with buying off,
empty list, and Hand's Search & Buy while the list's purchase waits. No saved data change.

## 2026-12-02 UI fixes from the review (part A)
One purchase at a time, owned by the window that started it: Buy.Confirm(from) / Buy.Cancel(from)
act only on the caller's order, so Hand's Buy can no longer pay for the list's quote and Hand's
search boxes no longer cancel it; Buy.Watch(fn) tells every window about every purchase (Buy
buttons grey while the other window buys; the list says so instead of doing nothing). A list
material bought in Hand's tab is kept as a mail receipt (same MerchantsEyeDB.mail format) and
Hand lowers its "need". Hand's "Shopping list" button reads the list window's own "left to buy"
(ListWindow.Remaining, exposed additively as MerchantsEyeAPI.GetShoppingNeeds; GetShoppingList is
unchanged). An AH close reports a waiting order as cancelled, and closes the shopping list only if
it opened by itself and is still its own window. A post waiting on the game's price warning is
not given up by the answer timer. Hand's dead "AH cut without Merchant's Eye" row is gone (the
saved key stays). Smaller: ledger search before the 500-row cap, totals follow the search, stale
Inventory pick dropped, the open tab redraws after a setting or a scan, buttons for switched-off
parts hidden, typed counts saved to the row they were typed in, Hand's quantity starts at 1,
favorites scroll. Left for a game check: docking beside a shrunk AH (U9/U10), a late purchase
answer after the timeout (U11), refresh cost in Bags (U24), strata against the game's settings
(U25). No saved data format change.

## 2026-12-02 Cleanup after the merge (load order, leftovers)
Behaviour-preserving cleanup from the post-merge review, no saved data format change.
Load/init: Hand's ReplicateItems hook (scan banner) is added through the "hand" module's events and
does nothing while Hand is off, so it never goes in with all of Hand off or blocked by the old
addon (Tests/modules.lua checks it). The realm/faction swap at login now runs before every
module's PLAYER_LOGIN handler (registered in Core/Modules.lua, the first file after Events.lua),
so a gold reading can no longer land in the previous market when the faction was unknown at
ADDON_LOADED. The old-Hand message no longer offers deleting its folder, which would skip the
one-time import. Leftovers: "is Eye / is Hand there" guards, the RecordError/Errors aliases,
dead definitions, LiveAH.Forget for Buy instead of writing LiveAH's table. Shared where identical:
Hand's Text/Tab/backdrop/quality colours point at Core/UI/Widgets.lua, Eye windows use W.Money and
W.Icon, one aux "shown" check, one item-class helper, Hand's settings use Core's fill (saved lists
kept whole). Kept apart on purpose, since merging would change what a player sees or what Hand
queries: Hand's Box/Button/Check/Edit/Dropdown/Toggle and settings builder, the item-name fallback,
the commodity guess for unloaded items, the two search queues (A8), and the two chat prefixes.
"watch" now has its default switch.

## 2026-11-30 One purchase path (step 5 of the merge)
Eye's Integrations/Buyer.lua is gone: the shopping list's Buy and Confirm go through Hand's ns.Buy
(Hand/Integrations/Buy.lua) with from = "list", so every call that spends gold is in Hand again,
as "Eye informs, Hand acts" intended. Same two clicks, same 10% rise warning. Buy reports to the
Search & Buy tab (Buy.onUpdate) for its own orders and to Buy.Listen(from, fn) for others; the list
keeps its mail receipts itself. Nothing is bought while the "buy" module is off, and the list then
shows prices without Buy buttons. The list never cancels a purchase it did not start.

## 2026-11-30 Merchant's Hand runs inside Merchant's Eye (step 4 of the merge)
Hand's files are in MerchantsEye.toc (0.5.0). Its parts are modules: buy (Search & Buy), sell,
auctions; its shared files (window, search, browse, scan, settings) register as "hand", a group that
runs while any of the three does. Hand keeps its own folder layout under Hand/ rather than
Eye/<Module>, since most of its files serve more than one tab. Names that clashed with Eye's became
ns.HandConfig, ns.HandWidgets, ns.HandSettings, ns.HandPrint, ns.handTitle; Hand's Currency and
Events were dropped for Eye's (Currency.Parse moved to Core). Saved data: MerchantsEyeDB.hand (ns.hand)
with Hand's own schema. MerchantsHandAPI is gone (ns.Hand.SearchItems for the list's "Search in
Hand"); Hand reads Eye through ns.PublicAPI directly. MerchantsEyeAPI stays for other addons.
Hand's settings are a subcategory of Eye's page. The old, full MerchantsHand addon is recognised by
its MerchantsHandAPI global: while it is loaded, Hand's modules stay off that session and chat says
to run its update. The retired stub carries only MerchantsHandDB, which is copied into
MerchantsEyeDB.hand once (never deleted).

## 2026-11-30 Merchant's Hand's code and history in Hand/ (step 3 of the merge)
Hand's repository was merged in with its history (its files moved to Hand/ first). Hand/ is not
in MerchantsEye.toc yet, and WoW ignores a .toc inside a subfolder, so nothing of it loads until
step 4. Its tests still run from Hand/ (CI runs them too). Dropped: luac.out (a stray build file)
and Hand's update script, which stays in the Hand repository for the retired stub.

## 2026-11-30 Folders by module (step 2 of merging Merchant's Hand in)
Files moved, none changed: always-on code under `Core/` (`Core/Services`, `Core/Integrations`,
`Core/UI`), each module under `Eye/<Module>/`. The .toc keeps the same load order. Tests/modules.lua
now also fails when two files set the same name on `ns` (Hand shares ten names with Eye), when a
file in `Eye/` uses `ns.On`, or when it registers under another module's id.

## 2026-11-30 Module switches (step 1 of merging Merchant's Hand in)
Aj chose to merge Merchant's Hand into this addon, keeping the name, folder and MerchantsEyeDB,
with every part switchable so it could later ship as a core plus optional folders. Plan:
https://claude.ai/artifact/3FVr8nU86qDsZvJ9b8WNTf . Modules (Core/Modules.lua): tooltip, crafting,
vendor, ledger, bags, shopping. A module's files register events through
`ns.Modules.On(id)`; its handlers are only registered with the game when it is on, so its hooks,
frames and recording never start. Switches are read once at ADDON_LOADED and apply after /reload,
since a tooltip or function hook cannot be removed. Data, price sources, LiveAH, the version
recorder, the main window and settings stay core. A switched-off module's commands and tabs say so,
and MerchantsEyeAPI leaves out its data (GetTrades nil without the ledger, GetShoppingList empty
without the list). Tests/modules.lua loads the addon with each module off.

## 2026-11-26 Search in Hand
Aj asked for a shopping list button that sends the materials to Merchant's Hand's search window
instead of buying here. "Search in Hand" shows only when `MerchantsHandAPI` version 1 with
`SearchItems` is present; it sends { id, qty, name } for everything left to buy, and Hand runs one
exact search per material with the quantity filled in. Eye's own Buy buttons stay for Eye alone.

## 2026-11-26 Public API for Merchant's Hand
Aj started a companion addon, Merchant's Hand (github.com/MaddMind/Merchants_Hand), for the
things Eye does not do: posting, undercut watch, buying from the AH window, account-wide views.
Rule: spending gold or posting/cancelling goes in Hand; showing and comparing stays in Eye. Eye
publishes `MerchantsEyeAPI` (VERSION 1, Integrations/PublicAPI.lua): quotes, sale price, pace,
AH cut, ledger cost basis and the shopping list, all as copies. Hand never reads MerchantsEyeDB,
and each addon works without the other. Design: https://claude.ai/artifact/2cm6e6vpxNfD9XQetfpP4f

## 2026-11-26 Pluggable market sources
Aj asked to be able to choose market data sources other than AHledger. Each source is an adapter
in `Integrations/` registering `{ id, label, credit, caps, IsAvailable, GetQuote }` with
`Core/Sources.lua`. Lookup walks the user's order and returns the first source with a price;
quotes are never mixed field by field across sources, so age and market stay consistent.
Adapters use only each addon's documented public API: AHledgerAPI v1, Auctionator.API.v1,
AuxForeverAPI v1. An unknown API version is treated as unavailable rather than guessed at.

## 2026-11-26 Shopping lists are ours; buying is not
AHledger has no list API. Aj chose: our own saved lists with live AH prices per material,
purchases made in the native AH or auxForever, and an optional export as an AHledger
`AHL-LIST:1:` line for `/ahl list import`. No protected purchase calls in this addon.

## 2026-11-26 No code reuse from installed addons
AHledger and AHledger UI-Plus are "All Rights Reserved"; auxForever ships no license. Nothing is
copied from them, and no internal saved data (AHledgerDB etc.) is read.

## 2026-11-26 Integer copper, pure services
All money is integer copper. Fees are basis points (500 = 5%) and round down; the rounding is
unverified against a real Forever invoice. Services take and return plain tables so they are
tested outside the game.

## 2026-11-26 Shopping list window and live auction prices
The list window reads live commodity listings only: it sends searches (one at a time, honouring
the AH throttle) and also reads listings the game loads when the player opens an item. It walks
the cheapest listings for the list's quantity, leaving out the player's own auctions. Clicking an
item fills the game's own AH search box; buying stays in the game's window. Panels are solid
(opacity 1) so names behind them never show through; schema 2 migrates the old 0.92 default.

## 2026-11-26 The list is grouped by recipe
"Add to list" stores the recipe, its craft count and its materials per craft, so the craft count
can be changed on the list and the materials follow. Owned stock is handed to the recipes in list
order so a stack is counted once; vendor goods are left off. The game's auction house shows one
search at a time, so Search and Search all step through the materials (Next item) while live
prices for all of them load in the background. Older loose items show under "Other items".

## 2026-11-26 Searching through auxForever
auxForever hides the game's auction house window (shrunk, invisible) while its own window
(public name `aux_frame`) is open, so searches sent to the game's window showed nothing. With aux
open, Search and Search all build one aux search, `name/exact;name/exact;...`, in a copy box to
paste into aux's search box; aux lists every item at once and handles buying. auxForever has no
public API to start a search and its modules are private, so nothing in aux is called or changed.
No live queries of our own are sent while aux is open, so they cannot cut into its scans.

## 2026-11-26 Buying inside Merchant's Eye (reverses "buying is not")
Aj chose Buy buttons in our own window over pasting a search into auxForever. Every purchase is
two clicks: Buy asks for the exact price (StartCommoditiesPurchase), Confirm pays it
(ConfirmCommoditiesPurchase); both run straight from the click, one purchase at a time, with a
warning when the quote is over 10% above the search. Only commodities are bought. Purchases
arrive by mail, so each is kept as a receipt (MerchantsEyeDB.mail) and counted as owned until the
bag count rises by that much (dropped after 30 days). The AHledger export and the aux search line
were removed at Aj's request.

## 2026-11-26 Item tooltips
Added through TooltipDataProcessor's item post-call, after other addons' lines. Basic, Shift and
Alt levels (keys configurable, "always"/"never" allowed). Waylaid crates are skipped by default
(auxForever prices their bundles; a crate is found by the "Fill the crate" Use text). Nothing is
drawn while AHledger's own tooltip block is on (AHledgerAPI.IsTooltipOn), so prices never show
twice. The used source's credit line ends the block. Disenchant value and craft-or-buy are not
in yet: no data source for disenchant results.

## 2026-11-26 Vendor flips
Aj asked for AHledger-style "+profit" markers on merchant items worth buying to resell, and the
flip in the merchant tooltip. Our own design (no AHledger code seen or copied): sale price is the
lower of the lowest listing and the median, so one high listing never makes a flip look good;
profit is per unit after the configured AH cut. Markers need profit >= 1s and >= 1 sale a day by
default; unknown sales pace is not marked unless the minimum is 0. Suggested quantity is about a
day's sales (capped at stack size) because Aj was undercut after listing several. The tooltip flip
shows even when AHledger's own tooltip hides the rest of our block, since it is ours alone.
Not verified in game: merchant button names (MerchantItemNItemButton, GetID = merchant index) and
the MerchantFrame_UpdateMerchantInfo hook on Forever.

## 2026-11-26 Trade ledger
Aj asked for a "vendor sells for" tooltip line and a TradeSkillMaster-style itemized ledger
(spent, received, profit per trade). Our own code; nothing from TSM or AHledger. Sources:
BuyMerchantItem (post-hook, open merchant's price), C_Container.UseContainerItem while a merchant
is open (vendor sales at the item's sell price), and auction house mail invoices
(GetInboxInvoiceInfo "buyer"/"seller") read on MAIL_INBOX_UPDATE, which covers trades made through
auxForever or the Blizzard UI too. Invoices have no ID, so one is recognised by its contents plus
its arrival time (from days left) within two hours; marks expire after 31 days. Items are grouped
by name because sale invoices carry only the name. Profit = sales - cut - average cost x units
sold. Saved in MerchantsEyeDB.ledger, capped at 5000 entries.
Not verified in game: invoice fields for commodity mail on Forever, that BuyMerchantItem's
quantity is in items, and that a failed vendor buy (bags full) never records.

## 2026-11-26 Scope: decisions, not auction posting
Aj: Merchant's Eye shows market data for decisions (vendor flips, profitable or levelling crafts
supplied from the AH). A posting helper and undercut watch were declined: they belong to an AH
addon (auxForever now; maybe our own later, "not the time yet"). Approved and built: craft or buy
in the recipe panel, bag appraisal, and a restock list derived from the ledger's vendor flips.

## 2026-11-26 Waylaid crates are ours
Aj now wants nothing left to auxForever, so crate tooltips are on by default (settings schema 3
migrates crate = true). Bundles are parsed from the "Fill the crate with any bundle from the
following list:" text ("- 40 Silk Cloth"); any one bundle fills a crate. Names resolve to item IDs
from names we have seen or the game's item cache; unseen items say so. Buying the fill stays with
Merchant's Hand (agreed with that thread); Eye puts the cheapest fill on the shopping list.
