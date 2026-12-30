-- Shy's minimap button, its menu (Shy.WriteMenu), the addon compartment entry, and Shy.MinimapButton, which addons use
-- to add a button.
--
-- On a round minimap the buttons are round icons around the edge. On a square one they're small flat icons in a row in
-- the map's title bar (the "strip"). ShySkin lays the strip out, and calls Shy.MinimapStrip and Shy.MinimapFit here.
-- Buttons that don't fit the strip are "folded": they become rows in the Shy button's menu.

local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local S = Shy.Skin.colors
local core = Shy.core
local WriteGathered   -- the menu's rows for other addons' buttons
local buttons = {}    -- made by Shy.MinimapButton
local pieces = {}     -- made by Shy.MinimapPiece
local tracked = false -- Shy.SetMinimapTracking
local room            -- the width from Shy.MinimapFit, or nil for no limit
local short = false   -- something is folded because the strip is too narrow
local lead            -- Shy.MinimapLead

-- When the strip is too narrow, the tools with the lowest rank fold first, so the zone's name and the time stay whole.
-- Shy's button never folds, because it holds the menu. A button without def.rank is `stay` if def.stay is set, or else
-- `loose`.
Shy.MINIMAP_RANK = {
	lock = 1,
	loose = 2,
	tracking = 3,
	calendar = 4,
	stay = 5,       -- buttons you need often, like the group's
	mail = 6,       -- only in the menu, and first there: mail is waiting and the map is folded
}
local RANK = Shy.MINIMAP_RANK

-- Frame levels above the minimap's. Pins use up to `pins`. Controls on the map (zoom, mail) use `over`, above them.
Shy.MINIMAP_LEVEL = { pins = 20, over = 24 }

local function OpenHub()
	Shy.Hub.Open()
end

local function Rank(button)
	return button.def.rank or (button.def.stay and RANK.stay or RANK.loose)
end

local function Icon(icon)
	if type(icon) == "function" then return icon() end
	return icon
end

-- The menu row for a folded button. Then wraps a click so the menu's `done` runs after it.
local function WriteButton(root, b, Then, done)
	local def = b.def
	local label = def.label
	if type(label) == "function" then label = label(b) end
	local entry = root:CreateButton(tostring(label or (def.addon and def.addon.suffix) or def.name),
		Then(function(_, _, mouseButton) def.onClick(b, mouseButton or "LeftButton") end))
	entry:SetRightClick()
	if def.secure then entry:SetSecure(def.secure, done) end
	local icon = Icon(def.menuIcon)
	if not icon and def.addon then icon = { Theme.MarkArt(def.addon.mark, UI.MENU_ROW.icon) } end
	if not icon and type(def.glyph) == "string" then icon = { def.glyph, UI.colors.dim } end
	if icon then entry:SetIcon(icon) end
	local said = def.detail and def.detail(b)
	if not said and (b.unread or 0) > 0 then said = UI.Wrap(UI.colors.alert, tostring(b.unread) .. " new") end
	if said then entry:SetDetail(said) end
end

-- The menu row for a folded piece.
local function WritePiece(root, p, Then, done)
	local entry
	if p.dropdown then
		local rows = UI.GameDescription(p.dropdown)
		if not rows then return end
		entry = root:CreateButton(p.label)
		UI.GameEntries(entry, rows)
	else
		entry = root:CreateButton(p.label, p.onClick and Then(p.onClick) or nil)
		if p.secure then
			entry:SetSecure(p.secure, done)
			-- Secure clicks can't be set up in combat.
			if not p.onClick and InCombatLockdown() then entry:SetEnabled(false) end
		end
	end
	local sub = Icon(p.sub)   -- works for text too: a value, or a function that returns it
	if sub then entry:SetSub(sub) end
	local icon = Icon(p.icon)
	if icon then entry:SetIcon(icon) end
	local said = p.detail and p.detail()
	if said then entry:SetDetail(said) end
end

-- Everything folded, as rows under "Minimap", highest rank first. def.listed skips a button that's already in the menu,
-- like the lock in its footer. Returns { [addon] = its folded button }.
local function WriteFolded(root, Then, done)
	local byAddon, list = {}, {}
	for _, b in ipairs(buttons) do
		if b.folded and not b.def.core and not b.def.listed and b:IsShown() then
			list[#list + 1] = { rank = Rank(b), at = #list, button = b }
			if b.def.addon then byAddon[b.def.addon] = b end
		end
	end
	for _, p in ipairs(pieces) do
		if p.folded and not (tracked and p.id == "tracking") then list[#list + 1] = { rank = p.rank, at = #list, piece = p } end
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then return a.rank > b.rank end
		return a.at < b.at
	end)
	root:CreateSection("Minimap")
	for _, row in ipairs(list) do
		if row.piece then
			WritePiece(root, row.piece, Then, done)
		else
			WriteButton(root, row.button, Then, done)
		end
	end
	return byAddon
end

Shy.MENU_WIDTH = 270

-- Writes Shy's menu into `root` (a UI.Menu writer). done() runs after any click, if given. The Shy button in the game
-- menu uses this too. Keep it short enough to not need scrolling.
function Shy.WriteMenu(root, done)
	local function Then(fn)
		if not done then return fn end
		return function(...)
			fn(...)
			done()
		end
	end
	local settings = root:CreateButton("Settings", Then(function() Shy.Hub.Open("settings") end))
	settings:SetIcon(UI.MenuGlyph("options"))
	settings:SetPrimary()
	if Shy.Setup then
		root:CreateButton("Change theme", Then(function() Shy.Hub.Open("theme") end)):SetIcon({ Shy.Skin.GLYPH.star, UI.colors.dim })
		if not Shy.Setup.Done() then
			root:CreateButton("Set up", Then(function() Shy.Setup.Start() end)):SetIcon({ Theme.MarkArt(Shy.MEDIA .. "SetupMark", UI.MENU_ROW.icon) })
		end
	end
	local byAddon = WriteFolded(root, Then, done)
	WriteGathered(root, Then)
	root:CreateDivider()
	root:CreateButton(Shy.Brand.FAMILY .. " addons", Then(function() Shy.Hub.Open("home") end)):SetIcon({ Theme.MarkArt(Shy.core.mark, UI.MENU_ROW.icon) })
	if Shy.News then
		root:CreateButton("What's new", Then(function() Shy.News.Open(true) end)):SetIcon(UI.MenuGlyph("info"))
	end
	-- Your addons that do the same as one of ours. The count is the ones still on that you haven't chosen to keep.
	local others = Shy.Others and Shy.Others.Doubled(true) or {}
	if #others > 0 then
		local row = root:CreateButton("Your addons", Then(function() Shy.Others.Open(true) end))
		row:SetIcon(UI.MenuGlyph("log"))
		local due = 0
		for _, entry in ipairs(Shy.Others.Doubled()) do
			if Shy.Others.On(entry) then due = due + 1 end
		end
		if due > 0 then row:SetDetail(UI.Wrap(UI.colors.alert, due == 1 and "1 to look at" or (due .. " to look at"))) end
	end
	local fresh = Shy.Errors and Shy.Errors.Fresh() or 0
	local monitor = root:CreateButton("Task manager", Then(function() Shy.Monitor() end))
	monitor:SetIcon({ Theme.MarkArt("Interface\\AddOns\\ShyMonitor\\Media\\ShyMonitorMark", UI.MENU_ROW.icon) })
	if fresh > 0 then monitor:SetDetail(Shy.UI.Wrap(Shy.UI.colors.alert, fresh == 1 and "1 error" or (fresh .. " errors"))) end

	-- Addons with a window, except the ones already listed above and the ones that are turned off.
	local listedAbove = Shy.addons.Monitor
	root:CreateSection("Open")
	for _, group in ipairs(Shy.Listed(function(a) return a.OpenWindow ~= nil and a ~= listedAbove and not Shy.Asleep(a) and not byAddon[a] end)) do
		for _, a in ipairs(group.addons) do
			root:CreateButton(a.suffix, Then(function() a:OpenWindow() end)):SetIcon({ Theme.MarkArt(a.mark, UI.MENU_ROW.icon) })
		end
	end
	for _, a in ipairs(Shy.order) do
		for _, row in ipairs(not Shy.Asleep(a) and a.menuRows or {}) do
			root:CreateButton(row[1], Then(row.open)):SetIcon(UI.MenuGlyph(row.glyph))
		end
	end
	if Shy.Leave then
		root:CreateDivider()
		local leave = root:CreateButton("Back to the game's UI", Then(function() Shy.Leave.Open() end))
		leave:SetIcon(UI.MenuGlyph("reset", UI.colors.bad))
		leave:SetDanger()
	end
	-- The lock and Edit Mode, in the footer.
	Shy.HUD.ScreenTools(root, done)
end

function Shy.WriteMenuTitle(root)
	local title = root:CreateTitle(Shy.Brand.FAMILY)
	title:SetIcon({ Theme.MarkArt(Shy.core.mark, UI.MENU_ROW.icon) })
	return title
end

-- owner: the button, or nil when it's opened from the addon compartment.
local function OpenMenu(owner)
	Shy.UI.ContextMenu(owner, function(root)
		local title = Shy.WriteMenuTitle(root)
		local said = owner and lead and lead()
		if said then title:SetSub(said) end
		Shy.WriteMenu(root)
	end, { width = Shy.MENU_WIDTH })
end

-- The mouse wheel on Shy's button changes the master volume.
local VOLUME = "Sound_MasterVolume"
local function Volume()
	return tonumber(C_CVar.GetCVar(VOLUME)) or 1
end

local function Loudness()
	if C_CVar.GetCVar("Sound_EnableAllSound") == "0" then return "Sound off" end
	return ("Volume %d%%"):format(math.floor(Volume() * 100 + 0.5))
end

-- draggable: true for the button on the map, which also handles the mouse wheel. nil for the addon compartment.
local function ShowTip(owner, side, draggable)
	local n = 0
	for _, a in ipairs(Shy.order) do
		if not a.internal and not Shy.Asleep(a) then n = n + 1 end
	end
	local menu = "Right-click lists your addons."
	if short then
		menu = "Right-click: the tools with no room here, your addons, the task manager."
	elseif Shy.MinimapShape() == "SQUARE" or owner.inStrip then
		menu = "Right-click: your addons, the task manager."
		for _, p in ipairs(pieces) do
			if p.folded and p.id == "tracking" and not tracked then menu = "Right-click: tracking, your addons, the task manager." end
		end
	end
	for _, p in ipairs(pieces) do
		if p.folded and p.alert then menu = p.label .. ". " .. menu end
	end
	UI.Tip(owner, Shy.Brand.FAMILY, draggable and ("Click opens /shy. " .. menu .. " The mouse wheel sets the volume.")
		or ("Click opens /shy. " .. menu), {
		side = side,
		note = draggable and Loudness() or (n == 1 and "1 addon" or (n .. " addons")),
	})
end

local function HideTip(owner)
	UI.TipHide(owner)
end

-- Addon compartment (functions named in ShyCore.toc)

function ShyCore_OnCompartmentClick(_, mouseButton)
	if mouseButton == "RightButton" then OpenMenu() else OpenHub() end
end

function ShyCore_OnCompartmentEnter(_, menuButton)
	ShowTip(menuButton)
end

function ShyCore_OnCompartmentLeave(_, menuButton)
	HideTip(menuButton)
end

-- Minimap buttons

-- Around a round map
local SIZE, ICON, ICON_HOVER, ICON_PRESSED = 31, 27, 31, 24
local RING = 5                        -- how far past the map's edge a button's middle is

-- In the strip
local STRIP, GLYPH, GAP = 16, 12, 2   -- the size of a button and of its glyph, and the space between buttons
local REST = 0.62                     -- a glyph's alpha without the mouse on it
local CLEAR = { 0, 0, 0, 0 }
local COUNT_IN, COUNT_END = 2, 4      -- the space before and after a count
local shape = "ROUND"
-- What Shy.SetMinimapRim was given, for a theme with special buttons on a round map. nil for our round icons.
--   { disc, scale, out }     the theme's round buttons (Shy.MinimapDisc) around its ring. scale: their size. out: how
--                            far past the map's edge their middles are.
--   { row = true, plate }    a row like the strip's (Shy.MinimapStrip says where), growing to the left. plate: the art
--                            behind each button, { look, art, w, h, ends = { left, right } }.
local rim
local function InRow() return shape == "SQUARE" or (rim ~= nil and rim.row == true) end

-- The row of buttons, always as wide as the buttons shown. Its right end is `railGap` left of `railEnd` (from
-- Shy.MinimapStrip), or at the map's top right corner without one.
local rail = CreateFrame("Frame", nil, Minimap)
rail:SetSize(1, STRIP)
local railEnd, railGap = nil, GAP

local PlaceAll

-- Decides what's in the strip and what's folded.
-- "Gather addon buttons" folds every button without def.stay, and every `loose` piece. Then, while the rest is wider
-- than `room`, the lowest rank folds, and the newest one if two have the same. It always starts from everything shown,
-- so a tool comes back when it fits again.
-- Returns two booleans: whether a button changed, and whether a piece did.
local function Ladder()
	-- Nothing folds without Shy's button, because its menu is where folded tools go.
	local menu = (shape == "SQUARE" or rim ~= nil) and core.db.minimap
	local gathering = menu and core.db.gather ~= false
	local used, held = 0, 0
	for _, b in ipairs(buttons) do
		b.fold = gathering and not b.def.core and not b.def.stay
			or menu and rim ~= nil and shape == "ROUND" and Rank(b) == RANK.lock or false
		if not b.fold and b:IsShown() then used = used + GAP + (b.wide or STRIP) end
	end
	if used > 0 then used = used - GAP end
	for _, p in ipairs(pieces) do
		p.fold = p.on and menu and (p.menu or gathering and p.loose) or false
		if p.on and not p.fold then used = used + p.width end
	end
	short = false
	while menu and room and used > room do
		local low, rank
		for i = #buttons, 1, -1 do
			local b = buttons[i]
			if not b.def.core and not b.fold and b:IsShown() and (not rank or Rank(b) < rank) then low, rank = b, Rank(b) end
		end
		for i = #pieces, 1, -1 do
			local p = pieces[i]
			if p.on and not p.fold and (not rank or p.rank < rank) then low, rank = p, p.rank end
		end
		if not low then break end
		low.fold, short = true, true
		used = used - (low.def and GAP + (low.wide or STRIP) or low.width)
	end
	local ours, theirs = false, false
	for _, b in ipairs(buttons) do
		if b.folded ~= b.fold then b.folded, ours = b.fold, true end
		if b.folded and b:IsShown() then held = held + (b.unread or 0) end
	end
	local waiting = false
	for _, p in ipairs(pieces) do
		local fold = p.on and p.fold or false
		if p.folded ~= fold then p.folded, theirs = fold, true end
		waiting = waiting or (fold and p.alert == true)
	end
	-- Shy's button turns gold if a folded button has a count or a folded piece has an alert.
	for _, b in ipairs(buttons) do
		if b.def.core then b:SetAlert(held > 0 or waiting) end
	end
	return ours, theirs
end

-- Adds one of the game's tools (the calendar, tracking) to the strip, so it can fold like our buttons. The caller
-- keeps `on` and `width` current, calls Shy.MinimapFit, and then hides the tool if piece.folded is true.
--   local piece = Shy.MinimapPiece({
--       id = "calendar", rank = Shy.MINIMAP_RANK.calendar,
--       on = false,                              -- whether it's in use now
--       width = 0,                               -- its width in the strip, with its gap
--       loose = true,                            -- "Gather addon buttons" folds it
--       menu = true,                             -- always in the menu, never in the strip
--       alert = true,                            -- turns Shy's button gold while it's folded
--       -- Its row in the menu:
--       label = "Calendar",
--       sub = "a second line",                   -- or a function that returns it
--       icon = icon,                             -- a UI.Menu icon, or a function that returns one
--       detail = function() return "..." end,    -- dim text on the right
--       -- One of these for the click:
--       onClick = function() end,
--       secure = { ... },                        -- a SecureActionButton's attributes. With onClick too, both run.
--       dropdown = aGameDropdown,                -- shows that dropdown's rows as a submenu
--   })
function Shy.MinimapPiece(piece)
	piece.on, piece.width, piece.folded = piece.on or false, piece.width or 0, false
	pieces[#pieces + 1] = piece
	return piece
end

-- width: how much room our buttons and the pieces have together in the strip. nil for no limit.
-- Returns true if a piece folded or came back. The caller must then lay the strip out again.
function Shy.MinimapFit(width)
	room = width
	local ours, theirs = Ladder()
	if ours then PlaceAll() end
	return theirs
end

-- fn() returns a line to show under the menu's title, or nil. ShySkin shows the zone's whole name there when the strip
-- cuts it off.
function Shy.MinimapLead(fn)
	lead = fn
end

-- own: true if the tracking button is on the map itself. The menu then leaves it out.
function Shy.SetMinimapTracking(own)
	tracked = own == true
end

-- Sets the parent of the row and the buttons. In the strip that isn't the minimap, so they stay visible when the map is
-- folded.
local function Hang(holder)
	if rail:GetParent() ~= holder then rail:SetParent(holder) end
	for _, button in ipairs(buttons) do
		if button:GetParent() ~= holder then
			button:SetParent(holder)
			button:SetFrameStrata("MEDIUM")
			button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
			button.raised = false
		end
	end
end

-- A row on a round map can overlap it, so it goes above the pins.
local function Raise(button, up)
	if (button.raised or false) == up then return end
	button.raised = up
	button:SetFrameLevel(Minimap:GetFrameLevel() + (up and Shy.MINIMAP_LEVEL.over or 8))
end

local function PlaceRow()
	local to = railEnd or Minimap
	local holder = railEnd and railEnd:GetParent() or Minimap
	Hang(holder)
	local scale = to:GetEffectiveScale() / holder:GetEffectiveScale()
	rail:SetScale(scale)
	rail:ClearAllPoints()
	if railEnd then
		rail:SetPoint("RIGHT", railEnd, "LEFT", -railGap, 0)
	else
		rail:SetPoint("BOTTOMRIGHT", Minimap, "TOPRIGHT", 0, railGap)
	end
	for _, button in ipairs(buttons) do
		button:Dress(true, scale)
		Raise(button, shape ~= "SQUARE")
	end
	local _, theirs = Ladder()
	local x = 0
	-- On a round map the row grows from its right end.
	local side, way = "LEFT", 1
	if shape ~= "SQUARE" then side, way = "RIGHT", -1 end
	for _, button in ipairs(buttons) do
		if button.folded then
			button:ClearAllPoints()   -- a frame without a point isn't drawn and doesn't take the mouse
		elseif button:IsShown() then
			if x > 0 then x = x + GAP end
			button:ClearAllPoints()
			button:SetPoint(side, rail, side, x * way, 0)
			x = x + button:GetWidth()
		end
	end
	-- Not 0: other frames are anchored to its left edge.
	rail:SetWidth(math.max(x, 0.01))
	-- A piece folded or came back, so the strip has to be laid out again.
	if theirs then Shy:Fire("SHY_MINIMAP_FIT") end
end

function PlaceAll()
	if InRow() then
		PlaceRow()
	else
		Hang(Minimap)
		rail:SetWidth(0.01)
		rail:ClearAllPoints()
		local scale = rim and rim.scale or 1
		for _, button in ipairs(buttons) do button:Dress(false, scale) end
		local _, theirs = Ladder()   -- without a `rim` this unfolds everything
		if theirs then Shy:Fire("SHY_MINIMAP_FIT") end
		local reach = (Minimap:GetWidth() / 2 + (rim and rim.out or RING)) / scale
		for _, button in ipairs(buttons) do
			if button.folded then
				button:ClearAllPoints()
			elseif button.placed then
				-- Above the theme's ring art.
				local level = Minimap:GetFrameLevel() + (rim and Shy.MINIMAP_LEVEL.over or 8)
				if button:GetFrameLevel() ~= level then button:SetFrameLevel(level) end
				local angle = math.rad(button.def.getAngle())
				button:ClearAllPoints()
				button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * reach, math.sin(angle) * reach)
			end
		end
	end
	for _, button in ipairs(buttons) do
		if button.cover then button.cover:Fit() end
	end
end

-- to: "SQUARE" or "ROUND". Called by the addon that changes the minimap's shape.
function Shy.SetMinimapShape(to)
	shape = to
	PlaceAll()
end

function Shy.MinimapShape()
	return shape
end

-- to: a table as described at `rim` above, or nil. Call it again when the map's size changes. A `row` one must be set
-- before Shy.MinimapStrip, and only needs to be set once.
function Shy.SetMinimapRim(to)
	if to == nil and rim == nil or to ~= nil and to.row and to == rim then return end
	rim = to
	PlaceAll()
end

-- A theme's round minimap button: a dark circle, an icon, a ring around them, and a light for the mouse.
--   local disc = Shy.MinimapDisc(owner)
--   disc:Wear(art)          shows the art on `owner`, or hides it (nil). It comes from the look's metadata:
--                           { look, size, icon, ground = { art, w, h, x, y }, ring = ..., light = ... }
--                           size and icon: the size of the button and of its icon. x, y: from the button's middle.
--   disc:Light(on)
--   disc:Icon(file, size)   file: one of the look's pieces by name, or a texture, whose border is cut off
local Disc = {}
Disc.__index = Disc
Disc.CROP = 0.08   -- the border of a spell icon, as a share of its size
local DISC_LAYERS = { ground = { "BACKGROUND", 2 }, ring = { "OVERLAY", 1 }, light = { "OVERLAY", 2 } }
function Shy.MinimapDisc(owner)
	return setmetatable({ owner = owner }, Disc)
end
function Disc:Part(name)
	local t = self[name .. "Art"]
	if not t then
		local at = DISC_LAYERS[name]
		t = self.owner:CreateTexture(nil, at[1], nil, at[2])
		if name == "light" then
			t:SetBlendMode("ADD")
			t:Hide()
		end
		self[name .. "Art"] = t
	end
	return t
end
function Disc:Wear(art)
	if art == self.art then return end
	self.art = art
	for name in pairs(DISC_LAYERS) do
		local piece = art and art[name]
		if piece then
			local t = self:Part(name)
			UI.DressArt(t, art, piece.art)
			t:SetSize(piece.w, piece.h)
			t:ClearAllPoints()
			t:SetPoint("CENTER", piece.x or 0, piece.y or 0)
			t:SetShown(name ~= "light")
		elseif self[name .. "Art"] then
			self[name .. "Art"]:Hide()
		end
	end
	if self.picture then self.picture:SetShown(art ~= nil) end
end
function Disc:Light(on)
	if self.lightArt then self.lightArt:SetShown(on == true and self.art ~= nil) end
end
function Disc:Icon(file, size)
	local t = self.picture
	if not t then
		t = self.owner:CreateTexture(nil, "ARTWORK", nil, 1)
		t:SetPoint("CENTER")
		self.picture = t
	end
	if self.file ~= file then
		self.file = file
		if type(file) == "string" and self.art and Shy.UI.GamePiece(file, self.art.look) then
			UI.DressArt(t, self.art, file, false, false)
		else
			t:SetTexture(file)
			t:SetTexCoord(Disc.CROP, 1 - Disc.CROP, Disc.CROP, 1 - Disc.CROP)
		end
	end
	t:SetSize(size, size)
	t:SetShown(self.art ~= nil)
end

-- Returns the minimap's left, bottom, right, top in UIParent units, with the panel around it (HUD.SetHousing) if there
-- is one. nil if it can't be measured yet.
-- home: true for its default place, even if you moved it. Frames next to the map use that, so they don't move with it.
function Shy.MinimapRect(home)
	local cluster = MinimapCluster
	if not cluster then return nil end
	local frame = Shy.HUD.HousingOf(cluster) or cluster
	local l, b, r, t = UI.ScreenRect(frame, true)
	if not l then return nil end
	if home then
		local dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(cluster))
		l, b, r, t = l + dx, b + dy, r + dx, t + dy
	end
	return l, b, r, t
end

-- Puts the row of buttons `gap` left of `before`, a frame in the strip, with the same parent. nil when there's no strip.
-- Call it every time the strip is laid out. Returns the row's frame, for anchoring what goes left of it.
function Shy.MinimapStrip(before, gap)
	railEnd, railGap = before, gap or GAP
	PlaceAll()
	return rail
end

Minimap:HookScript("OnSizeChanged", function() PlaceAll() end)

-- Puts an invisible secure button (Shy.GameClick) over a button with def.secure. Its left click does the secure action, and
-- it passes every mouse event on to ours. A click from our code would taint the game's handler and whatever it creates.
-- The issue reporter's survey couldn't be sent then, for example. It can't move in combat.
local function Cover(button)
	local GameClick = Shy.GameClick
	if not GameClick then return end
	button.cover = GameClick.Dress(button, button.def.secure, { stay = true, drag = true,
		hidden = function(self) return self.folded end })
end

-- Moves the covers that couldn't move in combat.
local afterFight = CreateFrame("Frame")
afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
afterFight:SetScript("OnEvent", function() PlaceAll() end)
Minimap:HookScript("OnShow", function() PlaceAll() end)

--   local button = Shy.MinimapButton({
--       name = "ShyThingMinimapButton",          -- global frame name
--       icon = path,                             -- a round icon, for a round map, or function(button) returning one
--       glyph = path,                            -- a white 32 x 32 glyph, for the strip, or function(texture, size)
--       getAngle = function() return db.minimapAngle end,   -- degrees around a round map, 0 is right, 90 is up
--       setAngle = function(v) db.minimapAngle = v end,
--       onClick = function(self, mouseButton) end,
--       onEnter = function(self) end,
--       onLeave = function(self) end,
--       stay = true,                             -- "Gather addon buttons" doesn't fold it
--       rank = Shy.MINIMAP_RANK.lock,            -- when it folds (default: stay or loose)
--       -- Its row in the menu while it's folded. A click there calls onClick.
--       addon = T,                               -- uses the addon's icon and name
--       label = "Report a bug",                  -- or a function that returns it
--       menuIcon = icon,                         -- a UI.Menu icon, or a function that returns one. Default: the
--                                                -- addon's icon, or the glyph if that's a path.
--       detail = function() return "..." end,    -- dim text on the right. Default: its count.
--       listed = true,                           -- no row, because it's somewhere else in the menu
--       -- For a left click that presses one of the game's buttons: a SecureActionButton's attributes. It runs before
--       -- onClick.
--       secure = { type = "click", clickbutton = SomeGameButton },
--   })
--   button:Place()        -- call it once the saved angle is loaded
--   button:SetShown(...)  -- starts hidden
--   button:SetBadge(n)    -- a count, 0 for none
--   button:TipSide()      -- which side its tooltip goes on (opts.side)
function Shy.MinimapButton(def)
	local button = CreateFrame("Button", def.name, Minimap)
	button.def = def
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:Hide()

	-- For a round map: the icon, a halo that turns while the mouse is on it, and the badge.
	local halo = button:CreateTexture(nil, "BACKGROUND")
	halo:SetTexture(B.GLOW)
	halo:SetBlendMode("ADD")
	halo:SetSize(58, 58)
	halo:SetPoint("CENTER")
	halo:SetAlpha(0)

	local icon
	if type(def.icon) == "function" then
		icon = def.icon(button)
	else
		icon = button:CreateTexture(nil, "ARTWORK")
		Theme.Icon(icon, def.icon)
	end
	icon:SetSize(ICON, ICON)
	icon:SetPoint("CENTER")

	local anim = CreateFrame("Frame", nil, button)
	local rest = ICON   -- the icon's normal size (smaller in a theme's button)
	local target = { size = ICON, halo = 0 }
	local current = { size = ICON, halo = 0 }
	local spin = 0
	-- Hides itself when nothing moves anymore, which stops OnUpdate. Wake starts it again.
	anim:SetScript("OnUpdate", Shy.Clocked("minimap: a button's light", function(self, dt)
		local k = math.min(1, dt * 12)
		current.size = current.size + (target.size - current.size) * k
		current.halo = current.halo + (target.halo - current.halo) * k
		if target.halo == 0 and math.abs(target.size - current.size) < 0.01 and current.halo < 0.002 then
			current.size, current.halo = target.size, 0
			icon:SetSize(current.size, current.size)
			halo:SetAlpha(0)
			self:Hide()
			return
		end
		icon:SetSize(current.size, current.size)
		spin = spin + dt
		halo:SetAlpha(current.halo)
		halo:SetRotation(spin * 0.6)
		halo:SetVertexColor(B.Cycle(spin * 0.4))
	end))
	local function Wake()
		if not button.inStrip then anim:Show() end
	end

	local badge = CreateFrame("Frame", nil, button)
	badge:SetSize(15, 15)
	badge:SetPoint("TOPRIGHT", 3, 3)
	badge:SetFrameLevel(button:GetFrameLevel() + 2)
	badge.bg = badge:CreateTexture(nil, "BACKGROUND")
	badge.bg:SetAllPoints()
	Theme.Paint(badge.bg, UI.colors.alert)
	badge.text = UI.Text(badge, "", UI.TYPE.note, true, UI.colors.onAlert)
	badge.text:SetShadowColor(0, 0, 0, 0)
	Shy.Theme.Centre(badge.text, badge)
	badge:Hide()

	-- For the strip: the glyph and the count, on an invisible plate.
	local plate = CreateFrame("Frame", nil, button)
	plate:SetAllPoints()
	UI.Skin(plate, CLEAR, CLEAR)
	plate:Hide()
	-- shyHousing: regions that fade with the rest of the HUD's backgrounds.
	button.shyHousing = { plate.shyBg, plate.shyEdges[1], plate.shyEdges[2], plate.shyEdges[3], plate.shyEdges[4] }
	Shy.Skin.NewHome()
	local glyph = plate:CreateTexture(nil, "ARTWORK")
	if type(def.glyph) == "function" then def.glyph(glyph, GLYPH) else UI.Mipped(glyph, def.glyph) end
	glyph:SetSize(GLYPH, GLYPH)
	local count = UI.Text(plate, "", UI.TYPE.note, true, UI.colors.alert)
	count:SetPoint("LEFT", glyph, "RIGHT", COUNT_IN, 0)
	button.stripGlyph, button.stripWords = glyph, count
	-- Shows a theme's art behind the button (rim.plate), or hides it (nil).
	local backing
	local function Back(art, wide)
		if art and not backing then
			backing = UI.DressThree(plate, "BACKGROUND", 1)
			for _, t in ipairs({ backing.left, backing.run, backing.right }) do
				button.shyHousing[#button.shyHousing + 1] = t
			end
			Shy.Skin.NewHome()
		end
		if not backing then return end
		if art then
			backing:Wear(art, art.art, art.ends[1], art.ends[2])
			backing:Stand(plate, 0, 0, STRIP, STRIP / art.h)
			backing:SetWidth(wide)
		end
		backing:SetShown(art ~= nil)
	end
	-- The light behind the glyph while the mouse is on it.
	local shine = plate:CreateTexture(nil, "BORDER", nil, 7)
	shine:SetTexture(B.GLOW)
	shine:SetSize(STRIP * 2, STRIP * 2)
	shine:SetPoint("CENTER", glyph, "CENTER")
	shine:SetAlpha(0)

	local unread = 0
	local over, down = false, false
	local alert = false   -- SetAlert

	-- Colors and places the glyph for its current state.
	local function Ink()
		local gold = unread > 0 or alert
		UI.Tint(glyph, gold and UI.colors.alert or over and S.lit or S.glyph)
		glyph:SetAlpha(over and 1 or gold and 1 or REST)
		UI.Ink(count, unread > 0 and UI.colors.alert or UI.colors.text)
		UI.Tint(shine, S.lit)
		shine:SetAlpha(over and 0.35 or 0)
		glyph:ClearAllPoints()
		glyph:SetPoint("LEFT", plate, "LEFT", (STRIP - GLYPH) / 2 + (down and 1 or 0), down and -1 or 0)
	end

	-- strip: true for the strip's flat glyph, false for the round icon. scale: the button's scale. In the strip it makes
	-- its units the same as the strip's.
	function button:Dress(strip, scale)
		self.inStrip = strip
		self:SetScale(scale)
		plate:SetShown(strip)
		icon:SetShown(not strip)
		halo:SetShown(not strip)
		anim:SetShown(not strip)
		badge:SetShown(not strip and unread > 0)
		-- A theme's round button. Its icon doesn't grow for the mouse, because the disc has a light for that (`ringed`).
		local art = not strip and rim and rim.disc or nil
		if art and not self.disc then self.disc = Shy.MinimapDisc(self) end
		if self.disc then self.disc:Wear(art) end
		self.ringed = art ~= nil
		if strip then
			local say = unread > 0 and (unread > 9 and "9+" or tostring(unread)) or ""
			count:SetText(say)
			self.wide = say ~= "" and (STRIP - GLYPH) / 2 + GLYPH + COUNT_IN + count:GetStringWidth() + COUNT_END or STRIP
			self:SetSize(self.wide, STRIP)
			Back(shape ~= "SQUARE" and rim and rim.plate or nil, self.wide)
			Ink()
		else
			local side = art and art.icon or ICON
			if rest ~= side then
				rest = side
				target.size, target.halo, current.size = side, 0, side
				icon:SetSize(side, side)
			end
			side = art and art.size or SIZE
			self:SetSize(side, side)
		end
	end

	-- Turns the glyph gold, like a count does. Ladder uses it on Shy's button.
	function button:SetAlert(on)
		on = on == true
		if alert == on then return end
		alert = on
		Ink()
	end

	function button:SetBadge(n)
		unread = n
		self.unread = n
		badge.text:SetText(n > 9 and "9+" or n)
		badge:SetWidth(n > 9 and 21 or 15)
		PlaceAll()   -- a count makes a strip button wider, and the row with it
	end

	function button:Place()
		self.placed = true
		PlaceAll()
	end

	-- In the strip: toward the middle of the screen.
	function button:TipSide()
		if not self.inStrip then return "LEFT" end
		local _, y = self:GetCenter()
		if y and y * self:GetEffectiveScale() < UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2 then return "TOP" end
		return "BOTTOM"
	end

	buttons[#buttons + 1] = button
	button:HookScript("OnShow", PlaceAll)
	button:HookScript("OnHide", PlaceAll)

	local function FollowCursor(self)
		local mx, my = Minimap:GetCenter()
		local cx, cy = GetCursorPosition()
		local scale = Minimap:GetEffectiveScale()
		def.setAngle(math.deg(math.atan2(cy / scale - my, cx / scale - mx)))
		self:Place()
	end

	local function StopDrag(self)
		if not self.dragging then return end
		self.dragging = false
		self:SetScript("OnUpdate", nil)
		self:UnregisterEvent("GLOBAL_MOUSE_UP")
	end

	button:SetScript("OnDragStart", function(self)
		if InRow() then return end
		self.dragging = true
		def.onLeave(self)
		self:SetScript("OnUpdate", FollowCursor)
		-- The client doesn't always fire OnDragStop, so any mouse button going up ends the drag.
		self:RegisterEvent("GLOBAL_MOUSE_UP")
	end)
	button:SetScript("OnDragStop", StopDrag)
	button:SetScript("OnEvent", StopDrag)

	button:SetScript("OnClick", def.onClick)

	button:SetScript("OnEnter", function(self)
		if self.cover then self.cover:Fit() end   -- if the mouse reached this button, the cover isn't over it
		if not self.dragging then def.onEnter(self) end
		if self.ringed then self.disc:Light(true) else target.size, target.halo = ICON_HOVER, 0.85 end
		over = true
		Wake()
		Ink()
	end)
	button:SetScript("OnLeave", function(self)
		def.onLeave(self)
		target.size, target.halo = rest, 0
		if self.disc then self.disc:Light(false) end
		over, down = false, false
		Wake()
		Ink()
	end)
	button:SetScript("OnMouseDown", function(self)
		if not self.ringed then target.size = ICON_PRESSED end
		down = true
		Wake()
		Ink()
	end)
	button:SetScript("OnMouseUp", function(self)
		if not self.ringed then target.size = self:IsMouseOver() and ICON_HOVER or ICON end
		down = false
		Wake()
		Ink()
	end)

	if def.secure then Cover(button) end
	PlaceAll()
	return button
end

local button = Shy.MinimapButton({
	name = "ShyMinimapButton",
	core = true,
	icon = Shy.MEDIA .. "ShyRound",
	glyph = Shy.MEDIA .. "ShyGlyph",
	getAngle = function() return core.db.minimapAngle end,
	setAngle = function(v) core.db.minimapAngle = v end,
	onClick = function(self, mouseButton)
		if mouseButton == "RightButton" then OpenMenu(self) else OpenHub() end
	end,
	onEnter = function(self) ShowTip(self, self:TipSide(), true) end,
	onLeave = HideTip,
})

local VOLUME_STEP = 0.05
button:EnableMouseWheel(true)
button:SetScript("OnMouseWheel", function(self, delta)
	local steps = 1 / VOLUME_STEP
	local to = math.max(0, math.min(1, math.floor((Volume() + delta * VOLUME_STEP) * steps + 0.5) / steps))
	C_CVar.SetCVar(VOLUME, tostring(to))
	ShowTip(self, self:TipSide(), true)
end)

-- Other addons' buttons
--
-- With "Gather addon buttons" on (ShyCoreDB.gather, nil counts as on), other addons' minimap buttons move to a hidden
-- frame (`attic`) and are listed in the Shy button's menu. Turning it off puts them back.
-- Theirs decides what counts as one: a named Button that takes clicks, is neither forbidden nor protected, has the size
-- of a button, and isn't Blizzard's or ours. It must also have the ring most minimap buttons use, or come from an addon
-- and be draggable, which a map pin isn't.
local RING_FILE = "Interface\\Minimap\\MiniMap-TrackingBorder"
local SMALLEST, LARGEST = 16, 48   -- pins are smaller, panels are bigger
local attic = CreateFrame("Frame", nil, UIParent)
attic:Hide()
local ringProbe = attic:CreateTexture()
ringProbe:SetTexture(RING_FILE)
-- taken: frame -> where it was, { parent, strata, level }. gathered: the same frames as a list.
local taken, gathered = {}, {}
local owed = false               -- run Gather after combat

local function Gathering()
	return core.db.minimap and core.db.gather ~= false
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

-- The folder of the addon that made a frame, or nil if the game doesn't say.
local function Folder(frame)
	local where = Plain(frame:GetSourceLocation())
	return type(where) == "string" and where:match("[Aa]dd[Oo]ns[/\\]([^/\\]+)") or nil
end

local function IsRing(file)
	file = Plain(file)
	if type(file) == "number" then
		local ring = Plain(ringProbe:GetTextureFileID())
		return type(ring) == "number" and ring > 0 and file == ring
	end
	return type(file) == "string" and (file:gsub("/", "\\")):lower() == RING_FILE:lower()
end

local function WearsRing(frame)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:GetObjectType() == "Texture" and IsRing(region:GetTexture()) then return true end
	end
	return false
end

local function Ours(frame)
	for _, mine in ipairs(buttons) do
		if mine == frame then return true end
	end
	return false
end

local function Theirs(frame)
	if frame:IsForbidden() or frame:IsProtected() or frame:GetObjectType() ~= "Button" then return false end
	local name = Plain(frame:GetName())
	if type(name) ~= "string" or name:find("^Shy") or Ours(frame) then return false end
	local w, h = Plain(frame:GetWidth()), Plain(frame:GetHeight())
	if not (w and h) or w < SMALLEST or w > LARGEST or h < SMALLEST or h > LARGEST then return false end
	if not (frame:GetScript("OnClick") or frame:GetScript("OnMouseUp")) then return false end
	local folder = Folder(frame)
	if folder and (folder:find("^Blizzard_") or folder:find("^Shy")) then return false end
	if WearsRing(frame) then return true end
	return folder ~= nil and frame:GetScript("OnDragStart") ~= nil
end

local function Take(frame)
	if not taken[frame] then
		taken[frame] = { parent = frame:GetParent(), strata = frame:GetFrameStrata(), level = frame:GetFrameLevel() }
		gathered[#gathered + 1] = frame
	end
	frame:SetParent(attic)
end

local function Gather()
	if InCombatLockdown() then
		owed = true
		return
	end
	owed = false
	if not Gathering() then
		for _, frame in ipairs(gathered) do
			local was = taken[frame]
			if frame:GetParent() == attic then
				frame:SetParent(was.parent)
				frame:SetFrameStrata(was.strata)
				frame:SetFrameLevel(was.level)
			end
		end
		wipe(taken)
		wipe(gathered)
		return
	end
	for _, holder in ipairs({ Minimap, MinimapBackdrop }) do
		for _, frame in ipairs({ holder:GetChildren() }) do
			-- If its addon put it back on the map, it's taken again.
			local ok, theirs = true, taken[frame] ~= nil
			if not theirs then ok, theirs = pcall(Theirs, frame) end
			if ok and theirs then Take(frame) end
		end
	end
end

-- Removes color codes and inline icons.
local function Strip(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

-- The button's name for the menu: its data object's label, or its addon's title, or its frame's name without the prefix
-- a library adds (up to the last underscore) and without "MinimapButton".
local function Called(frame)
	local data = frame.dataObject
	local label = type(data) == "table" and Plain(data.label)
	if type(label) == "string" and Strip(label) ~= "" then return Strip(label) end
	local folder = Folder(frame)
	local title = folder and Plain(C_AddOns.GetAddOnTitle(folder))
	if type(title) == "string" and Strip(title) ~= "" then return Strip(title) end
	local name = frame:GetName()
	local short = name:gsub("^.*_", ""):gsub("[Mm]ini[Mm]ap[Bb]utton$", ""):gsub("[Mm]ini[Mm]ap$", ""):gsub("[Bb]utton$", "")
	return short ~= "" and short or name
end

-- Its icon for the menu: frame.icon, or else its first ARTWORK texture that isn't the ring. nil if there's none.
local function Picture(frame)
	local icon = frame.icon
	if not (type(icon) == "table" and icon.GetObjectType and icon:GetObjectType() == "Texture") then
		icon = nil
		for _, region in ipairs({ frame:GetRegions() }) do
			if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "ARTWORK" and not IsRing(region:GetTexture()) then
				icon = region
				break
			end
		end
	end
	if not icon then return nil end
	local atlas = Plain(icon:GetAtlas())
	if type(atlas) == "string" and atlas ~= "" then return { { atlas = atlas } } end
	local file = Plain(icon:GetTexture())
	if file == nil or file == 0 or file == "" then return nil end
	local left, top, _, bottom, right = icon:GetTexCoord()
	if Plain(left) and Plain(top) and Plain(bottom) and Plain(right) and right > left and bottom > top then
		return { { file, coords = { left, right, top, bottom } } }
	end
	return { file }
end

local function Press(frame, mouseButton)
	if frame:GetScript("OnClick") then
		frame:Click(mouseButton)
	else
		frame:GetScript("OnMouseUp")(frame, mouseButton, true)
	end
end

-- Up to INLINE of them are rows in the menu. More go in a submenu, so the menu stays short.
-- then_: Shy.WriteMenu's Then.
local INLINE = 2
function WriteGathered(root, then_)
	Gather()
	local list = {}
	for _, frame in ipairs(gathered) do
		if frame:IsShown() then
			local ok, name = pcall(Called, frame)
			list[#list + 1] = { frame = frame, name = ok and name or "?" }
		end
	end
	if #list == 0 then return end
	table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
	if #list > INLINE then
		root = root:CreateButton("Other addons")
		root:SetIcon(UI.MenuGlyph("window"))
		root:SetValue(tostring(#list))
	else
		root:CreateSection("Other addons")
	end
	for _, row in ipairs(list) do
		local entry = root:CreateButton(row.name, then_(function(_, _, mouseButton)
			local ok, err = pcall(Press, row.frame, mouseButton)
			if not ok then geterrorhandler()(err) end
		end))
		entry:SetRightClick()
		local ok, picture = pcall(Picture, row.frame)
		entry:SetIcon(ok and picture or UI.MenuGlyph("window"))
	end
end

-- Returns a copy of the list.
function Shy.GatheredButtons()
	local out = {}
	for i, frame in ipairs(gathered) do out[i] = frame end
	return out
end

-- Addons create their buttons when they load, at login, or a few seconds later (see OnLogin).
local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_REGEN_ENABLED")
watch:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" and not owed then return end
	C_Timer.After(0, Gather)
end)

function Shy.UpdateMinimapButton()
	button:Place()
	button:SetShown(core.db.minimap)
	Gather()
end

function core:OnLogin()
	Shy.UpdateMinimapButton()
	C_Timer.After(2, Gather)
	C_Timer.After(10, Gather)
end
