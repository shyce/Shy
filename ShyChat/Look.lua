-- Restyles the chat windows as one panel through Shy.Skin kits. Switching it off restores Blizzard's art.
-- When the edit box opens, the window lifts from its foot (Shy.HUD.Lift) and the panel stays put.
--
-- Taint: the chat box runs protected slash commands. Never call an FCF_ or FCFDock_ function and never write a
-- field on a chat window, tab or the dock. Only post-hook. No frame is moved, and the only resize is a tab to its
-- name (FitTab).
-- The one exception is the dock drag in Row.lua. It calls the game's functions out of combat, at the moments
-- the game's tab does. The dock fields they write are then tainted by us.
-- Kit paint keeps its colors, so L.Apply runs again on SHY_THEME (ShyChat.lua).
--
-- Blizzard animates the alpha of its background and border, so they get empty art (CLEAR). It fades tabs too, so
-- our names, line and highlight ignore their tab's alpha.
-- Blizzard doesn't refit tabs when the font changes or a window leaves the dock, and it gives docked tabs equal
-- shares. So FitTab runs after each of its passes. A whisper window's tab keeps its fixed width.
--
-- Some looks draw chat as one of the game's clients does (the look's "chat" dress, L.Client). The windows, tabs and
-- edit boxes then keep the game's art, and only what that client draws differently is changed. Our panel is still
-- there, unseen, so everything docked to chat stays where it is.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors
local L = {}
ns.Look = L

local kit = Skin.NewKit()        -- windows, tabs and their buttons
local editKit = Skin.NewKit()    -- the edit boxes, which have a separate switch
local hooked, on, editOn

-- The game asks the dock for its tabs every frame until its scroll settles. Only passes that lay the tabs call
-- FCF_CheckShowChatFrame, so dock followers act only when that count moved (L.DockPass) or the pass was forced.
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
local STRIP, STRIP_FOOT = UI.HEAD_STRIP, 1
-- Window.lua places the toolbar in the strip under the header's lip.
L.STRIP, L.STRIP_FOOT, L.CHANNEL = STRIP, STRIP_FOOT, STRIP - UI.HEAD_LIP
L.BACKGROUND = BACKGROUND   -- for the tests
local HEAD = STRIP_FOOT + STRIP
local LEFT, RIGHT, FOOT = 6, 1, 28
-- With the button column on a side, that side extends 3 past the column's well.
local COLUMN = 36
local WELL_INSET = { -1, -1, -1, -2 }
-- The edit box's plate with default windows, inside the edit box's 32 tall rectangle.
local EDIT_INSET = { 1, 5, 4, 5 }
-- The typing row opens in OPEN seconds and closes in CLOSE after HOLD. Its seam sits SEAM_Y under the background's
-- foot and SEAM_IN in from the panel's sides. The channel's light reaches SEAM_SHARE of the way across.
local OPEN, CLOSE, HOLD = 0.1, 0.2, 1
local SEAM_Y, SEAM_IN, SEAM_ENDS, SEAM_SHARE = 2, 3, 48, 0.7
-- The tab glow is inset TAB_IN at each end, because tabs sit 1 apart. It starts LIGHT_UP over the name.
local LIGHT_UP, TAB_IN = 3, 1
-- An undocked window's name sits `inset` in from its tab's left, like a window title.
local NAME = { tall = STRIP - UI.HEAD_LIP, top = STRIP_FOOT + STRIP - UI.HEAD_LIP, inset = 10 }
-- A whisper window's icon sits `gap` off the name's left. It centers on the capitals, `caps` above the words'
-- middle. `body` is how far a bubble's body middle sits above its texture's middle, since its tail hangs below.
local ICON = { gap = 4, caps = 1.5, body = { ["Interface\\ChatFrame\\UI-ChatWhisperIcon"] = 1 } }
-- Left inset of the edit box's text: Blizzard's, and ours (aligned with the chat text).
local BLIZZARD_PAD, EDIT_PAD = 15, 5

-- Kit option tables are kept and updated in place, because a theme swap repaints every window and tab.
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
function kept.Tab(tab, frame)
	local k = kept.tabs[tab]
	if not k then
		local bg = frame.Background
		k = {
			top = { "TOP", bg, "TOP", 0, 0 },                     -- the name's band. y is set at each use
			left = { "LEFT", tab.Left, "LEFT", 0, 0 },            -- docked: between the tab's ends, past its icon
			right = { "RIGHT", tab.Right, "RIGHT", 0, 0 },
			headLeft = { "LEFT", bg, "LEFT", 0, 0 },              -- out of the dock: across the header
			headRight = { "RIGHT", bg, "RIGHT", 0, 0 },
			line = { "TOP", bg, "TOP", 0, STRIP_FOOT },           -- the panel's line under the tab
			inLeft = { "LEFT", tab, "LEFT", TAB_IN, 0 },
			inRight = { "RIGHT", tab, "RIGHT", -TAB_IN, 0 },
			over = { "TOP", tab, "TOP", 0, LIGHT_UP },            -- from over the name. Set at each use
			under = { "BOTTOM", tab.ActiveMiddle, "BOTTOM", 0, 0 },
			icon = { "RIGHT", tab, "LEFT", 0, 0 },                -- a whisper's icon. Set at each use
		}
		kept.tabs[tab] = k
	end
	return k
end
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

function kept.Pieces(name)
	local pieces = kept.pieces[name]
	if not pieces then
		pieces = {}
		for _, piece in ipairs(PIECES) do pieces[#pieces + 1] = _G[name .. piece] end
		kept.pieces[name] = pieces
	end
	return pieces
end
function kept.Column(frame)
	local k = kept.Window(frame)
	k.column = k.column or frame:GetName() .. "ButtonFrame"
	return k.column
end

local function Empty(name)
	for _, texture in ipairs(kept.Pieces(name)) do kit:Art(texture, CLEAR) end
end

-- The current look's "chat" dress, or nil when it doesn't draw chat as a game client does. The look's file explains
-- its fields.
local function Client()
	return UI.Dressed and UI.Dressed("chat") or nil
end
L.Client = Client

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

-- The panel's inset from Blizzard's background, with the button column on side "L", "R" or "" (hidden).
-- Negative is outward. The foot is the typing row's (Body). Returns one shared table per side, so never write it.
local function Inset(side)
	local inset = kept.insets[side]
	if not inset then
		inset = { side == "L" and -COLUMN or -LEFT, -HEAD, side == "R" and -COLUMN or -RIGHT, 0 }
		kept.insets[side] = inset
	end
	return inset
end

local wings = setmetatable({}, { __mode = "k" })   -- chat frame -> the panel art it shows now
local Attire, InSight
local dress = { worn = setmetatable({}, { __mode = "k" }), paint = 0, waiting = setmetatable({}, { __mode = "k" }),
	hooked = setmetatable({}, { __mode = "k" }) }

-- The panel must draw under the tab names. Art on a chat window's child draws over docked tabs at any level or
-- strata (seen in game). So the panel's frame is a child of the window's parent, at the foot of its window's band
-- (Order.lua). It is shown and hidden with the window by hand, here and in Watch.
local unders = setmetatable({}, { __mode = "k" })   -- chat frame -> the frame its panel is drawn on

-- How far the strip's words sit below its middle in the current look (UI.HeadDrop). 0 with no panel.
local drop, dropLook
local function Drop()
	local look = Shy.Theme.Look()
	if drop == nil or dropLook ~= look then
		local set = wings[GeneralDockManager.selected or DEFAULT_CHAT_FRAME] or wings[DEFAULT_CHAT_FRAME]
		drop, dropLook = set and UI.HeadDrop(set) or 0, look
	end
	return drop
end
L.Drop = Drop

-- A panel was drawn in a new look (h.onHead). Tabs already placed for another drop are placed again. A nil `drop` means
-- nothing has been placed yet.
local function Redropped(now)
	if on ~= true or drop == nil or drop == now then return end
	local was = drop
	drop = nil
	if Drop() ~= was then dress.Relay() end
end

-- Returns top, tall of a tab name's band. Its top moves down twice the drop so its middle moves by the drop.
local function NameBand()
	local lip = UI.HEAD_LIP + 2 * Drop()
	return STRIP_FOOT + STRIP - lip, STRIP - lip
end

local function Under(frame)
	local under = unders[frame]
	if not under then
		under = CreateFrame("Frame", nil, frame:GetParent())
		under.isUnder = true
		-- One seed for every chat window, so switching tabs shows the same panel.
		under.shySeedKey = "ShyChatWindow"
		under:SetAllPoints(frame)
		ns.Order.Ground(under, frame)
		unders[frame] = under
		local immersion = Shy.Immersion
		if immersion and immersion.Watch then immersion.Watch("chat", under, "housing") end
	end
	under:SetShown(on == true and frame:IsShown())
	return under
end
L.Under = Under
function L.Panel(frame) return unders[frame] end
-- Returns the panel's fill, edge and fill color as drawn now. Nil with no panel.
function L.Ground(frame)
	local set = on == true and wings[frame]
	local fill = set and set.fill
	if not fill then return nil end
	if Client() then return frame.Background, frame.Background, L.Color(frame) end
	local look = set.look
	if look and look.fillPaint then return fill, set.outline or fill, look.fillPaint() end
	return fill, set.outline or fill, UI.GroundColor()
end

-- The first window is the HUD piece (the default chat frame, which Edit Mode places). Docked windows sit on it.
-- Only SetPointBase, SetSize and engine sizing touch the window. No chat function is called.
local piece                                           -- the first window as a Shy.HUD box
local grabs = setmetatable({}, { __mode = "k" })      -- chat frame -> the handle under its strip

local function Movable()
	return on == true and ns.T.db.move == true
end

local function GripRegion()
	if not Movable() then return nil end
	local set = wings[GeneralDockManager.selected or DEFAULT_CHAT_FRAME]
	return set and kit:Outline(set) or nil
end

-- What covers each edge of the panel on a higher layer. That edge's handle must sit over it, or it would hide the
-- handle. On top it's the highest tab, on the foot Blizzard's edit box, and nothing on the sides.
-- Called for every handle several times a second, so it allocates nothing.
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
		local row = ns.Row and ns.Row.Above()
		local at = row and row:GetFrameLevel()
		if at and (not level or at > level) then highest = row end
		return highest
	end
	return GripBox(GeneralDockManager.selected or DEFAULT_CHAT_FRAME) or GripBox(DEFAULT_CHAT_FRAME)
end

-- A window out of the dock gets a grip on all sides like the docked piece. It sizes and saves the way Blizzard's
-- corner does.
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
		-- The game's window lock isn't checked, only the screen lock. A window that holds (Shells.lua) can't be
		-- grabbed by its edges either.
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

-- Sitting over the edit box isn't enough to win the mouse. Each press raises the box over its layer until the grip
-- refreshes. So the box gives up the mouse at its right end, where text never reaches, measured from `region`'s
-- edge. Without a region the box takes the mouse back.
local function Yield(frame, region)
	local box = frame.editBox
	if InCombatLockdown() and box:IsProtected() then return end
	-- The original insets are kept, because every paint takes the mouse back first.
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
	if not relooked[box] then
		relooked[box] = true
		local function Relook()
			C_Timer.After(0, function() grip:Follow() end)
		end
		box:HookScript("OnShow", Relook)
		box:HookScript("OnHide", Relook)
		box:HookScript("OnMouseDown", Relook)
	end
	-- A button column on that side widens the panel, so the box may end short of the corner.
	local give = grip.core
	local edge, right = region:GetRight(), box:GetRight()
	if edge and right and not issecretvalue(edge) and not issecretvalue(right) then give = math.max(0, give + right - edge) end
	box:SetHitRectInsets(was[1], was[2] + give, was[3], was[4])
end

-- What shows and hides with chat's "when it shows" rule. One list, refilled in place. Chat stays up while you
-- type, so edit box focus changes refresh the rule.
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

function L.Ruled() return piece ~= nil end

-- Uses the id ShyCore uses for this frame, so a place set in Edit Mode is kept.
local function Piece(frame)
	if piece then return piece end
	piece = Shy.HUD.Adopt(frame, { id = "game." .. frame:GetName(), title = "Chat", editMode = true, plain = true,
		shows = { frames = Rule.Frames, hold = Rule.Typing } })
	if Shy.HUD.Grip then
		grip = Shy.HUD.Grip(piece, { size = true, over = GripRegion, above = GripAbove,
			seen = function() return frame end })
	end
	return piece
end

-- The handle sits under the strip. Tabs and the toolbar sit higher, so they keep the mouse.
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

local function ChannelColor(editBox)
	local chatType = editBox:GetChatType()
	local key = chatType == "CHANNEL" and ("CHANNEL" .. (editBox:GetChannelTarget() or "")) or chatType
	local info = ChatTypeInfo[key] or ChatTypeInfo[chatType]
	if info then return info.r, info.g, info.b end
end

-- The rect a window's panel is drawn to with the edit box restyled. Its foot drops by whole units so the panel's
-- edge stays crisp as it glides. The docked windows lift by the same amount (Shy.HUD.Lift).
local bodies = setmetatable({}, { __mode = "k" })   -- chat frame -> its rect
-- chat frame -> { at = how open (0 to 1), to, closeAt, drop = the panel's foot down by, up = the lines up by }
local feet = setmetatable({}, { __mode = "k" })
local rows = setmetatable({}, { __mode = "k" })     -- chat frame -> its seam and channel light

local function Foot(frame)
	local foot = feet[frame]
	if not foot then
		foot = { at = 0, to = 0 }
		feet[frame] = foot
	end
	return foot
end

local function Band(frame)
	local set, foot = wings[frame], Foot(frame)
	local tall = (foot.drop or 0) + (foot.up or 0)
	if set and set.look then UI.LookZones(set.look, nil, tall > SEAM_Y and tall - SEAM_Y or 0) end
end

local function Drop(frame, drop)
	local body, bg = bodies[frame], frame.Background
	body:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, -drop)
	body:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, -drop)
	Foot(frame).drop = drop
	Band(frame)
end

-- Moves the newest line's foot `up` above the window's. The older lines move with it.
local function LiftLines(frame, up)
	local first = frame.visibleLines and frame.visibleLines[1]
	if first then first:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, up) end
end

-- The game anchors its lines again when the window or its font changes size.
local function Relined(frame)
	local up = Foot(frame).up or 0
	if up > 0 then LiftLines(frame, up) end
end

-- Makes room for the typing row inside an undocked window: its lines, its box and the row's seam go up by `up`.
-- The window and its panel stay, so nothing docked under it moves and the game never saves another size.
local function Raise(frame, up)
	local foot, box = Foot(frame), frame.editBox
	if up == (foot.up or 0) or (InCombatLockdown() and box:IsProtected()) then return end
	if not foot.hung then
		-- The game's anchors for the box.
		foot.hung = {}
		for i = 1, box:GetNumPoints() do foot.hung[i] = { box:GetPoint(i) } end
	end
	for _, at in ipairs(foot.hung) do box:SetPoint(at[1], at[2], at[3], at[4], at[5] + up) end
	if not foot.heard and frame.AddOnDisplayRefreshedCallback then
		foot.heard = true
		frame:AddOnDisplayRefreshedCallback(Relined)
	end
	foot.up = up
	if up == 0 then foot.hung = nil end
	LiftLines(frame, up)
	if rows[frame] then rows[frame].Stand(up) end
	Band(frame)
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

local function Hairline(row, r, g, b, a)
	local line = {}
	for i = 1, 3 do
		local t = row:CreateTexture(nil, "ARTWORK")
		t:SetColorTexture(1, 1, 1, 1)
		t:SetHeight(1)
		line[i] = t
	end
	Shy.Gradient(line[1], "HORIZONTAL", r, g, b, 0, r, g, b, a)
	line[2]:SetVertexColor(r, g, b, a)
	Shy.Gradient(line[3], "HORIZONTAL", r, g, b, a, r, g, b, 0)
	line[1]:SetWidth(SEAM_ENDS)
	line[3]:SetWidth(SEAM_ENDS)
	line[2]:SetPoint("TOPLEFT", line[1], "TOPRIGHT")
	line[2]:SetPoint("BOTTOMRIGHT", line[3], "BOTTOMLEFT")
	return line
end

local function Reach(row)
	local frame = row.frame
	local width = frame.Background:GetWidth()
	if not width or issecretvalue(width) then return end
	local inset = row.inset
	row.light:SetWidth(math.max(1, (width - inset[1] - inset[3] - 2 * SEAM_IN) * SEAM_SHARE))
end

-- Where the box's words sit, for a look that frames them itself. Returns insets from the panel's edges and the
-- words' middle below the row band's top. Nil while the box isn't laid out.
local TEXT_RIGHT = 13   -- the right text inset (IndentText)
local function Field(frame, h)
	local box, bg, to = frame.editBox, frame.Background, h.to
	local l, r = to:GetLeft(), to:GetRight()
	local el, er, eb, et, bb = box:GetLeft(), box:GetRight(), box:GetBottom(), box:GetTop(), bg:GetBottom()
	local ks, ts = box:GetEffectiveScale(), to:GetEffectiveScale()
	if issecretvalue(l) or issecretvalue(r) or issecretvalue(el) or issecretvalue(er)
		or issecretvalue(eb) or issecretvalue(et) or issecretvalue(bb)
		or issecretvalue(ks) or issecretvalue(ts) then return end
	if not (l and r and el and er and eb and et and bb and ks and ts and ts > 0) then return end
	local k = ks / ts   -- box units to panel units
	return { left = el * k - l + EDIT_PAD * k, right = r - er * k + TEXT_RIGHT * k, mid = (bb + (Foot(frame).up or 0) - SEAM_Y - (eb + et) / 2) * k }
end

local VOICES = { SAY = "say", YELL = "yell", WHISPER = "whisper", BN_WHISPER = "whisper", EMOTE = "emote" }
local function Speak(frame)
	local set = wings[frame]
	if not (set and set.look) or Client() then return end
	local box = frame.editBox
	local r, g, b = ChannelColor(box)
	-- A new table each time. The look keeps the last one and refits only when it changes.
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
		row.laidAlpha, row.laidShown = 0, false
		-- The seam is anchored under this: the panel's foot, or higher while the lines are up.
		row.base = CreateFrame("Frame", nil, row)
		row.base:SetHeight(1)
		function row.Stand(up)
			row.base:SetPoint("BOTTOMLEFT", frame.Background, "BOTTOMLEFT", 0, up)
			row.base:SetPoint("BOTTOMRIGHT", frame.Background, "BOTTOMRIGHT", 0, up)
		end
		row.Stand(Foot(frame).up or 0)
		rows[frame] = row
	end
	row.inset = inset
	local bg = row.base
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

-- The first window and the ones docked with it. The game marks a docked window with 1, not true.
local function Docked(frame)
	return frame == DEFAULT_CHAT_FRAME or (frame.isDocked and true or false)
end

-- Docked windows share the most open box, which lifts the piece. An undocked window's lines move up inside it (Raise).
-- The panels' feet drop inside the lift (HUD.Lift's `foot`). One step apart, the info bar docked under the panel
-- measures a foot too low as the row closes, finds no room on screen and flips to the top.
local laid = { docked = 0, lift = 0, lifted = nil, live = false, closing = false }
local function Feet()
	local docked, lift, live = laid.docked, laid.lift, laid.live
	local client = Client()
	for frame, foot in pairs(feet) do
		local open = live and Ease(Docked(frame) and docked or foot.at) or 0
		if bodies[frame] then
			local seated = Docked(frame)
			local drop = seated and lift or 0
			if drop ~= foot.drop then Drop(frame, drop) end
			Raise(frame, seated and 0 or math.floor(FOOT * open + 0.5))
		end
		local row = rows[frame]
		if row then
			-- Fades in late as it rises from under the panel's foot. A look that draws the row itself (UI.LookOwnsFoot)
			-- hides it, and so does one where the edit box has a client's frame.
			local set = wings[frame]
			local alpha = open * open
			local show = open > 0 and not client and not (set and set.look and UI.LookOwnsFoot(set.look))
			if row.laidAlpha ~= alpha then
				row.laidAlpha = alpha
				row:SetAlpha(alpha)
			end
			if row.laidShown ~= show then
				row.laidShown = show
				row:SetShown(show)
			end
		end
	end
end

-- Whether the edit boxes stay under their windows, visible while idle, as the game has them (`idle` in the look's chat
-- dress). Only while nothing is docked under the chat and there's room for the box above the screen's bottom edge.
-- Otherwise the chat lifts to make room for the box as you type.
function L.BoxStays()
	local client = on and editOn and Client()
	if not (client and client.idle) then return false end
	if piece and Shy.HUD.Stacked(piece, "BOTTOM") > 0 then return false end
	local frame = DEFAULT_CHAT_FRAME
	local bottom, tall, scale = frame:GetBottom(), frame.editBox:GetHeight(), frame:GetEffectiveScale()
	if issecretvalue(bottom) or issecretvalue(tall) or issecretvalue(scale) or not bottom then return false end
	local lifted = Shy.HUD.Lifted(frame) * UIParent:GetEffectiveScale() / scale
	return bottom - lifted >= tall
end

local function Lay()
	local docked = 0
	for frame, foot in pairs(feet) do
		if Docked(frame) then docked = math.max(docked, foot.at) end
	end
	laid.stays = L.BoxStays()
	local live = on and editOn and not laid.stays
	laid.docked, laid.live = docked, live
	laid.lift = live and math.floor(FOOT * Ease(docked) + 0.5) or 0
	if piece and laid.lift ~= laid.lifted then
		laid.lifted = laid.lift
		Shy.HUD.Lift(piece, laid.lift, Feet)
	else
		Feet()
	end
end

local function Typing(box)
	if not box:IsShown() then return false end
	if box:HasFocus() then return true end
	local text = box:GetText()
	return not issecretvalue(text) and text ~= nil and text ~= ""
end

-- In a dressed look the edit box keeps the client's frame, shown while you type. With chat style "im" the game also
-- shows an idle box, right where things dock under the chat, so an idle one is hidden unless L.BoxStays.
local function BoxArt(frame)
	local client = editOn and Client()
	if not client then return end
	local name = frame.editBox:GetName()
	local alpha = (not on or Typing(frame.editBox) or L.BoxStays()) and 1 or 0
	for i, suffix in ipairs(EDIT_ART) do
		-- The last three are the light round a focused box, which not every client has.
		editKit:Fade(_G[name .. suffix], (i <= 3 or client.focus) and alpha or 0)
	end
end

-- With chat style "im" the game keeps the idle edit box shown but invisible, just under the panel. The info bar
-- docks there, so a click on it would focus the box and open chat. So the idle box's mouse is off unless you can see it.
local hushed = setmetatable({}, { __mode = "k" })   -- edit box -> true while its mouse is disabled
local function Hush(frame)
	local box = frame.editBox
	if InCombatLockdown() and box:IsProtected() then return end
	local quiet = (on == true and editOn and not Typing(box) and not L.BoxStays()) and true or false
	if quiet == (hushed[box] == true) then return end
	hushed[box] = quiet or nil
	box:EnableMouse(not quiet)
end

local glider = CreateFrame("Frame")
glider:Hide()
function laid.CloseCheck()
	laid.closing = false
	local now, soonest, due = GetTime(), nil, false
	for _, foot in pairs(feet) do
		local at = foot.closeAt
		if at then
			if now >= at then
				foot.to, foot.closeAt = 0, nil
				due = true
			elseif not soonest or at < soonest then
				soonest = at
			end
		end
	end
	if due then glider:Show() end
	if soonest then
		laid.closing = true
		C_Timer.After(math.max(0, soonest - now), laid.CloseCheck)
	end
end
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
		if foot.at ~= foot.to then busy = true end
	end
	if moved then Lay() end
	-- The box hangs from the lifted foot, so the corner grip's handles refresh.
	if landed and grip then grip:Follow() end
	if landed and ns.Order and ns.Order.Laid then ns.Order.Laid() end
	if not busy then self:Hide() end
end))

local function Want(frame)
	local foot = Foot(frame)
	if on and editOn and Typing(frame.editBox) then
		foot.to, foot.closeAt = 1, nil
	elseif foot.to == 1 and not foot.closeAt then
		foot.closeAt = GetTime() + HOLD
		if not laid.closing then
			laid.closing = true
			C_Timer.After(HOLD, laid.CloseCheck)
		end
	end
	Speak(frame)   -- typed in or only holding text
	BoxArt(frame)
	Hush(frame)
	if foot.at ~= foot.to then glider:Show() end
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

-- Sets the row at once, with no glide, when a setting changes.
local function Settle(frame)
	Attend(frame)
	local foot = Foot(frame)
	foot.closeAt = nil
	foot.to = (on and editOn and Typing(frame.editBox)) and 1 or 0
	foot.at = foot.to
	Hush(frame)
end

-- The open tab's line for an undocked window. It's a core mark in each look's style, shown while the tab is
-- selected (TabColors).
local marked = setmetatable({}, { __mode = "k" })   -- tab -> its mark
local covered   -- the window a docked conversation is open over (L.Aside)

-- The row a window's tab sits in (Row.lua), with the look on. The dock's for a docked window, or its shell's for
-- one of several undocked windows together. Nil for a window alone.
local function Rowed(frame)
	local row = ns.Row
	return on == true and row ~= nil and row.Rowed(frame) or nil
end

local function TabMark(frame)
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	local set, was = wings[frame], marked[tab]
	local rowed = Rowed(frame)
	local mark = on and not rowed and not Client() and set and set.line and kit:Mark(tab, set.line).mark or nil
	if was and was ~= mark then was:Hide() end
	marked[tab] = mark
	if on then kit:Fade(tab.ActiveMiddle, (mark or rowed) and 0 or 1) end
	if not mark then return end
	mark:Span(tab, tab, TAB_IN)
	mark:SetShown(tab.ActiveMiddle:IsShown() and frame ~= covered)
end
function L.TabMark(tab) return marked[tab] end

-- Returns "L", "R" or "" (hidden). `sided` keeps the side each panel was last fitted for.
local function Side(frame)
	if not frame.buttonFrame:IsShown() then return "" end
	return frame.buttonSide == "right" and "R" or "L"
end
local sided = setmetatable({}, { __mode = "k" })

-- A window's color and alpha, picked in the game's tab menu (Background), drawn over the panel's ground.
-- The game's default (black at a quarter alpha) adds nothing. More solid black darkens it.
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
function L.Color(frame)
	local t = WASH.Picked(frame)
	return t[1], t[2], t[3]
end
-- A dressed window keeps the game's background, in the color and alpha picked for it. The Background setting then
-- thins it by `share`. That goes on the art's color, because the game animates its alpha.
WASH.thin = setmetatable({}, { __mode = "k" })   -- chat frame -> the share its art is thinned to
function WASH.Thin(frame, share)
	share = math.min(1, share)
	if (WASH.thin[frame] or 1) == share and share == 1 then return end
	WASH.thin[frame] = share < 1 and share or nil
	local t = WASH.Picked(frame)
	for i = 1, 2 do
		for _, art in ipairs(kept.Pieces(i == 1 and frame:GetName() or kept.Column(frame))) do
			art:SetVertexColor(t[1], t[2], t[3], share)
		end
	end
end
function WASH.Whole()
	for frame in pairs(WASH.thin) do WASH.Thin(frame, 1) end
end
-- How solid a dressed window's background is compared with the client's. 1 with the default Background setting.
function WASH.Share(frame)
	local chrome = UI.ChromeScale and UI.ChromeScale(Under(frame), "bodyBg") or 1
	-- Rounded to a thousandth, so the default setting gives exactly 1.
	return math.floor(Shy.Theme.Strength() * 1e5 / Shy.Theme.STRENGTH * chrome + 0.5) / 1000
end
function WASH.Lay(frame)
	local wash = WASH.washes[frame]
	local t, alpha = WASH.Picked(frame), 0
	local client = on and Client()
	if client then
		local share = WASH.Share(frame)
		WASH.Thin(frame, share)
		-- More solid than the client's: our wash under it adds the rest.
		if share > 1 and t[4] < 1 then alpha = (math.min(1, t[4] * share) - t[4]) / (1 - t[4]) end
	elseif on then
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
	if client then
		wash:SetAllPoints(frame.Background)
		wash:SetColorTexture(t[1], t[2], t[3], alpha)
		wash:Show()
		return
	end
	wash:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1], -(set and set.headLine or inset[2]))
	wash:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3], inset[4])
	local bg = UI.ChromeScale and UI.ChromeScale(Under(frame), "bodyBg") or 1
	wash:SetColorTexture(t[1], t[2], t[3], alpha * bg)
	wash:Show()
end
function WASH.Off()
	for _, wash in pairs(WASH.washes) do wash:Hide() end
	WASH.Whole()
end
function L.Washed(frame) return WASH.washes[frame] end
-- The game calls both as it lays out windows and at every step of its color picker.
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

-- The piece's housing must be the visible docked window's panel. Otherwise things docked to the piece, like the
-- info bar, anchor to the bare chat frame. That is narrower than the panel and sits higher.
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
		local key = "wing" .. side .. (editOn and "Foot" or "")
		local mine = kept.Window(frame).wings
		local opts = mine[key]
		if not opts then
			opts = { key = key, inset = Inset(side), panel = true, cap = true, title = STRIP, hud = true, is = "chat" }
			mine[key] = opts
		end
		opts.to = editOn and Body(frame) or frame.Background
		drop = nil
		set = kit:Plate(Under(frame), opts)
		if set.look then set.look.onHead = Redropped end
	end
	if editOn and not Client() then Row(frame, Inset(side)) end
	local was = wings[frame]
	if was and was ~= set then
		for _, region in ipairs(was) do region:Hide() end
		if was.outline then was.outline:Hide() end
	end
	wings[frame] = set
	drop = nil
	TabMark(frame)
	Band(frame)
	-- Edit Mode outlines the panel rather than the message frame.
	if frame ~= DEFAULT_CHAT_FRAME then Shy.HUD.SetHousing(frame, set and kit:Outline(set) or nil) end
	if frame == DEFAULT_CHAT_FRAME or frame.isDocked then House() end
	Grab(frame, set)
	WASH.Lay(frame)
	if Shy.Chrome then
		local host = (frame.isDocked and DEFAULT_CHAT_FRAME) or frame
		local chatBox = Shy.HUD.Adopted(host)
		if chatBox then
			Shy.Chrome.Bind(chatBox, Under(frame), nil, function() WASH.Lay(frame) end)
		end
	end
	if ns.Order and ns.Order.Laid then ns.Order.Laid() end
end
-- Timed, because fitting a panel is the costliest thing chat does.
Wing = Shy.Clocked("chat: a window's panel fitted", Wing)

local watched = setmetatable({}, { __mode = "k" })
local frameOf = setmetatable({}, { __mode = "k" })   -- tab -> its chat frame
-- Windows that got lines while hidden or covered. Their name is gold until opened.
local unread = setmetatable({}, { __mode = "k" })
local TabColors

function L.Unread(frame) return unread[frame] == true end

-- A conversation docked in chat can be open over this window (Whispers.lua). Its tab then reads as not open, and
-- new lines count as news.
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

local function Watch(frame)
	if watched[frame] then return end
	watched[frame] = true
	local tab = _G[frame:GetName() .. "Tab"]
	if tab then frameOf[tab] = frame end
	hooksecurefunc(frame, "AddMessage", function(self, _, _, _, _, _, _, _, event)
		if (self:IsVisible() and self ~= covered) or unread[self] then return end
		-- Loot and the like on the Party tab isn't news.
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
	-- Refits once for the column's new side, however many events say so. A hidden window refits when it shows.
	local function Column()
		if on and frame:IsShown() and Side(frame) ~= sided[frame] then Wing(frame) end
	end
	frame.buttonFrame:HookScript("OnShow", Column)
	frame.buttonFrame:HookScript("OnHide", Column)
	-- OnShow/OnHide don't fire for a column whose window isn't visible: refit when the window shows.
	frame:HookScript("OnShow", Fit)
	-- Every window is checked each time. One hidden along with the whole UI fires nothing.
	local function Follow()
		for window, under in pairs(unders) do under:SetShown(on == true and window:IsShown()) end
		if frame == DEFAULT_CHAT_FRAME or frame.isDocked then House() end
		if ns.Order then ns.Order.Stir() end
	end
	frame:HookScript("OnShow", Follow)
	frame:HookScript("OnHide", Follow)
end

-- Window.lua calls this after hiding or showing columns. Hidden windows refit as they show (Watch). Refitting all
-- would redress ten panels each time the mouse enters or leaves chat.
function L.Refit()
	if not on then return end
	for frame in pairs(watched) do
		if frame:IsShown() and Side(frame) ~= sided[frame] then Wing(frame) end
	end
end

local solid = {}   -- region -> whether it ignored its parent's alpha before

local function Solid(region)
	if not region or solid[region] ~= nil then return end
	solid[region] = region:IsIgnoringParentAlpha()
	local faded = Shy.Immersion and Shy.Immersion.Faded()
	region:SetIgnoreParentAlpha(not faded or solid[region])
end

Shy:On("SHY_IMMERSION_FADE", function(faded)
	for region, was in pairs(solid) do region:SetIgnoreParentAlpha(not faded or was) end
end)

local tiled = {}   -- texture -> whether Blizzard tiled its art

-- Blizzard tiles a tab's middle art; a glow has to be stretched instead.
local function Stretch(texture)
	if tiled[texture] == nil then tiled[texture] = texture:GetHorizTile() end
	texture:SetHorizTile(false)
end

local shadows = {}   -- a tab's name -> Blizzard's shadow. `on` is true while ours is set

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

-- An unselected tab's name sits this far from the palette's dim toward its text color.
local QUIET = 0.3

local function NameColor(bright)
	local text, dim = UI.colors.text, UI.colors.dim
	if bright then return text[1], text[2], text[3] end
	return dim[1] + (text[1] - dim[1]) * QUIET, dim[2] + (text[2] - dim[2]) * QUIET, dim[3] + (text[3] - dim[3]) * QUIET
end
L.NameColor = NameColor
-- A gold tab with news blends this far toward plain ink under the mouse.
L.ANSWER = 0.5

-- Post-hook on FCFTab_UpdateColors. A whisper tab (selectedColorTable) keeps Blizzard's colors.
function TabColors(tab, selected)
	if not on then return end
	-- The game lights a docked window's hidden tab, so its flash is cleared here.
	local docked = frameOf[tab]
	local row = docked and Rowed(docked)
	if row then
		if marked[tab] then marked[tab]:Hide() end
		tab.glow:SetVertexColor(0, 0, 0, 0)
		return row.Paint()
	end
	if Client() then
		-- Keeps the game's colors. Only the glow may have been hidden above.
		local c = tab.selectedColorTable or DEFAULT_TAB_SELECTED_COLOR_TABLE
		tab.glow:SetVertexColor(c.r, c.g, c.b, 1)
		return
	end
	if not kit:Has(tab.ActiveMiddle) then return end
	if covered ~= nil and frameOf[tab] == covered then selected = false end
	if marked[tab] then marked[tab]:SetShown(selected and true or false) end
	local own = tab.selectedColorTable
	if own then
		tab.HighlightMiddle:SetVertexColor(own.r * LIGHT, own.g * LIGHT, own.b * LIGHT)
		return
	end
	local alert, light = UI.colors.alert, Shy.Theme.light
	tab.HighlightMiddle:SetVertexColor(C.hover[1] * LIGHT, C.hover[2] * LIGHT, C.hover[3] * LIGHT)
	-- With no panel the tab's art is the line, and a tint would show it again, so it's tinted only then.
	if not marked[tab] then tab.ActiveMiddle:SetVertexColor(light[1], light[2], light[3]) end
	tab.ActiveLeft:SetVertexColor(C.hover[1], C.hover[2], C.hover[3])
	tab.glow:SetVertexColor(alert[1], alert[2], alert[3])
	local name = tab:GetFontString()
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

-- Blizzard animates the alpha of an overflow row's glow, so it gets new art, not a fade.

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
	if not on or Client() then return end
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

local tabOf = setmetatable({}, { __mode = "k" })   -- chat frame -> its tab

local function TabFor(frame)
	local tab = tabOf[frame]
	if not tab then
		tab = _G[frame:GetName() .. "Tab"]
		tabOf[frame] = tab
	end
	return tab
end

-- Hides the game's tab for a docked window while the row (Row.lua) has one.
function L.Veil(frame)
	local tab = TabFor(frame)
	if not (on and tab) then return end
	local alpha = Rowed(frame) and 0 or 1
	kit:Fade(tab:GetFontString(), alpha)
	kit:Fade(tab.HighlightMiddle, alpha)
	kit:Fade(tab.conversationIcon, alpha)
	if Client() then
		for _, key in ipairs(TAB_ART) do kit:Fade(tab[key], alpha) end
	end
	Recolor(frame)
end

-- The header where no tab sits drags the chat, like the strip under it.
function L.Handle(frame)
	local box = Piece(DEFAULT_CHAT_FRAME)
	if box then Shy.HUD.Manage(box, frame, nil, Movable) end
end

-- For the shells (Shells.lua): the chat as the HUD piece ShyCore moves.
-- The only lock is the screen's. It holds the chat, the game's dock, and every window that was undocked when the
-- screen was locked (Shells.Held). Held windows stay put but still take and give up tabs. Read only here in chat.
function L.Locked() return Shy.HUD.Holding() end

function L.CanTake()
	-- Built into another piece, it moves with that one, not alone.
	local HUD = Shy.HUD
	if not (Movable() and piece) or HUD.Leader(piece) or InCombatLockdown() then return false end
	return not L.Locked() and not HUD.IsHeld(piece)
end
-- `x`, `y` is where the header's start should sit, as StandBy takes it. Setting it as a saved place first would
-- snap it back mid-carry when saved places take hold.
function L.Take(x, y)
	-- Held at once and kept to the mouse. It lines up only on release.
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
-- Places the chat with its background's top left at x, y, in UIParent's units.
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

function L.ToldLocked()
	if piece and Shy.HUD.OnLocked then Shy.HUD.OnLocked(piece) end
end

function L.SettleTabs(glide)
	if ns.Row then ns.Row.Settle(glide) end
end
-- `frame` is an undocked window, for its shell's row. Nil means the dock's row.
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

-- The row makes room where a carried window would dock (Row.Aim). The game's insert mark sits by its hidden tabs,
-- so it's hidden too.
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
	if Client() then return end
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
		-- At Blizzard's margin of 24.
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

-- Returns the room a whisper tab's icon takes, its gap from the name and its rise (ICON), each in whole pixels at
-- the tab's scale. Returns 0 alone with no icon.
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

-- The game also places the icon, below the name's middle, each time the window changes recipient. So it's placed
-- again at every paint and every fit that moves the name.
local function PlaceIcon(tab, name, k, gap, rise)
	local icon = tab.conversationIcon
	if not (icon and gap) then return end
	local at = k.icon
	at[2], at[4], at[5] = name, -gap, rise
	kit:Place(icon, nil, nil, at)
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

-- A dressed look keeps the game's tab. The clients' tabs differ only in how far the end pieces reach past the tab,
-- and the rest of the art is anchored to those.
local GAME_OUT = 2
local function ClientTab(tab, frame, client)
	ResetTab(tab)
	local out = client.tab.out
	if out ~= GAME_OUT then
		kit:Place(tab.Left, nil, nil, { "BOTTOMLEFT", tab, "BOTTOMLEFT", -out, 0 })
		kit:Place(tab.Right, nil, nil, { "BOTTOMRIGHT", tab, "BOTTOMRIGHT", out, 0 })
	end
	L.Veil(frame)
end

local function PaintTab(tab, housed, frame)
	local client = Client()
	if client then return ClientTab(tab, frame, client) end
	local name = tab:GetFontString()
	-- Otherwise the tab's state font would come back over the text on release.
	kit:ButtonFont(tab, UI.TitleFont())
	-- Measured from the panel, not the tab. The game sets tabs in its scrolling part higher than the first.
	local top, tall = NameBand(frame)
	local k = kept.Tab(tab, frame)
	local room, gap, rise = IconRoom(tab)
	k.top[5], k.left[4], k.over[2] = top, room, name
	kit:Place(name, nil, tall, k.top, k.left, k.right)
	PlaceIcon(tab, name, k, gap, rise)
	for _, key in ipairs(TAB_ART) do kit:Hide(tab[key]) end
	-- Blizzard shows this while the tab is selected. With a panel it fades out and TabMark lights the line instead.
	-- With no panel it is the line. The glow rises from it either way.
	kit:Art(tab.ActiveMiddle, WHITE, kept.BLEND)
	kit:Place(tab.ActiveMiddle, nil, UI.LineHeight(tab), k.line, k.inLeft, k.inRight)
	kit:Art(tab.ActiveLeft, UI.GLOSS, kept.GLOSS)
	kit:Place(tab.ActiveLeft, nil, nil, k.over, k.under, k.inLeft, k.inRight)
	kit:Art(tab.HighlightMiddle, Shy.Brand.GLOW, kept.ADD)
	Stretch(tab.HighlightMiddle)
	kit:Place(tab.HighlightMiddle, nil, nil, k.over, k.under, k.inLeft, k.inRight)
	-- Blizzard animates this alert flash's alpha, so it gets new art, not a fade.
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

-- FitTab sizes a tab with the math of PanelTemplates_TabResize: the name, TAB_SIDES around it and the tab's
-- padding, never narrower than its two end pieces. Sets widths only. Returns true when it sized the tab.
local TAB_SIDES = 20

-- Out of the dock a window's tab is its whole header. So a drag anywhere on it moves the window the game's way, and
-- dropping it on chat docks it.
local UNDOCKED_IN = 2   -- the game sets an undocked tab this far in from its background's left
local named = setmetatable({}, { __mode = "k" })    -- window out of the dock -> how wide its name is, as last measured
local function PlaceName(frame, tab, name, whole, room, gap, rise)
	local y, tall = NameBand(frame)
	-- What was last placed is kept on the tab, so an unchanged name isn't placed again.
	local k = kept.Tab(tab, frame)
	if k.placed == dress.paint and k.whole == whole and k.y == y and k.room == room and k.gap == gap and k.rise == rise then return end
	k.placed, k.whole, k.y, k.room, k.gap, k.rise = dress.paint, whole, y, room, gap, rise
	if on then PlaceIcon(tab, name, k, gap, rise) end
	k.top[5] = y
	if whole then
		-- A name is cut only when it's wider than its window.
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
	local name = tab:GetFontString()
	local padding = tab.sizePadding or 0
	local ends = tab.Left:GetWidth() + tab.Right:GetWidth()
	-- A dressed look's tabs are the game's, each as wide as its name out of the dock.
	local client = on and Client()
	if (client or not on) and frame.isDocked and not frame.isStaticDocked then
		local width = math.max(GeneralDockManager.scrollFrame.dynTabSize, ends)
		name:SetWidth(width - TAB_SIDES - padding)
		tab:SetWidth(width)
		return true
	end
	local had = name:GetWidth()
	name:SetWidth(0)   -- unbounded, to measure the whole name
	local wide = name:GetStringWidth()
	if issecretvalue(wide) then
		name:SetWidth(had)   -- a secret width: keep Blizzard's
		return
	end
	if client then
		-- Docked it's unseen under the row, and as wide as the game makes it.
		local around = (frame.isDocked and TAB_SIDES or client.tab.sides) + padding
		local width = math.max(wide + around, ends)
		named[frame] = not frame.isDocked and width or nil
		name:SetWidth(width - around)
		tab:SetWidth(width)
		return true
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

-- Returns the x where an undocked window's name ends, or nil if the header isn't ours or the value is secret.
function L.NameRight(frame)
	local wide = named[frame]
	if not (on and wide) or frame.isDocked then return nil end
	local left = frame.Background:GetLeft()
	if not left or issecretvalue(left) then return nil end
	if Client() then return left + UNDOCKED_IN + wide end   -- where the tab ends
	return left + NAME.inset + wide
end

-- Blizzard's dock pass resets shared tabs and can run every frame. So a tab is remeasured only when its width
-- changed since its last fit.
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

local sizedFollowed = setmetatable({}, { __mode = "k" })
local function FollowSize(frame)
	if sizedFollowed[frame] then return end
	sizedFollowed[frame] = true
	frame:HookScript("OnSizeChanged", function(self)
		if on and not self.isDocked then FitTab(self) end
		if on and ns.Shells then ns.Shells.Follows(self) end
	end)
end

-- A hidden window is dressed as it shows (Watch), once per paint. A hidden tab is dressed as it shows if this
-- paint is still current.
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

-- Shows the game's resize corner in a dressed look, but not on a window the screen lock holds.
function L.Corner(frame)
	if not (on and Client() and dress.worn[frame] == dress.paint) then return end
	local Sh = ns.Shells
	local alpha = Movable() and Sh and Sh.Held(frame) and 0 or 1
	for _, getter in ipairs(BUTTON_ART) do kit:Fade(frame.ResizeButton[getter](frame.ResizeButton), alpha) end
end

-- Changes the parts where that client's chat window differs from this game's.
local function ClientWindow(frame, client)
	if not client.column then Empty(kept.Column(frame)) end
	if Movable() and frame ~= DEFAULT_CHAT_FRAME and frame:IsShown() then Float(frame) end
	L.Corner(frame)
	if client.scroll then ScrollBar(frame.ScrollBar) end
	local bottom, button = client.bottom, frame.ScrollToBottomButton
	if not bottom then return end
	local at = { "BOTTOMRIGHT", button, "BOTTOMRIGHT", bottom.x, bottom.y }
	for i, getter in ipairs(BUTTON_ART) do
		local art = button[getter](button)
		kit:Art(art, bottom.art[i], i == 3 and kept.ADD or kept.BLEND)
		kit:Place(art, bottom.w, bottom.h, at)
	end
	kit:Art(button.Flash, bottom.flash, kept.BLEND)
	kit:Place(button.Flash, bottom.w, bottom.h, at)
end

function Attire(frame)
	if dress.worn[frame] == dress.paint then return end
	dress.worn[frame] = dress.paint
	local client = Client()
	if client then return ClientWindow(frame, client) end
	local name = frame:GetName()
	local housed = UI.GroundAlpha() > 0
	local k = kept.Window(frame)
	kept.Column(frame)
	kept.bottom = kept.bottom or ns.MEDIA .. "Bottom"
	kept.grip = kept.grip or ns.MEDIA .. "Grip"
	Empty(name)
	Empty(k.column)
	if housed then
		-- Only the column's edge. The panel's ground already reaches past the column (Inset), so a fill would
		-- double it.
		local edge = k.edge
		edge[1], edge[2], edge[3] = C.edge[1], C.edge[2], C.edge[3]
		k.well.border = edge
		kit:Plate(frame.buttonFrame, k.well)
	end
	kit:Button(frame.buttonFrame.minimizeButton, C.metal, C.lit, C.hover)
	Glyph(frame.ScrollToBottomButton, kept.bottom, 2, 1)
	k.flash.color = C.hover
	kit:Art(frame.ScrollToBottomButton.Flash, kept.bottom, k.flash)
	if Movable() then
		-- A hidden window gets its grip when it first shows (Watch). Most game windows never show.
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
	if frame:IsShown() then
		Attire(frame)
		Wing(frame)
	elseif frame == DEFAULT_CHAT_FRAME then
		House()
	else
		Shy.HUD.SetHousing(frame, nil)
	end
	local tab = _G[frame:GetName() .. "Tab"]
	if not tab then return end
	local k = kept.Tab(tab, frame)
	k.housed = ground > 0
	k.paint = k.paint or function() PaintTab(tab, k.housed, frame) end
	InSight(tab, k.paint)
end

-- Starts the typed text right after the header ("Say:", "[2. Trade]:"), with the header `pad` in from the left. The
-- language and the menu button after it are updated first (Talk.lua), so their widths count.
local function IndentText(editBox, pad)
	local width = editBox.header:GetWidth() + (ns.Talk and ns.Talk.Label(editBox) or 0)
	if editBox.headerSuffix:IsShown() then width = width + editBox.headerSuffix:GetWidth() end
	if editBox.languageHeader:IsShown() then width = width + editBox.languageHeader:GetWidth() end
	editBox:SetTextInsets(pad + width, TEXT_RIGHT, 0, 0)
end

-- Post-hook on the edit box's UpdateHeader, which resets the text insets; the channel may have changed.
function L.EditHeader(editBox)
	if not editOn or Client() then
		-- The game's box, with room for the language and the menu button.
		if ns.Talk then IndentText(editBox, BLIZZARD_PAD) end
		return
	end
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
	if Client() then
		IndentText(editBox, BLIZZARD_PAD)
		BoxArt(editBox.chatFrame)
		-- The hints of an idle box go with its frame.
		if on and not L.BoxStays() then
			editKit:Hide(editBox.prompt)
			editKit:Hide(editBox.NewcomerHint)
		end
		return
	end
	local name = editBox:GetName()
	for _, suffix in ipairs(EDIT_ART) do editKit:Hide(_G[name .. suffix]) end
	local start = kept.Edit(editBox).start
	editKit:Place(editBox.header, nil, nil, start)
	editKit:Place(editBox.prompt, nil, nil, start)
	-- The chat style that keeps a closed box up shows a prompt and a newcomer's hint in it. The row is closed then.
	if on then
		editKit:Hide(editBox.prompt)
		editKit:Hide(editBox.NewcomerHint)
	end
	L.EditHeader(editBox)
end

-- For ShyDock: Shy.wings.chat is how far the panel reaches outside ChatFrame1's rectangle, as
-- { left, top, right, bottom } = BACKGROUND + the panel's inset (8, 26, 16, 6). Nil with default windows.
-- It ignores the typing row, the button column and the Background setting.
-- Shy.wings.chatColumn is how much further left the panel reaches while the game's button column always shows. 0 when it's
-- hidden or only shows on hover. A change fires SHY_CHAT_COLUMN, not SHY_WINGS.
local function Announce()
	local was, reach = Shy.wings.chat, nil
	local column, had = on and ns.T.db.sidebar == "show" and COLUMN - LEFT or 0, Shy.wings.chatColumn
	Shy.wings.chatColumn = column
	if had and had ~= column then Shy:Fire("SHY_CHAT_COLUMN") end
	if on then
		-- A new table only when the reach changed, so a repaint with nothing moved fires nothing.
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

function dress.Edit(frame)
	Yield(frame, nil)   -- takes the mouse back. Grab gives the corner up again
	if editOn then
		PaintEdit(frame.editBox)
	elseif dress.wasEdit then
		IndentText(frame.editBox, BLIZZARD_PAD)
	end
end
function dress.Frame(frame) PaintFrame(frame, UI.GroundAlpha()) end
function dress.Reset(frame) ResetTab(_G[frame:GetName() .. "Tab"]) end

local function Paint(was, wasEdit)
	-- Every name is placed again below, because a tab's place is keyed by its paint number.
	dress.paint = dress.paint + 1
	dress.wasEdit = wasEdit
	wipe(dress.waiting)
	ResetTabArt()
	dress.client = Client()
	if not dress.client then WASH.Whole() end
	wipe(wings)
	wipe(sided)
	for _, grab in pairs(grabs) do grab:Hide() end   -- shown again with each panel drawn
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
				Lay()   -- its typing row may be open
				if not on then return end
				FitTab(frame)
				-- Undocked, it's no longer part of the piece. Its strip drags nothing and it leaves the row.
				if watched[frame] then Grab(frame, wings[frame]) end
				-- The row drops its tab for it at the game's next pass.
				L.Veil(frame)
			end)
			hooksecurefunc("FCFDock_AddChatFrame", Lay)
			hooksecurefunc("FCFDock_UpdateTabs", function(dock, force)
				if not on then return end
				if force or pass.fitted ~= pass.n then
					pass.fitted = pass.n
					if ns.Order then ns.Order.Stir() end
					ChatFrameUtil.ForEachChatFrame(Refit)
					if dock == GeneralDockManager and ns.Row then ns.Row.Fill() end
				end
				-- The game may have placed its tabs again. Last, since Refit changes their width.
				if dock == GeneralDockManager and ns.Row then ns.Row.Relaid() end
				-- Another tab's panel took the last one's place. Join its border to what's docked under it before it's drawn.
				if UI.Meet then UI.Meet.Now() end
			end)
			hooksecurefunc("FCFDock_SelectWindow", function(dock)
				if not on or dock ~= GeneralDockManager then return end
				if ns.Row then ns.Row.Picked() end
			end)
			-- A new name is measured even if the dock hands the tab the width it had.
			hooksecurefunc("FCF_SetWindowName", function(frame)
				local tab = _G[frame:GetName() .. "Tab"]
				if tab then fitted[tab] = nil end
				-- The game just sized the tab to its name. Undocked, it must span the whole header.
				if on and not frame.isDocked then FitTab(frame) end
				if on and ns.Row then ns.Row.Fill() end
			end)
			-- A whisper's icon sits off its name by whole pixels, so tabs refit for a new scale.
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
		if not Client() then kit:Button(ChatFrameMenuButton, C.metal, C.lit, C.hover) end
		PaintOverflow()
		Insert()
	elseif was then
		ChatFrameUtil.ForEachChatFrame(dress.Reset)
	end
	House()
	ChatFrameUtil.ForEachChatFrame(Settle)
	Lay()
	-- The tab font just changed, so tabs refit before the row lays out.
	if on or was then
		FitTabs()
		if ns.Order then ns.Order.Stand(on == true) end
		if ns.Row then ns.Row.Stand(on == true) end
		if ns.Shells then ns.Shells.Stand(on == true) end
	end
	-- The kit restored the covered tab's glow with the rest of its art.
	if covered then Recolor(covered) end
	Announce()
	dress.housed = UI.GroundAlpha() > 0
	dress.look, dress.stamp = Shy.Theme.Look(), Shy.Theme.LookStamp()
	dress.fontFile, dress.fontSize = UI.TitleFont():GetFont()
	dress.layoutAt = dress.layoutAt or 0
end

-- Repaints a visible window's chrome on SHY_THEME without refitting its panel (Skin.lua redresses panels in turns).
function dress.ThemeFrame(frame)
	if not (on and frame:IsShown()) then return end
	local client = Client()
	if client then
		if client.scroll then ScrollBar(frame.ScrollBar) end
		return WASH.Lay(frame)
	end
	local k = kept.Window(frame)
	kit:Button(frame.buttonFrame.minimizeButton, C.metal, C.lit, C.hover)
	Glyph(frame.ScrollToBottomButton, kept.bottom, 2, 1)
	k.flash.color = C.hover
	kit:Art(frame.ScrollToBottomButton.Flash, kept.bottom, k.flash)
	if not Movable() then Glyph(frame.ResizeButton, kept.grip, 2, 2) end
	ScrollBar(frame.ScrollBar)
	if k.layoutAt ~= dress.layoutAt then
		k.layoutAt = dress.layoutAt
		Band(frame)
		WASH.Lay(frame)
		if not frame.isDocked then FitTab(frame) end
	end
end

function dress.ThemeTab(tab)
	if not (on and tab:IsShown()) then return end
	local frame = frameOf[tab]
	if not frame then return end
	local k = kept.Tab(tab, frame)
	if k.layoutAt ~= dress.layoutAt then
		k.layoutAt = dress.layoutAt
		if not Client() then kit:ButtonFont(tab, UI.TitleFont()) end
		fitted[tab] = nil
		FitTab(frame)
	end
	TabColors(tab, tab.ActiveMiddle:IsShown())
end

function dress.ThemeOverflow(list)
	if not (on and list:IsShown()) then return end
	if list.numTabs then
		if dress.overflowLayoutAt ~= dress.layoutAt then
			dress.overflowLayoutAt = dress.layoutAt
			kit:FontObject(list.numTabs, UI.TitleFont())
		end
		kit:Text(list.numTabs, UI.colors.dim)
	end
	for _, row in ipairs(list.buttons or NONE) do PaintOverflowRow(row) end
end

-- Safe to call any time, and again for new windows. With both restyles unchanged it paints over the current art
-- (kit:Repaint). Only what this paint skips goes back to the game's.
function L.Apply()
	local db = ns.T.db
	local was, wasEdit = on, editOn
	on, editOn = db.windowSkin, db.editSkin
	if was == on and wasEdit == editOn then
		kit:Repaint(editKit.Repaint, editKit, Paint, was, wasEdit)
		-- The kit has just given the names it no longer places the width they had when it first placed them.
		if on and Client() then FitTabs() end
		return
	end
	kit:Restore()
	editKit:Restore()
	WASH.Off()
	Paint(was, wasEdit)
end

-- Info bars were docked under the chat, or moved away.
Shy:On("SHY_PANEL_PLACE", function()
	if on and (laid.stays or false) ~= L.BoxStays() then L.Apply() end
end)

-- Places the tabs and the row again. Hidden ones wait until they show.
function dress.Relay()
	dress.layoutAt = (dress.layoutAt or 0) + 1
	for frame in pairs(watched) do
		if frame:IsShown() then dress.ThemeFrame(frame) else dress.worn[frame] = nil end
	end
	for tab in pairs(frameOf) do
		if tab:IsShown() then
			dress.ThemeTab(tab)
		else
			local k = kept.tabs[tab]
			if k and k.paint then InSight(tab, k.paint) end
		end
	end
	if ns.Row and ns.Row.ThemeAll then ns.Row.ThemeAll(true) end
end

-- Theme changed: Skin.lua redresses panels via Shy.Turns.Seen, so skip refitting panels and slice chrome repaints.
function L.OnTheme()
	local db = ns.T.db
	local housed = UI.GroundAlpha() > 0
	-- The chat dress changed (a look with one was picked, left or swapped for another), so every piece changes.
	local swapped = Client() ~= dress.client
	if on == nil or on ~= db.windowSkin or editOn ~= db.editSkin or housed ~= dress.housed or swapped then
		L.Apply()
		if swapped and ns.Row and ns.Row.ThemeAll then ns.Row.ThemeAll(true) end
		return
	end
	local look, stamp = Shy.Theme.Look(), Shy.Theme.LookStamp()
	local fontFile, fontSize = UI.TitleFont():GetFont()
	local layoutChanged = look ~= dress.look or stamp ~= dress.stamp
		or fontFile ~= dress.fontFile or fontSize ~= dress.fontSize
	dress.look, dress.stamp, dress.fontFile, dress.fontSize = look, stamp, fontFile, fontSize
	if layoutChanged then dress.layoutAt = (dress.layoutAt or 0) + 1 end
	if not on then return end
	-- Update shared button-column edge colors in place before Skin.lua's After("SHY_THEME") redresses plates.
	if housed then
		for _, k in pairs(kept.windows) do
			local edge = k.edge
			edge[1], edge[2], edge[3] = C.edge[1], C.edge[2], C.edge[3]
		end
	end
	local turns = Shy.Turns
	local rank = turns and turns.RANK.piece or nil
	if layoutChanged then
		drop = nil
		Feet()
		if ns.Order and ns.Order.Laid then ns.Order.Laid() end
	end
	for frame in pairs(watched) do
		if frame:IsShown() then
			if turns then turns.Seen(frame, dress.ThemeFrame, frame, rank) else dress.ThemeFrame(frame) end
		else
			dress.worn[frame] = nil
		end
	end
	for tab in pairs(frameOf) do
		if tab:IsShown() then
			if turns then turns.Seen(tab, dress.ThemeTab, tab, rank) else dress.ThemeTab(tab) end
		else
			local k = kept.tabs[tab]
			if k and k.paint then InSight(tab, k.paint) end
		end
	end
	local overflow = not dress.client and GeneralDockManager.overflowButton
	if not dress.client then kit:Button(ChatFrameMenuButton, C.metal, C.lit, C.hover) end
	if overflow then
		kit:Button(overflow, C.metal, C.lit, UI.colors.alert)
		local list = overflow.list
		if list then
			if turns then turns.Seen(list, dress.ThemeOverflow, list, rank) else dress.ThemeOverflow(list) end
		end
	end
	if ns.Row and ns.Row.ThemeAll then ns.Row.ThemeAll(layoutChanged) end
	if covered then Recolor(covered) end
end
