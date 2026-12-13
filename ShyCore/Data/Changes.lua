-- Generated file. Do not edit by hand.
-- What each release changed, newest first: its version, its date and its groups (Added, Changed, Fixed),
-- each line the addon it is about and what you'll notice. Read by What's new.
Shy.CHANGES = {
	{ version = "5.7.11", date = "2026-12-12", groups = {
		{ title = "Added", { "ShyMaps", "Rare pins show when a creature was last spotted and let you mute or unmute its alerts" }, { "ShyQuest", "Scattered quest mobs watch for themselves while you level instead of dragging you across the zone, and mark their quests" }, { "ShyScanner", "Alerts you when rare creatures or elusive quest spawns appear nearby, with a 3D target button and nameplate marks" } },
		{ title = "Changed", { "ShyCore", "Moving your quest, vendor, trainer or flight window lines up the rest by their top-left corner" }, { "ShyMaps", "Rare creature markers wear a chiseled silver dragon crest" }, { "ShyPlates", "Nameplate buff and debuff icons are square with the same frame, swipe and number sizing as unit frames" } },
		{ title = "Fixed", { "Range Indicator", "New font did not support old range indicator icon" }, { "ShyBuffs", "Buff and portrait cooldown child frames could cause taint in combat, and frame timer numbers default to 11 now" }, { "ShyBuffs", "New buffs slid across their timers and replayed their flash after combat. They fade in place now" }, { "ShyChat", "Recalling a slash command or clicking out of chat left Up mid-list. Pressing Up starts at your latest line now" }, { "ShyQuest", "The quest log could stop scrolling to the bottom after quests changed. It updates its scroll range now" } },
	} },
	{ version = "5.7.10", date = "2026-12-12", groups = {
		{ title = "Added", { "ShyCore", "Quest and gossip windows show campaign, dungeon and reputation tags, learned spells and recipes, and side-docked reward tooltips" }, { "ShyXP", "Pick where your XP bar sits right from Home" } },
		{ title = "Changed", { "ShyBuffs", "Buff and debuff icons on unit frames are larger with a darker timer backdrop and a Number size slider" }, { "ShyCore", "The spoken word in quest and gossip text wears an underline and tint so you can follow along on any paper" }, { "ShyCore", "Cooldown sweeps on icons are darker so you can tell what's on cooldown at a glance" }, { "ShyCore", "Counts, key labels and timers on your icons use a sharper condensed number font so small digits stay readable" }, { "ShyCore", "Changed settings keep their reset button in sight at the end of the row" }, { "ShyMaps", "Terrain maps stay sharp as you zoom without shimmering" }, { "ShyPlates", "Nameplate icons are larger with a darker timer sweep and a Number size slider" }, { "ShySkin", "Your friends and social window keeps the game's own layout and data, styled in your theme" } },
		{ title = "Fixed", { "Quest Window", "Small adjustments" }, { "ShyCore", "Settings marked your Home preset choices as changed. Resetting them goes back to your preset now" } },
	} },
	{ version = "5.7.9", date = "2026-12-12", groups = {
		{ title = "Added", { "ShySkin", "Trainer and vendor windows get a Back button when you came from a dialog. Skip-gossip leaves you there" } },
		{ title = "Changed", { "ShyCore", "Quest and gossip text are easier to read on every paper. The voice lights each word as it's said, in an ink that suits the page" }, { "ShyGear", "Fury warriors who can dual wield are no longer shown two-handers. They get one-handers for each hand" } },
		{ title = "Fixed", { "ShyAuction", "Upgrades and Buy showed stats from a different listing of the same item. They show the one you pick now" } },
	} },
	{ version = "5.7.8", date = "2026-12-11", groups = {
		{ title = "Added", { "ShyAuction", "Check your active listings for undercuts right from Auctions. One button pulls down the next undercut one" }, { "ShyAuction", "An Upgrades tab finds auction gear weighed for your talent build" }, { "ShyAuction", "Filters on Buy and three new settings" }, { "ShyAuction", "Three new auction settings. Pick your undercut, how long you post and what counts as a deal" }, { "ShyAuction", "Buy has filters under the search. Pick usable gear, a lowest quality or a level range" }, { "ShyBags", "Clicking a listing in your bags' auctions panel opens it on Buy at the auction house" }, { "ShySkin", "The talent window has a Guide menu at the bottom so you can switch builds right there" } },
		{ title = "Changed", { "ShyAuction", "Sell looks up the next item's prices while you read this one. Its card is ready when you get there" }, { "ShyAuction", "Space skips an item a vendor pays more for. The Skip button says Space when it will" }, { "ShyCore", "Search boxes show a clear button once you start typing. Press Escape once to empty the box before leaving it" }, { "ShyGear", "Gear scores count equip lines like Fire damage or attack power. Trying talents in the talent window updates them right away" } },
		{ title = "Fixed", { "Nameplates", "Hover text for details on nameplates was not showing" }, { "ShyAuction", "Building the Sell tab could hitch for a frame. It makes the length buttons one at a time now" }, { "Unit Frames", "Fix percentage and hover text" } },
	} },
	{ version = "5.7.7", date = "2026-12-10", groups = {
		{ title = "Fixed", { "Guides", "Guide window was showing poor UX for past quests. Implements spatial hysteresis on entering vs staying in a camp's ground" }, { "Hearthstone weight", "Outdated estimated were being weighted" } },
	} },
	{ version = "5.7.6", date = "2026-12-10", groups = {
		{ title = "Fixed", { "Docking", "Docking was causing too many automatic layout shifts and breaking things" }, { "Guides", "Game updates and docking" }, { "Minimap", "Minimap docking iteration" } },
	} },
	{ version = "5.7.5", date = "2026-12-09", groups = {
		{ title = "Fixed", { "Flight Masters", "Flights were fading HUD and collapsing minimap. Flight locations were not showing up in search" } },
	} },
	{ version = "5.7.4", date = "2026-12-09", groups = {
		{ title = "Fixed", { "ShyDock", "Loot rolls and the loot window covered your action bars. Every layout gives them a spot beside your character now" }, { "ShyGroup", "The class filter in the group finder skipped Druids. They get a button too. Searches for other classes leave them out" }, { "ShyQuest", "Crossing another quest's ground on the way to your step stopped the arrow dead. It keeps pointing where you're headed" }, { "ShySkin", "Some looks made the loot window and roll cards too see-through to read. They stay solid enough at any Background setting" }, { "ShySkin", "Hovering an empty button on your bottom bars in a fight flooded you with blocked-action warnings. The bars stay quiet now" } },
	} },
	{ version = "5.7.3", date = "2026-12-08", groups = {
		{ title = "Fixed", { "ShyCore", "Carrying a piece to a new spot could throw an error over its name label. The label has a font from the start now" }, { "ShyCore", "Pieces that fade in could throw an error when the game hid their opacity from us. They just appear now" } },
	} },
	{ version = "5.7.2", date = "2026-12-08", groups = {
		{ title = "Changed", { "ShyCore", "The hearthstone and meeting stone pins look like the game's own now. A pale pebble and a standing stone, each with a glowing rune" }, { "ShyCore", "Pieces glide to their new spot when another one comes, goes or changes size. Nothing jumps" } },
		{ title = "Fixed", { "ShyWay", "A goal up on a ledge left you with no line for ages. The line to the foot of the climb shows in a few seconds now" } },
	} },
	{ version = "5.7.0", date = "2026-12-07", groups = {
		{ title = "Added", { "ShyChat", "Drag a chat window onto another to join them as tabs. Pull a tab away to set it free again" }, { "ShyPanel", "Drag a plugin from one bar to the other, or off the bars to remove it. A narrow bar shows +3 and a click lists what didn't fit" } },
		{ title = "Changed", { "ShyDock", "The deck keeps one header, and the other boxes switch from its menu. Pieces now dock to the action bars' housing as one panel" }, { "ShyGroup", "The Group Finder board has more filters and lays rows out so nothing gets cut. Runs show what role they still need as marks" }, { "ShyMaps", "The map is sharper up close, and dungeon rooms and ground tiles are redrawn. Pins, quest words and speed tests came along" }, { "ShyQuest", "The quest card's title never gets cut. When the card is narrow, its small buttons step aside into the header menu" }, { "ShySkin", "The profession window handles enchants properly. Pick the item to enchant from your bags and recipe names are shorter" } },
		{ title = "Fixed", { "ShyBuffs", "Buffs someone else can give you showed no gold edge or list tab on the pill. They do now" }, { "ShyChat", "A chat window lying over another let the lower one's words show through. Its background is solid now, and a tab you drag carries its name" } },
	} },
	{ version = "5.6.1", date = "2026-12-06", groups = {
		{ title = "Added", { "ShyChat", "Whisper windows get a minimize button beside maximize. In the game's look it wears the game's own hide button" }, { "ShyCore", "Pieces on your screen's edge can drop their corner and side art. Joined pieces now line up by the border you see" } },
		{ title = "Changed", { "ShyBuffs", "A debuff you can remove lights its cell with a glow and a wash. The line round it is gone, since that's your target's" }, { "ShyCore", "Corner accents on your screen's edge are off until you ask. Settings has a Corners on the edge row" }, { "ShyCore", "Yule string lights hang in swags with a bulb low in each. Grove's mini vines match the piece they dock to" }, { "ShyDock", "Your info bars find their own spot. They sit where your console layout keeps room, and gold, bags and repairs share the left one" } },
		{ title = "Fixed", { "ShyCore", "Menu buttons stayed lit after your mouse left them or the menu closed. They go back to rest now" }, { "ShyKeys", "Layouts left copies of your own spells and macros piling up on your bars. Each one stays on its first button now" } },
	} },
}
