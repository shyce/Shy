-- Our nameplates in place of the game's. This file has the defaults, the slash commands and the clean-up of
-- old saved settings.
--
-- "Plate" is our frame, "nameplate" is the game's frame it's attached to.
--
-- For other addons (Shy.addons.Plates):
--   :IsOn()                true while ShyPlates draws the nameplates
--   :Tag(nameplate, info)  puts your icon on a plate. info = { texture, coords, color, count,
--                          back / face / over = { coords, color, texture }, flat = the same (a square version for
--                          full plates), lead, mark }. nil clears it. Returns false if the plate isn't ours.
--                          Pass a new table for a change. Editing the old one does nothing
--   :Room(nameplate)       frame, full, left, right, top, half, lift, tall (see Plate:Room), or nil if not ours
--   :Test(on), :Testing()  sample plates on the screen (Test.lua). They go away in combat
-- Bus events:
--   SHY_NAMEPLATE (unit)              a plate was attached
--   SHY_NAMEPLATES                    all plates were turned on or off
--   SHY_NAMEPLATE_GONE (nameplate, unit)  sent before a plate is detached. unit can be nil
-- SHY_PLATE is ShyFrames' event, not ours.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Plates",
	category = "combat",
	rest = { on = false },   -- brings the game's nameplates back when the addon is turned off
	icon = "Interface\\AddOns\\ShyPlates\\Media\\ShyPlates",
	smallIcon = "Interface\\AddOns\\ShyPlates\\Media\\ShyPlatesSmall",
	savedVariables = "ShyPlatesDB",
	recommend = function() return { { round = 2, key = "stack", value = "all" } } end,
	-- `settings` go into a setup code you share. `mine` never does.
	share = { settings = "always auraMost auraSize auraText auras bar border calm castTarget castTime casts classColors combo control controlMost "
		.. "dim doom enemyColors execute font friendNames friendPlayers grow health level nameSize never npc on ownPet pet pets player room scale small stack "
		.. "stackTall steal stealMost stops target threat threatText threatWarn titles wallFoes walls width",
		mine = "revealed" },
	-- The game keeps its nameplate settings per account, so what we saved about them is per account too. npcsAway and
	-- friendsOff remember which nameplates you hid in the game (Driver.lua).
	-- The rest are the names of the updates in OnLoad. Without them here, a reset would run those again.
	keep = { cvars = true, seen = true, gameWas = true, simplePick = true, npcsAway = true, friendsOff = true,
		partsByLook = true, stackAll = true, stackGame = true, ownPetBack = true, wallsHide = true, kindSizes = true,
		playerWidth = true, widthFollows = true, nameSizeFollows = true, levelFollows = true, castTimeFollows = true,
		targetFollows = true },
	defaults = {
		on = true,
		-- "look" means the theme decides until you pick something yourself.
		--
		-- scale, width, nameSize and health here are for enemies. player (friendly players), npc (friendly NPCs,
		-- pets and totems) and pet (your own pet) have separate values.
		scale = 1,
		width = "look",         -- or a number
		stack = true,           -- we make everyone's plates stack. false once you pick: then the game's setting is used
		room = "all",           -- the space a stacked plate takes: "all" (with debuffs and cast) | "bar" (name and bar)
		stackTall = 1,          -- multiplies the height of that space, 1 to 2.5
		border = "look",        -- "look" | "game" | "theme" | "none"
		bar = "look",           -- "look" | "game" | "theme"
		font = "look",          -- "look" | "shy" | "game"
		nameSize = "look",      -- or a number
		player = { scale = 1, width = "look", nameSize = "look", health = "hurt" },
		npc = { scale = 1, width = "look", nameSize = "look", health = "hurt" },
		pet = { scale = 0.9, width = "look", nameSize = "look", health = "hurt" },
		level = "look",         -- true | false | "look". Only on players and things you can attack
		health = "hurt",        -- "off" | "hurt" (percent, hidden at full health) | "percent" | "value" | "both"
		execute = true,         -- a line at the health where your finisher works
		classColors = true,     -- players' names and friendly players' bars
		enemyColors = false,    -- enemy players' bars. Off: red, or yellow if they can't attack you
		threat = "auto",        -- "auto" (colors by your role, Shy.ThreatRole) | "off"
		target = "look",        -- "look" | "lift" (brighter colors) | "line" | "corners" | "none"
		grow = "look",          -- true | false | "look"
		small = "look",         -- true | false | "look"
		dim = 0.7,              -- opacity of the other plates while you have a target
		walls = "hide",         -- plates behind walls, out of combat: "hide" | "fade" (a faded name) | "full"
		wallFoes = true,        -- players who can attack you always show behind walls
		casts = true,
		castTime = "look",      -- true | false | "look"
		auras = true,           -- your debuffs
		control = true,         -- crowd control from anyone
		steal = true,           -- buffs you can remove
		auraSize = 1,
		auraText = 11,
		auraMost = 5,
		controlMost = 1,
		stealMost = 2,
		always = {},            -- [spell ID of rank 1] = true. Shown whoever cast them
		never = {},             -- [spell ID of rank 1] = true
		stops = true,           -- the cast bar shows whether you can interrupt
		castTarget = true,
		threatWarn = true,      -- the bar pulses just before you gain or lose a mob
		threatText = false,     -- your threat on your target. Needs ShyThreat
		combo = true,
		doom = true,            -- damage your DoTs have left to do, and a check mark once it's enough to kill
		calm = false,           -- enemies out of combat show only a name
		friendPlayers = "bar",  -- "bar" | "name"
		friendNames = true,     -- friendly NPCs, pets and totems show only a name
		titles = true,          -- what an NPC does, or a pet's owner, under the name
		pets = false,           -- friends' pets, totems and guardians get a nameplate
		ownPet = true,          -- your own pet gets a health bar
		cvars = {},             -- game settings as they were before we changed them
		seen = {},              -- game settings we share (Game.lua), as we last read them
		gameWas = {},           -- the same settings, as they were before we first wrote them
		simplePick = false,     -- you changed the game's Simplify Nameplates yourself, so we leave it alone
		revealed = 0,           -- the last REVEALED this profile has had
	},
})
ns.T = T

ns.MEDIA = "Interface\\AddOns\\ShyPlates\\Media\\"

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

-- Runs fn after every settings change.
local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

function ns.Apply()
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLoad()
	ns.late = IsLoggedIn()   -- true when the addon was turned on mid-session

	-- Updates to settings saved by older versions. `Once` runs each a single time, on every profile. Its name must be
	-- in `keep` above.
	--
	-- "shy" used to be the default font.
	self:Once("partsByLook", function(db) if db.font == "shy" then db.font = "look" end end)
	-- "enemies" used to be the default.
	self:Once("stackAll", function(db) if db.stack == "enemies" then db.stack = "all" end end)
	-- `stack` used to be "all", "enemies" or "game". Now it's true or false. "enemies" set the game's setting, so
	-- forgetting the saved copy keeps that choice.
	self:Once("stackGame", function(db)
		local had = db.stack
		db.stack = had ~= "game" and had ~= "enemies"
		if had == "enemies" and type(db.cvars) == "table" then db.cvars.nameplateStackingTypes = nil end
	end)
	-- One version turned this off by itself.
	self:Once("ownPetBack", function(db) db.ownPet = true end)
	-- `walls` used to be true or false.
	self:Once("wallsHide", function(db) db.walls = db.walls == false and "full" or "hide" end)
	-- All kinds used to share one set of sizes, with petSize on top for your pet. A saved profile can lack values that
	-- were never changed, so the old defaults fill in.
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
	-- 100 used to be the default for friendly players.
	self:Once("playerWidth", function(db)
		if type(db.player) == "table" and db.player.width == 100 then db.player.width = db.width or 124 end
	end)
	-- From here on, a value equal to the old default becomes "look". There's no way to tell if it was picked.
	self:Once("widthFollows", function(db)
		if db.width == 124 then db.width = "look" end
		for _, kind in ipairs({ "player", "npc", "pet" }) do
			if type(db[kind]) == "table" and db[kind].width == 124 then db[kind].width = "look" end
		end
	end)
	self:Once("nameSizeFollows", function(db)
		if db.nameSize == 11 then db.nameSize = "look" end
		for _, kind in ipairs({ "player", "npc", "pet" }) do
			if type(db[kind]) == "table" and db[kind].nameSize == 11 then db[kind].nameSize = "look" end
		end
	end)
	self:Once("levelFollows", function(db) if db.level == true then db.level = "look" end end)
	self:Once("castTimeFollows", function(db) if db.castTime == true then db.castTime = "look" end end)
	self:Once("targetFollows", function(db) if db.target == "lift" then db.target = "look" end end)
	-- "glow" is a choice that was removed.
	if self.db.target == "glow" then self.db.target = "look" end
	-- Your role used to be picked here. It's one choice for all Shy addons now.
	if self.db.threat == "tank" or self.db.threat == "dps" then
		Shy.AdoptThreatRole(self.db.threat)
		self.db.threat = "auto"
	end
	-- The font for the names the game draws itself, on units past its limit of 40 nameplates. The game reads these
	-- once at login, so a new font only shows there after the next login.
	if self.db.on and ns.Plate.Part("font") == "shy" then
		UNIT_NAME_FONT = Shy.FONT_ROUNDED
		UNIT_NAME_FONT_ROMAN = Shy.FONT_ROUNDED
		UNIT_NAME_FONT_CYRILLIC = Shy.FONT_ROUNDED
	end
end

-- Raise this to run Driver's Reveal (which turns the game's nameplates on) once more on every profile. Do it when
-- Reveal turns on more than before, or when a bug left players without nameplates.
local REVEALED = 3

-- `revealed` is per profile, so it can't be in `keep`. Defaults keeps it, or nameplates you hid would come back at the
-- next login.
local ResetDB = T.ResetDB
function T:ResetDB()
	local revealed = self.db and self.db.revealed
	ResetDB(self)
	if self.db then self.db.revealed = revealed end
end

function T:OnLogin()
	ns.Driver.Start()
	-- Only once, so nameplates you hide afterwards stay hidden.
	if self.db.on and (ns.late or self.db.revealed ~= REVEALED) then
		-- Saved once it's done. In combat it waits, and you could log out before that.
		-- During a first setup (late, on a profile that never had it) there's no chat message.
		ns.Driver.Reveal(function() self.db.revealed = REVEALED end, ns.late and self.db.revealed == 0)
	end
end

local function Switch(on)
	local was = T.db.on
	Shy.Settings.Change("Plates", "on", on)
	-- Change does nothing when it's already on, but nameplates hidden in the game's options should still come back.
	if on and was then ns.Driver.Reveal() end
	if on then
		T:Print("nameplates on.")
	elseif InCombatLockdown() then
		T:Print("the game's nameplates come back after the fight.")
	else
		T:Print("the game's nameplates are back.")
	end
end

T:Command("on", "use these nameplates", function() Switch(true) end)
T:Command("off", "go back to the game's nameplates", function() Switch(false) end)
-- For bug reports about a pet's nameplate, so it has no help text and isn't listed.
T:Command("pet", nil, function()
	local U, D = ns.Units, ns.Driver
	local function Say(what, value)
		if issecretvalue(value) then value = "(secret)" end
		T:Print(("%s: |cffffffff%s|r"):format(what, tostring(value)))
	end
	if not UnitExists("pet") then return T:Print("you have no pet out.") end
	local plate = D and D.Own and D.Own()
	Say("nameplate from ShyPlates", plate ~= nil)
	if plate then
		Say("... shown as", plate.mode)
		Say("... whose pet", U.Minion(plate.unit))
		Say("... its layer", plate.root:GetFrameStrata() .. " (other nameplates: " .. plate.layer .. ")")
		Say("... its level", plate.root:GetFrameLevel() .. " (its nameplate: " .. plate.nameplate:GetFrameLevel() .. ")")
		Say("... clear of the game's fading", plate.root:IsIgnoringParentAlpha())
		-- Measuring a nameplate, or a frame anchored to one, can raise an error.
		local function Scale(frame)
			local ok, scale = pcall(frame.GetEffectiveScale, frame)
			if not ok then return "can't be read" end
			if issecretvalue(scale) then return "secret" end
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
