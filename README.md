# Shy

<p align="center">
  <a href="CHANGELOG.md"><img alt="version 6.1.7" src="https://img.shields.io/badge/version-6.1.7-29b3ff"></a>
  <img alt="released 20 Dec 2026" src="https://img.shields.io/badge/released-20_Dec_2026-4a5568">
  <img alt="tests 71,739 passed" src="https://img.shields.io/badge/tests-71%2C739_passed-4ade80">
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

## What's new in 6.1.7

### Added
- **ShyChat:** Your conversations in the gear, with a list for any tab strip that runs out of room
- **ShyCore:** After an update, the changes card offers each part you haven't had the chance to pick, and says what it does
- **ShyCore:** After an update, the changes card offers each part you haven't had the chance to pick, and says what it does A part recommended since you set up on Recommended (Info bars, Tooltips) is offered once, ticked. One new that your start switched on gets a notice that says so, with what it does and a way to turn it off. Whatever you answer is kept for that character, and it never asks again. Home marks a recommended one too. [skip ci]
- **ShyCore:** Windows with more tabs than fit get a list at the strip's end. A hidden tab with news turns that edge gold
- **ShyGroup:** Chat's conversation list shows where each person stands in your run. Their tab menu opens them in ShyGroup

### Changed
- **ShyChat:** The gear lists your conversations first, each in their class color. Whisper groups show their own people now
- **ShyGear:** Gear upgrades is recommended now. On Recommended you get it from the start, and a character set up before is offered it once [skip ci]

### Fixed
- **Gamepad:** Close buttons brought back in GamepadUI, search fixed for Group addon
- **Party:** Party screen reset and gamepad interactions with auction house have been fixed related to scrolling
- **Scroll:** Scroll and missing buffs are focusable now
- **Scrolling:** Gamepad scrolling move out of individual components into Core
- **ShyAuction:** A stack price for an item in your bank could use the stack that was there before. It counts the stack you have now
- **ShyBuffs:** A 2 hour buff read 1h from the start. Buff times round up now, so 2h stays 2h until 90 minutes are left
- **ShyBuffs:** Pointing at your focus's buffs after a new focus showed the last one's. You see your new focus's buffs now
- **ShyCore:** On a gamepad, after a layout save or switch, closing the map or opening chat threw a ShyCore error. Layout writes now ask for a reload in gamepad mode [skip ci]
- **ShyFrames:** Hiding your frames out of a fight could throw an error from the game's secure code. They let go of your keys quietly now
- **ShyFrames:** A party member's picture could show a Bonus XP buff as if it were crowd control. Only crowd control that wears off within five minutes covers it now
- **ShyFrames:** Hiding your frames out of a fight could throw an error from the game's secure code. They let go of your keys quietly now
- **ShySkin:** A one-page spellbook opened in a fight came out tall, with an error about a frame handle. It fits now
- **ShySkin:** Opening your spellbook could throw a ShyUI error about a frame handle. It opens quietly now
- **ShySkin:** Opening your spellbook could throw a ShyUI error about a frame handle. It opens quietly now
- **ShySkin:** Your spellbook could balloon to the game's big size in a fight. It keeps our snug size now
- **ShySkin:** A one-page spellbook opened in a fight came out tall, with an error about a frame handle. It fits now
- **ShySkin:** After a sale, the sell list could keep an old item's name on a row that sells for the same. Each row names its own item now
- **ShySkin:** Your spellbook could balloon to the game's big size in a fight. It keeps our snug size now
- **ShyTip:** A buff with an hour and a half left said "1 hour remaining". Its card says the time to the minute now
- **ShyTip:** Cards show what you point at, and buff times round up
- **ShyTip:** Pointing at a buff or gear could show the card for the last thing you hovered. Each card shows what you point at now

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
