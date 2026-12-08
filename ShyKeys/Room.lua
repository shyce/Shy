-- ShyKeys: Their homes: the /shy window's Keys room and a tab of setup's
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local BindingCalled, C, Drawn, EMPTY = ns.BindingCalled, ns.C, ns.Drawn, ns.EMPTY
local HOTVIEW, Hot, Lines, MiniBoard = ns.HOTVIEW, ns.Hot, ns.Lines, ns.MiniBoard
local Pick, Press, Ready, Scheme = ns.Pick, ns.Press, ns.Ready, ns.Scheme
local Several, Theme = ns.Several, ns.Theme

---------------------------------------------------------------------------
-- Their homes: the /shy window's Keys room and a tab of setup's
---------------------------------------------------------------------------

-- The width the keys' controls are drawn best at: a room of the /shy window, inside its margins.
Keys.WIDE = 676

-- Your class's keys are laid out now.
local function Laid()
	local mine = Keys.Mine()
	return mine ~= nil and Keys.Has(mine.addon) == true
end

-- What your keys are, as the welcome and the overview say it: the same words before Save and after the reload.
-- (Its words are made again only when they change.)
local briefed = {}
local function Brief()
	local def = Laid() and HOTVIEW.picks[Keys.Mode()]
	local name = Scheme().name
	local state = def and def.brief or (Laid() and "set up" or "not set up")
	if briefed.name ~= name or briefed.state ~= state then
		briefed.name, briefed.state, briefed.words = name, state, name .. ", " .. state
	end
	return briefed.words
end

-- The /shy window's Keys room: one page to change your keys on, not setup's walk again. Each part is a line on
-- the rail to go to, and they come in the order one thing decides the next:
--   how they work   whether your keys are laid out at all, and on whose hotkeys
--   how you move    the hand everything else is laid out around
--   what changes    the keys that fall out of those two, and where what they did goes
--   level by level  those keys drawn as a hand meets them
--   how to play     what to press, once they are yours
-- The two that settle the rest come first. A list of keys read before the things that decide it is a list of
-- answers to a question you haven't been asked.
--
-- The keys' own part keeps its Save at the window's foot (Shy.HubFoot) rather than under the list: a change
-- picked at the top of a long list is saved without hunting for the button.
local ROOM_PARTS = {
	{ label = "How they work", ask = "How your keys work", order = 10,
		lead = "Set them up for your class, keep your own hotkeys, or leave them alone. Pick one, then press the button under them.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "choose", cut) end },
	{ label = "How you move", ask = "How do you move?", order = 20,
		lead = "Your keys are laid out around the hand you move with.",
		build = function(page) return Keys.Movement(page, page.width) end },
	-- (the room's own heading says Keys and the column over the plates says KEY: this one says what the list
	-- is for, not the same word a third time)
	{ label = "What changes", ask = "What changes", order = 30,
		lead = "Here's every key that changes, and where its old job goes.",
		build = function(page, cut)
			local panel = Keys.Panel(page, page.width, nil, "changes", cut)
			panel.hot.foot = function(bar) Shy.HubFoot(page, bar) end
			return panel
		end },
	{ label = "Level by level", ask = "Your keys, level by level", order = 40,
		lead = "Drag the level to see what comes when. Point at a key to see what it does.",
		build = function(page, cut) return Keys.Panel(page, page.width, nil, "board", cut) end },
	{ label = "How to play", ask = "How to play", order = 50,
		lead = "What to press and when, at the level the keys show.",
		build = function(page)
			-- (in a plain frame of its own: the guide's Show draws it at a level, and the room shows a part by its frame)
			local holder = CreateFrame("Frame", nil, page)
			holder.guide = Keys.Guide(holder, page.width)
			holder.guide:SetPoint("TOPLEFT")
			function holder:Refresh(kept)
				self.guide:Show(self.guide.level, kept)
				self:SetSize(page.width, math.max(1, self.guide:GetHeight()))
			end
			holder:Refresh()
			return holder
		end },
}
for _, def in ipairs(ROOM_PARTS) do
	Shy.HubSection("keys", function(page, top)
		local head = Shy.HubHead(page, top, def.ask, def.lead, def.label)
		-- (cut: made in the window's turns, it may stop between its parts: Shy.HubTurn)
		local piece = def.build(page, true)
		piece:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
		-- (read again as the room shows: kept as drawn while nothing it shows has moved)
		return piece, function() piece:Refresh(true) end
	end, def.order)
end

-- (Asked again as your keys are laid or put back, as how you move changes, or the game's bindings do.)
Shy.HubBrief("keys", Brief, true)
do
	local function Stale() if Shy.HubBriefStale then Shy.HubBriefStale("keys") end end
	for _, event in ipairs({ "SHY_KEYS_MODE", "SHY_KEYS_SCHEME" }) do Shy:On(event, Stale) end
	local bindings = CreateFrame("Frame")
	bindings:RegisterEvent("UPDATE_BINDINGS")
	bindings:SetScript("OnEvent", Stale)
end

-- The room's heavy parts made ahead while the window is open, a few ms a frame: the board's caps, the little
-- boards of how you move, and your keys level by level. (Worked out in turns a level at a time; begun again if
-- anything it reads changes meanwhile.)
local ahead = {}
local function Yield()
	if debugprofilestop() > ahead.deadline then coroutine.yield() end
end
local function Stands()
	return ahead.gen == Keys.gen and ahead.bars == Keys.bars and ahead.look == Keys.look
		and ahead.scheme == Keys.Scheme() and ahead.level == UnitLevel("player")
end
local function Story(deadline)
	local mine = Keys.Mine()
	if not mine then return true end
	if ahead.co and not Stands() then ahead.co = nil end
	if not ahead.co then
		ahead.gen, ahead.bars, ahead.look, ahead.scheme, ahead.level = Keys.gen, Keys.bars, Keys.look, Keys.Scheme(), UnitLevel("player")
		ahead.co = coroutine.create(function() Keys.Story(mine.jobs, mine.opts, mine.addon) end)
	end
	ahead.deadline = deadline
	ns.Pause = Yield
	local ok, err = coroutine.resume(ahead.co)
	ns.Pause = nil
	if not ok then geterrorhandler()(err) end
	if not ok or coroutine.status(ahead.co) == "dead" then
		ahead.co = nil
		return true
	end
	return false
end
if Shy.HubWarm then
	Shy.HubWarm(function(deadline)
		local width = Shy.Hub.PageWidth and Shy.Hub.PageWidth() or Keys.WIDE
		return Keys.Ahead(width, deadline) and Keys.AheadTurns(deadline) and Keys.AheadMini(2, deadline)
			and Keys.AheadSteps(deadline) and Story(deadline)
	end, false, "keys")
end
-- (then the room itself, a part at a time, from what was made ahead)
if Shy.HubAhead then Shy.HubAhead("keys") end

-- The whole of it in one column, captioned as the room is: how you move, your keys, how to play.
--   Keys.Room(parent, width)   f:Refresh()
local function Caption(parent, text, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 14)
	local words = UI.Text(f, text:upper(), UI.TYPE.note, true, C.dim)
	words:SetPoint("LEFT")
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, Shy.UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", words, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT")
	return f
end

function Keys.Room(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	local pieces = {}
	local function Under(above, caption, piece)
		local head = Caption(f, caption, width)
		head:SetPoint("TOPLEFT", above, above == f and "TOPLEFT" or "BOTTOMLEFT", 0, above == f and 0 or -26)
		piece:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
		pieces[#pieces + 1] = piece
		return piece
	end
	local moving = Under(f, "How you move", Keys.Movement(f, width))
	local panel = Under(moving, "Your keys", Keys.Panel(f, width, plan))
	-- (setup's tab is for choosing: how to play is the /shy window's, once the keys are yours)
	local guide = Keys.Guide(f, width)
	if plan then guide:Hide() else Under(panel, "How to play", guide) end
	f.moving, f.panel, f.guide = moving, panel, guide
	function f:Refresh(kept)
		if Drawn(self, nil, kept) then return end
		moving:Refresh(kept)
		panel:Refresh(kept)
		if not plan then guide:Show(guide.level, kept) end
		local tall = 0
		for _, piece in ipairs(pieces) do tall = tall + 14 + 12 + 26 + piece:GetHeight() end
		self:SetSize(width, tall)
	end
	-- (a pick's sentences and its list of your keys make it taller or shorter; setup's window then scrolls that far)
	panel.resized = function()
		f:Refresh()
		if plan and Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
	end
	f:SetScript("OnShow", function(self) self:Refresh(true) end)
	return f
end

-- (the model's: setup's page and the /shy window's Save both note picks and do them together)
local Picks, Unpick = Hot.Picks, Hot.Unpick
local Settle = Hot.Settle
-- What setup can put back: the list's picks and how you move, as they are now.
local function Held()
	local held = Picks()
	held.move = Keys.Scheme()
	return held
end
local function Restore(was)
	Unpick(was)
	if was.move and was.move ~= Keys.Scheme() then Keys.SetScheme(was.move) end
end
-- Setup's page for your keys: one question in the middle of the page, and Yes or No. Yes walks through setting
-- them up (setup's walk of your keys, below); No leaves your key binds, macros and bars alone, all of them.
-- Answered, the answer stays lit and a line under it says what it comes to; Yes again walks through it again.
--   Keys.Ask(parent, width, plan, room) -> f: f:Refresh(), f:Fit(room)
local ASK = { width = 460, gap = 16, button = 136, board = 22, pad = 40 }
Keys.QUESTION = "Want your key binds, macros and bars set up for you as you level?"
Keys.CHANGE = "Your keys are set up. Keep them?"
Keys.SAY = "Every ability gets a key close to your hand. Your bars and macros are set up for you. Each new ability goes on its key when you learn it. You'll see it all before anything changes, and one click puts it all back."
Keys.KEEP = "Yes keeps them, and lets you look through them or change them. No puts every button, hotkey and macro back the way you had it."
function Keys.Ask(parent, width, plan, room)
	local f = CreateFrame("Frame", nil, parent)
	f.room = room or 400
	f:SetSize(width, f.room)
	local column = CreateFrame("Frame", nil, f)
	column:SetWidth(ASK.width)
	column:SetPoint("CENTER")
	f.column = column
	-- (the keys you move with, lit, over the question: what it is about, at a glance)
	f.board = MiniBoard(column, function(letter) return Scheme().move[letter] == true end)
	f.board:SetPoint("TOP")
	f.question = UI.Text(column, Keys.QUESTION, UI.TYPE.heading, true, C.head)
	f.question:SetPoint("TOP", f.board, "BOTTOM", 0, -ASK.board)
	f.say = UI.Text(column, Keys.SAY, UI.TYPE.body, false, C.dim)
	f.say:SetPoint("TOP", f.question, "BOTTOM", 0, -10)
	f.answer = UI.Text(column, "", UI.TYPE.body, false, C.text)
	for _, text in ipairs({ f.question, f.say, f.answer }) do
		text:SetWidth(ASK.width)
		text:SetJustifyH("CENTER")
		text:SetWordWrap(true)
	end
	local function Answer(yes)
		plan.keys = plan.keys or {}
		plan.keys.asked = true
		if yes then
			-- (set up, unless there is a pick of yours already to look through again)
			if not HOTVIEW.picks[plan.keys.pick] then
				local mine = Keys.Mine()
				plan.keys.pick = mine and Keys.Has(mine.addon) and Keys.Mode() or "shy"
			end
			f:Refresh()
			if Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end
		else
			-- (No after a Yes: what its walk changed, its picks and how you move, goes back as it was. With your keys
			-- set up, No is putting them back the way you had them, done by Save: "off". Else nothing is touched.)
			if plan.keys.pick ~= "skip" and plan.keys.was then Restore(plan.keys.was) end
			plan.keys.pick = Laid() and "off" or "skip"
			f:Refresh()
			if Shy.Setup and Shy.Setup.Walk then Shy.Setup.Walk("keys") end   -- (its pages go from the rail)
		end
	end
	f.yes = UI.Button(column, "Yes", ASK.button, function() Answer(true) end)
	f.no = UI.Button(column, "No", ASK.button, function() Answer(false) end)
	f.yes:SetPoint("TOPRIGHT", f.say, "BOTTOM", -ASK.gap / 2, -ASK.gap - 6)
	f.no:SetPoint("TOPLEFT", f.say, "BOTTOM", ASK.gap / 2, -ASK.gap - 6)
	f.answer:SetPoint("TOP", f.say, "BOTTOM", 0, -(ASK.gap + 6 + 24 + ASK.gap))
	function f:Fit(height)
		self.room = height or self.room
		local tall = self.board:GetHeight() + ASK.board + math.ceil(self.question:GetStringHeight()) + 10
			+ math.ceil(self.say:GetStringHeight()) + ASK.gap + 6 + 24
			+ ((self.answer:GetText() or "") ~= "" and (ASK.gap + math.ceil(self.answer:GetStringHeight())) or 0)
		column:SetHeight(tall)
		self:SetSize(width, math.max(self.room, tall + 2 * ASK.pad))
	end
	function f:Refresh()
		local keys = plan.keys or {}
		local pick = keys.pick
		local laid = Laid()
		-- Set up already: asked whether to keep them. Yes keeps them (and looks through them, when pressed); No puts
		-- them back the way you had them, at Save. Not set up: whether to set them up; No leaves everything alone.
		self.question:SetText(laid and Keys.CHANGE or Keys.QUESTION)
		self.say:SetText(laid and Keys.KEEP or Keys.SAY)
		local yes, no
		if laid then
			no = pick == "off"
			yes = not no
		else
			yes = keys.asked and pick ~= "skip"
			no = pick == "skip" or pick == nil   -- (lit until you say Yes: it is what Next and Finish do)
		end
		self.yes:SetPrimary(not no)
		self.yes:SetOn(yes == true)
		self.no:SetOn(no == true)
		self.board:Light(function(letter) return Scheme().move[letter] == true end)
		if laid and pick == "off" then
			self.answer:SetText("When you save, every button, hotkey and macro goes back to how you had it before your keys were set up.")
		elseif laid and (pick == "skip" or pick == nil) then
			self.answer:SetText("Your keys are set up (" .. Scheme().name .. "). They stay exactly as they are.")
		elseif no then
			self.answer:SetText("Your keys aren't set up. Your key binds, macros and bars stay exactly as they are.")
		elseif yes then
			local line = Keys.STEP.Lines(plan)[1]
			self.answer:SetText(("%s. Press Yes to look through it again."):format(line.text))
		else
			self.answer:SetText("")
		end
		self:Fit()
	end
	f:Refresh()
	return f
end

-- Setup: your keys, a page of its own with one question (Keys.Ask). The pick is the hotkeys' (plan.keys.pick):
-- "skip" (No: your keys, macros and bars left alone, whatever they are), "shy" (the board, recommended), "own"
-- (your keys as they are) or "off" (nothing laid out, and keys that are laid out put back). Turning the keys on is
-- the asking: a character never asked starts at "shy", and Next walks through every key that changes before Finish
-- sets them up. Once answered, every setup starts at "skip", and keys laid out before are left as they are. Yes walks through it (Keys.WALK): the choice, how you move,
-- what changes, your new keys, and a look over all of it. Finish does it, with nothing to reload. (Setup is the
-- core's own, loaded before this file; a test that leaves it out has no window to put the page in.)
-- The game's action bars 2 to 5 that are off (its switches, GetActionBarToggles), by name: your keys stand on every
-- bar, so turning them on brings these.
local BAR_NAMES = { "a second row", "a third row", "the right side bar", "the left side bar" }
local function MissingBars()
	local on, off = { GetActionBarToggles() }, {}
	for i, name in ipairs(BAR_NAMES) do
		if not on[i] then off[#off + 1] = name end
	end
	return off
end

-- This character's own file: whether setup's keys question was answered here, and a pick waiting for the reload.
local function Book()
	ShyKeysCharDB = ShyKeysCharDB or {}
	return ShyKeysCharDB
end

-- Keys laid out by setup follow your talents, unless you said otherwise.
local function Follows(mine)
	if mine.addon.db.keysFollow == nil then mine.addon.db.keysFollow = true end
end

-- Keys picked in setup before your class's keys were here (ShyKeys switched on in the same setup): laid out once
-- they are, after the reload. A fight or full macros leave it for the next time.
function Keys.Pending()
	local book, mine = Book(), Keys.Mine()
	local pick = book.pending
	if not pick or not mine or InCombatLockdown() then return end
	Keys.SetMode(pick)
	if not Keys.Has(mine.addon) then
		local result = Keys.Lay(mine.addon, mine.jobs, mine.opts)
		if not result then return end
		mine.waiting = result.waiting
	end
	book.pending = nil
	Follows(mine)
	mine.addon:Print("your keys are set up, as you picked in setup.")
end

-- The line a setup of keys adds when bars come with it: which, and that the rest of the screen stays as picked.
local function BarsLine()
	local off = MissingBars()
	if #off == 0 then return nil end
	local list = #off == 1 and off[1] or (table.concat(off, ", ", 1, #off - 1) .. " and " .. off[#off])
	return { text = "Your keys turn on " .. list,
		sub = "they stand on three rows and both side bars. Your console and everything else stay as you picked them" }
end

-- (guided: on the walk Next takes, after the other pages: turned on, Key layout is asked about in its turn, never
-- only behind a Change on the welcome.)
Keys.STEP = {
	id = "keys", order = 23.5, title = "Your keys", glyph = "action", guided = true,
	ask = "Your keys", lead = "",
	-- (Laid out: a line of its own on setup's welcome, as when you set them up there.)
	set = function() return Laid() end,
	-- (Yes: the walk through them hangs under this page on the rail, and Next goes through it)
	walks = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		return pick ~= nil and pick ~= "skip" and pick ~= "off"   -- (put back: nothing to walk, Save does it)
	end,
	brief = function(plan)
		local pick = plan and plan.keys and plan.keys.pick
		-- (Left alone: what they are, so nobody reads "No" as keys switched off.)
		if pick == "skip" then return Laid() and Brief() or "Not set up" end
		if pick == "off" then return Laid() and "Put back as you had them" or "Not set up" end
		if not HOTVIEW.picks[pick] or not Keys.Mine() then return Brief() end
		return Scheme().name .. ", " .. HOTVIEW.picks[pick].brief
	end,
	-- (No to begin with, whatever brought the part in, Everything too: your hotkeys change only once you say Yes here.
	-- Finish leaves them as they are until then.)
	Plan = function(plan)
		plan.keys = { pick = "skip", was = Held() }
	end,
	-- (the list's picks and how you move are noted as they are made: put back if the window closes without Finish)
	Worn = Held,
	PutBack = Restore,
	Build = function(parent, width, plan, room) return Keys.Ask(parent, width, plan, room) end,
	Lines = function(plan)
		local mine = Keys.Mine()
		local pick = plan.keys and plan.keys.pick
		if pick == "skip" then
			return { { text = "Your keys stay as they are", sub = "your key binds, macros and bars don't change" } }
		end
		if not mine or not pick then return { { text = Brief() } } end
		local laid = Keys.Has(mine.addon)
		local says = Hot.Says(pick, plan)
		if pick == "off" then
			return { { text = laid and "Your keys are put back" or "Your keys stay as they are",
				sub = laid and "every button and hotkey as it was before" or "set them up any time from /shy keys" } }
		end
		if says.block and not laid then
			return { { text = "Your keys aren't set up yet", sub = "there's no room for their macros. See the Keys page" } }
		end
		-- (set up stands only where the hotkeys are set: not on a character's own key bindings, until Finish)
		local stands = laid and pick == Keys.Mode() and (pick ~= "shy" or Hot.On())
		local bars = not stands and BarsLine() or nil
		local text
		if pick == "shy" then
			text = stands and "Your keys stay set up" or "Your keys are set up, hotkeys and all"
		else
			text = stands and "Your abilities stay on your own hotkeys" or "Your abilities go on your own hotkeys"
		end
		-- Set up from here: what a hand relies on that moves, by name and where it goes, and that A and D strafe
		-- (setup's overview shows this sentence, before Finish).
		if pick == "shy" and not stands then
			local moves, sides = {}, {}
			for _, entry in ipairs(Hot.Yours(mine.opts)) do
				if not entry.kept and entry.must and entry.home then
					moves[#moves + 1] = ("%s to %s"):format(BindingCalled(entry.from), Keys.Key(entry.home))
				elseif entry.steer and not entry.kept then
					sides[#sides + 1] = Keys.Key(entry.key)
				end
			end
			local parts = {}
			if #moves > 0 then parts[#parts + 1] = ("Moves %s."):format(Several(moves, HOTVIEW.most)) end
			if #sides > 0 then parts[#parts + 1] = ("%s strafe. Hold the right mouse button to turn."):format(table.concat(sides, " and ")) end
			if #parts > 0 then
				parts[#parts + 1] = "Your old setup is saved, and one click puts it back."
				return { { text = text, sub = table.concat(parts, " ") }, bars }
			end
		end
		return { { text = text, sub = says.safe }, bars }
	end,
	Run = function(plan)
		local mine = Keys.Mine()
		local pick = plan.keys and plan.keys.pick
		-- (No: nothing of your keys is touched, and what a Yes walked through before it is put back.)
		if pick == "skip" and plan.keys.was then Restore(plan.keys.was) end
		if pick then Book().asked = true end   -- (answered: the next setup starts at No)
		-- (Your class's keys come in after the reload: the pick waits for them, Keys.Pending.)
		if not mine and (pick == "shy" or pick == "own") then Book().pending = pick end
		if not mine or not pick or pick == "skip" then return false end
		Settle(plan.keys.was)    -- (what was picked in the list: done now, as Finish promises)
		local laid = Keys.Has(mine.addon)
		if pick == "off" then
			if laid then Keys.Unlay(mine.addon) end
			return false
		end
		Keys.SetMode(pick)       -- (keys laid out already are switched at once)
		if not laid or Keys.Old(mine.addon) then
			local result = Keys.Lay(mine.addon, mine.jobs, mine.opts)
			if result then mine.waiting = result.waiting end
		end
		if Keys.Has(mine.addon) then Follows(mine) end
		return false
	end,
}

-- The walk through your keys: its pages, each a part of the keys' page alone, under setup's heading for it.
local function Page(build)
	return function(parent, width, plan)
		local page = build(parent, math.min(width, Keys.WIDE + 124), plan)
		page.resized = function()
			if Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
		end
		return page
	end
end
local function Picked(plan) return plan and plan.keys and plan.keys.pick end
-- Yes walks on through the two pages that are yours to settle, Next after Next as the rest of setup: how you move,
-- and every key that changes, its old job beside it (nothing is changed unseen). Yes is the recommended way, set up
-- for you; keeping your own hotkeys, and your keys level by level, are in /shy keys.
Keys.WALK = {
	{ id = "keys.move", order = 23.52, walk = "keys", title = "How you move", glyph = "go",
		ask = "How do you move?", lead = "Your keys are laid out around the hand you move with.",
		brief = function() return Scheme().name end,
		Build = Page(function(parent, width) return Keys.Movement(parent, width) end) },
	{ id = "keys.changes", order = 23.53, walk = "keys", title = "What changes", glyph = "link",
		ask = function(plan)
			local pick = Picked(plan)
			return pick == "shy" and "What changes for you" or pick == "own" and "What stays, and what waits" or "Nothing changes"
		end,
		lead = function(plan)
			local pick = Picked(plan)
			return pick == "shy" and "Every key that changes, and where its old job goes. Take the new key or keep yours."
				or pick == "own" and "Your hotkeys stay. These abilities wait, because their keys do something else."
				or "Every button and hotkey stays as it is."
		end,
		Build = Page(function(parent, width, plan) return Keys.Panel(parent, width, plan, "changes") end) },
}
if Shy.Setup then
	Shy.Setup.Step(Keys.STEP)
	for _, step in ipairs(Keys.WALK) do Shy.Setup.Step(step) end
end
