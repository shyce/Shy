# Shy

<p align="center">
  <a href="CHANGELOG.md"><img alt="version 5.4.0" src="https://img.shields.io/badge/version-5.4.0-29b3ff"></a>
  <img alt="released 1 Dec 2026" src="https://img.shields.io/badge/released-1_Dec_2026-4a5568">
  <img alt="tests 41,029 passed" src="https://img.shields.io/badge/tests-41%2C029_passed-4ade80">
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

## What's new in 5.4.0

### Added
- **ShyBags:** A Bag settings entry in the bags menu. Set what each bag is kept for, and whether Clean up and Sell Junk skip it
- **ShyDock:** A The game's card in the layout choices. Go back to your old layout, or the game's Modern or Classic, in your theme
- **ShyQuest:** Our own tracker lists your quests by zone, in your theme. It sits where the game's tracker did, and the quest window is for Zone and Guide

### Changed
- **ShyBags:** An empty bag slot shows its bag's icon in every look, not just Forever's. It's lit in your accent
- **ShyBags:** In Forever's look, the bag buttons wear the game's own icons. Sort, bags, bank, mail and auctions match its metal
- **ShyBags:** The bag bar gets the theme's look when the game's action bars do
- **ShyBags:** With Forever's icons on, your bag slots look like the game's. An empty one shows its bag's icon, greyed
- **ShyCore:** Theme, Screen, Play, Keys, Game and Profile left the /shy rail. Home lists them under Your setup
- **ShyCore:** Setup turns off the screen narrator that reads the login and character screens aloud. Recommended and Everything do it too
- **ShyCore:** If you set up before the parts were switches, they all come back on at your next login. Your old choices carry over
- **ShyCore:** Resizing a window by its edge snaps to the screen's edges and other pieces, like moving does. Hold Shift to go free
- **ShyCore:** Setup's first page is one row per part, with a choice for each: Forever's, ours, or off. Cooldowns, meter, quests and windows each get one
- **ShyDock:** Side bars read Off, Toggle, On, least to most, and a greyed choice tells you why. Racks keep one size
- **ShyDock:** Without the deck, your quest tracker sits under the minimap's panel, as wide as it. The rows hang under it
- **ShyKeys:** Setup leaves your hotkeys alone until you say Yes on the keys page. Choosing Everything doesn't say it for you
- **ShyQuest:** The leveling guides were rebuilt. Several stretches visit different zones now, and the quest data matches the latest client
- **ShyRogue:** Your combo points are angled blades everywhere now. Without a layout they sit just over your bottom bars
- **ShySkin:** A game window in your theme gets a title bar as tall as the game's own. Tabs and search sit right under it
- **ShySkin:** Game windows move and resize with ShySkin now. Drag a title bar and it opens there next time

### Fixed
- **ShyChat:** Chat windows jumped back to the game's old spot after login. They stay where the game put them now
- **ShyChat:** Your chat window stood a little off the corner until you typed a line. It sits right from the start now
- **ShyChat:** A chat window didn't stand on its corner when the panel changed. It moves there at once now
- **ShyChat:** With the game's red buttons, the chat toolbar buttons sat too far apart. They stand close now
- **ShyChat:** Your chat tabs each showed a different panel when you clicked between them. They share one now
- **ShyCore:** The Grove look's vines hid your unit frames' portraits and bars. Only windows get them over the top now
- **ShyCore:** Setup picks for an addon that wasn't on yet got lost if you ended on another profile. They wait for the right character now
- **ShyCore:** A part you switched off in setup came back on at your next login. It stays off now
- **ShyCore:** The Grove look's vines sat under what a window held. They grow over it now
- **ShyCore:** Framed game windows had a header that didn't match ours. Titles and buttons get the same room now
- **ShyCore:** Window titles sat cramped under thick frames like the garland. The header grows to give them room
- **ShyDock:** Your side bars missed their racks when you dressed your action bars or changed theme. The racks follow them now
- **ShyDock:** Setup undid our swing timer when you finished. Your cooldown bars keep it now and the game's one stays off
- **ShyDock:** The experience bar went missing under your bars in the starter layout and your own. It has a shelf there now
- **ShyDock:** Your bars lost their background in the game's look on one of our layouts. They keep it now
- **ShyDock:** Setting up a character could bring the gryphons back after your layout hid them. They stay hidden now
- **ShyDock:** The menu row under the minimap's panel could land off its edge on a narrower screen. It lines up with the panel at any width
- **ShyDock:** Our swing timer handed the game's back when its row hid out of a fight. It keeps its place now
- **ShyFrames:** Combo blades ran past the end of a plate at another width. They fit the plate now
- **ShyFrames:** The combo row over your target ran on under its portrait. It stops where the bars do now
- **ShyFrames:** Your frames were measured in the wrong shape as you logged in, so they landed a bit off. They sit where they should now
- **ShyFrames:** The party row sat on top of your cooldown bars. It stands above them now
- **ShyMaps:** Ferry and zeppelin docks could go missing from the map when it opened before the travel data was in. They show up now. Dungeon rooms got redrawn and the map row has more air
- **ShyQuest:** The quests tab showed in the deck even with the quest window off. It shows only when the window is on
- **ShyQuest:** The guide's buttons stayed on screen after you folded the quest card away. They fold with it now
- **ShySetup:** Picking Everything left the game's pieces half ours. It turns all of them to ours now
- **ShySkin:** Everything in setup left the minimap out. It's restyled and square now, and Settings shows it right
- **ShySkin:** In the game's own look, our bag bar restyle could still touch your bag buttons. They stay the game's now
- **ShyXP:** Your XP bar could sit stuck in the screen's top corner after a layout change. It goes back under your bars now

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
