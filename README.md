<p align="center"><img src="docs/banner.png" alt="Nymalt Produksjon – World of Warcraft addons" width="640"></p>

# Dungeon Prep

A World of Warcraft: Forever addon that gathers every quest and pre-quest for the dungeons you choose, so you are ready before you go in.

- Pick dungeons from a list sorted by level
- Step-by-step guide with its own arrow and map pins
- Travel help: walking, flight paths, boats, passes between zones, cave entrances and the real dungeon portal
- Smart order across several dungeons, and warnings for quests that are hard to finish
- A shopping list in cities for the things you buy (bars, cloth)
- Picks up where you are: quests you have done or are in the middle of are taken into account
- Shares with your group and guild, silently: who still needs which quest, and the ways your addons have learned
- Made for Alliance, works for Horde. Questie is not needed.

## Install

### The easy way: WowUp (updates by itself)

1. Install [WowUp](https://wowup.io) and point it at your WoW: Forever folder.
2. Choose **Get Addons → Install from URL**.
3. Paste `https://github.com/nymalt-wow/DungeonPrep` and press **Import**.

WowUp tells you when a new version is out and updates it with one click.

### By hand (2 minutes)

1. Download **`DungeonPrep-<version>.zip`** from **[the newest release](https://github.com/nymalt-wow/DungeonPrep/releases/latest)**.
   Take the file named `DungeonPrep-…zip`, not "Source code".
2. Find your AddOns folder. It is usually
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`
3. Right-click the zip → **Extract All…**, and as the destination choose that AddOns folder.
4. Check: you should now have `AddOns\DungeonPrep\DungeonPrep.toc`.
   If you got `AddOns\DungeonPrep-0.10.7\DungeonPrep\…` instead, move the inner `DungeonPrep` folder up into AddOns.
5. Start WoW (quit and start it again if it was running). On the character screen, under **AddOns**, make sure **Dungeon Prep** is ticked.

In game: type **`/dp`**, or click the minimap button, and pick your dungeons. The settings are under **Options → AddOns → Dungeon Prep**, or behind the gear in the guide.

### Updating by hand

Do the same again: extract the new zip into AddOns and say yes to replacing the files. Your settings are kept.
When someone in your group or guild has a newer version, Dungeon Prep tells you in the chat.

## Norsk, kort

1. Last ned `DungeonPrep-<versjon>.zip` fra [siste utgivelse](https://github.com/nymalt-wow/DungeonPrep/releases/latest) – fila som heter DungeonPrep, ikke «Source code».
2. Høyreklikk på zip-fila → **Pakk ut alle…**, og velg `World of Warcraft\_forever_\Interface\AddOns` som mål.
3. Sjekk at du har `AddOns\DungeonPrep\DungeonPrep.toc`, uten en ekstra mappe utenpå.
4. Start WoW på nytt, og skriv `/dp` i spillet.

Eller bruk [WowUp](https://wowup.io): *Install from URL* → `https://github.com/nymalt-wow/DungeonPrep`. Da oppdateres den av seg selv.

## Found a bug?

[Open an issue](https://github.com/nymalt-wow/DungeonPrep/issues/new/choose) with the quest or dungeon, your faction and a screenshot of the guide window.

## Licence

GPL-3.0. Quest data is built from [QuestieDB](https://github.com/Questie/Questie) (GPL-3.0, the Questie team), with quest levels from Wowhead.

---

Made by [Nymalt Produksjon](https://nymalt.no).
