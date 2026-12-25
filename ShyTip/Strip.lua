-- Buttons that ping or mark your target while you hold Shift.
--
-- They're secure, so addon code can't create, move or show them in combat. They're built ahead of time, and a
-- state driver places and shows them (HELD).
--
-- `strip` holds the buttons. `box` is what you drag in Edit Mode. Anchoring one to the other would make both
-- protected, so Stand copies the position across instead.
--
-- With ShyDock, the buttons can sit in the "bay", a space beside your cooldowns (the "cockpit"). Its size can
-- change in combat, so two layouts are saved: "base" and "fight".

local ADDON, ns = ...
local UI, Slot = Shy.UI, Shy.Slot

local Strip = {}
ns.Strip = Strip

-- Sizes outside the bay.
local CELL, GAP, ROW_GAP, PAD = 24, 3, 4, 5
local ROWS = 2
local MARKS = { 8, 7, 6, 5, 4, 3, 2, 1 } -- skull first
-- The world marker for each raid marker. The game numbers them differently.
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 }
-- In button order for enemies. `number` is what /ping calls it.
local PINGS = {
	{ kind = "Attack", name = "PING_TYPE_ATTACK", word = "Attack", number = 1 },
	{ kind = "Warning", name = "PING_TYPE_WARNING", word = "Warning", number = 2 },
	{ kind = "Assist", name = "PING_TYPE_ASSIST", word = "Assist", number = 4 },
	{ kind = "OnMyWay", name = "PING_TYPE_ON_MY_WAY", word = "On my way", number = 3 },
}
-- Button order for everyone else.
local FRIEND = { "Assist", "OnMyWay", "Warning", "Attack" }
local ORDERS = { "foe", "friend" }
-- Dead enemies are left out so you can Shift-loot. Mouseover wouldn't work: the mouse leaves the unit to click.
local RULE = "[nomod:shift] hide; [@target,harm,nodead] foe; [@target,help][@target,exists,nodead] friend; hide"
-- The same for the bay, with separate states in combat.
local BAYS = "[nomod:shift] hide; [@target,harm,nodead,combat] fightfoe; [@target,help,combat][@target,exists,nodead,combat] fightfriend; "
	.. "[@target,harm,nodead] foe; [@target,help][@target,exists,nodead] friend; hide"
-- Works in combat, where Lay can't. Both place the buttons, so change them together.
local HELD = [[
	if newstate == "hide" then
		self:Hide()
	else
		local layout, order = "base", newstate
		if newstate == "fightfoe" then
			layout, order = "fight", "foe"
		elseif newstate == "fightfriend" then
			layout, order = "fight", "friend"
		end
		self:SetAttribute("order", order)
		self:SetAttribute("layout", layout)
		for index = 1, self:GetAttribute("count") do
			local button = self:GetFrameRef("button" .. index)
			local key = layout .. order .. index
			local size = self:GetAttribute(layout .. "size" .. index)
			button:SetWidth(size)
			button:SetHeight(size)
			button:ClearAllPoints()
			button:SetPoint("TOPLEFT", "$parent", "TOPLEFT", self:GetAttribute(key .. "x"), self:GetAttribute(key .. "y"))
		end
		self:Show()
	end
]]
local MARK_ART = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local ART = { "shyBg", "shyEdge", "shyLine", "shyStrip" }   -- background textures, hidden in the bay

local box, strip
local things, pings                      -- the buttons, and how many are pings
local pending                            -- run Apply after combat
local waiter
local docked = false                     -- assigned to the bay
local faded = {}
local fitted                             -- the last layout, to skip an unchanged one
local inBay = false                      -- shown in the bay (docked, and the cockpit is up)

-- Returns the buttons, pings first, and how many are pings. `friend` is a ping's place in FRIEND order.
local function Things()
	local list = {}
	if C_Ping and C_Ping.GetTextureKitForType and Enum.PingSubjectType then
		for _, ping in ipairs(PINGS) do
			local kind = Enum.PingSubjectType[ping.kind]
			local kit = kind and C_Ping.GetTextureKitForType(kind)
			if kit then
				list[#list + 1] = { kind = ping.kind, atlas = "Ping_Wheel_Icon_" .. kit, tip = _G[ping.name] or ping.word,
					text = "Pings your target.",
					secure = { type = "macro", macrotext = "/ping [@target] " .. ping.number } }
			end
		end
	end
	local count = #list
	local seat = 0
	for _, kind in ipairs(FRIEND) do
		for index = 1, count do
			if list[index].kind == kind then
				seat = seat + 1
				list[index].friend = seat
			end
		end
	end
	for _, index in ipairs(MARKS) do
		list[#list + 1] = { icon = MARK_ART .. index, tip = _G["RAID_TARGET_" .. index] or ("Mark " .. index),
			text = "Marks your target. Click again to remove it. Right-click to place it on the ground instead (in a group).",
			secure = { type = "raidtarget", action = "toggle", marker = index, unit = "target",
				type2 = "worldmarker", action2 = "toggle", marker2 = WORLD[index] } }
	end
	return list, count
end

-- Returns the bay now and in combat, or nil if it isn't up.
local function Bays()
	if not docked then return nil end
	return Shy.Console.StripBays()
end

-- Sizes outside the bay: four pings in a square, then two rows of markers starting at x = marksAt.
-- It comes out 62 tall, like a unit frame, so the corner art matches.
local function Measures()
	local pingColumns = math.ceil(pings / ROWS)
	local markColumns = math.ceil((#things - pings) / ROWS)
	local m = { cell = CELL, marksAt = PAD + (pingColumns > 0 and pingColumns * (CELL + GAP) - GAP + PAD or 0) }
	m.width = m.marksAt + markColumns * (CELL + GAP) - GAP + PAD
	m.height = 2 * PAD + ROWS * CELL + (ROWS - 1) * ROW_GAP
	function m.y(row) return -(PAD + (row - 1) * (CELL + ROW_GAP)) end
	return m
end

-- Returns a button's x and y outside the bay. `m` comes from Measures, `order` is "foe" or "friend".
local function Seat(index, m, order)
	if index <= pings then
		local place = (order == "friend" and things[index].friend or index) - 1
		return PAD + (place % 2) * (CELL + GAP), m.y(math.floor(place / 2) + 1)
	end
	local at = index - pings - 1
	local columns = math.ceil((#things - pings) / ROWS)
	return m.marksAt + (at % columns) * (CELL + GAP), m.y(math.floor(at / columns) + 1)
end

-- Returns a button's x, y and size in the bay. Places 1 to 4 are for pings, even if the game offers fewer.
local function BaySeat(index, bay, order)
	local place = 4 + index - pings
	if index <= pings then place = order == "friend" and things[index].friend or index end
	local at = bay.at[place]
	return at[1], -at[2], bay.cell
end

-- Saves a layout ("base" or "fight") where HELD can read it. seat(index, order) returns x, y and size.
local function Remember(layout, seat)
	for index = 1, #things do
		for _, order in ipairs(ORDERS) do
			local x, y, size = seat(index, order)
			strip:SetAttribute(layout .. order .. index .. "x", x)
			strip:SetAttribute(layout .. order .. index .. "y", y)
			strip:SetAttribute(layout .. "size" .. index, size)
		end
	end
end

-- Places the buttons from a saved layout. Out of combat only.
local function Lay(frame, cells, layout, order)
	for index, cell in ipairs(cells) do
		local key = layout .. order .. index
		local size = strip:GetAttribute(layout .. "size" .. index)
		cell:SetSize(size, size)
		if cell.slot then cell.slot:Set({ icon = cell.picture, size = size }) end
		cell:ClearAllPoints()
		cell:SetPoint("TOPLEFT", frame, "TOPLEFT", strip:GetAttribute(key .. "x"), strip:GetAttribute(key .. "y"))
	end
end

-- Adds the background and buttons. `make` creates each one: secure for `strip`, plain for the Edit Mode preview.
local function Dress(frame, make)
	UI.Panel(frame, { hud = true, brackets = false, line = false })
	frame.cells = {}
	for index, thing in ipairs(things) do
		local cell = make(frame, thing, index)
		local picture = cell:CreateTexture(nil, "BORDER")
		picture:SetPoint("TOPLEFT", 2, -2)
		picture:SetPoint("BOTTOMRIGHT", -2, 2)
		if thing.atlas then picture:SetAtlas(thing.atlas) else picture:SetTexture(thing.icon) end
		cell.picture = picture
		cell.slot = Slot.New(cell, { icon = picture })
		frame.cells[index] = cell
	end
end

-- Slides the cockpit's background out behind the buttons, or back in.
local function Wing(out)
	if not inBay then return end
	Shy.Console.CockpitWing(out, strip)
end

-- Lays out the buttons for the bay or for standing alone. Out of combat only.
local function Fit()
	local rest, fight = Bays()
	local sign = "alone"
	if rest then
		local parts = {}
		for _, bay in ipairs({ rest, fight }) do
			parts[#parts + 1] = table.concat({ bay.left, bay.bottom, bay.width, bay.height, bay.cell }, " ")
			for _, at in ipairs(bay.at) do parts[#parts + 1] = at[1] .. " " .. at[2] end
		end
		sign = table.concat(parts, " ")
	end
	if fitted == sign then return end
	fitted = sign
	local order = strip:GetAttribute("order") or "foe"
	if rest then
		Shy.HUD.Resize(box, rest.width, rest.height)
		strip:SetSize(rest.width, rest.height)
		Remember("base", function(index, each) return BaySeat(index, rest, each) end)
		Remember("fight", function(index, each) return BaySeat(index, fight, each) end)
	else
		local m = Measures()
		Shy.HUD.Resize(box, m.width, m.height)
		strip:SetSize(m.width, m.height)
		Remember("base", function(index, each)
			local x, y = Seat(index, m, each)
			return x, y, m.cell
		end)
	end
	strip.rule = rest and BAYS or RULE
	Lay(box, box.cells, "base", "foe")
	Lay(strip, strip.buttons, (rest and strip:GetAttribute("layout") == "fight") and "fight" or "base", order)
	strip:SetAttribute("order", order)
	if not rest then strip:SetAttribute("layout", "base") end
	-- The slide also fades the buttons in, so leaving the bay can catch them half faded.
	if inBay and not rest then
		Wing(false)
		strip:SetAlpha(1)
	end
	inBay = rest ~= nil
	for _, key in ipairs(ART) do
		if strip[key] then strip[key]:SetShown(not inBay) end
	end
	if strip:IsShown() then Wing(true) end
end

-- Moves the buttons to where `box` is.
local function Stand()
	if not (box and strip) then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = nil
	local left, bottom = box:GetLeft(), box:GetBottom()
	if not (left and bottom) then return end
	strip:SetScale(box:GetScale())
	strip:ClearAllPoints()
	strip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
end

-- Turns the buttons on or off to match the setting, and updates their layout.
function Strip.Apply()
	if not strip then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	Fit()
	local on = ns.T.db.strip == true
	if on then
		-- Apply runs often, so only register a rule that changed.
		if strip.driven ~= strip.rule then
			RegisterStateDriver(strip, "held", strip.rule)
			strip.driven = strip.rule
		end
	else
		UnregisterStateDriver(strip, "held")
		strip.driven = nil
		-- Unregistering keeps the last state, so reset it for next time.
		strip:SetAttribute("state-held", "hide")
		strip:Hide()
	end
	strip.ruled = on
	Shy.HUD.Update(box)
	if Shy.Visible then Shy.Visible.Refresh() end
	Shy:Fire("SHY_SWITCH", "shytip-strip")   -- for Edit Mode, which shows it as on or off
	Stand()
end

-- For tests.
function Strip.Pieces()
	return box, strip, strip and strip.buttons
end

-- The player's "when it shows" setting. In the bay, the cockpit's setting applies instead.
local SHOWS = {
	frames = function() return faded end,
	secure = true,
	shown = function() return ns.T.db.strip == true and not docked end,
	mouse = function(on)
		for _, button in ipairs(strip and strip.buttons or faded) do button:EnableMouse(on) end
	end,
}
function Strip.Shows() return SHOWS end
function Strip.Docked() return docked end

function Strip.Start()
	if box then return end
	if InCombatLockdown() then
		if not waiter then
			waiter = CreateFrame("Frame")
			waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
			waiter:SetScript("OnEvent", function(self)
				self:UnregisterEvent("PLAYER_REGEN_ENABLED")
				Strip.Start()
			end)
		end
		return
	end
	things, pings = Things()
	local m = Measures()
	box = Shy.HUD.Create({
		id = "shytip-strip",
		group = "screen",
		title = "Pings and markers",
		width = m.width,
		height = m.height,
		point = { "BOTTOM", "BOTTOM", 0, 300 },
		-- Only a preview for Edit Mode. In play you see `strip`.
		shown = function() return box ~= nil and ns.T.db.strip == true and Shy.HUD.Sampling(box) end,
		shows = SHOWS,
		switch = {
			get = function() return ns.T.db.strip == true end,
			set = function(on) Shy.Settings.Change("Tip", "strip", on) end,
			hint = "Hold Shift on a target to ping or mark it",
		},
		docked = function(_, on)
			docked = on
			Strip.Apply()
		end,
	})
	Dress(box, function(parent) return CreateFrame("Frame", nil, parent) end)

	strip = CreateFrame("Frame", "ShyTipStrip", UIParent, "SecureHandlerStateTemplate")
	strip:SetFrameStrata("HIGH")
	strip:SetAttribute("_onstate-held", HELD)
	strip:Hide()
	Dress(strip, function(parent, thing, index)
		local button = CreateFrame("Button", "ShyTipStripButton" .. index, parent, "SecureActionButtonTemplate")
		button:RegisterForClicks("AnyUp", "AnyDown")
		for key, value in pairs(thing.secure) do button:SetAttribute(key, value) end
		UI.Help(button, thing.tip, thing.text)
		return button
	end)
	strip.buttons = strip.cells
	faded[1] = strip
	-- HELD can't reach the buttons without these.
	strip:SetAttribute("count", #things)
	for index, button in ipairs(strip.buttons) do strip:SetFrameRef("button" .. index, button) end
	strip:HookScript("OnShow", function() Wing(true) end)
	strip:HookScript("OnHide", function() Wing(false) end)

	Shy:On("SHY_HUD_MOVED", function(moved) if moved == box then Stand() end end)
	Shy:On("SHY_HUD_LAYOUT", Stand)
	Shy:On("SHY_COCKPIT", Strip.Apply)
	-- Changing layouts can move it without SHY_HUD_MOVED.
	hooksecurefunc(box, "SetPoint", function() C_Timer.After(0, Stand) end)
	local after = CreateFrame("Frame")
	after:RegisterEvent("PLAYER_REGEN_ENABLED")
	after:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(after)
	after:RegisterEvent("UI_SCALE_CHANGED")
	after:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" and pending then Strip.Apply() else Stand() end
	end)
	Strip.Apply()
	-- Saved positions load shortly after login.
	C_Timer.After(1, Stand)
end
