# Changelog

## 6.3.1 (31 Dec 2026)

### Added
- **ShyCore:** A loading screen that never ends leaves a trail in the game log. It shows where it got stuck
- **ShyDock:** In Edit Mode, a piece can hold parts you join to it or take out. Drops show where a part goes back
- **ShyMaps:** Dungeon maps got new art, floors and a drawn route. You can see where you are inside
- **ShyMaps:** Dungeon maps can show a 3D model of the dungeon. It loads the first time you look
- **ShySkin:** Cast bars got new art for each look, like snow, hearts, embers and leaves
- **ShySkin:** An Invite card for your guild. Type a name, pick from people nearby and press Invite

### Changed
- **ShyBuffs:** Nameplate buffs handle shapeshift forms better
- **ShyBuffs:** Debuffs stay where your layout put them. Extra buff rows push them down only when they need the room
- **ShyBuffs:** Requests wrap with your layout by default. Their rows fit the room you gave them
- **ShyCore:** Glows sit snug against pieces, headers center when they stand alone, and text contrast is found faster
- **ShyCore:** The thanks page shows each helper's class icon and color. Characters sharing a first name match by surname
- **ShyDock:** Places data is refreshed
- **ShyDock:** Your layout fits short screens better. Buff bars sit under your windows now
- **ShyDock:** Layouts with the experience bar on top of the main bar keep the pet bar under the lowest row
- **ShyDock:** Bars keep their places when you switch layouts, and the pet bar lines up with the rows around it
- **ShyDock:** Bars keep their places better across layouts and logins
- **ShyDock:** The menu, guide and quests share one column width. It follows your minimap width
- **ShyDock:** An update leaves your current layout where it is. The new placing rules apply once you pick a layout again
- **ShyDock:** Bars and HUD pieces keep their places better when you switch layouts
- **ShyFrames:** Party and raid members who share a first name show enough of their surname to tell them apart
- **ShyFrames:** Raid and party frames got layout and placement fixes
- **ShyMaps:** A dungeon's route now walks you from the entrance to each boss in turn. It goes back over old ground faster
- **ShyMaps:** Dungeon map pictures are smaller again, so they load faster
- **ShyMaps:** Dungeon map pictures are much smaller. They load faster and take less room on disk
- **ShyPanel:** A plugin with nothing to show keeps its room, and others get it back when it has something
- **ShyQuest:** The card keeps your steps in view when the menu is open. You get a way back from a detour
- **ShyQuest:** Objectives follow the new layout rules
- **ShyScanner:** Long names no longer crowd the voice line. The click hint drops out first
- **ShySkin:** Cast bars get a slimmer spark and clearer text. The merchant window got a touch-up
- **ShySkin:** Cast bars and nameplate cast bars share one frame style, with the icon set one pixel off the bar
- **ShySkin:** Guild notes, promotions and removing go through a confirm card. The game blocks them otherwise
- **ShyTweaks:** Level-up toasts show above fight messages and aren't replaced by loot
- **ShyTweaks:** The loot window has been tuned

### Fixed
- **ShyAuction:** The empty-results text now belongs to the Buy tab's parts
- **ShyBags:** Empty slots stayed lit while you searched. They dim now, and the character list counts matches on whichever bags you're viewing
- **ShyBags:** Marks stayed bright on slots that didn't match your search. They dim with the rest now
- **ShyBars:** The side bars sat over the minimap on low screens. They sit below it now
- **ShyBuffs:** Tooltips on some buff icons went missing when Shy took them over. They show the usual tooltip again
- **ShyChat:** A chat window at the bottom of the screen got pushed up into what's above it. It stays put now
- **ShyCore:** The reload prompt could hide behind other windows. It comes to the front now
- **ShyDock:** The objectives could vanish in Edit Mode when the deck had nothing to show. They take its place now
- **ShyDock:** Layouts have places for any 16:9 screen. Forty game raid frames fit in your layout, and chat at the bottom no longer gets a bar under it
- **ShyDock:** The bag bar wouldn't go back to the menu when you reset its place in Edit Mode. It does now, and undo works
- **ShyFrames:** Your frame and your target's hid the chat border on wide screens. They sit a bit nearer the middle
- **ShyFrames:** Raid frames sat in the wrong spot after a layout change. They land where you put them now
- **ShyFrames:** Portraits stayed solid after a fade, and names kept the old look after a theme change. They follow now
- **ShyFrames:** Raid frames sat unplaced after the roster changed in a fight. They land right now. Party names show the first name over the surname
- **ShyHits:** Hits from other players showed up on your nameplates. Only yours are drawn now
- **ShyHits:** Spells from casters were counted as physical hits. Only real melee and shots count now
- **ShyKeys:** Druid keys showed a red question mark in forms with no spell for them. They show a dimmed icon now
- **ShyKeys:** Keys that have no spell for the moment kept a stale icon. They update as you go
- **ShyKeys:** A job that you moved to a free button lost track of it. It follows the button now
- **ShyKeys:** A job you moved off your bars kept removing your own buttons for the same spell. Those buttons stay now
- **ShyKeys:** Buttons you'd already filled kept getting rearranged after an update. They stay where you put them
- **ShyKeys:** A job for an item you ran out of lost its key. It waits for the item now
- **ShyQuest:** A set route and a guide place both lit at once. Only the route shows now
- **ShyQuest:** An empty quest tracker showed up inside dungeons. It stays hidden there until you have a quest
- **ShySkin:** A layout couldn't make the minimap as small as it asked. It can now
- **ShySkin:** The map's header sat off-center when nothing was below it. It centers now
- **ShyThreat:** A long mob name crowded the chooser and cog. The name gets shortened at its end now

### Removed
- **ShyMaps:** The 3D dungeon models are gone. Dungeon pages show the flat map, and the download is over 120 MB smaller

## 6.3.0 (29 Dec 2026)

### Changed
- **ShyCore:** Build and lineup got small fixes
- **ShyDock:** The pet bar sits under your experience bar in the hearth layout
- **ShyDock:** The dock got tweaks to its bars, layout and preview
- **ShyMaps:** Dungeon maps got a round of fixes to floors, picks and the map window
- **ShySkin:** Spellbook and talent windows got a small restyle

### Fixed
- **Professions:** Profession and engine work for rogue poisons and live preview
- **ShyKeys:** Key layouts apply more reliably when jobs change
- **ShyQuest:** Abandoning a quest with a gamepad broke your gamepad targeting. The confirmation is a card you can press through now

## 6.2.6 (24 Dec 2026)

### Fixed
- **ShyCore:** Small fixes and tidying behind the scenes

## 6.2.5 (24 Dec 2026)

### Added
- **Fox:** The fox is real
- **Live Data:** Live data updates added the UI
- **Patron Page:** Patron page updated with sync and bot discord bot code fixed
- **Pipeline:** Shy has it's own pipeline and doesn't eat up Github compute and my wallet anymore
- **ShyBuffs:** Cure buttons for your party. They light up when you can cure someone
- **ShyBuffs:** A button for everyone in your party that lights up when you can cure them. One click does it
- **ShyCore:** A headbang lettering for names on the thanks page. It's the one Rina's name wears
- **Tags:** Tags and feedback synced from discord for problems and suggestions

### Changed
- **Engine:** Engine updated with better integrations
- **Game:** A second client installed on your PC no longer shows up as something to do in the data check

### Fixed
- **Broken HUD:** HUD and gamepad support were broken since adding auto-docking windows
- **Crash:** Crash from duplicate keys fixed in commit search
- **Deprecation:** Fixed the use of old blizzard functions and the tests that were hiding the issue
- **Gamepad Taint:** Taint came back when swapping to tavern
- **Gamepad Taint:** Gamepad was being tained from us using our own windows to dock and undock chat instead of the games. We now use the game's windows and style those instead
- **Gradient:** Gradients were not being applied properly screen wide
- **Housings:** Pet border/background docking were making the UI layout shift
- **Lettering:** Lettering did not preview properly
- **Panels:** Panels under circlular maps fixed aesthetically
- **Planing:** Guides and plans python script updated to work with new UI
- **ShyCore:** The credits page listed the dungeon routes under the wrong license. It says GPL 3 now
- **Tag Filter:** Tag filter fixed to show emojis
- **Threat:** Threat on nameplates didn't come through as well for classic and modern
- **Tricks:** Pet trick updates

## 6.2.4 (22 Dec 2026)

### Fixed
- **Positioning:** Positioning fixed for micro menu and other bug fixes

## 6.2.3 (22 Dec 2026)

### Fixed
- **Masks:** Masking for tests wasn't working on linux for GH

## 6.2.2 (22 Dec 2026)

### Fixed
- **Castbar:** Castbar was erroring in game from secret

## 6.2.1 (22 Dec 2026)

### Fixed
- **Docking:** XP dock fixed
- **Panel:** Panel was overlapping armor stand and other issues resolved

## 6.2.0 (22 Dec 2026)

### Fixed
- **Cast Times:** Cast time widths updated
- **Nameplates:** Nameplates and rainbow road re-design
- **UI:** The user interface got a massive upgrade to visual fidelity and new user experience

## 6.1.10 (22 Dec 2026)

### Added
- **Retail:** Retail theme added

### Changed
- **ShyCrates:** A crate's tooltip says any listed bundle fills it. The shopping list's unpriced items read No price, like the rest
- **ShyDots:** The DoT setting tells you what it shows. You'll see what's left to deal and a check once it'll kill
- **ShyGear:** Gear you can't use says so in its tooltip. The stat weights notes are easier to follow too
- **ShyHits:** The nameplate and party heal settings say plainly where your numbers show
- **ShyHots:** The HoT setting calls overheal by name. It's the part that wraps back over the health bar
- **ShyMonitor:** The task manager's notes and tips read plainly. A word /shy monitor doesn't know gets a clearer answer
- **ShyPaladin:** Your level 1 tip is clearer about when to strike. Four other paladin lines got shorter sentences
- **ShyRecap:** The sample death's chat line says a click shows every blow. The raw death data calls hidden values secret
- **ShyScanner:** Mark while grouped says it covers raids too. Party sharing tells you your friends need these addons
- **ShyThreat:** The meter's Edit Mode panel has one settings button. More settings opens the meter's page and checks on unsaved moves first
- **ShyThreat:** The meter's Read as menu names your role the way Settings does. By your role, The tank or Not the tank
- **ShyThreat:** The pull warning says it lights orange, which it always did. Rows at first is called Starting rows
- **ShyTweaks:** A few settings notes read plainer. The cooldown fill offers Power color, and an empty loot search says Nothing matches
- **ShyWarrior:** The rage slider says when the light starts. A handful of level tips come in shorter bites

### Fixed
- **Quest Deck:** Quest deck position fixed since invisible gampead actionbars moved it
- **ShyCrates:** The Open button in settings opened your crates with Waylaid Crates turned off. It greys out until you turn them on now
- **ShyDots:** Tick sizes counted finishers once per combo count and missed some spells. It counts each spell you've learned once now
- **ShyDots:** An open settings window missed a spell whose longer run you'd just learned. Tick sizes counts it right away now
- **ShyGear:** Pick obvious rewards stayed live with auto turn-in off, where it does nothing. It greys out and says why now
- **ShyHits:** Sample hits had nowhere to play with nameplates and On you both off. It greys out and tells you why now
- **ShyHots:** Heal sizes missed a HoT whose longer run you'd just learned until you reopened it. It counts it right away now
- **ShyHots:** Heal sizes counted some spells twice and missed others. It counts each spell you've learned once now
- **ShyMonitor:** The copied timeline's heading counted up to two minutes but listed one. It says the minute it shows now
- **ShyScanner:** Clear all left the map saying alerts were muted. Clearing mutes tells the map about each creature now
- **ShyScanner:** A rare you muted kept its nameplate emblem until the plate came back. It drops off the moment you mute it now
- **ShyThreat:** Ticking Show out of combat in Edit Mode left the Show it row beside it on the old pick. They match now
- **ShyTweaks:** Clearing the loot record from its window left Forget it all in the settings. The row comes and goes with the record now
- **ShyTweaks:** NPC name size stayed live with both NPC kinds off, unlike the player one. It greys out the same way now
- **ShyTweaks:** Name font and Outline greyed out with both player kinds off, though NPC names still use them. They stay live while NPC names are restyled
- **ShyWarrior:** Brightness stayed live with every screen light off. It greys out with them now, like Sound does

## 6.1.9 (21 Dec 2026)

### Fixed
- **Gamepad:** Gamepad whispers don't like when the game's whisper windows are undocked automatically. This work aims to make sure gamepad and mkb keep their layouts between states as well
- **Layouts:** Layout placements was magic sometimes, finding a home based on space available. Now it's worked out ahead of time. Also enabled gamepad to click UI elements that only mouse could before
- **Presets:** Presets for gamepad and normal layouts let you change tooltip spot if it's not on your cursor and fixes threat meter placement in all layouts
- **Screens:** Screen names asdjusted and gamepad support added
- **Stacked:** Stacking nameplates work now
- **Threat Meter:** Threat meter was shifting around layouts when trying to find a good spot. This now lives in the layouts base design

## 6.1.8 (21 Dec 2026)

### Added
- **ShyMaps:** The map works on a gamepad. The shoulders zoom, X steps out, and Y finds you
- **ShyQuest:** The quest card's title bar, pointer and pick answer A on a gamepad. So do the guide's steps
- **ShyQuest:** The quest finder works on a gamepad. A opens a row, X takes you there, and the shoulders reorder your route
- **ShyWay:** You can answer a route someone sends you on a gamepad. View reaches it, and Y takes it

### Fixed
- **ShyGroup:** Find people wouldn't search with the gamepad on, even for a mouse click. It searches from a click or A now
- **What's Missing:** Missing buffs don't show their interface icon if there are non missing or no people around you
- **Whispers:** Whispering users was not being treated as secure on Gamepad

## 6.1.7 (20 Dec 2026)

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

## 6.1.6 (20 Dec 2026)

### Added
- **ShyQuest:** The arrow tells you where to jump down a ledge or climb up a rock. The map line marks each jump too

### Fixed
- **ShyAuction:** Turning its window on in a fight could throw an error sizing it. It keeps its size until the fight ends
- **ShyCore:** Opening the flight master in a fight threw a ShyCore error. A window with a secure close now waits for the fight's end to show, hide or move
- **ShyWay:** A quest bag on a rock you can't climb had you flying to Ironforge from the Wetlands. You run to the rock's foot now
- **ShyWay:** A quest item on a ledge just under you sent the route on a long loop round the hills. It stops at the edge above it now
- **Taint:** Windows with a secure close: no errors opening them in a fight
- **Tooltips:** Tooltips content was rendering stale

## 6.1.5 (19 Dec 2026)

### Fixed
- **Edit mode:** Makes all windows use standard docking, opacity settings, and make buffs and debuffs have origin settings

## 6.1.4 (19 Dec 2026)

### Fixed
- **Taint:** Remove our dropdowns from blizzard frames

## 6.1.3 (19 Dec 2026)

### Fixed
- **Auction House:** Auction house pages performance pass
- **Pipeline:** Pipeline CPU cut
- **Sell:** Sell tab performance pass

## 6.1.2 (19 Dec 2026)

### Fixed
- **Bags:** Bags regression fixed
- **Performance:** Farms, Maps, Core, Bags, Auction, Skin and Tips pass

## 6.1.1 (19 Dec 2026)

### Fixed
- **Map Performance:** Maps, pins, guidance and HUD performance improvements
- **Performance:** More adjustments to Maps, Core, Quest and Skin

## 6.1.0 (19 Dec 2026)

### Added
- **Ledger:** Item and gold tracking is in as well as the last round of performance improvements
- **ShyBags:** Pin your auctions, bag wings, or loot record to keep them open after your bags close

### Changed
- **ShyBags:** Opening a mailbox or auction house snaps your bags back to you and locks the character rail
- **ShyBags:** The saved bank you open from your bags stays with them. Close the bags and it's waiting when you're back
- **ShyCore:** A window docks where you hold it beside another, from close by, with no jump
- **ShyCore:** A window docks where you hold it beside another, from close by, with no jump
- **ShyCore:** Docking and sizing windows feel steadier
- **ShyCore:** Docking and sizing windows by hand are checked the way a player drags them
- **ShyCore:** A docked window keeps against its host as you size it, and window edges are easier to grab
- **ShyCore:** A window brought slowly beside another docks from as far as a quick one does, and its outline stays as you slow down
- **ShySkin:** The spellbook and talents sit tidier on a gamepad. You can reach the guide from any talent tree now

### Fixed
- **Font:** Small font sizes in bags made it heard to read digits
- **Performance:** Performance pass on worst 6 addons
- **Performance:** Nameplate performance for edges and cache fixed
- **Pins:** Pins are now hidden in flights
- **ShyAuction:** Auction lists could leave a stale first row stuck at the top. Only the current rows show now
- **ShyBags:** Bag windows can't be sized so small that their words overlap
- **ShyBags:** What you open from the bags' rail now closes with your bags. It's back when you open them again
- **ShyBags:** What you open from the bags closes and comes back with them
- **ShyBags:** The bag windows can't be sized so small that their words run over each other
- **ShyCore:** A window held beside another now docks wherever along its side you hold it, so either one docks to the other
- **ShyCore:** Closing a Shy window with Esc could block the game menu after. It stays out of the game's way now
- **ShyCore:** The changes card could stay half-built if something failed while opening it. It finishes building before saving itself now
- **ShyCore:** On a gamepad, closing the bags after the mailbox or the auction house threw a ShyCore error. The pad lets go of a window before it closes
- **ShyCore:** Windows dock to each other whichever one you carry
- **ShyCore:** A window docks to one that was once docked to it and pulled off
- **ShyCore:** Dimmed buttons in Shy windows could break gamepad navigation and key bindings. They step aside cleanly now
- **ShyCore:** Closing windows on a gamepad could block your interact button after. Shy steps back so the game handles B cleanly
- **ShyCore:** A window docks to one that was once docked to it and pulled off
- **ShyCrates:** The crates window can't be sized so small that its words run over each other
- **ShyQuest:** The update notice flagged guides as unchecked for this game build. It matches now
- **ShySkin:** A unit's menu could throw an error drawing the check beside the chosen row. It doesn't anymore
- **ShyTweaks:** The loot record can't be sized so small that its words run over each other
- **ShyTweaks:** The loot record stayed up after your bags closed. Opened from the bags, it goes and comes back with them
- **Tests:** Failing tests and code related to performance enhancements fixed
- **Tests:** Tests were failing on old settings
- **Version:** Version upgrade from new data for routing changes on Horde

## 6.0.0 (17 Dec 2026)

### Changed
- **Defaults:** ShyPanel and ShyTip defaults as well as ShyGround required

## 5.9.5 (17 Dec 2026)

### Fixed
- **Missing Buffs:** Buff question icon was missing when nameplates were off

## 5.9.4 (17 Dec 2026)

### Added
- **ShyCore:** On Choose your own, a new Shy part waits for you. The login card offers it, and Home marks it New until you pick

### Changed
- **ShyAuction:** The auction tabs talk plainer. Sell sorts "most valuable first" instead of "worth first"
- **ShyBags:** Your bag settings and messages read friendlier. "Not scanned yet" is now "not seen yet"
- **ShyBags, ShyAuction:** Leaner comments and friendlier player text
- **ShyBuffs:** The two ask timers had names that read almost the same. They're Between asks and Same person again now
- **ShyBuffs:** The buff settings and tooltips sound friendlier. "Who gets your buffs" is where you hand out blessings now
- **ShyBuffs:** Clearer comments, friendlier settings and tooltips
- **ShyChat:** A few chat settings and tips read more plainly. Up arrow recalls is called Arrow key history now
- **ShyChat:** The whisper rows sit under Whisper windows. Brackets is called Tag brackets so you don't mix it up with names
- **ShyCore:** A new Shy part follows the start you picked. Recommended and Everything switch it on for you
- **ShyDruid:** The bear tank tip at 20 comes in short steps now. Growl back what hits a friend
- **ShyFrames:** Frame settings and click-casting tips sound friendlier. You clear a click now instead of letting it go
- **ShyHunter:** Lone Wolf's guide tip is easier to follow. Quest with your pet out, then put it away for dungeons
- **ShyMage:** The Arcane guide tells you to spend your build-up. A few other mage tips sound plainer too
- **ShyPriest:** The level 30 tip takes a breath now. Open with Embrace and Pain, then Mind Blast and Flay
- **ShyRogue:** Big combo points says blades, not pips. That's what you've been looking at all along
- **ShyShaman:** Your guide says to Flame Shock anything that lives long. Two key tips read more easily too
- **ShyWarlock:** Demonic Sacrifice's key says plainly that it trades your demon away. Four guide tips read more smoothly

### Fixed
- **ShyAuction:** Picking a length on the Sell tab skipped your settings. Post for keeps up with it now
- **ShyBuffs:** A shared setup could push your target's debuff limit past the slider. It stays between 4 and 24 now
- **ShyChat:** Lowering Lines per person waited for the next whisper to trim. Your saved conversations shrink right away now
- **ShyFrames:** Rest and fight glow went grey with your frame off, though your pet still glowed. You can set it while your pet's frame is on now
- **ShyFrames:** Name size skipped your raid frames until something redrew them. Raid names change right away now
- **ShyRogue:** The poison box's Edit Mode panel left out two settings. The charges and low stock sliders are there too
- **ShyWay:** The 5.9 update switched ShyWay off. New parts now follow your start, and Choose your own shows them as New
- **ShyWay:** The 5.9 update mistook ShyWay for a new part and switched it off. Your characters get it back at their next login
- **Spellbook & Talents:** Use default spellbook and talents

## 5.9.3 (16 Dec 2026)

### Added
- **ShyGear:** With dual spec, item tooltips show a row for each spec. An upgrade for your other spec gets two arrows in your bags

### Changed
- **ShyCore:** Rooms in the /shy window fold under their heads. Alerts, Questing, Screen and camera and the cooldown manager open or shut with a click
- **ShyPlates:** Enemy nameplates no longer get debuff rows built before they're needed. A plate gets its row when it shows one

## 5.9.2 (16 Dec 2026)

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

## 5.9.1 (15 Dec 2026)

### Added
- **Layouts:** Twin, Lifeline and Tavern join the screen layouts. Minimal is Zen now and Fineline is Horizon

### Changed
- **Layouts:** Settings talk about your layout and your action bars. The word "console" is gone from their descriptions
- **ShyQuest:** Quest marks on your minimap grow with the map when you make it larger. They used to stay tiny
- **ShyQuest:** The guides take you from 1 to 60 about 5 hours quicker. Fewer long hikes for one sad little quest
- **ShyQuest:** The guide weighs a quest's whole chain before sending you far. A cheap first step that opens a rich one still gets the trip
- **ShyQuest:** Your quest data matches the game's latest patch. That's 41 more quests, and fresher spawns for the guide to steer you by

### Fixed
- **ShyMaps:** Opening your map with the gamepad's wheel flashed the game's map for a frame first. Yours comes up clean now
- **ShyQuest:** You could tick off a kill step before taking the quest. The card then sent you to a hand-in with nothing to hand in. It sends you back to the kill now
- **ShyQuest:** A quest's page said "Pick up from" even when you hand it in, or when an item starts it. It names the right step now
- **ShyQuest:** The card could show an old distance to one of your first stops when a route took a moment to build. Every stop gets measured again now
- **ShyQuest:** After a flight or a boat, your minimap could keep the quest pins from where you took off. It picks fresh ones when you land
- **ShySkin:** On a gamepad, B in the talent window closed yours and left the game's up. Both close together now
- **ShySkin:** On a gamepad the talent window showed the game's own talents behind yours. The arrow also started on one you couldn't see. Yours stands alone now

## 5.9.0 (15 Dec 2026)

### Added
- **ShyBars:** Shy has its own action bars now. Drag a bar's edge and its buttons flow into more or fewer rows
- **ShyCore:** A Shy part you install later stays off on characters you've already set up. Switch it on where you want it
- **ShyCore:** Drawers can slide a housing that follows your bars, so a tucked flyout leaves no stale frame behind

### Changed
- **Dock:** Bottom action bars are docked on each other in Edit Mode, so dragging the lowest carries the whole stack
- **ShyBags:** The gold tab lines up your auction takings in columns. All time, 7 days and today sit under the money they match
- **ShyCore:** Menus show on/off choices as switches, the same ones Settings has. Notes that just sat in a list moved up into its title
- **ShyPlates:** Stacking is the game's own setting now, so it always matches the game's Options. Stack height gives piled-up plates more room
- **ShyQuest:** Your guide checks its next steps faster, so the quest list refreshes with less hitching

### Fixed
- **Dock:** Every action bar wears its frame wherever you drag it, and bars that touch share one outline
- **Dock:** Side bars keep their frame when you move them off their spot, and their flyout slides that one frame
- **ShyBags:** On a gamepad, bags opened in a fight ignored A and B. The game's own bags step in until the fight's over
- **ShyCore:** Browsing your spellbook or talents on a gamepad could make the game's bars error in your next fight. They hold up now
- **ShyDock:** Side bars on the Joined console hid behind chat and the meter. They sit just past them now
- **ShyFrames:** Health numbers and names sat a hair off-centre on your frames. They line up to the pixel in every look now
- **ShyQuest:** The game could stall for a beat when your next stop was far down the guide. It looks ahead in small bites now
- **ShySkin:** The game's pop-up buttons got a hook of ours, and the game then refused your gamepad bars in a fight. The buttons stay the game's now
- **ShySkin:** Pressing X on a spell in your spellbook with a gamepad threw an error. The spell goes on the next pad button you press

## 5.8.0 (13 Dec 2026)

### Added
- **ShyCore:** Gamepad windows show what each button does along the bottom. Lost a window? View brings it back
- **ShyCore:** A gamepad footer shows the buttons that work on each window, with the shoulders flipping chat tabs. Dialogs, trainers and flights follow the d-pad too
- **ShyCore:** Our menus, questions and windows work with a gamepad in Gamepad UI mode. The d-pad moves, A picks, B backs out
- **ShyDock:** Gamepad UI gets its own screen. Our cooldown manager sits over the game's gamepad bars, and /shy dock pad brings it back

### Changed
- **ShyBuffs:** The ask, give and offer icons past your buffs fold onto the next line when the map leaves no room. They stay clear of the head and the map
- **ShyChat:** Right-clicking a chat tab opens the same menu as the gear. It works with a gamepad too
- **ShyCore:** The gamepad footer draws real button shapes now. The d-pad lights the direction you press, and triggers, sticks and the menu buttons have their own icons

### Fixed
- **ShyChat:** With a gamepad, the game blocked its own bars after you opened a chat tab's menu. We leave the game's tab menu alone now
- **ShyGroup:** Pressing search with a gamepad got the game blaming an addon. It leaves the search to the game's Group Finder now
- **ShyMaps:** The gamepad's Quest & Maps wheel opened the game's map over ours. Ours opens now
- **ShyQuest:** The gamepad's quest tracker shortcut had nothing to open. It lands on your quest window now
- **ShySkin:** With a gamepad, the game's menus didn't light the row you were on. They do now

## 5.7.14 (13 Dec 2026)

### Added
- **ShyCore:** Valentine's and New Year looks
- **ShyCore:** Presets come in groups with a search at the top right, like Screens. Type rainbow and you get the rainbows
- **ShyCore:** Fireworks go off inside your windows now. Rockets climb, burst, hang and drift down while your words sit on top
- **ShyCore:** A New Year look brings fireworks, champagne or a party to your windows. Nobody has to sweep up the confetti
- **ShyCore:** A Valentine's look dresses your windows in roses, glass hearts or lace. Petals drift down behind them

### Changed
- **ShyCore:** The presets search grows with your font. It stays as tall as the tabs at most
- **ShyCore:** Winter Veil, Deck the Halls, Sweetheart, Countdown and Bubbly borders slim down. They leave more room between pieces
- **ShyCore:** The fireworks show goes off more often, with one more firework in big windows
- **ShyCore:** Fireworks wears a gold deco frame now. A thin gold rule with small stars, and a sunburst on each corner in your color
- **ShyCore:** The Fireworks border stands real fireworks on its wire. Rockets, fountains, cakes and candles, with firecrackers hanging off the bottom
- **ShyCore:** Presets sit in groups by style, like Metal and leather or Space. The search shares the tabs' row
- **ShyCore:** Fireworks look like the real thing now. Thin trails burst and fall, with a gold willow on each corner
- **ShyCore:** The Valentine's and New Year looks take on your color now. The backdrops lean your way, and the fireworks start in your color
- **ShyCore:** Big hearts and mirror balls sit half on your window's corner now. Grove's gems tuck in a little too

### Fixed
- **ShyCore:** In a wide font the presets search covered the last tab. Tabs read a touch smaller and the search makes room
- **ShyCore:** With a gamepad on, dropdowns keep the game's own menu
- **ShyCore:** The Fireworks preset still talked about a gold willow. It says sunbursts at the corners, like you see
- **ShyCore:** In looks with a color sweep, the sides of search boxes could vanish. They show all the way round now
- **ShyCore:** With a gamepad on, dropdowns keep the game's own menu, and closing windows no longer blocks the interact button
- **ShyCore:** The fireworks show kept going after you picked another look. It stops the moment you switch
- **ShyCore:** The presets search sat tight on the line under the tabs. It gets the same breathing room as on Screens
- **ShyCore:** Going from Aurora to Dusk or Rainbow Road could leave the title bar white. Every color gets drawn fresh when you switch presets
- **ShyCore:** Countdown and the other holiday looks dropped their side garlands after you tried another look. They come back with the corners now
- **ShyCore:** Holiday and Grove borders sometimes lost a few sides on your chat. The whole frame shows up every time now
- **ShyCore:** Heartstrings crowded your words with dangling hearts and a busy backdrop. The hearts sit on a slim ribbon now, over a faint damask
- **ShyQuest:** On a gamepad the game's quest tracker stays hidden behind ours, as it does with mouse and keys
- **ShyQuest:** On a gamepad the game's quest tracker stays hidden

### Removed
- **ShyCore:** Love Letters is gone. Its lace never looked like more than a doily, so the Valentine's look keeps roses and hearts

## 5.7.13 (12 Dec 2026)

### Fixed
- **Quest Objectives:** Quest objectives didn't have proper spacing between horizontal ruler

## 5.7.12 (12 Dec 2026)

### Changed
- **ShyCore:** Quest rewards sit in two columns when picking an item, and tall reward lists scroll cleanly inside the window

### Fixed
- **Quests:** Truncation and line issues with padding fixed

## 5.7.11 (12 Dec 2026)

### Added
- **ShyMaps:** Rare pins show when a creature was last spotted and let you mute or unmute its alerts
- **ShyQuest:** Scattered quest mobs watch for themselves while you level instead of dragging you across the zone, and mark their quests
- **ShyScanner:** Alerts you when rare creatures or elusive quest spawns appear nearby, with a 3D target button and nameplate marks

### Changed
- **ShyCore:** Moving your quest, vendor, trainer or flight window lines up the rest by their top-left corner
- **ShyMaps:** Rare creature markers wear a chiseled silver dragon crest
- **ShyPlates:** Nameplate buff and debuff icons are square with the same frame, swipe and number sizing as unit frames

### Fixed
- **Range Indicator:** New font did not support old range indicator icon
- **ShyBuffs:** Buff and portrait cooldown child frames could cause taint in combat, and frame timer numbers default to 11 now
- **ShyBuffs:** New buffs slid across their timers and replayed their flash after combat. They fade in place now
- **ShyChat:** Recalling a slash command or clicking out of chat left Up mid-list. Pressing Up starts at your latest line now
- **ShyQuest:** The quest log could stop scrolling to the bottom after quests changed. It updates its scroll range now

## 5.7.10 (12 Dec 2026)

### Added
- **ShyCore:** Quest and gossip windows show campaign, dungeon and reputation tags, learned spells and recipes, and side-docked reward tooltips
- **ShyXP:** Pick where your XP bar sits right from Home

### Changed
- **ShyBuffs:** Buff and debuff icons on unit frames are larger with a darker timer backdrop and a Number size slider
- **ShyCore:** The spoken word in quest and gossip text wears an underline and tint so you can follow along on any paper
- **ShyCore:** Cooldown sweeps on icons are darker so you can tell what's on cooldown at a glance
- **ShyCore:** Counts, key labels and timers on your icons use a sharper condensed number font so small digits stay readable
- **ShyCore:** Changed settings keep their reset button in sight at the end of the row
- **ShyMaps:** Terrain maps stay sharp as you zoom without shimmering
- **ShyPlates:** Nameplate icons are larger with a darker timer sweep and a Number size slider
- **ShySkin:** Your friends and social window keeps the game's own layout and data, styled in your theme

### Fixed
- **Quest Window:** Small adjustments
- **ShyCore:** Settings marked your Home preset choices as changed. Resetting them goes back to your preset now

## 5.7.9 (12 Dec 2026)

### Added
- **ShySkin:** Trainer and vendor windows get a Back button when you came from a dialog. Skip-gossip leaves you there

### Changed
- **ShyCore:** Quest and gossip text are easier to read on every paper. The voice lights each word as it's said, in an ink that suits the page
- **ShyGear:** Fury warriors who can dual wield are no longer shown two-handers. They get one-handers for each hand

### Fixed
- **ShyAuction:** Upgrades and Buy showed stats from a different listing of the same item. They show the one you pick now

## 5.7.8 (11 Dec 2026)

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

## 5.7.7 (10 Dec 2026)

### Fixed
- **Guides:** Guide window was showing poor UX for past quests. Implements spatial hysteresis on entering vs staying in a camp's ground
- **Hearthstone weight:** Outdated estimated were being weighted

## 5.7.6 (10 Dec 2026)

### Fixed
- **Docking:** Docking was causing too many automatic layout shifts and breaking things
- **Guides:** Game updates and docking
- **Minimap:** Minimap docking iteration

## 5.7.5 (9 Dec 2026)

### Fixed
- **Flight Masters:** Flights were fading HUD and collapsing minimap. Flight locations were not showing up in search

## 5.7.4 (9 Dec 2026)

### Fixed
- **ShyDock:** Loot rolls and the loot window covered your action bars. Every layout gives them a spot beside your character now
- **ShyGroup:** The class filter in the group finder skipped Druids. They get a button too. Searches for other classes leave them out
- **ShyQuest:** Crossing another quest's ground on the way to your step stopped the arrow dead. It keeps pointing where you're headed
- **ShySkin:** Some looks made the loot window and roll cards too see-through to read. They stay solid enough at any Background setting
- **ShySkin:** Hovering an empty button on your bottom bars in a fight flooded you with blocked-action warnings. The bars stay quiet now

## 5.7.3 (8 Dec 2026)

### Fixed
- **ShyCore:** Carrying a piece to a new spot could throw an error over its name label. The label has a font from the start now
- **ShyCore:** Pieces that fade in could throw an error when the game hid their opacity from us. They just appear now

## 5.7.2 (8 Dec 2026)

### Changed
- **ShyCore:** The hearthstone and meeting stone pins look like the game's own now. A pale pebble and a standing stone, each with a glowing rune
- **ShyCore:** Pieces glide to their new spot when another one comes, goes or changes size. Nothing jumps

### Fixed
- **ShyWay:** A goal up on a ledge left you with no line for ages. The line to the foot of the climb shows in a few seconds now

## 5.7.0 (7 Dec 2026)

### Added
- **ShyChat:** Drag a chat window onto another to join them as tabs. Pull a tab away to set it free again
- **ShyPanel:** Drag a plugin from one bar to the other, or off the bars to remove it. A narrow bar shows +3 and a click lists what didn't fit

### Changed
- **ShyDock:** The deck keeps one header, and the other boxes switch from its menu. Pieces now dock to the action bars' housing as one panel
- **ShyGroup:** The Group Finder board has more filters and lays rows out so nothing gets cut. Runs show what role they still need as marks
- **ShyMaps:** The map is sharper up close, and dungeon rooms and ground tiles are redrawn. Pins, quest words and speed tests came along
- **ShyQuest:** The quest card's title never gets cut. When the card is narrow, its small buttons step aside into the header menu
- **ShySkin:** The profession window handles enchants properly. Pick the item to enchant from your bags and recipe names are shorter

### Fixed
- **ShyBuffs:** Buffs someone else can give you showed no gold edge or list tab on the pill. They do now
- **ShyChat:** A chat window lying over another let the lower one's words show through. Its background is solid now, and a tab you drag carries its name

## 5.6.1 (6 Dec 2026)

### Added
- **ShyChat:** Whisper windows get a minimize button beside maximize. In the game's look it wears the game's own hide button
- **ShyCore:** Pieces on your screen's edge can drop their corner and side art. Joined pieces now line up by the border you see

### Changed
- **ShyBuffs:** A debuff you can remove lights its cell with a glow and a wash. The line round it is gone, since that's your target's
- **ShyCore:** Corner accents on your screen's edge are off until you ask. Settings has a Corners on the edge row
- **ShyCore:** Yule string lights hang in swags with a bulb low in each. Grove's mini vines match the piece they dock to
- **ShyDock:** Your info bars find their own spot. They sit where your console layout keeps room, and gold, bags and repairs share the left one

### Fixed
- **ShyCore:** Menu buttons stayed lit after your mouse left them or the menu closed. They go back to rest now
- **ShyKeys:** Layouts left copies of your own spells and macros piling up on your bars. Each one stays on its first button now

## 5.6.0 (6 Dec 2026)

### Added
- **ShyBags:** New items show how many came in since you last looked. Search "new" finds them all
- **ShyBuffs:** A reminder row for what you forgot to put up before a pull. Hide any buff you don't care about
- **ShyChat:** Choose when chat shows. It hides until something is said, and stays up while you type
- **ShyCore:** Share your whole setup as a code. Paste one in and it lands beside your own, which stays untouched
- **ShyCore:** Every addon's settings travel in a shared setup code. What's yours alone stays home
- **ShyCore:** Edit Mode layouts get a picker you can switch, copy, rename and share. Pieces keep their own spot in each layout
- **ShyDock:** Your power bar marks what your main ability costs. It also shows the five seconds after a cast when spirit gives no mana
- **ShyFrames:** Your raid gets its own cells. Pick it in settings, and it keeps a home in every console layout
- **ShyPlates:** Plates tell you what to do. Your interrupt shows on the cast bar, and you can see who a cast is aimed at
- **ShySkin:** Loot rolls, the ready check and trade get a proper card. Inspect, warnings and procs match your look too
- **ShyTip:** Choose when the pings and markers strip shows. Off the cockpit it fades out until you need it
- **ShyTweaks:** A loot record. See what you got, who won the rest and what each outing was worth
- **ShyXP:** Your PvP rank and Legacy track get a bar like a faction's. A quiet line under your bars shows gold, ping and the clock

### Changed
- **ShyBuffs:** Drag your buffs or debuffs back near each other and they pair up again. With no buffs on you, the debuffs sit at the top
- **ShyCore:** The little tool buttons in headers wear the same red button as the big ones. They're just smaller, and dark while off
- **ShyFrames:** Your party stands over your plates as a square now, two cells across and two down. Each cell is bigger and easier to read
- **ShyPaladin:** The twist box takes the sounds you picked for alerts. Its settings ride along when you share your setup
- **ShyQuest:** Spirit healers wear the family's winged figure on both maps. The card keeps up while you're dead
- **ShyQuest:** Your body is a bone-white skull with glowing red eyes now, the same on both maps. It fades out when your arrow comes over it
- **ShyQuest:** Your body shows as the game's skull on both maps. Spirit healers wear a winged sigil, not a gravestone
- **ShyRogue:** Stretch the lockbox row by any corner or side. The icon grows with its height
- **ShyWarrior:** Drag the openings box wider or narrower and its rows follow. Your openings and rage ride along when you share your setup

### Fixed
- **ShyBuffs:** Debuffs only docked under your buffs when you let go near the bottom. Drop them anywhere under the buff rows and they hook on
- **ShyCore:** A card's distance got cut off or shoved its neighbors as you walked. The card keeps room for the longest one now
- **ShyKeys:** The number row lost its bar when you turned a side bar in Edit Mode. It follows the bar's new shape now

## 5.5.1 (5 Dec 2026)

### Changed
- **ShyCore:** Every alert at the top can be dismissed. Right-click it, or open the list and hit the ├ù. One button clears them all
- **ShyQuest:** While a guide leads you, the waypoint arrow stays on your next step. Only Settings turns it off

### Fixed
- **ShyBuffs:** The buffs' handle stood taller than the icons it sat beside. It matches their height now
- **ShyCore:** Fold the menu while it sits at the bottom of the screen and it vanished. The header stays put now, and it opens upward

## 5.5.0 (5 Dec 2026)

### Added
- **ShyCore:** Click the map's or the quest list's header and it folds away to just that bar. Low on the screen, it opens upward
- **ShyCore:** A padlock by the minimap locks the screen. Shut, nothing moves until you open it
- **ShySkin:** The minimap strip has a clock and a calendar. Point at one for the date, your time and the realm's, and what's on today
- **ShyWay:** Paths and suggested routes live on ShyWay's settings page. You can switch ShyWay off from Home without a reload

### Changed
- **ShyBuffs:** Drag your buffs by their handle and they stay on the side you grabbed. Let go alone and they grow toward the screen's middle
- **ShyBuffs:** Your debuffs dock under your buffs. Drag them away and they run toward the screen's middle. With none on you, a quiet line holds their place
- **ShyBuffs:** Carry your buffs across the middle of the screen and they turn to grow inward. The handle stays under your mouse
- **ShyCore:** The Shy menu opens with Settings, then a list of your addons. The Esc menu's ShyUI button splits in two, its arrow pressing on its own
- **ShyCore:** Menus split their sections with a thin carved groove. The game's own menus get the same line
- **ShyCore:** Small buttons in headers and pagers wear the game's little square button. They press in when you hold them
- **ShyCore:** The Matrix look is the Terminal look now, with a calmer glow. Every look's art is redrawn to stay crisp at any size
- **ShyCore:** Every window writes its name in the same plain letters at one size. The big glowing logo titles are gone
- **ShyCore:** Nothing pops up while you're dragging a piece. No tooltips, no hovers, until you let go
- **ShyDock:** The menu hangs under your quests now. Move the quests and it follows. Drag it off and it stays where you drop it
- **ShyFrames:** Your pet and focus hang under your frame the way the game hangs them. Your target's target hangs under your target
- **ShyMaps:** Leave the map out on a continent and it opens on your zone next time. You see the whole zone at least
- **ShyQuest:** While you run a dungeon, the minimap marks only the quests that run needs
- **ShyQuest:** In a dungeon run, the card keeps your look and your accent. Only what's inside takes the dungeon's colors
- **ShyQuest:** The levelling guides time each walk round the hills and lakes in the way. Some level ranges moved to other zones
- **ShyQuest:** The levelling guides count what you kill while a camp's quest creatures respawn. Several routes changed towns
- **ShyQuest:** The levelling guides are planned again. Each few levels takes the quickest of three ways to play, and finding a new area counts

### Fixed
- **ShyCore:** Picking a new theme could stop halfway once your talent tabs were dressed. The whole screen repaints now
- **ShyCore:** Turning a part off from Home left bits of it on screen until you reloaded. Everything it drew goes at once now
- **ShyDock:** The menu's header and tray lagged a beat behind when you dragged the quests or the map. They move together now
- **ShyQuest:** With side bars under the map, the quest card sat on top of them. It stands beside them now
- **ShyQuest:** While you walked an escort, the minimap drew a second trail over the escort's own. It steps aside until the escort's done
- **ShyQuest:** On a narrow card the dungeon run banner's words ran into each other. It keeps just the step you're on when space is tight
- **ShySkin:** Turning your frames off with the talent page open threw an error. The page carries on without them

## 5.4.10 (4 Dec 2026)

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

## 5.4.9 (4 Dec 2026)

### Added
- **ShyBuffs:** Pick the blessing you'd like. Paladins in your group give you that one first, and they see what you asked for
- **ShyBuffs:** A row of buffs beside the minimap. Cast what a friend lacks, give your group a buff, or ask someone who can
- **ShyCore:** A slot can carry a small tab with a dropdown arrow. It shows when a click opens a list to pick from
- **ShyQuest:** The guide sends you to the auctioneer for a quest item that drops rarely. The card says what it costs
- **ShyQuest:** The guide sets aside a far trip that pays little. It waits under your steps until it's worth the walk
- **ShyQuest:** The card warns you when the way to a stop crosses ground far above your level and there's no kinder way round

### Changed
- **ShyChat:** Chat bubbles and whispers stop checking when nothing is said. A quiet chat costs next to nothing
- **ShyCore:** Drawers, handles and themed pieces rest while nothing moves. The game spends less on them
- **ShyDock:** The bars and the console redo their layout only when something they depend on changed
- **ShyMonitor:** The monitor window only redraws the rows you can see. Watching your addons costs less
- **ShyPlates:** Plates and unit frames listen only while they're on screen. Crowded towns cost you less
- **ShyQuest:** A camp with one fighter too high in it still leads. You work the rest, and the card says who to leave for later
- **ShyQuest:** The creature on the guide's circle sits round in it. Before, its head was a square cut to fit
- **ShySkin:** The zone text, threat meter, tooltip and cooldown icons skip work when nothing changed
- **ShyTip:** A unit's tooltip hangs below and right of your cursor. The pointer no longer covers it
- **ShyWay:** Your route asks the ground less when you step aside. It joins the way it had instead of drawing a new one
- **ShyWay:** Your route plans flights from where you stand. It goes round dangerous ground when the detour adds a minute or three, not a share of the walk

### Fixed
- **ShyCore:** The top plate's weave and lights spilled over the frame in some looks. They sit inside it now, in every look
- **ShyHunter:** Your pet key calls it, mends it or revives it when it's dead. Shots send it at what you're hitting, not at a corpse
- **ShyQuest:** Your place in the guide was lost when several travel steps in a row were cut. It picks up at the nearest step that's left

## 5.4.8 (2 Dec 2026)

### Added
- **ShyPlates:** A plate behind a wall fades to a name. It comes back whole when it's in a fight or your target

### Changed
- **ShyQuest:** The minimap and the route cost less when you zoom or learn a new ride. Only what changed is worked out again
- **ShyWay:** Your route steers round ground where creatures 10 or more levels over you live. It only goes round when the detour isn't far longer

### Fixed
- **ShyCore:** A thin strip of ground showed under the tray's cells at the bottom. The line sits over them now
- **ShyCore:** Some notices came out too narrow when a look used a font from another alphabet. They fit their words now
- **ShyPlates:** A full health bar ended a pixel short of the plate's line on the right and at the foot. It meets the line now
- **ShyQuest:** Some flight masters weren't known as flight masters. Quests that need a flight now find them
- **ShyRecap:** The death row stayed dim after you closed its ledger. It lights up again until you open it next time
- **ShyWay:** The route line flipped between two near-equal ways as you walked. It sticks with the one you're on

## 5.4.7 (2 Dec 2026)

### Changed
- **ShyCore:** If you had your voice addon built in before, you get one gold note after login. It says it works on its own now and where to build it in again

### Fixed
- **ShyCore:** Some notices were cut short when a look used its own letters. They fit their words now
- **ShyQuest:** The road to your pin kept its old shape after you zoomed the map. It redraws to fit now

## 5.4.6 (2 Dec 2026)

### Added
- **ShySkin:** Setup lists your voice addon under the quest window. Tick it to build it in, or leave it on its own

### Changed
- **ShyCore:** Your voice addon plays in our quest window only when you join it. There's a skip key beside play, and it stays on its own until then
- **ShySkin:** The talent window has a search now. Your spec shows a tick, and the game's talent tab opens ours

### Fixed
- **ShySkin:** The talent button in the menu bar sometimes stopped answering clicks after the bar moved. It answers again
- **ShySkin:** The talent window lost the game's frames and rings when you wore the game's own look. They stay now

## 5.4.5 (2 Dec 2026)

### Added
- **ShyPlates:** Friendly players, NPCs and your pet each get their own plate size, width and name size. Friendly players can be a plain name too
- **ShyQuest:** Your quest list can be resized now. XP and reputation sit under it, and a long lead title wraps instead of getting cut

### Changed
- **ShyBuffs:** Your buffs and the armor stand stay beside the minimap when it moves or grows. A spot you pick yourself stays yours
- **ShyCore:** Small plaques get softer frame corners in the game's look. Buttons keep a faint glow at rest, and a new Lichen ground takes your color
- **ShyCore:** In the game's own look, frames, rings and buttons take your color. Windows show a round icon up top
- **ShyKeys:** The enemy nameplates key moves to Alt + V. Ctrl + V is already the game's. Other keys taken on Ctrl try Alt next
- **ShyPlates:** Enemy players get a class-colored seal with their level. Their bar is red, or yellow while they can't fight you
- **ShySkin:** At the merchant, the Sell key turns into Back to the goods on its page. It keeps its width, so a click doesn't slide it out from under you
- **ShyTip:** Hovering a dead creature no longer shows a skinning or mining mark. Your quest already tells you what you want from it
- **ShyTip:** Hovering a unit shows its level on the same tab as its plate. A dead unit's bar is just empty and grey, and a feigning hunter doesn't read as dead
- **ShyTip:** A unit's level sits on a tab at the bar's left end. Rank shows as a mark on it, and an enemy player's tab wears their class color

### Fixed
- **ShyCore:** The alarm card popped up over your settings and setup windows. It sits under them now
- **ShyCore:** The voice players' buttons got moved out of reach. Skip and pause stay where the game puts them, so you can press them
- **ShyDock:** The stance bar floated alone when nothing else showed in the cockpit. It gets its plate now
- **ShyFrames:** Heal predictions, shields and hit flashes drew over the art's lines in the game's look. They stay inside the bar now
- **ShyPlates:** The dark ground behind a health bar poked past the line's cut corners. It sits inside the line now
- **ShyPlates:** A full health bar stopped short of its frame on the right and at the foot. It reaches the frame all round now
- **ShyPlates:** Plates showed through themselves when the game faded them, and a pale seam ran between the line and the bar. Both are gone
- **ShyQuest:** Vahlarriel's Vengeance had you take it before the pendant was back. It waits for the pendant now. Your levelling guides are re-planned to match
- **ShySkin:** The armor stand sat under the minimap, away from the rest. It stands beside the map's foot now, and drops under the corner when your buffs hang that low
- **ShySkin:** Tracked bars in the game's own look were too small to read in the console. Their track and end light grow with the bar now
- **ShyWay:** Your route tried to send you off a cliff in Thousand Needles. It skips that drop now

## 5.4.4 (1 Dec 2026)

### Fixed
- **ShyCore:** Gradient colors broke on nameplates, where the game won't say where a piece sits. They take your key color there now

## 5.4.3 (1 Dec 2026)

### Changed
- **ShyCore:** In the game's own look, hovers wear the game's tooltip frame. A unit's plaque wears your look's frame in every look
- **ShyDock:** The cooldown manager starts Small. If you never picked a size, yours moves to Small once
- **ShyDock:** The racks beside your bars keep one shape in each layout. Your number row stays put as bar rows come and go
- **ShyDock:** Your essential cooldowns stay in one row. They shrink to fit instead of wrapping
- **ShyPlates:** Nameplates sit in your look's own housing, with its frame and sky. The empty part of a bar is a darker well, so health reads at a glance
- **ShyQuest:** You can make your quest card taller than its spot allows. In the deck, what's under it moves down
- **ShySkin:** In the game's own look your bags, Esc menu, pop-ups and Edit Mode keep the game's frames. Silver greys them

### Fixed
- **ShyCore:** Buttons looked rough when drawn small. Their art keeps clean edges at every size now
- **ShyCore:** Look art broke up into noise when it was drawn small. It keeps clean lines at every size now
- **ShyCore:** The colored band behind a tooltip's title stopped short of the frame. It reaches both sides now
- **ShyFrames:** Your frame and your target's sat at different heights in the game's art. Their bars line up now
- **ShyPlates:** The count beside a nameplate's icon sat a hair off and blurred at some sizes. It's centered and sharp now. Threat colors are a touch softer
- **ShySkin:** Tracked bars in the game's own look sat a gap off their icons. They line up and match the icon's height now

## 5.4.2 (1 Dec 2026)

### Fixed
- **ShyDock:** Your cooldown manager's tracked bars could land on your frames. They sit clear of them now. The stance bar lost its glowing frame, which lagged in fights

## 5.4.1 (1 Dec 2026)

### Fixed
- **ShyDock:** Picking the game's Classic or Modern layout threw out your cooldown manager. It stays now, and sits just over the game's bars

## 5.4.0 (1 Dec 2026)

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

## 5.3.2 (30 Nov 2026)

### Changed
- **ShySkin:** The game's windows made new show up on setup's first page. Tick one and it's on, restyled game or not

## 5.3.1 (30 Nov 2026)

### Changed
- **ShyCore:** Recommended and Everything in setup also set your camera, targeting and loot. The camera never follows, sticky targeting is off and auto loot is on
- **ShyDock:** If the game's swing timer is on, our swing row takes its place in your cooldown bars. Turn it off later and it stays off

## 5.3.0 (30 Nov 2026)

### Changed
- **ShyCore:** Your game looks the way it always did until you say so. Setup asks what you play and only turns on those addons. /shy off puts it all back
- **ShyKeys:** Turning keys on in setup starts at Yes and walks you through each key that changes. They follow your talents once set
- **ShyPlates:** Friendly NPCs get nameplates too. Turning plates on shows them, since the game ships them off
- **ShyQuest:** Quest nameplate marks now work on friendly NPCs. Their nameplates stay on while marks are on

### Fixed
- **ShyCore:** Going back to the game's UI left our bar frame and gryphons round your bars. Now it puts the chat and every frame back too
- **ShyDock:** After going back to the game's UI you'd see two pairs of gryphons, or none. Now you get one pair, and none if your layout hides them

## 5.2.23 (29 Nov 2026)

### Added
- **ShyPlates:** Stacking has its own setting, so friends' plates can stack too. Your pet's plate sits over damage numbers and has a size slider

## 5.2.22 (29 Nov 2026)

### Added
- **ShyCore:** Every choice setup asks is a row in Settings too. Quest text, text size, arrow, fading and voices live there now
- **ShyDock:** Settings has a switch for each cooldown row and for health and power. Setup's cooldown page shows the same ones
- **ShyPlates:** Your own pet gets a full nameplate. Its bar shows how well it holds what it's fighting
- **ShyQuest:** Your pet's quests come first, followed as a chain in your class color. Turn it off from the card's menu
- **ShySkin:** Your pet's lessons show in our trainer window. You pick one, and the game's Train button teaches it

### Changed
- **ShyBags:** Your bags are always one window now. The game's bag buttons under the menu work like the ones in your bags
- **ShyCore:** Setup shows what you changed and Save only redoes that. Welcome lines link to each tab. Your keys ask to keep them, and No puts the old ones back
- **ShyCore:** A window you drag lands on the nearest grid line, however far. The grid stays bright while you hold Shift to place it freely
- **ShyDock:** Every class gets a pet bar under your bars. It slides out when a pet's there. The side bars and cooldown pieces answer to Settings too
- **ShyHunter:** Your shots and strikes send your pet in when it has nothing to fight. Feed Pet hands the food over instead of you eating it
- **ShyQuest:** The card's filter takes several words in any order. Quote a phrase, put - before a word to leave it out, or use a|b for either
- **ShyThreat:** The threat meter reads what your pet is fighting when you've got no target of your own
- **ShyWay:** Your route reads the ground's links faster. Long walks start sooner, and the steepest hill you can climb is a hair steeper

### Fixed
- **ShyCore:** Some cooldown lineups lost spells after a login. Ranked spells like Vindication were skipped. The lineup finds them by the game's own entry now

## 5.2.21 (29 Nov 2026)

### Added
- **ShyBags:** Right-click a worn bag to empty it into your others. Then you can take it off. Bag slots wait out a fight
- **ShyCore:** Esc closes the welcome and the send-off card, same as their ├ù does. The game's menu stays out of it
- **ShyMaps:** Town services show on the world map with its places. Click one to go there next. Pick which ones in the map's menu
- **ShyMaps:** Click a dock to see where its boats go, each stop numbered with how long it takes. Your route follows a boat stop by stop
- **ShyMaps:** Click a rare on the map and it can lead you to each place it turns up. Land you haven't seen looks warmer, like the paper
- **ShyQuest:** Search finds a quest by what its giver says. Quests worth doing anywhere, like your first mount, lead the list
- **ShyWay:** The minimap's foot lets you pick how your route keeps to roads. Mobs 6 levels above you count as danger, 5 below in the other mode

### Changed
- **ShyCore:** The ghost's walk back to the graveyard checks only when the game does. It stops polling as you run
- **ShyCore:** The faded minimap and map stop re-reading every pin ten times a second. The game runs lighter while they hide
- **ShyCore:** The away board's lines sit sharp and steady as they roll. The minimap hides under it too
- **ShyMaps:** The quest log button on the menu bar opens your quest list on the map too, not just its key
- **ShyMaps:** Rare marks are the game's rare sign, tinted by how their level stacks up against yours. Several places show a stack of signs
- **ShyMaps:** Rare marks wear a fine ring you can see the land through. A rare with many places gets a stack of rings under it
- **ShyMaps:** Friends on the map show up with their name and class color. Hover one to see why they aren't placed
- **ShyMaps:** The dungeon journal shows what City of Dalaran's bosses look like. One more in Karazhan Crypts too
- **ShyMaps:** Panning the map works the ground nearby out with less fuss. The game runs a little lighter
- **ShyMaps:** A rare's menu says "Take me there" now, not "Lead me". The map and the button follow suit
- **ShyQuest:** Your levelling guides are planned again. Camping 101 stops cutting in as a must-do, and a few Barrens and Hyjal legs run in a new order
- **ShyQuest:** The map draws your way ahead by boat and flight, not as a swim round the coast. A new setting picks how many steps it shows
- **ShyQuest:** Quest search opens lighter. It reads its names a little at a time and lets them go when you close it

### Fixed
- **ShyCore:** Numbers sat a hair off the middle of their circles, depending on the font. They're centered by their ink now
- **ShyMaps:** The floor numbers in the dungeon window sat a touch off their badges. They're centered now
- **ShyQuest:** Your first mount's quest showed up before you'd learned Riding. It waits for the lesson now, and says so
- **ShyQuest:** A few quests were missing from your log's help. The Prayer to Elune and the Darrowshire relic quest show up now
- **ShySkin:** Dropping an item on the mail slot, the shop window or a spell page did nothing when the game's window wasn't under it. Ours takes the drop now
- **ShyWay:** Long walks like Booty Bay to Light's Hope made the game stutter as you went. Your route remembers it's too far and stops redoing it
- **ShyWay:** The longest walks, like Booty Bay to Light's Hope, gave up as too far. Your route works them out now

## 5.2.20 (28 Nov 2026)

### Added
- **ShyBags:** Your bags show every character's professions and how far each has come. Hover a character's seat to see them too
- **ShyFrames:** Your player frame has a Resting zzz switch. Turn it off if the sleepy floater isn't for you
- **ShyFrames:** The game's sleepy zzz floats off your portrait when you rest in an inn or city. Your group crown and looter mark sit on the ring
- **ShyQuest:** Your route restocks ammo for your bow or gun, and a hunter's pet food. Shops you can't afford show grey, and the card says how much you're short
- **ShyQuest:** Your class's teleport shows up as a route step when it gets you there sooner than the hearthstone. A druid's Moonglade, a mage's cities
- **ShySkin:** The minimap says which floor you're on where floors stack, like a cave under a hill. Pick another and your route follows

### Changed
- **ShyCore:** Setup's game list drops Shorter loading screens, and gives it back if it set that. Build cards in an odd row sit centered, three over two
- **ShyQuest:** The class quest row and the guide's places stop redoing their work on every update. The game runs a little lighter

### Fixed
- **ShyBags:** Moving bags or selling at a shop could leave your action bars blocked in a fight. The game does the picking up now
- **ShyKeys:** A new character with a deleted one's name found its old macros and treated them as yours. They're recognized as ours now, and a job that got no key leaves your bars alone
- **ShyQuest:** Numbers and letters on map pins could jitter as the map slid. They glide with the pin now
- **ShySkin:** A restock at the shop said the bags were full of water when you'd stopped short. It counts what you really have now
- **ShySkin:** Your hunter pet's trainer refused every lesson. The game's own window handles pets now, in our colors. Train all skips them

## 5.2.19 (27 Nov 2026)

### Changed
- **ShyDock:** Your target's target, focus and pet hang under your frames now. After an update, a card offers to move your console there
- **ShyQuest:** Party lines from Shy start with ┬½ShyUI┬╗ now. If your group runs Shy too, they see it with the fox in color

### Fixed
- **ShyQuest:** The route could trade the tram for a rough guess at the walk and stick with it. It keeps the known way until the real one is worked out

## 5.2.18 (27 Nov 2026)

### Added
- **ShyCore:** Setup starts by asking what you want to play. Your layout, keys and gear advice follow the pick

### Changed
- **Settings:** Option descriptions read more plainly across the addons. Fewer stiff phrases, same choices
- **ShyCore:** Setup's welcome says what finishing would replace, like the game's layout. Your character starts on a profile of its own
- **ShyCore:** Asking for setup from /shy shows the welcome and brings you back after. A custom screen layout says Custom and has a Reset
- **ShyCore:** Asking for setup brings the welcome even once you're set up. It says welcome back and saves your changes
- **ShyCore:** Setup's welcome shows build cards with a role badge and the reset caveat. The steps up top are named and clickable. "Make it yours" is now "Customize"
- **ShyCore:** With many addons doing the same job, the "Your addons" page groups them by who replaces them. Each group has one button to turn it off
- **ShyCore:** Setup's welcome shows your picks as a card. Change one and a button takes you back to it

### Fixed
- **ShyGroup:** Your run offered nothing when you hadn't ticked a role. It offers what your build plays now
- **ShyMaps:** Stormwind's map hid under Elwynn's old painting of the city. Every capital's map lies on top now
- **ShyQuest:** Gray quests showed up in your route when nobody would hand them out. They wait until you track low-level quests
- **ShyQuest:** From the Dwarven District the tram sent you round by the Keep. The way ends in the tram hall now
- **ShyQuest:** The breath warning could start without knowing how much air you had. It reads it as the bar starts
- **ShyQuest:** The quest window sat on top of your map or your side bars. It finds a free spot under the map now
- **ShyQuest:** The class quest row sent you to givers that showed nothing. It skips gray quests the game hides and givers that don't list it
- **ShySkin:** Train all bought one lesson and left the rest. One click buys everything you can afford now

## 5.2.17 (27 Nov 2026)

### Added
- **ShyCore:** Shy spots addons doing a job it already does. A "Your addons" page lets you switch them off, and What's new lists each release's changes
- **ShyKeys:** "/shy keys force" lays out every key, even the ones you kept or moved. Put back still brings yours home

### Changed
- **ShyCore:** Drag the head and the whole column at the top goes with it. The zone line drops its coordinates
- **ShyGroup:** Your run, the replies waiting and the routes friends suggest sit in one row group under the head
- **ShyQuest:** Running out of air shows in the head as blue bubbles. The time left stays put at the end of the bar
- **ShyQuest:** Food and water come in whole stacks. A half stack took a bag slot all the same

## 5.2.16 (26 Nov 2026)

### Added
- **ShyCore:** Numbered pins show the order of things. Setup pages, talents, crates and key steps use them
- **ShyCore:** A grid shows while you move or size things. Pieces snap to its lines, and you can turn that off
- **ShySkin:** Talents you hold that your build doesn't take get a crimson ring. Hover says why and how to move the point

### Changed
- **ShyAuction:** Sell picks your price for you. It won't undercut below a floor you set, and it says why. Space posts the next item in the queue
- **ShyKeys:** Mage, druid and the other classes' keys moved. Wand on Z, armor on Shift + 5, talent picks match the new build
- **ShyQuest:** A creature you must kill shows as one line with its raid mark. The run banner scrolls with the card, and flights get no timer plate
- **ShyQuest:** Quests, items and the leveling guides match the new game build

### Fixed
- **ShyKeys:** The game moved your turn and strafe keys at log-in. They stay as you set them now

## 5.2.15 (26 Nov 2026)

### Changed
- **ShySkin:** The talent window shows your build's next talents with a turn badge. It follows the order even where the game's tree differs
- **ShySkin:** The new letter fills its room and drops the scroll bar when it fits. Send no longer loses a click, and the To list has a caret and a clear button

## 5.2.14 (26 Nov 2026)

### Changed
- **ShyChat:** Esc closes the whisper window you're in. The game's own whisper windows stay shut. Commands you type there run
- **ShyChat:** Esc closes the whisper window you're in. The typing row no longer says who it goes to
- **ShySkin:** The vendor's sell page lists everything a vendor buys and shows where each item fetches more
- **ShySkin:** The flight map shows the whole map again. It no longer zooms in on the flights you have

### Fixed
- **ShySkin:** Right-click menus cut off a name like "Invite to gro..." on first open. They fit the words now
- **ShySkin:** Right-click menus on players failed in instances. They open and light up as they should now
- **ShySkin:** The ├ù on the social window did nothing in a fight. It closes the window now
- **ShyWay:** The flight line jumped to the wrong leg when a flight came back past where it started. It follows your real position now

## 5.2.13 (25 Nov 2026)

### Fixed
- **ShyQuest:** From the Ashes was handed in without destroying the attack plans. The guide sends you to each one first
- **ShyQuest:** A quest you skipped in a guide far back wasn't picked up again. The guide sends you back for it now
- **ShyQuest:** "Fly to Menethil Harbor" stayed on the card after you'd walked into town. It clears now
- **ShyQuest:** A quest that waited on one you'd skipped in an earlier guide got stuck. The guide sends you back for it now
- **ShyQuest:** Seeking the Kor Gem was hidden or skipped when The Test of Righteousness needed its gem. It's offered and routed right now

## 5.2.12 (25 Nov 2026)

### Fixed
- **ShyQuest:** Blackfathom Deeps quests sent you away by boat before you could pick them up. They come first now
- **ShyQuest:** The guide flew you to a town you'd skipped. It passes that flight now and flies you from where you are

## 5.2.11 (25 Nov 2026)

### Changed
- **ShyQuest:** You won't be sent on an escort through elites at your level or higher. It comes back once you outlevel them

### Fixed
- **ShyCore:** Text boxes didn't follow their window when it was resized. They stretch with it now
- **ShyQuest:** New escort quests were taken for you and set off at once. They're left for you to start now
- **ShyQuest:** The trail and pin vanished when you stood on a spot's ground. They stay now, since the way may lead underground
- **ShyWay:** The trail to Sarltooth in the Wetlands went round the hills. It goes up the planks now

## 5.2.10 (25 Nov 2026)

### Fixed
- **ShyQuest:** You were sent back to the trainer for spells you already knew. It checks your spellbook now

## 5.2.9 (25 Nov 2026)

### Added
- **ShyBags:** Your currencies show in your bags, all your characters together. Your gold shows the ones you carry
- **ShyCore:** Your story on the away screen. Gold on all your characters, crates, Merchant's Favor and Honor, over the game's statistics rolling up
- **ShyCore:** Seven new game options in setup. Interact key, sharper picture, fuller grass, heavier weather, farther nameplates, camera past small things, shorter loading screens
- **ShyCrates:** Your crate count covers all your characters when ShyBags is on. It counts crates in bags, bank and mail
- **ShyCrates:** Waylaid Crates. See what fills each one, priced on its tooltip. A crate button on your bags opens a window to fill them, and the auction house gets a Crates page with a shopping list
- **ShyHots:** It knows how big each of your heals is now, with your gear and talents. Forget what it learned in Settings after a talent change
- **ShySkin:** A heal on your action bars shows how much of it would land. A strip fills with what the friend is missing
- **ShySkin:** Vendors that sell gear for a currency sort for you. Best for you, Cheapest or Level. Your currency shows beside your gold

### Changed
- **ShyCore:** Your keys and gear follow the build your talents make, even without ShyQuest. A spell you lose leaves its key
- **ShyDock:** You pick the console's layout, size and bars right in Settings. No trip to the Screen room
- **ShyFrames:** Your heal on a frame is mint where it lands and soft red where it'd be wasted. The bar's end lights gold when over half would be wasted
- **ShyKeys:** A new icon. It shows four keys laid out like the movement keys
- **ShyPaladin:** Your auras sit on 1, 2 and 3 in the same order as the game's bar. Devotion, Retribution, Concentration in every build
- **ShyQuest:** The trail on your maps holds still now. The spark that ran along it is gone, and walking costs less
- **ShyQuest:** Late-level guides from 34 to 60 are planned again. Some routes visit different zones now
- **ShyQuest:** Quest data rebuilt for the newest quests and what they pay. Guides are planned again, so a few routes changed
- **ShySkin:** Vendors that sell plans now sort by what the plan makes. Plans need your skill, so the ones you can learn come first
- **ShyTip:** Item, unit and object tooltips get one set of extra lines from every addon. A card can wear a tab, like Equipped, over its top edge

### Fixed
- **ShyCore:** Search words in the Settings list had a shadow that muddied the badge behind them. They're plain now
- **ShyDock:** The cast bar landed on your stance bar in a fight. The row now opens when the fight starts and stays open until it ends
- **ShyFrames:** Mouse 3, 4 and 5 did nothing over a party or raid frame. They press the key's button on your bars now, so a heal lands on that friend

## 5.2.8 (23 Nov 2026)

### Added
- **ShyQuest:** Creatures that share a spot with the one you need get marked. Hovers and cards say to kill them to make room
- **ShySkin:** Your professions window has Unlearn on each profession's card. The recipe list has a search by item level and a filter for sources and slots
- **ShyXP:** Your rested bar lights up while you rest. Well Rested and camp tents count toward how fast it fills

### Changed
- **ShyGear:** Quest rewards go by their vendor price again. The hand-in no longer quotes an auction price for a reward
- **ShyGear:** Quest rewards can be worth their auction price. Casters and hunters count melee weapons, and the hand-in names a reward that sells for more

### Fixed
- **ShyQuest:** The guide sent you back for travel steps you'd already skipped past. It marks them done once you're nearer the next step
- **ShyQuest:** The hearthstone suggestion jumped around while your route was worked out. It holds steady now, and an errand you pass is settled once
- **ShyWay:** The arrow sent you round walls and flipped between trails. It holds a trail now, and a boat or tram ride ends when it stops

## 5.2.7 (22 Nov 2026)

### Added
- **ShyQuest:** The card tells you about a long swim ahead. A swim is drawn as water on the map now, so it doesn't look like a boat

### Fixed
- **ShyQuest:** The boat step sent you into the sea. It's on the end of the pier now, and flight points nobody can learn are gone
- **ShyQuest:** You were sent to the Gurubashi Arena chest and other PvP quests. They're left out of your route now

## 5.2.6 (22 Nov 2026)

### Added
- **ShyQuest:** A /way you type is a stop on your route now. The card turns ice blue while it leads, and it's gone once you reach it or clear it
- **ShyQuest:** Right-click any guide step to do it now. Pick it from the card, the map or the guide window, and 'Back to my route' returns you
- **ShyQuest:** A what's new window opens after an update. It lists what changed since you last played

### Changed
- **ShyCore:** The family is called ShyUI now. Addon lists and chat lines use the new name
- **ShyQuest:** A step you took turns the card gold. It says 'Back to guide', and it's still there after a reload

### Fixed
- **ShyQuest:** Library book quests sent you back to where the book lay. They send you to the librarian now
- **ShySkin:** The game's settings dropdowns showed plain, unstyled rows. They wear your theme now

## 5.2.5 (22 Nov 2026)

### Added
- **ShyQuest:** While the way to your next stop is still being worked out, the head shows a spinner on its ring. It flares when the way is found

### Fixed
- **ShyFrames:** 3D heads stayed solid while the HUD faded out. They fade with their frames now
- **ShyQuest:** Creatures that walk about weren't shown when a quest needed them or what they drop. They show on the map now
- **ShyWay:** In Stormwind you could be put on the wrong floor and sent to Lakeshire and back. You get a walk to where you're going now
- **Windows:** Two windows docked side by side could hang from each other and jump around. They stay put now

## 5.2.4 (21 Nov 2026)

### Added
- **ShyFrames:** A hunter's pet shows its mood on its frame. Portraits in rings are the default now

### Changed
- **Menus:** Right-click menus on the quest window, XP box, threat meter and others are shorter. Settings you change rarely live in Settings now
- **ShyDock:** Your pet bar has a slim frame of its own now. The buttons are bigger and sit clear of the bars

## 5.2.3 (21 Nov 2026)

### Changed
- **ShyDock:** Request Stop on a flight sits in the extra ability's slot over your character
- **ShyQuest:** Errands no longer pull your route. Right-click one to take it and it leads until it's done
- **ShySkin:** The Shy button in the game menu opens Shy's home page

### Fixed
- **ShyBags:** Characters in your bag list showed the first two letters of the surname. They show your name's first letter and the surname's now
- **ShyCore:** A switch you can't change now showed in your accent color. It's pale grey now, so it reads as locked
- **ShyCore:** Your settings and layouts could split in two early in a session. They stay together now
- **ShyQuest:** Errand lines in your quest list sat cramped against what follows. They have room now
- **ShyQuest:** You got asked to switch guides in zones you were only passing through. It stays quiet on the way to your next step now
- **ShyQuest:** Gray quests your guide sends you for were skipped. They're accepted now, even with Gray quests too off
- **ShyQuest:** The crate at Three Corners and its twin in the Barrens sent you to a bank, auction house or mailbox. They don't now

### Removed
- **ShyDock:** You can't take a box out of the deck anymore. Boxes in the deck stay in it

## 5.2.2 (21 Nov 2026)

### Added
- **ShyBags:** Hover the gold button to see every character's gold on your realm. It also shows who has gold waiting in the mail
- **ShyBags:** The bag bar has a reagent bag slot. Dropping a bag on a worn one swaps them, even from inside it
- **ShyCore:** Any window docks to any other, on any side. Windows docked to one host line up past each other

### Changed
- **ShyBags:** Your character list and gold show only the characters on your realm. On a PvP realm that means your side too
- **ShyBags:** Your other characters are listed highest level first, then by gold. The one you're playing stays on top
- **ShyBags:** A character's hover on the bag rail opens to the left, clear of your bags
- **ShyBags:** You can size the mail, auction and gold windows. Mail letters show what they hold. Hovering the footer buttons says what they open
- **ShyQuest:** The guide asks you to talk to a flight master once so it learns your flight paths. It no longer says you may need ones you have

### Fixed
- **ShyBags:** The gold list could pick the wrong side on a PvP realm before the game named it. It keeps to your character's own realm now

## 5.2.1 (21 Nov 2026)

### Added
- **ShyCore:** One Settings room in /shy for every addon. Search it as you type. Each addon's command is now /shy and its name
- **ShyFrames:** Round portraits for your frames. Debuff rows start after the portrait and line up with it

### Changed
- **Shy:** The family does less work on busy moments. Coins, spellbook looks, tooltips and scaled windows no longer make every addon refresh
- **ShyAuction:** Scanning the auction house takes much less memory
- **ShyBags:** Item tooltips count what your characters hold faster
- **ShyCore:** Zooming the world map no longer redraws your route at every step. It redraws once you stop
- **ShyMaps:** Hovering an item for the first time no longer stalls. Dungeon drops load in the background after you log in
- **ShyQuest:** Guides check what applies to you faster. Fewer hitches while the route updates
- **ShyQuest:** Leveling guides are re-planned all the way to 60. Routes stay out of land you can't enter

### Fixed
- **ShyCore:** The Matrix look's scan on headers could jump back to the start. It runs smoothly now
- **ShyQuest:** A "Fly to Ironforge" step stayed on your route after you landed there. It clears now, and also after a portal or hearthstone
- **ShyWay:** The map's route from Ironforge's flight master started on the mountain top. It starts in the hall now
- **ShyWay:** Ironforge routes from the flight master started on the mountain top. They start in the hall now. Mines and fast mounts aren't taken for lifts or rides

## 5.2.0 (21 Nov 2026)

### Added
- **ShyAuction:** Other parts of the family can open the auction house on an item you pick, with what is listed of it already asked for
- **ShyMaps:** The dungeon journal shows what its players recorded dropping, with the kills they counted. The newest dungeons show roughly where each boss stands and where you come in, marked as rough
- **ShyMaps:** The land between the zones on the drawn map is painted in now, so the world map no longer has bare gaps between its zones
- **ShyQuest:** When a vendor is out of what a quest needs, the card offers the auction house, coming back later, or skipping the quest. The route stops sending you to that vendor, and the guide sets the quest's steps aside until you choose
- **ShyQuest:** Levelling guides now carry you from 1 to 60, for both sides, not only to 30. Where the quests run out the guide sends you to a camp to fight, and a guide that needs a level waits for it at a camp of creatures, never inside a capital city
- **ShyQuest:** Click a quest on your route card and the map opens with that quest's page beside it, flown to where it is done. Click an objective and the map goes to that objective. What you opened stays lit on the card

### Changed
- **ShyDock:** The menu and bag rows under the map keep the size your layout gives them, instead of being shrunk or stretched to fit the map as it is now
- **ShyGroup:** Your group post and your asks now say which roles you already have, like "(2/5, have healer, DPS)". When others write "have tank, need dps", the role after "have" is no longer read as one they want
- **ShyMaps:** The map window opens in the middle of the screen with your quests beside it, as tall as the space over your bars allows and as wide as the map needs. The minimap is the same width at every login
- **ShyMaps:** The map is its own window whenever the drawn map is on. The game's map no longer opens behind it, and the choice between the two is gone
- **ShyQuest:** When your bags are nearly full, the row now lets you make room as well as sell. A click opens your bags with the cheapest things lit, each to drop, even with no shop near
- **ShyQuest:** Newer level data for places, so the route knows better what level the land around a quest is
- **ShyQuest:** Levelling guides count on a mount from level 40, so the long ways between places are shorter. From there they also fight at a camp sooner than cross the world for a quest that pays little
- **ShyQuest:** You are no longer sent to fight what is three or more levels above you while anything in reach gives the same item, and such a fight waits behind the rest of your route. A quest three levels above you counts as too high for now, and a creature seen dropping an item counts as a source of it
- **ShyQuest:** A trip to the bank now waits until you have done what you can right where you stand. You hand in the quest in front of you before you are sent across town
- **ShyQuest:** When an item drops from a few spawns or a rare, the route weighs the work of getting it, not only the walk. You aren't sent for a one-in-a-hundred drop when a nearby camp gives it far more often
- **ShyQuest:** Newer drop chances from what players recorded in this game, so the quests that ask for items point you at the creatures that really drop them. Where nothing is known for an item, the route goes where the quest was seen to advance
- **ShyQuest:** What the addon says in your party chat now starts with <Shy>, so nobody takes it for words you typed
- **ShyQuest:** Newer quest data, with the latest game update, quest experience and fixed quest chains. The guides are planned again from it
- **ShyWay:** Ways now keep to the roads where what lives off them is five or more levels above you, and go straight where it is not. "Roads in higher zones" is the new setting for it, and what you have is kept
- **ShyWay:** Once you ride a mount, ways and routes count its speed. A long walk is ridden and a flight is only taken where it beats the ride
- **ShyXP:** The experience bar under your bars wears your theme's frame, slimmer than a window's, and the bars sit inside it

### Fixed
- **ShyCore:** The page behind a window's text covered the window's frame at the sides and the bottom. It now stops at the frame, and follows when you change the look or its weight
- **ShyCore:** The grey used for captions and counts was too dim to read on the panel. It is brighter now
- **ShyFarm:** The farming card's captions, figures, stats line and clock were hidden under the card and hard to see. They show clearly now
- **ShyKeys:** The How to play pullout's level line, tip and captions were hard to read. They are clear now
- **ShyMaps:** Showing a place on another map left that map as you last had it, and the view often framed nothing. It now opens the whole map and frames the place at once
- **ShyQuest:** The line on the minimap stopped short when your way doubled back close to you. It now carries on while the end of the way would be in sight
- **ShyQuest:** A vendor whose list had dropped what a quest needs was treated as never selling it. They now count as having none for a little while, and the quests that wait on that item wait with it
- **ShyQuest:** During a dungeon run, a place you sent yourself to, a quest you picked or the one you pointed the way to was left off the card until the run ended. They lead the run's steps now, and the arrow points there
- **ShyQuest:** After you learned a flight path, your guide still told you to get it until you reloaded. It goes away by itself now
- **ShyQuest:** Dungeon quests far away, like the Wailing Caverns for an Alliance warrior, came into your guide because another class's errand stood near them. Only what you are ever given counts now
- **ShyQuest:** The words in the Quests your guide skips window were hard to read. They are clear now
- **ShyQuest:** A ride whose walks were still being worked out could be picked over a walk you could already count on. The route now waits for them and is built again once they are known
- **ShyQuest:** The hearthstone was offered as a saving when the way from home was too long to work out. It is only offered now where the way from home is known
- **ShyWay:** The guide thought you knew every flight path, the other side's too. It now learns only the ones you find at a flight master, so yours are learned again the next time you talk to one
- **ShyWay:** Swimming round Orgrimmar's west side could take you through its walls, onto the ground under the city. Walls standing in the water now stop you, and the ways and levels are worked out again

## 5.1.7 (18 Nov 2026)

### Added
- **ShyCore:** A card can hold buttons and items you point at, and one a click keeps goes at the next press anywhere else. Your map opens from anywhere that sends you to it
- **ShyCore:** A window is two surfaces with a setting of its own each: the housing the theme works on, and the sheet its content is read off

### Changed
- **ShyCore:** Every window is made with a sheet of its own, so every one of them answers the same two settings
- **ShyKeys:** Setup's keys page starts on No, so Next and Finish never touch your keys. The keys list names what each key did, gives every key we take one of your own to pick, and keeps strafing on A and D when your arrows strafe
- **ShyKeys:** The Keys page starts with how your keys work and how you move, then the keys that fall out of those two, instead of the list first
- **ShyKeys:** A key's row is one line of cells read straight across, every other one banded, instead of two lines of words with a plate between them
- **ShyKeys:** Nothing of yours is bound until you press Save, on a bar that stays at the window's foot; /shy keys is one page to change a key on, with your keys whole at the top of it
- **ShyKeys:** Your keys keep their own settings now instead of the core's. Your layout, the keys you keep and the way you move all come across the first time it loads, on every profile
- **ShyKeys:** Your keys are an addon of their own now, so you can switch them off and keep the rest of Shy. Your layout, hotkeys and macros are untouched, and the Keys room goes from /shy when the addon is off
- **ShyMaps:** The map's window opens from the game's map key, has room for your quests beside it, and follows you the way you pick: not at all, in the middle, or smart. Notes, sharing and the overlay moved into the map's menu
- **ShyQuest:** Your quests list beside the map's window, and the card, route and offers read better. A stop you put on your route yourself is washed in your color

### Fixed
- **ShyCore:** A bar at the window's foot ran out past the room it belongs to, over the scroll bar
- **ShyCore:** The foot of the hub showed the rail's darker ground and a line through it, cutting it in two. It is one clean strip now
- **ShyCore:** A window of ours hung from a game window, like the mailbox's, kept the screen from fading after you closed the game's. It fades again
- **ShyCore:** Picking a new key for one of your hotkeys could change a different key and move an ability you never touched. The key you clicked is the one that changes now, and the list stays put while you pick
- **ShyCore:** A bar at the window's foot stopped short of the window, and a room left up to fifty pixels unused at its right edge
- **ShyDock:** Your console was told it no longer fit right after you set it up, or after a tiny measuring difference between logins. It only says so when something really changed
- **ShyFarm:** Farms were not being ended properly between closing and switching characters when a new item was looted that you were farming before
- **ShyKeys:** The Save bar stood over the list instead of above it, and a key's row left you guessing which of the two things on it a picker moved
- **ShyKeys:** Hiding a page you never touched put your whole book of keys back to how it looked when that page was built, losing every override you had saved
- **ShyKeys:** The room said Your keys three times over, and the column of keys was named to the wrong edge
- **ShyKeys:** The keys you reach for most were told apart by a colour on the words and nothing else, and the columns were half named
- **ShyKeys:** The arrow by each key was a box the font can't draw, the plates landed wherever their words ended, and the choice named us instead of saying what it does
- **ShyKeys:** A key was said in the capitals the game keeps it under, so a row read Still on LEFT
- **ShyKeys:** A key you had bound to something else was stuck: asking for your new key back did nothing, and picking a key moved the ability instead of what the key did. New key takes it back now, and each key picker says what it moves
- **ShyKeys:** A macro of your own whose lines matched one of ours was deleted when you put your keys back. Anything you wrote before your keys were first laid out is left alone now
- **ShyWay:** Pressing a shared route's offer did nothing in a fight or with your map window open. It opens your map now

## 5.1.6 (17 Nov 2026)

### Changed
- **ShyMaps:** Dungeon bosses and their loot are brought up to the game's latest patch
- **ShyQuest:** Quests, creatures and guides are brought up to the game's latest patch. Some guides are renamed and re-planned, and a Horde character is offered the Hall of Thanes
- **ShyTip:** Spell schools and talents are brought up to the game's latest patch

### Fixed
- **ShyChat:** Speech bubbles could be too narrow, so the last word of a line dropped to the next one. They fit their words at the size they are drawn now
- **ShyQuest:** A quest item that only another quest hands out, like the keg for Dry Times, sent you nowhere. The guide now sends you to whoever gives it for that quest

## 5.1.5 (17 Nov 2026)

### Changed
- **ShyFarm:** Looking up which creatures drop an item is much quicker. Items that creatures almost never drop are no longer treated as something to farm

### Fixed
- **ShyAuction:** Where to farm it on the Buy card showed for items no creature really drops, and the farm list didn't lead with the item you asked about. It shows only where it helps now, and lists that item first
- **ShyBags:** Searching another character's bags, or the bank when you're away from it, could throw an error. It searches them fine now
- **ShySkin:** Opening the professions window in a fight could break the Create button. The window leaves it alone then
- **ShySkin:** In a fight the unit frames could throw an error while being dressed. They're left as the game had them and dress fine now

## 5.1.4 (16 Nov 2026)

### Fixed
- **ShyAuction:** Close the auction house and open it again, and the item you had picked showed no prices. It asks for them again each time you open it
- **ShyAuction:** Herbs in your herb bag didn't show on the sell list. They're listed now, and right-clicking one picks it

## 5.1.3 (16 Nov 2026)

### Added
- **ShyCore:** A and D can keep turning you instead of strafing. Pick it on their row in your keys, and give strafing or turning a key of your own

### Changed
- **ShyAuction:** Selling a pile now goes up stack by stack, with a strip showing how far along you are. Space posts the next one, and right-clicking an item in your bags picks it on the Sell tab
- **ShyCore:** The game-style red buttons turn their own art around when held, so they look pushed in, and no longer get a second light along the top
- **ShyCore:** The game-style red buttons keep the same thin rim on a tall card as on a small button
- **ShyCore:** The Maximize and Minimize buttons on windows no longer pop up a tooltip
- **ShyDock:** The Screen page in setup is laid out new. A band says what happens to your screen, the layouts are cards, and the sizes, bars and menu sit in two columns under them. The card in use is badged
- **ShyDock:** If you changed the console's layout yourself, setup now leaves it alone and marks it custom. Pick a layout to start fresh
- **ShyThreat:** One threat setting for the meter, nameplates and warrior light, with one aggro sound. The meter counts mobs that got loose from you

### Fixed
- **ShyBags:** Stack counts in your bank slots didn't show when the bank first opened. They show from the start now
- **ShyCore:** Clicking the choice that was already picked made its button flash as if you were pointing at it. It stays still now
- **ShyCore:** The chosen card on the keys page flickered when you pointed at another one. It stays steady now
- **ShyDock:** In a fight your off-hand swing bar went missing while dual wielding. It stays now
- **ShyQuest:** Some quests were offered from level 1 when they are really for high levels, and two Praise quests sent low levels to an empty spot. Both are right now

## 5.1.2 (16 Nov 2026)

### Fixed
- **ShyBags:** Opening your bags at a banker threw an error. They open cleanly now

## 5.1.1 (16 Nov 2026)

### Added
- **ShyChat:** Whisper conversations can dock in the chat as tabs beside its own, and each person opens where you last put them. Dragging a tab lights every place it can go, the chat's tabs scroll with the wheel instead of being cut short, and commands like /rl work in a conversation
- **ShyFarm:** Farm a creature for everything it drops, or just record everything you loot. The finder has a farming side with the best farms for you and a search for any item or creature you could farm, and the auction house can open it to pick an item

### Changed
- **ShyBags:** A special bag's slots, like an herb bag's or a quiver's, stand after your other bags' whatever the sort, framed in that bag's color
- **ShyChat:** Chat bubbles wear your look, their tail drawn in the look's own edge, and read clearly in every look. They follow your interface's size, a yell or raid warning wears its own red or orange, and a language you don't speak shows before the words
- **ShyCore:** Setup turns on nameplates for friendly NPCs, so the one your next quest step sends you to shows its mark
- **ShyCore:** Picking a key that already does something, or is picked for something else, asks if you're sure and says where the old use goes, instead of refusing it
- **ShyCore:** Clicking a hover no longer pins it on the screen. It closes when you move away, as every hover does
- **ShyCore:** Colored words on hovers, like an item's quality, stay readable in every look. A color too dark or pale for the background is brightened just enough, keeping its hue
- **ShyCore:** All of Shy's words, down to names, numbers and list lines, wear your look's text effect, so they read on every look's background
- **ShyDock:** The minimal layout shows your main bar alone. Your other bars and side bars fade in while you point at the bars or carry a spell to them, and their keys work all the while
- **ShyDock:** The layout cards in setup are simple flat drawings of your whole screen's foot, all at one scale, so you can tell the layouts apart at a glance

### Fixed
- **ShyCore:** A hover could stand over a menu you had just opened and hide half of it. The menu stands over hovers now, and the hover of what you opened it on closes
- **ShyCore:** In the tooled leather look the carved band round the edge ran under what windows hold, and under chat lines and meter bars on screen. Windows keep their contents clear of it now, a little bigger to make room, and the band stays off pieces with no room for it
- **ShyCore:** In a dungeon run, buttons on the quest card showed a block of the dungeon's color over their pictures. Their highlight stays hidden until you point at them now
- **ShyTweaks:** A spell out of range on a faded bar tinted the world behind it red. The red shows only on bars you can see now

## 5.1.0 (16 Nov 2026)

### Added
- **ShyCore:** In layout mode you can switch a piece off from its panel. Off, it shows grey with a few words on what it does: the quest window, death recap, the hits on you and the farming window
- **ShyDock:** Moving your XP bars under the action bars, or away from there, tells you the console no longer fits and that /shy setup refits it
- **ShyXP:** The reputation you track gets a bar of its own under your XP, and takes the XP bar's place at max level. You pick where the bars go: the quest window, under your action bars or the stats window

### Changed
- **ShyAuction:** The market price goes by what most of the cheap end asks over the last two weeks, recent days counting most, so one bait listing or one odd day doesn't make it. Item cards chart the price by day and say how many days of scans it's from
- **ShyCore:** Setting up your keys asks first, then walks you through it a page at a time, in setup and in the /shy window. Whatever a key did before moves to Ctrl and that key, so nothing of yours is lost, and you can pick your own key for anything in the list
- **ShyCore:** Voice captions sit at the top of the screen now, under what runs along the top, clear of your character. Layout mode only offers them when they can show, and you can switch them off there
- **ShyCore:** Every addon has a new mark of its own, sharp at any size, and the /shy window and the minimap's menu list the addons by what they're for: leveling, combat, items and gold, chat and groups, interface
- **ShyCore:** Setting up a character now happens in the /shy window, walking its pages with the same rail, and Not now takes you back to the rest of /shy
- **ShyDock:** The swing timer takes the cast bar's spot under your health and power while you swing, with your weapon's picture, and a cast takes the spot back. In layout mode the cast bar can be dragged out and back in, and taken apart, the cooldown manager waits at the side for you to drop pieces back on it
- **ShyDock:** The pictures of the console in setup show a few cooldowns even before you have any, so you can tell how big they'll be, and they no longer hitch as you point at the choices
- **ShyDock:** The farming window and how to play sit right in the top left corner. In a raid your raid's frames have the corner: how to play goes under them and the farming window steps aside
- **ShyQuest:** At max level the quest window lists just the quests you have, without the guide, quests to pick up or errands. Leveling help in its menu brings them back for that character
- **ShyTip:** Pings and raid markers on Shift start off. Turn them on in ShyTip's options or from their piece in layout mode

### Fixed
- **ShyAuction:** A whole scan froze the game for a moment as it went into the price book. It goes in a little at a time now, and closing the auction house still keeps all of it
- **ShyAuction:** Items listed several to a listing, like five recipes in one row, showed and were noted at a fraction of their price. Each one's price is the listing's buyout now, as the auction house means it
- **ShyChat:** A menu opened from the chat's button row closed as soon as you moved onto it, when the row hides away. The row stays while its menu is open now
- **ShyCore:** In layout mode, dragging another piece while a piece's panel was open swapped the panel over to it. A drag closes that panel now, and a click still shows the piece you picked
- **ShyCore:** Resizing the /shy window by its corner stuttered, as every page was laid out again while you dragged. It follows the mouse smoothly now and keeps each page it built for a width
- **ShyCore:** A key for a spell you can only cast on a friend, like Divine Grace, showed a question mark with no friend about. It shows the spell now
- **ShyQuest:** Creatures the game had shown don't drop what your quest needs still showed on the map, in Find and in a dungeon run's list. They're left out there too now
- **ShyQuest:** A dungeon run at max level turned the leveling guide on for all your characters and left it on. It goes off again when the run ends, and the guide's switch in the options follows your leveling help at max level
- **ShyQuest:** At max level without leveling help, the quest window's menu had no Errands, so you couldn't turn off fetching quest items from your bank and mailbox. Errands is back with what still runs
- **ShyQuest:** The guide could send you to fight creatures that don't drop what your quest needs. Once the game shows you one doesn't, it's left out of the step, the map and the route
- **ShySkin:** Some menus with a dividing line in them stretched all the way to the corner of the screen. They keep their size now
- **ShyXP:** After the update, your XP bars went to the quest window even if you had turned the stats window off or kept the game's bar, and stats you had switched off came back on. Your old settings carry over now
- **ShyXP:** At max level, a reputation you stopped tracking got picked for you again with the next gain, and turning reputation at max level off left its pick tracked. Neither happens now

## 5.0.6 (15 Nov 2026)

### Fixed
- **ShyQuest:** The guide could stop at a flight master and wait for you to fly somewhere you hadn't found the flight point for yet. It moves on now and tells you that you can't fly there from here yet
- **ShyQuest:** Quests both factions share, like Research Access, could send you to the other side's city to pick them up or hand them in. You go to your own side's person now

## 5.0.5 (15 Nov 2026)

### Fixed
- **ShyQuest:** A hunter who had already learned to tame was still sent to another race's pet trainer for their taming quests, and after Beast Training for Training the Beast. Those are skipped now, and the quest says you know it already
- **ShySkin:** After you had arranged your screen, the messages in the middle of it, like quest progress, could stay up for good. They fade after their time again now
- **ShySkin:** Some drop-down menus kept growing wider each time they opened, until they filled the screen. They stay the size of their choices now

## 5.0.4 (15 Nov 2026)

### Added
- **ShyCore:** Before your keys are set up, you see each of your own keys that would change, and can tick any to keep as it is. A key you rebind yourself afterwards stays yours

### Changed
- **ShyQuest:** The campfire only asks you to sit by it once your Camp Benefits have run out, not while a few minutes are still left

### Fixed
- **ShyCore:** Setup didn't come back on a new character once it had been closed by the game or a reload, and a disconnect right after setup could leave it looking done when it wasn't. It's offered at every login until you finish it now
- **ShyCore:** The setup window could shrink until its text was too small to read, or keep a size from another screen. It stays readable and fits the screen you're on now
- **ShyCore:** Opening setup could shrink your whole screen when you had set your own UI size. Your size stays as it is now
- **ShyQuest:** The arrow let go of a quest you pointed it at and went back to the first step once that quest's spot moved. It stays on that quest now
- **ShyQuest:** The game stuttered while a dungeon run was on. It runs smoothly now
- **ShyWay:** Flight points your character starts out knowing, like Stormwind's for the Skyborne, still sent you to go find them. They count as known now

## 5.0.2 (15 Nov 2026)

### Changed
- **ShyCore:** Setup leaves your keys as they are unless you pick a layout. It no longer picks Shy's hotkeys for you

## 5.0.1 (15 Nov 2026)

### Changed
- **ShyWay:** The ground packs in your addon list say they need Shy, and that each loads only while you're in its world

### Fixed
- **ShyCore:** The Sources page spelled license the British way. It says license now
- **ShyFarm:** A farm started and ended in the same moment could stay on your route and your screen. It goes away now
- **ShyFarm:** A favorite you ended farming started up again on loot once you'd farmed and ended something else. It stays ended until you farm it again
- **ShyFarm:** The farming window you closed kept popping back up when farming started by itself or asked to go on. It stays closed now until you bring it back

## 5.0.0 (15 Nov 2026)

### Added
- **ShyCore:** /shy, Tools, Sources lists everyone whose work these addons build on, each with a link
