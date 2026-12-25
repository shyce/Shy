-- A hunter's keys, laid out by Shy.Keys. One job a key. Each key is a macro that picks the ability by what you've
-- learned, so an ability lands on its key as you train it.
--
--   ns.Keys.Run()         lays them out and says what was done (/shy hunter keys)
--   ns.Keys.Run("force")  every key, even ones you kept or moved (/shy hunter keys force)
--   ns.Keys.List()        every key and what it does, as text

local ADDON, ns = ...
local T = ns.T

-- Without ShyKeys this class's keys, macros and buttons are left alone. Build runs once ShyKeys is here, as this
-- addon loads or when Key layout is turned on later (T:With).
local function Build()

local K = {}
ns.Keys = K

local SHOW, ATTACK = "#showtooltip", "/startattack"
-- Every attack on one enemy sends an idle pet. Hunter's Mark and Attack always send it to your target, so the mark
-- picks what it fights.
local PET = Shy.Keys.PET
-- Once its body is gone the game can't tell a dead pet from a dismissed one. So the key switches to Revive Pet when
-- your pet dies or the game says it's dead.
local CALL = "/cast [pet,@pet,nodead] {136}; [@pet,dead] {982}; {883}"
local REVIVE = "/cast [pet,@pet,nodead] {136}; {982}"
local PETS = { name = "Pet", key = "V", asdf = "V", live = true, what = "Mend Pet. Call Pet with none out, Revive Pet when it's dead",
	SHOW, CALL }
local Either = Shy.Keys.Either

-- Survival fights in melee, so its two strikes take the keys of Aimed and Arcane Shot.
-- Beast Mastery's hawks share Arcane Shot's cooldown and get pressed more. So they take E and Arcane goes behind Shift.
local RAPTOR = { name = "Raptor", what = "Raptor Strike", SHOW, ATTACK, "/cast {2973}", PET }
local BITE = { name = "Mongoose", what = "Mongoose Bite", SHOW, ATTACK, "/cast {1495}", PET }
local HAWK = { name = "Summon Hawk", what = "Summon Hawk", SHOW, "/cast {1293241}", PET }
-- Rapid Fire speeds up melee blows too, so Survival keeps it as its cooldown.
local IN_REACH = { name = "Aspect", what = "Aspect of the Beast. Aspect of the Monkey until 30",
	SHOW, "/cast [known:{13161}] {13161}; {13163}" }
local FREEZE = { name = "Stop", role = "stop", what = "Freezing Trap", SHOW, "/cast {1499}" }
local KICK = { name = "Strider Kick", what = "Strider Kick", SHOW, ATTACK, "/cast {1317257}", PET }
local CONCUSSIVE = { name = "Concussive", what = "Concussive Shot", SHOW, "/cast {5116}", PET }
local LACERATE = { name = "Lacerate", what = "Lacerate", SHOW, ATTACK, "/cast {24118}", PET }
local RAPID = { name = "Rapid Fire", what = "Rapid Fire", SHOW, "/cast {3045}" }
local ARCANE = { name = "Arcane", what = "Arcane Shot", SHOW, "/cast {3044}", PET }
local DETER = { name = "Deterrence", what = "Deterrence", SHOW, "/cast {19263}" }
-- Survival's wall is Deterrence, so Feign Death takes the easy key where the others have Rapid Fire.
local FEIGN = { name = "Feign", what = "Feign Death", SHOW, "/cast {5384}" }
local DISENGAGE = { name = "Disengage", what = "Disengage", SHOW, "/cast {781}" }
local SNIPER = { name = "Sniper Shot", what = "Sniper Shot", SHOW, "/cast {1310687}", PET }
local FLARE = { name = "Flare", what = "Flare", SHOW, "/cast {1543}" }
local VIPER = { name = "Viper", what = "Viper Sting", SHOW, "/cast {3034}", PET }
-- Lone Wolf hits a fifth harder with no pet out, so you dismiss it at a dungeon's door.
-- stay keeps it off easy keys, because a stray press in combat would send your pet away.
local DISMISS = { name = "Dismiss Pet", what = "Dismiss Pet", stay = true, SHOW, "/cast {2641}" }

local JOBS = {
	{ name = "Sting", key = "Q", asdf = "Q", what = "Serpent Sting",
		SHOW, "/cast {1978}", PET },
	{ name = "Arcane", key = "E", asdf = "E", what = "Arcane Shot",
		SHOW, "/cast {3044}", PET, by = { survival = BITE, bm = HAWK } },
	-- Aimed Shot shares a 6 second cooldown with Multi-Shot on Shift + R.
	{ name = "Aimed", key = "R", asdf = "R", what = "Aimed Shot",
		SHOW, "/cast {19434}", PET, by = { survival = RAPTOR } },
	-- Shift + R with ASDF too, since the ring finger holds S to run. A slip on Shift + W would break a trap.
	{ name = "Multi-Shot", key = "SHIFT-R", asdf = "SHIFT-R", what = "Multi-Shot",
		SHOW, "/cast {2643}", PET },
	-- The fire trap is the area key from 16. Volley comes at 40 on Shift + T, so nothing moves then.
	{ name = "Fire Trap", key = "T", asdf = "T", what = "Explosive Trap. Immolation Trap until 34",
		SHOW, "/cast [known:{13813}] {13813}; {13795}" },
	{ name = "Attack", role = "attack", key = "Z", asdf = "Z", early = "F", asdfEarly = "G", what = "Auto Shot, and your pet attacks",
		"#showtooltip {75}", "/cast !{75}", "/petattack" },
	-- With ASDF, W is free while you stand or back off on F. So that's where you slow what comes at you.
	{ name = "Concussive", key = "G", asdf = "W", what = "Concussive Shot",
		SHOW, "/cast {5116}", PET, by = { survival = KICK } },
	PETS,
	-- Pressed in every tough fight, so it gets an easy key. With ASDF it's C, free while you run on S.
	{ name = "Rapid Fire", key = "X", asdf = "C", what = "Rapid Fire",
		SHOW, "/cast {3045}", by = { survival = FEIGN } },
	{ name = "Travel", role = "travel", key = "3", asdf = "3", stay = true, what = "Aspect of the Cheetah. Aspect of the Pack in a group",
		SHOW, "/cast [group,known:{13159}] {13159}; {5118}" },
	-- Pressed before every pull, so it gets an easy key. With ASDF it's X, pressed before you set off.
	{ name = "Hunter's Mark", key = "C", asdf = "X", what = "Hunter's Mark, and your pet attacks it",
		SHOW, "/cast {1130}", "/petattack" },
	{ name = "Aspect", key = "1", asdf = "1", stay = true, what = "Aspect of the Hawk. Aspect of the Monkey until 10",
		SHOW, "/cast [known:{13165}] {13165}; {13163}", by = { survival = IN_REACH } },
	-- The stop sits beside the index finger on F (G with ASDF). Mouse 5 is too far to reach in a hurry, so it holds
	-- only what's never urgent.
	{ name = "Wing Clip", key = "BUTTON4", asdf = "BUTTON4", what = "Wing Clip",
		SHOW, ATTACK, "/cast {2974}", PET },
	{ name = "Stop", role = "stop", key = "F", asdf = "G", what = "Scatter Shot or Intimidation. Freezing Trap until you have one",
		SHOW, Either({ 19503, 19577, 1499 }), by = { survival = FREEZE } },
	{ name = "Escape", role = "escape", key = "SHIFT-BUTTON4", asdf = "SHIFT-BUTTON4", what = "Deterrence if you have it, otherwise Disengage",
		SHOW, "/cast [known:{19263}] {19263}; {781}", by = { survival = DISENGAGE } },
	{ name = "Freezing Trap", key = "SHIFT-F", asdf = "SHIFT-G", what = "Freezing Trap",
		SHOW, "/cast {1499}", by = { survival = false } },
	-- The wall sits on 4 in every class, where a slip mid-fight won't press it.
	{ name = "Wall", role = "wall", key = "4", asdf = "4", stay = true, spare = "MULTIACTIONBAR4BUTTON4", what = "Feign Death",
		SHOW, "/cast {5384}", by = { survival = DETER } },
	{ name = "Bestial Wrath", key = "5", asdf = "5", spare = "MULTIACTIONBAR4BUTTON5", what = "Bestial Wrath",
		SHOW, "/cast {19574}", by = { mm = FLARE, lonewolf = DISMISS, survival = RAPID } },
	{ name = "Scorpid", key = "SHIFT-Q", asdf = "SHIFT-Q", what = "Scorpid Sting",
		SHOW, "/cast {3043}", PET, by = { survival = LACERATE } },
	{ name = "Summon Hawk", key = "SHIFT-E", asdf = "SHIFT-E", what = "Summon Hawk",
		SHOW, "/cast {1293241}", PET, by = { survival = ARCANE, mm = SNIPER, lonewolf = SNIPER, bmpvp = VIPER, bm = ARCANE } },
	-- One press bites when Mongoose Bite is lit and strikes with Raptor Strike, which waits on no other spell.
	-- It sits on R until Aimed Shot comes at 20. With ASDF it's Shift + W. You stand to strike, and a slip out of
	-- reach does nothing.
	{ name = "Melee", role = "melee", key = "SHIFT-G", asdf = "SHIFT-W", early = "R", asdfEarly = "R",
		what = "Mongoose Bite when it's lit, and Raptor Strike",
		"#showtooltip {2973}", ATTACK, "/cast [known:{1495}] {1495}", "/cast {2973}", PET, by = { survival = CONCUSSIVE } },
	{ name = "Volley", key = "SHIFT-T", asdf = "SHIFT-T", what = "Volley",
		SHOW, "/cast {1510}" },
	-- B is the far key, for Flare in PvP. There's no taunt. The pet's Growl holds what it fights, and in a group
	-- the tank does.
	{ name = "Flare", key = "B", asdf = "B", what = "Flare",
		SHOW, "/cast {1543}", by = { bm = false, mm = false, lonewolf = false, survival = false } },
	{ name = "Frost Trap", key = "BUTTON5", asdf = "BUTTON5", what = "Frost Trap",
		SHOW, "/cast {13809}" },
	-- Shift + 4 is the long buff's key in every class. A build without Trueshot Aura never sees it.
	{ name = "Trueshot", key = "SHIFT-4", asdf = "SHIFT-4", stay = true, what = "Trueshot Aura",
		SHOW, "/cast {1299346}" },
	{ name = "Monkey", key = "2", asdf = "2", stay = true, what = "Aspect of the Monkey",
		SHOW, "/cast {13163}" },
	-- Shift + 5 feeds your pet the plainest food in your bags that it eats. Other classes have other upkeep there.
	-- The macro casts Feed Pet, then picks the food. Using the food alone would make you eat it.
	{ name = "Feed Pet", key = "SHIFT-5", asdf = "SHIFT-5", what = "Feed your pet food it eats, from your bags",
		supply = { "petfood" }, show = "#showtooltip {6991}", hand = 6991 },
}
Shy.Keys.People(JOBS)   -- racials, on Shift + 1 and 2
Shy.Keys.Carried(JOBS, { drink = true, stone = true, potion = Shy.Keys.MANA })
-- Shift + 6 to =, most used first. Track Hidden finds rogues, so only the PvP build gets it. Tranquilizing Shot ends
-- a boss's frenzy in dungeons at 60, which the PvP pet build never runs.
Shy.Keys.Utility(JOBS, {
	{ name = "Track Humanoids", spells = { 19883 } },
	{ name = "Track Hidden", spells = { 19885 }, by = { bm = false, mm = false, survival = false, lonewolf = false } },
	{ name = "Track Beasts", spells = { 1494 } },
	{ name = "Tame Beast", spells = { 1515 } },
	{ name = "Scare Beast", spells = { 14327, 14326, 1513 } },
	{ name = "Eagle Eye", spells = { 6197 } },
	{ name = "Tranquilizing", what = "Tranquilizing Shot", spells = { 19801 }, by = { bmpvp = false } },
})
-- On a gamepad you feed your pet beside your own food and water.
Shy.Keys.Pages(JOBS, { down = "Feed Pet",
	near = { "Wall", "Deterrence", "Bestial Wrath", "Rapid Fire", "Aspect", "Travel" },
	also = { "Dismiss Pet", "Frost Trap", "Trueshot", "Monkey" },
	far = { "Flare", "Scorpid", "Volley" } })
K.JOBS = JOBS

-- How to play by level and build. Each step names a job above, in the order you press them.
local PET = { "Pet", "pet under half health" }

local BEAST = {   -- Beast Mastery, questing and in PvP alike
	{ from = 30, tip = "Your pet does much of the damage now. Send it in first, and stun with Intimidation if anything reaches you.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Summon Hawk" }, { "Aimed" },
			{ "Arcane" }, { "Multi-Shot", "on the move" }, { "Rapid Fire", "on a tough enemy" }, { "Concussive", "if it runs" },
			{ "Escape", "if it turns on you" }, { "Stop", "when it reaches you" },
			{ "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Fire Trap", "in their path" }, { "Stop", "on one hitting you" },
			{ "Multi-Shot" }, { "Sting", "on each enemy" }, { "Summon Hawk" }, PET, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 40, tip = "Bestial Wrath makes your pet a killer for a short while. Save it for tough enemies and pulls of two.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Bestial Wrath", "on a tough enemy" }, { "Rapid Fire", "on a tough enemy" },
			{ "Sting", "keep it up" }, { "Summon Hawk" }, { "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" },
			{ "Concussive", "if it runs" }, { "Escape", "if it turns on you" }, { "Stop", "when it reaches you" },
			{ "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Bestial Wrath", "on 2+ enemies" }, { "Fire Trap", "under the pack" },
			{ "Volley", "on 3+ enemies" }, { "Multi-Shot" }, { "Sting", "on each enemy" }, { "Summon Hawk" }, PET } },
	{ from = 50, tip = "Pulls of two are safe now. Bestial Wrath on one while the pet holds it, Freezing Trap on the other.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Bestial Wrath", "on a tough enemy" }, { "Rapid Fire", "on a tough enemy" },
			{ "Sting", "keep it up" }, { "Summon Hawk" }, { "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" },
			{ "Concussive", "if it runs" }, { "Escape", "if it turns on you" }, { "Stop", "when it reaches you" },
			{ "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Bestial Wrath", "on 2+ enemies" }, { "Fire Trap", "under the pack" },
			{ "Volley", "on 3+ enemies" }, { "Multi-Shot" }, { "Sting", "on each enemy" }, { "Summon Hawk" }, PET,
			{ "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
}

local MARKS = {   -- Marksmanship, with the pet out or put away
	{ from = 30, tip = "Keep Trueshot Aura up and open from as far as you can. Your pet keeps them busy while you shoot.",
		single = { { "Trueshot", "keep it up" }, { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" },
			{ "Rapid Fire", "on a tough enemy" }, { "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" }, { "Concussive", "if it runs" },
			{ "Escape", "if it turns on you" }, { "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Stop", "on the extra enemy" }, { "Fire Trap", "in their path" }, { "Multi-Shot" },
			{ "Sting", "on each enemy" }, { "Arcane" }, { "Frost Trap", "to slow them all" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 40, tip = "Open with Sniper Shot from the edge of your range. A pull should be half done before it reaches you.",
		single = { { "Trueshot", "keep it up" }, { "Hunter's Mark", "to open" }, { "Sniper Shot", "to open, then when ready" },
			{ "Attack" }, { "Sting", "keep it up" }, { "Rapid Fire", "on a tough enemy" }, { "Aimed" }, { "Arcane" },
			{ "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Escape", "if it turns on you" },
			{ "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Stop", "on the extra enemy" }, { "Fire Trap", "under the pack" }, { "Volley", "on 3+ enemies" },
			{ "Multi-Shot" }, { "Sting", "on each enemy" }, { "Sniper Shot" }, { "Arcane" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 50, tip = "Most things die before they reach you now. Feign Death if a pull grows, and they go home.",
		single = { { "Trueshot", "keep it up" }, { "Hunter's Mark", "to open" }, { "Sniper Shot", "to open, then when ready" },
			{ "Attack" }, { "Sting", "keep it up" }, { "Rapid Fire", "on a tough enemy" }, { "Aimed" }, { "Arcane" },
			{ "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Escape", "if it turns on you" },
			{ "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Stop", "on the extra enemy" }, { "Fire Trap", "under the pack" }, { "Volley", "on 3+ enemies" },
			{ "Multi-Shot" }, { "Sting", "on each enemy" }, { "Sniper Shot" }, { "Arcane" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
}

local PLAY = {
	{ from = 1, tip = "You start in melee. Shoot as it comes, then hit it with Raptor Strike once it reaches you.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Arcane" },
			{ "Melee", "when it reaches you" }, { "Concussive", "if it runs" } },
		cleave = { { "Attack" }, { "Sting", "on each enemy" }, { "Arcane" }, { "Melee", "when it reaches you" } } },
	{ from = 10, tip = "Your pet holds the enemy while you shoot. Send it in first, mend it between fights, and keep Hawk up.",
		single = { { "Aspect", "keep it up" }, { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Arcane" },
			{ "Concussive", "if it runs" }, { "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Attack" }, { "Sting", "on each enemy" }, { "Arcane" }, { "Concussive", "on one coming at you" }, PET } },
	{ from = 20, tip = "Aimed Shot is your big shot now, and Multi-Shot is for packs. Trap a second enemy and kill the first.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Aimed" }, { "Arcane" },
			{ "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Escape", "if it turns on you" },
			{ "Wing Clip", "when it reaches you" }, { "Melee", "when it reaches you" }, PET },
		cleave = { { "Stop", "on the extra enemy" }, { "Fire Trap", "in their path" }, { "Multi-Shot" },
			{ "Sting", "on each enemy" }, { "Arcane" }, PET } },
	{ from = 30, tip = "Save Rapid Fire for tough fights, and Feign Death if a fight goes bad. They drop you and go home.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Rapid Fire", "on a tough enemy" },
			{ "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Wing Clip", "when it reaches you" },
			{ "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Stop", "on one hitting you" }, { "Fire Trap", "in their path" }, { "Multi-Shot" },
			{ "Sting", "on each enemy" }, { "Arcane" }, { "Frost Trap", "to slow them all" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 40, tip = "Volley and Explosive Trap clear packs but pull them onto you. Let your pet hold them first.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Rapid Fire", "on a tough enemy" },
			{ "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Wing Clip", "when it reaches you" },
			{ "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Stop", "on one hitting you" }, { "Fire Trap", "under the pack" }, { "Volley", "on 3+ enemies" },
			{ "Multi-Shot" }, { "Sting", "on each enemy" }, { "Arcane" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 50, tip = "Your gear carries you now. Keep the sting and the pet up, and pull two at a time when it feels safe.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "keep it up" }, { "Rapid Fire", "on a tough enemy" },
			{ "Aimed" }, { "Arcane" }, { "Multi-Shot", "on the move" }, { "Concussive", "if it runs" }, { "Wing Clip", "when it reaches you" },
			{ "Melee", "when it reaches you" }, PET },
		cleave = { { "Freezing Trap", "on the extra enemy" }, { "Stop", "on one hitting you" }, { "Fire Trap", "under the pack" }, { "Volley", "on 3+ enemies" },
			{ "Multi-Shot" }, { "Sting", "on each enemy" }, { "Arcane" }, { "Monkey", "when they reach you" }, { "Wall", "if it goes bad" } } },
	{ from = 1, build = "survival", tip = "You fight in melee. Shoot as it comes, then hit it with Raptor Strike once it reaches you.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" }, { "Arcane", "as it comes in" },
			{ "Raptor" }, { "Concussive", "if it runs" } },
		cleave = { { "Attack" }, { "Sting", "on each enemy" }, { "Arcane" }, { "Raptor" } } },
	{ from = 10, build = "survival", tip = "Open with a shot and send your pet in, then strike beside it. The Monkey keeps you dodging.",
		single = { { "Aspect", "keep it up" }, { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" },
			{ "Arcane", "as it comes in" }, { "Raptor" }, { "Mongoose", "when it's lit" }, { "Wing Clip", "if it runs" }, PET },
		cleave = { { "Attack" }, { "Sting", "on each enemy" }, { "Fire Trap", "at your feet" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, PET } },
	{ from = 20, build = "survival", tip = "Shoot as it comes in, then strike in melee. Disengage hands an enemy back to your pet.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" }, { "Arcane", "as it comes in" },
			{ "Raptor" }, { "Mongoose", "when it's lit" }, { "Wing Clip", "if it runs" }, { "Deterrence", "under half health" }, PET },
		cleave = { { "Fire Trap", "at your feet" }, { "Stop", "on the extra enemy" }, { "Raptor" }, { "Mongoose", "when it's lit" },
			{ "Multi-Shot", "as they come in" }, { "Sting", "on each enemy" }, { "Disengage", "to give one to your pet" }, PET } },
	{ from = 30, build = "survival", tip = "Fight in the Beast. Strider Kick and Lacerate fill the gaps between strikes. Deterrence when two hit you.",
		single = { { "Aspect", "keep it up" }, { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" },
			{ "Raptor" }, { "Strider Kick" },
			{ "Mongoose", "when it's lit" }, { "Lacerate", "keep it up" }, { "Rapid Fire", "on a tough enemy" },
			{ "Wing Clip", "if it runs" }, { "Deterrence", "under half health" }, PET },
		cleave = { { "Fire Trap", "at your feet" }, { "Stop", "on the extra enemy" }, { "Deterrence", "when two hit you" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, { "Strider Kick" }, { "Lacerate", "on each enemy" },
			{ "Disengage", "to give one to your pet" }, { "Monkey", "when they hit hard" }, { "Feign", "if it goes bad" } } },
	{ from = 40, build = "survival", tip = "Keep Hunter's Mark on what you fight. Mongoose Bite lights far more often on a marked enemy.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, { "Strider Kick" },
			{ "Lacerate", "keep it up" }, { "Rapid Fire", "on a tough enemy" }, { "Wing Clip", "if it runs" },
			{ "Deterrence", "under half health" }, PET },
		cleave = { { "Fire Trap", "at your feet" }, { "Stop", "on the extra enemy" }, { "Deterrence", "when two hit you" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, { "Strider Kick" }, { "Lacerate", "on each enemy" }, { "Volley", "on 3+ at range" },
			{ "Monkey", "when they hit hard" }, { "Feign", "if it goes bad" } } },
	{ from = 50, build = "survival", tip = "Pull two at a time. The fire trap at your feet and your pet beside you hold them both.",
		single = { { "Hunter's Mark", "to open" }, { "Attack" }, { "Sting", "as it comes in" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, { "Strider Kick" },
			{ "Lacerate", "keep it up" }, { "Rapid Fire", "on a tough enemy" }, { "Wing Clip", "if it runs" },
			{ "Deterrence", "under half health" }, PET },
		cleave = { { "Fire Trap", "at your feet" }, { "Stop", "on the extra enemy" }, { "Deterrence", "when two hit you" }, { "Raptor" },
			{ "Mongoose", "when it's lit" }, { "Strider Kick" }, { "Lacerate", "on each enemy" },
			{ "Disengage", "to give one to your pet" }, { "Monkey", "when they hit hard" }, { "Feign", "if it goes bad" } } },
}
-- Adds a build's brackets from a shared list. tips swaps a bracket's tip by level. without drops a job the build never
-- has. more adds steps by level, after the step named `after` or at the end:
-- { [from] = { single = { after = "Sting", step, ... }, cleave = {...} } }
local function Own(build, list, tips, without, more)
	local function Steps(steps)
		if not without then return steps end
		local out = {}
		for _, step in ipairs(steps) do
			if step[1] ~= without then out[#out + 1] = step end
		end
		return out
	end
	local function Plus(steps, extra)
		if not extra then return steps end
		local out, put = {}, false
		for _, step in ipairs(steps) do
			out[#out + 1] = step
			if step[1] == extra.after then
				for _, own in ipairs(extra) do out[#out + 1] = own end
				put = true
			end
		end
		if not put then
			for _, own in ipairs(extra) do out[#out + 1] = own end
		end
		return out
	end
	for _, bracket in ipairs(list) do
		local own = more and more[bracket.from] or {}
		PLAY[#PLAY + 1] = { from = bracket.from, build = build, tip = tips and tips[bracket.from] or bracket.tip,
			single = Plus(Steps(bracket.single), own.single), cleave = Plus(Steps(bracket.cleave), own.cleave) }
	end
end
Own("bm", BEAST)
local VIPER_STEP = { "Viper", "on a caster or healer" }
Own("bmpvp", BEAST, { [50] = "Against players, Concussive Shot keeps them off you while your pet runs them down." }, "Summon Hawk",
	{ [40] = { single = { after = "Sting", VIPER_STEP } }, [50] = { single = { after = "Sting", VIPER_STEP } } })
Own("mm", MARKS)
Own("lonewolf", MARKS, { [40] = "Quest with your pet out to hold enemies. In a dungeon, put it away and let the tank hold them." })
K.PLAY = PLAY

local OPTS = {
	knows = 2973,                            -- Raptor Strike, which every hunter has from level 1
	build = Shy.Keys.Build,
	play = PLAY,
}
K.OPTS = OPTS

function K.Apply()
	if not ns.isHunter then return nil, "class" end
	return Shy.Keys.Apply(T, JOBS, OPTS)
end

function K.Run(typed)
	if not ns.isHunter then
		T:Print("these keys are for hunters only.")
		return
	end
	Shy.Keys.Run(T, JOBS, OPTS, nil, typed)
end

function K.List()
	return Shy.Keys.List(JOBS, OPTS, T)
end

-- Whether your pet is dead, so the pet key revives it. The key updates out of combat.
local dead = false
local function Dead(now)
	if now == dead then return end
	dead = now
	PETS[2] = dead and REVIVE or CALL
	Shy.Keys.Follow()
end
K.Dead = Dead

local function Watched(_, event, _, message)
	if event == "UI_ERROR_MESSAGE" then
		-- Call Pet or a pet spell pressed with your pet dead.
		if not issecretvalue(message) and message ~= nil
			and (message == ERR_PET_SPELL_DEAD or message == SPELL_FAILED_CUSTOM_ERROR_63) then Dead(true) end
		return
	end
	if event == "PET_STABLE_CLOSED" then
		Dead(false)   -- another pet may be out now. The game says so again if not.
		return
	end
	if not UnitExists("pet") then return end
	local gone = UnitIsDead("pet")
	if issecretvalue(gone) then return end
	Dead(gone == true)
end

function ns.SetupKeys()
	Shy.Keys.Watch(T, JOBS, OPTS)
	local watch = CreateFrame("Frame")
	watch:RegisterUnitEvent("UNIT_PET", "player")
	watch:RegisterUnitEvent("UNIT_HEALTH", "pet")
	watch:RegisterEvent("UI_ERROR_MESSAGE")
	watch:RegisterEvent("PET_STABLE_CLOSED")
	watch:SetScript("OnEvent", Watched)
	Watched(nil, "UNIT_PET")
end

if ns.isHunter then
	T:Command("keys", "lay out your keys and macros, for every level", function(rest) K.Run(rest) end)
	T:Command("keys force", "lay out every key, even ones you kept or moved", function() K.Run("force") end)
end

end
T:With("ShyKeys", Build, function() if ns.isHunter then ns.SetupKeys() end end)
