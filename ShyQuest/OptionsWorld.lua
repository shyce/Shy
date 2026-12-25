-- ShyQuest's settings for tooltips, nameplates, sound and your party. Options.lua has the shared `apply`.

local ADDON, ns = ...
local T = ns.T

local function Marked() return T.db.plates.on end
local function Percent(v) return math.floor(v * 100 + 0.5) .. "%" end

-- For settings with nothing on screen to redraw.
local function AtUse() end

-- Whether another quest addon already does this, so ours is paused (Yield.lua).
local function Theirs(what, ...) return ns.Yield ~= nil and ns.Yield.To(what, ...) end
local function TheirLines()
	for _, kind in ipairs({ "objectives", "accepted", "handedIn", "abandoned" }) do
		if Theirs("announce", kind) then return true end
	end
	return false
end

T:Settings({
	{ section = "In the world" },
	{ note = "Another quest addon writes quest lines on tooltips, so yours are off for now.", alert = true,
		shown = function() return Theirs("tooltips") end },
	{ key = "hover.units", label = "Quests on tooltips", words = "creature object chest hover drop rate",
		set = function(v) T.db.hover.units, T.db.hover.objects = v, v end,
		desc = "A creature's or object's tooltip lists your quests that need it, with your progress and the drop rate." },
	{ key = "hover.items", label = "On items too", sub = true,
		desc = "An item's tooltip names the quest that needs it and how many you have." },
	{ key = "plates.on", label = "Mark quest nameplates",
		apply = function()
			ns.FriendPlates()
			ns.ApplyPlates()
		end,
		desc = "Marks what you need to kill or loot, and the NPC for your next step. Friendly NPCs get nameplates too." },
	{ key = "plates.where", label = "Mark position", sub = true, enabled = Marked,
		items = { { value = "left", text = "Left" }, { value = "right", text = "Right" }, { value = "above", text = "Above" } },
		desc = "Where the mark sits on a nameplate." },
	{ key = "plates.size", label = "Mark size", sub = true, min = 0.7, max = 1.6, step = 0.1, settle = true, enabled = Marked,
		format = Percent, desc = "How big the mark is." },
	{ key = "sound", label = "Progress sound", apply = AtUse,
		items = {
			{ value = "off", text = "None" },
			{ value = "ready", text = "Quest ready to turn in" },
			{ value = "all", text = "Quest ready and each objective" },
		},
		desc = "A chime when a quest is ready to turn in, and a ping for each objective if you want one." },

	{ section = "Your party" },
	{ key = "party.share", label = "Share quest progress",
		desc = "Your party's progress shows under each objective in tooltips, and yours shows in theirs." },

	{ section = "Tell your party" },
	{ note = "Another quest addon sends some of these lines, so yours for those are off.", alert = true, shown = TheirLines },
	{ key = "party.tell.objectives", label = "Finished objectives", words = "announce party chat", apply = AtUse,
		desc = "Party chat gets a line like \"Gnoll Paw: 8/8 for [Patrolling Westfall]\"." },
	{ key = "party.tell.starts", label = "Quest starters", words = "announce party chat item", apply = AtUse,
		desc = "Names an item you loot that starts a quest. When you're solo, only you see it." },
	{ key = "party.tell.accepted", label = "Accepted quests", words = "announce party chat", apply = AtUse,
		desc = "Tells party chat which quest you accepted." },
	{ key = "party.tell.handedIn", label = "Turned-in quests", words = "announce party chat", apply = AtUse,
		desc = "Tells party chat which quest you turned in." },
	{ key = "party.tell.abandoned", label = "Abandoned quests", words = "announce party chat", apply = AtUse,
		desc = "Tells party chat which quest you abandoned." },
})
