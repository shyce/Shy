-- Shy.Head: what drawing a unit's head as a round portrait takes. A model takes no mask, so the head is drawn in
-- strips, each clipped by a frame of its own to a band of the circle (Strips): the strips meet inside it, and nothing
-- reaches past it.
--
--   Shy.Head.Strips(r, R) -> { { bottom, top, half width }, ... }   the bands of a circle r across, none past R
--   Shy.Head.Light() -> light                                       a head's light, for PlayerModel:SetLight
--   Shy.Head.Refocus(model) -> bool                                 framed again where it's drawn at a new size
--   Shy.Head.Portrait(parent, opts) -> portrait                     a round portrait: :Set({ unit, creature, display })

local Head = {}
Shy.Head = Head

local PORTRAIT = { r = 19, R = 21.5, zoom = 0.9, patience = 1.0, y = -1, every = 0.1 }
local portraits = setmetatable({}, { __mode = "k" })
local watchingScale = false

-- The game frames a model's camera for the size it is drawn at, and keeps it when that changes (its frame sized, or a
-- frame it hangs from scaled): the head then shrinks into the bottom left corner. Framed again when it is drawn at
-- another size than it was framed at. The caller sets its own zoom and turn again after.
function Head.Refocus(model)
	local w, h, s = model:GetWidth(), model:GetHeight(), model:GetEffectiveScale()
	if issecretvalue(w) or issecretvalue(h) or issecretvalue(s) then return false end
	w, h = w * s, h * s
	if model.shyFocusW and math.abs(model.shyFocusW - w) < 0.01 and math.abs(model.shyFocusH - h) < 0.01 then
		return false
	end
	model.shyFocusW, model.shyFocusH = w, h
	model:RefreshCamera()
	return true
end

-- From the front and a little left and above, warm, the shadow side kept soft. Made when the first head is.
local LIGHT = { point = { -1, 0.4, -0.35 }, ambient = { 0.7, 0.78, 0.78, 0.82 }, diffuse = { 0.8, 1, 0.96, 0.9 } }

function Head.Light()
	if not LIGHT.made then
		local a, d, p = LIGHT.ambient, LIGHT.diffuse, LIGHT.point
		local vec = CreateVector3D and CreateVector3D(p[1], p[2], p[3]) or { x = p[1], y = p[2], z = p[3] }
		local col = CreateColor or function(r, g, b) return { r = r, g = g, b = b } end
		LIGHT.made = { omnidirectional = false, point = vec,
			ambientIntensity = a[1], ambientColor = col(a[2], a[3], a[4]),
			diffuseIntensity = d[1], diffuseColor = col(d[2], d[3], d[4]) }
	end
	return LIGHT.made
end

-- The middle band is as wide as the circle; each further one as wide as the circle is at its near edge, and as tall
-- as that width allows inside R.
function Head.Strips(r, R)
	local out = {}
	local h = math.sqrt(math.max(0, R * R - r * r))
	out[1] = { -h, h, r }
	local y = h
	while y < r do
		local w = math.sqrt(r * r - y * y)
		local up = math.min(r, math.sqrt(R * R - w * w))
		out[#out + 1] = { y, up, w }
		out[#out + 1] = { -up, -y, w }
		y = up
	end
	return out
end

local function FrameModel(model, zoom)
	Head.Refocus(model)
	model:SetPortraitZoom(zoom)
	if model.SetFacing then model:SetFacing(0) end
	if model.SetRotation then model:SetRotation(0) end
	if model.SetLight then model:SetLight(true, Head.Light()) end
	model:SetAlpha(1)
end

local refocusQueued = false
local function QueuePortraitRefocus()
	if refocusQueued then return end
	refocusQueued = true
	C_Timer.After(0, function()
		refocusQueued = false
		for p in pairs(portraits) do
			if p.ready and p.host:IsVisible() then
				for _, model in ipairs(p.models) do
					if Head.Refocus(model) then
						model:SetPortraitZoom(p.zoom)
						if model.SetFacing then model:SetFacing(0) end
					end
				end
			end
		end
	end)
end

local function EnsureScaleWatch()
	if watchingScale then return end
	watchingScale = true
	if Shy.On then Shy:On("SHY_HUD_SCALED", QueuePortraitRefocus) end
	local f = CreateFrame("Frame")
	f:RegisterEvent("UI_SCALE_CHANGED")
	f:RegisterEvent("DISPLAY_SIZE_CHANGED")
	f:SetScript("OnEvent", QueuePortraitRefocus)
end

local function UsableUnit(unit)
	if not unit or issecretvalue(unit) or not UnitExists then return false end
	local ex = UnitExists(unit)
	if issecretvalue(ex) or not ex then return false end
	if UnitIsVisible then
		local vis = UnitIsVisible(unit)
		if issecretvalue(vis) or not vis then return false end
	end
	return true
end

local function AskBand(model, what, zoom)
	model.loaded = false
	model.asked = GetTime()
	model.fallback = nil
	model:SetAlpha(0)
	model:ClearModel()
	if what.unit and UsableUnit(what.unit) then
		if model.SetUnit then model:SetUnit(what.unit) end
		model.fallback = what.display or nil
	elseif what.creature then
		model.fallback = what.display or nil
		if model.SetCreature then model:SetCreature(what.creature, what.display or 0) end
	elseif what.display then
		if model.SetDisplayInfo then model:SetDisplayInfo(what.display) end
	end
	local ok, file = pcall(model.GetModelFileID, model)
	if ok and type(file) == "number" and file > 0 then
		model.loaded = true
		FrameModel(model, zoom)
	end
end

local function CheckBand(model, patience, zoom)
	if model.loaded then return true end
	local ok, file = pcall(model.GetModelFileID, model)
	if ok and type(file) == "number" and file > 0 then
		model.loaded = true
		FrameModel(model, zoom)
		return true
	end
	if model.fallback and GetTime() - (model.asked or 0) >= patience then
		local display = model.fallback
		model.fallback = nil
		model:ClearModel()
		if model.SetDisplayInfo then model:SetDisplayInfo(display) end
		local ok2, file2 = pcall(model.GetModelFileID, model)
		if ok2 and type(file2) == "number" and file2 > 0 then
			model.loaded = true
			FrameModel(model, zoom)
			return true
		end
	end
	return false
end

function Head.Portrait(parent, opts)
	opts = opts or PORTRAIT
	local r = opts.r or PORTRAIT.r
	local R = opts.R or PORTRAIT.R
	local zoom = opts.zoom or PORTRAIT.zoom
	local patience = opts.patience or PORTRAIT.patience
	local yOff = opts.y ~= nil and opts.y or PORTRAIT.y

	local host = CreateFrame("Frame", nil, parent)
	host:SetSize(2 * R, 2 * R)
	host:SetPoint("CENTER", 0, 0)
	host:SetFrameLevel(parent:GetFrameLevel() + 1)
	host:Hide()

	local p = { host = host, models = {}, zoom = zoom, patience = patience, ready = false, key = nil, onReady = opts.onReady }
	local function CheckAllLoaded()
		if p.ready or not p.key then return end
		for _, m in ipairs(p.models) do
			if not m.loaded then return end
		end
		p.ready = true
		if p.onReady then p.onReady(p) end
	end
	for i, band in ipairs(Head.Strips(r, R)) do
		local clip = CreateFrame("Frame", nil, host)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(host:GetFrameLevel())
		clip:SetPoint("BOTTOMLEFT", host, "CENTER", -band[3], band[1])
		clip:SetPoint("TOPRIGHT", host, "CENTER", band[3], band[2])
		local model = CreateFrame("PlayerModel", nil, clip)
		model:SetFrameLevel(host:GetFrameLevel())
		if model.SetKeepModelOnHide then model:SetKeepModelOnHide(true) end
		model:SetPoint("TOPLEFT", host, "CENTER", -r, r + yOff)
		model:SetPoint("BOTTOMRIGHT", host, "CENTER", r, -r + yOff)
		model:SetScript("OnModelLoaded", function(self)
			self.loaded = true
			FrameModel(self, zoom)
			CheckAllLoaded()
		end)
		p.models[i] = model
	end

	local since = 0
	local function Step(_, dt)
		if not p.key then return false end
		since = since + (dt or 0)
		if since < PORTRAIT.every then return true end
		since = 0
		local all = true
		for _, model in ipairs(p.models) do
			if not CheckBand(model, p.patience, p.zoom) then all = false end
		end
		if all and not p.ready then
			p.ready = true
			if p.onReady then p.onReady(p) end
		end
		return not all and (GetTime() - (p.askedAt or 0) < p.patience + 1.5)
	end

	local driver = Shy.Driver and Shy.Driver(host, "frame: head portrait", Step) or nil
	host:HookScript("OnShow", QueuePortraitRefocus)
	EnsureScaleWatch()
	portraits[p] = true

	function p:Set(what)
		if not what or not (what.unit or what.creature or what.display) then
			self.key, self.ready = nil, false
			for _, model in ipairs(self.models) do
				model.loaded = false
				model:ClearModel()
			end
			host:Hide()
			return false
		end
		local guid = what.unit and UsableUnit(what.unit) and UnitGUID and UnitGUID(what.unit) or nil
		if issecretvalue(guid) then guid = nil end
		local key = (guid and ("u:" .. guid) or "")
			.. (what.creature and ("|c:" .. tostring(what.creature)) or "")
			.. (what.display and ("|d:" .. tostring(what.display)) or "")
		if key == "" then
			return self:Set(nil)
		end
		host:Show()
		if self.key ~= key then
			self.key = key
			self.ready = false
			self.askedAt = GetTime()
			local all = true
			for _, model in ipairs(self.models) do
				AskBand(model, what, self.zoom)
				if not model.loaded then all = false end
			end
			self.ready = all
			if all and self.onReady then self.onReady(self) end
			if not all then
				since = PORTRAIT.every
				if driver then driver:Wake() else host:SetScript("OnUpdate", function(f, dt) if not Step(f, dt) then f:SetScript("OnUpdate", nil) end end) end
			end
		end
		return self.ready
	end

	function p:Ready()
		return self.ready == true
	end

	function p:Host()
		return host
	end

	return p
end
