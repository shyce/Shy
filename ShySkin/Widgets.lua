-- Painters for Blizzard's stock controls, used by the window modules. Each takes the module's kit and can run again at
-- any time. In a look that keeps the game's art (ns.GameArt) most of them do nothing.
--
--   ns.Window(kit, frame, opts)     a PortraitFrame, ButtonFrame or DefaultPanel. Options are listed at the function
--   ns.Dialog(kit, frame, opts)     a frame with a DialogBorder*Template `Border`.
--                                   opts: title = height of the title strip
--   ns.IconPicker(kit, frame)       an IconSelectorPopupFrameTemplate window
--   ns.Button(kit, button, inset, size, primary)   a text button. size: of the text (12). primary: in the accent color
--   ns.Dropdown(kit, dropdown, opts)               see the function
--   ns.ScrollBar(kit, bar)          a MinimalScrollBar
--   ns.SearchBox(kit, box, pad)     a SearchBoxTemplate. pad = { x, y }: how far our box reaches past it
--   ns.Input(kit, box)              an InputBoxTemplate
--   ns.Check(kit, check, opts)      a check button. opts: size (14), color
--   ns.Toggle(kit, frame, opts)     a frame with a check `Button` and a `Label`, like Edit Mode's
--   ns.Slider(kit, slider)          a MinimalSliderWithSteppersTemplate
--   ns.Tabs(kit, tabs)              PanelTabButtonTemplate tabs
--   ns.SideTabs(kit, frame, tabs, opts)   LargeSideTabButtonTemplate tabs, on a spine. opts: key,
--                                   faces = { [index] = true } for icons that are portraits
--   ns.Spine(kit, frame, key)       the panel behind side tabs, on the window's right edge. spine:Fit(lastTab) sizes it
--   ns.SPINE, ns.SIDE_TAB           their sizes
--   ns.SideRule(rule, shown)        shows the line under a side tab, 1 screen pixel tall
--   ns.Inset(kit, inset)            hides an InsetFrameTemplate's background and border
--   ns.ItemSlot(kit, button)        an item button, with the item's quality on the border
--   ns.ItemQuality(button, quality) sets that quality yourself, for when the game doesn't
--   ns.SelectorButton(kit, button)  a SelectorButtonTemplate icon, like a macro's
--   ns.Hairline(kit, owner, key, layer)   a thin line. You anchor it
--   ns.WINDOW                       title strip sizes: title, head, icon, iconX, iconY
--
-- Blizzard sets the art of scroll bars and dropdown arrows again on every hover and click, so we set its alpha to 0
-- instead of replacing it.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local CLEAR = { 0, 0, 0, 0 }

local TITLE = UI.HEAD.window.line - 2   -- height of the title strip, inside the panel's border
local ICON = UI.HEAD.window.icon
local HEAD = TITLE + 4                  -- bottom of the strip and its line
local ICON_X, ICON_Y = UI.HEAD.window.pad - 1, -(TITLE + 2 - ICON) / 2
local CHECK = Shy.MEDIA .. "GlyphCheck"
local LINE_LIFT = 20   -- frame levels to raise the title line, so it's above the window's child frames

ns.WINDOW = { title = TITLE, head = HEAD, icon = ICON, iconX = ICON_X, iconY = ICON_Y }

-- Restoring what the kit doesn't track

local undo = setmetatable({}, { __mode = "k" })   -- kit -> functions to run after its Restore

-- Runs fn once, after the kit's next Restore.
local function After(kit, fn)
	local list = undo[kit]
	if not list then
		list = {}
		undo[kit] = list
		local restore = kit.Restore
		kit.Restore = function(self)
			restore(self)
			local todo = undo[self]
			undo[self] = {}
			for _, job in ipairs(todo) do job() end
		end
	end
	list[#list + 1] = fn
end

-- A window

-- Our windows have a small round portrait in the game's look. This swaps a game window's large one for it, showing
-- opts.picture or the window's icon. If that icon is secret, the game's portrait stays.
-- `metal` is the color for the ring, or nil.
local SMALL_CORNER = { atlas = "ui-frame-portraitmetal-cornertopleftsmall", x = -13, y = 16 }
local function SmallPortrait(kit, frame, metal, opts)
	local nine, holder = rawget(frame, "NineSlice"), rawget(frame, "PortraitContainer")
	if type(nine) ~= "table" or type(holder) ~= "table" then return end
	local portrait, corner = rawget(holder, "portrait"), rawget(nine, "TopLeftCorner")
	if type(portrait) ~= "table" or type(corner) ~= "table" then return end
	local file, atlas = opts.picture, nil
	if not file then
		file, atlas = portrait:GetTexture(), portrait:GetAtlas()
		if issecretvalue(file) or issecretvalue(atlas) then return end
		if atlas == "" then atlas = nil end
		if not (file or atlas) then return end
	end
	local P = UI.NATIVE.PORTRAIT
	local own = ns.Own(kit, frame, "nativeSmallPortrait", function(o)
		local f = CreateFrame("Frame", nil, o)
		f:SetAllPoints(o)
		f.ground = f:CreateTexture(nil, "BORDER")
		f.ground:SetPoint("TOPLEFT", o, "TOPLEFT", P.X, P.Y)
		f.ground:SetSize(P.SIZE, P.SIZE)
		f.ground:SetColorTexture(P.GROUND[1], P.GROUND[2], P.GROUND[3], 1)
		f.groundMask = f:CreateMaskTexture()
		f.groundMask:SetTexture(P.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		f.groundMask:SetAllPoints(f.ground)
		f.ground:AddMaskTexture(f.groundMask)
		f.picture = f:CreateTexture(nil, "ARTWORK")
		f.picture:SetPoint("CENTER", f.ground, "CENTER")
		f.picture:SetSize(P.SIZE * P.ICON, P.SIZE * P.ICON)
		f.picture:SetTexCoord(P.CROP, 1 - P.CROP, P.CROP, 1 - P.CROP)
		f.mask = f:CreateMaskTexture()
		f.mask:SetTexture(P.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		f.mask:SetAllPoints(f.picture)
		f.picture:AddMaskTexture(f.mask)
		f.corner = f:CreateTexture(nil, "OVERLAY")
		f.corner:SetAtlas(SMALL_CORNER.atlas, true)
		f.corner:SetPoint("TOPLEFT", o, "TOPLEFT", SMALL_CORNER.x, SMALL_CORNER.y)
		return f
	end)
	own:SetFrameLevel(nine:GetFrameLevel())
	if atlas then own.picture:SetAtlas(atlas) else own.picture:SetTexture(file) end
	own.corner:SetDesaturated(metal ~= nil)
	if metal then own.corner:SetVertexColor(metal[1], metal[2], metal[3]) else own.corner:SetVertexColor(1, 1, 1) end
	kit:Hide(corner)
	kit:Hide(portrait)
end

-- Returns how far from a window's left edge something has to start to clear the round portrait. `top` is how far below
-- the window's top it sits, and `worn` is what UI.GameFrameOf returned. 0 means it's below the portrait.
local PORTRAIT_GAP = 4
function ns.PastPortrait(worn, top)
	local P = type(worn) == "table" and worn.PORTRAIT
	if not P then return 0 end
	local r = P.SIZE / 2
	local under = top - (r - P.Y)   -- distance below the circle's center
	if under >= r then return 0 end
	local half = under > 0 and math.sqrt(r * r - under * under) or r
	return math.floor(P.X + r + half + PORTRAIT_GAP + 0.5)
end

-- Covers a game window's portrait with the look's picture for that window, if it has one (UI.GamePortrait).
-- is: the kind of window, like "spells". said: whatever the picture depends on, like whose spellbook it is.
-- Returns true if ours shows.
local WHOLE = { 0, 0, 0, 0 }
function ns.LookPortrait(kit, frame, look, is, said)
	local UI = Shy.UI
	local holder = rawget(frame, "PortraitContainer")
	local portrait = type(holder) == "table" and rawget(holder, "portrait") or nil
	if type(portrait) ~= "table" or not UI.GamePortrait then return false end
	local G = UI.GameFrameOf(look)
	if G.small ~= false then return false end   -- SmallPortrait handles these looks
	-- Without a texture, GamePortrait only says whether there is a picture.
	if not UI.GamePortrait(nil, G.key, is, said) and not kit:AlphaWas(portrait) then return false end
	local own = ns.Own(kit, holder, "lookPortrait", function(o)
		local t = o:CreateTexture(nil, "OVERLAY", nil, 1)
		t:SetAllPoints(portrait)
		t.mask = o:CreateMaskTexture()
		t.mask:SetTexture(UI.NATIVE.PORTRAIT.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		t:AddMaskTexture(t.mask)
		return t
	end)
	local cut = G.PORTRAIT.MASK_IN or WHOLE
	if own.cut ~= cut then
		own.cut = cut
		own.mask:ClearAllPoints()
		own.mask:SetPoint("TOPLEFT", own, "TOPLEFT", cut[1], -cut[2])
		own.mask:SetPoint("BOTTOMRIGHT", own, "BOTTOMRIGHT", -cut[3], cut[4])
	end
	if UI.GamePortrait(own, G.key, is, said) then
		kit:Hide(portrait)
		return true
	end
	own:Hide()
	local was = kit:AlphaWas(portrait)
	if was then kit:Fade(portrait, was) end
	return false
end

-- Puts our frame and title bar on a window.
--   opts.game      a window of the game's, not a rebuilt one. In a look with the game's window art (or with
--                  opts.native) it keeps that art, recolored if the look has a metal color. The result then has
--                  native = true, gameLook (the look's key) and titleText (the title's font string)
--   opts.native    use the game's look, whatever the theme is
--   opts.to        a region to fit instead of the frame
--   opts.portrait  false for none, "own" to leave room for your own 16 px icon
--   opts.picture   the icon for the small round portrait in the game's look
--   opts.is, .said see ns.LookPortrait
--   opts.stands    a Blizzard region that covers the portrait, hidden while the look's picture is shown
--   opts.leading   controls to line up beside the close button
--   opts.right     the title's distance from the right edge
--   opts.x         the close button, if it isn't frame.CloseButton
--   opts.lineAt    how far down the title bar ends, for a game window whose content we leave where it is
--   opts.read      keeps the background solid enough to read over the world, like the loot window
-- Returns the panel's parts. headLeft is where the title strip's content starts, and iconX, iconY are for your icon.
local GAME_DEEP = 5   -- how many levels of children to search for controls
-- The maximize and restore buttons' frame has one of these names.
local PAIRS = { "MaxMinButtonFrame", "MaximizeMinimizeButton", "MaximizeMinimizeFrame" }
local NO_FRAME = {}
local GROUNDS = { "Bg", "TopTileStreaks" }   -- a game window's background textures

-- How far a window's title bar reaches above the frame's top, in the frame's units. Move.lua keeps that part on the
-- screen too, so it has to know when the value changes (ns.WindowGrew).
local rises = setmetatable({}, { __mode = "k" })
function ns.HeadRise(frame) return rises[frame] or 0 end
local function SetRise(frame, rise)
	if (rises[frame] or 0) == rise then return end
	rises[frame] = rise
	if ns.WindowGrew then ns.WindowGrew(frame) end
end

function ns.Window(kit, frame, opts)
	opts = opts or {}
	if opts.game and (opts.native or ns.GameArt() or Shy.UI.LookSays("chrome")) then
		local UI = Shy.UI
		local G = UI.GameFrameOf and UI.GameFrameOf(opts.native and Shy.Theme.GAME_LOOK or nil) or UI.NATIVE or NO_FRAME
		local metal = UI.NativeMetal and UI.NativeMetal() or nil
		-- If the look has frame art, draw it on a frame of ours and hide the game's.
		local nine = rawget(frame, "NineSlice")
		local laid, over = false, nil
		if G.own and type(nine) == "table" then
			over = ns.Own(kit, frame, "lookFrame", function(o)
				local f = CreateFrame("Frame", nil, o)
				f:SetAllPoints(o)
				return f
			end)
			over:SetFrameLevel(nine:GetFrameLevel())
			local holder = rawget(frame, "PortraitContainer")
			laid = UI.GameFrameLay(over, { look = G.key, like = nine, portrait = opts.portrait ~= false and type(holder) == "table",
				maximize = type(rawget(frame, "MaxMinButtonFrame")) == "table" or type(rawget(frame, "MaximizeMinimizeFrame")) == "table" })
			if laid then kit:Hide(nine) else over:Hide() end
		end
		-- Extra strips behind the title, like Classic's dark bar.
		if laid and G.STRIPS then
			kit:Hide(frame.TopTileStreaks)
			local strips = over.strips
			if not strips then
				strips = {}
				over.strips = strips
				over:HookScript("OnSizeChanged", function()
					local frameOf = over.stripsOf
					for i, t in ipairs(strips) do
						if t:IsShown() then frameOf.LayStrip(t, frameOf.STRIPS[i], frame) end
					end
				end)
			end
			over.stripsOf = G
			for i, piece in ipairs(G.STRIPS) do
				strips[i] = ns.Own(kit, frame, "lookStrip" .. i, function(o) return o:CreateTexture(nil, "BACKGROUND", nil, -4) end)
				G.LayStrip(strips[i], piece, frame)
			end
		end
		if metal and frame.NineSlice and not laid then
			for _, region in ipairs({ frame.NineSlice:GetRegions() }) do kit:Tint(region, metal) end
		end
		-- The window's background, in a weaker tint. A flat one is a frame, not a texture, and stays dark.
		if metal and UI.NativeTinted() then
			local soft = UI.NativeMetal(UI.NATIVE_GROUND_LIT)
			for _, key in ipairs(GROUNDS) do
				local t = rawget(frame, key)
				if type(t) == "table" and t.IsObjectType and t:IsObjectType("Texture") then kit:Tint(t, soft) end
			end
		end
		local close = opts.x or rawget(frame, "CloseButton")
		if type(close) ~= "table" then close = nil end
		if metal and close then
			for _, t in ipairs({ close:GetNormalTexture(), close:GetPushedTexture(), close:GetDisabledTexture() }) do kit:Tint(t, metal) end
		end
		-- The look's art on its tabs, scroll bars, fields and buttons too.
		if G.own then
			ns.LookDress(kit, frame, GAME_DEEP, G.key)
			ns.LookFaces(kit, close, G.key)
			for _, key in ipairs(PAIRS) do
				local pair = rawget(frame, key)
				if type(pair) == "table" then
					ns.LookFaces(kit, rawget(pair, "MaximizeButton"), G.key)
					ns.LookFaces(kit, rawget(pair, "MinimizeButton"), G.key)
				end
			end
		end
		local seat = G.CLOSE
		if close and seat and not (close:IsProtected() and InCombatLockdown()) then
			kit:Place(close, seat.SIZE, seat.SIZE, { "TOPRIGHT", frame, "TOPRIGHT", seat.X, seat.Y })
		end
		if opts.portrait ~= false and G.small ~= false then
			SmallPortrait(kit, frame, metal, opts)
		elseif opts.is then
			local pictured = ns.LookPortrait(kit, frame, G.key, opts.is, opts.said)
			local piece = opts.stands
			if piece and pictured then
				kit:Hide(piece)
			elseif piece and kit:AlphaWas(piece) then
				kit:Fade(piece, kit:AlphaWas(piece))
			end
		end
		-- A background under everything, or you'd see the world through any page whose own background we hid.
		-- Windows with the game's flat background, like bags and loot, keep theirs.
		if not (UI.GameFlat and UI.GameFlat(frame)) then
			local ground = ns.Own(kit, frame, "nativeGround", function(o) return o:CreateTexture(nil, "BACKGROUND", nil, -8) end)
			UI.NativeGround(ground, opts.to or frame, nine, laid and over or nil)
		end
		local container = frame.TitleContainer
		SetRise(frame, 0)
		return { owner = frame, native = true, gameLook = G.key, titleText = type(container) == "table" and container.TitleText or nil }
	end
	local to = opts.to or frame
	kit:Hide(frame.NineSlice)
	kit:Hide(frame.Bg)
	kit:Hide(frame.TopTileStreaks)

	-- The guild window's tabard, a second portrait that would cover our title bar.
	local overlay = rawget(frame, "PortraitOverlay")
	if type(overlay) == "table" then kit:Hide(overlay) end
	local icon
	local holder = frame.PortraitContainer
	local portrait = holder and holder.portrait
	if portrait then
		if opts.portrait == nil and portrait:IsShown() then
			if kit:Has(portrait) then kit:Fade(portrait, 1) end   -- an earlier paint may have hidden it
			kit:Unmask(portrait, holder.CircleMask)
			icon = portrait
		else
			kit:Hide(portrait)
			if opts.portrait == "own" then icon = true end
		end
	end
	local title = frame.TitleContainer and frame.TitleContainer.TitleText
	-- Some looks need a taller title bar (HeadGrowFor). Its bottom stays at lineAt so the content doesn't move, and any
	-- extra height goes above the frame's top.
	local head = "window"
	local size = UI.HEAD[head]
	local tall = size.line + UI.HeadGrowFor(size)
	local lineAt = opts.lineAt or size.line
	local set = kit:Head(frame, { size = head, height = tall ~= size.line and tall or nil, inset = { 0, lineAt - tall, 0, 0 },
		to = to, text = title, icon = icon, right = opts.right, leading = opts.leading, read = opts.read })
	set.owner = frame
	-- The line under the title bar goes on a raised frame, or the window's child frames would cover it.
	if set.line then
		local over = ns.Own(kit, frame, "headLineOver", function(o)
			local f = CreateFrame("Frame", nil, o)
			f:SetAllPoints(o)
			return f
		end)
		over:SetFrameLevel(frame:GetFrameLevel() + LINE_LIFT)
		UI.LineOver(set.line, over)
	end
	set.iconX, set.iconY = set.headLeft - 1, UI.HeadStripMid(set) + ICON / 2
	local pack = { leading = opts.leading, size = head }
	local x = opts.x or frame.CloseButton
	if x then
		ns.Close(kit, x, nil, head)
		pack.close = x
	end
	-- Maximize and restore (MaximizeMinimizeButtonFrameTemplate). Both buttons fill the pair's frame, so moving that
	-- is enough.
	local pair = rawget(frame, "MaximizeMinimizeButton") or rawget(frame, "MaxMinButtonFrame") or rawget(frame, "MaximizeMinimizeFrame")
	if type(pair) == "table" and type(rawget(pair, "MaximizeButton")) == "table" and type(rawget(pair, "MinimizeButton")) == "table" then
		local slot = UI.HEAD[head].control
		ns.Close(kit, pair.MaximizeButton, Shy.MEDIA .. "GlyphMaximize", head)
		ns.Close(kit, pair.MinimizeButton, Shy.MEDIA .. "GlyphRestore", head)
		kit:Place(pair, slot, slot, { "CENTER", frame, "TOPRIGHT", 0, 0 })
		local leading = { pair }
		for _, entry in ipairs(opts.leading or {}) do leading[#leading + 1] = entry end
		pack.leading = leading
	end
	kit:HeadRail(set, pack)
	SetRise(frame, to == frame and math.max(0, tall - lineAt) or 0)
	return set
end

-- A scroll bar

local RAIL = 4   -- drawn width of the track and thumb (the bar is 8)

local function Rail(owner, layer, sublevel, width, overhang)
	local t = owner:CreateTexture(nil, layer, nil, sublevel)
	t:SetPoint("TOP", owner, "TOP", 0, overhang)
	t:SetPoint("BOTTOM", owner, "BOTTOM", 0, -overhang)
	t:SetWidth(width)
	return t
end

-- Tints Blizzard's scroll bar art with your color. Not if the look has other art for it: covers draw that, and changing
-- the game's texture would remove them.
local function GameRail(kit, bar)
	local track, thumb = bar.Track, bar.Track.Thumb
	local atlas = thumb.Middle:GetAtlas()
	if issecretvalue(atlas) or type(atlas) ~= "string" or UI.GamePiece(atlas) then return end
	local metal = UI.NativeMetal()
	kit:Tint(track.Begin, metal)
	kit:Tint(track.Middle, metal)
	kit:Tint(track.End, metal)
	kit:Tint(thumb.Begin, metal)
	kit:Tint(thumb.Middle, metal)
	kit:Tint(thumb.End, metal)
	kit:Tint(bar.Back.Texture, metal)
	kit:Tint(bar.Forward.Texture, metal)
end

function ns.ScrollBar(kit, bar)
	if ns.GameArt() then
		if UI.NativeTinted() then GameRail(kit, bar) end
		return
	end
	local track = bar.Track
	local thumb = track.Thumb
	kit:Hide(track.Begin)
	kit:Hide(track.Middle)
	kit:Hide(track.End)
	kit:Hide(thumb.Begin)
	kit:Hide(thumb.Middle)
	kit:Hide(thumb.End)
	kit:Hide(bar.Back.Texture)
	kit:Hide(bar.Forward.Texture)

	local groove = ns.Own(kit, track, "groove", function(owner) return Rail(owner, "BACKGROUND", 0, RAIL, 0) end)
	groove:SetColorTexture(0, 0, 0, 0.55)
	local rim = ns.Own(kit, thumb, "rim", function(owner) return Rail(owner, "ARTWORK", 0, RAIL + 2, 1) end)
	rim:SetColorTexture(0, 0, 0, 1)
	local face = ns.Own(kit, thumb, "face", function(owner) return Rail(owner, "ARTWORK", 1, RAIL, 0) end)
	face:SetColorTexture(1, 1, 1, 1)
	face:SetGradient("HORIZONTAL", CreateColor(C.metal[1], C.metal[2], C.metal[3], 1), CreateColor(C.idle[1], C.idle[2], C.idle[3], 1))
	-- The HIGHLIGHT layer only draws on hover.
	local hot = ns.Own(kit, thumb, "hot", function(owner) return Rail(owner, "HIGHLIGHT", 0, RAIL, 0) end)
	hot:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], 0.85)
end

-- A text button

-- A button has a font object each for normal, highlight and disabled. We share three per text size, and recolor them
-- on each paint.
local BUTTON_TEXT = 12
local facesBySize = {}
local function Faces(size)
	local faces = facesBySize[size]
	if not faces then
		local tail = size == BUTTON_TEXT and "" or tostring(size)
		faces = { CreateFont("ShySkinButtonText" .. tail), CreateFont("ShySkinButtonTextHot" .. tail), CreateFont("ShySkinButtonTextOff" .. tail) }
		for _, face in ipairs(faces) do face:SetFontObject(UI.TextFont(size)) end
		facesBySize[size] = faces
	end
	-- KeyFloor keeps enough contrast between the text and the look's button color.
	local make = UI.KeyMake(Shy.Theme.Look())
	local seen = UI.KeySeen(nil, UI.KeyFace(make, UI.colors.bgHot, false, false), 0)
	local polar = UI.KeyPolar(seen)
	local lc = Shy.Theme.LC_LABEL
	local dim = UI.colors.dim
	faces[1]:SetTextColor(UI.KeyFloor(C.text, seen, lc, polar)())
	faces[2]:SetTextColor(UI.KeyFloor(UI.colors.head, seen, lc, polar)())
	faces[3]:SetTextColor(dim[1], dim[2], dim[3], 0.6)
	return faces
end

local fonts = setmetatable({}, { __mode = "k" })   -- button -> Blizzard's three font objects

local function PutFonts(button)
	local was = fonts[button]
	if not was then return end
	fonts[button] = nil
	if was[1] then button:SetNormalFontObject(was[1]) end
	if was[2] then button:SetHighlightFontObject(was[2]) end
	if was[3] then button:SetDisabledFontObject(was[3]) end
end

function ns.Button(kit, button, inset, size, primary)
	if ns.GameArt() then return end
	-- UIPanelButtonTemplate has Left, Middle, Right; three-slice buttons Left, Center, Right.
	kit:Hide(button.Left)
	kit:Hide(button.Middle)
	kit:Hide(button.Center)
	kit:Hide(button.Right)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetDisabledTexture())
	kit:Hide(button:GetHighlightTexture())
	-- own: use the look's button art, if it has any.
	local set = kit:Key(button, { inset = inset, primary = primary, own = true })

	local face = Faces(size or BUTTON_TEXT)
	if not fonts[button] then
		fonts[button] = { button:GetNormalFontObject(), button:GetHighlightFontObject(), button:GetDisabledFontObject() }
		After(kit, function() PutFonts(button) end)
	end
	-- The button only applies its fonts on the next state change, so set the text's font now.
	local text = button:GetFontString()
	if text then kit:FontObject(text, button:IsEnabled() and face[1] or face[3]) end
	button:SetNormalFontObject(face[1])
	button:SetHighlightFontObject(face[2])
	button:SetDisabledFontObject(face[3])
	return set
end

-- A dropdown

local dropdowns = setmetatable({}, { __mode = "k" })   -- dropdown -> its kit (false once restored)
local choosers = setmetatable({}, { __mode = "k" })    -- dropdown -> its Chooser
local icons = setmetatable({}, { __mode = "k" })       -- dropdown -> opts.icons

-- The icons for a dropdown's menu, which Dropdowns.lua paints.
function ns.DropdownIcons(dropdown)
	return dropdown and dropdowns[dropdown] and icons[dropdown] or nil
end

local function InkDropdown(dropdown)
	if not dropdown.Text then return end
	local c = dropdown:IsEnabled() and C.text or UI.colors.dim
	dropdown.Text:SetTextColor(c[1], c[2], c[3])
end

-- Colors a chooser for its state, and flips its arrow while the menu is open.
local function ChooserLook(dropdown)
	local c = choosers[dropdown]
	if not c then return end
	local open = dropdown:IsMenuOpen()
	local ink = (open or c.over) and UI.colors.text or C.glyph
	for _, t in ipairs({ c.glyph, c.caret }) do t:SetVertexColor(ink[1], ink[2], ink[3]) end
	if open then c.caret:SetTexCoord(0, 1, 1, 0) else c.caret:SetTexCoord(0, 1, 0, 1) end
end

local Chooser = { plate = { fill = CLEAR, border = CLEAR, hover = true } }
Chooser.__index = Chooser

-- Recolors a chooser after a theme change.
function ns.ChooserColors(kit, dropdown)
	if not choosers[dropdown] then return end
	kit:Plate(dropdown, Chooser.plate)
	ChooserLook(dropdown)
end

-- file: a Skin.GLYPH entry, or nil for none.
function Chooser:SetGlyph(file)
	self.glyph:SetTexture(file)
	self.glyph:SetShown(file ~= nil)
end

-- For a chooser with text: truncates it to fit `most`, and puts the arrow after it. Returns the width the button needs.
-- Text that fits gets no fixed width, so a shadow or outline added later can't truncate it.
function Chooser:Fit(most)
	local b, words = UI.MENU_BUTTON, self.words
	words:SetWidth(0)
	local whole = math.ceil(words:GetStringWidth())
	local wide = whole
	if most then wide = math.max(10, math.min(whole, most - 2 * b.pad - b.gap - b.caret)) end
	if wide < whole then words:SetWidth(wide) end
	self.caret:ClearAllPoints()
	self.caret:SetPoint("LEFT", words, "LEFT", wide + b.gap, b.caretY)
	self.width = 2 * b.pad + wide + b.gap + b.caret
	return self.width
end

local function DressChooser(kit, dropdown, opts)
	local b = UI.MENU_BUTTON
	local c = choosers[dropdown] or setmetatable({}, Chooser)
	choosers[dropdown] = c
	kit:Plate(dropdown, Chooser.plate)
	c.glyph = ns.Own(kit, dropdown, "chooserGlyph", function(o)
		local t = o:CreateTexture(nil, "OVERLAY")
		t:SetSize(b.glyph, b.glyph)
		t:SetPoint("LEFT", o, "LEFT", b.pad, 0)
		return t
	end)
	c.caret = ns.Own(kit, dropdown, "chooserCaret", function(o)
		local t = o:CreateTexture(nil, "OVERLAY")
		UI.Mipped(t, Skin.GLYPH.caret)
		t:SetSize(b.caret, b.caret)
		return t
	end)
	c.words = opts.words
	if c.words then
		c.glyph:Hide()
		c:Fit()
	else
		c:SetGlyph(opts.glyph)
		c.caret:ClearAllPoints()
		c.caret:SetPoint("LEFT", dropdown, "LEFT", b.pad + b.glyph + b.gap, b.caretY)
		c.width = 2 * b.pad + b.glyph + b.gap + b.caret
	end
	if not c.hooked then
		c.hooked = true
		local function Mouse(over)
			return function(self)
				if not dropdowns[self] then return end
				choosers[self].over = over
				ChooserLook(self)
			end
		end
		dropdown:HookScript("OnEnter", Mouse(true))
		dropdown:HookScript("OnLeave", Mouse(false))
		for _, event in ipairs({ "OnMenuOpened", "OnMenuClosed" }) do
			hooksecurefunc(dropdown, event, function(self)
				if dropdowns[self] then ChooserLook(self) end
			end)
		end
	end
	ChooserLook(dropdown)
	return c
end

-- A dropdown button. The menu it opens stays the game's (Dropdowns.lua paints that).
--   opts.look   "field" (default)  text and an arrow in a box, for WowStyle1 dropdowns
--               "key"              just an arrow, for WowStyle1Arrow
--               "chooser"          for our headers: no box until you hover it. Shows opts.glyph, or opts.words (one
--                                  of the game's font strings). Returns a Chooser, and you resize the button to .width
--   opts.icons  icons for the menu's rows: { [row's text] = a UI.MenuGlyph name }, or function(text, description)
--   opts.inset  the box's inset in the button
function ns.Dropdown(kit, dropdown, opts)
	opts = opts or {}
	local look = opts.look or "field"
	if look ~= "chooser" and ns.GameArt() then return end
	icons[dropdown] = opts.icons
	-- A chooser hides the dropdown's text too, since it shows a glyph or other text instead.
	for _, key in ipairs({ "Background", "Arrow", look == "chooser" and "Text" or nil }) do
		local art = rawget(dropdown, key)
		if art and art ~= opts.words then kit:Hide(art) end
	end
	local made
	if look == "chooser" then
		made = DressChooser(kit, dropdown, opts)
	elseif look == "key" then
		made = kit:Key(dropdown, { inset = opts.inset, icon = Skin.GLYPH.caret, iconSize = UI.MENU_BUTTON.caret })
	else
		-- The button is 25 tall and its text isn't centered, so this inset centers our box on the text.
		made = kit:Key(dropdown, { inset = opts.inset or { 0, 1, 0, 2 }, icon = Skin.GLYPH.caret })
		made:Stand("RIGHT", made.fill, "RIGHT", -5, 0)
		kit:FontObject(dropdown.Text, UI.TextFont(UI.TYPE.note))
		kit:Text(dropdown.Text, C.text)
		-- Blizzard recolors the text on every state change.
		if dropdowns[dropdown] == nil then
			hooksecurefunc(dropdown, "OnButtonStateChanged", function(self)
				if dropdowns[self] then InkDropdown(self) end
			end)
		end
	end
	if not dropdowns[dropdown] then
		After(kit, function() dropdowns[dropdown] = false end)
	end
	dropdowns[dropdown] = kit
	if look == "field" then InkDropdown(dropdown) end
	return made
end

-- A search box

function ns.SearchBox(kit, box, pad)
	if ns.GameArt() then return end
	pad = pad or { 4, 2 }
	kit:Hide(box.Left)
	kit:Hide(box.Middle)
	kit:Hide(box.Right)
	kit:Tint(box.searchIcon, C.glyph)
	if box.clearButton then kit:Tint(box.clearButton.Icon, C.glyph) end
	return kit:Plate(box, { x = -pad[1], y = -pad[2], fill = UI.colors.bg, hover = true })
end

-- A check button

local marks = setmetatable({}, { __mode = "k" })   -- check button with no checked texture -> { mark, on = painted }

local function ShowMark(check)
	local m = marks[check]
	if m then m.mark:SetShown(m.on and check:GetChecked() == true) end
end

function ns.Check(kit, check, opts)
	if ns.GameArt() then return end
	opts = opts or {}
	local size = opts.size or 14
	local color = opts.color or C.on
	local w, h = check:GetSize()
	local x, y = (w - size) / 2, (h - size) / 2
	kit:Hide(check:GetNormalTexture())
	kit:Hide(check:GetPushedTexture())
	kit:Hide(check:GetHighlightTexture())
	local set = kit:Key(check, { inset = { x, y, x, y } })

	local checked = check:GetCheckedTexture()
	if checked then
		-- The engine shows and hides the checked texture, so put our mark on that.
		kit:Art(checked, CHECK, { fit = check, x = x + 2, y = y + 2, color = color, blend = "BLEND" })
		kit:Art(check:GetDisabledCheckedTexture(), CHECK, { fit = check, x = x + 2, y = y + 2, color = C.idle, blend = "BLEND" })
		return set
	end

	-- Without one we have to add a mark. A click doesn't call SetChecked, so hook both.
	local mark = ns.Own(kit, check, "mark", function(owner)
		local t = owner:CreateTexture(nil, "OVERLAY")
		UI.Mipped(t, CHECK)
		return t
	end)
	mark:ClearAllPoints()
	mark:SetPoint("TOPLEFT", check, "TOPLEFT", x + 2, -(y + 2))
	mark:SetPoint("BOTTOMRIGHT", check, "BOTTOMRIGHT", -(x + 2), y + 2)
	mark:SetVertexColor(color[1], color[2], color[3])
	local m = marks[check]
	if not m then
		m = { mark = mark }
		marks[check] = m
		hooksecurefunc(check, "SetChecked", ShowMark)
		check:HookScript("OnClick", ShowMark)
	end
	if not m.on then
		After(kit, function() m.on = false end)
	end
	m.on = true
	ShowMark(check)
	return set
end

function ns.Hairline(kit, owner, key, layer)
	local line = ns.Own(kit, owner, key or "hairline", function(o)
		local t = o:CreateTexture(nil, layer or "ARTWORK")
		t:SetSize(1, 1)
		return t
	end)
	UI.Paint(line, UI.colors.border)
	return line
end

-- An icon picker (IconSelectorPopupFrameTemplate)

-- BorderBox has the border's pieces but also the name box and buttons, so hide the pieces one by one.
-- Never change an icon button's icon texture: Blizzard reads your pick back from it.
local NINE = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
local TRIM = UI.ICON_TRIM

local pickers = setmetatable({}, { __mode = "k" })   -- picker -> its kit (false once restored)
local seats = setmetatable({}, { __mode = "k" })     -- icon button -> Blizzard's empty slot texture, or false

-- That texture has no name, so it's the one left over. Call this before adding any textures of ours.
local function Seat(button)
	local seat = seats[button]
	if seat == nil then
		seat = false
		local icon, light, picked = button:GetNormalTexture(), button:GetHighlightTexture(), button.SelectedTexture
		for _, region in ipairs({ button:GetRegions() }) do
			if region:IsObjectType("Texture") and region ~= icon and region ~= light and region ~= picked then seat = region end
		end
		seats[button] = seat
	end
	return seat or nil
end

-- Once per button is enough: after this Blizzard only changes the icon and toggles SelectedTexture.
local function IconButton(kit, button)
	local icon = button:GetNormalTexture()
	if not icon or kit:Has(icon) then return end
	kit:Hide(Seat(button))
	kit:Hide(button:GetHighlightTexture())
	kit:Tile(button, { to = icon, icon = icon })
	kit:Crop(icon, unpack(TRIM))
	kit:Lit(button.SelectedTexture, icon, { Shy.Theme.Accent() })
end

-- FontObject changes the color as well. Setting the color first lets the kit save Blizzard's, and then it's set again.
local function Label(kit, text, color)
	if not text then return end
	kit:Text(text, color)
	kit:FontObject(text, UI.TextFont(UI.TYPE.note))
	kit:Text(text, color)
end

function ns.IconPicker(kit, frame)
	if ns.GameArt() then return end
	local box = frame.BorderBox
	kit:Hide(frame.BG)
	for _, piece in ipairs(NINE) do kit:Hide(box[piece]) end
	local set = kit:Plate(frame, { panel = true, window = true })

	local edit = box.IconSelectorEditBox
	kit:Hide(edit.IconSelectorPopupNameLeft)
	kit:Hide(edit.IconSelectorPopupNameMiddle)
	kit:Hide(edit.IconSelectorPopupNameRight)
	kit:Plate(edit, { inset = { -6, -2, -6, -2 }, fill = UI.colors.bg, hover = true })
	-- Never change an edit box's font. GetFontObject returns the edit box itself, so restoring the font would make the
	-- edit box a parent of itself, and the client crashes with a stack overflow.
	Label(kit, box.EditBoxHeaderText, UI.colors.dim)
	Label(kit, box.IconSelectionText, UI.colors.dim)
	Label(kit, box.SelectedIconArea.SelectedIconText.SelectedIconHeader, UI.colors.dim)
	IconButton(kit, box.SelectedIconArea.SelectedIconButton)

	ns.Button(kit, box.OkayButton)
	ns.Button(kit, box.CancelButton)
	ns.Dropdown(kit, box.IconTypeDropdown)

	local selector = frame.IconSelector
	ns.ScrollBar(kit, selector.ScrollBar)
	local grid = selector.ScrollBox
	if pickers[frame] == nil then
		grid:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, button)
			local dressing = pickers[frame]
			if dressing then IconButton(dressing, button) end
		end, pickers)
	end
	if not pickers[frame] then
		After(kit, function() pickers[frame] = false end)
	end
	pickers[frame] = kit
	-- The grid has no view until the picker has shown once.
	if grid:HasView() then
		grid:ForEachFrame(function(button) IconButton(kit, button) end)
	end
	return set
end

-- A slider with steppers

local GROOVE, KNOB_W, KNOB_H, STEP = 6, 6, 14, 14

function ns.Slider(kit, holder)
	if ns.GameArt() then return end
	local slider = holder.Slider
	kit:Hide(slider.Left)
	kit:Hide(slider.Middle)
	kit:Hide(slider.Right)
	local thumb = slider:GetThumbTexture()
	kit:Hide(thumb)
	local y = math.max(0, (slider:GetHeight() - GROOVE) / 2)
	local groove = kit:Plate(slider, { key = "groove", inset = { 0, y, 0, y }, fill = UI.colors.bg })
	local flow = ns.Own(kit, slider, "flow", function(owner) return owner:CreateTexture(nil, "ARTWORK") end)
	flow:ClearAllPoints()
	flow:SetPoint("BOTTOMLEFT", groove.fill, "BOTTOMLEFT", 1, 1)
	flow:SetPoint("RIGHT", thumb, "CENTER")
	UI.Paint(flow, Shy.Theme.Accent)
	local knob = ns.Own(kit, slider, "knob", function(owner) return owner:CreateTexture(nil, "OVERLAY") end)
	knob:ClearAllPoints()
	knob:SetPoint("CENTER", thumb, "CENTER")
	knob:SetSize(KNOB_W, KNOB_H)
	UI.Paint(knob, UI.colors.text)
	-- The steppers are 11 x 19 and 9 x 18, so center a small square on each.
	for _, step in ipairs({ { holder.Back, Skin.GLYPH.minus }, { holder.Forward, Skin.GLYPH.plus } }) do
		local button = step[1]
		if button then
			kit:HideRegions(button)
			local x, y = (button:GetWidth() - STEP) / 2, (button:GetHeight() - STEP) / 2
			kit:Key(button, { key = "step", inset = { x, y, x, y }, icon = step[2], iconSize = 8 })
		end
	end
	for _, text in ipairs(holder.Labels or {}) do Label(kit, text, UI.colors.text) end
	return groove
end

-- Keeps Blizzard's font: see the crash note in ns.IconPicker.
function ns.Input(kit, box)
	if ns.GameArt() then return end
	kit:Hide(box.Left)
	kit:Hide(box.Middle)
	kit:Hide(box.Right)
	return kit:Plate(box, { inset = { -6, -2, -2, -2 }, fill = UI.colors.bg, hover = true })
end

-- Our panel goes on the dialog's `Border`. Dialogs that size themselves measure all their regions but skip that frame.
-- In a look that keeps the game's art it does nothing, and the result has native = true (Silver.lua tints those).
function ns.Dialog(kit, frame, opts)
	opts = opts or {}
	if ns.GameArt() then return { owner = frame, native = true } end
	local border = frame.Border
	kit:HideRegions(border)
	for _, piece in ipairs(NINE) do kit:Hide(border[piece]) end
	kit:Hide(border.Bg)
	local set = kit:Plate(border, { panel = true, title = opts.title, window = true })
	if frame.Title then
		kit:FontObject(frame.Title, UI.TitleFont(UI.HEAD.window.text))
		kit:Text(frame.Title, UI.colors.text)
		if opts.title then
			kit:Justify(frame.Title, "LEFT")
			kit:Place(frame.Title, nil, nil, UI.HeadPoint("LEFT", set, "LEFT", UI.HeadLeft(set) + 2),
				UI.HeadPoint("RIGHT", set, "RIGHT", -UI.HeadCloseReserve(set)))
		end
	end
	set.owner = frame
	local pack = {}
	if frame.CloseButton then
		ns.Close(kit, frame.CloseButton, nil, nil, not opts.title)
		pack.close = frame.CloseButton
	end
	kit:HeadRail(set, pack)
	return set
end

-- Our box is smaller than Blizzard's (18, not 32), so the label moves in to sit next to it.
local TOGGLE = 18
function ns.Toggle(kit, frame, opts)
	if ns.GameArt() then return end
	local button = frame.Button
	local size = (opts and opts.size) or TOGGLE
	ns.Check(kit, button, { size = size })
	local text = frame.Label
	if not text then return end
	kit:Text(text, UI.colors.text)
	kit:FontObject(text, UI.TextFont(UI.TYPE.body))
	kit:Text(text, UI.colors.text)
	local lip = (button:GetWidth() - size) / 2
	kit:Place(text, nil, nil, { "LEFT", button, "RIGHT", 6 - lip, 0 })
end

-- Spines: the panel behind side tabs. It's drawn on the window's BACKGROUND layer, under the window's border, so
-- the two look like one panel.
--
-- SPINE. top: distance below the window's top. under: past the last tab. out: past the tabs' right side. lap: how far
-- it reaches under the window's border.
-- SIDE_TAB. w, h: the tab. slot: its square icon. left: from the window's edge to the slot. top: the first tab's
-- distance below the window's top. x: the slot's offset from the tab's center.
-- Together these leave 9 around the slots on every side. The character window and the spellbook share them.
ns.SPINE = { top = 26, under = 4, out = 4, lap = 3 }
ns.SIDE_TAB = { w = 42, h = 38, slot = 28, left = 9, top = 30 }
ns.SIDE_TAB.x = math.floor(ns.SIDE_TAB.left + (ns.SIDE_TAB.slot - ns.SIDE_TAB.w) / 2)
local SPINE = ns.SPINE
local spines = setmetatable({}, { __mode = "k" })   -- frame -> key -> the look's regions

local SpineMixin = {}

function ns.SideRule(rule, shown)
	rule:SetShown(shown)
	if not shown then return end
	local per = Shy.UI.Per(rule)
	if per then rule:SetHeight(1 / per) end
end

-- Sizes the spine to end at the tab `last`, or hides it if nil. With `first` it starts at that tab instead of
-- SPINE.top, for windows whose tabs start lower.
function SpineMixin:Fit(last, first)
	for _, part in ipairs(self.parts) do part:SetShown(last ~= nil) end
	if not last then
		for _, t in ipairs(UI.LookParts(self.look)) do t:Hide() end
		return
	end
	for i = 1, 2 do   -- the fill and the edge. Everything else is anchored to the edge
		local t = self.parts[i]
		t:ClearAllPoints()
		if first then
			t:SetPoint("TOPLEFT", first, "TOPLEFT", -SPINE.lap, ns.SIDE_TAB.top - SPINE.top)
		else
			t:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", -SPINE.lap, -SPINE.top)
		end
		t:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", SPINE.out, -SPINE.under)
	end
	self:Dress()   -- hides the regions this look doesn't use, which the loop above showed
end

function SpineMixin:Dress()
	local look, panel = Shy.Theme.Look(), Skin.colors.panel
	self.parts[1]:SetColorTexture(UI.LookFill(look, panel[1], panel[2], panel[3], panel[4] or 1))
	UI.LookDress(self.look, look, { fill = self.parts[1], forged = self.forged, metal = Skin.colors.metal })
	-- The window's shadow and glow already go around both.
	self.look.shade:Hide()
	self.look.halo:Hide()
end

function ns.Spine(kit, frame, key)
	key = key or "spine"
	local SC = Skin.colors
	local fill = ns.Own(kit, frame, key .. "Fill", function(o) return o:CreateTexture(nil, "BACKGROUND", nil, -7) end)
	fill:SetColorTexture(SC.panel[1], SC.panel[2], SC.panel[3], SC.panel[4] or 1)
	local edge = ns.Own(kit, frame, key .. "Edge", function(o)
		local t = o:CreateTexture(nil, "BACKGROUND", nil, 6)
		UI.Mipped(t, UI.EDGE)
		t:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
		return t
	end)
	edge:SetVertexColor(SC.metal[1], SC.metal[2], SC.metal[3])
	local s = setmetatable({ frame = frame, parts = { fill, edge }, forged = { edge } }, { __index = SpineMixin })
	local r, g, b = Shy.Theme.Accent()
	for _, def in ipairs(UI.BRACKETS) do
		if def[1] == "TOPRIGHT" or def[1] == "BOTTOMRIGHT" then
			local bracket = ns.Own(kit, frame, key .. def[1], function(o)
				local t = o:CreateTexture(nil, "BACKGROUND", nil, 7)
				UI.Mipped(t, UI.BRACKET)
				t:SetTexCoord(def[2], def[3], def[4], def[5])
				t:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)
				t:SetPoint(def[1], edge, def[1], 0, 0)
				return t
			end)
			bracket:SetVertexColor(r, g, b)
			s.parts[#s.parts + 1] = bracket
			s.forged[#s.forged + 1] = bracket
		end
	end
	local byKey = spines[frame]
	if not byKey then
		byKey = {}
		spines[frame] = byKey
	end
	local look = byKey[key]
	if not look then
		-- The callback also puts regions a look adds later under the window's art.
		look = UI.LookBuild(frame, edge, { 0, 0, 0, 0 }, function(_, region, kind) if kind then UI.LookUnder(region) end end)
		look.solid = true
		for _, k in ipairs({ "shade", "halo", "frost", "sky", "sheen", "foot", "brushed" }) do look[k]:SetDrawLayer("BACKGROUND", 4) end
		look.plateSheen:SetDrawLayer("BACKGROUND", 5)
		look.brushedLit:SetDrawLayer("BACKGROUND", 5)
		look.edge:SetDrawLayer("BACKGROUND", 6)
		look.pane:SetDrawLayer("BACKGROUND", 6)
		look.metalEdge:SetDrawLayer("BACKGROUND", 6)
		look.wellFill:SetDrawLayer("BACKGROUND", 5)
		look.well:SetDrawLayer("BACKGROUND", 6)
		look.light:SetDrawLayer("BACKGROUND", 7)
		look.rivetLayer = { "BACKGROUND", 7 }
		byKey[key] = look
	end
	for _, k in ipairs(UI.LOOK_PARTS) do s.parts[#s.parts + 1] = look[k] end
	s.look = look
	-- Tell the kit these regions are background, so they fade with the window's and don't count as its content.
	if not look.housed then
		look.housed = true
		local own = { fill, edge }
		for i = 3, #s.forged + 1 do own[#own + 1] = s.parts[i] end
		Skin.House(frame, function()
			local out = { unpack(own) }
			for _, t in ipairs(UI.LookParts(look)) do out[#out + 1] = t end
			return out
		end)
	end
	s:Dress()
	return s
end

-- Side tabs. They're resized to ns.SIDE_TAB, after combat if they're protected.
local SIDE = { icon = UI.ICON_TRIM, face = UI.FACE_TRIM, dim = UI.TAB_DIM, white = { 1, 1, 1 } }
local sides = setmetatable({}, { __mode = "k" })      -- frame -> key -> set
local sideArt = setmetatable({}, { __mode = "k" })    -- tab -> { set, index, size (the game's), over, our regions }

local SideMixin = {}

local function SideWash(texture, color, alpha)
	texture:SetColorTexture(1, 1, 1, 1)
	texture:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], alpha), CreateColor(color[1], color[2], color[3], 0))
end

-- Needed after every SetChecked, since the game resets the icon's size and tex coords there.
local function SideIcon(tab, a)
	local size = ns.SIDE_TAB.slot
	tab.Icon:SetSize(size, size)
	tab.Icon:SetTexCoord(unpack(a.set.faces[a.index] and SIDE.face or SIDE.icon))
end

function SideMixin:Sync()
	if not self.on then return end
	local first, last
	for _, tab in ipairs(self.tabs) do
		if tab:IsShown() then
			first = first or tab
			last = tab
		end
	end
	for _, tab in ipairs(self.tabs) do
		local a = sideArt[tab]
		if a and a.tile then
			local open = tab.SelectedTexture:IsShown()
			a.tile:Steel(open and C.hover or nil)
			a.wash:SetShown(open)
			a.line:SetShown(open)
			ns.SideRule(a.rule, tab ~= last)
			local v = (open or a.over) and 1 or SIDE.dim
			tab.Icon:SetVertexColor(v, v, v)
		end
	end
	if self.spine then self.spine:Fit(last, first) end
end

local function SideSize(set)
	local function Size()
		for _, tab in ipairs(set.tabs) do
			local a = sideArt[tab]
			if set.on then
				if not a.size then a.size = { tab:GetSize() } end
				tab:SetSize(ns.SIDE_TAB.w, ns.SIDE_TAB.h)
			elseif a.size then
				tab:SetSize(a.size[1], a.size[2])
				a.size = nil
			end
		end
	end
	if set.tabs[1] and set.tabs[1]:IsProtected() then ns.AfterCombat("sidetabs:" .. set.key, Size) else Size() end
end

local function SideHook(tab)
	hooksecurefunc(tab, "SetChecked", function(self)
		local a = sideArt[self]
		if not a.set.on then return end
		SideIcon(self, a)
		a.set:Sync()
	end)
	-- The game moves the icon on a click, from the default position. Do the same from ours.
	tab:HookScript("OnMouseDown", function(self, button)
		if sideArt[self].set.on and button == "LeftButton" then self.Icon:SetPoint("CENTER", self, "CENTER", ns.SIDE_TAB.x + 1, -1) end
	end)
	tab:HookScript("OnMouseUp", function(self, button)
		if sideArt[self].set.on and button == "LeftButton" then self.Icon:SetPoint("CENTER", self, "CENTER", ns.SIDE_TAB.x, 0) end
	end)
	for script, over in pairs({ OnEnter = true, OnLeave = false }) do
		tab:HookScript(script, function(self)
			local a = sideArt[self]
			a.over = over
			a.set:Sync()
		end)
	end
	for _, script in ipairs({ "OnShow", "OnHide" }) do
		tab:HookScript(script, function(self) sideArt[self].set:Sync() end)
	end
end

function ns.SideTabs(kit, frame, tabs, opts)
	if ns.GameArt() then return end
	opts = opts or {}
	local key = opts.key or "spine"
	local byKey = sides[frame]
	if not byKey then
		byKey = {}
		sides[frame] = byKey
	end
	local set = byKey[key]
	if not set then
		set = setmetatable({ frame = frame, key = (frame:GetName() or "") .. key }, { __index = SideMixin })
		byKey[key] = set
	end
	set.tabs, set.faces = tabs, opts.faces or {}
	for i, tab in ipairs(tabs) do
		local a = sideArt[tab]
		if not a then
			a = {}
			sideArt[tab] = a
			a.set, a.index = set, i
			SideHook(tab)
		end
		a.set, a.index = set, i
	end
	if not set.on then
		After(kit, function()
			set.on = false
			SideSize(set)
			if set.spine then set.spine:Fit(nil) end   -- the kit doesn't hide the look's regions
		end)
	end
	set.on = true
	SideSize(set)
	set.spine = ns.Spine(kit, frame, key)
	local T, slot = ns.SIDE_TAB, ns.SIDE_TAB.slot
	local accent = { Shy.Theme.Accent() }
	for _, tab in ipairs(tabs) do
		local a = sideArt[tab]
		kit:Hide(tab.Background)
		kit:Hide(tab.SelectedTexture)   -- only sets its alpha: Sync still uses IsShown to find the open tab
		kit:Hide(tab.HighlightTexture)
		-- An invisible texture for the slot to sit on, so a click moves only the icon.
		local seat = ns.Own(kit, tab, "seat", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND")
			t:SetSize(slot, slot)
			t:SetPoint("CENTER", o, "CENTER", T.x, 0)
			return t
		end)
		kit:Lit(tab.TabGlow, seat, accent)
		a.tile = kit:Tile(tab, { to = seat })
		kit:Place(tab.Icon, slot, slot, { "CENTER", tab, "CENTER", T.x, 0 })
		kit:Unmask(tab.Icon, tab.Mask)
		kit:Crop(tab.Icon, unpack(SIDE.icon))
		kit:Tint(tab.Icon, SIDE.white, true)
		SideIcon(tab, a)
		a.wash = ns.Own(kit, tab, "wash", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, -7)
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 1)
			t:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, -1)
			return t
		end)
		SideWash(a.wash, accent, 0.3)
		local hot = ns.Own(kit, tab, "hot", function(o)
			local t = o:CreateTexture(nil, "HIGHLIGHT")
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 1)
			t:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, -1)
			return t
		end)
		SideWash(hot, C.hover, 0.16)
		a.line = ns.Own(kit, tab, "line", function(o)
			local t = o:CreateTexture(nil, "ARTWORK")
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 0)
			t:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 0, 0)
			t:SetWidth(2)
			return t
		end)
		a.line:SetColorTexture(1, 1, 1, 1)
		a.line:SetGradient("VERTICAL", CreateColor(Shy.Brand.Ramp(0)), CreateColor(Shy.Brand.Ramp(1)))
		a.rule = ns.Hairline(kit, tab, "rule")
		a.rule:ClearAllPoints()
		a.rule:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 5, 0)
		a.rule:SetPoint("TOPRIGHT", tab, "BOTTOMRIGHT", -5, 0)
		a.rule:SetHeight(1)
	end
	set:Sync()
	return set
end

-- Horizontal tabs. The game sets the open tab's font again each time you pick one, so TabSync puts ours back.
local TAB_ART = { "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" }
local tabbed = setmetatable({}, { __mode = "k" })   -- tab -> { kit (false once restored), line, glow, fonts }
local tabFaces, tabsHooked

-- Returns a function that gives `color`, adjusted to stay readable on the panel.
local function OnPanel(color)
	return function()
		local p, Theme = C.panel, Shy.Theme
		return Theme.Readable(color[1], color[2], color[3], p[1], p[2], p[3], Theme.LC_LABEL)
	end
end

local function TabSync(tab)
	local t = tabbed[tab]
	if not (t and t.kit) then return end
	local open = tab.LeftActive:IsShown()
	t.line:SetShown(open)
	t.glow:SetShown(open)
	-- The game disables the open tab, so its disabled font has to be the bright one.
	tab:SetNormalFontObject(open and tabFaces[2] or tabFaces[1])
	tab:SetHighlightFontObject(tabFaces[2])
	tab:SetDisabledFontObject(open and tabFaces[2] or tabFaces[3])
end

function ns.Tabs(kit, tabs)
	if ns.GameArt() then return end
	local Theme = Shy.Theme
	if not tabFaces then
		tabFaces = { CreateFont("ShySkinTab"), CreateFont("ShySkinTabOn"), CreateFont("ShySkinTabOff") }
		for _, face in ipairs(tabFaces) do
			face:SetFontObject(UI.TitleFont(UI.TYPE.body))
			UI.Follow(face)
		end
		Theme.Ink(tabFaces[1], OnPanel(UI.colors.dim))
		Theme.Ink(tabFaces[2], OnPanel(C.text))
		Theme.Ink(tabFaces[3], OnPanel(UI.colors.dim), 0.6)
	end
	if not tabsHooked then
		tabsHooked = true
		for _, name in ipairs({ "PanelTemplates_SelectTab", "PanelTemplates_DeselectTab", "PanelTemplates_SetDisabledTabState" }) do
			hooksecurefunc(name, TabSync)
		end
	end
	local r, g, b = Theme.Accent()
	for _, tab in ipairs(tabs) do
		for _, key in ipairs(TAB_ART) do kit:Hide(tab[key]) end
		local t = tabbed[tab]
		if not t then
			t = {}
			tabbed[tab] = t
		end
		if not t.kit then
			t.fonts = { tab:GetNormalFontObject(), tab:GetHighlightFontObject(), tab:GetDisabledFontObject() }
			After(kit, function()
				t.kit = false
				local was = t.fonts
				if was[1] then tab:SetNormalFontObject(was[1]) end
				if was[2] then tab:SetHighlightFontObject(was[2]) end
				if was[3] then tab:SetDisabledFontObject(was[3]) end
			end)
		end
		t.kit = kit
		local text = tab.Text
		t.line = ns.Own(kit, tab, "tabLine", function(o)
			local line = o:CreateTexture(nil, "ARTWORK")
			line:SetHeight(2)
			return line
		end)
		t.line:ClearAllPoints()
		t.line:SetPoint("TOPLEFT", text, "BOTTOMLEFT", -5, -5)
		t.line:SetPoint("TOPRIGHT", text, "BOTTOMRIGHT", 5, -5)
		UI.Paint(t.line, Theme.light)
		t.glow = ns.Own(kit, tab, "tabGlow", function(o)
			local glow = o:CreateTexture(nil, "BACKGROUND")
			glow:SetHeight(20)
			glow:SetColorTexture(1, 1, 1, 1)
			return glow
		end)
		t.glow:ClearAllPoints()
		t.glow:SetPoint("BOTTOMLEFT", t.line, "TOPLEFT")
		t.glow:SetPoint("BOTTOMRIGHT", t.line, "TOPRIGHT")
		t.glow:SetGradient("VERTICAL", CreateColor(r, g, b, 0.26), CreateColor(r, g, b, 0))
		TabSync(tab)
	end
end

function ns.Inset(kit, inset)
	if not inset or ns.GameArt() then return end
	kit:Hide(inset.NineSlice)
	kit:Hide(inset.Bg)
end

-- Item buttons
local slots = setmetatable({}, { __mode = "k" })   -- item button -> { kit (false once restored), tile }

-- If the quality is secret we can't color our border, so the game's shows instead.
function ns.ItemQuality(button, quality)
	local s = slots[button]
	if not (s and s.kit) then return end
	local border = button.IconBorder
	if quality ~= nil and issecretvalue(quality) then
		if border then s.kit:Fade(border, 1) end
		s.tile:Quality()
		return
	end
	if border then s.kit:Hide(border) end
	s.tile:Quality(quality)
end

function ns.ItemSlot(kit, button)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetHighlightTexture())
	local tile = kit:Tile(button, { icon = button.icon })
	local pushed = button:GetPushedTexture()
	if pushed then ns.Lit(kit, pushed, button, C.lit) end
	if button.Count then ns.Number(kit, button.Count) end
	local s = slots[button]
	if not s then
		s = {}
		slots[button] = s
		hooksecurefunc(button, "SetItemButtonQuality", ns.ItemQuality)
	end
	if not s.kit then
		After(kit, function() s.kit = false end)
	end
	s.kit, s.tile = kit, tile
	kit:Hide(button.IconBorder)
	return tile
end

function ns.SelectorButton(kit, button) IconButton(kit, button) end
