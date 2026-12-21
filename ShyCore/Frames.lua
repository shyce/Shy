-- The game's own frames in layout mode: everything Edit Mode places (bars, chat, bags, micro menu,
-- minimap, loot, alerts and the rest), a few it gives no handle (F.OTHERS, the alerts, the loot rolls, the gamepad's
-- legend) and the beta's issue reporter. Each is adopted into Shy.HUD
-- unless an addon has taken it; an addon that takes one later wins. Edit Mode frames move and resize
-- with their Base methods, so no Edit Mode code runs from here; one the player moves in Edit Mode
-- goes back to Edit Mode.

local HUD = Shy.HUD

local F = {}
HUD.Frames = F

-- Left out: the main bar's end caps are its art.
local SKIP = { [Enum.EditModeSystem.MainActionBarEndCap] = true }
-- Kept at the game's size: docked chat windows and their tabs don't follow the first window's scale.
local FIXED = { [Enum.EditModeSystem.ChatFrame] = true }
-- No piece docks to these (HUD's `seat = false`): your buffs' and debuffs' rows. By the Edit Mode system's name.
local NO_SEAT = { AuraFrame = true }
-- A piece of the game's that is away just now (no target, no stance, nothing to roll on, no cast) is still a piece
-- to place: its outline shows by its name, at the size the game keeps for it. The game's own Edit Mode puts such a
-- frame up itself; nothing of ours can, so there is no sample in it. Never one ours stands in for: stood down by a
-- roleset (unit frames, buffs, the armor stand), seated by an addon of ours, or faded out of sight. Never a numbered
-- action bar that is away: that one is switched off in the game's options, and the game's Edit Mode leaves it out too.
-- Never the gamepad's bar with no gamepad.
local BARS = Enum.EditModeActionBarSystemIndices
local GHOST = { blocked = "alwaysBlocked", keep = 1, read = setmetatable({}, { __mode = "k" }),
	bars = { [BARS.StanceBar] = true, [BARS.PetActionBar] = true, [BARS.PossessActionBar] = true } }

-- What brings a game piece up while you arrange (HUD's Show): "screen" for one you see as you play, else the group
-- it comes with. By its Edit Mode system's name; where a system's frames differ, by the frame's name among the
-- system's indices (`of`), `rest` for the others.
F.GROUP = {
	ActionBar = { of = "EditModeActionBarSystemIndices", rest = "screen",
		StanceBar = "special", PetActionBar = "special", PossessActionBar = "special" },
	UnitFrame = { of = "EditModeUnitFrameSystemIndices", rest = "screen",
		Target = "target", Focus = "target", Party = "party", Raid = "raid", Boss = "boss", Arena = "boss", Pet = "pet" },
	AuraFrame = { of = "EditModeAuraFrameSystemIndices", rest = "trackers", BuffFrame = "buffs", DebuffFrame = "buffs" },
	StatusTrackingBar = { of = "EditModeStatusTrackingBarSystemIndices", rest = "trackers", StatusTrackingBar1 = "screen" },
	-- (Your cooldowns are there in every fight. A tracked buff shows only while it runs.)
	CooldownViewer = { of = "EditModeCooldownViewerSystemIndices", rest = "screen", BuffIcon = "trackers", BuffBar = "trackers" },
	Minimap = "screen", ChatFrame = "screen", ObjectiveTracker = "screen", MicroMenu = "screen", Bags = "screen",
	DamageMeter = "screen", MainActionBarEndCap = "screen", GamepadMainActionBar = "special",
	CastBar = "cast", SwingTimer = "cast",
	EncounterBar = "special", ExtraAbilities = "special", VehicleLeaveButton = "special", TotemActionBar = "special",
	TalkingHeadFrame = "alerts", EncounterEvents = "alerts", RaidWarning = "alerts", LossOfControl = "alerts",
	LootFrame = "loot",
	-- (Where tooltips stand when they aren't at your cursor: always up to move.)
	HudTooltip = "screen", DurabilityFrame = "trackers", TimerBars = "trackers", VehicleSeatIndicator = "trackers",
	ArchaeologyBar = "trackers", PersonalResourceDisplay = "trackers", GroupFinder = "trackers",
}

local function NameOf(enum, value)
	for name, v in pairs(enum) do
		if v == value then return name end
	end
end

function F.Group(frame)
	local name = frame.system ~= nil and NameOf(Enum.EditModeSystem, frame.system)
	local group = name and F.GROUP[name]
	if type(group) == "table" then
		local enum = Enum[group.of]
		local index = enum and frame.systemIndex ~= nil and NameOf(enum, frame.systemIndex)
		group = index and group[index] or group.rest
	end
	return group
end

-- (A frame's rolesets are handed over as a new table each time: read once a second while you arrange.)
local function StoodDown(frame)
	local read = GHOST.read[frame]
	local now = GetTime()
	if read and now - read.at < GHOST.keep then return read.down end
	local down = type(frame.IsRolesetFiltered) == "function" and frame:IsRolesetFiltered() == true
	if not down and type(frame.GetRolesetNames) == "function" then
		for _, name in ipairs(frame:GetRolesetNames()) do
			if name == GHOST.blocked then down = true end
		end
	end
	if not read then
		read = {}
		GHOST.read[frame] = read
	end
	read.at, read.down = now, down
	return down
end

-- A piece of ours that stands in for a game frame (ShyXP's strip for the game's XP bar) says so: while fn() is true
-- the game frame shows no outline of its own. By the game piece's id ("game.<name>").
GHOST.standIns = {}
function HUD.StandIn(id, fn)
	GHOST.standIns[id] = fn
end

function F.Ghost(box)
	local frame = box.foreign
	if HUD.Seated(box) then return false end
	local standIn = GHOST.standIns[box.id]
	if standIn and standIn() then return false end
	if frame.system == Enum.EditModeSystem.ActionBar and not GHOST.bars[frame.systemIndex or 0] then return false end
	-- (The gamepad's bar is a piece of the screen only while a gamepad is in use.)
	if frame.system == Enum.EditModeSystem.GamepadMainActionBar and not C_GamePad.IsEnabled() then return false end
	if StoodDown(frame) then return false end
	local alpha = Shy.Alpha(frame)
	return alpha ~= nil and alpha >= 0.05
end

-- The game's pieces whose outline stands for a frame that is away, just now.
function F.Ghosts()
	local list = {}
	HUD.Each(function(box)
		if box.ghost == F.Ghost and HUD.Act.Showing(box) and not box.foreign:IsVisible() then list[#list + 1] = box end
	end)
	return list
end

-- A game frame's name in plain words: the game's own for it in Edit Mode ("Cast Bar"), else its Edit Mode system's
-- ("Cast bar"). Never the frame's global name.
function F.Title(frame)
	local ok, name = pcall(frame.GetSystemName, frame)
	if ok and type(name) == "string" and name ~= "" then return name end
	local system = frame.system ~= nil and NameOf(Enum.EditModeSystem, frame.system)
	local group = system and F.GROUP[system]
	local enum = type(group) == "table" and Enum[group.of]
	local index = enum and frame.systemIndex ~= nil and NameOf(enum, frame.systemIndex)
	local words = index or system
	if not words then return F.PLAIN end
	words = words:gsub("(%l)(%u)", "%1 %2"):gsub("(%d+)", " %1"):gsub("  +", " ")
	return words:sub(1, 1) .. words:sub(2):lower()
end
F.PLAIN = "Game frame"
local Title = F.Title

-- What the game puts on screen that its Edit Mode gives no handle: each a piece here, so nothing floats where it
-- can't be moved. Only frames the game places by a point of their own, with a size to take hold of. Each shows
-- only while it is in use, so its place is shown while the game hides it (ghost), once its group is asked for.
-- scale: the player may scale it. ghost = false: no outline is shown for it in Edit Mode while it is hidden (the
-- frame rate label has no size until it is shown).
F.OTHERS = {
	{ name = "PetCastingBarFrame", title = "Pet cast bar", scale = true, group = "cast" },
	{ name = "TicketStatusFrame", title = "Ticket status", scale = true, group = "alerts" },
	{ name = "UIWidgetBelowMinimapContainerFrame", title = "Under the minimap", scale = false, group = "trackers" },
	{ name = "FramerateFrame", title = "Frame rate", scale = true, group = "trackers", ghost = false },
}

-- The game's alerts (loot you won, a recipe learned, a roll) rise from a point of its own with no size to take hold
-- of: AlertFrame, under the first of them. A piece of ours stands for the first alert's room, up only while you
-- arrange. Placed, the game's point goes under its foot and follows it; never placed, or reset, the point is where
-- the game had it and nothing of the game's is touched. One another addon has moved is left to it.
local ALERTS = { id = "game.AlertFrame", title = "Game alerts", w = 276, h = 96, gap = 10 }

function F.Alerts()
	local anchor = rawget(_G, "AlertFrame")
	if ALERTS.box or not anchor then return ALERTS.box end
	local point, to, toPoint, x, y = anchor:GetPoint(1)
	local tall = anchor:GetHeight()
	if point ~= "BOTTOM" or toPoint ~= "BOTTOM" or (to ~= nil and to ~= UIParent) or issecretvalue(y) or issecretvalue(tall) then return end
	-- (An alert stands a gap over the point's top.)
	local rise = tall + ALERTS.gap
	local box = HUD.Create({
		id = ALERTS.id, title = ALERTS.title, width = ALERTS.w, height = ALERTS.h,
		point = { "BOTTOM", "BOTTOM", x, y + rise }, group = "alerts",
		shown = function() return false end,
	})
	ALERTS.box = box
	box:EnableMouse(false)
	local held = false
	local function Follow()
		local placed = HUD.IsPlaced(box)
		if placed == held then return end
		held = placed
		anchor:ClearAllPoints()
		if placed then
			anchor:SetPoint("BOTTOM", box, "BOTTOM", 0, -rise)
		else
			anchor:SetPoint(point, UIParent, toPoint, x, y)
		end
	end
	hooksecurefunc(box, "SetPoint", Follow)
	Follow()
	return box
end

-- Loot rolls (GroupLootFrame1 to 4) stand in a column the game hangs in its stack over the main bar, wherever the
-- bars are. A piece of ours stands for the column, up only while you arrange. Placed, or given a home by an addon of
-- ours (HUD.SetHome), each roll stands in its slot from the piece's foot up, a seam apart, at the piece's scale; the
-- game still decides which slot a roll takes. Never placed or homed, the game lays its rolls as it ships.
-- The rolls stack up from the piece's foot, or down from its top (ROLLS.Down). While you arrange, a card marks the
-- first roll's slot.
local ROLLS = { id = "game.GroupLootContainer", title = "Loot rolls", frames = 4, foot = 200,
	FIRST = "First roll", UP = "More stack above it", DOWN = "More stack under it", pad = 10 }
F.ROLLS = ROLLS

-- Whether rolls stack down from the piece's top.
function ROLLS.Down() return Shy.core.db.rollsDown == true end

local function Readable(v) return type(v) == "number" and not issecretvalue(v) end

-- The height a roll takes in the column, the seam over it included.
function F.RollPitch()
	local frame = rawget(_G, "GroupLootFrame1")
	local tall = frame and frame:GetHeight()
	return (Readable(tall) and tall or 0) + HUD.SEAM
end

function F.Rolls()
	local column, first = rawget(_G, "GroupLootContainer"), rawget(_G, "GroupLootFrame1")
	if ROLLS.box or not (column and first and type(column.rollFrames) == "table") then return ROLLS.box end
	local wide, pitch = first:GetWidth(), F.RollPitch()
	if not Readable(wide) or pitch <= HUD.SEAM then return end
	-- (Where the game's stack starts: only where the outline shows while nothing of ours seats the rolls.)
	local stack = rawget(_G, "BottomManagedFrameContainer")
	local foot = stack and stack:GetBottom()
	local made = { "BOTTOM", "BOTTOM", 0, Readable(foot) and foot or ROLLS.foot }
	local card
	-- The first roll's slot, marked while you arrange.
	local function Sample(on)
		if not on then
			if card then card:Hide() end
			return
		end
		local UI = Shy.UI
		if not card then
			card = CreateFrame("Frame", nil, ROLLS.box)
			card:SetSize(wide, pitch - HUD.SEAM)
			UI.Panel(card, { hud = true, line = false, brackets = false })
			card.name = UI.Text(card, ROLLS.FIRST, UI.TYPE.body, true)
			card.name:SetPoint("BOTTOMLEFT", card, "LEFT", ROLLS.pad, 1)
			card.says = UI.Text(card, "", UI.TYPE.small, false, UI.colors.dim)
			card.says:SetPoint("TOPLEFT", card, "LEFT", ROLLS.pad, -1)
		end
		local down = ROLLS.Down()
		card:ClearAllPoints()
		card:SetPoint(down and "TOP" or "BOTTOM", ROLLS.box, down and "TOP" or "BOTTOM")
		card.says:SetText(down and ROLLS.DOWN or ROLLS.UP)
		card:Show()
	end
	local box = HUD.Create({
		id = ROLLS.id, title = ROLLS.title, width = wide, height = ROLLS.frames * pitch - HUD.SEAM,
		point = made, group = "loot",
		shown = function() return false end,
		sample = Sample,
	})
	ROLLS.box = box
	box:EnableMouse(false)
	local held, busy = false, false
	local function Seated()
		return HUD.IsPlaced(box) or box.defaultPoint ~= box.madePoint
	end
	-- Each roll in its slot. (The game lays them again as one comes or goes, then this runs after it.)
	local function Lay()
		if busy or not held or InputUtil.IsGamepadUIEnabled() then return end
		busy = true
		local scale, down = box:GetScale(), ROLLS.Down()
		for i = 1, column.maxIndex or 0 do
			local frame = column.rollFrames[i]
			if frame then
				frame:SetScale(scale)
				frame:ClearAllPoints()
				if down then
					frame:SetPoint("TOP", box, "TOP", 0, -(i - 1) * pitch)
				else
					frame:SetPoint("BOTTOM", box, "BOTTOM", 0, (i - 1) * pitch)
				end
			end
		end
		busy = false
	end
	-- The direction changed: the rolls up now and the card are laid again.
	function ROLLS.Turned()
		Lay()
		if HUD.Sampling(box) then Sample(true) end
	end
	local function Follow()
		local seated = Seated()
		if seated ~= held then
			held = seated
			if not seated then
				-- Given back: the game's own scale, and its own places for the rolls up now.
				for i = 1, ROLLS.frames do
					local frame = rawget(_G, "GroupLootFrame" .. i)
					if frame then frame:SetScale(1) end
				end
				if (column.maxIndex or 0) > 0 and GroupLootContainer_Update then GroupLootContainer_Update(column) end
				return
			end
		end
		Lay()
	end
	hooksecurefunc(box, "SetPoint", Follow)
	hooksecurefunc(box, "SetScale", Follow)
	if GroupLootContainer_Update then hooksecurefunc("GroupLootContainer_Update", Lay) end
	Follow()
	return box
end

Shy.core:Settings({
	{ id = "rolls.grow", label = "Loot rolls stack", piece = ROLLS.id, words = "loot roll need greed direction grow up down",
		items = { { value = "up", text = "Upward" }, { value = "down", text = "Downward" } },
		get = function() return ROLLS.Down() and "down" or "up" end,
		set = function(value) Shy.core.db.rollsDown = value == "down" or nil end,
		default = "up",
		apply = function() if ROLLS.Turned then ROLLS.Turned() end end,
		desc = "Which way more loot rolls stack from the first one. Move the stack in Edit Mode." },
})

-- The gamepad's legend (the buttons listed in the screen's top left corner) hangs from a point of its own, ten by
-- ten: each of its lists is drawn right and down from there. A piece of ours stands for the list it shows as you
-- play, up while you arrange in gamepad mode with the legend switched on in the game's options. Placed or sized,
-- the game's point follows the piece at the piece's scale; never changed, or reset, the point is where the game
-- had it and nothing of the game's is touched.
-- A held button brings a wider and taller list. Once the piece is placed, every list hangs from the piece's corner
-- nearest the screen's own (LEGEND.Corner), so a larger one grows into the screen wherever the piece stands: the
-- game's point is moved as the list changes (after the legend's ShowGroup).
--   w, h: the resting list's size, where it can't be read. list: that list's name among the legend's.
local LEGEND = { id = "game.GamepadPersistentInputLegend", title = "Gamepad legend", w = 320, h = 130,
	cvar = "GamepadShowPersistentInputLegend", list = "GAMEPLAY" }
F.LEGEND = LEGEND

-- The side and end of the piece its lists hang from: "LEFT" or "RIGHT", "TOP" or "BOTTOM". The half of the screen
-- the piece's middle is in, each way. Never changed, the top left, as the game ships.
-- Where the piece stands: left, bottom, right and top in UIParent units. By its kept place, else as it is read.
function LEGEND.Rect(box)
	local saved = HUD.Entry(box)
	if saved and saved.x and saved.y then
		local s = box:GetScale()
		return saved.x * s, saved.y * s, (saved.x + box:GetWidth()) * s, (saved.y + box:GetHeight()) * s
	end
	return Shy.UI.ScreenRect(box, true)
end

function LEGEND.Corner(box)
	if not HUD.IsChanged(box) then return "LEFT", "TOP" end
	local l, b, r, t = LEGEND.Rect(box)
	if not l then return "LEFT", "TOP" end
	return (l + r) / 2 > UIParent:GetWidth() / 2 and "RIGHT" or "LEFT", (b + t) / 2 < UIParent:GetHeight() / 2 and "BOTTOM" or "TOP"
end

-- The list up now: its ground's width and height, in the legend's own units. None up: the resting list's.
function LEGEND.Up(legend)
	local lists = legend.groups
	if type(lists) == "table" then
		for _, list in pairs(lists) do
			local ground = type(list) == "table" and list[1]
			local up = false
			if ground then up = ground:IsShown() end
			if not issecretvalue(up) and up then
				local w, h = ground:GetSize()
				if Readable(w) and Readable(h) and w > 0 and h > 0 then return w, h end
			end
		end
	end
	return LEGEND.restW or LEGEND.w, LEGEND.restH or LEGEND.h
end

-- The legend's frame while it is in use: gamepad mode, and switched on in the game's options. Else nil.
function F.LegendUp()
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	if not (legend and Shy.UI.PadOn() and C_CVar.GetCVarBool(LEGEND.cvar)) then return nil end
	return legend
end

-- How far the legend reaches at its most: a held button's list is wider and taller than the resting one, and
-- grows from the corner its lists hang from. Left, bottom, right and top in UIParent units, nil while it isn't in
-- use.
function F.LegendReach()
	local legend = F.LegendUp()
	if not legend then return nil end
	local k = legend:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local wide, tall = LEGEND.w, LEGEND.h
	for _, part in ipairs({ legend:GetChildren() }) do
		local w, h = part:GetSize()
		if Readable(w) and Readable(h) then wide, tall = math.max(wide, w), math.max(tall, h) end
	end
	wide, tall = wide * k, tall * k
	local box = LEGEND.box
	local l, b, r, t
	if box then l, b, r, t = LEGEND.Rect(box) end
	if l then
		local across, up = LEGEND.Corner(box)
		if across == "RIGHT" then l = r - wide else r = l + wide end
		if up == "BOTTOM" then t = b + tall else b = t - tall end
		return l, b, r, t
	end
	-- (No piece stands for it: from the game's point, right and down.)
	local left, top = legend:GetLeft(), legend:GetTop()
	if not (Readable(left) and Readable(top)) then return nil end
	return left * k, top * k - tall, left * k + wide, top * k
end

function F.Legend()
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	if LEGEND.box or not legend then return LEGEND.box end
	local point, to, toPoint, x, y = legend:GetPoint(1)
	local scale = legend:GetScale()
	if point ~= "TOPLEFT" or toPoint ~= "TOPLEFT" or (to ~= nil and to ~= UIParent) or not (Readable(x) and Readable(y) and Readable(scale)) then return end
	-- (The resting list's ground is the first frame of its list.)
	local lists = legend.groups
	local resting = type(lists) == "table" and type(lists[LEGEND.list]) == "table" and lists[LEGEND.list][1]
	local wide, tall = LEGEND.w, LEGEND.h
	if resting then
		local w, h = resting:GetSize()
		if Readable(w) and Readable(h) and w > 0 and h > 0 then wide, tall = w, h end
	end
	local box = HUD.Create({
		id = LEGEND.id, title = LEGEND.title, width = wide, height = tall,
		point = { "TOPLEFT", "TOPLEFT", x, y }, group = "screen",
		shown = function() return false end,
		-- (No piece of the screen with keys and mouse, or with the legend switched off.)
		away = function() return F.LegendUp() == nil end,
	})
	LEGEND.box, LEGEND.restW, LEGEND.restH = box, wide, tall
	box:EnableMouse(false)
	-- held: the game's point is on the piece. corner, dx, dy: where on it, as last set.
	local held, corner, dx, dy = false, nil, nil, nil
	local function Follow()
		if not HUD.IsChanged(box) then
			-- (Given back: the game's own scale and point.)
			if held then
				held, corner = false, nil
				legend:SetScale(scale)
				legend:ClearAllPoints()
				legend:SetPoint(point, UIParent, toPoint, x, y)
			end
			return
		end
		held = true
		local to = box:GetScale()
		if legend:GetScale() ~= to then legend:SetScale(to) end
		-- The list up now hangs from the piece's corner nearest the screen's: its far sides are where they grow.
		local across, up = LEGEND.Corner(box)
		local w, h = LEGEND.Up(legend)
		local nx, ny = across == "RIGHT" and -w or 0, up == "BOTTOM" and h or 0
		local on = up .. across
		if corner == on and dx == nx and dy == ny then return end
		corner, dx, dy = on, nx, ny
		legend:ClearAllPoints()
		legend:SetPoint("TOPLEFT", box, on, nx, ny)
	end
	hooksecurefunc(box, "SetPoint", Follow)
	hooksecurefunc(box, "SetScale", Follow)
	-- (Another list is up: a held button's, or the resting one again.)
	if type(legend.ShowGroup) == "function" then hooksecurefunc(legend, "ShowGroup", Follow) end
	Follow()
	-- (The mode turned, or the legend switched: its outline comes or goes while you arrange.)
	Shy:On("SHY_PAD_SCREEN", function() HUD.Update(box) end)
	return box
end

local function Adopt(frame, id, title, editMode, scale, ghost, group)
	if HUD.Adopted(frame) then return end
	local system = frame.system ~= nil and NameOf(Enum.EditModeSystem, frame.system)
	HUD.Adopt(frame, { id = id, title = title, editMode = editMode, plain = editMode, scale = scale, generic = true, ghost = ghost,
		group = group, seat = not (system and NO_SEAT[system]) })
end

function F.AdoptAll()
	for _, other in ipairs(F.OTHERS) do
		local frame = rawget(_G, other.name)
		if frame then Adopt(frame, "game." .. other.name, other.title, false, other.scale, other.ghost ~= false, other.group) end
	end
	for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do
		local system = frame.system
		if system and not SKIP[system] then
			local id = "game." .. (frame:GetName() or (system .. "." .. (frame.systemIndex or 0)))
			Adopt(frame, id, Title(frame), true, not FIXED[system], F.Ghost)
		end
	end
	F.Alerts()
	F.Rolls()
	F.Legend()
	local reporter = PTR_IssueReporter   -- only on a client with the beta's reporting tool
	if reporter then Adopt(reporter, "game.PTR_IssueReporter", "Issue reporter", false, true, nil, "screen") end
end

-- After the frame that fired, so an addon adopting on the same event goes first. Systems that load
-- later (the cooldown viewers, the damage meter) register with Edit Mode as their addon loads.
local ready, soon = false, false
local function Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		F.AdoptAll()
	end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then ready = true end
	if ready then Soon() end
end)
