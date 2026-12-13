-- The portrait: a picture at one end of a frame, in one of two styles (T.db.portrait.style):
--   ours      set into the frame: a square as tall as the bars' room, on the look's own well, with no border of its
--             own (the frame's housing is its border)
--   blizzard  like the game's: a circle as tall as the frame at its very end, in the family's dial (a dark face, a
--             thin steel ring) under the look's own fine ring (UI.LookRing: every look's frame bent round). Or the dial's ring
--             alone in your color or a player's class (T.db.portrait.ring), or a hunter pet's mood
-- In either a picture is a class icon (the game's class picture, cropped as icons are), a 2D face (the game's own flat
-- portrait) or a 3D head. A model takes no mask, so a round 3D head is the same head drawn in strips, each clipped
-- by a frame of its own to a band of the circle no wider than the ring's outer edge allows (Strips): the strips meet
-- under the ring's inner line, and nothing of the head reaches past the ring. Where a head can't be drawn a player's
-- class picture stands in, anyone else's flat portrait.
-- Which frames take one, and at which end, is Layout.lua's (L.PORTRAITS, L.UNITS). Only our own regions move, so a
-- portrait comes and goes in a fight.

local ADDON, ns = ...
local T, L = ns.T, ns.Layout
local UI, Theme, Slot = Shy.UI, Shy.Theme, Shy.Slot

local P = {}
ns.Portrait = P

-- Frame levels over the host frame: the well or the dial's face, the head on it, the picture and the ring over the
-- head, crowd control's cover over them (its button a level up, its shade and time two more), under the marks (6) and
-- the words (7). The level's circle stands over the cover, so crowd control never hides it.
local LEVELS = { col = 2, head = 3, rim = 4, cover = 4, button = 5, badge = 8 }
local CROP = UI.ICON_TRIM[1]                                     -- the family's crop of an icon's picture
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- the game's round mask, and a round swipe
local SOLID = "Interface\\Buttons\\WHITE8X8"
local SHADE = Theme.SWIPE                                        -- a cooldown's dark (the game's own)
local GLASS = { 0.16, 0.16, 0.19 }   -- the dial's ring under a look's own ring (two rings would show)
local ACCENT, CLASS = {}, {}         -- your color and a player's class, asked again each time the ring is tinted
local COVER_FILTER = "HARMFUL|CROWD_CONTROL"
local FADE, TIME = 0.52, 0.36   -- the cover's foot shade and its time's text, as shares of its side
local CLEAR = 0.25              -- how far inside the ring's outer edge a strip of a round head stops (units)
local Light = Shy.Head.Light

-- "none", "class", "face" or "head" for a kind of frame.
function P.Mode(kind)
	local key = L.PORTRAITS[kind]
	local db = T.db.portrait
	return key and db and db[key] or "none"
end

-- Whether portraits are like the game's: round, in a ring.
function P.Ringed()
	local db = T.db.portrait
	return db ~= nil and db.style == "blizzard"
end

-- Whether a frame has a portrait, and what it takes from the bars (L.Bars): the width they give up, whether it
-- stands at the right end, how far the housing stands in from the frame's top and foot, and the radius of a ring the
-- bars start under.
function P.Room(plate)
	if P.Mode(plate.kind) == "none" then return false, 0, false, 0, 0 end
	local side, _, _, give, inset, _, ring = L.Portrait(L.Of(plate.kind), P.Ringed(), plate.pad)
	if side == 0 then return false, 0, false, 0, 0 end
	return true, give, L.Mirrored(plate.kind), inset, ring
end

-- The plate's housing: over the whole frame, or (like the game's) standing back behind the circle and on its
-- middle. What stands on the housing's top edge (combo points, a buff row) stands as far down (plate.drop).
-- (foot: how far up from the frame's foot, when not the same as from its top.)
local function House(plate, inX, inset, mirrored, foot)
	local house = plate.house
	foot = foot or inset
	if not house or (plate.houseX == inX and plate.drop == inset and plate.houseFoot == foot and plate.houseMirrored == mirrored) then return end
	local dropped = plate.drop ~= inset
	plate.houseX, plate.drop, plate.houseFoot, plate.houseMirrored = inX, inset, foot, mirrored
	-- (It hangs by the same two corners always: each is told only when it is another place.)
	local left, right = mirrored and 0 or inX, mirrored and -inX or 0
	if house.shyLeft ~= left or house.shyTop ~= inset then
		house.shyLeft, house.shyTop = left, inset
		house:SetPoint("TOPLEFT", plate.owner, "TOPLEFT", left, -inset)
	end
	if house.shyRight ~= right or house.shyFoot ~= foot then
		house.shyRight, house.shyFoot = right, foot
		house:SetPoint("BOTTOMRIGHT", plate.owner, "BOTTOMRIGHT", right, foot)
	end
	-- (What stands on its top edge goes by how far down that is.)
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
	box.ring = rim:CreateTexture(nil, "ARTWORK", nil, 3)   -- over the picture; a look's own ring over it (4 to 7)
	for _, t in ipairs({ box.face, box.ring }) do
		t:SetSnapToPixelGrid(false)   -- (on the circle's own middle)
		t:SetTexelSnappingBias(0)
	end
	plate.portrait = box
	return box
end

-- The ring's own color, where it wears one instead of the look's ring: a hunter pet's mood (Mood.lua), your color, or
-- a player's class where it can be read (T.db.portrait.ring). nil: the look's ring.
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

-- The ring: the look's own over the dial's put to glass, or the dial's own in a color of its own.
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

-- A dial piece (Media\Portrait<piece>) on the circle's middle, its art past the circle by the pad all round.
local function Dial(t, piece, across, col)
	UI.Mipped(t, L.RING.media .. "Portrait" .. piece)
	local span = across * (1 + 2 * L.RING.pad)
	t:ClearAllPoints()
	t:SetPoint("CENTER", col, "CENTER", 0, 0)
	t:SetSize(span, span)
end

-- The bands of a circle in which a round head is drawn (Shy.Head.Strips).
local Strips = Shy.Head.Strips
P.Strips = Strips

local Camera
local heads = setmetatable({}, { __mode = "k" })   -- every head's model, to be framed again (P.Refocus)

-- A model takes no alpha from its frames. So a head is given its frame's own, or it stays solid while the HUD fades.
local function SeeThrough(model)
	local a = Shy.Alpha(model)
	if a ~= nil and a ~= model.shyAlpha then
		model.shyAlpha = a
		model:SetModelAlpha(a)
		return true
	end
	return false
end

-- The heads the style draws: one filling the square, or one a band of the circle. Made once each, and kept.
local function Heads(plate, box)
	local key = box.ringed and "round" or "square"
	local set = box.heads[key]
	if not set then
		set = { frames = {} }
		box.heads[key] = set
	end
	local at = box.ringed and box.r or box.side
	if set.at == at then return set end
	set.at = at
	local level = plate.owner:GetFrameLevel() + LEVELS.head
	local bands = box.ringed and Strips(box.r, box.R - CLEAR) or { false }
	for i, band in ipairs(bands) do
		local model = set[i]
		if not model then
			local holder = box.col
			if band then
				holder = CreateFrame("Frame", nil, box.col)
				holder:SetClipsChildren(true)
				holder:SetFrameLevel(level)
				set.frames[i] = holder
			end
			model = CreateFrame("PlayerModel", nil, holder)
			model:SetFrameLevel(level)
			model:SetKeepModelOnHide(true)
			model:SetScript("OnShow", function()
				if box.pending then P.Draw(plate) end
				P.Refocus()
			end)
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
			holder:Show()
			model:SetPoint("TOPLEFT", box.col, "CENTER", -box.r, box.r)
			model:SetPoint("BOTTOMRIGHT", box.col, "CENTER", box.r, -box.r)
		else
			model:SetAllPoints(box.col)
		end
	end
	for i = #bands + 1, #set do
		set[i]:Hide()
		if set.frames[i] then set.frames[i]:Hide() end
	end
	set.count = #bands
	return set
end

-- Every head of a style put away.
local function HideHeads(box, key)
	local set = box.heads[key]
	if not set then return end
	for i, model in ipairs(set) do
		if model:IsShown() then model:Hide() end
		if set.frames[i] then set.frames[i]:Hide() end
	end
end

-- The portrait dressed for the style and size: the square's well, or the dial round the circle.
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
		-- (The look's fine ring: as thin as the frame beside it.)
		box.look = box.look or UI.LookRing(box.ring, side, nil, true)
		box.look.size = side
		box.look:Dress()
		wipe(box.tint)
		Tint(box, plate.unit)
	else
		box.face:Hide()
		box.ring:Hide()   -- (a look's own ring follows its dial)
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

-- Seated where Plate:Arrange left the bars: at the frame's left end, or its right when mirrored.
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
		-- (At its true size again, where P.Flow had it scaled.)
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
	Tint(box, plate.unit)   -- (the ring's color may be what changed)
	P.Framed(plate)
	P.Cover(plate)
end

-- The frame only sized again (Plate:Flow): the portrait as it was last dressed, scaled to the side it has now and
-- seated where that puts it. Nothing is drawn again: P.Arrange dresses it at its true size once the size is kept.
function P.Flow(plate, on, mirrored)
	local box = plate.portrait
	if not (on and box and box.side) then return end
	local side, inX, top, _, inset, behind, _, foot = L.Portrait(plate.layout, box.ringed, plate.pad)
	House(plate, behind, inset, mirrored, foot)
	-- (Its place is in its own scale.)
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

-- In the game's frame art (Plate:DressGame) the portrait is the game's, drawn as the game stacks its own: its flat
-- picture and the black behind it on the art's own frame, under the art, so the art's ring covers the picture's
-- edge; where the game's stands, its size, cut by the game's own portrait mask (L.GAME_ART's portrait). Our picture
-- and ring stand down meanwhile, the look's ring with ours (UI.LookRing follows its dial). P.Draw draws the picture.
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
	box.rim:SetAlpha(framed and 0 or 1)   -- (our picture and ring: only they hang there)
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
		-- (Made as the game's: past its edge everything is cut. Never turned with turned art: a mirrored mask cuts away
		-- all it covers in game, and the circle is the same both ways.)
		local mask = pic.mask
		mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAtlas(p[4])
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
	-- (In or out of the game's art: the picture drawn again, the game's flat one or the style picked.)
	if box.framedWas ~= framed then
		box.framedWas = framed
		P.Draw(plate)
	end
end

-- A readable class of a player, or nil.
local function ClassOf(unit)
	local player = UnitIsPlayer(unit)
	if issecretvalue(player) or not player then return nil end
	local _, class = UnitClass(unit)
	if issecretvalue(class) or not class then return nil end
	return class
end

-- The class picture, cut from the game's class atlas as an icon is cropped. False where the game has none.
local function ClassPicture(box, class)
	if box.class == class then return true end
	local info = C_Texture.GetAtlasInfo(GetClassAtlas(class))
	if not info then return false end
	local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local icon = box.icon
	icon:SetTexture(info.file or info.filename)
	icon:SetTexCoord(l + (r - l) * CROP, r - (r - l) * CROP, t + (b - t) * CROP, b - (b - t) * CROP)
	box.class, box.flat = class, false
	return true
end

-- The game's own flat portrait, square, cropped as an icon is: a ring cuts it round. Drawn again whenever asked:
-- the game says when it changed (UNIT_PORTRAIT_UPDATE).
local function FlatPicture(box, unit)
	local icon = box.icon
	if not box.flat then icon:SetTexCoord(unpack(UI.ICON_TRIM)) end
	box.class, box.flat = nil, true
	SetPortraitTexture(icon, unit, true)
end

-- The head: a model of the unit, still, filling the square, or each band of the circle. Asked for only when the unit
-- is someone new (an animation restarts at every ask), and again when it shows after being out of sight.
function Camera(model)
	Shy.Head.Refocus(model)   -- (framed for the size it's drawn at now)
	model:SetPortraitZoom(1)
	model:SetRotation(0)
	model:SetLight(true, Light())
	model:FreezeAnimation(0, 0, 0)
	model.shyAlpha = nil   -- (a new model may come in solid)
	SeeThrough(model)
end

-- Heads drawn at a new size are framed again: your frames scaled by a layout or a size picked, or the screen's scale
-- changed. A frame later, once every scale is set.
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

-- A head's models given its frame's alpha (SeeThrough) where it changed.
local function Fade(box)
	local set = box.headShown and box.heads[box.ringed and "round" or "square"]
	if not set then return false end
	local changed = false
	for i = 1, set.count do
		if SeeThrough(set[i]) then changed = true end
	end
	return changed
end

-- Every frame while something fades the HUD (the idle fade, or your frame's own out of a fight), and until the
-- heads stop changing.
local follow = CreateFrame("Frame")
local function Fading()
	local hud, fader = Shy.Immersion, ns.Fader
	return (hud ~= nil and hud.Faded ~= nil and hud.Faded() == true) or (fader ~= nil and fader.Busy())
end
local followed = Shy.Clocked("ShyFrames portrait fade", function()
	local changed = false
	for _, frame in ipairs(ns.Frames and ns.Frames.list or {}) do
		local plate = rawget(frame, "plate")   -- (one still to be built has no head yet)
		local box = plate and plate.portrait
		if box and box.col:IsShown() and Fade(box) then changed = true end
	end
	if not changed and not Fading() then follow:SetScript("OnUpdate", nil) end
end)
function P.Follow()
	follow:SetScript("OnUpdate", followed)
end
-- Whether the heads are being followed.
function P.Following()
	return follow:GetScript("OnUpdate") ~= nil
end
P.FollowStep = followed
Shy:On("SHY_IMMERSION_FADE", P.Follow)

-- Whether the head is drawn: the game answers false, or nothing to be read, when it can't be. The models keep theirs
-- while hidden: the same one coming back (a frame shown again for whoever it showed) is not asked for again, which
-- would load it anew. `again`: asked for all the same (the game says its look changed).
local function Head(plate, box, unit, again)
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

-- One event frame a portrait, told its unit the first time the frame draws it.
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

-- Drawn when the frame shows someone new, when the game says the unit's look changed (`again`: its head asked for
-- anew), and when a setting changes.
function P.Draw(plate, again)
	local box = plate.portrait
	if not box or not box.col:IsShown() then return end
	P.Cover(plate)
	local unit = plate.unit
	if not unit then return end
	local exists = UnitExists(unit)
	if not issecretvalue(exists) and not exists then
		-- A test member has no face to draw: their class's picture, never an empty well.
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
	-- (In the game's frame art its own flat portrait, whole, under its art, as the game's (P.Framed): no head, which no
	-- mask of the game's can cut.)
	local pic = plate.gameFramed and plate.gamePic
	if pic and pic:IsShown() then SetPortraitTexture(pic, unit, true) end
	local mode = plate.gameFramed and "face" or box.mode
	local head = mode == "head" and Head(plate, box, unit, again)
	if mode ~= "head" then HideHeads(box, box.ringed and "round" or "square") end
	if not head then
		-- A face is the flat portrait; a class icon, or a head that can't be drawn, a player's class.
		local class = mode ~= "face" and ClassOf(unit)
		if not (class and ClassPicture(box, class)) then FlatPicture(box, unit) end
	end
	if head ~= (box.headShown == true) then
		box.headShown = head
		box.icon:SetShown(not head)
	end
	if head then Fade(box) end
end

-- The level in a circle of its own (T.db.portrait.level), as the game's frames of old held it: the family's small dial
-- (ShyCore's dial) on the round picture's lower edge, toward the frame's end, the level in its
-- difficulty's color. Your frame and your target's only. -> whether the level shows there (the class line then leaves
-- it out).
-- The number's ink stands on the circle's middle, whatever its digits (Theme.Centre).
local BADGE = { ring = 24, face = 29, x = 0.6, y = 0.62, font = UI.TYPE.note,   -- circle, art, its middle off the ring's (of R)
	-- On the game's own circle: a quarter larger, its art's rim round the number, its middle further out on the
	-- portrait's edge (less of it over the frame).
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
	UI.Concentric(badge.dial)   -- on the circle's own middle, not snapped a pixel off it
	badge.look = UI.LookRing(badge.dial, BADGE.ring)
	badge.word = UI.Words(badge, UI.NameFont(BADGE.font, "OUTLINE"), UI.colors.text, { world = true, justify = "CENTER" })
	badge.word:SetWordWrap(false)
	Theme.Centre(badge.word, badge)
	badge.sized = false   -- (made at our own size: P.Level changes it only for the game's circle)
	box.badge = badge
	return badge
end

function P.Level(plate)
	local box = plate.portrait
	local on = box ~= nil and box.ringed and box.col:IsShown() and plate.layout.texts.class ~= nil
		and T.db.portrait.level and plate.unit ~= nil
	on = on and true or false
	-- (The cover's time keeps clear of the circle: Fit, once it may be moved.)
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
	-- In the game's own art: our badge, its size, number and place, on the game's own circle (its face and inset shade,
	-- the look's ring put away with our dial); greyed and lit in your color.
	local border, game = plate:Worn("border")
	local art = border == "game" and L.GAME_ART[game]
	local gameFace = art and art.level and true or false
	if gameFace then
		if not badge.game then
			badge.game = badge:CreateTexture(nil, "ARTWORK")
			badge.game:SetAllPoints()
		end
		badge.game:SetAtlas(L.GAME_LEVEL.atlas)
		local metal = UI.ForeverMetal and UI.ForeverMetal()
		badge.game:SetDesaturated(metal ~= nil)
		if metal then badge.game:SetVertexColor(metal[1], metal[2], metal[3])
		else badge.game:SetVertexColor(1, 1, 1) end
	end
	if badge.game then badge.game:SetShown(gameFace) end
	if badge.dial:IsShown() == gameFace then badge.dial:SetShown(not gameFace) end
	-- (Its size and number's with it, the number seated on the circle's middle again.)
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

-- A spot on the portrait's edge, `degrees` round from its side toward the bars (counter-clockwise, 90 its top): on the
-- ring's middle when round, else where that way meets the square's edge (`round`: the ring only). Mirrored with the
-- frame. -> its middle from the frame's top left (y down), or nil while there is no such portrait.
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

-- The ring's color asked again (a pet's mood changed).
function P.Retint(plate)
	local box = plate.portrait
	if box and box.ringed and box.col:IsShown() then Tint(box, plate.unit) end
end

-- The ring's colors follow the theme: now on a frame in sight, as it is drawn on one that shows later (P.Draw).
Shy:On("SHY_THEME", function()
	local list = ns.Frames and ns.Frames.list
	if not list then return end
	for _, frame in ipairs(list) do
		local plate = rawget(frame, "plate")   -- (one still to be built takes the theme as it is)
		local box = plate and plate.portrait
		if box and box.ringed then
			wipe(box.tint)
			local seen = box.col:IsVisible()
			if issecretvalue(seen) or seen then Tint(box, plate.unit) end
		end
	end
end)

-- Crowd control: the game's own aura container with one slot, over the portrait, in its shape. The game shows and
-- hides its button, so a sheeped or feared unit's picture is covered and uncovered with nothing of ours asking. In the
-- round the cover wears its own ring, in gold. A container can only be made, placed, sized and switched while auras
-- can be read: out of a fight, or it waits for the end.

local function Free()
	return not InCombatLockdown() and not C_Secrets.ShouldAurasBeSecret()
end

-- The cover's button stands where the portrait does and is as big as it: on the frame, never on the portrait's own
-- frame, which Arrange moves in a fight.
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
	-- With the level's circle on the ring's foot, the time stands in the picture's middle, clear of it, and needs no shade.
	-- In the round without it, the foot narrows: the figures stand where the circle is as wide as the widest time.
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

-- The button is the game's, shown and hidden with a value kept from us: it takes no script of ours.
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
	cooldown:SetHideCountdownNumbers(true)   -- the time is our own text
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
	fade:SetGradient("VERTICAL", CreateColor(0, 0, 0, UI.UNDER_WORDS), CreateColor(0, 0, 0, 0))
	parts.fade = fade
	local ring = over:CreateTexture(nil, "ARTWORK")
	ring:SetSnapToPixelGrid(false)
	ring:SetTexelSnappingBias(0)
	ring:SetVertexColor(unpack(UI.colors.alert))
	ring:Hide()
	parts.ring = ring
	local time = UI.Words(over, UI.NumberFont(UI.TYPE.note, "OUTLINE"), UI.colors.text, { world = true, justify = "CENTER" })
	time:SetWordWrap(false)
	parts.time = time   -- (seated by Fit)
	button:SetIcon(icon)
	button:SetDurationCooldown(cooldown)
	button:SetDurationText(time, { textFormatter = UI.AuraTime() })   -- "8s", not the game's wider "8 s"
	pcall(button.EnableMouse, button, false)   -- a click lands on the frame
	Fit(box, plate.owner)
end

local function MakeCover(plate)
	local owner = plate.owner
	local c = CreateFrame("AuraContainer", nil, owner, "CustomAuraContainerTemplate")
	c:SetEnabled(false)
	c:Hide()
	c:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
	c:SetSize(1, 1)
	c:SetFrameLevel(owner:GetFrameLevel() + LEVELS.cover)
	c:AddAuraSlot("control", COVER_FILTER, { initializeFrame = function(button) MakeButton(button, plate) end })
	plate.portrait.cover = c
	return c
end

local waiting, order = {}, {}   -- the plates whose cover waits for the fight to end

local function Fitted(box)
	return box.fitSide == box.side and box.fitX == box.x and box.fitTop == box.top and box.fitRinged == box.ringed
		and box.fitLeveled == (box.ringed and box.leveled == true)
end

-- Switched on, off, seated and told its unit only when that changed.
function P.Cover(plate)
	local box = plate.portrait
	if not box then return end
	local unit = plate.unit
	local on = (box.col:IsShown() and T.db.control and unit ~= nil) and true or false
	local c = box.cover
	if not c and not on then return end
	if on == box.covering and (not on or (Fitted(box) and box.coverUnit == unit)) then return end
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
