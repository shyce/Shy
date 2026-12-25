-- Shy.Recommend: offers settings that were recommended after you finished setup, on the change card (Shy.Changes).
--
-- Every recommendation has a round, a number that goes up with releases. If you finished setup before a round, you're
-- offered the ones you don't have yet, at every login until you answer. "Update" sets the ticked ones and "Keep mine"
-- sets none. Both mark the round as seen, so you're only asked again for a newer one. A notice afterwards can undo it.
-- New characters are never asked, because the defaults already are the recommendations. Round 1 is never offered.
--
-- The recommendations come from two kinds of sources:
--   an addon's `recommend` (Shy:NewAddon)   a function returning its list. The round seen is saved in the profile
--                                           (T.db.recommended)
--   Shy.Setup.Recommends                    the game settings. The round seen is saved for each character. `events`:
--                                           the game events after which to check again
--
-- An entry in a list is one of these:
--   { round = 2, key = "features.x", value = true }   a Shy.Settings key of the addon, and the recommended value
--   { round = 2, key = "chatTabs", label = "Short combat tab", is, take, back, off, reload, open, answer }
--       is()       true if it's already set as recommended
--       take()     sets it, and returns true if it worked
--       back()     undoes it
--       off        true if the recommendation is to turn it off
--       reload     true if it needs a reload to show
--       open()     optional. While true, it's offered whatever its round is
--       answer()   called when the player has answered an entry with `open`
--
--   Shy.Recommend.Waiting()      what the card offers: { { source, key, label, off, reload, entry }, ... }
--   Shy.Recommend.Update(skip)   sets them all, except those in skip ({ [Recommend.Id(w)] = true })
--   Shy.Recommend.Seen()         marks everything as seen
--   Shy.Recommend.Fresh()        marks the addons' ones as seen (after a first setup)
--   Shy.Recommend.Check()        shows or hides the card
--
-- The old values are saved for each character (ShyCoreDB.recommend[character]) until the notice is gone, so undoing
-- also works after a reload.

local max = math.max

local R = {}
Shy.Recommend = R

local LOOK = { SETTLE = 2 }   -- seconds to wait after one of a source's `events`
local GAME = "game"   -- the source name of the game settings

-- Returns { name, list, Seen(), Mark(round), suffix } for each source. suffix: only for an addon.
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

-- After a first setup: marks what the addons recommend as seen. Its profile is new, and a recommendation that isn't the
-- default (ShyChat's whisper windows) would be asked right after "You're ready to play".
function R.Fresh()
	for _, source in ipairs(Sources()) do
		if source.suffix then source.Mark(Latest(source.list)) end
	end
end

-- Returns an entry in the form Waiting lists it, or nil if it's already set.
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
					e.answer()   -- already set, so there's nothing to ask
				end
			end
		end
		-- If you already have everything in the newer rounds, mark them as seen.
		if seen < latest and rounds == 0 then source.Mark(latest) end
	end
	return out
end

-- Undoing

local function Book()
	ShyCoreDB.recommend = ShyCoreDB.recommend or {}
	return ShyCoreDB.recommend
end
local function Me() return Shy.Profiles.Character() end

-- Sets one, and returns what Back needs to undo it, or nil if it failed. Plain values only, because it's saved.
local function Take(w)
	if w.suffix then
		local was = Shy.Settings.Value(w.suffix, w.key)
		if not Shy.Settings.Change(w.suffix, w.key, w.entry.value) then return nil end
		return { suffix = w.suffix, key = w.key, was = was }
	end
	if not w.entry.take() then return nil end
	return { source = w.source, key = w.key }
end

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

-- The row id on the card.
function R.Id(w) return w.source .. ":" .. tostring(w.key) end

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

-- The job on the change card (Shy.Changes)

local function Label(w)
	return w.off and ("Turn off: " .. w.label) or w.label
end

Shy.Changes.Add({
	id = "settings", order = 30, title = "Recommended settings",
	words = function() return "These are recommended now. Untick any you'd rather skip. Everything else stays as you have it." end,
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

-- Checks again after one of the sources' events, like joining a guild.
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
-- Setup already showed all of them.
Shy:On("SHY_SETUP_SAVED", R.Seen)
