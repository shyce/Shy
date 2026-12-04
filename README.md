# Shy

<p align="center">
  <a href="CHANGELOG.md"><img alt="version 5.4.10" src="https://img.shields.io/badge/version-5.4.10-29b3ff"></a>
  <img alt="released 4 Dec 2026" src="https://img.shields.io/badge/released-4_Dec_2026-4a5568">
  <img alt="tests 42,763 passed" src="https://img.shields.io/badge/tests-42%2C763_passed-4ade80">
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

## What's new in 5.4.10

### Added
- **ShyCore:** The minimap menu has Change theme under the setup entry. It's the page you go back to most

### Changed
- **ShyCore:** Buttons light up on hover the way each look draws them. Comic headers get their brush stroke through the caption
- **ShyCore:** In the Native look, the ShyUI button in the Esc menu has a steel divider before its arrow. You can see where the menu opens
- **ShyCore:** A header's click folds its panel in one go. What hangs under it moves with it instead of jumping after
- **ShyCore:** Borders and lines in every look sit on whole pixels. Edges stay sharp at any screen size
- **ShyCore:** Border, bar and font choices read Forever or ShyUI. Until you pick, they show what your theme gives
- **ShyPlates:** Forever's plate border takes your color in every look. Pick Forever and it's drawn the same everywhere
- **ShyPlates:** Plates behind walls hide until something happens. Players who can attack you stay in view
- **ShyQuest:** Walking into a zone your guide skips doesn't ask about it. Zone mode is there for that
- **ShyQuest:** One window lists your dungeons. Add, put off or skip each, or run one. Put-off times run from 30 minutes to a day
- **ShyQuest:** A quest that pays little but opens a good chain is worth the walk. The levelling guides are planned with that in mind
- **ShyQuest:** The levelling guides are planned again from how long fights really take. Some now start and end in different towns
- **ShyRecap:** When you tell chat who killed you, players come first with their level and class. Every line the family says for you ends in <<ShyUI>>
- **ShyWay:** Long trips on foot go from stop to stop. The arrow tells you which stretch it's working out while it thinks

### Fixed
- **ShyCore:** The quest window's errand hovers opened up at the window's top. They open level with the row you point at now
- **ShyCore:** Sliding panels stuttered on a fast screen. They glide every frame now

### Removed
- **ShyQuest:** The Take me to menu on the card. Right-click the header for the simple tracker, and a run brings the quest window back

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
