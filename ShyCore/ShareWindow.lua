-- The window for Shy.Share, with three pages:
--   Copy mine        what your code will hold, with a checkbox per subject, then the code to copy
--   Take a code      paste a code, see who it's from and what it would change. It goes into a new profile.
--   From a profile   the same for another of your profiles, but it changes the profile you're on
-- While a taken setup can still be undone, a line above every page offers "Go back to mine" and "Keep it".
--
--   Shy.Share.Window.Open(page, code)   page: "copy", "code" or "profile" (nil: the last one). code: a code to paste
--   Shy.Share.Window.IsOpen()   .Close()
--   .Paste(text, now)           reads a code a moment later, or at once with `now`
--   .From(profile)              picks the profile to take from
--   .Tick(key, on)   .TickPart(name, on)   the checkbox of a subject, or of one addon's settings, on the page shown
--   .Agree(on)                  "Take the rest", for a code that can't be taken completely
--   .Name(text)                 the new profile's name
--   .Make() -> code             your setup with the copy page's checkboxes. nil when it's too long.
--   .Lay()                      draws the page again
--   .State() -> the window, the page shown, its state, its rows
--   .room                       the section in the Profile room
-- Commands: /shy share, and /shy share <code>.
local Shy = Shy
local S, P, UI = Shy.Share, Shy.Profiles, Shy.UI
local C = UI.colors
local core = Shy.core

local W = {}
S.Window = W

-- ROW: height of a checkbox row. LINE: of a text line under it. IN: their indent. WORDS: where a row's right text may
-- start. LIST: the list's most height. PER_LINE: addons per line on the copy page. WAIT: seconds before a paste is read.
local K = {
	WIDTH = 540, PAD = 16, GAP = 8, TEXT = UI.TYPE.body, SMALL = UI.TYPE.note, ROW = 22, LINE = 17, IN = 22, WORDS = 190, LIST = 306, BUTTON = 24,
	GO = 130, BAND = 32, BOX = 14, NAME = 170, PER_LINE = 5, WAIT = 0.05,
}
local PAGES = { "copy", "code", "profile" }
local LABELS = { "Copy mine", "Take a code", "From a profile" }
local SAY = {
	copy = "A code holds your look, positions and settings. Your names, gold, notes, keys and macros never go in.",
	code = "Paste a code. Nothing changes until you take it.",
	profile = "Copy the look, positions or settings of another profile into the one you're on.",
	noProfile = "You have no other profile to take from.",
	empty = "That profile holds nothing for the features you have on.",
	chat = "Chat cuts a long code short. Paste it here.",
	big = "Your setup is too big for one code. Leave a subject out.",
	trying = "Keep it or go back first.",
	agree = "Tick Take the rest first.",
	same = "Nothing in it differs from yours.",
}

local win, open
local at = "copy"
local rows = {}
-- Per page. off, parts: subjects and addons that are unchecked. rest: "Take the rest" is checked. said: a message for the
-- footer. Copy also has `code`. The other two have pack, plan (S.Plan) and why (why there's none). Code has text, name.
local state = {
	copy = { off = {} },
	code = { off = {}, parts = {}, text = "", rest = false },
	profile = { off = {}, parts = {}, rest = false },
}

---------------------------------------------------------------------------
-- A page's checkboxes, as picks for Shy.Share
---------------------------------------------------------------------------

-- For S.Pack: { [subject] = true or false }.
local function Sends()
	local picks = {}
	for _, subject in ipairs(S.SUBJECTS) do picks[subject.key] = not state.copy.off[subject.key] end
	-- Without ShyDock there's no screen layout to send.
	if not Shy.Console.Present() then picks.console = false end
	if not S.LayoutSent() then picks.layout = false end
	return picks
end

-- For S.Take: the same, but `settings` is { [addon] = false } with the addons to leave out.
local function Takes(st)
	local picks = {}
	for _, subject in ipairs(S.SUBJECTS) do picks[subject.key] = not st.off[subject.key] end
	if picks.settings then
		picks.settings = {}
		for name in pairs(st.parts) do picks.settings[name] = false end
	end
	return picks
end

-- Whether a checked addon only waits (part.waits: it's off now, and its settings apply once it's on). That alone is
-- reason enough to take a code.
local function Waits(plan, st)
	if st.off.settings then return false end
	for _, group in ipairs(plan.groups) do
		for _, part in ipairs(group.parts) do
			if part.waits and not st.parts[part.name] then return true end
		end
	end
	return false
end

-- Your other profiles, for the dropdown.
local function Others()
	local items = {}
	for _, entry in ipairs(P.List()) do
		if not (entry.current or entry.new) and entry.name ~= P.Current() then items[#items + 1] = { value = entry.name, text = P.Label(entry) } end
	end
	return items
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function Row(i)
	local row = rows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, win.list.content)
	row.check = UI.Checkbox(row, "", function() return row.on ~= nil and row.on() == true end, function(v)
		if row.put then row.put(v) end
	end, { box = K.BOX, size = K.TEXT })
	row.line = UI.Text(row, "", K.SMALL, false, C.dim)
	row.line:SetJustifyH("LEFT")
	row.line:SetWordWrap(false)
	row.words = UI.Text(row, "", K.SMALL, false, C.dim)
	row.words:SetJustifyH("RIGHT")
	row.words:SetWordWrap(false)
	row.words:SetPoint("RIGHT", row, "RIGHT", -6, 0)
	rows[i] = row
	return row
end

-- item: { kind = "subject" | "part" | "line", title, words = the text at the right, on(), put(v), color }. A line has no
-- checkbox. Returns the row's height.
local function Fill(row, item, y, width)
	local subject, part = item.kind == "subject", item.kind == "part"
	local tall = (subject or part) and K.ROW or K.LINE
	row.item, row.on, row.put = item, item.on, item.put
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", win.list.content, "TOPLEFT", 0, -y)
	row:SetSize(width, tall)
	row.check:SetShown(subject or part)
	row.line:SetShown(not (subject or part))
	if subject or part then
		row.check:ClearAllPoints()
		row.check:SetPoint("LEFT", row, "LEFT", part and K.IN or 0, 0)
		row.check.text:SetText(item.title)
		row.check:SetWidth(K.BOX + 6 + math.ceil(row.check.text:GetStringWidth()))
		row.check:Refresh()
		row.words:SetText(item.words or "")
		row.words:ClearAllPoints()
		row.words:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		row.words:SetPoint("LEFT", row, "LEFT", K.WORDS, 0)
		UI.Ink(row.words, item.color or C.dim)
		row.words:Show()
	else
		row.words:Hide()
		row.line:ClearAllPoints()
		row.line:SetPoint("LEFT", row, "LEFT", K.IN, 0)
		row.line:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		row.line:SetText(item.title)
		UI.Ink(row.line, item.color or C.dim)
	end
	row:Show()
	return tall
end

local Refresh

-- The copy page's items. Under Settings, lines with each addon and how many settings of it you changed.
local function CopyItems()
	local st = state.copy
	local holds = S.Holds(S.Pack())
	local words = { look = holds.look, places = holds.places, layout = holds.layout, console = holds.console, parts = holds.partsOn,
		settings = holds.settings }
	local items = {}
	for _, subject in ipairs(S.SUBJECTS) do
		local key = subject.key
		-- "console": ShyDock's screen layout. "layout": the game's Edit Mode layout, not sent while ShyDock is used.
		if (key ~= "console" or Shy.Console.Present()) and (key ~= "layout" or holds.layout) then
			items[#items + 1] = { kind = "subject", title = subject.title, words = words[key],
				on = function() return not st.off[key] end,
				put = function(v) W.Tick(key, v) end }
			if key == "settings" and not st.off.settings then
				local line = {}
				for _, part in ipairs(holds.parts) do
					if part.n > 0 then
						line[#line + 1] = part.title .. " " .. part.n
						if #line == K.PER_LINE then
							items[#items + 1] = { kind = "line", title = table.concat(line, ", ") }
							line = {}
						end
					end
				end
				if #line > 0 then items[#items + 1] = { kind = "line", title = table.concat(line, ", ") } end
			end
		end
	end
	return items
end

-- The items of the other two pages, from S.Plan.
local function PlanItems(plan, st)
	local items = {}
	for _, group in ipairs(plan.groups) do
		local key = group.key
		local n = group.n
		items[#items + 1] = { kind = "subject", title = group.title, words = n > 0 and Shy.Count(n, "change") or group.none,
			color = n > 0 and C.text or C.dim,
			on = function() return not st.off[key] end,
			put = function(v) W.Tick(key, v) end }
		for _, line in ipairs(group.lines) do items[#items + 1] = { kind = "line", title = line } end
		for _, part in ipairs(group.parts) do
			local name = part.name
			items[#items + 1] = { kind = "part", title = part.title, words = part.words, color = part.waits and C.alert or C.dim,
				on = function() return not st.off[key] and not st.parts[name] end,
				put = function(v) W.TickPart(name, v) end }
		end
	end
	return items
end

---------------------------------------------------------------------------
-- What the controls do
---------------------------------------------------------------------------

-- Sets a page's pack and plan, and resets its checkboxes. pack nil: nothing to take, and `why` is the message.
local function Planned(st, pack, why)
	st.pack, st.why = pack, why
	st.plan = pack and S.Plan(pack) or nil
	st.off, st.parts, st.rest, st.said = {}, {}, false, nil
	if st == state.code and st.plan and not st.name then st.name = S.NameFree() end
end

local reading = false
local Reader = Shy.Clocked("Share: a code read", function()
	reading = false
	local st = state.code
	local text = strtrim(st.text or "")
	if text == "" then
		Planned(st, nil, nil)
	else
		Planned(st, S.Read(text))
	end
	if open then W.Lay() end
end)

function W.Paste(text, now)
	state.code.text = type(text) == "string" and text or ""
	if now then return Reader() end
	if reading then return end
	reading = true
	C_Timer.After(K.WAIT, Reader)
end

function W.From(profile)
	local st = state.profile
	st.from = profile
	local pack = profile and S.Of(profile) or nil
	Planned(st, pack, profile and not pack and SAY.empty or nil)
	if open then W.Lay() end
end

function W.Tick(key, on)
	local st = state[at]
	st.off[key] = not on or nil
	st.code, st.said = nil, nil
	if open then W.Lay() end
end

function W.TickPart(name, on)
	local st = state[at]
	if not st.parts then return end
	st.parts[name] = not on or nil
	st.said = nil
	if open then Refresh() end
end

function W.Agree(on)
	state[at].rest = on == true
	state[at].said = nil
	if open then Refresh() end
end

function W.Name(text)
	state.code.name = strtrim(text or "")
	state.code.said = nil
	if open then Refresh() end
end

function W.Make()
	local st = state.copy
	local code = S.Code(S.Pack(Sends()))
	if #code > S.LIMIT.code then
		st.code, st.said = nil, SAY.big
	else
		st.code, st.said = code, nil
	end
	if open then
		W.Lay()
		if st.code then
			win.out.box:SetFocus()
			win.out.box:HighlightText()
		end
	end
	return st.code
end

---------------------------------------------------------------------------
-- Taking, keeping, going back
---------------------------------------------------------------------------

local function Take()
	local st = state[at]
	if not st.plan then return end
	local ok, why = S.Take(st.plan, Takes(st), st.name, st.rest)
	if not ok then
		st.said = why
		return Refresh()
	end
	local trying = S.Trying()
	if at == "code" then
		core:Print(("you're trying it as profile %s. Yours is kept: go back to it any time with /shy share."):format(trying and trying.to or st.name))
		st.text, st.name = "", nil
		Planned(st, nil, nil)
	else
		core:Print(("you took part of profile %s. One press in /shy share takes it back."):format(st.from or ""))
		W.From(st.from)
	end
	W.Lay()
end

local function Back()
	local ok, why = S.Back()
	if not ok then
		core:Print(why)
	else
		core:Print("your setup is back as it was.")
	end
	if state.profile.from then W.From(state.profile.from) end
	if state.code.pack then Planned(state.code, state.code.pack, nil) end
	if open then W.Lay() end
end

local function Keep()
	local trying = S.Trying()
	S.Settle()
	if trying and trying.mode == "code" then core:Print(("it's yours now, as profile %s."):format(trying.to or "")) end
	if open then W.Lay() end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

-- Updates the checkboxes, and the footer: the button and the text beside it.
function Refresh()
	local st = state[at]
	local trying = S.Trying()
	for _, row in ipairs(rows) do
		if row:IsShown() and row.check:IsShown() then row.check:Refresh() end
	end
	if at == "copy" then
		win.go:SetLabel("Copy my setup")
		local any = false
		for _, on in pairs(Sends()) do any = any or on end
		win.go:SetUsable(any)
		win.sum:SetText(st.said or st.code and ("%d letters. Press Ctrl+C, then paste it to a friend."):format(#st.code) or "")
		UI.Ink(win.sum, st.said and C.alert or C.dim)
		return
	end
	win.go:SetLabel("Take it")
	local plan = st.plan
	if not plan then
		win.go:SetUsable(false)
		win.sum:SetText("")
		return
	end
	local n = S.Counted(plan, Takes(st))
	local words = n == 0 and SAY.same or (n == 1 and "1 thing changes." or ("%d things change."):format(n))
	if at == "code" then
		words = words .. " It goes into a new profile. Yours stays as it is."
	else
		words = words .. " One press takes it back."
	end
	local can, why = true, nil
	if trying then
		can, why = false, SAY.trying
	elseif #plan.problems > 0 and not st.rest then
		can, why = false, SAY.agree
	elseif n == 0 and not (at == "code" and Waits(plan, st)) then
		can, why = false, SAY.same
	elseif at == "code" and not P.Free(st.name or "") then
		can, why = false, S.WHY.name
	end
	win.go:SetUsable(can, why)
	win.sum:SetText(st.said or (trying and SAY.trying) or (why == S.WHY.name and why) or words)
	UI.Ink(win.sum, (st.said or why == S.WHY.name) and C.alert or C.dim)
end

local function Create()
	win = UI.Window({
		id = "shy.share", name = "ShyShareWindow", title = "Your setup",
		width = K.WIDTH, height = 240,
		point = { "CENTER", "CENTER", 0, 40 }, strata = "DIALOG",
		shown = function() return open end,
		onClose = function()
			if open then W.Close() end
		end,
		head = { size = "window", icon = core.mark, title = "Your setup" },
	})
	local body = UI.Body(win)
	local inner = K.WIDTH - 2 * K.PAD
	win.body = body

	win.tabs = UI.Segmented(body, LABELS, function()
		for i, page in ipairs(PAGES) do
			if page == at then return i end
		end
	end, function(i) W.Open(PAGES[i]) end, { width = inner, pages = true })

	-- "Go back to mine" and "Keep it".
	local band = CreateFrame("Frame", nil, body)
	band:SetSize(inner, K.BAND)
	band.fill = band:CreateTexture(nil, "BACKGROUND")
	band.fill:SetAllPoints()
	UI.Paint(band.fill, C.bg, 0.5)
	band.back = UI.Button(band, "Go back to mine", K.GO, Back)
	band.back:SetPrimary(true)
	band.back:SetPoint("RIGHT", band, "RIGHT", -4, 0)
	band.keep = UI.Button(band, "Keep it", 80, Keep)
	band.keep:SetPoint("RIGHT", band.back, "LEFT", -K.GAP, 0)
	band.words = UI.Text(band, "", K.TEXT, false, C.text)
	band.words:SetPoint("LEFT", band, "LEFT", 8, 0)
	band.words:SetPoint("RIGHT", band.keep, "LEFT", -K.GAP, 0)
	band.words:SetJustifyH("LEFT")
	band.words:SetWordWrap(false)
	win.band = band

	win.say = UI.Text(body, "", K.TEXT, false, C.dim)
	win.say:SetJustifyH("LEFT")
	win.say:SetJustifyV("TOP")
	win.say:SetWordWrap(true)
	win.say:SetWidth(inner)

	win.paste = UI.Input(body, nil, function() return state.code.text end, function(v) W.Paste(v) end,
		{ width = inner, live = true, settle = 0, maxLetters = S.LIMIT.code + 8, placeholder = function() return "Paste a code here (Ctrl+V)" end })

	win.from = UI.Dropdown(body, nil, Others(), function() return state.profile.from end, function(v) W.From(v) end, { width = inner })

	win.who = UI.Text(body, "", K.SMALL, false, C.dim)
	win.who:SetJustifyH("LEFT")
	win.who:SetWordWrap(true)
	win.who:SetWidth(inner)

	win.list = UI.ScrollArea(body, inner, K.LIST)

	win.warn = UI.Text(body, "", K.TEXT, false, C.alert)
	win.warn:SetJustifyH("LEFT")
	win.warn:SetJustifyV("TOP")
	win.warn:SetWordWrap(true)
	win.warn:SetWidth(inner)
	win.agree = UI.Checkbox(body, "Take the rest", function() return state[at].rest == true end, function(v) W.Agree(v) end,
		{ box = K.BOX, size = K.TEXT })

	win.nameLabel = UI.Text(body, "Call it", K.TEXT, false, C.text)
	win.name = UI.Input(body, nil, function() return state.code.name or "" end, function(v) W.Name(v) end,
		{ width = K.NAME, live = true, maxLetters = 24, placeholder = function() return "Name" end })

	-- The finished code, selected for Ctrl+C. Typing in it puts the code back.
	win.out = UI.Input(body, nil, function() return state.copy.code or "" end, function() end,
		{ width = inner, maxLetters = S.LIMIT.code + 8 })
	win.out.box:HookScript("OnTextChanged", function(self, typed)
		local code = state.copy.code
		if not (typed and code) then return end
		self:SetText(code)
		self:HighlightText()
	end)
	win.out.box:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)

	win.sum = UI.Text(body, "", K.SMALL, false, C.dim)
	win.sum:SetJustifyH("LEFT")
	win.sum:SetWordWrap(true)
	win.go = UI.Button(body, "Take it", K.GO, function()
		if at == "copy" then W.Make() else Take() end
	end)
	win.go:SetPrimary(true)
	win.go:HookScript("OnEnter", function(self)
		if self.why then UI.Tip(self, "Not yet", self.why, { side = "TOP" }) end
	end)
	win.go:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	win.sum:SetWidth(inner - K.GO - K.GAP)
end

function W.Lay()
	if not win then return end
	local body, inner = win.body, K.WIDTH - 2 * K.PAD
	local st = state[at]
	local y = UI.HEAD.window.line + UI.LINE + K.PAD
	local function Stand(region, tall, gap, x)
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT", body, "TOPLEFT", K.PAD + (x or 0), -y)
		region:Show()
		y = y + tall + (gap or K.GAP)
	end
	local function Wrapped(text, words, gap)
		text:SetText(words)
		Stand(text, math.ceil(text:GetStringHeight()), gap)
	end
	for _, piece in ipairs({ win.band, win.paste, win.from, win.who, win.list, win.warn, win.agree, win.nameLabel, win.name, win.out }) do
		piece:Hide()
	end

	win.tabs:Refresh()
	Stand(win.tabs, 22, K.GAP + 2)

	local trying = S.Trying()
	if trying then
		win.band.words:SetText(trying.mode == "code" and ("You're trying %s. Yours is kept."):format(trying.to or "a code")
			or ("You took part of %s. Yours can come back."):format(trying.to or "a profile"))
		Stand(win.band, K.BAND, K.GAP + 2)
	end

	local items
	if at == "copy" then
		Wrapped(win.say, SAY.copy)
		items = CopyItems()
	elseif at == "code" then
		Wrapped(win.say, SAY.code, 6)
		win.paste:Refresh()
		Stand(win.paste, 24)
		if st.why then
			UI.Ink(win.who, C.alert)
			Wrapped(win.who, st.why)
		elseif st.plan and st.plan.who ~= "" then
			UI.Ink(win.who, C.dim)
			Wrapped(win.who, st.plan.who .. ".")
		end
		items = st.plan and PlanItems(st.plan, st)
	else
		local others = Others()
		local still = false
		for _, item in ipairs(others) do still = still or item.value == st.from end
		if not still then
			st.from = nil
			Planned(st, nil, nil)
		end
		Wrapped(win.say, #others > 0 and SAY.profile or SAY.noProfile, 6)
		if #others > 0 then
			win.from:SetItems(others)
			win.from:Refresh()
			Stand(win.from, 24)
		end
		if st.why then
			UI.Ink(win.who, C.alert)
			Wrapped(win.who, st.why)
		end
		items = st.plan and PlanItems(st.plan, st)
	end

	for _, row in ipairs(rows) do row:Hide() end
	if items and #items > 0 then
		local tall = 0
		for i, item in ipairs(items) do tall = tall + Fill(Row(i), item, tall, inner - 14) end
		win.list.content:SetHeight(tall)
		win.list:SetHeight(math.min(tall, K.LIST))
		Stand(win.list, math.min(tall, K.LIST))
		win.list:Update()
	end

	local plan = at ~= "copy" and st.plan or nil
	if plan then
		local warn = {}
		for _, problem in ipairs(plan.problems) do warn[#warn + 1] = problem end
		if plan.dropped > 0 then
			warn[#warn + 1] = plan.dropped == 1 and "1 thing in it isn't a setting here and is left out."
				or ("%d things in it aren't settings here and are left out."):format(plan.dropped)
		end
		if #warn > 0 then
			UI.Ink(win.warn, #plan.problems > 0 and C.alert or C.dim)
			Wrapped(win.warn, table.concat(warn, "\n"), #plan.problems > 0 and 4 or K.GAP)
		end
		if #plan.problems > 0 then
			win.agree:Refresh()
			Stand(win.agree, K.BOX + 2)
		end
		if at == "code" then
			win.name:Refresh()
			Stand(win.name, 24, K.GAP, math.ceil(win.nameLabel:GetStringWidth()) + 8)
			win.nameLabel:ClearAllPoints()
			win.nameLabel:SetPoint("RIGHT", win.name, "LEFT", -8, 0)
			win.nameLabel:Show()
		end
	end
	if at == "copy" and st.code then
		win.out:Refresh()
		win.out.box:SetText(st.code)
		win.out.box:SetCursorPosition(0)
		Stand(win.out, 24)
	end

	win.go:ClearAllPoints()
	win.go:SetPoint("TOPRIGHT", body, "TOPRIGHT", -K.PAD, -y)
	win.sum:ClearAllPoints()
	win.sum:SetPoint("LEFT", body, "TOPLEFT", K.PAD, -(y + K.BUTTON / 2))
	Refresh()
	y = y + K.BUTTON + K.PAD
	UI.BodyFit(win, K.WIDTH, y)
end

function W.Open(page, code)
	if page ~= "copy" and page ~= "code" and page ~= "profile" then page = at end
	if not win then Create() end
	at = page
	if code then W.Paste(code, true) end
	if at == "profile" and not state.profile.from then
		local others = Others()
		if others[1] then
			state.profile.from = others[1].value
			local pack = S.Of(others[1].value)
			Planned(state.profile, pack, not pack and SAY.empty or nil)
		end
	end
	state.copy.code, state.copy.said = nil, nil
	open = true
	W.Lay()
	Shy.HUD.Update(win)
	win:Raise()
	return true
end

function W.Close()
	open = false
	if win then Shy.HUD.Update(win) end
end

function W.IsOpen() return open == true end
function W.State() return win, at, state[at], rows end

Shy:On("SHY_SHARE", function()
	if open then W.Lay() end
	if Shy.HubBriefStale then Shy.HubBriefStale("profiles") end
end)

---------------------------------------------------------------------------
-- The Profile room, the command, and the window after a reload
---------------------------------------------------------------------------

Shy.HubSection("profiles", function(page, top)
	local head = Shy.HubHead(page, top, "Share your setup", "Send your setup to a friend as a code, or try theirs beside yours.")
	local words = UI.Text(page, "", K.TEXT, false, C.dim)
	words:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
	words:SetWidth(page.width)
	words:SetJustifyH("LEFT")
	words:SetWordWrap(true)
	if Shy.HubTurn then Shy.HubTurn() end
	local copy = UI.Button(page, "Copy my setup", 130, function() W.Open("copy") end)
	copy:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -10)
	if Shy.HubTurn then Shy.HubTurn() end
	local take = UI.Button(page, "Take a code", 110, function() W.Open("code") end)
	take:SetPoint("LEFT", copy, "RIGHT", K.GAP, 0)
	if Shy.HubTurn then Shy.HubTurn() end
	local from = UI.Button(page, "Take from a profile", 150, function() W.Open("profile") end)
	from:SetPoint("LEFT", take, "RIGHT", K.GAP, 0)
	if Shy.HubTurn then Shy.HubTurn() end
	local Again
	local back = UI.Button(page, "Go back to mine", 130, function()
		Back()
		Again()
	end)
	back:SetPoint("LEFT", from, "RIGHT", K.GAP, 0)
	function Again()
		local trying = S.Trying()
		words:SetText(trying and (trying.mode == "code" and ("You're trying %s. Yours is kept until you keep this one."):format(trying.to or "a code")
			or ("You took part of %s. Yours can still come back."):format(trying.to or "a profile"))
			or "A code holds your look, positions and settings. Nothing that names you or your friends goes in.")
		back:SetShown(trying ~= nil)
	end
	page.refresh[#page.refresh + 1] = Again
	W.room = { words = words, copy = copy, take = take, from = from, back = back }
	return copy
end, 60)

Shy.HubBrief("profiles", function()
	local trying = S.Trying()
	if trying and trying.mode == "code" then return "Trying " .. (trying.to or "a code") end
end, true)

Shy.Command("share", "copy your setup as a code, or try a friend's", function(rest)
	rest = strtrim(rest or "")
	if rest == "" then
		return W.Open(S.Trying() and "code" or "copy")
	end
	W.Open("code", rest)
	-- Chat cuts off most codes, so say that instead of "not a code".
	local st = state.code
	if st.why and st.why ~= S.WHY.empty then
		st.why = SAY.chat
		st.text = ""
		W.Lay()
	end
end)

-- Opens once after the reload that a taken setup needed, so you see how to go back.
Shy:On("SHY_LOGIN", function()
	local trying = S.Trying()
	if not (trying and trying.reload and not trying.shown) then return end
	Shy.Queue.Ask("share", 25, function()
		local now = S.Trying()
		if not now then return false end
		now.shown = true
		return W.Open("code")
	end, W.IsOpen)
end)
