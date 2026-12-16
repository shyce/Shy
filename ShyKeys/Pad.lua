-- ShyKeys: The gamepad: your class on the gamepad's buttons, a surface of its own beside the keyboard
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local EMPTY, HOT, Hot = ns.EMPTY, ns.HOT, ns.Hot
local Homes, KeyOf, Moved, OnPad = ns.Homes, ns.KeyOf, ns.Moved, ns.OnPad
local Press, Pressable, Same, Slots = ns.Press, ns.Pressable, ns.Same, ns.Slots
local Standing, watched = ns.Standing, ns.watched
local PAD = Keys.PAD

---------------------------------------------------------------------------
-- Two surfaces: the keyboard and the gamepad
---------------------------------------------------------------------------

-- The keyboard and the gamepad are laid out each on its own, when you ask for that one: laying, keeping up or
-- putting back one never writes a button or a key of the other. They share the jobs' macros (a macro's text has no
-- key in it) and the record of what stood on each button (their buttons never overlap); each keeps its own book of
-- where its jobs stand and where you moved them. A surface:
--   id                       "keys" or "pad"
--   scheme(), schemeId()     the way its keys are named and which are easy (Keys.SCHEMES)
--   Book(before)             its book: { placed, pinned, spots, ... } (the keyboard's is `before` itself)
--   Pressable(key, opts)     the button a key presses, or would ("GAMEPADSLOT<n>" on the gamepad: nothing to bind)
--   Pressing(key, opts)      the button it presses now, or ""
--   Press(key, opts, before, spare)  the button, bound first where the keyboard must be
--   Slots(command, opts)     the slots a button holds
--   KeyOf(slots, opts)       the key that presses one of them
--   Sibling(key)             the key it stands in on first (nil: the keyboard's Shift + Q comes to Q)
--   Standing(made, before)   where our jobs stand on its buttons
--   Moved(made, before, opts)  what you moved there since
--   Homes(jobs, opts, wants, keep)  the free buttons something of yours can move to
--   Range()                  every slot it lays, { slot, ... } (nil: every bar of the keyboard)
--   Owns(slot)               whether a slot is one of its buttons
--   binds                    whether it binds keys (the keyboard)
--   spots                    the keys what you seldom press can take, in order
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

-- The game's setting that puts the stance bar over one bar (GamepadStanceBarOverride, read, never changed): its
-- value -> that bar's page and layer. 1 is none.
local OVER = { [2] = { 1, 2 }, [3] = { 1, 3 }, [4] = { 1, 4 }, [5] = { 2, 1 }, [6] = { 2, 2 }, [7] = { 2, 3 },
	[8] = { 2, 4 }, [9] = { 3, 1 }, [10] = { 3, 2 }, [11] = { 3, 3 }, [12] = { 3, 4 } }
local STANCE_SETTING = "GamepadStanceBarOverride"
local COMMAND = "GAMEPADSLOT"

-- The bar the stance bar stands over: its page and layer, or nil.
function Keys.PadStanceBar()
	local value = tonumber(C_CVar.GetCVar(STANCE_SETTING) or "")
	local at = value and OVER[value]
	if at then return at[1], at[2] end
end

-- Whether the gamepad's bars can be written: the game has them, and their first slot takes an action. (They can
-- be written on keys and mouse as well as on the gamepad's screen.)
function Keys.PadReady()
	if not (C_GamepadUI and C_GamepadUI.GetFirstGamepadActionStorageSlotIndex and Constants.GamepadActionBarConstants) then return false end
	local first = C_GamepadUI.GetFirstGamepadActionStorageSlotIndex()
	return first ~= nil and C_GamepadUI.IsValidGamepadActionStorageSlotIndex(first) == true
end

-- The slot a spot's button keeps its action in.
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

-- A button's slot, and its stance copies where the stance bar stands over its bar: one for each stance whose page
-- the class turns (opts.forms), so the job is there in every stance.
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

-- The spot whose button holds one of these slots (a stance copy is its bar's spot).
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

-- Every slot the gamepad's bars keep: the three pages, then every stance's bar.
local range, rangeFirst
local NONE = {}
local function Range()
	if not Keys.PadReady() then return NONE end   -- (no gamepad bars: nothing of ours can stand there)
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

-- What you moved on the gamepad since it was laid out: a job's macro no longer on the buttons it was put on stays
-- where you have it (other buttons, or none). With none of ours on its buttons, nothing is decided.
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

-- The free buttons something of yours moves to when a job takes its button: page 3's (yours), then page 2's no job
-- presses. Never a button a job's spot presses, even one whose job is still to come.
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

-- (what you seldom press: the number row's spots on page 2, Shift's first, as on the keyboard)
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

-- A spot as it is said: "RT + Bottom button", "Page 2, LT + D-pad Up".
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
-- What is drawn: the keyboard or the gamepad
---------------------------------------------------------------------------

-- This character's own file (ShyKeysCharDB): padTake (the switch card asked for the gamepad's buttons), padNo (you
-- put them back: the card stops offering them).
local function Char()
	ShyKeysCharDB = ShyKeysCharDB or {}
	return ShyKeysCharDB
end
ns.Char = Char

-- The keys drawn by the room, the guide and the card: "pad" when you picked the gamepad there, or play in the
-- game's gamepad mode and haven't picked a keyboard; else the way you move on the keyboard.
-- (ShyKeysDB.keysView: "pad"; "keys", a keyboard picked in gamepad mode; or nil)
local function PadMode() return Shy.PadScreen ~= nil and Shy.PadScreen.On() end
function Keys.Viewing()
	local db = ns.DB()
	local view = db and db.keysView
	if view == "pad" or (view ~= "keys" and PadMode()) then return "pad" end
	return Keys.Scheme()
end

-- Picks what is drawn: "pad", or nil for the keyboard. Nothing is laid out or put back.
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

-- The game's gamepad mode turned on or off: what is drawn follows it again (a keyboard picked in it is let go).
Shy:On("SHY_PAD_SCREEN", function()
	local db = ns.DB()
	if db and db.keysView == "keys" then db.keysView = nil end
	Shy:Fire("SHY_KEYS_SCHEME", Keys.Viewing())
end)

-- A spot's buttons as the pad in your hands draws them (UI.PadGlyph's keys): its page, the triggers held, the button.
local GLYPH = {
	BUTTON = { DLEFT = "PADDLEFT", DUP = "PADDUP", DRIGHT = "PADDRIGHT", DDOWN = "PADDDOWN",
		FLEFT = "PAD3", FTOP = "PAD4", FRIGHT = "PAD2", FBOTTOM = "PAD1" },
	HELD = { {}, { "PADLTRIGGER" }, { "PADRTRIGGER" }, { "PADLTRIGGER", "PADRTRIGGER" } },
	gap = 2, page = 4,   -- between two glyphs; after the page's word
}
Keys.PAD_GLYPH = GLYPH
--   -> page, { padKey, ... } (the triggers, then the button), or nil for a key that is no spot
function Keys.PadGlyphs(spot)
	local page, layer, button = PAD.Parse(spot)
	if not page then return nil end
	local keys = {}
	for i, key in ipairs(GLYPH.HELD[layer]) do keys[i] = key end
	keys[#keys + 1] = GLYPH.BUTTON[PAD.BUTTONS[button]]
	return page, keys
end

-- A spot as a row of the pad's own buttons ([RT][A], [LT][RT][Y]), "Page 2" before it off page 1.
--   ns.PadPlate(parent, size) -> f: f:Set(spot) -> its width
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

-- Whether a class's jobs heal a friend (a macro aimed at the friend under the mouse, else the one you target).
function ns.Heals(jobs)
	for _, job in ipairs(jobs or EMPTY) do
		for _, line in ipairs(job) do
			if type(line) == "string" and line:find("@mouseover,help", 1, true) then return true end
		end
		if job.friend then return true end
	end
	return false
end

-- The game's friendly targeting on a pad, read (never changed): the shoulder that picks a friend (LB, or RB with
-- the modifiers swapped), and whether your party is on its d-pad.
function Keys.PadFriend()
	local swap = C_CVar.GetCVarBool("GamepadSwapTargetModifiers")
	return swap and "PADRSHOULDER" or "PADLSHOULDER", C_CVar.GetCVarBool("GamepadUsePartyTargeting") == true
end

---------------------------------------------------------------------------
-- The switch to the gamepad's screen
---------------------------------------------------------------------------

-- The switch on Shy's change card (Shy.PadScreen) offers your class on the gamepad's buttons as a choice of its own, off each time:
-- Switch alone changes the screen and nothing else. Offered while Keys is on, your class's keys are watched, the
-- keyboard is laid out, the gamepad isn't, and you haven't put the gamepad's buttons back.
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

-- After the game's own reload into gamepad mode: the gamepad's buttons laid out once, if you ticked it. In a fight,
-- once it is over. Back on keys and mouse (the switch didn't happen), the ask is let go.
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

-- (For finding faults: lays your class on the gamepad's buttons, or "back" puts them as they were. Not listed.)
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
