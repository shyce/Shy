# Shy

<p align="center">
  <a href="CHANGELOG.md"><img alt="version 5.7.8" src="https://img.shields.io/badge/version-5.7.8-29b3ff"></a>
  <img alt="released 11 Dec 2026" src="https://img.shields.io/badge/released-11_Dec_2026-4a5568">
  <img alt="tests 65,029 passed" src="https://img.shields.io/badge/tests-65%2C029_passed-4ade80">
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

## What's new in 5.7.8

### Added
- **ShyAuction:** Check your active listings for undercuts right from Auctions. One button pulls down the next undercut one
- **ShyAuction:** An Upgrades tab finds auction gear weighed for your talent build
- **ShyAuction:** Filters on Buy and three new settings
- **ShyAuction:** Three new auction settings. Pick your undercut, how long you post and what counts as a deal
- **ShyAuction:** Buy has filters under the search. Pick usable gear, a lowest quality or a level range
- **ShyBags:** Clicking a listing in your bags' auctions panel opens it on Buy at the auction house
- **ShySkin:** The talent window has a Guide menu at the bottom so you can switch builds right there

### Changed
- **ShyAuction:** Sell looks up the next item's prices while you read this one. Its card is ready when you get there
- **ShyAuction:** Space skips an item a vendor pays more for. The Skip button says Space when it will
- **ShyCore:** Search boxes show a clear button once you start typing. Press Escape once to empty the box before leaving it
- **ShyGear:** Gear scores count equip lines like Fire damage or attack power. Trying talents in the talent window updates them right away

### Fixed
- **Nameplates:** Hover text for details on nameplates was not showing
- **ShyAuction:** Building the Sell tab could hitch for a frame. It makes the length buttons one at a time now
- **Unit Frames:** Fix percentage and hover text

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
