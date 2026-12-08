-- The core's minimap button and addon compartment entry (click: the hub; right-click: a menu of
-- every addon), and Shy.MinimapButton for addons that need a button of their own.
-- On a round map a button is a round icon on the rim. On a square map nothing of ours stands on
-- the map: the buttons are flat ones in a row in the map's title strip.
-- The strip holds what it has room for (the ladder, below): the rest are rows of the core button's menu.

local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local S = Shy.Skin.colors
local core = Shy.core
local WriteGathered   -- the menu's rows for other addons' buttons ("Other addons' buttons", below)
local buttons = {}    -- the family's buttons, in the order made (Shy.MinimapButton, below)
local pieces = {}     -- the strip owner's own tools on the ladder (Shy.MinimapPiece, below)
local tracked = false -- tracking has a place of its own on the map (Shy.SetMinimapTracking): not a row of the menu
local room            -- how wide the strip's tools may stand together (Shy.MinimapFit); nil: as wide as they are
local short = false   -- the ladder folded a tool for want of room
local lead            -- gives the menu its first line (Shy.MinimapLead)

-- The ladder. A strip short of room keeps the zone's name and the time whole: its tools give way, the lowest rank
-- first, and each is a row of the menu until there is room again. The family's own button never folds: it holds the
-- menu. A button's rank is def.rank, else `stay` for one made to stay and `loose` for the rest.
Shy.MINIMAP_RANK = {
	lock = 1,       -- set once and left: the first to go
	loose = 2,      -- a button with no place of its own (the launch, the bug reporter)
	tracking = 3,   -- the game's tracking button
	calendar = 4,   -- the game's calendar
	stay = 5,       -- quick access (the group's button, with its count): the last to go
	mail = 6,       -- mail waiting with the map folded: never in the strip, first in the menu
}
local RANK = Shy.MINIMAP_RANK

-- Frame levels over the minimap. Pins take the first `pins`; what stands on the map for you to use (the zoom, the
-- dials, the letter, the foot's words) stands at `over`, above every pin.
Shy.MINIMAP_LEVEL = { pins = 20, over = 24 }

local function OpenHub()
	Shy.Hub.Open()
end

local function Rank(button)
	return button.def.rank or (button.def.stay and RANK.stay or RANK.loose)
end

-- A row's picture: a UI.Menu icon, or what gives one.
local function Icon(icon)
	if type(icon) == "function" then return icon() end
	return icon
end

-- A folded button's row: its words, its glyph, what it says now, its click (either mouse button).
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

-- A folded piece's row: a game dropdown's rows as a submenu of ours, else its click.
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
			-- (A secure row waits for the fight's end.)
			if not p.onClick and InCombatLockdown() then entry:SetEnabled(false) end
		end
	end
	local sub = Icon(p.sub)   -- (words, or what gives them)
	if sub then entry:SetSub(sub) end
	local icon = Icon(p.icon)
	if icon then entry:SetIcon(icon) end
	local said = p.detail and p.detail()
	if said then entry:SetDetail(said) end
end

-- The screen's lock (Lock.lua) as a row: what a click does, the padlock and a word for how it is now.
local function WriteLock(root, Then)
	local locked = Shy.HUD.Locked()
	local entry = root:CreateButton(locked and "Unlock the screen" or "Lock the screen", Then(function() Shy.HUD.SetLocked(not locked) end))
	entry:SetIcon({ locked and Shy.Skin.GLYPH.locked or Shy.Skin.GLYPH.unlocked, UI.colors.dim })
	entry:SetDetail(locked and "Locked" or "Unlocked")
end

-- What the strip isn't showing, as rows under "Minimap": the tools that stay longest first. Returns the folded
-- buttons by the addon whose row carries their count, and whether the lock is among the rows.
local function WriteFolded(root, Then, done)
	local byAddon, list, locked = {}, {}, false
	for _, b in ipairs(buttons) do
		if b.folded and not b.def.core and b:IsShown() then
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
	root:CreateDivider()
	root:CreateSection("Minimap")
	for _, row in ipairs(list) do
		if row.piece then
			WritePiece(root, row.piece, Then, done)
		elseif row.button.def.listed then
			WriteLock(root, Then)
			locked = true
		else
			WriteButton(root, row.button, Then, done)
		end
	end
	return byAddon, locked
end

-- The one menu's width: room for a row's words and what stands at its right, never squeezed to its button.
Shy.MENU_WIDTH = 270

-- The one menu: where you change things first (settings, the theme, setup), then the minimap's own (the tools its
-- strip isn't showing, each with how it is now, then other addons' buttons), then what there is to read (your
-- addons, what's new), then the family's tools (the task manager with the errors new since it was last read, Edit
-- Mode, the lock while the strip shows it), then the addons.
-- Shy.WriteMenu(root, done) writes it into a menu writer's root (the game menu's Shy button opens it
-- too); done(), if given, runs after an entry has done its work.
function Shy.WriteMenu(root, done)
	local function Then(fn)
		if not done then return fn end
		return function(...)
			fn(...)
			done()
		end
	end
	-- Settings first: what you come to this menu for most. The theme and setup under it.
	root:CreateButton("Settings", Then(function() Shy.Hub.Open("settings") end)):SetIcon(UI.MenuGlyph("options"))
	if Shy.Setup then
		root:CreateButton("Change theme", Then(function() Shy.Hub.Open("theme") end)):SetIcon({ Shy.Skin.GLYPH.star, UI.colors.dim })
		-- (Until you're set up every row here opens the walk: this one says so. After, the window is the way.)
		if not Shy.Setup.Done() then
			root:CreateButton("Set up", Then(function() Shy.Setup.Start() end)):SetIcon({ Theme.MarkArt(Shy.MEDIA .. "SetupMark", UI.MENU_ROW.icon) })
		end
	end
	-- The minimap's own: the tools its strip isn't showing, then other addons' buttons.
	local byAddon, lockAbove = WriteFolded(root, Then, done)
	WriteGathered(root, Then)
	root:CreateDivider()
	-- The family at a glance: every addon, what each does, which are on.
	root:CreateButton(Shy.Brand.FAMILY .. " addons", Then(function() Shy.Hub.Open("parts") end)):SetIcon({ Theme.MarkArt(Shy.core.mark, UI.MENU_ROW.icon) })
	-- What's new again, told or not.
	if Shy.News then
		root:CreateButton("What's new", Then(function() Shy.News.Open(true) end)):SetIcon(UI.MenuGlyph("info"))
	end
	-- The addons Shy does, while there are any: how many are still on and not kept, beside it.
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
	root:CreateDivider()
	-- (ShyMonitor loads as it is first asked for.)
	local fresh = Shy.Errors and Shy.Errors.Fresh() or 0
	local monitor = root:CreateButton("Task manager", Then(function() Shy.Monitor() end))
	monitor:SetIcon({ Theme.MarkArt("Interface\\AddOns\\ShyMonitor\\Media\\ShyMonitorMark", UI.MENU_ROW.icon) })
	if fresh > 0 then monitor:SetDetail(Shy.UI.Wrap(Shy.UI.colors.alert, fresh == 1 and "1 error" or (fresh .. " errors"))) end
	-- Edit Mode, dressed as Shy's layout editor, opens from a secure row.
	local layout = root:CreateButton("Edit Mode")
	layout:SetIcon({ Theme.MarkArt(Shy.MEDIA .. "LayoutMark", UI.MENU_ROW.icon) })
	layout:SetSecure({ type = "macro", macrotext = SLASH_EDITMODE1 }, done)
	-- The screen's lock, beside Edit Mode while the strip shows its button.
	if not lockAbove then WriteLock(root, Then) end

	-- The addons with something to open, under their categories, by name (as the /shy window lists them).
	root:CreateDivider()
	-- (One turned off with no reload has nothing to open: it is left out until it is on again.)
	for _, group in ipairs(Shy.Listed(function(a) return (Shy.Settings.told[a.suffix] or a.OpenWindow) and not Shy.Asleep(a) end)) do
		root:CreateTitle(group.title)
		for _, a in ipairs(group.addons) do
			local entry = root:CreateButton(a.suffix, Then(function()
				if a.OpenWindow then a:OpenWindow() else a:OpenOptions() end
			end))
			entry:SetIcon({ Theme.MarkArt(a.mark, UI.MENU_ROW.icon) })
			local folded = byAddon[a]
			if folded and (folded.unread or 0) > 0 then entry:SetDetail(Shy.UI.Wrap(Shy.UI.colors.alert, tostring(folded.unread) .. " new")) end
		end
	end
	-- Last: the way back to the game's own UI.
	if Shy.Leave then
		root:CreateDivider()
		root:CreateButton("Back to the game's UI", Then(function() Shy.Leave.Open() end)):SetIcon(UI.MenuGlyph("reset"))
	end
end

-- From the map's button it leads with what the strip's owner says (the zone's whole name while the strip cuts it).
local function OpenMenu(owner)
	Shy.UI.ContextMenu(owner, function(root)
		local said = owner and lead and lead()
		if said then root:CreateTitle(said) end
		Shy.WriteMenu(root)
	end, { width = Shy.MENU_WIDTH })
end

-- The game's master volume, 0 to 1, and what the hover says of it.
local VOLUME = "Sound_MasterVolume"
local function Volume()
	return tonumber(C_CVar.GetCVar(VOLUME)) or 1
end

local function Loudness()
	if C_CVar.GetCVar("Sound_EnableAllSound") == "0" then return "Sound off" end
	return ("Volume %d%%"):format(math.floor(Volume() * 100 + 0.5))
end

-- The hover of the core's button and of its entry in the game's addon menu: what a click does, said
-- at once, close to the mouse. The list of addons is the right click's menu: listed in a hover it
-- looked like something to click, and was gone before the mouse reached it.
-- The button on the map (`draggable`) also takes the mouse wheel: its note is the volume then.
local function ShowTip(owner, side, draggable)
	local n = 0
	for _, a in ipairs(Shy.order) do
		if not a.internal and not Shy.Asleep(a) then n = n + 1 end
	end
	local menu = "Right-click lists your addons."
	if short then
		menu = "Right-click: the tools with no room here, your addons, the task manager."
	elseif Shy.MinimapShape() == "SQUARE" then
		menu = "Right-click: your addons, the task manager."
		for _, p in ipairs(pieces) do
			if p.folded and p.id == "tracking" and not tracked then menu = "Right-click: tracking, your addons, the task manager." end
		end
	end
	-- (What waits for you in the menu is said first.)
	for _, p in ipairs(pieces) do
		if p.folded and p.alert then menu = p.label .. ". " .. menu end
	end
	UI.Tip(owner, Shy.Brand.FAMILY, draggable and ("Click opens /shy. " .. menu .. " The mouse wheel sets the volume.")
		or ("Click opens /shy. " .. menu), {
		side = side,
		note = draggable and Loudness() or (n == 1 and "1 addon" or (n .. " addons")),
		-- In the square map's strip the buttons are a fixed row: nothing to drag.
		hints = draggable and Shy.MinimapShape() == "ROUND" and { { "left", "Drag" } } or nil,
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

local SIZE, ICON, ICON_HOVER, ICON_PRESSED = 31, 27, 31, 24   -- on the rim

-- Round minimap: each button on the ring at its saved angle.
local RING = 5                        -- button center, this far past the round map's rim
-- Square minimap: a row in the map's title strip, in creation order, each button a flat plate like
-- the strip's own (tracking, the calendar) with the addon's glyph on it. A button with a count is
-- wider: glyph and number in gold.
local STRIP, GLYPH, GAP = 16, 12, 2   -- a strip button's side; its glyph; between two buttons
local REST = 0.62                     -- a strip glyph's opacity at rest
local CLEAR = { 0, 0, 0, 0 }
local COUNT_IN, COUNT_END = 2, 4      -- a count: this far past the glyph; the plate's end past it
local LIGHT, LIGHT_PEAK = 1.2, 0.7    -- Light(): seconds it takes, up and down; its brightest
local shape = "ROUND"

-- The row: a frame as wide as the buttons showing, in the strip's own units whatever size the map is
-- set to. It ends `gap` before the frame the strip's owner names (Shy.MinimapStrip); with none named
-- it stands over the map's top right corner.
local rail = CreateFrame("Frame", nil, Minimap)
rail:SetSize(1, STRIP)
local railEnd, railGap = nil, GAP

local PlaceAll

-- Who stands in the strip and who is a row of the menu. With "Gather addon buttons" on, every button not made to
-- `stay` folds (a piece that is `loose` too). Then, short of the room the strip's owner gives (Shy.MinimapFit), the
-- lowest rank still standing folds, again and again until the rest fits: among equals, the one made last. Each
-- pass starts from everyone standing, so a tool comes back as soon as it fits.
-- Returns whether a button's place changed, and whether one of the owner's pieces did.
local function Ladder()
	-- (Only while the family's own button is there to hold what folds.)
	local menu = shape == "SQUARE" and core.db.minimap
	local gathering = menu and core.db.gather ~= false
	local used, held = 0, 0
	for _, b in ipairs(buttons) do
		b.fold = gathering and not b.def.core and not b.def.stay or false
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
	-- (A count or a piece that says something waits, folded away, shows on the button that holds the menu: its
	-- glyph in gold.)
	for _, b in ipairs(buttons) do
		if b.def.core then b:SetAlert(held > 0 or waiting) end
	end
	return ours, theirs
end

-- A tool of the strip owner's own (the game's calendar, its tracking button) takes its turn on the ladder with the
-- family's buttons. The owner says when it has a place and how wide, then asks (Shy.MinimapFit) and reads `folded`.
--   local piece = Shy.MinimapPiece({
--       id = "calendar", rank = Shy.MINIMAP_RANK.calendar,
--       on = false, width = 0,                   -- it has a place in the strip; the room it takes there, its gap too
--       loose = true,                            -- folds with "Gather addon buttons" on, as a button not made to stay
--       menu = true,                             -- or: always a row of the menu while it is on, never in the strip
--       alert = true,                            -- folded, it turns the family's button gold: something waits
--       -- Its row in the menu while folded:
--       label = "Calendar", sub = "a second line",   -- (sub: or a function giving it)
--       icon = icon,                             -- a UI.Menu icon, or a function giving one
--       detail = function() return "..." end,    -- dim words at the row's right
--       secure = { ... },                        -- a click the game must make itself (a SecureActionButton's attributes)
--       onClick = function() end,                -- else its click
--       dropdown = aGameDropdown,                -- or: that dropdown's rows, as a submenu
--   })
--   piece.folded                                 -- it is a row of the menu, not in the strip
function Shy.MinimapPiece(piece)
	piece.on, piece.width, piece.folded = piece.on or false, piece.width or 0, false
	pieces[#pieces + 1] = piece
	return piece
end

-- Whoever lays out the square map's strip says how wide its tools may stand together: the family's row and the
-- owner's own pieces, all but the zone's name, the time and what never gives way. nil: as wide as they are.
-- Returns true when one of the owner's pieces changed places: the owner lays the strip out again.
function Shy.MinimapFit(width)
	room = width
	local ours, theirs = Ladder()
	if ours then PlaceAll() end
	return theirs
end

-- Whoever lays the strip out may give the menu a first line: fn() returns it, or nil for none.
function Shy.MinimapLead(fn)
	lead = fn
end

-- Whoever dresses the map says tracking has a place of its own on it: the menu then leaves it out.
function Shy.SetMinimapTracking(own)
	tracked = own == true
end

-- What the row and its buttons hang from: what the strip's owner stands them beside, so a map folded away (hidden)
-- leaves its strip standing; the map itself on its rim.
local function Hang(holder)
	if rail:GetParent() ~= holder then rail:SetParent(holder) end
	for _, button in ipairs(buttons) do
		if button:GetParent() ~= holder then
			button:SetParent(holder)
			button:SetFrameStrata("MEDIUM")
			button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
		end
	end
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
	for _, button in ipairs(buttons) do button:Dress(true, scale) end
	local _, theirs = Ladder()
	local x = 0
	for _, button in ipairs(buttons) do
		if button.folded then
			button:ClearAllPoints()   -- (nowhere: a frame with no point is not drawn and takes no mouse)
		elseif button:IsShown() then
			if x > 0 then x = x + GAP end
			button:ClearAllPoints()
			button:SetPoint("LEFT", rail, "LEFT", x, 0)
			x = x + button:GetWidth()
		end
	end
	-- Never nothing wide: what ends at the row's left edge keeps a place to end at.
	rail:SetWidth(math.max(x, 0.01))
	-- (A button's count or showing moved one of the owner's pieces on the ladder: the owner lays the strip out again.)
	if theirs then Shy:Fire("SHY_MINIMAP_FIT") end
end

function PlaceAll()
	if shape == "SQUARE" then
		PlaceRow()
	else
		Hang(Minimap)
		for _, button in ipairs(buttons) do button:Dress(false, 1) end
		local _, theirs = Ladder()   -- (on the rim nothing folds)
		if theirs then Shy:Fire("SHY_MINIMAP_FIT") end
		for _, button in ipairs(buttons) do
			if button.placed then
				local angle = math.rad(button.def.getAngle())
				local reach = Minimap:GetWidth() / 2 + RING
				button:ClearAllPoints()
				button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * reach, math.sin(angle) * reach)
			end
		end
	end
	for _, button in ipairs(buttons) do
		if button.cover then button.cover:Fit() end
	end
end

-- Called by whichever addon reshapes the minimap: "SQUARE", or "ROUND" to hand it back.
function Shy.SetMinimapShape(to)
	shape = to
	PlaceAll()
end

function Shy.MinimapShape()
	return shape
end

-- The minimap as you see it: the panel an addon draws round it (HUD.SetHousing) while it shows, else the game's
-- cluster. Left, bottom, right, top in UIParent units; nil while it can't be measured. With `home`: where it stands
-- at its home, wherever you moved it. What stands by the map goes by that, so moving the map moves only the map.
function Shy.MinimapRect(home)
	local cluster = MinimapCluster
	if not cluster then return nil end
	local frame = Shy.HUD.HousingOf(cluster) or cluster
	local l, b, w, h = frame:GetScaledRect()
	if not (l and b and w and h) or issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local originX, originY = UIParent:GetScaledRect()
	if not (originX and originY) then return nil end
	local scale = UIParent:GetEffectiveScale()
	l, b = (l - originX) / scale, (b - originY) / scale
	if home then
		local dx, dy = Shy.HUD.HomeShift(Shy.HUD.Adopted(cluster))
		l, b = l + dx, b + dy
	end
	return l, b, l + w / scale, b + h / scale
end

-- Called by whoever lays out the square map's title strip, each time it does: the row of buttons
-- ends `gap` left of `before`, a frame standing in the strip (none: the strip is gone), and hangs
-- from what `before` hangs from. Returns the row's frame, as wide as the buttons showing: what
-- stands left of them ends at its left edge.
function Shy.MinimapStrip(before, gap)
	railEnd, railGap = before, gap or GAP
	PlaceAll()
	return rail
end

Minimap:HookScript("OnSizeChanged", function() PlaceAll() end)

-- A button with def.secure is covered by the game's click (Shy.GameClick, standing): its left click does the
-- secure action, and hover, press, drag and every click are passed on to the button under it. A click from
-- addon code would run the game's handler in our taint, and what it builds would stay tainted (the issue
-- reporter's survey then can't send). The cover follows the button out of a fight and stays put in one.
local function Cover(button)
	local GameClick = Shy.GameClick
	if not GameClick then return end
	button.cover = GameClick.Dress(button, button.def.secure, { stay = true, drag = true,
		hidden = function(self) return self.folded end })
end

-- A fight's end: every cover to where its button now is.
local afterFight = CreateFrame("Frame")
afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
afterFight:SetScript("OnEvent", function() PlaceAll() end)
Minimap:HookScript("OnShow", function() PlaceAll() end)

--   local button = Shy.MinimapButton({
--       name = "ShyThingMinimapButton",          -- global frame name
--       icon = path,                             -- a round icon, for the round map's rim
--                                                -- (or function(button) returning a frame of the caller's: the round face)
--       glyph = path,                            -- a flat white glyph (32 x 32), for the square map's strip
--                                                -- (or function(texture, size) that puts one on the texture)
--       getAngle = function() return db.minimapAngle end,   -- degrees around the round minimap
--       setAngle = function(v) db.minimapAngle = v end,
--       onClick = function(self, mouseButton) end,
--       onEnter = function(self) end,
--       onLeave = function(self) end,
--       -- In the square map's strip the button folds into the core's menu as a row (its click is the row's,
--       -- either mouse button) with "Gather addon buttons" on, or while the strip is short of room (the ladder):
--       addon = T,                               -- the row wears the addon's mark and name
--       label = "Report a bug",                  -- or function() -> the row's words (no addon)
--       menuIcon = icon,                         -- the row's picture (a UI.Menu icon, or a function giving one);
--                                                -- without one: the addon's mark, else the glyph's file
--       detail = function() return "..." end,    -- dim words at the row's right (none: its count)
--       stay = true,                             -- quick access: gathering leaves it its place in the strip
--       rank = Shy.MINIMAP_RANK.lock,            -- its turn on the ladder (none: `stay` or `loose`)
--       -- A left click that must run in the game's own hands (pressing one of the game's buttons):
--       -- a SecureActionButton's attributes, done before onClick is told of the click.
--       secure = { type = "click", clickbutton = SomeGameButton },
--   })
--   button:Place()        -- after the saved angle is known
--   button:SetShown(...)  -- starts hidden
--   button:SetBadge(n)    -- a count: on the corner of a round button, beside the glyph in the strip; 0 hides it
--   button:SetTint(color) -- the glyph's color at rest in the strip (a palette table); nil: steel
--   button:Light(color)   -- lights up once, as something comes into play
--   button:TipSide()      -- for its hover's opts.side: under the button in the strip, left of it on the rim
function Shy.MinimapButton(def)
	local button = CreateFrame("Button", def.name, Minimap)
	button.def = def
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:Hide()

	-- On the rim: the round icon, a turning halo under it on hover, the count on its corner.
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

	-- Light(): when it lit up, and in what color.
	local litAt, litColor

	local anim = CreateFrame("Frame", nil, button)
	local target = { size = ICON, halo = 0 }
	local current = { size = ICON, halo = 0 }
	local spin = 0
	-- (At rest, its icon at size and its halo out, it stops: Wake starts it as anything changes.)
	anim:SetScript("OnUpdate", Shy.Clocked("minimap: a button's light", function(self, dt)
		local k = math.min(1, dt * 12)
		current.size = current.size + (target.size - current.size) * k
		current.halo = current.halo + (target.halo - current.halo) * k
		if not litAt and target.halo == 0 and math.abs(target.size - current.size) < 0.01 and current.halo < 0.002 then
			current.size, current.halo = target.size, 0
			icon:SetSize(current.size, current.size)
			halo:SetAlpha(0)
			self:Hide()
			return
		end
		icon:SetSize(current.size, current.size)
		spin = spin + dt
		local light = 0
		if litAt then
			local t = (GetTime() - litAt) / LIGHT
			if t >= 1 then litAt = nil else light = LIGHT_PEAK * math.sin(t * math.pi) end
		end
		halo:SetAlpha(math.max(current.halo, light))
		halo:SetRotation(spin * 0.6)
		if light > current.halo then
			UI.Tint(halo, litColor)
		else
			halo:SetVertexColor(B.Cycle(spin * 0.4))
		end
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
	badge.text:SetShadowColor(0, 0, 0, 0)   -- no shadow under dark text on gold
	Shy.Theme.Centre(badge.text, badge)
	badge:Hide()

	-- In the strip: the glyph bare on the header, the count after it. No plate: it rests quiet and
	-- lights up under the mouse.
	local plate = CreateFrame("Frame", nil, button)
	plate:SetAllPoints()
	UI.Skin(plate, CLEAR, CLEAR)
	plate:Hide()
	-- The plate is housing: it fades with the HUD, as the strip's own plates do.
	button.shyHousing = { plate.shyBg, plate.shyEdges[1], plate.shyEdges[2], plate.shyEdges[3], plate.shyEdges[4] }
	Shy.Skin.NewHome()
	local glyph = plate:CreateTexture(nil, "ARTWORK")
	if type(def.glyph) == "function" then def.glyph(glyph, GLYPH) else UI.Mipped(glyph, def.glyph) end
	glyph:SetSize(GLYPH, GLYPH)
	local count = UI.Text(plate, "", UI.TYPE.note, true, UI.colors.alert)
	count:SetPoint("LEFT", glyph, "RIGHT", COUNT_IN, 0)
	button.stripGlyph, button.stripWords = glyph, count
	-- Light():a soft light behind the glyph, up and down once.
	local shine = plate:CreateTexture(nil, "BORDER", nil, 7)
	shine:SetTexture(B.GLOW)
	shine:SetSize(STRIP * 2, STRIP * 2)
	shine:SetPoint("CENTER", glyph, "CENTER")
	shine:SetAlpha(0)

	local unread = 0
	local tint
	local over, down = false, false
	local alert = false   -- SetAlert: gold as with a count

	-- The glyph as it is now: quiet at rest, gold while there is a count, lit under the mouse with a
	-- soft light behind it, a step down while pressed.
	local function Ink()
		local gold = unread > 0 or alert
		UI.Tint(glyph, gold and UI.colors.alert or over and S.lit or tint or S.glyph)
		glyph:SetAlpha(over and 1 or gold and 1 or REST)
		UI.Ink(count, unread > 0 and UI.colors.alert or tint or UI.colors.text)
		if not litAt then
			UI.Tint(shine, S.lit)
			shine:SetAlpha(over and 0.35 or 0)
		end
		glyph:ClearAllPoints()
		glyph:SetPoint("LEFT", plate, "LEFT", (STRIP - GLYPH) / 2 + (down and 1 or 0), down and -1 or 0)
	end

	-- One face or the other. `scale` brings a strip button to the strip's units.
	function button:Dress(strip, scale)
		self.inStrip = strip
		self:SetScale(scale)
		plate:SetShown(strip)
		icon:SetShown(not strip)
		halo:SetShown(not strip)
		anim:SetShown(not strip)
		badge:SetShown(not strip and unread > 0)
		if strip then
			local say = unread > 0 and (unread > 9 and "9+" or tostring(unread)) or ""
			count:SetText(say)
			self.wide = say ~= "" and (STRIP - GLYPH) / 2 + GLYPH + COUNT_IN + count:GetStringWidth() + COUNT_END or STRIP
			self:SetSize(self.wide, STRIP)
			Ink()
		else
			self:SetSize(SIZE, SIZE)
		end
	end

	-- Something folded into its menu waits for you (the ladder): its glyph in gold, as with a count of its own.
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

	function button:SetTint(color)
		tint = color
		Ink()
	end

	function button:Light(color)
		litAt, litColor = GetTime(), color or UI.colors.hot
		Wake()
		UI.Tint(shine, litColor)
		local at = litAt
		plate:SetScript("OnUpdate", function(frame)
			local t = (GetTime() - at) / LIGHT
			if t >= 1 then
				shine:SetAlpha(0)
				frame:SetScript("OnUpdate", nil)
			else
				shine:SetAlpha(LIGHT_PEAK * math.sin(t * math.pi))
			end
		end)
	end

	function button:Place()
		self.placed = true
		PlaceAll()
	end

	-- (In the strip, toward the screen's middle: under it, or over it where the strip stands low.)
	function button:TipSide()
		if not self.inStrip then return "LEFT" end
		local _, y = self:GetCenter()
		if y and y * self:GetEffectiveScale() < UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2 then return "TOP" end
		return "BOTTOM"
	end

	buttons[#buttons + 1] = button
	-- Showing or hiding a button moves the ones after it in the row.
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
		if shape == "SQUARE" then return end   -- the row is fixed
		self.dragging = true
		def.onLeave(self)
		self:SetScript("OnUpdate", FollowCursor)
		-- This client sometimes never fires OnDragStop; any mouse release ends the drag.
		self:RegisterEvent("GLOBAL_MOUSE_UP")
	end)
	button:SetScript("OnDragStop", StopDrag)
	button:SetScript("OnEvent", StopDrag)

	button:SetScript("OnClick", def.onClick)

	button:SetScript("OnEnter", function(self)
		if self.cover then self.cover:Fit() end   -- the mouse found the button itself: the cover was out of place
		if not self.dragging then def.onEnter(self) end
		target.size, target.halo = ICON_HOVER, 0.85
		over = true
		Wake()
		Ink()
	end)
	button:SetScript("OnLeave", function(self)
		def.onLeave(self)
		target.size, target.halo = ICON, 0
		over, down = false, false
		Wake()
		Ink()
	end)
	button:SetScript("OnMouseDown", function()
		target.size = ICON_PRESSED
		down = true
		Wake()
		Ink()
	end)
	button:SetScript("OnMouseUp", function(self)
		target.size = self:IsMouseOver() and ICON_HOVER or ICON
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

-- The mouse wheel on it sets the game's master volume, a step a notch; the hover says where it is.
local VOLUME_STEP = 0.05
button:EnableMouseWheel(true)
button:SetScript("OnMouseWheel", function(self, delta)
	local steps = 1 / VOLUME_STEP
	local to = math.max(0, math.min(1, math.floor((Volume() + delta * VOLUME_STEP) * steps + 0.5) / steps))
	C_CVar.SetCVar(VOLUME, tostring(to))
	ShowTip(self, self:TipSide(), true)
end)

-- Other addons' buttons
-- Buttons other addons stand on the minimap leave it for a hidden holder of ours and are listed in the
-- core button's right-click menu, where a click (left or right) clicks them. Only while the core's button
-- is there to list them, and the setting is on (ShyCoreDB.gather, on unless set false). Taken: a named
-- Button of another addon, neither forbidden nor protected, button sized, that answers a click, and either
-- wears the ring nearly every addon's minimap button wears, or comes from an addon's folder and can be
-- dragged (a map pin can't). Blizzard's frames never wear that ring here; nothing of a Blizzard_ or a Shy
-- folder is taken. Given back, each goes to the parent, layer and level it had.
local RING_FILE = "Interface\\Minimap\\MiniMap-TrackingBorder"
local SMALLEST, LARGEST = 16, 48   -- a button's side; pins are smaller, panels larger
local attic = CreateFrame("Frame", nil, UIParent)
attic:Hide()
local ringProbe = attic:CreateTexture()
ringProbe:SetTexture(RING_FILE)
local taken, gathered = {}, {}   -- frame -> { parent, strata, level }; the frames, in the order found
local owed = false               -- a change waits for the fight to end

local function Gathering()
	return core.db.minimap and core.db.gather ~= false
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

-- The addon folder a frame was made from, when the game says.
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
			-- Its addon stood it on the map again: taken again.
			local ok, theirs = true, taken[frame] ~= nil
			if not theirs then ok, theirs = pcall(Theirs, frame) end
			if ok and theirs then Take(frame) end
		end
	end
end

local function Strip(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

-- What the button is called: its data's label, else its addon's title, else its frame's name without
-- the prefix a shared library gives it (up to an underscore) or the words "minimap" and "button".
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

-- Its picture for the menu row: the `icon` it keeps, else its first picture that isn't the ring.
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

-- A click from the menu is a click on the button, with the mouse button the row was clicked with.
local function Press(frame, mouseButton)
	if frame:GetScript("OnClick") then
		frame:Click(mouseButton)
	else
		frame:GetScript("OnMouseUp")(frame, mouseButton, true)
	end
end

-- Their rows, by name, under "Other addons": each with its own picture, clicked with either mouse button. More than
-- a handful are one row that opens the list, so the menu's own rows stay in reach.
-- then_(fn): Shy.WriteMenu's wrap for an entry's click.
local INLINE = 8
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
	root:CreateDivider()
	if #list > INLINE then
		root = root:CreateButton("Other addons")
		root:SetIcon(UI.MenuGlyph("window"))
		root:SetDetail(tostring(#list))
	else
		root:CreateTitle("Other addons")
	end
	for _, row in ipairs(list) do
		local entry = root:CreateButton(row.name, then_(function(_, _, mouseButton)
			local ok, err = pcall(Press, row.frame, mouseButton)
			if not ok then geterrorhandler()(err) end
		end))
		entry:SetRightClick()
		local ok, picture = pcall(Picture, row.frame)
		if ok and picture then entry:SetIcon(picture) end
	end
end

-- The buttons gathered now, for whoever asks (the tests, a report).
function Shy.GatheredButtons()
	local out = {}
	for i, frame in ipairs(gathered) do out[i] = frame end
	return out
end

-- Other addons make their buttons as they load and at login: looked for again after each.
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
	-- Some make theirs a little after login.
	C_Timer.After(2, Gather)
	C_Timer.After(10, Gather)
end
