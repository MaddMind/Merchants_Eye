# Merchant's Hand

Auction house helper for WoW: Forever, and the companion to
[Merchant's Eye](https://github.com/MaddMind/Merchants_Eye). Eye tells you what is worth doing;
Hand does it at the auction house.

## What it does (0.2)

One window in place of the game's auction house window (hidden while Hand is open; **Game AH**
brings it back), or beside auxForever's window when aux is loaded. Two tabs:

**Search & Buy**
- The game's category tree on the left: Weapons (One-Handed, Two-Handed, each weapon type),
  Armor (Cloth, Leather, Mail, Plate open into slots; Shield, Relic, Back, Neck, Finger, Trinket...),
  Containers, Consumables, Trade Goods, Ammo, Recipes and more. Click the picked one again to clear it.
- **Filter >** opens a side panel, like the game's: level range (Tab moves between the boxes),
  Usable only, a checkbox per rarity, stats (several at once, read from the tooltip), price each at
  most, and % of market at most. The button shows how many filters are on.
- **Only show auctions where**, in the same panel: price each at most, % of market at most, below
  market by at least, a vendor pays more than the price, and the tooltip says some text. **All**
  or **Any** of them must hold. **In words** reads the whole search back in plain English.
  Typed: `/below 50s`, `/vendor`, `/tooltip unique` (or `/has unique`), `/any`.
- The search bar takes a name (**Exact** for an exact name), several searches with `;`, and typed
  filters after `/`: `linen cloth/exact; wool cloth/exact`, `/cloth/chest/uncommon+/+agility`,
  `silk/<1g/<80%`, `/1h/20-30`.
- **Results**: name, quantity, lowest price, and % of Merchant's Eye's market price (green at or
  under 80%). Click a header to sort. Buy: commodities by quantity (the cost walks the listings),
  then **Confirm** on the game's quote; other items: pick an auction, **Buy**, then **Confirm**.
- **Favorites**: **Save to favorites** keeps the whole search (category and filters included);
  recent searches are listed too. Click to run, right-click to remove. Closing the window clears the
  search.
- Merchant's Eye's shopping list can send its materials here (**Search in Hand**), with how many
  you need filled in.

**Sell**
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
