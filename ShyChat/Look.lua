-- Restyles the chat windows as a console panel: tab names in the title strip (accent line under the
-- selected one), the text, and a typing row at the foot while the edit box is open. All through
-- Shy.Skin kits, so switching it off restores Blizzard's art.
-- The typing row: the panel never moves, and at rest the text runs to its foot. When the box opens
-- the window lifts from its foot (Shy.HUD.Lift): the text glides up, the box hangs in the foot, and a
-- seam lit in the channel's color rides up over it, fading out along it. A moment after the box closes
-- they glide back down. (The panel is drawn to a rect of ours whose foot drops as the window lifts.)
--
-- Taint: the chat box runs protected slash commands. Never call an FCF_ or FCFDock_ function and
-- never write a field on a chat window, tab or the dock; only post-hook. No frame is moved, and the
-- only resize is a tab to its name (FitTab).
-- One exception, in Row.lua: a window dragged out of the dock or back into it. Only the game's own
-- functions can dock and undock, so the drag calls them, at the moments the game's own tab does, out
-- of a fight. What they write of the dock is then ours in the game's eyes: the price of the drag.
-- Kit paint keeps its colors, so L.Apply runs again on SHY_THEME (ShyChat.lua).
--
-- Layout is measured from Blizzard's background, where it anchors the tabs: the edit box is 32
-- tall from 4 above the background's foot, the button column 29 wide and 3 clear of it.
-- Blizzard animates the alpha of its background and border, so they can't be faded out: they get
-- empty art (CLEAR). It also fades tabs; while the panel is drawn, names, line and highlight
-- ignore their tab's alpha.
-- Tab widths: every tab is as wide as its name (FitTab). Blizzard sizes static docked tabs and
-- undocked windows that way but doesn't remeasure when the font changes or a window leaves the
-- dock, and it gives the dock's other tabs an equal share of the strip, so they are fitted after
-- each of its passes (a post-hook; FCFDock_UpdateTabs is never called, it would taint the dock).
-- A whisper window's tab keeps its fixed width. A docked window's tab is the row's (Row.lua): the game's own for it
-- is out of sight (L.Veil), and is its header again out of the dock.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors
local L = {}
ns.Look = L

local kit = Skin.NewKit()        -- windows, tabs and their buttons
local editKit = Skin.NewKit()    -- the edit boxes, which have their own switch
local hooked, on, editOn

-- The game asks its dock for its tabs every frame until its own scroll has settled, and the dock answers at once
-- when nothing changed. A post-hook hears every asking. A pass that lays the tabs shows a window or a tab on its way
-- (FCF_CheckShowChatFrame): those are counted, and whoever follows the dock works only when the count has moved
-- (L.DockPass) or the pass was forced.
local pass = { n = 0, fitted = 0 }
hooksecurefunc("FCF_CheckShowChatFrame", function() pass.n = pass.n + 1 end)
function L.DockPass() return pass.n end

local CLEAR = { 0, 0, 0, 0 }
local WHITE = { 1, 1, 1, 1 }
-- Strength of the hover glow behind a tab's name. Blizzard resets the texture's color and alpha
-- when it recolors the tab, so the strength is multiplied into the color.
local LIGHT = 0.3
local PIECES = {
	"Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
	"LeftTexture", "RightTexture", "BottomTexture", "TopTexture",
}
local TAB_ART = { "Left", "Middle", "Right", "HighlightLeft", "HighlightRight", "ActiveRight" }
local EDIT_ART = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }
local BUTTON_ART = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }
local BUTTON_TINT = { C.glyph, C.lit, C.hover, C.idle }

-- Blizzard's background, out from the chat frame's sides { left, top, right, bottom }.
local BACKGROUND = { 2, 3, 15, 6 }
-- The strip's height, and its foot's distance above the background's top: Blizzard stands a tab's
-- name 9 above the background (a 32 tab on it, the name 7 under the tab's middle): the strip's
-- middle between its lip and its line, where every header's words stand (UI.HEAD_MID).
local STRIP, STRIP_FOOT = UI.HEAD_STRIP, 1
-- Window.lua places the toolbar in the strip under the header's lip.
L.STRIP, L.STRIP_FOOT, L.CHANNEL = STRIP, STRIP_FOOT, STRIP - UI.HEAD_LIP
L.BACKGROUND = BACKGROUND   -- (and for whoever measures the panel: its tests)
-- The panel, out from the background.
local HEAD = STRIP_FOOT + STRIP
local LEFT, RIGHT, FOOT = 6, 1, 28
-- With the button column on a side, that side extends 3 past the column's well.
local COLUMN = 36
local WELL_INSET = { -1, -1, -1, -2 }
-- The edit box's plate with default windows, inside the edit box's 32 tall rectangle.
local EDIT_INSET = { 1, 5, 4, 5 }
-- The typing row: it opens in OPEN seconds, and closes in CLOSE after a HOLD. Its seam stands SEAM_Y
-- under the background's foot (the box's top is 4 over it), SEAM_IN in from the panel's sides, its
-- hairlines fading in and out over SEAM_ENDS; the channel's light reaches SEAM_SHARE of the way across.
local OPEN, CLOSE, HOLD = 0.1, 0.2, 1
local SEAM_Y, SEAM_IN, SEAM_ENDS, SEAM_SHARE = 2, 3, 48, 0.7
-- The glow behind a tab's name, under the mouse or open: the tab's own width less TAB_IN at each
-- end (tabs stand 1 apart), from LIGHT_UP over the name down to the panel's line.
local LIGHT_UP, TAB_IN = 3, 1
-- A tab's name: in the strip between its lip and its line (its words on the middle, UI.HEAD_MID), from the top of
-- that band, above Blizzard's background.
-- An undocked window's name stands `inset` in from its tab's left, as a window's title does.
local NAME = { tall = STRIP - UI.HEAD_LIP, top = STRIP_FOOT + STRIP - UI.HEAD_LIP, inset = 10 }
-- A whisper window's icon, the game's: `gap` off the name's left, so the header starts with it where a name alone
-- would. It stands on the capitals' middle, which these words have `caps` over their own middle. A bubble stands
-- there by its body, its tail hanging under: `body`, how far its art has the body's middle over its box's.
local ICON = { gap = 4, caps = 1.5, body = { ["Interface\\ChatFrame\\UI-ChatWhisperIcon"] = 1 } }
-- Left inset of the edit box's text: Blizzard's, and ours (aligned with the chat text).
local BLIZZARD_PAD, EDIT_PAD = 15, 5

-- What a paint hands the kit, kept: a theme swap paints every window and tab again, and a list made new for each
-- call is thrown away at once. The kit only reads them. Each is made once for its tab, window or button, and what
-- changes in it is written again in place.
local kept = {
	BLEND = { blend = "BLEND" }, ADD = { blend = "ADD" }, GLOSS = { blend = "BLEND", coords = { 0, 1, 1, 0 } },
	insets = {},                                    -- a side -> the panel's inset
	pieces = {},                                    -- a frame's name -> its art
	glyphs = setmetatable({}, { __mode = "k" }),    -- a button -> its four arts' options
	tabs = setmetatable({}, { __mode = "k" }),      -- a tab -> its points, and its paint
	windows = setmetatable({}, { __mode = "k" }),   -- a chat frame -> its plates' options
	edits = setmetatable({}, { __mode = "k" }),     -- an edit box -> where its words start, its box
}
function kept.Edit(editBox)
	local k = kept.edits[editBox]
	if not k then
		k = { start = { "LEFT", editBox, "LEFT", EDIT_PAD, 0 }, edge = { 0, 0, 0, 1 }, box = { inset = EDIT_INSET } }
		kept.edits[editBox] = k
	end
	return k
end
-- A tab's: the points its name and its lights are placed by. `frame`: its window.
function kept.Tab(tab, frame)
	local k = kept.tabs[tab]
	if not k then
		local bg = frame.Background
		k = {
			top = { "TOP", bg, "TOP", 0, 0 },                     -- the name's band: how high, written at each use
			left = { "LEFT", tab.Left, "LEFT", 0, 0 },            -- docked: between the tab's ends, past its icon
			right = { "RIGHT", tab.Right, "RIGHT", 0, 0 },
			headLeft = { "LEFT", bg, "LEFT", 0, 0 },              -- out of the dock: across the header
			headRight = { "RIGHT", bg, "RIGHT", 0, 0 },
			line = { "TOP", bg, "TOP", 0, STRIP_FOOT },           -- the panel's line under the tab
			inLeft = { "LEFT", tab, "LEFT", TAB_IN, 0 },
			inRight = { "RIGHT", tab, "RIGHT", -TAB_IN, 0 },
			over = { "TOP", tab, "TOP", 0, LIGHT_UP },            -- from over the name (told at each use)
			under = { "BOTTOM", tab.ActiveMiddle, "BOTTOM", 0, 0 },
			icon = { "RIGHT", tab, "LEFT", 0, 0 },                -- a whisper's icon, off its name (told at each use)
		}
		kept.tabs[tab] = k
	end
	return k
end
-- A window's: its column's well, its flash, and each panel it has worn (by the plate's key).
function kept.Window(frame)
	local k = kept.windows[frame]
	if not k then
		k = {
			well = { inset = WELL_INSET, fill = CLEAR }, edge = { 0, 0, 0, 1 },
			flash = { fit = frame.ScrollToBottomButton, x = 2, y = 1 },
			wings = {},
		}
		kept.windows[frame] = k
	end
	return k
end

local function Empty(name)
	local pieces = kept.pieces[name]
	if not pieces then
		pieces = {}
		for _, piece in ipairs(PIECES) do pieces[#pieces + 1] = _G[name .. piece] end
		kept.pieces[name] = pieces
	end
	for _, texture in ipairs(pieces) do kit:Art(texture, CLEAR) end
end

-- One of our glyphs in place of a button's own art, inset by x and y.
local function Glyph(button, file, x, y)
	local opts = kept.glyphs[button]
	if not opts then
		opts = {}
		for i = 1, #BUTTON_ART do opts[i] = { fit = button } end
		kept.glyphs[button] = opts
	end
	for i, getter in ipairs(BUTTON_ART) do
		local o = opts[i]
		o.x, o.y, o.color = x, y, BUTTON_TINT[i]
		kit:Art(button[getter](button), file, o)
	end
end

local function ScrollBar(bar)
	kit:Regions(bar.Track, C.inset)
	kit:Regions(bar.Track.Thumb, C.metal)
	kit:Tint(bar.Back.Texture, C.metal)
	kit:Tint(bar.Forward.Texture, C.metal)
end

-- The panel

-- The panel's inset from Blizzard's background, with the button column on side "L", "R" or
-- "" (hidden). Negative is outward. The foot is the typing row's (Body). One list a side: read, never written.
local function Inset(side)
	local inset = kept.insets[side]
	if not inset then
		inset = { side == "L" and -COLUMN or -LEFT, -HEAD, side == "R" and -COLUMN or -RIGHT, 0 }
		kept.insets[side] = inset
	end
	return inset
end

local wings = setmetatable({}, { __mode = "k" })   -- chat frame -> the panel art it shows now
-- A window's own art, worn once a paint (`worn`: chat frame -> the paint it was dressed in).
-- What waits to be in sight: a region -> its paint, until it shows.
local Attire, InSight
local dress = { worn = setmetatable({}, { __mode = "k" }), paint = 0, waiting = setmetatable({}, { __mode = "k" }),
	hooked = setmetatable({}, { __mode = "k" }) }

-- The panel must draw under the tab names. Art on a child of the chat window is drawn over the docked tabs whatever
-- level or strata the child has (seen in game twice), so the panel's frame is a child of the window's parent, kept
-- at the foot of its window's band (Order.lua). Not being the window's child, it is shown and hidden with the window
-- by hand, here and in Watch.
local unders = setmetatable({}, { __mode = "k" })   -- chat frame -> the frame its panel is drawn on

-- How far the strip's words stand under its middle in the look the panel wears (UI.HeadDrop): a thick frame's metal
-- moves them down. 0 with no panel. Kept until the panel is painted again or another look is worn.
local drop, dropLook
local function Drop()
	local look = Shy.Theme.Look()
	if drop == nil or dropLook ~= look then
		local set = wings[DEFAULT_CHAT_FRAME]
		drop, dropLook = set and UI.HeadDrop(set) or 0, look
	end
	return drop
end
L.Drop = Drop

-- The band a tab's name stands in, from the background's top: between the strip's lip and its line, its top moved
-- down twice the drop so its middle moves by the drop. top, tall.
local function NameBand()
	local lip = UI.HEAD_LIP + 2 * Drop()
	return STRIP_FOOT + STRIP - lip, STRIP - lip
end

local function Under(frame)
	local under = unders[frame]
	if not under then
		under = CreateFrame("Frame", nil, frame:GetParent())
		under.isUnder = true
		-- (Every chat window's panel one look's picks, its gems and growth: a tab clicked shows the same panel.)
		under.shySeedKey = "ShyChatWindow"
		under:SetAllPoints(frame)
		-- At the foot of its window's band, under everything of the window's (Order.lua).
		ns.Order.Ground(under, frame)
		unders[frame] = under
		-- The chat window's housing while the HUD is faded: gone while you play, back while you are away.
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then immersion.Watch("chat", under, "housing") end
	end
	under:SetShown(on == true and frame:IsShown())
	return under
end
L.Under = Under
-- (The one a window has, for whoever only looks: none is made.)
function L.Panel(frame) return unders[frame] end
-- A window's ground as it is drawn now: the panel's fill, the panel's edge, and the fill's color. Nil with no panel.
function L.Ground(frame)
	local set = on == true and wings[frame]
	local fill = set and set.fill
	if not fill then return nil end
	local look = set.look
	if look and look.fillPaint then return fill, set.outline or fill, look.fillPaint() end
	return fill, set.outline or fill, UI.GroundColor()
end

-- Moving and resizing. The first window is the piece (the game's default chat frame, which Edit
-- Mode places); the windows docked with it stand on it. With "Move and resize" on, a drag on the
-- title strip where no tab stands moves it (a tab carried only changes its place in the row), and the
-- panel's corners and sides resize it from where they are (the core's grip). Only the engine's own SetPointBase, SetSize and sizing touch the window: no chat
-- function is called.
local piece                                           -- the first window as a Shy.HUD box
local grabs = setmetatable({}, { __mode = "k" })      -- chat frame -> the handle under its strip

local function Movable()
	return on == true and ns.T.db.move == true
end

-- The panel whose corner the grip stands on: the docked window that is open.
local function GripRegion()
	if not Movable() then return nil end
	local set = wings[GeneralDockManager.selected or DEFAULT_CHAT_FRAME]
	return set and kit:Outline(set) or nil
end

-- What lies over each part of the panel on a layer of its own, far above the window's: there that
-- part's handle stands over it, or it would hide the handle and take the mouse everywhere but a
-- sliver past the edge. Along the top, the tabs: they stand over the title strip and well past the
-- panel's top edge (the one standing highest serves for all of them). Along the foot, Blizzard's
-- edit box, to its right end, corners included (the open window's box, or the first window's:
-- whichever is on screen). Nothing lies on the sides.
-- (Asked for every handle several times a second: nothing is made to answer.)
local gripTabs = setmetatable({}, { __mode = "k" })   -- chat frame -> its tab, once found
local NONE = {}

local function GripTab(frame)
	local tab = gripTabs[frame]
	if not tab then
		tab = _G[frame:GetName() .. "Tab"]
		gripTabs[frame] = tab
	end
	return tab
end

local function GripBox(frame)
	local box = frame.editBox
	if not box then return nil end
	local visible = box:IsVisible()
	if not issecretvalue(visible) and visible == true then return box end
	return nil
end

local function GripAbove(point)
	if point == "LEFT" or point == "RIGHT" then return nil end
	if point == "TOP" or point == "TOPLEFT" or point == "TOPRIGHT" then
		local docked = GeneralDockManager.DOCKED_CHAT_FRAMES
		local highest, level
		for _, frame in ipairs(type(docked) == "table" and docked or NONE) do
			local tab = GripTab(frame)
			local at = tab and tab:IsShown() and tab:GetFrameLevel()
			if at and (not level or at > level) then highest, level = tab, at end
		end
		-- Conversations docked after the game's tabs.
		local ours = ns.Whispers and ns.Whispers.Tabs and ns.Whispers.Tabs()
		local at = ours and ours:GetFrameLevel()
		if at and (not level or at > level) then highest, level = ours, at end
		-- The row's own tabs, and what takes their clicks.
		local row = ns.Row and ns.Row.Above()
		at = row and row:GetFrameLevel()
		if at and (not level or at > level) then highest = row end
		return highest
	end
	return GripBox(GeneralDockManager.selected or DEFAULT_CHAT_FRAME) or GripBox(DEFAULT_CHAT_FRAME)
end

-- A window taken out of the dock is held all the way round as the docked piece is, and sized as
-- Blizzard's corner sizes it, saved as that corner saves it. Over its top its tab, over its foot its
-- edit box, as GripAbove's.
local floated = setmetatable({}, { __mode = "k" })

local function FloatAbove(frame)
	return function(point)
		if point == "LEFT" or point == "RIGHT" then return nil end
		if point:find("TOP", 1, true) then
			local tab = _G[frame:GetName() .. "Tab"]
			return tab and tab:IsShown() and tab or nil
		end
		local box = frame.editBox
		local visible = box and box:IsVisible()
		if box and not issecretvalue(visible) and visible == true then return box end
		return nil
	end
end

local function Float(frame)
	if floated[frame] or not Shy.HUD.GripFrame then return end
	floated[frame] = true
	Shy.HUD.GripFrame(frame, {
		id = "shychat." .. frame:GetName(), title = "Chat", size = true, above = FloatAbove(frame),
		over = function()
			local set = wings[frame]
			return set and kit:Outline(set) or nil
		end,
		-- (The game's own lock on a window is not asked: the screen's lock is the one switch. A window it holds
		-- (Shells.lua) is not taken by its edges either.)
		shown = function()
			local Sh = ns.Shells
			if Sh and Sh.Held(frame) then return false end
			return Movable() and not frame.isDocked and not frame.isUninteractable
		end,
		kept = function() FCF_SavePositionAndDimensions(frame) end,
	})
end

local grip                                            -- the piece's corner grip
local yielded = setmetatable({}, { __mode = "k" })    -- edit box -> its hit rect insets before
local relooked = setmetatable({}, { __mode = "k" })   -- edit boxes whose showing and pressing are followed

-- Standing over the edit box is not enough to be found under the mouse: the box is raised over
-- everything on its layer each time it is pressed, the grip with it, until the grip is looked at
-- again. So the box also gives the mouse up at its right end, where its text never reaches: the part
-- of it that lies in the grip's corner, measured from `region`'s edge (Blizzard hangs its end 8 past
-- the scroll bar, which is the panel's edge). Without a region it takes the mouse back.
local function Yield(frame, region)
	local box = frame.editBox
	if InCombatLockdown() and box:IsProtected() then return end
	-- (Its record is kept and read again each time the box gives way: every paint takes the mouse back first.)
	local was = yielded[box]
	if not (region and grip) then
		if was and was.on then
			was.on = false
			box:SetHitRectInsets(was[1], was[2], was[3], was[4])
		end
		return
	end
	if not (was and was.on) then
		was = was or {}
		was[1], was[2], was[3], was[4] = box:GetHitRectInsets()
		was.on = true
		yielded[box] = was
	end
	-- The handles on the foot are looked at again the moment the box opens, closes or is pressed.
	if not relooked[box] then
		relooked[box] = true
		local function Relook()
			C_Timer.After(0, function() grip:Follow() end)
		end
		box:HookScript("OnShow", Relook)
		box:HookScript("OnHide", Relook)
		box:HookScript("OnMouseDown", Relook)
	end
	-- Nothing where the box ends short of the corner (the button column on that side widens the panel).
	local give = grip.core
	local edge, right = region:GetRight(), box:GetRight()
	if edge and right and not issecretvalue(edge) and not issecretvalue(right) then give = math.max(0, give + right - edge) end
	box:SetHitRectInsets(was[1], was[2] + give, was[3], was[4])
end

-- What comes and goes with chat, by its "when it shows" rule: the tabs, every window docked with the first (its
-- panel hangs from it and goes with it) and each one's button column. One list, kept and filled again. Chat stays
-- up while you type: an edit box that opens or closes has the rule looked at again.
local Rule = { frames = {}, heard = setmetatable({}, { __mode = "k" }) }
local function Looked()
	if Shy.Visible then Shy.Visible.Refresh() end
end
function Rule.Hear(box)
	if type(box) ~= "table" or Rule.heard[box] then return end
	Rule.heard[box] = true
	for _, script in ipairs({ "OnShow", "OnHide", "OnEditFocusGained", "OnEditFocusLost" }) do box:HookScript(script, Looked) end
end
function Rule.Frames()
	local list = Rule.frames
	wipe(list)
	local first = DEFAULT_CHAT_FRAME
	list[1], list[2] = first, GeneralDockManager
	local docked = GeneralDockManager.DOCKED_CHAT_FRAMES
	for _, frame in ipairs(type(docked) == "table" and docked or NONE) do
		if frame ~= first then list[#list + 1] = frame end
	end
	for i = 1, #list do
		local frame = list[i]
		if frame ~= GeneralDockManager then
			if unders[frame] then list[#list + 1] = unders[frame] end
			if type(frame.buttonFrame) == "table" then list[#list + 1] = frame.buttonFrame end
			Rule.Hear(frame.editBox)
		end
	end
	-- (A conversation docked over the chat has a typing box of its own.)
	local whispers = ns.Whispers
	if whispers and whispers.Box then Rule.Hear(whispers.Box()) end
	return list
end
function Rule.Typing()
	local frame = GeneralDockManager.selected or DEFAULT_CHAT_FRAME
	local box = frame and frame.editBox
	if type(box) == "table" and box:IsShown() and box:HasFocus() == true then return true end
	local whispers = ns.Whispers
	return whispers ~= nil and whispers.Typing ~= nil and whispers.Typing() == true
end

-- Whether chat is ours to show and hide: the first window held as a piece of the screen.
function L.Ruled() return piece ~= nil end

-- Same id as the core's own adoption of the frame, so a place given to it in layout mode is kept.
local function Piece(frame)
	if piece then return piece end
	piece = Shy.HUD.Adopt(frame, { id = "game." .. frame:GetName(), title = "Chat", editMode = true, plain = true,
		shows = { frames = Rule.Frames, hold = Rule.Typing } })
	if Shy.HUD.Grip then
		grip = Shy.HUD.Grip(piece, { size = true, over = GripRegion, above = GripAbove,
			-- A conversation docked over the chat fades its text out: the page is what is on screen then.
			seen = function()
				local page = ns.Whispers and ns.Whispers.Page and ns.Whispers.Page()
				return page or frame
			end })
	end
	return piece
end

-- The handle lies under the strip, on the panel's own frame at the foot of its window's band: tabs and
-- the toolbar, which stand higher, take the mouse where they are.
local function Grab(frame, set)
	local first = DEFAULT_CHAT_FRAME
	if frame == first then Piece(frame) end
	local grab = grabs[frame]
	local docked = frame == first or (frame.isDocked and true or false)
	local can = piece ~= nil and set ~= nil and docked and Movable()
	Yield(frame, can and set.fill or nil)
	if not (can and set.strip) then
		if grab then grab:Hide() end
		return
	end
	if not grab then
		grab = CreateFrame("Frame", nil, Under(frame))
		grabs[frame] = grab
		Shy.HUD.Manage(piece, grab, nil, Movable)
	end
	grab:ClearAllPoints()
	grab:SetPoint("TOPLEFT", set.strip, "TOPLEFT")
	grab:SetPoint("BOTTOMRIGHT", set.strip, "BOTTOMRIGHT")
	grab:Show()
end

-- The typing row

-- The channel the box is set to, as a color: red, green and blue, or nothing.
local function ChannelColor(editBox)
	local chatType = editBox:GetChatType()
	local key = chatType == "CHANNEL" and ("CHANNEL" .. (editBox:GetChannelTarget() or "")) or chatType
	local info = ChatTypeInfo[key] or ChatTypeInfo[chatType]
	if info then return info.r, info.g, info.b end
end

-- The rect a window's panel is drawn to with the edit box restyled: Blizzard's background, its foot
-- `drop` lower while the row is open (whole units, so the panel's edge stays crisp as it glides). The
-- first window and the ones docked with it are lifted that much from their foot as it opens (Shy.HUD.Lift,
-- the piece's): the text rises, the box hangs in the foot, and the panel stays where it is.
local bodies = setmetatable({}, { __mode = "k" })   -- chat frame -> its rect
local feet = setmetatable({}, { __mode = "k" })     -- chat frame -> { at = how open (0 to 1), to, closeAt, drop }

local function Foot(frame)
	local foot = feet[frame]
	if not foot then
		foot = { at = 0, to = 0 }
		feet[frame] = foot
	end
	return foot
end

-- The panel's foot band while the row is open (the look's zones, UI.LookZones): from its bottom up to the row's seam.
local function Band(frame, drop)
	local set = wings[frame]
	if set and set.look then UI.LookZones(set.look, nil, drop > SEAM_Y and drop - SEAM_Y or 0) end
end

local function Drop(frame, drop)
	local body, bg = bodies[frame], frame.Background
	body:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, -drop)
	body:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, -drop)
	Foot(frame).drop = drop
	Band(frame, drop)
end

local function Body(frame)
	if not bodies[frame] then
		local body = CreateFrame("Frame", nil, Under(frame))
		body:SetPoint("TOPLEFT", frame.Background, "TOPLEFT")
		body:SetPoint("TOPRIGHT", frame.Background, "TOPRIGHT")
		bodies[frame] = body
		Drop(frame, 0)
	end
	return bodies[frame]
end

-- A hairline fading in from its left end and out at its right, over SEAM_ENDS each.
local function Hairline(row, r, g, b, a)
	local line = {}
	for i = 1, 3 do
		local t = row:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetHeight(1)
		line[i] = t
	end
	line[1]:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, a))
	line[2]:SetVertexColor(r, g, b, a)
	line[3]:SetGradient("HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0))
	line[1]:SetWidth(SEAM_ENDS)
	line[3]:SetWidth(SEAM_ENDS)
	line[2]:SetPoint("TOPLEFT", line[1], "TOPRIGHT")
	line[2]:SetPoint("BOTTOMRIGHT", line[3], "BOTTOMLEFT")
	return line
end

-- The options' preview draws the row with these.
L.Hairline, L.SEAM_SHARE = Hairline, SEAM_SHARE

local rows = setmetatable({}, { __mode = "k" })   -- chat frame -> its row: the seam and the light along it

-- The channel's light: from the seam's left end, SEAM_SHARE of the way across.
local function Reach(row)
	local frame = row.frame
	local width = frame.Background:GetWidth()
	if not width or issecretvalue(width) then return end
	local inset = row.inset
	row.light:SetWidth(math.max(1, (width - inset[1] - inset[3] - 2 * SEAM_IN) * SEAM_SHARE))
end

-- Where the box's words stand, for a look that frames them itself: units in from the panel's left and right edges to
-- where they start and end, and down from the top of the row's band to their middle (the same all the way through
-- the glide: the box and the band's top both hang from the background). Nil while the box isn't laid out.
local TEXT_RIGHT = 13   -- the right text inset (IndentText)
local function Field(frame, h)
	local box, bg, to = frame.editBox, frame.Background, h.to
	local l, r = to:GetLeft(), to:GetRight()
	local el, er, eb, et, bb = box:GetLeft(), box:GetRight(), box:GetBottom(), box:GetTop(), bg:GetBottom()
	local ks, ts = box:GetEffectiveScale(), to:GetEffectiveScale()
	for _, v in ipairs({ l or 0, r or 0, el or 0, er or 0, eb or 0, et or 0, bb or 0, ks or 0, ts or 0 }) do
		if issecretvalue(v) then return end
	end
	if not (l and r and el and er and eb and et and bb and ks and ts and ts > 0) then return end
	local k = ks / ts   -- the box's units in the panel's
	return { left = el * k - l + EDIT_PAD * k, right = r - er * k + TEXT_RIGHT * k, mid = (bb - SEAM_Y - (eb + et) / 2) * k }
end

-- What the box says, for a look that draws the typing row itself (UI.LookFoot): its voice, its color, whether it is
-- only holding text (not typed in), and where its words stand.
local VOICES = { SAY = "say", YELL = "yell", WHISPER = "whisper", BN_WHISPER = "whisper", EMOTE = "emote" }
local function Speak(frame)
	local set = wings[frame]
	if not (set and set.look) then return end
	local box = frame.editBox
	local r, g, b = ChannelColor(box)
	-- (A new list each time: the look keeps the last one, and fits again only when this one says something else.)
	UI.LookFoot(set.look, r and { voice = VOICES[box:GetChatType()] or "channel", color = { r, g, b, 1 }, idle = not box:HasFocus(),
		field = Field(frame, set.look) } or nil)
end

local function Tint(frame)
	local row = rows[frame]
	if row then
		local r, g, b = ChannelColor(frame.editBox)
		if r then row.light:SetVertexColor(r, g, b) end
	end
	Speak(frame)
end

-- The seam over the row, a dark hairline over a faint light one (cut into the panel), the channel's
-- light along it; laid across the panel at `inset` (its button column's side).
local function Row(frame, inset)
	local row = rows[frame]
	if not row then
		row = CreateFrame("Frame", nil, Under(frame))
		row:SetAllPoints(frame)
		row.frame = frame
		row.dark = Hairline(row, 0, 0, 0, 0.45)
		row.lit = Hairline(row, 1, 1, 1, 0.06)
		row.light = row:CreateTexture(nil, "ARTWORK", nil, 1)
		row.light:SetTexture(UI.LookArt.SEAM)
		row.light:SetHeight(UI.LookArt.SEAM_H)
		row:SetScript("OnSizeChanged", Reach)
		row:SetAlpha(0)
		row:Hide()
		rows[frame] = row
	end
	row.inset = inset
	local bg = frame.Background
	local left, right = inset[1] + SEAM_IN, -inset[3] - SEAM_IN
	for i = 1, 2 do
		local line = i == 1 and row.dark or row.lit
		local y = -SEAM_Y - (i - 1)
		line[1]:ClearAllPoints()
		line[1]:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", left, y)
		line[3]:ClearAllPoints()
		line[3]:SetPoint("TOPRIGHT", bg, "BOTTOMRIGHT", right, y)
	end
	row.light:ClearAllPoints()
	row.light:SetPoint("TOPLEFT", bg, "BOTTOMLEFT", left, -SEAM_Y)
	Reach(row)
	Tint(frame)
end

local function Ease(x)
	return x * x * (3 - 2 * x)
end

-- Windows standing where the first does: it and the ones docked with it (they hang on it). (The game
-- marks a docked window with 1, not true.)
local function Docked(frame)
	return frame == DEFAULT_CHAT_FRAME or (frame.isDocked and true or false)
end

-- Every window's foot and row as open as its box is now. The docked windows share one: the most open of
-- their boxes, which the piece is lifted by. An undocked window isn't the piece: its panel grows down.
-- (The panels' feet drop inside the lift, HUD.Lift's `foot`: a step apart, the info bar docked under the panel is
-- measured against a foot that is too low as the row closes, finds no room on the screen and turns over to the top.)
local laid = { docked = 0, lift = 0, live = false }
local function Feet()
	local docked, lift, live = laid.docked, laid.lift, laid.live
	for frame, foot in pairs(feet) do
		local open = live and Ease(Docked(frame) and docked or foot.at) or 0
		if bodies[frame] then
			local drop = Docked(frame) and lift or math.floor(FOOT * open + 0.5)
			if drop ~= foot.drop then Drop(frame, drop) end
		end
		local row = rows[frame]
		if row then
			-- It rides up from under the panel's foot with the window: unseen until it is nearly there. A look that
			-- draws the typing row itself (UI.LookOwnsFoot) wears its own instead.
			local set = wings[frame]
			row:SetAlpha(open * open)
			row:SetShown(open > 0 and not (set and set.look and UI.LookOwnsFoot(set.look)))
		end
	end
end
local function Lay()
	local docked = 0
	for frame, foot in pairs(feet) do
		if Docked(frame) then docked = math.max(docked, foot.at) end
	end
	local live = on and editOn
	laid.docked, laid.live = docked, live
	laid.lift = live and math.floor(FOOT * Ease(docked) + 0.5) or 0
	if piece then Shy.HUD.Lift(piece, laid.lift, Feet) else Feet() end
end

-- Is someone typing in the box? Shown with its focus, or holding unsent text (the chat style that
-- keeps a closed box up shows it faded, with neither).
local function Typing(box)
	if not box:IsShown() then return false end
	if box:HasFocus() then return true end
	local text = box:GetText()
	return not issecretvalue(text) and text ~= nil and text ~= ""
end

-- With chat style "im" the game keeps the idle edit box shown but invisible, just under the chat panel. The info
-- bar docks there, so a click on the bar would focus the edit box and open chat. While the edit box is idle its
-- mouse is disabled; it is enabled again while the box has focus or holds text.
local hushed = setmetatable({}, { __mode = "k" })   -- edit box -> true while its mouse is disabled
local function Hush(frame)
	local box = frame.editBox
	if InCombatLockdown() and box:IsProtected() then return end
	local quiet = (on == true and editOn and not Typing(box)) and true or false
	if quiet == (hushed[box] == true) then return end
	hushed[box] = quiet or nil
	box:EnableMouse(not quiet)
end

local glider = CreateFrame("Frame")
glider:Hide()
glider:SetScript("OnUpdate", Shy.Clocked("chat: the typing row", function(self, elapsed)
	local now, busy, moved, landed = GetTime(), false, false, false
	for _, foot in pairs(feet) do
		if foot.closeAt and now >= foot.closeAt then foot.to, foot.closeAt = 0, nil end
		if foot.at ~= foot.to then
			local opening = foot.to > foot.at
			local step = elapsed / (opening and OPEN or CLOSE)
			foot.at = opening and math.min(foot.to, foot.at + step) or math.max(foot.to, foot.at - step)
			moved = true
			if foot.at == foot.to then landed = true end
		end
		if foot.at ~= foot.to or foot.closeAt then busy = true end
	end
	if moved then Lay() end
	-- The box hangs from the window's foot, which was lifted: look again at the corner grip's handles.
	if landed and grip then grip:Follow() end
	-- (... and at where a window's ground now lies on another's.)
	if landed and ns.Order and ns.Order.Laid then ns.Order.Laid() end
	if not busy then self:Hide() end
end))

-- Open the row while the box is typed in; close it a moment after it isn't.
local function Want(frame)
	local foot = Foot(frame)
	if on and editOn and Typing(frame.editBox) then
		foot.to, foot.closeAt = 1, nil
	elseif foot.to == 1 and not foot.closeAt then
		foot.closeAt = GetTime() + HOLD
	end
	Speak(frame)   -- typed in or only holding text
	Hush(frame)
	glider:Show()
end

local attended = setmetatable({}, { __mode = "k" })   -- chat frames whose box is followed

local function Attend(frame)
	if attended[frame] then return end
	attended[frame] = true
	local function Again() Want(frame) end
	local box = frame.editBox
	box:HookScript("OnShow", Again)
	box:HookScript("OnHide", Again)
	box:HookScript("OnEditFocusGained", Again)
	box:HookScript("OnEditFocusLost", Again)
end

-- At once, as the settings stand (no glide when a setting changes).
local function Settle(frame)
	Attend(frame)
	local foot = Foot(frame)
	foot.closeAt = nil
	foot.to = (on and editOn and Typing(frame.editBox)) and 1 or 0
	foot.at = foot.to
	Hush(frame)
end

-- The open tab's stretch of the line, for a window out of the dock: a mark of the core's on its window's own line
-- (the wing in use), the line's own make in every look (a lit length of the riveted trim, a bar of light on the
-- others). Moved to the new line when the wing changes; shown while Blizzard has the tab selected (TabColors).
local marked = setmetatable({}, { __mode = "k" })   -- tab -> its mark
local covered   -- the window a docked conversation is open over (L.Aside)

-- The row a window's tab stands in (Row.lua): the dock's for a docked window, its shell's for one of several out of
-- the dock together, with the look on. The game's own tab for it is out of sight. Nil for a window alone.
local function Rowed(frame)
	local row = ns.Row
	return on == true and row ~= nil and row.Rowed(frame) or nil
end

-- A window out of the dock: the open stretch of its own line, under its tab (the game's, its whole header). A docked
-- window's tab is the row's, which lights its own.
local function TabMark(frame)
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	local set, was = wings[frame], marked[tab]
	local rowed = Rowed(frame)
	local mark = on and not rowed and set and set.line and kit:Mark(tab, set.line).mark or nil
	if was and was ~= mark then was:Hide() end
	marked[tab] = mark
	if on then kit:Fade(tab.ActiveMiddle, (mark or rowed) and 0 or 1) end
	if not mark then return end
	mark:Span(tab, tab, TAB_IN)
	mark:SetShown(tab.ActiveMiddle:IsShown() and frame ~= covered)
end
function L.TabMark(tab) return marked[tab] end

-- Draw a window's panel at the width its button column needs. Each width is its own art, made
-- on first use (keyed); the previous one is hidden. With the edit box restyled it is drawn to the
-- row's rect, and the row's seam laid across it.
-- Which side of a window Blizzard's button column stands on now ("": hidden), and the one each window's panel
-- was last fitted for.
local function Side(frame)
	if not frame.buttonFrame:IsShown() then return "" end
	return frame.buttonSide == "right" and "R" or "L"
end
local sided = setmetatable({}, { __mode = "k" })

-- A window's own color and how solid it is, picked in the game's menu on its tab (Background): a wash of it over
-- the panel's ground, under the words and the header. As the game ships a window (black, a quarter solid) it is the
-- theme's alone; black made more solid darkens it.
local WASH = { tints = setmetatable({}, { __mode = "k" }), washes = setmetatable({}, { __mode = "k" }), SUB = -5 }
function WASH.Picked(frame)
	local t = WASH.tints[frame]
	if not t then
		t = { 0, 0, 0, frame.oldAlpha or DEFAULT_CHATFRAME_ALPHA }
		local id = frame:GetID()
		if not frame.isTemporary and id and id >= 1 and id <= Constants.ChatFrameConstants.MaxChatWindows then
			local _, _, r, g, b, a = GetChatWindowInfo(id)
			if type(r) == "number" and type(g) == "number" and type(b) == "number" then t[1], t[2], t[3] = r, g, b end
			if type(a) == "number" then t[4] = a end
		end
		WASH.tints[frame] = t
	end
	return t
end
function WASH.Lay(frame)
	local wash = WASH.washes[frame]
	local t, alpha = WASH.Picked(frame), 0
	if on then
		if t[1] == 0 and t[2] == 0 and t[3] == 0 then
			local least = DEFAULT_CHATFRAME_ALPHA
			alpha = math.max(0, (t[4] - least) / (1 - least))
		else
			alpha = t[4]
		end
	end
	if alpha <= 0 then
		if wash then wash:Hide() end
		return
	end
	if not wash then
		wash = Under(frame):CreateTexture(nil, "BACKGROUND", nil, WASH.SUB)
		WASH.washes[frame] = wash
	end
	local set, inset = wings[frame], Inset(sided[frame] or Side(frame))
	local to = editOn and Body(frame) or frame.Background
	wash:ClearAllPoints()
	wash:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1], -(set and set.headLine or inset[2]))
	wash:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3], inset[4])
	wash:SetColorTexture(t[1], t[2], t[3], alpha)
	wash:Show()
end
function WASH.Off()
	for _, wash in pairs(WASH.washes) do wash:Hide() end
end
function L.Washed(frame) return WASH.washes[frame] end
-- (The game says both as it lays its windows out and at every step of its color picker.)
hooksecurefunc("FCF_SetWindowColor", function(frame, r, g, b)
	if not (frame and frame.Background) or type(r) ~= "number" then return end
	local t = WASH.Picked(frame)
	t[1], t[2], t[3] = r, g, b
	if on and sided[frame] ~= nil or WASH.washes[frame] then WASH.Lay(frame) end
end)
hooksecurefunc("FCF_SetWindowAlpha", function(frame, alpha)
	if not (frame and frame.Background) then return end
	WASH.Picked(frame)[4] = type(alpha) == "number" and alpha or DEFAULT_CHATFRAME_ALPHA
	if on and sided[frame] ~= nil or WASH.washes[frame] then WASH.Lay(frame) end
end)

-- The chat HUD piece covers the first chat window and every window docked with it. Its housing must be the panel
-- of whichever docked window is visible. When another tab is selected the first window's panel is hidden, and
-- anything docked to the piece (the info bar under chat) would otherwise anchor to the bare chat frame, which is
-- narrower than the panel and sits higher to leave room for the edit box.
local function House()
	local first, set = DEFAULT_CHAT_FRAME, nil
	if on == true then
		set = first:IsShown() and wings[first] or nil
		if not set then
			for frame, other in pairs(wings) do
				if frame ~= first and frame.isDocked and frame:IsShown() then
					set = other
					break
				end
			end
		end
	end
	Shy.HUD.SetHousing(first, set and kit:Outline(set) or nil)
end

local function Wing(frame)
	local ground = UI.GroundAlpha()
	local side = Side(frame)
	sided[frame] = side
	local set
	if ground > 0 then
		-- hud: its ground the theme's, as every piece's.
		-- (A panel's options are its own, kept by its key: the kit holds them with the panel.)
		local key = "wing" .. side .. (editOn and "Foot" or "")
		local mine = kept.Window(frame).wings
		local opts = mine[key]
		if not opts then
			opts = { key = key, inset = Inset(side), panel = true, cap = true, title = STRIP, hud = true }
			mine[key] = opts
		end
		opts.to = editOn and Body(frame) or frame.Background
		set = kit:Plate(Under(frame), opts)
	end
	if editOn then Row(frame, Inset(side)) end
	local was = wings[frame]
	if was and was ~= set then
		for _, region in ipairs(was) do region:Hide() end
		if was.outline then was.outline:Hide() end
	end
	wings[frame] = set
	drop = nil
	TabMark(frame)
	Band(frame, Foot(frame).drop or 0)
	-- The layout editor fits its sheet to the panel rather than the message frame.
	if frame ~= DEFAULT_CHAT_FRAME then Shy.HUD.SetHousing(frame, set and kit:Outline(set) or nil) end
	if frame == DEFAULT_CHAT_FRAME or frame.isDocked then House() end
	Grab(frame, set)
	WASH.Lay(frame)
	-- (The chat as a place to dock is this panel.)
	if frame.isDocked and ns.Whispers and ns.Whispers.Zoned then ns.Whispers.Zoned() end
	-- (Its ground may stand otherwise: where it lies on another window is looked at again.)
	if ns.Order and ns.Order.Laid then ns.Order.Laid() end
end
-- (On the clock: a panel fitted is a housing dressed, the costliest thing the chat does.)
Wing = Shy.Clocked("chat: a window's panel fitted", Wing)

local watched = setmetatable({}, { __mode = "k" })
local frameOf = setmetatable({}, { __mode = "k" })   -- tab -> its chat frame
-- Windows with lines added while out of sight (a docked tab not open, or covered): their name is gold until opened.
local unread = setmetatable({}, { __mode = "k" })
local TabColors

function L.Unread(frame) return unread[frame] == true end

-- A conversation docked in the chat is open over this window's text (Whispers.lua): its tab reads as not
-- open, and lines that come meanwhile are news. Uncovered, it is the open tab again, its news read.
local function Recolor(frame)
	local tab = frame and _G[frame:GetName() .. "Tab"]
	if not tab then return end
	if on then kit:Fade(tab.ActiveLeft, (frame == covered or Rowed(frame)) and 0 or 1) end
	TabMark(frame)
	TabColors(tab, tab.ActiveMiddle:IsShown())
end

function L.Aside(frame)
	if frame == covered then return end
	local was = covered
	covered = frame
	if was then unread[was] = nil end
	Recolor(was)
	Recolor(frame)
end

-- Refit the panel whenever Blizzard's column shows or hides; note new lines while the window is away.
local function Watch(frame)
	if watched[frame] then return end
	watched[frame] = true
	local tab = _G[frame:GetName() .. "Tab"]
	if tab then frameOf[tab] = frame end
	hooksecurefunc(frame, "AddMessage", function(self, _, _, _, _, _, _, _, event)
		if (self:IsVisible() and self ~= covered) or unread[self] then return end
		-- (Loot and the like on the Party tab is no news.)
		local setup = Shy.Setup
		if setup and setup.NoNews and setup.NoNews(self:GetID(), event) then return end
		unread[self] = true
		if tab then TabColors(tab, false) end
	end)
	frame:HookScript("OnShow", function(self)
		if not unread[self] then return end
		unread[self] = nil
		if tab then TabColors(tab, tab.ActiveMiddle:IsShown()) end
	end)
	local function Fit()
		if not on then return end
		Attire(frame)
		Wing(frame)
	end
	-- (The column come or gone on a window in sight: fitted once for the side it now stands on, however many
	-- say so. Out of sight, the window is fitted as it shows.)
	local function Column()
		if on and frame:IsShown() and Side(frame) ~= sided[frame] then Wing(frame) end
	end
	frame.buttonFrame:HookScript("OnShow", Column)
	frame.buttonFrame:HookScript("OnHide", Column)
	-- OnShow/OnHide don't fire for a column whose window isn't visible: refit when the window shows.
	frame:HookScript("OnShow", Fit)
	-- (A window come or gone: its panel with it, and what stands together is looked at again. Every window is
	-- checked each time: one hidden while the whole UI is hidden fires nothing.)
	local function Follow()
		for window, under in pairs(unders) do under:SetShown(on == true and window:IsShown()) end
		-- (Another tab's window in sight: the piece's housing is its panel now.)
		if frame == DEFAULT_CHAT_FRAME or frame.isDocked then House() end
		if ns.Order then ns.Order.Stir() end
	end
	frame:HookScript("OnShow", Follow)
	frame:HookScript("OnHide", Follow)
end

-- Window.lua calls this after hiding or showing columns: each window in sight whose column is no longer where
-- its panel was fitted for is fitted again. A window out of sight (another tab's) is fitted as it shows (Watch):
-- fitting every window at every coming and going of the columns dressed ten panels each time the mouse came
-- onto the chat or left it.
function L.Refit()
	if not on then return end
	for frame in pairs(watched) do
		if frame:IsShown() and Side(frame) ~= sided[frame] then Wing(frame) end
	end
end

-- Tabs

local solid = {}   -- region -> whether it ignored its parent's alpha before

-- Stop a region fading with its tab.
local function Solid(region)
	if not region or solid[region] ~= nil then return end
	solid[region] = region:IsIgnoringParentAlpha()
	local faded = Shy.Immersion and Shy.Immersion.Faded()
	region:SetIgnoreParentAlpha(not faded or solid[region])
end

-- While the HUD fades when idle (Shy.Immersion), solid tab regions fade with it.
Shy:On("SHY_IMMERSION_FADE", function(faded)
	for region, was in pairs(solid) do region:SetIgnoreParentAlpha(not faded or was) end
end)

local tiled = {}   -- texture -> whether Blizzard tiled its art

-- Blizzard tiles a tab's middle art; a glow has to be stretched instead.
local function Stretch(texture)
	if tiled[texture] == nil then tiled[texture] = texture:GetHorizTile() end
	texture:SetHorizTile(false)
end

local shadows = {}   -- a tab's name -> Blizzard's shadow, read each time ours goes on (`on`: ours is)

-- A hard shadow keeps names readable over a transparent strip. It doesn't change the measured width.
local function Shadow(name)
	local was = shadows[name]
	if not was then
		was = { color = {}, offset = {} }
		shadows[name] = was
	end
	if not was.on then
		was.on = true
		local c, o = was.color, was.offset
		c[1], c[2], c[3], c[4] = name:GetShadowColor()
		o[1], o[2] = name:GetShadowOffset()
	end
	name:SetShadowColor(0, 0, 0, 1)
	name:SetShadowOffset(1, -1)
end

local function ResetTabArt()
	for region, was in pairs(solid) do region:SetIgnoreParentAlpha(was) end
	wipe(solid)
	for texture, was in pairs(tiled) do texture:SetHorizTile(was) end
	wipe(tiled)
	for name, was in pairs(shadows) do
		if was.on then
			was.on = false
			name:SetShadowColor(was.color[1], was.color[2], was.color[3], was.color[4])
			name:SetShadowOffset(was.offset[1], was.offset[2])
		end
	end
end

-- An unselected tab's name rests this far from the palette's dim toward its text color: stepped
-- back, so the open tab, a hovered one and one with new lines (gold) stand out.
local QUIET = 0.3

-- Computed from the palette each time, so it follows the theme.
local function NameColor(bright)
	local text, dim = UI.colors.text, UI.colors.dim
	if bright then return text[1], text[2], text[3] end
	return dim[1] + (text[1] - dim[1]) * QUIET, dim[2] + (text[2] - dim[2]) * QUIET, dim[3] + (text[3] - dim[3]) * QUIET
end
L.NameColor = NameColor
-- A tab with news is gold, and under the mouse it answers as any tab does: this far from gold to the plain ink.
L.ANSWER = 0.5

-- Post-hook on FCFTab_UpdateColors. A whisper tab (selectedColorTable) keeps Blizzard's colors.
function TabColors(tab, selected)
	if not on then return end
	-- A docked window's tab is the row's: the game's own stays out of sight, its flash too (the game lights it).
	local docked = frameOf[tab]
	local row = docked and Rowed(docked)
	if row then
		if marked[tab] then marked[tab]:Hide() end
		tab.glow:SetVertexColor(0, 0, 0, 0)
		return row.Paint()
	end
	if not kit:Has(tab.ActiveMiddle) then return end
	-- Covered by a docked conversation: not the open one, its glow put out with its mark.
	if covered ~= nil and frameOf[tab] == covered then selected = false end
	if marked[tab] then marked[tab]:SetShown(selected and true or false) end
	local own = tab.selectedColorTable
	if own then
		tab.HighlightMiddle:SetVertexColor(own.r * LIGHT, own.g * LIGHT, own.b * LIGHT)
		return
	end
	local alert, light = UI.colors.alert, Shy.Theme.light
	tab.HighlightMiddle:SetVertexColor(C.hover[1] * LIGHT, C.hover[2] * LIGHT, C.hover[3] * LIGHT)
	-- The open tab: its stretch of the line lit (its mark; with no panel, its own art: a tint would show
	-- that art again, so only then), a glow rising from it (as UI.Tabs lights a window's).
	if not marked[tab] then tab.ActiveMiddle:SetVertexColor(light[1], light[2], light[3]) end
	tab.ActiveLeft:SetVertexColor(C.hover[1], C.hover[2], C.hover[3])
	tab.glow:SetVertexColor(alert[1], alert[2], alert[3])
	local name = tab:GetFontString()
	-- New lines since the window was last open, or a flash of the game's (a whisper): gold.
	local frame = frameOf[tab]
	if not selected and ((frame and unread[frame]) or ChatFrameUtil.IsTabAlerting(tab)) then
		local r, g, b = alert[1], alert[2], alert[3]
		if tab:IsMouseOver() then
			local hr, hg, hb = NameColor(true)
			r, g, b = r + (hr - r) * L.ANSWER, g + (hg - g) * L.ANSWER, b + (hb - b) * L.ANSWER
		end
		name:SetTextColor(r, g, b)
	else
		name:SetTextColor(NameColor(selected or tab:IsMouseOver()))
	end
end

-- Blizzard recolors a tab only on selection, not when a flash starts or stops.
local function Alerted(frame)
	local tab = _G[frame:GetName() .. "Tab"]
	TabColors(tab, tab.ActiveMiddle:IsShown())
end

-- The dock's overflow, once the tabs don't fit: its arrow at the row's end (gold while a tab out of
-- sight has news) and its list of every window as a panel of the family's, the count in its title
-- strip, rows in the title font: the open one plain, one with new lines gold with a line of light
-- flashing under it (Blizzard animates that texture's alpha, so it gets art, not a fade).

local overflowRows = setmetatable({}, { __mode = "k" })

local function PaintOverflowRow(row)
	if overflowRows[row] then return end
	overflowRows[row] = true
	kit:FontObject(row:GetFontString(), UI.TitleFont())
	kit:Art(row.highlight, Shy.Brand.GLOW, { blend = "ADD" })
	kit:Tint(row.highlight, C.hover)
	kit:Art(row.glow, WHITE, { blend = "BLEND" })
	kit:Place(row.glow, nil, UI.LINE, { "BOTTOMLEFT", row, "BOTTOMLEFT", 2, -1 }, { "BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, -1 })
end

-- Post-hook on FCFDockOverflowListButton_SetValue: Blizzard writes the row's colors on every update.
local function OverflowRowColors(row, frame)
	if not on then return end
	PaintOverflowRow(row)
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab or tab.selectedColorTable then return end   -- a whisper window keeps Blizzard's colors
	local alert = UI.colors.alert
	row.glow:SetVertexColor(alert[1], alert[2], alert[3])
	local name = row:GetFontString()
	if frame == GeneralDockManager.selected then
		name:SetTextColor(NameColor(true))
	elseif unread[frame] or ChatFrameUtil.IsTabAlerting(tab) then
		name:SetTextColor(alert[1], alert[2], alert[3])
	else
		name:SetTextColor(NameColor(false))
	end
end

-- The tab row is ours (Row.lua): a tab of the core's for every docked window. The game's own tabs for them are put
-- out of sight here, and are the game's again out of the dock or with the look off.
local tabOf = setmetatable({}, { __mode = "k" })   -- chat frame -> its tab

local function TabFor(frame)
	local tab = tabOf[frame]
	if not tab then
		tab = _G[frame:GetName() .. "Tab"]
		tabOf[frame] = tab
	end
	return tab
end

-- The game's own tab for a docked window, out of sight while the row has one for it; back as it was out of the dock.
-- (Its lit line is TabMark's, its flash TabColors'.)
function L.Veil(frame)
	local tab = TabFor(frame)
	if not (on and tab) then return end
	local alpha = Rowed(frame) and 0 or 1
	kit:Fade(tab:GetFontString(), alpha)
	kit:Fade(tab.HighlightMiddle, alpha)
	kit:Fade(tab.conversationIcon, alpha)
	Recolor(frame)
end

-- The header where no tab stands carries the chat, as the strip under it does (the row lies over that).
function L.Handle(frame)
	local box = Piece(DEFAULT_CHAT_FRAME)
	if box then Shy.HUD.Manage(box, frame, nil, Movable) end
end

-- For the shells (Shells.lua): the chat as the piece ShyCore moves. Whether it can be taken up now; it taken up
-- from code, as a press on its header takes it (the mouse is down on a tab pulled off the row); whether a piece is
-- the chat; whether it is in hand; and it stood with its top left at a place on the screen (in screen pixels).
-- The one lock there is, the screen's (the lock on the minimap), and what it holds of the chat: the chat itself,
-- the game's dock, and every window that stood out of it as the screen was locked (Shells.Held). What is held
-- stays where it stands; it still takes tabs and gives up its others. A window that came to stand since moves as
-- ever. Read here and nowhere else in the chat.
function L.Locked() return Shy.HUD.Holding() end

function L.CanTake()
	-- (Built into another piece, it goes where that one does: not by itself.)
	local HUD = Shy.HUD
	if not (Movable() and piece) or HUD.Leader(piece) or InCombatLockdown() then return false end
	return not L.Locked() and not HUD.IsHeld(piece)
end
-- `x`, `y`: where its header's start comes to stand, as StandBy takes it: the chat is brought there by the mouse, as
-- the drag's own first step. (Stood there first as a place of its own, it would be put back there a moment into
-- the carry, when places saved take their edge.)
function L.Take(x, y)
	-- (In hand at once and kept to the mouse: it lines up only as it is let go.)
	local HUD = Shy.HUD
	if not piece then return end
	local bg = DEFAULT_CHAT_FRAME.Background
	local start, head = bg:GetLeft(), bg:GetTop()
	if not (x and y and start and head) or issecretvalue(start) or issecretvalue(head) then
		HUD.TakeUp(piece)
		return
	end
	local own, ui = DEFAULT_CHAT_FRAME:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	HUD.TakeUp(piece, cx - (x * ui - start * own), cy - (y * ui - head * own))
end
-- The chat stood with its header's start at x, y: its background's left and top (in UIParent's units).
function L.StandBy(x, y)
	local frame, bg = DEFAULT_CHAT_FRAME, DEFAULT_CHAT_FRAME.Background
	local left, top, start, head = frame:GetLeft(), frame:GetTop(), bg:GetLeft(), bg:GetTop()
	if not (left and top and start and head) then return end
	if issecretvalue(left) or issecretvalue(top) or issecretvalue(start) or issecretvalue(head) then return end
	local own, ui = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
	L.StandAt(x * ui - (start - left) * own, y * ui - (head - top) * own)
end
function L.IsChat(box) return box ~= nil and box == piece end
function L.Carried() return piece ~= nil and Shy.HUD.IsDragging(piece) end
function L.StandAt(left, top)
	if not piece then return end
	local frame = DEFAULT_CHAT_FRAME
	local scale, tall = frame:GetEffectiveScale(), frame:GetHeight()
	if issecretvalue(scale) or issecretvalue(tall) then return end
	local spot = Shy.HUD.Spot(piece) or {}
	spot.x, spot.y = left / scale, top / scale - tall
	spot.ax, spot.ay, spot.dx, spot.dy, spot.top, spot.foot = nil, nil, nil, nil, nil, nil
	Shy.HUD.SetSpot(piece, spot)
end

-- A tab was pulled with the screen locked: the chat's corner shows the padlock for a moment.
function L.ToldLocked()
	if piece and Shy.HUD.OnLocked then Shy.HUD.OnLocked(piece) end
end

-- For whoever asks the look (the conversations docked after the windows, the toolbar, the tests): the row's own.
function L.SettleTabs(glide)
	if ns.Row then ns.Row.Settle(glide) end
end
-- (`frame`: a window out of the dock, for the row it stands in. None: the dock's.)
function L.RowSeen(frame)
	if ns.Row then ns.Row.SeenBy(frame) end
end
function L.ScrollDock(delta)
	return ns.Row ~= nil and ns.Row.Scroll(delta)
end
function L.RowRight()
	return ns.Row and ns.Row.Right() or nil
end
function L.RowFrames()
	if ns.Row then return ns.Row.Frames() end
	return GeneralDockManager.DOCKED_CHAT_FRAMES
end

-- Where a chat window of the game's carried to the dock would go: the row makes its room there (Row.Aim). The game's
-- own mark stands by its tabs, which are out of sight: so is it.
local function Insert()
	local mark = GeneralDockManager.insertHighlight
	if mark then kit:Fade(mark, 0) end
end

local function Inserted(dock, frame)
	if not on or dock ~= GeneralDockManager then return end
	if ns.Row then ns.Row.Aim(frame) end
end

local function Uninserted(dock)
	if on and dock == GeneralDockManager and ns.Row then ns.Row.Unaim() end
end

local OVERFLOW_TITLE = 18

local function PaintOverflow()
	local button = GeneralDockManager.overflowButton
	kit:Button(button, C.metal, C.lit, UI.colors.alert)
	local list = button.list
	if not list then return end
	if list.NineSlice then kit:Hide(list.NineSlice) end
	kept.overflow = kept.overflow or { key = "overflow", panel = true, title = OVERFLOW_TITLE }
	local set = kit:Plate(list, kept.overflow)
	if list.numTabs then
		kit:FontObject(list.numTabs, UI.TitleFont())
		kit:Text(list.numTabs, UI.colors.dim)
		-- On the strip's middle, as every header's words, at Blizzard's margin (the list is the count and 24 each side).
		kit:Place(list.numTabs, nil, nil, UI.HeadPoint("LEFT", set, "LEFT", 24))
	end
	for _, row in ipairs(list.buttons or {}) do PaintOverflowRow(row) end
end

local lit = setmetatable({}, { __mode = "k" })   -- tabs with hover hooks

local function LightUp(tab)
	if lit[tab] then return end
	lit[tab] = true
	local function Follow(self)
		TabColors(self, self.ActiveMiddle:IsShown())
	end
	tab:HookScript("OnEnter", Follow)
	tab:HookScript("OnLeave", Follow)
end

-- A whisper window's tab has the game's icon, off the left of its name: the room it takes there, so the name starts
-- that far in and the icon stands inside the header. Then how far off the name it stands and how far over the name's
-- middle (ICON), each a whole number of pixels where the tab stands. 0 alone with no icon.
local function IconRoom(tab)
	local icon = tab.conversationIcon
	local wide = icon and icon:GetWidth()
	if not wide or issecretvalue(wide) then return 0 end
	local info = icon.iconDisplayInfo
	local art = type(info) == "table" and info.icon
	local body = 0
	if type(art) == "string" and not issecretvalue(art) then body = ICON.body[art] or 0 end
	local per = UI.Per(tab)
	local gap = UI.Px(ICON.gap, per)
	return wide + gap, gap, UI.Px(ICON.caps - body, per)
end

-- The game hangs the icon off the name's left too, but under its middle, and again each time the window is given to
-- someone: stood here at every paint and every fit that moves the name.
local function PlaceIcon(tab, name, k, gap, rise)
	local icon = tab.conversationIcon
	if not (icon and gap) then return end
	local at = k.icon
	at[2], at[4], at[5] = name, -gap, rise
	kit:Place(icon, nil, nil, at)
end

local function PaintTab(tab, housed, frame)
	local name = tab:GetFontString()
	-- (The tab's own state font would come back over the text as it is let go of.)
	kit:ButtonFont(tab, UI.TitleFont())
	-- Across the tab, on the strip's middle as every header's words (UI.Tabs' too: the conversations docked after
	-- them): measured from the panel, not the tab, which the game stands higher in its scrolling part than first.
	local top, tall = NameBand(frame)
	local k = kept.Tab(tab, frame)
	local room, gap, rise = IconRoom(tab)
	k.top[5], k.left[4], k.over[2] = top, room, name
	kit:Place(name, nil, tall, k.top, k.left, k.right)
	PlaceIcon(tab, name, k, gap, rise)
	for _, key in ipairs(TAB_ART) do kit:Hide(tab[key]) end
	-- Shown by Blizzard while the tab is selected. Its stretch of the panel's accent line is lit by a mark of
	-- the core's (TabMark), and this art faded out; with no panel (no Background) it is that line itself. It
	-- stays where that stretch is (the line runs along the strip's foot, STRIP_FOOT over Blizzard's
	-- background), for the glow to rise from...
	kit:Art(tab.ActiveMiddle, WHITE, kept.BLEND)
	kit:Place(tab.ActiveMiddle, nil, UI.LineHeight(tab), k.line, k.inLeft, k.inRight)
	-- ...and a glow rising from that line behind the name, as wide: the hover light's box exactly.
	kit:Art(tab.ActiveLeft, UI.GLOSS, kept.GLOSS)
	kit:Place(tab.ActiveLeft, nil, nil, k.over, k.under, k.inLeft, k.inRight)
	-- Shown on hover: becomes a glow behind the name, in the same box.
	kit:Art(tab.HighlightMiddle, Shy.Brand.GLOW, kept.ADD)
	Stretch(tab.HighlightMiddle)
	kit:Place(tab.HighlightMiddle, nil, nil, k.over, k.under, k.inLeft, k.inRight)
	-- The alert flash: Blizzard animates this texture's alpha, so it gets new art, not a fade. It
	-- flashes where the open tab's light would be.
	kit:Art(tab.glow, WHITE, kept.BLEND)
	kit:Place(tab.glow, nil, UI.LineHeight(tab), k.line, k.inLeft, k.inRight)
	if housed then
		Solid(name)
		Solid(tab.ActiveMiddle)
		Solid(tab.ActiveLeft)
		Solid(tab.HighlightMiddle)
		Solid(tab.conversationIcon)   -- a whisper tab's portrait
	end
	Shadow(name)
	LightUp(tab)
	TabMark(frame)
	TabColors(tab, tab.ActiveMiddle:IsShown())
end

-- Resize a tab to its name in the current font (see the header), with the arithmetic of
-- PanelTemplates_TabResize: the name, 20 around it, the tab's padding, and never narrower than
-- its two end pieces. Sets widths only; writes no field and calls no chat function. True when
-- the tab was sized.
local TAB_SIDES = 20

-- Out of the dock a window's tab is its whole header: the game's tab, so carried anywhere along it the window moves
-- as the game moves it, and let go of on the chat it docks again; its name stands at the left as a window's title
-- does. Docked, the name stands across its tab. (Placed again only when that changes.)
local UNDOCKED_IN = 2   -- the game stands an undocked window's tab this far in from its background's left
local named = setmetatable({}, { __mode = "k" })    -- window out of the dock -> how wide its name is, as last measured
local function PlaceName(frame, tab, name, whole, room, gap, rise)
	local y, tall = NameBand(frame)
	-- (How its name was placed, kept with the tab: in which paint, whole header or not, how high, how far in, and
	-- its icon beside it.)
	local k = kept.Tab(tab, frame)
	if k.placed == dress.paint and k.whole == whole and k.y == y and k.room == room and k.gap == gap and k.rise == rise then return end
	k.placed, k.whole, k.y, k.room, k.gap, k.rise = dress.paint, whole, y, room, gap, rise
	if on then PlaceIcon(tab, name, k, gap, rise) end
	k.top[5] = y
	if whole then
		-- (Across the whole header, whatever width the game last gave the tab or its words: a name is cut only when
		-- it is longer than its window is wide.)
		k.headLeft[4], k.headRight[4] = NAME.inset + room, -NAME.inset
		kit:Place(name, nil, tall, k.top, k.headLeft, k.headRight)
		kit:Justify(name, "LEFT")
	else
		k.left[4] = room
		kit:Place(name, nil, tall, k.top, k.left, k.right)
		kit:Justify(name, "CENTER")
	end
end

local function FitTab(frame)
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	-- With the look off a whisper window's tab is the game's, at its fixed width. Its chat type can be secret.
	local kind = frame.chatType
	if issecretvalue(kind) or (not on and (kind == "WHISPER" or kind == "BN_WHISPER")) then return end
	-- With the look off, the dock's other tabs keep the share the game gives them. With it on, every tab is as wide
	-- as its name: a window out of the dock wears it as its header, and a docked one's is out of sight under the row.
	local name = tab:GetFontString()
	local padding = tab.sizePadding or 0
	local ends = tab.Left:GetWidth() + tab.Right:GetWidth()
	if not on and frame.isDocked and not frame.isStaticDocked then
		local width = math.max(GeneralDockManager.scrollFrame.dynTabSize, ends)
		name:SetWidth(width - TAB_SIDES - padding)
		tab:SetWidth(width)
		return true
	end
	local had = name:GetWidth()
	name:SetWidth(0)   -- unbounded, to measure the whole name
	local wide = name:GetStringWidth()
	if issecretvalue(wide) then
		name:SetWidth(had)   -- the measured width can be secret: leave Blizzard's
		return
	end
	local whole = on and not frame.isDocked
	local room, gap, rise = IconRoom(tab)
	named[frame] = whole and wide + room or nil
	PlaceName(frame, tab, name, whole, room, gap, rise)
	local width = math.max(wide + TAB_SIDES + math.max(padding, room), ends)
	if whole then
		local header = frame.Background:GetWidth()
		if header and not issecretvalue(header) then width = math.max(width, header - UNDOCKED_IN) end
	else
		name:SetWidth(width - TAB_SIDES - padding)
	end
	tab:SetWidth(width)
	return true
end

local function FitTabs()
	ChatFrameUtil.ForEachChatFrame(FitTab)
end
L.FitTab = FitTab

-- Where a window's name ends on its header, out of the dock: its tab is the whole header, its name only its start.
-- nil when the header isn't ours, or the game keeps it secret.
function L.NameRight(frame)
	local wide = named[frame]
	if not (on and wide) or frame.isDocked then return nil end
	local left = frame.Background:GetLeft()
	if not left or issecretvalue(left) then return nil end
	return left + NAME.inset + wide
end

-- Blizzard's pass over the dock hands the shared tabs their share again. It can run every frame,
-- so a tab is measured only when its width isn't the one it was fitted to.
local fitted = setmetatable({}, { __mode = "k" })   -- shared tab -> its width after the last fit

local function Refit(frame)
	if not frame.isDocked or frame.isStaticDocked then return end
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	local width = tab:GetWidth()
	if issecretvalue(width) or width == fitted[tab] then return end
	fitted[tab] = nil
	if not FitTab(frame) then return end
	width = tab:GetWidth()
	if not issecretvalue(width) then fitted[tab] = width end
end

-- Restore Blizzard's tab colors (it only sets them when a tab changes).
local function ResetTab(tab)
	local c = tab.selectedColorTable or DEFAULT_TAB_SELECTED_COLOR_TABLE
	tab.HighlightMiddle:SetVertexColor(c.r, c.g, c.b)
	tab.glow:SetVertexColor(c.r, c.g, c.b)
	if tab.selectedColorTable then return end
	tab.ActiveMiddle:SetVertexColor(c.r, c.g, c.b)
	tab.ActiveLeft:SetVertexColor(c.r, c.g, c.b)
	tab:GetFontString():SetTextColor(NORMAL_FONT_COLOR.r, NORMAL_FONT_COLOR.g, NORMAL_FONT_COLOR.b)
end

-- Out of the dock and sized again (its grip, the game's corner): its tab is as wide as its header still.
local sizedFollowed = setmetatable({}, { __mode = "k" })
local function FollowSize(frame)
	if sizedFollowed[frame] then return end
	sizedFollowed[frame] = true
	frame:HookScript("OnSizeChanged", function(self)
		if on and not self.isDocked then FitTab(self) end
	end)
end

-- A window's own art: its ground and column, its buttons, its scroll bar. Worn by a window in sight; one out of
-- sight (another tab's, or one of the game's never opened) is dressed as it shows (Watch), once a paint.
-- A tab out of sight is dressed as it shows, if this paint still stands (the next one forgets it).
local function Shown(self)
	local fn = dress.waiting[self]
	if not fn then return end
	dress.waiting[self] = nil
	fn()
end
function InSight(region, paint)
	if not region then return end
	if region:IsShown() then
		dress.waiting[region] = nil
		return paint()
	end
	dress.waiting[region] = paint
	if not dress.hooked[region] then
		dress.hooked[region] = true
		region:HookScript("OnShow", Shown)
	end
end

function Attire(frame)
	if dress.worn[frame] == dress.paint then return end
	dress.worn[frame] = dress.paint
	local name = frame:GetName()
	local housed = UI.GroundAlpha() > 0
	local k = kept.Window(frame)
	k.column = k.column or name .. "ButtonFrame"
	kept.bottom = kept.bottom or ns.MEDIA .. "Bottom"
	kept.grip = kept.grip or ns.MEDIA .. "Grip"
	Empty(name)
	Empty(k.column)
	if housed then
		-- On the column itself, so it shows and hides with it: its edge alone, solid. Its ground is the panel's, which
		-- reaches past the column (Inset): a fill of its own would lay a second ground over it.
		local edge = k.edge
		edge[1], edge[2], edge[3] = C.edge[1], C.edge[2], C.edge[3]
		k.well.border = edge
		kit:Plate(frame.buttonFrame, k.well)
	end
	kit:Button(frame.buttonFrame.minimizeButton, C.metal, C.lit, C.hover)
	Glyph(frame.ScrollToBottomButton, kept.bottom, 2, 1)
	-- Blizzard blinks this while there are newer lines below.
	k.flash.color = C.hover
	kit:Art(frame.ScrollToBottomButton.Flash, kept.bottom, k.flash)
	-- Our grip stands over Blizzard's corner wherever it can be dragged: the corner's art goes.
	if Movable() then
		-- (Its grip made as it first shows: Watch. Most of the game's windows never do.)
		if frame ~= DEFAULT_CHAT_FRAME and frame:IsShown() then Float(frame) end
		for _, getter in ipairs(BUTTON_ART) do kit:Hide(frame.ResizeButton[getter](frame.ResizeButton)) end
	else
		Glyph(frame.ResizeButton, kept.grip, 2, 2)
	end
	ScrollBar(frame.ScrollBar)
end

local function PaintFrame(frame, ground)
	Watch(frame)
	FollowSize(frame)
	-- (A window out of sight, another tab's, is dressed and has its panel fitted as it shows: Watch.)
	if frame:IsShown() then
		Attire(frame)
		Wing(frame)
	elseif frame == DEFAULT_CHAT_FRAME then
		House()
	else
		Shy.HUD.SetHousing(frame, nil)
	end
	-- (A docked window's tab stands while its window is out of sight. One of a window never opened doesn't.)
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	-- (Its paint is one function, kept with the tab: what it wears is read as it runs.)
	local k = kept.Tab(tab, frame)
	k.housed = ground > 0
	k.paint = k.paint or function() PaintTab(tab, k.housed, frame) end
	InSight(tab, k.paint)
end

-- The edit box: on restyled windows its art is gone and it stands in the typing row, the row's light
-- in the channel's color; with default windows a flat box, bordered in the channel's color.

-- Start the typed text right after the header ("Say:", "[2. Trade]:") as Blizzard does, with
-- the header `pad` in from the left.
local function IndentText(editBox, pad)
	local width = editBox.header:GetWidth()
	if editBox.headerSuffix:IsShown() then width = width + editBox.headerSuffix:GetWidth() end
	if editBox.languageHeader:IsShown() then width = width + editBox.languageHeader:GetWidth() end
	editBox:SetTextInsets(pad + width, TEXT_RIGHT, 0, 0)
end

-- Post-hook on the edit box's UpdateHeader, which resets the text insets; the channel may have changed.
function L.EditHeader(editBox)
	if not editOn then return end
	IndentText(editBox, EDIT_PAD)
	if on then
		Tint(editBox.chatFrame)
	else
		local k = kept.Edit(editBox)
		local box, edge = k.box, k.edge
		local r, g, b = ChannelColor(editBox)
		if r then edge[1], edge[2], edge[3] = r, g, b end
		box.fill, box.border = UI.colors.bg, r and edge or nil
		editKit:Plate(editBox, box)
	end
end

local function PaintEdit(editBox)
	local name = editBox:GetName()
	for _, suffix in ipairs(EDIT_ART) do editKit:Hide(_G[name .. suffix]) end
	local start = kept.Edit(editBox).start
	editKit:Place(editBox.header, nil, nil, start)
	editKit:Place(editBox.prompt, nil, nil, start)
	-- The chat style that keeps a closed box up shows a prompt (and a newcomer's hint) in it, under a
	-- panel whose row has closed: there is no row to stand in.
	if on then
		editKit:Hide(editBox.prompt)
		editKit:Hide(editBox.NewcomerHint)
	end
	L.EditHeader(editBox)
end

-- For ShyDock: Shy.wings.chat is how far the panel reaches outside ChatFrame1's rectangle,
-- { left, top, right, bottom } = BACKGROUND + the panel's inset (8, 26, 16, 6), or nil with default
-- windows. The bottom is the panel's whether the typing row is open or not: the window lifts from its
-- foot for the row, inside the panel. The button column's side isn't counted, and the reach is the same
-- whatever the Background setting.
local function Announce()
	local was, reach = Shy.wings.chat, nil
	if on then
		-- (A new list only when the reach is another: a paint with nothing moved says nothing.)
		local inset = Inset("")
		local same = was ~= nil
		for i = 1, 4 do same = same and was[i] == BACKGROUND[i] - inset[i] end
		if same then return end
		reach = {}
		for i = 1, 4 do reach[i] = BACKGROUND[i] - inset[i] end
	elseif was == nil then
		return
	end
	Shy.wings.chat = reach
	Shy:Fire("SHY_WINGS")
end

-- A paint's work on each window: one function a job, made once.
function dress.Edit(frame)
	Yield(frame, nil)   -- and each edit box gives its corner up again with its panel
	if editOn then
		PaintEdit(frame.editBox)
	elseif dress.wasEdit then
		IndentText(frame.editBox, BLIZZARD_PAD)
	end
end
function dress.Frame(frame) PaintFrame(frame, UI.GroundAlpha()) end
function dress.Reset(frame) ResetTab(_G[frame:GetName() .. "Tab"]) end

-- Every chat window painted as the settings say, from what it wore (`was`, `wasEdit`: the two restyles).
local function Paint(was, wasEdit)
	-- (Every name is placed again below: a tab's place is kept by the paint it was made in.)
	dress.paint = dress.paint + 1
	dress.wasEdit = wasEdit
	wipe(dress.waiting)
	ResetTabArt()
	wipe(wings)
	wipe(sided)
	for _, grab in pairs(grabs) do grab:Hide() end   -- shown again with each panel drawn
	-- (With the look off nothing of ours is on a window: its panel's frame goes, and all that hangs from it.)
	for window, under in pairs(unders) do under:SetShown(on == true and window:IsShown()) end
	ChatFrameUtil.ForEachChatFrame(dress.Edit)
	if on then
		if not hooked then
			hooked = true
			hooksecurefunc("FCFTab_UpdateColors", TabColors)
			hooksecurefunc("FCF_StartAlertFlash", Alerted)
			hooksecurefunc("FCF_StopAlertFlash", Alerted)
			-- Blizzard moves the button column to the other side when the window crosses the screen.
			hooksecurefunc("FCF_SetButtonSide", function(frame)
				if on and watched[frame] then Wing(frame) end
			end)
			-- An undocked window's tab is sized from a width cached under the previous font.
			hooksecurefunc("FCFDock_RemoveChatFrame", function(_, frame)
				if not on then return end
				FitTab(frame)
				-- Out of the dock it is no longer part of the piece: its strip drags nothing, its mark is out of the row.
				if watched[frame] then Grab(frame, wings[frame]) end
				-- Its own tab is its header again; the row's tab for it goes at the game's next pass.
				L.Veil(frame)
			end)
			hooksecurefunc("FCFDock_UpdateTabs", function(dock, force)
				if not on or (not force and pass.fitted == pass.n) then return end
				pass.fitted = pass.n
				-- (The game hands a tab to the dock or back to the screen: where it stands is looked at again.)
				if ns.Order then ns.Order.Stir() end
				ChatFrameUtil.ForEachChatFrame(Refit)
				if dock == GeneralDockManager and ns.Row then ns.Row.Fill() end
			end)
			-- A window picked (its tab, or its row in a list) is shown, wherever the wheel had left the row.
			hooksecurefunc("FCFDock_SelectWindow", function(dock)
				if not on or dock ~= GeneralDockManager then return end
				if ns.Row then ns.Row.Picked() end
			end)
			-- A new name is measured even if the dock hands the tab the width it had.
			hooksecurefunc("FCF_SetWindowName", function(frame)
				local tab = _G[frame:GetName() .. "Tab"]
				if tab then fitted[tab] = nil end
				-- (The game just made the tab as wide as its name: out of the dock it is the whole header.)
				if on and not frame.isDocked then FitTab(frame) end
				if on and ns.Row then ns.Row.Fill() end
			end)
			-- A whisper's icon stands off its name by whole pixels: fitted again for another scale.
			local scaled = CreateFrame("Frame")
			scaled:RegisterEvent("UI_SCALE_CHANGED")
			scaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
			scaled:SetScript("OnEvent", Shy.Clocked("chat: tabs fitted for the screen's scale", function()
				if on then FitTabs() end
			end))
			hooksecurefunc("FCFDockOverflowListButton_SetValue", OverflowRowColors)
			hooksecurefunc("FCFDock_PlaceInsertHighlight", Inserted)
			hooksecurefunc("FCFDock_HideInsertHighlight", Uninserted)
		end
		ChatFrameUtil.ForEachChatFrame(dress.Frame)
		kit:Button(ChatFrameMenuButton, C.metal, C.lit, C.hover)
		PaintOverflow()
		Insert()
	elseif was then
		ChatFrameUtil.ForEachChatFrame(dress.Reset)
	end
	-- (With the look off the piece has no panel, and stands by its window again.)
	House()
	-- Each typing row as open as its box is now (closed with either restyle off).
	ChatFrameUtil.ForEachChatFrame(Settle)
	Lay()
	-- The tab font just changed. Then the row, its tabs as wide as they now are.
	if on or was then
		FitTabs()
		if ns.Order then ns.Order.Stand(on == true) end
		if ns.Row then ns.Row.Stand(on == true) end
		if ns.Shells then ns.Shells.Stand(on == true) end
	end
	-- The kit put the covered tab's glow back with the rest of its art.
	if covered then Recolor(covered) end
	Announce()
end

-- Apply the settings to every chat window. Safe to call at any time, and again for new windows. With both restyles as
-- they were, painted over what it wears (kit:Repaint), and only what this paint leaves alone goes back to the game's.
function L.Apply()
	local db = ns.T.db
	local was, wasEdit = on, editOn
	on, editOn = db.windowSkin, db.editSkin
	if was == on and wasEdit == editOn then
		return kit:Repaint(editKit.Repaint, editKit, Paint, was, wasEdit)
	end
	kit:Restore()
	editKit:Restore()
	WASH.Off()
	Paint(was, wasEdit)
end
