-- The bars that host the plugins. Where they stand (db.place):
--   auto    where the console's layout keeps room for them (ShyDock's PanelPlace): two in most, the row under the
--           action bars where chat and the meter join the bars or the screen is kept quiet. One bar under the map
--           without the console
--   under   the last row of ShyXP's piece under the action bars (one bar). Where the game's own bars hold that spot,
--           or without ShyXP, it is one bar of its own
--   own     one bar, docked under the map
--   split   two: the left under chat, the right under the damage meter (under the map without a console of ours).
--           The left holds what is yours (people, gold, bags, mail), the right your stats (your numbers, frame rate,
--           latency, the clock). The left can be switched off: its plugins then join the right one
-- Every bar is a piece of the screen docked through the core (Shy.HUD's dock): moved, sized, docked elsewhere or let
-- go in Edit Mode. Its Edit Mode panel lists the plugins to tick, and splits or joins the bars.
-- A right click on a bar lists every plugin: ticked, it stands on that bar (taken from the other, when there are two);
-- unticked, it's off. Then where the bars go, and the settings. On a plugin, what it offers comes first (its actions).
-- A plugin ticked there lands where you right-clicked, and is lit a moment so you see it. One with nothing to say
-- yet shows its name that long: that is where it will speak.
-- A left click does what it says (its click), or opens its list (who is online). One that opens a game window (its
-- secure) presses the game's own button, through a secure button laid over the plugin while the mouse is on it
-- (Shy.GameClick). Nothing protected hangs from a bar, so the bars still grow, move and hide in a fight; there the
-- click falls back to the plugin's own, or says it opens once the fight is over.
-- On a bar, what stays true stands at its two ends and the middle is empty until something needs you. A plugin away
-- from the bar it starts on stands in the middle.
-- A bar too narrow for its ends never drops a plugin unseen: "+3" stands where they gave way, and a click lists them.
-- With the screen unlocked (the padlock by the map), a plugin pressed and pulled along its bar is carried to another
-- place on it: the others glide aside, a mark shows where it lands, and that is kept. Pulled off its bar it follows
-- the mouse: let go over the other bar it lands there, let go over nothing it is off (faint while that is so). A
-- bar's menu gives the order back.
--
--   ns.Bars.Place()     where the bars stand now: "under", "own", "split", nil (off)
--   ns.Bars.Create(parent, half)   a line ("left", "right", or nil: a whole bar). Hidden: shown once placed
--   ns.Bars.Apply()     a setting changed
--   ns.Bars.Refresh(id) a plugin says itself again (nil: every one)

local ADDON, ns = ...
local T = ns.T
local UI, Hover, Panel = Shy.UI, Shy.Hover, Shy.Panel
local C = UI.colors
local Facts = Shy.Facts

local B = {}
ns.Bars = B

local K = {
	text = 9, glyph = 10,
	lead = 3,                -- from a glyph to its words
	gap = 14,                -- between two plugins
	inset = 8,               -- from a bar's ends
	wide = 460, tall = 18,   -- one bar of its own
	half = 300,              -- a split bar where it isn't as wide as what it is under
	least = 240, most = 1400, -- how narrow and how wide one bar may be dragged
	fewest = 120,            -- a split bar's least
	seam = 4,                -- from what it is docked under
	rows = 14,               -- a plugin's list: rows before it scrolls
	pull = 6,                -- how far a pressed plugin is pulled before it is carried
	lifted = 4,              -- a carried plugin's frame level over its line
	ends = 0.3,              -- the share of a bar at each end where a carried plugin lands on that end
	off = 30,                -- how far past its bar a carried plugin is pulled before it leaves it
	back = 12,               -- ... and how near it comes before it is on it again
	gone = 0.4,              -- a carried plugin's strength while letting go would take it off
	mark = 2,                -- the mark where a carried plugin lands: pixels tall
	shown = 4,               -- seconds a plugin new on a bar shows its name while it has nothing to say
	flash = 1.2,             -- seconds the light on a plugin new in its place takes to fade
	lit = 0.3,               -- that light's strength as it begins
}
B.K = K

local lines = setmetatable({}, { __mode = "k" })
local boxes = {}   -- "one", "left", "right"

local function Db() return T.db end

---------------------------------------------------------------------------
-- Where things stand
---------------------------------------------------------------------------

-- Where the bars are to stand: as picked, or where the console's layout keeps room for them (one bar under the map
-- without the console).
function B.Wanted()
	local place = Db().place
	if place ~= "auto" then return place end
	local dock = Shy.addons.Dock
	return dock and dock.PanelPlace and dock:PanelPlace() or "own"
end

-- Under the action bars, where ShyXP keeps that row free for it.
function B.Under()
	if T.asleep or B.Wanted() ~= "under" then return false end
	local xp = Shy.addons.XP
	return xp ~= nil and xp.UnderFree ~= nil and xp:UnderFree() == true
end

function B.Place()
	if T.asleep then return nil end
	if B.Under() then return "under" end
	return B.Wanted() == "split" and "split" or "own"
end

local function One() return B.Place() == "own" end
local function Split() return B.Place() == "split" end
-- The left bar of the two.
local function Second() return Db().second ~= false end
local function Left() return Split() and Second() end

function B.Room()
	if not Split() then return nil end
	return K.tall + K.seam
end

local function On(plugin)
	local saved = Db().plugins[plugin.id]
	if saved == nil then return plugin.on ~= false end
	return saved == true
end

-- The bar a plugin stands on when there are two.
local function Bar(plugin)
	return Db().bars[plugin.id] or plugin.bar or "right"
end

-- Whether a line holds a plugin: a whole bar holds all; of two, each its own, the right all while the left is off.
local function Holds(line, plugin)
	if not line.half then return true end
	local bar = Bar(plugin)
	if bar == "left" and not Second() then bar = "right" end
	return bar == line.half
end

-- Where you dragged plugins on a line (db.spots, by line): each one's side, and its place among that side's.
local function Spots(line, make)
	local db = Db()
	local spots = db.spots
	if type(spots) ~= "table" then
		if not make then return nil end
		spots = {}
		db.spots = spots
	end
	local key = line.half or "one"
	local of = spots[key]
	if not of and make then
		of = {}
		spots[key] = of
	end
	return of
end

-- A plugin stands where you dragged it. Else, of two bars, where it was made to on the bar it starts on, and in
-- the middle of the other.
local function Side(line, plugin)
	local of = Spots(line)
	local spot = of and of[plugin.id]
	if spot then return spot.side end
	if not line.half then return plugin.side or "mid" end
	return (plugin.bar or "right") == line.half and plugin.at or "mid"
end

-- A setting changed by your hand: as its row in the settings would (undone there too).
local function Put(key, value)
	local settings = Shy.Settings
	local m = settings and settings.Entry and settings.Entry("Panel", key)
	if m then return settings.Set(m, value) end
	local db, last = Db(), nil
	for part in key:gmatch("[^.]+") do
		if last then db = db[last] end
		last = part
	end
	db[last] = value
	ns.Apply()
end
B.Put = Put

---------------------------------------------------------------------------
-- A line
---------------------------------------------------------------------------

local function Ink(item, color)
	UI.Ink(item.text, color)
	if item.glyphed then UI.Tint(item.pic, color) end
end

-- What a plugin's left click presses of the game's (Shy.Panel's secure). Nothing while it is carried: letting go
-- of it is no click.
local function Secure(item)
	if item.dragged then return nil end
	return Panel.Call(item.plugin, "secure")
end

B.FIGHT = "that opens once the fight is over."

-- A plugin's own actions, guarded: one that fails is told and harms nothing.
local function Act(action, owner)
	local ok, err = pcall(action.click, owner)
	if not ok then geterrorhandler()(err) end
end

local function Item(line, plugin)
	local item = CreateFrame("Button", nil, line)
	item.plugin = plugin
	item.pic = item:CreateTexture(nil, "ARTWORK")
	item.pic:SetSize(K.glyph, K.glyph)
	item.pic:SetPoint("LEFT")
	item.pic:Hide()
	item.text = UI.Text(item, "", K.text, false, C.text)
	item.text:SetPoint("LEFT")
	item.text:SetWordWrap(false)
	item:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- pressed: the game's own button took this left click (a plugin's secure), and its window is opening.
	item:SetScript("OnClick", function(self, button, _, pressed)
		local p = self.plugin
		-- (Let go of after being carried: no click.)
		if self.dragged then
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
		local p = self.plugin
		if p.click or p.list or p.secure then Ink(self, C.hot) end
		Panel.Call(p, "tip", self)
	end)
	-- A plugin's secure click: the game's button, pressed through a secure button laid over this one.
	if Shy.GameClick then Shy.GameClick.Dress(item, Secure) end
	item:SetScript("OnLeave", function(self)
		if not self.dragged then Ink(self, self.color or C.text) end
		UI.TipHide(self)
	end)
	-- (Pressed, and pulled along the bar: carried. A game button's cover tells the press too, without its button:
	-- the line looks at the left one itself.)
	item:HookScript("OnMouseDown", function(self, button)
		if button == nil or button == "LeftButton" then B.Press(line, self) end
	end)
	item:Hide()
	item.up = false
	line.items[#line.items + 1] = item
	return item
end

-- Its picture: a glyph, in its words' color, or an icon as drawn. True when it has one.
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
			item.pic:SetVertexColor(1, 1, 1, 1)
		elseif glyph then
			Hover.Glyph(item.pic, glyph)
		end
		item.pic:SetShown(key ~= nil)
	end
	return key ~= nil
end

-- Every plugin told so far has its item on the line (one told later gets its own as it comes).
local function Fill(line)
	line.byId = line.byId or {}
	local more = false
	for _, plugin in ipairs(Panel.List()) do
		if not line.byId[plugin.id] then
			line.byId[plugin.id] = Item(line, plugin)
			more = true
		end
	end
	if more then table.sort(line.items, function(a, b) return Panel.Before(a.plugin, b.plugin) end) end
end

-- Says a plugin again. True when the room it takes changed, so the line is laid out again. A number that only
-- ticks (60 fps, 61 fps) keeps the room of the widest it has been at that length: nothing beside it shifts.
local function Say(line, item)
	local plugin = item.plugin
	local text, color
	if On(plugin) and Holds(line, plugin) then
		text, color = Panel.Call(plugin, "say")
		-- (New on the bar with nothing to say: its name, faintly, for a moment. B.Show.)
		if text == nil and item.shownTill then text, color = plugin.label or plugin.id, C.dim end
	end
	if text ~= nil and type(text) ~= "string" then text = tostring(text) end
	if type(color) ~= "table" then color = nil end
	local was, inked = item.picKey, color ~= item.color
	item.color = color
	local pictured = text ~= nil and Picture(item)
	if (inked or item.picKey ~= was) and not item:IsMouseOver() then Ink(item, color or C.text) end
	if text == item.said and item.picKey == was then return false end
	item.said = text
	item.text:SetText(text or "")
	local lead = pictured and (K.glyph + (text ~= "" and K.lead or 0)) or 0
	if item.lead ~= lead then
		item.lead = lead
		item.text:ClearAllPoints()
		item.text:SetPoint("LEFT", lead, 0)
	end
	local wide = text and math.ceil(lead + item.text:GetStringWidth()) or nil
	local long = text and #text or nil
	if wide and item.wide and long == item.long and wide < item.wide then wide = item.wide end
	item.long = long
	if wide == item.wide then return false end
	item.wide = wide
	return true
end

-- An item stands where it was told last; told the same again, nothing is set.
local function Stand(line, item, point, x, tall)
	if item.up and item.stoodAt == point and item.stoodX == x and item.stoodW == item.wide and item.stoodH == tall then return end
	item.stoodAt, item.stoodX, item.stoodW, item.stoodH = point, x, item.wide, tall
	item:ClearAllPoints()
	item:SetPoint(point, line, point, x, 0)
	item:SetSize(item.wide, tall)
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

-- A divider stands on a sliver of a frame of its own, laid once at the line's height: a plugin's words growing moves
-- the sliver, and the divider is drawn again only for another height or look.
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
		d.drawn:Lay(0, tall)
	end
	if not d.up then
		d.up = true
		d:Show()
	end
end

-- (Scratch for laying a line out: kept, so laying makes nothing.)
local left, mid, right = {}, {}, {}

local function Span(list)
	local span = 0
	for i = 1, #list do span = span + list[i].wide end
	return span + math.max(0, #list - 1) * K.gap
end

-- `more`: the room the "+3" takes while plugins have given way. It stands at the inside of the shorter end (the
-- left, level): the middle keeps its place, and no plugin gives way for it that needn't.
local function MoreLeft() return Span(left) <= Span(right) end
local function Fits(width, more)
	local l, r = Span(left), Span(right)
	if more and MoreLeft() then
		l = l + more + (#left > 0 and K.gap or 0)
	elseif more then
		r = r + more + (#right > 0 and K.gap or 0)
	end
	local middle = Span(mid)
	if middle == 0 then return l + r + 2 * K.inset + K.gap <= width end
	return middle + 2 * (math.max(l, r) + K.inset + K.gap) <= width
end

-- The ones you placed in the places you gave them. One you never placed joins its side at the inside, next to
-- the middle: last on the left end and in the middle, first on the right end. Among themselves, as the plugins say.
local function ByRank(a, b)
	local x, y = a.rank, b.rank
	if x and y then
		if x ~= y then return x < y end
	elseif x or y then
		return x ~= nil
	end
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

-- "+3": the plugins a narrow bar has no room for, at the shorter end's inside. A click lists them (B.Rest).
local function More(line, n)
	local more = line.more
	if not more then
		more = CreateFrame("Button", nil, line)
		more.text = UI.Text(more, "", K.text, false, C.dim)
		more.text:SetPoint("CENTER")
		more.text:SetWordWrap(false)
		more:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
		more:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
		more:SetScript("OnClick", function(self) B.Rest(line, self) end)
		more:Hide()
		more.up = false
		line.more = more
	end
	if more.n ~= n then
		more.n = n
		more.text:SetText("+" .. n)
		more.wide = math.ceil(more.text:GetStringWidth()) + 2 * K.lead
	end
	return more
end

-- A plugin new in its place is lit a moment, so you see where it went: the accent behind it, fading.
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
-- Lit as soon as it stands (a line with a plugin in hand stands its own once that one is home).
local function Lit(item)
	if item.flash and item.up then
		item.flash = nil
		Flash(item)
	end
end

-- The line's plugins that have something to say, by side, in the order they stand.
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
			item.rank = spot and spot.n or nil
		else
			Away(item)
		end
	end
	if of then
		table.sort(left, ByRank)
		table.sort(mid, ByRank)
		table.sort(right, ByRankRight)
	end
end

-- The ends from the line's ends in, the middle about its middle. Too narrow for all of it: the ends give way from
-- the inside, a plugin at a time, before anything in the middle does, and "+3" stands at the shorter end's inside
-- for them (line.cut: the ones that gave way). Two plugins side by side have the look's divider in the middle of
-- the gap between them (UI.Divider): none where an end meets the middle's room.
local function Lay(line)
	-- (A plugin is carried: the lane has their places until all are home.)
	if line.busy then return end
	local width, tall = line:GetWidth(), line:GetHeight()
	if not width or width <= 0 then return end
	Groups(line)
	local cut = line.cut
	if not cut then
		cut = {}
		line.cut = cut
	end
	wipe(cut)
	local more
	while not Fits(width, more and more.wide) and #left + #right > 0 do
		local list = Span(left) >= Span(right) and left or right
		-- (The innermost: the left end's last, the right end's first.)
		local gone = table.remove(list, list == left and #left or 1)
		Away(gone)
		cut[#cut + 1] = gone
		more = More(line, #cut)
	end
	local onLeft = more and MoreLeft()
	local x = K.inset
	for _, item in ipairs(left) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	if onLeft then Stand(line, more, "LEFT", x, tall) end
	x = K.inset
	for i = #right, 1, -1 do
		Stand(line, right[i], "RIGHT", -x, tall)
		x = x + right[i].wide + K.gap
	end
	if more and not onLeft then
		Stand(line, more, "RIGHT", -x, tall)
	elseif not more and line.more then
		Away(line.more)
	end
	local middle = math.floor((width - Span(mid)) / 2 + 0.5)
	x = middle
	for _, item in ipairs(mid) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	-- The dividers: a gap's middle, from the line's left.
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
end

-- id: the one plugin that changed (or the reading it follows); nil: every one.
local function Tell(line, id)
	-- (A line makes its items as it is first told: one never shown makes none.)
	if not line.byId then Fill(line) end
	local moved = false
	for _, item in ipairs(line.items) do
		if (id == nil or item.plugin.id == id or item.plugin.fact == id) and Say(line, item) then moved = true end
	end
	if moved or id == nil then Lay(line) end
end

---------------------------------------------------------------------------
-- A plugin carried along its bar
---------------------------------------------------------------------------

-- With the screen unlocked, a plugin pressed and pulled along its bar is carried: to either end or the middle,
-- anywhere among the others there. It follows the mouse, the others glide aside (the core's lane), a mark shows
-- where it lands, and that is kept (db.spots). Pulled off its bar (K.off) it follows the mouse anywhere: over the
-- other bar of two, that bar opens its room and it lands there; over nothing it is faint, and let go it is off.
-- With the screen locked nothing moves, and the bar's padlock shows why.

local SIDES = { "left", "mid", "right" }
local span, count, at = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
local sides = { left, mid, right }

local function CursorAt(line)
	local l = line:GetLeft()
	if not l then return nil end
	return GetCursorPosition() / line:GetEffectiveScale() - l
end

-- How long each side is without the carried plugin (with `extra` more on side `on`), and where each starts.
local function Sides(lane, on, extra)
	local width = lane.line:GetWidth()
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
	at[2] = math.floor((width - span[2]) / 2 + 0.5)
	at[3] = width - K.inset - span[3]
	return width
end

-- The mark where a plugin in hand lands: the accent along the bar's foot, as wide as its room. x nil: away.
local function Mark(line, x, wide)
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

-- A place is a side and a count along it: 100 a side, plus the count.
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
	-- (Past the side's last: its room is what is left of the side.)
	if on and not mark then mark = at[on] end
	Mark(lane.line, mark, lane.wide)
	return width
end

-- Where a carried plugin would land: the side its middle is over, and its place among that side's. Nowhere
-- while it is off its bar.
local function LaneFind(lane, x, w)
	if lane.line.off then return nil end
	local width = Sides(lane)
	local middle = x + w / 2
	local s = 2
	if middle < math.max(width * K.ends, at[1] + span[1] + K.gap) then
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

-- Let go of: it is on that side, in that place, and the side is kept as it now stands.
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

-- A plugin put in a place by hand: on `side` of a line, the `nth` of those standing there (past the last: after
-- it). The whole side is kept as it now stands (db.spots), the ones with nothing to say among them where they were.
local seated = {}
function B.Seat(line, plugin, side, nth)
	if not line.byId then Fill(line) end
	local of = Spots(line, true)
	wipe(seated)
	for _, item in ipairs(line.items) do
		local p = item.plugin
		if p ~= plugin and On(p) and Holds(line, p) and Side(line, p) == side then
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
	table.insert(seated, to or last + 1, line.byId[plugin.id])
	for i, item in ipairs(seated) do
		local id = item.plugin.id
		local spot = of[id]
		if spot then
			spot.side, spot.n = side, i
		else
			of[id] = { side = side, n = i }
		end
	end
end

-- A plugin in hand off its bar hangs from the mouse, as far over or under the bar as the mouse is (line.off).
local function LanePut(thing, x)
	local line = thing:GetParent()
	local off = line.off
	if off and line.lane.carried == thing then
		thing.stoodAt = nil
		thing:ClearAllPoints()
		thing:SetPoint("LEFT", line, "LEFT", math.floor(x + 0.5), math.floor(off + 0.5))
		return
	end
	Stand(line, thing, "LEFT", math.floor(x + 0.5), line:GetHeight())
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

-- The plugins that stand on a line now, by side, as its lane's things. (The lane stands each where the line had it.)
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

-- How far over (or under) a line's middle the mouse is, once it is past the line by K.off any way; nil on it. A
-- plugin off its bar is on it again only K.back from it: at the edge it doesn't flicker.
local function Off(line)
	local b, t, l, r = line:GetBottom(), line:GetTop(), line:GetLeft(), line:GetRight()
	if not (b and t and l and r) then return nil end
	local x, y = GetCursorPosition()
	local s = line:GetEffectiveScale()
	x, y = x / s, y / s
	local past = math.max(b - y, y - t, l - x, x - r)
	if past <= (line.off and K.back or K.off) then return nil end
	return y - (b + t) / 2
end

-- The other bar the mouse is over, of two.
local function Over(line)
	local x, y = GetCursorPosition()
	for other in pairs(lines) do
		if other ~= line and other.half and other:IsVisible() then
			local b, t, l, r = other:GetBottom(), other:GetTop(), other:GetLeft(), other:GetRight()
			if b and t and l and r then
				local s = other:GetEffectiveScale()
				local ox, oy = x / s, y / s
				if oy >= b - K.back and oy <= t + K.back and ox >= l and ox <= r then return other end
			end
		end
	end
	return nil
end

-- A step of a line: a pressed plugin pulled far enough is taken up, a carried one let go of with the mouse, and
-- the lane moved.
local function Run(line, elapsed)
	local armed, lane = line.armed, line.lane
	local down = IsMouseButtonDown("LeftButton")
	if armed then
		local x = CursorAt(line)
		if not down or not x then
			line.armed = nil
		elseif math.abs(x - line.armedAt) > K.pull then
			line.armed = nil
			B.Lift(line, armed)
		end
	elseif lane.carried then
		if down then B.Carry(line) else B.LetGo(line) end
	end
	local moving = lane:Step(elapsed)
	-- (Nothing in hand, nothing gliding, no room held for another bar's: the line is its own again.)
	if not moving and line.busy and not lane.carried and not line.aimed then B.Home(line) end
	return moving or line.armed ~= nil
end

-- All home: the line lays itself again (its dividers, what fits, and the light on one new in its place).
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

local function Lane(line)
	local lane = line.lane
	if lane then return lane end
	lane = UI.Lane({
		gap = K.gap, put = LanePut, lift = LaneLift, lay = LaneLay, find = LaneFind, land = LaneLand,
		cursor = function() return CursorAt(line) end,
		-- (Off its bar it goes where the mouse does.)
		hold = function(x, w)
			if line.off then return x end
			return math.max(K.inset, math.min(x, line:GetWidth() - K.inset - w))
		end,
		wake = function() line.driver:Wake() end,
		rest = function() B.Home(line) end,
	})
	lane.line, line.lane = line, lane
	line.driver = Shy.Driver(line, "panel: a plugin carried", function(elapsed) return Run(line, elapsed) end)
	return lane
end

-- Another bar's plugin over this one: its room opens where it would land. And closes: where that was.
local function Aim(target, item)
	local lane = Lane(target)
	if not target.aimed then
		if target.busy then return end
		Gather(target, lane)
		target.busy, target.aimed = true, true
		lane:Set()
		NoDividers(target)
	end
	local x = CursorAt(target)
	if x then lane:Aim(item.wide, x) end
end
local function Unaim(target)
	if not target.aimed then return nil end
	target.aimed = nil
	local place = target.lane:Unaim()
	target.driver:Wake()
	return place
end

-- A step with a plugin in hand: on its bar, off it, or over the other one.
function B.Carry(line)
	local item = line.lane.carried
	line.off = Off(line)
	local target = line.off and Over(line) or nil
	if target ~= line.target then
		if line.target then Unaim(line.target) end
		line.target = target
	end
	if target then Aim(target, item) end
	-- (Over nothing: faint. Let go there, it is off the bar.)
	local alpha = (line.off and not (target and target.aimed)) and K.gone or 1
	if item.faded ~= alpha then
		item.faded = alpha
		item:SetAlpha(alpha)
	end
end

-- Let go of: on its bar it lands where its room is. Over the other bar it is that bar's now, where that one's room
-- was. Over nothing it is off (the bar's menu has it back).
function B.LetGo(line)
	local lane = line.lane
	local item = lane.carried
	local target, off = line.target, line.off
	line.target, line.off = nil, nil
	if item.faded then
		item.faded = nil
		item:SetAlpha(1)
	end
	if not off then
		lane:Drop()
		return
	end
	local plugin = item.plugin
	lane:Cancel(true)
	for i, thing in ipairs(lane.list) do
		if thing == item then
			table.remove(lane.list, i)
			break
		end
	end
	lane:Lay()
	-- (Its click is swallowed till the line is home, as for any carry.)
	line.gone, item.stoodAt = item, nil
	Away(item)
	local place = target and Unaim(target)
	if place then
		Db().bars[plugin.id] = target.half ~= plugin.bar and target.half or nil
		B.Seat(target, plugin, SIDES[math.floor(place / 100)], place % 100)
		ns.Apply()
		B.Show(target, plugin.id)
	elseif not target then
		B.Pick(line, plugin, false)
		T:Print(B.OFF:format(plugin.label or plugin.id))
	end
end
B.OFF = "%s is off the bar. Right-click the bar to put it back."

-- A line put away with a plugin in hand, or with its room open for the other bar's: everything home at once.
function B.Settle(line)
	local lane = line.lane
	if not lane then return end
	line.armed = nil
	if not line.busy then return end
	if line.target then
		Unaim(line.target)
		line.target = nil
	end
	local item = lane.carried
	if item and item.faded then
		item.faded = nil
		item:SetAlpha(1)
	end
	if line.aimed then
		line.aimed = nil
		lane:Unaim()
	end
	line.off = nil
	lane:Snap()
	B.Home(line)
end

-- Where a point along a line is: the side, and the place among those standing there. nil while a plugin is in hand.
local function Aimed(line, x)
	if not UI.Lane or line.busy then return nil end
	local lane = Lane(line)
	Gather(line, lane)
	local place = LaneFind(lane, x, 0)
	-- (Asked only: the lane holds nothing till a plugin is taken up.)
	wipe(lane.list)
	if not place then return nil end
	return SIDES[math.floor(place / 100)], place % 100
end

-- Ticked on a line: on, and on that bar. `x`: where along it you asked (a right click there): it lands there.
-- Lit a moment either way.
function B.Pick(line, plugin, on, x)
	if on and line.half then
		Db().bars[plugin.id] = line.half ~= plugin.bar and line.half or nil
	end
	if on and x then
		local side, nth = Aimed(line, x)
		if side then B.Seat(line, plugin, side, nth) end
	end
	if On(plugin) ~= on then Put("plugins." .. plugin.id, on) else ns.Apply() end
	if on then B.Show(line, plugin.id) end
end

-- A plugin new on a line, or in a new place: lit a moment where it stands. With nothing to say it shows its name
-- that long (K.shown), then it is quiet until it has news.
function B.Show(line, id)
	if not line.byId then Fill(line) end
	local item = line.byId[id]
	if not item then return end
	local till = GetTime() + K.shown
	item.shownTill, item.flash = till, true
	if line:IsVisible() then Tell(line, id) end
	Lit(item)
	C_Timer.After(K.shown, function()
		if item.shownTill ~= till then return end
		item.shownTill = nil
		if line:IsVisible() then Tell(line, id) end
	end)
end

-- The plugins a narrow bar has no room for, listed at its "+3": each with what it says now, and its click.
function B.Rest(line, owner)
	UI.Menu(owner, function()
		local rows = {}
		for _, item in ipairs(line.cut or {}) do
			local plugin = item.plugin
			local said = item.said
			rows[#rows + 1] = { text = plugin.label or plugin.id, detail = said ~= "" and said or nil, color = item.color,
				click = function()
					if plugin.list then return B.List(owner, plugin) end
					if plugin.click then Panel.Call(plugin, "click", owner, "LeftButton") end
				end }
		end
		return rows
	end, { align = "CENTER", rows = K.rows })
end

-- A plugin pressed: pulled along the bar from here, it is carried.
function B.Press(line, item)
	if not UI.Lane or line.busy or not item.up then return end
	local x = CursorAt(line)
	if not x then return end
	Lane(line)
	line.armed, line.armedAt = item, x
	line.driver:Wake()
end

function B.Lift(line, item)
	if Shy.HUD.Holding() then
		local box = line:GetParent()
		if box.shyPanel and Shy.HUD.OnLocked then Shy.HUD.OnLocked(box) end
		return
	end
	if line.busy or not item.up then return end
	local lane = Lane(line)
	Gather(line, lane)
	line.busy = true
	lane:Set()
	local grab = math.max(0, math.min((CursorAt(line) or item.x) - item.x, item.w))
	if not lane:Lift(item, grab) then
		line.busy = nil
		return
	end
	item.dragged = true
	UI.TipHide(item)
	NoDividers(line)
end

-- Where you dragged a line's plugins is forgotten: they stand as the plugins say.
function B.Unspot(line)
	local spots = Db().spots
	if type(spots) == "table" then spots[line.half or "one"] = nil end
	Lay(line)
end

function B.Create(parent, half)
	local line = CreateFrame("Frame", nil, parent)
	line.half, line.items = half, {}
	-- (A line of no piece of its own, the row under the bars, answers a right click itself.)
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
		B.Settle(self)
		B.Watch()
	end)
	-- (Made hidden: it says its plugins as it is first shown, once it has a place.)
	line:Hide()
	lines[line] = true
	return line
end

-- What changes every second (the frame rate, the latency, the clock) is sampled only while a bar shows one of them.
function B.Watch()
	local want = false
	for line in pairs(lines) do
		if line:IsVisible() then
			for _, item in ipairs(line.items) do
				local plugin = item.plugin
				if On(plugin) and Holds(line, plugin) and Panel.Call(plugin, "pulse") then want = true end
			end
		end
	end
	Facts.Watch(B, want)
end

function B.Refresh(id)
	for line in pairs(lines) do
		if line:IsVisible() then Tell(line, id) end
	end
end

---------------------------------------------------------------------------
-- Its pieces: one bar, or two
---------------------------------------------------------------------------

-- Where the bars can go, in the words every menu and setting uses.
B.PLACES = {
	{ value = "auto", text = "Wherever fits" },
	{ value = "own", text = "Under the map" },
	{ value = "under", text = "Under your action bars" },
	{ value = "split", text = "Under chat and the meter" },
}

-- What each bar docks under: the map, chat, and the damage meter where a console of ours stands it beside chat.
local function Adopted(frame)
	return frame and Shy.HUD.Adopted(frame) or nil
end

local function Meter()
	local dock, meter = Shy.addons.Dock, _G.DamageMeter
	if not (meter and dock and dock.ConsoleActive and dock:ConsoleActive()) then return nil end
	local shown = meter:IsShown()
	if issecretvalue(shown) or not shown then return nil end
	return Adopted(meter)
end

local function Map() return Adopted(MinimapCluster) end
local function Chat() return Adopted(ChatFrame1) end
local function Stats() return Meter() or Map() end

-- A right click on a bar: what the plugin under it offers; every plugin, ticked where it stands on this bar; where
-- the bars go; the settings.
function B.Write(root, line, plugin, owner)
	Fill(line)
	local actions = plugin and Panel.Actions(plugin) or {}
	if #actions > 0 then
		root:CreateTitle(plugin.label or plugin.id)
		for _, action in ipairs(actions) do
			local entry = root:CreateButton(action.text, function() Act(action, owner) end)
			-- (A game window's row presses the game's button; its click is what it does in a fight.)
			local attrs = action.secure and Shy.GameClick and Shy.GameClick.Attrs(action.secure)
			if attrs and entry and entry.SetSecure then entry:SetSecure(attrs) end
		end
		root:CreateDivider()
	end
	root:CreateTitle(line.half and (line.half == "left" and "Left bar" or "Right bar") or "Info bar")
	-- (Where on the bar you asked: a plugin ticked now lands there.)
	local aim = line:IsMouseOver() and CursorAt(line) or nil
	for _, item in ipairs(line.items) do
		local plugin = item.plugin
		local function Here() return On(plugin) and Holds(line, plugin) end
		root:CreateCheckbox(plugin.label or plugin.id, Here, function() B.Pick(line, plugin, not Here(), aim) end)
	end
	root:CreateDivider()
	local bars = root:CreateButton("Where they go")
	for _, choice in ipairs(B.PLACES) do
		bars:CreateRadio(choice.text, function() return Db().place == choice.value end,
			function() Put("place", choice.value) end)
	end
	if Split() then
		bars:CreateDivider()
		bars:CreateCheckbox("Bar under chat", Second, function() Put("second", not Second()) end)
	end
	local of = Spots(line)
	if of and next(of) then root:CreateButton("Reset their order", function() B.Unspot(line) end) end
	root:CreateButton("Settings", function() T:OpenOptions() end)
end

function B.Menu(line, owner, plugin)
	UI.ContextMenu(owner, function(root) B.Write(root, line, plugin, owner) end)
end

-- A plugin's list, at it: rows of its own, and a foot it may give (items.foot = { left, right }).
function B.List(owner, plugin)
	local list
	UI.Menu(owner, function()
		list = Panel.Call(plugin, "list", owner)
		if type(list) ~= "table" then list = {} end
		return list
	end, { align = "CENTER", rows = K.rows, foot = function()
		local foot = list and list.foot
		if type(foot) == "table" then return foot[1], foot[2] end
	end })
end

-- One bar becomes two, or two one, and Edit Mode's panel goes to the bar you'd look at next.
local function Become(place, which)
	Put("place", place)
	local panel = Shy.HUD.Panel
	if not (panel and panel.Open and Shy.HUD.IsUnlocked()) then return end
	C_Timer.After(0, function()
		if boxes[which] and boxes[which]:IsShown() then panel.Open(boxes[which]) end
	end)
end

-- Edit Mode's panel for a bar: a tick a plugin, then Split or Join. The right bar brings the left back while it is
-- off (a piece switched off isn't up to pick).
local function EditPanel(box)
	return function(panel, place, group, width)
		panel.shyPanel = panel.shyPanel or {}
		local own = panel.shyPanel[box]
		if not own then
			own = { ticks = {} }
			if box.shyPanel == "one" then
				own.button = UI.Button(panel, "Split in two", width, function() Become("split", "right") end)
			else
				own.button = UI.Button(panel, "Join into one", width, function() Become("own", "one") end)
			end
			if box.shyPanel == "right" then
				own.second = group:Checkbox(panel, "Bar under chat", Second, function(on) Put("second", on) end,
					{ desc = "A second bar under chat. Off, its plugins join this one." })
			end
			panel.shyPanel[box] = own
		end
		local line = box.line
		Fill(line)
		for _, item in ipairs(line.items) do
			local plugin = item.plugin
			local tick = own.ticks[plugin.id]
			if not tick then
				tick = group:Checkbox(panel, plugin.label or plugin.id, function() return On(plugin) and Holds(line, plugin) end,
					function(on) B.Pick(line, plugin, on) end, { desc = plugin.desc })
				own.ticks[plugin.id] = tick
			end
			place(tick, 20)
		end
		if own.second then place(own.second, 20) end
		place(own.button, 22)
	end
end

local function Make(which, box)
	box.shyPanel = which
	UI.Panel(box, { hud = true, mini = true, slim = true, brackets = false, line = false })
	local line = B.Create(box, which ~= "one" and which or nil)
	line:SetAllPoints(box)
	line:Show()
	box.line = line
	-- (Between its plugins it drags, and a right click there has the same menu as on a plugin.)
	Shy.HUD.Manage(box, box, function(root) B.Write(root, line) end)
	box.panel = EditPanel(box)
	boxes[which] = box
	return box
end

-- Its pieces come or go as the bars move: a setting, or your XP bars' place or style (the game's bars under the
-- action bars take the row there).
local stood
function B.Stand()
	if not boxes.one then return end
	local now = (B.Place() or "off") .. (Second() and "" or " alone")
	if now == stood then return end
	stood = now
	for _, box in pairs(boxes) do Shy.HUD.Update(box) end
	B.Refresh()
	B.Watch()
end

local placed
function B.Apply()
	B.Stand()
	B.Refresh()
	B.Watch()
	if B.Listen then B.Listen() end
	-- (Under the action bars it is a row of ShyXP's piece: that stands again, and the console is told.)
	local now = (B.Place() or "off") .. " " .. B.Wanted()
	if now ~= placed then
		placed = now
		Shy:Fire("SHY_PANEL_PLACE")
	end
end

function B.Start()
	-- Its sides make it wider or narrower, and the plugins spread to its ends. One line tall always.
	Make("one", Shy.HUD.Create({
		id = "shypanel", group = "screen", addon = ADDON, title = "Info bar", shows = true,
		width = K.wide, height = K.tall, point = { "TOPRIGHT", "TOPRIGHT", -2, -240 },
		shown = One, away = function() return not One() end,
		dock = { to = Map, side = "BOTTOM", label = "Under the map" },
		grip = { flow = true, min = { K.least, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
	}))
	-- The two: as wide as chat and the meter while under them, their own width under the map.
	Make("left", Shy.HUD.Create({
		id = "shypanel.left", group = "screen", addon = ADDON, title = "Info bar under chat", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMLEFT", "BOTTOMLEFT", 2, 2 },
		shown = Left, away = function() return not Left() end,
		switch = { get = Second, set = function(on) Put("second", on) end },
		dock = { to = Chat, side = "BOTTOM", wide = true, label = "Under chat" },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
	}))
	Make("right", Shy.HUD.Create({
		id = "shypanel.right", group = "screen", addon = ADDON, title = "Info bar", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -2, 2 },
		shown = Split, away = function() return not Split() end,
		dock = { to = Stats, side = "BOTTOM", wide = function() return Meter() ~= nil end,
			label = function() return Meter() and "Under the damage meter" or "Under the map" end },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
	}))
	B.Apply()

	Shy:On("SHY_FACT", Shy.Clocked("panel: a fact changed", function(name) B.Refresh(name) end))
	Shy:On("SHY_MONEY", function() B.Refresh("gold") end)
	-- (Another look: another divider, on the lines you see now and the rest as they show.)
	local function Redress(line)
		if not line.byId then return end
		for _, d in ipairs(line.dividers or {}) do d.drawn:Dress() end
		if line:IsVisible() then Tell(line) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(lines, Redress) end)
	Shy:On("SHY_PANEL_SAY", function(id) B.Refresh(id) end)
	-- The game's events a plugin asks to hear: it says itself again after them, once a frame however many came.
	-- Only plugins that are on hear theirs. A unit's events are heard for you alone. (One this client doesn't have is
	-- left out.)
	local heard, due = CreateFrame("Frame"), {}
	local Flush = Shy.Shop.Later(Shy.Clocked("panel: a plugin's event", function()
		for id in pairs(due) do
			due[id] = nil
			B.Refresh(id)
		end
		-- (A timer may have started or stopped.)
		B.Watch()
	end))
	local byEvent, listened = {}, nil   -- event -> { plugin id, ... }; the plugins on when it last listened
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
	-- Once a second while watched: what changes by the second and is no fact (a timer, where you stand).
	Shy:On("SHY_PULSE", function()
		for _, plugin in ipairs(Panel.List()) do
			if not plugin.fact and Panel.Call(plugin, "pulse") then B.Refresh(plugin.id) end
		end
		-- (A timer may have run out.)
		B.Watch()
	end)
	-- (A plugin told late: every line takes it.)
	Shy:On("SHY_PANEL_PLUGIN", function()
		for line in pairs(lines) do
			if line.byId then Fill(line) end
		end
		Listen()
		B.Refresh()
		B.Watch()
	end)
	-- Your XP bars moved, or the console came or went: the row under the bars may be free or taken now, and the
	-- right bar goes under the meter or the map.
	Shy:On("SHY_XP_PLACE", B.Apply)
	Shy:On("SHY_CONSOLE", function()
		B.Apply()
		if Split() and boxes.right then Shy.HUD.Apply(boxes.right) end
	end)
	Shy:On("SHY_SLEPT", function(a) if a ~= T then B.Apply() end end)
	Shy:On("SHY_JOINED", function() B.Apply() end)
end
