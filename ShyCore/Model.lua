-- Shy.Model: a 3D creature or object, centered in a frame and as large as fits, even while it turns.
--
-- The game's PlayerModel sets the camera itself and has no function for the model's size, so it cuts creatures off at
-- the knees. A ModelScene returns the model's bounding box and lets us place the camera:
--   Turning     The box spins around its upright axis and sweeps a drum. The camera backs up until both rims of the
--               drum are in view, and no farther.
--   Field of view   Measured by projecting three points through the scene. Until the scene answers, VIEW.fov is taken
--               as the angle from corner to corner. That can draw the model too small, but never cuts it off.
-- The camera is placed again when the frame or the model changes size.
--
-- Three ways to name a model. They're tried in this order, each for VIEW.patience seconds:
--   display     A creature's display id. Loads right away.
--   creature    A creature's id. The game only draws it once your client has seen one. It's then drawn again by
--               its display id, or left in the PlayerModel if the game won't give that.
--   file        A model file's id, for objects.
--
--   local view = Shy.Model.New(parent)     a frame, hidden until Set; size and anchor it yourself
--   view:Set(what)                         what = { display = id, creature = id, file = id }, or nil to clear it
--   view:Drawn() -> bool                   whether the model has loaded and shows
--   view.turn = radians per second         0 by default: still, facing the viewer
--   view.onDrawn = function(view)          called each time a new model shows
--   Shy.Model.Fit(hx, hy, hz, F, R, U, tanH, tanV) -> back, lift     only the camera math (see below)
local Shy = Shy
local Model = {}
Shy.Model = Model

local VIEW = {
	yaw = math.pi,        -- the camera faces the model's front
	pitch = 0.14,         -- and looks slightly down (radians)
	fov = 0.8,            -- radians
	margin = 8,           -- space around the model, in UI units
	most = 0.3,           -- the margin's limit in small frames, as a share of half the frame
	rim = 64,             -- points checked around each rim of the drum
	halves = 32,          -- steps in the search for the camera's lift
	patience = 1.0,       -- seconds to wait before trying the next way
	recheck = 0.5,        -- seconds between checks for a changed size
	same = 0.02,          -- size changes below this share are ignored
	distance = 1.15,      -- PlayerModel only: moves its camera back a little
}

-- Finds the camera position that keeps a turning box in view.
--   hx, hy, hz    half the box's depth, width and height; the box is centered on the origin
--   F, R, U       unit vectors for the camera's forward, right and up, each { x, y, z }
--   tanH, tanV    half the width and height the camera sees at a distance of one unit
-- Returns how far to move back along F, and how far up along U. The lift evens out the space above and below: a
-- camera looking down sees the near rim lower.
function Model.Fit(hx, hy, hz, F, R, U, tanH, tanV)
	local reach = math.sqrt(hx * hx + hy * hy)
	local aheads, ups, count = {}, {}, 0
	local above, below, beside = -math.huge, -math.huge, -math.huge
	for i = 1, VIEW.rim do
		local turn = 2 * math.pi * i / VIEW.rim
		local x, y = reach * math.cos(turn), reach * math.sin(turn)
		for side = -1, 1, 2 do
			local z = side * hz
			local ahead = x * F[1] + y * F[2] + z * F[3]
			local across = x * R[1] + y * R[2] + z * R[3]
			local up = x * U[1] + y * U[2] + z * U[3]
			count = count + 1
			aheads[count], ups[count] = ahead, up
			above = math.max(above, up / tanV - ahead)
			below = math.max(below, -up / tanV - ahead)
			beside = math.max(beside, math.abs(across) / tanH - ahead)
		end
	end
	-- The lift can trade space above for space below, so only their average counts.
	local back = math.max((above + below) / 2, beside)
	-- Binary search for the lift where the space above and below is equal.
	local low, high = -(reach + hz), reach + hz
	for _ = 1, VIEW.halves do
		local lift = (low + high) / 2
		local over, under = -math.huge, -math.huge
		for i = 1, count do
			local seen = (ups[i] - lift) / math.max(aheads[i] + back, 1e-9)
			over, under = math.max(over, seen), math.max(under, -seen)
		end
		if over > under then low = lift else high = lift end
	end
	return back, (low + high) / 2
end

local function Axes(scene)
	return { scene:GetCameraForward() }, { scene:GetCameraRight() }, { scene:GetCameraUp() }
end

-- Returns tanH and tanV for Fit, and whether they were measured (true) or estimated from the angle (false).
local function Seen(scene, wide, tall, F, R, U)
	local px, py, pz = scene:GetCameraPosition()
	local step = 0.1
	local cx, cy = scene:Project3DPointTo2D(px + F[1], py + F[2], pz + F[3])
	local sx = scene:Project3DPointTo2D(px + F[1] + step * R[1], py + F[2] + step * R[2], pz + F[3] + step * R[3])
	local _, ty = scene:Project3DPointTo2D(px + F[1] + step * U[1], py + F[2] + step * U[2], pz + F[3] + step * U[3])
	-- The point straight ahead lands in the middle, so cx and cy are half the view's size in the scene's units.
	if cx and cy and sx and ty and cx > 0 and cy > 0 and sx ~= cx and ty ~= cy
		and math.abs(cx / cy - wide / tall) < 0.05 * wide / tall then
		return step * cx / math.abs(sx - cx), step * cy / math.abs(ty - cy), true
	end
	local half, corner = math.tan(VIEW.fov / 2), math.sqrt(wide * wide + tall * tall)
	return half * wide / corner, half * tall / corner, false
end

-- Returns half the depth, width and height of the model's bounding box, or nil while it has none.
local function Measure(actor)
	local x0, y0, z0, x1, y1, z1 = actor:GetActiveBoundingBox()
	if not (x0 and y0 and z0 and x1 and y1 and z1) then return nil end
	local hx, hy, hz = math.abs(x1 - x0) / 2, math.abs(y1 - y0) / 2, math.abs(z1 - z0) / 2
	if hx + hy + hz <= 0 then return nil end
	return hx, hy, hz
end

-- Places the camera to fit view.box. Returns false while the scene has no size.
local function Place(view)
	local scene, box = view.scene, view.box
	local wide, tall = scene:GetWidth(), scene:GetHeight()
	if not (wide and tall and wide > 0 and tall > 0) then return false end
	local F, R, U = Axes(scene)
	local tanH, tanV, exact = Seen(scene, wide, tall, F, R, U)
	local clearH = 1 - math.min(VIEW.most, 2 * VIEW.margin / wide)
	local clearV = 1 - math.min(VIEW.most, 2 * VIEW.margin / tall)
	local back, lift = Model.Fit(box[1], box[2], box[3], F, R, U, tanH * clearH, tanV * clearV)
	scene:SetCameraPosition(lift * U[1] - back * F[1], lift * U[2] - back * F[2], lift * U[3] - back * F[3])
	local reach = math.sqrt(box[1] * box[1] + box[2] * box[2] + box[3] * box[3])
	scene:SetCameraNearClip(math.max(0.01, (back - reach) / 2))
	scene:SetCameraFarClip(back + 2 * reach + 1)
	view.exact, view.wide, view.tall = exact, wide, tall
	return true
end

local function Veil(view, alpha)
	view.scene:SetAlpha(alpha)
	view.actor:SetAlpha(alpha)
end

-- Loads the model of the current way, invisible until it's ready.
local function Ask(view)
	local way = view.ways[view.way]
	view.waited, view.since, view.box, view.placed, view.drawn = 0, 0, nil, false, false
	Veil(view, 0)
	view.actor:ClearModel()
	view.own:SetAlpha(0)
	view.own:ClearModel()
	view.own:SetShown(way ~= nil and way.creature ~= nil)
	if not way then return end
	if way.display then
		view.actor:SetModelByCreatureDisplayID(way.display)
	elseif way.file then
		view.actor:SetModelByFileID(way.file)
	else
		view.own:SetCreature(way.creature, 0)
		view.own:SetFacing(view.facing)
		return
	end
	view.actor:SetAnimation(0, 0, 1.0)
	view.actor:SetYaw(view.facing)
end

local function Shown(view)
	view.drawn = true
	if view.onDrawn then view.onDrawn(view) end
end

-- Once the PlayerModel (view.own) has the creature, loads it again by display id so it can be fitted. Without a
-- display id, shows the PlayerModel.
local function Creature(view, way)
	if view.drawn then return end
	-- It has no file id until the model has loaded.
	local ok, file = pcall(view.own.GetModelFileID, view.own)
	if not (ok and type(file) == "number" and file > 0) then return end
	local display = view.own:GetDisplayInfo()
	if type(display) == "number" and display > 0 then
		way.creature, way.display = nil, display
		Ask(view)
		return
	end
	view.own:SetPortraitZoom(0)
	view.own:SetCamDistanceScale(VIEW.distance)
	view.own:RefreshCamera()
	view.own:SetAlpha(1)
	Shown(view)
end

-- For a display or file: places the camera once the model has loaded, and again when a size changed.
local function Fitted(view, elapsed)
	local due = not view.placed
	view.since = view.since + elapsed
	if view.since >= VIEW.recheck then view.since, due = 0, true end
	if not due then return end
	if not view.actor:IsLoaded() then
		-- The game can unload a model that's already showing.
		if view.drawn then Ask(view) end
		return
	end
	local hx, hy, hz = Measure(view.actor)
	if not hx then return end
	local box = view.box
	local same = box and math.abs(box[1] - hx) <= VIEW.same * box[1] and math.abs(box[2] - hy) <= VIEW.same * box[2]
		and math.abs(box[3] - hz) <= VIEW.same * box[3]
	local sized = view.wide == view.scene:GetWidth() and view.tall == view.scene:GetHeight()
	if not (same and sized and view.placed and view.exact) then
		view.box = { hx, hy, hz }
		view.placed = Place(view)
	end
	if view.placed and not view.drawn then
		Veil(view, 1)
		Shown(view)
	end
end

local function Update(view, elapsed)
	local way = view.ways and view.ways[view.way]
	if not way then return end
	if view.turn ~= 0 then
		view.facing = (view.facing + elapsed * view.turn) % (2 * math.pi)
		if way.creature then view.own:SetFacing(view.facing) else view.actor:SetYaw(view.facing) end
	end
	if way.creature then Creature(view, way) else Fitted(view, elapsed) end
	if view.drawn then return end
	view.waited = view.waited + elapsed
	if view.waited > VIEW.patience and view.ways[view.way + 1] then
		view.way = view.way + 1
		Ask(view)
	end
end

local View = {}
-- Clocked once here so all views share one performance entry.
View.Frame = Shy.Clocked("model: a model shown", Update)

function View:Set(what)
	local display, creature, file = what and what.display, what and what.creature, what and what.file
	local named = (display and ("d" .. display) or "") .. (creature and ("c" .. creature) or "") .. (file and ("f" .. file) or "")
	local key = named ~= "" and named or nil
	if key ~= self.key then
		local ways = {}
		if display then ways[#ways + 1] = { display = display } end
		if creature then ways[#ways + 1] = { creature = creature } end
		if file then ways[#ways + 1] = { file = file } end
		self.key, self.ways, self.way, self.facing = key, ways, 1, 0
		Ask(self)
	end
	self:SetShown(key ~= nil)
end

function View:Drawn()
	return self.drawn == true
end

function Model.New(parent)
	local view = CreateFrame("Frame", nil, parent)
	local scene = CreateFrame("ModelScene", nil, view)
	scene:SetAllPoints()
	scene:EnableMouse(false)
	scene:SetCameraFieldOfView(VIEW.fov)
	scene:SetCameraOrientationByYawPitchRoll(VIEW.yaw, VIEW.pitch, 0)
	local actor = scene:CreateActor(nil, "ModelSceneActorTemplate")
	actor:SetUseCenterForOrigin(true, true, true)
	actor:SetPosition(0, 0, 0)
	local own = CreateFrame("PlayerModel", nil, view)
	own:SetAllPoints()
	own:SetKeepModelOnHide(true)
	own:Hide()
	view.scene, view.actor, view.own = scene, actor, own
	view.turn, view.facing, view.ways, view.way, view.drawn = 0, 0, {}, 1, false
	view.Set, view.Drawn = View.Set, View.Drawn
	Veil(view, 0)
	scene:SetScript("OnSizeChanged", function() view.placed = false end)
	view:SetScript("OnUpdate", View.Frame)
	view:Hide()
	return view
end
