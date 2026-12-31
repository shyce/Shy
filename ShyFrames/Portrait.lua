-- Portraits at one end of a unit frame, in two styles (T.db.portrait.style):
--   ours      a square inset in the frame, as tall as the bars' room. The frame's housing is its border.
--   blizzard  a circle as tall as the frame at its end. Our dial sits under the look's fine ring (UI.LookRing), or
--             the dial's ring is tinted by your color, a player's class (T.db.portrait.ring) or a pet's mood.
-- A picture is a class icon, the game's flat portrait, or a 3D head. A model takes no mask, so a round head is drawn
-- in strips, each clipped by a separate frame to a band inside the ring (Strips).
-- Layout.lua decides which frames get one and at which end (L.PORTRAITS, L.UNITS). Only our regions move, so a
-- portrait can come and go in combat.

local ADDON, ns = ...
local T, L = ns.T, ns.Layout
local UI, Theme, Slot = Shy.UI, Shy.Theme, Shy.Slot

local P = {}
ns.Portrait = P

-- Frame levels over the host. Marks sit at 6 and words at 7. The level badge sits over the crowd control cover.
local LEVELS = { col = 2, head = 3, rim = 4, cover = 4, button = 5, badge = 8 }
local CROP = UI.ICON_TRIM[1]
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- the game's round mask, also a round swipe
local SOLID = "Interface\\Buttons\\WHITE8X8"
local SHADE = Theme.SWIPE
local GLASS = { 0.16, 0.16, 0.19 }   -- the dial's ring under a look's ring, toned down so two rings don't show
local ACCENT, CLASS = {}, {}         -- reused color tables, filled again on every tint
local COVER_FILTER = "HARMFUL|CROWD_CONTROL"
local FADE, TIME = 0.52, 0.36   -- the cover's bottom shade and its time text, as fractions of its side
local CLEAR = 0.25              -- how far inside the ring's outer edge a round head's strip stops, in units
local Light = Shy.Head.Light

-- What "look" means when the unit frame style doesn't set it.
local OURS = ns.PORTRAIT_OURS

-- Returns what "look" means for a portrait setting right now: the unit frame style's value, else the one in OURS.
function P.Look(key)
	return Theme.StylePart("frames", "portrait." .. key) or OURS[key]
end

-- Returns a portrait setting's value, with "look" resolved (P.Look).
function P.Pick(key)
	local db = T.db.portrait
	local value = db and db[key]
	if value ~= "look" then return value end
	return P.Look(key)
end

-- Returns "none", "class", "face" or "head" for a kind of frame.
function P.Mode(kind)
	local key = L.PORTRAITS[kind]
	return key and P.Pick(key) or "none"
end

function P.Ringed()
	return P.Pick("style") == "blizzard"
end

-- Whether a frame has a portrait, and what it takes from the bars (L.Bars). Returns on, the width given up, whether
-- it's on the right, the housing's inset from top and bottom, and the radius of a ring the bars start under.
function P.Room(plate)
	if P.Mode(plate.kind) == "none" then return false, 0, false, 0, 0 end
	local side, _, _, give, inset, _, ring = L.Portrait(L.Of(plate.kind), P.Ringed(), plate.pad)
	if side == 0 then return false, 0, false, 0, 0 end
	return true, give, L.Mirrored(plate.kind), inset, ring
end

-- Insets the plate's housing behind the circle, or not at all. Things on the housing's top edge (combo points, a
-- buff row) drop by the same amount (plate.drop). `foot` is the bottom inset when it differs from the top.
local function House(plate, inX, inset, mirrored, foot)
	local house = plate.house
	foot = foot or inset
	if not house or (plate.houseX == inX and plate.drop == inset and plate.houseFoot == foot and plate.houseMirrored == mirrored) then return end
	local dropped = plate.drop ~= inset
	plate.houseX, plate.drop, plate.houseFoot, plate.houseMirrored = inX, inset, foot, mirrored
	-- Always anchored by the same two corners. Each is set only when it moves.
	local left, right = mirrored and 0 or inX, mirrored and -inX or 0
	if house.shyLeft ~= left or house.shyTop ~= inset then
		house.shyLeft, house.shyTop = left, inset
		house:SetPoint("TOPLEFT", plate.owner, "TOPLEFT", left, -inset)
	end
	if house.shyRight ~= right or house.shyFoot ~= foot then
		house.shyRight, house.shyFoot = right, foot
		house:SetPoint("BOTTOMRIGHT", plate.owner, "BOTTOMRIGHT", right, foot)
	end
	if dropped and plate.SeatRiser then plate:SeatRiser() end
end

local function Build(plate)
	local owner = plate.owner
	local level = owner:GetFrameLevel()
	local box = { covering = false, heads = {}, tint = {} }
	local col = CreateFrame("Frame", nil, owner)
	col:SetFrameLevel(level + LEVELS.col)
	local rim = CreateFrame("Frame", nil, col)
	rim:SetFrameLevel(level + LEVELS.rim)
	rim:SetAllPoints(col)
	box.col, box.rim = col, rim
	box.face = col:CreateTexture(nil, "BACKGROUND")
	box.icon = rim:CreateTexture(nil, "ARTWORK")
	box.mask = rim:CreateMaskTexture()
	box.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	box.ring = rim:CreateTexture(nil, "ARTWORK", nil, 3)   -- over the picture. A look's ring sits over it (4 to 7).
	for _, t in ipairs({ box.face, box.ring }) do
		t:SetSnapToPixelGrid(false)   -- keeps it centered on the circle
		t:SetTexelSnappingBias(0)
	end
	plate.portrait = box
	return box
end

-- The dial ring's color, used instead of the look's ring: a hunter pet's mood (Mood.lua), your color, or a player's
-- class (T.db.portrait.ring). Returns nil for the look's ring.
local function OwnColor(unit)
	local mood = ns.Mood and ns.Mood.Ring(unit)
	if mood then return mood end
	local pick = T.db.portrait.ring
	if pick == "accent" then
		ACCENT[1], ACCENT[2], ACCENT[3] = Theme.Accent()
		return ACCENT
	end
	if pick == "class" and unit then
		local player = UnitIsPlayer(unit)
		if not issecretvalue(player) and player then
			local _, class = UnitClass(unit)
			if not issecretvalue(class) and class then
				CLASS[1], CLASS[2], CLASS[3] = ns.Units.ClassRGB(class)
				return CLASS
			end
		end
	end
	return nil
end

-- Either the look's ring over a dimmed dial ring, or the dial ring alone in OwnColor.
local function Tint(box, unit)
	if not box.ringed then return end
	local own = OwnColor(unit)
	if box.look then box.look:Plain(own == nil) end
	local c = own or (box.look and box.look:Worn() and GLASS) or Theme.skin.metal
	local tint = box.tint
	if tint[1] ~= c[1] or tint[2] ~= c[2] or tint[3] ~= c[3] then
		tint[1], tint[2], tint[3] = c[1], c[2], c[3]
		box.ring:SetVertexColor(c[1], c[2], c[3])
	end
end

-- A dial piece (Media\Portrait<piece>) centered on the circle. Its art extends past the circle by the pad.
local function Dial(t, piece, across, col)
	UI.Mipped(t, L.RING.media .. "Portrait" .. piece)
	local span = across * (1 + 2 * L.RING.pad)
	t:ClearAllPoints()
	t:SetPoint("CENTER", col, "CENTER", 0, 0)
	t:SetSize(span, span)
end

local Strips = Shy.Head.Strips
P.Strips = Strips

local Camera
local heads = setmetatable({}, { __mode = "k" })   -- every head model, for P.Refocus

-- A model doesn't inherit alpha from its frames. Without this a head stays solid while the HUD fades.
local function SeeThrough(model)
	local a = Shy.Alpha(model)
	if a ~= nil and a ~= model.shyAlpha then
		model.shyAlpha = a
		model:SetModelAlpha(a)
		return true
	end
	return false
end

-- The head models for the style: one for the square, or one per band of the circle. Made once and kept.
-- `limit`: create at most this many new strips hidden (used by P.Warm across post-login turns), returning
-- whether every strip for the current size exists.
local function Heads(plate, box, limit)
	local key = box.ringed and "round" or "square"
	local set = box.heads[key]
	if not set then
		set = { frames = {} }
		box.heads[key] = set
	end
	local at = box.ringed and box.r or box.side
	if set.at == at then return set end
	local level = plate.owner:GetFrameLevel() + LEVELS.head
	local bands = box.ringed and Strips(box.r, box.R - CLEAR) or { false }
	local made, complete = 0, true
	for i, band in ipairs(bands) do
		local model = set[i]
		if not model then
			if limit and made >= limit then
				complete = false
				break
			end
			made = made + 1
			local holder = box.col
			if band then
				holder = CreateFrame("Frame", nil, box.col)
				holder:SetClipsChildren(true)
				holder:SetFrameLevel(level)
				if limit then holder:Hide() end
				set.frames[i] = holder
			end
			model = CreateFrame("PlayerModel", nil, holder)
			model:SetFrameLevel(level)
			model:SetKeepModelOnHide(true)
			if limit then model:Hide() end
			if i == 1 then
				model:SetScript("OnShow", function()
					if box.pending then
						box.pending = nil
						P.Draw(plate)
					end
					P.Refocus()
				end)
			end
			model:SetScript("OnSizeChanged", P.Refocus)
			model:SetScript("OnModelLoaded", Camera)
			heads[model] = true
			set[i] = model
		end
		model:ClearAllPoints()
		if band then
			local holder = set.frames[i]
			holder:ClearAllPoints()
			holder:SetPoint("BOTTOMLEFT", box.col, "CENTER", -band[3], band[1])
			holder:SetPoint("TOPRIGHT", box.col, "CENTER", band[3], band[2])
			if not limit then holder:Show() end
			model:SetPoint("TOPLEFT", box.col, "CENTER", -box.r, box.r)
			model:SetPoint("BOTTOMRIGHT", box.col, "CENTER", box.r, -box.r)
		else
			model:SetAllPoints(box.col)
		end
	end
	if not complete then return nil end
	set.at = at
	for i = #bands + 1, #set do
		set[i]:Hide()
		if set.frames[i] then set.frames[i]:Hide() end
	end
	set.count = #bands
	return set
end

local function HideHeads(box, key)
	local set = box.heads[key]
	if not set then return end
	for i, model in ipairs(set) do
		if model:IsShown() then model:Hide() end
		if set.frames[i] then set.frames[i]:Hide() end
	end
end

-- Sets up the square's well or the dial round the circle for the current style and size.
local function Dress(plate, box)
	local side, ringed = box.side, box.ringed
	local col, icon, mask = box.col, box.icon, box.mask
	icon:ClearAllPoints()
	if ringed then
		local r, R = L.Ring(side)
		box.r, box.R = r, R
		Dial(box.face, "Face", side, col)
		Dial(box.ring, "Ring", side, col)
		box.face:Show()
		box.ring:Show()
		if box.slot then box.slot.well:Hide() end
		icon:SetPoint("CENTER", col, "CENTER", 0, 0)
		icon:SetSize(2 * r, 2 * r)
		mask:ClearAllPoints()
		mask:SetAllPoints(icon)
		if not box.masked then
			icon:AddMaskTexture(mask)
			box.masked = true
		end
		-- The look's fine ring, as thin as the frame beside it.
		box.look = box.look or UI.LookRing(box.ring, side, nil, true)
		box.look.size = side
		box.look:Dress()
		wipe(box.tint)
		Tint(box, plate.unit)
	else
		box.face:Hide()
		box.ring:Hide()   -- the look's ring follows it
		if box.masked then
			icon:RemoveMaskTexture(mask)
			box.masked = false
		end
		icon:SetAllPoints(col)
		local opts = { to = col, size = side, style = "none", hover = false }
		if box.slot then box.slot:Set(opts) else box.slot = Slot.New(col, opts) end
		box.slot.well:Show()
	end
	HideHeads(box, ringed and "square" or "round")
end

local Unwatch

-- Placed where Plate:Arrange left the bars: the frame's left end, or the right when mirrored.
function P.Arrange(plate, on, mirrored)
	local box = plate.portrait
	if not on then
		House(plate, 0, 0, false)
		if box and box.col:IsShown() then
			box.col:Hide()
			box.side, box.mode = nil, nil
			Unwatch(box)
		end
		if box then P.Cover(plate) end
		return
	end
	box = box or Build(plate)
	local ringed = P.Ringed()
	local side, inX, top, _, inset, behind, _, foot = L.Portrait(plate.layout, ringed, plate.pad)
	local x = mirrored and plate.width - inX - side or inX
	House(plate, behind, inset, mirrored, foot)
	if box.side ~= side or box.x ~= x or box.top ~= top or box.ringed ~= ringed or box.k ~= 1 then
		box.side, box.x, box.top, box.ringed = side, x, top, ringed
		local col = box.col
		-- Back to true size after P.Flow scaled it.
		if box.k and box.k ~= 1 then col:SetScale(1) end
		box.k, box.flowX, box.flowY = 1, x, top
		col:ClearAllPoints()
		col:SetPoint("TOPLEFT", plate.owner, "TOPLEFT", x, -top)
		col:SetSize(side, side)
		Dress(plate, box)
		box.mode = nil
	end
	local mode = P.Mode(plate.kind)
	if not box.col:IsShown() or box.mode ~= mode then
		box.col:Show()
		box.mode = mode
		P.Draw(plate)
	end
	Tint(box, plate.unit)   -- the ring color may be what changed
	P.Framed(plate)
	P.Cover(plate)
end

-- The frame was only resized (Plate:Flow). The portrait is scaled and moved, not redrawn. P.Arrange redraws it at
-- true size once the size settles.
function P.Flow(plate, on, mirrored)
	local box = plate.portrait
	if not (on and box and box.side) then return end
	local side, inX, top, _, inset, behind, _, foot = L.Portrait(plate.layout, box.ringed, plate.pad)
	House(plate, behind, inset, mirrored, foot)
	-- The offset is in the scaled frame's units.
	local k = side / box.side
	local x, y = (mirrored and plate.width - inX - side or inX) / k, top / k
	if box.k ~= k then
		box.k = k
		box.col:SetScale(k)
	end
	if box.flowX ~= x or box.flowY ~= y then
		box.flowX, box.flowY = x, y
		box.col:SetPoint("TOPLEFT", plate.owner, "TOPLEFT", x, -y)
	end
end

-- In the game's frame art (Plate:DressGame) the portrait is stacked as the game does it. The flat portrait and a
-- black back sit under the art on its frame, so the art's ring covers the edge. The game's portrait mask cuts it
-- (L.GAME_ART's portrait). Our picture and ring hide meanwhile, and the look's ring with them.
function P.Framed(plate)
	local box = plate.portrait
	if not (box and box.ringed) then return end
	local def, k, holder = plate.gameDef, plate.gameK, plate.gameHolder
	local framed = plate.gameFramed == true and def ~= nil and def.portrait ~= nil and holder ~= nil
	local width, file
	if framed then
		local _
		width, _, file = ns.Layout.AtlasSize(def.portrait[4])
		framed = width ~= nil
	end
	box.ring:SetShown(not framed)
	box.face:SetShown(not framed)
	box.rim:SetAlpha(framed and 0 or 1)   -- only our picture and ring live on the rim
	local pic = plate.gamePic
	if framed then
		if not pic then
			pic = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
			pic.back = holder:CreateTexture(nil, "BACKGROUND", nil, 0)
			pic.back:SetColorTexture(0, 0, 0, 1)
			pic.back:SetAllPoints(pic)
			pic.mask = holder:CreateMaskTexture()
			pic:AddMaskTexture(pic.mask)
			pic.back:AddMaskTexture(pic.mask)
			plate.gamePic = pic
		end
		local p, at = def.portrait, def.at
		pic:ClearAllPoints()
		plate:At(pic, "TOPLEFT", (p[1] - at[1]) * k, -(p[2] - at[2]) * k)
		pic:SetSize(p[3] * k, p[3] * k)
		-- Never mirrored with mirrored art. A mirrored mask cuts away everything it covers in game, and a circle is
		-- symmetric anyway.
		local mask = pic.mask
		-- L.SetAtlas sets a style's file, once it is loaded.
		if not L.OwnArt(p[4]) then mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE") end
		L.SetAtlas(mask, p[4], false, "CLAMPTOBLACKADDITIVE")
		local inset = p.inset or { 0, 0, 0, 0 }
		mask:ClearAllPoints()
		mask:SetPoint("TOPLEFT", pic, "TOPLEFT", inset[1] * k, -inset[2] * k)
		mask:SetPoint("BOTTOMRIGHT", pic, "BOTTOMRIGHT", -inset[3] * k, inset[4] * k)
		pic:Show()
		pic.back:Show()
	elseif pic then
		pic:Hide()
		pic.back:Hide()
	end
	-- Entering or leaving the game's art redraws the picture.
	if box.framedWas ~= framed then
		box.framedWas = framed
		P.Draw(plate)
	end
end

-- Returns a player's class if it can be read, else nil.
local function ClassOf(unit)
	local player = UnitIsPlayer(unit)
	if issecretvalue(player) or not player then return nil end
	local _, class = UnitClass(unit)
	if issecretvalue(class) or not class then return nil end
	return class
end

-- The class picture from the game's class atlas, cropped like an icon. Returns false where there's none.
local classAtlas = {}
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("frames: class portrait atlases", function() wipe(classAtlas) end, function()
		local n = 0
		for _ in pairs(classAtlas) do n = n + 1 end
		return n
	end)
end
local function ClassPicture(box, class)
	if box.class == class then return true end
	local info = classAtlas[class]
	if info == nil then
		info = C_Texture.GetAtlasInfo(GetClassAtlas(class)) or false
		classAtlas[class] = info
	end
	if not info then return false end
	local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local icon = box.icon
	icon:SetTexture(info.file or info.filename)
	icon:SetTexCoord(l + (r - l) * CROP, r - (r - l) * CROP, t + (b - t) * CROP, b - (b - t) * CROP)
	box.class, box.flat = class, false
	return true
end

-- The game's flat portrait, cropped like an icon. Redrawn on UNIT_PORTRAIT_UPDATE.
local function FlatPicture(box, unit)
	local icon = box.icon
	if not box.flat then icon:SetTexCoord(unpack(UI.ICON_TRIM)) end
	box.class, box.flat = nil, true
	SetPortraitTexture(icon, unit, true)
end

-- Poses a loaded head, still. A model is set only for a new unit, because each set restarts its animation.
function Camera(model)
	Shy.Head.Refocus(model)   -- frames it for its current size
	model:SetPortraitZoom(1)
	model:SetRotation(0)
	model:SetLight(true, Light())
	model:FreezeAnimation(0, 0, 0)
	model.shyAlpha = nil   -- a new model may load solid
	SeeThrough(model)
	-- It loaded while its frame was translucent. The frame may become solid through a fade that isn't ours.
	if (model.shyAlpha or 1) < 1 then P.Follow() end
end

-- Reframes heads drawn at a new size: a layout or size change, or a UI scale change. Waits a frame so every scale
-- is set.
local refocusing = false
local Refocused = Shy.Clocked("ShyFrames portrait refocus", function()
	refocusing = false
	for model in pairs(heads) do
		if model:IsVisible() and Shy.Head.Refocus(model) then
			model:SetPortraitZoom(1)
			model:SetRotation(0)
		end
	end
end)
function P.Refocus()
	if refocusing then return end
	refocusing = true
	C_Timer.After(0, Refocused)
end
Shy:On("SHY_HUD_SCALED", P.Refocus)
do
	local events = CreateFrame("Frame")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:SetScript("OnEvent", P.Refocus)
end

-- Returns true if any head model's alpha changed.
local function Fade(box)
	local set = box.headShown and box.heads[box.ringed and "round" or "square"]
	if not set then return false end
	local changed = false
	for i = 1, set.count do
		if SeeThrough(set[i]) then changed = true end
	end
	return changed
end

-- Whether the head shows and isn't solid.
local function Faint(box)
	local set = box.headShown and box.heads[box.ringed and "round" or "square"]
	return set ~= nil and set ~= false and set[1] ~= nil and (set[1].shyAlpha or 1) < 1
end

-- Runs every frame while the HUD fades (idle fade, or your frame's out-of-combat fade) and until the heads stop
-- changing. While a head stays translucent it checks every CHECKS seconds, because UIParent and other parents can
-- change their alpha without an event.
local CHECKS = 0.1
local waits = 0   -- seconds until the next check
local follow = CreateFrame("Frame")
local function Fading()
	local hud, fader = Shy.Immersion, ns.Fader
	return (hud ~= nil and hud.Faded ~= nil and hud.Faded() == true) or (fader ~= nil and fader.Busy())
end
local followed = Shy.Clocked("ShyFrames portrait fade", function(_, elapsed)
	waits = waits - (elapsed or CHECKS)
	if waits > 0 then return end
	waits = 0
	local changed, faint = false, false
	for _, frame in ipairs(ns.Frames and ns.Frames.list or {}) do
		local plate = rawget(frame, "plate")   -- a plate not built yet has no head
		local box = plate and plate.portrait
		if box and box.col:IsShown() then
			if Fade(box) then changed = true end
			if Faint(box) then faint = true end
		end
	end
	if changed or Fading() then return end
	if faint then waits = CHECKS else follow:SetScript("OnUpdate", nil) end
end)
function P.Follow()
	waits = 0
	follow:SetScript("OnUpdate", followed)
end
function P.Following()
	return follow:GetScript("OnUpdate") ~= nil
end
P.FollowStep = followed
Shy:On("SHY_IMMERSION_FADE", P.Follow)

-- Returns whether the head is drawn. SetUnit returns false, or a secret, when it can't be. Models keep their unit
-- while hidden, so a frame shown again for the same unit isn't set again, which would reload it. `again` forces it.
local function Head(plate, box, unit, again)
	-- During OnLogin (while the loading screen is still up), defer building the 9 PlayerModel strip frames to the
	-- post-login turns; FlatPicture shows the portrait immediately until those turns finish.
	local key = box.ringed and "round" or "square"
	local at = box.ringed and box.r or box.side
	local existing = box.heads[key]
	if (not existing or existing.at ~= at) and (box.warming or (ns.Frames and ns.Frames.first and ns.Frames.Holding and ns.Frames.Holding())) then
		if not box.warming then P.Warm(plate, plate.unit or plate.kind) end
		return false
	end
	local set = Heads(plate, box)
	for i = 1, set.count do
		local holder = set.frames[i]
		if holder and not holder:IsShown() then holder:Show() end
		if not set[i]:IsShown() then set[i]:Show() end
	end
	box.pending = not set[1]:IsVisible()
	if box.pending then return false end
	local guid = UnitGUID(unit)
	if issecretvalue(guid) then guid = nil end
	if not again and guid and set.guid == guid and set.guidAt == set.at then return true end
	set.guid = nil
	local shown = false
	local withheld = C_Secrets.ShouldUnitIdentityBeSecret(unit)
	if not issecretvalue(withheld) and not withheld then
		shown = true
		for i = 1, set.count do
			local ok, set_ = pcall(set[i].SetUnit, set[i], unit)
			if not (ok and (issecretvalue(set_) or set_ ~= false)) then shown = false end
		end
	end
	if shown then
		set.guid, set.guidAt = guid, set.at
	else
		for i = 1, set.count do set[i]:ClearModel() end
	end
	return shown
end

-- One event frame per portrait, registered for its unit the first time the frame draws it.
local EVENTS = { "UNIT_MODEL_CHANGED", "UNIT_PORTRAIT_UPDATE" }
local heard = Shy.Clocked("ShyFrames portrait", function(events, event)
	local plate = events.plate
	local box = plate.portrait
	if event == "UNIT_MODEL_CHANGED" then
		P.Draw(plate, true)
	elseif box.flat and not box.headShown then
		P.Draw(plate)
	end
end)

local function Watch(plate, box, unit)
	if box.watching == unit then return end
	local events = box.events
	if not events then
		events = CreateFrame("Frame", nil, plate.owner)
		events.plate = plate
		events:SetScript("OnEvent", heard)
		box.events = events
	end
	events:UnregisterAllEvents()
	for _, event in ipairs(EVENTS) do events:RegisterUnitEvent(event, unit) end
	box.watching = unit
end

function Unwatch(box)
	if box.events and box.watching then
		box.events:UnregisterAllEvents()
		box.watching = nil
	end
end

-- Draws on a new unit, on a model change (`again` reloads the head), and on a setting change.
function P.Draw(plate, again)
	local box = plate.portrait
	if not box or not box.col:IsShown() then return end
	P.Cover(plate)
	local unit = plate.unit
	if not unit then return end
	local exists = UnitExists(unit)
	if not issecretvalue(exists) and not exists then
		-- A test member has no unit. Show their class picture, never an empty well.
		local s = plate.sample
		if not (s and s.class and ClassPicture(box, s.class)) then return end
		HideHeads(box, box.ringed and "round" or "square")
		if box.headShown then
			box.headShown = false
			box.icon:SetShown(true)
		end
		return
	end
	Watch(plate, box, unit)
	Tint(box, unit)
	-- In the game's art only the flat portrait shows. No game mask can cut a head.
	local pic = plate.gameFramed and plate.gamePic
	if pic and pic:IsShown() then SetPortraitTexture(pic, unit, true) end
	local mode = plate.gameFramed and "face" or box.mode
	local head = mode == "head" and Head(plate, box, unit, again)
	if mode ~= "head" then HideHeads(box, box.ringed and "round" or "square") end
	if not head then
		local class = mode ~= "face" and ClassOf(unit)
		if not (class and ClassPicture(box, class)) then FlatPicture(box, unit) end
	end
	if head ~= (box.headShown == true) then
		box.headShown = head
		box.icon:SetShown(not head)
	end
	if head then Fade(box) end
end

-- The level in a small dial on the round picture's lower edge (T.db.portrait.level). Your frame and target only.
-- Returns whether the level shows there. The class line then leaves it out.
local BADGE = { ring = 24, face = 29, x = 0.6, y = 0.62, font = UI.TYPE.note,   -- x, y: offset as a fraction of r
	-- With the game's level circle: larger, and further out on the portrait's edge.
	game = { ring = 34, font = UI.TYPE.note, x = 0.72, y = 0.74 } }

local function Badge(plate, box)
	local badge = box.badge
	if badge then return badge end
	badge = CreateFrame("Frame", nil, plate.owner)
	badge:SetFrameLevel(plate.owner:GetFrameLevel() + LEVELS.badge)
	badge:SetSize(BADGE.ring, BADGE.ring)
	badge.dial = badge:CreateTexture(nil, "ARTWORK")
	UI.Mipped(badge.dial, Shy.MEDIA .. "Dial")
	badge.dial:SetSize(BADGE.face, BADGE.face)
	badge.dial:SetPoint("CENTER", badge, "CENTER", 0, 0)
	UI.Concentric(badge.dial)   -- centered on the circle, not snapped a pixel off
	badge.look = UI.LookRing(badge.dial, BADGE.ring)
	badge.word = UI.Words(badge, UI.NameFont(BADGE.font, "OUTLINE"), UI.colors.text, { world = true, justify = "CENTER" })
	badge.word:SetWordWrap(false)
	Theme.Centre(badge.word, badge)
	badge.sized = false   -- made at our size. P.Level resizes it only for the game's circle.
	box.badge = badge
	return badge
end

-- The level as words, where a unit frame style's art writes it (`levelText`). Returns whether it shows there.
local function Words(plate)
	local art = plate.gameFramed and plate.gameDef
	local at = art and art.levelText
	local on = at and T.db.portrait.level and plate.unit ~= nil
	-- Two strings, because Theme.Centre can't be undone on one: levelInk is centered by its digits, for "CENTER", and
	-- levelWord is anchored by its box.
	local use = on and (at.point == "CENTER" and "levelInk" or "levelWord")
	local ink, boxed = plate.levelInk, plate.levelWord
	if ink and use ~= "levelInk" and ink:IsShown() then ink:Hide() end
	if boxed and use ~= "levelWord" and boxed:IsShown() then boxed:Hide() end
	if not on then return false end
	local k = plate.gameK or 1
	local word = plate[use]
	if not word then
		word = UI.Words(plate.overlay, ns.Plate.BandFont(at.size), UI.colors.text, { world = true })
		word:SetWordWrap(false)
		plate[use] = word
	end
	local key = at.point .. ":" .. at.x .. ":" .. at.y .. ":" .. k .. ":" .. tostring(plate.useOrigin)
	if word.at ~= key then
		word.at = key
		word:SetFontObject(ns.Plate.BandFont(math.max(6, math.floor(at.size * k + 0.5))))
		local x, y = (at.x - art.at[1]) * k, -(at.y - art.at[2]) * k
		if use == "levelInk" then
			local origin = plate.useOrigin
			Theme.Centre(word, origin and plate.gameOrigin or plate.owner, origin and x + plate.originX or x,
				origin and y - plate.originY or y, "TOPLEFT")
		else
			word:ClearAllPoints()
			plate:At(word, at.point, x, y)
		end
	end
	local level, red, green, blue = ns.Units.Level(plate.unit)
	word:SetText(level)
	-- Your own level is gold, as the game writes it. Another's is in its difficulty's color.
	if plate.unit == "player" then red, green, blue = 1, 0.82, 0 end
	word:SetTextColor(red, green, blue)
	if not word:IsShown() then word:Show() end
	return true
end

-- Draws the badge as the client has it, from a unit frame style's `circle` (L.GAME_ART): at its size and place, with its
-- number, or its skull for a hidden level. circle nil: leaves that to P.Level again.
local function Circled(plate, badge, art, circle)
	local number, skull = badge.number, badge.skull
	badge.word:SetShown(circle == nil)
	if not circle then
		if number then number:Hide() end
		if skull then skull:Hide() end
		return
	end
	if not number then
		-- Placed by its box, as the client's is. badge.word is placed by its ink.
		number = UI.Words(badge, ns.Plate.BandFont(circle.size), nil, { world = true, justify = "CENTER" })
		number:SetWordWrap(false)
		skull = badge:CreateTexture(nil, "OVERLAY")
		skull:SetPoint("CENTER")
		badge.number, badge.skull = number, skull
	end
	local _, k = plate:GameScale()
	if badge.sized ~= k then
		badge.sized, badge.at = k, nil
		local ring = L.AtlasSize(L.GAME_LEVEL.atlas) or BADGE.game.ring
		badge:SetSize(ring * k, ring * k)
		ns.Plate.Letter(number, ns.Plate.BandFont(math.max(6, math.floor(circle.size * k + 0.5))))
		number:ClearAllPoints()
		number:SetPoint("CENTER", badge, "CENTER", 0, -circle.drop * k)
		local width, height = L.AtlasSize(circle.skull)
		if width then
			L.SetAtlas(skull, circle.skull)
			skull:SetSize(width * k, height * k)
		end
	end
	badge:ClearAllPoints()
	plate:At(badge, "CENTER", (circle.x - art.at[1]) * k, -(circle.y - art.at[2]) * k)
	local level, red, green, blue = ns.Units.Level(plate.unit)
	local hidden = type(level) ~= "number"
	number:SetShown(not hidden)
	skull:SetShown(hidden)
	if hidden then return end
	number:SetText(level)
	local ink = plate.unit == "player" and circle.own or nil
	if not ink then
		local foe = UnitCanAttack("player", plate.unit)
		if not issecretvalue(foe) and not foe then ink = circle.calm end
	end
	if ink then red, green, blue = ink[1], ink[2], ink[3] end
	number:SetTextColor(red, green, blue)
end

function P.Level(plate)
	local box = plate.portrait
	local worded = Words(plate)
	local on = not worded and box ~= nil and box.ringed and box.col:IsShown() and plate.layout.texts.class ~= nil
		and T.db.portrait.level and plate.unit ~= nil
	on = on and true or false
	-- The cover's time text moves to clear the badge (Fit).
	if box and box.leveled ~= on then
		box.leveled = on
		P.Cover(plate)
	end
	if not on then
		if box and box.badge and box.badge:IsShown() then box.badge:Hide() end
		return false
	end
	local badge = Badge(plate, box)
	local level, red, green, blue = ns.Units.Level(plate.unit)
	local word = badge.word
	word:SetText(level)
	word:SetTextColor(red, green, blue)
	-- In the game's art the badge uses the game's level circle, desaturated and tinted to the metal color.
	local border, game = plate:Worn("border")
	local art = border == "game" and L.GAME_ART[game]
	local gameFace = art and art.level and true or false
	if gameFace then
		if not badge.game then
			badge.game = badge:CreateTexture(nil, "ARTWORK")
			badge.game:SetAllPoints()
		end
		L.SetAtlas(badge.game, L.GAME_LEVEL.atlas)
		if UI.ForeverTint then UI.ForeverTint(badge.game) end
	end
	if badge.game then badge.game:SetShown(gameFace) end
	if badge.dial:IsShown() == gameFace then badge.dial:SetShown(not gameFace) end
	local circle = gameFace and art.circle or nil
	Circled(plate, badge, art, circle)
	if circle then
		if not badge:IsShown() then badge:Show() end
		return true
	end
	if badge.sized ~= gameFace then
		badge.sized = gameFace
		local size = gameFace and BADGE.game or BADGE
		badge:SetSize(size.ring, size.ring)
		word:SetFontObject(UI.NameFont(size.font, "OUTLINE"))
		Theme.Centre(word, badge)
	end
	local mirrored = L.Mirrored(plate.kind)
	local r = box.side / 2
	local at = gameFace and BADGE.game or BADGE
	local x, y = r - at.x * r, r + at.y * r
	local key = x .. ":" .. y .. ":" .. tostring(mirrored)
	if badge.at ~= key then
		badge.at = key
		badge:ClearAllPoints()
		badge:SetPoint("CENTER", plate.owner, mirrored and "TOPRIGHT" or "TOPLEFT", mirrored and -x or x, -y)
	end
	local c = badge.look:Worn() and GLASS or Theme.skin.metal
	badge.dial:SetVertexColor(c[1], c[2], c[3])
	if not badge:IsShown() then badge:Show() end
	return true
end

-- A point on the portrait's edge, `degrees` counter-clockwise from the side facing the bars (90 is the top). On the
-- ring's middle when round, else on the square's edge. `round` means ring only. Mirrored with the frame.
-- Returns its center from the frame's top left (y down), or nil without such a portrait.
function P.Spot(plate, degrees, round)
	local box = plate.portrait
	if not (box and box.side and box.col:IsShown()) then return nil end
	if round and not (box.ringed and box.r) then return nil end
	local rad = math.rad(degrees)
	local dx, dy = math.cos(rad), math.sin(rad)
	local half = box.side / 2
	local along = box.ringed and box.r and (box.r + box.R) / 2 or half / math.max(math.abs(dx), math.abs(dy))
	if L.Mirrored(plate.kind) then dx = -dx end
	return box.x + half + dx * along, box.top + half - dy * along
end

-- Tints the ring again, for example when a pet's mood changes.
function P.Retint(plate)
	local box = plate.portrait
	if box and box.ringed and box.col:IsShown() then Tint(box, plate.unit) end
end

-- Retints visible rings now. Hidden ones pick up the theme when drawn (P.Draw).
Shy:On("SHY_THEME", function()
	local list = ns.Frames and ns.Frames.list
	if not list then return end
	for _, frame in ipairs(list) do
		local plate = rawget(frame, "plate")   -- a plate not built yet takes the theme when it is
		local box = plate and plate.portrait
		if box and box.ringed then
			wipe(box.tint)
			local seen = box.col:IsVisible()
			if issecretvalue(seen) or seen then Tint(box, plate.unit) end
		end
	end
end)

-- Crowd control cover: the game's aura container with one slot, shaped like the portrait. The game shows and hides
-- its button, so we never read the aura. A container can only be made, placed, sized and toggled while auras aren't
-- secret. Otherwise it waits for the end of combat.

local function Free()
	return not InCombatLockdown() and not C_Secrets.ShouldAurasBeSecret()
end

-- Anchored to the frame, never to the portrait's frame, which Arrange may move in combat.
local function Fit(box, owner)
	local parts, side = box.parts, box.side
	local button, icon, ringed = parts.button, parts.icon, box.ringed
	button:ClearAllPoints()
	button:SetPoint("TOPLEFT", owner, "TOPLEFT", box.x, -box.top)
	button:SetSize(side, side)
	icon:ClearAllPoints()
	if ringed then
		icon:SetPoint("CENTER", button, "CENTER", 0, 0)
		icon:SetSize(2 * box.r, 2 * box.r)
		parts.mask:ClearAllPoints()
		parts.mask:SetAllPoints(icon)
		if not parts.masked then
			for _, t in ipairs({ icon, parts.fade }) do t:AddMaskTexture(parts.mask) end
			parts.masked = true
		end
		parts.cooldown:SetSwipeTexture(CIRCLE, SHADE[1], SHADE[2], SHADE[3], SHADE[4])
		Dial(parts.ring, "Ring", side, button)
		parts.ring:Show()
	else
		icon:SetAllPoints(button)
		if parts.masked then
			for _, t in ipairs({ icon, parts.fade }) do t:RemoveMaskTexture(parts.mask) end
			parts.masked = false
		end
		parts.cooldown:SetSwipeTexture(SOLID, SHADE[1], SHADE[2], SHADE[3], SHADE[4])
		parts.ring:Hide()
	end
	parts.fade:SetHeight((ringed and 2 * box.r or side) * FADE)
	local across = ringed and 2 * box.r or side
	local size = Slot.NumberSize(across, Slot.WIDEST.time, math.max(9, math.floor(side * TIME + 0.5)))
	parts.time:SetFontObject(UI.NumberFont(size, "OUTLINE"))
	-- With the level badge on the ring's foot, the time sits in the middle and needs no shade. Round without the badge,
	-- the time sits where the circle is as wide as the widest time.
	local leveled = ringed and box.leveled == true
	parts.time:ClearAllPoints()
	if leveled then
		parts.time:SetPoint("CENTER", icon, "CENTER", 0, 0)
	elseif ringed then
		local px = 1 / (Shy.Per(owner) or 1)
		local rise = Slot.RoundRise(box.r, Slot.NumberWidth(Slot.WIDEST.time, size) + 2 * px)
		Slot.SeatNumber(parts.time, icon, "BOTTOM", 0, size, nil, rise + px)
	else
		parts.time:SetPoint("BOTTOM", icon, "BOTTOM", 0, 1)
	end
	parts.fade:SetShown(not leveled)
	box.fitSide, box.fitX, box.fitTop, box.fitRinged, box.fitLeveled = side, box.x, box.top, ringed, leveled
end

-- The button is the game's, shown and hidden by a secret value. It takes no scripts of ours.
local function MakeButton(button, plate)
	Shy.Scriptless(button)
	local box = plate.portrait
	local parts = { button = button }
	box.parts = parts
	button:SetFrameLevel(plate.owner:GetFrameLevel() + LEVELS.button)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexCoord(unpack(UI.ICON_TRIM))
	parts.icon = icon
	parts.mask = button:CreateMaskTexture()
	parts.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	Shy.Scriptless(cooldown)
	cooldown:SetAllPoints(icon)
	cooldown:SetDrawBling(false)
	cooldown:SetDrawEdge(false)
	cooldown:SetHideCountdownNumbers(true)   -- we draw the time as text
	cooldown:SetReverse(true)                -- the shade grows as time runs out
	parts.cooldown = cooldown
	local over = CreateFrame("Frame", nil, button)
	Shy.Scriptless(over)
	over:SetAllPoints()
	over:SetFrameLevel(cooldown:GetFrameLevel() + 1)
	local fade = over:CreateTexture(nil, "BACKGROUND")
	fade:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT")
	fade:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT")
	fade:SetColorTexture(1, 1, 1)
	Shy.Gradient(fade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	parts.fade = fade
	local ring = over:CreateTexture(nil, "ARTWORK")
	ring:SetSnapToPixelGrid(false)
	ring:SetTexelSnappingBias(0)
	ring:SetVertexColor(unpack(UI.colors.alert))
	ring:Hide()
	parts.ring = ring
	local time = UI.Words(over, UI.NumberFont(UI.TYPE.note, "OUTLINE"), UI.colors.text, { world = true, justify = "CENTER" })
	time:SetWordWrap(false)
	parts.time = time   -- placed by Fit
	button:SetIcon(icon)
	button:SetDurationCooldown(cooldown)
	button:SetDurationText(time, { textFormatter = UI.AuraTime() })   -- "8s", not the game's wider "8 s"
	pcall(button.EnableMouse, button, false)   -- a click lands on the frame
	Fit(box, plate.owner)
end

local function MakeCover(plate)
	local owner = plate.owner
	local c = CreateFrame("AuraContainer", nil, owner, "CustomAuraContainerTemplate")
	Shy.Scriptless(c)
	c:SetEnabled(false)
	c:Hide()
	c:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
	c:SetSize(1, 1)
	c:SetFrameLevel(owner:GetFrameLevel() + LEVELS.cover)
	c:AddAuraSlot("control", COVER_FILTER, { initializeFrame = function(button) MakeButton(button, plate) end,
		candidateFilters = UI.ControlFilters() })
	plate.portrait.cover = c
	return c
end

local waiting, order = {}, {}   -- plates whose cover waits for combat to end

local function Fitted(box)
	return box.fitSide == box.side and box.fitX == box.x and box.fitTop == box.top and box.fitRinged == box.ringed
		and box.fitLeveled == (box.ringed and box.leveled == true)
end

-- Changes the cover only when its state, fit or unit changed.
function P.Cover(plate)
	local box = plate.portrait
	if not box then return end
	local unit = plate.unit
	local on = (box.col:IsShown() and T.db.control and unit ~= nil) and true or false
	local c = box.cover
	if not c and not on then return end
	if on == box.covering and (not on or (Fitted(box) and box.coverUnit == unit)) then return end
	-- Defer creating the first-screen CC cover container until the post-login turns so OnLogin stays fast.
	if not c and on and Free() and (box.coverQueued or (ns.Frames and ns.Frames.first and ns.Frames.Holding and ns.Frames.Holding())) then
		if not box.coverQueued then
			box.coverQueued = true
			ns.Frames.Later("cover " .. (plate.unit or plate.kind), function()
				box.coverQueued = nil
				P.Cover(plate)
			end)
		end
		return
	end
	if not Free() then
		waiting[plate] = true
		return
	end
	if on then
		c = c or MakeCover(plate)
		if box.coverUnit ~= unit then
			c:SetUnit(unit)
			box.coverUnit = unit
		end
		if box.parts and not Fitted(box) then Fit(box, plate.owner) end
		if not box.covering then
			c:SetEnabled(true)
			c:Show()
			box.covering = true
		end
	elseif box.covering then
		c:SetEnabled(false)
		c:Hide()
		box.covering = false
	end
end

-- Pre-builds a plate's CC cover, level badge, and 3D head strips across post-login turns so OnLogin and the first
-- OnShow in combat or Edit Mode do not create a CustomAuraContainer or 9+ PlayerModel frames in one frame.
local WARM_STRIPS = 3
function P.Warm(plate, key)
	local box = plate.portrait
	if not (box and box.col:IsShown()) or box.warming then return end
	local frames = ns.Frames
	if not (frames and frames.Later) then return end
	box.warming = true
	local tag = key or plate.unit or plate.kind
	if T.db.control and not box.cover then
		box.coverQueued = true
		frames.Later("cover " .. tag, function()
			box.coverQueued = nil
			P.Cover(plate)
		end)
	end
	if box.ringed and plate.layout.texts.class ~= nil and T.db.portrait.level and not box.badge then
		frames.Later("badge " .. tag, function()
			if box.ringed and box.col:IsShown() and T.db.portrait.level and not box.badge then
				Badge(plate, box)
			end
		end)
	end
	if P.Mode(plate.kind) == "head" and not plate.gameFramed then
		local label = "portrait " .. tag
		local function Step()
			if not (box.col:IsShown() and box.mode == "head" and not plate.gameFramed) then
				box.warming = nil
				return
			end
			if not Heads(plate, box, WARM_STRIPS) then
				frames.Later(label, Step)
			else
				box.warming = nil
				local shown = plate.owner:IsVisible()
				if (issecretvalue(shown) or shown) and plate.unit and UnitExists(plate.unit) then
					P.Draw(plate)
				end
			end
		end
		frames.Later(label, Step)
	else
		box.warming = nil
	end
end

local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
waiter:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
local release = Shy.Clocked("ShyFrames portrait cover", function()
	if not Free() then return end
	wipe(order)
	for plate in pairs(waiting) do order[#order + 1] = plate end
	wipe(waiting)
	for _, plate in ipairs(order) do P.Cover(plate) end
end)
waiter:SetScript("OnEvent", function() C_Timer.After(0, release) end)
