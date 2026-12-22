-- Settings: the game's own windows and bars. One choice for them all, as setup's Start page has it (T:LookChoice), then
-- a table (ns.LookTable): every piece a row, Our look and Redesigned its two switches, the same table on setup's page.
-- With a voice addon here, a row of its own under the quest window: built in, or kept on its own (Shy.Voice).
-- Then each piece's own settings while it is on.
-- Told as this file loads: it is the last, so every module has registered.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- The table's groups, in order, by a module's `group` (none: on your screen). The windows with one made new come first.
local GROUPS = {
	{ title = "On your screen", kinds = { "screen" } },
	{ title = "Windows", kinds = { "rebuilt", "window" } },
}
local CHOICES = { "The game's", "Our look", "Redesigned" }

-- What a redesign gives you, in a few words: under its name in the table.
local SAY = {
	trainer = "What you can learn now, and Train all.", professions = "Each recipe, and how far it takes your skill.",
	spells = "The Classic spellbook, and your build marked.", mail = "Take all, and a To field that knows names.",
	merchant = "Repair and sell junk on top, upgrades marked.", questwindow = "Quests and gossip, with suggested rewards.",
	flights = "Each flight's time, cost and route.", guild = "Its chat, who's online and a roster to search.",
	minimap = "Square, with the zone on a strip.",
}

local function Never() return false end
local function Here(m) return m.id ~= "framed" and (m.shown == nil or m.shown() == true) end

-- A piece's kind in the table. new: a window we made new (Our look: the game's own in your theme's frame; Redesigned:
-- ours). square: the minimap (Redesigned: square). look: our look alone, nothing redesigned.
local function Kind(m)
	if m.group == "rebuilt" then return "new" end
	if m.id == "minimap" then return "square" end
	return "look"
end
local function Square()
	return T.db.options.minimap == nil or T.db.options.minimap.square ~= false
end

-- (A piece that dresses the game's own stands down in a look that keeps the game's art: its box says so.)
local function Free(m)
	return function()
		if ns.KeepsGameArt(m) then return false, "The game's own look keeps the game's art here." end
		return true
	end
end

-- The pieces in the table's order, each with the group it opens (`group`: its title, on the first of each).
local function Pieces()
	local out = {}
	for _, g in ipairs(GROUPS) do
		local first = true
		for _, kind in ipairs(g.kinds) do
			for _, m in ipairs(ns.modules) do
				if (m.group or "screen") == kind and Here(m) then
					out[#out + 1] = { m = m, group = first and g.title or nil }
					first = false
				end
			end
		end
	end
	return out
end

-- The table. COL: a switch's column; HEAD: the heading row; GROUP: a group's caption; ROW: a piece with a redesign (its
-- name, and what it gives under it); SINGLE: one without; GAP: between rows; NAME, SAY: their letters.
local TABLE = { col = 84, head = 24, group = 24, row = 40, single = 28, gap = 2, name = Shy.UI.TYPE.label, say = Shy.UI.TYPE.note, box = 18 }

local function RowHeight(m) return Kind(m) == "look" and TABLE.single or TABLE.row end

-- The voice addon's row: only while one is here. Unticked by default, it is left alone.
local function Voiced() return Shy.Voice ~= nil and Shy.Voice.Here() end
local VOICE = { after = "questwindow", say = "Built into our quest window. Unticked, it works on its own.",
	help = "Its voice plays in our quest window, with keys there to stop, play and skip it. You move its captions in Edit Mode. Unticked, Shy leaves it alone." }

-- How tall the table stands now.
function ns.LookTableHeight()
	local tall = TABLE.head + (Voiced() and TABLE.row + TABLE.gap or 0)
	for _, piece in ipairs(Pieces()) do
		if piece.group then tall = tall + TABLE.group end
		tall = tall + RowHeight(piece.m) + TABLE.gap
	end
	return tall
end

-- Every piece of the game's own a row, two switches each: Our look, your theme's frame on it; Redesigned, one we made
-- new in its place. A piece with nothing redesigned has a dash there. Each switch is its setting's (Settings.Change).
-- picked(id): told of each switch made here, for setup to keep your picks.
-- step(): given by a room that makes its rows over several frames; asked after each row, it may put the rest off.
function ns.LookTable(parent, width, picked, step)
	local UI = Shy.UI
	local C = UI.colors
	local f = CreateFrame("Frame", nil, parent)
	local heads, rows, groups = {}, {}, {}

	heads.piece = UI.Text(f, "Piece", Shy.UI.TYPE.body, true, C.head)
	heads.look = UI.Text(f, "Our look", Shy.UI.TYPE.body, true, C.head)
	heads.new = UI.Text(f, "Redesigned", Shy.UI.TYPE.body, true, C.head)
	for _, key in ipairs({ "look", "new" }) do
		heads[key]:SetWidth(TABLE.col)
		heads[key]:SetJustifyH("CENTER")
	end
	local rule = f:CreateTexture(nil, "ARTWORK")
	rule:SetHeight(1)
	UI.Paint(rule, C.border)

	local function Set(key, v, m)
		Shy.Settings.Change("Skin", key, v and true or false)
		if picked then picked(m.id) end
		f:Refresh()
	end

	local function Row(m)
		local row = CreateFrame("Frame", nil, f)
		row.m = m
		local kind = Kind(m)
		row.name = UI.Text(row, m.title, TABLE.name, true, C.text)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		if kind ~= "look" then
			row.say = UI.Text(row, SAY[m.id] or "", TABLE.say, false, C.dim)
			row.say:SetJustifyH("LEFT")
			row.say:SetWordWrap(false)
		end
		-- (What its switches read, kept to tell whether the table changed: Changed.)
		local function Restyled() return m:Restyled() end
		if kind == "new" then
			local function Themed() return ns.Themed(m.id) end
			row.look = UI.Checkbox(row, "", Themed,
				function(v) Set("themed." .. m.id, v, m) end, { box = TABLE.box })
			row.new = UI.Checkbox(row, "", Restyled,
				function(v) Set("modules." .. m.id, v, m) end, { box = TABLE.box })
			row.reads = { Themed, Restyled }
		else
			local free = Free(m)
			row.look = UI.Checkbox(row, "", Restyled,
				function(v) Set("modules." .. m.id, v, m) end, { box = TABLE.box, enabled = free })
			row.reads = { Restyled, free }
		end
		if kind == "square" then
			-- (Square is the restyled minimap's: it comes with our look.)
			local function Squared() return m:Restyled() and Square() end
			row.reads[#row.reads + 1] = Squared
			row.new = UI.Checkbox(row, "", Squared,
				function(v)
					if v and not m:Restyled() then Shy.Settings.Change("Skin", "modules." .. m.id, true) end
					Set("options.minimap.square", v, m)
				end, { box = TABLE.box })
		elseif kind == "look" then
			row.none = UI.Text(row, "\226\128\148", TABLE.name, false, C.dim)   -- (a dash: nothing redesigned)
			row.none:SetWidth(TABLE.col)
			row.none:SetJustifyH("CENTER")
		end
		return row
	end
	for _, g in ipairs(GROUPS) do
		groups[g.title] = UI.Text(f, g.title, TABLE.say, true, C.dim)
		groups[g.title]:SetJustifyH("LEFT")
	end
	-- The voice addon's row: its name, what a tick does, the tick in Redesigned's column (nothing for Our look).
	local voice
	if Voiced() then
		voice = CreateFrame("Frame", nil, f)
		voice.name = UI.Text(voice, Shy.Voice.Name(), TABLE.name, true, C.text)
		voice.name:SetJustifyH("LEFT")
		voice.name:SetWordWrap(false)
		voice.say = UI.Text(voice, VOICE.say, TABLE.say, false, C.dim)
		voice.say:SetJustifyH("LEFT")
		voice.say:SetWordWrap(false)
		voice.none = UI.Text(voice, "\226\128\148", TABLE.name, false, C.dim)
		voice.none:SetWidth(TABLE.col)
		voice.none:SetJustifyH("CENTER")
		voice.new = UI.Checkbox(voice, "", function() return Shy.Voice.Joined() end, function(v)
			Shy.Settings.Change("Core", "voiceJoined", v and true or false)
			if picked then picked("voice") end
			f:Refresh()
		end, { box = TABLE.box })
		voice:EnableMouse(true)
		UI.Help(voice, Shy.Voice.Name(), VOICE.help)
	end
	for _, group in ipairs(GROUPS) do
		for _, kind in ipairs(group.kinds) do
			for _, m in ipairs(ns.modules) do
				if (m.group or "screen") == kind and m.id ~= "framed" then
					rows[m] = Row(m)
					if step then step() end
				end
			end
		end
	end

	-- Laid out at `wide`: the names take what the two columns leave.
	function f:Fit(wide)
		width = wide
		self:Refresh()
	end

	-- Whether anything the layout reads changed since it was last laid out: its width, which pieces are here, every
	-- switch's state. Kept in `said`, a value a place.
	local said, at, moved = {}, 0, false
	local function Put(v)
		at = at + 1
		if said[at] ~= v then said[at], moved = v, true end
	end
	local function Changed()
		at, moved = 0, false
		Put(width)
		Put(voice ~= nil and Shy.Voice.Joined() == true)
		for _, m in ipairs(ns.modules) do
			local row = rows[m]
			if row then
				Put(Here(m))
				for _, read in ipairs(row.reads) do Put((read()) and true or false) end
			end
		end
		for i = #said, at + 1, -1 do
			said[i] = nil
			moved = true
		end
		return moved
	end

	function f:Refresh(step)
		if not Changed() then return end
		local nameW = width - 2 * TABLE.col
		heads.piece:ClearAllPoints()
		heads.piece:SetPoint("TOPLEFT", 0, -4)
		heads.look:ClearAllPoints()
		heads.look:SetPoint("TOPLEFT", nameW, -4)
		heads.new:ClearAllPoints()
		heads.new:SetPoint("TOPLEFT", nameW + TABLE.col, -4)
		rule:ClearAllPoints()
		rule:SetPoint("TOPLEFT", 0, -(TABLE.head - 2))
		rule:SetPoint("TOPRIGHT", 0, -(TABLE.head - 2))
		for _, text in pairs(groups) do text:Hide() end
		for _, row in pairs(rows) do row:Hide() end
		local y = TABLE.head
		local inset = (TABLE.col - TABLE.box) / 2   -- (each box in the middle of its column)
		local voiced = false
		local function Voice()
			voiced = true
			voice:ClearAllPoints()
			voice:SetPoint("TOPLEFT", 0, -y)
			voice:SetSize(width, TABLE.row)
			voice.name:SetWidth(nameW - 8)
			voice.say:SetWidth(nameW - 8)
			voice.name:ClearAllPoints()
			voice.name:SetPoint("TOPLEFT", 0, -5)
			voice.say:ClearAllPoints()
			voice.say:SetPoint("TOPLEFT", voice.name, "BOTTOMLEFT", 0, -3)
			voice.none:ClearAllPoints()
			voice.none:SetPoint("LEFT", voice, "LEFT", nameW, 0)
			voice.new:ClearAllPoints()
			voice.new:SetPoint("LEFT", voice, "LEFT", nameW + TABLE.col + inset, 0)
			voice.new:Refresh()
			y = y + TABLE.row + TABLE.gap
		end
		for _, piece in ipairs(Pieces()) do
			if piece.group then
				local text = groups[piece.group]
				text:ClearAllPoints()
				text:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, -(y + TABLE.group - 6))
				text:Show()
				y = y + TABLE.group
			end
			local m = piece.m
			local row = rows[m]
			local tall = RowHeight(m)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:SetSize(width, tall)
			row:Show()
			row.name:SetWidth(nameW - 8)
			row.name:ClearAllPoints()
			if row.say then
				row.name:SetPoint("TOPLEFT", 0, -5)
				row.say:SetWidth(nameW - 8)
				row.say:ClearAllPoints()
				row.say:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
			else
				row.name:SetPoint("LEFT", 0, 0)
			end
			row.look:ClearAllPoints()
			row.look:SetPoint("LEFT", row, "LEFT", nameW + inset, 0)
			row.look:Refresh()
			if row.new then
				row.new:ClearAllPoints()
				row.new:SetPoint("LEFT", row, "LEFT", nameW + TABLE.col + inset, 0)
				row.new:Refresh()
			else
				row.none:ClearAllPoints()
				row.none:SetPoint("LEFT", row, "LEFT", nameW + TABLE.col, 0)
			end
			y = y + tall + TABLE.gap
			if voice and m.id == VOICE.after then Voice() end
			if step then step() end
		end
		-- (No quest window in the table, its quest text immersive: the voice's row closes it.)
		if voice and not voiced then Voice() end
		self:SetSize(width, y)
	end

	f:SetScript("OnShow", function(self) self:Refresh() end)
	if step then step() end
	f:Refresh(step)
	return f
end

-- One of a piece's own settings: under its name while the piece is on (and its own `shown` says so).
local function Option(m, o)
	return { key = "options." .. m.id .. "." .. o.key, piece = o.piece, label = o.label, desc = o.desc, words = m.title,
		-- (A slider's range, a choice's picks, and a value read its own way.)
		min = o.min, max = o.max, step = o.step, settle = o.settle, get = o.get, items = o.items,
		shown = function()
			return m:IsOn() == true and (m.shown == nil or m.shown() == true) and (o.shown == nil or o.shown() == true)
		end,
		set = function(v) m:SetOption(o.key, v) end }
end

local list = {
	apply = function() end,
	reset = function()
		T:ResetDB()
		T:Apply()
	end,
	{ section = "Windows and bars" },
	{ id = "look", label = "Windows and bars", default = 3, preset = { all = 3, default = 2, game = 1 }, words = "skin theme look restyle redesign blizzard default art",
		items = { { value = 1, text = CHOICES[1] }, { value = 2, text = CHOICES[2] }, { value = 3, text = CHOICES[3] } },
		get = function() return T:LookChoice() end, set = function(v) T:SetLookChoice(v) end, apply = function() end,
		desc = "Our look puts your theme's frame on the game's own windows and bars. Redesigned swaps in the windows we made new." },
	{ note = "Each piece on its own below. In a fight, a few wait until it ends." },
	{ build = function(parent, width, step) return ns.LookTable(parent, width, nil, step) end,
		height = function() return ns.LookTableHeight() end, words = "" },
	-- (Out of sight, the switches the choice and the table set: the game's look as a whole, and the minimap as setup's
	-- Start page sets it.)
	{ key = "on", label = "Our look", shown = Never, preset = { all = true, default = true, game = false }, set = function(v) T:SetRestyled(v) end,
		desc = "The game's own windows and bars wear your theme." },
	{ id = "minimapLook", label = "Square minimap", default = "game", preset = { all = "square", default = "square", game = "game" }, shown = Never,
		items = { { value = "game", text = "As the game has it" }, { value = "square", text = "Restyled, square" } },
		get = function()
			-- (The switch as the game stands: restyled, the restyle's own; else the one on its own.)
			local on
			if T:Restyled() then on = T.db.modules.minimap else on = T.db.alone.minimap end
			return (on and Square()) and "square" or "game"
		end,
		set = function(v)
			T.db.options.minimap = T.db.options.minimap or {}
			T.db.options.minimap.square = true
			if T:Restyled() then T.db.modules.minimap = v ~= "game" else T.db.alone.minimap = v ~= "game" end
			local m = ns.Get("minimap")
			if m then m:Refresh() end
		end,
		apply = function() end, desc = "Restyled, your minimap is square, with the zone's name on a strip." },
}

-- Each piece's switches, out of sight (the table shows them), and its own settings under its name while it is on.
local words = {}
for _, piece in ipairs(Pieces()) do words[#words + 1] = piece.m.title:lower() end
list[4].words = "pieces our look redesigned theme frame made new " .. table.concat(words, " ")
for _, m in ipairs(ns.modules) do
	if m.id ~= "framed" then
		list[#list + 1] = { key = "modules." .. m.id, label = m.title, desc = m.desc, words = m.words, shown = Never,
			preset = { all = true, default = Kind(m) ~= "new", game = false },
			get = function() return m:Restyled() end, set = function(v) m:SetRestyled(v) end }
		if Kind(m) == "new" then
			list[#list + 1] = { id = "themed." .. m.id, label = m.title .. " frame", default = true, shown = Never,
				words = m.words, get = function() return ns.Themed(m.id) end, set = function(v) ns.SetThemed(m.id, v) end,
				desc = "The game's own window wears your theme's frame, and so does ours. Off, both keep the game's own look." }
		end
	end
end
-- (In the table's order: the pieces on your screen, then the windows.)
local ordered = {}
for _, g in ipairs(GROUPS) do
	for _, kind in ipairs(g.kinds) do
		for _, m in ipairs(ns.modules) do
			if (m.group or "screen") == kind then ordered[#ordered + 1] = m end
		end
	end
end
for _, m in ipairs(ordered) do
	local own = {}
	for _, o in ipairs(m.options or {}) do
		-- (The minimap's square is its Redesigned in the table; a hidden row still holds it.)
		if m.id == "minimap" and o.key == "square" then
			local row = Option(m, o)
			row.preset = { all = true, default = true }
			row.shown = Never
			list[#list + 1] = row
		else
			own[#own + 1] = Option(m, o)
		end
	end
	-- (A piece that wears a "when it shows" rule, `shows`: those rows under its name too.)
	local ruled = m.shows ~= nil and Shy.Settings.Shows ~= nil
	if #own > 0 or ruled then
		list[#list + 1] = { section = m.title, shown = function() return m:IsOn() == true end }
		for _, row in ipairs(own) do list[#list + 1] = row end
		if ruled then
			Shy.Settings.Shows(list, m.shows.id, m.shows.label, { shown = function() return m:IsOn() == true end, enabled = m.Showable,
				words = m.title:lower() .. " " .. (m.words or "") })
		end
	end
end
-- (The old frame on the game's windows: each window's Our look now. Its switch stays a setting, out of sight.)
local framed = ns.Get("framed")
if framed then
	list[#list + 1] = { key = "modules.framed", label = framed.title, desc = framed.desc, words = framed.words, shown = Never,
		set = function(v) framed:SetOn(v) end }
end
-- (The game's windows dragged and sized: Move.lua. Wherever the game wears our look, its own look too.)
local function Moving() return T.db.on == true end
list[#list + 1] = { section = "Game windows", shown = Moving }
list[#list + 1] = { key = "moveWindows", label = "Move and resize windows", desc = "Drag a game window by its title bar. It opens there next time.",
	words = "drag position map character spellbook talent quest log vendor trainer frame window", shown = Moving }
list[#list + 1] = { key = "moveCorners", label = "Resize by the edges", desc = "Drag a corner or an edge of a window to make it bigger or smaller.",
	words = "scale size resize corner edge grip", shown = function() return Moving() and T.db.moveWindows ~= false end }
list[#list + 1] = { label = "Moved windows", button = "Reset", run = function() ns.ResetWindows() end,
	desc = "Every window you moved goes back to where the game opens it, at its own size.",
	shown = function() return Moving() and #ns.MovedWindows() > 0 end }
list[#list + 1] = { note = "To move or size a bar or frame, or hide your main bar's gryphons, use Edit Mode." }
list[#list + 1] = Shy.Settings.Layout("Move the messages, the armor stand and the breath bars.")
T:Settings(list)

-- Setup: a page of the theme's walk, the table as Settings has it. Start's Windows and bars sets every piece at once;
-- here each is yours. It goes on as it changes, so you see it; closed without Finish, what stood comes back.
local S = Shy.Setup
if S and S.Step then
	local function Wear(on) Shy.Settings.Change("Skin", "on", on and true or false) end
	local function Snapshot()
		local kept = { on = T:Restyled(), modules = Shy.CopyTable(T.db.modules), alone = Shy.CopyTable(T.db.alone),
			themed = Shy.CopyTable(T.db.themed), square = Square() }
		if Voiced() then kept.voice = Shy.Voice.Joined() == true end
		return kept
	end
	local function PutOn(kept, moving)
		-- (The voice addon built in or not is the account's: a profile switched keeps it as picked.)
		if kept.voice ~= nil and not moving and Voiced() then Shy.Voice.SetJoined(kept.voice) end
		T.db.modules, T.db.alone = Shy.CopyTable(kept.modules), Shy.CopyTable(kept.alone)
		if kept.themed then T.db.themed = Shy.CopyTable(kept.themed) end
		if kept.square ~= nil then
			T.db.options.minimap = T.db.options.minimap or {}
			T.db.options.minimap.square = kept.square
		end
		Wear(kept.on)
		T:Apply()
		if ns.Framed then ns.Framed() end
		Shy.Settings.Refresh()
	end
	S.Step({
		-- (A page of the theme's walk: Next comes here after the theme, with or without Advanced.)
		id = "skin", order = 15.5, title = "Windows and bars", walk = "theme", glyph = "window",
		ask = "Which pieces wear our look?",
		lead = "Our look puts your theme's frame on a piece. Redesigned swaps in one we made new.",
		brief = function() return CHOICES[T:LookChoice()] end,
		-- (picked: the pieces you changed here.)
		Plan = function(plan) plan.skin = { on = T:Restyled(), look = Shy.Theme.Look(), picked = {} } end,
		Build = function(parent, width, plan)
			return ns.LookTable(parent, width, function(id) plan.skin.picked[id] = true end)
		end,
		Lines = function()
			local look, new = 0, 0
			for _, piece in ipairs(Pieces()) do
				local m = piece.m
				local kind = Kind(m)
				if kind == "new" then
					if m:Restyled() then new = new + 1 elseif ns.Themed(m.id) then look = look + 1 end
				elseif m:Restyled() then
					if kind == "square" and Square() then new = new + 1 else look = look + 1 end
				end
			end
			local lines = { { text = "Windows and bars: " .. CHOICES[T:LookChoice()]:lower() },
				{ text = ("%d in our look, %d redesigned"):format(look, new), sub = "the rest as the game has them" } }
			if Voiced() then
				lines[#lines + 1] = { text = Shy.Voice.Name() .. ": " .. (Shy.Voice.Joined() and "built into our quest window" or "on its own") }
			end
			return lines
		end,
		Run = function(plan)
			local answers = { on = T:Restyled() }
			plan.skin.on = answers.on
			local act = S.Act(plan)
			-- (A new profile takes the table whole, as it stands. One you join keeps its own pieces.)
			if act == "stay" then Wear(answers.on) else S.Wait("skin", act == "fresh" and Snapshot() or answers) end
			return false
		end,
		-- (moving: the voice addon is the account's, set already.)
		Later = function(answers)
			if answers.modules then PutOn(answers, true) else Wear(answers.on) end
		end,
		-- (The look, every piece's switch, each window's frame and the minimap's square as they stood: put back whole
		-- without Finish.)
		Worn = Snapshot,
		PutBack = function(kept, moving)
			if type(kept) ~= "table" then return Wear(kept) end
			PutOn(kept, moving)
		end,
	})
end
