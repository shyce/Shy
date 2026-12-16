-- ShyFrames: unit frames for player, target, target's target, pet, focus, party and party pets.
-- The frames are secure buttons: never moved, sized, shown or hidden in combat (ns.AfterCombat).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyFrames\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Frames",
	category = "combat",
	icon = MEDIA .. "ShyFrames",
	smallIcon = MEDIA .. "ShyFramesSmall",
	savedVariables = "ShyFramesDB",
	-- What a code of your setup carries. `mine` stays yours: where the game's layout had your frames.
	share = { settings = "barAlign border cell control decimals doom druidText fade fill glow grid healthHover healthInk healthText height hideBlizzard hoverScope hurtOnly mend mood nameSize "
		.. "numberOutline numberSize numberStyle partyShape partyYou portrait powerHover powerIdle powerInk powerText press raid rest separator units", places = "size", mine = "gameAt" },
	-- Off with no reload: none of ours, the game's own frames back (each frame's switch off; they hide and show out of
	-- a fight, as switching one does).
	rest = { ["units.player"] = false, ["units.target"] = false, ["units.targettarget"] = false, ["units.pet"] = false,
		["units.focus"] = false, ["units.party"] = false, ["units.partypet"] = false, ["raid.on"] = "game" },
	defaults = {
		units = { player = true, target = true, targettarget = true, pet = true, focus = true, party = true, partypet = true },
		hideBlizzard = true,
		-- A frame's parts where it stands in for the game's: "look" (the game's while the look wears the game's art,
		-- ours otherwise) or one picked.
		border = "look",       -- "look" | "game" | "theme" | "none"
		fill = "look",         -- the bars' fill: "look" | "game" | "theme"
		gameAt = false,        -- where the game's layout had its unit frames when ours last took them (Place.lua)
		fade = false,
		doom = true,           -- what your damage over time still has to deal, on the target's bar (ShyDots)
		mend = true,           -- what your heals over time still have to heal, at the end of a friend's health (ShyHots)
		size = 0.94,           -- two 248 wide plates span ShyDock's 468 wide housing
		nameSize = "theme",    -- names' size: "theme" (the theme's, Theme.NameBoost), or points larger (smaller below 0)
		grid = "auto",         -- the party as a healing grid: "auto" (while you're the healer), "on" or "off"
		-- The party's shape: "console" (as the console's room has it), "row", "column" or "grid" (two across, three
		-- with you in it). And whether you have a cell among them: "grid" (in the healing grid), "on" or "off".
		partyShape = "console",
		partyYou = "grid",
		-- The raid (Raid.lua): the game's own raid frames ("game", untouched) or ours in their place ("ours"). Its
		-- cells in the order they stand ("group", "role" or "class"), each group a column or a row ("auto": as the
		-- game's layout has its own), how many stand in a line by role or class, and the raid's pets under it.
		raid = { on = "game", order = "group", shape = "auto", line = 5, pets = false },
		-- A group member's cell, the party's and the raid's: what its health says ("missing", "percent", "current" or "none"),
		-- what hovering its bar reveals ("exact", "both", "percent" or "off"), who has a power line ("auto": all of a
		-- party, a raid's healers; "all" or "none"), and its health bar's color ("class", or "dark": dark while full,
		-- what is missing in the class's color).
		cell = { text = "missing", hover = "exact", power = "auto", fill = "class" },
		-- Each kind's picture: "none", "class", "face" (2D) or "head" (3D); the style, "ours" (set into the frame) or
		-- "blizzard" (round in a ring, like the game's); the ring: "look" (the look's own), "accent" or "class" (Portrait.lua).
		-- In the round, your level and your target's in a small circle of their own on the picture (`level`).
		-- By default the classic silhouette: heads in rings on you, your target, your pet and focus, faces on the party.
		portrait = { pair = "head", small = "head", party = "face", style = "blizzard", ring = "look", level = true },
		mood = true,           -- a hunter's pet wears its mood on its frame (Mood.lua)
		rest = true,           -- the game's zzz on your frame while you rest (Rest.lua)
		glow = true,           -- your frame lit gold while you rest, red while you attack; your pet's too (Glow.lua)
		hurtOnly = false,      -- health numbers stay hidden until someone takes damage or you hover the bar (Plate:HurtOnly)
		height = "game",       -- your frame and your target's: "game" (as tall as the game's) or "compact" (L.HEIGHTS)
		-- Bar numbers at rest and on hover: percentages by default, exact current and max when you point at either bar.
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
		barAlign = "outer",    -- "outer" (away from portrait), "right", "center", "left", "inner" or "split"
		numberSize = 0,        -- points added to bar number sizes (-2 to 4)
		numberOutline = "outline", -- "outline", "shadow" or "thick"
		healthInk = "warm",    -- "warm" (warm below 35%), "clean", "gradient" or "class"
		powerInk = "match",    -- "match" (crisp white), "power" (resource color), "gradient" or "steps"
		control = true,        -- crowd control takes a portrait over while it lasts
		press = true,          -- a click bound to a spell casts as the button goes down (Clicks.lua)
		-- Click casting, by class: [class][mod .. button] = "target", "menu", a spell's name or its ID.
		clicks = {},
	},
	keep = { clicks = true, portraitsMoved = true, numbersMoved = true, alignMoved = true },   -- what you bound is no setting: a reset keeps it
})
ns.T = T

-- Whether the party should stand as the healing grid: tight cells with you among them. By default while you're
-- the healer (the role your group gave you, else a healer's layout in use: Shy.Role).
function ns.GridWanted()
	local mode = T.db.grid
	if mode == "on" then return true end
	if mode == "off" then return false end
	return Shy.Role() == "healer"
end

-- Whether it stands so now. The frames are secure: they change over out of a fight only, when Place.lua lays
-- them out (ns.TakeGrid), and everything else goes by how they stand.
local grid = false
function ns.Grid()
	return grid
end

function ns.TakeGrid()
	grid = ns.GridWanted()
	return grid
end

-- Whether you have a cell among your party's (T.db.partyYou): in the healing grid by default, so you heal yourself
-- with a click; elsewhere your own frame is yours. `inGrid`: as the grid stands (ns.Grid) unless told.
function ns.YouIn(inGrid)
	local you = T.db.partyYou
	if you == "on" then return true end
	if you == "off" then return false end
	if inGrid == nil then inGrid = grid end
	return inGrid and true or false
end

-- The test party: every seat of the party's box nobody holds shows a sample member (Frames.lua's F.SAMPLES), so
-- the frames can be looked at, placed and set up without a group. On while the screen is being arranged (Edit Mode's
-- samples, Shy.HUD.Sampling) and while asked for (T:Test, `/shy frames test`); never kept past a reload. Taken up
-- and put away with the frames, as the grid is (ns.TakeSample); in a fight the game itself hides the samples, and
-- shows them after.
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

-- Turns the test party on or off (toggles it when not told which). Returns whether it is on now.
function T:Test(on)
	if on == nil then on = not testing end
	testing = on and true or false
	if ns.Place and ns.Place.boxes.party then ns.Place.Reseat() end   -- once the frames stand
	if ns.RefreshOptions then ns.RefreshOptions() end
	return testing
end

function T:Testing()
	return testing
end

-- Whether sample members stand in the empty seats just now (ShyBuffs marks their cells as it would in a fight).
function T:Sampling()
	return sampling
end

local started

local jobs, order = {}, {}   -- key -> job, and the keys in the order queued
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:SetScript("OnEvent", function(_, event)
	-- A fight begins. A box of secure buttons is hidden for all of it, so no frame of ours may be in one, whoever
	-- was to have closed Edit Mode: out they come here, before the game locks anything (it does after this event).
	if event == "PLAYER_REGEN_DISABLED" then
		if not InCombatLockdown() then
			if ns.Place and ns.Place.Out then ns.Place.Out() end
			if ns.Raid and ns.Raid.Out then ns.Raid.Out() end
		end
		return
	end
	-- A fight is over. Frames it took out of their boxes go back while Edit Mode is still open.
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
	local placed = ns.Place.Apply(true)   -- waits for combat to end; laid now, it drew every frame but the raid's
	if ns.Raid then ns.Raid.Apply() end   -- so does the raid
	if not placed then
		ns.Frames.Redraw()
	elseif ns.Raid then
		ns.Raid.Redraw()
	end
	ns.Fader.Apply()
	ns.Blizzard.Apply()
	if ns.Clicks then ns.Clicks.Apply() end
	-- ShyDock listens for this; ShyBuffs too (where a frame's icons start: T:IconStart).
	Shy:Fire("SHY_FRAMES")
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Portraits left as they first came (none anywhere, set into the frame) take today's defaults, once. Any one of
-- them picked keeps them all as they are. A ring kept plain steel wears your look's now: every look has its own.
function ns.NewPortraits(db)
	if db.portrait and db.portrait.ring == "steel" then db.portrait.ring = "look" end
	if db.portraitsMoved then return end
	db.portraitsMoved = true
	local p = db.portrait
	if p.pair == "none" and p.small == "none" and p.party == "none" and p.style == "ours" then
		local d = T.defaults.portrait
		p.pair, p.small, p.party, p.style = d.pair, d.small, d.party, d.style
	end
end

-- Bars left on the old smart words move once to percentages with exact hover, and bar alignment moves once to mirror
-- away from portraits (right on you, left on your target). Any pick of your own stays.
function ns.NewNumbers(db)
	if not db.alignMoved then
		db.alignMoved = true
		if db.barAlign == nil or db.barAlign == "right" then db.barAlign = "outer" end
	end
	if db.numbersMoved then return end
	db.numbersMoved = true
	if db.healthText == "smart" then
		db.healthText = "percent"
		db.hurtOnly = false
	end
end

-- The Everything start: the raid's frames ours too. (Picked before this was in, it is kept for OnLogin.)
function T:Everything()
	if ns.Raid and Shy.Settings.Entry("Frames", "raid.on") then Shy.Settings.Change("Frames", "raid.on", "ours") end
end

function T:OnLogin()
	ns.NewPortraits(self.db)
	ns.NewNumbers(self.db)
	-- (Picked on setup's Start page before this was in: the raid's frames ours.)
	local raid, everything = Shy.Pended("raid"), Shy.Pended("everything.ShyFrames")
	if ns.Raid and (raid or everything) then self.db.raid.on = "ours" end
	started = true
	ns.Frames.Start()
	ns.Place.Start()
	if ns.Raid then ns.Raid.Start() end
	ns.Fader.Start()
	if ns.Clicks then ns.Clicks.Listen() end
	-- (The first screen's apply: what it doesn't show, the raid's cells, waits its turn.)
	ns.Frames.first = true
	self:Apply()
	ns.Frames.first = nil
end

-- For ShyDock: height of the player and target plates, in UIParent units.
-- Your health's fill as your frame draws it (the color picked, toned to read under the frame's words), for the
-- other bar of your health (the cockpit's under your character) to wear the same.
function T:HealthFill()
	local r, g, b = Shy.Skin.HealthRGB()
	return ns.Units.Tone(r, g, b)
end

function T:PlatesHeight()
	local _, height = ns.Layout.Size("player")
	return height * self.db.size
end

-- For ShyDock: how wide the small frames beside the plates are, in UIParent units, the left side's (pet
-- and focus, the wider) and the right's (the target's target); 0 for a side with none there (switched off,
-- or moved somewhere of the player's own).
function T:Beside()
	local function Width(kind)
		if not self.db.units[kind] then return 0 end
		local box = Shy.HUD.Find("shyframes-" .. kind)
		if box and Shy.HUD.IsPlaced(box) then return 0 end
		return ns.Layout.Size(kind) * self.db.size * (box and box:GetScale() or 1)
	end
	return math.max(Width("pet"), Width("focus")), Width("targettarget")
end

-- What rises over the player's and target's plates, in layout units: combo points, and ShyBuffs' row of icons
-- when it is there (on the combo points for a class that builds them). The same for both: they stay level.
function ns.Rise()
	return ns.Layout.Overhang(Shy.addons.Buffs ~= nil, UnitClassBase("player"))
end

-- What rises over a party member's cell: ShyBuffs' row of icons, or nothing. A cell of the healing grid carries
-- its marks inside it, so the cells stand close.
function ns.CellRise()
	if Shy.addons.Buffs == nil or ns.Grid() then return 0 end
	local L = ns.Layout
	return L.Rise(L.RISER.cell, 1)
end

-- Whether ShyBuffs' icons on your target's plate stand on the combo points' housing just now: the housing is then
-- always there under them, empty or not, so they never float over the edge.
function ns.Plinth()
	local buffs = Shy.addons.Buffs
	return ns.Layout.Stacked(UnitClassBase("player")) and buffs ~= nil and buffs.Rows ~= nil and buffs:Rows() and true or false
end

-- For ShyDock's layouts by role, which stand these frames round your character: each frame's size in UIParent
-- units ({ w, h, foot } by kind: player, target, targettarget, focus, pet), at its box's scale and its own (your
-- focus smaller, as the game's), with what rises over your frame and your target's (the riser: combo points,
-- ShyBuffs' icons) counted in their height. `foot` is how far the bars' housing stands up from the frame's foot: a
-- round portrait hangs lower than the bars. `rise` is the riser's part of the height, over the frame's own top. Each
-- box is where its border is drawn, in every look.   { w, h, foot, rise }
function T:Sizes()   -- (and `cell`, below)
	local out = {}
	local rise = ns.Rise()
	-- (ShyBuffs' row on your focus, while it is on: room over it too.)
	local buffs = Shy.addons.Buffs
	local focusRow = buffs and buffs.FocusRow and buffs:FocusRow() or false
	for _, kind in ipairs({ "player", "target", "targettarget", "focus", "pet" }) do
		local w, h = ns.Layout.Size(kind)
		local box = Shy.HUD.Find("shyframes-" .. kind)
		local scale = box and box:GetScale() or 1
		local k = self.db.size * ns.Layout.Scale(kind) * scale
		local over = (kind == "player" or kind == "target" or (kind == "focus" and focusRow)) and rise or 0
		local _, _, inset = self:IconStart(kind)
		out[kind] = { w * k, (h + over) * k, inset * k, over * k }
	end
	-- One cell of the healing grid too (`cell`): the console draws its screen by it where the party stands so.
	local make = ns.Layout.LAYOUTS.grid
	local box = Shy.HUD.Find("shyframes-party")
	local k = self.db.size * (box and box:GetScale() or 1)
	out.cell = { make.width * k, make.height * k }
	-- And a cell of the row as it is made (`squad`): the row is never narrower than four of them.
	local squad = ns.Layout.CELL.squad
	out.squad = { squad[1] * k, squad[2] * k }
	-- And the party standing as a column (`column`; the console reads its height): its seats (four, and you where
	-- you have one: `seats`), with what rises over each and the seams between them; and as one row (`row`: its height).
	local cells = ns.Place.SeatCount()
	local w, h = ns.Layout.Size("party")
	out.seats = cells
	out.column = { w * k, cells * (ns.CellRise() + h) * k + (cells - 1) * ns.Place.SEAM * (box and box:GetScale() or 1) }
	out.row = { cells * w * k, (ns.CellRise() + h) * k }
	return out
end

-- Whether the party would stand as the healing grid in a layout made for `layoutRole` ("healer", "tank" or nil):
-- the console asks for the layouts it draws, the one in use or not. (As Shy.Role: your group's word first.)
function T:GridIn(layoutRole)
	local mode = self.db.grid
	if mode ~= "auto" then return mode == "on" end
	local role = UnitGroupRolesAssigned("player")
	if not issecretvalue(role) and (role == "TANK" or role == "HEALER" or role == "DAMAGER") then return role == "HEALER" end
	return layoutRole == "healer"
end

-- How far ShyFrames reaches over the player's and target's plates: the tallest riser (combo points, or the icons
-- ShyBuffs stands there). Your party never stands there in the console's plan: its row on the plates stands on top of
-- this (ShyDock's Dock:PartyRoom), so counting it here would lift it by itself.
function T:Overhang()
	return ns.Rise() * self.db.size
end

-- For ShyBuffs, which draws every buff and debuff on these frames.
--   fn(key, kind, unit, button)   kind: "player", "target", "party" ...; a party member's pet has none
function T:EachFrame(fn)
	for _, frame in ipairs(ns.Frames.list) do
		if frame.kind ~= "partypet" and frame.index ~= 0 then fn(frame.key, frame.kind, frame.unit, frame.button) end
	end
end

-- The healing grid, for ShyBuffs, which marks its cells.
--   T:Grid()       whether the party stands as the grid just now ("SHY_FRAMES_FIT" fires when that changes)
--   T:EachCell(fn) fn(key, unit, button, bar) for each of its cells, yours included: `bar` is the cell's health
--                  bar, whose foot the marks stand in
--   T:GridRoom()   that room, in a cell's own units: { seats, mark, gap, hair, harm, foot, ends } (Layout.lua, L.GRID)
function T:Grid()
	return ns.Grid()
end

function T:EachCell(fn)
	for _, frame in ipairs(ns.Frames.list) do
		if frame.kind == "party" then fn(frame.key, frame.unit, frame.button, frame.plate.bars.health) end
	end
end

-- For ShyBuffs, whose rows on these frames are made as the frames are: `fn` run in its turn, after the frames still
-- to be built (a few a frame; a fight's start runs whatever is left). `job` names it: given again, the new one waits.
function T:Later(job, fn)
	ns.Frames.Later(job, fn)
end

function T:GridRoom()
	return ns.Layout.GRID
end

-- The raid's cells, for ShyBuffs, which marks them as it marks the grid's. A cell's member changes as the raid
-- does: bus "SHY_FRAMES_CELL" (key, unit) says who a cell holds now (nil: nobody); "SHY_FRAMES_FIT" fires when
-- the raid comes, goes or is made anew. It says whose cells were fitted ("party" or "raid"; nothing: both), so
-- each is marked again only for its own.
--   T:RaidOn()          whether the raid's frames are ours
--   T:EachRaidCell(fn)  fn(key, unit, button, bar) for each cell that stands, whoever it holds; pets have none
--   T:RaidRoom()        the room in the foot of a cell's health bar, as T:GridRoom
--   T:RaidSample(key)   the sample member a cell shows just now (the test raid), or nil: { name, class, hp, max,
--                       marks = which of the stand-ins it wears, ... }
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

-- Click casting, for whoever binds by being clicked or pressed on (ShySkin's spellbook): Clicks.lua's own.
--   T:ClickInput(click)     the mouse click being made now, as an input ("LeftButton" with Shift held -> "shift-1")
--   T:ClickKeyInput(key)    the key being pressed now, as one ("F" with Ctrl held -> "key:CTRL-F"); nil for a key
--                           that is none of its own (Shift, Escape)
--   T:ClickWords(input)     "Shift + Left click", "Ctrl + F"
--   T:ClicksOf(name, id)    the inputs bound to a spell, by name or by that rank's ID
--   T:BindClick(input, what)   what: a spell's name (its highest rank), its ID (that rank), "target", "menu", or
--                           nil to unbind  -> true, or false and why not
--   T:ClickIcon(what)       the picture of "target" or "menu"; with nothing, only the ground of click casting's own
--   T:ClickArt(texture, what)   that picture laid on a texture and worn as it should be. Click casting's own is
--                           its ground in the theme's icon color, with its spark and pointer laid over it: they
--                           keep to the texture's showing, alpha and crop. Lay it with this, never SetTexture
--   T:ClickPanel(parent)    the list of every binding, for whoever binds to stand beside its spells (Clicks.lua's
--                           C.Panel: :Fit(width, height) its room, .how (what it says while nothing is bound),
--                           .changed (called after any change), :Refresh(), :Say(text | nil))
function T:ClickInput(click) return ns.Clicks.Input(click) end
function T:ClickKeyInput(key) return ns.Clicks.KeyInput(key) end
function T:ClickWords(input) return ns.Clicks.Words(input) end
function T:ClicksOf(name, id) return ns.Clicks.Of(name, id) end
function T:BindClick(input, what) return ns.Clicks.Set(input, what) end
function T:ClickIcon(what) return ns.Clicks.Picture(what) end
function T:ClickArt(texture, what) return ns.Clicks.Lay(texture, what) end
function T:ClickPanel(parent) return ns.Clicks.Panel(parent) end

-- The housing icons stand in on a plate's top edge: its art and its measures, in a plate's own units. `size` is a
-- plate's icons, in `lines` rows at most, `cell` a party member's, in one; `stacked`: your target's stand on its
-- combo points, `combo` high. The room made over the frames is that and no more: nothing may stand past it.
-- (Made once and handed out again: it is asked at every fit of the rows. Read it, never change it.)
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

-- For ShyBuffs: where a frame's row of icons starts on its top edge. -> the side it grows from ("LEFT" or "RIGHT":
-- your target's mirrors yours), how far in past a round portrait it starts (0: none), and how far down the housing's
-- top stands from the frame's.
function T:IconStart(kind)
	local L, P = ns.Layout, ns.Portrait
	local side = L.Mirrored(kind) and "RIGHT" or "LEFT"
	if not (P and P.Mode(kind) ~= "none" and P.Ringed()) then return side, 0, 0 end
	local across, _, _, _, inset = L.Portrait(L.Of(kind), true, nil)
	return side, across, inset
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
		T:Print("the party frames are off, so there is no test party to show.")
	elseif T:Test() then
		T:Print("the test party is on: a sample member in every empty seat. /shy frames test again turns it off.")
	else
		T:Print("the test party is off.")
	end
end)
