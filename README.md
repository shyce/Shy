# Shy

<p align="center">
  <a href="CHANGELOG.md"><img alt="version 5.9.2" src="https://img.shields.io/badge/version-5.9.2-29b3ff"></a>
  <img alt="released 16 Dec 2026" src="https://img.shields.io/badge/released-16_Dec_2026-4a5568">
  <img alt="tests 69,962 passed" src="https://img.shields.io/badge/tests-69%2C962_passed-4ade80">
  <img alt="WoW Forever 1.60.1" src="https://img.shields.io/badge/WoW_Forever-1.60.1-f4a623">
  <a href="https://www.curseforge.com/wow/addons/shy"><img alt="CurseForge get it" src="https://img.shields.io/badge/CurseForge-get_it-f16436?logo=curseforge&logoColor=white"></a>
  <a href="https://discord.gg/tuJ8EbDdSU"><img alt="Discord join us" src="https://img.shields.io/badge/Discord-join_us-5865F2?logo=discord&logoColor=white"></a>
  <a href="LICENSE.txt"><img alt="license GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-3373ff"></a>
</p>

<p align="center"><img src="media/hero.jpg" alt="A fight in Redridge with the whole screen set up" width="100%"></p>

A family of World of Warcraft addons for WoW Forever: quests, maps, bags, unit frames, chat, the auction house
and more, all in one look you pick once.

## Questing

Your next step is always on screen, with an arrow that takes you there and the route drawn on your map. Take a
flight and the guide counts down until you land.

<table>
  <tr>
    <td width="50%"><img src="media/route.jpg" alt="The route on the map, beside the quest log"></td>
    <td width="50%"><img src="media/flying.jpg" alt="Flying over Westfall while the guide counts down"></td>
  </tr>
</table>

## Dungeons

Every dungeon has its map with the way through, what each boss does, and which of its drops are upgrades for you.

<table>
  <tr>
    <td width="50%"><img src="media/dungeon.jpg" alt="The Deadmines, boss by boss, with the upgrades for you"></td>
    <td width="50%"><img src="media/boss.jpg" alt="One boss: what it does and what it drops for you"></td>
  </tr>
</table>

## The auction house

See what's cheap against the market right now, and the best places to farm gold at your level.

<table>
  <tr>
    <td width="50%"><img src="media/ah-deals.jpg" alt="Deals under the market, with their price trends"></td>
    <td width="50%"><img src="media/ah-farm.jpg" alt="The best gold an hour for your level"></td>
  </tr>
</table>

## Bags and gear

Search finds an item on any of your characters, in their bags, bank or mail. Point at a piece of gear and see what
you'd gain and what you'd lose.

<table>
  <tr>
    <td width="50%"><img src="media/bags-search.jpg" alt="A search across every character's bags, bank and mail"></td>
    <td width="50%"><img src="media/gear.jpg" alt="Your character next to a new chest piece, compared"></td>
  </tr>
</table>

## Your look

Over thirty themes to pick from, or make your own.

<table>
  <tr>
    <td width="50%"><img src="media/stone.jpg" alt="The same kind of fight in another theme"></td>
    <td width="50%"><img src="media/themes.jpg" alt="Some of the themes"></td>
  </tr>
</table>

## Set it up once

Nothing changes until you say so. The first time you log in on a character, your game looks the way it always
has, and you're asked if you want to set it up. Setup then walks you through it: what you play, your theme, your
layout and how you quest. You start with the basics and switch on more whenever you like. Your layout, your keys
and the game's own options stay as they are unless you pick something else.

<table>
  <tr>
    <td width="50%"><img src="media/setup.jpg" alt="Everything you picked, on one page"></td>
    <td width="50%"><img src="media/talents.jpg" alt="Picking how to play a priest"></td>
  </tr>
</table>

<p align="center"><img src="media/keys.jpg" alt="Your keys, laid out for how you play" width="80%"></p>

## Professions

Which recipes make money, which lose it, and how likely each one is to give you a skill-up.

<p align="center"><img src="media/cooking.jpg" alt="Cooking, with the profit on every recipe" width="60%"></p>

## What's new in 5.9.2

### Added
- **Layouts:** Tavern gets a second chat in its bottom right corner. Your combat log and other tabs move there, with an info bar under it
- **ShyBags:** On a gamepad the d-pad walks your bag rows and scrolls the list. The side window starts on Drop, and the pad crosses to docked windows
- **ShyBars:** Page arrows stand at the two ends of your main bar. The page menus name each bar. Hold Shift to resize a bar's edge

### Changed
- **ShyAuction:** Auction pages fill in a few rows at a time. Opening a tab no longer freezes the game for a beat
- **ShyBags:** The bag bar and the bag window's side buttons redraw only what changed
- **ShyBars:** Your action buttons ask the game less. Only the button that changed is drawn again
- **ShyBars:** The leave button shows on a flight and lands you at the next flight master. It stays clear of bars that come and go
- **ShyBuffs:** Moving your mouse past your buffs costs next to nothing. They're read again only when one changes
- **ShyChat:** Chat bubbles are watched only until they're drawn
- **ShyCore:** Work for windows you've shut waits until you open them. Busy screens and shops ask less of the game
- **ShyCore:** Dragging your action bars in Edit Mode asks less of the game. It stops rechecking every piece that's just sitting there
- **ShyCore:** Tooltips show everything at once. No wait, no slide for the lower part. The Hover delay setting is gone since nothing waits
- **ShyCore:** Back out of setup and the reload card knows it. It says one reload puts your game back how it was
- **ShyCore:** Setup and Settings fit a small window. Starts stack, long rows wrap and builds drop to fewer per row. Credits wrap too
- **ShyCore:** Shy's offers stopped queueing up at login. Newer settings, layout updates and the gamepad switch share one card, with at most one reload
- **ShyCore:** The trip line on your minimap redraws only as fast as it visibly moves. Standing still costs almost nothing
- **ShyCore:** Changing your look or color stutters less. The galaxy look rests its animation when none of it is on screen
- **ShyCore:** The /shy window opens lighter. It makes rooms ahead only for the row you point at, and reads search words once you click the search box
- **ShyDock:** On a gamepad your damage meter sits in the bottom right across from chat. The experience bars hang under the class buttons
- **ShyDock:** Dragging a piece to your action bars snaps to them more reliably. Layouts and Edit Mode ask less of the game while you drag
- **ShyDock:** On a gamepad the hidden bars and bar ends take no room. Your buffs and the plate sit clear of each other
- **ShyDock:** Your info bars come along to the gamepad screen. One sits under chat, the other under the damage meter across from it
- **ShyFrames:** A layout or color change moves only the unit frames that changed. Someone joining your group redraws only theirs
- **ShyKeys:** Your gamepad is drawn as a real pad now, with shading and thumbsticks. The choice cards fit it beside their words
- **ShyMaps:** The world map makes far less garbage while you walk, pan or zoom. A busy guild no longer makes it read your friends over and over
- **ShyMaps:** A zone's name on the world map sits under a note or status at the map's top. It used to hide behind it
- **ShyPlates:** Debuffs on enemy nameplates are set up ahead of time. A big pull hitches less
- **ShyQuest:** Skipping a guide step sticks, and /shy quest unskip undoes it. A lost quest item sends you to get it again. Map pins stay put as you pan
- **ShyQuest:** Casting spells or using potions no longer makes your quest route work itself out again. Only your hearthstone's cooldown counts, and only its line is redone
- **ShyQuest:** A new route hitches less. Long builds pause and pick up on the next frame. The quest card rewrites only the row that changed
- **ShyScanner:** Rare and quest creatures near you are found on a steady beat while you walk. Standing still or flying costs nothing
- **ShySkin:** The game's own windows are dressed a few at a time when you change your look. The shop, trainer and flight lists make less garbage
- **ShyTip:** A gear verdict that arrives late shows up on the card you already have open

### Fixed
- **ShyBars:** Switching from another bar addon could leave backgrounds behind everything and the gryphons adrift. Your bars land where the game has them now
- **ShyCore:** Chat, the meter and your quests lined up with the icons on an action bar, not the border around them. They meet the border now
- **ShyCore:** Long game warnings were cut off in the error list. You see the whole message now
- **ShyKeys:** The mount key could pick another class's mount, like a paladin's warhorse. It skips those now and takes one you can ride
- **ShyQuest:** Info bars docked under your map sat on top of the quest list. The list starts under them now
- **ShyWay:** The walk's time could hang for most of a minute. It comes in seconds now

[Every release](CHANGELOG.md)

## Install

Get **Shy** from CurseForge with the CurseForge app (set the game version to WoW Forever first). Add
**Shy Ground** too if you want routes that follow the terrain; without it, the arrow points straight at where
you're going.

By hand: copy every folder here into `World of Warcraft\_forever_\Interface\AddOns`, and every folder of the
Shy-Ground repository too if you want it.

In game:

- `/shy setup` walks you through setting up the character you're on, all in one go. It opens by itself the first
  time you log in on a character, and you can run it again whenever you want a fresh start.
- `/shy` opens every setting, so you can change one thing at a time. Changes show right away.

## Going back

`/shy off` puts your screen back how the game had it and turns the addons off for that character. It's on the
ShyUI button's menu too, as "Back to the game's UI". Do it on each character you set up **before** you delete the
folders: the game keeps your layout and options after the addons are gone, so they have to give them back first.
Your settings stay saved, and turning ShyCore back on in the AddOns list brings the rest back.

## Community

Questions, bug reports and what's coming next: [join the Discord](https://discord.gg/tuJ8EbDdSU).

## License

Free software under the GNU General Public License, version 3 (`LICENSE.txt` in every folder). It is built
with others' work: `ShyCore/CREDITS.txt` names each one and its license, and the same list is in game under
`/shy`, Tools, Sources.

World of Warcraft and its art belong to Blizzard Entertainment. These addons are not made or endorsed by
Blizzard.

Each commit here is one release, exactly as it ships.
