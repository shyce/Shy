-- Draws the info bars, and handles their menus and dragging.
--
--   piece, box   a bar's HUD piece, the thing you move and dock
--   line         the frame that draws a bar's plugins, in the piece or in ShyXP's row under the action bars.
--                line.half says which bar: "right" (the first), "left" (the second), "bar1" to "bar6" (extra bars),
--                or nil for ShyXP's row
--   item         one plugin's button on a line
--
-- A main bar picks its plugins: the ones that fit, highest priority first (Fit). When you change something on it, it
-- keeps what it shows and stops picking (Claim). From then on, plugins without room go behind a "+N" button.
--
-- An extra bar exists while it has at least one enabled plugin. When the last one leaves, everything saved for that
-- bar is cleared (Census). It's as wide as its plugins until you resize or dock it.
--
-- Never parent or anchor a protected frame to a bar. Bars have to move, resize and hide in combat. Clicks that open
-- a game window go through Shy.GameClick, which puts a secure button over the item.

local ADDON, ns = ...
local T = ns.T
local UI, Hover, Panel = Shy.UI, Shy.Hover, Shy.Panel
local C = UI.colors
local Facts = Shy.Facts

local B = {}
ns.Bars = B

local K = {
	text = 9, glyph = 10,
	lead = 3,                -- gap between an icon and its text
	gap = 14,                -- gap between plugins
	inset = 8,               -- padding at each end of a bar
	tall = 18,
	rule = 14,               -- least height a divider is sized for. Only its middle is solid: a dot in the row under XP
	half = 300,             -- width of an undocked main bar
	fewest = 120,            -- narrowest a main bar can be
	most = 1400,             -- widest any bar can be
	seam = 4,                -- gap between a bar and what it's docked to
	rows = 14,               -- rows in a plugin's list before it scrolls
	lifted = 4,              -- frame levels a dragged plugin is raised
	ends = 0.3,              -- how much of each end of a bar, as a share of its width, drops into that end's group
	off = 30,                -- how far you drag a plugin past its bar before it comes off
	back = 12,               -- how close it has to be to go back on, or to go onto another bar
	rest = UI.MOTION.slow,   -- seconds you hold a dragged bar over another before they'd merge
	gone = 0.4,              -- alpha of a dragged plugin that can't be dropped there
	mark = 2,                -- height of the drop marker, in pixels
	shown = 4,               -- seconds a plugin with nothing to show shows its name after you turn it on
	flash = 1.2,             -- fade time of the highlight on a plugin you just placed
	lit = 0.3,               -- its starting alpha
	extras = 6,              -- how many extra bars you can have
	small = 24,              -- narrowest an extra bar can be
	quiet = 80,              -- width of an extra bar with nothing to show, for its outline in Edit Mode
	rise = 24,               -- vertical distance between the extra bars' default positions
	last = 99,               -- past the end of any group
	priority = 50,           -- for a plugin that doesn't set one
	kept = 1000,             -- added to the priority of a plugin you placed yourself, so it's hidden last
	trayPad = 4,
	trayFoot = 16,           -- height of the rows at the bottom of the tray
	breath = 0.12,           -- share of its width a bar leaves empty when it picks its plugins
	unordered = 1000,        -- position of a plugin the layout's set doesn't list
}
B.K = K

-- EXTRA["bar1"] = 1, KEYS[1] = "bar1"
local EXTRA, KEYS = {}, {}
for n = 1, K.extras do
	KEYS[n] = "bar" .. n
	EXTRA[KEYS[n]] = n
end
B.KEYS = KEYS

local lines = setmetatable({}, { __mode = "k" })
local boxes = {}   -- HUD pieces by line.half
local live = {}    -- extra bar key -> how many enabled plugins it has
local held = {}    -- extra bar key -> true if it isn't free even though nothing on it shows here (Census)
-- An extra bar being dragged.
--   box, wide     its piece, and the width of its plugins
--   over, since   the line under the cursor, and when it got there
--   target        the line it would merge into
--   item          its only plugin, if you grabbed it by that
local hand = {}
B.hand = hand

-- Sets.lua. Db() is read only. To change something, write to Mine().
local Db, Mine = ns.Sets.Db, ns.Sets.Mine
B.Data, B.Mine = Db, Mine

---------------------------------------------------------------------------
-- Where the bars go, and which plugins are on them
---------------------------------------------------------------------------

-- The place you picked, with "auto" resolved. It isn't always possible: B.Place returns the one in use.
function B.Wanted()
	local place = T.db.place
	if place ~= "auto" then return place end
	return Shy.Console.PanelPlace() or "own"
end

-- True if the bar should go under the action bars, and ShyXP has room for it there.
-- want: what B.Wanted returned, if you just asked it.
function B.RowFree(want)
	if T.asleep or (want or B.Wanted()) ~= "under" then return false end
	local xp = Shy.addons.XP
	return xp ~= nil and xp.UnderFree ~= nil and xp:UnderFree() == true
end

-- True if you dragged the bar off that row (Row.lua). A reset clears its saved position, which puts it back.
local FIRST = { id = "shypanel.right" }
function B.Loose()
	if Db().loose ~= true then return false end
	local saved = Shy.HUD.Entry(FIRST)
	return saved ~= nil and (saved.x ~= nil or saved.dockTo ~= nil)
end

function B.Under()
	return B.RowFree() and not B.Loose()
end

-- Returns the place in use: nil while the addon or the main bars are off (place "off"), "loose" for a bar dragged off
-- the row under the action bars. PIECES: places where the main bars are pieces. PAIR: places with room for two.
local PIECES, PAIR = { own = true, split = true, top = true, foot = true, loose = true }, { own = true, split = true }
function B.Place()
	if T.asleep then return nil end
	-- The HUD asks this thousands of times while a layout changes, so work it out once.
	local want = B.Wanted()
	if want == "off" then return nil end
	if B.RowFree(want) then return B.Loose() and "loose" or "under" end
	if not PIECES[want] then want = "own" end
	-- With the minimap between the action bars, the experience bar is right under it.
	if want == "own" and Shy.Console.MapMiddle() then return "split" end
	return want
end
-- B.Place, ignoring that you dragged the bar off its row.
local function Given()
	local place = B.Place() or "own"
	return place == "loose" and "under" or place
end

local function Main() return PIECES[B.Place()] == true end
local function Second() return Db().second ~= false end
-- Whether there can be a second bar. Not where ShyDock says there's only room for one.
local function Pairs()
	if PAIR[B.Place()] ~= true then return false end
	if T.db.place ~= "auto" then return true end
	local _, alone = Shy.Console.PanelPlace()
	return not alone
end
B.Pairs = Pairs
local function Left() return Pairs() and Second() end

-- How much room ShyDock should leave under chat, the second chat and the damage meter. Returns the tallest stack of
-- bars, then the meter's stack alone, since the meter can sit on top of another window. Each is nil for none.
--
-- Goes by what a bar is docked to, not where it is. Until ShyDock makes room under chat, the bar sits above it.
function B.Room()
	if T.asleep then return nil end
	local hud = Shy.HUD
	local chat, second, meter = 0, 0, 0
	for _, box in pairs(boxes) do
		if hud.TakesRoom(box) then
			local to, tall = B.DockedTo(box), K.tall + K.seam
			if to == "chat" then
				chat = chat + tall
			elseif to == "second" then
				second = second + tall
			elseif to == "meter" then
				meter = meter + tall
			end
		end
	end
	local room = math.max(chat, second, meter)
	return room > 0 and room or nil, meter > 0 and meter or nil
end

function B.Live(key) return live[key] ~= nil end

-- Whether a plugin you never switched is on: the ones the layout's set lists, or if it has no set, the ones that are
-- on by default.
local function Named(db, plugin)
	if db.only then return type(db.named) == "table" and db.named[plugin.id] == true end
	return plugin.on ~= false
end
B.Named = Named

local function On(plugin)
	if not Panel.Fits(plugin) then return false end
	local db = Db()
	local saved = db.plugins[plugin.id]
	if saved == nil then return Named(db, plugin) end
	return saved == true
end

-- Returns the bar a plugin is assigned to. It can say "left" while there's no second bar. Holds deals with that.
local function Bar(plugin)
	local db = Db()
	local saved = db.bars[plugin.id]
	if saved == "left" or saved == "right" or EXTRA[saved] then return saved end
	local home = type(db.home) == "table" and db.home[plugin.id]
	return home or plugin.bar or "right"
end

-- True for the only main bar, which has every plugin that isn't on an extra bar.
local function Whole(line)
	local half = line.half
	return not half or (half == "right" and not Left())
end

-- Whether a plugin belongs on a line. It may still be off, or not picked (Shows).
local function Holds(line, plugin)
	local bar, half = Bar(plugin), line.half
	if EXTRA[bar] then return half == bar end
	if not half then return true end
	if EXTRA[half] then return false end
	if bar == "left" and not Left() then bar = "right" end
	return bar == half
end

-- line.picks is plugin id -> "full" or "short" on a bar that picks its plugins, and nil once you've changed the bar.
local function Shows(line, plugin)
	if not (On(plugin) and Holds(line, plugin)) then return false end
	local picks = line.picks
	return picks == nil or picks[plugin.id] ~= nil
end

-- Saves which bar a plugin is on. The only main bar keeps "left" and "right" as they are, for when there are two
-- again.
local function Assign(plugin, line)
	local bars, half = Mine().bars, line.half
	if Whole(line) then
		if EXTRA[bars[plugin.id]] then bars[plugin.id] = nil end
	elseif EXTRA[half] then
		bars[plugin.id] = half
	else
		bars[plugin.id] = half ~= plugin.bar and half or nil
	end
end

-- Clears everything saved for an extra bar, so the next one with this key starts fresh.
local function Free(key)
	local db = Db()
	for id, at in pairs(db.bars) do
		if at == key then db.bars[id] = nil end
	end
	if type(db.spots) == "table" then db.spots[key] = nil end
	if db.tones then db.tones[key] = nil end
	if db.glass then db.glass[key] = nil end
	local box = boxes[key]
	if not box then return end
	if Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	local V = Shy.Visible
	if V and V.Saved and V.Saved(box.id) then V.SetRule(box.id, nil) end
end

-- Marks the extra bars another layout uses.
function B.Elsewhere(bars)
	for _, key in pairs(bars) do
		if EXTRA[key] then held[key] = true end
	end
end

-- Counts the extra bars and clears the unused ones. A bar is kept (`held`) if another layout uses it, or if it has a
-- plugin that isn't loaded yet or is for another class.
local function Census()
	for i = 1, K.extras do live[KEYS[i]], held[KEYS[i]] = nil, nil end
	ns.Sets.Others(B.Elsewhere)
	for id, key in pairs(Db().bars) do
		if EXTRA[key] then
			local plugin = Panel.Get(id)
			if not (plugin and Panel.Fits(plugin)) then
				held[key] = true
			elseif On(plugin) then
				live[key] = (live[key] or 0) + 1
			end
		end
	end
	for i = 1, K.extras do
		local key = KEYS[i]
		if not live[key] and not held[key] then Free(key) end
	end
end

-- Returns a free extra bar key, or nil if all six are used.
function B.Slot()
	for i = 1, K.extras do
		local key = KEYS[i]
		if not live[key] and not held[key] then return key end
	end
	return nil
end

-- True for an extra bar with one plugin. Dragging that plugin drags the whole bar.
local function Alone(line)
	return line.extra == true and live[line.half] == 1
end

-- True for an extra bar that is as wide as its plugins: you haven't resized it, and no dock sets its width.
local function Hugs(line)
	return line.extra == true and not Shy.HUD.HasSize(line.box) and not Shy.HUD.DockWide(line.box)
end

local function Width(line)
	if line.extra then return line.box:GetWidth() end
	return line:GetWidth()
end

-- Whether a line gets updates. An extra bar hides while its plugins have nothing to show, but it still has to notice
-- when one does.
local function Heard(line)
	if line:IsVisible() then return true end
	return line.extra == true and live[line.half] ~= nil and not T.asleep
end

-- Whether a line's bar is in use. Others can exist, left over from another place.
local function Used(line)
	if T.asleep then return false end
	local half = line.half
	if EXTRA[half] then return live[half] ~= nil end
	if half == "left" then return Left() end
	if half == "right" then return Main() end
	return B.Under() and line:IsVisible()
end

-- Names of an extra bar: in menus, in Edit Mode, and on its settings row.
B.EXTRA, B.TITLE, B.SHOWS = "Extra bar %d", "Extra info bar %d", "Extra %d shows"
function B.Name(line)
	local half = line.half
	if EXTRA[half] then return B.EXTRA:format(EXTRA[half]) end
	return half == "left" and "Second bar" or "Info bar"
end

-- The key a bar's order, colors and background are saved under. The only main bar has a separate one, so its order
-- survives switching between one bar and two.
local function Key(line)
	return Whole(line) and "one" or line.half
end

-- Returns a line's saved order, plugin id -> { side, n, keep }. With `make`, creates it in your own bars.
local function Spots(line, make)
	local db = make and Mine() or Db()
	local spots = db.spots
	if type(spots) ~= "table" then
		if not make then return nil end
		spots = {}
		db.spots = spots
	end
	local key = Key(line)
	local of = spots[key]
	if not of and make then
		of = {}
		spots[key] = of
	end
	return of
end

-- Returns which group a plugin is in: "left", "mid" or "right". On a bar that picks its plugins everything is "mid",
-- and Groups spreads them out.
local function Side(line, plugin)
	local of = Spots(line)
	local spot = of and of[plugin.id]
	if spot then return spot.side end
	if line.picks then return "mid" end
	if EXTRA[line.half] then return "left" end
	if Whole(line) then return plugin.side or "mid" end
	return (plugin.bar or "right") == line.half and plugin.at or "mid"
end

-- Whether you chose what's on a bar, so it shouldn't pick. Decided for each main bar: changing one leaves the other
-- picking. It counts if you ordered its plugins, switched one, or moved one onto it.
local function Chosen(line)
	if line.extra then return true end
	local db = Db()
	if db.defaults then return false end
	local of = Spots(line)
	if of and next(of) then return true end
	for id in pairs(db.plugins) do
		local plugin = Panel.Get(id)
		if plugin and Panel.Fits(plugin) and Holds(line, plugin) then return true end
	end
	for id, bar in pairs(db.bars) do
		local plugin = Panel.Get(id)
		if plugin and not EXTRA[bar] and Panel.Fits(plugin) and Holds(line, plugin) then return true end
	end
	return false
end

-- Call this before changing what a bar shows. If the bar was picking its plugins, it saves exactly what's showing (the
-- rest are turned off), so only your change is visible.
local function Claim(line)
	if line.extra then return end
	local saved = Mine().plugins
	local picks = line.picks
	if not picks or Chosen(line) then return end
	for _, plugin in ipairs(Panel.List()) do
		if not picks[plugin.id] and saved[plugin.id] == nil and On(plugin) and Holds(line, plugin) then
			saved[plugin.id] = false
		end
	end
	if line.byId and not Spots(line) then B.Stood(line) end
	line.picks = nil
end
-- Claims the bar a plugin is on.
local function ClaimFor(plugin)
	for line in pairs(lines) do
		if Used(line) and Holds(line, plugin) then Claim(line) end
	end
end
B.Claim, B.ClaimFor = Claim, ClaimFor

-- Returns the key for Sets.lua: ShyDock's layout if the bars are where it wants them, otherwise the place.
function B.Layout()
	local place = Given()
	if T.db.place == "auto" then
		local now = Shy.Console.Layout()
		if now and now.style and Shy.Console.PanelPlace() == place then return now.style end
	end
	return place
end

-- Changes a setting through its row, so an open settings window follows and can undo it.
local function Put(key, value)
	local settings = Shy.Settings
	local m = settings and settings.Entry and settings.Entry("Panel", key)
	if m then return settings.Set(m, value) end
	local db, last = key == "place" and T.db or Mine(), nil
	for part in key:gmatch("[^.]+") do
		if last then db = db[last] end
		last = part
	end
	db[last] = value
	ns.Apply()
end
B.Put = Put

---------------------------------------------------------------------------
-- Drawing a line and its items
---------------------------------------------------------------------------

-- "color" keeps each plugin's colors. "grey" and "accent" replace them, except for warnings and the hover color.
B.TONES = { { value = "color", text = "Per item" }, { value = "grey", text = "Grey" }, { value = "accent", text = "Accent" } }
local TONE, WHITE = { grey = true, accent = true }, { 1, 1, 1 }
-- Returns "grey", "accent", or nil for the plugin's colors. item.tone caches it, and B.Tones updates that.
local function ToneOf(line, plugin)
	local db = Db()
	local own = db.tone and db.tone[plugin.id]
	if own == "color" then return nil end
	if TONE[own] then return own end
	local bar = db.tones and db.tones[Key(line)]
	return TONE[bar] and bar or nil
end

local function Ink(item, color)
	local tone = item.tone
	if tone and color ~= C.alert and color ~= C.bad and color ~= C.hot then
		color = tone == "grey" and C.dim or Shy.Theme.Accent
	end
	UI.Ink(item.text, color)
	if item.glyphed then UI.Tint(item.pic, color) end
end

-- Recolors an item after its tone or picture changes.
local function Paint(item)
	local tone = item.tone
	-- Glyphs are colored with the text, in Ink. This is for icons.
	if item.picKey and not item.glyphed then
		item.pic:SetDesaturated(tone ~= nil)
		UI.Tint(item.pic, tone == "accent" and Shy.Theme.Accent or WHITE)
	end
	if not item:IsMouseOver() then Ink(item, item.color or C.text) end
end

-- True if letting go of the mouse now ends a drag, so it shouldn't count as a click.
local function NoClick(item)
	return item.dragged == true or UI.Pull.Dragged(item) or Shy.HUD.InHand()
end

-- Tells Shy.GameClick which game button a left click presses. nil at the end of a drag.
local function Secure(item)
	if NoClick(item) then return nil end
	return Panel.Call(item.plugin, "secure")
end

B.FIGHT = "that opens once the fight is over."
B.FULL = "All six extra bars are in use."

-- Runs a menu action. An error in one doesn't break the menu.
local function Act(action, owner)
	local ok, err = pcall(action.click, owner)
	if not ok then geterrorhandler()(err) end
end

-- Adds the icon and text to an item. Also used for the preview in tooltips (B.Sample).
function B.Face(item, line, plugin)
	item.plugin = plugin
	item.pic = item:CreateTexture(nil, "ARTWORK")
	item.pic:SetSize(K.glyph, K.glyph)
	item.pic:SetPoint("LEFT")
	item.pic:Hide()
	item.text = UI.Text(item, "", K.text, false, C.text)
	item.text:SetPoint("LEFT")
	item.text:SetWordWrap(false)
	item.tone, item.thin = ToneOf(line, plugin), line.thin
	if item.thin then item.text:SetFont((GameFontHighlight:GetFont()), K.text, "OUTLINE") end
end

local function Item(line, plugin)
	local item = CreateFrame("Button", nil, line)
	B.Face(item, line, plugin)
	item:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- pressed: Shy.GameClick already clicked the game's button.
	item:SetScript("OnClick", function(self, button, _, pressed)
		local p = self.plugin
		if NoClick(self) then
			self.dragged = nil
			return
		end
		if button == "RightButton" then return B.Menu(line, self, p) end
		UI.TipHide(self)
		if p.list then return B.List(self, p) end
		if pressed then return end
		if p.secure and not p.click then
			if InCombatLockdown() then T:Print(B.FIGHT) end
			return
		end
		Panel.Call(p, "click", self, button)
	end)
	item:SetScript("OnEnter", function(self)
		if line.busy or Shy.HUD.InHand() then return end
		local p = self.plugin
		if p.click or p.list or p.secure then Ink(self, C.hot) end
		Panel.Call(p, "tip", self)
	end)
	if Shy.GameClick then Shy.GameClick.Dress(item, Secure) end
	item:SetScript("OnLeave", function(self)
		if not self.dragged then Ink(self, self.color or C.text) end
		UI.TipHide(self)
	end)
	item:HookScript("OnMouseDown", function(self, button)
		if button == nil or button == "LeftButton" then B.Press(line, self) end
	end)
	item.line = line
	item:Hide()
	item.up = false
	line.items[#line.items + 1] = item
	return item
end

-- Updates an item's icon or glyph. Returns true if it has one. Colors come later, in Paint.
local function Picture(item)
	local plugin = item.plugin
	local icon = Panel.Call(plugin, "icon")
	local glyph = not icon and Panel.Call(plugin, "glyph") or nil
	if type(icon) ~= "string" and type(icon) ~= "number" then icon = nil end
	if type(glyph) ~= "string" then glyph = nil end
	local key = icon or glyph
	if key ~= item.picKey then
		item.picKey = key
		item.glyphed = glyph ~= nil
		if icon then
			item.pic:SetTexture(icon)
			local trim = UI.ICON_TRIM
			item.pic:SetTexCoord(trim[1], trim[2], trim[3], trim[4])
		elseif glyph then
			item.pic:SetDesaturated(false)
			Hover.Glyph(item.pic, glyph)
		end
		item.pic:SetShown(key ~= nil)
	end
	return key ~= nil
end

-- Creates the items a line doesn't have yet, one for every plugin, shown or not.
local function Fill(line)
	line.byId = line.byId or {}
	local more = false
	for _, plugin in ipairs(Panel.List()) do
		if not line.byId[plugin.id] then
			local item = Item(line, plugin)
			line.byId[plugin.id] = item
			more = true
		end
	end
	if more then table.sort(line.items, function(a, b) return Panel.Before(a.plugin, b.plugin) end) end
end

-- Anchors an item's text: after its picture, or at the item's right edge if it's in the right group and has no picture.
-- An item is often wider than its text (Say), and the empty part would leave a bigger margin at the bar's right end.
local function Seat(item)
	local trails = item.stoodAt == "RIGHT" and (item.lead or 0) == 0
	local at = trails and "RIGHT" or item.lead or 0
	if item.seatedAt == at then return end
	item.seatedAt = at
	item.text:ClearAllPoints()
	if trails then item.text:SetPoint("RIGHT") else item.text:SetPoint("LEFT", at, 0) end
end

-- Draws an item's text, picture and color. Returns whether the text or picture changed, the text, and where it starts.
function B.Draw(item, text, color)
	if text ~= nil and type(text) ~= "string" then text = tostring(text) end
	if type(color) ~= "table" then color = nil end
	local was, inked = item.picKey, color ~= item.color
	item.color = color
	local pictured = text ~= nil and Picture(item)
	if item.picKey ~= was then
		Paint(item)
	elseif inked and not item:IsMouseOver() then
		Ink(item, color or C.text)
	end
	if text == item.said and item.picKey == was then return false, text, item.lead end
	item.said = text
	item.text:SetText(text or "")
	local lead = pictured and (K.glyph + (text ~= "" and K.lead or 0)) or 0
	item.lead = lead
	Seat(item)
	return true, text, lead
end

-- Updates one item. Returns true if its width changed, so the line needs laying out again.
--
-- The width is kept steady so the other plugins don't jump around: it's never less than the plugin's `sample`
-- (fit.Most), and it doesn't shrink between texts of the same length, like "60 fps" and "61 fps".
local function Say(line, item)
	local plugin = item.plugin
	local text, color, brief
	if Shows(line, plugin) then
		-- `short` on a narrow bar. The tray has room for the full text.
		local picks = line.picks
		if picks then brief = picks[plugin.id] == "short" else brief = item.form == "short" and not item.inTray end
		text, color = Panel.Call(plugin, brief and "short" or "say")
		-- Nothing to show: use its name while it's new on the bar (B.Show) or being dragged.
		if text == nil and (item.shownTill or item.dragged) then text, color = plugin.label or plugin.id, C.dim end
	end
	local changed, lead
	changed, text, lead = B.Draw(item, text, color)
	if not changed then return false end
	local wide = text and math.ceil(lead + item.text:GetStringWidth()) or nil
	local long = text and #text or nil
	if wide and item.wide and long == item.long and wide < item.wide then wide = item.wide end
	local most = wide and not brief and B.Most(line, item)
	if most and most > wide then wide = most end
	item.long = long
	if wide == item.wide then return false end
	item.wide = wide
	return true
end

-- Places and shows an item, if that changes anything. item.up is whether it's on the bar.
local function Stand(line, item, point, x, tall)
	if item.up and item.stoodAt == point and item.stoodX == x and item.stoodW == item.wide and item.stoodH == tall then return end
	item.stoodAt, item.stoodX, item.stoodW, item.stoodH = point, x, item.wide, tall
	item:ClearAllPoints()
	item:SetPoint(point, line, point, x, 0)
	item:SetSize(item.wide, tall)
	Seat(item)
	if not item.up then
		item.up = true
		item:Show()
	end
end

local function Away(item)
	if item.up ~= false then
		item.up = false
		item:Hide()
	end
end

-- Places the divider with index `i`. Each has a frame, so moving one doesn't redraw it.
local function Divide(line, i, x, tall)
	local d = line.dividers[i]
	if not d then
		d = CreateFrame("Frame", nil, line)
		d:SetSize(1, 1)
		d.drawn = UI.Divider(d)
		line.dividers[i] = d
	end
	local per = UI.Per(line)
	local pixel = (per and per > 0) and 1 / per or 1
	x = math.floor(x / pixel + 0.5) * pixel
	if d.x ~= x then
		d.x = x
		d:ClearAllPoints()
		d:SetPoint("LEFT", line, "LEFT", x, 0)
	end
	if d.tall ~= tall or d.per ~= per then
		d.tall, d.per = tall, per
		d.drawn:Lay(0, math.max(tall, K.rule))
	end
	if not d.up then
		d.up = true
		d:Show()
	end
end

-- The groups of the line being laid out. Groups fills them, and the functions below work on them. Shared by every
-- line, so call Groups first.
local left, mid, right = {}, {}, {}

local function Span(list)
	local span = 0
	for i = 1, #list do span = span + list[i].wide end
	return span + math.max(0, #list - 1) * K.gap
end

-- Returns the width the groups need. `more` is the width of the "+N" button, or nil without one.
local function Need(more)
	local l, m, r = Span(left), Span(mid), Span(right)
	if more then r = r + more + (#right > 0 and K.gap or 0) end
	local groups = (l > 0 and 1 or 0) + (m > 0 and 1 or 0) + (r > 0 and 1 or 0)
	return l + m + r + 2 * K.inset + math.max(0, groups - 1) * K.gap
end
local function Fits(width, more)
	return Need(more) <= width
end

-- Returns where the middle group starts: centered, or shifted if an end group is in the way. l, m and r are the
-- groups' widths. The "+N" button counts as part of the right one.
local function MidAt(width, l, m, r)
	local x = math.floor((width - m) / 2 + 0.5)
	local least = K.inset + l + (l > 0 and K.gap or 0)
	local most = width - K.inset - r - (r > 0 and K.gap or 0) - m
	if x > most then x = most end
	if x < least then x = least end
	return x
end

-- Returns the index of the plugin in a group to hide first, and its priority. For a tie it's the one furthest right.
local function Least(list)
	local at, low
	for i = #list, 1, -1 do
		local item = list[i]
		local priority = (item.plugin.priority or K.priority) + (item.kept and K.kept or 0)
		if not low or priority < low then at, low = i, priority end
	end
	return at, low
end

-- The same for the whole bar. Returns the group and the index.
local function Lowest()
	local list, i, low
	local ri, rp = Least(right)
	if ri then list, i, low = right, ri, rp end
	local mi, mp = Least(mid)
	if mi and (not low or mp < low) then list, i, low = mid, mi, mp end
	local li, lp = Least(left)
	if li and (not low or lp < low) then list, i = left, li end
	return list, i
end

-- Sorts a group by item.rank, its saved index. Items without one go nearest the middle of the bar: last here, first
-- in ByRankRight.
local function ByRank(a, b)
	local x, y = a.rank, b.rank
	if x and y then
		if x ~= y then return x < y end
	elseif x or y then
		return x ~= nil
	end
	return Panel.Before(a.plugin, b.plugin)
end
-- Sorts by the order in the layout's set.
function B.ByOrder(a, b)
	local order = Db().order
	local x, y = order[a.plugin.id] or K.unordered, order[b.plugin.id] or K.unordered
	if x ~= y then return x < y end
	return Panel.Before(a.plugin, b.plugin)
end
local function ByRankRight(a, b)
	local x, y = a.rank, b.rank
	if x and y then
		if x ~= y then return x < y end
	elseif x or y then
		return y ~= nil
	end
	return Panel.Before(a.plugin, b.plugin)
end

-- Returns the "+N" button for n hidden plugins. Clicking it opens the tray.
B.MORE = "%d more"
local function More(line, n)
	local more = line.more
	if not more then
		more = CreateFrame("Button", nil, line)
		more.text = UI.Text(more, "", K.text, false, C.dim)
		more.text:SetPoint("LEFT")
		more.text:SetWordWrap(false)
		more.pic = more:CreateTexture(nil, "ARTWORK")
		more.pic:SetSize(K.glyph, K.glyph)
		more.pic:SetPoint("LEFT", more.text, "RIGHT", K.lead, 0)
		Hover.Glyph(more.pic, "up")
		UI.Tint(more.pic, C.dim)
		more:SetScript("OnEnter", function(self)
			if Shy.HUD.InHand() then return end
			UI.Ink(self.text, C.hot)
			UI.Tint(self.pic, C.hot)
			UI.Tip(self, B.MORE:format(self.n), nil, { side = "TOP" })
		end)
		more:SetScript("OnLeave", function(self)
			if not self.open then
				UI.Ink(self.text, C.dim)
				UI.Tint(self.pic, C.dim)
			end
			UI.TipHide(self)
		end)
		more:SetScript("OnClick", function(self)
			UI.TipHide(self)
			B.Rest(line, self)
		end)
		more:Hide()
		more.up = false
		line.more = more
	end
	if more.n ~= n then
		more.n = n
		more.text:SetText(tostring(n))
		more.wide = math.ceil(more.text:GetStringWidth()) + K.lead + K.glyph
	end
	return more
end

-- Plays the highlight on a plugin you just placed.
local function Flash(item)
	local glow = item.glow
	if not glow then
		glow = CreateFrame("Frame", nil, item)
		glow:SetPoint("TOPLEFT", -K.gap / 2 + 1, 0)
		glow:SetPoint("BOTTOMRIGHT", K.gap / 2 - 1, 0)
		glow.fill = glow:CreateTexture(nil, "BACKGROUND")
		glow.fill:SetAllPoints()
		Shy.Theme.Paint(glow.fill, C.hot)
		glow.fill:SetAlpha(K.lit)
		item.glow = glow
	end
	if glow.shyOut and glow.shyOut:IsPlaying() then glow.shyOut:Stop() end
	glow:SetAlpha(1)
	glow:Show()
	UI.FadeOut(glow, K.flash)
end
-- Plays it if it's due and the item is showing. During a drag it has to wait.
local function Lit(item)
	if item.flash and item.up then
		item.flash = nil
		Flash(item)
	end
end

-- Sorts a line's items into `left`, `mid` and `right`. Items with nothing to show are hidden and left out.
local function Groups(line)
	wipe(left)
	wipe(mid)
	wipe(right)
	local of = Spots(line)
	for _, item in ipairs(line.items) do
		if item.wide then
			local side = Side(line, item.plugin)
			local list = side == "left" and left or side == "right" and right or mid
			list[#list + 1] = item
			local spot = of and of[item.plugin.id]
			item.rank, item.kept = spot and spot.n or nil, spot and spot.keep or nil
		else
			Away(item)
		end
	end
	if of then
		-- A plugin without a saved index goes right after the one before it in the default order.
		local l, m, r = 0, 0, 0
		for _, plugin in ipairs(Panel.List()) do
			local item = line.byId and line.byId[plugin.id]
			local spot = of[plugin.id]
			local side = spot and spot.side or item and item.wide and Side(line, plugin)
			if side then
				local last = side == "left" and l or side == "right" and r or m
				if spot then
					last = spot.n
				elseif item and item.wide then
					item.rank = last + 0.5
				end
				if side == "left" then l = last elseif side == "right" then r = last else m = last end
			end
		end
		table.sort(left, ByRank)
		table.sort(mid, ByRank)
		table.sort(right, ByRankRight)
	end
	-- A bar that picks its plugins spreads them out: a third at each end, the rest in the middle.
	if line.picks and #left + #right == 0 then
		if Db().order then table.sort(mid, B.ByOrder) end
		local n = #mid
		local ends = math.floor(n / 3)
		if ends == 0 then return end
		for i = 1, ends do
			left[i], right[i] = mid[i], mid[n - ends + i]
		end
		for i = 1, n - 2 * ends do mid[i] = mid[ends + i] end
		for i = n, n - 2 * ends + 1, -1 do mid[i] = nil end
	end
end

-- Saves the order a bar shows its picked plugins in, for Claim. Uses the same thirds as Groups. Ones with nothing to
-- show go with the next one that has.
function B.Stood(line)
	Groups(line)
	local n = #left + #mid + #right
	local ends, k, at = math.floor(n / 3), 0, { left = 0, mid = 0, right = 0 }
	local of, picks, items = Spots(line, true), line.picks, line.items
	if Db().order then
		local sorted = B.sorted or {}
		B.sorted = sorted
		wipe(sorted)
		for i, item in ipairs(items) do sorted[i] = item end
		table.sort(sorted, B.ByOrder)
		items = sorted
	end
	for _, item in ipairs(items) do
		local id = item.plugin.id
		if picks[id] then
			local side = ends == 0 and "mid" or k < ends and "left" or k >= n - ends and "right" or "mid"
			at[side] = at[side] + 1
			of[id] = { side = side, n = at[side] }
			if item.wide then k = k + 1 end
		end
	end
end

-- Returns the width of a line's plugins, without the padding at the ends.
local function Content(line)
	Groups(line)
	return math.max(0, Need() - 2 * K.inset)
end

-- Sizes an extra bar to its plugins and returns its width and height. If you resized the bar, your width wins. Call it
-- right after Groups. `saying`: whether any plugin has something to show. line.grown is the extra room for a drop.
local function Hug(line, saying)
	local box = line.box
	local want = saying and math.max(K.small, Need() + (line.grown or 0)) or K.quiet
	line.fitting = true   -- resizing runs Lay
	Shy.HUD.Made(box, want, K.tall)
	line.fitting = nil
	return box:GetWidth(), box:GetHeight()
end

-- Picking the plugins for a main bar you haven't changed (see Chosen).
--
-- Fit takes as many as there's room for, highest priority first, counting each at its shortest. Then it switches them
-- to their full text while that still fits. K.breath of the width stays free. Plugins are measured by the longest text
-- in their `sample`, so nothing gets pushed off later.
--
-- It picks again when the bar's width changes, or when B.Apply clears line.fitW. That waits (line.due) during combat
-- and while a piece is being moved or resized. B.fits counts how often it picked.
--
-- A picked plugin keeps its room while it has nothing to show. fit.Brief gives that room to the others' full texts and takes
-- it back when the plugin shows something. It runs in every layout, so also when a plugin appears, goes or changes its width.
B.fits = 0
local fit = { list = {}, pool = {}, tray = {} }
function fit.Before(a, b)
	local x, y = a.priority or K.priority, b.priority or K.priority
	if x ~= y then return x > y end
	return Panel.Before(a, b)
end
function fit.Waits()
	local hud = Shy.HUD
	return InCombatLockdown() or hud.InHand() or (hud.Sizing and hud.Sizing()) == true
end
-- Returns how wide a plugin's item is with this text, icon included. nil without text, or if the text is secret.
function fit.Wide(line, plugin, text)
	if text == nil or issecretvalue(text) then return nil end
	text = tostring(text)
	local m = line.measure
	if not m then
		-- A hidden text used only for measuring. It needs the same font as the items.
		m = UI.Text(line, "", K.text, false, C.text)
		if line.thin then m:SetFont((GameFontHighlight:GetFont()), K.text, "OUTLINE") end
		m:Hide()
		line.measure = m
	end
	m:SetText(text)
	local icon = Panel.Call(plugin, "icon")
	local glyph = not icon and Panel.Call(plugin, "glyph") or nil
	local pictured = type(icon) == "string" or type(icon) == "number" or type(glyph) == "string"
	local lead = pictured and (K.glyph + (text ~= "" and K.lead or 0)) or 0
	return math.ceil(lead + (text ~= "" and m:GetStringWidth() or 0))
end
-- Returns the width of the widest text in a sample, which is one text or a list of them.
function fit.Sample(line, plugin, sample)
	if type(sample) ~= "table" then return fit.Wide(line, plugin, sample) end
	local most
	for _, text in ipairs(sample) do
		local wide = fit.Wide(line, plugin, text)
		if wide and (not most or wide > most) then most = wide end
	end
	return most
end
-- The same for an item, cached until its sample changes.
function fit.Most(line, item)
	local sample = Panel.Call(item.plugin, "sample")
	if sample ~= item.sampled then
		item.sampled = sample
		item.most = sample ~= nil and fit.Sample(line, item.plugin, sample) or nil
	end
	return item.most
end
-- Returns the width to reserve for a plugin: its current text or its sample, whichever is wider. Uses its name if it
-- has neither.
function fit.Full(line, plugin)
	local now = fit.Wide(line, plugin, Panel.Call(plugin, "say"))
	local most = fit.Sample(line, plugin, Panel.Call(plugin, "sample"))
	if not now and not most then return fit.Wide(line, plugin, plugin.label or plugin.id) end
	return math.max(now or 0, most or 0)
end
-- Whether Fit may pick a plugin. Skips ones that repeat something already on screen, like the minimap's clock.
function fit.Offered(line, plugin)
	if not (On(plugin) and Holds(line, plugin)) then return false end
	return not (plugin.repeats and Panel.Seen and Panel.Seen(plugin.repeats))
end
B.Keeps, B.Holds, B.Offered, B.Most = fit.Full, Holds, fit.Offered, fit.Most

-- fit.cut: the items that don't fit, filled by fit.Lay. fit.owed: lines to lay out once the mouse leaves them.
fit.cut, fit.owed = {}, {}
-- Returns true if a line should wait: the plugins behind "+N" would change, and the mouse is over the bar. That way
-- nothing moves just as you click. A change you made yourself (line.arranged) doesn't wait. Otherwise remembers the new
-- hidden items in line.was and closes their tray.
function fit.Held(line, cut)
	local was = line.was
	if not was then
		was = { n = 0 }
		line.was = was
	end
	local same = #cut == was.n
	for i = 1, same and #cut or 0 do
		if not was[cut[i]] then same = false end
	end
	if same then
		line.arranged = nil
		return false
	end
	if line:IsMouseOver() and not line.arranged then
		fit.owed[line] = true
		-- fit.Lay already changed the number. Put the old one back.
		if line.more and was.n > 0 then More(line, was.n) end
		return true
	end
	fit.owed[line], line.arranged = nil, nil
	if fit.tray.line == line then fit.tray.Shut() end
	for item in pairs(was) do
		if item ~= "n" then was[item] = nil end
	end
	for i = 1, #cut do was[cut[i]] = true end
	was.n = #cut
	return false
end
-- Returns an item's width with its full text.
function fit.FullOf(line, item)
	local wide = fit.Wide(line, item.plugin, Panel.Call(item.plugin, "say")) or 0
	local most = B.Most(line, item)
	return most and most > wide and most or wide
end
-- Sorts items by which to shorten first: lowest priority, then furthest right.
function fit.Sooner(a, b)
	local x = (a.plugin.priority or K.priority) + (a.kept and K.kept or 0)
	local y = (b.plugin.priority or K.priority) + (b.kept and K.kept or 0)
	if x ~= y then return x < y end
	return a.pos > b.pos
end
-- Whether an item shows its short text. A bar that picks its plugins keeps this in line.picks, other bars in item.form.
function fit.IsBrief(line, item)
	local picks = line.picks
	return (picks and picks[item.plugin.id] or not picks and item.form) == "short"
end
-- Switches items to their short text until everything fits, and back to the full text when there's room. Runs before anything
-- gets hidden. A bar that picks its plugins leaves K.breath free, as in Fit. Call Groups first.
fit.order, fit.groups = {}, { left, mid, right }
function fit.Brief(line, width)
	local picks = line.picks
	if picks then width = width * (1 - K.breath) end
	-- Start from the full widths, so a bar that got wider goes back to full text.
	local any = false
	for _, list in ipairs(fit.groups) do
		for _, item in ipairs(list) do
			if fit.IsBrief(line, item) then
				any = true
				item.wide = fit.FullOf(line, item)
			end
		end
	end
	if not any and Need() <= width then return end
	local order, n = fit.order, 0
	wipe(order)
	for _, list in ipairs(fit.groups) do
		for _, item in ipairs(list) do
			n = n + 1
			item.pos, order[n] = n, item
		end
	end
	table.sort(order, fit.Sooner)
	for _, item in ipairs(order) do
		if Need() <= width then break end
		local plugin = item.plugin
		if plugin.short then
			local short = fit.Wide(line, plugin, Panel.Call(plugin, "short"))
			if short and short < item.wide then
				item.wide, item.want = short, "short"
			end
		end
	end
	local quiet = false
	for _, item in ipairs(order) do
		local want = item.want
		item.want = nil
		-- Items in the open tray always show their full text.
		if fit.IsBrief(line, item) ~= (want == "short") and not item.inTray then
			if picks then picks[item.plugin.id] = want or "full" else item.form = want end
			Say(line, item)
			if not item.wide then quiet = true end
		end
	end
	-- Say may have found one with nothing to show anymore.
	if quiet then Groups(line) end
end
-- Picks the plugins for a line, into line.picks (plugin id -> "full" or "short"). Returns true if it picked. The caller
-- must then run Say on every item.
local function Fit(line)
	if line.extra then return false end
	if Chosen(line) then
		line.picks, line.fitW, line.due = nil, nil, nil
		return false
	end
	local width = Width(line)
	if not width or width <= 0 then return false end
	if line.picks and line.fitW == width then
		line.due = nil
		return false
	end
	-- The first pick doesn't wait: the bar is empty without it.
	if line.picks and fit.Waits() then
		line.due = true
		return false
	end
	local list = fit.list
	wipe(list)
	for _, plugin in ipairs(Panel.List()) do
		if fit.Offered(line, plugin) then list[#list + 1] = plugin end
	end
	table.sort(list, fit.Before)
	local picks = line.picks or {}
	wipe(picks)
	line.picks, line.fitW, line.due = picks, width, nil
	B.fits = B.fits + 1
	wipe(left)
	wipe(mid)
	wipe(right)
	local room = width * (1 - K.breath)
	-- Take plugins at their shortest until the bar is full.
	local n = 0
	for i, plugin in ipairs(list) do
		local p = fit.pool[i] or {}
		fit.pool[i] = p
		p.plugin, p.full = plugin, fit.Full(line, plugin)
		local short = plugin.short and fit.Wide(line, plugin, Panel.Call(plugin, "short"))
		p.short = short and short < p.full and short or nil
		p.wide = p.short or p.full
		-- All in one group: the width needed is the same however they're split.
		mid[#mid + 1] = p
		-- The first one may use the free space too, so the bar isn't left empty.
		if Need() > room and not (i == 1 and Need() <= width) then
			mid[#mid] = nil
			break
		end
		n = i
		picks[plugin.id] = p.short and "short" or "full"
	end
	-- Then give them their full text while it fits.
	for i = 1, n do
		local p = fit.pool[i]
		if p.short then
			p.wide = p.full
			if Need() <= room then picks[p.plugin.id] = "full" else p.wide = p.short end
		end
	end
	return true
end
B.Fit = Fit

-- Places a line's items and dividers. If they don't fit, it shortens them, then hides the lowest priority ones behind
-- "+N" (line.cut). Call Lay instead, which handles the cases where a line can't be laid out yet.
function fit.Lay(line)
	local width, tall = line:GetWidth(), line:GetHeight()
	local extra = line.extra
	if not extra and (not width or width <= 0) then return end
	if line.picks and line.fitW ~= width and Fit(line) then
		for _, item in ipairs(line.items) do Say(line, item) end
	end
	Groups(line)
	local saying = #left + #mid + #right > 0
	if extra then width, tall = Hug(line, saying) end
	fit.Brief(line, width)
	local cut = fit.cut
	wipe(cut)
	local more
	-- At least one plugin stays visible. A bar that picks its plugins gets no "+N": these come back on its next pick.
	while not Fits(width, more and more.wide) and #left + #mid + #right > 1 do
		local list, i = Lowest()
		cut[#cut + 1] = table.remove(list, i)
		if not line.picks then more = More(line, #cut) end
	end
	if fit.Held(line, cut) then return end
	local kept = line.cut
	if not kept then
		kept = {}
		line.cut = kept
	end
	wipe(kept)
	for i = 1, #cut do
		if not cut[i].inTray then Away(cut[i]) end
		kept[i] = cut[i]
	end
	local x = K.inset
	for _, item in ipairs(left) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	x = K.inset
	if more then
		Stand(line, more, "RIGHT", -x, tall)
		x = x + more.wide + K.gap
	elseif line.more then
		Away(line.more)
	end
	for i = #right, 1, -1 do
		Stand(line, right[i], "RIGHT", -x, tall)
		x = x + right[i].wide + K.gap
	end
	local l, r = Span(left), Span(right)
	if more then r = r + more.wide + (#right > 0 and K.gap or 0) end
	local middle = MidAt(width, l, Span(mid), r)
	x = middle
	for _, item in ipairs(mid) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	-- Dividers go between neighbors in a group, not between groups. `edge` is where the next item starts.
	line.dividers = line.dividers or {}
	local n, edge = 0, K.inset
	for i = 2, #left do
		edge = edge + left[i - 1].wide + K.gap
		n = n + 1
		Divide(line, n, edge - K.gap / 2, tall)
	end
	edge = width - K.inset
	for i = #right, 2, -1 do
		edge = edge - right[i].wide - K.gap
		n = n + 1
		Divide(line, n, edge + K.gap / 2, tall)
	end
	edge = middle
	for i = 2, #mid do
		edge = edge + mid[i - 1].wide + K.gap
		n = n + 1
		Divide(line, n, edge - K.gap / 2, tall)
	end
	for i = n + 1, #line.dividers do
		local d = line.dividers[i]
		if d.up then
			d.up = false
			d:Hide()
		end
	end
	-- An extra bar hides while none of its plugins has anything to show.
	if extra and line.saying ~= saying then
		line.saying = saying
		line.fitting = true
		Shy.HUD.Update(line.box)
		line.fitting = nil
	end
	if fit.tray.line == line then fit.tray.Lay() end
end

-- Only one line is updated or laid out at a time, because they share the group tables. Calls like IsMouseOver can make
-- the game resize a line in the middle of that, which runs Lay again. Those lines wait in fit.later.
--
-- fit.at is the time the work started. It only counts for the same frame, so an error can't block the bars for good.
fit.later = {}
function fit.Busy() return fit.at ~= nil and fit.at == GetTime() end
local function Lay(line)
	-- During a drag, UI.Lane places the items. B.Home runs this again afterwards.
	if line.busy or line.fitting then return end
	if fit.Busy() then
		fit.later[line] = true
		return
	end
	fit.at = GetTime()
	fit.later[line] = nil
	fit.Lay(line)
	fit.at = nil
	fit.Later()
end
function fit.Later()
	local line = next(fit.later)
	while line do
		fit.later[line] = nil
		Lay(line)
		line = next(fit.later)
	end
end

-- Lays out the lines that waited for the mouse to leave (fit.Held).
Hover.OnCursor(function()
	if next(fit.owed) == nil then return end
	for line in pairs(fit.owed) do
		if not line:IsMouseOver() then
			fit.owed[line] = nil
			Lay(line)
		end
	end
end)

-- Updates a line's items. `id` is a plugin id or a fact name, to update only the ones it concerns. Without it, updates
-- everything and lays the line out again.
local function Tell(line, id)
	if not line.byId then Fill(line) end
	-- If another line's update called this, that one clears fit.at.
	local mine = not fit.Busy()
	if mine then fit.at = GetTime() end
	if id == nil then Fit(line) end
	local moved = false
	for _, item in ipairs(line.items) do
		if (id == nil or item.plugin.id == id or item.plugin.fact == id) and Say(line, item) then moved = true end
	end
	if mine then fit.at = nil end
	if moved or id == nil then Lay(line) end
	if mine then fit.Later() end
end

---------------------------------------------------------------------------
-- Dragging a plugin
---------------------------------------------------------------------------

-- Where you drop a plugin decides what happens:
--   on its bar        it moves to that position
--   on another bar    it moves to that bar
--   anywhere else     it gets a new extra bar
--
-- UI.Lane slides the other plugins aside during the drag. Each line has a lane, whose list holds the visible items.
-- While a lane places a line's items, line.busy is set and Lay does nothing. line.aimed is set on a bar that has a gap
-- open for something from another bar.
--
-- A lane needs a position to be one number, so it's group * 100 + index in the group (201 is first in the middle).

local SIDES = { "left", "mid", "right" }
-- Per group: width, number of items, and where it starts. Sides fills them.
local span, count, at = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
local sides = { left, mid, right }

local function CursorAt(line)
	local l = line:GetLeft()
	if not l then return nil end
	return GetCursorPosition() / line:GetEffectiveScale() - l
end

-- Measures the groups without the dragged plugin, and returns the line's width. `on` and `extra`: the group with the
-- drop gap, and the gap's width.
local function Sides(lane, on, extra)
	local width = Width(lane.line)
	for s = 1, 3 do span[s], count[s] = 0, 0 end
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried then
			local s = thing.sideN
			span[s], count[s] = span[s] + thing.w, count[s] + 1
		end
	end
	if on then span[on], count[on] = span[on] + extra, count[on] + 1 end
	for s = 1, 3 do span[s] = span[s] + math.max(0, count[s] - 1) * K.gap end
	at[1] = K.inset
	at[2] = MidAt(width, span[1], span[2], span[3])
	at[3] = width - K.inset - span[3]
	return width
end

-- Marks where a drop would land. Without `x`, hides the mark. A plugin moving along its bar gets a thin strip. Anything
-- from another bar gets the outline of UI.Landing, with its text in it.
local function Mark(line, x, wide)
	local L = UI.Landing
	if x and line.aimed and L then
		L.Light(line, true, line.box or line, 0)
		L.Tab(line, "BOTTOMLEFT", x, 0, wide, line.extra and line.box:GetHeight() or line:GetHeight(), line.words)
		x = nil
	end
	local mark = line.mark
	if not x then
		if mark and mark.up then
			mark.up = false
			mark:Hide()
		end
		return
	end
	if not mark then
		mark = line:CreateTexture(nil, "OVERLAY")
		Shy.Theme.Paint(mark, C.hot)
		line.mark = mark
	end
	local per = UI.Per(line)
	local pixel = (per and per > 0) and 1 / per or 1
	x = math.floor(x / pixel + 0.5) * pixel
	if mark.x ~= x or mark.wide ~= wide then
		mark.x, mark.wide = x, wide
		mark:ClearAllPoints()
		mark:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", x, 0)
		mark:SetSize(math.max(pixel, wide), K.mark * pixel)
	end
	if not mark.up then
		mark.up = true
		mark:Show()
	end
end

-- UI.Lane's `lay`: sets where each item should go, leaving a gap at lane.room. Returns the line's width.
local function LaneLay(lane)
	local room = lane.room
	local on, nth = room and math.floor(room / 100), room and room % 100
	local width = Sides(lane, on, lane.wide)
	local mark
	for s = 1, 3 do count[s] = 0 end
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried then
			local s = thing.sideN
			count[s] = count[s] + 1
			if on == s and nth == count[s] then
				mark = at[s]
				at[s] = at[s] + lane.wide + K.gap
			end
			thing.to = at[s]
			at[s] = at[s] + thing.w + K.gap
		end
	end
	if on and not mark then mark = at[on] end
	Mark(lane.line, mark, lane.wide)
	return width
end

-- UI.Lane's `find`: returns the position under a dragged item, or nil if it's off the bar. An extra bar as wide as its
-- plugins only uses the left group.
local function LaneFind(lane, x, w)
	local line = lane.line
	if line.off then return nil end
	local width = Sides(lane)
	local middle = x + w / 2
	local s = 2
	if Hugs(line) then
		s = 1
	elseif middle < math.max(width * K.ends, at[1] + span[1] + K.gap) then
		s = 1
	elseif middle > math.min(width * (1 - K.ends), at[3] - K.gap) then
		s = 3
	end
	local nth, edge = 1, at[s]
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried and thing.sideN == s then
			if middle > edge + thing.w / 2 then nth = nth + 1 end
			edge = edge + thing.w + K.gap
		end
	end
	return s * 100 + nth
end

-- UI.Lane's `land`: moves the dropped item to `place` and saves it.
local function LaneLand(lane, thing, place)
	if not place then return end
	local list = lane.list
	local s, nth = math.floor(place / 100), place % 100
	for i, other in ipairs(list) do
		if other == thing then
			table.remove(list, i)
			break
		end
	end
	thing.sideN = s
	local n, to = 0, #list + 1
	for i, other in ipairs(list) do
		if other.sideN == s then
			n = n + 1
			if n == nth then
				to = i
				break
			end
		end
	end
	table.insert(list, to, thing)
	B.Seat(lane.line, thing.plugin, SIDES[s], nth)
end

-- Puts a list of plugins into a group, before its nth visible one, and saves the group's order. Without an nth one they
-- go at the end. Hidden plugins keep their place in the order.
local seated, moved, single = {}, {}, {}
local function SeatAll(line, list, side, nth)
	if not line.byId then Fill(line) end
	Claim(line)
	local of = Spots(line, true)
	wipe(seated)
	wipe(moved)
	for _, plugin in ipairs(list) do moved[plugin] = true end
	for _, item in ipairs(line.items) do
		local p = item.plugin
		if not moved[p] and Shows(line, p) and Side(line, p) == side then
			local spot = of[p.id]
			item.rank = spot and spot.n or nil
			seated[#seated + 1] = item
		end
	end
	table.sort(seated, side == "right" and ByRankRight or ByRank)
	local to, n, last = nil, 0, 0
	for i, item in ipairs(seated) do
		if item.up then
			n, last = n + 1, i
			if n == nth and not to then to = i end
		end
	end
	to = to or last + 1
	for i, plugin in ipairs(list) do table.insert(seated, to + i - 1, line.byId[plugin.id]) end
	for i, item in ipairs(seated) do
		local id = item.plugin.id
		local spot = of[id]
		if spot then
			spot.side, spot.n = side, i
		else
			spot = { side = side, n = i }
			of[id] = spot
		end
		-- One you placed yourself is the last to be hidden.
		if moved[item.plugin] then spot.keep = true end
	end
	line.arranged = true   -- see fit.Held
end
function B.Seat(line, plugin, side, nth)
	single[1] = plugin
	SeatAll(line, single, side, nth)
end

-- UI.Lane's `put`: moves an item to x. line.off is set while the dragged plugin is off its bar: how far the cursor is
-- above the bar's center.
local function LanePut(thing, x)
	local line = thing:GetParent()
	local off = line.off
	if off and line.lane.carried == thing then
		thing.stoodAt = nil
		thing:ClearAllPoints()
		thing:SetPoint("LEFT", line, "LEFT", math.floor(x + 0.5), math.floor(off + 0.5))
		return
	end
	-- It may have nothing to show anymore since the drag started.
	if not thing.wide then return Away(thing) end
	Stand(line, thing, "LEFT", math.floor(x + 0.5), line.extra and line.box:GetHeight() or line:GetHeight())
end

local function LaneLift(thing, on)
	thing:SetFrameLevel(thing:GetParent():GetFrameLevel() + (on and K.lifted or 1))
	Ink(thing, on and C.hot or thing.color or C.text)
end

local function NoDividers(line)
	for _, d in ipairs(line.dividers or {}) do
		if d.up then
			d.up = false
			d:Hide()
		end
	end
end

-- Fills a lane's list with the line's visible items.
local function Gather(line, lane)
	Groups(line)
	local things = lane.list
	wipe(things)
	for s, list in ipairs(sides) do
		for _, other in ipairs(list) do
			if other.up then
				other.w, other.sideN, other.x = other.wide, s, nil
				things[#things + 1] = other
			end
		end
	end
end

-- Returns the other bar's line under the cursor. `reach`: how far above or below a bar still counts.
local function Over(line, reach)
	local x, y = GetCursorPosition()
	local best, near
	for other in pairs(lines) do
		if other ~= line and other:IsVisible() then
			local b, t, l, r = other:GetBottom(), other:GetTop(), other:GetLeft(), other:GetRight()
			if b and t and l and r then
				local s = other:GetEffectiveScale()
				local ox, oy = x / s, y / s
				local d = math.max(b - oy, oy - t, 0)
				if ox >= l and ox <= r and d <= reach and (not near or d < near) then best, near = other, d end
			end
		end
	end
	return best
end

-- Returns nil while the dragged plugin is on its bar. Otherwise returns line.off, and the line of the bar it's over.
-- It leaves at K.off outside the bar and comes back within K.back, so it doesn't flicker at the edge.
local function Where(line)
	local b, t, l, r = line:GetBottom(), line:GetTop(), line:GetLeft(), line:GetRight()
	if not (b and t and l and r) then return nil end
	local x, y = GetCursorPosition()
	local s = line:GetEffectiveScale()
	x, y = x / s, y / s
	local past = math.max(b - y, y - t, l - x, x - r)
	if past <= 0 then return nil end
	local off = y - (b + t) / 2
	local target = Over(line, K.back)
	if target then return off, target end
	if past <= (line.off and K.back or K.off) then return nil end
	return off
end

-- Shows a bar's background behind a dragged plugin, to say that a drop makes a new bar. nil hides it.
B.GROUND = { hud = true, mini = true, slim = true, brackets = false, line = false }
local function Plate(item)
	local plate = B.plate
	if not item then
		if plate and plate.on then
			plate.on = nil
			plate:Hide()
		end
		return
	end
	if not plate then
		plate = CreateFrame("Frame", nil, item)
		UI.Panel(plate, B.GROUND)
		B.plate = plate
	end
	if plate.on == item then return end
	plate.on = item
	plate:SetParent(item)
	plate:ClearAllPoints()
	plate:SetPoint("LEFT", item, "LEFT", -K.inset, 0)
	plate:SetPoint("RIGHT", item, "RIGHT", K.inset, 0)
	plate:SetHeight(K.tall)
	-- A child draws over its parent by default. This one has to be behind the text.
	plate:SetFrameLevel(math.max(0, item:GetFrameLevel() - 1))
	plate:Show()
end

-- Sets how a dragged plugin looks: "plate" if a drop makes a new bar, "faint" if it can't be dropped here, or nil.
local function Hang(item, state)
	if item.hung == state then return end
	item.hung = state
	item:SetAlpha(state == "faint" and K.gone or 1)
	Plate(state == "plate" and item or nil)
end

-- Runs every frame during a drag and until the items stop sliding. Returns whether to keep running.
local function Run(line, elapsed)
	local lane = line.lane
	if lane.carried then
		if IsMouseButtonDown("LeftButton") then B.Carry(line) else B.LetGo(line) end
	end
	local moving = lane:Step(elapsed)
	if not moving and line.busy and not lane.carried and not line.aimed then B.Home(line) end
	return moving
end

-- Goes back to the normal layout after a drag. line.gone is the item that left for another bar.
function B.Home(line)
	if not line.busy or line.aimed then return end
	local lane = line.lane
	for _, thing in ipairs(lane.list) do thing.dragged = nil end
	if line.gone then
		line.gone.dragged = nil
		line.gone = nil
	end
	line.busy = nil
	Mark(line)
	Lay(line)
	for _, item in ipairs(line.items) do Lit(item) end
end

-- Returns a line's lane, creating it on first use.
local function Lane(line)
	local lane = line.lane
	if lane then return lane end
	lane = UI.Lane({
		gap = K.gap, put = LanePut, lift = LaneLift, lay = LaneLay, find = LaneFind, land = LaneLand,
		-- Makes Shy.HUD.InHand() true during the drag, so no tooltips open.
		hand = "panel",
		cursor = function() return CursorAt(line) end,
		-- Keeps the plugin inside the bar, unless you dragged it off.
		hold = function(x, w)
			if line.off then return x end
			return math.max(K.inset, math.min(x, Width(line) - K.inset - w))
		end,
		wake = function() line.driver:Wake() end,
		rest = function() B.Home(line) end,
	})
	lane.line, line.lane = line, lane
	line.driver = Shy.Driver(line, "panel: a plugin carried", function(elapsed) return Run(line, elapsed) end)
	return lane
end

-- Opens a gap at the cursor in the `target` line, for something from another bar. `thing` is a dragged item, or a table
-- for a whole dragged bar: { box, item, wide }.
local function Aim(target, thing)
	local lane = Lane(target)
	if not target.aimed then
		if target.busy then return end
		Gather(target, lane)
		target.busy, target.aimed = true, true
		local only = thing.box and Alone(thing.box.line) and thing.item
		target.words = thing.text or (only and only.text) or nil
		if Hugs(target) then
			target.grown = thing.wide + K.gap
			Hug(target, true)
		end
		lane:Set()
		NoDividers(target)
	end
	local x = CursorAt(target)
	if x then lane:Aim(thing.wide, x) end
end
-- Closes the gap and returns the drop position it had. `keep` leaves the UI.Landing outline up.
local function Unaim(target, keep)
	if not target.aimed then return nil end
	target.aimed, target.grown, target.words = nil, nil, nil
	local place = target.lane:Unaim()
	target.driver:Wake()
	local L = UI.Landing
	if L and not keep then L.Off() end
	return place
end

-- For UI.Landing.Over: fades out whatever you drag while it's over a bar it can join, so only the outline shows.
function hand.Fade(frame, fade) fade(frame) end

-- Creates the extra bar `key` with one plugin, its bottom left corner at x, y in UIParent units. Clears what was saved
-- for an earlier bar with that key.
local function Raise(plugin, key, x, y)
	ClaimFor(plugin)
	local db = Mine()
	db.bars[plugin.id] = key
	if type(db.spots) == "table" then db.spots[key] = nil end
	Census()
	local box = B.Extra(key)
	if Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	-- The bar needs its final width before it's placed.
	Tell(box.line)
	Shy.HUD.SetSpot(box, { x = x, y = y })
	ns.Apply()
	B.Show(box.line, plugin.id)
end

-- Drags a whole extra bar by its only plugin. x, y: the point to keep under the cursor, in screen pixels. Returns false
-- if the HUD refuses the drag. hand.Lines makes the bar snap and show where it would dock during the drag. Without it,
-- the bar would dock on release with no warning.
function hand.Lines() return true end
function B.Hand(line, item, x, y)
	item.dragged = true
	UI.TipHide(item)
	if not Shy.HUD.TakeUp(line.box, x, y, hand.Lines) then
		item.dragged = nil
		return false
	end
	hand.item = item
	-- Shows its name if it has no text, so you're not dragging an empty bar.
	Tell(line, item.plugin.id)
	return true
end

-- Runs when that drag ends.
local function Landed(item)
	item.dragged = nil
	if item.line then B.Show(item.line, item.plugin.id) end
end

-- Runs every frame while a plugin is dragged.
function B.Carry(line)
	local lane = line.lane
	local item = lane.carried
	local off, target = Where(line)
	if off and Alone(line) then
		-- An extra bar with one plugin moves as a whole. Stop this drag and start one for the bar.
		if line.target then
			Unaim(line.target)
			line.target = nil
		end
		line.off = nil
		Hang(item)
		lane:Cancel()
		lane:Snap()
		B.Home(line)
		local s = line:GetEffectiveScale()
		local l, b, t = line:GetLeft() or 0, line:GetBottom() or 0, line:GetTop() or 0
		B.Hand(line, item, (l + (item.x or 0) + (item.wide or 0) / 2) * s, (b + t) / 2 * s)
		return
	end
	line.off = off
	if target ~= line.target then
		if line.target then Unaim(line.target) end
		line.target = target
	end
	if target then Aim(target, item) end
	local state
	if off and target then
		state = not target.aimed and "faint" or nil
	elseif off then
		state = B.Slot() and "plate" or "faint"
	end
	Hang(item, state)
	local L = UI.Landing
	if L then L.Over(item, off and target and target.aimed and target or nil, hand.Fade) end
end

-- Drops the dragged plugin. If it needs a new bar and all of them are used, it goes back where it came from.
function B.LetGo(line)
	local lane = line.lane
	local item = lane.carried
	local target, off = line.target, line.off
	line.target, line.off = nil, nil
	Hang(item)
	if not off then
		lane:Drop()
		return
	end
	local plugin = item.plugin
	local place = target and Unaim(target)
	if place then B.Took(target) end
	local key, x, y
	if not target then
		key = B.Slot()
		if key then
			local s, ui = line:GetEffectiveScale(), UIParent:GetEffectiveScale()
			local _, cy = GetCursorPosition()
			x, y = ((line:GetLeft() or 0) + (item.x or 0)) * s / ui - K.inset, cy / ui - K.tall / 2
		else
			T:Print(B.FULL)
		end
	end
	if not (place or key) then
		lane:Cancel()
		return
	end
	lane:Cancel(true)
	for i, thing in ipairs(lane.list) do
		if thing == item then
			table.remove(lane.list, i)
			break
		end
	end
	lane:Lay()
	-- item.dragged stays set until B.Home, so letting go doesn't count as a click.
	line.gone, item.stoodAt = item, nil
	Away(item)
	if place then
		ClaimFor(plugin)
		Claim(target)
		Assign(plugin, target)
		B.Seat(target, plugin, SIDES[math.floor(place / 100)], place % 100)
		ns.Apply()
		B.Show(target, plugin.id)
	else
		Raise(plugin, key, x, y)
	end
end

-- Cancels any drag on a line. Used when it hides.
function B.Settle(line)
	local lane = line.lane
	if not lane or not line.busy then return end
	if line.target then
		Unaim(line.target)
		line.target = nil
	end
	if lane.carried then Hang(lane.carried) end
	if line.aimed then
		line.aimed, line.grown = nil, nil
		lane:Unaim()
	end
	line.off = nil
	lane:Snap()
	B.Home(line)
end

-- Closes a gap without the slide, because the dropped plugin fills it.
function B.Took(line)
	local lane = line.lane
	if not (lane and line.busy) or line.aimed or lane.carried then return end
	lane:Snap()
	B.Home(line)
end

-- Returns the group and index at an x offset on a line. nil during a drag.
local function Aimed(line, x)
	if not UI.Lane or line.busy then return nil end
	local lane = Lane(line)
	Gather(line, lane)
	local place = LaneFind(lane, x, 0)
	wipe(lane.list)
	if not place then return nil end
	return SIDES[math.floor(place / 100)], place % 100
end

-- Turns a plugin on or off from a bar's menu. Turning it on moves it to that bar. `x`: where on the line the menu was
-- opened, and so where to put the plugin.
function B.Pick(line, plugin, on, x)
	Claim(line)
	ClaimFor(plugin)
	if on then Assign(plugin, line) end
	if on and x then
		local side, nth = Aimed(line, x)
		if side then B.Seat(line, plugin, side, nth) end
	end
	if Db().plugins[plugin.id] ~= on then Put("plugins." .. plugin.id, on) else ns.Apply() end
	if on then B.Show(line, plugin.id) end
end

-- Highlights a plugin you just added or moved. If it has nothing to show, its name shows for K.shown seconds.
function B.Show(line, id)
	if not line.byId then Fill(line) end
	local item = line.byId[id]
	if not item then return end
	local till = GetTime() + K.shown
	item.shownTill, item.flash = till, true
	if Heard(line) then Tell(line, id) end
	Lit(item)
	C_Timer.After(K.shown, function()
		if item.shownTill ~= till then return end
		item.shownTill = nil
		if Heard(line) then Tell(line, id) end
	end)
end

-- The tray: the list that opens from "+N", with the plugins that don't fit on the bar. One tray is shared by all bars.
--
-- Its rows are the line's items, reparented while it's open. So they update, click and drag as usual, and dragging one
-- out puts it on the bar. Below them are buttons for getting more room: a second bar or a new one.
local tray = fit.tray
B.tray = tray
B.SECOND, B.NEW = "Second bar", "New bar"

-- Returns the button with index `i` below the rows.
function tray.Foot(i)
	local foot = tray.foot[i]
	if foot then return foot end
	foot = CreateFrame("Button", nil, tray.frame)
	foot.text = UI.Text(foot, "", K.text, false, C.dim)
	foot.text:SetPoint("LEFT")
	foot:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
	foot:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
	foot:SetScript("OnClick", function(self) self.run(self) end)
	tray.foot[i] = foot
	return foot
end

function tray.Make()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("DIALOG")
	UI.Panel(f, { hud = true, mini = true, slim = true, brackets = false, line = false })
	f:EnableMouse(true)
	f:Hide()
	-- GLOBAL_MOUSE_DOWN: a click outside closes it, but not one in a menu opened from it.
	f:SetScript("OnEvent", function()
		if f:IsMouseOver() or (tray.more and tray.more:IsMouseOver()) or UI.MenuOwner() then return end
		tray.Shut()
	end)
	tray.frame, tray.foot = f, {}
	return f
end

-- Sets up the buttons and returns how many there are.
function tray.Ways(line)
	local n = 0
	local function Add(text, run)
		n = n + 1
		local foot = tray.Foot(n)
		foot.text:SetText(text)
		foot.run = run
		foot.wide = math.ceil(foot.text:GetStringWidth())
		foot:Show()
	end
	if B.Pairs() and Db().second == false and not line.extra then
		Add(B.SECOND, function()
			tray.Shut()
			Put("second", true)
		end)
	end
	if B.Slot() then
		Add(B.NEW, function(self) UI.DropMenu(self, function(root) B.NewRows(root, line) end) end)
	end
	for i = n + 1, #tray.foot do tray.foot[i]:Hide() end
	return n
end

-- Places the rows and buttons, and sizes the tray to them.
function tray.Lay()
	local line, f = tray.line, tray.frame
	local pad, wide, n = K.trayPad, 0, 0
	for _, item in ipairs(line.cut) do
		if item.inTray then
			n = n + 1
			if item.trayAt ~= n or item.trayW ~= item.wide then
				item.trayAt, item.trayW = n, item.wide
				item:ClearAllPoints()
				item:SetPoint("TOPLEFT", f, "TOPLEFT", pad + K.lead, -(pad + (n - 1) * K.tall))
				item:SetSize(item.wide or 0, K.tall)
				Seat(item)
			end
			wide = math.max(wide, item.wide or 0)
		end
	end
	local y = pad + n * K.tall
	for i = 1, tray.ways do
		local foot = tray.foot[i]
		foot:ClearAllPoints()
		foot:SetPoint("TOPLEFT", f, "TOPLEFT", pad + K.lead, -(y + (i - 1) * K.trayFoot))
		foot:SetSize(foot.wide, K.trayFoot)
		wide = math.max(wide, foot.wide)
	end
	f:SetSize(wide + 2 * (pad + K.lead), y + tray.ways * K.trayFoot + pad)
end

function tray.Open(line, more)
	local f = tray.frame or tray.Make()
	tray.line, tray.more = line, more
	more.open = true
	UI.Ink(more.text, C.hot)
	UI.Tint(more.pic, C.hot)
	for _, item in ipairs(line.cut) do
		item.inTray, item.trayAt, item.stoodAt = true, nil, nil
		item:SetParent(f)
		item.up = true
		Say(line, item)
		item:Show()
	end
	tray.ways = tray.Ways(line)
	tray.Lay()
	-- Opens upward, or downward in the top half of the screen.
	local _, y = more:GetCenter()
	local low = y and y * more:GetEffectiveScale() > UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
	f:ClearAllPoints()
	if low then
		f:SetPoint("TOPRIGHT", more, "BOTTOMRIGHT", K.inset, -K.seam)
	else
		f:SetPoint("BOTTOMRIGHT", more, "TOPRIGHT", K.inset, K.seam)
	end
	more.pic:SetRotation(low and math.pi or 0)
	f:Show()
	f:RegisterEvent("GLOBAL_MOUSE_DOWN")
end

function tray.Shut()
	local line, more, f = tray.line, tray.more, tray.frame
	if not line then return end
	tray.line, tray.more = nil, nil
	f:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	for _, item in ipairs(line.items) do
		if item.inTray then
			item.inTray, item.trayAt, item.stoodAt = nil, nil, nil
			item:SetParent(line)
			Away(item)
		end
	end
	if more then
		more.open = nil
		more.pic:SetRotation(0)
		if not more:IsMouseOver() then
			UI.Ink(more.text, C.dim)
			UI.Tint(more.pic, C.dim)
		end
	end
	f:Hide()
end

-- Opens or closes a line's tray, when you click its "+N".
function B.Rest(line, more)
	local open = tray.line
	tray.Shut()
	if open == line or not line.cut or #line.cut == 0 then return end
	tray.Open(line, more)
end

-- Moves an item from the tray back to the bar as you start dragging it. `keep` makes it the last to be hidden again, so
-- another plugin takes its place in the tray.
function tray.Out(item)
	local line = item.line
	tray.Shut()
	local of = Spots(line, true)
	local id = item.plugin.id
	local spot = of[id]
	if not spot then
		spot = { side = Side(line, item.plugin), n = K.last }
		of[id] = spot
	end
	spot.keep = true
	Lay(line)
end

-- The mouse went down on a plugin. UI.Pull decides if it's a click or a drag, and a drag runs B.Lifted.
function B.Press(line, item)
	-- The bar may still be gliding into place. This keeps the drag at the point you pressed.
	local box = line:GetParent()
	if box and box.shyPanel and Shy.HUD.GlidePress then Shy.HUD.GlidePress(box) end
	UI.Pull.Down(item)
end

-- The press became a drag. x, y: where it started, in screen pixels.
function B.Lifted(item, x, y)
	local line = item.line
	if not line then return end
	UI.TipHide(item)
	Ink(item, item.color or C.text)
	if item.inTray then B.tray.Out(item) end
	if UI.Lane and CursorAt(line) then B.Lift(line, item, x, y) end
end

-- Starts dragging a plugin. If the HUD is locked, flashes the bar's padlock instead.
function B.Lift(line, item, x, y)
	if Shy.HUD.Holding() then
		local box = line:GetParent()
		if box.shyPanel and Shy.HUD.OnLocked then Shy.HUD.OnLocked(box) end
		return
	end
	if line.busy or not item.up then return end
	-- An extra bar with one plugin moves as a whole.
	if Alone(line) and B.Hand(line, item, x, y) then return end
	local lane = Lane(line)
	Gather(line, lane)
	line.busy = true
	lane:Set()
	-- How far from the item's left edge you grabbed it.
	local grab = math.max(0, math.min((CursorAt(line) or item.x) - item.x, item.w))
	if not lane:Lift(item, grab) then
		line.busy = nil
		return
	end
	item.dragged = true
	UI.TipHide(item)
	NoDividers(line)
end

---------------------------------------------------------------------------
-- Splitting off and merging extra bars
---------------------------------------------------------------------------

-- Opens a bar's panel in Edit Mode, on the next frame.
local function Focus(box)
	local panel = Shy.HUD.Panel
	if not (box and panel and panel.Open and Shy.HUD.IsUnlocked()) then return end
	C_Timer.After(0, function()
		if box:IsShown() then panel.Open(box) end
	end)
end

-- Moves a plugin from `line` to a new extra bar next to it, docked to the same thing if `line` is docked. Returns the
-- new bar's piece, or nil if all the extra bars are in use.
function B.Own(line, plugin)
	local key = B.Slot()
	if not key then
		T:Print(B.FULL)
		return nil
	end
	local hud = Shy.HUD
	local host = line.box and hud.HostOf(line.box) or nil
	local side = host and hud.Docked(line.box)
	local s, ui = line:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local l, b, t = line:GetLeft() or 0, line:GetBottom() or 0, line:GetTop() or 0
	local item = line.byId and line.byId[plugin.id]
	local x = (item and item.up and item:GetLeft() or l + K.inset) * s / ui - K.inset
	-- In the bottom half of the screen it goes above, otherwise below.
	local low = (b + t) / 2 * s / ui < UIParent:GetHeight() / 2
	Raise(plugin, key, x, low and t * s / ui + K.seam or b * s / ui - K.seam - K.tall)
	local box = boxes[key]
	if box and host and (side == "TOP" or side == "BOTTOM") and not hud.Refused(box, host) then hud.DockTo(box, host, side) end
	return box
end

-- Moves everything on the extra bar `from` to the bar `to`. `side` and `nth` are the position. Without them the plugins
-- go at the end of an extra bar, or to their default positions on a main bar.
local joined = {}
function B.Join(from, to, side, nth)
	if from == to or not from.extra then return end
	if not from.byId then Fill(from) end
	wipe(joined)
	Groups(from)
	for _, list in ipairs(sides) do
		for _, item in ipairs(list) do joined[#joined + 1] = item.plugin end
	end
	-- Groups leaves out plugins with nothing to show right now. Those move too.
	for _, item in ipairs(from.items) do
		local plugin = item.plugin
		if not item.wide and On(plugin) and Holds(from, plugin) then joined[#joined + 1] = plugin end
	end
	if #joined == 0 then return end
	Claim(to)
	for _, plugin in ipairs(joined) do Assign(plugin, to) end
	if not side and to.extra then side, nth = "left", K.last end
	if side then SeatAll(to, joined, side, nth) end
	local was = Shy.HUD.PanelWanted and Shy.HUD.PanelWanted()
	ns.Apply()
	for _, plugin in ipairs(joined) do B.Show(to, plugin.id) end
	if was and was == from.box then Focus(to.box) end
end

-- Sort order for B.Others: main bars first, then the extra ones.
local function Rank(line)
	local half = line.half
	return EXTRA[half] and 2 + EXTRA[half] or half == "left" and 1 or half == "right" and 2 or 0
end
-- Returns the lines of the other bars in use.
function B.Others(line)
	local out = {}
	for other in pairs(lines) do
		if other ~= line and Used(other) then out[#out + 1] = other end
	end
	table.sort(out, function(a, b) return Rank(a) < Rank(b) end)
	return out
end

-- Fills the "Join with" menu.
function B.Joins(root, line)
	for _, other in ipairs(B.Others(line)) do
		root:CreateButton(B.Name(other), function() B.Join(line, other) end)
	end
end

local MAIN = { "right", "left" }

-- Moves the main bars back to their default position, size and dock. Extra bars stay where they are.
function B.Rehome()
	for _, which in ipairs(MAIN) do
		local box = boxes[which]
		if box and Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	end
	-- `loose`: you moved the bar out of ShyXP's row. This puts it back.
	local own = ns.Sets.Own()
	if own then own.loose = nil end
end

-- Changes db.place. Picking the current one again still moves the bars back.
function B.SetPlace(value)
	B.Rehome()
	if T.db.place ~= value then Put("place", value) else ns.Apply() end
end

-- Runs after the "Where they go" setting changes.
function B.Placed()
	B.Rehome()
	ns.Apply()
end

-- Whether there's anything for "Reset the bars" to undo.
function B.Changed()
	for _, which in ipairs(MAIN) do
		local box = boxes[which]
		if box and Shy.HUD.IsChanged(box) then return true end
	end
	return ns.Sets.Own() ~= nil
end

-- "Reset the bars": puts this layout back on its newest set, which removes its extra bars. Keeps db.place and the bars
-- of other layouts.
function B.Back()
	ns.Sets.Reset()
	B.Rehome()
	ns.Apply()
end

-- Runs every frame while the HUD drags an extra bar. After the cursor has been on another bar for K.rest seconds, that
-- bar (hand.target) opens a gap, and a drop joins the two. The wait keeps bars you only pass over from opening. Next to
-- a bar, the HUD docks as usual.
local function Held()
	local box = hand.box
	if not box then return false end
	if not Shy.HUD.IsDragging(box) then
		-- SHY_HUD_MOVED doesn't fire if the bar ended up where it was.
		B.Unhand()
		return false
	end
	local over = Over(box.line, 0)
	if over ~= hand.over then
		hand.over, hand.since = over, GetTime()
		if hand.target then
			Unaim(hand.target)
			hand.target = nil
		end
	end
	if over and not hand.target and GetTime() - hand.since >= K.rest then hand.target = over end
	if hand.target then Aim(hand.target, hand) end
	local L = UI.Landing
	if L then L.Over(box, hand.target and hand.target.aimed and hand.target or nil, hand.Fade) end
	return true
end

-- Ends a bar drag that isn't a drop.
function B.Unhand()
	if hand.target then Unaim(hand.target) end
	local item = hand.item
	hand.box, hand.target, hand.item, hand.over = nil, nil, nil, nil
	-- item.dragged stays set for one more frame, so letting go doesn't count as a click.
	if item then
		C_Timer.After(0, function() Landed(item) end)
	end
end

-- Joins a dropped extra bar with the bar that has a gap open for it. Without one, the HUD has already placed it. Waits
-- a frame, so the HUD is done with the drop before the piece goes away.
local function Dropped(box)
	local from, to, item = box.line, hand.target, hand.item
	hand.box, hand.target, hand.item, hand.over = nil, nil, nil, nil
	C_Timer.After(0, function()
		local place = to and Unaim(to, true)
		if place and Used(to) then
			B.Took(to)
			if item then item.dragged = nil end
			B.Join(from, to, SIDES[math.floor(place / 100)], place % 100)
		elseif item then
			Landed(item)
		end
		local L = UI.Landing
		if L then L.Off() end
	end)
end

-- Creates a line. `half` says which bar it is (see the top of the file). It starts hidden, and its items are created
-- when it first shows.
function B.Create(parent, half)
	local line = CreateFrame("Frame", nil, parent)
	line.half, line.items = half, {}
	-- In ShyXP's row there's no HUD piece to open the menu.
	if not parent.shyPanel then
		line:EnableMouse(true)
		line:SetScript("OnMouseUp", function(self, button)
			if button == "RightButton" then B.Menu(self, self) end
		end)
	end
	line:SetScript("OnSizeChanged", Lay)
	line:SetScript("OnShow", function(self)
		if self:IsVisible() then Tell(self) end
		B.Watch()
	end)
	line:SetScript("OnHide", function(self)
		if B.tray.line == self then B.tray.Shut() end
		B.Settle(self)
		B.Watch()
	end)
	line:Hide()
	lines[line] = true
	return line
end

-- Turns the once a second updates (SHY_PULSE) on if a visible plugin needs them, and off if none does.
function B.Watch()
	local want = false
	for line in pairs(lines) do
		if Heard(line) then
			for _, item in ipairs(line.items) do
				local plugin = item.plugin
				if Shows(line, plugin) and Panel.Call(plugin, "pulse") then want = true end
			end
		end
	end
	Facts.Watch(B, want)
end

-- Runs once a second while a visible plugin has `pulse`. Refreshes the ones that have no fact, like timers and
-- coordinates. SHY_FACT refreshes the others.
local pulsed = {}
function B.Pulse()
	local want = false
	for line in pairs(lines) do
		if Heard(line) then
			local n = 0
			for _, item in ipairs(line.items) do
				local plugin = item.plugin
				if Shows(line, plugin) and Panel.Call(plugin, "pulse") then
					want = true
					if not plugin.fact then
						n = n + 1
						pulsed[n] = plugin.id
					end
				end
			end
			for i = 1, n do
				Tell(line, pulsed[i])
				pulsed[i] = nil
			end
		end
	end
	Facts.Watch(B, want)
end

-- The value of a plugin's settings row: whether it shows on its bar. If no bar has it, whether it's turned on.
function B.Showing(plugin)
	if Panel.Fits(plugin) then
		for line in pairs(lines) do
			if Used(line) and Holds(line, plugin) then return Shows(line, plugin) end
		end
	end
	local db = Db()
	local saved = db.plugins[plugin.id]
	if saved == nil then return Named(db, plugin) end
	return saved == true
end
-- The default of that row. On a bar that picks its plugins, it's whether this one was picked.
function B.Default(plugin)
	for line in pairs(lines) do
		if Used(line) and Holds(line, plugin) and line.picks then return line.picks[plugin.id] ~= nil end
	end
	local S = ns.Sets
	return Named(S.Defaults(S.key, S.Rev(), S.place), plugin)
end
-- Updates the bars that waited to pick their plugins again (see Fit).
function B.Due()
	if fit.Waits() then return end
	for line in pairs(lines) do
		if line.due and Heard(line) then Tell(line) end
	end
end

-- Updates every visible bar. `id` as in Tell.
function B.Refresh(id)
	for line in pairs(lines) do
		if Heard(line) then Tell(line, id) end
	end
end

---------------------------------------------------------------------------
-- HUD pieces and menus
---------------------------------------------------------------------------

-- The choices for "Where they go".
B.PLACES = {
	{ value = "auto", text = "Wherever fits" },
	{ value = "own", text = "Under the map" },
	{ value = "split", text = "Under chat and the meter" },
	{ value = "under", text = "Under your action bars" },
	{ value = "top", text = "Top of the screen" },
	{ value = "foot", text = "Bottom of the screen" },
	{ value = "off", text = "Hidden" },
}

-- The pieces a bar can dock to. Each of these functions returns nil if its piece isn't available.
local function Adopted(frame)
	return frame and Shy.HUD.Adopted(frame) or nil
end

-- Only if ShyDock places the meter. It doesn't have to be visible: a meter that only shows in combat keeps its bar.
local function Meter()
	local meter = _G.DamageMeter
	if not (meter and (Shy.Console.Active() or Shy.Console.MeterHomed())) then return nil end
	if not Shy.HUD.Docks.MeterOn() then return nil end
	return Adopted(meter)
end

local function Map() return Adopted(MinimapCluster) end
local function Chat() return Adopted(ChatFrame1) end
-- ShyChat's second chat window.
local function SecondChat()
	local box = Shy.Console.Active() and Shy.HUD.Find("shychat.second") or nil
	return box and box:IsShown() and box or nil
end
-- Where the first bar docks when the bars are split. nil if there's no room under any of them: it's in the bottom right
-- corner then, where the meter would be.
local function Stats()
	local host = SecondChat() or Meter()
	if host or Shy.Console.MapMiddle() then return host end
	return Map()
end

local function Top() return Shy.HUD.ScreenEdge and Shy.HUD.ScreenEdge("top") or nil end
local function Foot() return Shy.HUD.ScreenEdge and Shy.HUD.ScreenEdge("foot") or nil end

-- The choices for "Dock this bar". `short` is shown next to that entry in the menu.
B.DOCKS = {
	{ key = "top", text = "Top of the screen", short = "Top", host = Top },
	{ key = "foot", text = "Bottom of the screen", short = "Bottom", host = Foot },
	{ key = "map", text = "Under the map", short = "Map", host = Map },
	{ key = "chat", text = "Under chat", short = "Chat", host = Chat },
	{ key = "second", text = "Under your second chat", short = "Second chat", host = SecondChat },
	{ key = "meter", text = "Under the damage meter", short = "Meter", host = Meter },
}
-- Returns the piece for a B.DOCKS key.
function B.Host(key)
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then return dock.host() end
	end
	return nil
end
-- Returns the B.DOCKS key of what a bar is docked to, or nil if it's something else or nothing. Docked above counts too:
-- the HUD puts a bar there when there's no room below.
function B.DockedTo(box)
	local host, side = Shy.HUD.HostOf(box), Shy.HUD.Docked(box)
	if not host or side == "LEFT" or side == "RIGHT" then return nil end
	for _, dock in ipairs(B.DOCKS) do
		if dock.host() == host then return dock.key end
	end
	return nil
end
-- Docks a bar to a B.DOCKS key, or undocks it if `key` is nil. Returns whether it worked.
function B.DockUnder(box, key)
	Mine()   -- this counts as changing the bars, so the layout gets a saved copy
	if not key then
		Shy.HUD.Dock(box, false)
		return true
	end
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then
			local host = dock.host()
			local done, why = false, "that isn't on your screen"
			if host then done, why = Shy.HUD.DockTo(box, host, "BOTTOM") end
			if not done then T:Print("That bar can't go there: " .. tostring(why) .. ".") end
			return done
		end
	end
	return false
end
-- Returns where a bar is docked, as text for the menu.
function B.DockSays(box)
	local key = B.DockedTo(box)
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then return dock.short end
	end
	local host = Shy.HUD.HostOf(box)
	local title = host and host.title
	if type(title) == "function" then title = title() end
	return host and (type(title) == "string" and title or "Docked") or "Not docked"
end
-- Fills the "Dock this bar" menu.
function B.DockRows(root, box)
	if root.SetValue then root:SetValue(function() return B.DockSays(box) end) end
	for _, dock in ipairs(B.DOCKS) do
		local host = dock.host()
		if host and not Shy.HUD.Refused(box, host) then
			root:CreateRadio(dock.text, function() return B.DockedTo(box) == dock.key end, function() B.DockUnder(box, dock.key) end)
		end
	end
	root:CreateRadio("Not docked", function() return Shy.HUD.HostOf(box) == nil end, function() B.DockUnder(box, nil) end)
end

---------------------------------------------------------------------------
-- Colors, background, new bars
---------------------------------------------------------------------------

-- Reads every item's tone from the settings again, and recolors the ones that changed.
function B.Tones()
	for line in pairs(lines) do
		if line.byId then
			for _, item in ipairs(line.items) do
				local tone = ToneOf(line, item.plugin)
				if tone ~= item.tone then
					item.tone = tone
					Paint(item)
				end
			end
		end
	end
end
function B.BarTone(line)
	local saved = Db().tones and Db().tones[Key(line)]
	return TONE[saved] and saved or "color"
end
function B.SetBarTone(line, value)
	local db = Mine()
	db.tones = db.tones or {}
	db.tones[Key(line)] = TONE[value] and value or nil
	B.Tones()
end
-- nil: same as its bar.
function B.PluginTone(plugin)
	local saved = Db().tone and Db().tone[plugin.id]
	return (saved == "color" or TONE[saved]) and saved or nil
end
function B.SetPluginTone(plugin, value)
	local db = Mine()
	db.tone = db.tone or {}
	db.tone[plugin.id] = (value == "color" or TONE[value]) and value or nil
	B.Tones()
end

-- Returns a bar's background opacity, 0 to 100. nil if it follows the Background setting.
function B.Glass(line)
	local saved = Db().glass and Db().glass[Key(line)]
	return type(saved) == "number" and saved or nil
end
-- Applies the backgrounds. Text gets an outline on a bar that's too see-through to read it otherwise.
function B.Grounds()
	for line in pairs(lines) do
		local box = line.box
		if box and UI.SetGlass then
			UI.SetGlass(box, B.Glass(line))
			local thin = UI.GlassThin(box)
			if thin ~= (line.thin or false) then
				line.thin = thin or nil
				-- The outline changes the text's width, so everything is measured again.
				local outline = thin and "OUTLINE" or ""
				if line.measure then line.measure:SetFont((GameFontHighlight:GetFont()), K.text, outline) end
				line.fitW = nil
				for _, item in ipairs(line.items) do
					item.sampled, item.long = nil, nil
					if (item.thin or false) ~= thin then
						item.thin = thin or nil
						item.text:SetFont((GameFontHighlight:GetFont()), K.text, outline)
						item.said = nil
					end
				end
				if line.byId and Heard(line) then Tell(line) end
			end
		end
	end
end
function B.SetGlass(line, percent)
	local db = Mine()
	db.glass = db.glass or {}
	db.glass[Key(line)] = type(percent) == "number" and math.max(0, math.min(100, percent)) or nil
	B.Grounds()
end
-- The "Background" menu of a bar.
B.GLASS = { step = 5, clear = "Clear", same = "Default" }
local function GlassSays(value)
	if value <= 0 then return B.GLASS.clear end
	return ("%d%%"):format(value)
end
function B.GlassRows(root, line)
	local function Now()
		return B.Glass(line) or math.floor(Shy.Theme.Strength() * 100 + 0.5)
	end
	if root.SetValue then
		root:SetValue(function() return B.Glass(line) and GlassSays(B.Glass(line)) or B.GLASS.same end)
	end
	root:CreateSlider("Opacity", 0, 100, B.GLASS.step, Now, function(value) B.SetGlass(line, value) end, { format = GlassSays })
	root:CreateCheckbox("Same as the rest", function() return B.Glass(line) == nil end,
		function() B.SetGlass(line, B.Glass(line) == nil and Now() or nil) end)
end

-- Creates an extra bar next to `line` with `plugin` on it, turning the plugin on if needed. Returns the new bar's piece,
-- or nil if all the extra bars are in use.
function B.Fresh(line, plugin)
	if not B.Slot() then
		T:Print(B.FULL)
		return nil
	end
	ClaimFor(plugin)
	if not On(plugin) then Mine().plugins[plugin.id] = true end
	return B.Own(line, plugin)
end
-- How many extra bars are in use.
function B.Extras()
	local n = 0
	for i = 1, K.extras do
		if live[KEYS[i]] then n = n + 1 end
	end
	return n
end
-- Returns the first bar's line, or the one in ShyXP's row if that's used instead. nil while the addon is off.
function B.Lead()
	local right = boxes.right
	if right and Used(right.line) then return right.line end
	for line in pairs(lines) do
		if not line.half and Used(line) then return line end
	end
	return nil
end
-- Fills the "New bar" menu. `line` is the bar the new one goes next to, by default the first bar.
function B.NewRows(root, line)
	line = line or B.Lead()
	if not line then return end
	if not B.Slot() then
		root:CreateButton(B.FULL):SetEnabled(false)
		return
	end
	root:CreateSection("Start it with")
	for _, plugin in ipairs(Panel.List()) do
		if Panel.Fits(plugin) then
			local row = root:CreateButton(plugin.label or plugin.id, function() B.Fresh(line, plugin) end)
			row:SetIcon(B.Pictured(plugin))
			row:SetTooltip(function() return B.About(plugin, line) end)
		end
	end
end
-- Adds the menu rows about a bar itself. Also used by the "This bar" button in Edit Mode.
function B.BarRows(root, line)
	if line.box then
		B.GlassRows(root:CreateButton("Background"), line)
		B.DockRows(root:CreateButton("Dock this bar"), line.box)
	end
	local new = root:CreateButton("New bar")
	new:SetColumns(2)
	new:SetLater(function(entry) B.NewRows(entry, line) end)
	if line.extra then
		if #B.Others(line) > 0 then B.Joins(root:CreateButton("Join with"), line) end
	elseif Pairs() then
		root:CreateCheckbox("Second bar", Second, function() Put("second", not Second()) end)
	end
end

-- The headings in the "Show" list. A plugin's `group` is one of these keys, or else it's listed under "More".
B.GROUPS = {
	{ key = "people", text = "People" },
	{ key = "character", text = "Character" },
	{ key = "goods", text = "Items and gold" },
	{ key = "world", text = "World" },
	{ key = "system", text = "Game" },
	{ key = "more", text = "More" },
}
local GROUP = {}
for _, group in ipairs(B.GROUPS) do GROUP[group.key] = group end

-- Returns the other line that shows a plugin, or nil.
local function Elsewhere(line, plugin)
	if Holds(line, plugin) then return nil end
	for other in pairs(lines) do
		if other ~= line and Used(other) and Shows(other, plugin) then return other end
	end
	return nil
end

-- Returns how many plugins a line shows, and how many this character could have.
local function Shown(line)
	local here, all = 0, 0
	for _, item in ipairs(line.items) do
		local plugin = item.plugin
		if Panel.Fits(plugin) then
			all = all + 1
			if Shows(line, plugin) then here = here + 1 end
		end
	end
	return here, all
end

-- Returns a plugin's icon or glyph for a menu entry, or nil. `whole`: for a menu's title, which crops the icon itself and
-- gets the glyph in the brighter text color.
function B.Pictured(plugin, whole)
	local icon = Panel.Call(plugin, "icon")
	if type(icon) == "string" or type(icon) == "number" then
		if whole then return icon end
		return { icon, coords = UI.ICON_TRIM }
	end
	-- plugin.mark is a glyph for menus only.
	local glyph = Panel.Call(plugin, "glyph")
	if type(glyph) ~= "string" then glyph = plugin.mark end
	if type(glyph) == "string" then return { hover = glyph, whole and C.text or C.dim } end
	return nil
end

-- Returns a plugin's text for a menu, or nil if it's empty or secret.
function B.Saying(plugin)
	local text = Panel.Call(plugin, "say")
	if issecretvalue(text) or text == nil then return nil end
	text = tostring(text)
	return text ~= "" and text or nil
end

-- Draws a plugin as it would look on `line`, for its tooltip. `frame` is the tooltip's preview frame. Runs repeatedly
-- while the tooltip shows, to keep the text current.
function B.Sample(frame, plugin, line)
	local item = frame.item
	if not item then
		local ground = CreateFrame("Frame", nil, frame)
		UI.Panel(ground, B.GROUND)
		ground:SetPoint("LEFT")
		item = CreateFrame("Frame", nil, ground)
		B.Face(item, line, plugin)
		item:SetPoint("LEFT", ground, "LEFT", K.inset, 0)
		frame.ground, frame.item = ground, item
	end
	local text, color = Panel.Call(plugin, "say")
	if text == nil or issecretvalue(text) then text, color = plugin.label or plugin.id, C.dim end
	local _, said, lead = B.Draw(item, text, color)
	local tone = ToneOf(line, plugin)
	if item.tone ~= tone then
		item.tone = tone
		Paint(item)
	end
	local wide = said and math.ceil((lead or 0) + item.text:GetStringWidth()) or 0
	if frame.wide ~= wide then
		frame.wide = wide
		item:SetSize(wide, K.tall)
		frame.ground:SetSize(wide + 2 * K.inset, K.tall)
	end
end

-- Returns a plugin's tooltip for the "Show" and "New bar" lists. `where`: an optional last line.
function B.About(plugin, line, where)
	local body = { { sample = { key = plugin.id .. ":" .. tostring(line.half), tall = K.tall, live = true,
		set = function(frame) B.Sample(frame, plugin, line) end } } }
	if plugin.desc and plugin.desc ~= "" then body[#body + 1] = { text = plugin.desc } end
	if where then body[#body + 1] = { text = where, color = C.dim } end
	return { card = true, about = plugin, body = body }
end

-- Returns a short name for a bar: "main", "second", "extra 2".
function B.Short(line)
	local half = line.half
	if EXTRA[half] then return ("extra %d"):format(EXTRA[half]) end
	return half == "left" and "second" or "main"
end

-- Fills the "Show" list. Checking a plugin that's on another bar moves it here, so its row names that bar. `aim`: where
-- on the bar to put a plugin you check.
function B.Shows(root, line, aim)
	local by = {}
	for _, item in ipairs(line.items) do
		local plugin = item.plugin
		if Panel.Fits(plugin) then
			local key = GROUP[plugin.group] and plugin.group or "more"
			by[key] = by[key] or {}
			table.insert(by[key], plugin)
		end
	end
	for _, group in ipairs(B.GROUPS) do
		if by[group.key] then root:CreateSection(group.text) end
		for _, plugin in ipairs(by[group.key] or {}) do
			local function Here() return Shows(line, plugin) end
			local entry = root:CreateCheckbox(plugin.label or plugin.id, Here, function() B.Pick(line, plugin, not Here(), aim) end)
			entry:SetIcon(B.Pictured(plugin))
			entry:SetDetail(function()
				local other = Elsewhere(line, plugin)
				return other and B.Short(other) or nil
			end)
			entry:SetTooltip(function()
				local other = Elsewhere(line, plugin)
				return B.About(plugin, line, other and ("It's on the %s. Tick it to move it here."):format(B.Name(other):lower()))
			end)
		end
	end
end

-- Moves a plugin to another bar: at the end of an extra bar, or at its default position on a main bar.
function B.Move(plugin, to)
	ClaimFor(plugin)
	Claim(to)
	Assign(plugin, to)
	if to.extra then B.Seat(to, plugin, "left", K.last) end
	ns.Apply()
	B.Show(to, plugin.id)
end

-- Adds the "Colors" menu, for a plugin if one is given, else for the whole bar.
B.AS_BAR = "Same as bar"
function B.ToneRows(root, line, plugin)
	local function Now()
		if plugin then return B.PluginTone(plugin) end
		return B.BarTone(line)
	end
	local colors = root:CreateButton("Colors")
	colors:SetValue(function()
		local now = Now()
		for _, tone in ipairs(B.TONES) do
			if tone.value == now then return tone.text end
		end
		return B.AS_BAR
	end)
	if plugin then
		colors:CreateRadio(B.AS_BAR, function() return Now() == nil end, function() B.SetPluginTone(plugin, nil) end)
	end
	for _, tone in ipairs(B.TONES) do
		colors:CreateRadio(tone.text, function() return Now() == tone.value end, function()
			if plugin then B.SetPluginTone(plugin, tone.value) else B.SetBarTone(line, tone.value) end
		end)
	end
end

-- Adds a plugin's rows to its menu: its actions, then the rows every plugin has. An action with `slider` is a slider, one
-- with `on` a checkbox, and the rest are buttons.
local function PluginRows(root, line, plugin, owner)
	local main = false
	for _, action in ipairs(Panel.Actions(plugin)) do
		local slider = action.slider
		if slider then
			root:CreateSlider(action.text, slider.min, slider.max, slider.step, slider.get, slider.set, slider)
		elseif action.on then
			root:CreateCheckbox(action.text, action.on, function() Act(action, owner) end)
		else
			local entry = root:CreateButton(action.text, function() Act(action, owner) end)
			-- `secure` clicks the game's button. action.click is only the fallback for combat.
			local attrs = action.secure and Shy.GameClick and Shy.GameClick.Attrs(action.secure)
			if attrs then entry:SetSecure(attrs) end
			if not main then
				main = true
				entry:SetPrimary()
			end
		end
	end
	root:CreateDivider()
	B.ToneRows(root, line, plugin)
	local others = B.Others(line)
	local own = not Alone(line) and B.Slot() ~= nil
	if #others > 0 or own then
		local move = root:CreateButton("Move to")
		for _, other in ipairs(others) do
			move:CreateButton(B.Name(other), function() B.Move(plugin, other) end)
		end
		if own then move:CreateButton("A new bar", function() B.Own(line, plugin) end) end
	end
	root:CreateButton("Hide it", function() B.Pick(line, plugin, false) end)
end

-- Fills the right-click menu of a plugin, or of the bar if `plugin` is nil. A bar's title comes from the caller: B.Menu,
-- or the HUD if the bar has a piece.
function B.Write(root, line, plugin, owner)
	Fill(line)
	if plugin then
		local title = root:CreateTitle(plugin.label or plugin.id)
		title:SetIcon(B.Pictured(plugin, true))
		title:SetValue(function() return B.Saying(plugin) end)
		PluginRows(root, line, plugin, owner)
		root:CreateSection(B.Name(line))
	end
	-- A plugin you check in the menu goes where you clicked on the bar.
	local aim = line:IsMouseOver() and CursorAt(line) or nil
	local show = root:CreateButton("Show")
	show:SetValue(function() return ("%d of %d"):format(Shown(line)) end)
	show:SetColumns(2)
	show:SetLater(function(entry) B.Shows(entry, line, aim) end)
	if not plugin then
		B.ToneRows(root, line)
		B.BarRows(root, line)
		if B.Changed() then
			local reset = root:CreateButton("Reset the bars", B.Back)
			reset:SetDanger()
			reset:SetConfirm("Click again to reset")
			reset:SetTooltip("Everything goes back where it started. Your extra bars go away.")
		end
	end
	root:CreateButton("Settings", function() T:OpenOptions() end):SetTool("options")
end

-- Opens the right-click menu of a plugin, or of the line in ShyXP's row if `plugin` is nil. For the other bars, the HUD
-- opens it (Shy.HUD.Manage in Make).
function B.Menu(line, owner, plugin)
	local function Write(root)
		if not plugin then root:CreateTitle(B.Name(line)) end
		B.Write(root, line, plugin, owner)
	end
	if not plugin then return UI.ContextMenu(owner, Write, { clear = true }) end
	-- If the plugin's list is open, close it first. Otherwise this click would only close it, and not open the menu.
	if UI.MenuOwner() == owner and owner.menuKind ~= "menu" then UI.CloseMenu() end
	owner.menuKind = "menu"
	UI.DropMenu(owner, Write, { align = "CENTER", row = owner })
end

-- Opens a plugin's `list` as a menu, for example your friends online. The list's `foot` is an optional footer:
-- { left text, right text }.
function B.List(owner, plugin)
	if UI.MenuOwner() == owner and owner.menuKind ~= "list" then UI.CloseMenu() end
	owner.menuKind = "list"
	local list
	UI.Menu(owner, function()
		list = Panel.Call(plugin, "list", owner)
		if type(list) ~= "table" then list = {} end
		return list
	end, { align = "CENTER", row = owner, rows = K.rows, foot = function()
		local foot = list and list.foot
		if type(foot) == "table" then return foot[1], foot[2] end
	end })
end

-- Returns the function that fills a bar's Edit Mode panel: a switch per plugin, and a button with the bar's menu. The
-- first bar's panel also has the "Second bar" switch, because you can't select a bar in Edit Mode while it's off.
local function EditPanel(box)
	return function(panel, place, group, width)
		panel.shyPanel = panel.shyPanel or {}
		local own = panel.shyPanel[box]
		local line = box.line
		if not own then
			own = { ticks = {} }
			own.button = UI.Button(panel, "This bar", width, function(self)
				UI.DropMenu(self, function(root) B.BarRows(root, line) end)
			end)
			if box.shyPanel == "right" then
				own.second = group:SwitchRow(panel, "Second bar", Second, function(on) Put("second", on) end,
					{ desc = "A second bar for your friends, gold and bags. With this off, they join this one.", width = width,
						height = 20, size = UI.TYPE.body })
			end
			panel.shyPanel[box] = own
		end
		Fill(line)
		for _, item in ipairs(line.items) do
			local plugin = item.plugin
			if Panel.Fits(plugin) then
				local tick = own.ticks[plugin.id]
				if not tick then
					tick = group:SwitchRow(panel, plugin.label or plugin.id, function() return Shows(line, plugin) end,
						function(on) B.Pick(line, plugin, on) end, { desc = plugin.desc, width = width, height = 20, size = UI.TYPE.body })
					own.ticks[plugin.id] = tick
				end
				place(tick, 20)
			end
		end
		if own.second then
			own.second:SetShown(Pairs())
			if Pairs() then place(own.second, 20) end
		end
		place(own.button, 22)
	end
end

B.EditPanel = EditPanel

-- Turns a new HUD piece into a bar.
local function Make(which, box)
	box.shyPanel = which
	UI.Panel(box, { hud = true, mini = true, slim = true, brackets = false, line = false, is = "info" })
	local line = B.Create(box, which)
	line.box, line.extra = box, EXTRA[which] ~= nil or nil
	line:SetAllPoints(box)
	line:Show()
	box.line = line
	-- Makes the background drag the bar, and a right click on it open the menu.
	Shy.HUD.Manage(box, box, function(root) B.Write(root, line) end)
	box.menuOpts = { clear = true }
	box.panel = EditPanel(box)
	boxes[which] = box
	return box
end

-- Returns the piece of an extra bar, creating it on first use. It only shows while a plugin on it has text.
function B.Extra(key)
	local box = boxes[key]
	if box then return box end
	local n = EXTRA[key]
	local function Up()
		local made = boxes[key]
		return not T.asleep and live[key] ~= nil and made ~= nil and made.line.saying == true
	end
	return Make(key, Shy.HUD.Create({
		id = "shypanel." .. key, group = "screen", addon = ADDON, title = B.TITLE:format(n), shows = true,
		width = K.quiet, height = K.tall, point = { "CENTER", "CENTER", 0, K.rise * (K.extras - n) },
		shown = Up, away = function() return T.asleep or live[key] == nil end,
		empty = function() return not Up() end,
		grip = { flow = true, wide = true, min = { K.small, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
		-- Stops the HUD from docking it while a drop would join it with another bar.
		claims = function() return hand.target ~= nil and hand.box ~= nil and hand.box == boxes[key] end,
	}))
end

-- Shows, hides and docks the main bars again if their place or number changed.
local stood
function B.Stand()
	if not boxes.right then return end
	local now = (B.Place() or "off") .. (Second() and "" or " alone") .. (Pairs() and "" or " one")
	if now == stood then return end
	stood = now
	if ns.Row then ns.Row.Stand() end
	for _, which in ipairs(MAIN) do
		Shy.HUD.Update(boxes[which])
		Shy.HUD.Apply(boxes[which])
	end
	B.Refresh()
	B.Watch()
end

-- Switches to the bar set of the layout in use.
function B.Retarget()
	ns.Sets.Retarget(B.Layout(), Given())
end

local placed
-- Updates everything from the settings. Runs after any setting or the layout changes.
function B.Apply()
	B.Retarget()
	for line in pairs(lines) do line.fitW = nil end   -- picks the plugins again (see Fit)
	if boxes.right then
		Census()
		for i = 1, K.extras do
			local key = KEYS[i]
			if live[key] then B.Extra(key) end
			if boxes[key] then Shy.HUD.Update(boxes[key]) end
		end
	end
	B.Stand()
	B.Tones()
	B.Grounds()
	B.Refresh()
	B.Watch()
	if B.Listen then B.Listen() end
	B.Told()
end

-- Fires SHY_PANEL_PLACE if the bars' place, or the room they need under chat and the meter, has changed. ShyXP then
-- updates the row it keeps for the bar, and ShyDock makes room.
function B.Told()
	local room, meter = B.Room()
	local now = (B.Place() or "off") .. " " .. B.Wanted() .. " " .. (room or 0) .. " " .. (meter or 0)
	if now ~= placed then
		placed = now
		Shy:Fire("SHY_PANEL_PLACE")
	end
end

-- What the main bars dock to in each place, and the text for it in Edit Mode.
local HOME = {
	own = { right = Map, left = Map, says = "Under the map" },
	split = { right = Stats, left = Chat, says = function()
		return SecondChat() and "Under your second chat" or Meter() and "Under the damage meter"
			or Shy.Console.MapMiddle() and "Bottom right corner" or "Under the map"
	end,
		left_says = "Under chat" },
	top = { right = Top, says = "Top of the screen" },
	foot = { right = Foot, says = "Bottom of the screen" },
	loose = { right = function() return nil end, says = "Under your action bars" },
}
local function Home(which)
	return function()
		local home = HOME[B.Place()] or HOME.own
		local host = home[which] or home.right
		return host()
	end
end
local function HomeSays(which)
	return function()
		local home = HOME[B.Place()] or HOME.own
		local says = which == "left" and home.left_says or home.says
		if type(says) == "function" then says = says() end
		return says
	end
end

function B.Start()
	-- `stack` puts a bar right next to what it's docked to, at the same width. Other pieces there, like the quests under
	-- the map, move past it. Create the first bar first: pieces you never docked yourself stack in the order they're made.
	Make("right", Shy.HUD.Create({
		id = "shypanel.right", group = "screen", addon = ADDON, title = "Info bar", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -K.seam, K.seam },
		shown = Main, away = function() return not Main() end,
		dock = { to = Home("right"), side = "BOTTOM", wide = true, label = HomeSays("right") },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
	}))
	Make("left", Shy.HUD.Create({
		id = "shypanel.left", group = "screen", addon = ADDON, title = "Second info bar", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMLEFT", "BOTTOMLEFT", 2, 2 },
		shown = Left, away = function() return not Left() end,
		switch = { get = Second, set = function(on) Put("second", on) end },
		dock = { to = Home("left"), side = "BOTTOM", wide = true, label = HomeSays("left") },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
	}))
	B.Apply()
	-- Docking a bar under chat or the meter changes the room needed there.
	Shy:On("SHY_HUD_STACK", function(host)
		if host == Chat() or host == Meter() or host == SecondChat() then B.Told() end
	end)
	-- The first bar docks under the second chat window while there is one (Stats).
	Shy:On("SHY_SECOND_CHAT", function()
		for _, which in ipairs(MAIN) do Shy.HUD.Apply(boxes[which]) end
		B.Told()
	end)

	-- Dragging a whole extra bar onto another (Held, Dropped). Resizing a piece fires the same two events, but then
	-- HUD.IsDragging is false.
	hand.driver = Shy.Driver(CreateFrame("Frame"), "panel: a bar carried", Held)
	Shy:On("SHY_HUD_MOVING", function(box)
		if box and (box == boxes.right or box == boxes.left) then box.lifted = true end
		local line = box and box.line
		if not (line and line.extra and box.shyPanel and Shy.HUD.IsDragging(box)) then return end
		hand.box, hand.wide = box, Content(line)
		hand.driver:Wake()
	end)
	Shy:On("SHY_HUD_MOVED", function(box)
		if box and box.lifted and not Shy.HUD.IsDragging(box) then
			box.lifted = nil
			-- Moving or resizing a main bar counts as changing the bars, so the layout gets a saved copy.
			if Shy.HUD.IsChanged(box) and not ns.Sets.Own() then
				Mine()
				ns.Apply()
			end
		end
		if hand.box == box and not Shy.HUD.IsDragging(box) then Dropped(box) end
		-- Next frame, because until then the HUD still counts the piece as being dragged.
		C_Timer.After(0, B.Due)
	end)
	-- Bars that waited for combat to end.
	local fight = CreateFrame("Frame")
	fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	fight:SetScript("OnEvent", Shy.Clocked("panel: a fight over", B.Due))
	UI.Pull.On(function(widget, x, y)
		if widget.line and widget.plugin and not T.asleep then B.Lifted(widget, x, y) end
	end)

	Shy:On("SHY_FACT", Shy.Clocked("panel: a fact changed", function(name) B.Refresh(name) end))
	Shy:On("SHY_MONEY", function() B.Refresh("gold") end)
	local function Redress(line)
		if not line.byId then return end
		for _, d in ipairs(line.dividers or {}) do d.drawn:Dress() end
		if line:IsVisible() then Tell(line) end
	end
	Shy:On("SHY_THEME", function()
		Shy.EachSeen(lines, Redress)   -- hidden lines get theirs when they show
		B.Grounds()
	end)
	Shy:On("SHY_PANEL_SAY", function(id) B.Refresh(id) end)
	-- Something else started or stopped showing a plugin's information, like the minimap's clock (fit.Offered).
	Shy:On("SHY_PANEL_SEEN", function()
		for line in pairs(lines) do
			if line.picks then line.fitW = nil end
		end
		B.Refresh()
	end)
	-- Game events from the plugins' `events`, registered only for plugins that are on. A plugin is updated once on the next
	-- frame, no matter how many events came in. UNIT_ events are only registered for the player.
	local heard, due = CreateFrame("Frame"), {}
	local Flush = Shy.Shop.Later(Shy.Clocked("panel: a plugin's event", function()
		for id in pairs(due) do
			due[id] = nil
			B.Refresh(id)
		end
		-- The event may have started or stopped a timer.
		B.Watch()
	end))
	local byEvent, listened = {}, nil   -- event -> { plugin id, ... }, and the plugins it was built for
	local function Listen()
		local now = ""
		for _, plugin in ipairs(Panel.List()) do
			if plugin.events and On(plugin) then now = now .. plugin.id .. " " end
		end
		if now == listened then return end
		listened = now
		heard:UnregisterAllEvents()
		wipe(byEvent)
		for _, plugin in ipairs(Panel.List()) do
			if On(plugin) then
				for _, event in ipairs(plugin.events or {}) do
					local ids = byEvent[event]
					if not ids then
						ids = {}
						byEvent[event] = ids
						-- Registering an unknown event is an error, so a bad one is skipped.
						if event:find("^UNIT_") then
							pcall(heard.RegisterUnitEvent, heard, event, "player")
						else
							pcall(heard.RegisterEvent, heard, event)
						end
					end
					ids[#ids + 1] = plugin.id
				end
			end
		end
	end
	B.Listen = Listen
	heard:SetScript("OnEvent", function(_, event)
		local ids = byEvent[event]
		if not ids then return end
		for i = 1, #ids do due[ids[i]] = true end
		Flush()
	end)
	Listen()
	Shy:On("SHY_PULSE", Shy.Clocked("panel: what changes by the second", B.Pulse))
	-- A plugin was added after login. It may be saved on an extra bar that doesn't exist yet.
	Shy:On("SHY_PANEL_PLUGIN", function()
		for line in pairs(lines) do
			if line.byId then Fill(line) end
		end
		B.Apply()
	end)
	-- ShyXP's bars moved, so its row may be free now, or taken.
	Shy:On("SHY_XP_PLACE", B.Apply)
	-- ShyDock's layout changed. What the main bars dock to may be different now.
	local function Rehome()
		B.Apply()
		for _, which in ipairs(MAIN) do
			if boxes[which] then Shy.HUD.Apply(boxes[which]) end
		end
	end
	Shy:On("SHY_CONSOLE", Rehome)
	-- The first bar may dock under the damage meter (Stats).
	Shy:On("SHY_METER_HOMED", function()
		if boxes.right and B.Place() == "split" and Shy.HUD.HostOf(boxes.right) ~= Stats() then
			Shy.HUD.Apply(boxes.right)
		end
		B.Told()
	end)
	-- These can change where "auto" puts the bars. They fire often, so only react if it did change.
	local function Now() return B.Wanted() .. (Pairs() and "" or " one") end
	local wanted = Now()
	local function Turned()
		local now = Now()
		if now == wanted then return end
		wanted = now
		Rehome()
	end
	for _, event in ipairs({ "SHY_COCKPIT", "SHY_HUD_LAYOUT" }) do Shy:On(event, Turned) end
	-- "Reset place and size" on a main bar (`what` is nil) also puts the layout back on its set. Resetting only the place
	-- or only the size doesn't.
	Shy:On("SHY_HUD_RESET", function(box, what)
		if what == nil and box and (box == boxes.right or box == boxes.left) and ns.Sets.Own() then
			ns.Sets.Reset()
			ns.Apply()
		end
	end)
	Shy:On("SHY_TRYING", B.Apply)   -- a layout preview
	-- A layout you picked in setup gets its newest set.
	Shy:On("SHY_SETUP_SAVED", function()
		ns.Sets.Saved()
		B.Apply()
	end)
	Shy:On("SHY_SLEPT", function(a) if a ~= T then B.Apply() end end)
	Shy:On("SHY_JOINED", function() B.Apply() end)
end
