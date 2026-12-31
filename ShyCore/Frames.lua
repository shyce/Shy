-- Makes the game's frames movable in Edit Mode alongside our pieces (HUD.Adopt).
--
-- That's every frame the game's Edit Mode places, plus some it doesn't: F.OTHERS, the alerts, the loot rolls, the
-- gamepad's button legend and the beta's issue reporter. An addon that adopts one of them wins, before or after.

local HUD = Shy.HUD

local F = {}
HUD.Frames = F

-- Not adopted: the art at the ends of the main bar.
local SKIP = { [Enum.EditModeSystem.MainActionBarEndCap] = true }
-- Can't be scaled: docked chat windows and their tabs wouldn't follow the first window.
local FIXED = { [Enum.EditModeSystem.ChatFrame] = true }
-- Nothing can dock to these (HUD's `seat = false`). By name in Enum.EditModeSystem.
local NO_SEAT = { AuraFrame = true }
-- A "ghost" is the empty outline shown for a game frame that's hidden right now (no target, no cast), so you can still
-- place it. F.Ghost says which frames get one.
--   blocked, keep, read: for StoodDown. keep is in seconds.
--   bars: the action bars that get one. The numbered bars are only hidden when you turned them off.
local BARS = Enum.EditModeActionBarSystemIndices
local GHOST = { blocked = "alwaysBlocked", keep = 1, read = setmetatable({}, { __mode = "k" }),
	bars = { [BARS.StanceBar] = true, [BARS.PetActionBar] = true, [BARS.PossessActionBar] = true } }

-- The group each frame belongs to in Edit Mode's Show list (HUD's Show). "screen" is what you see all the time.
-- By name in Enum.EditModeSystem. A table is for a system whose frames differ: names from the enum in `of`, and
-- `rest` for the others.
F.GROUP = {
	ActionBar = { of = "EditModeActionBarSystemIndices", rest = "screen",
		StanceBar = "special", PetActionBar = "special", PossessActionBar = "special" },
	UnitFrame = { of = "EditModeUnitFrameSystemIndices", rest = "screen",
		Target = "target", Focus = "target", Party = "party", Raid = "raid", Boss = "boss", Arena = "boss", Pet = "pet" },
	AuraFrame = { of = "EditModeAuraFrameSystemIndices", rest = "trackers", BuffFrame = "buffs", DebuffFrame = "buffs" },
	StatusTrackingBar = { of = "EditModeStatusTrackingBarSystemIndices", rest = "trackers", StatusTrackingBar1 = "screen" },
	-- Tracked buffs only show while they're active.
	CooldownViewer = { of = "EditModeCooldownViewerSystemIndices", rest = "screen", BuffIcon = "trackers", BuffBar = "trackers" },
	Minimap = "screen", ChatFrame = "screen", ObjectiveTracker = "screen", MicroMenu = "screen", Bags = "screen",
	DamageMeter = "screen", MainActionBarEndCap = "screen", GamepadMainActionBar = "special",
	CastBar = "cast", SwingTimer = "swing",
	EncounterBar = "special", ExtraAbilities = "special", VehicleLeaveButton = "special", TotemActionBar = "special",
	TalkingHeadFrame = "alerts", EncounterEvents = "alerts", RaidWarning = "alerts", LossOfControl = "alerts",
	LootFrame = "loot",
	-- HudTooltip is where tooltips open when they don't follow the mouse.
	HudTooltip = "screen", DurabilityFrame = "trackers", TimerBars = "trackers", VehicleSeatIndicator = "trackers",
	ArchaeologyBar = "trackers", PersonalResourceDisplay = "trackers", GroupFinder = "trackers",
}

local function NameOf(enum, value)
	for name, v in pairs(enum) do
		if v == value then return name end
	end
end

-- Returns the frame's group, or nil for one Edit Mode doesn't place.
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

-- Whether a roleset keeps the frame hidden, which is how our addons turn off a game frame they replace. Cached for
-- GHOST.keep seconds, because GetRolesetNames returns a new table each call.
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

-- For an addon that replaces a game frame: the frame gets no ghost while fn() is true. `id` is "game.<frame name>".
GHOST.standIns = {}
function HUD.StandIn(id, fn)
	GHOST.standIns[id] = fn
end

-- Whether a hidden game frame gets a ghost. No for one an addon of ours replaces, places or fades out.
function F.Ghost(box)
	local frame = box.foreign
	if HUD.Seated(box) then return false end
	local standIn = GHOST.standIns[box.id]
	if standIn and standIn() then return false end
	if frame.system == Enum.EditModeSystem.ActionBar and not GHOST.bars[frame.systemIndex or 0] then return false end
	if frame.system == Enum.EditModeSystem.GamepadMainActionBar and not C_GamePad.IsEnabled() then return false end
	if StoodDown(frame) then return false end
	local alpha = Shy.Alpha(frame)
	return alpha ~= nil and alpha >= 0.05
end

-- Returns the boxes showing as ghosts now. One whose visibility is secret isn't counted.
function F.Ghosts()
	local list = {}
	HUD.Each(function(box)
		if box.ghost == F.Ghost and HUD.Act.Showing(box) then
			local shown = box.foreign:IsVisible()
			if not issecretvalue(shown) and not shown then list[#list + 1] = box end
		end
	end)
	return list
end

-- Returns a name to show for a game frame: the game's Edit Mode name, else one made from the system's name in the enum.
-- English names are written like ours, with one capital: "Cast Bar" becomes "Cast bar". "HUD" stays.
F.ENGLISH = { enUS = true, enGB = true }
function F.Title(frame)
	local ok, name = pcall(frame.GetSystemName, frame)
	if ok and type(name) == "string" and name ~= "" then
		if F.ENGLISH[GetLocale()] then name = name:gsub("(%A)(%u%l)", function(before, word) return before .. word:lower() end) end
		return name
	end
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

-- Frames the game's Edit Mode can't move. Only ones with an anchor and a size.
--   scale        the player may scale it
--   ghost=false  no ghost: the frame rate label has no size until it's shown
F.OTHERS = {
	{ name = "PetCastingBarFrame", title = "Pet cast bar", scale = true, group = "pet" },
	{ name = "TicketStatusFrame", title = "Ticket status", scale = true, group = "alerts" },
	{ name = "UIWidgetBelowMinimapContainerFrame", title = "Under the minimap", scale = false, group = "trackers" },
	{ name = "FramerateFrame", title = "Frame rate", scale = true, group = "trackers", ghost = false },
}

-- The game's alerts (loot won, recipe learned) stack up from AlertFrame, which is too small to drag. This box covers
-- the first alert's spot and only shows in Edit Mode. Once you move it, AlertFrame follows it. Until then, or after a
-- reset, AlertFrame stays where the game put it. Skipped if another addon has already moved AlertFrame.
local ALERTS = { id = "game.AlertFrame", title = "Game alerts", w = 276, h = 96, gap = 10 }

function F.Alerts()
	local anchor = rawget(_G, "AlertFrame")
	if ALERTS.box or not anchor then return ALERTS.box end
	local point, to, toPoint, x, y = anchor:GetPoint(1)
	local tall = anchor:GetHeight()
	if point ~= "BOTTOM" or toPoint ~= "BOTTOM" or (to ~= nil and to ~= UIParent) or issecretvalue(y) or issecretvalue(tall) then return end
	-- The first alert sits a gap above AlertFrame.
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

-- Loot rolls (GroupLootFrame1 to 4), which the game stacks above the main bar. This box covers the whole stack and only
-- shows in Edit Mode, with a card marking the first roll. Once you move it, or an addon of ours places it
-- (HUD.SetHome), the rolls stack inside it at its scale. The game still picks each roll's slot.
--   foot: where the stack starts if the game's can't be read, in UIParent units
local ROLLS = { id = "game.GroupLootContainer", title = "Loot rolls", frames = 4, foot = 200,
	FIRST = "First roll", UP = "More stack above it", DOWN = "More stack under it", pad = 10 }
F.ROLLS = ROLLS

-- True to stack down from the box's top, false to stack up from its bottom.
function ROLLS.Down() return Shy.core.db.rollsDown == true end

local function Readable(v) return type(v) == "number" and not issecretvalue(v) end

-- Returns a roll's height plus the gap to the next.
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
	-- The bottom of the game's stack, to show the box there until it's moved.
	local stack = rawget(_G, "BottomManagedFrameContainer")
	local foot = stack and stack:GetBottom()
	local made = { "BOTTOM", "BOTTOM", 0, Readable(foot) and foot or ROLLS.foot }
	local card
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
	-- Also runs after the game places the rolls (GroupLootContainer_Update).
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
	function ROLLS.Turned()
		Lay()
		if HUD.Sampling(box) then Sample(true) end
	end
	local function Follow()
		local seated = Seated()
		if seated ~= held then
			held = seated
			if not seated then
				-- Reset: hand the rolls back to the game.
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

-- The gamepad's button legend, in the top left corner of the screen. Its lists draw right and down from a tiny frame
-- that's too small to drag. This box covers the normal list and only shows in Edit Mode, in gamepad mode with the
-- legend turned on. Once you move or scale it, the legend follows it.
--
-- Holding a button shows a larger list. A moved legend draws its lists from the box's corner nearest the screen's
-- (LEGEND.Corner), so a larger one never runs off the screen.
--   w, h   the normal list's size, if it can't be read
--   list   the normal list's name in legend.groups
local LEGEND = { id = "game.GamepadPersistentInputLegend", title = "Gamepad legend", w = 320, h = 130,
	cvar = "GamepadShowPersistentInputLegend", list = "GAMEPLAY" }
F.LEGEND = LEGEND

-- Returns the box's left, bottom, right and top in UIParent units, from its saved place if it has one.
function LEGEND.Rect(box)
	local saved = HUD.Entry(box)
	if saved and saved.x and saved.y then
		local s = box:GetScale()
		return saved.x * s, saved.y * s, (saved.x + box:GetWidth()) * s, (saved.y + box:GetHeight()) * s
	end
	return Shy.UI.ScreenRect(box, true)
end

-- Returns "LEFT" or "RIGHT", then "TOP" or "BOTTOM": the box's corner nearest the screen's. Top left if never moved.
function LEGEND.Corner(box)
	if not HUD.IsChanged(box) then return "LEFT", "TOP" end
	local l, b, r, t = LEGEND.Rect(box)
	if not l then return "LEFT", "TOP" end
	return (l + r) / 2 > UIParent:GetWidth() / 2 and "RIGHT" or "LEFT", (b + t) / 2 < UIParent:GetHeight() / 2 and "BOTTOM" or "TOP"
end

-- Returns the size of the list showing now, or the normal list's if none is. In the legend's scale. A list's first
-- frame is its background.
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

-- Returns the legend's frame, or nil outside gamepad mode or with the legend turned off.
function F.LegendUp()
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	if not (legend and Shy.UI.PadOn() and C_CVar.GetCVarBool(LEGEND.cvar)) then return nil end
	return legend
end

-- Returns the space the legend's largest list takes: left, bottom, right and top in UIParent units. Nil if the legend
-- isn't in use.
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
	-- No box: the lists draw right and down from the legend's frame.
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
		away = function() return F.LegendUp() == nil end,
	})
	LEGEND.box, LEGEND.restW, LEGEND.restH = box, wide, tall
	box:EnableMouse(false)
	-- held: the legend is anchored to the box. corner, dx, dy: the last anchor, to skip an unchanged one.
	local held, corner, dx, dy = false, nil, nil, nil
	local function Follow()
		if not HUD.IsChanged(box) then
			-- Reset: back to the game's scale and place.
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
		-- Lists always draw right and down, so for the other corners the legend is moved by the list's size.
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
	if type(legend.ShowGroup) == "function" then hooksecurefunc(legend, "ShowGroup", Follow) end
	Follow()
	-- Gamepad mode turned on or off.
	Shy:On("SHY_PAD_SCREEN", function() HUD.Update(box) end)
	return box
end

-- True while a cooldown viewer is visible with no icon or bar in it. The game shows the viewer all the time and hides its
-- items while they aren't active.
function F.Vacant(frame)
	local pool = frame.itemFramePool
	if not pool then return false end
	for item in pool:EnumerateActive() do
		local shown = item:IsShown()
		if issecretvalue(shown) or shown then return false end
	end
	return true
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

-- Runs a frame after the event, so an addon that adopts a frame on the same event goes first. ADDON_LOADED is for
-- the game's addons that load later and add frames (cooldowns, damage meter).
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
