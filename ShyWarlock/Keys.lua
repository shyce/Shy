-- A warlock's keys, laid out by Shy.Keys. One job a key. Each key is a macro that picks the spell by what you've
-- learned, so a spell lands on its key as you train it. key is the WASD key. asdf is the ASDF one, where S is
-- forward, F is back and the hand sits one key further right.
--
--   ns.Keys.Run()         lays them out and says what was done (/shy warlock keys)
--   ns.Keys.Run("force")  every key, even ones you kept or moved (/shy warlock keys force)
--   ns.Keys.List()        every key and what it does, as text

local ADDON, ns = ...
local T = ns.T

-- Without ShyKeys this class's keys, macros and buttons are left alone. Build runs once ShyKeys is here, as this
-- addon loads or when Key layout is turned on later (T:With).
local function Build()

local K = {}
ns.Keys = K

local SHOW = "#showtooltip"
-- Every attack on one enemy sends an idle demon, as the cast starts. The Wand always sends it to your target. Fear,
-- Banish, Death Coil and Bane of Havoc don't, because they go on an enemy the demon should leave alone. The key named
-- Talent doesn't, because it can be Soul Link, which is no attack.
local PET = Shy.Keys.PET

-- Affliction channels Wrack every pull after its dots, so Wrack takes R.
local SHADOWBURN = { name = "Shadowburn", what = "Shadowburn", SHOW, "/cast {17877}", PET }
local WRACK = { name = "Wrack", key = "R", asdf = "R", what = "Wrack", SHOW, "/cast {1316697}", PET }
local LINK = { name = "Soul Link", what = "Soul Link, kept on while your demon is out", SHOW, "/cast {19028}" }
-- Affliction's Shadow Bolt moves to Shift + R once Wrack takes R. Nightfall lights it there.
local SHADOW_BOLT = { name = "Bolt", role = "bolt", what = "Shadow Bolt", SHOW, "/cast {686}", PET }
local NIGHTFALL_BOLT = { name = "Bolt", role = "bolt", key = "SHIFT-R", asdf = "SHIFT-R", early = "R", asdfEarly = "R",
	what = "Shadow Bolt. On Shift + R once Wrack has R", SHOW, "/cast {686}", PET }
-- Only Destruction learns Incinerate. It takes R, and Shadow Bolt moves to Q for the Shadow damage Conflagrate
-- raises. Corruption sits on Q until then. Destruction rarely casts it, so it moves behind Shift.
local SHADOW_Q = { name = "Shadow Bolt", key = "Q", asdf = "Q", what = "Shadow Bolt, once Incinerate has R", SHOW, "/cast {686}", PET }
local CORRUPTION_LATE = { name = "Corruption", key = "SHIFT-Q", asdf = "SHIFT-T", early = "Q", asdfEarly = "Q",
	what = "Corruption. On Shift once Shadow Bolt has Q", SHOW, "/cast {172}", PET }
-- E holds each build's second spell. Demonology's is Searing Pain, for Demonic Brand. Immolate sits on E until
-- the build's second spell is learned, then moves to Shift + Q.
local SIPHON = { name = "Siphon Life", what = "Siphon Life", SHOW, "/cast {18265}", PET }
local SEARING = { name = "Searing Pain", what = "Searing Pain", SHOW, "/cast {5676}", PET }
local IMMOLATE = { name = "Immolate", what = "Immolate", SHOW, "/cast {348}", PET }
-- No Curse of Recklessness, because it makes the mob ignore your Fear.
local ELEMENTS = { name = "Curse", what = "Curse of the Elements. Curse of Weakness until 20",
	SHOW, "/cast [known:{440892}] {440892}; {702}", PET }
-- Amplify Curse takes no global cooldown, so the macro casts it first whenever it's ready. It has no room for PET: the
-- spell names nearly fill a macro's 255 characters.
local EXHAUSTION = { name = "Curse", what = "Curse of Exhaustion, made stronger by Amplify Curse when it's ready. Curse of Weakness until you have it",
	"#showtooltip [known:{18223}] {18223}; {702}", "/cast [known:{18288}] {18288}", "/cast [known:{18223}] {18223}; {702}" }
-- Destruction's Bane of Havoc takes Hellfire's key, beside Rain of Fire.
-- Destruction rarely presses Hellfire, so it moves to Mouse 5.
local HAVOC = { name = "Bane of Havoc", what = "Bane of Havoc, on a second mob", SHOW, "/cast {1225228}" }
local HELLFIRE = { name = "Hellfire", what = "Hellfire", SHOW, "/cast {1949}" }
local SUCCUBUS = { name = "Succubus", what = "Summon Succubus, with Fel Domination when you have it",
	"#showtooltip {712}", "/cast {18708}", "/cast {712}" }

-- Instants you cast on the run (Corruption, Agony, Life Tap) sit on Q, C and V, free while you hold forward.
-- Casts you stand still for take the rest. With ASDF, W and X are over the finger that holds forward.
local JOBS = {
	{ name = "Corruption", key = "Q", asdf = "Q", what = "Corruption",
		SHOW, "/cast {172}", PET, by = { destro = CORRUPTION_LATE } },
	{ name = "Immolate", key = "E", asdf = "E", what = "Immolate",
		SHOW, "/cast {348}", PET, by = { aff = SIPHON, demopvp = SIPHON, demo = SEARING } },
	{ name = "Bolt", role = "bolt", key = "R", asdf = "R", what = "Shadow Bolt. Incinerate if you have it",
		SHOW, "/cast [known:{412758}] {412758}; {686}", PET, by = { aff = NIGHTFALL_BOLT, demo = SHADOW_BOLT, demopvp = SHADOW_BOLT } },
	{ name = "Rain", key = "T", asdf = "T", what = "Rain of Fire",
		SHOW, "/cast {5740}" },
	-- Fear sits on F, beside the index finger, until Death Coil. It's listed before the Wand so it gets F at 8.
	-- With ASDF its final key is Z, since you stand still to cast it.
	{ name = "Fear", key = "G", asdf = "Z", early = "F", asdfEarly = "G", what = "Fear",
		SHOW, "/cast {5782}" },
	{ name = "Wand", role = "wand", key = "Z", asdf = "W", early = "F", what = "Shoot your wand, and your demon attacks",
		"#showtooltip {5019}", "/cast !{5019}", "/petattack" },
	{ name = "Drain Life", key = "X", asdf = "X", what = "Drain Life",
		SHOW, "/cast {689}", PET },
	-- With ASDF, Agony and Life Tap swap so Agony stays on the index finger.
	{ name = "Life Tap", key = "V", asdf = "C", what = "Life Tap",
		SHOW, "/cast {1454}" },
	{ name = "Agony", key = "C", asdf = "V", what = "Bane of Agony",
		SHOW, "/cast {980}", PET },
	{ name = "Drain Soul", key = "B", asdf = "B", what = "Drain Soul",
		SHOW, "/cast {1120}", PET },
	{ name = "Voidwalker", key = "2", asdf = "2", stay = true, what = "Summon Voidwalker, with Fel Domination when you have it",
		"#showtooltip {697}", "/cast {18708}", "/cast {697}" },
	{ name = "Healthstone", key = "BUTTON4", asdf = "BUTTON4", what = "Your healthstone. Makes one when you have none",
		supply = { "healthstone" }, "/cast {6201}" },
	-- The stop sits beside the index finger on F (G with ASDF). Mouse 5 is too far to reach in a hurry.
	{ name = "Stop", role = "stop", key = "F", asdf = "G", what = "Death Coil. Your Felhunter's Spell Lock while it is out",
		SHOW, "/cast [nopet:Felhunter] {6789}; [known:{6789}] {19244}" },
	{ name = "Funnel", key = "SHIFT-BUTTON4", asdf = "SHIFT-BUTTON4", what = "Health Funnel",
		SHOW, "/cast {755}" },
	{ name = "Banish", key = "SHIFT-BUTTON5", asdf = "SHIFT-BUTTON5", what = "Banish",
		SHOW, "/cast {710}" },
	-- The PvP build skips Demonic Sacrifice because Soul Link needs the demon.
	{ name = "Demonic", key = "BUTTON5", asdf = "BUTTON5", stay = true, what = "Demonic Sacrifice. Trades your demon for its buff",
		SHOW, "/cast {18788}", by = { aff = false, destro = HELLFIRE, demopvp = false } },
	{ name = "Wall", role = "wall", key = "4", asdf = "4", spare = "MULTIACTIONBAR4BUTTON4", what = "Your Voidwalker's Sacrifice shield while it's out, otherwise Shadow Ward",
		SHOW, "/cast [pet:Voidwalker] {7812}; [known:{6229}] {6229}; {7812}" },
	{ name = "Soulstone", key = "5", asdf = "5", spare = "MULTIACTIONBAR4BUTTON5", what = "Your soulstone, on a friend or you. Makes one when you have none",
		supply = { "soulstone" }, friend = true, "/cast {693}" },
	{ name = "Summon", key = "3", asdf = "3", stay = true, what = "Summon Felhunter, with Fel Domination when you have it. Succubus until 30",
		"#showtooltip [known:{691}] {691}; {712}", "/cast {18708}", "/cast [known:{691}] {691}; {712}", by = { demopvp = SUCCUBUS } },
	-- With ASDF, Shift + Q is for rare casts you stand for, like Hellfire. So this job takes Shift + T.
	{ name = "Searing Pain", key = "SHIFT-Q", asdf = "SHIFT-T", early = "E", asdfEarly = "E", what = "Searing Pain",
		SHOW, "/cast {5676}", PET, by = { aff = IMMOLATE, demo = IMMOLATE, demopvp = IMMOLATE, destro = SHADOW_Q } },
	{ name = "Burn", key = "SHIFT-E", asdf = "SHIFT-E", what = "Conflagrate if you have it, otherwise Soul Fire",
		SHOW, "/cast [known:{1293817}] {1293817}; {6353}", PET, by = { aff = false, demo = false, demopvp = false } },
	{ name = "Talent", key = "SHIFT-R", asdf = "SHIFT-R", what = "Shadowburn, Soul Link or Wrack: the talent you have",
		SHOW, "/cast [known:{17877}] {17877}; [known:{19028}] {19028}; {1316697}",
		by = { destro = SHADOWBURN, aff = WRACK, demo = LINK, demopvp = LINK } },
	{ name = "Hellfire", key = "SHIFT-T", asdf = "SHIFT-Q", what = "Hellfire",
		SHOW, "/cast {1949}", by = { aff = false, demopvp = false, destro = HAVOC } },
	-- An instant curse pulls whatever you target. It stays off Shift + a movement key, and stay keeps it off easy keys.
	{ name = "Curse", key = "SHIFT-F", asdf = "SHIFT-G", stay = true, what = "Curse of Weakness",
		SHOW, "/cast {702}", PET, by = { destro = ELEMENTS, demopvp = EXHAUSTION } },
	{ name = "Howl of Terror", key = "SHIFT-G", asdf = "SHIFT-W", what = "Howl of Terror",
		SHOW, "/cast {5484}" },
	-- Shift + a movement key holds only your armor, since a mistaken press does no harm.
	{ name = "Armor", role = "armor", key = "SHIFT-5", asdf = "SHIFT-5", stay = true, what = "Demon Armor. Demon Skin until 20",
		SHOW, "/cast [known:{706}] {706}; {687}" },
	-- stay keeps it off easy keys, because it sends your demon away.
	{ name = "Imp", key = "1", asdf = "1", what = "Summon Imp", stay = true,
		SHOW, "/cast {688}" },
}
-- Carried gets no stone, because your healthstone already has the thumb's key.
Shy.Keys.People(JOBS)   -- racials, on Shift + 1 and 2
Shy.Keys.Carried(JOBS, { drink = true, potion = Shy.Keys.MANA })
-- Shift + 6 to =, most used first. Only the PvP build gets Drain Mana, for healers. Felsteed is on your mount key.
Shy.Keys.Utility(JOBS, {
	{ name = "Unending Breath", spells = { 5697 } },
	{ name = "Curse of Tongues", spells = { 11719, 1714 } },
	{ name = "Drain Mana", spells = { 11704, 11703, 6226, 5138 }, by = { aff = false, demo = false, destro = false } },
	{ name = "Summoning", what = "Ritual of Summoning", spells = { 698 } },
	{ name = "Subjugate Demon", spells = { 11726, 11725, 1098 } },
	{ name = "Sense Demons", spells = { 5500 } },
	{ name = "Inferno", spells = { 1122 } },
})
Shy.Keys.Pages(JOBS, { down = "Armor",
	near = { "Wall", "Voidwalker", "Soulstone" },
	also = { "Summon", "Succubus", "Demonic", "Imp" },
	far = { "Banish", "Howl of Terror" } })
K.JOBS = JOBS

-- How to play by level and build. Each step names a job above, in the order you press them. single is one enemy,
-- cleave two to four close together.
local IMP = { "Imp", "out before you pull" }
local VOID = { "Voidwalker", "out before you pull" }
local SUCC = { "Succubus", "out before you pull" }
local SEND = { "Wand", "to send your demon" }
local SHARD = { "Drain Soul", "as it dies, for a shard" }
local TAP = { "Life Tap", "after the fight" }
local HURT = { "Drain Life", "when you're hurt" }
local WRONG = { "Stop", "when it goes wrong" }
local LOW = { "Funnel", "when your demon is low" }
local HARD = { "Curse", "on a hard hitter" }
local SHIELD = { "Wall", "when it's too many" }
local STONE = { "Healthstone", "under half health" }
local SPLIT = { "Fear", "on one it isn't holding" }
local RAIN = { "Rain", "on 3+ close together" }
local HOWL = { "Howl of Terror", "when they reach you" }
local NIGHTFALL = { "Bolt", "when it's lit" }
local SECOND = { "Bane of Havoc", "on the second one" }
local KEEP = "keep it up"

local PLAY = {
	{ from = 1, tip = "Open with Immolate and Corruption, then Shadow Bolt or your wand while your Imp helps. Rest when you're low.",
		single = { IMP, { "Immolate", "to open" }, { "Corruption" }, { "Agony" }, { "Bolt" }, { "Wand", "to finish it" }, TAP },
		cleave = { { "Corruption" }, { "Agony" }, { "Immolate" }, { "Fear", "on the second one" }, { "Wand" } } },
	{ from = 10, tip = "Send your Voidwalker in, put your damage over time on, then wand it down. Tap and eat between fights.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, HURT, SHARD, LOW, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, LOW, STONE } },
	{ from = 20, tip = "Your Voidwalker holds the mob while your damage over time and your wand do the work. Rain of Fire for packs.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt", "mana to spare" }, HARD, HURT, SHARD, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, LOW, STONE } },
	{ from = 30, tip = "Put your demon in front, everything on, and wand to finish. Hellfire only when your health can take it.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt", "mana to spare" }, HARD, HURT, SHARD, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, { "Hellfire", "with plenty of health" }, LOW, SHIELD } },
	{ from = 40, tip = "Howl of Terror gets you out of a bad pull, and Death Coil from 42. Otherwise fights go as before.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt", "mana to spare" }, HARD, HURT, WRONG, LOW, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, HOWL, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 50, tip = "You can take two at once. Dot both, Fear one, and keep your demon healed.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt", "mana to spare" }, HARD, HURT, WRONG, LOW, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, HOWL, RAIN, LOW, STONE, SHIELD } },

	-- Affliction. Corruption is instant from 14, Nightfall at 26, Siphon Life at 30, Wrack at 40.
	{ from = 20, build = "aff", tip = "Corruption is instant now. Put your dots on, let Drain Life heal you, and wand to save mana.",
		single = { VOID, SEND, { "Corruption" }, { "Agony" }, { "Immolate", "mana to spare" }, HARD, HURT, NIGHTFALL, SHARD, TAP },
		cleave = { { "Corruption" }, { "Agony" }, SPLIT, HURT, RAIN, LOW, SHIELD } },
	{ from = 30, build = "aff", tip = "Three dots on every mob, then Drain Life through the fight. You'll rarely need to eat.",
		single = { VOID, SEND, { "Corruption" }, { "Agony" }, { "Siphon Life", KEEP }, HARD, HURT, NIGHTFALL, SHARD, TAP },
		cleave = { { "Corruption" }, { "Agony" }, { "Siphon Life" }, SPLIT, HURT, RAIN, SHIELD } },
	{ from = 40, build = "aff", tip = "Dot up, then channel Wrack to speed your dots along. Howl and Death Coil (from 42) save a bad pull.",
		single = { VOID, SEND, { "Corruption" }, { "Agony" }, { "Siphon Life", KEEP }, { "Wrack", "with all your dots on" }, HURT, NIGHTFALL, WRONG, SHARD, TAP },
		cleave = { { "Corruption" }, { "Agony" }, { "Siphon Life" }, HOWL, SPLIT, HURT, RAIN, SHIELD } },
	{ from = 50, build = "aff", tip = "Take two or three at once. Dot them all, Fear one, and Drain Life through the rest.",
		single = { VOID, SEND, { "Corruption" }, { "Agony" }, { "Siphon Life", KEEP }, { "Wrack", "with all your dots on" }, HURT, NIGHTFALL, WRONG, SHARD, TAP },
		cleave = { { "Corruption" }, { "Agony" }, { "Siphon Life" }, SPLIT, HOWL, HURT, RAIN, LOW, SHIELD } },

	-- Demonology. Soul Link at 30, Demonic Pact at 40, instant Corruption from the mid 40s.
	{ from = 20, build = "demo", tip = "Your Voidwalker tanks and takes the hits. Add your dots and Searing Pain, and heal it when it's low.",
		single = { VOID, SEND, { "Agony" }, { "Corruption" }, { "Bolt" }, { "Searing Pain", "once it holds the mob" }, HARD, HURT, LOW, SHARD, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 30, build = "demo", tip = "Turn Soul Link on and leave it. Your demon takes part of every hit, so keep it healed.",
		single = { VOID, { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, { "Bolt" }, { "Searing Pain", "once it holds the mob" }, HARD, HURT, LOW, SHARD, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, { "Hellfire", "with plenty of health" }, LOW, SHIELD } },
	{ from = 40, build = "demo", tip = "Give up your Imp for its buff and fight beside your Voidwalker. From 42, Death Coil whatever gets loose.",
		single = { { "Imp", "then give it up" }, { "Demonic", "your Imp, each half hour" }, VOID, { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, { "Bolt" }, { "Searing Pain", "once it holds the mob" }, HURT, WRONG, LOW, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, HOWL, SPLIT, RAIN, { "Hellfire", "with plenty of health" }, LOW, SHIELD } },
	{ from = 50, build = "demo", tip = "Corruption is instant now too, so put your dots on a whole pack while your demon holds it.",
		single = { { "Imp", "then give it up" }, { "Demonic", "your Imp, each half hour" }, VOID, { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, { "Bolt" }, { "Searing Pain", "once it holds the mob" }, HURT, WRONG, LOW, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, HOWL, SPLIT, RAIN, { "Hellfire", "with plenty of health" }, LOW, SHIELD } },

	-- Destruction. Shadowburn at 20, Conflagrate at 25, Bane of Havoc at 30, Incinerate at 40.
	{ from = 20, build = "destro", tip = "Send the Voidwalker first, then Immolate and Shadow Bolts. Shadowburn finishes it and gives you a shard.",
		single = { VOID, SEND, { "Immolate", "to open" }, { "Bolt" }, { "Shadowburn", "to finish it" }, { "Agony" }, { "Curse", "on a tough one" }, HURT, TAP },
		cleave = { SEND, { "Immolate" }, { "Corruption" }, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 25, build = "destro", tip = "Immolate, then Conflagrate to burst it. Shadow Bolts in between, and Shadowburn to finish.",
		single = { VOID, SEND, { "Immolate", "to open" }, { "Burn", "while Immolate is on" }, { "Bolt" }, { "Shadowburn", "to finish it" }, { "Agony" }, { "Curse", "on a tough one" }, HURT, TAP },
		cleave = { SEND, { "Immolate" }, { "Corruption" }, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 30, build = "destro", tip = "Put Bane of Havoc on a second mob. It takes a share of every hit you land. Let your demon go first, and Life Tap often.",
		single = { VOID, SEND, { "Immolate", "to open" }, { "Burn", "while Immolate is on" }, { "Bolt" }, { "Shadowburn", "to finish it" }, { "Agony" }, { "Curse", "on a tough one" }, HURT, LOW, TAP },
		cleave = { SEND, SECOND, { "Immolate" }, SPLIT, RAIN, { "Hellfire", "with plenty of health" }, LOW, SHIELD } },
	{ from = 40, build = "destro", tip = "Incinerate hits harder on a burning target, Shadow Bolt after a Conflagrate. Keep Immolate on.",
		single = { VOID, SEND, { "Immolate", KEEP }, { "Burn", "when it's ready" }, { "Shadow Bolt", "after Conflagrate" }, { "Bolt" }, { "Shadowburn", "to finish it" }, HURT, WRONG, LOW, TAP },
		cleave = { SEND, SECOND, { "Immolate" }, HOWL, RAIN, { "Hellfire", "with plenty of health" }, SPLIT, SHIELD } },
	{ from = 50, build = "destro", tip = "Open from range and burn it down fast. Death Coil and Howl anything that reaches you.",
		single = { VOID, SEND, { "Immolate", KEEP }, { "Burn", "when it's ready" }, { "Shadow Bolt", "after Conflagrate" }, { "Bolt" }, { "Shadowburn", "to finish it" }, { "Corruption" }, HURT, WRONG, LOW, TAP },
		cleave = { SEND, SECOND, { "Immolate" }, HOWL, RAIN, { "Hellfire", "with plenty of health" }, SPLIT, LOW, SHIELD } },

	-- Soul Link PvP. Soul Link at 30, instant Corruption in the 40s, Amplify Curse at 41 on the curse's key,
	-- Curse of Exhaustion at 46, Siphon Life at 54.
	{ from = 20, build = "demopvp", tip = "Your demon is tough and comes back fast. Put your dots on and let it take the hits.",
		single = { SUCC, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt" }, HARD, HURT, LOW, SHARD, TAP },
		cleave = { SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 30, build = "demopvp", tip = "Turn Soul Link on and leave it. Your demon takes part of every hit, so keep it healed.",
		single = { SUCC, { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, { "Immolate" }, { "Bolt" }, HARD, HURT, LOW, SHARD, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Agony" }, { "Corruption" }, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 40, build = "demopvp", tip = "Corruption turns instant over these levels. Your curse is amplified from 41. Howl and Death Coil keep anything off you.",
		single = { SUCC, { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, { "Immolate" }, { "Bolt" }, { "Curse", "amplified, on a hard hitter" }, HURT, WRONG, LOW, SHARD, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, HOWL, SPLIT, RAIN, LOW, SHIELD } },
	{ from = 50, build = "demopvp", tip = "Your dots now and then light up Shadow Bolt. Cast it then, and let your demon hold the rest.",
		single = { SUCC, { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, { "Siphon Life", KEEP }, { "Immolate", "until Siphon Life" }, { "Curse", "amplified, on one that runs" }, NIGHTFALL, HURT, WRONG, LOW, SHARD, TAP },
		cleave = { { "Soul Link", KEEP }, SEND, { "Corruption" }, { "Agony" }, HOWL, SPLIT, RAIN, LOW, SHIELD } },
}
K.PLAY = PLAY

local OPTS = {
	knows = 686,                             -- Shadow Bolt, which every warlock has from level 1
	build = Shy.Keys.Build,
	play = PLAY,
}
K.OPTS = OPTS

function K.Apply()
	if not ns.isWarlock then return nil, "class" end
	return Shy.Keys.Apply(T, JOBS, OPTS)
end

function K.Run(typed)
	if not ns.isWarlock then
		T:Print("these keys are for warlocks only.")
		return
	end
	Shy.Keys.Run(T, JOBS, OPTS, nil, typed)
end

function K.List()
	return Shy.Keys.List(JOBS, OPTS, T) .. "\n\nYour attacks send your demon in when it has nothing to fight. Your wand always sends it to your target."
		.. "\n\nEach stone key uses the stone you carry. It makes one when you have none."
end

function ns.SetupKeys()
	Shy.Keys.Watch(T, JOBS, OPTS)
end

if ns.isWarlock then
	T:Command("keys", "lay out your keys and macros, for every level", function(rest) K.Run(rest) end)
	T:Command("keys force", "lay out every key, even ones you kept or moved", function() K.Run("force") end)
end

end
T:With("ShyKeys", Build, function() if ns.isWarlock then ns.SetupKeys() end end)
