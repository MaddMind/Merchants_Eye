# Merchant's Eye

## 0.5.1

- Auction deposits: the Sell tab now shows the real deposit. It was showing 1c where the game takes
  vendor price x quantity x 5% / 20% / 60% for 2h / 8h / 24h. Cancelling shows the same amount.
  Deposits lost on expired or cancelled auctions now count in the ledger as a cost.
  `/meye deposits [item] [qty]` shows what a post would cost.
- Merchant's Hand's auction house window shows Merchant's Eye's round emblem in place of the old
  hand icon.

## Unreleased

- Auction deposits are worked out one way everywhere (posting, cancelling, the ledger), from the
  vendor price as WoW: Forever charges them. Fixes the Sell tab showing 1c for an item that cost
  7s 50c to post.
- The ledger counts deposits lost on auctions that expired or were cancelled (deposits on auctions
  that sold come back with the sale). New `/meye deposits [item]` shows the deposit at each
  duration and what your last posts really cost.

## 0.5.0

First release on CurseForge, for WoW: Forever.

- Profit beside every recipe, and a recipe panel with the full cost breakdown and material shopping.
- Shopping list grouped by recipe that buys from the auction house (Merchant's Hand).
- Merchant's Hand: auction house window to search and buy, sell and post, watch your auctions and
  find items listed below vendor price.
- Ledger, Restock, Vendor Flips, Bags, Inventory, Watchlist and Professions tabs, with a skill-up planner.
- Prices from AHledger, Auctionator or auxForever (your choice of order), and Eye's own full
  auction house scans.
