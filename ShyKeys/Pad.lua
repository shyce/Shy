-- Laying your abilities out on a gamepad's buttons. PadBoard.lua draws them.
--
-- Move.lua defines a "spot": the name for one gamepad button, with its page and the triggers you hold
-- ("2:RT+FLEFT"). It's used wherever the keyboard has a key name.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local EMPTY, HOT, Hot = ns.EMPTY, ns.HOT, ns.Hot
local Homes, KeyOf, Moved, OnPad = ns.Homes, ns.KeyOf, ns.Moved, ns.OnPad
local Press, Pressable, Same, Slots = ns.Press, ns.Pressable, ns.Same, ns.Slots
local Standing, watched = ns.Standing, ns.watched
local PAD = Keys.PAD

---------------------------------------------------------------------------
-- The two surfaces: keyboard and gamepad
---------------------------------------------------------------------------

-- You set up the keyboard and the gamepad separately, and changing one must never touch the other's buttons or
-- bindings. They share the macros and the record of what was on each button before. Everything else goes through
-- one of these two tables, so Apply.lua can treat both the same. "Command" is a binding name such as
-- "ACTIONBUTTON1". The gamepad has no bindings, so it uses a made-up one, "GAMEPADSLOT<slot>".
--   id                       "keys" or "pad"
--   scheme(), schemeId()     which keys are easy to reach (Keys.SCHEMES)
--   Book(before)             the saved table of where its jobs are: { placed, pinned, spots, ... }
--   Pressable(key, opts)     the command a key runs, or would run once bound
--   Pressing(key, opts)      the command it runs now, or ""
--   Press(key, opts, before, spare)  like Pressable, but binds the key if it has to
--   Slots(command, opts)     the action slots behind a command. More than one if it changes with stances.
--   KeyOf(slots, opts)       the key that presses one of those slots
--   Sibling(key)             the first key to use when a job has to move for a while
--   Standing(made, before)   where our jobs are now
--   Moved(made, before, opts)  records the ones you moved
--   Homes(jobs, opts, wants, keep)  the free slots your own things can move to
--   Range()                  all its slots, or nil for the keyboard's bars
--   Owns(slot)               true if the slot belongs to this surface
--   binds                    true if it needs bindings
--   spots                    the keys for abilities you rarely use, in order
local SURFACE = {}
ns.SURFACE = SURFACE

SURFACE.keys = {
	id = "keys", binds = true, spots = HOT.spots,
	scheme = function() return Keys.SCHEMES[Keys.Scheme()] end,
	schemeId = function() return Keys.Scheme() end,
	Book = function(before) return before end,
	Pressable = Pressable,
	Pressing = function(key, opts) return Hot.Pressing(key, opts) end,
	Press = Press, Slots = Slots, KeyOf = KeyOf,
	Standing = function(made, before) return Standing(made, before) end,
	Moved = Moved, Homes = Homes,
	Range = function() return nil end,
	Owns = function(slot) return not OnPad(slot) end,
}

---------------------------------------------------------------------------
-- The gamepad's buttons
---------------------------------------------------------------------------

-- The game can swap one gamepad bar for your stance's bar. This maps the setting's value to that bar's page and
-- layer. 1 means none. We only read the setting.
local OVER = { [2] = { 1, 2 }, [3] = { 1, 3 }, [4] = { 1, 4 }, [5] = { 2, 1 }, [6] = { 2, 2 }, [7] = { 2, 3 },
	[8] = { 2, 4 }, [9] = { 3, 1 }, [10] = { 3, 2 }, [11] = { 3, 3 }, [12] = { 3, 4 } }
local STANCE_SETTING = "GamepadStanceBarOverride"
local COMMAND = "GAMEPADSLOT"

-- Returns the page and layer of the bar the stance bar replaces, or nil.
function Keys.PadStanceBar()
	local value = tonumber(C_CVar.GetCVar(STANCE_SETTING) or "")
	local at = value and OVER[value]
	if at then return at[1], at[2] end
end

-- True if the game has gamepad bars we can write to. They can be written in keyboard mode too.
function Keys.PadReady()
	if not (C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex and Constants.GamepadActionBarConstants) then return false end
	local first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
	return first ~= nil and C_GamepadUI.IsValidGamepadActionStorageSlotIndex(first) == true
end

-- Returns a spot's action slot.
local function Storage(spot)
	local page, layer, button = PAD.Parse(spot)
	return page and Keys.PadReady() and UI.PadStorage(page, layer, button) or nil
end
Keys.PadStorage = Storage

local function PadPressable(key)
	if not (Keys.IsPad(key) and Keys.PadReady()) then return nil end
	local slot = Storage(key)
	return slot and (COMMAND .. slot) or nil
end

-- Returns a button's slot. If the stance bar replaces its bar, the same button on each stance's bar is added, so
-- the job is there in every stance. opts.forms is how many stances have a bar.
local function PadSlots(command, opts)
	local slot = tonumber(command:match("^" .. COMMAND .. "(%d+)$"))
	if not slot then return nil end
	local slots = { slot }
	local page, layer, button = UI.PadSpotOf(slot)
	local overPage, overLayer = Keys.PadStanceBar()
	if page and page == overPage and layer == overLayer then
		for offset = 1, opts and opts.forms or 0 do
			local copy = UI.PadStanceStorage(offset, button)
			if copy then slots[#slots + 1] = copy end
		end
	end
	return slots
end

-- Returns the spot for the first of these slots that has one. A stance bar's slot gives the spot it replaces.
local function PadKeyOf(slots)
	for _, slot in ipairs(slots) do
		local page, layer, button = UI.PadSpotOf(slot)
		if not page then
			local offset
			offset, button = UI.PadStanceOf(slot)
			if offset then page, layer = Keys.PadStanceBar() end
		end
		local spot = page and PAD.Spot(page, layer, button)
		if spot then return spot end
	end
end

-- All gamepad slots: the three pages, then every stance bar.
local range, rangeFirst
local NONE = {}
local function Range()
	if not Keys.PadReady() then return NONE end
	local first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
	if range and rangeFirst == first then return range end
	range, rangeFirst = {}, first
	for page = 1, PAD.PAGES do
		for layer = 1, #PAD.LAYERS do
			for button = 1, #PAD.BUTTONS do
				local slot = UI.PadStorage(page, layer, button)
				if slot then range[#range + 1] = slot end
			end
		end
	end
	for offset = 1, Constants.GamepadActionBarConstants.NUM_GAMEPAD_STANCE_ACTION_BARS do
		for button = 1, #PAD.BUTTONS do range[#range + 1] = UI.PadStanceStorage(offset, button) end
	end
	return range
end

-- Records the jobs you moved or removed yourself (book.pinned), so the next layout leaves them there. If none of
-- ours are on the bars at all, we can't tell what you did, so nothing is recorded.
local function PadMoved(made, before)
	local book = before.pad
	local at = Standing(made, before, Range())
	if next(at) == nil then return end
	for name in pairs(made) do
		local placed = book.placed[name]
		if placed then
			local now = at[name] or {}
			book.pinned[name] = not Same(now, placed) and now or nil
		end
	end
end

-- Returns the free slots for things a job pushes off its button: page 3 first, then page 2. Slots meant for a job
-- are skipped, even if you haven't learned its ability yet.
local function PadHomes(jobs, opts, wants, keep)
	local reserved = {}
	for _, job in ipairs(jobs) do
		local command = job.key and PadPressable(job.key)
		for _, slot in ipairs(command and PadSlots(command, opts) or EMPTY) do reserved[slot] = true end
	end
	local out = {}
	for _, page in ipairs({ PAD.PAGES, PAD.LAID }) do
		for layer = 1, #PAD.LAYERS do
			for button = 1, #PAD.BUTTONS do
				local slot = UI.PadStorage(page, layer, button)
				if slot and not reserved[slot] and not wants[slot] and not keep[slot] and not GetActionInfo(slot) then out[#out + 1] = slot end
			end
		end
	end
	return out
end

-- The keyboard's keys for rarely used abilities, as spots.
local padSpots = {}
for i, key in ipairs(HOT.spots) do padSpots[i] = Keys.PadOf(key) end

SURFACE.pad = {
	id = "pad", spots = padSpots,
	scheme = function() return Keys.SCHEMES.pad end,
	schemeId = function() return "pad" end,
	Book = function(before)
		before.pad = before.pad or { placed = {}, pinned = {}, spots = {}, at = {} }
		return before.pad
	end,
	Pressable = PadPressable,
	Pressing = function(key) return PadPressable(key) or "" end,
	Press = function(key) return PadPressable(key) end,
	Slots = PadSlots, KeyOf = PadKeyOf, Sibling = PAD.Sibling,
	Standing = function(made, before) return Standing(made, before, Range()) end,
	Moved = PadMoved, Homes = PadHomes, Range = Range,
	Owns = function(slot) return OnPad(slot) end,
}

-- Returns a spot as text: "RT + Bottom button", "Page 2, LT + D-pad Up".
local SAID = {
	layers = { "", "LT + ", "RT + ", "LT + RT + " },
	buttons = { "D-pad Left", "D-pad Up", "D-pad Right", "D-pad Down", "Left button", "Top button", "Right button", "Bottom button" },
}
function Keys.PadSaid(spot)
	local page, layer, button = PAD.Parse(spot)
	if not page then return tostring(spot) end
	return (page > 1 and ("Page " .. page .. ", ") or "") .. SAID.layers[layer] .. SAID.buttons[button]
end

---------------------------------------------------------------------------
-- Which one is drawn: the keyboard or the gamepad
---------------------------------------------------------------------------

-- Saved per character. padTake: set up the gamepad after the reload into gamepad mode. padNo: you put the
-- gamepad's buttons back, so don't offer to set them up again.
local function Char()
	ShyKeysCharDB = ShyKeysCharDB or {}
	return ShyKeysCharDB
end
ns.Char = Char

-- Returns what the Keys room and both guides draw: "pad", "wasd" or "asdf".
-- ShyKeysDB.keysView is "pad" if you picked the gamepad, "keys" if you picked a keyboard while in gamepad mode, and
-- nil to follow the game's mode.
local function PadMode() return Shy.PadScreen ~= nil and Shy.PadScreen.On() end
function Keys.Viewing()
	local db = ns.DB()
	local view = db and db.keysView
	if view == "pad" or (view ~= "keys" and PadMode()) then return "pad" end
	return Keys.Scheme()
end

-- Picks what is drawn: "pad", or nil for the keyboard. Changes no buttons or bindings.
function Keys.SetView(view)
	local db = ns.DB()
	if not db then return end
	local was = Keys.Viewing()
	if view == "pad" then
		db.keysView = "pad"
	else
		db.keysView = PadMode() and "keys" or nil
	end
	local now = Keys.Viewing()
	if now ~= was then Shy:Fire("SHY_KEYS_SCHEME", now) end
end

-- Changing the game's mode clears a keyboard picked in gamepad mode.
Shy:On("SHY_PAD_SCREEN", function()
	local db = ns.DB()
	if db and db.keysView == "keys" then db.keysView = nil end
	Shy:Fire("SHY_KEYS_SCHEME", Keys.Viewing())
end)

-- The game's names for the buttons and triggers of a spot, for UI.PadGlyph.
local GLYPH = {
	BUTTON = { DLEFT = "PADDLEFT", DUP = "PADDUP", DRIGHT = "PADDRIGHT", DDOWN = "PADDDOWN",
		FLEFT = "PAD3", FTOP = "PAD4", FRIGHT = "PAD2", FBOTTOM = "PAD1" },
	HELD = { {}, { "PADLTRIGGER" }, { "PADRTRIGGER" }, { "PADLTRIGGER", "PADRTRIGGER" } },
	gap = 2, page = 4,   -- space between two glyphs, and after "Page 2"
}
Keys.PAD_GLYPH = GLYPH
-- Returns a spot's page and its glyphs, triggers first. Nil if it isn't a spot.
function Keys.PadGlyphs(spot)
	local page, layer, button = PAD.Parse(spot)
	if not page then return nil end
	local keys = {}
	for i, key in ipairs(GLYPH.HELD[layer]) do keys[i] = key end
	keys[#keys + 1] = GLYPH.BUTTON[PAD.BUTTONS[button]]
	return page, keys
end

-- A frame that draws a spot as glyphs: [RT][A], or Page 2 [LT][Y]. f:Set(spot) returns its width.
function ns.PadPlate(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.page = UI.Text(f, "", UI.TYPE.tiny, true, UI.colors.dim)
	f.page:SetPoint("LEFT")
	f.glyphs = {}
	function f:Set(spot)
		local page, keys = Keys.PadGlyphs(spot)
		keys = keys or EMPTY
		local x = 0
		if page and page > 1 then
			self.page:SetText(PAGE_NUMBER:format(page))
			x = math.ceil(self.page:GetStringWidth()) + GLYPH.page
		else
			self.page:SetText("")
		end
		for i, key in ipairs(keys) do
			local glyph = self.glyphs[i]
			if not glyph then
				glyph = UI.PadGlyph(self, size)
				self.glyphs[i] = glyph
			end
			local seen, inset = glyph:Set(key)
			glyph:ClearAllPoints()
			glyph:SetPoint("LEFT", x - (inset or 0), 0)
			glyph:Show()
			x = x + (seen or size) + GLYPH.gap
		end
		for i = #keys + 1, #self.glyphs do self.glyphs[i]:Hide() end
		local width = math.max(1, x - (#keys > 0 and GLYPH.gap or 0))
		self:SetWidth(width)
		return width
	end
	return f
end

-- True if any job casts on a friend.
function ns.Heals(jobs)
	for _, job in ipairs(jobs or EMPTY) do
		for _, line in ipairs(job) do
			if type(line) == "string" and line:find("@mouseover,help", 1, true) then return true end
		end
		if job.friend then return true end
	end
	return false
end

-- Reads the game's gamepad targeting settings. Returns the shoulder button that targets friends, and whether the
-- d-pad picks party members.
function Keys.PadFriend()
	local swap = C_CVar.GetCVarBool("GamepadSwapTargetModifiers")
	return swap and "PADRSHOULDER" or "PADLSHOULDER", C_CVar.GetCVarBool("GamepadUsePartyTargeting") == true
end

---------------------------------------------------------------------------
-- Switching to the game's gamepad mode
---------------------------------------------------------------------------

-- ShyCore's change card offers to switch to gamepad mode. This adds an unticked box to it for setting up the
-- buttons too. Offered returns the box's text, or nil to leave it out.
local SWITCH = {
	choice = "Set up my gamepad",
	says = "Puts your class on your gamepad's buttons. Anything of yours there moves to page 3.",
}
local function Offered()
	local mine = watched[1]
	if ns.T.asleep or not mine then return nil end
	if not Keys.Has(mine.addon) or Keys.Has(mine.addon, "pad") or Char().padNo or not Keys.PadReady() then return nil end
	return SWITCH.says
end
if Shy.PadScreen and Shy.PadScreen.Along then
	Shy.PadScreen.Along("keys", { choice = SWITCH.choice, says = Offered, take = function() Char().padTake = true end })
end

-- The game reloads to switch modes, so the setup runs after that, once you're out of combat. If the switch didn't
-- happen, padTake is dropped.
local switched = CreateFrame("Frame")
switched:RegisterEvent("PLAYER_ENTERING_WORLD")
switched:SetScript("OnEvent", function(self, event)
	local book = Char()
	if not book.padTake then return end
	if not PadMode() then
		book.padTake = nil
		return
	end
	local mine = watched[1]
	if ns.T.asleep or not mine then return end
	if InCombatLockdown() then
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent("PLAYER_REGEN_ENABLED") end
	book.padTake = nil
	Keys.Run(mine.addon, mine.jobs, mine.opts, true, nil, "pad")
end)
Shy.Entered(switched)

-- For debugging, so it isn't listed: /shy keys pad sets up the gamepad's buttons, /shy keys pad back undoes it.
ns.T:Command("pad", nil, function(rest)
	local mine = watched[1]
	if not mine then
		ns.T:Print(Keys.NoneSaid and Keys.NoneSaid() or "No keys for this class.")
		return
	end
	if strtrim(tostring(rest or "")):lower() == "back" then
		Keys.Back(mine.addon, "pad")
	else
		Keys.Run(mine.addon, mine.jobs, mine.opts, true, nil, "pad")
	end
end)
