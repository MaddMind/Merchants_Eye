# Architecture decisions

Newest first. Design: https://claude.ai/artifact/2cm6e6vpxNfD9XQetfpP4f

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
