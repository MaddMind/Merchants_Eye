# Embedded libraries

Standard WoW addon libraries, embedded as their authors intend, unchanged. Each keeps its own
license; Merchant's Eye's GPL covers only Eye's own files.

- LibStub: public domain (see the file header).
- CallbackHandler-1.0 (Ace3 Development Team, from https://github.com/WoWUIDev/Ace3):
  Ace3 BSD-style license, see ACE3-LICENSE.txt.
- LibDataBroker-1.1 (Tekkub, https://github.com/tekkub/libdatabroker-1-1): its project page asks
  addon authors to hard-embed it.
- LibDBIcon-1.0 (funkehdude, https://www.curseforge.com/wow/addons/libdbicon-1-0), minor 57:
  Ace3-style BSD license, see ACE3-LICENSE.txt.
- LibProfessionDB-1.0 (Pimptasty, https://www.curseforge.com/wow/addons/libprofessiondb), v1.10.1,
  minor 14: MIT license, see LibProfessionDB-1.0/LICENSE. WoW: Forever's recipes, skill colours
  and reagents from the game client's own data. Only its library file and its Data/Forever tree are
  included, loaded by LibProfessionDB-1.0.xml in the order its own Forever .toc uses; its addon
  bootstrap (ProfessionDB.lua) is left out. To update: replace LibProfessionDB-1.0.lua and
  Data/Forever with a new release's and regenerate the .xml list from its _Camelot.toc.
