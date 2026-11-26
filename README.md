# Merchant's Eye

Market intelligence and crafting decision support for WoW: Forever. It shows prices where you
make decisions: recipe lists, the selected recipe, material shopping, tooltips and your bags.

It does not scan the auction house itself. Prices come from addons you already run, through their
public APIs, in the order you choose:

| Source | API used | What it supplies |
| --- | --- | --- |
| AHledger (default first) | `AHledgerAPI` v1 | median, lowest listing, listed quantity, 7/30-day history, sales pace, data age |
| Auctionator | `Auctionator.API.v1` | last scanned lowest price, days since seen |
| auxForever | `AuxForeverAPI` v1 | latest market value, usual price, days since seen |

If the first source has no price for an item, the next one is asked. A price always comes whole
from one source, so its age and market are consistent.

## Status

Phase 1a: calculation core, market source layer, settings and diagnostics. No windows or
profession display yet.

In game: `/meye status` lists sources and their state; `/meye price <item id or link>` shows
which source priced an item and how fresh it is.

## Development

Pure modules (`Core/`, `Services/`) use no WoW globals and run under plain Lua 5.1:

    lua5.1 Tests/run.lua

Adapters in `Integrations/` are the only code that reads other addons. See `docs/DECISIONS.md`.

Prices from AHledger (ahledger.com).
