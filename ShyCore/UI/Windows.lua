-- Part of Shy.UI: windows (UI.Window) and what they're made of: page headers, icon and close buttons, title bars
-- (UI.Head), maximizing, footers and closing with Esc. Also UI.Themed, UI.Armed and UI.Stepper. UI.lua lists all the
-- parts.

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, max, min = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.max, math.min
local PAD, Sound = P.PAD, P.Sound

-- An addon's page header: emblem, name, accent line and tagline. Returns the emblem.
function UI.PageHeader(parent, addon, titleSize)
	local emblem = B.CreateEmblem(parent, addon.mark, 64)
	emblem:SetPoint("TOPLEFT", 24, -22)

	local title = B.CreateTitle(parent, addon.internal and "" or addon.suffix, titleSize or UI.TYPE.hero)
	title:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 22, 8)

	local bar = B.CreateLine(parent, 300, 2)
	bar:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, 0)

	local sub = UI.Text(parent, (addon.tagline or "") ..
		(addon.version and ("   |cff888888v" .. addon.version .. "|r") or ""), 13)
	sub:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -7)
	return emblem
end

-- UI.GlyphButton(parent, glyph, size, onClick, opts): a button with an icon instead of text. It's a UI.KeyPress button,
-- so it has b:SetOn and b:SetPrimary. b.glyph is the icon's texture.
--   size          the height, and the width unless opts.width is set
--   opts.glyph    the icon's size (size - 8)
--   opts.fill     the button's color, as in UI.KeyPress
--   opts.tip      { title, text } for a tooltip
--   opts.secure   makes a secure button called opts.name. onClick is ignored: set its attributes, out of combat
--   opts.cross, opts.maxi, opts.mini   it closes, maximizes or minimizes a window. Some looks use the game's art for those
function UI.GlyphButton(parent, glyph, size, onClick, opts)
	opts = opts or {}
	local b = CreateFrame("Button", opts.name, parent, opts.secure and "SecureActionButtonTemplate" or nil)
	b:SetSize(opts.width or size, size)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.Mipped(b.glyph, glyph)
	b.glyph:SetPoint("CENTER")
	UI.GlyphFit(b.glyph, opts.glyph or size - 8)
	if opts.secure then
		b:RegisterForClicks("AnyUp")
	else
		b:SetScript("OnClick", function(self)
			if self.dimmed then return end
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			onClick(self)
		end)
	end
	if opts.tip then UI.Help(b, opts.tip[1], opts.tip[2]) end
	-- UI.KeyPress paints the button right away, so set these first.
	if opts.cross then b.cross = b.glyph end
	if opts.maxi then b.maxi = true end
	if opts.mini then b.mini = true end
	return UI.KeyPress(b, { fill = opts.fill, glyphs = { b.glyph }, sink = { b.glyph }, plain = not opts.secure })
end

UI.CLOSE_GLYPH = Shy.MEDIA .. "GlyphClose"

-- The × of a window or card. size: the button's. glyph: the cross's. secure: a global name, to make it a secure button
-- that also works in combat. Then onClick is ignored and the caller sets its attributes.
function UI.Close(parent, size, glyph, onClick, secure)
	return UI.GlyphButton(parent, UI.CLOSE_GLYPH, size, onClick, { glyph = glyph, fill = C.bg, cross = true,
		secure = secure ~= nil, name = secure })
end

-- Every header. Looks have borders of different widths, so headers are laid out again when the look changes.
local heads = setmetatable({}, { __mode = "k" })

local PlaceTabs
-- Lays out a header's icon, title and buttons for the current look.
local function PlaceHead(head)
	local f, opts, size = head._house, head._opts, head.size
	local house = f and f.shyLook
	if house then house.owner = f end
	local mid = house and UI.HeadStripMid(house, size) or -head.mid
	head.mid = -mid
	-- band: the look draws the title bar itself. The header gets its height, and buttons that fit in it.
	local band = house and UI.HeadBand(house)
	head.high = band and band.height or ((head.shyDesignH or (size.line + UI.LINE)) + (house and house.headGrow or 0))
	head:SetHeight(head.high)
	local x = UI.HeadLeft(house, size)
	if head.icon then
		head.icon:ClearAllPoints()
		head.icon:SetPoint("LEFT", head, "TOPLEFT", x, mid)
		x = x + (size.emblem or size.icon) + size.after
	end
	head.x = x
	local lift = opts and opts.lift or 0
	if head.title then
		head.title:ClearAllPoints()
		head.title:SetPoint("LEFT", head, "TOPLEFT", x, mid + lift)
	end
	-- The controls, from the right: the ×, then the buttons.
	local apart, right = size.apart or 2, UI.HeadCloseRight(house, size)
	local any = false
	if head.close then
		-- A secure button can't be moved in combat, so the header is placed again when it ends.
		head.closeWaits = head.close:IsProtected() and InCombatLockdown() or nil
		if not head.closeWaits then
			head.close:ClearAllPoints()
			head.close:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
		end
		if head.close:IsShown() then
			right = right + size.control + apart
			any = true
		end
	end
	for i, b in ipairs(head.buttons or {}) do
		local def = opts.buttons[i]
		if not def.glyph then b:SetHeight(band and math.min(band.control, size.control) or size.control) end
		-- A look's title bar already has room for these in UI.HeadCloseRight, so they don't add to `right`.
		if band and (def.maxi or def.mini) then
			b:ClearAllPoints()
			b:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
		elseif not (def.hidden and not b:IsShown()) then
			b:ClearAllPoints()
			b:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid)
			right = right + (def.glyph and size.control or def.width or def[2]) + apart
			any = true
		end
	end
	right = any and right - apart + (size.gap or 8) or right + size.pad
	head.right = right
	if head.title then
		head.title:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid + lift)
	end
	-- The native look moves the × to where the game has it.
	if house and UI.OnHeadPlaced then UI.OnHeadPlaced(house) end
end

-- Returns how far the middle of a font string's capitals is below the middle of its line. It depends on the font and the
-- size, so a title and tabs in different fonts need it to be level. 0 without a font string.
local function LettersOff(fs)
	if not fs then return 0 end
	local file, size, flags = fs:GetFont()
	local _, _, under = Theme.InkIn(file, size, flags, nil, true)
	return under
end

-- Puts the tabs between the title's text and the buttons, with their text level with the title's. If they don't fit, they
-- scroll. The title's frame reaches all the way to the buttons, so its text has to be measured.
PlaceTabs = function(head)
	local tabs = head.tabs
	if not tabs then return end
	local title, words = head.title, 0
	if title then
		words = title.GetUnboundedStringWidth and title:GetUnboundedStringWidth() or title:GetWidth()
		if issecretvalue(words) or not words then words = 0 end
	end
	local left = head.x + (title and words + 30 or 0)
	tabs:ClearAllPoints()
	local band = UI.HeadBand(head._house)
	local tall = band and band.height or tabs.shyTall
	tabs:SetTextSize(band and band.text or nil)
	-- The tabs' middle is on the bar's, so their top is half their height above it.
	tabs:SetTall(tall, band and band.seam and band.seam - (band.mid - tall / 2) or nil)
	local mid
	if band then
		left, mid = band.after, tall / 2
		tabs:SetPoint("LEFT", head, "TOPLEFT", left, -band.mid)
	else
		mid = head.mid - (head.high - tall)
		tabs:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", left, 0)
	end
	tabs:SetMid(mid + LettersOff(UI.TitleWords(head._house)) - LettersOff(tabs.tabs[1] and tabs.tabs[1].text))
	local wide = head:GetWidth()
	if not issecretvalue(wide) and wide and wide > 0 and head.right then tabs:SetRoom(math.max(60, wide - left - head.right)) end
end

-- After a look or font change. Hidden headers wait until they're shown.
local function Replace(head)
	PlaceHead(head)
	PlaceTabs(head)
end
local lastHeadLook, lastHeadStamp, lastHeadFont
Shy:On("SHY_THEME", function()
	local look, stamp, font = Theme.Look(), Theme.LookStamp(), Theme.FontShown()
	if look == lastHeadLook and stamp == lastHeadStamp and font == lastHeadFont then return end
	lastHeadLook, lastHeadStamp, lastHeadFont = look, stamp, font
	local turns = Shy.Turns
	for head in pairs(heads) do
		if turns then
			-- Headers with tabs go in the panels' rank, or their text would be off the new title bar until every panel is done.
			turns.Seen(head, Replace, head, head.tabs and turns.RANK.first or turns.RANK.piece)
		elseif not Shy.WhenSeen(head, head, Replace) then
			Replace(head)
		end
	end
end)
Shy:On("SHY_FONT", function()
	local turns = Shy.Turns
	local rank = turns and turns.RANK.piece
	for head in pairs(heads) do
		if head.tabs then
			if turns then
				turns.Seen(head, PlaceTabs, head, rank)
			elseif not Shy.WhenSeen(head, head, PlaceTabs) then
				PlaceTabs(head)
			end
		end
	end
end)
do
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function()
		for head in pairs(heads) do
			if head.closeWaits then PlaceHead(head) end
		end
	end)
end

-- UI.Head(frame, opts): a header with a title, icon, buttons and tabs. It also draws the frame's panel. Every option is
-- optional.
--   size      "piece" (default), "window" or "main". The sizes are in UI.HEAD
--   title     the text, or
--   brand     an addon's name without the Shy ("Quest" shows ShyQuest)
--   height    a taller header, for a search box or tabs (see UI.HeadSize)
--   lift      raises the title from the middle, to make room for a line under it
--   icon      goes before the title: small for "window", a glowing emblem for "main"
--   close     function run by the ×. Or { press = button, name = "Name" } for a secure × that clicks a game window's
--             close button. press can be a function that returns the button
--   buttons   from right to left, after the ×. Each is one of:
--               { "Options", 76, fn }                              text, width, click
--               { glyph = path, tip = { title, text }, click = fn }
--               { search = { placeholder, onChange, onEnter }, width = 160 }
--             With hidden = true it starts hidden and leaves no gap. After showing or hiding it, call head:Place()
--   tabs      { labels, onSelect }, in the same row as the title
--   drag      a Shy.HUD box that the header drags
--   bare      true for a header with only buttons, on top of the content. It still drags
--   panel     options for UI.Panel, or false for no panel. panel.hud: a HUD piece, not a window
--   body      whether the content gets a frame inside the look's border (UI.Body). Default: yes for a window, no for a
--             HUD piece, since a piece has a fixed size and its content must have room to shrink
-- Returns the header frame, with .title, .icon, .close, .buttons, .tabs, .size (its UI.HEAD entry), .x (where the title
-- starts), .mid (from the top to the middle of the title) and .right (from the right edge to the end of the buttons).
function UI.Head(f, opts)
	opts = opts or {}
	local size = UI.HeadSize(opts.size, opts.height)
	if opts.panel ~= false then
		local panel = opts.panel or {}
		-- With a cap the title strip starts at the panel's edge, otherwise 2 units inside it. A bare header has no strip.
		if not opts.bare then panel.title = panel.cap and size.line or size.line - 2 end
		panel.lip = size.lip
		if panel.window == nil and panel.looks == nil then panel.window = true end
		UI.Panel(f, panel)
		if opts.body or (opts.body == nil and not panel.hud) then UI.Body(f) end
	end
	-- For a thick border a window's header gets taller (UI.HeadGrow). A HUD piece's title moves down (UI.HeadDrop).
	if f.shyLook and (opts.size == "window" or opts.size == "main") then f.shyLook.headGrows, f.shyLook.headSize = true, size end
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(size.line + UI.LINE)
	head.shyDesignH = size.line + UI.LINE   -- its normal height, which a look with a title bar changes
	head.shyUnder = opts.bare and 0 or head.shyDesignH   -- where the content starts
	head.size, head.mid = size, UI.HeadMiddle(2, size.line - 2, size.lip)
	if opts.brand then head.brandWords = B.Plain(opts.brand) end   -- for looks that draw the title themselves
	if opts.drag then Shy.HUD.DragHandle(opts.drag, head) end

	local x = size.pad
	if opts.icon then
		if size.emblem then
			head.icon = B.CreateEmblem(head, opts.icon, size.emblem)
			head.icon:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid)
			x = x + size.emblem + size.after
		else
			head.icon = head:CreateTexture(nil, "ARTWORK")
			head.icon:SetSize(size.icon, size.icon)
			head.icon:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid)
			Theme.Icon(head.icon, opts.icon)
			x = x + size.icon + size.after
		end
	end
	head.x = x
	local words = opts.brand and B.Plain(opts.brand) or opts.title
	if words then
		head.title = UI.TitleText(head, words, size.text)
		head.title:SetWordWrap(false)
		head.title:SetPoint("LEFT", head, "TOPLEFT", x, -head.mid + (opts.lift or 0))
	end
	if head.title and f.shyLook then UI.LookTitle(f.shyLook, head.title, true) end

	head._house, head._opts = f, opts
	if not f.head then f.head = head end
	if type(opts.close) == "table" then
		-- Clicks the game's close button, so its window closes normally and without taint. The game's gamepad mode presses
		-- f.CloseButton for B.
		local press = opts.close.press
		if type(press) == "function" then press = press() end
		local x = UI.Close(head, size.control, size.glyph, nil, opts.close.name)
		x:SetAttribute("useOnKeyDown", false)
		x:SetAttribute("type1", "click")
		x:SetAttribute("clickbutton", press)
		f.CloseButton = x
		head.close = x
	elseif opts.close then
		head.close = UI.Close(head, size.control, size.glyph, opts.close)
	end
	head.buttons = {}
	for i, def in ipairs(opts.buttons or {}) do
		local b
		if def.glyph then
			b = UI.GlyphButton(head, def.glyph, size.control, def.click, { glyph = size.glyph, fill = C.bg, tip = def.tip, maxi = def.maxi,
				mini = def.mini })
		elseif def.search then
			b = UI.SearchBox(head, def.width, { height = size.control, placeholder = def.search.placeholder,
				onChange = def.search.onChange, onEnter = def.search.onEnter })
		else
			b = UI.Button(head, def[1], def[2], def[3])
			b:SetHeight(size.control)
			UI.SetFill(b, C.bg)
		end
		if def.hidden then b:Hide() end
		head.buttons[i] = b
	end
	head.Place = function(self)
		PlaceHead(self)
		PlaceTabs(self)
	end
	PlaceHead(head)
	heads[head] = true
	if opts.tabs then
		head.tabs = UI.Tabs(head, opts.tabs[1], opts.tabs[2], nil, size.text, f, { tall = size.line - size.lip })
		PlaceTabs(head)
	end
	-- UI.Panel fitted the look before there was a header. Fit it again, then the body under the header, then the header.
	if f.shyLook then UI.LookFit(f.shyLook, true) end
	if f.shyLook then UI.HeadFit(f.shyLook) end
	if f.shyBody then UI.PlaceBody(f) end
	head:Place()
	-- Gamepad support for anything with a window header and a ×, even when it wasn't made with UI.Window (the bags).
	if (opts.size == "window" or opts.size == "main") and (type(opts.close) == "function" or type(opts.close) == "table") then
		local hud = type(opts.panel) == "table" and opts.panel.hud and true or nil
		PAD.Window(f, type(opts.close) == "function" and opts.close or nil, hud)
	end
	return head
end

-- UI.PinHead(head, get, toggle, words): a pin button in place of the header's icon. Make the header with
-- `icon = Shy.Skin.GLYPH.unpinned` to reserve the space. get() returns whether it's pinned, toggle() runs on a click,
-- words is the tooltip while unpinned. Returns the button. Call b.Paint() when the state changes.
function UI.PinHead(head, get, toggle, words)
	local size = head.size
	if head.icon then head.icon:Hide() end
	local b = UI.GlyphButton(head, Shy.Skin.GLYPH.unpinned, size.control, toggle,
		{ glyph = size.icon + 2, fill = C.bg })
	b:SetFrameLevel(head:GetFrameLevel() + 8)
	if head.icon then b:SetPoint("CENTER", head.icon, "CENTER") else b:SetPoint("LEFT", head, "TOPLEFT", size.pad, -head.mid) end
	function b.Paint()
		local on = get() == true
		UI.Mipped(b.glyph, on and Shy.Skin.GLYPH.pinned or Shy.Skin.GLYPH.unpinned)
		b.glyph:SetAlpha(on and 1 or 0.55)
		UI.Help(b, on and "Pinned" or "Pin", on and "Stays up when you close what opened it. Click to unpin." or (words or "Keeps it up when you close what opened it."))
	end
	b.Paint()
	return b
end

-- UI.Maximize(box, on, follow): makes a window fill the screen, or puts it back. follow: put it back under the cursor,
-- for when it's dragged while maximized. The window's flow function gets the new size of its body. box.maxed is set while
-- it's maximized. Does nothing to a protected window in combat.
function UI.Maximize(box, on, follow)
	on = on and true or false
	if on == (box.maxed ~= nil) then return end
	if InCombatLockdown() and box:IsProtected() then return end
	if on and UI.IsFolded and UI.IsFolded(box) then UI.SetFolded(box, false) end
	if on then
		box.maxed = { box:GetWidth(), box:GetHeight(), box:GetFrameStrata() }
		box:ClearAllPoints()
		box:SetAllPoints(UIParent)
		box:SetFrameStrata("HIGH")
		box:Raise()
	else
		local size = box.maxed
		box.maxed = nil
		box:ClearAllPoints()
		box:SetSize(size[1], size[2])
		if follow then
			local s = box:GetEffectiveScale()
			local x, y = GetCursorPosition()
			x, y = x / s, y / s
			-- Keep the cursor at the same fraction of the title bar.
			local share = (x - (box:GetLeft() or x)) / math.max(1, UIParent:GetWidth())
			box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x - share * size[1], y + (box.head and box.head.mid or 0))
		else
			Shy.HUD.Apply(box)
		end
		box:SetFrameStrata(size[3])
	end
	if box.maxButton then
		UI.Mipped(box.maxButton.glyph, Shy.MEDIA .. (on and "GlyphRestore" or "GlyphMaximize"))
		box.maxButton.maxed = on and true or nil
		-- A look that uses the game's button art (shyKeyMake) also has to swap that.
		local wears = box.maxButton.shyKeyMake
		if wears and wears.again then wears.again(box.maxButton) end
	end
	if box.shyFlow then
		local l, t, r, b = UI.BodyIn(box)
		local w, h = box:GetWidth(), box:GetHeight()
		if on then w, h = UIParent:GetWidth(), UIParent:GetHeight() end
		box.shyFlow(box, w - l - r, h - t - b)
	end
	UI.FoldLookAgain(box)   -- a foldable window can open upward, but not while maximized
end
-- A look with a different border leaves the body more or less room.
Shy:On("SHY_BODY", function(box)
	if type(box) == "table" and box.maxed and box.shyFlow then box.shyFlow(box, UI.BodySize(box)) end
end)
Shy:On("SHY_HUD_MOVING", function(box)
	if type(box) == "table" and box.shyMaximize and box.maxed then UI.Maximize(box, false, true) end
end)

-- The background of a window's footer: a slightly darker strip with a dark line (the groove) and a light line (the lip)
-- along its top. A look can set other colors for it (`foot`), and then there's no light line.
--   UI.FootBand(frame)              turns a frame into one. Follows the theme. Returns the frame, with .floor, .groove
--                                   and .lip
--   UI.Groove(frame, side)          only the two lines, along the "TOP" (default) or "BOTTOM". Follows the theme. Returns
--                                   groove, lip
--   UI.PaintFoot(fill, rule, lip)   paints textures you made yourself. Any can be nil. Call it again on SHY_THEME
local FOOT_INKS = { dark = { 0, 0, 0 }, light = { 1, 1, 1 } }
function UI.PaintFoot(fill, rule, lip)
	local foot = UI.LookSays("foot")
	local G = UI.GROOVE
	if foot then
		if fill then UI.Paint(fill, foot.fill, foot.fillA) end
		if rule then UI.Paint(rule, foot.rule, foot.ruleA) end
	else
		if fill then UI.Paint(fill, FOOT_INKS.dark, G.floor) end
		if rule then UI.Paint(rule, FOOT_INKS.dark, G.groove) end
	end
	if lip then
		UI.Paint(lip, FOOT_INKS.light, G.lip)
		lip:SetShown(not foot)
	end
end

do
	local function Line(frame, side)
		local top = side ~= "BOTTOM"
		local groove = frame:CreateTexture(nil, "BORDER")
		groove:SetHeight(1)
		groove:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT")
		groove:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT")
		local lip = frame:CreateTexture(nil, "BORDER")
		lip:SetHeight(1)
		lip:SetPoint(top and "TOPLEFT" or "BOTTOMLEFT", 0, top and -1 or 1)
		lip:SetPoint(top and "TOPRIGHT" or "BOTTOMRIGHT", 0, top and -1 or 1)
		return groove, lip
	end
	local grooves = setmetatable({}, { __mode = "k" })   -- groove -> its lip
	local bands = setmetatable({}, { __mode = "k" })
	local function DyeGroove(groove) UI.PaintFoot(nil, groove, grooves[groove]) end
	local function DyeBand(frame) UI.PaintFoot(frame.floor, frame.groove, frame.lip) end
	Shy:On("SHY_THEME", function()
		Shy.EachSeen(grooves, DyeGroove)
		Shy.EachSeen(bands, DyeBand)
	end)
	function UI.Groove(frame, side)
		local groove, lip = Line(frame, side)
		grooves[groove] = lip
		DyeGroove(groove)
		return groove, lip
	end
	function UI.FootBand(frame)
		frame.floor = frame:CreateTexture(nil, "BACKGROUND")
		frame.floor:SetAllPoints()
		frame.groove, frame.lip = Line(frame, "TOP")
		bands[frame] = true
		DyeBand(frame)
		return frame
	end
end

-- Places a strip across a window, without covering a border that's drawn inside the window's edge. It's placed again when
-- the look changes. A protected strip waits until combat ends.
--   UI.PlaceFoot(foot, box, x, tall)   along the bottom of the body
--   UI.PlaceBand(band, box, y, x)      `y` below the top of the body
--   x      extra inset on both sides (0)
--   tall   how far the foot's top is above the body's bottom. It stays there whatever the border's size, so content can
--          end there
local feet = setmetatable({}, { __mode = "k" })   -- strip -> { box, x, y (nil for a foot), tall }
local stripsWaiting = setmetatable({}, { __mode = "k" })   -- to place after combat
local function FootAgain(strip, box, at)
	if InCombatLockdown() and strip:IsProtected() then
		stripsWaiting[strip] = true
		return
	end
	local body = box.shyBody or box
	local x, y, tall = at[2], at[3], at[4]
	local l, r, b = UI.BodyFlush(box)
	strip:ClearAllPoints()
	if y then
		strip:SetPoint("TOPLEFT", body, "TOPLEFT", l + x, -y)
		strip:SetPoint("TOPRIGHT", body, "TOPRIGHT", -(r + x), -y)
	else
		strip:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", l + x, b)
		strip:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -(r + x), b)
		if tall then strip:SetHeight(max(1, tall - b)) end
	end
end
function UI.PlaceFoot(foot, box, x, tall)
	feet[foot] = { box, x or 0, nil, tall }
	FootAgain(foot, box, feet[foot])
end
function UI.PlaceBand(band, box, y, x)
	feet[band] = { box, x or 0, y or 0 }
	FootAgain(band, box, feet[band])
end
do
	local function Refoot(strip)
		local at = feet[strip]
		if at then FootAgain(strip, at[1], at) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(feet, Refoot) end)
end
Shy:On("SHY_BODY", function(box)
	for strip, at in pairs(feet) do
		if at[1] == box then FootAgain(strip, box, at) end
	end
end)
do
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function()
		for strip in pairs(stripsWaiting) do
			stripsWaiting[strip] = nil
			local at = feet[strip]
			if at then FootAgain(strip, at[1], at) end
		end
	end)
end

-- The functions below are for looks that draw the title bar and portrait themselves. They call UI.OnWindowTitle, which
-- Native.lua sets, to redraw them.

-- Changes the window's title there. It doesn't change box.head.title.
function UI.WindowTitle(box, text)
	box.shyTitle = text
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- Redraws the portrait. who: the unit you're talking to. picture: an icon, like a profession's. For each, false means none
-- and nil keeps what was set.
function UI.WindowPortrait(box, who, picture)
	if who ~= nil then box.shyWho = who end
	if picture ~= nil then box.shyPicture = picture or nil end
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- Changes UI.Window's `is`, for a window with two uses, like a vendor's goods and buyback.
function UI.WindowIs(box, is)
	if box.shyIs == is then return end
	box.shyIs = is
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- Call with true while the header holds more than its title, like steps. The look then puts the title on the left and the
-- rest after it (UI.HeadBand's `after`).
function UI.HeadBusy(box, on)
	box.shyHeadBusy = on and true or nil
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- UI.EscClose(frame): Esc hides the frame while it's shown, topmost first.
-- We don't use UISpecialFrames, because it causes taint. CloseSpecialWindows reads our global frame names, and then the rest
-- of that Esc press (opening the game menu, for one) gets blocked. Instead, Esc is bound to a button of ours while one of
-- these frames is shown. Bindings can't change in combat, so the binding is cleared as combat starts: a window that closed
-- during combat would leave Esc bound to our button, where it does nothing. In combat Esc does what the game binds it to.
UI.EscFrames = {}   -- every frame given to UI.EscClose
local ESC = { open = {}, owner = CreateFrame("Frame") }
function ESC.Sync()
	if ESC.combat or InCombatLockdown() then return end
	local want = false
	for frame in pairs(ESC.open) do
		if frame:IsShown() then want = true break end
	end
	if want == ESC.bound then return end
	ESC.bound = want
	if want then
		SetOverrideBindingClick(ESC.owner, true, "ESCAPE", "ShyEscClose", "LeftButton")
	else
		ClearOverrideBindings(ESC.owner)
	end
end
ESC.owner:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lockdown, so the binding can still be cleared
ESC.owner:RegisterEvent("PLAYER_REGEN_ENABLED")
ESC.owner:SetScript("OnEvent", function(_, event)
	ESC.combat = event == "PLAYER_REGEN_DISABLED"
	if not ESC.combat then return ESC.Sync() end
	if ESC.bound then
		ESC.bound = false
		ClearOverrideBindings(ESC.owner)
	end
end)
local escButton = CreateFrame("Button", "ShyEscClose", UIParent)
escButton:RegisterForClicks("AnyUp", "AnyDown")
escButton:SetScript("OnClick", function(_, _, down)
	if down then return end
	local top, level
	for frame in pairs(ESC.open) do
		if frame:IsShown() then
			local at = frame:GetFrameLevel()
			if not top or at >= level then top, level = frame, at end
		end
	end
	if top then top:Hide() end
	ESC.Sync()
end)
function UI.EscClose(frame)
	if not frame or ESC.open[frame] ~= nil then return end
	ESC.open[frame] = true
	UI.EscFrames[#UI.EscFrames + 1] = frame
	frame:HookScript("OnShow", ESC.Sync)
	frame:HookScript("OnHide", ESC.Sync)
	ESC.Sync()
end

-- UI.Window(opts): a window with a panel and a header that drags it. Returns the box, with .head. It takes these options of
-- Shy.HUD.Create: id, title, width, height, point, shown, secure, inCombat, hang, free, dock and grip. Resizing scales the
-- window, unless grip.flow is set. width and height don't include the look's border. Also:
--   name       a global name, which also makes Esc close it
--   strata     the frame strata
--   onClose    called when the window is closed, but not when only its parent is hidden
--   close      what the × does (hides the window)
--   head       options for UI.Head. The size is "main" by default
--   maximize   true adds a maximize button
--   fold       true for windows that stay open while you play, like the map. Clicking the header folds it (UI.WindowFold)
-- For looks with a round portrait in the corner, like the native one:
--   portrait   false for none, or an icon to show in it
--   is         what kind of window it is ("vendor", "mail", "bags", ...), so the portrait matches the game's
--   corner     what's near the portrait: "beside" for something right next to it, "centred" for content in the middle, away
--              from it. Nil for content below it
function UI.Window(opts)
	local box
	box = Shy.HUD.Create({
		id = opts.id, title = opts.title, name = opts.name, width = opts.width, height = opts.height,
		point = opts.point, shown = opts.shown, secure = opts.secure, inCombat = opts.inCombat, hang = opts.hang, grip = opts.grip, window = true,
		dock = opts.dock,
		free = opts.free,
	})
	box:SetToplevel(true)
	box:EnableMouse(true)   -- so clicks don't fall through to the world
	if opts.strata then box:SetFrameStrata(opts.strata) end
	if opts.name then
		_G[opts.name] = box
		UI.EscClose(box)
	end
	if opts.onClose or opts.secure then
		box:HookScript("OnHide", function(self)
			if self:IsShown() then return end   -- only a parent was hidden
			-- In combat, a secure window is hidden by its state driver and comes back later.
			if opts.secure and InCombatLockdown() then return end
			if opts.onClose then opts.onClose(self) end
			-- Otherwise the state driver would show it again right away.
			if opts.secure then Shy.HUD.Update(self) end
		end)
	end
	local head = opts.head or {}
	head.size = head.size or "main"
	head.drag = box
	if head.close == nil then
		head.close = opts.close or function()
			UI.PadLetGo(box)
			box:Hide()
		end
	end
	-- grip.flow can also be true, for a window that resizes without a layout function.
	box.shyFlow = opts.grip and type(opts.grip.flow) == "function" and opts.grip.flow or nil
	if opts.maximize then
		head.buttons = head.buttons or {}
		table.insert(head.buttons, 1, { glyph = Shy.MEDIA .. "GlyphMaximize", maxi = true,
			click = function() UI.Maximize(box, not box.maxed) end })
	end
	-- The look reads these when UI.Head makes the panel.
	box.shyPortraitless = opts.portrait == false or nil
	if opts.portrait then box.shyPortraitIcon = opts.portrait end
	box.shyCorner = opts.corner
	box.shyIs = opts.is
	box.head = UI.Head(box, head)
	PAD.Window(box, head.close)
	box.shyIcon = head.icon   -- for the native look's portrait
	-- The native look gives the maximize button the game's size and place. It didn't know the button until now.
	if opts.maximize then
		box.shyMaximize = true
		box.maxButton = box.head.buttons[1]
		if box.shyLook then UI.LookFit(box.shyLook, true) end
	end
	if opts.fold then UI.WindowFold(box) end
	-- Add the look's border to the window's size. For a flowing window, its grip keeps doing that from here on.
	if opts.grip and opts.grip.flow then
		box.shyMade = { opts.width, opts.height }
		local l, t, r, b = UI.BodyIn(box)
		-- DockTall: a window docked beside another one can take its height.
		Shy.HUD.Resize(box, opts.width + l + r, Shy.HUD.DockTall(box) or opts.height + t + b)
	else
		UI.BodyFit(box, opts.width, opts.height)
	end
	return box
end

-- UI.Themed(fontString, write): sets the text to write(), again on every theme change. For text with color codes in it
-- (B.Name, UI.Hex), which would keep the old color.
--   UI.Themed(fontString, function() return B.Name("Tip") end)

local themed = setmetatable({}, { __mode = "k" })

function UI.Themed(fontString, write)
	themed[fontString] = write
	fontString:SetText(write())
end

do
	local function Rewrite(fontString)
		local write = themed[fontString]
		if write then fontString:SetText(write()) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(themed, Rewrite) end)
end

UI.Hex, UI.Wrap = Theme.Hex, Theme.Wrap

-- UI.Armed(frame, opts): draws attention to a frame, with brackets on its corners and a light that runs along its top
-- edge. Hidden until you call Arm.
--   opts.arm     length of the brackets' arms (9)
--   opts.thick   thickness in units (1.6, two pixels on most screens). Rounded to whole pixels
--   opts.out     distance outside the frame's edge (0). Negative is inside
--   opts.light   width of the light (40)
--   mark:Arm(color, cycle, crossing)   color: { r, g, b }. The light starts every `cycle` seconds (2.6) and takes
--                                      `crossing` seconds (1.4)
--   mark:Disarm()
do
	local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

	local function Lit(c, white)
		return c[1] + (1 - c[1]) * white, c[2] + (1 - c[2]) * white, c[3] + (1 - c[3]) * white
	end

	local function Run(self)
		local t = (GetTime() - self.since) % self.cycle
		local span = self.clip:GetWidth() + self.wide
		self.light:SetPoint("LEFT", self.clip, "LEFT", min(t / self.crossing, 1) * span - self.wide, 0)
	end

	local function Arm(self, color, cycle, crossing)
		local r, g, b = Lit(color, 0.3)
		for _, t in ipairs(self.brackets) do t:SetColorTexture(r, g, b) end
		r, g, b = Lit(color, 0.6)
		Shy.Gradient(self.rise, "HORIZONTAL", color[1], color[2], color[3], 0, r, g, b, 1)
		Shy.Gradient(self.fall, "HORIZONTAL", r, g, b, 1, color[1], color[2], color[3], 0)
		self.cycle, self.crossing = cycle or 2.6, crossing or 1.4
		-- Re-arming while shown doesn't restart the light.
		if not self:IsShown() then self.since = GetTime() end
		self:Show()
	end

	function UI.Armed(frame, opts)
		opts = opts or {}
		local arm, out, wide = opts.arm or 9, opts.out or 0, opts.light or 40
		local m = CreateFrame("Frame", nil, frame)
		m:SetPoint("TOPLEFT", frame, "TOPLEFT", -out, out)
		m:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out, -out)
		local thick = PixelUtil.GetNearestPixelSize(opts.thick or 1.6, frame:GetEffectiveScale(), 1)
		m.brackets = {}
		for _, corner in ipairs(CORNERS) do
			local across, down = m:CreateTexture(nil, "OVERLAY"), m:CreateTexture(nil, "OVERLAY")
			across:SetSize(arm, thick)
			down:SetSize(thick, arm)
			across:SetPoint(corner)
			down:SetPoint(corner)
			m.brackets[#m.brackets + 1] = across
			m.brackets[#m.brackets + 1] = down
		end
		-- Cuts the light off at the brackets.
		m.clip = CreateFrame("Frame", nil, m)
		m.clip:SetPoint("TOPLEFT", arm, 0)
		m.clip:SetPoint("TOPRIGHT", -arm, 0)
		m.clip:SetHeight(thick)
		m.clip:SetClipsChildren(true)
		m.light = CreateFrame("Frame", nil, m.clip)
		m.light:SetSize(wide, thick)
		m.light:SetPoint("LEFT", m.clip, "LEFT", -wide, 0)
		m.rise, m.fall = m.light:CreateTexture(nil, "OVERLAY"), m.light:CreateTexture(nil, "OVERLAY")
		m.rise:SetPoint("TOPLEFT")
		m.rise:SetPoint("BOTTOMRIGHT", m.light, "BOTTOM")
		m.fall:SetPoint("TOPLEFT", m.light, "TOP")
		m.fall:SetPoint("BOTTOMRIGHT")
		for _, t in ipairs({ m.rise, m.fall }) do
			t:SetColorTexture(1, 1, 1)
			t:SetBlendMode("ADD")
		end
		m.wide, m.cycle, m.crossing, m.since = wide, 2.6, 1.4, 0
		m.Arm, m.Disarm = Arm, m.Hide
		m:Hide()
		m:SetScript("OnUpdate", Run)
		return m
	end
end

-- UI.Stepper(parent, compact): the steps of a setup in a row, each a numbered dot with a name. Finished steps get a check.
--   st:Set(names, at, onClick)   at: the current step. onClick(i) runs on a click. No names hides the stepper
--   compact                      for many steps: only the current one shows its name, and another's slides out under the
--                                mouse. You can click every step then. Otherwise only the finished ones
--   st.items                     the steps' buttons
-- In UI.STEPPER, RULE is the length of the line between two steps and BETWEEN their distance (SHORT and CLOSE when compact).
-- EASE is how many seconds a name takes to slide out.
UI.STEPPER = { DOT = 18, GAP = 6, RULE = 18, BETWEEN = 30, SHORT = 8, CLOSE = 16, EASE = 0.14 }
function UI.Stepper(parent, compact)
	local K = UI.STEPPER
	local st = CreateFrame("Frame", nil, parent)
	st:SetSize(1, K.DOT)
	st.items = {}
	st.count = 0
	local between, rule = compact and K.CLOSE or K.BETWEEN, compact and K.SHORT or K.RULE

	-- How much of the step's name shows, from 0 to 1.
	local function Out(item)
		if not compact or item.up then return 1 end
		return item.open or 0
	end

	local function Lay()
		local x = 0
		for i = 1, st.count do
			local item = st.items[i]
			if i > 1 then x = x + between end
			item:ClearAllPoints()
			item:SetPoint("LEFT", st, "LEFT", x, 0)
			local out = Out(item)
			local wide = math.ceil(item.name:GetStringWidth())
			local shown = out > 0
			item.clip:SetShown(shown)
			item.clip:SetWidth(math.max(1, wide * out))
			item.name:SetAlpha(out)
			local w = K.DOT + (shown and (K.GAP + wide * out) or 0)
			item:SetWidth(w)
			x = x + w
		end
		st:SetWidth(math.max(x, 1))
	end

	-- Slides the names toward `want`. Stops when they're all there.
	local function Ease(_, elapsed)
		local moving = false
		for i = 1, st.count do
			local item = st.items[i]
			local want = item.want or 0
			local now = item.open or 0
			if now ~= want then
				local step = elapsed / K.EASE
				now = want > now and math.min(want, now + step) or math.max(want, now - step)
				item.open = now
				moving = moving or now ~= want
			end
		end
		Lay()
		if not moving then st:SetScript("OnUpdate", nil) end
	end
	local function Move()
		st:SetScript("OnUpdate", Ease)
	end

	local function Paint(item)
		local over = item.over and item.go
		UI.Tint(item.dot, item.done and C.good or item.up and C.hot or over and C.text or C.border)
		UI.Ink(item.name, item.up and C.head or (item.done or over) and C.text or C.dim)
		UI.Ink(item.num, item.up and C.bg or over and C.bg or C.dim)
	end

	function st:Set(names, at, onClick)
		names = names or {}
		for i, name in ipairs(names) do
			local item = self.items[i]
			if not item then
				item = CreateFrame("Button", nil, self)
				item:SetHeight(K.DOT)
				item.dot = item:CreateTexture(nil, "ARTWORK")
				UI.Mipped(item.dot, Shy.Skin.GLYPH.dot)
				item.dot:SetSize(K.DOT, K.DOT)
				item.dot:SetPoint("LEFT")
				item.ring = item:CreateTexture(nil, "ARTWORK", nil, 1)
				UI.Mipped(item.ring, Shy.Skin.GLYPH.dot)
				item.ring:SetSize(K.DOT - 3, K.DOT - 3)
				item.ring:SetPoint("CENTER", item.dot)
				item.num = UI.Text(item, "", UI.TYPE.small, true, C.bg)
				Theme.Centre(item.num, item.dot)
				item.check = item:CreateTexture(nil, "OVERLAY")
				UI.Mipped(item.check, Shy.MEDIA .. "GlyphCheck")
				item.check:SetSize(10, 10)
				item.check:SetPoint("CENTER", item.dot)
				-- Cuts off the name while it slides out.
				item.clip = CreateFrame("Frame", nil, item)
				item.clip:SetPoint("LEFT", item.dot, "RIGHT", K.GAP, 0)
				item.clip:SetHeight(K.DOT)
				item.clip:SetClipsChildren(true)
				item.name = UI.Text(item.clip, "", UI.TYPE.body, false, C.text)
				item.name:SetPoint("LEFT")
				item.name:SetWordWrap(false)
				item.rule = item:CreateTexture(nil, "ARTWORK")
				item.rule:SetSize(rule, 1)
				item.rule:SetPoint("RIGHT", item, "LEFT", -(compact and (between - rule) / 2 or K.GAP), 0)
				UI.Paint(item.rule, C.border, 1)
				item:SetScript("OnClick", function(b)
					if b.go and b.onClick then
						PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
						b.onClick(b.index)
					end
				end)
				item:SetScript("OnEnter", function(b)
					b.over = true
					Paint(b)
					if compact and not b.up then
						b.want = 1
						Move()
					end
				end)
				item:SetScript("OnLeave", function(b)
					b.over = nil
					Paint(b)
					if compact then
						b.want = 0
						Move()
					end
				end)
				self.items[i] = item
			end
			local done, up = i < at, i == at
			local go = onClick ~= nil and not up and (compact or done)
			item.index, item.onClick, item.go, item.done, item.up = i, onClick, go, done, up
			item.name:SetText(name)
			item.num:SetText(i)
			item.num:SetShown(not done)
			item.ring:SetShown(done)
			UI.Tint(item.ring, C.bg)
			item.check:SetShown(done)
			UI.Tint(item.check, C.good)
			item.rule:SetShown(i > 1)
			if up then item.open, item.want = 1, 1 elseif not item.over then item.want = 0 end
			Paint(item)
			item:Show()
		end
		for i = #names + 1, #self.items do self.items[i]:Hide() end
		self.count = #names
		Lay()
		self:SetShown(#names > 0)
		Move()
	end
	return st
end
