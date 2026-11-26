# Merchant's Hand

Auction house helper for WoW: Forever, and the companion to
[Merchant's Eye](https://github.com/MaddMind/Merchants_Eye). Eye tells you what is worth doing;
Hand does it at the auction house.

## What it does (0.2)

One window in place of the game's auction house window (hidden while Hand is open; **Game AH**
brings it back), or beside auxForever's window when aux is loaded. Two tabs:

**Search**
- Type one or several searches separated by `;`, with filters after `/`:
  `linen cloth/exact; wool cloth/exact`, `/rare/weapon/20-30`, `silk/<1g/<80%`, `/armor/+agility`.
  Filters: `exact`, `usable`, a quality, an item type, a subtype (`cloth`, `plate`, `1h`, `2h`,
  `dagger`, `bow`...), an armor slot (`chest`, `feet`, `finger`...), a level or range, `<price`, `<NN%` of market,
  and stats with `+` (read from the tooltip: `+agility`, `+shadow spell damage`).
- Or use the dropdowns: quality, type, subtype, slot, stats (several at once), level (Tab moves
  between the boxes), Exact, Usable.
- Favorites and recent searches on the right: **Save** keeps the whole search, dropdowns included;
  click one to run it, right-click to remove it. Closing the window clears the search.
- Results: name, quantity, lowest price, and % of Merchant's Eye's market price (green at or
  under 80%). Click a header to sort.
- Buy: commodities by quantity (the cost walks the listings), then **Confirm** on the game's
  quote; other items: pick an auction, **Buy**, then **Confirm**.
- Merchant's Eye's shopping list can send its materials here (**Search in Hand**), with how many
  you need filled in.

**Post**
- The commodities in your bags. Pick one and Hand searches its live listings and suggests a price
  and quantity. Pricing dropdown: undercut the lowest (by an amount), match the lowest, market
  price, a percent of market, or your cost plus a margin. Your choice is remembered per item.
- Never below your **floor**: what you paid (from Eye's ledger) or the vendor price, after the cut.
- Quantity: about a day's sales (from Eye), minus what you already have listed.
- **Post** puts it up; if the game warns that a price is unusual, the button turns into **Confirm**.

Works without Merchant's Eye (live listings only, no costs, market or sales pace).

## Commands

`/mhand` window · `/mhand search` · `/mhand post` · `/mhand status` · `/mhand undercut 1c` · `/mhand duration 12|24|48` ·
`/mhand auto on|off` (open with the auction house)

## Install and update

Clone this repository into `Interface\AddOns\MerchantsHand`, then double-click
`Update-MerchantsHand.bat` (or a desktop shortcut to it) to update.

## Tests

`lua5.1 Tests/run.lua` and `lua5.1 Tests/load.lua` from the addon folder.

## Next

Undercut watch on your auctions.
