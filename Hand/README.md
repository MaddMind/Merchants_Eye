# Merchant's Hand

The auction house part of Merchant's Eye (it was a separate addon until 0.5; see the
[README](../README.md)). Eye tells you what is worth doing; Hand does it at the auction house.
Its three parts (Search & Buy, Sell, My Auctions) can each be switched off under Modules in
Merchant's Eye's settings or with `/meye modules off buy|sell|auctions`. The Below Vendor tab goes
with Search & Buy.

## What it does

One window in place of the game's auction house window (hidden while Hand is open; **Blizzard's AH**
swaps to the game's window, which gets a **Merchant's Hand** tab to swap back), or beside auxForever's window when aux is loaded. Three tabs:

**Search & Buy**
- The game's category tree on the left, read from the game's own auction house so every
  category and subcategory matches it (a built-in copy is used if the game's list isn't there:
  Weapons, Armor by type and slot, Containers, Consumables, Trade Goods, Ammo, Quivers, Recipes,
  Miscellaneous, each with its subcategories). Click the picked one again to clear it. Typed:
  `/in trade goods > herb`.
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
- Picking a result shows its recent prices from Merchant's Eye (7 and 30 day medians and the 30 day
  range) when Eye's price source keeps history.
- **Not collected** (Filter panel, or `/new`): only pets, toys, mounts and appearances you don't have
  and recipes you haven't learned. `/unlearned` is recipes only.
- **Favorites**: **Save to favorites** keeps the whole search (category and filters included);
  recent searches are listed too. Click to run, right-click to remove. Closing the window clears the
  search.
- Merchant's Eye's shopping list can send its materials here (**Search in Hand**, or the
  **Shopping list** button here: both send the same), with how many you need filled in. A list
  material bought here counts on the list while it waits in the mailbox.

**Sell**
- Your bags on the left (grouped by kind, with icons and the suggested price); the picked item on
  the right with quantity (- / + / Max), duration buttons, pricing buttons, the price and its % of
  market, totals (cut, what you get, deposit) and a **Post N items** button. The live listings sit
  underneath, yours marked; click one to use its price.
- Pick an item (or right-click it in your bags) and Hand searches its live listings and suggests a price
  and quantity. Pricing dropdown: undercut the lowest (by an amount), match the lowest, market
  price, a percent of market, or your cost plus a margin. Your choice is remembered per item.
- Never below your **floor**: what you paid (from Eye's ledger) or the vendor price, after the cut.
- Quantity: about a day's sales (from Eye), minus what you already have listed.
- Gear and other non-stacking items post too, one piece at a time (each listed with its item level),
  priced against the auctions for that same item level and suffix. Several copies of the same piece
  post one per click on the same button ("Post 4 of 10"), each at the price of the first; if someone
  lists it cheaper partway through, the price updates and the next click only confirms it.
- **Post** puts it up; if the game warns that a price is unusual, the button turns into **Confirm**.
- **Low price guard**: a price under half of market (or under your floor) turns the button into
  **Confirm low price** first, to catch a typo like 1s for 1g. The percent is in Settings (0 turns it off).

**My Auctions**
- Your auctions with the price each, the lowest other seller, and whether you're still the lowest
  (undercut ones first, with by how much), plus time left. Opening the tab lists and checks them;
  **Refresh and check** does it again.
- **Cancel auction**, then **Confirm** (it shows the fee when there is one). The item goes back to
  your mailbox.
- When the auction house opens, Hand checks your auctions and says in chat which are undercut.
  `/mhand watch off` stops that, `/mhand watch quiet` only speaks up when something is undercut.
- **Repost threshold** (Settings): undercuts smaller than an amount or a percent of your price show as
  small and aren't counted, so Cancel next undercut skips them and the lost deposit isn't wasted.
- Right-click an auction to search its item in Search & Buy and see the other sellers.

**Below Vendor**
- Every item the last full auction house scan saw listed under what a vendor pays for it (others'
  auctions only), with how many, what they cost, what a vendor pays and the profit. Sorted by profit;
  click a heading to sort by another column. All / Stackable / Gear & items tabs and a name search.
- The vendor price is a fixed floor no seller can move, so this is not "below market" guessing.
- The list comes from full scans (a price addon such as AHledger runs them; the server allows one
  every 15 minutes), so it can be hours old. Picking an item checks its live listings first.
- **Buy** buys what is still under vendor price: a stackable item in one purchase, gear one auction
  per click. It turns into **Confirm** with the exact price. A quote that has risen to the vendor
  price or above is given up and nothing is bought. Then sell them to any vendor.
- Random-stat gear: the live check looks up the plain item, so a version can be missed; **In Search
  & Buy** lists every version.

**Settings**: a page under Merchant's Eye in Options > AddOns, the **Settings** button in Hand's window, or
`/mhand settings`. Opening with the AH, hiding the game's AH window, window position, default
pricing, undercut amount, percent of market, margin, duration, the My Auctions watch, and
clearing recent searches. The AH cut is set on Merchant's Eye's page (Profit math).

With no price source installed and the Ledger switched off it still works, from live listings only
(no costs, market or sales pace).

## Commands

`/mhand` window · `/mhand search` · `/mhand post` · `/mhand auctions` · `/mhand settings` · `/mhand status` ·
`/mhand undercut 1c` · `/mhand duration 12|24|48` · `/mhand auto on|off` (open with the auction house) ·
`/mhand watch on|off|quiet` (check your auctions when the AH opens; quiet = only say when undercut)

## Install and update

Installed and updated with Merchant's Eye. Its settings are a page under Merchant's Eye in
Options > AddOns, saved in `MerchantsEyeDB.hand`. The first login with the retired MerchantsHand
addon still installed copies its settings, saved searches, max prices and repost plans over once;
then the `AddOns\MerchantsHand` folder can be deleted.

## Tests

From the addon root: `lua5.1 Hand/Tests/run.lua`, `lua5.1 Hand/Tests/load.lua`,
`lua5.1 Hand/Tests/ui.lua` (then `python3 Hand/Tests/ui/render.py` for pictures).
