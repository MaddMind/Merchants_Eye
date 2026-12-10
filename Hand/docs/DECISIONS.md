# Architecture decisions

History from when Merchant's Hand was its own addon. Since 0.5 it is part of Merchant's Eye and
new decisions go in ../../docs/DECISIONS.md; `MerchantsHandAPI` and "each works alone" below are
superseded there (2026-11-30, step 4 of the merge).

Newest first. Design: https://claude.ai/artifact/2cm6e6vpxNfD9XQetfpP4f

## 2026-11-26 Category tree and Filter side panel
Aj compared auxForever's labeled filter form with the game's own Browse Auctions and chose a
category tree plus filters; then pointed out the game keeps its filters in a side panel opened by
Filter. So: the tree (Query.TREE, our own data: classes, subclasses and inventory types, armor
types opening into slots) picks the item class filters; Filter > opens a panel with level range,
Usable only, rarity checkboxes (all ticked = no filter), stats and price caps; Results and
Favorites are tabs beside the tree. The window is 860 x 560.

## 2026-11-26 Hiding the game's AH; menus; favorites
Aj asked to hide the game's auction house window. It must stay open (closing it ends the AH
session), so while Hand is open it is scaled down, made transparent and click-through, and put
back when the AH closes; a title bar button shows it again (remembered). It is left alone while
auxForever is loaded, since aux manages it. Closing Hand while it hides that window closes the AH.
Dropdown menus close on a click anywhere else (a clear full-screen frame under the menu), on a tab
change, and when their window closes. The search forgets its text, dropdowns and results when the
window closes; Save keeps the whole search (dropdowns written in as filters) as a favorite.

## 2026-11-26 Search, buying and pricing modes
Aj asked for search like auxForever's in usability (no code taken): several searches at once,
filters, dropdowns, stats, a nice window. Our syntax: `;` between searches, `/` before filters.
The auction house cannot filter by stats, so stat filters are checked against each result's
tooltip (C_TooltipInfo.GetHyperlink on `item:ID::::::suffix`): every word of the filter must start
a word on one tooltip line, so "+shadow spell damage" matches "damage done by Shadow spells" and
"+7 Shadow Spell Damage". Items whose data is not loaded yet are checked again on
GET_ITEM_INFO_RECEIVED. Dropdowns are our own small menu, not UIDropDownMenu or the 11.0 menu
API, so they do not depend on which the client has. Buying is always two clicks on a shown price:
commodities Start/ConfirmCommoditiesPurchase; other items PlaceBid at the buyout of the auction
you picked (your own auctions left out). Posting gained pricing modes (undercut, match, market,
% of market, cost + margin), remembered per item; the floor still applies to all of them.
`MerchantsHandAPI.SearchItems({ {id, qty} })` lets Eye's shopping list run exact searches here.
Not verified on Forever: browse filters (ExactMatch, quality flags), PlaceBid and
AUCTION_HOUSE_PURCHASE_COMPLETED.

## 2026-11-26 Eye informs, Hand acts
Aj split the auction house work into this addon. Anything that spends gold or posts or cancels
auctions is here; anything that shows or compares is in Merchant's Eye. Eye stays the information
hub: the trade ledger and the account-wide holdings and needs view live in Eye (Aj, 2026-11-26).
Hand reads Eye only through `MerchantsEyeAPI` version 1 (another version counts as missing) and
publishes `MerchantsHandAPI`. Neither reads the other's saved variables; each works alone.

## 2026-11-26 No code from other AH addons
auxForever ships no license; AHledger and UI-Plus are All Rights Reserved. Nothing is copied from
them. Hand never hides, moves or changes auxForever's window; it only reads whether it is shown.

## 2026-11-26 Posting suggestions
Price: 1c (configurable) under the cheapest listing by someone else; your own listings are read
from numOwnerItems and kept apart. Floor: the lowest price whose sale, after the cut (rounded down
like the game's), returns your average cost from Eye's ledger and beats the vendor price. When the
lowest seller is under the floor, the floor is suggested and shown in orange. Nobody listing: Eye's
median. Quantity: about a day's sales (Eye's sales pace, at least 1) minus what you have listed,
because Aj was undercut after listing several; unknown pace posts everything.
Posting calls C_AuctionHouse.PostCommodity straight from the click, one post at a time; success is
AUCTION_HOUSE_AUCTION_CREATED, and AUCTION_HOUSE_POST_WARNING turns Post into Confirm
(ConfirmPostCommodity). Not verified on Forever: those events and arguments, the deposit, the 5% cut.

## 2026-11-26: Result conditions and tab names
- "Only show auctions where" conditions (price each, % of market, below market by, vendor pays
  more, tooltip says) live in the Filter panel with Match All/Any, inspired by aux's usability
  (no code copied). Conditions check the browse row's lowest price; a condition that can't be
  checked (no market price, no vendor price) doesn't hold.
- A condition alone (e.g. `/vendor`, `/<5g`) is a search, as it already was from the panel.
- Tabs named for what you do: Search & Buy, Sell, and (next) My Auctions (Aj).

## 2026-11-26: My Auctions and the game's categories
- My Auctions tab: owned auctions (QueryOwnedAuctions), each checked against the lowest other
  seller (commodities through Search, items through an item search; your own listings are left
  out). Cancel is two clicks and shows GetCancelCost. A watch runs on AH open and reports in chat.
- The category tree comes from the game's own AuctionCategories when the AH UI has built it, so it
  matches the game exactly; the built-in tree (now with subcategories for every class) is the
  fallback. A tree pick is saved as a path token (`/in armor > cloth > chest`).

## 2026-12-10: One deposit rule (Core/Deposit.lua)
- Aj saw Black Rose (sells for 12s 50c, 24h) show a 1c deposit when posting and 7s 50c when
  cancelling. The sale mail for that auction paid back 7s 50c, and every deposit Hand recorded at
  post time matched vendor price x qty x 5% / 20% / 60% (2h / 8h / 24h), rounded down on the whole
  stack, 1c minimum. So 7s 50c was right.
- Posting, cancelling, the repost queue and the ledger now all use ns.Deposit. The vendor-price
  rule comes first; the client's CalculateCommodityDeposit/CalculateItemDeposit are only used when
  the vendor price is not known. Gear posted outside Hand now gets an estimate too.
- Hand measures what each post took from your gold and keeps the last 20 checks
  (/meye deposits [item] [qty]), and remembers the measured amount for cancelling.
- A sale pays the deposit back: it is not a cost in floors, profit or the ledger. An auction that
  expires or is cancelled loses it: the ledger now records that on the failed entry and the report
  takes it off "Profit after those costs".
