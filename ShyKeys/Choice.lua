-- The choices about your keys, and the list of which of your keys they change.
--   Keys.Movement   how you play: WASD, ASDF or a gamepad
--   Hot.Panel       set up for you, on your own hotkeys, or as you had it, with the list under it
--
-- A "job" is one ability of the class layout and the key it goes on (Jobs.lua). A key's "home" is the key its old
-- action moves to. The "stand-in" is the key an ability goes on when you keep its usual one. Hotkeys.lua stores both.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local BindingCalled, C, Drawn = ns.BindingCalled, ns.C, ns.Drawn
local EMPTY, HOT, Hot = ns.EMPTY, ns.HOT, ns.Hot
local Keeping, Pressable = ns.Keeping, ns.Pressable
local Scheme, Several, StandIns = ns.Scheme, ns.Several, ns.StandIns
local Theme, watched = ns.Theme, ns.watched

---------------------------------------------------------------------------
-- The small keyboard pictures for how you play
---------------------------------------------------------------------------

-- Sizes of the cards for WASD, ASDF and gamepad.
--   tallThree     card height when there are three
--   board         the picture's width
--   inset, words  space left of the picture, and between it and the text
--   rise          how far above the card's middle the text starts
--   room          the least width the text needs. Below that, the text goes under the picture and `stood` applies:
--                 the picture's middle and the text's top, measured from the card's top.
local MINI = { cap = 15, gap = 2, tall = 76, tallThree = 98, apart = 12, board = 98, inset = 14, words = 16, edge = 12,
	rise = 30, room = 78, stood = { tall = 156, middle = 50, words = 98, edge = 8 },
	rows = { { 0, "QWERT" }, { 0.35, "ASDFG" }, { 0.75, "ZXCVB" } } }

-- Spare caps, made ahead of time while the /shy window is open, like the big board's (Board.lua).
local minis, aside = {}, CreateFrame("Frame")
aside:Hide()
local function MakeMini(parent)
	local cap = CreateFrame("Button", nil, parent)
	cap:SetSize(MINI.cap, MINI.cap)
	cap:EnableMouse(false)   -- so clicks reach the card under it
	UI.KeyPlate(cap)
	cap.words = UI.Text(cap, "", UI.TYPE.tiny, true, C.dim)
	Shy.Theme.Centre(cap.words, cap)
	return cap
end
-- Makes caps for `boards` boards, until `deadline` (a debugprofilestop time in ms). Returns true once they're ready.
function Keys.AheadMini(boards, deadline)
	local want = 0
	for _, row in ipairs(MINI.rows) do want = want + #row[2] end
	while #minis < boards * want do
		if debugprofilestop() > deadline then return false end
		minis[#minis + 1] = MakeMini(aside)
	end
	return true
end

-- lit(letter) returns true for the keys to light up. f:Light(lit) changes them later.
-- cut, here and below: true when the /shy window builds it. See Keys.Panel in Board.lua.
local function MiniBoard(parent, lit, cut)
	local f = CreateFrame("Frame", nil, parent)
	local step = MINI.cap + MINI.gap
	f:SetSize(math.ceil((5 + MINI.rows[#MINI.rows][1]) * step), #MINI.rows * step)
	local caps, n = {}, 0
	for r, row in ipairs(MINI.rows) do
		for i = 1, #row[2] do
			n = n + 1
			local letter = row[2]:sub(i, i)
			local cap = minis[#minis]
			if cap then
				minis[#minis] = nil
				cap:SetParent(f)
				if cut and n % 5 == 0 and Shy.HubTurn then Shy.HubTurn() end
			else
				cap = MakeMini(f)
				if cut and Shy.HubTurn then Shy.HubTurn() end
			end
			cap:SetPoint("TOPLEFT", math.floor((row[1] + i - 1) * step), -(r - 1) * step)
			cap.words:SetText(letter)
			caps[letter] = cap
		end
	end
	-- SetTone repaints the whole cap, so only call it on a change.
	function f:Light(which)
		for letter, cap in pairs(caps) do
			local on = which(letter) == true
			if (cap.lit or false) ~= on then
				cap.lit = on
				cap:SetTone(on and Theme.Accent or nil, on)
				Theme.Ink(cap.words, on and C.head or C.dim)
			end
		end
	end
	if lit then f:Light(lit) end
	return f
end

-- One card. stood: true puts the text under the picture, for narrow cards.
local function Choice(parent, width, tall, scheme, words, onPick, stood, cut)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, tall)
	UI.KeyPress(b, { fill = C.bg })
	if cut and Shy.HubTurn then Shy.HubTurn() end
	b.board = scheme == "pad" and ns.MiniPad(b) or MiniBoard(b, function(letter) return Keys.SCHEMES[scheme].move[letter] end, cut)
	if cut and Shy.HubTurn then Shy.HubTurn() end
	b.title = UI.Text(b, Keys.SCHEMES[scheme].name, UI.TYPE.lead, true, C.head)
	b.say = UI.Text(b, stood and words:gsub("\n", " ") or words, UI.TYPE.body, false, C.dim)
	b.say:SetWordWrap(true)
	b.say:SetMaxLines(2)
	b.state = UI.Text(b, "", UI.TYPE.note, true, C.good)
	if stood then
		b.board:SetPoint("CENTER", b, "TOP", 0, -MINI.stood.middle)
		b.title:SetPoint("TOP", 0, -MINI.stood.words)
		b.say:SetPoint("TOP", b.title, "BOTTOM", 0, -4)
		b.say:SetWidth(width - 2 * MINI.stood.edge)
		b.say:SetJustifyH("CENTER")
		b.state:SetPoint("TOP", b.say, "BOTTOM", 0, -4)
	else
		b.board:SetPoint("LEFT", MINI.inset, 0)
		b.title:SetPoint("TOPLEFT", b, "LEFT", MINI.inset + MINI.board + MINI.words, MINI.rise)
		b.say:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -5)
		b.say:SetWidth(width - MINI.inset - MINI.board - MINI.words - MINI.edge)
		b.say:SetJustifyH("LEFT")
		b.state:SetPoint("TOPLEFT", b.say, "BOTTOMLEFT", 0, -4)
	end
	b:SetScript("OnClick", function() onPick(scheme) end)
	return b
end

---------------------------------------------------------------------------
-- The three hotkey choices
---------------------------------------------------------------------------

-- "shy": one key per ability, with your hotkeys set to match.
-- "own": abilities go on the hotkeys you already have.
-- "off": every button and hotkey as you had it.
local HOTVIEW = {
	tall = 62, apart = 12, pad = 14, most = 5,
	-- The list of keys. lead: where the text starts, after the key. choice, target: widths of the Changes / Stays
	-- switch and the button that picks a key. tallyFrom: the count on the right is hidden on pages narrower than this.
	row = 52, plate = 22, lead = 96, choice = 132, target = 118, tallyWidth = 230, tallyFrom = 660,
	cols = 22,
	band = 16,
	cell = 32,               -- height of a one-line row. row is the height of a two-line one.
	movedLeast = 116,        -- the "Instead of" column at its narrowest and widest
	movedMost = 210,         -- fits "Item Comparison Cycling"
	asideTall = 16,
	saveTall = 46,
	saveUnder = 14,          -- how far the Save bar's background goes on below it, unless the window says otherwise
	saveShade = 16,
	rows = 6,                -- rows shown before "Show more"
	choose = 118,            -- height of a choice when its sentence is shown too
	caution = 18,
	cautionSign = 14, cautionGap = 6,
	order = { "shy", "own", "off" },
	changes = "Changes your keys",   -- replaces the "Recommended" tag until your keys are set up
	-- name: inside a sentence. brief: in the menus. act: on the button that applies it.
	picks = {
		shy = { title = "Set it up for me", name = "your new keys", brief = "set up", tag = "Recommended", act = "Set up my keys",
			say = "Every ability gets a separate key. What a key did before moves to Ctrl + that key." },
		own = { title = "Keep my hotkeys", name = "your own hotkeys", brief = "on my hotkeys", tag = "Not recommended", act = "Keep my hotkeys",
			say = "Abilities go on the keys you already use. If a key's taken, that ability is left off." },
		off = { title = "How I had it", name = "how you had it", brief = "left alone", tag = "Yours", act = "Put it all back",
			say = "Your buttons and hotkeys, exactly as you had them." },
	},
}
-- The red warning, shown wherever setting up your keys is offered. ShyCore has the text because it shows it too when
-- this addon is off.
Keys.WARN = Shy.Hub.KEYS_WARN
-- Returns the jobs that can't be used with your own hotkeys, because their keys do something else.
-- ns.live makes the key lookups read your real bindings and not the ones being previewed.
local function Stuck(mine)
	local out = {}
	local was = ns.live
	ns.live = true
	for _, job in ipairs(Keys.Jobs(mine.jobs, mine.opts.build and (mine.opts.build()))) do
		if job.key and not Pressable(job.key, mine.opts, job.spare) then out[#out + 1] = job end
	end
	ns.live = was
	return out
end

-- Your keys turn on the side bars. These say where a bar that's off now will show up: in your screen layout if it has
-- room, or where the game puts it.
local BAR_OFF = {
	game = "A side bar is off. The number row needs it, so it turns on in its usual place. Nothing else moves.",
	console = "A side bar is off. The number row needs it, so it turns on. Your layout has room for it.",
	gryphons = "A side bar is off. The number row needs it, so it turns on where the game puts it. "
		.. "Turn off the gryphons in Settings to fit it in your layout.",
	screen = "A side bar is off. The number row needs it, so it turns on where the game puts it. "
		.. "A smaller UI scale or a wider window fits it in your layout.",
}
function BAR_OFF.Says()
	local left, right, how = Shy.Console.SideBars()
	if left == nil then return BAR_OFF.game end
	-- A bar that's already on needs no room. HOT.bar is the right side bar, HOT.plain the left.
	if (Keys.FlyoutOn(HOT.bar) or right) and (Keys.FlyoutOn(HOT.plain) or left) then return BAR_OFF.console end
	return BAR_OFF[how] or BAR_OFF.screen
end

-- Hot.Says(pick, plan) returns the texts about what a choice does to your keys:
--   safe      the main sentence
--   notes     more sentences
--   warn      a side bar gets turned on
--   block     why it can't be set up yet
--   waits     "own" only: the jobs left without a key
--   keptOff   the abilities left off because you keep their keys
--   changes   how many of your keys change
-- Hot.Said is the same but remembers its answer for the frame, because several sections ask for it as they draw.
local said = {}
local Says
function Hot.Says(pick, plan) return Says(pick, plan) end
function Hot.Said(pick, plan)
	if plan then return Says(pick, plan) end
	local mine = watched[1]
	if said.at ~= GetTime() or said.pick ~= pick or said.mine ~= mine or said.gen ~= Keys.gen or said.bars ~= Keys.bars
		or said.look ~= Keys.look or said.scheme ~= Keys.Scheme() then
		said.says = Says(pick)
		said.at, said.pick, said.mine, said.gen, said.bars, said.look = GetTime(), pick, mine, Keys.gen, Keys.bars, Keys.look
		said.scheme = Keys.Scheme()
	end
	return said.says
end
function Says(pick, plan)
	local mine = watched[1]
	local says = { notes = {}, changes = 0 }
	if pick == "off" then
		says.safe = ((mine and Keys.Has(mine.addon)) or Hot.On()) and "Every button and hotkey goes back exactly as you had it."
			or "This is what you have now. Nothing changes."
		return says
	end
	-- Your own buttons that would move.
	local moves = mine and Keys.Displaces(mine.addon, mine.jobs, mine.opts) or EMPTY
	if Shy.HubTurn then Shy.HubTurn() end
	if #moves > 0 then
		says.notes[#says.notes + 1] = ("%s of your own move to a free button: %s. %s back where %s when you put your keys back."):format(
			#moves == 1 and "One" or tostring(#moves), Several(moves, HOTVIEW.most), #moves == 1 and "It goes" or "They go", #moves == 1 and "it was" or "they were")
	end
	-- Macros become account macros when the character's slots are full. Without room for all, nothing is set up.
	local space = mine and Keys.Space(mine.addon, mine.jobs, mine.opts)
	if Shy.HubTurn then Shy.HubTurn() end
	if space and space.short > 0 then
		says.block = ("You can't set up your keys yet. They need %d macros and there's room for %d. Delete %d you don't use, on this character or the account. Your own macros aren't touched."):format(
			space.need, space.need - space.short, space.short)
	elseif space and space.spill > 0 then
		says.notes[#says.notes + 1] = ("%d of your keys' %d macros go with your account's macros, because this character's are full. Every character sees those. They're removed when you go back. Your own macros aren't touched."):format(
			space.spill, space.need)
	end
	if pick == "own" then
		says.safe = Hot.On() and "Your own hotkeys come back, each as it was before."
			or "Your hotkeys stay as they are. Only keys that do nothing now might get a button."
		local stuck = mine and not Hot.On() and Stuck(mine) or {}
		if #stuck > 0 then says.waits = stuck end
		return says
	end
	-- The abilities left off because you keep their keys. Not the ones you gave another key, or whose key already
	-- presses their button.
	local keep = Keeping()
	if keep and mine then
		local off = {}
		local ins = StandIns(Scheme(), keep) or EMPTY
		for _, job in ipairs(Keys.Jobs(mine.jobs, mine.opts.build and (mine.opts.build()))) do
			if job.key and keep[job.key] and not ins[job.key] and not Keys.Moving(job.key) and Hot.Pressing(job.key, mine.opts) == "" then
				off[#off + 1] = ("%s (%s)"):format(job.name, Keys.Key(job.key))
			end
		end
		if #off > 0 then says.keptOff = ("Left off, because you keep their keys: %s."):format(Several(off, HOTVIEW.most)) end
	end
	if Hot.On() then
		-- Only count the keys that did something before, as the preview does.
		local state = Hot.State()
		local kept = 0
		for key in pairs(state and state.set or EMPTY) do
			if (state.was[key] or "") ~= "" then kept = kept + 1 end
		end
		says.safe = kept == 1 and "1 of your hotkeys was changed. It's saved, and one click puts it back."
			or kept > 0 and ("%d of your hotkeys were changed. Each is saved, and one click puts them all back."):format(kept)
			or "Your hotkeys already matched, so nothing of yours changed."
		return says
	end
	local will = Hot.Plan(mine and mine.opts)
	for _, change in ipairs(will.changes) do
		if change.from ~= "" then says.changes = says.changes + 1 end
	end
	local click = plan and "one click in /shy keys" or "one click"
	if says.changes == 1 then
		says.safe = ("1 of your hotkeys changes. It's saved, and %s puts it back."):format(click)
	elseif says.changes > 1 then
		says.safe = ("%d of your hotkeys change. Each is saved, and %s puts them all back."):format(says.changes, click)
	elseif #will.changes > 0 then
		says.safe = #will.changes == 1 and "None of your hotkeys change. 1 key that does nothing now gets a button."
			or ("None of your hotkeys change. %d keys that do nothing now get a button."):format(#will.changes)
	else
		says.safe = "Your hotkeys already match, so nothing of yours changes."
	end
	if #will.freed > 0 then
		local keys = {}
		for i, key in ipairs(will.freed) do keys[i] = Keys.Key(key) end
		says.notes[#says.notes + 1] = ("These no longer press a bar: %s."):format(Several(keys, 12))
	end
	if not will.bar then says.warn = BAR_OFF.Says() end
	return says
end

-- One choice as a button. b.say, its sentence, is only shown when the panel has nothing but the choices.
local function HotTile(parent, width, pick, onPick)
	local def = HOTVIEW.picks[pick]
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, HOTVIEW.tall)
	UI.KeyPress(b, { fill = C.bg })
	b.title = UI.Text(b, def.title, UI.TYPE.card, true, C.head)
	b.title:SetPoint("TOPLEFT", HOTVIEW.pad, -HOTVIEW.pad)
	b.title:SetPoint("RIGHT", -HOTVIEW.pad, 0)
	b.title:SetJustifyH("LEFT")
	b.title:SetWordWrap(false)
	b.tag = UI.Text(b, def.tag, UI.TYPE.note, true, pick == "shy" and C.good or C.dim)
	b.tag:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -5)
	b.use = UI.Text(b, "Now", UI.TYPE.note, true, C.good)   -- on the choice in use, even while another is lit
	b.use:SetPoint("TOP", b.tag, "TOP")
	b.use:SetPoint("RIGHT", -HOTVIEW.pad, 0)
	b.tick = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.tick, Shy.Skin.GLYPH.tick)
	b.tick:SetSize(10, 10)
	b.tick:SetPoint("RIGHT", b.use, "LEFT", -5, 0)
	Theme.Tint(b.tick, C.good, 1)
	b.say = UI.Text(b, def.say, UI.TYPE.body, false, C.dim)
	b.say:Hide()
	b.say:SetPoint("TOPLEFT", b.tag, "BOTTOMLEFT", 0, -9)
	b.say:SetPoint("RIGHT", -HOTVIEW.pad, 0)
	b.say:SetJustifyH("LEFT")
	b.say:SetWordWrap(true)
	b.say:SetMaxLines(4)
	b:SetScript("OnClick", function() onPick(pick) end)
	return b
end

local unsaved = {}               -- unsaved[panel] = true for each list with picks that aren't saved yet

-- The three choices and the list of keys they change. Clicking or pointing at a choice only previews it.
-- plan, part and cut are the same as in Keys.Panel (Board.lua). onPick is called whenever something changes.
--   f:State()     the choice in use: "shy", "own" or "off". "set" means the hotkeys are bound but no keys are set up
--                 on this character.
--   f:Pending()   the choice the button would apply, "new" for a newer version of the layout, or nil for nothing to
--                 do. Always nil in setup.
--   f:Label()     the button's text
--   f:Use()       applies it. Returns false in combat.
--   f.shown       the choice being previewed
function Hot.Panel(parent, width, plan, onPick, part, cut)
	local f = CreateFrame("Frame", nil, parent)
	local each = math.floor((width - (#HOTVIEW.order - 1) * HOTVIEW.apart) / #HOTVIEW.order)
	local tiles = {}
	function f:State()
		local mine = watched[1]
		if mine and Keys.Has(mine.addon) then
			-- With character-specific key bindings, the layout can be set up without our hotkeys. That counts as "own".
			local mode = Keys.Mode()
			if mode == "shy" and not Hot.On() then return "own" end
			return mode
		end
		return Hot.On() and "set" or "off"
	end
	-- The highlighted choice: what you picked, else the one in use. With nothing set up it's "shy", so you see what
	-- you'd get.
	local function Lit()
		if plan then
			local pick = plan.keys and plan.keys.pick
			return HOTVIEW.picks[pick] and pick or "off"   -- "skip" (leave my keys alone) is drawn as "off"
		end
		if HOT.viewing then return HOT.viewing end
		local state = f:State()
		-- You picked "shy", but these key bindings don't have the hotkeys yet. Offer it.
		if state == "own" and Keys.Mode() == "shy" then return "shy" end
		return HOTVIEW.picks[state] and state ~= "off" and state or "shy"
	end
	function f:Pending()
		if plan then return nil end
		local lit = Lit()
		if lit ~= self:State() then return lit end
		-- Your keys come from an older version of the layout.
		local mine = watched[1]
		return mine and lit ~= "off" and Keys.Old(mine.addon) and "new" or nil
	end
	function f:Title(pick)
		return HOTVIEW.picks[pick].name
	end
	function f:Label()
		local pending = self:Pending()
		if pending == "new" then return "Update my keys" end
		return pending and HOTVIEW.picks[pending].act or "In use"
	end
	function f:Use()
		local mine = watched[1]
		local pick = self:Pending()
		if not pick or not mine then return true end
		if InCombatLockdown() then
			Shy.core:Print("you can change your keys once the fight is over.")
			return false
		end
		-- The keys are bound with the picks you've made, so save those too. If not, closing the list would drop picks
		-- that are already on your keys.
		if pick == "shy" or pick == "new" then
			for panel in pairs(unsaved) do
				Hot.Settle(panel.was)
				panel.was = nil
			end
			wipe(unsaved)
		end
		HOT.viewing = nil
		if pick == "new" then
			local result = Keys.Run(mine.addon, mine.jobs, mine.opts, true)
			if result then mine.waiting = result.waiting end
		elseif pick == "off" then
			Keys.Back(mine.addon, "keys")
		elseif Keys.Has(mine.addon) then
			Keys.SetMode(pick)
			mine.addon:Print(pick == "shy" and "your keys are set up now, hotkeys and all." or "your abilities are on your own hotkeys now.")
		else
			Keys.SetMode(pick)
			local result = Keys.Run(mine.addon, mine.jobs, mine.opts, true)
			if result then mine.waiting = result.waiting end
		end
		return true
	end
	-- Row frames are reused, and a redraw can put another key in a row. So a pick belongs to its entry (the key), not
	-- to the row it was started on.
	local listening              -- the row that has the keyboard while you press a key
	local asked                  -- the entry you're picking a key for
	local errs = {}              -- errs[key] = why its last pick failed. Shown on its row.
	-- Picks are only noted (Hotkeys.lua). Save binds them all, Discard drops them. In setup, finishing does it.
	-- f.was is a copy of the saved picks, for undoing. Take it at your first pick, never earlier: several of these
	-- lists can be open at once, and undoing to an old copy would throw away what another list saved.
	f.was = nil
	local function Noting()
		if not plan and not f.was then
			f.was = Hot.Picks()
			unsaved[f] = true
		end
		return true
	end
	-- Redraws. The onPick callback refreshes this panel too.
	local function Again(pick)
		Keys.look = Keys.look + 1
		if onPick then onPick(pick) else f:Refresh() end
	end
	-- Clicking a choice previews it until you pick another.
	local function Pick(pick)
		if plan then
			plan.keys = plan.keys or {}
			plan.keys.pick = pick
		else
			HOT.viewing = pick
		end
		Again(pick)
	end
	-- Pointing at a choice previews it too. A redraw takes about 40 ms, so Leave waits a frame. That way, moving from
	-- one choice to the next redraws once.
	local function Look(pick)
		f.leaving = nil
		-- Don't change the list while you're picking a key in it.
		if listening then return end
		if f.looking == pick then return end
		local was = f.looking or Lit()
		f.looking = pick
		if (pick or Lit()) ~= was then Again() end
	end
	local function Leave()
		f.leaving = true
		C_Timer.After(0, function()
			if f.leaving then Look(nil) end
		end)
	end
	for i, pick in ipairs(part ~= "changes" and part ~= "board" and HOTVIEW.order or EMPTY) do
		tiles[pick] = HotTile(f, each, pick, Pick)
		tiles[pick]:SetPoint("TOPLEFT", (i - 1) * (each + HOTVIEW.apart), 0)
		tiles[pick]:HookScript("OnEnter", function() Look(pick) end)
		tiles[pick]:HookScript("OnLeave", Leave)
		if cut then Shy.HubTurn() end
	end
	f.tiles = tiles
	-- Step 2 is the list. f.safe is its sentence and f.tally the count on the right.
	f.step2 = Hot.StepHead(f, 2, width)
	f.step2:SetPoint("TOPLEFT", 0, -(HOTVIEW.tall + 20))
	if cut and Shy.HubTurn then Shy.HubTurn() end
	f.safe = f.step2.say
	f.tally = f.step2.side
	local indent = HOT.step + HOT.stepGap
	f.part = part
	if part == "changes" then
		for _, tile in pairs(tiles) do tile:Hide() end
		f.step2:ClearAllPoints()
		f.step2:SetPoint("TOPLEFT")
		f.step2.plate:Hide()
		f.step2.title:Hide()
		f.safe:ClearAllPoints()
		f.safe:SetPoint("TOPLEFT")
		-- No room for the count on a narrow page. The sentence already says how many.
		f.countless = width < HOTVIEW.tallyFrom
		f.safe:SetWidth(f.countless and width or width - HOTVIEW.tallyWidth)
		indent = 0
	elseif part == "choose" then
		f.step2:Hide()
		for _, tile in pairs(tiles) do
			tile:SetHeight(HOTVIEW.choose)
			tile.say:Show()
		end
		f.chosen = UI.Text(f, "", UI.TYPE.label, false, C.text)
		f.chosen:SetPoint("TOPLEFT", 0, -(HOTVIEW.choose + 16))
		f.chosen:SetWidth(width)
		f.chosen:SetJustifyH("LEFT")
		f.chosen:SetWordWrap(true)
		-- The red warning. Shown while the previewed choice would change your keys.
		f.caution = CreateFrame("Frame", nil, f)
		f.caution:SetSize(width, HOTVIEW.caution)
		f.caution:SetPoint("TOPLEFT", 0, -(HOTVIEW.choose + 16))
		f.caution.sign = f.caution:CreateTexture(nil, "ARTWORK")
		UI.Mipped(f.caution.sign, Shy.MEDIA .. "GlyphAlert")
		f.caution.sign:SetSize(HOTVIEW.cautionSign, HOTVIEW.cautionSign)
		f.caution.sign:SetPoint("LEFT")
		Theme.Tint(f.caution.sign, C.bad)
		f.caution.words = UI.Text(f.caution, Keys.WARN, UI.TYPE.label, true, C.bad)
		f.caution.words:SetPoint("LEFT", f.caution.sign, "RIGHT", HOTVIEW.cautionGap, 0)
		f.caution:Hide()
	end
	f.notes = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.notes:SetPoint("TOPLEFT", f.safe, "BOTTOMLEFT", 0, -6)
	f.notes:SetWidth(width - indent)
	f.notes:SetJustifyH("LEFT")
	f.warn = UI.Text(f, "", UI.TYPE.note, false, C.alert)
	f.warn:SetWidth(width - indent)
	f.warn:SetJustifyH("LEFT")

	-- The list of keys that change. Each row is an entry from Hot.Yours (Hotkeys.lua). It has a Changes / Stays switch
	-- and a button to pick another key: click it, then press the key.
	f.caption = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.caption:SetJustifyH("LEFT")
	f.caption:SetWidth(width - indent)
	f.rows = {}
	local function Listen(row, on)
		if row == nil then return end
		row.target:EnableKeyboard(on)
		row.target:SetScript("OnKeyDown", on and row.heard or nil)
	end
	local function Stop()
		local row = listening
		listening, asked = nil, nil
		if row then Listen(row, false) end
		return row
	end
	f.Stop = Stop
	-- Notes the key you pressed for an entry. If the entry's key changes, it's for what the key did before. If you keep
	-- the key, it's for the ability that wanted it, or for strafing if it's a turn key.
	-- Returns true, or false with the reason. A third result is a question to ask first, if the key is already used.
	local function Pick(entry, key)
		if entry.steer and entry.kept then return Hot.SetHome(entry.strafeFrom or entry.key, entry.side, key, Noting()) end
		if entry.kept then return Hot.SetStandIn(entry.key, key, Noting()) end
		return Hot.SetHome(entry.key, entry.from, key, Noting())
	end
	-- Shows the result of a pick. After you confirm a question, the pick is tried again and can ask another one.
	local function Try(row, entry, key, ok, why, ask)
		errs[entry.key] = not ok and not ask and why ~= "" and why or nil
		Again()
		if not ask then return end
		UI.Confirm(row.target, ask.text, ask.yes, function()
			local sure, failed = Hot.TakeOver(key, ask, Noting())
			if not sure then return Try(row, entry, key, false, failed) end
			Try(row, entry, key, Pick(entry, key))
		end)
	end
	local function Picked(row, key)
		local entry = asked
		Stop()
		if not entry then return end
		Try(row, entry, key, Pick(entry, key))
	end
	-- EnableKeyboard is blocked in combat, so give the keyboard back just before it starts.
	f.guard = CreateFrame("Frame", nil, f)
	f.guard:RegisterEvent("PLAYER_REGEN_DISABLED")
	f.guard:SetScript("OnEvent", function()
		if Stop() then Again() end
	end)
	local function YourRow(i)
		local row = f.rows[i]
		if row then return row end
		row = CreateFrame("Frame", nil, f)
		row:SetSize(width, HOTVIEW.row)
		-- Every other row gets a background, to follow it across a wide window.
		row.band = row:CreateTexture(nil, "BACKGROUND")
		row.band:SetPoint("TOPLEFT", -8, 0)
		row.band:SetPoint("BOTTOMRIGHT", 8, 0)
		Theme.Paint(row.band, C.row, 0.5)
		row.band:Hide()
		row.key = CreateFrame("Button", nil, row)
		row.key:SetHeight(HOTVIEW.plate)
		row.key:SetPoint("TOPRIGHT", row, "TOPLEFT", HOTVIEW.lead - 12, -3)
		UI.KeyPlate(row.key)
		row.keyText = UI.Text(row.key, "", UI.TYPE.body, true, C.head)
		row.keyText:SetPoint("CENTER")
		-- The button that picks a key.
		row.target = CreateFrame("Button", nil, row)
		row.target:SetSize(HOTVIEW.target, HOTVIEW.plate)
		row.target:RegisterForClicks("LeftButtonUp")
		UI.KeyPress(row.target, { fill = C.bg })
		row.targetText = UI.Text(row.target, "", UI.TYPE.body, true, C.head)
		row.targetText:SetPoint("CENTER")
		-- What the picked key is for. It's the key's old action, or the ability if you keep the key.
		row.moved = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.moved:SetWordWrap(false)
		row.target:SetScript("OnEnter", function(self)
			if listening ~= row then
				UI.Tip(self, ("A key for %s"):format(row.moves or "it"),
					"Click, then press the key you want. Esc cancels. Backspace goes back to the suggested key.")
			end
		end)
		row.target:SetScript("OnLeave", function(self) UI.TipHide(self) end)
		row.target:SetScript("OnClick", function(self)
			UI.TipHide(self)
			if listening == row then
				Stop()
			elseif InCombatLockdown() then
				errs[row.entry.key] = "You can change your keys once the fight is over."
			else
				Stop()
				errs[row.entry.key] = nil
				listening, asked = row, row.entry
				Listen(row, true)
			end
			Again()
		end)
		-- The middle and side mouse buttons can be picked too.
		row.target:HookScript("OnMouseDown", function(_, button)
			local key = listening == row and HOT.mice[button]
			if key then Picked(row, Hot.Chord(key)) end
		end)
		row.heard = function(_, key)
			if HOT.metas[key] then return end
			if key == "ESCAPE" then
				Stop()
				Again()
			elseif key == "BACKSPACE" or key == "DELETE" then
				Picked(row, nil)
			else
				Picked(row, Hot.Chord(key))
			end
		end
		row.choice = UI.Segmented(row, { "Changes", "Stays" }, function()
			return row.entry and row.entry.kept and 2 or 1
		end, function(i)
			Stop()
			local entry = row.entry
			if entry then
				errs[entry.key] = nil
				if not Hot.Keep(entry.key, i == 2, Noting()) then errs[entry.key] = "You can change your keys once the fight is over." end
			end
			Again()
		end, { width = HOTVIEW.choice, height = HOTVIEW.plate })
		row.choice:SetPoint("TOPRIGHT", 0, -3)
		-- A row shows either row.does (one line, in columns) or row.head and row.sub (two lines of text). See RowDoes.
		row.does = UI.Text(row, "", UI.TYPE.label)
		row.does:SetJustifyH("LEFT")
		row.does:SetWordWrap(false)
		row.head = UI.Text(row, "", UI.TYPE.label)
		row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		for _, text in ipairs({ row.head, row.sub }) do
			text:SetJustifyH("LEFT")
			text:SetWordWrap(false)
		end
		row.does:SetPoint("TOPLEFT", HOTVIEW.lead, -4)
		row.head:SetPoint("TOPLEFT", HOTVIEW.lead, -3)
		row.sub:SetPoint("TOPLEFT", row.head, "BOTTOMLEFT", 0, -7)
		row.target:SetPoint("TOPRIGHT", -(HOTVIEW.choice + HOTVIEW.apart), -3)
		row.moved:SetPoint("RIGHT", row.target, "LEFT", -10, 0)
		row.moved:SetJustifyH("RIGHT")
		-- An extra line under a one-line row: why a pick failed, or what to press.
		row.aside = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.aside:SetPoint("TOPLEFT", row.does, "BOTTOMLEFT", 0, -4)
		row.aside:SetJustifyH("LEFT")
		row.aside:SetWordWrap(false)
		f.rows[i] = row
		return row
	end
	-- Returns the jobs by key.
	local function ByKey()
		local mine, at = watched[1], {}
		if not mine then return at end
		for _, job in ipairs(Keys.Jobs(mine.jobs, mine.opts.build and (mine.opts.build()))) do
			if job.key then at[job.key] = job end
		end
		return at
	end
	f.movedW = math.max(HOTVIEW.movedLeast, math.min(HOTVIEW.movedMost, math.floor(width * 0.22)))
	-- The column headings. With a row they read as a sentence: "R does Strike, instead of Chat Reply, which moves to
	-- Ctrl + R".
	f.cols = CreateFrame("Frame", nil, f)
	f.cols:SetHeight(HOTVIEW.cols)
	f.cols.goes = UI.Text(f.cols, "WHICH MOVES TO", UI.TYPE.small, true, C.dim)
	f.cols.goes:SetWidth(HOTVIEW.target)
	f.cols.goes:SetJustifyH("CENTER")
	f.cols.does = UI.Text(f.cols, "DOES", UI.TYPE.small, true, C.dim)
	f.cols.does:SetPoint("TOPLEFT", HOTVIEW.lead, 0)
	f.cols.off = UI.Text(f.cols, "INSTEAD OF", UI.TYPE.small, true, C.dim)
	f.cols.off:SetWidth(f.movedW)
	f.cols.off:SetJustifyH("RIGHT")
	f.cols.whose = UI.Text(f.cols, "THIS KEY", UI.TYPE.small, true, C.dim)
	f.cols.whose:SetWidth(HOTVIEW.choice)
	f.cols.whose:SetJustifyH("CENTER")
	f.cols.whose:SetPoint("TOPRIGHT")
	f.cols.goes:SetPoint("TOPRIGHT", f.cols.whose, "TOPLEFT", -HOTVIEW.apart, 0)
	f.cols.off:SetPoint("TOPRIGHT", f.cols.goes, "TOPLEFT", -10, 0)
	f.cols.key = UI.Text(f.cols, "KEY", UI.TYPE.small, true, C.dim)
	f.cols.key:SetJustifyH("RIGHT")
	f.cols.key:SetPoint("TOPRIGHT", f.cols, "TOPLEFT", HOTVIEW.lead - 12, 0)
	-- The headings inside the list: the keys you reach for most, then the rest.
	f.bands = {}
	local function Band(i)
		local band = f.bands[i]
		if band then return band end
		band = UI.Text(f, "", UI.TYPE.small, true, C.dim)
		band:SetJustifyH("LEFT")
		f.bands[i] = band
		return band
	end
	f.Band = Band
	f.more = Hot.More(f, width, function()
		f.expanded = not f.expanded
		Again()
	end)
	function f:Changed() return f.was ~= nil and Hot.Changed(f.was) end
	-- Binds your picks. Returns false in combat.
	function f:Save()
		if InCombatLockdown() then
			Shy.core:Print("you can change your keys once the fight is over.")
			return false
		end
		Stop()
		Hot.Settle(f.was)
		f:Fresh()
		Again()
		return true
	end
	function f:Discard()
		Stop()
		if f.was then Hot.Unpick(f.was) end
		f:Fresh()
		Again()
	end
	if not plan then
		-- The Save bar. It only shows while there are changes to save. The list scrolls under it, so its background is
		-- always solid.
		local bar = CreateFrame("Frame", nil, f)
		bar:SetHeight(HOTVIEW.saveTall)
		bar:SetPoint("LEFT")
		bar:SetPoint("RIGHT")
		bar.fill = bar:CreateTexture(nil, "BACKGROUND")
		bar.fill:SetPoint("TOPLEFT", 0, 0)
		bar.fill:SetPoint("BOTTOMRIGHT", 0, -HOTVIEW.saveUnder)
		Theme.Paint(bar.fill, C.bg, 1)
		bar.shade = bar:CreateTexture(nil, "BACKGROUND")
		bar.shade:SetHeight(HOTVIEW.saveShade)
		bar.shade:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 0)
		bar.shade:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 0)
		Shy.Gradient(bar.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, UI.FOOT_SHADE)
		bar.rule = UI.Groove(bar, "TOP")
		bar.says = UI.Text(bar, "", UI.TYPE.body, false, C.text)
		bar.says:SetJustifyH("LEFT")
		bar.save = UI.Button(bar, "Save", 104, function() f:Save() end)
		bar.discard = UI.Button(bar, "Discard", 96, function() f:Discard() end)
		bar.discard:SetPoint("RIGHT", bar.save, "LEFT", -8, 0)
		-- The /shy window makes the bar as wide as itself. left and right line its content up with the list. under is
		-- how far the background goes on below the bar, to reach the window's edge.
		function bar:Inset(left, right, under)
			self.inset = { left, right }
			self.fill:SetPoint("BOTTOMRIGHT", 0, -(under or HOTVIEW.saveUnder))
			self.says:ClearAllPoints()
			self.says:SetPoint("LEFT", left, -2)
			self.save:ClearAllPoints()
			self.save:SetPoint("RIGHT", -right, -2)
		end
		bar:Inset(0, 0)
		bar:Hide()
		f.bar = bar
		if cut and Shy.HubTurn then Shy.HubTurn() end
	end
	-- Returns the text about unsaved changes, or nil if there are none. keep, standIn and took are about the same key,
	-- so they count as one change. homeAt goes by the old action, so it counts apart.
	local function Waiting()
		if not f.was then return nil end
		local book, n = Hot.Choices(), 0
		local keys = {}
		for _, name in ipairs({ "keep", "standIn", "took", "homeAt" }) do
			local now, before = book[name] or EMPTY, f.was[name] or EMPTY
			local seen = name == "homeAt" and {} or keys
			for k, v in pairs(now) do
				if before[k] ~= v then seen[k] = true end
			end
			for k, v in pairs(before) do
				if now[k] ~= v then seen[k] = true end
			end
			if name == "homeAt" then
				for _ in pairs(seen) do n = n + 1 end
			end
		end
		for _ in pairs(keys) do n = n + 1 end
		if n == 0 then return nil end
		return ("%d %s waiting. Nothing is bound until you save."):format(n, n == 1 and "change" or "changes")
	end
	f.Waiting = Waiting
	-- Returns a list of keys as text, with a run of numbers shortened to "Shift + 1 to 6".
	local function KeysSaid(keys)
		local shift, digits = true, {}
		for i, key in ipairs(keys) do
			local n = key:match("^SHIFT%-(%d)$")
			if not n then shift = false end
			digits[i] = tonumber(n)
		end
		if shift and #keys > 2 and digits[#digits] - digits[1] == #keys - 1 then
			return ("Shift + %d to %d"):format(digits[1], digits[#digits])
		end
		local said = {}
		for i, key in ipairs(keys) do said[i] = Keys.Key(key) end
		return Several(said, HOT.named)
	end
	-- Returns the text for the "Does" column. Nil means the row can't be one line and needs RowSays.
	-- What kind of row it is:
	--   entry.note    only information, with nothing to pick
	--   entry.wait    an ability left without a key (on your own hotkeys)
	--   entry.steer   a key that turned you, and strafes in the new layout
	--   entry.move    any key you move with
	--   entry.kept    a key you chose to keep
	local function RowDoes(entry, job, on)
		if entry.note or entry.wait or entry.steer or entry.move then return nil end
		if entry.kept then return BindingCalled(entry.from) end
		return job and job.name or "a free button"
	end
	-- Returns the two lines of text for a row. on: true if the hotkeys are already set, so it says "is on" and not
	-- "goes on".
	local function RowSays(entry, job, on)
		local key = Keys.Key(entry.key)
		if entry.note then return entry.note.head, entry.note.sub end
		if entry.wait then
			local does = GetBindingAction(entry.key)
			return ("%s waits for a key"):format(entry.wait.name),
				does ~= "" and ("%s stays %s."):format(key, BindingCalled(does)) or ("%s stays as it is."):format(key)
		end
		local name = BindingCalled(entry.from)
		if entry.steer then
			local strafe = GetBindingName(entry.side)
			if entry.kept then
				-- there: you already strafe with that key
				local there = entry.strafeAt and GetBindingAction(entry.strafeAt) == entry.side
				return ("%s stays on %s"):format(name, key), entry.strafeAt
					and ("%s %s %s."):format(strafe, (on or there) and "is on" or "goes on", Keys.Key(entry.strafeAt))
					or ("Pick a key for %s, or it has none."):format(strafe)
			end
			local sub
			if entry.home then
				sub = ("%s %s %s."):format(name, on and "is on" or "goes on", Keys.Key(entry.home))
			elseif entry.also then
				sub = ("%s is still on %s."):format(name, Keys.Key(entry.also))
			else
				sub = ("Pick a key for %s, or hold the right mouse button to turn."):format(name)
			end
			return ("%s %s %s"):format(strafe, on and "is on" or "goes on", key), sub
		end
		if entry.move then
			return ("%s %s %s"):format(GetBindingName(entry.to), on and "is on" or "goes on", key),
				("%s did %s. It's one of the keys you move with."):format(key, name)
		end
		if entry.kept then
			local sub
			if not job then
				sub = "Kept as you have it."
			elseif entry.standIn then
				sub = ("%s %s %s instead."):format(job.name, on and "is on" or "goes on", Keys.Key(entry.standIn))
			else
				sub = ("%s is left off until you pick a key for it."):format(job.name)
			end
			return ("%s stays on %s"):format(name, key), sub
		end
		local becomes = ("%s %s %s."):format(key, on and "is" or "becomes", job and job.name or "a free button")
		if entry.home then
			return ("%s %s %s"):format(name, on and "is on" or "moves to", Keys.Key(entry.home)), becomes
		end
		local still = entry.also and (" Still on %s."):format(Keys.Key(entry.also))
			or (on and " It has no key now. Pick one." or " Pick a key for it, or it has none.")
		return ("%s %s %s"):format(name, on and "is no longer on" or "leaves", key), becomes .. still
	end
	-- Returns the count beside the caption: "8 move  ·  2 kept as yours  ·  1 with no key".
	local function Tally(entries)
		local moved, kept, none = 0, 0, 0
		for _, entry in ipairs(entries) do
			if entry.note then
				-- not counted
			elseif entry.kept then
				kept = kept + 1
			elseif entry.home or entry.move then
				moved = moved + 1
			elseif not entry.also then
				none = none + 1
			end
		end
		local parts = {}
		if moved > 0 then parts[#parts + 1] = ("%d %s"):format(moved, moved == 1 and "moves" or "move") end
		if kept > 0 then parts[#parts + 1] = ("%d kept as yours"):format(kept) end
		if none > 0 then parts[#parts + 1] = ("%d with no key"):format(none) end
		return table.concat(parts, "  ·  ")
	end
	-- True if the list has both kinds of keys (must and not), so the headings are needed.
	local function AnyOther(rows, tail, must)
		for i = 1, tail - 1 do
			local entry = rows[i]
			if entry and not entry.note and (entry.must == true) ~= (must == true) then return true end
		end
		return false
	end
	-- With nothing else on the page, the list is shown in full, without "Show more".
	local whole = part == "changes"
	-- Draws the list under `above`. Returns its height, 0 for an empty list.
	local function Yours(above, shown)
		local mine = watched[1]
		local all = shown == "shy" and mine and Hot.Yours(mine.opts) or EMPTY
		if cut and Shy.HubTurn then Shy.HubTurn() end
		-- On your own hotkeys, list the abilities left without a key.
		if shown == "own" and f.says and f.says.waits then
			all = {}
			for i, job in ipairs(f.says.waits) do all[i] = { key = job.key, from = "", wait = job, at = i } end
		end
		-- The keys that changed your action bar's page share one row. The turn keys come after the list and always show.
		local entries, paging, sides = {}, {}, {}
		for _, entry in ipairs(all) do
			if entry.paging and not entry.kept then
				paging[#paging + 1] = entry.key
			elseif entry.steer then
				sides[#sides + 1] = entry
			else
				entries[#entries + 1] = entry
			end
		end
		-- The keys you'd miss most come first. An action that another key still does comes last in its group.
		local function Rank(entry)
			local rank = (entry.must and 0 or 2) + 1
			return (entry.also and not entry.home) and rank + 1 or rank
		end
		table.sort(entries, function(a, b)
			local ra, rb = Rank(a), Rank(b)
			if ra ~= rb then return ra < rb end
			return a.at < b.at
		end)
		-- Your picks change the ranking. Each key keeps the place it got first, so the list doesn't reorder while you use
		-- it.
		if f.placedFor ~= shown then
			f.place, f.placed, f.placedFor = {}, 0, shown
		end
		for _, entry in ipairs(entries) do
			if not f.place[entry.key] then
				f.placed = f.placed + 1
				f.place[entry.key] = f.placed
			end
		end
		table.sort(entries, function(a, b) return f.place[a.key] < f.place[b.key] end)
		f.yours = entries
		local visible = {}
		for i, entry in ipairs(entries) do
			-- Never hide a key you're picking for, or one that shows an error.
			local held = (asked ~= nil and asked.key == entry.key) or errs[entry.key] ~= nil
			if whole or i <= HOTVIEW.rows or f.expanded or held then visible[#visible + 1] = entry end
		end
		local hidden = #entries - #visible
		local on = Hot.On()
		local notes = {}
		for _, entry in ipairs(sides) do notes[#notes + 1] = entry end
		if #paging > 0 then
			notes[#notes + 1] = { key = paging[1], note = { plate = (KeysSaid(paging):gsub(" %+ ", " "):gsub(" to ", "-")),
				head = on and "These no longer turn your bar's pages" or "These will no longer turn your bar's pages",
				sub = "They press your right side bar's buttons instead." } }
		end
		f.caption:SetShown(#entries + #notes > 0)
		f.tally:SetShown(#entries > 0 and not f.countless)
		f.more:Set((hidden > 0 and ("Show %d more"):format(hidden)) or (f.expanded and #entries > HOTVIEW.rows and "Show fewer") or nil)
		local rows = {}
		for _, entry in ipairs(visible) do rows[#rows + 1] = entry end
		local tail = #rows + 1       -- the first row after the list. "Show more" goes above it.
		for _, entry in ipairs(notes) do rows[#rows + 1] = entry end
		for i = #rows + 1, #f.rows do f.rows[i]:Hide() end
		for _, band in ipairs(f.bands) do band:Hide() end
		if #rows == 0 then
			f.more:Set(nil)
			return 0
		end
		if shown == "own" then
			f.caption:SetText("Their keys do something else. \"Set it up for me\" gives each one a separate key.")
			f.tally:SetText(("%d %s"):format(#entries, #entries == 1 and "waits" or "wait"))
		else
			f.caption:SetText(on and "Switch any back, or click a key to pick where it went."
				or "Take the new key or keep yours. Click a key on the right to pick another.")
			f.tally:SetText(Tally(entries))
		end
		if part == "changes" then f.caption:SetText("") end   -- the page's heading already says it
		f.caption:ClearAllPoints()
		f.caption:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -10)
		local jobs = ByKey()
		local textRight = width - HOTVIEW.lead - HOTVIEW.choice - HOTVIEW.apart
		local movedRight = width - HOTVIEW.choice - HOTVIEW.apart - HOTVIEW.target - 10   -- right edge of "Instead of"
		local y = -8
		local bands = 0           -- headings used so far
		local banded = {}         -- banded[must] = true once that group has its heading
		local striped = 0
		-- Only name the columns if some row uses them.
		local named = false
		for _, entry in ipairs(rows) do
			if not ((entry.move and not entry.steer) or entry.note or entry.wait) then named = true end
		end
		f.cols:SetShown(named)
		if named then
			f.cols:ClearAllPoints()
			f.cols:SetWidth(width)
			f.cols:SetPoint("TOPLEFT", f.caption, "BOTTOMLEFT", -indent, y)
			y = y - HOTVIEW.cols
		end
		for i, entry in ipairs(rows) do
			if i == tail and i > 1 and f.more:IsShown() then
				f.more:ClearAllPoints()
				f.more:SetPoint("TOPLEFT", f.caption, "BOTTOMLEFT", -indent, y + 2)
				y = y - HOT.moreTall - 6
			end
			-- Each heading is only used once. Rows keep their places, so the two groups can get mixed.
			if i < tail and not entry.note and not banded[entry.must == true] and AnyOther(rows, tail, entry.must) then
				banded[entry.must == true] = true
				bands = bands + 1
				local band = f.Band(bands)
				band:SetText(entry.must and "KEYS YOU REACH FOR MOST" or "THE REST OF THEM")
				band:ClearAllPoints()
				band:SetPoint("TOPLEFT", f.caption, "BOTTOMLEFT", -indent, y - (i > 1 and 10 or 0))
				band:Show()
				y = y - HOTVIEW.band - (i > 1 and 10 or 0)
			end
			local row = YourRow(i)
			if cut and Shy.HubTurn then Shy.HubTurn() end
			row.entry = entry
			local job = not entry.note and jobs[entry.key] or nil
			local head, sub = RowSays(entry, job, on and not entry.pending)
			row.keyText:SetText(entry.note and entry.note.plate or Hot.Plate(entry.key))
			row.key:SetWidth(math.max(HOTVIEW.plate + 8, math.ceil(row.keyText:GetStringWidth()) + 14))
			row.head:SetText(head)
			-- You can't keep a key you move with, but you can keep a turn key.
			local fixed = (entry.move and not entry.steer) or entry.note
			local wide = entry.note and (width - HOTVIEW.lead) or textRight
			row.head:SetWidth(wide)
			Theme.Ink(row.head, C.text)
			local err = errs[entry.key]
			local picking = asked ~= nil and not entry.note and asked.key == entry.key
			if picking then
				local what = entry.steer and (entry.kept and GetBindingName(entry.side) or BindingCalled(entry.from))
					or entry.kept and (job and job.name or "it") or BindingCalled(entry.from)
				sub = ("Press the key for %s. Esc cancels."):format(what)
			end
			row.choice:SetShown(not fixed and not entry.wait)
			row.choice:Refresh()
			-- target: whether there's something to pick a key for. Not for a kept key that no ability wanted.
			local target = entry.steer == true or (not entry.note and not entry.wait
				and (entry.kept and job ~= nil or not entry.kept)) or false
			row.target:SetShown(target)
			row.moves = nil
			if target then
				row.moves = entry.steer and (entry.kept and GetBindingName(entry.side) or BindingCalled(entry.from))
					or entry.kept and (job and job.name or nil)
					or (entry.from ~= nil and entry.from ~= "" and BindingCalled(entry.from) or nil)
			end
			local does = RowDoes(entry, job, on and not entry.pending)
			row.does:SetShown(does ~= nil)
			row.head:SetShown(does == nil)
			row.sub:SetShown(does == nil)
			-- Clear the unused text, or it would keep what another key left in this row.
			if does then row.head:SetText("") row.sub:SetText("") else row.does:SetText("") end
			if does then
				row.does:SetText(does)
				row.does:SetWidth(math.max(60, movedRight - HOTVIEW.lead - HOTVIEW.apart - f.movedW))
				Theme.Ink(row.does, C.text)
				row.moved:SetWidth(f.movedW)
			else
				row.sub:SetText(err or sub)
				Theme.Ink(row.sub, err and C.alert or picking and C.head or C.dim)
				row.sub:SetWidth(target and movedRight - HOTVIEW.lead or wide)
				row.moved:SetWidth(0)
			end
			row.moved:SetShown(target and row.moves ~= nil)
			if target then
				local at = entry.steer and (entry.kept and entry.strafeAt or entry.home)
					or entry.kept and entry.standIn or (not entry.kept and entry.home)
				row.moved:SetText(row.moves or "")
				row.targetText:SetText(picking and "Press a key" or (at and Hot.Plate(at)) or "Pick a key")
				Theme.Ink(row.targetText, (picking or not at) and C.good or C.head)
				row.target:SetOn(picking)
			end
			-- The extra line: an error, what to press, or another key that still does the old action.
			local aside = err or (picking and sub)
				or (does and not entry.kept and not entry.home and entry.also
					and ("%s is still on %s."):format(BindingCalled(entry.from), Keys.Key(entry.also)))
				or (does and not target and not entry.kept and "It has no key now.") or nil
			row.aside:SetShown(does ~= nil and aside ~= nil)
			if not (does and aside) then row.aside:SetText("") end
			if does and aside then
				row.aside:SetText(aside)
				row.aside:SetWidth(movedRight - HOTVIEW.lead)
				Theme.Ink(row.aside, err and C.alert or picking and C.head or C.dim)
			end
			local tall = does and (HOTVIEW.cell + (aside and HOTVIEW.asideTall or 0)) or HOTVIEW.row
			row:SetSize(width, tall)
			striped = striped + 1
			row.band:SetShown(i < tail and striped % 2 == 0)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", f.caption, "BOTTOMLEFT", -indent, y)
			row:Show()
			y = y - tall
		end
		-- If the key you're picking for is in another row now, move the keyboard there. If it's gone, stop picking.
		if asked then
			local now
			for _, row in ipairs(f.rows) do
				if row:IsShown() and row.entry and not row.entry.note and row.entry.key == asked.key then now = row end
			end
			if not now then
				Stop()
			elseif now ~= listening then
				Listen(listening, false)
				listening = now
				Listen(now, true)
			end
		end
		if f.more:IsShown() and tail > #rows then
			f.more:ClearAllPoints()
			f.more:SetPoint("TOPLEFT", f.caption, "BOTTOMLEFT", -indent, y + 2)
			y = y - HOT.moreTall - 6
		end
		local tall = 10 + math.ceil(f.caption:GetStringHeight()) - y + 4
		return tall
	end

	function f:Refresh()
		local lit, state = Lit(), self:State()
		-- looking: the choice under the mouse. Keys.Pretend makes every key lookup answer for that choice.
		local shown = self.looking or lit
		self.shown = shown
		Keys.Pretend(shown == "shy" and "shy" or "own")
		local changed = state ~= "off"
		if tiles.off then
			tiles.off.tag:SetText(changed and "Kept safe" or HOTVIEW.picks.off.tag)
			Theme.Ink(tiles.off.tag, changed and C.good or C.dim)
		end
		-- Until your keys are set up, the red tag says it changes them.
		if tiles.shy then
			local laid = state == "shy" or state == "own"
			if tiles.shy.laid ~= laid then
				tiles.shy.laid = laid
				tiles.shy.tag:SetText(laid and HOTVIEW.picks.shy.tag or HOTVIEW.changes)
				Theme.Ink(tiles.shy.tag, laid and C.good or C.bad)
			end
		end
		for name, tile in pairs(tiles) do
			local used = name == state
			tile:SetOn(name == lit)
			tile.tick:SetShown(used)
			tile.use:SetShown(used)
		end
		local says = Hot.Said(shown, plan)
		self.says = says
		if cut and Shy.HubTurn then Shy.HubTurn() end
		if part == "board" then return end   -- this panel is hidden there. The board only reads its choice.
		self.step2.title:SetText(shown == "shy" and "What changes for you" or shown == "own" and "What stays, and what waits"
			or (changed and "Everything goes back" or "Nothing changes"))
		self.safe:SetText(says.safe)
		self.tally:SetText("")
		if part == "choose" then
			local caution = shown == "shy" and state ~= "shy"
			local down = HOTVIEW.choose + 16 + (caution and HOTVIEW.caution + HOTVIEW.cautionGap or 0)
			if self.cautioned ~= caution then
				self.cautioned = caution
				self.caution:SetShown(caution)
				self.chosen:ClearAllPoints()
				self.chosen:SetPoint("TOPLEFT", 0, -down)
			end
			self.chosen:SetText(says.safe)
			local warn = says.block or says.warn
			self.warn:ClearAllPoints()
			self.warn:SetPoint("TOPLEFT", self.chosen, "BOTTOMLEFT", 0, -8)
			self.warn:SetText(warn or "")
			for _, piece in ipairs({ self.notes, self.caption, self.more }) do piece:Hide() end
			for _, row in ipairs(self.rows) do row:Hide() end
			self:SetSize(width, down + math.ceil(self.chosen:GetStringHeight())
				+ (warn and 8 + math.ceil(self.warn:GetStringHeight()) or 0))
			return
		end
		self.notes:SetText(table.concat(says.notes, "\n"))
		says.warn = says.block or says.warn
		self.warn:SetText(says.warn or "")
		local tall = part == "changes" and math.ceil(self.safe:GetStringHeight()) or HOTVIEW.tall + 20 + self.step2:Fit()
		if #says.notes > 0 then tall = tall + 6 + math.ceil(self.notes:GetStringHeight()) end
		self.warn:ClearAllPoints()
		local last = #says.notes > 0 and self.notes or self.safe
		self.warn:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
		if says.warn then
			tall = tall + 6 + math.ceil(self.warn:GetStringHeight())
			last = self.warn
		end
		tall = tall + Yours(last, shown)
		-- If f.foot is set (the /shy window), it puts the Save bar at the bottom of the window. Otherwise the bar goes
		-- under the list.
		if self.bar then
			local waiting = Waiting()
			self.bar.says:SetText(waiting or "")
			if self.foot then
				self.foot(waiting ~= nil and self.bar or nil)
			else
				self.bar:SetShown(waiting ~= nil)
				if waiting then
					self.bar:ClearAllPoints()
					self.bar:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(tall + 14))
					self.bar:SetPoint("RIGHT")
					tall = tall + 14 + HOTVIEW.saveTall
				end
			end
		end
		self:SetSize(width, tall)
	end
	-- Forgets the undo copy and the errors.
	function f:Fresh()
		f.was, unsaved[f] = nil, nil
		errs = {}
	end
	f:SetScript("OnShow", function(self)
		self:Fresh()
		if not cut or self.dirty then
			self.dirty = nil
			self:Refresh()
		end
	end)
	f:SetScript("OnHide", function(self)
		self.looking = nil
		self.Stop()
		-- Drop picks that weren't saved.
		if self.was then
			if Hot.Changed(self.was) then
				Hot.Unpick(self.was)
				self.dirty = true
			end
			self.was, unsaved[self] = nil, nil
		end
		Keys.Pretend(nil)
	end)
	if not (cut and (part == "changes" or part == "choose")) then
		if cut and Shy.HubTurn then Shy.HubTurn() end
		f:Refresh()
	end
	return f
end

---------------------------------------------------------------------------
-- How you play: WASD, ASDF or a gamepad
---------------------------------------------------------------------------

-- Picking the gamepad doesn't set it up. It only shows it in the /shy window, or makes setup's answer about it
-- (plan.keys.pad).
function Keys.Movement(parent, width, plan, cut)
	local f = CreateFrame("Frame", nil, parent)
	local pads = ns.MiniPad ~= nil and Keys.PadReady()
	local count = pads and 3 or 2
	local each = math.floor((width - (count - 1) * MINI.apart) / count)
	local stood = each - MINI.inset - MINI.board - MINI.words - MINI.edge < MINI.room
	local tall = stood and MINI.stood.tall or pads and MINI.tallThree or MINI.tall
	local choices = {}
	local function Pick(scheme)
		if scheme == "pad" then
			if plan then
				plan.keys = plan.keys or {}
				plan.keys.pad = true
			else
				Keys.SetView("pad")
			end
		else
			if plan and plan.keys then plan.keys.pad = nil end
			if not plan then Keys.SetView(nil) end
			if not Keys.SetScheme(scheme) then Shy.core:Print("you can switch how you move once the fight is over.") end
		end
		Keys.look = Keys.look + 1
		f:Refresh()
		if plan then Shy:Fire("SHY_KEYS_SCHEME", Keys.Viewing()) end   -- redraws setup's other pages
	end
	-- Two short lines each, to fit three cards next to each other.
	choices.wasd = Choice(f, each, tall, "wasd", "W forward,\nS back.", Pick, stood, cut)
	if cut and Shy.HubTurn then Shy.HubTurn() end
	choices.asdf = Choice(f, each, tall, "asdf", "S forward,\nF back.", Pick, stood, cut)
	choices.wasd:SetPoint("TOPLEFT")
	choices.asdf:SetPoint("LEFT", choices.wasd, "RIGHT", MINI.apart, 0)
	if pads then
		if cut and Shy.HubTurn then Shy.HubTurn() end
		choices.pad = Choice(f, each, tall, "pad", "Triggers pick\na row.", Pick, stood, cut)
		choices.pad:SetPoint("LEFT", choices.asdf, "RIGHT", MINI.apart, 0)
	end
	f.choices = choices
	f.note = UI.Text(f, "", UI.TYPE.body, false, C.alert)
	f.note:SetPoint("TOPLEFT", choices.wasd, "BOTTOMLEFT", 0, -10)
	f.note:SetWidth(width)
	f.note:SetJustifyH("LEFT")
	f:SetSize(width, tall)
	function f:Refresh(kept)
		if Drawn(self, nil, kept) then return end
		local pad = choices.pad ~= nil and (plan and (plan.keys and plan.keys.pad == true) or (not plan and Keys.Viewing() == "pad"))
		local now = pad and "pad" or Keys.Scheme()
		local mine = Keys.Mine()
		for scheme, b in pairs(choices) do
			b:SetOn(scheme == now)
			local set = mine ~= nil and (scheme == "pad" and Keys.Has(mine.addon, "pad") or (scheme == Keys.Scheme() and Keys.Has(mine.addon)))
			b.state:SetText(set and "Set up" or "")
		end
		if choices.pad then choices.pad.board:Draw() end
		-- Say so if the game still moves you with other keys.
		local forward = Scheme().forward
		local moves = pad
		for _, key in ipairs({ GetBindingKey("MOVEFORWARD") }) do
			if key == forward then moves = true end
		end
		self.note:SetText(moves and "" or (Keys.Mode() == "shy" and "Your %s doesn't move you forward yet. Setting up your keys takes care of it."
			or "Your %s doesn't move you forward yet. Bind it in the game's key bindings."):format(forward))
		self:SetSize(width, tall + (moves and 0 or 26))
	end
	Shy:On("SHY_KEYS_SCHEME", function()
		if f:IsVisible() then f:Refresh(true) end
	end)
	f:SetScript("OnShow", function(self)
		if not cut or self.drawn then self:Refresh(true) end
	end)
	if not cut then f:Refresh() end
	return f
end

ns.HOTVIEW = HOTVIEW   -- used by Room.lua
