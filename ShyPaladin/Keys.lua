-- A paladin's keys, laid out by Shy.Keys. One job a key. Each key is a macro that picks the spell by what you've
-- learned, so a spell lands on its key as you train it.
--
--   ns.Keys.Run()         lays them out and says what was done (/shy paladin keys)
--   ns.Keys.Run("force")  every key, even ones you kept or moved (/shy paladin keys force)
--   ns.Keys.List()        every key and what it does, as text
--
-- With ASDF, what WASD has on F goes on G, and what it has on G goes on W.

local ADDON, ns = ...
local T = ns.T

-- Without ShyKeys this class's keys, macros and buttons are left alone. Build runs once ShyKeys is here, as this
-- addon loads or when Key layout is turned on later (T:With).
local function Build()

local K = {}

-- The aura to keep on (OPTS.keep) is the first one in its list that you have.
local RET_AURA = { 7294, 465 }   -- Retribution Aura, Devotion Aura
local DEVOTION_AURA = { 465 }
local HOLY_AURA = { 19746, 465 }   -- Concentration Aura, Devotion Aura
local RETRIBUTION_AURA = { 7294 }
local CONCENTRATION_AURA = { 19746 }
ns.Keys = K

local SHOW, ATTACK = "#showtooltip", "/startattack"
local FRIEND, Grows = Shy.Keys.FRIEND, Shy.Keys.Grows

-- Retribution and Holy get Repentance on the shield's key.
local REPENT = { name = "Repentance", what = "Repentance", SHOW, "/cast {20066}" }
-- Protection and Holy get Holy Light on V. The others have it on Shift + E.
local HOLY_LIGHT = { name = "Holy Light", what = "Holy Light", SHOW, "/cast " .. FRIEND .. " {635}" }
local SWIFT = { name = "Swift Judgement", what = "Swift Judgement, on the enemy under your mouse, or your target",
	SHOW, ATTACK, "/cast [@mouseover,harm,nodead][] {1310994}" }
-- Holy and Retribution PvP share Divine Favor's key, Shift + Mouse 4.
local FAVOR = { name = "Favor", what = "Divine Favor", SHOW, "/cast {20216}" }
-- Holy's ward for the tank before a big pull. It takes Seal of the Crusader's key.
local VIGIL = { name = "Vigil", what = "Light's Vigil, on the friend under your mouse, or your target, or you",
	SHOW, "/cast " .. FRIEND .. " {1310911}" }
-- Not Seal of Fury here. Judging it taunts and would pull the enemy off your tank. Protection keeps it for that.
local SEAL = { name = "Seal", what = "Your seal: Seal of Righteousness. Seal of Command if you have it",
	SHOW, "/cast [known:{20375}] {20375}; {21084}" }
local FURY = { name = "Seal", what = "Your seal: Seal of Fury. Its Judgement taunts. Seal of Righteousness until 10",
	SHOW, "/cast [known:{1311649}] {1311649}; {21084}" }
-- Holy heals first, so the quick heal sits on Q and the seal on the thumb. Holy Shock never goes on a mouse
-- button, because a click nudges the pointer off the frame you aimed at.
-- With ASDF the stop has G, so Holy Shock is on T and Consecration on W.
local HEAL = { name = "Heal", role = "heal", what = "Flash of Light. Holy Light until 20",
	SHOW, Grows(19750, 635) }
local SHOCK = { name = "Holy Shock", asdf = "T", what = "Holy Shock, on the friend under your mouse, or your enemy",
	SHOW, "/cast [@mouseover,help,nodead][] {1311606}" }
local CONSECRATE = { name = "Consecration", asdf = "W", what = "Consecration", SHOW, "/cast {26573}" }
-- The Oath lasts an hour, so it sits with your other upkeep.
local OATH = { name = "Oath", what = "Oath of Light, on the friend under your mouse or your target",
	"#showtooltip {1328548}", "/cast [@mouseover,help,nodead][help,nodead] {1328548}" }
-- Hammer of the Righteous hits four and shares Holy Strike's cooldown. It's the strike for a pack.
local HAMMER = { name = "Righteous Hammer", what = "Hammer of the Righteous", SHOW, ATTACK, "/cast {407632}" }

-- A key that casts several spells as you level is named for what they share (Blessing, Heal, Cure). Keys every
-- class has use the same name (Stop, Wall, Raise, Strike).
local JOBS = {
	{ name = "Seal", key = "Q", asdf = "Q", what = "Your seal: Seal of Righteousness. Seal of Command if you have it",
		SHOW, "/cast [known:{20375}] {20375}; {21084}", by = { prot = FURY, holy = HEAL } },
	{ name = "Judgement", key = "E", asdf = "E", what = "Judgement",
		SHOW, ATTACK, "/cast {20271}" },
	{ name = "Strike", role = "strike", key = "R", asdf = "R", what = "Holy Strike",
		SHOW, ATTACK, "/cast {679}" },
	{ name = "Consecration", key = "T", asdf = "T", what = "Consecration",
		SHOW, "/cast {26573}", by = { holy = CONSECRATE } },
	{ name = "Heal", role = "heal", key = "G", asdf = "W", early = "F", asdfEarly = "G", what = "Flash of Light. Holy Light until 20",
		SHOW, Grows(19750, 635), by = { holy = SHOCK } },
	{ name = "Exorcism", key = "Z", asdf = "Z", what = "Exorcism",
		SHOW, "/cast {879}" },
	-- Its hits can stun a player. A tank stays in Seal of Fury, so Protection and Holy get Holy Light here.
	{ name = "Justice", key = "V", asdf = "V", what = "Seal of Justice: judge it so a runner can't get away",
		SHOW, "/cast {20164}", by = { prot = HOLY_LIGHT, holy = HOLY_LIGHT } },
	-- Judged first on a long fight, so the enemy takes more Holy damage. A tank gets Hammer of the Righteous here and
	-- a healer Light's Vigil.
	{ name = "Crusader", key = "X", asdf = "X", what = "Seal of the Crusader",
		SHOW, "/cast {21082}", by = { prot = HAMMER, holy = VIGIL } },
	{ name = "Cure", role = "cure", key = "C", asdf = "C", what = "Cleanse. Purify until 42",
		SHOW, Grows(4987, 1152) },
	{ name = "Blessing", key = "SHIFT-4", asdf = "SHIFT-4", stay = true, what = "Blessing of Kings. Blessing of Might until 20",
		SHOW, Grows(20217, 19740) },
	-- Righteous Fury only adds threat, so damage dealers never get it.
	{ name = "Righteous Fury", key = "SHIFT-5", asdf = "SHIFT-5", stay = true, what = "Righteous Fury",
		SHOW, "/cast {25780}", by = { ret = false, retpvp = false, holy = OATH } },
	-- The stop is on F (G with ASDF), beside the index finger. Mouse 5 is too far to reach in a hurry.
	{ name = "Holy Shield", key = "BUTTON4", asdf = "BUTTON4", what = "Holy Shield",
		SHOW, "/cast {20925}", by = { ret = REPENT, retpvp = REPENT, holy = SEAL } },
	{ name = "Stop", role = "stop", key = "F", asdf = "G", what = "Hammer of Justice",
		SHOW, "/cast {853}" },
	-- Other jobs use only the thumb key until its spell is learned. Templar's Bulwark comes before the wall because
	-- it's a tank's answer to a hard hit, and Divine Protection isn't.
	{ name = "Bulwark", key = "SHIFT-BUTTON4", asdf = "SHIFT-BUTTON4", early = "BUTTON4", asdfEarly = "BUTTON4", stay = true, what = "Templar's Bulwark",
		SHOW, "/cast {1311015}",
		by = { ret = false, retpvp = FAVOR, holy = FAVOR } },
	-- The wall sits on the thumb until the thumb has a spell, then on 4 for good.
	{ name = "Wall", role = "wall", key = "4", asdf = "4", early = "BUTTON4", asdfEarly = "BUTTON4", stay = true, spare = "MULTIACTIONBAR4BUTTON4",
		what = "Divine Shield. Divine Protection until 34", SHOW, "/cast [known:{642}] {642}; {498}" },
	-- Kept behind Shift because a slip drains all your mana.
	{ name = "Hands", key = "SHIFT-G", asdf = "SHIFT-W", stay = true, what = "Lay on Hands",
		SHOW, "/cast " .. FRIEND .. " {633}" },
	-- Kept off easy keys. Cast on yourself by accident, it stops your attacks and blocks Divine Shield.
	{ name = "Protection", key = "SHIFT-T", asdf = "SHIFT-T", stay = true, what = "Blessing of Protection",
		SHOW, "/cast " .. FRIEND .. " {1022}" },
	-- Pressed out of combat, so none of these ever stand in on an easy key.
	{ name = "Raise", role = "raise", key = "5", asdf = "5", stay = true, spare = "MULTIACTIONBAR4BUTTON5", what = "Redemption, on the dead friend under your mouse or your target, or the one you click next",
		"#showtooltip {7328}", "/cast " .. Shy.Keys.DEAD .. " {7328}" },
	-- Shift + D is the side step's key. A blessing does no harm if you hit it by accident.
	{ name = "Wisdom", key = "SHIFT-D", asdf = "SHIFT-D", stay = true, what = "Blessing of Wisdom",
		SHOW, "/cast " .. FRIEND .. " {19742}" },
	{ name = "Freedom", key = "SHIFT-F", asdf = "SHIFT-G", stay = true, what = "Blessing of Freedom",
		SHOW, "/cast " .. FRIEND .. " {1044}" },
	{ name = "Might", key = "SHIFT-A", asdf = "SHIFT-A", stay = true, what = "Blessing of Might",
		SHOW, "/cast " .. FRIEND .. " {19740}" },
	-- Shift keys hold each key's rarer partner from the day it comes, so nothing hops onto a waiting key.
	-- Holy Light waits for Flash of Light to take G at 20. Until then the heal on G is Holy Light.
	-- A tank gets Swift Judgement here, a second Judgement on a separate cooldown that taunts in Seal of Fury.
	{ name = "Holy Light", key = "SHIFT-E", asdf = "SHIFT-E", stay = true, what = "Holy Light",
		SHOW, "/cast " .. FRIEND .. " {635}", by = { prot = SWIFT, holy = false } },
	-- Judging Seal of Wisdom doesn't taunt, so a tank can use it too. It's the seal Unsealed Wrath swaps to.
	{ name = "Wisdom Seal", key = "SHIFT-Q", asdf = "SHIFT-Q", stay = true, what = "Seal of Wisdom",
		SHOW, "/cast {20166}" },
	{ name = "Hammer of Wrath", key = "SHIFT-R", asdf = "SHIFT-R", stay = true, what = "Hammer of Wrath",
		SHOW, ATTACK, "/cast {24275}" },
	{ name = "Holy Wrath", key = "B", asdf = "B", what = "Holy Wrath",
		SHOW, "/cast {2812}" },
}
-- Racials go on Shift + 1 and 2. What your bags hold goes on Shift and the bottom row.
Shy.Keys.People(JOBS)
Shy.Keys.Carried(JOBS, { drink = true, stone = true, potion = Shy.Keys.MANA })
-- Shift + 6 to =, each on the first free key. What saves a friend comes before what you seldom need.
-- A tank gets no Seal of Light because it stays in Seal of Fury.
Shy.Keys.Utility(JOBS, {
	{ name = "Turn Undead", spells = { 10326, 5627, 2878 } },
	{ name = "Sacrifice", what = "Blessing of Sacrifice", spells = { 20729, 6940 } },
	{ name = "Intervention", what = "Divine Intervention", spells = { 19752 } },
	{ name = "Seal of Light", spells = { 20349, 20348, 20347, 20165 }, by = { prot = false } },
	{ name = "Sense Undead", spells = { 5502 } },
})
-- 1 2 3 follow the game's aura bar, the same in every build. Each is on the left flyout.
do
	local devotion = { name = "Devotion", what = "Devotion Aura", unpack(DEVOTION_AURA) }
	local retribution = { name = "Retribution", what = "Retribution Aura", unpack(RETRIBUTION_AURA) }
	local concentration = { name = "Concentration", what = "Concentration Aura", unpack(CONCENTRATION_AURA) }
	Shy.Keys.Stays(JOBS, { plain = { devotion, retribution, concentration } })
end
Shy.Keys.Pages(JOBS, { down = "Blessing",
	near = { "Wall", "Raise", "Righteous Fury", "Oath" },
	also = { "Might" },
	far = { "Holy Wrath", "Wisdom" } })
K.JOBS = JOBS

-- The plain brackets are Retribution's, and anyone's without a build. Protection and Holy start where their talents
-- change a fight.
local PLAY = {
	{ from = 1, tip = "Seal up before you pull. Judge the seal onto the enemy, then Holy Strike whenever it's ready.",
		single = { { "Seal", "before you pull" }, { "Judgement" }, { "Strike" }, { "Heal", "under half health" } },
		cleave = { { "Seal", "before you pull" }, { "Strike" }, { "Judgement" }, { "Heal", "under half health" } } },
	{ from = 10, tip = "Fights are slow and you rest often. Stun a caster or a runner, and eat between pulls.",
		single = { { "Seal", "keep it up" }, { "Judgement" }, { "Strike" }, { "Stop", "to stop a cast or a runner" },
			{ "Heal", "under half health" }, { "Hands", "about to die" } },
		cleave = { { "Seal", "keep it up" }, { "Strike" }, { "Judgement" }, { "Stop", "on the hardest hitter" },
			{ "Heal", "under half health" }, { "Hands", "about to die" } } },
	{ from = 20, tip = "Open with Exorcism on undead and demons, and keep Consecration for packs. It eats your mana.",
		single = { { "Crusader", "on an elite: judge it first" }, { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Justice", "on a runner" }, { "Heal", "under half health" }, { "Hands", "about to die" } },
		cleave = { { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" }, { "Strike" }, { "Judgement" },
			{ "Stop", "on the hardest hitter" }, { "Heal", "under half health" }, { "Hands", "about to die" } } },
	{ from = 30, tip = "You kill quickly now. With two on you, Repentance takes one out while you finish the other.",
		single = { { "Crusader", "on an elite: judge it first" }, { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Justice", "on a runner" }, { "Heal", "under half health" }, { "Hands", "about to die" } },
		cleave = { { "Repentance", "on the second one" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" },
			{ "Strike" }, { "Judgement" }, { "Stop", "on the hardest hitter" }, { "Heal", "under half health" }, { "Hands", "about to die" } } },
	{ from = 40, tip = "With Unsealed Wrath, swing three times in Command, then once in Wisdom. It pays you mana too.",
		single = { { "Crusader", "on an elite: judge it first" }, { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Hammer of Wrath", "under 20% health" }, { "Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Justice", "on a runner" },
			{ "Heal", "under half health" }, { "Wisdom Seal", "one swing in four" } },
		cleave = { { "Repentance", "on the second one" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" },
			{ "Strike" }, { "Judgement" }, { "Hammer of Wrath", "under 20% health" }, { "Wall", "when it goes wrong" }, { "Hands", "about to die" } } },
	{ from = 50, tip = "Undead and demons fall in packs to Holy Wrath. Everything else goes down one at a time.",
		single = { { "Crusader", "on an elite: judge it first" }, { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Hammer of Wrath", "under 20% health" }, { "Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Justice", "on a runner" },
			{ "Heal", "under half health" }, { "Wisdom Seal", "one swing in four" } },
		cleave = { { "Holy Wrath", "on undead or demons" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" },
			{ "Strike" }, { "Judgement" }, { "Hammer of Wrath", "under 20% health" }, { "Wall", "when it goes wrong" }, { "Hands", "about to die" } } },

	{ from = 10, build = "prot", tip = "Keep Righteous Fury on. Judging Seal of Fury taunts, so judge whatever turns away from you.",
		single = { { "Righteous Fury", "keep it up" }, { "Seal", "keep it up" }, { "Judgement" }, { "Strike" },
			{ "Stop", "to stop a cast" }, { "Heal", "under half health" }, { "Hands", "about to die" } },
		cleave = { { "Righteous Fury", "keep it up" }, { "Seal", "keep it up" }, { "Judgement", "on one that leaves you" }, { "Strike" },
			{ "Stop", "on the hardest hitter" }, { "Heal", "under half health" }, { "Hands", "about to die" } } },
	{ from = 20, build = "prot", tip = "Consecration lets you pull a pack. Drop it first so they all come to you.",
		single = { { "Righteous Fury", "keep it up" }, { "Seal", "keep it up" }, { "Exorcism", "on undead or demons" }, { "Judgement" },
			{ "Swift Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Bulwark", "when you're hit hard" }, { "Heal", "under half health" } },
		cleave = { { "Righteous Fury", "keep it up" }, { "Consecration", "first, under the pack" }, { "Seal", "keep it up" }, { "Judgement" },
			{ "Swift Judgement", "on one that leaves you" }, { "Strike" }, { "Bulwark", "when you're hit hard" }, { "Heal", "under half health" } } },
	{ from = 30, build = "prot", tip = "Keep Holy Shield up while they hit you. Every block hits back and holds them on you.",
		single = { { "Holy Shield", "keep it up" }, { "Seal", "keep it up" }, { "Exorcism", "on undead or demons" }, { "Judgement" },
			{ "Swift Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Bulwark", "when you're hit hard" }, { "Heal", "under half health" } },
		cleave = { { "Righteous Fury", "keep it up" }, { "Consecration", "first, under the pack" }, { "Holy Shield", "keep it up" }, { "Seal", "keep it up" },
			{ "Judgement" }, { "Swift Judgement", "on one that leaves you" }, { "Strike" }, { "Bulwark", "when you're hit hard" } } },
	{ from = 40, build = "prot", tip = "Pull two packs if your mana holds. Divine Shield gets you out when a pull goes wrong.",
		single = { { "Holy Shield", "keep it up" }, { "Seal", "keep it up" }, { "Exorcism", "on undead or demons" }, { "Judgement" },
			{ "Swift Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Bulwark", "when you're hit hard" }, { "Heal", "under half health" },
			{ "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Righteous Fury", "keep it up" }, { "Consecration", "first, under the pack" }, { "Righteous Hammer", "on 3+, for Holy Strike" },
			{ "Holy Shield", "keep it up" }, { "Seal", "keep it up" },
			{ "Judgement" }, { "Swift Judgement", "on one that leaves you" }, { "Strike" }, { "Bulwark", "when you're hit hard" },
			{ "Wall", "when it goes wrong" } } },
	{ from = 50, build = "prot", tip = "Packs of undead and demons are yours. Consecration, Holy Wrath, and Holy Shield up.",
		single = { { "Holy Shield", "keep it up" }, { "Seal", "keep it up" }, { "Exorcism", "on undead or demons" },
			{ "Hammer of Wrath", "under 20% health" }, { "Judgement" }, { "Swift Judgement" }, { "Strike" }, { "Stop", "to stop a cast" },
			{ "Bulwark", "when you're hit hard" }, { "Heal", "under half health" }, { "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Righteous Fury", "keep it up" }, { "Consecration", "first, under the pack" }, { "Righteous Hammer", "on 3+, for Holy Strike" },
			{ "Holy Wrath", "on undead or demons" },
			{ "Holy Shield", "keep it up" }, { "Seal", "keep it up" }, { "Judgement" }, { "Swift Judgement", "on one that leaves you" },
			{ "Strike" }, { "Bulwark", "when you're hit hard" }, { "Wall", "when it goes wrong" } } },

	{ from = 30, build = "retpvp", tip = "Against players, Repentance takes one out of the fight. Seal of Justice's hits can stun them.",
		single = { { "Crusader", "on an elite: judge it first" }, { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Judgement" }, { "Strike" }, { "Justice", "for stuns on a player" }, { "Stop", "to stop a heal" }, { "Heal", "under half health" },
			{ "Hands", "about to die" } },
		cleave = { { "Repentance", "on the second one" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" },
			{ "Strike" }, { "Judgement" }, { "Stop", "on the hardest hitter" }, { "Heal", "under half health" }, { "Hands", "about to die" } } },
	{ from = 40, build = "retpvp", tip = "Swap to Seal of Wisdom when your mana runs low. Divine Shield gets you out when a fight goes wrong.",
		single = { { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" }, { "Hammer of Wrath", "under 20% health" },
			{ "Judgement" }, { "Strike" }, { "Justice", "for stuns on a player" }, { "Stop", "to stop a heal" }, { "Heal", "under half health" },
			{ "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Repentance", "on the second one" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" },
			{ "Strike" }, { "Judgement" }, { "Hammer of Wrath", "under 20% health" }, { "Wall", "when it goes wrong" }, { "Hands", "about to die" } } },
	{ from = 50, build = "retpvp", tip = "Undead and demons fall in packs to Holy Wrath. Against a player, Seal of Justice stuns.",
		single = { { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" }, { "Hammer of Wrath", "under 20% health" },
			{ "Judgement" }, { "Strike" }, { "Justice", "for stuns on a player" }, { "Stop", "to stop a heal" }, { "Heal", "under half health" },
			{ "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Repentance", "on the second one" }, { "Holy Wrath", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Consecration", "on 3+ enemies" }, { "Strike" }, { "Judgement" }, { "Hammer of Wrath", "under 20% health" },
			{ "Wall", "when it goes wrong" }, { "Hands", "about to die" } } },
	{ from = 55, build = "retpvp", tip = "Divine Favor before a heal makes it land big. Save it for when they have you low.",
		single = { { "Exorcism", "on undead or demons" }, { "Seal", "keep it up" }, { "Hammer of Wrath", "under 20% health" },
			{ "Judgement" }, { "Strike" }, { "Justice", "for stuns on a player" }, { "Stop", "to stop a heal" },
			{ "Favor", "before a heal" }, { "Heal", "under half health" }, { "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Repentance", "on the second one" }, { "Holy Wrath", "on undead or demons" }, { "Seal", "keep it up" },
			{ "Consecration", "on 3+ enemies" }, { "Strike" }, { "Judgement" }, { "Hammer of Wrath", "under 20% health" },
			{ "Wall", "when it goes wrong" }, { "Favor", "before a heal" }, { "Hands", "about to die" } } },

	{ from = 20, build = "holy", tip = "You kill slowly alone, so pull one at a time. In a group, swear your Oath on the tank.",
		single = { { "Seal", "keep it up" }, { "Exorcism", "on undead or demons" }, { "Judgement" }, { "Strike" },
			{ "Stop", "to stop a cast" }, { "Heal", "under half health" }, { "Favor", "for a big heal" }, { "Hands", "about to die" } },
		cleave = { { "Oath", "on your tank, once" }, { "Seal", "keep it up" }, { "Consecration", "on 3+ enemies" }, { "Strike" },
			{ "Judgement" }, { "Heal", "under half health" }, { "Holy Light", "when you can stand still" } } },
	{ from = 30, build = "holy", tip = "Holy Shock hits or heals at once. Hit with it alone. Save it for a sudden drop in a group.",
		single = { { "Seal", "keep it up" }, { "Holy Shock", "on the enemy, or on you" }, { "Exorcism", "on undead or demons" }, { "Judgement" },
			{ "Strike" }, { "Stop", "to stop a cast" }, { "Heal", "under half health" }, { "Favor", "for a big heal" } },
		cleave = { { "Oath", "on your tank, once" }, { "Holy Shock", "on whoever drops fast" }, { "Heal", "on small hits" },
			{ "Holy Light", "on big hits" }, { "Cure", "on a poison or disease" }, { "Hands", "on one about to die" }, { "Consecration", "on 3+ enemies" } } },
	{ from = 40, build = "holy", tip = "Light's Vigil on the tank before a big pull turns your next Holy Shock into a group heal.",
		single = { { "Seal", "keep it up" }, { "Holy Shock", "on the enemy, or on you" }, { "Exorcism", "on undead or demons" }, { "Judgement" },
			{ "Strike" }, { "Stop", "to stop a cast" }, { "Heal", "under half health" }, { "Favor", "for a big heal" },
			{ "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Vigil", "before a big pull" }, { "Oath", "on your tank, once" }, { "Holy Shock", "on whoever drops fast" },
			{ "Heal", "on small hits" }, { "Holy Light", "on big hits" }, { "Cure", "on a poison or disease" }, { "Hands", "on one about to die" },
			{ "Wall", "when they turn on you" } } },
	{ from = 50, build = "holy", tip = "Keep your mana for the group's heals. Holy Wrath stuns a pack of undead or demons that comes for you.",
		single = { { "Seal", "keep it up" }, { "Holy Shock", "on the enemy, or on you" }, { "Exorcism", "on undead or demons" },
			{ "Hammer of Wrath", "under 20% health" }, { "Judgement" }, { "Strike" }, { "Stop", "to stop a cast" }, { "Heal", "under half health" },
			{ "Favor", "for a big heal" }, { "Wisdom Seal", "when your mana runs low" } },
		cleave = { { "Vigil", "before a big pull" }, { "Oath", "on your tank, once" }, { "Holy Shock", "on whoever drops fast" },
			{ "Heal", "on small hits" }, { "Holy Light", "on big hits" }, { "Cure", "on a poison or disease" },
			{ "Holy Wrath", "on undead or demons" }, { "Hands", "on one about to die" }, { "Wall", "when they turn on you" } } },
}
K.PLAY = PLAY

local OPTS = {
	knows = 21084,                           -- Seal of Righteousness, a paladin's from level 1
	stances = "Devotion, Retribution and Concentration Aura",
	keep = { plain = RET_AURA, ret = RET_AURA, retpvp = RET_AURA, prot = DEVOTION_AURA, holy = HOLY_AURA },
	keeps = "aura",
	build = Shy.Keys.Build,
	play = PLAY,
}
K.OPTS = OPTS

function K.Apply()
	if not ns.isPaladin then return nil, "class" end
	return Shy.Keys.Apply(T, JOBS, OPTS)
end

function K.Run(typed)
	if not ns.isPaladin then
		T:Print("these keys are for paladins only.")
		return
	end
	Shy.Keys.Run(T, JOBS, OPTS, nil, typed)
end

function K.List()
	return Shy.Keys.List(JOBS, OPTS, T) .. "\n\nA heal or a blessing goes to the friend under your mouse, or your target, or you."
end

function ns.SetupKeys()
	Shy.Keys.Watch(T, JOBS, OPTS)
end

if ns.isPaladin then
	T:Command("keys", "lay out your keys and macros, for every level", function(rest) K.Run(rest) end)
	T:Command("keys force", "lay out every key, even ones you kept or moved", function() K.Run("force") end)
end

end
T:With("ShyKeys", Build, function() if ns.isPaladin then ns.SetupKeys() end end)
