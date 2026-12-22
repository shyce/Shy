-- Shy.UI's windows: the page header, glyph and close buttons, the header (UI.Head), maximizing, the
-- foot, UI.Window itself, themed words, UI.Armed and UI.Stepper.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, max, min = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.max, math.min
local PAD, Sound = P.PAD, P.Sound

-- Page header: emblem, title, accent line and tagline. Returns the emblem.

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

-- UI.GlyphButton: a button holding a glyph rather than words, in the family's make (UI.KeyPress): the glyph
-- dim at rest, in the head's ink lit (under the mouse, or on), in the fill's on the primary.
--   UI.GlyphButton(parent, glyph, size, onClick, opts)   -- size: its height, and width unless opts.width
--       opts.glyph   the glyph's size (size - 8)          opts.fill   C.bgHot; C.fill for the primary
--       opts.tip     { title, text }: its hover
-- .glyph is the glyph's texture; b:SetOn, b:SetPrimary as UI.KeyPress's.
function UI.GlyphButton(parent, glyph, size, onClick, opts)
	opts = opts or {}
	-- (secure: a secure button, named `name`; its click is its attributes', set by the caller out of a fight.)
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
	-- (A window's ×, known as one before its first paint: a look may dress it as the game's own close button.)
	if opts.cross then b.cross = b.glyph end
	if opts.maxi then b.maxi = true end   -- (a window's maximize: likewise, the game's own expand button)
	if opts.mini then b.mini = true end   -- (a window's minimize: the game's own hide button)
	return UI.KeyPress(b, { fill = opts.fill, glyphs = { b.glyph }, sink = { b.glyph }, plain = not opts.secure })
end

-- The × that closes a window or card: a square glyph button of `size`, the cross drawn `glyph` across.
UI.CLOSE_GLYPH = Shy.MEDIA .. "GlyphClose"

-- A secure one (`secure` = its name) presses the button its attributes name, in a fight too: the caller sets them.
function UI.Close(parent, size, glyph, onClick, secure)
	return UI.GlyphButton(parent, UI.CLOSE_GLYPH, size, onClick, { glyph = glyph, fill = C.bg, cross = true,
		secure = secure ~= nil, name = secure })
end

-- Custom headers stand their × once; a look option (Heritage Frame) moves the inner edge, so they
-- are stood again on SHY_THEME. Native windows go through kit:HeadRail on the same event.
local heads = setmetatable({}, { __mode = "k" })

local PlaceTabs
local function PlaceHead(head)
	local f, opts, size = head._house, head._opts, head.size
	local house = f and f.shyLook
	if house then house.owner = f end
	local mid = house and UI.HeadStripMid(house, size) or -head.mid
	head.mid = -mid
	-- (On a look's own title bar the head is the bar: as tall as it, its buttons as tall as it holds.)
	local band = house and UI.HeadBand(house)
	head:SetHeight(band and band.height or ((head.shyDesignH or (size.line + UI.LINE)) + (house and house.headGrow or 0)))
	-- From the left: the icon, then the words, nested inside the look's border (UI.HeadLeft).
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
	-- The controls, one tight cluster from the right: the ×, then each shown button `apart` from the one before.
	local apart, right = size.apart or 2, UI.HeadCloseRight(house, size)
	local any = false
	if head.close then
		-- (A secure × stays where it stood through a fight.)
		if not (head.close:IsProtected() and InCombatLockdown()) then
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
		-- (The maximize and minimize on a look's bar stand beside the ×, where the bar's right already counts them.)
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
	-- Past the cluster the title's gap; with no controls, the strip's pad.
	right = any and right - apart + (size.gap or 8) or right + size.pad
	head.right = right
	if head.title then
		head.title:SetPoint("RIGHT", head, "TOPRIGHT", -right, mid + lift)
	end
	-- (A look that seats the × its own way seats it again: one the window was given after it was dressed too.)
	if house and UI.OnHeadPlaced then UI.OnHeadPlaced(house) end
end

-- A header's tabs: after the title's words (a title stands to the controls, so its own width is the strip's), as far as
-- the controls, scrolling past that.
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
	-- (On a look's own title bar: after its words, as tall as the bar.)
	local band = UI.HeadBand(head._house)
	local tall = band and band.height or tabs.shyTall
	tabs:SetTextSize(band and band.text or nil)
	if tabs:GetHeight() ~= tall then
		tabs:SetHeight(tall)
		for _, t in ipairs(tabs.tabs) do t:SetHeight(tall) end
	end
	if band then
		left = band.after
		tabs:SetPoint("LEFT", head, "TOPLEFT", left, -band.mid)
	else
		tabs:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", left, 0)
	end
	local wide = head:GetWidth()
	if not issecretvalue(wide) and wide and wide > 0 and head.right then tabs:SetRoom(math.max(60, wide - left - head.right)) end
end

-- (A head out of sight is laid as it comes into sight.)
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
	local rank = turns and turns.RANK.piece
	for head in pairs(heads) do
		if turns then
			turns.Seen(head, Replace, head, rank)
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

-- A header: the title strip, the accent line and what stands in the strip, in one of the three
-- sizes of UI.HEAD. Draws the panel too, unless opts.panel is false.
--   local head = UI.Head(frame, {
--       size = "piece" | "window" | "main",   -- "piece" unless told
--       title = "Find",                       -- words in the display font, or
--       brand = "Quest",                      -- an addon's own name (ShyQuest), as words like any title
--       height = 34,                         -- the strip's height (UI.HeadSize): taller than its size's own, for a header that
--                                            -- holds more (a search box, tabs); never under what its controls need
--       lift = 7,                             -- the title stands this far above the middle (a line under it)
--       icon = path,                         -- before the title: a small icon (window) or the glowing emblem (main)
--       close = function() end,               -- the × at the right; or { press = button (or a function -> one),
--                                            -- name = "Name" }: a secure × pressing a game window's own close (the
--                                            -- one ours stands in), the window's CloseButton too (the gamepad's B)
--       buttons = { { "Options", 76, fn }, { "Who", 54, fn } },   -- right to left, after the ×; a glyph control is
--                                            -- { glyph = path, tip = { title, words }, click = fn, hidden = true|nil };
--                                            -- a search box { search = { placeholder, onChange }, width = 160 } (UI.SearchBox).
--                                            -- One made `hidden` comes and goes, keeping no room while away:
--                                            -- show or hide it, then head:Place()
--       tabs = { labels, onSelect },          -- standing on the accent line, after the title, in the same row
--       drag = box,                           -- a Shy.HUD box the header drags
--       bare = true,                          -- a splash's: no strip and no title, only its controls at the top right
--                                            -- over the content, which starts at the top (the header still drags it)
--       panel = { hud, brackets, fill, cap, facets, line } or false,
--       body = true,                          -- a piece on screen (panel.hud) whose content can step in by the
--                                            -- look's clearance inside the size its plan gives it: it gets a body
--                                            -- (UI.Body) too. A window always has one; false: none
--   })
-- Returns the header frame, the panel's width and as tall as the header down to the line's foot:
-- .title, .icon, .close, .buttons, .tabs, .size (its UI.HEAD entry), .x (where the title starts),
-- .mid (the strip's middle, down from the top) and .right (how far in from the right edge the
-- controls end).
function UI.Head(f, opts)
	opts = opts or {}
	local size = UI.HeadSize(opts.size, opts.height)
	if opts.panel ~= false then
		local panel = opts.panel or {}
		-- A console piece's `title` is the whole header; a window's is the strip inside the edge. A bare one has none:
		-- its accent line runs just inside the top edge and its content starts under it.
		if not opts.bare then panel.title = panel.cap and size.line or size.line - 2 end
		panel.lip = size.lip
		-- A window wears the theme's look as the pieces on screen do.
		if panel.window == nil and panel.looks == nil then panel.window = true end
		UI.Panel(f, panel)
		-- Where its content stands, clear of the look's work (UI.Body): every window's; a piece on screen's only where
		-- it says so (opts.body), since a piece keeps the size the screen's plan gives it and its content must have
		-- room to step in. (A piece without one wears no work inside its edge: g.cleared.)
		if opts.body or (opts.body == nil and not panel.hud) then UI.Body(f) end
	end
	-- (A window's header grows in a look with a thick frame: UI.HeadGrow. A piece's words drop instead: UI.HeadDrop.)
	if f.shyLook and (opts.size == "window" or opts.size == "main") then f.shyLook.headGrows, f.shyLook.headSize = true, size end
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT")
	head:SetPoint("TOPRIGHT")
	head:SetHeight(size.line + UI.LINE)
	head.shyDesignH = size.line + UI.LINE   -- (the height it is made for: a look's title bar may hold it shorter)
	-- (Where its window's content starts under it: a bare one's starts at the top, its controls over it.)
	head.shyUnder = opts.bare and 0 or head.shyDesignH
	head.size, head.mid = size, UI.HeadMiddle(2, size.line - 2, size.lip)   -- the middle every header's words stand on
	if opts.brand then head.brandWords = B.Plain(opts.brand) end   -- (its name, for a look that titles it)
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
	-- Its words are the head's title (a look may set them off: UI.LookTitle).
	if head.title and f.shyLook then UI.LookTitle(f.shyLook, head.title, true) end

	head._house, head._opts = f, opts
	if not f.head then f.head = head end
	if type(opts.close) == "table" then
		-- A secure × (close = { press = button, name = "Name" }): a press of the game's own close of the window ours
		-- stands in, so the game closes its window its own way, at a click or the gamepad's B alike (f.CloseButton).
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
		-- (In the header's own row: in its title's type and as tall as its strip.)
		head.tabs = UI.Tabs(head, opts.tabs[1], opts.tabs[2], nil, size.text, f, { tall = size.line - size.lip })
		PlaceTabs(head)
	end
	-- Its window's look fitted again now its head is here (a look may title it, or lay the head on a bar of its own),
	-- the body placed for the head's height, and the head laid on what the look made of it.
	if f.shyLook then UI.LookFit(f.shyLook, true) end
	if f.shyLook then UI.HeadFit(f.shyLook) end
	if f.shyBody then UI.PlaceBody(f) end
	head:Place()
	-- A window's head with a × of ours: the window is the game's gamepad navigation's as it opens, its × being B
	-- (PAD.Window), however the window was made (a HUD box with a head of its own: the bags). A piece on the screen
	-- (panel.hud: the farm card) comes up by itself, so it waits to be reached instead.
	if (opts.size == "window" or opts.size == "main") and (type(opts.close) == "function" or type(opts.close) == "table") then
		local hud = type(opts.panel) == "table" and opts.panel.hud and true or nil
		PAD.Window(f, type(opts.close) == "function" and opts.close or nil, hud)
	end
	return head
end

-- A pin in a header's top left corner, where an icon stands: make the head with `icon = Shy.Skin.GLYPH.unpinned` (that
-- keeps the room), then UI.PinHead(head, get, toggle). The tack is a button of its own over it, drawn above the
-- header's art; bright while pinned (get() true), dim while not. Returns the button; b.Paint() draws the state.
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

-- A window: a Shy.HUD box (window = true) on a panel with a header, over what is under it,
-- closed by Esc. opts are Shy.HUD.Create's (id, title, width, height, point, shown, secure, inCombat, hang, free, grip:
-- every corner and side scales a window unless `grip` says it flows) and:
--   name      a global name for the box, so Esc closes it (UI.EscClose)
--   strata    frame strata
--   onClose   called when the window is hidden by Esc, its × or its own Hide, never by a parent's
--   close     what the × does (hides the window, unless told; a hide runs onClose)
--   head      UI.Head's opts; "main" unless told. The header drags the window.
--   maximize  true: a glyph in the header fills the screen with the window and puts it back (UI.Maximize)
--   portrait  false: no round portrait in a look that shows one (the native look); its content starts under the bar.
--             A picture (a game icon's path or file): what that portrait shows.
--   is        what the window is, in a word ("vendor", "mail", "bags"...): a look that fills portraits by that shows
--             what the game shows there (who you deal with, the game's own picture). UI.WindowPortrait reads it again.
--   corner    what stands at its top left, for a look with two sizes of portrait: "beside", something of its own
--             beside the portrait; "centred", its content in the middle, clear of it. Unsaid: content under it.
--   fold     true: a window that stays up while you play (the map, its quests). A click on its header folds it to the
--             header and opens it again, and it turns over its header where there's no room under it (UI.WindowFold)
-- Returns the box, with .head.

-- UI.Maximize(box, on, follow): a window fills the screen, over what is under it, or goes back to its own size and
-- place (follow: under the cursor, held at the same share of its width, as a maximized window dragged comes away).
-- A window flows, never scales: its grip's flow is told the new width and height each time, and it lays itself out
-- for them. box.maxed while it fills the screen; box.maxButton, if it has one, wears Maximize or Restore. A window
-- made with `maximize` that is dragged or sized while maximized is put back first.
function UI.Maximize(box, on, follow)
	on = on and true or false
	if on == (box.maxed ~= nil) then return end
	if InCombatLockdown() and box:IsProtected() then return end   -- (a protected window stays as it is in a fight)
	if on and UI.IsFolded and UI.IsFolded(box) then UI.SetFolded(box, false) end   -- (folded, it opens first)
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
		-- (Only while it wears the game's button: its red art stays built after another look is worn.)
		local wears = box.maxButton.shyKeyMake
		if wears and wears.again then wears.again(box.maxButton) end
	end
	if box.shyFlow then
		-- (told its body's size, as the grip tells it: UI.Body)
		local l, t, r, b = UI.BodyIn(box)
		local w, h = box:GetWidth(), box:GetHeight()
		if on then w, h = UIParent:GetWidth(), UIParent:GetHeight() end
		box.shyFlow(box, w - l - r, h - t - b)
	end
	UI.FoldLookAgain(box)   -- (filling the screen it hangs under its header; given back, it may turn again)
end
-- A maximized window whose look's clearance changes is laid out again for the room its body has now.
Shy:On("SHY_BODY", function(box)
	if type(box) == "table" and box.maxed and box.shyFlow then box.shyFlow(box, UI.BodySize(box)) end
end)
Shy:On("SHY_HUD_MOVING", function(box)
	if type(box) == "table" and box.shyMaximize and box.maxed then UI.Maximize(box, false, true) end
end)

-- A window's foot band (a strip holding its buttons): a look's own `foot` where it gives one (the game's own look: its
-- frame's title band under a line of its bronze), so the foot reads as part of the frame; else the family's make
-- (UI.GROOVE): a floor a little darker than the window, a groove along its top and a lip of light under the groove.
-- Every foot of ours is one of these, painted here, so a look's foot reaches them all.
--   UI.FootBand(frame)          the band on a frame: frame.floor, frame.groove, frame.lip, painted now and on every
--                               change of theme. Returns the frame
--   UI.Groove(frame, side)      the groove alone along a frame's "TOP" (the default) or "BOTTOM" edge, the lip inside
--                               it: a seam between two parts. Returns groove, lip
--   UI.PaintFoot(fill, rule, lip)   textures of your own painted for the look worn now (any may be nil; a look's own
--                               foot puts the lip away); call again on SHY_THEME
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
	-- (Every groove and band dyed again by one listener, as each comes into sight.)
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

-- A strip across a window, inside its look's frame and its work (UI.BodyFlush): a foot on its body's bottom, or a
-- band `y` under its body's top. A look whose frame lies inside the window's edge (the terminal look's line, the
-- native frame, the tooled leather's carving) keeps it in sight beside the strip. `x` more in from each side, the
-- strip's own. `tall`: a foot's top stays that far over the body's bottom, whatever the frame takes under it (what
-- stands over the foot ends there). Placed again as the look or the body's clearance changes.
--   UI.PlaceFoot(foot, box [, x [, tall]])
--   UI.PlaceBand(band, box, y [, x])
local feet = setmetatable({}, { __mode = "k" })
local stripsWaiting = setmetatable({}, { __mode = "k" })   -- protected strips to place once a fight is over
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

-- A window's name said anew (its words change: a greeting by name), for a look that titles windows its own way (the
-- native look's title bar: UI.OnWindowTitle, which it sets).
function UI.WindowTitle(box, text)
	box.shyTitle = text
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- A window's portrait read again, for a look that fills it by what the window is (its `is`): someone new stands
-- before it (who: their unit, false for no one), or it shows another picture of its own (picture: a profession's as
-- it opens, false for none).
function UI.WindowPortrait(box, who, picture)
	if who ~= nil then box.shyWho = who end
	if picture ~= nil then box.shyPicture = picture or nil end
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- What a window is now (UI.Window's `is`), where one window is two things by turns: a vendor's goods, then what you
-- can buy back.
function UI.WindowIs(box, is)
	if box.shyIs == is then return end
	box.shyIs = is
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- A window's head holding more than its words now (what it is doing, its steps), or not: a look's title bar stands
-- its words at its left then, and the rest after them (UI.HeadBand's `after`).
function UI.HeadBusy(box, on)
	box.shyHeadBusy = on and true or nil
	if UI.OnWindowTitle then UI.OnWindowTitle(box) end
end

-- Esc closes a window of ours: the newest one up. Not by UISpecialFrames: the game's CloseSpecialWindows reads
-- each name and its global, so the read ran as ours, and everything after it in that Esc (the game menu opening, the
-- gamepad bars' interact target) was refused as tainted (taint.log: reading global ShyMapsWindow). So Esc is bound to a
-- plain button of ours while one is up, and given back as the last goes. (A fight keeps the bindings as they were.)
--   UI.EscClose(frame)             frame closes on Esc (Hide), once it is up
UI.EscFrames = {}
local ESC = { open = {}, owner = CreateFrame("Frame") }
function ESC.Sync()
	if InCombatLockdown() then ESC.owner:RegisterEvent("PLAYER_REGEN_ENABLED") return end
	ESC.owner:UnregisterEvent("PLAYER_REGEN_ENABLED")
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
ESC.owner:SetScript("OnEvent", ESC.Sync)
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

function UI.Window(opts)
	local box
	box = Shy.HUD.Create({
		id = opts.id, title = opts.title, name = opts.name, width = opts.width, height = opts.height,
		point = opts.point, shown = opts.shown, secure = opts.secure, inCombat = opts.inCombat, hang = opts.hang, grip = opts.grip, window = true,
		dock = opts.dock,   -- (beside another window: Shy.HUD's `dock`)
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
		-- OnHide also fires when a parent hides; only the window's own hide counts as closing.
		box:HookScript("OnHide", function(self)
			if self:IsShown() then return end
			-- A secure window hidden in a fight (its state driver) is only away: it comes back after.
			if opts.secure and InCombatLockdown() then return end
			if opts.onClose then opts.onClose(self) end
			-- Closed (Esc, its ×): its state driver is told, or it shows the window again within a moment.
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
	-- (a flow of its own lays the window out for a size; `true` is the HUD's own: it is only resized)
	box.shyFlow = opts.grip and type(opts.grip.flow) == "function" and opts.grip.flow or nil
	if opts.maximize then
		-- (the first of the header's controls after the ×)
		head.buttons = head.buttons or {}
		table.insert(head.buttons, 1, { glyph = Shy.MEDIA .. "GlyphMaximize", maxi = true,
			click = function() UI.Maximize(box, not box.maxed) end })
	end
	-- (`portrait = false`: no round portrait where a look would show one, the native look's. Before it is dressed.)
	box.shyPortraitless = opts.portrait == false or nil
	if opts.portrait then box.shyPortraitIcon = opts.portrait end
	box.shyCorner = opts.corner
	-- (`is`: what the window is, in a word: a look that fills portraits by that shows what the game does there.)
	box.shyIs = opts.is
	box.head = UI.Head(box, head)
	PAD.Window(box, head.close)
	box.shyIcon = head.icon   -- (its mark, for a look that shows it large: the native look's portrait)
	-- (A look seats the maximize as it fits the window, the native one beside its × at the game's size: fitted again now
	-- it is known, or it stood at its own size until something laid the window out again.)
	if opts.maximize then
		box.shyMaximize = true
		box.maxButton = box.head.buttons[1]
		if box.shyLook then UI.LookFit(box.shyLook, true) end
	end
	-- One that stays up while you play folds to its header, and turns over it where there's no room under it.
	if opts.fold then UI.WindowFold(box) end
	-- Its content laid on its body (UI.Body), and the window as big as it was made with its look's clearance besides:
	-- one that flows through its grip, which counts it from here on (its made size is its body's: box.shyMade).
	if opts.grip and opts.grip.flow then
		box.shyMade = { opts.width, opts.height }
		local l, t, r, b = UI.BodyIn(box)
		-- (Docked `tall` beside a window that is there already: as tall as it from the first frame, before its grip
		-- has hold of it.)
		Shy.HUD.Resize(box, opts.width + l + r, Shy.HUD.DockTall(box) or opts.height + t + b)
	else
		UI.BodyFit(box, opts.width, opts.height)
	end
	return box
end

-- Text with the accent in escape codes (B.Name, UI.Hex) keeps the color it was written in.
-- UI.Themed writes it now and again on every theme change.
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

-- UI.Armed: an attention mark on a frame. Colored brackets on its corners and a light that crosses its
-- top edge, pauses, and repeats. Flat color bars a whole number of screen pixels thick; no art files.
--
--   local mark = UI.Armed(frame, opts)   -- a child frame over `frame`, hidden until armed
--       opts.arm     bracket arm length (9)
--       opts.thick   thickness in units (1.6: two pixels on most screens)
--       opts.out     distance outside the frame's edge (0; negative: inside)
--       opts.light   width of the light (40)
--   mark:Arm(color, cycle, crossing)     -- { r, g, b }; the light starts every `cycle` seconds (2.6)
--                                        -- and takes `crossing` seconds to cross (1.4)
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
		local thick = PixelUtil.GetNearestPixelSize(opts.thick or 1.6, frame:GetEffectiveScale(), 1)   -- whole screen pixels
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
		-- A clipping strip between the top two brackets holds the light.
		m.clip = CreateFrame("Frame", nil, m)
		m.clip:SetPoint("TOPLEFT", arm, 0)
		m.clip:SetPoint("TOPRIGHT", -arm, 0)
		m.clip:SetHeight(thick)
		m.clip:SetClipsChildren(true)
		m.light = CreateFrame("Frame", nil, m.clip)
		m.light:SetSize(wide, thick)
		m.light:SetPoint("LEFT", m.clip, "LEFT", -wide, 0)   -- off-strip; Run moves it
		-- Two gradients: up to the bright middle, and down again.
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

-- Steps in a header: a numbered dot and a name each, a rule between. Those done are checked in a ring (and, with
-- onClick, a way back to them), the one up is lit, those to come dim. The welcome's and the guided walk's.
--   UI.Stepper(parent, compact)   st:Set(names, at, onClick)  names: { "Play as", ... }; none hides it. st.items: one
--                                 a step. compact: only the one up is named, the others dots a short rule apart (a long
--                                 walk: setup's). Under the mouse a dot lights and its name eases out beside it, the
--                                 steps after it making room; a click on any but the one up goes there (onClick(i))
-- EASE: seconds a name takes to come out or go back in.
UI.STEPPER = { DOT = 18, GAP = 6, RULE = 18, BETWEEN = 30, SHORT = 8, CLOSE = 16, EASE = 0.14 }
function UI.Stepper(parent, compact)
	local K = UI.STEPPER
	local st = CreateFrame("Frame", nil, parent)
	st:SetSize(1, K.DOT)
	st.items = {}
	st.count = 0
	local between, rule = compact and K.CLOSE or K.BETWEEN, compact and K.SHORT or K.RULE

	-- How far out each name stands (0 in, 1 out): the one up always out; with compact, one under the mouse eases out.
	local function Out(item)
		if not compact or item.up then return 1 end
		return item.open or 0
	end

	-- Every step where it stands now: a name out as far as it is, the steps after it that much further on.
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

	-- (Eased toward where each wants to be, a frame at a time, and still once all are there.)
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

	-- A dot's colors: done a mint ring round the check, the one up lit, those to come dim; under the mouse a step that
	-- can be gone to lights a little more.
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
				-- (The name in a frame that shows only as much of it as is out: it comes out from the dot.)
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
			-- (Compact: any step but the one up can be gone to. Else only back, to one done.)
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
