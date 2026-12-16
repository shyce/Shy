-- Shy.Recommend: settings Shy starts recommending after you set it up. Recommendations come in rounds. Set up before
-- a round, you're offered the ones you don't have on the family's change card (Shy.Changes), at every login until you
-- pick. Each has a box, ticked. "Update" sets the ticked ones and skips the rest; the card reloads in the same click
-- when one of them needs it. "Keep mine" skips them all. Skipped ones aren't asked again until a newer round.
-- What you have already is never offered, so asking twice changes nothing. After an update the card's notice says
-- so (after its reload too), and a click puts it all back. New settings are current from the start: their defaults
-- are the recommendations. So is a setup just saved.
--
-- Where they come from:
--   an addon's `recommend` (Shy:NewAddon): a function returning its list. Its round seen is kept in its settings
--   (T.db.recommended), so it travels with the profile
--   the game settings (Shy.Setup.Recommends): setup's entries with a round, each character's round its own
--
-- A list's entries, two kinds:
--   { round = 2, key = "features.x", value = true }   one of the addon's Shy.Settings keys, and the value recommended
--   { round = 2, key = "chatTabs", label = "Short combat tab", is = fn, take = fn, back = fn, off = true, reload = true }
--       is(): you have what's recommended. take(): sets it, true when it took. back(): puts it back. off: what's
--       recommended is something turned off. reload: it shows after a reload. key: found again by it after one
--       open(), answer(): optional, for one whatever the round: offered while open() (what it hangs on turned and
--       you haven't answered for that), answered by Update or Keep mine. A source's `events`: when to ask again
-- Round 1 is the first: nothing of it is ever offered.
--
--   Shy.Recommend.Waiting()   what the card offers: { { source, key, label, off, reload, entry }, ... }
--   Shy.Recommend.Update(skip) takes those but the skipped ({ [Recommend.Id(w)] = true }), current after; the way
--                             back goes in a notice, kept past a reload
--   Shy.Recommend.Seen()      every source current
--   Shy.Recommend.Check()     the change card up or down, as things stand
--
-- The way back is kept per character (ShyCoreDB.recommend[character]) until the notice goes.

local max = math.max

local R = {}
Shy.Recommend = R

local LOOK = { SETTLE = 2 }   -- seconds after what a recommendation hangs on turned, before it asks
local GAME = "game"   -- the game settings' source

-- Every source: { name, list, Seen(), Mark(round), suffix (an addon's) }.
local function Sources()
	local out = {}
	for _, a in ipairs(Shy.order) do
		local db = a.db
		if a.recommend and db then
			out[#out + 1] = {
				name = a.suffix, suffix = a.suffix, list = a.recommend(),
				Seen = function() return db.recommended or 1 end,
				Mark = function(round) db.recommended = round end,
			}
		end
	end
	local setup = Shy.Setup
	if setup and setup.Recommends then
		local game = setup.Recommends()
		game.name = GAME
		out[#out + 1] = game
	end
	return out
end

local function Latest(list)
	local n = 1
	for _, e in ipairs(list) do n = max(n, e.round or 1) end
	return n
end

function R.Seen()
	for _, source in ipairs(Sources()) do
		source.Mark(Latest(source.list))
		for _, e in ipairs(source.list) do
			if e.answer then e.answer() end
		end
	end
end

-- One entry as the card offers it, or nil when you have it already.
local function Offer(source, e)
	if source.suffix and e.key and e.is == nil then
		local m = Shy.Settings.Entry(source.suffix, e.key)
		if not m or Shy.Settings.Get(m) == e.value then return nil end
		return { source = source.name, key = e.key, label = m.label, entry = e, suffix = source.suffix }
	end
	if e.is() then return nil end
	return { source = source.name, key = e.key, label = e.label, off = e.off, reload = e.reload, entry = e }
end

function R.Waiting()
	local out = {}
	for _, source in ipairs(Sources()) do
		local seen, latest, rounds = source.Seen(), Latest(source.list), 0
		for _, e in ipairs(source.list) do
			local open, newer = e.open ~= nil and e.open(), (e.round or 1) > seen
			if open or newer then
				local offer = Offer(source, e)
				if offer then
					out[#out + 1] = offer
					if newer then rounds = rounds + 1 end
				elseif open then
					e.answer()   -- (as it should be already: nothing to ask)
				end
			end
		end
		-- (Nothing of a newer round to offer: current, with no card.)
		if seen < latest and rounds == 0 then source.Mark(latest) end
	end
	return out
end

-- The way back

local function Book()
	ShyCoreDB.recommend = ShyCoreDB.recommend or {}
	return ShyCoreDB.recommend
end
local function Me() return Shy.Profiles.Character() end

-- Takes one offer: what puts it back (kept as plain values, to outlast a reload), or nil when it didn't take.
local function Take(w)
	if w.suffix then
		local was = Shy.Settings.Value(w.suffix, w.key)
		if not Shy.Settings.Change(w.suffix, w.key, w.entry.value) then return nil end
		return { suffix = w.suffix, key = w.key, was = was }
	end
	if not w.entry.take() then return nil end
	return { source = w.source, key = w.key }
end

-- Puts one back: a setting as it was, an entry of its own found again by its key.
local function Back(undo)
	if undo.suffix then
		Shy.Settings.Change(undo.suffix, undo.key, undo.was)
		return
	end
	for _, source in ipairs(Sources()) do
		if source.name == undo.source then
			for _, e in ipairs(source.list) do
				if e.key == undo.key then e.back() end
			end
		end
	end
end

-- The notice's one press: it all put back.
local function Undo()
	local undo = Book()[Me()]
	Book()[Me()] = nil
	if undo then
		Shy.Settings.Batch(function()
			for i = #undo, 1, -1 do Back(undo[i]) end
		end)
	end
	return true
end

-- One offer's name on the card: unticked ones are found by it.
function R.Id(w) return w.source .. ":" .. tostring(w.key) end

-- skip: { [R.Id(w)] = true } for those unticked. They count as answered, like Keep mine.
function R.Update(skip)
	if InCombatLockdown() then return false end
	local undo = {}
	Shy.Settings.Batch(function()
		for _, w in ipairs(R.Waiting()) do
			local back = not (skip and skip[R.Id(w)]) and Take(w)
			if back then undo[#undo + 1] = back end
		end
	end)
	R.Seen()
	if #undo > 0 then Book()[Me()] = undo end
	return true
end

-- On the family's change card (Shy.Changes)

-- A row's words: what Update does with it.
local function Label(w)
	return w.off and ("Turn off: " .. w.label) or w.label
end

Shy.Changes.Add({
	id = "settings", order = 30, title = "Recommended settings",
	words = function() return "Shy recommends these now. Untick any you'd rather skip. Everything else stays as you have it." end,
	rows = function()
		local rows = {}
		for _, w in ipairs(R.Waiting()) do rows[#rows + 1] = { id = R.Id(w), label = Label(w), reload = w.reload } end
		return rows
	end,
	apply = function(chosen)
		local skip = {}
		for _, w in ipairs(R.Waiting()) do
			if not chosen[R.Id(w)] then skip[R.Id(w)] = true end
		end
		return R.Update(skip)
	end,
	skip = function() R.Seen() end,
	told = function() return Book()[Me()] ~= nil end,
	notice = { title = "Settings updated", says = "Click to put them back or dismiss this.", back = "Put them back",
		gone = function() Book()[Me()] = nil end },
	undo = Undo,
})

function R.Check() Shy.Changes.Check() end

-- What a recommendation hangs on turning (joining a guild): asked again, once things settle.
local started
Shy:On("SHY_LOGIN", function()
	if started then return end
	started = true
	local events, due = CreateFrame("Frame"), nil
	for _, source in ipairs(Sources()) do
		for _, event in ipairs(source.events or {}) do events:RegisterEvent(event) end
	end
	events:SetScript("OnEvent", function()
		if due then return end
		due = true
		C_Timer.After(LOOK.SETTLE, function()
			due = nil
			R.Check()
		end)
	end)
end)
-- A setup just saved: everything on its pages was there to pick.
Shy:On("SHY_SETUP_SAVED", R.Seen)
