-- Where lanes are anchored: beside or above a nameplate, on a unit frame, and in a HUD box beside you.
-- With ShyPlates, lanes anchor to its housing frame and take extents from Shy.addons.Plates:Room,
-- so they hold at any plate scale. Other nameplates get numbers above.

local ADDON, ns = ...
local T, Stage = ns.T, ns.Stage
local UI, HUD = Shy.UI, Shy.HUD

local W = {}
ns.Where = W

local GAP = 4        -- between the plate's outermost piece and a number beside it
local FOOT = -1      -- y from the housing's bottom that centers a number on the health bar
local OVER = 3       -- between the plate's topmost piece and a number above it
local HEAL_X = 46    -- above a plate, heals start this far right of center
local BARE = 1       -- assumed top extent of a nameplate ShyPlates doesn't draw
local FELL = 1.2     -- seconds after a plate's last hit, or its removal, that a gain counts as from that kill

-- Size, lane inset from the sides and bottom, and default position.
-- Gains show `over` the box's top, centered.
local YOU = { width = 300, height = 44, inward = 64, foot = 8, over = 22, point = { "CENTER", "CENTER", 0, -24 } }

local byPlate = {}   -- nameplate -> its lanes
-- A friend with no nameplate gets heals over the top of their unit frame.
local FRAME = { over = 2 }
local onFrame = {}   -- a unit frame's button -> its lanes
local buttons        -- unit -> its frame's button, built from ShyFrames once
local above = CreateFrame("Frame", nil, UIParent)
above:SetAllPoints()
above:SetFrameStrata("MEDIUM")
local you, box

function W.Pair()
	return { hurt = Stage.Lane("deal"), heal = Stage.Lane("heal") }
end

-- `full` means a bar plate, not name-only. `left`, `right` and `top` are how far its pieces reach.
-- Crits always land above the center.
function W.Around(pair, frame, full, left, right, top)
	pair.crit = pair.crit or Stage.Lane("deal")
	pair.gain = pair.gain or Stage.Lane("gain")
	local hurt, heal, crit, gain = pair.hurt, pair.heal, pair.crit, pair.gain
	hurt.to, heal.to, crit.to, gain.to = frame, frame, frame, frame
	-- Kill gains rise above where a crit lands, so they never cover the killing blow.
	gain.rel, gain.x, gain.y, gain.justify, gain.fan = "TOP", 0, top + OVER + Stage.Landing(T.db.size), "CENTER", 1
	if full and T.db.place == "beside" then
		hurt.rel, hurt.x, hurt.y, hurt.justify, hurt.fan = "BOTTOMLEFT", -(left + GAP), FOOT, "RIGHT", -1
		heal.rel, heal.x, heal.y, heal.justify, heal.fan = "BOTTOMRIGHT", right + GAP, FOOT, "LEFT", 1
	else
		hurt.rel, hurt.x, hurt.y, hurt.justify, hurt.fan = "TOP", 0, top + OVER, "CENTER", 0
		heal.rel, heal.x, heal.y, heal.justify, heal.fan = "TOP", HEAL_X, top + OVER, "LEFT", 1
	end
	crit.rel, crit.x, crit.y, crit.justify = "TOP", 0, top + OVER, "CENTER"
end

-- Placed again on every call because the plate's extents change.
function W.Plate(nameplate)
	local pair = byPlate[nameplate]
	if not pair then
		pair = W.Pair()
		byPlate[nameplate] = pair
	end
	local plates = Shy.addons.Plates
	local root, full, left, right, top, half, lift, tall
	if plates and plates.Room then root, full, left, right, top, half, lift, tall = plates:Room(nameplate) end
	if root then
		W.Around(pair, root, full, left, right, top)
		pair.half, pair.lift, pair.tall = half, lift, tall
	else
		W.Around(pair, nameplate, false, 0, 0, BARE)
		pair.half = nil
	end
	return pair
end

-- Stage.Detach's fallback. The lane's anchor measured from the nameplate's bottom.
local function FromFoot(pair, lane, nameplate)
	if not pair.half or lane.to == nameplate then return nil end
	local x, y = lane.x, lane.y + pair.lift
	if lane.rel == "BOTTOMLEFT" then
		x = x - pair.half
	elseif lane.rel == "BOTTOMRIGHT" then
		x = x + pair.half
	else
		y = y + pair.tall
	end
	return nameplate, "BOTTOM", x, y
end

-- UnitIsDead can be secret. Then the unit counts as alive.
local function Died(nameplate, unit)
	if not unit then
		if nameplate:IsForbidden() then return false end
		unit = nameplate.unitToken   -- set by Blizzard's nameplate code
	end
	if type(unit) ~= "string" or issecretvalue(unit) then return false end
	local dead = UnitIsDead(unit)
	if issecretvalue(dead) then return false end
	return dead == true
end

-- One unit's time on a nameplate frame, since the frames are pooled: { nameplate, guid, gone, pair, died, reused, was }.
-- A hit can be drawn some time after it's reported, or be reported after its nameplate is gone. A melee killing blow
-- usually is. Then its number goes where the nameplate last was. gone: when the nameplate was removed. pair: its lanes from then on.
-- reused: the frame shows another unit by now. was: the life of the same unit on the nameplate it had before, since a
-- dying mob often gets a new one.
local lives = {}     -- nameplate -> the life of the unit it shows
local ended = {}     -- nameplate -> the life before that
local SWAP = 0.15    -- seconds between a mob losing its nameplate and getting another one
local LATE = 1.5     -- seconds after a nameplate is gone in which a hit on its unit can still be reported

function W.Life(nameplate)
	if not nameplate or nameplate:IsForbidden() then return nil end
	local life = lives[nameplate]
	if not life then
		life = { nameplate = nameplate }
		local unit = nameplate.unitToken   -- set by Blizzard's nameplate code
		if type(unit) == "string" and not issecretvalue(unit) then life.guid = UnitGUID(unit) end
		lives[nameplate] = life
	end
	return life
end

-- The lanes for a hit on this life.
function W.Of(life)
	if not life.gone then return W.Plate(life.nameplate) end
	if not life.reused then return life.pair end
	local gain = W.You().gain
	return { hurt = gain, heal = gain }
end

-- The life that ended lately whose unit has this GUID. A secret GUID can't be compared, so it's never found.
function W.Lately(guid)
	if guid == nil or issecretvalue(guid) then return nil end
	local now = GetTime()
	for _, life in pairs(ended) do
		if now - life.gone <= LATE and life.guid ~= nil and not issecretvalue(life.guid) and life.guid == guid then return life end
	end
end

-- The life that ended just now. For a secret GUID, when only the time tells that a new nameplate shows the same unit.
local function JustGone()
	local now, newest = GetTime(), nil
	for _, life in pairs(ended) do
		if now - life.gone <= SWAP and issecretvalue(life.guid) and (not newest or life.gone > newest.gone) then newest = life end
	end
	return newest
end

-- The nameplate shows a new unit.
function W.Reuse(nameplate, unit)
	local guid = UnitGUID(unit)
	local was
	if issecretvalue(guid) then was = JustGone() else was = W.Lately(guid) end
	local life = ended[nameplate]
	if life then life.reused, ended[nameplate] = true, nil end
	if was then lives[nameplate] = { nameplate = nameplate, guid = was.guid, was = was } end
end

-- Whether a hit on `life` can belong to something aimed at `aimed`, an earlier or the same life.
function W.Same(life, aimed)
	return life == aimed or (life ~= nil and aimed ~= nil and life.was == aimed)
end

-- The nameplate is losing its unit. Its numbers carry on, and the killing blow gets marked.
function W.LetGo(nameplate, unit)
	local life = lives[nameplate]
	lives[nameplate] = nil
	if life and not byPlate[nameplate] and not nameplate:IsForbidden() then W.Plate(nameplate) end   -- for a hit still to come
	local pair = byPlate[nameplate]
	if life then
		life.gone, life.pair = GetTime(), pair
		ended[nameplate] = pair and life or nil
	end
	if not pair then return end
	byPlate[nameplate] = nil
	if pair.at and GetTime() - pair.at <= FELL then pair.at, W.recent = GetTime(), pair end
	if Died(nameplate, unit) then
		W.Slain(pair)
		if life then life.died = true end
	end
	Stage.Detach(pair.hurt, FromFoot(pair, pair.hurt, nameplate))
	Stage.Detach(pair.heal, FromFoot(pair, pair.heal, nameplate))
	Stage.Detach(pair.crit, FromFoot(pair, pair.crit, nameplate))
	Stage.Detach(pair.gain, FromFoot(pair, pair.gain, nameplate))
end

-- Gains that follow soon after count as from this unit.
function W.Hit(pair)
	pair.at, W.recent = GetTime(), pair
end

-- Seen dead, or XP came right after a hit. Marks its last hit as the killing blow, once.
-- While only your hits show, someone else may have killed it. Then Feed.lua marks yours by its kill line.
function W.Slain(pair)
	if pair.slain then return end
	pair.slain = true
	if ns.Feed.OnlyMine() and ns.Whose.Kills() then return end
	Stage.Final(pair.hurt, pair.crit)
end

-- Kill gains (`ofKill`) go over the unit just hit, else by your character.
-- Returns the lane, plus the unit's lanes in the first case.
function W.Gain(ofKill)
	local pair = W.recent
	if ofKill and pair and ns.Feed.Drawing() and GetTime() - pair.at <= FELL then return pair.gain, pair end
	return W.You().gain
end

-- Lanes on a party member's or your target's frame. Returns nil when it has no visible frame.
function W.Frame(unit)
	local frames = Shy.addons.Frames
	if not (frames and frames.EachFrame) then return nil end
	if not buttons then
		buttons = {}
		frames:EachFrame(function(_, kind, of, button)
			if kind == "party" or kind == "target" then buttons[of] = button end
		end)
	end
	local button = buttons[unit]
	if not button or not button:IsVisible() then return nil end
	local pair = onFrame[button]
	if not pair then
		pair = W.Pair()
		local heal = pair.heal
		heal.to, heal.rel, heal.x, heal.y, heal.justify, heal.parent = button, "TOP", 0, FRAME.over, "CENTER", above
		onFrame[button] = pair
	end
	return pair
end

function W.LetGoAll()
	for nameplate in pairs(byPlate) do W.LetGo(nameplate) end
end
local function Gone(nameplate, unit) W.LetGo(nameplate, unit) end

function W.You()
	local scale = box:GetScale()
	you.hurt.scale, you.heal.scale, you.gain.scale = scale, scale, scale
	return you
end

local samples = {}
local function Sample(lane, point, text, color)
	local fs = box:CreateFontString(nil, "OVERLAY")
	fs:SetPoint(point, box, lane.rel, lane.x, lane.y)
	fs.say, fs.color = text, color
	samples[#samples + 1] = fs
end

-- Lets another file add a sample once the box exists.
function W.Sample(lane, point, text, color)
	Sample(lane, point, text, color)
	W.PaintSamples()
end

local function PaintSamples()
	local size = math.max(6, math.floor(Stage.SIZE * T.db.size + 0.5))
	for _, fs in ipairs(samples) do
		Stage.Face(fs, size)
		fs:SetText(fs.say)
		UI.Ink(fs, fs.color)
	end
end

function W.Start()
	box = HUD.Create({
		id = "shyhits-you", title = "Hits on you",
		group = "alerts",
		width = YOU.width, height = YOU.height, point = YOU.point,
		shown = function() return false end,   -- visible in Edit Mode only
		-- Edit Mode's switch for "On you". Turning it on also turns the numbers on.
		-- Through the list, so the rows' apply runs and the rest of the family hears it.
		switch = {
			get = function() return T.db.on ~= false and T.db.you ~= false end,
			set = function(on)
				if on then Shy.Settings.Change("Hits", "on", true) end
				Shy.Settings.Change("Hits", "you", on)
			end,
			hint = "The hits and heals you take, beside you",
		},
	})
	W.box = box
	you = W.Pair()
	you.hurt.tone = "hurt"
	you.hurt.to, you.hurt.rel, you.hurt.x, you.hurt.y, you.hurt.justify, you.hurt.fan = box, "BOTTOMLEFT", YOU.inward, YOU.foot, "RIGHT", -1
	you.heal.to, you.heal.rel, you.heal.x, you.heal.y, you.heal.justify, you.heal.fan = box, "BOTTOMRIGHT", -YOU.inward, YOU.foot, "LEFT", 1
	you.gain = Stage.Lane("gain")
	you.gain.to, you.gain.rel, you.gain.x, you.gain.y, you.gain.justify, you.gain.fan = box, "TOP", 0, YOU.over, "CENTER", 1
	W.PaintSamples = PaintSamples
	Sample(you.hurt, "BOTTOMRIGHT", "-45", UI.colors.bad)
	Sample(you.heal, "BOTTOMLEFT", "+312", UI.colors.good)
	PaintSamples()
	ns.OnApply(PaintSamples)
	Shy:On("SHY_FONT", PaintSamples)

	-- Fired by ShyPlates while its plate is still on the nameplate.
	Shy:On("SHY_NAMEPLATE_GONE", Gone)
	Shy:On("SHY_NAMEPLATES", W.LetGoAll)
end
