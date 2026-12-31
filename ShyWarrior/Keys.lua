-- A warrior's keys, laid out by Shy.Keys. One job a key. Each key is a macro that picks the ability by your stance
-- and what you've learned, so an ability lands on its key as you train it.
--
--   ns.Keys.Run()         lays them out and says what was done (/shy warrior keys)
--   ns.Keys.Run("force")  every key, even ones you kept or moved (/shy warrior keys force)
--   ns.Keys.List()        every key and what it does, as text
--
-- An ability that needs another stance takes you there on the first press and casts on the second. Three keys
-- cast the ability of the stance you're in instead: Counter (Overpower, Revenge, Whirlwind), Taunt (Mocking Blow,
-- Taunt) and Wall (Retaliation, Recklessness). A shield's Wall is Shield Wall alone and follows the usual rule.
-- Disarm never changes stance. Its key is where a side step lands with Shift held, so a slip can't move you.
-- With ASDF, what WASD has on F goes on G, and what it has on G goes on W. The same holds with Shift.

local ADDON, ns = ...
local T = ns.T

-- Without ShyKeys this class's keys, macros and buttons are left alone. Build runs once ShyKeys is here, as this
-- addon loads or when Key layout is turned on later (T:With).
local function Build()

local K = {}

-- The stance to fight in (OPTS.keep) is the first one in its list that you have.
local BATTLE_STANCE = { 2457 }
local DEFENSIVE_STANCE = { 71, 2457 }   -- Defensive Stance, Battle Stance
local BERSERKER_STANCE = { 2458, 2457 }   -- Berserker Stance, Battle Stance
ns.Keys = K

local SHOW, ATTACK = "#showtooltip", "/startattack"

local function Damage(job) return { arms = job, armspvp = job, fury = job } end

local function Shield(job) return { protsolo = job, prot = job } end

-- The strike is each tree's big hit once you have its talent. Slam until then, Rend before that.
local function Strike(spell, name)
	return { name = "Strike", role = "strike", what = name .. "; Slam until 40, Rend until 20",
		SHOW, ATTACK, ("/cast [known:{%d}] {%d}; [known:{1240193}] {1240193}; {772}"):format(spell, spell) }
end
local MORTAL_STRIKE = Strike(12294, "Mortal Strike")
-- Two weapons never Slam, since without its talent Slam stops both swings. Fury uses Heroic Strike until
-- Bloodthirst.
local BLOODTHIRST = { name = "Strike", role = "strike", what = "Bloodthirst, or Heroic Strike until you have it",
	SHOW, ATTACK, "/cast [known:{23881}] {23881}; !{78}" }
-- A shield gets Shield Slam once it has the talent, Rend until then, never Slam. Slam's cast stops your swings,
-- and with a fast one-hander it hits for too little.
local SHIELD_SLAM = { name = "Strike", role = "strike", what = "Shield Slam, or Rend until you have it",
	SHOW, ATTACK, "/cast [known:{23922}] {23922}; {772}" }

local REND = { name = "Rend", what = "Rend", SHOW, ATTACK, "/cast [stance:3] {2457}; {772}" }
local HAMSTRING = { name = "Slow", role = "slow", what = "Hamstring", SHOW, ATTACK, "/cast [stance:1/3] {1715}; {2457}" }
local SHIELD_TAUNT = { name = "Taunt", role = "taunt", what = "Taunt what's under your mouse, or your target. Mocking Blow in Battle Stance",
	SHOW, "/cast [stance:2,@mouseover,harm,nodead][stance:2] {355}; [stance:1,known:{694}] {694}; {71}" }
-- Before Bloodrage at 10 only Charge is left in a fight. The macro stops before casting it, which would only give an error,
-- but the key still shows its icon.
-- Without a shield there's no Defensive Stance to go back to. Charge from Battle, Intercept from Berserker.
local DAMAGE_CHARGE = { name = "Charge", role = "charge", what = "Charge, with Bloodrage. Intercept in a fight from 30",
	SHOW, "/stopmacro [combat,noknown:2687]",
	"/cast [nocombat,stance:1][combat,noknown:2687] {100}; [nocombat] {2457}; [stance:3] {20252}; [known:{20252}] {2458}", "/cast [combat] {2687}" }
-- A shield never leaves Defensive Stance in combat. No Intercept, so a second press can't cost you your block.
local SHIELD_CHARGE = { name = "Charge", role = "charge", what = "Charge, then back to Defensive Stance with Bloodrage",
	SHOW, "/stopmacro [combat,noknown:71,noknown:2687]",
	"/cast [nocombat,stance:1][nocombat,stance:2,known:1310317][noknown:71,noknown:2687] {100}; [nocombat] {2457}",
	"/cast [combat,nostance:2] {71}", "/cast [combat] {2687}" }

local JOBS = {
	-- Fight keys sit under the fingers that are free while you move. The strike is Rend until Slam. An ability goes
	-- on the first key that casts it, so a two-hander's Rend is on R, not Q.
	{ name = "Strike", role = "strike", key = "R", asdf = "R", what = "Shield Slam, Mortal Strike or Bloodthirst. Slam until 40, Rend until 20",
		SHOW, ATTACK, "/cast [known:{23922}] {23922}; [known:{12294}] {12294}; [known:{23881}] {23881}; [known:{1240193}] {1240193}; {772}",
		by = { protsolo = SHIELD_SLAM, prot = SHIELD_SLAM, arms = MORTAL_STRIKE, armspvp = MORTAL_STRIKE, fury = BLOODTHIRST } },
	{ name = "Sunder", key = "Q", asdf = "Q", what = "Sunder Armor",
		SHOW, ATTACK, "/cast {7386}",
		-- In PvP every runner needs Hamstring, so it takes Q and Rend moves to Shift + Q.
		by = { arms = REND, fury = REND, armspvp = HAMSTRING } },
	{ name = "Counter", role = "counter", key = "E", asdf = "E", what = "Revenge. Overpower in Battle Stance, Whirlwind in Berserker",
		SHOW, ATTACK, "/cast [stance:1] {7384}; [stance:3,known:{1680}] {1680}; [stance:2,known:{6572}] {6572}; {7384}",
		-- Fury lives in Berserker Stance, so its key shows Whirlwind first. A stance's ability counts only once learned
		-- (Revenge at 14, Whirlwind at 36). Until then the key shows Overpower, not a blank.
		by = { fury = { name = "Counter", role = "counter", what = "Whirlwind in Berserker Stance. Overpower in Battle, Revenge in Defensive",
				SHOW, ATTACK, "/cast [stance:3,known:{1680}] {1680}; [nostance:2] {7384}; [known:{6572}] {6572}; {7384}" },
			protsolo = { name = "Counter", role = "counter", what = "Revenge. Overpower in Battle Stance, Whirlwind in Berserker",
				SHOW, ATTACK, "/cast [stance:2,known:{6572}] {6572}; [stance:3,known:{1680}] {1680}; {7384}" },
			prot = { name = "Counter", role = "counter", what = "Revenge. Overpower in Battle Stance, Whirlwind in Berserker",
				SHOW, ATTACK, "/cast [stance:2,known:{6572}] {6572}; [stance:3,known:{1680}] {1680}; {7384}" } } },
	{ name = "Heroic", key = "G", asdf = "W", early = "F", asdfEarly = "G", what = "Heroic Strike",
		SHOW, ATTACK, "/cast !{78}" },
	{ name = "Clap", key = "T", asdf = "T", what = "Thunder Clap",
		SHOW, "/cast [stance:3] {2457}; {6343}" },
	{ name = "Taunt", role = "taunt", key = "Z", asdf = "Z", what = "Taunt what's under your mouse, or your target. Mocking Blow in Battle Stance",
		SHOW, "/cast [stance:1,known:{694}] {694}; [stance:2,@mouseover,harm,nodead][stance:2] {355}; {71}",
		-- A two-hander or two weapons never taunt, so they get no key.
		by = { protsolo = SHIELD_TAUNT, prot = SHIELD_TAUNT, arms = false, armspvp = false, fury = false } },
	{ name = "Charge", role = "charge", key = "C", asdf = "C", what = "Charge, then back to Defensive Stance with Bloodrage. Intercept in a fight from 30",
		SHOW,
		"/cast [nocombat,stance:1][nocombat,stance:2,known:{1310317}] {100}; [nocombat] {2457}; [stance:3] {20252}; [stance:2,known:{20252}] {2458}",
		"/cast [combat,nostance:2] {71}",
		"/cast [combat] {2687}",
		by = { arms = DAMAGE_CHARGE, armspvp = DAMAGE_CHARGE, fury = DAMAGE_CHARGE, protsolo = SHIELD_CHARGE, prot = SHIELD_CHARGE } },
	{ name = "Victory", key = "V", asdf = "V", what = "Victory Rush",
		SHOW, ATTACK, "/cast {402927}" },
	{ name = "Bloodrage", key = "X", asdf = "X", what = "Bloodrage",
		SHOW, "/cast {2687}" },
	{ name = "Shout", key = "SHIFT-4", asdf = "SHIFT-4", stay = true, what = "Battle Shout",
		SHOW, "/cast {6673}" },
	-- Every fleeing mob needs Hamstring, so it gets a plain key.
	{ name = "Slow", role = "slow", key = "B", asdf = "B", what = "Hamstring. Piercing Howl in Defensive Stance once you have it",
		SHOW, ATTACK, "/cast [stance:1/3] {1715}; [known:{12323}] {12323}; {2457}",
		by = { arms = HAMSTRING, fury = HAMSTRING, armspvp = false } },
	-- The thumb holds your answers. The stop is on F (G with ASDF), beside the index finger. Mouse 5 is too far to
	-- reach in a hurry, so it only holds what's never rushed.
	{ name = "Block", key = "BUTTON4", asdf = "BUTTON4", what = "Shield Block",
		SHOW, "/cast [stance:2] {2565}; {71}",
		by = { arms = { name = "Sweeping Strikes", what = "Sweeping Strikes", SHOW, "/cast {12292}" },
			armspvp = { name = "Sweeping Strikes", what = "Sweeping Strikes", SHOW, "/cast {12292}" },
			-- Fury presses Berserker Rage every half minute for rage, so it gets the thumb. Death Wish is rarer.
			fury = { name = "Berserker Rage", what = "Berserker Rage", SHOW, "/cast [stance:3] {18499}; {2458}" } } },
	{ name = "Stop", role = "stop", key = "F", asdf = "G", what = "Shield Bash. Pummel in Berserker Stance",
		SHOW, "/cast [nostance:3] {72}; [known:{6552}] {6552}; {2457}",
		-- No shield to bash with, so Pummel from Berserker Stance once you have it.
		by = Damage({ name = "Stop", role = "stop", what = "Pummel", SHOW, "/cast [stance:3] {6552}; [known:{6552}] {2458}" }) },
	-- No shield, no Last Stand. A two-hander gets Berserker Rage here for fears, and Fury gets Death Wish.
	-- It never fills in on another key. A long cooldown doesn't belong on the stop's key.
	{ name = "Stand", key = "SHIFT-BUTTON4", asdf = "SHIFT-BUTTON4", what = "Last Stand",
		SHOW, "/cast {12975}",
		by = { arms = { name = "Berserker Rage", what = "Berserker Rage", SHOW, "/cast [stance:3] {18499}; {2458}" },
			armspvp = { name = "Berserker Rage", what = "Berserker Rage", SHOW, "/cast [stance:3] {18499}; {2458}" },
			fury = { name = "Death Wish", what = "Death Wish", stay = true, SHOW, "/cast {12328}" } } },
	{ name = "Concussion", key = "SHIFT-F", asdf = "SHIFT-G", what = "Concussion Blow",
		SHOW, ATTACK, "/cast {12809}",
		by = Damage({ name = "Piercing Howl", what = "Piercing Howl", SHOW, "/cast {12323}" }) },
	{ name = "Wall", role = "wall", key = "4", asdf = "4", spare = "MULTIACTIONBAR4BUTTON4", stay = true, what = "Shield Wall. Retaliation in Battle Stance, Recklessness in Berserker",
		SHOW, "/cast [stance:1] {20230}; [stance:3,known:{1719}] {1719}; [stance:2,known:{871}] {871}; {20230}",
		-- A shield's wall is Shield Wall from 28. It's Defensive Stance's, so the first press takes you there.
		-- A two-hander or two weapons get Retaliation, or Recklessness in Berserker Stance once learned.
		by = { protsolo = { name = "Wall", role = "wall", what = "Shield Wall", SHOW, "/cast [stance:2] {871}; {71}" },
			prot = { name = "Wall", role = "wall", what = "Shield Wall", SHOW, "/cast [stance:2] {871}; {71}" },
			arms = { name = "Wall", role = "wall", what = "Retaliation. Recklessness in Berserker Stance",
				SHOW, "/cast [stance:3,known:{1719}] {1719}; [stance:1] {20230}; {2457}" },
			armspvp = { name = "Wall", role = "wall", what = "Retaliation. Recklessness in Berserker Stance",
				SHOW, "/cast [stance:3,known:{1719}] {1719}; [stance:1] {20230}; {2457}" },
			fury = { name = "Wall", role = "wall", what = "Retaliation. Recklessness in Berserker Stance",
				SHOW, "/cast [stance:3,known:{1719}] {1719}; [stance:1] {20230}; {2457}" } } },
	{ name = "Pull", key = "5", asdf = "5", spare = "MULTIACTIONBAR4BUTTON5", stay = true, what = "Shoot or Throw, whichever you carry",
		SHOW, "/cast [worn:Crossbows] {7919}; [worn:Bows] {2480}; [worn:Guns] {7918}; {2764}" },
	-- Shift keys hold each key's rarer partner.
	-- Sunder Armor is a tank's. A two-hander or two weapons have Rend on Q and no Sunder key. In PvP Rend goes here,
	-- under Hamstring. A shield gets Rend on R until Shield Slam. Then its rage goes to Sunder Armor and Heroic Strike.
	{ name = "Rend", key = "SHIFT-Q", asdf = "SHIFT-Q", what = "Rend",
		SHOW, ATTACK, "/cast [stance:3] {2457}; {772}",
		by = { arms = false, fury = false, prot = false, protsolo = false } },
	-- A shield stays in Defensive Stance. The 10 rage a stance change keeps is short of Execute's cost, so no key.
	-- Execute ends every fight, so it keeps one key and never fills in elsewhere.
	{ name = "Execute", key = "SHIFT-E", asdf = "SHIFT-E", stay = true, what = "Execute",
		SHOW, ATTACK, "/cast [stance:1/3] {5308}; [known:{5308}] {2457}",
		by = Shield(false) },
	-- A shield and two weapons never Slam, so Shift + R stays free for them.
	{ name = "Slam", key = "SHIFT-R", asdf = "SHIFT-R", what = "Slam",
		SHOW, ATTACK, "/cast {1240193}",
		by = { protsolo = false, prot = false, fury = false } },
	-- Shift on Thunder Clap's key, the other thing you do to a pack. It pulls every mob in reach, so it never goes on
	-- Shift and a movement key.
	{ name = "Demoralizing", key = "SHIFT-T", asdf = "SHIFT-T", stay = true, what = "Demoralizing Shout",
		SHOW, "/cast {1160}" },
	{ name = "Cleave", key = "SHIFT-G", asdf = "SHIFT-W", what = "Cleave",
		SHOW, ATTACK, "/cast !{845}" },
	-- A slip turns every mob in reach on you, so it never fills in on an easy key. Only a group's tank needs it.
	-- Solo or without a shield, Mouse 5 stays free.
	{ name = "Challenging", key = "BUTTON5", asdf = "BUTTON5", stay = true, what = "Challenging Shout",
		SHOW, "/cast {1161}",
		by = { protsolo = false, arms = false, armspvp = false, fury = false } },
	-- Berserker Rage is a shield's answer to a fear. It goes on the number row because Shift + C is the bandage's on
	-- every class.
	{ name = "Berserker Rage", key = "SHIFT-5", asdf = "SHIFT-5", stay = true, what = "Berserker Rage",
		SHOW, "/cast [stance:3] {18499}; {2458}",
		-- A two-hander or two weapons have Berserker Rage on the thumb. Neither takes Last Stand or Reckless Swings, so
		-- no key here.
		by = Damage(false) },
	-- Disarm needs Defensive Stance and the key never changes stance, so a two-hander or two weapons get none.
	{ name = "Disarm", key = "SHIFT-D", asdf = "SHIFT-D", stay = true, what = "Disarm, in Defensive Stance",
		SHOW .. " {676}", "/cast [stance:2] {676}",
		by = Damage(false) },
	-- A rare last resort when too many are on you. A slip sends a pack running into more, so it's on Shift and the
	-- far thumb button.
	{ name = "Intimidating", key = "SHIFT-BUTTON5", asdf = "SHIFT-BUTTON5", stay = true, what = "Intimidating Shout",
		SHOW, "/cast {5246}" },
}
-- What your bags hold goes on Shift and the bottom row. Warriors carry no water, so Shift + X stays free and the
-- row matches every other class.
Shy.Keys.People(JOBS)   -- racials on Shift + 1 and 2
Shy.Keys.Carried(JOBS, { stone = true, potion = { name = "Rage", kind = "rage", what = "Drink your best rage potion" } })
-- 1 2 3 are your stances, each on the left flyout beside the game's stance bar.
Shy.Keys.Stays(JOBS, { plain = { { name = "Battle Stance", 2457 }, { name = "Defensive Stance", 71 }, { name = "Berserker Stance", 2458 } } })
-- On a gamepad, Battle Shout goes where other classes have their water.
Shy.Keys.Pages(JOBS, { right = "Shout",
	near = { "Wall", "Pull" },
	also = { "Berserker Rage" },
	far = { "Disarm", "Intimidating" } })
K.JOBS = JOBS

-- How to play, by level and build. Each step is a job, in the order you press them when ready. single is one
-- enemy, cleave is two to four close together. From 20 there is one list per build.

local function ShieldFrom10(build)
	return { from = 10, build = build, tip = "Defensive Stance from 10. Bloodrage after Charge, Revenge whenever it lights up, Sunder Armor with spare rage.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Strike", "keep it up" }, { "Sunder", "rage to spare" }, { "Heroic", "lots of rage" }, { "Stop", "to stop a cast" },
			{ "Slow", "when it runs" }, { "Shout", "keep it up" } },
		cleave = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" },
			{ "Counter", "when it's lit" }, { "Sunder", "on each enemy" }, { "Heroic", "rage to spare" } } }
end

local PLAY = {
	-- Steps name the key. Until each tree's big hit, the Strike key casts Rend.
	{ from = 1, tip = "Charge in, keep Rend on it and spend spare rage on Heroic Strike. You'll rest after most fights.",
		single = { { "Charge", "to open" }, { "Strike", "keep it up" }, { "Heroic", "rage to spare" },
			{ "Slow", "when it runs" }, { "Shout", "keep it up" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Strike", "on each enemy" },
			{ "Heroic", "rage to spare" } } },
	{ from = 10, tip = "Bloodrage after Charge for an early start. Press Overpower or Revenge whenever it lights up.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" },
			{ "Strike", "keep it up" }, { "Heroic", "rage to spare" }, { "Stop", "to stop a cast" }, { "Slow", "when it runs" },
			{ "Shout", "keep it up" } },
		cleave = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" },
			{ "Counter", "when it's lit" }, { "Strike", "on each enemy" }, { "Heroic", "rage to spare" } } },
	-- With no build picked, a two-hander's way in Battle Stance. A shield's keys are there if you carry one.
	{ from = 20, tip = "Charge in, keep Rend up and Overpower when it lights. Your strike when it's ready, Heroic Strike with spare rage.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Rend", "keep it up" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Heroic", "rage to spare" },
			{ "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Sunder", "on a tough one" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Rend", "on each enemy" },
			{ "Cleave", "rage to spare" }, { "Counter", "when it's lit" }, { "Victory", "when it's lit" } } },
	-- Fury's strike is Heroic Strike until Bloodthirst. Rend is on a separate key, Q.
	{ from = 1, build = "fury", tip = "Charge in, keep Rend on it and spend spare rage on Heroic Strike. You'll rest after most fights.",
		single = { { "Charge", "to open" }, { "Rend", "keep it up" }, { "Strike", "rage to spare" },
			{ "Slow", "when it runs" }, { "Shout", "keep it up" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Rend", "on each enemy" },
			{ "Strike", "rage to spare" } } },
	{ from = 10, build = "fury", tip = "Bloodrage after Charge for an early start. Press Overpower whenever it lights up.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" },
			{ "Rend", "keep it up" }, { "Strike", "rage to spare" }, { "Slow", "when it runs" }, { "Shout", "keep it up" } },
		cleave = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" },
			{ "Counter", "when it's lit" }, { "Rend", "on each enemy" }, { "Strike", "rage to spare" } } },

	ShieldFrom10("protsolo"),
	{ from = 20, build = "protsolo", tip = "You fight in Defensive Stance now. Block, then Revenge, and you'll hardly need to rest.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Victory", "when it's lit" }, { "Stop", "to stop a cast" }, { "Strike", "keep it up" }, { "Sunder", "rage to spare" },
			{ "Heroic", "lots of rage" }, { "Stand", "low on health" }, { "Slow", "when it runs" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Block", "when you're hit" }, { "Cleave", "rage to spare" }, { "Victory", "when it's lit" }, { "Wall", "if it goes badly" },
			{ "Stand", "low on health" } } },
	{ from = 30, build = "protsolo", tip = "Pull two or three at a time. Concussion Blow buys you a breather, and Last Stand saves a bad pull.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Victory", "when it's lit" }, { "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Strike", "keep it up" },
			{ "Sunder", "rage to spare" }, { "Heroic", "lots of rage" }, { "Stand", "low on health" }, { "Slow", "when it runs" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Block", "when you're hit" }, { "Cleave", "rage to spare" }, { "Concussion", "on the hardest hitter" },
			{ "Disarm", "on a hard hitter" }, { "Wall", "if it goes badly" }, { "Stand", "low on health" } } },
	{ from = 40, build = "protsolo", tip = "Shield Slam is your hardest hit. Press it, Revenge and your block. The rest is filler.",
		single = { { "Charge", "to open" }, { "Counter", "when it's lit" }, { "Strike", "when it's ready" }, { "Block", "when you're hit" },
			{ "Victory", "when it's lit" }, { "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Sunder", "rage to spare" },
			{ "Heroic", "lots of rage" }, { "Bloodrage", "for rage" }, { "Stand", "low on health" }, { "Slow", "when it runs" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Block", "when you're hit" }, { "Cleave", "rage to spare" },
			{ "Disarm", "on a hard hitter" }, { "Wall", "if it goes badly" }, { "Stand", "low on health" } } },
	{ from = 50, build = "protsolo", tip = "You can take big pulls now. Thunder Clap and Demoralizing Shout weaken the pack. Shield Wall when it goes badly.",
		single = { { "Charge", "to open" }, { "Counter", "when it's lit" }, { "Strike", "when it's ready" }, { "Block", "when you're hit" },
			{ "Victory", "when it's lit" }, { "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Sunder", "rage to spare" },
			{ "Heroic", "lots of rage" }, { "Bloodrage", "for rage" }, { "Stand", "low on health" }, { "Slow", "when it runs" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Block", "when you're hit" }, { "Cleave", "rage to spare" },
			{ "Slow", "if they run", as = "known" }, { "Wall", "if it goes badly" }, { "Stand", "low on health" } } },

	ShieldFrom10("prot"),
	{ from = 20, build = "prot", tip = "Stay in Defensive Stance and stack Sunder Armor on what you pull. Taunt anything that turns away.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Sunder", "stack it" }, { "Stop", "to stop a cast" }, { "Victory", "when it's lit" }, { "Strike", "keep it up" },
			{ "Heroic", "lots of rage" }, { "Taunt", "if it turns away" }, { "Stand", "low on health" } },
		cleave = { { "Pull", "to pull to you" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Sunder", "on each enemy" }, { "Taunt", "if one turns away" }, { "Cleave", "rage to spare" }, { "Wall", "if it goes badly" },
			{ "Stand", "low on health" } } },
	{ from = 30, build = "prot", tip = "Mark your pulls and hold them. Concussion Blow and Shield Bash stop the casters. Last Stand saves a bad pull.",
		single = { { "Charge", "to open" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" }, { "Sunder", "stack it" },
			{ "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Victory", "when it's lit" }, { "Strike", "keep it up" },
			{ "Heroic", "lots of rage" }, { "Taunt", "if it turns away" }, { "Stand", "low on health" }, { "Bloodrage", "for rage" } },
		cleave = { { "Pull", "to pull to you" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Counter", "when it's lit" },
			{ "Sunder", "on each enemy" }, { "Taunt", "if one turns away" }, { "Challenging", "if they all turn" },
			{ "Cleave", "rage to spare" }, { "Wall", "if it goes badly" }, { "Stand", "low on health" } } },
	{ from = 40, build = "prot", tip = "Shield Slam and Revenge hold the pack on you. Keep Sunder Armor stacked on the one everyone hits.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Sunder", "stack it" }, { "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Victory", "when it's lit" },
			{ "Heroic", "lots of rage" }, { "Taunt", "if it turns away" }, { "Stand", "low on health" }, { "Bloodrage", "for rage" } },
		cleave = { { "Pull", "to pull to you" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Strike", "when it's ready" },
			{ "Counter", "when it's lit" }, { "Sunder", "on each enemy" }, { "Taunt", "if one turns away" },
			{ "Challenging", "if they all turn" }, { "Cleave", "rage to spare" }, { "Wall", "if it goes badly" } } },
	{ from = 50, build = "prot", tip = "Shield Wall and Last Stand are your saves for a pull gone wrong. Use one, then the other.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Block", "when you're hit" },
			{ "Sunder", "stack it" }, { "Stop", "to stop a cast" }, { "Concussion", "when it's ready" }, { "Victory", "when it's lit" },
			{ "Heroic", "lots of rage" }, { "Taunt", "if it turns away" }, { "Wall", "if it goes badly" }, { "Stand", "low on health" },
			{ "Bloodrage", "for rage" } },
		cleave = { { "Pull", "to pull to you" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Strike", "when it's ready" },
			{ "Counter", "when it's lit" }, { "Sunder", "on each enemy" }, { "Taunt", "if one turns away" },
			{ "Challenging", "if they all turn" }, { "Cleave", "rage to spare" }, { "Wall", "if it goes badly" } } },

	{ from = 20, build = "arms", tip = "Charge into every pull, Rend and Overpower, then Slam. Victory Rush heals you between fights.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Rend", "keep it up" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Heroic", "lots of rage" },
			{ "Slow", "when it runs" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Rend", "on each enemy" }, { "Demoralizing", "on 3+ enemies" },
			{ "Cleave", "rage to spare" }, { "Counter", "when it's lit" }, { "Victory", "when it's lit" } } },
	{ from = 30, build = "arms", tip = "Sweeping Strikes makes two at once easy. Pull a pair, Sweeping Strikes, then Cleave or Slam.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Rend", "keep it up" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Heroic", "lots of rage" },
			{ "Slow", "when it runs" }, { "Wall", "if it goes badly" }, { "Berserker Rage", "if you're feared" }, { "Stop", "to stop a cast" } },
		cleave = { { "Charge", "to open" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Clap", "on 3+ enemies" }, { "Cleave", "rage to spare" },
			{ "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Rend", "on each enemy" }, { "Victory", "when it's lit" } } },
	{ from = 40, build = "arms", tip = "Mortal Strike every time it's ready, Overpower when it lights, and Slam with what rage is left.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Execute", "under 20% health" },
			{ "Rend", "keep it up" }, { "Victory", "when it's lit" }, { "Slam", "rage to spare" }, { "Bloodrage", "for rage" },
			{ "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Wall", "if it goes badly" }, { "Heroic", "lots of rage" } },
		cleave = { { "Charge", "to open" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Strike", "when it's ready" }, { "Cleave", "rage to spare" },
			{ "Clap", "on 3+ enemies" }, { "Counter", "when it's lit" }, { "Victory", "when it's lit" } } },
	{ from = 50, build = "arms", tip = "Fights are short now. Open with Charge, Mortal Strike on cooldown, and Retaliation if you pull too many.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Execute", "under 20% health" },
			{ "Victory", "when it's lit" }, { "Slam", "rage to spare" }, { "Rend", "on long fights" }, { "Bloodrage", "for rage" },
			{ "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Berserker Rage", "if you're feared" }, { "Heroic", "lots of rage" } },
		cleave = { { "Charge", "to open" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Strike", "when it's ready" }, { "Cleave", "rage to spare" },
			{ "Clap", "on 3+ enemies" }, { "Wall", "on 3+ enemies" }, { "Victory", "when it's lit" } } },

	{ from = 20, build = "armspvp", tip = "Charge, Hamstring and keep hitting. Overpower when they dodge, Execute when they're nearly down.",
		single = { { "Charge", "to open" }, { "Slow", "keep it up" }, { "Rend", "keep it up" }, { "Counter", "when it's lit" },
			{ "Strike", "when it's ready" }, { "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Heroic", "lots of rage" },
			{ "Bloodrage", "for rage" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Rend", "on each enemy" }, { "Demoralizing", "on 3+ enemies" },
			{ "Cleave", "rage to spare" }, { "Counter", "when it's lit" }, { "Victory", "when it's lit" } } },
	{ from = 30, build = "armspvp", tip = "Intercept catches anyone who got away, and Berserker Rage breaks a fear.",
		single = { { "Charge", "to open" }, { "Slow", "keep it up" }, { "Counter", "when it's lit" }, { "Execute", "under 20% health" },
			{ "Rend", "keep it up" }, { "Victory", "when it's lit" }, { "Strike", "when it's ready" }, { "Berserker Rage", "if you're feared" },
			{ "Wall", "if it goes badly" }, { "Bloodrage", "for rage" } },
		cleave = { { "Charge", "to open" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Clap", "on 2+ enemies" }, { "Cleave", "rage to spare" },
			{ "Strike", "when it's ready" }, { "Counter", "when it's lit" }, { "Slow", "on the runner" }, { "Intimidating", "on 3+ enemies" } } },
	{ from = 40, build = "armspvp", tip = "Mortal Strike cuts their healing. Keep it on whoever heals, and Hamstring anyone who runs.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Slow", "keep it up" }, { "Counter", "when it's lit" },
			{ "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Slam", "rage to spare" }, { "Stop", "to stop a cast" },
			{ "Rend", "keep it up" }, { "Berserker Rage", "if you're feared" }, { "Wall", "if it goes badly" }, { "Heroic", "lots of rage" } },
		cleave = { { "Charge", "to open" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Strike", "when it's ready" }, { "Cleave", "rage to spare" },
			{ "Clap", "on 3+ enemies" }, { "Slow", "on the runner" }, { "Intimidating", "on 3+ enemies" } } },
	{ from = 50, build = "armspvp", tip = "Save Intimidating Shout for when a healer is about to save them. Piercing Howl slows them all once you have it.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Slow", "keep it up" }, { "Counter", "when it's lit" },
			{ "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Slam", "rage to spare" }, { "Stop", "to stop a cast" },
			{ "Rend", "keep it up" }, { "Berserker Rage", "if you're feared" }, { "Wall", "if it goes badly" }, { "Bloodrage", "for rage" } },
		cleave = { { "Charge", "to open" }, { "Piercing Howl", "on 2+ enemies" }, { "Sweeping Strikes", "on 2+ enemies" }, { "Strike", "when it's ready" },
			{ "Cleave", "rage to spare" }, { "Intimidating", "on 3+ enemies" }, { "Wall", "if it goes badly" } } },

	{ from = 20, build = "fury", tip = "Two weapons from 20. Rend and Overpower early, Heroic Strike with every bit of spare rage.",
		single = { { "Charge", "to open" }, { "Bloodrage", "after Charge" }, { "Counter", "when it's lit" }, { "Execute", "under 20% health" },
			{ "Victory", "when it's lit" }, { "Rend", "keep it up" }, { "Strike", "rage to spare" }, { "Slow", "when it runs" },
			{ "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Clap", "on 2+ enemies" }, { "Demoralizing", "on 3+ enemies" }, { "Cleave", "rage to spare" },
			{ "Counter", "when it's lit" }, { "Victory", "when it's lit" } } },
	-- Overpower and Rend need Battle Stance. In Berserker, Whirlwind takes Overpower's key from 36.
	{ from = 30, build = "fury", tip = "Move to Berserker Stance. Intercept in, Death Wish on hard fights, Berserker Rage for more rage.",
		single = { { "Charge", "to open" }, { "Rend", "after Charge" }, { "Death Wish", "on hard fights" }, { "Berserker Rage", "for more rage" },
			{ "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Strike", "rage to spare" }, { "Bloodrage", "for rage" },
			{ "Slow", "when it runs" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Cleave", "rage to spare" }, { "Demoralizing", "on 3+ enemies" },
			{ "Death Wish", "on hard fights" }, { "Berserker Rage", "for more rage" }, { "Victory", "when it's lit" } } },
	{ from = 36, build = "fury", tip = "Whirlwind is yours now. Press it whenever it's ready, on one enemy or a whole pack.",
		single = { { "Charge", "to open" }, { "Counter", "when it's ready" }, { "Death Wish", "on hard fights" }, { "Berserker Rage", "for more rage" },
			{ "Execute", "under 20% health" }, { "Victory", "when it's lit" }, { "Strike", "rage to spare" }, { "Bloodrage", "for rage" },
			{ "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Rend", "after Charge" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Counter", "when it's ready" }, { "Cleave", "rage to spare" }, { "Demoralizing", "on 3+ enemies" },
			{ "Death Wish", "on hard fights" }, { "Berserker Rage", "for more rage" }, { "Victory", "when it's lit" } } },
	{ from = 40, build = "fury", tip = "Bloodthirst and Whirlwind whenever they're ready. Heroic Strike soaks up the rest of your rage.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's ready" }, { "Execute", "under 20% health" },
			{ "Victory", "when it's lit" }, { "Berserker Rage", "for more rage" }, { "Heroic", "rage to spare" }, { "Death Wish", "on hard fights" },
			{ "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Bloodrage", "for rage" }, { "Wall", "if it goes badly" } },
		cleave = { { "Charge", "to open" }, { "Counter", "when it's ready" }, { "Strike", "when it's ready" }, { "Cleave", "rage to spare" },
			{ "Demoralizing", "on 3+ enemies" }, { "Berserker Rage", "for more rage" }, { "Death Wish", "on hard fights" } } },
	{ from = 50, build = "fury", tip = "Recklessness and Death Wish together end a hard fight fast. Piercing Howl keeps a pack from running.",
		single = { { "Charge", "to open" }, { "Strike", "when it's ready" }, { "Counter", "when it's ready" }, { "Execute", "under 20% health" },
			{ "Victory", "when it's lit" }, { "Berserker Rage", "for more rage" }, { "Heroic", "rage to spare" }, { "Death Wish", "on hard fights" },
			{ "Wall", "on hard fights" }, { "Stop", "to stop a cast" }, { "Slow", "when it runs" }, { "Bloodrage", "for rage" } },
		cleave = { { "Charge", "to open" }, { "Counter", "when it's ready" }, { "Strike", "when it's ready" }, { "Cleave", "rage to spare" },
			{ "Piercing Howl", "if they run" }, { "Demoralizing", "on 3+ enemies" }, { "Death Wish", "on hard fights" }, { "Wall", "on hard fights" } } },
}
K.PLAY = PLAY

local OPTS = {
	forms = 3,                               -- Battle, Defensive, Berserker. The main bar has a page for each.
	knows = ns.stances[ns.forms.battle],
	shifts = { [2457] = true, [71] = true, [2458] = true },   -- passing through a stance isn't a key's job
	stances = "Battle, Defensive and Berserker Stance",
	-- Defensive behind a shield, Berserker for Fury once learned at 30, Battle for the rest.
	keep = { plain = BATTLE_STANCE, arms = BATTLE_STANCE, armspvp = BATTLE_STANCE, protsolo = DEFENSIVE_STANCE,
		prot = DEFENSIVE_STANCE, fury = BERSERKER_STANCE },
	keeps = "stance",
	build = function() return Shy.Keys.Build() end,
	play = PLAY,
}
K.OPTS = OPTS

function K.Apply()
	if not ns.isWarrior then return nil, "class" end
	return Shy.Keys.Apply(T, JOBS, OPTS)
end

function K.Run(typed)
	if not ns.isWarrior then
		T:Print("these keys are for warriors only.")
		return
	end
	Shy.Keys.Run(T, JOBS, OPTS, nil, typed)
end

function K.List()
	return Shy.Keys.List(JOBS, OPTS, T) .. "\n\nA key whose ability needs another stance takes you there first. Press it again."
end

function ns.SetupKeys()
	Shy.Keys.Watch(T, JOBS, OPTS)
end

if ns.isWarrior then
	T:Command("keys", "lay out your keys and macros, for every level", function(rest) K.Run(rest) end)
	T:Command("keys force", "lay out every key, even ones you kept or moved", function() K.Run("force") end)
end

end
T:With("ShyKeys", Build, function() if ns.isWarrior then ns.SetupKeys() end end)
