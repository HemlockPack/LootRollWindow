# LootRollWindow

Groups dungeon and raid loot rolls into one movable window, instead of the separate frames from the default interface.

![Loot roll window](screenshot.png)

Each item keeps Need, Greed, Disenchant, and Pass. The **All** row at the top applies that same choice to every item still listed. Pass on all closes the window.

The window shows four items, then a scrollbar. With fewer than four, it shrinks to fit. The item tooltip stays available on the icon and on the name. A choice you cannot take, such as a forbidden Need, is greyed out and the tooltip explains why. The window position is saved.

Built for World of Warcraft 3.3.5 (Interface 30300).

## Commands

- `/lrw test` shows a preview without being in a group. Run it again to close the preview. Clicks in the preview do not send a roll.
- `/lrw reset` moves the window back to the left side of the screen.
- `/lootroll` is an alias of `/lrw`.

## Installation

Copy the `LootRollWindow` folder into `Interface/AddOns`, then type `/reload` in game. The release archive is already packed that way: extract it and place the folder in `AddOns`.
