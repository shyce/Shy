-- Shy.Recommend: settings Shy starts recommending after you set it up. Recommendations come in rounds. Set up before
-- a round, you're offered the ones you don't have, on a card, at every login until you pick. Each has a box, ticked.
-- "Update" sets the ticked ones and skips the rest, and reloads in the same click when one of them needs it.
-- "Keep mine" skips them all. Skipped ones aren't asked again until a newer round.
-- × asks again next login. What you have already is never offered, so asking twice changes nothing. After an
-- update a notice says so (after its reload too), and a click puts it all back. New settings are current from the
-- start: their defaults are the recommendations. So is a setup just saved. Never in a fight, in Edit Mode, while
-- setup is open or before you've set up.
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
--   Shy.Recommend.Check()     the card up or down, as things stand
--
-- The way back is kept per character (ShyCoreDB.recommend[character]) until the notice goes.

local UI = Shy.UI
local C = UI.colors
local max = math.max

local R = {}
Shy.Recommend = R

local LOOK = { W = 360, AFTER = 10, SETTLE = 2, TOP = 32, FOOT = 44, IN = 12, BOX = 16, GAP = 6 }
local NOTICE = "shy-recommend"
local HOLD = "shy-recommend"
local GAME = "game"   -- the game settings' source

local card, editing, waited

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

-- The notice: the update is done, and a click puts it all back.
local function Told()
	local undo = Book()[Me()]
	local notices = Shy.Notices
	if not (undo and notices and notices.Post) then return end
	local function Again()
		if InCombatLockdown() then return end
		Book()[Me()] = nil
		Shy.Settings.Batch(function()
			for i = #undo, 1, -1 do Back(undo[i]) end
		end)
		notices.Clear(NOTICE)
	end
	notices.Post(NOTICE, {
		order = 70, glyph = "note", color = C.hot,
		title = "Settings updated",
		says = "Click to put them back or dismiss this.",
		hold = 60,
		rows = { { glyph = "left", tint = C.hot, text = "Put them back", click = Again } },
		menu = function(root) root:CreateButton("Put them back", Again):SetPrimary() end,
		gone = function() Book()[Me()] = nil end,
	})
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
	if #undo > 0 then
		Book()[Me()] = undo
		Told()
	end
	return true
end

-- The card

local function Hold(on)
	local I = Shy.Immersion
	if I and I.Hold then I.Hold(HOLD, on) end
end

local function Hide()
	if card and card:IsShown() then
		card:Hide()
		Hold(false)
	end
end

-- A row's words: what Update does with it.
local function Label(w)
	return w.off and ("Turn off: " .. w.label) or w.label
end

local function Words(reload)
	return "Shy recommends these now. Untick any you'd rather skip. Everything else stays as you have it."
		.. (reload and " Update reloads to finish." or "")
end

-- A ticked one needs a reload: the card says so, and Update reloads.
local function Reloads()
	for _, w in ipairs(card.list or {}) do
		if w.reload and not card.skip[R.Id(w)] then return true end
	end
	return false
end

local function Fit()
	card.reload = Reloads()
	card.words:SetText(Words(card.reload))
	local y = LOOK.TOP + card.words:GetStringHeight() + LOOK.GAP
	for i, box in ipairs(card.boxes) do
		box:ClearAllPoints()
		box:SetPoint("TOPLEFT", card.body, "TOPLEFT", LOOK.IN, -y)
		box:SetShown(i <= #card.list)
		if i <= #card.list then y = y + LOOK.BOX + LOOK.GAP end
	end
	UI.BodyFit(card, LOOK.W, y + LOOK.FOOT)
end

-- A box a waiting offer, ticked unless you unticked it while the card is up (a new card starts all ticked).
local function Rows(list)
	local ids = {}
	for i, w in ipairs(list) do ids[i] = R.Id(w) end
	local sign = table.concat(ids, "|")
	if sign ~= card.sign or not card:IsShown() then
		card.sign, card.skip = sign, {}
	end
	card.list = list
	for i, w in ipairs(list) do
		local box = card.boxes[i]
		if not box then
			box = UI.Checkbox(card.body, "", function() return not card.skip[box.id] end, function(on)
				card.skip[box.id] = not on or nil
				Fit()
			end, { box = LOOK.BOX })
			card.boxes[i] = box
		end
		box.id = ids[i]
		box.text:SetText(Label(w))
		box:Refresh()
	end
	Fit()
end

local function Build()
	card = CreateFrame("Frame", "ShyRecommend", UIParent)
	card:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
	card:SetFrameStrata("HIGH")
	card:EnableMouse(true)   -- so clicks don't fall through to the world
	card:Hide()
	UI.Head(card, { title = "Recommended settings", close = Hide })
	local body = UI.Body(card)
	card.body, card.boxes, card.skip = body, {}, {}
	card.words = UI.Text(body, "", UI.TYPE.body)
	card.words:SetPoint("TOPLEFT", LOOK.IN, -LOOK.TOP)
	card.words:SetWidth(LOOK.W - 2 * LOOK.IN)
	card.words:SetWordWrap(true)
	local function Go()
		Hide()
		R.Update(card.skip)
	end
	card.update = UI.Button(body, "Update", 86, function()
		if InCombatLockdown() then return end
		Go()
	end)
	card.update:SetPoint("BOTTOMRIGHT", -8, 8)
	UI.SetFill(card.update, C.fill)
	-- (One that shows after a reload: the click reloads too, the update done first.)
	Shy.HUD.ReloadKey(card.update, function() return card.reload == true end, Go)
	card.keep = UI.Button(body, "Keep mine", 86, function()
		R.Seen()
		Hide()
	end)
	card.keep:SetPoint("RIGHT", card.update, "LEFT", -6, 0)
end

-- A console update's card stands in the same spot: this one asks once it is gone.
local function Waiting()
	local other = _G.ShyDockUpdate
	if not (other and other:IsShown()) then return false end
	if not waited then
		waited = true
		other:HookScript("OnHide", function() C_Timer.After(1, R.Check) end)
	end
	return true
end

local function Busy()
	local setup = Shy.Setup
	return InCombatLockdown() or editing or Shy.HUD.IsUnlocked()
		or (setup and (setup.IsOpen() or not setup.Done()))
		or Waiting()
end

function R.Check()
	if Busy() then
		if InCombatLockdown() or editing then Hide() end
		return
	end
	local waiting = R.Waiting()
	if #waiting == 0 then
		Hide()
		return
	end
	if not card then Build() end
	Rows(waiting)
	if not card:IsShown() then
		card:Show()
		Hold(true)
	end
end

local started

local function Start()
	if started then return end
	started = true
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	local owed
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			owed = card ~= nil and card:IsShown()
			Hide()
		elseif owed then
			owed = nil
			R.Check()
		end
	end)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editing = true
		Hide()
	end, R)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = nil
		R.Check()
	end, R)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on then Hide() else R.Check() end
	end)
	-- (After setup's own login work and a console update's card: ShyDock asks at eight seconds. An update that
	-- reloaded says it is done then.)
	local ready, due
	C_Timer.After(LOOK.AFTER, function()
		ready = true
		Told()
		R.Check()
	end)
	-- What a recommendation hangs on turning (joining a guild): asked again, once things settle.
	for _, source in ipairs(Sources()) do
		for _, event in ipairs(source.events or {}) do events:RegisterEvent(event) end
	end
	events:HookScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" or not ready or due then return end
		due = true
		C_Timer.After(LOOK.SETTLE, function()
			due = nil
			R.Check()
		end)
	end)
end

Shy:On("SHY_LOGIN", Start)
-- A setup just saved: everything on its pages was there to pick.
Shy:On("SHY_SETUP_SAVED", R.Seen)
