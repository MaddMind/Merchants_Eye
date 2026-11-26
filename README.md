# Merchant's Hand

Auction house helper for WoW: Forever, and the companion to
[Merchant's Eye](https://github.com/MaddMind/Merchants_Eye). Eye tells you what is worth doing;
Hand does it at the auction house.

## What it does now (0.1)

- **Post window**, opens beside the auction house (or beside auxForever's window).
  Lists the commodities in your bags. Pick one and Hand searches its live listings, then suggests:
  - **Price**: 1c under the lowest *other* seller (your own auctions are never undercut), but never
    below your **floor**: what you paid (from Eye's ledger) or the vendor price, after the AH cut.
  - **Quantity**: about a day's sales (from Eye), minus what you already have listed. Without a
    known sales pace, everything you have.
  - Type your own price (`1g 2s 3c`, `25s`, `1.5g`) or quantity; the totals show the cut and deposit.
  - **Post** puts it up. If the game warns that a price is unusual, the button turns into **Confirm**.
- **Price all** searches every item in the list, one at a time, honouring the AH throttle.

Works without Merchant's Eye (live listings only, no costs or sales pace).

## Commands

`/mhand` post window · `/mhand status` · `/mhand undercut 1c` · `/mhand duration 12|24|48` ·
`/mhand auto on|off` (open with the auction house)

## Install and update

Clone this repository into `Interface\AddOns\MerchantsHand`, then double-click
`Update-MerchantsHand.bat` (or a desktop shortcut to it) to update.

## Tests

`lua5.1 Tests/run.lua` and `lua5.1 Tests/load.lua` from the addon folder.

## Next

Undercut watch on your auctions, a shopping tab that buys Eye's list, browse and search.
