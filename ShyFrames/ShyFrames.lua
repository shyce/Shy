-- ShyFrames: unit frames for player, target, target's target, pet, focus, bosses, party and party pets.
-- The frames are secure buttons. Never move, size, show or hide them in combat (ns.AfterCombat).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyFrames\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Frames",
	category = "combat",
	icon = MEDIA .. "ShyFrames",
	smallIcon = MEDIA .. "ShyFramesSmall",
	savedVariables = "ShyFramesDB",
	-- `mine` is personal: where the game's layout had your frames.
	share = { settings = "barAlign border cell control decimals doom druidText fade fill glow grid hawks healthHover healthInk healthText height hideBlizzard hoverScope hurtOnly mend mood nameSize "
		.. "numberOutline numberSize numberStyle partyShape partyYou portrait powerHover powerIdle powerInk powerText press raid rest separator totems units", places = "size", mine = "gameAt gamePlaces" },
	-- Off without a reload. Every frame's switch goes off and the game's frames come back, out of combat.
	rest = { ["units.player"] = false, ["units.target"] = false, ["units.targettarget"] = false, ["units.pet"] = false,
		["units.focus"] = false, ["units.boss"] = false, ["units.party"] = false, ["units.partypet"] = false, ["raid.on"] = "game" },
	defaults = {
		units = { player = true, target = true, targettarget = true, pet = true, focus = true, boss = true, party = true, partypet = true },
		hideBlizzard = true,
		-- "look" uses the game's parts while the look wears the game's art, and ours otherwise.
		border = "look",       -- "look" | "game" | "theme" | "none"
		fill = "look",         -- the bars' fill: "look" | "game" | "theme"
		gameAt = false,        -- where the game's layout in use has its unit frames (Place.lua)
		gamePlaces = {},       -- the same for each layout you've used, by its key
		newPlaces = false,     -- this account got the addon after version 6.3.0 (P.NewPlaces)
		fade = false,
		doom = true,           -- damage your DoTs still have to deal, on the target's bar (ShyDots)
		mend = true,           -- healing your HoTs still have to do, at the end of a friend's health (ShyHots)
		size = 0.94,           -- two 248 wide plates span ShyDock's 468 wide housing
		nameSize = "theme",    -- names' size: "theme" (the theme's, Theme.NameBoost), or points larger (smaller below 0)
		grid = "auto",         -- the party as a healing grid: "auto" (while you're the healer), "on" or "off"
		-- partyShape: "console" (fits the space your layout leaves), "row", "column" or "grid" (two across, three with you).
		-- partyYou: your own cell among them: "grid" (only in the healing grid), "on" or "off".
		partyShape = "console",
		partyYou = "grid",
		-- Raid.lua. on: the game's raid frames ("game") or ours ("ours"). order: "group", "role" or "class".
		-- shape: each group as a column or row ("auto" follows the game's layout).
		-- line: cells per line by role or class. pets: the raid's pets under it.
		raid = { on = "game", order = "group", shape = "auto", line = 5, pets = false },
		-- Party and raid cells. text: "missing", "percent", "current" or "none". hover: "exact", "both", "percent" or
		-- "off". power: who gets a power line ("auto" is the whole party and a raid's healers, "all" or "none").
		-- fill: "class", or "dark" (dark while full, missing health in class color).
		cell = { text = "missing", hover = "exact", power = "auto", fill = "class" },
		-- Per kind: "none", "class", "face" (2D) or "head" (3D). style: "ours" (inset square) or "blizzard" (round).
		-- "look" on any of those follows the unit style worn (Portrait.Pick).
		-- ring: "look", "accent" or "class" (Portrait.lua). level: a level badge on the round picture, you and target.
		portrait = { pair = "look", small = "look", party = "look", style = "look", ring = "look", level = true },
		mood = true,           -- a hunter pet's mood on its frame (Mood.lua)
		hawks = true,          -- a hunter's hawks by the pet's frame (Totems.lua)
		totems = true,         -- a shaman's totems by your frame (Totems.lua)
		rest = true,           -- the game's zzz on your frame while resting (Rest.lua)
		glow = true,           -- gold while resting, red while attacking, on you and your pet (Glow.lua)
		hurtOnly = false,      -- health numbers hide until someone takes damage or you hover the bar (Plate:HurtOnly)
		height = "game",       -- your frame and your target's: "game" (as tall as the game's) or "compact" (L.HEIGHTS)
		healthText = "percent",
		healthHover = "exact",
		powerText = "percent",
		powerIdle = false,     -- hide full mana or energy and empty rage until it moves or you hover the bar
		powerHover = "exact",
		druidText = "percent", -- a shapeshifted druid's mana readout: "percent", "current", "both", "plain" or "none"
		hoverScope = "bar",    -- "bar" (only the bar under your cursor) or "frame" (every bar on the hovered frame)
		numberStyle = "short", -- resting numbers: "short" (32.0k), "veryshort" (32k), "exact" (32,000) or "plain" (32000)
		decimals = 0,          -- percentages: 0 (78%), "low" (4.2% below 10%) or 1 (78.1%)
		separator = "slash",   -- multi-part numbers: "slash" (25k / 32k | 78%), "parens" (25k / 32k (78%)), "compact" (25k/32k · 78%)
		-- "look" (the unit style's, L.NUMBERS), "outer" (away from portrait), "right", "center", "left", "inner", "split"
		barAlign = "look",
		numberSize = 0,        -- points added to bar number sizes (-2 to 4)
		numberOutline = "outline", -- "outline", "shadow" or "thick"
		healthInk = "warm",    -- "warm" (warm below 35%), "clean", "gradient" or "class"
		powerInk = "match",    -- "match" (crisp white), "power" (resource color), "gradient" or "steps"
		control = true,        -- crowd control covers the portrait while it lasts
		press = true,          -- a click bound to a spell casts on the down (Clicks.lua)
		-- [class][input] = "target", "menu", a spell name or a spell ID (Clicks.lua).
		clicks = {},
	},
	keep = { clicks = true, portraitsMoved = true, portraitsFollow = true, numbersMoved = true, alignMoved = true, alignFollows = true, profilesMoved = true, newPlaces = true },   -- a reset keeps these
})
ns.T = T

-- Whether the party should be the healing grid. With "auto", while you're the healer (Shy.Role).
function ns.GridWanted()
	local mode = T.db.grid
	if mode == "on" then return true end
	if mode == "off" then return false end
	return Shy.Role() == "healer"
end

-- Whether it is the grid now. Secure frames switch only out of combat, when Place.lua lays them out (ns.TakeGrid).
-- Everything else reads this, not ns.GridWanted.
local grid = false
function ns.Grid()
	return grid
end

function ns.TakeGrid()
	grid = ns.GridWanted()
	return grid
end

-- Whether you have a cell in the party (T.db.partyYou). By default only in the healing grid, so you can click-heal
-- yourself. `inGrid` defaults to ns.Grid.
function ns.YouIn(inGrid)
	local you = T.db.partyYou
	if you == "on" then return true end
	if you == "off" then return false end
	if inGrid == nil then inGrid = grid end
	return inGrid and true or false
end

-- The test party fills empty party seats with samples (F.SAMPLES). It's on during Edit Mode (Shy.HUD.Sampling) or
-- when asked (T:Test). It never survives a reload. It switches with the frames (ns.TakeSample). The game hides the
-- samples in combat.
local testing, sampling = false, false
function ns.SampleWanted()
	return (testing or Shy.HUD.Sampling(Shy.HUD.Find("shyframes-party"))) and T.db.units.party == true
end

function ns.Sampling()
	return sampling
end

function ns.TakeSample()
	sampling = ns.SampleWanted()
	return sampling
end

-- Turns the test party on or off, or toggles it with nil. Returns whether it's on.
function T:Test(on)
	if on == nil then on = not testing end
	testing = on and true or false
	if ns.Place and ns.Place.boxes.party then ns.Place.Reseat() end   -- only once the frames exist
	if ns.RefreshOptions then ns.RefreshOptions() end
	return testing
end

function T:Testing()
	return testing
end

-- Whether samples fill empty seats now. ShyBuffs marks their cells as it would in combat.
function T:Sampling()
	return sampling
end

local started

local jobs, order = {}, {}   -- key -> job, and the keys in queue order
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:SetScript("OnEvent", function(_, event)
	-- A secure box is hidden for all of combat. So our frames leave their boxes here, even with Edit Mode open.
	-- The game locks frames right after this event.
	if event == "PLAYER_REGEN_DISABLED" then
		if not InCombatLockdown() then
			if ns.Place and ns.Place.Out then ns.Place.Out() end
			if ns.Raid and ns.Raid.Out then ns.Raid.Out() end
		end
		return
	end
	-- After combat, frames go back into their boxes while Edit Mode is still open.
	if ns.Place and ns.Place.House then ns.Place.House() end
	if ns.Raid and ns.Raid.House then ns.Raid.House() end
	local todo, keys = jobs, order
	jobs, order = {}, {}
	for _, key in ipairs(keys) do todo[key]() end
end)

-- Runs fn now, or after combat. One job per key: a repeat replaces the queued one. Returns true if it ran now.
function ns.AfterCombat(key, fn)
	if not InCombatLockdown() then
		fn()
		return true
	end
	if not jobs[key] then order[#order + 1] = key end
	jobs[key] = fn
	return false
end

-- Applies every setting. Safe at any time.
function T:Apply()
	if not started then return end
	local placed = ns.Place.Apply(true)   -- waits for combat. When it runs now, it draws every frame but the raid.
	if ns.Raid then ns.Raid.Apply() end
	if not placed then
		ns.Frames.Redraw()
	elseif ns.Raid then
		ns.Raid.Redraw()
	end
	ns.Fader.Apply()
	ns.Blizzard.Apply()
	if ns.Totems then ns.AfterCombat("totems", ns.Totems.Apply) end   -- once the game's player frame is ours or not
	if ns.Clicks then ns.Clicks.Apply() end
	-- ShyDock and ShyBuffs listen for this (T:IconStart).
	Shy:Fire("SHY_FRAMES")
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- What "look" means for each portrait setting when the unit frame style doesn't set it.
ns.PORTRAIT_OURS = { pair = "head", small = "head", party = "face", style = "blizzard" }

-- One-time migration. If all portraits are still off and inset, they take today's defaults. Any pick keeps them.
-- A "steel" ring becomes "look", since every look has a ring.
-- Portraits still at their old defaults become "look". That shows the same, unless the unit frame style overrides it.
function ns.NewPortraits(db)
	local p = db.portrait or {}   -- a profile's copy may not have it
	if p.ring == "steel" then p.ring = "look" end
	if not db.portraitsMoved then
		db.portraitsMoved = true
		if p.pair == "none" and p.small == "none" and p.party == "none" and p.style == "ours" then
			local d = T.defaults.portrait
			p.pair, p.small, p.party, p.style = d.pair, d.small, d.party, d.style
		end
	end
	if not db.portraitsFollow then
		db.portraitsFollow = true
		if p.pair == "head" and p.small == "head" and p.party == "face" and p.style == "blizzard" then
			p.pair, p.small, p.party, p.style = "look", "look", "look", "look"
		end
	end
end

-- One-time migration. The old "smart" health text becomes percent with exact hover. Bar alignment "right" becomes
-- "outer", and "outer" becomes "look", which is the same in every look that says nothing. Any other pick stays.
function ns.NewNumbers(db)
	if not db.alignMoved then
		db.alignMoved = true
		if db.barAlign == nil or db.barAlign == "right" then db.barAlign = "outer" end
	end
	if not db.alignFollows then
		db.alignFollows = true
		if db.barAlign == "outer" then db.barAlign = "look" end
	end
	if db.numbersMoved then return end
	db.numbersMoved = true
	if db.healthText == "smart" then
		db.healthText = "percent"
		db.hurtOnly = false
	end
end

-- Both migrations above, for the other profiles' copies. Their flags are account-wide, so a copy made before them kept
-- its old values and brought them back when its character logged in. The current settings may have come from such a copy,
-- so they're moved again too, but only if there are copies.
function ns.OldProfiles()
	local copies = false
	for _, profile in pairs(ShyCoreDB and ShyCoreDB.profiles or {}) do
		if profile.data and profile.data[T.name] then copies = true end
	end
	T:Once("profilesMoved", function(db)
		if not copies then return end
		db.portraitsMoved, db.portraitsFollow, db.alignMoved, db.alignFollows, db.numbersMoved = nil, nil, nil, nil, nil
		ns.NewPortraits(db)
		ns.NewNumbers(db)
	end)
end

-- The Everything start also makes the raid frames ours.
function T:Everything()
	if ns.Raid and Shy.Settings.Entry("Frames", "raid.on") then Shy.Settings.Change("Frames", "raid.on", "ours") end
end

function T:OnLogin()
	if self.isNew then self.db.newPlaces = true end
	ns.NewPortraits(self.db)
	ns.NewNumbers(self.db)
	ns.OldProfiles()
	-- Picked on setup's Start page before the addon loaded.
	local raid, everything = Shy.Pended("raid"), Shy.Pended("everything.ShyFrames")
	if ns.Raid and (raid or everything) then self.db.raid.on = "ours" end
	ns.Frames.Start()
	ns.Place.Start()
	if ns.Totems then ns.Totems.Start() end
	if ns.Raid then ns.Raid.Start() end
	ns.Fader.Start()
	if ns.Clicks then ns.Clicks.Listen() end
	-- Only now do T:Apply's calls do anything. A theme change can call it at any time, and the layout needs every box.
	started = true
	-- The first apply defers what it doesn't show, like the raid cells.
	ns.Frames.first = true
	self:Apply()
	ns.Frames.first = nil
end

-- Your health fill color as your frame draws it, for other health bars that should match.
function T:HealthFill()
	local r, g, b = Shy.Skin.HealthRGB()
	return ns.Units.Tone(r, g, b)
end

-- For ShyDock: the height of the player and target plates at your size.
function T:PlatesHeight()
	local _, height = ns.Layout.Size("player")
	return height * self.db.size
end

-- Whether a pet's mood is drawn in a ring right of its frame, instead of before its name. True while the pet frame has
-- the game's name band. Both the frame and the size of the pet's box depend on it.
function ns.MoodOut()
	local L = ns.Layout
	return L.GAME_ROWS[L.Of("pet").key] ~= nil
end

-- The room a hunter's pet mood takes past its frame's right end, in layout units. 0 where it leads the name.
-- It goes by your class, never by the pet or the mood shown, so nothing moves as the pet comes and goes.
function ns.MoodRoom()
	if UnitClassBase("player") ~= "HUNTER" or not ns.MoodOut() then return 0 end
	return ns.Layout.MoodReach()
end

-- The mood ring's room at a pet box's scale, in UIParent units, up to whole screen pixels.
function ns.MoodSpan(scale)
	local reach = ns.MoodRoom() * T.db.size * ns.Layout.Scale("pet") * scale
	local per = Shy.UI.Per(UIParent)
	if reach <= 0 or not per then return reach end
	return math.ceil(reach * per - ns.Layout.MOOD_OUT.slack) / per
end

-- Returns the scale you gave a box, for planning a layout. If the box is only scaled to the size of the game's frame
-- (`fit` in Place.lua, for Edit Mode's layouts), returns 1.
local function Scale(box)
	if not box then return 1 end
	local scale, given = box:GetScale(), box.givenScale
	return given and math.abs(scale - given) < 0.001 and 1 or scale
end

-- For ShyDock: widths of the small frames beside the plates, in UIParent units. Returns the left side (the wider of
-- pet and focus) and the right (target's target). A side is 0 when its frame is off or placed by you.
function T:Beside()
	local function Width(kind)
		if not self.db.units[kind] then return 0 end
		local box = Shy.HUD.Find("shyframes-" .. kind)
		if box and Shy.HUD.IsPlaced(box) then return 0 end
		local wide = ns.Layout.Size(kind) * self.db.size * Scale(box)
		return kind == "pet" and wide + self:PetReach() or wide
	end
	return math.max(Width("pet"), Width("focus")), Width("targettarget")
end

-- What rises over the player and target plates, in layout units: combo points and ShyBuffs' icon row. Both get the
-- same, so they stay level.
function ns.Rise()
	return ns.Layout.Overhang(Shy.addons.Buffs ~= nil, UnitClassBase("player"))
end

-- What rises over a party cell: ShyBuffs' icon row, or 0. Grid cells carry their marks inside, so they stay close.
function ns.CellRise()
	if Shy.addons.Buffs == nil or ns.Grid() then return 0 end
	local L = ns.Layout
	return L.Rise(L.RISER.cell, 1)
end

-- Whether your class builds combo points and ShyBuffs' icons are on the frames. Doesn't depend on your form.
function ns.Stacked()
	local buffs = Shy.addons.Buffs
	return ns.Layout.Stacked(UnitClassBase("player")) and buffs ~= nil and buffs.Rows ~= nil and buffs:Rows() and true or false
end

-- False for a druid outside cat form, whose combo points stay hidden. True for every other class.
function ns.Builds()
	return UnitClassBase("player") ~= "DRUID" or UnitPowerType("player") == Enum.PowerType.Energy
end

-- Whether the target's combo point housing shows even without points, because ShyBuffs' icons sit on it.
function ns.Plinth()
	return ns.Stacked() and ns.Builds()
end

-- For ShyDock's role layouts. Each frame's size in UIParent units by kind, with the box's and frame's scales applied.
-- Heights include the riser (combo points, ShyBuffs' icons) over player and target. Returns { w, h, foot, rise }:
-- `foot` is how far the bars' housing sits above the frame's bottom, since a round portrait hangs lower. `rise` is
-- the riser's share of the height. Also returns `cell`, `squad`, `column`, `row` and `seats` below.
function T:Sizes()
	local out = {}
	local rise = ns.Rise()
	-- ShyBuffs' row on your focus needs room too.
	local buffs = Shy.addons.Buffs
	local focusRow = buffs and buffs.FocusRow and buffs:FocusRow() or false
	for _, kind in ipairs({ "player", "target", "targettarget", "focus", "pet" }) do
		local w, h = ns.Layout.Size(kind)
		local box = Shy.HUD.Find("shyframes-" .. kind)
		local k = self.db.size * ns.Layout.Scale(kind) * Scale(box)
		local over = (kind == "player" or kind == "target" or (kind == "focus" and focusRow)) and rise or 0
		local _, _, inset = self:IconStart(kind)
		out[kind] = { w * k, (h + over) * k, inset * k, over * k }
	end
	-- Your pet's place holds its mood ring at its right end.
	out.pet[1] = out.pet[1] + self:PetReach()
	-- A healing grid cell. The console draws its screen with it.
	local make = ns.Layout.LAYOUTS.grid
	local box = Shy.HUD.Find("shyframes-party")
	local k = self.db.size * (box and box:GetScale() or 1)
	out.cell = { make.width * k, make.height * k }
	-- A row cell as made. A row is never narrower than four.
	-- If the unit frame style's cells are smaller, report the space reserved for one (L.CELL_ROOM).
	local L = ns.Layout
	local squad = L.CELL_ROOM.squad or L.CELL.squad
	out.squad = { squad[1] * k, squad[2] * k }
	-- The party as a column (its seats, with the rise over each and the seams) and as one row.
	local cells = ns.Place.SeatCount()
	local w, h = L.Size("party")
	-- Some party art has a pet frame under each cell.
	h = h + (ns.Grid() and 0 or ns.Plate.PetFoot())
	local room = L.CELL_ROOM[L.UNITS.party.layout]
	if room then w, h = math.max(w, room[1]), math.max(h, room[2]) end
	local tall = ns.CellRise() + h
	out.seats = cells
	out.column = { w * k, cells * tall * k + (cells - 1) * ns.Place.SEAM * (box and box:GetScale() or 1) }
	out.row = { cells * w * k, tall * k }
	return out
end

-- Whether the party would be the grid in a layout for `layoutRole` ("healer", "tank" or nil). The console asks for
-- layouts not in use too. Your group role wins, as in Shy.Role.
function T:GridIn(layoutRole)
	local mode = self.db.grid
	if mode ~= "auto" then return mode == "on" end
	local role = UnitGroupRolesAssigned("player")
	if not issecretvalue(role) and (role == "TANK" or role == "HEALER" or role == "DAMAGER") then return role == "HEALER" end
	return layoutRole == "healer"
end

-- How far ShyFrames reaches over the player and target plates. The party row isn't counted. ShyDock stacks it on top
-- of this (Dock:PartyRoom), so counting it would lift it twice.
function T:Overhang()
	return ns.Rise() * self.db.size
end

-- The mood ring's room inside your pet's box, past the frame's right end (ns.MoodSpan), in UIParent units.
-- The box is that much wider than the frame, so whatever places or docks the box keeps clear of the ring.
function T:PetReach()
	local box = Shy.HUD.Find("shyframes-pet")
	return ns.MoodSpan(box and box:GetScale() or 1)
end

-- For ShyBuffs. fn(key, kind, unit, button). Party pets and bosses are skipped.
function T:EachFrame(fn)
	for _, frame in ipairs(ns.Frames.list) do
		if frame.kind ~= "partypet" and frame.kind ~= "boss" and frame.index ~= 0 then fn(frame.key, frame.kind, frame.unit, frame.button) end
	end
end

-- The healing grid, for ShyBuffs.
--   T:Grid()       whether the party is the grid now. "SHY_FRAMES_FIT" fires when that changes.
--   T:EachCell(fn) fn(key, unit, button, bar) for each cell, yours included. `bar` is the health bar the marks sit in.
--   T:GridRoom()   the mark room in a cell's units: { seats, mark, gap, hair, harm, foot, ends } (L.GRID)
function T:Grid()
	return ns.Grid()
end

function T:EachCell(fn)
	for _, frame in ipairs(ns.Frames.list) do
		if frame.kind == "party" then fn(frame.key, frame.unit, frame.button, frame.plate.bars.health) end
	end
end

-- For ShyBuffs. Runs `fn` after the frames still to be built, a few per frame. Combat start runs the rest. A repeat
-- `job` replaces the queued one.
function T:Later(job, fn)
	ns.Frames.Later(job, fn)
end

function T:GridRoom()
	return ns.Layout.GRID
end

-- The raid cells, for ShyBuffs. "SHY_FRAMES_CELL" (key, unit) says who a cell holds now, nil for nobody.
-- "SHY_FRAMES_FIT" (which) fires when the raid comes, goes or is rebuilt. `which` is "party", "raid" or nil for both.
--   T:RaidOn()          whether the raid frames are ours
--   T:EachRaidCell(fn)  fn(key, unit, button, bar) for each live cell. Pets are skipped.
--   T:RaidRoom()        the mark room at the foot of a cell's health bar, like T:GridRoom
--   T:RaidSample(key)   the test raid's sample in a cell, or nil: { name, class, hp, max, marks, ... }
function T:RaidOn()
	return ns.Raid ~= nil and ns.Raid.On()
end

function T:EachRaidCell(fn)
	if not ns.Raid then return end
	for _, cell in ipairs(ns.Raid.cells) do
		if cell.live and not cell.pet then fn(cell.key, cell.unit, cell.button, cell.plate.bars.health) end
	end
end

function T:RaidRoom()
	return ns.Layout.RAID.room
end

function T:RaidSample(key)
	return ns.Raid and ns.Raid.SampleOf(key) or nil
end

-- Click casting, for ShySkin's spellbook (Clicks.lua).
--   T:ClickInput(click)        the current click as an input ("LeftButton" with Shift -> "shift-1")
--   T:ClickKeyInput(key)       the pressed key as an input ("F" with Ctrl -> "key:CTRL-F"). nil for Shift, Escape.
--   T:ClickWords(input)        "Shift + Left click", "Ctrl + F"
--   T:ClicksOf(name, id)       the inputs bound to a spell, by name or by one rank's ID
--   T:BindClick(input, what)   what: a spell name, a spell ID, "target", "menu", or nil to unbind.
--                              Returns true, or false and the reason.
--   T:ClickIcon(what)          the icon for "target" or "menu". With nil, the click casting icon's base layer.
--   T:ClickArt(texture, what)  sets that icon on a texture. Use this, never SetTexture. The click casting icon adds
--                              overlay layers that follow the texture's show, alpha and crop.
--   T:ClickPanel(parent)       the bindings list (C.Panel): :Fit(width, height), .how (text with nothing bound),
--                              .changed (called after any change), :Refresh(), :Say(text | nil)
function T:ClickInput(click) return ns.Clicks.Input(click) end
function T:ClickKeyInput(key) return ns.Clicks.KeyInput(key) end
function T:ClickWords(input) return ns.Clicks.Words(input) end
function T:ClicksOf(name, id) return ns.Clicks.Of(name, id) end
function T:BindClick(input, what) return ns.Clicks.Set(input, what) end
function T:ClickIcon(what) return ns.Clicks.Picture(what) end
function T:ClickArt(texture, what) return ns.Clicks.Lay(texture, what) end
function T:ClickPanel(parent) return ns.Clicks.Panel(parent) end

-- For ShyBuffs: the riser art and measures, in plate units. `size` is a plate's icons, up to `lines` rows. `cell` is
-- a party cell's, one row. `stacked`: the target's icons sit on its combo points, `combo` high, while those show
-- (T:ComboShown). Nothing may go past this room. Cached and shared, so read it and never change it.
local riser
function T:Riser()
	local L = ns.Layout
	local stacked = L.Stacked(UnitClassBase("player"))
	if riser and riser.stacked == stacked then return riser end
	riser = { fill = L.RISER_FILL, edge = L.RISER_EDGE, slice = L.RISER_SLICE, size = L.RISER.size, lines = L.RISER.lines,
		cell = L.RISER.cell,
		gap = L.RISER.gap, pad = L.RISER.pad, foot = L.RISER.foot, ends = L.RISER.ends, combo = L.COMBO.rise,
		stacked = stacked }
	return riser
end

-- Whether the target's combo point housing is shown. "SHY_COMBO" (shown) fires on change, in combat too.
function T:ComboShown()
	local frame = ns.Frames.byKey.target
	local plate = frame and ns.Frames.Built(frame)
	return plate ~= nil and plate.combo ~= nil and plate.combo.up == true
end

-- For ShyBuffs: where a frame's icon row starts. Returns the side it grows from ("LEFT" or "RIGHT", mirrored on the
-- target), the offset past a round portrait (0 for none), how far the housing's top sits below the frame's, and true
-- when the row spans the frame from end to end (L.ICONS_ACROSS).
function T:IconStart(kind)
	local L, P = ns.Layout, ns.Portrait
	local side = L.Mirrored(kind) and "RIGHT" or "LEFT"
	local whole = L.ICONS_ACROSS[L.UNITS[kind].layout] or false
	if not (P and P.Mode(kind) ~= "none" and P.Ringed()) then return side, 0, 0, whole end
	local across, _, _, _, inset = L.Portrait(L.Of(kind), true, nil)
	return side, whole and 0 or across, inset, whole
end

-- Whether a plate kind ("player", "target", ...) is on screen. "SHY_PLATE" (kind, shown) fires on change.
function T:PlateShown(kind)
	return ns.Frames.Shown(kind)
end

T:Command("clicks", "set up click casting", function()
	if ns.Clicks then ns.Clicks.Open() end
end)

T:Command("test","show a sample party, to place the party frames without a group", function()
	if not T.db.units.party then
		T:Print("the party frames are off, so there's no test party to show.")
	elseif T:Test() then
		T:Print("the test party is on: a sample member in every empty seat. /shy frames test again turns it off.")
	else
		T:Print("the test party is off.")
	end
end)
