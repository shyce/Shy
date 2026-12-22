-- Painters for Blizzard's stock controls, shared by the window modules. Each takes the module's kit,
-- is safe to run again, and never sizes, shows or hides a Blizzard frame (leading controls on the title
-- strip are anchored beside the ×; the × itself stays on Blizzard's anchors).
--
--   ns.Window(kit, frame, opts)     -- a PortraitFrame / ButtonFrame / DefaultPanel as a panel; returns the plate's parts
--                                   -- (.headLeft where the strip's content begins, .iconX / .iconY for an own icon)
--                                   -- opts: to = region to fit instead of the frame
--                                   --       portrait = false (none) or "own" (room kept for the caller's 16 px icon)
--                                   --       picture = a game icon: what the native look's small ring shows
--                                   --       is, said = what the window is and who it is about: a look may show its
--                                   --         own picture in its portrait (ns.LookPortrait)
--                                   --       right = title's inset from the right edge (26)
--                                   --       close = { l, t, r, b } inset of the close plate in its button
--                                   --       leading = { ... } packed beside the × (UI.HeadRail)
--                                   --       x = the × where the frame keeps it under another name
--   ns.WINDOW                       -- header metrics: title, head, icon, iconX, iconY
--   ns.ScrollBar(kit, bar)          -- a MinimalScrollBar
--   ns.Button(kit, button, inset, size, primary)   -- a UIPanelButtonTemplate or three-slice text button in the
--                                   -- look's button make (kit:Key), its own art where it has one, as UI.Button;
--                                   -- size: text (12); primary: the accent's
--   ns.Dropdown(kit, dropdown, opts)   -- any game dropdown, every one through here (look: field, key, chooser);
--                                   -- always keeps the game's own menu, which Dropdowns.lua dresses (see below)
--   ns.SearchBox(kit, box, pad)     -- a SearchBoxTemplate edit box; pad = { x, y } outset
--   ns.Check(kit, check, opts)      -- a check button; opts: size (14), color (Shy.Skin.colors.on)
--   ns.Hairline(kit, owner, key, layer)   -- a 1-unit line for the caller to anchor
--   ns.IconPicker(kit, frame)       -- an IconSelectorPopupFrameTemplate window; returns the plate's parts
--   ns.Slider(kit, slider)          -- a MinimalSliderWithSteppersTemplate: groove, knob, steppers, labels
--   ns.Input(kit, box)              -- an InputBoxTemplate edit box
--   ns.Dialog(kit, frame, opts)     -- a frame with a DialogBorder*Template `Border` as a panel; returns the plate
--                                   -- opts: title = strip height (none without), close = { l, t, r, b }
--                                   -- (the game's own look: its border, title and × stay; `native` says so)
--   ns.Toggle(kit, frame, opts)     -- a frame holding a check `Button` and its `Label` (Edit Mode's toggles)
--   ns.SideRule(rule, shown)        -- the rule under a side tab: one screen pixel at any scale (none under the last)
--   ns.Spine(kit, frame, key)       -- the housing down a window's right edge behind square side tabs;
--                                   -- spine:Fit(lastTab) stands it down to that tab (nil hides it)
--   ns.SPINE                        -- its measures: top, under, out, lap
--   ns.SIDE_TAB                     -- a side tab on it: w, h, slot, left, top, x (every window's alike)
--   ns.SideTabs(kit, frame, tabs, opts)   -- LargeSideTabButtonTemplate tabs as slots on a spine; opts: key,
--                                   -- faces = { [index] = true } (a portrait, trimmed round); returns the set (:Sync)
--   ns.Tabs(kit, tabs)              -- PanelTabButtonTemplate tabs: the open one lit by a line under its name
--   ns.Inset(kit, inset)            -- an InsetFrameTemplate's stone and edge put away
--   ns.ItemSlot(kit, button)        -- an item button as a slot, its item's quality on the rim; returns the slot
--   ns.ItemQuality(button, quality) -- that slot's quality, where the game doesn't say it (an emptied slot)
--   ns.SelectorButton(kit, button)  -- a SelectorButtonTemplate icon (a macro's) as a slot
--
-- In a look that wears the game's own art (ns.GameArt: Native) the game's controls stay the game's: a painter of one
-- leaves it as it ships (a header's chooser aside: it stands on a piece of ours). The ×, the look's own make (ns.Close).
--
-- A button's three state fonts and a check button's follow-along mark aren't tracked by the kit:
-- `After` restores them on the kit's Restore.
-- Blizzard resets scroll bar and dropdown arrow art on every hover and press (SetAtlas), so that
-- art is faded by alpha, never swapped.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local CLEAR = { 0, 0, 0, 0 }

-- The window header's numbers are the core's (UI.HEAD.window).
local TITLE = UI.HEAD.window.line - 2   -- title strip height, inside the panel's edge
local ICON = UI.HEAD.window.icon        -- icon in the title strip
local HEAD = TITLE + 4                  -- bottom of the strip and its line
local ICON_X, ICON_Y = UI.HEAD.window.pad - 1, -(TITLE + 2 - ICON) / 2
-- Legacy inset kept for callers that still pass it; ns.Close sizes the game's button to the header control.
local CLOSE = { 0, 0, 0, 0 }
ns.CLOSE = CLOSE
local CHECK = Shy.MEDIA .. "GlyphCheck"
local LINE_LIFT = 20   -- a framed game window's title line stands this many levels over the window: over its own frames

ns.WINDOW = { title = TITLE, head = HEAD, icon = ICON, iconX = ICON_X, iconY = ICON_Y }

-- Restoring what the kit doesn't track

local undo = setmetatable({}, { __mode = "k" })   -- kit -> functions to run after its Restore

-- Runs fn once after the kit's next Restore. The kit is our own table, so wrapping its Restore taints nothing.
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

-- The small portrait our windows wear in the game's own look (the bags' layout's corner, a 36 ring), over a game window
-- made with the large one: its corner and picture put away, ours in their place. In it: a picture of ours
-- (opts.picture), or the window's own; a game icon a step smaller than the ring, its rim trimmed, on the portrait's
-- dark. A picture that can't be read leaves the game's as it is.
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

-- A look's own picture in a game window's portrait, where the look shows another in such a window than this client
-- does (UI.GamePortrait: by what the window is, and `said` of who it is about). A texture of ours pinned over the
-- game's portrait and cut round as the look cuts it; the game's is put away, never changed. True when ours shows.
local WHOLE = { 0, 0, 0, 0 }
function ns.LookPortrait(kit, frame, look, is, said)
	local UI = Shy.UI
	local holder = rawget(frame, "PortraitContainer")
	local portrait = type(holder) == "table" and rawget(holder, "portrait") or nil
	if type(portrait) ~= "table" or not UI.GamePortrait then return false end
	local G = UI.GameFrameOf(look)
	-- (A look with the small ring puts its own there: SmallPortrait.)
	if G.small ~= false then return false end
	-- (Asked with no texture: whether the look has one for it at all. None is made for a window it leaves alone.)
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
	-- (Nothing of the look's for this window now: the game's own back, as it was.)
	own:Hide()
	local was = kit:AlphaWas(portrait)
	if was then kit:Fade(portrait, was) end
	return false
end

-- opts.game: one of the game's own windows (not one made new). In the game's own look it keeps the game's chrome, its
-- frame, rock, portrait and × as it ships them (the very frame our own windows wear there), in silver when the look's
-- metal is; the set returned says so (`native`), names the game look whose frame it wears (`gameLook`) and the title's
-- words (`titleText`).
-- opts.read: a window read at a glance over the world (the loot window): its ground no clearer than UI.GROUND.read.
local GAME_DEEP = 5   -- how deep in a game window its controls are looked for: a page, its scroll bar, the thumb's art
local PAIRS = { "MaxMinButtonFrame", "MaximizeMinimizeButton" }   -- where a window keeps its maximize and restore pair
local NO_FRAME = {}   -- the frame a game look lays, while none is loaded to say
function ns.Window(kit, frame, opts)
	opts = opts or {}
	-- (native: in the game's own look whatever the theme's, a window kept out of your theme: its Standard switch.)
	if opts.game and (opts.native or ns.GameArt() or Shy.UI.LookSays("chrome")) then
		local UI = Shy.UI
		-- The frame the look worn lays on a window (a window kept out of your theme: the game's own look's).
		local G = UI.GameFrameOf and UI.GameFrameOf(opts.native and Shy.Theme.GAME_LOOK or nil) or UI.NATIVE or NO_FRAME
		local metal = G.plain ~= true and UI.NativeMetal and UI.NativeMetal() or nil
		-- (A look whose frame is not this client's art: laid on a frame of ours over the game's, the game's put away.)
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
		if metal and frame.NineSlice and not laid then
			for _, region in ipairs({ frame.NineSlice:GetRegions() }) do kit:Tint(region, metal) end
		end
		-- (Its ×: the whole red button in that color too, as our own windows' are; their size, on the bar's middle with the
		-- title, whatever corner the game seats it in. Out of a fight only, should it be protected.)
		local close = opts.x or rawget(frame, "CloseButton")
		if type(close) ~= "table" then close = nil end
		if metal and close then
			for _, t in ipairs({ close:GetNormalTexture(), close:GetPushedTexture(), close:GetDisabledTexture() }) do kit:Tint(t, metal) end
		end
		-- (What it holds in the look's own art too, where it has its own: tabs, scroll bars, fields, on textures of ours
		-- over the game's. Its red buttons' faces are the game's own, changed: nothing reads those back.)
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
		-- (The small portrait where the look wears it. Else the window keeps its own, at the size the frame is made for,
		-- under the look's picture where the look shows another in such a window: opts.is, opts.said.)
		if opts.portrait ~= false and G.small ~= false then
			SmallPortrait(kit, frame, metal, opts)
		elseif opts.is then
			local pictured = ns.LookPortrait(kit, frame, G.key, opts.is, opts.said)
			-- (opts.stands: a piece of the game's that stands in the ring. Away under the look's picture, else as it was.)
			local piece = opts.stands
			if piece and pictured then
				kit:Hide(piece)
			elseif piece and kit:AlphaWas(piece) then
				kit:Fade(piece, kit:AlphaWas(piece))
			end
		end
		-- (Under all of it, the rock our windows lay: a page whose own ground the skin put away shows it, not the world.
		-- One on the game's flat ground, its bags and its loot, keeps that.)
		if not (UI.GameFlat and UI.GameFlat(frame)) then
			local ground = ns.Own(kit, frame, "nativeGround", function(o) return o:CreateTexture(nil, "BACKGROUND", nil, -8) end)
			-- (Inside the frame's metal, wherever this window's stands: the look's own frame, else the game's.)
			UI.NativeGround(ground, opts.to or frame, nine, laid and over or nil)
		end
		local container = frame.TitleContainer
		return { owner = frame, native = true, gameLook = G.key, titleText = type(container) == "table" and container.TitleText or nil }
	end
	local to = opts.to or frame
	kit:Hide(frame.NineSlice)
	kit:Hide(frame.Bg)
	kit:Hide(frame.TopTileStreaks)

	-- A portrait the window draws apart from its frame (the guild window's PortraitOverlay: its tabard in a ring), which
	-- would stand over the title bar: away with the frame's own.
	local overlay = rawget(frame, "PortraitOverlay")
	if type(overlay) == "table" then kit:Hide(overlay) end
	local icon
	local holder = frame.PortraitContainer
	local portrait = holder and holder.portrait
	if portrait then
		if opts.portrait == nil and portrait:IsShown() then
			if kit:Has(portrait) then kit:Fade(portrait, 1) end   -- undo a fade from an earlier pass
			kit:Unmask(portrait, holder.CircleMask)
			icon = portrait
		else
			kit:Hide(portrait)
			if opts.portrait == "own" then icon = true end
		end
	end
	local title = frame.TitleContainer and frame.TitleContainer.TitleText
	local closeInset = opts.close or CLOSE
	-- Every window's header the same, ours or the game's: a window's size, grown as the look asks (UI.HeadGrowFor), its
	-- line `lineAt` under the frame's top (a window we laid out: where its content starts under it, the window size's own;
	-- a game window framed as it is: the foot of the game's title bar, its tabs and lists under it). It stands up past
	-- the frame's top by what that leaves over, so nothing of the window moves.
	local head = "window"
	local size = UI.HEAD[head]
	local tall = size.line + UI.HeadGrowFor(size)
	local lineAt = opts.lineAt or size.line
	local set = kit:Head(frame, { size = head, height = tall ~= size.line and tall or nil, inset = { 0, lineAt - tall, 0, 0 },
		to = to, text = title, icon = icon, right = opts.right, leading = opts.leading, read = opts.read })
	set.owner = frame
	-- The accent line under the title bar, over what the window lays at its top (its inset, its tabs): those are frames of
	-- its own, which stand over anything drawn on the window itself.
	if set.line then
		local over = ns.Own(kit, frame, "headLineOver", function(o)
			local f = CreateFrame("Frame", nil, o)
			f:SetAllPoints(o)
			return f
		end)
		over:SetFrameLevel(frame:GetFrameLevel() + LINE_LIFT)
		UI.LineOver(set.line, over)
	end
	-- Where an owner's own 16 px icon stands (portrait = "own"): nested inside the look's border as the kit's is.
	set.iconX, set.iconY = set.headLeft - 1, UI.HeadStripMid(set) + ICON / 2
	local pack = { leading = opts.leading, closeTrim = closeInset[3] or 0, closePlate = closeInset, size = head }
	local x = opts.x or frame.CloseButton
	if x then
		ns.Close(kit, x, closeInset, nil, nil, head)
		pack.close = x
	end
	-- The game's maximize and restore pair (MaximizeMinimizeButtonFrameTemplate: the spellbook's), keyed as the × is and
	-- standing next to it. (Each button fills the pair's frame, so the frame is what the rail places.)
	local pair = rawget(frame, "MaximizeMinimizeButton") or rawget(frame, "MaxMinButtonFrame") or rawget(frame, "MaximizeMinimizeFrame")
	if type(pair) == "table" and type(rawget(pair, "MaximizeButton")) == "table" and type(rawget(pair, "MinimizeButton")) == "table" then
		local slot = UI.HEAD[head].control
		ns.Close(kit, pair.MaximizeButton, closeInset, Shy.MEDIA .. "GlyphMaximize", nil, head)
		ns.Close(kit, pair.MinimizeButton, closeInset, Shy.MEDIA .. "GlyphRestore", nil, head)
		kit:Place(pair, slot, slot, { "CENTER", frame, "TOPRIGHT", 0, 0 })
		local leading = { pair }
		for _, entry in ipairs(opts.leading or {}) do leading[#leading + 1] = entry end
		pack.leading = leading
	end
	kit:HeadRail(set, pack)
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

function ns.ScrollBar(kit, bar)
	if ns.GameArt() then return end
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

-- A button swaps its font object by state (normal, highlight, disabled), so the skin is three
-- shared font objects a text size, recolored on each paint.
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
	-- (Held to read on the look's button face, as the words on our own buttons are: light words never sink into a
	-- light face.)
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
	-- (own: a look whose buttons are art of its own, Heritage's, wears it here as on a button of ours.)
	local set = kit:Key(button, { inset = inset, primary = primary, own = true })

	local face = Faces(size or BUTTON_TEXT)
	if not fonts[button] then
		fonts[button] = { button:GetNormalFontObject(), button:GetHighlightFontObject(), button:GetDisabledFontObject() }
		After(kit, function() PutFonts(button) end)
	end
	-- The current text, before the button's next state change applies the fonts.
	local text = button:GetFontString()
	if text then kit:FontObject(text, button:IsEnabled() and face[1] or face[3]) end
	button:SetNormalFontObject(face[1])
	button:SetHighlightFontObject(face[2])
	button:SetDisabledFontObject(face[3])
	return set
end

-- A dropdown

local dropdowns = setmetatable({}, { __mode = "k" })   -- dropdown -> its kit (false once restored)
local choosers = setmetatable({}, { __mode = "k" })    -- dropdown -> its chooser (look "chooser")
local icons = setmetatable({}, { __mode = "k" })       -- dropdown -> its rows' glyphs (opts.icons)

-- A painted dropdown's rows' glyphs (UI.MenuIcon's), for the game's menu it opens (Dropdowns.lua).
function ns.DropdownIcons(dropdown)
	return dropdown and dropdowns[dropdown] and icons[dropdown] or nil
end

local function InkDropdown(dropdown)
	if not dropdown.Text then return end
	local c = dropdown:IsEnabled() and C.text or UI.colors.dim
	dropdown.Text:SetTextColor(c[1], c[2], c[3])
end

-- A chooser: lit under the mouse and while its menu is open, dim at rest, its caret turned over while open.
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

-- A change of theme: a chooser's colors again, its hover box and its glyphs.
function ns.ChooserColors(kit, dropdown)
	if not choosers[dropdown] then return end
	kit:Plate(dropdown, Chooser.plate)
	ChooserLook(dropdown)
end

-- The glyph before the caret (a Skin.GLYPH entry).
function Chooser:SetGlyph(file)
	self.glyph:SetTexture(file)
	self.glyph:SetShown(file ~= nil)
end

-- A chooser of words: the words as long as they are, cut to `most`, the caret just after them. Returns the
-- chooser's width (room, words, gap, caret, room) for the caller to size the game's button. Words that fit are
-- left their own length, so nothing they are lettered in afterwards (a shadow, an outline) can cut them.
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
	-- Once a dropdown: the mouse and the menu's opening and closing light it.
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

-- The game's dropdowns, every one through here: the button in the family's make, and the menu it opens.
--   look "field" (default)  a WowStyle1 dropdown: its words on a plate, our caret at its end
--        "key"              an arrow-only dropdown (WowStyle1Arrow): a square plate with our caret
--        "chooser"          a header's, quiet until hovered: a glyph (opts.glyph) or words of the game's (opts.words,
--                           a font string it shows) and our caret after them; lit and its caret turned while its
--                           menu is open. Returns the chooser: :SetGlyph(file), :Fit(most), .width (the caller
--                           sizes the game's button: a painter here never does)
--   icons                   its rows' glyphs on the rail, drawn by Dropdowns.lua:
--                           { [row's words] = a UI.MenuGlyph name } or function(words, description) -> a name (UI.MenuIcon)
--   inset                   the plate in the button (field: { 0, 1, 0, 2 }; key: none)
-- Returns the kit's set (field, key) or the chooser.
function ns.Dropdown(kit, dropdown, opts)
	opts = opts or {}
	local look = opts.look or "field"
	if look ~= "chooser" and ns.GameArt() then return end
	icons[dropdown] = opts.icons
	-- The game's art, as far as the dropdown's template has any (an arrow-only one has no background). The arrow's
	-- atlas is set again on every state change: faded, never swapped. A chooser shows its own glyph or words, so
	-- the dropdown's own words (its choice's name, which the game writes in again) are faded too.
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
		-- The button is 25 tall with its text 13 down: the plate is 22, centered on the text.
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

local marks = setmetatable({}, { __mode = "k" })   -- check button without checked art -> { mark, on = skinned }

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
	-- The box as the family's checkbox is made (a keyed piece), the mark in the accent.
	local set = kit:Key(check, { inset = { x, y, x, y } })

	local checked = check:GetCheckedTexture()
	if checked then
		-- The engine shows and hides the checked texture, so the mark is its art.
		kit:Art(checked, CHECK, { fit = check, x = x + 2, y = y + 2, color = color, blend = "BLEND" })
		kit:Art(check:GetDisabledCheckedTexture(), CHECK, { fit = check, x = x + 2, y = y + 2, color = C.idle, blend = "BLEND" })
		return set
	end

	-- No checked texture: our own mark. A click checks without calling SetChecked, so both are hooked.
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

-- A hairline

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

-- BorderBox holds the nine slice and also the name box and buttons, so its pieces are faded one by one.
-- The grid gets its view on first show and its buttons are pooled: each is skinned from the scroll
-- box's initialize callback. A button's icon texture is never changed: Blizzard reads the pick back from it.
local NINE = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
local TRIM = UI.ICON_TRIM   -- trims the icon's own dark rim

local pickers = setmetatable({}, { __mode = "k" })   -- picker -> its kit (false once restored)
local seats = setmetatable({}, { __mode = "k" })     -- icon button -> Blizzard's empty-slot texture (false: none)

-- The empty-slot texture is unnamed: found once, before we add any texture, as the one that isn't a named piece.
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

-- Once per button: afterwards Blizzard only changes its icon and toggles SelectedTexture.
local function IconButton(kit, button)
	local icon = button:GetNormalTexture()
	if not icon or kit:Has(icon) then return end
	kit:Hide(Seat(button))
	kit:Hide(button:GetHighlightTexture())   -- the slot has its own hover glow
	kit:Tile(button, { to = icon, icon = icon })
	kit:Crop(icon, unpack(TRIM))
	kit:Lit(button.SelectedTexture, icon, { Shy.Theme.Accent() })
end

-- Color first, so the kit records Blizzard's: a font object brings its own.
local function Label(kit, text, color)
	if not text then return end
	kit:Text(text, color)
	kit:FontObject(text, UI.TextFont(UI.TYPE.note))
	kit:Text(text, color)
end

function ns.IconPicker(kit, frame)
	local box = frame.BorderBox
	kit:Hide(frame.BG)
	for _, piece in ipairs(NINE) do kit:Hide(box[piece]) end
	local set = kit:Plate(frame, { panel = true, window = true })

	local edit = box.IconSelectorEditBox
	kit:Hide(edit.IconSelectorPopupNameLeft)
	kit:Hide(edit.IconSelectorPopupNameMiddle)
	kit:Hide(edit.IconSelectorPopupNameRight)
	kit:Plate(edit, { inset = { -6, -2, -6, -2 }, fill = UI.colors.bg, hover = true })
	-- The edit box keeps Blizzard's font. An edit box is its own font object: swapping and restoring
	-- it makes it its own parent and the client crashes with a stack overflow.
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

-- A slider with steppers (MinimalSliderWithSteppersTemplate): a groove filled in the accent up to a
-- steel knob over Blizzard's thumb, minus and plus plates for the steppers, labels in Shy's font.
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
	-- The steppers are odd shapes (11 x 19, 9 x 18): each gets one small square plate, centred.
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

-- An edit box (InputBoxTemplate). It keeps Blizzard's font: an edit box is its own font object.
function ns.Input(kit, box)
	if ns.GameArt() then return end
	kit:Hide(box.Left)
	kit:Hide(box.Middle)
	kit:Hide(box.Right)
	return kit:Plate(box, { inset = { -6, -2, -2, -2 }, fill = UI.colors.bg, hover = true })
end

-- A dialog whose border is a DialogBorder*Template frame (`Border`, laid at the dialog's own level).
-- The plate is drawn on the border: a dialog that lays itself out measures its own regions, never a
-- child it ignores in layout.
function ns.Dialog(kit, frame, opts)
	opts = opts or {}
	-- (Silver.lua greys its border in silver.)
	if ns.GameArt() then return { owner = frame, native = true } end
	local border = frame.Border
	kit:HideRegions(border)
	for _, piece in ipairs(NINE) do kit:Hide(border[piece]) end
	kit:Hide(border.Bg)
	local set = kit:Plate(border, { panel = true, title = opts.title, window = true })
	if frame.Title then
		kit:FontObject(frame.Title, UI.TitleFont(UI.HEAD.window.text))
		kit:Text(frame.Title, UI.colors.text)
		-- Left on the strip's middle, as every Shy window's title, clear of the close button.
		if opts.title then
			kit:Justify(frame.Title, "LEFT")
			kit:Place(frame.Title, nil, nil, UI.HeadPoint("LEFT", set, "LEFT", UI.HeadLeft(set) + 2),
				UI.HeadPoint("RIGHT", set, "RIGHT", -UI.HeadCloseReserve(set)))
		end
	end
	set.owner = frame
	local closeInset = opts.close or CLOSE
	local pack = { closeTrim = closeInset[3] or 0, closePlate = closeInset }
	if frame.CloseButton then
		ns.Close(kit, frame.CloseButton, closeInset)
		pack.close = frame.CloseButton
	end
	kit:HeadRail(set, pack)
	return set
end

-- A toggle: a frame holding a check button (`Button`) and its `Label`. Blizzard's box is 32 wide for
-- an 18 plate, so the label is brought in to sit by the plate (a region's anchor, not the frame's).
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

-- A spine: fill and edge on the window's BACKGROUND layer, under the window's own edge (BORDER), so the two
-- read as one housing; brackets in the accent on its outer corners; the window's look round it (its rim and
-- light, no shade or glow of its own: the window's runs round both). It starts SPINE.top down, laps SPINE.lap
-- under the window's edge, and ends SPINE.under below the last tab and SPINE.out past it.
-- A side tab on a spine (ns.SIDE_TAB, the character window's and the spellbook's alike): w by h, its slot
-- `slot` square, `left` in from the window's edge and 5 from the tab's other sides. With the spine's measures
-- that leaves the same 9 round the slots on every side of the rail: the window's edge to a slot, a slot to the
-- spine's far side, the spine's top (the header's line, 26 down) to the first, the last to its foot. The first
-- tab stands 30 down, as the character window's do.
ns.SPINE = { top = 26, under = 4, out = 4, lap = 3 }
ns.SIDE_TAB = { w = 42, h = 38, slot = 28, left = 9, top = 30 }
ns.SIDE_TAB.x = math.floor(ns.SIDE_TAB.left + (ns.SIDE_TAB.slot - ns.SIDE_TAB.w) / 2)   -- the slot's middle from the tab's
local SPINE = ns.SPINE
local spines = setmetatable({}, { __mode = "k" })   -- frame -> key -> the look's regions, built once

local SpineMixin = {}

function ns.SideRule(rule, shown)
	rule:SetShown(shown)
	if not shown then return end
	local per = Shy.UI.Per(rule)
	if per then rule:SetHeight(1 / per) end
end

-- first: the spine starts over that tab instead, where a window's tabs start lower than SPINE.top.
function SpineMixin:Fit(last, first)
	for _, part in ipairs(self.parts) do part:SetShown(last ~= nil) end
	if not last then
		for _, t in ipairs(UI.LookParts(self.look)) do t:Hide() end
		return
	end
	for i = 1, 2 do   -- fill and edge; the brackets and the look's regions are anchored to the edge
		local t = self.parts[i]
		t:ClearAllPoints()
		if first then
			t:SetPoint("TOPLEFT", first, "TOPLEFT", -SPINE.lap, ns.SIDE_TAB.top - SPINE.top)
		else
			t:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", -SPINE.lap, -SPINE.top)
		end
		t:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", SPINE.out, -SPINE.under)
	end
	-- Shown whole above: dressed again, so only the look's own regions stay.
	self:Dress()
end

function SpineMixin:Dress()
	local look, panel = Shy.Theme.Look(), Skin.colors.panel
	-- The fill the window's own is, in its look (the leather's tone, the steel's).
	self.parts[1]:SetColorTexture(UI.LookFill(look, panel[1], panel[2], panel[3], panel[4] or 1))
	UI.LookDress(self.look, look, { fill = self.parts[1], forged = self.forged, metal = Skin.colors.metal })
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
	-- The look's regions, fitted to the edge, under the window's own: built once a frame and key.
	local byKey = spines[frame]
	if not byKey then
		byKey = {}
		spines[frame] = byKey
	end
	local look = byKey[key]
	if not look then
		-- A look kind's regions, made later, go under the window's own art with the rest.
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
	-- The spine is the window's housing, its look's regions with it (rivets made later too): reported once a
	-- frame and key, so the watch fades it and nothing takes it for what the window shows.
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

-- Side tabs on a spine (LargeSideTabButtonTemplate): each a slot with its picture, the open one lit by a wash and
-- a line down its left. The tabs become ns.SIDE_TAB's size, out of a fight should they be protected, and go back
-- with the kit; nothing else of the game's is sized.
local SIDE = { icon = UI.ICON_TRIM, face = UI.FACE_TRIM, dim = UI.TAB_DIM, white = { 1, 1, 1 } }
local sides = setmetatable({}, { __mode = "k" })      -- frame -> key -> the set
local sideArt = setmetatable({}, { __mode = "k" })    -- tab -> our regions on it, its set, the size it had

local SideMixin = {}

local function SideWash(texture, color, alpha)
	texture:SetColorTexture(1, 1, 1, 1)
	texture:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], alpha), CreateColor(color[1], color[2], color[3], 0))
end

-- The game sets the picture's size and tex coords again whenever a tab is checked.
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
	-- The game nudges the picture from its own anchor on a press; ours stands on its seat, so nudge from there.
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
			if set.spine then set.spine:Fit(nil) end   -- (the look's own regions on it aren't the kit's to hide)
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
		kit:Hide(tab.SelectedTexture)   -- Sync reads its shown state for the open tab
		kit:Hide(tab.HighlightTexture)
		-- Where the slot stands: the tile and the game's pulse are fitted to it, so a press nudges only the picture.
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

-- Tabs under a window or over a pane (PanelTabButtonTemplate): the name in the display font, the open one lit by
-- a line of light under it with a glow rising behind. A tab swaps its font object by state, and the game gives
-- the open one a font of its own each time it is picked, so ours are given again after every change.
local TAB_ART = { "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" }
local tabbed = setmetatable({}, { __mode = "k" })   -- tab -> { kit (false once restored), line, glow, fonts }
local tabFaces, tabsHooked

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
	-- The open tab is disabled by the game: it reads in the lit face.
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

-- An inset (InsetFrameTemplate): its stone and edge put away, the window's own ground showing through.
function ns.Inset(kit, inset)
	if not inset or ns.GameArt() then return end
	kit:Hide(inset.NineSlice)
	kit:Hide(inset.Bg)
end

-- An item button of the game's as a slot: its picture in the family's frame, the item's quality on the rim (the
-- game's own border back where the quality can't be read). The button stays the game's: nothing covers it.
local slots = setmetatable({}, { __mode = "k" })   -- item button -> { kit (false once restored), tile }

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
