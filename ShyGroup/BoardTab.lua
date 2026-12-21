-- The Browse tab: LFM and LFG posts from chat channels and Group Finder
-- listings in one list, by category, with filters, a sort order and a detail
-- tooltip. Someone who both posted and listed shows once, as the chat post.

local ADDON, ns = ...
local T, D, W = ns.T, ns.Data, ns.W
local UI = Shy.UI
local C = UI.colors
local Run, People, Board, Search, Listing = ns.Run, ns.People, ns.Board, ns.Search, ns.Listing
local Bt = {}
ns.BoardTab = Bt

local PAD = 16
-- The filter rows, down from the page's top, and the class strip's gap from the levels before it.
local ROW = { FIRST = 12, SECOND = 44, THIRD = 76, STRIP = 18 }
local LIST_TOP = 112
-- A row: two lines (W.Line), each in two parts. At the left from X: the name and what we know of them over the
-- dungeon and what they wrote. At the right, RIGHT wide: the seats over the place and the source, beside the
-- buttons. TOP and FOOT: each line's middle from the row's top and foot. A wider window gives the left the room.
-- Their class stands at the row's left (ICON, ICON_X in). BUTTON: the room the words at its right keep.
local COL = { ICON = 28, ICON_X = 10, X = 46, RIGHT = 276, CLEAR = 12, TOP = -13, FOOT = 14, EDGE = 8, BUTTON = 96 }
local KINDS = { false, "lfm", "lfg" }
local ROLES = { false, "tank", "healer", "dps" }
-- Palette tables by reference, so they follow a theme change.
local GROUP, PLAYER = C.hot, C.good
local HINTS = { { "left", "Whisper" }, { "right", "More" } }

-- Nearest first: a tier outweighs any gap (yards) inside it.
local NEAREST = { TIER = 1e7, GAP = 1e6 }

-- Where they are: what the post says, else a friend's or guildmate's zone (or where they were seen), else the zone
-- whose channel they posted in.
local function Area(post)
	return post.area or Search.Where(post.name) or post.zone
end

-- Sort orders: higher key first, newer post on a tie.
local SORTS = {
	{ text = "Newest first", key = function(post) return 0 end },
	{ text = "By dungeon", key = function(post)
		local d = D.byKey[post.keys[1]]
		return d and -d.order or -math.huge
	end },
	{ text = "Fullest first", key = function(post)
		-- Players sort after every group.
		return post.kind == "lfm" and post.count and post.size and post.size > 0 and post.count / post.size or -1
	end },
	{ text = "Highest level first", key = function(post) return post.level or 0 end },
	-- In enum order; posts with no style last.
	{ text = "By style", key = function(post) return post.style and post.style > 0 and -post.style or -math.huge end },
	-- Your zone first, then next door, your continent, another, an instance; nowhere known last.
	{ text = "Nearest first", key = function(post)
		local near, gap = W.NearRank(Area(post))
		return -(near * NEAREST.TIER + math.min(gap, NEAREST.GAP))
	end },
}

-- Filters only a Group Finder listing can match; ticking one hides chat posts.
local QUALITIES = {
	{ key = "friendly", text = "New players welcome", has = function(post) return post.friendly == true end },
	{ key = "known", text = "Friend or guildmate inside", has = function(post) return (post.guild or post.friends) == true end },
	{ key = "fresh", text = "No bosses down yet", has = function(post) return post.kind == "lfm" and post.downs == 0 end },
}
local SOURCES = {
	{ value = false, text = "From anywhere" },
	{ value = "finder", text = "Only the Group Finder" },
	{ value = "chat", text = "Only chat" },
}

-- The filters live in ns.char.browse (ns.BROWSE): kind, role, dungeon, order, source, styles (style value -> true),
-- wanted (quality key -> true), classes (class -> true) and levels ({ on, low, high }: unset follows yours). The words
-- typed in the search box are this session's only: a word from last week never empties the list.
local LEVELS = { AROUND = 3 }   -- levels either side of yours while the range follows you
local function B() return ns.char.browse end
local typed = ""

-- The levels in view: what you set, else yours and a few either side.
local function Range()
	local levels = B().levels
	local mine, top = UnitLevel("player"), GetMaxPlayerLevel()
	return levels.low or math.max(1, mine - LEVELS.AROUND), levels.high or math.min(top, mine + LEVELS.AROUND)
end

-- A stepper's press: the range stops following you and keeps what you set.
local function StepLevel(which, delta)
	local levels = B().levels
	levels.low, levels.high = Range()
	levels[which] = math.max(1, math.min(GetMaxPlayerLevel(), levels[which] + delta))
	if levels.low > levels.high then
		if which == "low" then levels.high = levels.low else levels.low = levels.high end
	end
	ns.Changed()
end

-- A word the summary says once: what a role took off your class picks (text, and until when).
local notice = { text = nil, till = 0 }
local NOTICE_SECONDS = 8

-- The category in view: shared with the Run tab's start screen.
local function ViewKind()
	return Search.Kind()
end

-- A post belongs to the category when it names something of that kind, or names nothing.
local function OfKind(post, which)
	if #post.keys == 0 then return true end
	for _, key in ipairs(post.keys) do
		local d = D.byKey[key]
		if d and d.kind == which then return true end
	end
	return false
end

-- Whether a post shows, and when it doesn't, which filter left it out: "level", "class" (a class you didn't pick),
-- "unclassed" (a class not known while you picked some) or "other". low, high: the levels in view. anyKind: groups
-- and players both, whichever is picked (for the counts on those filters).
local function Matches(post, low, high, which, anyKind)
	local b = B()
	if not OfKind(post, which) then return false, "other" end
	if not anyKind and b.kind and post.kind ~= b.kind then return false, "other" end
	if b.role and not Board.HasRole(post, b.role) then return false, "other" end
	if b.dungeon and not Board.About(post, b.dungeon) then return false, "other" end
	if next(b.styles) and not (post.style and b.styles[post.style]) then return false, "other" end
	for _, quality in ipairs(QUALITIES) do
		if b.wanted[quality.key] and not quality.has(post) then return false, "other" end
	end
	if b.source and (b.source == "finder") ~= (post.finder == true) then return false, "other" end
	if typed ~= "" then
		local hay = (post.name .. " " .. post.text .. " " .. (Board.DungeonText(post) or "")):lower()
		if not hay:find(typed, 1, true) then return false, "other" end
	end
	-- A player by their own level and class; a group by its dungeon's levels, whoever leads it.
	local solo = post.kind == "lfg"
	if b.levels.on then
		local fits = solo and Board.InRange(post.level, low, high) or (not solo and Board.FitsLevel(post, low, high))
		if not fits then return false, "level" end
	end
	if solo and next(b.classes) then
		if not post.class then return false, "unclassed" end
		if not b.classes[post.class] then return false, "class" end
	end
	return true
end

-- The style button's label and whether any filter is on.
local function QualityLabel()
	local b = B()
	local names, more = {}, b.source and 1 or 0
	for _, style in ipairs(Listing.STYLES) do
		if b.styles[style.value] then names[#names + 1] = style.text end
	end
	for _, quality in ipairs(QUALITIES) do
		if b.wanted[quality.key] then more = more + 1 end
	end
	local text = #names == 0 and (more == 0 and "Any style" or "") or #names == 1 and names[1] or (#names .. " styles")
	if more == 0 then return text, #names > 0 end
	return text == "" and (more == 1 and "1 filter" or (more .. " filters")) or (text .. "  +" .. more), true
end

-- "dungeon", "raid", "zone", "listing" for the buttons' words.
local function Noun(which)
	if which == "dungeon" or which == "raid" or which == "zone" then return which end
	return "listing"
end

-- What the filters left out, by why, counted as the list is made; and what can't be read.
local hidden = { level = 0, class = 0, unclassed = 0, other = 0, foreign = 0 }

-- Where a value stands in a list of choices (the first when it isn't there).
local function IndexOf(list, value)
	for i, v in ipairs(list) do
		if v == value then return i end
	end
	return 1
end

local function CreateRow(content)
	local row = W.Row(content)
	row.padA, row.padMore = "Whisper", true
	row.class = W.ClassIcon(row, COL.ICON)
	row.class:SetPoint("LEFT", COL.ICON_X, 0)
	-- The left: the name, their level and class, what the post is, how long ago; under it the dungeon, then their words.
	row.name = W.Name(row, 13)
	row.info = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.chip = W.Chip(row)
	row.ago = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.dungeon = UI.Text(row, "", UI.TYPE.body, false, C.head)
	row.text = W.ChatText(row, C.text, true)
	row.text:SetWordWrap(false)
	row.top = W.Line(row, "TOPLEFT", COL.X, COL.TOP)
	row.foot = W.Line(row, "BOTTOMLEFT", COL.X, COL.FOOT)
	row.topFacts = { row.name, row.info, row.chip, row.ago }
	row.footFacts = { row.dungeon }
	-- The right: the seats; under them how near they are, then where the post came from.
	row.seats = W.Seats(row, 14)
	row.near = W.Near(row)
	row.source = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.right = W.Line(row, "TOPRIGHT", -COL.RIGHT, COL.TOP)
	row.under = W.Line(row, "BOTTOMRIGHT", -COL.RIGHT, COL.FOOT)
	row.rightFacts = { row.seats }
	row.underFacts = { row.near, row.source }
	-- Once asked, their standing takes the button's place.
	row.state = W.Chip(row)
	row.state:SetPoint("TOPRIGHT", -COL.EDGE, -5)

	-- A group can be asked for a spot; a player asked into your run, or invited outright. Quiet words, as on the
	-- Run tab: a list of them reads as a column, not a wall of buttons.
	row.action = W.Quiet(row, "Ask", function(self)
		local post = row.item
		if post.kind == "lfg" then
			People.Ask(post, nil)
		else
			People.AskToJoin(post)
		end
	end)
	row.action:SetGlyph("talk")
	row.action:SetPoint("TOPRIGHT", -COL.EDGE, -3)
	-- (What the whisper will say: only a hover can show it.)
	W.Tip(row.action, function() return row.item.kind == "lfg" and "Ask them to join you" or "Ask for a spot" end, function()
		local post = row.item
		if post.kind == "lfg" then return "Whispers: " .. Run.AskText(post, nil) end
		return "Whispers: " .. People.JoinText(post)
	end)
	row.invite = W.Quiet(row, "Invite", function() People.Invite(row.item.name) end)
	row.invite:SetGlyph(Shy.Skin.GLYPH.invite)
	row.invite:SetPoint("BOTTOMRIGHT", -COL.EDGE, 3)

	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			W.PersonMenu(self, self.item.name, self.item)
		else
			People.Ensure(self.item.name, self.item)
			Shy.UI.Whisper(self.item.name)
		end
	end)
	row:HookScript("OnEnter", function(self)
		local name, opts = W.PostDetails(self.item, HINTS)
		UI.Tip(self, name, nil, opts)
	end)
	row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	return row
end

local UpdateRow
-- The clock's turn for a row: its age says the next thing.
local function Again(row) UpdateRow(row, row.item) end

function UpdateRow(row, post)
	local r, g, b = W.ClassColor(post.class)
	row.class:Set(post.class)
	row.name:SetText(post.name)
	row.name:SetTextColor(r, g, b)
	local info = W.LevelClass(post.level, post.class)
	row.info:SetText(info)
	row.info:SetShown(info ~= "")
	local group = post.kind == "lfm"
	local label = not group and "Player"
		or post.count and post.size and post.size > 0 and ("Group  " .. post.count .. "/" .. post.size)
		or "Group"
	row.chip:Set(label, group and GROUP or PLAYER)
	row.ago:SetText(ns.Ago(post.last))
	row.ago:Show()
	W.Clock(row, ns.AgoWait(post.last), Again)
	local dungeon = Board.DungeonText(post)
	row.dungeon:SetText(dungeon or "")
	row.dungeon:SetShown(dungeon ~= nil)
	row.text.words = post.text
	row.seats:Set(post)
	row.seats:Show()
	row.near:Set(Area(post))
	local source = W.Source(post)
	row.source:SetText(source or "")
	row.source:SetShown(source ~= nil)

	-- A player can be asked into your run (if there is one); a group for a spot.
	-- Someone ignored is shown as such, with nothing to press.
	local p = People.Get(post.name)
	local ignored = People.IsIgnored(post.name)
	local asked = p and p.status ~= "found" and p.status ~= "passed"
	local inGroup = p and p.status == "joined"
	row.action:SetShown(not ignored and not asked and (group or Run.Get() ~= nil))
	row.action:SetLabel(group and "Ask to join" or "Ask")
	row.action:SetOn(true)
	if asked and not ignored then
		local text, color = People.StatusText(p)
		row.state:Set(text, color)
	else
		row.state:Set(nil)
	end
	row.invite:SetShown(not ignored and not group and Run.CanInvite() and not inGroup)
	row.invite:SetOn(not (p and p.status == "invited"), "Invited. Waiting on them.")
	if ignored then row.chip:Set("Ignored", C.bad) end
	row:SetAlpha(ignored and 0.5 or 1)

	-- Each line within what really stands beside it.
	local width = row:GetWidth()
	local left = width - COL.X - COL.RIGHT - COL.CLEAR
	row.top:Lay(left, row.topFacts, nil, true)
	row.foot:Lay(left, row.footFacts, row.text)
	local button = row.state:IsShown() and W.Wide(row.state) or row.action:IsShown() and row.action.width or 0
	row.right:Lay(COL.RIGHT - COL.EDGE - (button > 0 and (button + W.LINE.GAP) or 0), row.rightFacts)
	row.under:Lay(COL.RIGHT - COL.EDGE - (row.invite:IsShown() and (row.invite.width + W.LINE.GAP) or 0), row.underFacts)
end

function Bt.Create(page)
	-- First row: kind, role, search, refresh
	local kinds = W.Segments(page, { "Everything", "Groups", "Players" }, function(i)
		B().kind = KINDS[i]
		ns.Changed()
	end)
	kinds:SetPoint("TOPLEFT", PAD, -ROW.FIRST)
	kinds:Select(IndexOf(KINDS, B().kind))

	local roles = W.Segments(page, { "Any role", "Tank", "Healer", "Damage" }, function(i)
		local b = B()
		b.role = ROLES[i]
		notice.text, notice.till = W.DropClashes(b.classes, b.role), GetTime() + NOTICE_SECONDS
		ns.Changed()
	end)
	roles:SetPoint("LEFT", kinds, "RIGHT", 14, 0)
	roles:Select(IndexOf(ROLES, B().role))
	for _, b in ipairs(roles.buttons) do
		W.Tip(b, "Role", "Groups with this role open, and players who can fill it. Chat posts that name no roles still show.")
	end

	-- (Refresh on the foot, with what the list holds.)
	local refresh = W.Button(page, "Refresh", 90, function() Search.Browse() end)
	W.PadKey(page, "Y", "Refresh", refresh)
	refresh:SetHeight(24)
	ns.Window.OnFoot(refresh, "RIGHT")
	refresh:SetMotionScriptsWhileDisabled(true)
	W.Tip(refresh, "Refresh", function()
		local finder = Search.finder
		local when = finder.when and finder.kind == ViewKind() and ("Last asked " .. W.When(finder.when) .. ". ") or ""
		return when .. "Asks the Group Finder again for " .. D.KindName(ViewKind()):lower() .. ". Listings update on their own after that. Chat posts show up as people post them."
	end)

	local find = UI.Input(page, nil, function() return typed end, function(v)
		typed = strtrim(v):lower()
		ns.Changed()
	end, { width = 180, live = true, placeholder = function() return "Search posts..." end })
	find:SetPoint("TOPRIGHT", -PAD, -ROW.FIRST)
	find:Refresh()

	-- Second row: category, dungeon, order, style
	local category = W.MenuButton(page, "", 130, function(root)
		root:CreateTitle("Category")
		for _, k in ipairs(D.kinds) do
			root:CreateRadio(k.name, function() return ViewKind() == k.kind end, function()
				ns.char.kind = k.kind
				B().dungeon = false
				Search.Look(k.kind)   -- from a click
				ns.Changed()
			end)
		end
	end, "Dungeons, raids, quest zones or custom listings, as the Group Finder sorts them. Pick one to search the Group Finder for it.")
	category:SetHeight(24)
	category:SetPoint("TOPLEFT", PAD, -ROW.SECOND)

	local which = W.MenuButton(page, "", 184, function(root)
		-- Those with posts right now, with a count; with levels picked, everything for them too.
		local counts = Search.Counts()
		local run = Run.Get()
		local mine = run and D.byKey[run.key]
		local view = ViewKind()
		local b = B()
		local low, high = Range()
		do
			root:CreateTitle("Which " .. Noun(view) .. "?")
			-- A row per dungeon: its range and size under the name, who's listed at the right. `lead` opens its line
			-- (your run's: the name alone is the label, so it is never cut).
			local function Pick(text, key, d, lead)
				local entry = root:CreateRadio(text, function() return b.dungeon == key end, function()
					b.dungeon = key
					ns.Changed()
				end)
				if not d then return end
				local sub = D.RangeText(d)
				if d.kind == "dungeon" then sub = sub .. "  \194\183  " .. d.size .. " players" end
				if d.group then sub = sub .. "  \194\183  " .. d.group end
				if lead then sub = sub ~= "" and (lead .. "  \194\183  " .. sub) or lead end
				if sub ~= "" then entry:SetSub(sub) end
				local c = counts[d.key]
				if c then
					local parts = {}
					if c.groups > 0 then parts[#parts + 1] = W.Plural(c.groups, "group") end
					if c.players > 0 then parts[#parts + 1] = W.Plural(c.players, "player") end
					entry:SetDetail(table.concat(parts, ", "))
				end
			end
			Pick("Any " .. Noun(view), false)
			if mine and mine.kind == view then Pick(mine.name, mine.key, mine, "Your run") end
			root:CreateDivider()
			for _, d in ipairs(D.OfKind(view)) do
				if d ~= mine and (counts[d.key] or (b.levels.on and Board.ForLevel(d, low, high))) then Pick(d.name, d.key, d) end
			end
		end
	end, "Posts for one dungeon, raid or zone. It lists the ones with posts right now, plus everything for the levels you picked.")
	which:SetHeight(24)
	which:SetPoint("LEFT", category, "RIGHT", 8, 0)

	local sort = W.MenuButton(page, "", 150, function(root)
		root:CreateTitle("Order")
		for i, option in ipairs(SORTS) do
			root:CreateRadio(option.text, function() return B().order == i end, function()
				B().order = i
				ns.Changed()
			end)
		end
	end, "Sort by newest, dungeon level, fullest group, highest level, style or who's nearest.")
	sort:SetHeight(24)
	sort:SetPoint("LEFT", which, "RIGHT", 8, 0)

	-- Three groups: the listing's style (the game's own names, straight under the title: a section there would join
	-- the title as one header), then what the group has and where posts come from under their sections. Clearing
	-- them is last, greyed while nothing is picked.
	local qualities = W.MenuButton(page, "", 150, function(root)
		local b = B()
		root:CreateTitle("Filters")
		for _, style in ipairs(Listing.STYLES) do
			root:CreateCheckbox(style.text, function() return b.styles[style.value] == true end, function()
				b.styles[style.value] = not b.styles[style.value] or nil
				ns.Changed()
			end)
		end
		root:CreateSection("The group")
		for _, quality in ipairs(QUALITIES) do
			root:CreateCheckbox(quality.text, function() return b.wanted[quality.key] == true end, function()
				b.wanted[quality.key] = not b.wanted[quality.key] or nil
				ns.Changed()
			end)
		end
		root:CreateSection("Posts")
		for _, option in ipairs(SOURCES) do
			root:CreateRadio(option.text, function() return b.source == option.value end, function()
				b.source = option.value
				ns.Changed()
			end)
		end
		root:CreateDivider()
		local clear = root:CreateButton("Clear filters", function()
			wipe(b.styles)
			wipe(b.wanted)
			b.source = false
			ns.Changed()
		end)
		if not (next(b.styles) or next(b.wanted) or b.source) then
			clear:SetEnabled(false)
			clear:SetTooltip("No filters are on.")
		end
	end, "Listing style, new players welcome, a guildmate or friend inside, a fresh run, or where posts come from. Only Group Finder listings carry these, so picking one hides chat posts.")
	qualities:SetHeight(24)
	qualities:SetPoint("LEFT", sort, "RIGHT", 8, 0)

	-- Third row: the levels (any, or a range that follows yours until you step it), then the classes of players.
	local LEVEL_TIP = { "Levels", "A player shows by their own level, a group by its dungeon's. Shift-click steps by five. The mouse wheel works too." }
	local anyLevel = W.Segments(page, { "Any level", "Levels" }, function(i)
		B().levels.on = i == 2
		ns.Changed()
	end)
	anyLevel:SetPoint("TOPLEFT", PAD, -ROW.THIRD)
	local lowStep = W.Stepper(page, function() return (Range()) end, function(delta) StepLevel("low", delta) end,
		{ min = 1, max = GetMaxPlayerLevel(), tip = LEVEL_TIP })
	lowStep:SetPoint("LEFT", anyLevel, "RIGHT", 10, 0)
	local to = UI.Text(page, "to", UI.TYPE.body, false, C.dim)
	to:SetPoint("LEFT", lowStep, "RIGHT", 8, 0)
	local highStep = W.Stepper(page, function() return select(2, Range()) end, function(delta) StepLevel("high", delta) end,
		{ min = 1, max = GetMaxPlayerLevel(), tip = LEVEL_TIP })
	highStep:SetPoint("LEFT", to, "RIGHT", 8, 0)
	local classes = W.ClassStrip(page, { picked = function() return B().classes end, role = function() return B().role end,
		toggle = function(class)
			local picked = B().classes
			picked[class] = not picked[class] or nil
			notice.text = nil
			ns.Changed()
		end })
	classes:SetPoint("LEFT", highStep, "RIGHT", ROW.STRIP, 0)
	Bt.strip = classes

	local list = W.List(page, ns.Window.WIDTH - PAD * 2, 300, 50, CreateRow, UpdateRow)
	list:SetPoint("TOPLEFT", PAD, -LIST_TOP)

	local summary = UI.Text(page, "", UI.TYPE.body, false, C.dim)
	summary:SetWordWrap(false)
	ns.Window.OnFoot(summary, "LEFT")

	-- The foot's words: a notice while it lasts, the counts, when the Group Finder was asked. Each whole while it fits
	-- beside Refresh, in that order. Said again only as a notice runs out or the age moves on.
	local said = { counts = {}, parts = {}, view = nil, room = ns.Window.WIDTH - PAD * 2 - 90 - W.LINE.GAP }
	local function Say(fs)
		local parts, finder = said.parts, Search.finder
		wipe(parts)
		local now, wait = GetTime(), nil
		if notice.text and now < notice.till then
			parts[1] = notice.text
			wait = notice.till - now
		end
		for _, part in ipairs(said.counts) do parts[#parts + 1] = part end
		if Listing.Available() and finder.when and finder.kind == said.view then
			parts[#parts + 1] = "Group Finder asked " .. W.When(finder.when)
			wait = math.min(wait or math.huge, ns.AgoWait(finder.when))
		end
		Bt.summary = W.Join(fs, parts, said.room)
		W.Clock(fs, wait, Say)
	end
	local function Searching() return Search.finder.state == "searching" end

	local empty = UI.Text(page, "", UI.TYPE.label, false, C.dim)
	empty:SetJustifyH("CENTER")
	empty:SetSpacing(4)
	empty:SetPoint("CENTER", 0, 0)

	-- Laid out for the room the page has: the list fills it under the filters.
	function page:Fit(w, h)
		if not (w and h) or w <= 0 or h <= 0 then return end
		list:Fit(w - PAD * 2, h - LIST_TOP - 8)
		empty:SetWidth(w - PAD * 2 - 80)
		said.room = w - PAD * 2 - 90 - W.LINE.GAP
	end
	-- Every filter at once back to the start, from the empty list itself: any level, every class, the order kept.
	local function ClearFilters()
		local b = B()
		b.kind, b.role, b.dungeon, b.source = false, false, false, false
		typed = ""
		wipe(b.styles)
		wipe(b.wanted)
		wipe(b.classes)
		b.levels.on, b.levels.low, b.levels.high = false, nil, nil
		notice.text = nil
		kinds:Select(1)
		roles:Select(1)
		find:Refresh()
		ns.Changed()
	end
	Bt.ClearFilters = ClearFilters
	local clear = W.Button(page, "Clear filters", 110, ClearFilters)
	clear:SetPoint("TOP", empty, "BOTTOM", 0, -12)
	clear:Hide()

	local function EmptyText(view, low, high)
		local b = B()
		local filtered = hidden.level + hidden.class + hidden.unclassed + hidden.other
		if filtered + hidden.foreign == 0 then
			local text = "Nothing for " .. D.KindName(view):lower() .. " yet.\nPosts like \"LFM Deadmines need tank\" and \"healer LFG\" from your channels show up as people post them."
			if Listing.Available() then
				text = text .. (Search.finder.kind == view and "\nThe Group Finder has no listing for this right now." or "\nPress Refresh for the Group Finder's listings.")
			end
			return text
		end
		local parts = {}
		if hidden.level > 0 then parts[#parts + 1] = W.Plural(hidden.level, "post") .. " outside " .. low .. "-" .. high end
		local classed = hidden.class + hidden.unclassed
		if classed > 0 then parts[#parts + 1] = W.Plural(classed, "player") .. " of other classes, or of a class not known" end
		if hidden.other > 0 then parts[#parts + 1] = W.Plural(hidden.other, "post") .. " hidden by your filters" end
		if hidden.foreign > 0 then
			parts[#parts + 1] = hidden.foreign .. " in a language you can't read (shown with \"Posts you can read\" off in the settings)"
		end
		-- (Class picks narrow players only: say so when they leave groups showing nowhere.)
		if next(b.classes) and b.kind ~= "lfg" then parts[#parts + 1] = "Your class picks only narrow players. Groups show whoever leads them." end
		return "Nothing matches.\n" .. table.concat(parts, "\n")
	end

	function page:Refresh()
		local b = B()
		local low, high = Range()
		local view = ViewKind()
		local all = Search.Everything()
		local rows, groups = {}, 0
		-- How many each of Everything, Groups and Players would show, with every other filter as it stands.
		local would = { lfm = 0, lfg = 0 }
		hidden.level, hidden.class, hidden.unclassed, hidden.other, hidden.foreign = 0, 0, 0, 0, 0
		for _, post in ipairs(all) do
			if not Board.Readable(post) then
				hidden.foreign = hidden.foreign + 1
			else
				local ok, why = Matches(post, low, high, view, true)
				if ok then
					would[post.kind] = (would[post.kind] or 0) + 1
					if b.kind and post.kind ~= b.kind then ok, why = false, "other" end
				end
				if ok then
					rows[#rows + 1] = post
					if post.kind == "lfm" then groups = groups + 1 end
				else
					hidden[why] = hidden[why] + 1
				end
			end
		end
		for i, kind in ipairs(KINDS) do
			local n = kind and would[kind] or (would.lfm + would.lfg)
			kinds:SetCount(i, n > 0 and n or nil)
		end
		local order = SORTS[b.order] and b.order or 1
		local key = SORTS[order].key
		-- (Each post's key once, not once a comparison.)
		local keys = {}
		for _, post in ipairs(rows) do keys[post] = key(post) end
		table.sort(rows, function(a, b)
			local ka, kb = keys[a], keys[b]
			if ka ~= kb then return ka > kb end
			if a.last ~= b.last then return a.last > b.last end
			return a.name < b.name
		end)
		list:SetData(rows)

		category:SetLabel(D.KindName(view))
		category:SetShown(#D.kinds > 1)
		local picked = b.dungeon and D.byKey[b.dungeon]
		if picked and picked.kind ~= view then
			b.dungeon, picked = false, nil
		end
		anyLevel:Select(b.levels.on and 2 or 1)
		lowStep:SetShown(b.levels.on)
		to:SetShown(b.levels.on)
		highStep:SetShown(b.levels.on)
		if b.levels.on then
			lowStep:Refresh()
			highStep:Refresh()
		end
		-- (Classes narrow players: no use with groups alone in view.)
		classes:SetShown(b.kind ~= "lfm")
		classes:Refresh()
		-- A filter that narrows the list shows its pick in the accent's light.
		which:SetLabel(picked and (picked.short or picked.name) or ("Any " .. Noun(view)), picked and C.hot or C.text)
		sort:SetLabel(SORTS[order].text, C.text)
		local label, picky = QualityLabel()
		qualities:SetLabel(label, picky and C.hot or C.text)

		refresh:SetShown(Listing.Available())
		W.Countdown(refresh, Search.LookLeft, Searching, "Refresh")
		-- (A category picked with the gamepad's own press couldn't search: Refresh does, and stands out till then.)
		refresh:SetPrimary(Search.finder.owed ~= nil)

		local players = #rows - groups
		local counts = said.counts
		wipe(counts)
		if #rows > 0 then
			counts[#counts + 1] = W.Plural(groups, "group")
			counts[#counts + 1] = W.Plural(players, "player")
		end
		if hidden.level > 0 then counts[#counts + 1] = hidden.level .. " outside " .. low .. "-" .. high end
		if hidden.unclassed > 0 then counts[#counts + 1] = hidden.unclassed .. " of unknown class" end
		said.view = view
		Say(summary)

		empty:SetShown(#rows == 0)
		Bt.why = #rows == 0 and EmptyText(view, low, high) or nil
		if Bt.why then empty:SetText(Bt.why) end
		local filtering = b.kind or b.role or b.dungeon or typed ~= "" or b.source or next(b.styles) or next(b.wanted)
			or next(b.classes) or b.levels.on
		clear:SetShown(#rows == 0 and filtering ~= nil and filtering ~= false)
	end

	-- Gamepad: First, Edge routing across the 3 filter rows + list + foot, and BACK to focus Search.
	UI.PadAction(page, "BACK", {
		text = function() return find:IsVisible() and "Search" or nil end,
		run = function() if find:IsVisible() then ns.Window.Focus(find) end end,
	})
	local function Row1()
		local out = {}
		for _, b in ipairs(kinds.buttons) do if b:IsVisible() then out[#out + 1] = b end end
		for _, b in ipairs(roles.buttons) do if b:IsVisible() then out[#out + 1] = b end end
		if find:IsVisible() then out[#out + 1] = find end
		return out
	end
	local function Row2()
		local out = {}
		for _, b in ipairs({ category, which, sort, qualities }) do
			if b:IsVisible() then out[#out + 1] = b end
		end
		return out
	end
	local function Row3()
		local out = {}
		for _, b in ipairs(anyLevel.buttons) do if b:IsVisible() then out[#out + 1] = b end end
		if lowStep.minus:IsVisible() then
			out[#out + 1] = lowStep.minus
			out[#out + 1] = lowStep.plus
			out[#out + 1] = highStep.minus
			out[#out + 1] = highStep.plus
		end
		if classes:IsVisible() then
			for _, b in ipairs(classes.buttons) do if b:IsVisible() then out[#out + 1] = b end end
		end
		return out
	end
	local function InSet(listOf, at)
		for i, b in ipairs(listOf) do if b == at then return i end end
	end
	function page:First()
		return list:First() or (clear:IsVisible() and clear) or kinds.buttons[1]
	end
	function page:Edge(dir, at)
		local box = ns.Window.Box()
		local idx = list:RowIndex(at)
		if idx then
			local row = list.rows[idx]
			if dir == "RIGHT" and at == row then
				local btn = (row.action and row.action:IsVisible() and row.action)
					or (row.invite and row.invite:IsVisible() and row.invite)
				if btn then return ns.Window.Focus(btn) end
				return true
			end
			if dir == "LEFT" and row and (at == row.action or at == row.invite) then
				if at == row.invite and row.action and row.action:IsVisible() then return ns.Window.Focus(row.action) end
				return ns.Window.Focus(row)
			end
			if dir == "RIGHT" and row and at == row.action and row.invite and row.invite:IsVisible() then
				return ns.Window.Focus(row.invite)
			end
			if dir == "UP" or dir == "DOWN" then
				if list:PadEdge(dir, at, box) then return true end
				if dir == "UP" then return ns.Window.Focus(Row3()[1] or Row2()[1] or Row1()[1]) or true end
				if dir == "DOWN" and refresh:IsVisible() then return ns.Window.Focus(refresh) end
				return true
			end
			return true
		end
		if at == clear then
			if dir == "UP" then return ns.Window.Focus(Row3()[1] or Row2()[1]) or true end
			if dir == "DOWN" and refresh:IsVisible() then return ns.Window.Focus(refresh) end
			return true
		end
		if at == refresh then
			if dir == "UP" then
				local r = list.rows[#list.items]
				return ns.Window.Focus((r and r:IsVisible() and r) or (clear:IsVisible() and clear) or Row3()[1]) or true
			end
			return true
		end
		local r1, r2, r3 = Row1(), Row2(), Row3()
		local i1, i2, i3 = InSet(r1, at), InSet(r2, at), InSet(r3, at)
		if i1 then
			if dir == "LEFT" or dir == "RIGHT" then
				local nxt = r1[dir == "RIGHT" and (i1 + 1) or (i1 - 1)]
				if nxt then return ns.Window.Focus(nxt) end
				return true
			end
			if dir == "DOWN" then return ns.Window.Focus(r2[1] or r3[1] or list:First()) or true end
			return true
		end
		if i2 then
			if dir == "LEFT" or dir == "RIGHT" then
				local nxt = r2[dir == "RIGHT" and (i2 + 1) or (i2 - 1)]
				if nxt then return ns.Window.Focus(nxt) end
				return true
			end
			if dir == "UP" then return ns.Window.Focus(r1[1]) or true end
			if dir == "DOWN" then return ns.Window.Focus(r3[1] or list:First() or (clear:IsVisible() and clear)) or true end
			return true
		end
		if i3 then
			if dir == "LEFT" or dir == "RIGHT" then
				local nxt = r3[dir == "RIGHT" and (i3 + 1) or (i3 - 1)]
				if nxt then return ns.Window.Focus(nxt) end
				return true
			end
			if dir == "UP" then return ns.Window.Focus(r2[1] or r1[1]) or true end
			if dir == "DOWN" then return ns.Window.Focus(list:First() or (clear:IsVisible() and clear)) or true end
			return true
		end
		return false
	end
end
