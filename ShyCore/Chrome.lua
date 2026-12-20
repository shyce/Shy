-- Per-piece chrome opacity: independent Header background, Header border, Content background,
-- and Content border opacity (0-100%) for every HUD piece in Edit Mode.
--
-- Saved per piece in ShyCoreDB.hud[id].chrome = { headBg, headBorder, bodyBg, bodyBorder }
-- (only non-100 values are stored; when all four are 100 the table is dropped). Because settings
-- live inside ShyCoreDB.hud, Edit Mode layouts, Revert, and HUD.Undo carry them automatically.
--
-- Docked action bar groups share one housing (Shy.Housings): selecting any bar in a joined group
-- edits the group's root piece and updates the shared housing frame. Pulling a bar out or setting
-- Backgrounds to Separate gives it its own opacity settings.
--
--   Shy.Chrome.Get(box, part) -> 0..100
--   Shy.Chrome.Set(box, part, value, preview)
--   Shy.Chrome.Reset(box, part)
--   Shy.Chrome.Changed(box, part) -> bool
--   Shy.Chrome.Bind(boxOrId, frame, role, extra)   -- role: nil/"body" | "header"
--   Shy.Chrome.Unbind(boxOrId, frame)
--   Shy.Chrome.Info(box) -> hasChrome, hasHeader, hasBody
--   Shy.Chrome.Apply(box) / Shy.Chrome.ApplyAll()
--   Shy.Chrome.Rows(box) -> { row }

local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local core = Shy.core
local floor, max, min = math.floor, math.max, math.min

local Chrome = {}
Shy.Chrome = Chrome
HUD.Chrome = Chrome

local PARTS = { "headBg", "headBorder", "bodyBg", "bodyBorder" }
Chrome.PARTS = PARTS

local LABELS = {
	headBg = "Header background",
	headBorder = "Header border",
	bodyBg = "Content background",
	bodyBorder = "Content border",
}
local function Pct(v) return floor(v + 0.5) .. "%" end

-- Explicit bindings: boxId -> { list = { entry, ... }, byFrame = { [frame] = entry } }.
-- Frames live for the session; re-binding the same (id, frame) updates role/extra in place.
local bound = {}

local function BoxId(boxOrId)
	if type(boxOrId) == "string" then return boxOrId end
	return type(boxOrId) == "table" and boxOrId.id or nil
end

-- The box that owns the chrome settings: for a docked bar group, its root; otherwise the box itself.
function Chrome.Owner(box)
	if not box then return nil end
	local H = Shy.Housings
	if H then
		local g = H.Groups and H.Groups.Of and H.Groups.Of(box)
		if g and g.root then return g.root end
		local a = H.Around and H.Around(box)
		if a and a.lead then return a.lead end
	end
	return box
end

local function SavedEntry(id)
	return id and core.db and core.db.hud and core.db.hud[id] or nil
end

local function SavedChrome(owner)
	local saved = owner and SavedEntry(owner.id)
	return saved and saved.chrome or nil
end

local function Clamp(value)
	if value == nil then return 100 end
	return floor(max(0, min(100, value)) + 0.5)
end

function Chrome.Get(box, part)
	local owner = Chrome.Owner(box)
	local ch = SavedChrome(owner)
	local v = ch and ch[part]
	return type(v) == "number" and v or 100
end

function Chrome.Changed(box, part)
	if part then return Chrome.Get(box, part) ~= 100 end
	local owner = Chrome.Owner(box)
	local ch = SavedChrome(owner)
	if not ch then return false end
	for _, key in ipairs(PARTS) do
		if type(ch[key]) == "number" and ch[key] ~= 100 then return true end
	end
	return false
end

---------------------------------------------------------------------------
-- Surface discovery
---------------------------------------------------------------------------

local function IsPanel(f)
	if not f or (f.IsForbidden and f:IsForbidden()) then return false end
	if f.shyControl or f.shyButton then return false end
	if f.shyLook ~= nil then return true end
	return f.shyBg ~= nil and (f.shyEdge ~= nil or f.shyEdges ~= nil or f.shyStrip ~= nil)
end

local function IsPlate(f)
	if not f or (f.IsForbidden and f:IsForbidden()) then return false end
	return Shy.Skin ~= nil and Shy.Skin.HasPlate ~= nil and Shy.Skin.HasPlate(f) == true
end

local function IsOtherBox(child, box)
	if child == box then return false end
	if HUD.Adopted and HUD.Adopted(child) then
		local other = HUD.Adopted(child)
		if other ~= box then return true end
	end
	if child.id and HUD.Find and HUD.Find(child.id) == child then return true end
	return false
end

local WALK_DEPTH = 3

local function WalkChildren(root, box, add, depth)
	if not root or depth > WALK_DEPTH or (root.IsForbidden and root:IsForbidden()) then return end
	if Shy.Sealed and Shy.Sealed(root) then return end
	if not root.GetNumChildren or root:GetNumChildren() <= 0 then return end
	local children = { root:GetChildren() }
	for i = 1, #children do
		local c = children[i]
		if c and not (c.IsForbidden and c:IsForbidden()) and not (Shy.Sealed and Shy.Sealed(c))
			and not c.shyControl and not c.shyButton and not IsOtherBox(c, box)
			and not (Shy.Housings and Shy.Housings.Is and Shy.Housings.Is(c)) then
			if IsPanel(c) or IsPlate(c) then
				add(c)
			end
			if depth < WALK_DEPTH then
				WalkChildren(c, box, add, depth + 1)
			end
		end
	end
end

-- Discovers every chrome surface belonging to `box` (and its group housing if housed).
-- Returns a list of entries: { frame, role, extra, housing }.
function Chrome.Targets(box)
	local out = {}
	if not box then return out end
	local seen = {}
	local function Add(frame, role, extra, housing)
		if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
		local entry = seen[frame]
		if entry then
			if role and not entry.role then entry.role = role end
			if extra and not entry.extra then entry.extra = extra end
			if housing and not entry.housing then entry.housing = housing end
			return
		end
		entry = { frame = frame, role = role, extra = extra, housing = housing }
		seen[frame] = entry
		out[#out + 1] = entry
	end

	local owner = Chrome.Owner(box)

	-- 1. Explicit bindings (box and its group owner).
	local function AddBound(id)
		local set = id and bound[id]
		if not set then return end
		for _, b in ipairs(set.list) do Add(b.frame, b.role, b.extra) end
	end
	AddBound(owner and owner.id)
	if owner ~= box then AddBound(box.id) end

	-- 2. Shy.Housings (docked groups, followed housings, keyed housings).
	local H = Shy.Housings
	if H then
		local g = H.Groups and H.Groups.Of and H.Groups.Of(box)
		if g and g.frame then Add(g.frame, nil, nil, g) end
		local a = H.Around and H.Around(box)
		if a and a.frame then Add(a.frame, nil, nil, a) end
		local k1 = owner and owner.id and H.Of and H.Of(owner.id)
		if k1 and k1.frame then Add(k1.frame, nil, nil, k1) end
		local k2 = box.id and H.Of and H.Of(box.id)
		if k2 and k2.frame then Add(k2.frame, nil, nil, k2) end
	end

	-- 3. The box itself.
	if IsPanel(box) or IsPlate(box) then Add(box) end

	-- 4. Adopted Blizzard frame and its registered housing (Chat Under(), Meter MinimizeContainer, Minimap whole).
	local foreign = box.foreign
	if foreign and not (foreign.IsForbidden and foreign:IsForbidden()) then
		if IsPlate(foreign) then Add(foreign) end
		local house = HUD.HousingOf and HUD.HousingOf(foreign)
		if house and not (house.IsForbidden and house:IsForbidden()) then
			if not house.GetChildren and house.GetParent then house = house:GetParent() end
			if house and not (house.IsForbidden and house:IsForbidden()) then
				if IsPanel(house) or IsPlate(house) then Add(house) end
				WalkChildren(house, box, Add, 2)
			end
		end
		if foreign ~= UIParent then WalkChildren(foreign, box, Add, 1) end
	end

	-- 5. Shallow children of box (and box.cover if distinct).
	if not foreign then
		WalkChildren(box, box, Add, 1)
	end
	if box.cover and box.cover ~= box and not (box.cover.IsForbidden and box.cover:IsForbidden()) then
		if IsPanel(box.cover) or IsPlate(box.cover) then Add(box.cover) end
	end

	return out
end

local function FrameHasHeader(frame)
	if not frame or (frame.IsForbidden and frame:IsForbidden()) then return false end
	if frame.shyHeadless then return false end
	if frame.shyStrip ~= nil or frame.head ~= nil then return true end
	if frame.shyLook and (frame.shyLook.zoneHead or 0) > 0 then return true end
	if Shy.Skin and Shy.Skin.PlateHasHeader and Shy.Skin.PlateHasHeader(frame) then return true end
	return false
end

-- Returns whether `box` has any chrome surface, a header surface, and/or a content body surface.
function Chrome.Info(box)
	local targets = Chrome.Targets(box)
	if #targets == 0 then return false, false, false end
	local hasHeader, hasBody = false, false
	for _, t in ipairs(targets) do
		if t.role == "header" then
			hasHeader = true
		else
			hasBody = true
			if FrameHasHeader(t.frame) then hasHeader = true end
		end
	end
	return hasHeader or hasBody, hasHeader, hasBody
end

---------------------------------------------------------------------------
-- Applying multipliers
---------------------------------------------------------------------------

local function ApplySurface(target, hb, he, bb, be)
	local frame = target.frame
	if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
	local role = target.role
	local allOne = hb >= 0.999 and he >= 0.999 and bb >= 0.999 and be >= 0.999
	local ch
	if allOne then
		UI.chromeOf[frame] = nil
	else
		ch = UI.chromeOf[frame]
		if not ch then
			ch = {}
			UI.chromeOf[frame] = ch
		end
		ch.headBg, ch.headBorder, ch.bodyBg, ch.bodyBorder, ch.role = hb, he, bb, be, role
	end
	if UI.ApplyChrome then UI.ApplyChrome(frame) end
	if target.housing and target.housing.lines and UI.ScaleChrome then
		local bm = role == "header" and he or be
		for _, line in ipairs(target.housing.lines) do UI.ScaleChrome(line, bm) end
	end
	if target.extra then target.extra(ch) end
end

local function ReadMultipliers(box, overridePart, overrideVal)
	local hb = overridePart == "headBg" and overrideVal or Chrome.Get(box, "headBg")
	local he = overridePart == "headBorder" and overrideVal or Chrome.Get(box, "headBorder")
	local bb = overridePart == "bodyBg" and overrideVal or Chrome.Get(box, "bodyBg")
	local be = overridePart == "bodyBorder" and overrideVal or Chrome.Get(box, "bodyBorder")
	return hb / 100, he / 100, bb / 100, be / 100
end

-- Boxes that currently have non-default chrome applied on their frames, so reverting to 100%
-- (or switching to a layout with no saved chrome) restores them while untouched boxes cost zero.
local applied = setmetatable({}, { __mode = "k" })

local function AnySavedChrome()
	local hud = core.db and core.db.hud
	if not hud then return false end
	for _, entry in pairs(hud) do
		if type(entry) == "table" and entry.chrome ~= nil then return true end
	end
	return false
end

function Chrome.Apply(box, overridePart, overrideVal)
	if not box then return end
	local hb, he, bb, be = ReadMultipliers(box, overridePart, overrideVal)
	local allOne = hb >= 0.999 and he >= 0.999 and bb >= 0.999 and be >= 0.999
	if allOne and not applied[box] then return end
	local targets = Chrome.Targets(box)
	for _, target in ipairs(targets) do
		ApplySurface(target, hb, he, bb, be)
	end
	applied[box] = not allOne or nil
end

function Chrome.ApplyAll()
	if not next(applied) and not AnySavedChrome() then return end
	HUD.Each(function(box)
		Chrome.Apply(box)
	end)
end

-- Explicitly bind a chrome surface frame to a HUD box (or its id string).
function Chrome.Bind(boxOrId, frame, role, extra)
	local id = BoxId(boxOrId)
	if not (id and frame) then return end
	local set = bound[id]
	if not set then
		set = { list = {}, byFrame = {} }
		bound[id] = set
	end
	local entry = set.byFrame[frame]
	if entry then
		entry.role, entry.extra = role, extra
	else
		entry = { frame = frame, role = role, extra = extra }
		set.byFrame[frame] = entry
		set.list[#set.list + 1] = entry
	end
	local box = type(boxOrId) == "table" and boxOrId or (HUD.Find and HUD.Find(id))
	if box then
		local hb, he, bb, be = ReadMultipliers(box)
		local custom = hb < 0.999 or he < 0.999 or bb < 0.999 or be < 0.999
		if custom or UI.chromeOf[frame] then
			ApplySurface(entry, hb, he, bb, be)
			if custom then applied[box] = true end
		end
	end
end

function Chrome.Unbind(boxOrId, frame)
	local id = BoxId(boxOrId)
	local set = id and bound[id]
	if not (set and frame and set.byFrame[frame]) then return end
	set.byFrame[frame] = nil
	for i = #set.list, 1, -1 do
		if set.list[i].frame == frame then table.remove(set.list, i) end
	end
	if UI.chromeOf[frame] then
		UI.chromeOf[frame] = nil
		if UI.ApplyChrome then UI.ApplyChrome(frame) end
	end
end

---------------------------------------------------------------------------
-- Saving & resetting
---------------------------------------------------------------------------

local function Write(owner, part, value)
	local hud = core.db and core.db.hud
	if not hud or not owner or not owner.id then return end
	local id = owner.id
	local saved = hud[id]
	if value == 100 then
		if saved and saved.chrome then
			saved.chrome[part] = nil
			if next(saved.chrome) == nil then saved.chrome = nil end
			if next(saved) == nil then hud[id] = nil end
		end
		return
	end
	if not saved then
		saved = {}
		hud[id] = saved
	end
	if not saved.chrome then saved.chrome = {} end
	saved.chrome[part] = value
end

function Chrome.Set(box, part, value, preview)
	if not box then return end
	value = Clamp(value)
	if preview then
		Chrome.Apply(box, part, value)
		return
	end
	local owner = Chrome.Owner(box)
	local was = Chrome.Get(owner, part)
	Write(owner, part, value)
	Chrome.Apply(box)
	if was ~= value then
		if HUD.Undo then HUD.Undo.Note(owner, "changed opacity of") end
		Shy:Fire("SHY_HUD_CHROME", owner, part, value)
	end
	if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
end

function Chrome.Reset(box, part)
	if not box then return end
	if part then
		Chrome.Set(box, part, 100)
		return
	end
	local owner = Chrome.Owner(box)
	local had = Chrome.Changed(owner)
	local hud = core.db and core.db.hud
	local saved = hud and owner and owner.id and hud[owner.id]
	if saved and saved.chrome then
		saved.chrome = nil
		if next(saved) == nil then hud[owner.id] = nil end
	end
	Chrome.Apply(box)
	if had then
		if HUD.Undo then HUD.Undo.Note(owner, "reset opacity of") end
		Shy:Fire("SHY_HUD_CHROME", owner)
	end
	if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
end

---------------------------------------------------------------------------
-- Edit Mode PiecePanel rows
---------------------------------------------------------------------------

local function MakeRow(box, part)
	local row = {
		key = "chrome." .. part,
		label = LABELS[part],
		kind = "slider",
		chrome = true,
		min = 0, max = 100, step = 5,
		format = Pct,
	}
	function row.get() return Chrome.Get(box, part) end
	function row.live(v) Chrome.Set(box, part, v, true) end
	function row.set(v) Chrome.Set(box, part, v, false) end
	function row.changed() return Chrome.Changed(box, part) end
	function row.reset() Chrome.Reset(box, part) end
	function row.unsaved() return false end
	function row.enabled() return true end
	return row
end

function Chrome.Rows(box)
	local has, hasHeader, hasBody = Chrome.Info(box)
	if not has then return {} end
	local rows = {}
	if hasHeader then
		rows[#rows + 1] = MakeRow(box, "headBg")
		rows[#rows + 1] = MakeRow(box, "headBorder")
	end
	if hasBody then
		rows[#rows + 1] = MakeRow(box, "bodyBg")
		rows[#rows + 1] = MakeRow(box, "bodyBorder")
	end
	return rows
end

---------------------------------------------------------------------------
-- Lifecycle hooks
---------------------------------------------------------------------------

Shy:On("SHY_HUD_RESET", function(box, what)
	if box and what == nil then Chrome.Reset(box) end
end)

Shy:On("SHY_HUD_UNDO", Chrome.ApplyAll)
Shy:On("SHY_HOUSINGS", Chrome.ApplyAll)
Shy:On("SHY_HUD_MOVED", function(box)
	if box then Chrome.Apply(box) end
end)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if on then Chrome.ApplyAll() end
end)
Shy:After("SHY_THEME", Chrome.ApplyAll)

if HUD.Act and HUD.Act.ApplyAll then
	hooksecurefunc(HUD.Act, "ApplyAll", Chrome.ApplyAll)
end
if HUD.ResetAll then
	hooksecurefunc(HUD, "ResetAll", Chrome.ApplyAll)
end

-- Apply any saved chrome settings once pieces have built and after combat ends (for protected header splits).
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		C_Timer.After(0, Chrome.ApplyAll)
	else
		Chrome.ApplyAll()
	end
end)
