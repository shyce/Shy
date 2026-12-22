-- Settings: the plate, each kind's own (enemies, friendly players, friendly NPCs, your pet), what stands on it,
-- your target, and the colors.
-- Each setting tells the plates on screen only what it changes (Driver.lua: Tell, Relay, Game).

local ADDON, ns = ...
local T, L, D = ns.T, ns.Layout, ns.Driver

ns.RefreshOptions = Shy.Settings.Refresh

local OFF = "Replace nameplates is off."

local function Percent(v) return math.floor(v * 100 + 0.5) .. "%" end

local function On()
	if T.db.on then return true end
	return false, OFF
end

-- In use while the plates are on and `test` holds; `why` is said when it doesn't.
local function With(test, why)
	return function()
		if not T.db.on then return false, OFF end
		if test() then return true end
		return false, why
	end
end

local function Class(...)
	local mine = UnitClassBase("player")
	for i = 1, select("#", ...) do
		if mine == select(i, ...) then return true end
	end
	return false
end

-- The game stacks nameplates, enemies' or friends': only then does a plate keep room.
local function Stacked()
	local kinds = Enum.NamePlateStackType
	return C_CVar.GetCVarBitfield("nameplateStackingTypes", kinds.Enemy) == true
		or C_CVar.GetCVarBitfield("nameplateStackingTypes", kinds.Friendly) == true
end

local function Tracking()
	local dots = Shy.addons.Dots
	return dots ~= nil and dots:IsOn()
end

local function Relay() D.Relay() end

-- The border's choices. A Native theme draws Forever's own: no ShyUI one apart from it.
local FOREVER, NONE = { value = "game", text = "Forever" }, { value = "none", text = "None" }
local BORDERS = { FOREVER, { value = "theme", text = "ShyUI" }, NONE }
BORDERS.native = { FOREVER, NONE }

local function Repaint() D.Restyle() end
local function Names() D.Tell("UpdateName") end
local function Health() D.Tell("UpdateHealth") end
local function Stance() D.Tell("UpdateStance") end
local function Target() D.Tell("UpdateTarget") end
local function Colors() D.Tell("UpdateColor") end
local function CastTime() D.Tell(ns.Cast.Paint) end

-- A row that is one of the game's settings too (Game.lua): what it tells the plates, then the game told.
local function Shared(apply)
	return function()
		apply()
		D.Game()
	end
end

local HEALTH = {
	{ value = "hurt", text = "Percent when hurt" },
	{ value = "percent", text = "Percent" },
	{ value = "value", text = "Current health" },
	{ value = "both", text = "Health and percent" },
	{ value = "off", text = "None" },
}

-- A kind's own size, width, name size and health text (Plate:Look), under its caption: db itself for enemies, else
-- db.player, db.npc or db.pet. `whose`: the words for it ("an enemy's"); `enabled`: when its rows are in use.
local function Sizes(rows, kind, whose, enabled)
	local at = kind and kind .. "." or ""
	enabled = enabled or On
	rows[#rows + 1] = { key = at .. "scale", label = "Size", min = 0.7, max = 1.5, step = 0.05, format = Percent,
		settle = true, words = "scale bigger smaller", enabled = enabled, apply = Relay,
		desc = "How big " .. whose .. " nameplate is." }
	-- (Until you set one, the width is your theme's: kept as "look". Set back to what that gives, it follows again.)
	local function Kind() return kind and T.db[kind] or T.db end
	rows[#rows + 1] = { key = at .. "width", label = "Width", min = 90, max = 230, step = 2, settle = true,
		get = function() return ns.Plate.Width(Kind()) end,
		set = function(v) Kind().width = v == L.WIDTH and "look" or v end,
		default = function() return L.WIDTH end, format = function(v) return tostring(math.floor(v + 0.5)) end,
		enabled = enabled, apply = Relay, desc = "How wide " .. whose .. " health bar is." }
	rows[#rows + 1] = { key = at .. "nameSize", label = "Name size", min = 9, max = 14, step = 1, settle = true,
		get = function() return ns.Plate.NameSize(Kind()) end,
		set = function(v) Kind().nameSize = v == L.NAME_SIZE and "look" or v end,
		default = function() return L.NAME_SIZE end,
		enabled = enabled, apply = Relay, desc = "How big " .. whose .. " name is." }
	-- (An enemy's is the game's Nameplate Information. Changed there, every kind's follows.)
	rows[#rows + 1] = { key = at .. "health", label = "Health text", words = "percent number information", enabled = enabled,
		apply = kind and Health or Shared(Health), items = HEALTH,
		desc = "The number at the right end of " .. whose .. " health bar."
			.. (kind and "" or " Same as the game's Nameplate Information.") }
end

local rows = {
	apply = function() ns.Apply() end,
	-- What the game's settings were before the plates took them stays through a reset.
	reset = function()
		local cvars = T.db.cvars
		T:ResetDB()
		T.db.cvars = cvars
		ns.Apply()
	end,

	{ key = "on", label = "Replace nameplates", words = "plates enemy health bars",
		apply = function()
			ns.Apply()
			if T.db.on then D.Reveal() end
		end,
		desc = "Nameplates get this look, with casts, your debuffs and threat. Turn it off to get the game's back." },

	{ section = "The plate" },
	-- The game's own Size: every kind's size is on top of it (Game.Size). Read and written as it is, like Stacking.
	{ id = "gameSize", label = "Overall size", words = "scale bigger smaller large huge small medium", enabled = On,
		default = function() return tonumber(C_CVar.GetCVarDefault("nameplateSize")) or Enum.NamePlateSize.Medium end,
		shown = function() return D.Number("nameplateSize") ~= nil end,
		get = function() return D.Number("nameplateSize") end,
		set = function(v) D.SetNumber("nameplateSize", v) end,
		apply = function()
			ns.Game.Forget()
			D.Relay()
		end,
		items = {
			{ value = 1, text = "Small" },
			{ value = 2, text = "Medium" },
			{ value = 3, text = "Large" },
			{ value = 4, text = "Extra large" },
			{ value = 5, text = "Huge" },
		},
		desc = "Every nameplate, on top of each kind's own size. Same as the game's nameplate Size." },
	-- Each part Forever's or ours. Until you pick, it follows your theme ("look": Forever's with a Native one) and
	-- shows what that gives; the row's way back returns to it. A Native theme is Forever's own, drawn to take a color:
	-- the border is Forever's or none, and the bar has nothing to pick.
	{ key = "border", label = "Border", words = "frame edge game blizzard native theme forever shyui", enabled = On,
		apply = Repaint, dropdown = true, shows = function(v) return ns.Plate.PartOf("border", v) end,
		items = function()
			if Shy.UI.LookGameArt() then return BORDERS.native end
			return BORDERS
		end,
		desc = "What frames the health bar." },
	{ key = "bar", label = "Bar", words = "fill texture game blizzard native hatch theme forever shyui", enabled = On,
		shown = function() return not Shy.UI.LookGameArt() end,
		apply = Repaint, dropdown = true, shows = function(v) return ns.Plate.PartOf("bar", v) end,
		items = {
			{ value = "game", text = "Forever" },
			{ value = "theme", text = "ShyUI" },
		},
		desc = "How the health and cast bars are filled." },
	{ key = "font", label = "Name font", words = "letters text game blizzard native theme forever shyui rounded",
		enabled = On, apply = Relay, dropdown = true, shows = function(v) return ns.Plate.PartOf("font", v) end,
		items = {
			{ value = "game", text = "Forever" },
			{ value = "shy", text = "ShyUI" },
		},
		desc = "A few names change only at your next login." },
	{ key = "walls", label = "Behind walls", words = "occluded line of sight through walls hidden hide see fade towns crowded",
		enabled = On,
		apply = function()
			D.Game()
			D.Walls()
		end,
		items = {
			{ value = "hide", text = "Hidden" },
			{ value = "fade", text = "Faded to a name" },
			{ value = "full", text = "Shown in full" },
		},
		desc = "A plate you can't see hides or fades, unless it's in a fight. Your target always shows." },
	{ key = "wallFoes", label = "Players who can attack you", words = "pvp enemy horde alliance ambush hidden behind walls",
		enabled = With(function() return T.db.walls ~= "full" end, "Plates behind walls are shown in full."),
		apply = function() D.Walls() end,
		desc = "They stay in view behind walls, faded. Nobody jumps you from behind a tree." },
}

local function Add(row) rows[#rows + 1] = row end

-- Stacking. Who stacks and the numbers under it are the game's own settings, read and written as they are
-- (Driver.lua): a change here shows in the game's Options, and one made there shows here. They tell the plates
-- nothing, so none is laid out again for them.
local NOT_STACKED = "The game isn't stacking nameplates."
local function Nothing() end
local function Tenths(v) return ("%.1f%%"):format(v * 100) end

-- One of the game's numbers for stacking, as a slider. Left out where the game has none by that name; its default
-- is the game's own.
local function Number(name, row)
	row.id = name
	row.default = function() return tonumber(C_CVar.GetCVarDefault(name)) end
	row.shown = function() return D.Number(name) ~= nil end
	row.get = function() return D.Number(name) end
	row.set = function(v) D.SetNumber(name, v) end
	row.apply, row.settle = Nothing, true
	Add(row)
end

Add({ section = "Stacking" })
Add({ id = "stack", label = "Stacking", words = "stack overlap pile motion spread push apart", default = "all",
	enabled = On, apply = Nothing,
	get = function() return D.Stacks() end,
	set = function(v) D.Stack(v) end,
	items = {
		{ value = "all", text = "Enemies and friends" },
		{ value = "enemies", text = "Enemies" },
		{ value = "friends", text = "Friends" },
		{ value = "none", text = "Off" },
	},
	desc = "Plates push apart instead of piling up, so none hides behind another. It's the game's own Stack Nameplates setting." })
Add({ key = "room", label = "Room when stacked", words = "stack overlap spacing",
	enabled = With(Stacked, NOT_STACKED),
	apply = function() D.Tell("Berth") end,
	items = {
		{ value = "all", text = "Whole plate" },
		{ value = "bar", text = "Name and bar" },
	},
	desc = "Whole plate keeps debuffs and cast bars off the next plate. Name and bar stacks them tighter." })
Add({ key = "stackTall", label = "Stack height", min = 1, max = 2.5, step = 0.1, format = Percent, settle = true,
	words = "stack overlap spacing taller region camera angle pile apart", enabled = With(Stacked, NOT_STACKED),
	apply = function() D.Tell("Berth") end,
	desc = "How much room a plate claims in the stack. Raise it if plates still pile up, like when you look down from above." })
Number("nameplateOverlapV", { label = "Spacing", min = 0.5, max = 1.6, step = 0.05, format = Percent,
	words = "gap distance apart vertical overlap tight loose", enabled = With(Stacked, NOT_STACKED),
	desc = "How far apart stacked plates stand, one over the other. Lower packs them tighter." })
Number("nameplateMotionSpeed", { label = "Glide speed", min = 0.005, max = 0.25, step = 0.005, format = Tenths,
	words = "motion slide move animate fast slow snap", enabled = With(Stacked, NOT_STACKED),
	desc = "How fast a plate slides to its place when the stack shifts." })
Number("nameplateTopInset", { label = "Top of the screen", min = 0, max = 0.3, step = 0.01, format = Percent,
	words = "edge inset clamp margin high", enabled = On,
	desc = "How far below the top of your screen plates stop. Raise it to keep a tall stack off what's up there." })
Number("nameplateBottomInset", { label = "Bottom of the screen", min = 0, max = 0.3, step = 0.01, format = Percent,
	words = "edge inset clamp margin low", enabled = On,
	desc = "How far above the bottom of your screen plates stop." })
Add({ note = "All but Room when stacked and Stack height are the game's own settings. They stay as you set them with the plates off." })

Add({ section = "Enemies" })
Sizes(rows, nil, "an enemy's")
Add({ key = "calm", label = "Name until they fight", words = "enemies out of combat calm", enabled = On, apply = Stance,
	desc = "Enemies are just a name and level until you target them or they start fighting." })

Add({ section = "Friendly players" })
Add({ key = "friendPlayers", label = "Shown as", words = "party group raid healer health bars names", enabled = On,
	apply = function()
		D.Game()
		Stance()
	end,
	items = {
		{ value = "bar", text = "Health bar" },
		{ value = "name", text = "Name only" },
	},
	desc = "Health bars show how everyone near you is doing. Name only is the game's Only Show Names." })
Sizes(rows, "player", "a friendly player's")
Add({ id = "guild", label = "Guild names", words = "guild names under players", default = true, enabled = On,
	apply = D.Guilds,
	get = function() return GetCVar("UnitNamePlayerGuild") ~= "0" end,
	set = function(v) SetCVar("UnitNamePlayerGuild", v and "1" or "0") end,
	desc = "A player's guild shows under their name, yours in your color. It's the game's own setting, so it stays with the plates off." })
Add({ note = "In dungeons, raids and battlegrounds the game draws friendly nameplates itself." })

Add({ section = "Friendly NPCs" })
Add({ id = "npcShown", label = "Shown as", words = "npcs vendors guards names", default = "name", enabled = On,
	apply = Stance,
	get = function() return T.db.friendNames and "name" or "bar" end,
	set = function(v) T.db.friendNames = v == "name" end,
	items = {
		{ value = "name", text = "Name only" },
		{ value = "bar", text = "Health bar" },
	},
	desc = "Name only keeps vendors, guards and others' pets quiet until you target them." })
Add({ key = "titles", label = "NPC titles", sub = true, words = "innkeeper flight master trainer vendor", apply = Names,
	enabled = With(function() return T.db.friendNames end, "Friendly NPCs show their health bars."),
	desc = "A line under the name says what an NPC does, or whose pet it is." })
Sizes(rows, "npc", "a friendly NPC's")
Add({ key = "pets", label = "Friendly pets", words = "minions totems guardians", enabled = On,
	apply = function()
		T.db.petAway = nil   -- (your own pet's plate, put away with the game's Minions, comes back with a pick here)
		D.Game()
	end,
	desc = "Pets and totems on your side get a small nameplate, out of the game's 40. Same as the game's Minions." })

Add({ section = "Your pet" })
Add({ id = "petShown", label = "Shown as", words = "pet minion demon mind control health bar", default = "bar",
	enabled = On,
	apply = function()
		D.Game()
		D.Tell("UpdateMode")
		D.Tell("UpdateColor")
	end,
	get = function() return T.db.ownPet and "bar" or "npc" end,
	set = function(v) T.db.ownPet = v == "bar" end,
	items = {
		{ value = "bar", text = "Health bar" },
		{ value = "npc", text = "As friendly NPCs" },
	},
	desc = "Its health bar is drawn over the rest." })
Sizes(rows, "pet", "your pet's", With(function() return T.db.ownPet end, "Your pet is shown as friendly NPCs are."))

-- From here on the rows go by what a plate is asked: what is it casting, how near is the kill, what is on it,
-- whose is it, which is mine.
local CASTS_OFF = "The cast bar is off."
local function Casting() return T.db.casts end
local function Casts() D.Tell(ns.Cast.Paint) end
local function Picked(list)
	return function()
		local n = 0
		for _, on in pairs(T.db[list]) do
			if on then n = n + 1 end
		end
		return n == 0 and "None" or tostring(n)
	end
end

Add({ section = "Casts" })
Add({ key = "casts", label = "Cast bar", words = "casting", enabled = On,
	apply = function() D.Tell(ns.Cast.Paint, "Berth") end,
	desc = "What a mob is casting, under its plate. Gray with a shield means nobody can stop it." })
Add({ key = "stops", label = "Your interrupt", sub = true, words = "kick pummel counterspell silence stun stop", apply = Casts,
	shown = function() return Shy.Stops.Has(UnitClassBase("player")) end, enabled = With(Casting, CASTS_OFF),
	desc = "The bar lights up when you can stop the cast. It dims and counts down while yours is on cooldown." })
Add({ key = "castTarget", label = "Cast target", sub = true, words = "aimed at who spell target", apply = Shared(Casts),
	enabled = With(Casting, CASTS_OFF),
	desc = "Who the cast is aimed at, past the bar's end, in gold when that's you. Same as the game's Spell Target." })
Add({ key = "castTime", label = "Cast time left", sub = true, apply = CastTime, enabled = With(Casting, CASTS_OFF),
	get = function() return ns.Cast.Time() end,
	set = function(v) T.db.castTime = v == L.CAST_TIME and "look" or v end,
	default = function() return L.CAST_TIME end,
	desc = "Seconds left, at the right end of the cast bar." })

Add({ section = "Health" })
Add({ key = "execute", label = "Finisher range", words = "execute hammer of wrath line 20%", enabled = On,
	shown = function() return Shy.Finisher.At(UnitClassBase("player"), GetMaxPlayerLevel()) ~= nil end, apply = Health,
	desc = "A line marks where your finisher opens. Under it the plate glows gold." })
-- (The marks are the DoT tracker's to switch: this is one of the places they show, there only while it runs.)
Add({ key = "doom", label = "DoT marks", needs = "Dots", words = "dots damage over time kill as good as dead", enabled = On,
	shown = Tracking, apply = function() D.Tell(ns.Doom.Update) end,
	desc = "Your DoT damage still to come shows on nameplates here, with a check once it's enough for the kill." })

Add({ section = "Debuffs" })
Add({ key = "auras", label = "Your debuffs", words = "dots auras icons personal", enabled = On, apply = Shared(Relay),
	desc = "Your debuffs and your pet's, the one ending soonest first. Same as the game's Personal Debuffs." })
Add({ key = "auraMost", label = "Most of yours", sub = true, min = 1, max = 8, step = 1, apply = Relay,
	enabled = With(function() return T.db.auras end, "Your debuffs are off."),
	desc = "How many debuffs one plate shows before the rest are left out." })
Add({ id = "always", label = "Always show", button = "Pick", words = "sunder armor curse others whitelist", enabled = On,
	says = Picked("always"), run = function() ns.Picker.Open("always") end,
	desc = "Debuffs you want on every plate, whoever cast them. Sunder Armor, a curse, a slow." })
Add({ id = "never", label = "Never show", button = "Pick", words = "hide blacklist", enabled = On,
	says = Picked("never"), run = function() ns.Picker.Open("never") end,
	desc = "Debuffs you'd rather not see on a plate, yours included." })
Add({ key = "control", label = "Crowd control", words = "cc polymorph sheep sap trap stun shared big debuff", enabled = On,
	apply = Shared(Relay),
	desc = "Polymorph, Sap, traps and the like from anyone, bigger and left of the bar. Same as the game's Shared CC." })
Add({ key = "controlMost", label = "Most crowd control", sub = true, min = 1, max = 3, step = 1, apply = Relay,
	enabled = With(function() return T.db.control end, "Crowd control is off."),
	desc = "How many crowd control effects one plate shows." })
Add({ key = "steal", label = "Buffs you can remove", words = "dispel purge spellsteal mob buffs", enabled = On,
	apply = Shared(Relay),
	desc = "Enemy buffs you can dispel or steal, in a gold frame. Same as the game's Mob Buffs." })
Add({ key = "stealMost", label = "Most buffs", sub = true, min = 1, max = 4, step = 1, apply = Relay,
	enabled = With(function() return T.db.steal end, "Buffs you can remove are off."),
	desc = "How many of those buffs one plate shows." })
Add({ key = "auraSize", label = "Icon size", min = L.AURA_SCALE.min, max = L.AURA_SCALE.max, step = L.AURA_SCALE.step,
	format = Percent, settle = true, apply = Shared(Relay), words = "scale buff debuff",
	enabled = With(function() return T.db.auras or T.db.control or T.db.steal end, "All three kinds of icon are off."),
	desc = "How big the icons over the name are. Same as the game's Buff/Debuff Scale." })
Add({ key = "auraText", label = "Number size", sub = true, min = 8, max = 14, step = 1, settle = true, apply = Relay,
	words = "font text time timer stacks count", enabled = With(function() return T.db.auras or T.db.control or T.db.steal end, "All three kinds of icon are off."),
	desc = "How big the time left and the stacks on those icons are, at most: they never spill past the icon. Test plates shows them." })
Add({ note = "These go for every enemy. Changed in the game's options for NPCs or for players, they change for both." })
Add({ note = "Changes you make in a fight kick in after it. You can pick debuffs, but the game won't let anyone pick an enemy's buffs." })

Add({ section = "Threat" })
Add({ key = "threat", label = "Threat colors", default = true, words = "aggro tank display health bar color", enabled = On,
	apply = Shared(Colors),
	get = function() return T.db.threat ~= "off" end,
	set = function(v) T.db.threat = v and "auto" or "off" end,
	desc = "In a group, bars go green, orange, then red as you lose your hold. Same as the game's Aggro Display, Health Bar Color." })
Add({ note = "Blue means another tank has that mob." })
Add({ key = "threatWarn", label = "Threat warning", words = "aggro pull lose progressive", apply = Shared(Colors),
	enabled = With(function() return T.db.threat ~= "off" end, "Threat colors are off."),
	desc = "In a group, the bar pulses just before you pull a mob, or lose one as a tank. Same as the game's Progressive." })
Add({ key = "threatText", label = "Threat number", needs = "Threat", words = "aggro percent lead", enabled = On,
	apply = function() ns.Threat.Apply() end,
	desc = "How close you are to pulling your target, as a percent on its health bar. A tank sees the lead instead." })

Add({ section = "Names" })
Add({ key = "level", label = "Level", enabled = On, apply = Names,
	get = function() return ns.Plate.Level() end,
	set = function(v) T.db.level = v == L.LEVEL and "look" or v end,
	default = function() return L.LEVEL end,
	desc = "The level before the name of players and anything you can attack. Elites and rares always show theirs in a seal." })
Add({ key = "classColors", label = "Class colors", enabled = On,
	apply = Shared(function() D.Tell("UpdateName", "UpdateColor") end),
	desc = "Players' names and friends' health bars in class color. Same as the game's Nameplate Class Color for friends." })
Add({ key = "enemyColors", label = "Enemy class colors", words = "pvp horde alliance red", enabled = On,
	apply = Shared(function() D.Tell("UpdateName", "UpdateColor") end),
	desc = "Enemy players' bars in class color too, not red. Same as the game's Nameplate Class Color for enemies." })

Add({ section = "Your target" })
Add({ key = "combo", label = "Combo points", words = "pips", enabled = On,
	shown = function() return Class("ROGUE", "DRUID") end,
	apply = function() D.Tell("UpdateCombo") end,
	desc = "Five pips under your target's plate, gold to crimson as they fill." })
-- (Until you pick, the mark is the nameplate style's: the row shows what that gives.)
Add({ key = "target", label = "Target mark", words = "highlight line brackets corners", enabled = On, apply = Target,
	shows = function(v) return ns.Plate.MarkOf(v) end,
	items = {
		{ value = "lift", text = "Richer colors" },
		{ value = "line", text = "Line along the top" },
		{ value = "corners", text = "Corner brackets" },
		{ value = "none", text = "None" },
	},
	desc = "How your target's plate stands out. A line or brackets are in your color, gold for your focus." })
-- (Until you set it, your theme says. Set back to what that gives, it follows again.)
Add({ key = "grow", label = "Grow your target", words = "bigger larger size selected scale", enabled = On, apply = Relay,
	get = function() return ns.Plate.Grows() end,
	set = function(v) T.db.grow = v == L.GROW and "look" or v end,
	default = function() return L.GROW end,
	desc = "The plate you target gets bigger. The others keep their size." })
Add({ key = "small", label = "Small plates for minor mobs", words = "simplified simple pets totems weak size", enabled = On,
	apply = Relay,
	get = function() return ns.Plate.Small() end,
	set = function(v) T.db.small = v == L.SMALL and "look" or v end,
	default = function() return L.SMALL end,
	desc = "Weak mobs, pets and totems get a small bar with no name. Target one to see it all." })
Add({ key = "dim", label = "Other plates", min = 0.4, max = 1, step = 0.05, words = "fade opacity dim", enabled = On,
	apply = Target, format = function(v) return v >= 1 and "Not dimmed" or Percent(v) end,
	desc = "How visible the other plates stay while you have a target." })

Add({ section = "Try it" })
Add({ label = "Test plates", button = "Show / hide", words = "sample preview example", enabled = On,
	says = function() return ns.Test.On() and "On" or "Off" end,
	run = function() ns.Test.Toggle() end,
	desc = "Sample plates in the middle of your screen, one for each thing a plate tells you." })

Add({ note = "The game decides who gets a nameplate. You'll find that under Game in this window." })
Add({ note = "The game's own nameplate options work on these plates too. A row that says so is the same setting in both places." })

T:Settings(rows)

-- Your role picked or changed somewhere else: its row reads again.
Shy:On("SHY_THREAT_ROLE", function() Shy.Settings.Refresh() end)
Shy:On("SHY_ROLE", function() Shy.Settings.Refresh() end)
