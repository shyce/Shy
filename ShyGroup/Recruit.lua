-- The Run tab.
--
-- Without a run it shows the start screen: everything you can run, and how many groups and players are after it.
-- With one, a band across the top shows the run and the group's seats. Below it on the left are your Group Finder
-- listing, your chat post and who answered. On the right are people and groups to ask.
--
-- The game only allows Who searches, Group Finder searches, listings, channel posts and role changes from a click or
-- a key press. Keep those calls in click handlers.

local ADDON, ns = ...
local T, D, W = ns.T, ns.Data, ns.W
local UI = Shy.UI
local C = UI.colors
local Run, People, Search, Board, Listing = ns.Run, ns.People, ns.Search, ns.Board, ns.Listing
local Rc = {}
ns.Recruit = Rc

local PAD, LEFT_W, GAP = 16, 264, 18
local RIGHT_X = PAD + LEFT_W + GAP
-- The page's size. page:Fit updates it when the window is resized.
local room = { w = ns.Window.WIDTH, h = ns.Window.HEIGHT - ns.Window.HEADER - ns.Window.FOOT }
local function PageW() return room.w - PAD * 2 end
local function RightW() return room.w - RIGHT_X - PAD end
-- NAME, LEVELS and NEED are the middle of each text line, down from the top. SEATS is the top of the seats.
-- IDENT is the least width for that text, CLEAR the gap between it and the seats.
local BAND = { H = 96, NAME = 20, LEVELS = 48, NEED = 75, SEATS = 8, IDENT = 300, CLEAR = 20, CHANGE = 86 }
-- Where both columns start, and a header's height.
local COLS = { TOP = BAND.H + 12, HEAD_H = 26 }
-- HEAD to END are down from the page's top. STYLE is the style button's width.
local LISTING = { HEAD = COLS.TOP, STATE = COLS.TOP + 34, ROLES = COLS.TOP + 50, ACT = COLS.TOP + 82, DESC = COLS.TOP + 110,
	END = COLS.TOP + 134, ICON = 14, STYLE = 118, STYLE_GAP = 8 }
-- The right column, down from the page's top.
local ROWS = { ROLES = COLS.TOP, CLASSES = COLS.TOP + 34, FIND = COLS.TOP + 35 }
local LIST_TOP = COLS.TOP + 68
-- ROW is a row's height, EMPTY where the text of an empty list starts. FULL_ is the "group is full" banner, HERE_ the
-- highlight on people in the run's zone.
local LIST = { ROW = 40, EMPTY = 64, EMPTY_GAP = 8, FULL = 34, FULL_GAP = 8, FULL_WASH = 0.12, FULL_EDGE = 3,
	HERE_WASH = 0.07, HERE_EDGE = 2 }
local FILTERS = { false, "tank", "healer", "dps", "groups" }
local GROUPS = 5   -- where "groups" is in FILTERS
-- Palette tables by reference, so they follow a theme change.
local GROUP, PLAYER = C.hot, C.good

local roleFilter = false   -- one of FILTERS
local filter, customName = "", ""   -- typed on the start screen: the search, and the name for a run of your own

---------------------------------------------------------------------------
-- The start screen
---------------------------------------------------------------------------

local ROW_H = 30
-- ASK, ROLES and KINDS are down from the top. THEIRS and REFRESH are button widths. THEIRS opens the default Group
-- Finder.
local START = { ASK = 16, ROLES = 14, KINDS = 56, THEIRS = 150, REFRESH = 90 }
local LIST_Y = 92

-- The Group Finder's categories. Custom is always offered, since your own run only needs a name.
local function KindList()
	local out = {}
	for _, k in ipairs(D.kinds) do out[#out + 1] = k end
	if not D.category.custom then out[#out + 1] = { kind = "custom", name = D.KIND_NAME.custom } end
	return out
end

-- The category the player picked, if the game offers it. Else Search.Kind picks one.
local function ViewKind()
	local kind = ns.char.kind
	if kind == "custom" or (kind and D.category[kind]) then return kind end
	return Search.Kind()
end

local function FinderOut() return Search.finder.state == "searching" end
local function WhoOut() return Search.who.state == "searching" end

local function Pick(key)
	Run.Start(key)
	Search.Auto()
end

-- A row on the start screen. An "activity" is a dungeon, raid or zone from the Group Finder.
-- STOPS are the columns for W.Line. GO is the space kept for the chevron.
local ACTIVITY = { X = 12, GO = 20, EDGE = 8, CHEVRON = 7, STOPS = { 0, 258, 328 } }

local function CreateActivityRow(content)
	local row = W.Row(content)
	row.padA = "Pick"
	row.name = UI.Text(row, "", UI.TYPE.label)
	row.range = UI.Text(row, "", UI.TYPE.body, false, C.dim)
	row.groups = W.Chip(row)
	row.players = W.Chip(row)
	row.mine = W.Chip(row)
	row.where = UI.Text(row, "", UI.TYPE.body, false, C.dim)
	row.line = W.Line(row, "LEFT", ACTIVITY.X, 0)
	-- In order of importance: W.Line drops the last ones first.
	row.facts = { row.name, row.range, row.groups, row.players, row.mine, row.where }
	row.go = row:CreateTexture(nil, "ARTWORK")
	UI.Mipped(row.go, Shy.Skin.GLYPH.chevron)
	row.go:SetSize(ACTIVITY.CHEVRON, ACTIVITY.CHEVRON)
	row.go:SetPoint("RIGHT", -ACTIVITY.EDGE - 4, 0)
	UI.Tint(row.go, C.dim)
	row:SetScript("OnClick", function(self, button)
		if button == "LeftButton" then Pick(self.item.key) end
	end)
	row:HookScript("OnEnter", function(self)
		local item = self.item
		local d = item.d
		local rows = {}
		for i, post in ipairs(Search.For(d.key)) do
			if i > 6 then
				rows[#rows + 1] = { text = "and more", quiet = true, indent = 1 }
				break
			end
			local group = post.kind == "lfm"
			local right = group and post.count and post.size and post.size > 0 and (post.count .. "/" .. post.size)
				or (not group and next(post.roles) and W.RoleWords(post.roles)) or ""
			rows[#rows + 1] = { glyph = "star", tint = group and GROUP or PLAYER, color = { W.ClassColor(post.class) },
				text = post.name .. (group and "'s group" or ""), right = right, rightColor = C.dim }
		end
		local note = d.kind == "raid" and (d.size .. " players") or (d.min .. "-" .. d.max)
		if d.group then note = note .. "  \194\183  " .. d.group end
		local text = #rows == 0 and "Nobody listed or posting for it right now. Pick it to recruit, or to list yourself." or nil
		UI.Tip(self, d.name, text, { width = 262, note = note,
			sections = #rows > 0 and { { title = "Listed and posting", rows = rows } } or nil })
	end)
	row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	return row
end

local function UpdateActivityRow(row, item)
	local d = item.d
	row.name:SetText(d.name)
	UI.Ink(row.name, item.fit and C.text or C.dim)
	row.range:SetText(d.kind == "raid" and (d.size .. " players") or (d.min .. "-" .. d.max))
	UI.Ink(row.range, item.above and C.alert or C.dim)
	row.where:SetText(d.group or "")
	row.where:SetShown(d.group ~= nil)
	row.range:Show()
	row.groups:Set(item.groups > 0 and W.Plural(item.groups, "group") or nil, GROUP)
	row.players:Set(item.players > 0 and W.Plural(item.players, "player") or nil, PLAYER)
	row.mine:Set(item.listed and "Your listing" or nil, C.good)
	row.line:Lay(row:GetWidth() - ACTIVITY.X - ACTIVITY.GO - ACTIVITY.EDGE * 2, row.facts, nil, true, ACTIVITY.STOPS)
	row:SetAlpha(item.fit and 1 or 0.6)
end

-- Sort order: your level, then below it (closest first), then above it.
local function Tier(item)
	return item.fit and 1 or item.below and 2 or 3
end

local function SortActivities(a, b)
	local ta, tb = Tier(a), Tier(b)
	if ta ~= tb then return ta < tb end
	if ta == 2 and a.d.max ~= b.d.max then return a.d.max > b.d.max end
	if a.d.min ~= b.d.min then return a.d.min < b.d.min end
	return a.d.name < b.d.name
end

local function CreateStart(page)
	local start = CreateFrame("Frame", nil, page)
	start:SetAllPoints()

	local ask = UI.Text(start, "What are you after?", UI.TYPE.banner, true)
	ask:SetPoint("TOPLEFT", PAD, -START.ASK)
	local roles = W.RoleToggles(start, 20)
	roles:SetPoint("TOPRIGHT", -PAD, -START.ROLES)
	local play = UI.Text(start, "You play", UI.TYPE.note, false, C.dim)
	play:SetPoint("RIGHT", roles, "LEFT", -10, 0)
	local theirs = W.Button(start, "Default Group Finder", START.THEIRS, function() Listing.OpenBlizzard() end)
	theirs:SetHeight(24)
	W.Tip(theirs, "Default Group Finder", "Opens the game's window, where you can write a description or make a custom listing.")
	local kindList = KindList()
	local labels = {}
	for i, k in ipairs(kindList) do labels[i] = k.name end
	local kinds = W.Segments(start, labels, function(i)
		ns.char.kind = kindList[i].kind
		Search.Look(ns.char.kind)
		ns.Changed()
	end)
	kinds:SetPoint("TOPLEFT", PAD, -START.KINDS)
	local find = UI.Input(start, nil, function() return filter end, function(v)
		filter = strtrim(v):lower()
		ns.Changed()
	end, { width = 180, live = true, placeholder = function() return "Search..." end })
	find:SetPoint("TOPRIGHT", -PAD, -START.KINDS)
	find:Refresh()

	local list = W.List(start, PageW(), room.h - LIST_Y - 8, ROW_H, CreateActivityRow, UpdateActivityRow)
	list:SetPoint("TOPLEFT", PAD, -LIST_Y)
	local empty = UI.Text(start, "", UI.TYPE.label, false, C.dim)
	empty:SetJustifyH("CENTER")
	empty:SetPoint("CENTER", list, "CENTER", 0, 0)

	-- The Custom category has a name box in place of the list.
	local custom = CreateFrame("Frame", nil, start)
	custom:SetPoint("TOPLEFT", PAD, -LIST_Y)
	custom:SetPoint("TOPRIGHT", -PAD, -LIST_Y)
	custom:SetHeight(120)
	local nameBox = UI.Input(custom, "Name your run", function() return customName end, function(v) customName = v end,
		{ width = 300, maxLetters = 40, placeholder = function() return "Elite quests in Westfall" end,
			desc = "Your chat post and whispers use this name." })
	nameBox:SetPoint("TOPLEFT", 0, 0)
	local go = W.Button(custom, "Start", 90, function()
		local name = strtrim(customName)
		Pick("custom")
		Run.Get().name = name ~= "" and name or "Group"
		ns.Changed()
	end, true)
	go:SetHeight(24)
	go:SetPoint("BOTTOMLEFT", nameBox, "BOTTOMRIGHT", 10, 0)
	local note = UI.Text(custom, "The Group Finder lists it under Custom. You type its description in the default window.", UI.TYPE.body, false, C.dim)
	note:SetPoint("TOPLEFT", nameBox, "BOTTOMLEFT", 0, -10)
	note:SetPoint("RIGHT", custom, "RIGHT")
	note:SetJustifyH("LEFT")

	local foot = UI.Text(start, "", UI.TYPE.body, false, C.dim)
	ns.Window.OnFoot(foot, "LEFT")
	local refresh = W.Button(start, "Refresh", START.REFRESH, function() Search.Browse() end)
	W.PadKey(start, "Y", "Refresh", refresh)
	refresh:SetHeight(24)
	ns.Window.OnFoot(refresh, "RIGHT")
	ns.Window.OnFoot(theirs, "RIGHT", ns.Window.PAD + START.REFRESH + 6)
	refresh:SetMotionScriptsWhileDisabled(true)
	W.Tip(refresh, "Refresh", "Asks the Group Finder again. Listings update automatically after that.")

	-- Returns the status text, and the time of the search if it's about one.
	local function Foot(kind)
		local finder = Search.finder
		if not Listing.Available() then return "You can't use the Group Finder here. Chat posts still show." end
		if finder.state == "searching" then return "Asking the Group Finder..." end
		if finder.state == "failed" then return "The Group Finder didn't answer. Press Refresh to try again." end
		if finder.kind ~= kind or not finder.when then return "Press Refresh to see who's listed for " .. D.KindName(kind):lower() .. "." end
		local groups, players = 0, 0
		for _, post in ipairs(finder.all) do
			if post.kind == "lfm" then groups = groups + 1 else players = players + 1 end
		end
		return W.Plural(groups, "group") .. " and " .. W.Plural(players, "player") .. " listed for " .. D.KindName(kind):lower(), finder.when
	end
	-- Say writes the status and runs again whenever its age changes.
	local said = { parts = {} }
	local function Say(fs)
		local text, when = Foot(said.kind)
		said.parts[1], said.parts[2] = text, when and W.When(when) or nil
		W.Join(fs, said.parts, PageW() - START.REFRESH - START.THEIRS - 6 - W.LINE.GAP)
		W.Clock(fs, when and ns.AgoWait(when) or nil, Say)
	end

	function start:Fit()
		list:Fit(PageW(), room.h - LIST_Y - 8)
	end

	UI.PadAction(start, "BACK", {
		text = function() return find:IsVisible() and "Search" or nil end,
		run = function() if find:IsVisible() then ns.Window.Focus(find) end end,
	})
	local function InSet(t, at)
		for i, v in ipairs(t) do if v == at then return i end end
	end
	-- Gamepad: First is where it starts. Edge(dir, at) moves it from the control `at`, and returns whether it handled
	-- the move.
	function start:First()
		if custom:IsVisible() then return nameBox end
		return list:First() or roles.buttons[1]
	end
	function start:Edge(dir, at)
		local box = ns.Window.Box()
		if list:RowIndex(at) then
			if dir == "UP" or dir == "DOWN" then
				if list:PadEdge(dir, at, box) then return true end
				if dir == "UP" then return ns.Window.Focus(kinds.buttons[kinds.selected or 1] or kinds.buttons[1]) or true end
				return ns.Window.Focus((refresh:IsVisible() and refresh) or (theirs:IsVisible() and theirs)) or true
			end
			return true
		end
		local ri = InSet(roles.buttons, at)
		if ri then
			if dir == "LEFT" or dir == "RIGHT" then
				local nxt = roles.buttons[dir == "RIGHT" and (ri + 1) or (ri - 1)]
				if nxt and nxt:IsVisible() then return ns.Window.Focus(nxt) end
				return true
			end
			if dir == "DOWN" then return ns.Window.Focus(kinds.buttons[kinds.selected or 1] or kinds.buttons[1]) or true end
			return true
		end
		local row2 = {}
		for _, b in ipairs(kinds.buttons) do if b:IsVisible() then row2[#row2 + 1] = b end end
		if find:IsVisible() then row2[#row2 + 1] = find end
		local ki = InSet(row2, at)
		if ki then
			if dir == "LEFT" or dir == "RIGHT" then
				local nxt = row2[dir == "RIGHT" and (ki + 1) or (ki - 1)]
				if nxt then return ns.Window.Focus(nxt) end
				return true
			end
			if dir == "UP" then return ns.Window.Focus(roles.buttons[1]) or true end
			if dir == "DOWN" then return ns.Window.Focus(custom:IsVisible() and nameBox or list:First()) or true end
			return true
		end
		if at == nameBox or at == go then
			if dir == "LEFT" and at == go then return ns.Window.Focus(nameBox) end
			if dir == "RIGHT" and at == nameBox then return ns.Window.Focus(go) end
			if dir == "UP" then return ns.Window.Focus(kinds.buttons[kinds.selected or 1] or kinds.buttons[1]) or true end
			if dir == "DOWN" then return ns.Window.Focus((refresh:IsVisible() and refresh) or (theirs:IsVisible() and theirs)) or true end
			return true
		end
		if at == theirs or at == refresh then
			if dir == "LEFT" and at == refresh and theirs:IsVisible() then return ns.Window.Focus(theirs) end
			if dir == "RIGHT" and at == theirs and refresh:IsVisible() then return ns.Window.Focus(refresh) end
			if dir == "UP" then
				local last = list.rows[#list.items]
				return ns.Window.Focus(custom:IsVisible() and go or (last and last:IsVisible() and last) or kinds.buttons[1]) or true
			end
			return true
		end
		return false
	end

	function start:Refresh()
		roles:Refresh()
		local kind = ViewKind()
		for i, k in ipairs(kindList) do
			if k.kind == kind and kinds.selected ~= i then kinds:Select(i) end
		end
		local isCustom = kind == "custom"
		list:SetShown(not isCustom)
		find:SetShown(not isCustom)
		custom:SetShown(isCustom)
		if isCustom then
			nameBox:Refresh()
			empty:Hide()
		else
			local level = UnitLevel("player")
			local counts = Search.Counts()
			local listed = {}
			for _, d in ipairs(Listing.Dungeons()) do listed[d.key] = true end
			local rows = {}
			for _, d in ipairs(D.OfKind(kind)) do
				if filter == "" or d.name:lower():find(filter, 1, true) then
					local c = counts[d.key]
					local fit = D.Fits(d, level)
					rows[#rows + 1] = { key = d.key, d = d, groups = c and c.groups or 0, players = c and c.players or 0,
						listed = listed[d.key] or false, fit = fit, below = not fit and level > d.max, above = not fit and level < d.min }
				end
			end
			table.sort(rows, SortActivities)
			list:SetData(rows)
			empty:SetShown(#rows == 0)
			empty:SetText(filter ~= "" and "Nothing by that name." or "Nothing to pick here.")
		end
		said.kind = kind
		Say(foot)
		local can = Listing.Available() and not isCustom
		refresh:SetShown(can)
		-- Moves to the corner when Refresh is hidden.
		theirs:ClearAllPoints()
		ns.Window.OnFoot(theirs, "RIGHT", can and (ns.Window.PAD + START.REFRESH + 6) or nil)
		W.Countdown(refresh, Search.LookLeft, FinderOut, "Refresh")
		-- `owed`: a category picked from a menu with the gamepad, which the game doesn't let search. Refresh can.
		refresh:SetPrimary(Search.finder.owed ~= nil)
	end
	return start
end

---------------------------------------------------------------------------
-- The run: the band across the top, and the foot
---------------------------------------------------------------------------

local seatPick   -- function(role) for a click on an open seat, set by CreateRight
local FOOT = { H = 24, END = 90, CHECK = 90, RAID = 76, GAP = 6 }
local footTaken = FOOT.END   -- the width of the buttons showing, so the status text ends before them

-- Each Create function below returns a block with :Refresh(run).

-- The band. The seats take the width they need, and the run's name, levels and missing roles get the rest.
local function CreateBand(main)
	local block = {}
	local band = CreateFrame("Frame", nil, main)
	band:SetPoint("TOPLEFT", PAD, 0)
	band:SetPoint("TOPRIGHT", -PAD, 0)
	band:SetHeight(BAND.H)
	local rule = band:CreateTexture(nil, "ARTWORK")
	UI.Paint(rule, C.border, UI.RULE.line)
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT")
	rule:SetPoint("BOTTOMRIGHT")

	-- Two sizes: the small one is for a name that doesn't fit in the big one.
	local runName = UI.Text(band, "", UI.TYPE.badge, true)
	runName:SetPoint("LEFT", band, "TOPLEFT", 0, -BAND.NAME)
	runName:SetJustifyH("LEFT")
	runName:SetWordWrap(false)
	local runNameSmall = UI.Text(band, "", UI.TYPE.title, true)
	runNameSmall:SetPoint("LEFT", band, "TOPLEFT", 0, -BAND.NAME)
	runNameSmall:SetJustifyH("LEFT")
	runNameSmall:SetWordWrap(false)

	-- Click the name of your own run to rename it. Enter or a click elsewhere saves.
	local editing = false
	local nameBox = UI.Input(band, nil, function() return Run.Get().name end, function(v)
		Run.Get().name = strtrim(v) ~= "" and strtrim(v) or "Group"
		editing = false
		ns.Changed()
	end, { width = BAND.IDENT, maxLetters = 40 })
	nameBox:SetPoint("LEFT", band, "TOPLEFT", 0, -BAND.NAME)
	nameBox:Hide()
	-- Refreshes right away, because a hidden box can't take focus.
	local function Edit(on)
		editing = on
		local run = Run.Get()
		if run then block:Refresh(run) end
	end
	nameBox.box:HookScript("OnEditFocusLost", function()
		if editing then Edit(false) end
	end)
	local function Rename()
		Edit(true)
		nameBox.box:SetFocus()
	end
	local rename = CreateFrame("Button", nil, band)
	rename.line = rename:CreateTexture(nil, "ARTWORK")
	UI.Paint(rename.line, C.hot)
	rename.line:SetHeight(1)
	rename.line:SetPoint("TOPLEFT", rename, "BOTTOMLEFT", 0, -1)
	rename.line:SetPoint("TOPRIGHT", rename, "BOTTOMRIGHT", 0, -1)
	rename.line:Hide()
	rename:SetScript("OnClick", Rename)
	rename:SetScript("OnEnter", function(self) self.line:Show() end)
	rename:SetScript("OnLeave", function(self) self.line:Hide() end)
	W.Tip(rename, "Rename", "Your chat post and whispers use this name.")

	local levels = UI.Text(band, "Levels", UI.TYPE.body, false, C.dim)
	levels:SetPoint("LEFT", band, "TOPLEFT", 0, -BAND.LEVELS)
	local LEVEL_TIP = { "Levels", "Who you search for, and who shows here. Shift-click steps by five, and the mouse wheel works too." }
	local minLevel = W.Stepper(band, function() return Run.Get().min end, function(delta) Run.AdjustLevel("min", delta) end,
		{ min = 1, max = GetMaxPlayerLevel(), tip = LEVEL_TIP })
	minLevel:SetPoint("LEFT", levels, "RIGHT", 8, 0)
	local to = UI.Text(band, "to", UI.TYPE.body, false, C.dim)
	to:SetPoint("LEFT", minLevel, "RIGHT", 8, 0)
	local maxLevel = W.Stepper(band, function() return Run.Get().max end, function(delta) Run.AdjustLevel("max", delta) end,
		{ min = 1, max = GetMaxPlayerLevel(), tip = LEVEL_TIP })
	maxLevel:SetPoint("LEFT", to, "RIGHT", 8, 0)
	-- Changing the run keeps your group's roles and your conversations.
	local change = W.MenuButton(band, "Change", BAND.CHANGE, function(root)
		local run = Run.Get()
		root:CreateTitle("What are you running?")
		if run and run.key == "custom" then
			root:CreateButton("Rename this run", Rename)
			root:CreateDivider()
		end
		W.RunWriter(root)
	end)
	change:SetHeight(W.STEPPER.HEIGHT)
	change:SetPoint("LEFT", maxLevel, "RIGHT", 12, 0)

	local count = UI.Text(band, "", UI.TYPE.title, true)
	count:SetPoint("LEFT", band, "TOPLEFT", 0, -BAND.NEED)
	local need = UI.Text(band, "", UI.TYPE.note, false, C.dim)
	need:SetPoint("LEFT", count, "RIGHT", 8, 0)
	need:SetWordWrap(false)
	local words = {}

	local lineup = W.Lineup(band, { role = function() return roleFilter end,
		pick = function(role) if seatPick then seatPick(role) end end })
	lineup:SetPoint("TOPRIGHT", 0, -BAND.SEATS)
	Rc.lineup = lineup

	function block:Refresh(run)
		local wide = lineup:Set(run, PageW() - BAND.IDENT - BAND.CLEAR)
		local ident = PageW() - wide - BAND.CLEAR
		local custom = run.key == "custom"
		if not custom then editing = false end
		runName:SetText(run.name)
		runNameSmall:SetText(run.name)
		local big = runName:GetStringWidth() <= ident
		runName:SetShown(big and not editing)
		runNameSmall:SetShown(not big and not editing)
		Rc.runName = big and runName or runNameSmall
		nameBox:SetShown(editing)
		if editing then
			nameBox:SetWidth(ident)
			nameBox:Refresh()
		end
		rename:SetShown(custom and not editing)
		rename:ClearAllPoints()
		rename:SetAllPoints(Rc.runName)
		minLevel:Refresh()
		maxLevel:Refresh()

		local n = Run.Count()
		local full = n >= run.size
		count:SetText(n .. "/" .. run.size)
		UI.Ink(count, full and C.good or C.text)
		local missing = not full and Run.NeedText() or nil
		local room = ident - math.ceil(count:GetStringWidth()) - 8
		words[1] = full and "Your group is full" or missing and ("Still need " .. missing) or "Every role is covered"
		-- Too long? Drop "Still need".
		if W.Join(need, words, room) == "" and missing then
			words[1] = missing
			W.Join(need, words, room)
		end
		UI.Ink(need, full and C.good or C.dim)
	end
	return block
end

-- The buttons at the bottom right of the window.
local function CreateFoot(main)
	local block = {}
	local finish = W.Button(main, "End run", FOOT.END, function() end)
	finish:SetHeight(FOOT.H)
	ns.Window.OnFoot(finish, "RIGHT")
	UI.Twice(finish, function() Run.Stop() end)
	W.Tip(finish, "End run", "Clears this run, its conversations and your Group Finder listing. Asks first.")
	local roleCheck = W.Button(main, "Role check", FOOT.CHECK, function() Run.RoleCheck() end)
	roleCheck:SetHeight(FOOT.H)
	roleCheck:SetPoint("RIGHT", finish, "LEFT", -FOOT.GAP, 0)
	W.Tip(roleCheck, "Role check", "Starts a role check. Each answer replaces that player's guessed role.")
	local raid = W.Button(main, "To raid", FOOT.RAID, function() C_PartyInfo.ConvertToRaid() end)
	raid:SetHeight(FOOT.H)
	W.Tip(raid, "Make it a raid", "Converts your party to a raid so more than five can join.")

	function block:Refresh(run)
		local check = Run.CanRoleCheck()
		local toRaid = run.size > 5 and IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player")
		roleCheck:SetShown(check)
		raid:SetShown(toRaid)
		raid:ClearAllPoints()
		raid:SetPoint("RIGHT", check and roleCheck or finish, "LEFT", -FOOT.GAP, 0)
		footTaken = FOOT.END + (check and (FOOT.CHECK + FOOT.GAP) or 0) + (toRaid and (FOOT.RAID + FOOT.GAP) or 0)
	end
	return block
end

---------------------------------------------------------------------------
-- The run: the left column
---------------------------------------------------------------------------

-- Your Group Finder listing. Hidden where the Group Finder isn't available.
local function CreateListing(left)
	local block = {}
	local header = UI.Header(left, "Group Finder", LEFT_W)
	header:SetPoint("TOPLEFT", 0, -LISTING.HEAD)
	local card = CreateFrame("Frame", nil, left)
	card:SetPoint("TOPLEFT", 0, -LISTING.HEAD - COLS.HEAD_H)
	card:SetSize(LEFT_W, LISTING.END - LISTING.HEAD - COLS.HEAD_H)

	local state = UI.Text(card, "", UI.TYPE.body)
	state:SetPoint("LEFT", left, "TOPLEFT", 0, -LISTING.STATE)
	state:SetJustifyH("LEFT")
	state:SetWordWrap(false)
	local roles = W.RoleToggles(card, LISTING.ICON)
	roles:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -LISTING.ROLES)

	-- Style, new players and voice chat are also in the settings.
	local style = W.MenuButton(card, "", LISTING.STYLE, function(root)
		root:CreateTitle("Listing style")
		for _, choice in ipairs(Listing.STYLES) do
			root:CreateRadio(choice.text, function() return T.db.playstyle == choice.value end, function()
				Listing.Choose("playstyle", choice.value)
			end)
		end
	end, "What kind of group you want. To change it on a listing that's up, remove it and list again.")
	style:SetHeight(20)
	style:SetPoint("RIGHT", left, "TOPLEFT", LEFT_W, -LISTING.STATE)
	style.tag = "listing style"

	local more = UI.MenuButton(card, { height = 18, plate = false, menu = { fit = true }, write = function(root)
		root:CreateTitle("Your listing")
		root:CreateCheckbox("New players welcome", function() return T.db.friendly end, function()
			Listing.Choose("friendly", not T.db.friendly)
		end)
		local voice = root:CreateButton("Voice chat")
		for _, each in ipairs(Listing.Voices()) do
			voice:CreateRadio(each.text, function() return T.db.voice == each.value end, function()
				Listing.Choose("voice", each.value)
			end)
		end
		root:CreateDivider()
		-- Addons can't write a description. It's typed in the default window, which only shows the box while you're
		-- listed.
		if Listing.State() ~= "none" then
			root:CreateButton("Description", function() Listing.OpenDescription() end)
				:SetValue(Listing.Comment() and "Written" or "None")
		end
		if Listing.State() == "run" and Listing.Behind() then
			local remove = root:CreateButton("Remove listing", function() Listing.Remove() end)
			remove:SetDanger()
			remove:SetConfirm("Remove it?")
		end
		root:CreateSection("Game windows")
		root:CreateButton("Group Finder", function() Listing.OpenBlizzard() end)
	end })
	more:SetGlyph(Shy.Skin.GLYPH.gear)
	more:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 2)
	more.tag = "listing menu"
	W.Tip(more, "Your listing", "New players, voice chat and its description. The default Group Finder is in here too.")

	local act = W.Button(card, "", LEFT_W, function(self)
		if self.remove then Listing.Remove() else Listing.Post() end
	end, true)
	act:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -LISTING.ACT)
	act:SetMotionScriptsWhileDisabled(true)
	W.Tip(act, function(self) return self.text:GetText() end, function(self)
		local run = Run.Get()
		if self.remove then return "Removes your Group Finder listing. Ending the run does this too." end
		if Listing.State() == "run" then return "Updates new players and voice chat on your listing." end
		if not Listing.CanEdit() then return "Only the group leader can list the group." end
		if run.key == "custom" then return "Opens the default Group Finder, where you type your listing's description." end
		if Run.IsFull() then return "Your group is full." end
		if Listing.State() == "other" then return "Your listing is for something else. This lists you for " .. run.name .. " instead." end
		local who = IsInGroup(LE_PARTY_CATEGORY_HOME) and "your group" or "you"
		local zone = run.quest and Run.Dungeon()
		if zone then
			return "Lists " .. who .. " under " .. zone.name .. " in the Group Finder's " .. D.KindName("zone") .. ", as "
				.. Listing.StyleName() .. ". That's where people look for " .. run.name .. "."
		end
		return "Lists " .. who .. " in the Group Finder for " .. run.name .. ", as " .. Listing.StyleName()
			.. ". Groups and players listed for it show up here as they come."
	end)

	local desc = CreateFrame("Button", nil, card)
	desc:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -LISTING.DESC)
	desc:SetSize(LEFT_W, 14)
	desc.text = W.ChatText(desc, C.dim, true)
	desc.text:SetPoint("LEFT")
	desc.text:SetWidth(LEFT_W)
	desc.text:SetWordWrap(false)
	desc:SetScript("OnClick", function() Listing.OpenDescription() end)
	desc:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
	desc:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
	-- The row cuts a long description, so the tooltip has all of it.
	W.Tip(desc, "Description", function()
		local comment = Listing.Comment()
		local how = "Click to type it in the default Group Finder window."
		return comment and (comment .. "\n\n" .. how) or how
	end)

	-- Fills `parts` and returns the text's color. listing: from Listing.State.
	local parts = {}
	local function StateText(run, listing)
		parts[1], parts[2], parts[3] = nil, nil, nil
		if listing == "run" then
			local roles = not IsInGroup(LE_PARTY_CATEGORY_HOME) and W.RoleWords(Listing.Roles()) or ""
			parts[1] = IsInGroup(LE_PARTY_CATEGORY_HOME) and "Group listed" or (roles ~= "" and ("Listed as " .. roles) or "Listed")
			-- The style button shows your setting. Only name the style here if you listed with another one.
			local up = Listing.Style()
			local name = Listing.StyleName(up)
			if name ~= "" and (run.key == "custom" or up ~= T.db.playstyle) then parts[2] = name end
			return C.good
		end
		if listing == "other" then
			local names = Listing.Dungeons()
			parts[1] = names[1] and ("Listed for " .. names[1].name) or "Listed for something else"
			if #names > 1 then parts[2] = "+" .. (#names - 1) end
			return C.alert
		end
		parts[1] = listing == "hidden" and "Listed, details hidden here" or "Not listed"
		return C.dim
	end

	function block:Refresh(run)
		local can = Listing.Available()
		header:SetShown(can)
		card:SetShown(can)
		if not can then return end
		roles:Refresh()
		local listing = Listing.State()
		local color = StateText(run, listing)
		-- A run of your own is listed from the default window, which has a separate style choice.
		local styled = run.key ~= "custom"
		style:SetShown(styled)
		style:SetLabel(Listing.StyleName())
		local room = LEFT_W - (styled and (LISTING.STYLE + LISTING.STYLE_GAP) or 0)
		if W.Join(state, parts, room) == "" then
			parts[1] = "Listed"   -- the longer text didn't fit
			W.Join(state, parts, room)
		end
		UI.Ink(state, color)
		local mine = Listing.CanEdit()
		local behind = Listing.Behind()
		act:SetShown(listing ~= "hidden")
		act.remove = listing == "run" and not behind
		if listing == "run" and behind then
			-- Your settings changed after you listed.
			act.text:SetText("Update listing")
			act:SetPrimary(true)
			act:SetOn(mine)
		elseif listing == "run" then
			act.text:SetText("Remove listing")
			act:SetPrimary(false)
			act:SetOn(mine)
		elseif listing == "other" then
			act.text:SetText("Update for " .. run.name)
			act:SetPrimary(true)
			act:SetOn(mine)
		else
			act.text:SetText(run.key == "custom" and "List in the default window" or Listing.Verb())
			act:SetPrimary(true)
			act:SetOn(mine and not Run.IsFull())
		end
		desc:SetShown(listing == "run" and mine)
		if listing == "run" then
			local comment = Listing.Comment()
			-- A quest is listed under its zone, so only the description can name it.
			desc.text:SetText(comment or (run.quest and ("Name " .. run.name .. " here...") or "Add a description..."))
		end
	end
	return block
end

-- Your chat post: a box to edit it, a preview and the Post button. Moves up where there's no Group Finder.
local function CreatePost(left)
	local block = {}
	local header = UI.Header(left, "Chat post", LEFT_W)
	local function Set(v)
		T.db.templates.post = v
		ns.Changed()
	end
	local wording = W.TextBox(left, LEFT_W, { min = 2, max = 3 }, function() return T.db.templates.post end, Set)
	wording:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -COLS.HEAD_H)
	W.Legend(wording.box, false)
	local words = W.MenuButton(left, "Words", 84, W.WordsWriter(wording.box, false, Set),
		"What each word in braces says right now. Click one to add it.")
	words:SetHeight(18)
	words:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, 1)
	local reset = W.Button(left, "Reset", 50, function() Set(T.defaults.templates.post) end)
	reset:SetHeight(18)
	reset:SetPoint("RIGHT", words, "LEFT", -6, 0)
	W.Tip(reset, "Reset", function() return "Back to the default wording: " .. T.defaults.templates.post end)
	local preview = W.TextView(left, LEFT_W, { min = 1, max = 4 }, C.text)
	preview:SetPoint("TOPLEFT", wording, "BOTTOMLEFT", 0, -6)
	preview:EnableMouse(true)   -- for its tooltip
	local post = W.Button(left, "Post", LEFT_W - 66, function() Run.Post() end, true)
	post:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, -8)
	local count = UI.Text(left, "", UI.TYPE.note, false, C.dim)
	count:SetPoint("RIGHT", post, "RIGHT", 64, 0)
	count:SetJustifyH("RIGHT")
	-- Counts down on the button until you can post again.
	local function Ready(button)
		local left = Run.PostLeft()
		local wait = math.ceil(left)
		button.text:SetText(wait > 0 and ("Posted  \194\183  again in " .. wait .. "s") or "Post in chat")
		button:SetOn(wait == 0 and not Run.IsFull(), Run.IsFull() and "Your group is full." or "Just posted. You can post again in a moment.")
		W.Clock(button, ns.CountWait(left), Ready)
	end
	W.Tip(preview, "What goes out", function()
		local n = #Run.PostFull()
		if n > Run.LIMIT then return "Chat fits " .. Run.LIMIT .. " characters. The red part won't be sent." end
		return "How your post looks in chat: " .. n .. " of " .. Run.LIMIT .. " characters."
	end)
	W.Tip(post, "Post in chat", function()
		local names = {}
		for _, channel in ipairs(Run.PostChannels()) do names[#names + 1] = channel.name end
		if #names == 0 then return "No channel to post in. Join LookingForGroup or pick channels in the settings." end
		return "Sends \"" .. Run.PostText() .. "\" to " .. table.concat(names, ", ") .. ". It updates as your group fills."
	end)

	local placed   -- the header's distance from the column's top
	-- Where the answers can start, measured the same way.
	function block:Bottom()
		return (placed or COLS.TOP) + COLS.HEAD_H + wording:GetHeight() + 6 + preview:GetHeight() + 8 + post:GetHeight()
	end
	function block:Refresh(run)
		local top = Listing.Available() and LISTING.END or COLS.TOP
		if placed ~= top then
			placed = top
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", 0, -top)
		end
		wording:Refresh()
		reset:SetShown(T.db.templates.post ~= T.defaults.templates.post)
		local full = Run.PostFull()
		local over = #full > Run.LIMIT
		preview:SetText(over and (full:sub(1, Run.LIMIT) .. UI.Wrap(C.bad, full:sub(Run.LIMIT + 1))) or full)
		count:SetText(#full .. "/" .. Run.LIMIT)
		UI.Ink(count, over and C.bad or C.dim)
		Ready(post)
	end
	return block
end

local ANSWERS = { GAP = 20, ROW = 26, ICON = 20, X = 28, LEAST = 60 }   -- hidden with less than LEAST of height

-- Everyone you asked or who wrote to you, in whatever height is left under the post.
local function CreateAnswers(left, post)
	local block = {}
	local header = UI.Header(left, "Answers", LEFT_W)
	local none = UI.Text(left, "People you ask show up here as they answer.", UI.TYPE.note, false, C.dim)
	none:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -COLS.HEAD_H - 4)
	none:SetWidth(LEFT_W)
	none:SetJustifyH("LEFT")
	local more = W.Quiet(left, "", function() ns.Window.SetOpen(true, ns.Window.REPLIES) end)
	local rows = {}
	local Update
	local function Again(row) Update(row, row.item) end
	function Update(row, p)
		row.item = p
		local r, g, b = W.ClassColor(p.class)
		row.class:Set(p.class)
		row.name:SetText(p.name)
		row.name:SetTextColor(r, g, b)
		local text, color = People.StatusText(p)
		row.chip:Set(text, color or C.dim)
		row.ago:SetText(ns.Ago(p.t))
		row.ago:Show()
		row.dot:SetShown(p.unread > 0)
		W.Clock(row, ns.AgoWait(p.t), Again)
		row.line:Lay(LEFT_W - ANSWERS.X - 8, row.facts, nil, true)
	end
	local function Row(i)
		local row = rows[i]
		if row then return row end
		row = CreateFrame("Button", nil, left)
		row.padMore = true
		row:SetSize(LEFT_W, ANSWERS.ROW)
		row:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -COLS.HEAD_H - (i - 1) * ANSWERS.ROW)
		row.light = UI.RowLight(row)
		row.class = W.ClassIcon(row, ANSWERS.ICON)
		row.class:SetPoint("LEFT", 2, 0)
		row.name = W.Name(row, 12)
		row.chip = W.Chip(row)
		row.ago = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		row.line = W.Line(row, "LEFT", ANSWERS.X, 0)
		row.facts = { row.name, row.chip, row.ago }
		row.dot = row:CreateTexture(nil, "OVERLAY")
		row.dot:SetSize(5, 5)
		row.dot:SetPoint("RIGHT", -3, 0)
		UI.Paint(row.dot, C.alert)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row:SetScript("OnEnter", function(self) self.light:Set(true, false) end)
		row:SetScript("OnLeave", function(self) self.light:Set(false, false) end)
		row:SetScript("OnClick", function(self, button)
			local p = self.item
			if button == "RightButton" then
				W.PersonMenu(self, p.name, p)
			elseif #p.thread > 0 then
				ns.Window.ShowThread(p.name)
			end
		end)
		W.PadRow(row)
		row.padA = function(self) return #self.item.thread > 0 and "Open" or false end
		rows[i] = row
		return row
	end

	function block:Refresh()
		local top = post:Bottom() + ANSWERS.GAP
		local tall = room.h - top - COLS.HEAD_H - 8
		local can = tall >= ANSWERS.LEAST
		header:SetShown(can)
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", 0, -top)
		-- Unread first, then newest.
		local list = {}
		if can then
			for _, p in pairs(People.All()) do
				if p.status ~= "found" and p.status ~= "joined" and p.status ~= "passed" then list[#list + 1] = p end
			end
			table.sort(list, function(a, b)
				if (a.unread > 0) ~= (b.unread > 0) then return a.unread > 0 end
				if a.t ~= b.t then return a.t > b.t end
				return a.name < b.name
			end)
		end
		local fits = math.max(1, math.floor(tall / ANSWERS.ROW))
		local shown = #list > fits and fits - 1 or #list   -- the last line is for `more`
		for i = 1, shown do
			local row = Row(i)
			Update(row, list[i])
			row:Show()
		end
		for i = shown + 1, #rows do
			rows[i]:Hide()
			W.Clock(rows[i], nil, Again)
		end
		none:SetShown(can and #list == 0)
		more:SetShown(can and #list > shown)
		if more:IsShown() then
			more:SetLabel((#list - shown) .. " more on Replies")
			more:ClearAllPoints()
			more:SetPoint("TOPLEFT", header, "TOPLEFT", -8, -COLS.HEAD_H - shown * ANSWERS.ROW - 2)
		end
	end
	Rc.answers = rows
	return block
end

---------------------------------------------------------------------------
-- The run: the right column, candidates and groups
---------------------------------------------------------------------------

-- Whether someone can play a role. Roles they offered count over what their class can do.
local function Can(row, role)
	if row.roles and next(row.roles) then return row.roles[role] or false end
	return D.CanFill(row.class, role)
end

-- The role to ask for: the role filter, else the first missing role they can fill.
local function RoleFor(row)
	if roleFilter and roleFilter ~= "groups" then return roleFilter end
	local missing = Run.Missing()
	for _, role in ipairs(D.ROLES) do
		if missing[role] > 0 and Can(row, role) then return role end
	end
end

local function Contains(list, value)
	for _, v in ipairs(list) do
		if v == value then return true end
	end
	return false
end

-- How many people Build left out. outside: of the run's levels. classes: not a class you picked. unclassed: class
-- unknown while you picked some. groups: groups outside the levels, from BuildGroups.
local hidden = { outside = 0, classes = 0, unclassed = 0, role = 0, groups = 0 }
-- How many people each role filter would show. here: how many are in the run's zone.
local tally = { all = 0, tank = 0, healer = 0, dps = 0, here = 0 }
-- A short message in the status text, shown until `till`.
local notice = { text = nil, till = 0 }
local NOTICE_SECONDS = 8

-- For sorting. nil means equally near.
local function Nearer(a, b)
	if a.near ~= b.near then return a.near < b.near end
	if a.gap ~= b.gap then return a.gap < b.gap end
	return nil
end

-- The people to show, best first. Someone found in several places gets one row.
-- rank: 1 posted for this dungeon, 2 Group Finder, 3 posted "lfg" without a dungeon, 4 Who, 5 Who but already in an
-- instance, 9 only a conversation.
-- The level and class filters never hide anyone you're already talking to. The role filter can.
local function Build()
	local run = Run.Get()
	local rows, byName = {}, {}
	local skip = { [ns.Me()] = true }
	for _, m in ipairs(Run.Members()) do skip[m.name] = true end

	-- source: the table with their class, level and area. from: shown as where we found them. detail: what they wrote.
	-- The best-ranked source sets from and detail.
	local function Row(name, source, rank, from, detail)
		if skip[name] then return nil end
		local row = byName[name]
		if not row then
			local p = People.Get(name)
			if (p and p.status == "passed") or People.IsIgnored(name) then
				skip[name] = true
				return nil
			end
			row = { name = name, person = p, rank = 10, class = p and p.class, level = p and p.level, area = Search.Where(name) }
			byName[name] = row
			rows[#rows + 1] = row
		end
		row.class, row.level = source.class or row.class, source.level or row.level
		row.area = source.area or source.zone or row.area
		if rank < row.rank then row.rank, row.from, row.detail = rank, from, detail end
		return row
	end

	for _, post in ipairs(Board.posts) do
		if post.kind == "lfg" and Board.Readable(post) then
			local forRun = Contains(post.keys, run.key)
			if forRun or #post.keys == 0 then
				local row = Row(post.name, post, forRun and 1 or 3, W.Source(post), post.text)
				if row then
					row.post, row.when = post, post.last
					if next(post.roles) then row.roles = post.roles end
				end
			end
		end
	end
	for _, c in ipairs(Search.Listed()) do
		local row = Row(c.name, c, 2, W.Source(c), c.text)
		if row then
			row.comment = c.text ~= "" and c.text or nil
			if next(c.roles) then row.roles = c.roles end
		end
	end
	for _, c in ipairs(Search.who.list) do
		local row = Row(c.name, c, c.busy and 5 or 4, "Who", nil)
		if row then
			row.busy = row.busy or c.busy
			row.guild = c.guild ~= "" and c.guild or row.guild
		end
	end
	-- People you've talked to stay listed after their post or listing is gone.
	for name, p in pairs(People.All()) do
		if p.status ~= "found" and p.status ~= "joined" then
			local last = p.thread[#p.thread]
			Row(name, p, 9, nil, p.post or (last and last.text) or nil)
		end
	end

	local out = {}
	local picked = next(run.classes) and run.classes
	hidden.outside, hidden.classes, hidden.unclassed, hidden.role = 0, 0, 0, 0
	tally.all, tally.tank, tally.healer, tally.dps, tally.here = 0, 0, 0, 0, 0
	for _, row in ipairs(rows) do
		local p = row.person
		local status = p and People.STATUS[p.status]
		-- 0: may still join, 1: not asked yet, 2: said no or can't join
		row.group = (status and status.live and 0) or (p and p.status ~= "found" and 2) or 1
		row.statusRank = status and status.rank or 99
		row.near, row.gap = W.NearRank(row.area)
		row.here = Search.InRunZone(run, row.area)
		local talking = p ~= nil and p.status ~= "found"
		if not talking and not Board.InRange(row.level, run.min, run.max) then
			hidden.outside = hidden.outside + 1
		elseif not talking and picked and not row.class then
			hidden.unclassed = hidden.unclassed + 1
		elseif not talking and picked and not picked[row.class] then
			hidden.classes = hidden.classes + 1
		else
			tally.all = tally.all + 1
			if row.here then tally.here = tally.here + 1 end
			for _, role in ipairs(D.ROLES) do
				if Can(row, role) then tally[role] = tally[role] + 1 end
			end
			if roleFilter and roleFilter ~= "groups" and not Can(row, roleFilter) then
				hidden.role = hidden.role + 1
			else
				out[#out + 1] = row
			end
		end
	end
	table.sort(out, function(a, b)
		if a.group ~= b.group then return a.group < b.group end
		if a.here ~= b.here then return a.here end
		if a.group ~= 1 and a.statusRank ~= b.statusRank then return a.statusRank < b.statusRank end
		if a.rank ~= b.rank then return a.rank < b.rank end
		local nearer = Nearer(a, b)
		if nearer ~= nil then return nearer end
		if (a.when or 0) ~= (b.when or 0) then return (a.when or 0) > (b.when or 0) end
		return a.name < b.name
	end)
	return out
end

-- Groups for this run that you could join: leaders in the run's zone first, then nearest, then newest.
local function BuildGroups()
	local run = Run.Get()
	local me = ns.Me()
	local rows = {}
	hidden.groups = 0
	for _, post in ipairs(Search.For(run.key)) do
		if post.kind == "lfm" and post.name ~= me then
			if Board.FitsLevel(post, run.min, run.max) then
				local row = { name = post.name, post = post, isGroup = true, class = post.class, level = post.level,
					area = post.area or Search.Where(post.name) or post.zone, person = People.Get(post.name),
					from = W.Source(post), detail = post.text }
				row.near, row.gap = W.NearRank(row.area)
				row.here = Search.InRunZone(run, row.area)
				rows[#rows + 1] = row
			else
				hidden.groups = hidden.groups + 1
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.here ~= b.here then return a.here end
		local nearer = Nearer(a, b)
		if nearer ~= nil then return nearer end
		if a.post.last ~= b.post.last then return a.post.last > b.post.last end
		return a.name < b.name
	end)
	return rows
end

-- Rows for people and groups

local INVITE_FIRST = { yes = true, wants = true }   -- statuses that get a filled Invite button
-- A row has two lines from X. TOP and FOOT are their middles, from the row's top and bottom. ASK is the filled button's
-- width. FULL_X is for the "group is full" banner.
local DETAIL = { ICON = 28, ICON_X = 10, X = 46, FULL_X = 12, TOP = -12, FOOT = 11, EDGE = 8, ASK = 72 }
local ASK_AGAIN = { no = true, declined = true, grouped = true, busy = true, offline = true, ignoring = true, left = true }

-- "ask" and "invite" are for people, "join" and "asked" for groups. nil: already invited, so no button.
local function RowAction(item)
	local status = item.person and item.person.status or "found"
	if item.isGroup then return (status == "found" or ASK_AGAIN[status]) and "join" or "asked" end
	if status == "invited" then return nil end
	if status == "found" or ASK_AGAIN[status] then return "ask" end
	return "invite"
end

local function CreateRow(content)
	local row = W.Row(content)
	row.padMore = true
	row.padA = function(self)
		local item = self.item
		if item.person and #item.person.thread > 0 then return "Open" end
		return item.isGroup and "Whisper" or false
	end
	-- Highlights someone in the run's zone.
	row.hereWash = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.hereWash:SetAllPoints()
	UI.Paint(row.hereWash, C.hot, LIST.HERE_WASH)
	row.hereEdge = row:CreateTexture(nil, "ARTWORK")
	row.hereEdge:SetWidth(LIST.HERE_EDGE)
	row.hereEdge:SetPoint("TOPLEFT")
	row.hereEdge:SetPoint("BOTTOMLEFT")
	UI.Paint(row.hereEdge, C.hot)
	row.class = W.ClassIcon(row, DETAIL.ICON)
	row.class:SetPoint("LEFT", DETAIL.ICON_X, 0)
	-- The top line. `roles` is for people, `seats` for groups.
	row.name = W.Name(row, 13)
	row.info = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.roles = W.Roles(row, 14)
	row.seats = W.Seats(row, 14)
	row.top = W.Line(row, "TOPLEFT", DETAIL.X, DETAIL.TOP)
	row.topFacts = { row.name, row.info, row.roles, row.seats }
	-- The bottom line. `detail` is what they wrote.
	row.near = W.Near(row)
	row.from = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.guild = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.detail = W.ChatText(row, C.dim, true)
	row.detail:SetWordWrap(false)
	row.foot = W.Line(row, "BOTTOMLEFT", DETAIL.X, DETAIL.FOOT)
	row.footFacts = { row.near, row.from, row.guild }

	-- Only someone who said yes or asked to join gets the filled button (`action`), so they stand out. The rest get
	-- `quiet`. UpdateRow sets `kind` on both.
	local function Act(self)
		local item = row.item
		if self.kind == "ask" then
			People.Ask(item, RoleFor(item))
		elseif self.kind == "join" then
			People.AskToJoin(item.post)
		elseif self.kind == "invite" then
			People.Invite(item.name)
		end
	end
	row.action = W.Button(row, "Invite", DETAIL.ASK, Act, true)
	row.action:SetPoint("RIGHT", -DETAIL.EDGE, 0)
	row.quiet = W.Quiet(row, "Ask", Act)
	row.quiet:SetPoint("RIGHT", -DETAIL.EDGE, 0)
	W.Tip(row.quiet, function(self)
		local item = row.item
		if self.dimmed then return nil end   -- a different tooltip shows the reason
		if self.kind == "ask" then return "Ask " .. item.name end
		if self.kind == "join" then return "Ask for a spot" end
		return nil
	end, function(self)
		local item = row.item
		if self.kind == "ask" then return "Whispers: " .. Run.AskText(item, RoleFor(item)) end
		if self.kind == "join" then return "Whispers: " .. People.JoinText(item.post) end
		return nil
	end)
	row.chip = W.Chip(row)

	row:SetScript("OnClick", function(self, button)
		local item = self.item
		if button == "RightButton" then
			W.PersonMenu(self, item.name, item.post or item)
		elseif item.person and #item.person.thread > 0 then
			ns.Window.ShowThread(item.name)
		elseif item.isGroup then
			People.Ensure(item.name, item.post)
			Shy.UI.Whisper(item.name)
		end
	end)
	row:HookScript("OnEnter", function(self)
		local item = self.item
		if item.isGroup then
			local name, opts = W.PostDetails(item.post)
			UI.Tip(self, name, nil, opts)
			return
		end
		-- Only what the row had no space for.
		local sections, rows = {}, {}
		local words = item.detail
		if words and words ~= "" and (not self.detail:IsShown() or self.detail.laidText ~= words) then
			rows[#rows + 1] = { glyph = item.comment and "note" or "talk", text = item.comment and words or ("\"" .. words .. "\"") }
		end
		local said = {}
		if item.area and not self.near:IsShown() then said[#said + 1] = item.area end
		if item.from and not self.from:IsShown() then said[#said + 1] = item.from end
		if item.guild and not self.guild:IsShown() then said[#said + 1] = "<" .. item.guild .. ">" end
		if item.post then said[#said + 1] = W.When(item.post.last) end
		if #said > 0 then rows[#rows + 1] = { text = table.concat(said, ", "), quiet = true, indent = #rows > 0 and 2 or 0 } end
		-- Skipped when `near` already says they're in a dungeon.
		if item.busy and not (self.near:IsShown() and W.NearRank(item.area) == Shy.Zone.INSIDE) then
			rows[#rows + 1] = { glyph = "clock", tint = C.alert, text = "Probably inside a dungeon right now.", color = C.alert }
		end
		if #rows > 0 then sections[1] = { rows = rows } end
		local who = not self.info:IsShown() and W.LevelClass(item.level, item.class) or ""
		UI.Tip(self, item.name, nil, { width = 262, color = { W.ClassColor(item.class) }, note = who ~= "" and who or nil,
			sections = sections })
	end)
	row:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	return row
end

local UpdateRow
-- For W.Clock, to update "Asked 2m".
local function Again(row) UpdateRow(row, row.item) end

function UpdateRow(row, item)
	local r, g, b = W.ClassColor(item.class)
	row.hereWash:SetShown(item.here == true)
	row.hereEdge:SetShown(item.here == true)
	row.class:Set(item.class)
	row.name:SetText(item.name)
	row.name:SetTextColor(r, g, b)
	local info = W.LevelClass(item.level, item.class)
	row.info:SetText(info)
	row.info:SetShown(info ~= "")
	row.roles:SetShown(not item.isGroup)
	row.seats:SetShown(item.isGroup == true)
	if item.isGroup then row.seats:Set(item.post) else row.roles:Set(function(role) return Can(item, role) end) end
	if row.roles.width == 0 then row.roles:Hide() end
	row.near:Set(item.area)
	row.from:SetText(item.from or "")
	row.from:SetShown(item.from ~= nil)
	row.guild:SetText(item.guild and ("<" .. item.guild .. ">") or "")
	row.guild:SetShown(item.guild ~= nil)
	row.detail.words = item.detail

	local p = item.person
	local status = p and People.STATUS[p.status]
	local waiting = status and status.text and (p.status == "asked" or p.status == "invited")
	if status and status.text then
		local text, color = People.StatusText(p)
		row.chip:Set(waiting and (text .. "  " .. ns.Ago(p.t)) or text, color)
	else
		row.chip:Set(nil)
	end
	W.Clock(row, waiting and ns.AgoWait(p.t) or nil, Again)

	local kind = RowAction(item)
	local first = kind == "invite" and INVITE_FIRST[p.status] == true
	local action, quiet = row.action, row.quiet
	action.kind, quiet.kind = kind, kind
	action:SetShown(first)
	quiet:SetShown(kind ~= nil and not first)
	if kind == "ask" then
		quiet:SetLabel("Ask")
		quiet:SetGlyph("talk")
		quiet:SetOn(not Run.IsFull(), "Your group is full.")
	elseif kind == "join" then
		quiet:SetLabel("Ask to join")
		quiet:SetGlyph("talk")
		quiet:SetOn(true)
	elseif kind == "asked" then
		quiet:SetLabel("Asked")
		quiet:SetGlyph(nil)
		quiet:SetOn(false, "You asked them for a spot. Their answer shows up in Replies.")
	elseif kind == "invite" then
		local can = Run.CanInvite() and not Run.IsFull()
		local why = Run.IsFull() and "Your group is full." or "Only the group leader or an assistant can invite."
		if first then
			action:SetOn(can, why)
		else
			quiet:SetLabel("Invite")
			quiet:SetGlyph(Shy.Skin.GLYPH.invite)
			quiet:SetOn(can, why)
		end
	end
	local shown = first and action or quiet
	local actionW = kind and (first and DETAIL.ASK or quiet.width) or 0
	row.chip:ClearAllPoints()
	if kind then
		row.chip:SetPoint("RIGHT", shown, "LEFT", -W.LINE.GAP, 0)
	else
		row.chip:SetPoint("RIGHT", -DETAIL.EDGE, 0)
	end
	-- Both lines end before the chip and the button.
	local taken = DETAIL.EDGE + (kind and (actionW + W.LINE.GAP) or 0) + (row.chip:IsShown() and (W.Wide(row.chip) + W.LINE.GAP) or 0)
	local room = row:GetWidth() - DETAIL.X - taken
	row.top:Lay(room, row.topFacts, nil, true)
	row.foot:Lay(room, row.footFacts, row.detail)
	row:SetAlpha((item.group == 2 or (item.busy and item.group == 1)) and 0.55 or 1)
end

-- Returns the status text in parts, most important first, and the seconds until a notice in it expires.
local status = { parts = {} }
local function SearchStatus()
	local who, finder = Search.who, Search.finder
	local parts = status.parts
	wipe(parts)
	if who.state == "searching" then parts[1] = who.zone and ("Searching " .. who.zone .. "...") or "Searching..." return parts end
	if who.state == "silent" then parts[1] = "The server didn't answer. Try again in a moment." return parts end
	if who.state == "done" then
		-- The server sends at most 50 results. `total` is how many there are.
		local n, where = who.found, who.zone and ("in " .. who.zone) or "online"
		parts[#parts + 1] = who.total > n and ("First " .. n .. " of " .. who.total .. " " .. where .. " at this level")
			or (n .. " " .. where .. " at this level")
	end
	local zone = not who.zone and Search.RunZone(Run.Get())
	if zone and tally.here > 0 then parts[#parts + 1] = tally.here .. " in " .. zone.name end
	if finder.state == "done" then parts[#parts + 1] = #Search.Listed() .. " in the Group Finder" end
	local run = Run.Get()
	if notice.text and GetTime() < notice.till then table.insert(parts, 1, notice.text) end
	local groups = roleFilter == "groups"
	local outside = groups and hidden.groups or hidden.outside
	if outside > 0 then
		parts[#parts + 1] = (groups and W.Plural(outside, "group") or tostring(outside)) .. " outside " .. run.min .. "-" .. run.max
	end
	if not groups and hidden.unclassed > 0 then parts[#parts + 1] = hidden.unclassed .. " of unknown class" end
	return parts, notice.text and GetTime() < notice.till and (notice.till - GetTime()) or nil
end

local function TogglePick(class)
	local picked = Run.Get().classes
	picked[class] = not picked[class] or nil
	notice.text = nil
	ns.Changed()
end

-- Also removes picked classes that can't play the role, and says so in the status text.
local function PickRole(role)
	roleFilter = role
	local dropped = W.DropClashes(Run.Get().classes, role)
	notice.text, notice.till = dropped, GetTime() + NOTICE_SECONDS
	ns.Changed()
end

local function CreateRight(main)
	local block = {}
	local right = CreateFrame("Frame", nil, main)
	right:SetPoint("TOPLEFT", RIGHT_X, 0)
	right:SetPoint("TOPRIGHT", -PAD, 0)
	right:SetHeight(10)

	local filter = W.Segments(right, { "Everyone", "Tanks", "Healers", "Damage", "Groups" }, function(i)
		PickRole(FILTERS[i])
	end)
	filter:SetPoint("TOPLEFT", 0, -ROWS.ROLES)
	W.Tip(filter.buttons[GROUPS], "Groups", "Groups for this run that you can ask for a spot.")
	local classes = W.ClassStrip(right, { picked = function() return Run.Get().classes end,
		role = function() return roleFilter end, toggle = TogglePick })
	classes:SetPoint("TOPLEFT", 0, -ROWS.CLASSES)
	Rc.strip = classes
	local find = W.Button(right, "Find people", 120, function() Search.Find(roleFilter ~= "groups" and roleFilter or nil) end, true)
	find:SetHeight(24)
	W.PadKey(main, "Y", "Find", find)
	-- Beside the classes, because the role filters fill the row above in a narrow window.
	find:SetPoint("TOPRIGHT", 0, -ROWS.FIND)
	W.Tip(find, "Find people", function()
		local zone = Search.NextZone()
		return "Searches " .. (zone or "who's online") .. " and the Group Finder for your levels, role and classes."
			.. (zone and " The next search looks everywhere." or "")
	end)

	-- A second click on a seat of the same role shows everyone again.
	seatPick = function(role)
		local to = roleFilter ~= role and role
		for i, value in ipairs(FILTERS) do
			if value == to then filter:Select(i) end
		end
		PickRole(to)
	end

	local searchStatus = UI.Text(right, "", UI.TYPE.body, false, C.dim)
	ns.Window.OnFoot(searchStatus, "LEFT")
	Rc.status = searchStatus
	searchStatus:SetJustifyH("LEFT")
	searchStatus:SetWordWrap(false)
	-- Runs again when a notice expires.
	local function Say(fs)
		local parts, wait = SearchStatus()
		W.Join(fs, parts, room.w - PAD * 2 - footTaken - W.LINE.GAP)
		W.Clock(fs, wait, Say)
	end

	-- A banner for when the group is full but people are still waiting on you.
	local full = CreateFrame("Frame", nil, right)
	full:SetPoint("TOPLEFT", 0, -LIST_TOP)
	full:SetPoint("TOPRIGHT", 0, -LIST_TOP)
	full:SetHeight(LIST.FULL)
	local wash = full:CreateTexture(nil, "BACKGROUND")
	wash:SetAllPoints()
	UI.Paint(wash, C.good, LIST.FULL_WASH)
	local edge = full:CreateTexture(nil, "ARTWORK")
	edge:SetWidth(LIST.FULL_EDGE)
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	UI.Paint(edge, C.good)
	local fullText = UI.Text(full, "Your group is full.", UI.TYPE.title, true, C.good)
	fullText:SetPoint("LEFT", DETAIL.FULL_X, 0)
	local tell = W.Button(full, "", 10, function()
		local waiting = People.Waiting()
		for i = 1, math.min(#waiting, 10) do
			People.Send(waiting[i].name, People.FullText(waiting[i].name))
			People.Pass(waiting[i].name)
		end
	end)
	tell:SetPoint("RIGHT", -6, 0)
	W.Tip(tell, "Let them know", function() return "Whispers everyone still waiting: " .. People.FullText() end)

	local list = W.List(right, RightW(), 100, LIST.ROW, CreateRow, UpdateRow)
	-- For an empty list.
	local emptyHead = UI.Text(right, "", UI.TYPE.lead, true)
	emptyHead:SetJustifyH("CENTER")
	local empty = UI.Text(right, "", UI.TYPE.body, false, C.dim)
	empty:SetWidth(RightW() - 80)
	empty:SetJustifyH("CENTER")
	empty:SetSpacing(4)
	empty:SetPoint("TOP", emptyHead, "BOTTOM", 0, -LIST.EMPTY_GAP)

	-- Clears the role and class filters. The levels belong to the run, so they stay.
	local clear = W.Button(right, "Show everyone", 110, function()
		wipe(Run.Get().classes)
		roleFilter, notice.text = false, nil
		filter:Select(1)
		ns.Changed()
	end)
	clear:Hide()

	-- The first line is the title.
	local function EmptyText(run)
		if roleFilter == "groups" then
			if hidden.groups > 0 then
				return W.Plural(hidden.groups, "group") .. " for " .. run.name .. " outside " .. run.min .. "-" .. run.max
					.. ".\nChange the run's levels to see them."
			end
			return "No groups for " .. run.name .. " yet.\nPress Refresh on the Browse tab to ask the Group Finder again."
		end
		local lines = {}
		if hidden.outside > 0 then lines[#lines + 1] = hidden.outside .. " outside " .. run.min .. "-" .. run.max .. ". Change the run's levels to see them." end
		if hidden.classes + hidden.unclassed > 0 then
			lines[#lines + 1] = (hidden.classes + hidden.unclassed) .. " of other or unknown classes."
		end
		if hidden.role > 0 then lines[#lines + 1] = hidden.role .. " who can't play that role." end
		if #lines > 0 then return "No one matches.\n" .. table.concat(lines, "\n") end
		if roleFilter then return "No one for that role yet.\nPress Find people to search for classes that can fill it." end
		return "No one yet.\nPress Find people to search for players in your level range.\nAnyone posting LFG in chat or listed in the Group Finder shows up here."
	end

	function block:Refresh(run)
		classes:SetShown(roleFilter ~= "groups")
		classes:Refresh()
		W.Countdown(find, Search.WhoLeft, WhoOut, "Find people")

		local waiting = Run.IsFull() and #People.Waiting() or 0
		local isFull = waiting > 0
		full:SetShown(isFull)
		tell:SetShown(waiting > 0)
		if waiting > 0 then
			tell.text:SetText(waiting == 1 and "Tell the 1 still waiting" or ("Tell the " .. math.min(waiting, 10) .. " still waiting"))
			tell:SetWidth(tell.text:GetStringWidth() + 24)
		end

		local groups = BuildGroups()
		local top = LIST_TOP + (isFull and (LIST.FULL + LIST.FULL_GAP) or 0)
		list:ClearAllPoints()
		list:SetPoint("TOPLEFT", 0, -top)
		list:Fit(RightW(), room.h - top - 8)
		empty:SetWidth(RightW() - 80)
		-- Both lists are built every time, for the counts on the filters.
		local people = Build()
		local rows = roleFilter == "groups" and groups or people
		for i, value in ipairs(FILTERS) do
			local n = value == "groups" and #groups or tally[value or "all"]
			filter:SetCount(i, n > 0 and n or nil)
		end
		list:SetData(rows)
		Say(searchStatus)
		emptyHead:SetShown(#rows == 0)
		empty:SetShown(#rows == 0)
		emptyHead:ClearAllPoints()
		emptyHead:SetPoint("TOP", list, "TOP", 0, -LIST.EMPTY)
		if #rows == 0 then
			local head, words = EmptyText(run):match("^([^\n]*)\n?(.*)$")
			emptyHead:SetText(head)
			empty:SetText(words)
		end
		local picky = roleFilter ~= "groups" and (roleFilter or next(run.classes)) and true or false
		clear:SetShown(#rows == 0 and picky)
		if clear:IsShown() then
			clear:ClearAllPoints()
			clear:SetPoint("TOP", empty, "BOTTOM", 0, -12)
		end
	end
	block.filter, block.classes, block.find, block.list, block.clear, block.tell = filter, classes, find, list, clear, tell
	return block
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function CreateMain(page)
	local main = CreateFrame("Frame", nil, page)
	main:SetAllPoints()
	local left = CreateFrame("Frame", nil, main)
	left:SetPoint("TOPLEFT", PAD, 0)
	left:SetSize(LEFT_W, 10)
	local seam = main:CreateTexture(nil, "ARTWORK")
	UI.Paint(seam, C.border, UI.RULE.faint)
	seam:SetWidth(1)
	seam:SetPoint("TOPLEFT", PAD + LEFT_W + GAP / 2, -BAND.H)
	seam:SetPoint("BOTTOM", main, "BOTTOM", 0, 0)
	-- Refreshed in this order: `foot` sets footTaken for `right`, and the answers go below `post`.
	local band, foot, listing = CreateBand(main), CreateFoot(main), CreateListing(left)
	local post = CreatePost(left)
	local right = CreateRight(main)
	local blocks = { band, foot, listing, post, CreateAnswers(left, post), right }
	function main:Refresh()
		local run = Run.Get()
		for _, block in ipairs(blocks) do block:Refresh(run) end
	end

	-- Gamepad. padMem keeps the last control used in each column, to come back to it.
	local padMem = {}
	local function PadIn(f, parent)
		while f do
			if f == parent then return true end
			f = f:GetParent()
		end
		return false
	end
	-- Adds every visible button and edit box inside `frame` to `out`.
	local function Collect(frame, out)
		for _, kid in ipairs({ frame:GetChildren() }) do
			if kid:IsVisible() then
				if kid:IsObjectType("Button") or kid:IsObjectType("EditBox") then
					local w, h = kid:GetSize()
					if w > 4 and h > 4 then out[#out + 1] = kid end
				end
				Collect(kid, out)
			end
		end
	end
	-- The left column's controls, top to bottom.
	local function LeftStops()
		local out = {}
		Collect(left, out)
		table.sort(out, function(a, b)
			local ta, tb = a:GetTop() or 0, b:GetTop() or 0
			if math.abs(ta - tb) > 6 then return ta > tb end
			return (a:GetLeft() or 0) < (b:GetLeft() or 0)
		end)
		return out
	end
	local function RightTarget()
		if padMem.right and padMem.right:IsVisible() then return padMem.right end
		return right.list:First() or (right.clear:IsVisible() and right.clear) or right.find
	end
	local function LeftTarget()
		if padMem.left and padMem.left:IsVisible() then return padMem.left end
		return LeftStops()[1]
	end
	function main:First()
		return right.list:First() or right.find
	end
	function main:Edge(dir, at)
		local box = ns.Window.Box()
		local idx = right.list:RowIndex(at)
		if idx then
			local row = right.list.rows[idx]
			if dir == "RIGHT" and at == row then
				-- At most one of the two is shown (UpdateRow).
				local button = row.action:IsVisible() and row.action or row.quiet
				if button:IsVisible() then return ns.Window.Focus(button) end
			end
			if dir == "LEFT" and at ~= row and row then
				return ns.Window.Focus(row)
			end
			if dir == "UP" or dir == "DOWN" then
				if right.list:PadEdge(dir, at, box) then return true end
				if dir == "UP" then
					padMem.right = at
					local up = (right.tell:IsVisible() and right.tell)
						or (right.classes:IsVisible() and right.classes.buttons[1])
						or right.filter.buttons[1]
					return ns.Window.Focus(up) or true
				end
				if dir == "DOWN" then
					padMem.right = at
					-- Down to the buttons at the bottom of the window.
					local stops = {}
					Collect(main, stops)
					for _, s in ipairs(stops) do
						if s:GetParent() == main and s:IsVisible() and (s:GetBottom() or 999) < (right.list:GetBottom() or 0) then
							return ns.Window.Focus(s)
						end
					end
				end
				return true
			end
			if dir == "LEFT" then
				padMem.right = at
				return ns.Window.Focus(LeftTarget() or RightTarget()) or true
			end
			return true
		end
		if PadIn(at, left) then
			padMem.left = at
			local stops = LeftStops()
			for i, s in ipairs(stops) do
				if s == at then
					if dir == "UP" or dir == "DOWN" then
						local nxt = stops[dir == "DOWN" and (i + 1) or (i - 1)]
						if nxt then return ns.Window.Focus(nxt) end
						return true
					end
					if dir == "RIGHT" then return ns.Window.Focus(RightTarget()) or true end
					return true
				end
			end
			return true
		end
		if PadIn(at, right.filter) then
			local btns = right.filter.buttons
			for i, b in ipairs(btns) do
				if b == at then
					if dir == "LEFT" or dir == "RIGHT" then
						local nxt = btns[dir == "RIGHT" and (i + 1) or (i - 1)]
						if nxt and nxt:IsVisible() then return ns.Window.Focus(nxt) end
						if dir == "LEFT" then return ns.Window.Focus(LeftTarget()) or true end
						return true
					end
					if dir == "DOWN" then
						return ns.Window.Focus((right.classes:IsVisible() and right.classes.buttons[1]) or right.find or right.list:First()) or true
					end
					return true
				end
			end
			return true
		end
		if PadIn(at, right.classes) or at == right.find then
			local row = {}
			if right.classes:IsVisible() then
				for _, b in ipairs(right.classes.buttons) do if b:IsVisible() then row[#row + 1] = b end end
			end
			if right.find:IsVisible() then row[#row + 1] = right.find end
			for i, b in ipairs(row) do
				if b == at then
					if dir == "LEFT" or dir == "RIGHT" then
						local nxt = row[dir == "RIGHT" and (i + 1) or (i - 1)]
						if nxt then return ns.Window.Focus(nxt) end
						if dir == "LEFT" then return ns.Window.Focus(LeftTarget()) or true end
						return true
					end
					if dir == "UP" then return ns.Window.Focus(right.filter.buttons[1]) or true end
					if dir == "DOWN" then return ns.Window.Focus(right.list:First() or (right.clear:IsVisible() and right.clear)) or true end
					return true
				end
			end
			return true
		end
		if at == right.clear then
			if dir == "LEFT" then return ns.Window.Focus(LeftTarget()) or true end
			if dir == "UP" then return ns.Window.Focus(right.find) or true end
			return true
		end
		return false
	end
	return main
end

function Rc.Create(page)
	local start = CreateStart(page)
	local main = CreateMain(page)
	function page:Fit(w, h)
		if not (w and h) or w <= 0 or h <= 0 then return end
		room.w, room.h = w, h
		start:Fit()
		if self:IsShown() then self:Refresh() end
	end
	function page:First()
		return Run.Get() and main:First() or start:First()
	end
	function page:Edge(dir, at)
		if Run.Get() then return main:Edge(dir, at) end
		return start:Edge(dir, at)
	end
	function page:Refresh()
		local run = Run.Get()
		start:SetShown(not run)
		main:SetShown(run ~= nil)
		if run then main:Refresh() else start:Refresh() end
	end
end
