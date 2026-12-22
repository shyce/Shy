-- ShyPlates: replacement nameplates. Registration, defaults and commands.
--
-- API (Shy.addons.Plates):
--   :IsOn()                true while ShyPlates draws the nameplates
--   :Tag(nameplate, info)  another addon's icon on a plate. info = { texture, coords, color, count,
--                          back / face / over = { coords, color, texture }, flat = the same (its square form, drawn
--                          alone in a full plate's compartment), lead, mark }; nil clears; false if not our plate.
--                          The list is kept as given, and one that draws as the last did asks nothing of the game:
--                          give another list for a change, never the same one written to
--   :Room(nameplate)       frame, full, left, right, top, half, lift, tall (see Plate:Room); nil if not our plate
--   :Test(on), :Testing()  sample plates on the screen, one for each thing a plate says (Test.lua); gone in a fight
-- Bus: SHY_NAMEPLATE (unit) plate attached, SHY_NAMEPLATES all plates switched,
-- SHY_NAMEPLATE_GONE (nameplate, the unit leaving it if one is) fired before a plate detaches. SHY_PLATE belongs to ShyFrames.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Plates",
	category = "combat",
	rest = { on = false },   -- off with no reload: the game's nameplates back
	icon = "Interface\\AddOns\\ShyPlates\\Media\\ShyPlates",
	smallIcon = "Interface\\AddOns\\ShyPlates\\Media\\ShyPlatesSmall",
	savedVariables = "ShyPlatesDB",
	-- (Asked of whoever set up before, while the game isn't stacking everyone's nameplates.)
	recommend = function() return { { round = 2, key = "stack", value = "all" } } end,
	-- What a code of your setup carries. `mine` stays yours.
	share = { settings = "always auraMost auraSize auraText auras bar border calm castTarget castTime casts classColors combo control controlMost "
		.. "dim doom enemyColors execute font friendNames friendPlayers grow health level nameSize never npc on ownPet pet pets player room scale small stack "
		.. "stackTall steal stealMost stops target threat threatText threatWarn titles wallFoes walls width",
		mine = "revealed" },
	-- (The game's settings are the account's: what they were before is too, whatever profile is in use.)
	keep = { cvars = true, stackGame = true, seen = true, gameWas = true, simplePick = true },
	defaults = {
		on = true,
		-- An enemy's plate (anything you can fight). Each other kind has its own, in a table: player (a friendly
		-- player), npc (a friendly NPC, pet or totem) and pet (your own pet's plate).
		scale = 1,              -- the whole plate
		width = "look",         -- the housing: a number once you set one, your theme's until then (Layout's L.WIDTH)
		stack = true,           -- the plates make everyone stack while they are on, until you pick who stacks: then
		                        -- false, and the game's own setting (the Stacking row reads and writes it) is yours
		room = "all",           -- what a plate keeps clear of other plates when the game stacks them: "all" (its
		                        -- debuffs and cast row too) | "bar" (its name and bar)
		stackTall = 1,          -- that room made taller: 1 (as it is) to 2.5 times its height
		-- The plate's parts: "look" (the game's while the look wears the game's art, ours otherwise) or one picked.
		border = "look",        -- "look" | "game" | "theme" | "none"
		bar = "look",           -- the bars' fill: "look" | "game" | "theme"
		font = "look",          -- "look" | "shy" | "game"
		nameSize = "look",      -- a name: a number once you set one, your theme's until then (Layout's L.NAME_SIZE)
		-- (Friends' bars as big as enemies', so the two compare at a glance; your pet's, over the rest, a little smaller.)
		player = { scale = 1, width = "look", nameSize = "look", health = "hurt" },
		npc = { scale = 1, width = "look", nameSize = "look", health = "hurt" },
		pet = { scale = 0.9, width = "look", nameSize = "look", health = "hurt" },
		level = "look",         -- the level before the name of a player and of anything you can attack: on or off
		                        -- once you set it, your theme's until then (Layout's L.LEVEL)
		health = "hurt",        -- the number on the bar: "off" | "hurt" (percent once it is hurt) | "percent" | "value" |
		                        -- "both" (the value, then the percent)
		execute = true,         -- a line at the health your finisher needs
		classColors = true,     -- players' names and friends' bars in their class color
		enemyColors = false,    -- enemy players' bars in their class color too (else red, or yellow while they can't fight you)
		threat = "auto",        -- "auto" (threat colors, read as the family reads you: Shy.ThreatRole) | "off"
		target = "look",        -- what marks your target's plate: "look" (the nameplate style's say, else "lift") |
		                        -- "lift" (its own colors richer and lighter) | "line" | "corners" (in your color) | "none"
		grow = "look",          -- your target's plate grows: on or off once you set it, your theme's until then (L.GROW)
		small = "look",         -- a minor mob's plate is small and bare until you target it: the same way (L.SMALL)
		dim = 0.7,              -- how much of the other plates is left while you have a target
		walls = "hide",         -- a plate behind a wall: "hide" (gone unless it's in a fight) | "fade" (a faded name
		                        -- unless it's in a fight) | "full"; your target always shows
		wallFoes = true,        -- a player who can attack you stays in view behind walls, as one in a fight
		casts = true,
		castTime = "look",      -- the seconds left of a cast: on or off once you set it, your theme's until then
		auras = true,           -- what you put on it
		control = true,         -- crowd control from anyone, larger
		steal = true,           -- its buffs you could take off it
		auraSize = 1,
		auraText = 11,
		auraMost = 5,           -- how many of your debuffs a plate shows at most
		controlMost = 1,        -- how many crowd control effects
		stealMost = 2,          -- how many buffs you can remove
		always = {},            -- debuffs shown whoever cast them: first rank -> true
		never = {},             -- debuffs never shown
		stops = true,           -- the cast bar says whether you can stop the cast
		castTarget = true,      -- who a cast is aimed at, past the bar's end
		threatWarn = true,      -- the bar's light breathes just before a mob changes hands
		threatText = false,     -- your threat on your target as a number (with the threat meter)
		combo = true,
		doom = true,            -- what your damage over time still has to deal, and a check once it is enough
		calm = false,           -- enemies are a name until they matter
		friendPlayers = "bar",  -- a friendly player: "bar" (a full plate with their health) | "name"
		friendNames = true,     -- friendly NPCs, pets and totems are a name
		titles = true,          -- what an NPC does, under its name; whose a pet is, under its
		pets = false,           -- friends' pets, totems and guardians get a nameplate (a small name), not the game's own name
		ownPet = true,          -- your own pet (any: a tamed beast, a demon, a mind you took over) gets a full plate
		cvars = {},             -- game settings as they were before ShyPlates changed them
		-- The game's settings that are plate settings too (Game.lua), the account's: each as the plates last read it,
		-- and as it was before the plates first wrote it.
		seen = {},
		gameWas = {},
		simplePick = false,     -- you changed the game's Simplify Nameplates yourself: friends are no longer held off it
		revealed = 0,           -- which pass of making the game's nameplates show this profile has had (REVEALED)
	},
})
ns.T = T

ns.MEDIA = "Interface\\AddOns\\ShyPlates\\Media\\"

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

-- A settings change reruns every function registered with ns.OnApply.
local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

function ns.Apply()
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLoad()
	ns.late = IsLoggedIn()   -- (loaded after you logged in: just turned on)
	-- (The font was ours or the game's before it could follow the look: the rounded one, never picked, follows it.)
	self:Once("partsByLook", function(db) if db.font == "shy" then db.font = "look" end end)
	-- (Only enemies stacked before: friends and your pet piled up. Everyone stacks now, unless the game's is picked.)
	self:Once("stackAll", function(db) if db.stack == "enemies" then db.stack = "all" end end)
	-- (Who stacks was a word of ours, held over the game's setting. It is the game's own setting now: everyone stacks
	-- until you pick. Only enemies was a pick, so it stays as the game has it. Left to the game stays so.)
	self:Once("stackGame", function(db)
		local had = db.stack
		db.stack = had ~= "game" and had ~= "enemies"
		if had == "enemies" and type(db.cvars) == "table" then db.cvars.nameplateStackingTypes = nil end
	end)
	-- (Your pet's plate was turned off for a while, unasked: on again.)
	self:Once("ownPetBack", function(db) db.ownPet = true end)
	-- (Behind walls was on or off. Fading was the default, so a plate behind a wall hides now; off stays in full.)
	self:Once("wallsHide", function(db) db.walls = db.walls == false and "full" or "hide" end)
	-- (Every plate had the enemies' sizes, your pet's a share of them: each kind starts from what it had.)
	-- (A saved profile may hold only what was changed: the rest is as shipped.)
	self:Once("kindSizes", function(db)
		local scale, width, size, health = db.scale or 1, db.width or 124, db.nameSize or 11, db.health or "hurt"
		for _, kind in ipairs({ "player", "npc", "pet" }) do
			local look = type(db[kind]) == "table" and db[kind] or {}
			db[kind] = look
			look.scale, look.nameSize, look.health = scale, size, health
			look.width = width
		end
		db.pet.scale = math.max(0.6, math.min(1.5, scale * (db.petSize or 0.9)))
		db.petSize = nil
	end)
	-- (Friendly players' bars were narrower for a while: as wide as enemies' again, unless you set another width.)
	self:Once("playerWidth", function(db)
		if type(db.player) == "table" and db.player.width == 100 then db.player.width = db.width or 124 end
	end)
	-- (A width follows your theme until you set one. The width that shipped was never told from one you set.)
	self:Once("widthFollows", function(db)
		if db.width == 124 then db.width = "look" end
		for _, kind in ipairs({ "player", "npc", "pet" }) do
			if type(db[kind]) == "table" and db[kind].width == 124 then db[kind].width = "look" end
		end
	end)
	-- (A name's size follows your theme the same way.)
	self:Once("nameSizeFollows", function(db)
		if db.nameSize == 11 then db.nameSize = "look" end
		for _, kind in ipairs({ "player", "npc", "pet" }) do
			if type(db[kind]) == "table" and db[kind].nameSize == 11 then db[kind].nameSize = "look" end
		end
	end)
	-- (The level too. On was what shipped, never told from a pick. Off was always a pick.)
	self:Once("levelFollows", function(db) if db.level == true then db.level = "look" end end)
	self:Once("castTimeFollows", function(db) if db.castTime == true then db.castTime = "look" end end)
	-- (The mark follows the nameplate style until you pick one. Richer colors was what shipped, never told from a pick,
	-- and the light once laid round the plate is those colors now.)
	self:Once("targetFollows", function(db) if db.target == "lift" then db.target = "look" end end)
	if self.db.target == "glow" then self.db.target = "look" end
	-- (How you are read was the plates' own pick before the family had one: carried over once.)
	if self.db.threat == "tank" or self.db.threat == "dps" then
		Shy.AdoptThreatRole(self.db.threat)
		self.db.threat = "auto"
	end
	-- The names the game writes itself, over the units past its 40 nameplates (Driver.lua), in the plates' font.
	-- The engine reads these once at login, so a change applies from the next login.
	if self.db.on and ns.Plate.Part("font") == "shy" then
		UNIT_NAME_FONT = Shy.FONT_ROUNDED
		UNIT_NAME_FONT_ROMAN = Shy.FONT_ROUNDED
		UNIT_NAME_FONT_CYRILLIC = Shy.FONT_ROUNDED
	end
end

-- Which pass of showing the game's nameplates a profile has had (Driver's Reveal): raised when another addon of the
-- family could have hidden them since (the NPC names tweak gave its kept settings back over the plates), or when the
-- pass shows more (3: friendly NPCs' plates).
local REVEALED = 3

function T:OnLogin()
	ns.Driver.Start()
	-- Just turned on, or on before plates could make the game show its nameplates: shown now (once, then yours).
	if self.db.on and (ns.late or self.db.revealed ~= REVEALED) and not InCombatLockdown() then
		ns.Driver.Reveal()
		self.db.revealed = REVEALED
	end
end

local function Switch(on)
	T.db.on = on
	ns.Apply()
	if on then ns.Driver.Reveal() end
	T:Print(on and "nameplates on." or "default nameplates are back.")
end

T:Command("on", "use these nameplates", function() Switch(true) end)
T:Command("off", "go back to the default nameplates", function() Switch(false) end)
-- What your pet's plate reads, said in chat: for when it isn't drawn as you expect.
T:Command("pet", "say what your pet's nameplate reads", function()
	local U, D = ns.Units, ns.Driver
	local function Say(what, value)
		if issecretvalue(value) then value = "(kept by the game)" end
		T:Print(("%s: |cffffffff%s|r"):format(what, tostring(value)))
	end
	if not UnitExists("pet") then return T:Print("you have no pet out.") end
	local plate = D and D.Own and D.Own()
	Say("its nameplate is ours", plate ~= nil)
	if plate then
		Say("... drawn as", plate.mode)
		Say("... read as", U.Minion(plate.unit))
		Say("... its layer", plate.root:GetFrameStrata() .. " (other plates: " .. plate.layer .. ")")
		Say("... its level", plate.root:GetFrameLevel() .. " (its nameplate: " .. plate.nameplate:GetFrameLevel() .. ")")
		Say("... clear of the game's fading", plate.root:IsIgnoringParentAlpha())
		-- (A nameplate, and what hangs from one, may refuse to be measured: said as such.)
		local function Scale(frame)
			local ok, scale = pcall(frame.GetEffectiveScale, frame)
			if not ok then return "can't be read" end
			if issecretvalue(scale) then return "kept by the game" end
			return ("%.2f"):format(scale)
		end
		Say("... its size", Scale(plate.root) .. " (its nameplate: " .. Scale(plate.nameplate) .. ", the UI: "
			.. Scale(UIParent) .. ", the world: " .. Scale(WorldFrame) .. ")")
	end
	local kinds = Enum.NamePlateStackType
	Say("enemies stack", C_CVar.GetCVarBitfield("nameplateStackingTypes", kinds.Enemy))
	Say("friends stack", C_CVar.GetCVarBitfield("nameplateStackingTypes", kinds.Friendly))
	Say("the setting", T.db.ownPet and "on" or "off")
end)
