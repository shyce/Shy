-- A priest's keys, laid out by Shy.Keys. One job a key. Each key is a macro that picks the spell by what you've
-- learned, so a spell lands on its key as you train it.
--
--   ns.Keys.Run()         lays them out and says what was done (/shy priest keys)
--   ns.Keys.Run("force")  every key, even ones you kept or moved (/shy priest keys force)
--   ns.Keys.List()        every key and what it does, as text

local ADDON, ns = ...
local T = ns.T

-- Without ShyKeys this class's keys, macros and buttons are left alone. Build runs once ShyKeys is here, as this
-- addon loads or when Key layout is turned on later (T:With).
local function Build()

local K = {}

local SHADOWFORM = { 15473 }
ns.Keys = K

local SHOW = "#showtooltip"
local FRIEND, Grows = Shy.Keys.FRIEND, Shy.Keys.Grows

-- Discipline and Holy put their three heals on the others' attack keys, and the attacks where the heals were.
-- Shadow has Vampiric Embrace where the others have Renew.
local function Healer(job) return { disc = job, holy = job } end
local function Shadow(job) return { shadow = job, shadowpvp = job } end
local PAIN = { name = "Pain", what = "Shadow Word: Pain", SHOW, "/cast {589}" }
local BLAST = { name = "Mind Blast", what = "Mind Blast", SHOW, "/cast {8092}" }
local SMITE = { name = "Bolt", role = "bolt", what = "Smite", SHOW, "/cast {585}" }
local PENANCE_BOLT = { name = "Bolt", role = "bolt", what = "Penance, on the friend under your mouse, or your target. Smite until 30",
	SHOW, "/cast [known:{402174},@mouseover,help,nodead][known:{402174}] {402174}; {585}" }
local HEAL = { name = "Heal", role = "heal", what = "Greater Heal, with Inner Focus when it's ready. Heal until 40",
	"#showtooltip [known:{2060}] {2060}; {2054}", "/cast {14751}", Grows(2060, 2054) }
local RENEW = { name = "Renew", role = "renew", what = "Renew", SHOW, "/cast " .. FRIEND .. " {139}" }
local QUICK = { name = "Quick Heal", what = "Flash Heal. Lesser Heal until 20", SHOW, Grows(2061, 2050) }
local CONTROL = { name = "Control", what = "Mind Control", SHOW, "/cast {605}" }
local SILENCE = { name = "Silence", key = "G", asdf = "V", what = "Silence", SHOW, "/cast {15487}" }
-- Z with ASDF. X is under the ring finger that holds S, and you keep Embrace up on the run.
local EMBRACE = { name = "Embrace", asdf = "Z", what = "Vampiric Embrace", SHOW, "/cast {15286}" }
local PENANCE = { name = "Penance", key = "G", asdf = "V", what = "Penance, on the friend under your mouse, or your target",
	SHOW, "/cast [@mouseover,help,nodead][] {402174}" }
local NOVA = { name = "Holy Nova", what = "Holy Nova", SHOW, "/cast {15237}" }
local INFUSION = { name = "Infusion", what = "Power Infusion, on the friend under your mouse, or your target, or you",
	SHOW, "/cast " .. FRIEND .. " {10060}" }
-- The wand build does its damage with the wand, so the wand takes the easiest key. Mind Blast gets R.
local WAND = { name = "Wand", role = "wand", what = "Shoot your wand", SHOW, "/cast !{5019}" }
-- Shadow puts Devouring Plague on T, the area key, because Devouring Contagion spreads it.
-- You can't heal in Shadowform, so Shadow's heals drop it first.
local PLAGUE = { name = "Plague", what = "Devouring Plague", SHOW, "/cast {2944}" }
local FORMHEAL = { name = "Heal", role = "heal", what = "Greater Heal. Heal until 40. Drops Shadowform first",
	"#showtooltip [known:{2060}] {2060}; {2054}", "/cancelform", Grows(2060, 2054) }
-- Shadow spends Inner Focus on Mind Blast, so it gets a key. The other builds spend it on the big heal.
local FOCUS = { name = "Inner Focus", what = "Inner Focus", SHOW, "/cast {14751}" }
local FORMRENEW = { name = "Renew", role = "renew", key = "B", asdf = "B", early = "X", asdfEarly = "Z",
	what = "Renew. Drops Shadowform first", SHOW, "/cancelform", "/cast " .. FRIEND .. " {139}" }
-- X with ASDF, which Embrace leaves free. You stand still to cast it.
local FORMQUICK = { name = "Quick Heal", asdf = "X", what = "Flash Heal. Lesser Heal until 20. Drops Shadowform first",
	SHOW, "/cancelform", Grows(2061, 2050) }

-- A job that casts several spells as you level has a name true of them all (Heal, Disease). Jobs every class has
-- share a name (Stop, Bolt, Wand, Raise). key is for WASD, asdf for ASDF.
-- A spell cast on the friend under your mouse never goes on a mouse button. Pressing one nudges the pointer off
-- the frame you aimed at.
local JOBS = {
	-- The nuke is listed first, so it holds R from level 1.
	{ name = "Bolt", role = "bolt", key = "R", asdf = "R", what = "Smite. Mind Flay if you have it",
		SHOW, "/cast [known:{15407}] {15407}; {585}", by = { disc = HEAL, holy = HEAL, wand = BLAST } },
	{ name = "Pain", key = "Q", asdf = "Q", what = "Shadow Word: Pain",
		SHOW, "/cast {589}", by = Healer(RENEW) },
	{ name = "Mind Blast", key = "E", asdf = "E", what = "Mind Blast",
		SHOW, "/cast {8092}", by = { disc = QUICK, holy = QUICK, wand = WAND } },
	-- W with ASDF since you shoot standing. It sits on F until you learn Psychic Scream.
	{ name = "Wand", role = "wand", key = "Z", asdf = "W", early = "F", asdfEarly = "G", what = "Shoot your wand",
		SHOW, "/cast !{5019}", by = { wand = SMITE } },
	-- A healer's Smite sits on R until you learn the big heal at 16, then moves to T.
	{ name = "Heal", role = "heal", key = "T", asdf = "T", early = "R", asdfEarly = "R", what = "Greater Heal, with Inner Focus when it's ready. Heal until 40",
		"#showtooltip [known:{2060}] {2060}; {2054}", "/cast {14751}", Grows(2060, 2054),
		by = { disc = PENANCE_BOLT, holy = SMITE, shadow = PLAGUE, shadowpvp = PLAGUE } },
	-- The thumb is every class's block key. This shield skips the friend under the mouse.
	-- A healer's shield doesn't, so it sits beside the stop and Fade takes the thumb.
	{ name = "Shield", role = "shield", key = "BUTTON4", asdf = "BUTTON4", what = "Power Word: Shield, on your friendly target, or you",
		SHOW, "/cast [help,nodead][@player] {17}",
		by = Healer({ name = "Shield", role = "shield", key = "G", asdf = "V", what = "Power Word: Shield",
			SHOW, "/cast " .. FRIEND .. " {17}" }) },
	-- With ASDF, V goes to a healer's shield or Shadow's Silence, so this sits on Z.
	{ name = "Quick Heal", key = "V", asdf = "Z", what = "Flash Heal. Lesser Heal until 20",
		SHOW, Grows(2061, 2050), by = { disc = PAIN, holy = PAIN, shadow = FORMQUICK, shadowpvp = FORMQUICK } },
	-- Healers have Renew on Q, so their Mind Blast takes this key.
	{ name = "Renew", role = "renew", key = "X", asdf = "X", what = "Renew",
		SHOW, "/cast " .. FRIEND .. " {139}", by = { disc = BLAST, holy = BLAST, shadow = EMBRACE, shadowpvp = EMBRACE } },
	{ name = "Dispel", key = "C", asdf = "C", what = "Dispel Magic, on whoever is under your mouse, or your target, or you",
		SHOW, "/cast [@mouseover,exists,nodead][exists,nodead][@player] {527}" },
	-- Devouring Plague costs too much without Devouring Contagion, and only Shadow takes that.
	-- So the other builds leave this key empty.
	{ name = "Plague", key = "B", asdf = "B", what = "Devouring Plague",
		SHOW, "/cast {2944}", by = { shadow = FORMRENEW, shadowpvp = FORMRENEW, wand = false, disc = false, holy = false } },
	{ name = "Fortitude", key = "SHIFT-4", asdf = "SHIFT-4", stay = true, what = "Power Word: Fortitude",
		SHOW, "/cast " .. FRIEND .. " {1243}" },
	{ name = "Inner Fire", key = "SHIFT-5", asdf = "SHIFT-5", stay = true, what = "Inner Fire",
		SHOW, "/cast {588}" },
	-- Fade never fills in on an easy key, since alone it does nothing.
	-- The stop sits on F beside the index finger. Mouse 5 is too far to reach in a hurry.
	{ name = "Fade", key = "SHIFT-BUTTON4", asdf = "SHIFT-BUTTON4", stay = true, what = "Fade",
		SHOW, "/cast {586}", by = Healer({ name = "Fade", key = "BUTTON4", asdf = "BUTTON4", what = "Fade", SHOW, "/cast {586}" }) },
	{ name = "Stop", role = "stop", key = "F", asdf = "G", what = "Psychic Scream",
		SHOW, "/cast {8122}" },
	{ name = "Shackle", key = "SHIFT-F", asdf = "SHIFT-G", what = "Shackle Undead",
		SHOW, "/cast {9484}", by = Shadow(SILENCE) },
	-- Race spells stay on 4 and 6 from the level you learn them. They never fill in on an easy key before then.
	{ name = "Gift", key = "4", asdf = "4", spare = "MULTIACTIONBAR4BUTTON4", stay = true, what = "Your race's defensive priest spell",
		race = Shy.Keys.Gifts("PRIEST", 1) },
	{ name = "Second Gift", key = "6", asdf = "6", spare = "MULTIACTIONBAR4BUTTON6", stay = true, what = "Your race's other priest spell",
		race = Shy.Keys.Gifts("PRIEST", 2) },
	{ name = "Fear Ward", key = "3", asdf = "3", stay = true, what = "Fear Ward, on the friend under your mouse, or your target, or you",
		SHOW, "/cast " .. FRIEND .. " {6346}" },
	-- Discipline and the wand build open with Mind Blast, so they leave this key empty.
	-- With ASDF, Shift + Q is a stretch that stops you running. So the opener takes Shift + E there, and the
	-- seldom-cast Mana Burn takes Shift + Q.
	{ name = "Holy Fire", key = "SHIFT-Q", asdf = "SHIFT-E", what = "Holy Fire",
		SHOW, "/cast {14914}", by = { shadow = FORMHEAL, shadowpvp = FORMHEAL, wand = false, disc = false } },
	{ name = "Mana Burn", key = "SHIFT-E", asdf = "SHIFT-Q", what = "Mana Burn",
		SHOW, "/cast {8129}", by = { shadow = false, wand = false, disc = false, holy = false } },
	{ name = "Death", key = "SHIFT-R", asdf = "SHIFT-R", what = "Shadow Word: Death",
		SHOW, "/cast {1309595}", by = { disc = false, wand = PENANCE, holy = NOVA } },
	{ name = "Prayer", key = "SHIFT-T", asdf = "SHIFT-T", what = "Prayer of Healing",
		SHOW, "/cast {596}", by = { shadow = false, shadowpvp = CONTROL, wand = false } },
	{ name = "Raise", role = "raise", key = "5", asdf = "5", stay = true, spare = "MULTIACTIONBAR4BUTTON5", what = "Resurrection, on the dead friend under your mouse or your target, or the one you click next",
		"#showtooltip {2006}", "/cast " .. Shy.Keys.DEAD .. " {2006}" },
	-- With ASDF, Shift + W would lift the running finger, so this takes Shift + F.
	-- Pressing it by mistake for a step back does no harm.
	{ name = "Mending", key = "SHIFT-G", asdf = "SHIFT-F", what = "Prayer of Mending",
		SHOW, "/cast " .. FRIEND .. " {401859}", by = { shadow = FOCUS, shadowpvp = FOCUS, disc = INFUSION, wand = INFUSION } },
	-- Shift + A side-steps too. A blessing does no harm if you hit it by mistake.
	{ name = "Spirit", key = "SHIFT-A", asdf = "SHIFT-A", what = "Divine Spirit",
		SHOW, "/cast " .. FRIEND .. " {14752}" },
	-- Shift + D side-steps too. A cure does no harm if you hit it by mistake.
	{ name = "Disease", role = "disease", key = "SHIFT-D", asdf = "SHIFT-D", stay = true, what = "Abolish Disease. Cure Disease until 32",
		SHOW, Grows(552, 528) },
}
-- Racials go on Shift + 1 and 2. Your bags' best goes on Shift + the bottom row.
Shy.Keys.People(JOBS)
Shy.Keys.Carried(JOBS, { drink = true, stone = true, potion = Shy.Keys.MANA })
-- Shift + 6 to =, most used first. Mind Vision, Mana Burn outside PvP and the 56-60 group prayers are left out.
-- They do nothing for you while leveling.
Shy.Keys.Utility(JOBS, {
	{ name = "Levitate", spells = { 1706 } },
	{ name = "Shackle Undead", spells = { 10955, 9485, 9484 }, by = { wand = false, disc = false, holy = false } },
	{ name = "Mind Soothe", spells = { 10953, 8192, 453 } },
	{ name = "Protection", what = "Shadow Protection", spells = { 10958, 10957, 976 } },
	{ name = "Prayer Fortitude", what = "Prayer of Fortitude", spells = { 21564, 21562 } },
	{ name = "Mind Control", spells = { 10912, 10911, 605 }, by = { shadowpvp = false } },
})
-- 1 is Shadowform for a build that takes it, with the spell itself on the left flyout. 2 and 3 are yours.
do
	local form = { { name = "Shadowform", unpack(SHADOWFORM) } }
	Shy.Keys.Stays(JOBS, { shadow = form, shadowpvp = form, wand = {}, disc = {}, holy = {} })
end
Shy.Keys.Pages(JOBS, { down = "Fortitude",
	near = { "Gift", "Inner Fire", "Raise" },
	also = { "Shadowform", "Fear Ward", "Spirit", "Second Gift" },
	far = { "Shackle", "Disease" } })
K.JOBS = JOBS

-- How to fight by level and build. Each step names a job above, in the order you press them. A step you haven't
-- learned yet drops out. single is one enemy, cleave two to four at once.
local PLAY = {
	{ from = 1, tip = "Smite from range, put Pain on it and let your wand finish it. Heal yourself once you drop under half.",
		single = { { "Bolt", "to open" }, { "Pain", "keep it up" }, { "Shield", "before it reaches you" }, { "Wand", "to finish it" },
			{ "Quick Heal", "under half health" } },
		cleave = { { "Shield", "before they reach you" }, { "Pain", "on each enemy" }, { "Bolt" }, { "Wand" },
			{ "Quick Heal", "under half health" } } },
	{ from = 10, tip = "Shield first, then Pain and Mind Blast. Your wand finishes it and saves mana for the next pull.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt", "mana to spare" },
			{ "Wand", "to finish it" }, { "Quick Heal", "under half health" } },
		cleave = { { "Shield", "to open" }, { "Pain", "on each enemy" }, { "Stop", "when they're on you" }, { "Mind Blast" },
			{ "Wand" }, { "Renew", "keep it on you" } } },
	{ from = 20, tip = "Shield, Pain and Mind Blast, then Mind Flay (Smite until you have it). Fall back on your wand when mana runs low.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt" },
			{ "Wand", "mana running low" }, { "Quick Heal", "under half health" } },
		cleave = { { "Shield", "to open" }, { "Plague", "on the first of them" }, { "Pain", "on each enemy" }, { "Stop", "on 3+ enemies" },
			{ "Mind Blast" }, { "Bolt" }, { "Renew", "keep it on you" } } },
	{ from = 30, tip = "Open with Vampiric Embrace and Pain so your hits heal you. Mind Blast when it's ready, then Mind Flay.",
		single = { { "Shield", "to open" }, { "Embrace", "keep it up" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" },
			{ "Silence", "when it starts a cast" }, { "Bolt" }, { "Death", "to finish it" }, { "Wand", "mana running low" } },
		cleave = { { "Shield", "to open" }, { "Plague", "on the first of them" }, { "Pain", "on each enemy" },
			{ "Embrace", "on the one you hit" }, { "Stop", "on 3+ enemies" }, { "Mind Blast" }, { "Bolt" } } },
	{ from = 40, tip = "Once you have Shadowform (1), stay in it. Shield, Vampiric Embrace, Pain, Plague and Mind Blast, then Mind Flay.",
		single = { { "Shield", "to open" }, { "Embrace", "keep it up" }, { "Pain", "keep it up" }, { "Plague", "when it's ready" },
			{ "Mind Blast", "when it's ready" }, { "Silence", "when it starts a cast" }, { "Bolt" }, { "Death", "to finish it" } },
		cleave = { { "Shield", "to open" }, { "Plague", "on the first of them" }, { "Pain", "on each enemy" },
			{ "Embrace", "on the one you hit" }, { "Stop", "on 3+ enemies" }, { "Mind Blast" }, { "Bolt" } } },
	{ from = 50, tip = "Mobs hit harder now. Silence the casters, Scream away a pack, and keep Shadowform up between pulls.",
		single = { { "Shield", "to open" }, { "Embrace", "keep it up" }, { "Pain", "keep it up" }, { "Plague", "when it's ready" },
			{ "Inner Focus", "just before Mind Blast" }, { "Mind Blast", "when it's ready" }, { "Silence", "when it starts a cast" }, { "Bolt" }, { "Death", "to finish it" } },
		cleave = { { "Shield", "to open" }, { "Plague", "on the first of them" }, { "Pain", "on each enemy" },
			{ "Embrace", "on the one you hit" }, { "Stop", "on 3+ enemies" }, { "Mind Blast" }, { "Bolt" } } },

	-- The wand build is Discipline's safe way to quest.
	{ from = 20, build = "wand", tip = "Shield, Pain, then your wand does the work. Mind Blast only when you have mana to spare.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Wand" }, { "Mind Blast", "mana to spare" },
			{ "Renew", "under half health" }, { "Quick Heal", "in trouble" } },
		cleave = { { "Shield", "to open" }, { "Pain", "on each enemy" }, { "Stop", "on 3+ enemies" }, { "Wand" },
			{ "Shackle", "on an undead add" }, { "Renew", "keep it on you" } } },
	{ from = 30, build = "wand", tip = "Shield and Pain, then your wand for everything else. Penance joins in once you take it. You rarely need to drink.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Penance", "when it's ready" }, { "Wand" },
			{ "Mind Blast", "mana to spare" }, { "Renew", "under half health" } },
		cleave = { { "Shield", "to open" }, { "Pain", "on each enemy" }, { "Stop", "on 3+ enemies" }, { "Penance" },
			{ "Wand" }, { "Renew", "keep it on you" } } },
	{ from = 40, build = "wand", tip = "Keep Shield and Inner Fire up and let Pain and your wand do the killing. Penance hurts or heals as you need.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Penance", "when it's ready" }, { "Wand" },
			{ "Mind Blast", "mana to spare" }, { "Heal", "under half health" } },
		cleave = { { "Shield", "to open" }, { "Pain", "on each enemy" }, { "Stop", "on 3+ enemies" }, { "Penance" },
			{ "Wand" }, { "Heal", "under half health" } } },
	{ from = 50, build = "wand", tip = "Two at a time is fine. Shield soaks the hits, Pain ticks on both and your wand finishes them.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Penance", "when it's ready" }, { "Wand" },
			{ "Mind Blast", "mana to spare" }, { "Bolt", "mana to spare" }, { "Heal", "under half health" } },
		cleave = { { "Shield", "to open" }, { "Pain", "on each enemy" }, { "Penance" }, { "Wand" }, { "Stop", "when they're on you" },
			{ "Infusion", "on yourself, a hard pull" }, { "Heal", "under half health" } } },

	-- For healers, single is fighting alone and cleave is healing your tank through a pack.
	{ from = 10, build = "disc", tip = "Alone, Shield, Pain and your wand. With a tank, Shield and Renew them and heal when they drop.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "mana to spare" }, { "Wand", "to finish it" },
			{ "Quick Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Shield", "on whoever is hit" }, { "Renew", "on your tank" }, { "Heal", "when your tank drops" },
			{ "Quick Heal", "in a hurry" }, { "Pain", "on each enemy" }, { "Wand", "mana to spare" } } },
	{ from = 20, build = "disc", tip = "Alone, Shield, Pain and your wand. With a tank, keep a shield on whoever is hit and Renew on the tank.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "mana to spare" }, { "Wand" },
			{ "Quick Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Shield", "on whoever is hit" }, { "Renew", "on your tank" }, { "Heal", "when your tank drops" },
			{ "Quick Heal", "in a hurry" }, { "Pain", "on each enemy" }, { "Wand", "mana to spare" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 30, build = "disc", tip = "Penance hits the enemy or heals a friend under the mouse. Keep a shield on whoever is taking hits.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Bolt", "when it's ready" }, { "Wand" },
			{ "Mind Blast", "mana to spare" }, { "Quick Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Shield", "on whoever is hit" }, { "Renew", "on your tank" }, { "Bolt", "on your tank" },
			{ "Heal", "when your tank drops" }, { "Quick Heal", "in a hurry" }, { "Pain", "mana to spare" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 40, build = "disc", tip = "Shield and Penance carry you. Save Power Infusion for a hard pull and Greater Heal for big hits.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Bolt", "when it's ready" }, { "Mind Blast", "mana to spare" },
			{ "Wand" }, { "Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Shield", "on whoever is hit" }, { "Renew", "on your tank" }, { "Bolt", "on your tank" },
			{ "Heal", "when your tank drops" }, { "Infusion", "a hard pull" }, { "Quick Heal", "in a hurry" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 50, build = "disc", tip = "Your shields soak more than ever. Keep one on your tank, Renew them, and Penance whatever needs it most.",
		single = { { "Shield", "to open" }, { "Pain", "keep it up" }, { "Bolt", "when it's ready" }, { "Mind Blast", "mana to spare" },
			{ "Wand" }, { "Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Shield", "on whoever is hit" }, { "Renew", "on your tank" }, { "Bolt", "on your tank" },
			{ "Heal", "when your tank drops" }, { "Infusion", "a hard pull" }, { "Quick Heal", "in a hurry" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },

	{ from = 10, build = "holy", tip = "Alone, Smite, Pain and your wand. With a tank, keep Renew on them and heal when they drop.",
		single = { { "Bolt", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Shield", "before it reaches you" },
			{ "Wand", "to finish it" }, { "Quick Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Renew", "on your tank" }, { "Heal", "when your tank drops" }, { "Shield", "on whoever is hit" },
			{ "Quick Heal", "in a hurry" }, { "Pain", "on each enemy" }, { "Bolt", "mana to spare" } } },
	{ from = 20, build = "holy", tip = "Alone, open with Holy Fire, then Smite and your wand. With a tank, Renew them and heal when they drop.",
		single = { { "Holy Fire", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt" }, { "Wand", "mana running low" },
			{ "Quick Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Renew", "on your tank" }, { "Heal", "when your tank drops" }, { "Holy Nova", "when they're close" },
			{ "Shield", "on whoever is hit" }, { "Quick Heal", "in a hurry" }, { "Pain", "on each enemy" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 30, build = "holy", tip = "Holy Fire, Mind Blast and Smite hit hard but cost mana. In a group, Renew your tank and Holy Nova the pack.",
		single = { { "Holy Fire", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt" },
			{ "Wand", "mana running low" }, { "Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Renew", "on your tank" }, { "Heal", "when your tank drops" }, { "Holy Nova", "when they're close" },
			{ "Prayer", "when all are hurt" }, { "Shield", "on whoever is hit" }, { "Quick Heal", "in a hurry" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 40, build = "holy", tip = "Renew your tank, Holy Nova when they close in, Greater Heal if it goes wrong. Prayer of Mending joins once you take it.",
		single = { { "Holy Fire", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt" },
			{ "Wand", "mana running low" }, { "Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Mending", "on your tank" }, { "Renew", "on your tank" }, { "Heal", "when your tank drops" }, { "Shield", "on whoever is hit" },
			{ "Holy Nova", "when they're close" }, { "Prayer", "when all are hurt" }, { "Quick Heal", "in a hurry" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
	{ from = 50, build = "holy", tip = "Smite and Holy Fire still kill fast. Holy Nova and Mending turn a pack's hits into healing.",
		single = { { "Holy Fire", "to open" }, { "Pain", "keep it up" }, { "Mind Blast", "when it's ready" }, { "Bolt" },
			{ "Wand", "mana running low" }, { "Heal", "under half health" }, { "Stop", "to break off and heal" } },
		cleave = { { "Mending", "on your tank" }, { "Renew", "on your tank" }, { "Heal", "when your tank drops" }, { "Shield", "on whoever is hit" },
			{ "Holy Nova", "when they're close" }, { "Prayer", "when all are hurt" }, { "Quick Heal", "in a hurry" },
			{ "Dispel", "on a spell on a friend" }, { "Fade", "when they turn on you" } } },
}
K.PLAY = PLAY

local OPTS = {
	knows = 585,                             -- Smite, which every priest has from level 1
	stances = "Shadowform, for a build that takes it",
	keep = { shadow = SHADOWFORM, shadowpvp = SHADOWFORM },
	keeps = "form",
	build = Shy.Keys.Build,
	play = PLAY,
}
K.OPTS = OPTS

function K.Apply()
	if not ns.isPriest then return nil, "class" end
	return Shy.Keys.Apply(T, JOBS, OPTS)
end

function K.Run(typed)
	if not ns.isPriest then
		T:Print("these keys are for priests only.")
		return
	end
	Shy.Keys.Run(T, JOBS, OPTS, nil, typed)
end

function K.List()
	return Shy.Keys.List(JOBS, OPTS, T) .. "\n\nA heal, a shield or a blessing goes to the friend under your mouse, or your target, or you."
		.. " The shield on your thumb goes to your friendly target, or you."
end

function ns.SetupKeys()
	Shy.Keys.Watch(T, JOBS, OPTS)
end

if ns.isPriest then
	T:Command("keys", "lay out your keys and macros, for every level", function(rest) K.Run(rest) end)
	T:Command("keys force", "lay out every key, even ones you kept or moved", function() K.Run("force") end)
end

end
T:With("ShyKeys", Build, function() if ns.isPriest then ns.SetupKeys() end end)
