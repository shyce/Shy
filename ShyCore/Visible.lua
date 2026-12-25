-- Shy.Visible: fades a piece of the screen in and out by simple conditions, such as in combat or on mouseover.
--
--   Shy.Visible.Wear(id, {          registers a piece, or changes it
--       title = "Main bar",
--       frames = frame | { frame, ... } | function() return { ... } end,   -- the frames to fade
--       mouse = function(on) end,   -- optional: called with false when the piece is completely gone, so you can make
--                                   -- it click-through, and with true to undo that. For a secure piece it's never
--                                   -- called in combat.
--       secure = true,              -- optional: treat it as protected even if its frames say they aren't
--       over = function(x, y) return true end,   -- optional: whether the mouse is on it (GetCursorPosition's units).
--                                   -- Default: whether it's on one of its frames
--       reach = 6,                  -- optional: how far outside its frames still counts, in UIParent units
--       carry = true,               -- optional: show it while something is on the cursor (for action bars)
--       rule = function() return rule end,   -- optional: your own rule. Default: the player's, saved under `id`
--       takes = "why",              -- optional, with `rule`: while this piece is in use, no other piece fades its
--                                   -- frames. The setting of such a piece is disabled and shows this text.
--       firm = true,                -- optional: undo it at once when other code sets the alpha of its frames
--       stays = true,               -- optional: don't show it in Edit Mode
--       shown = function() return true end,      -- optional: false leaves the piece alone
--       hold = function() return false end,      -- optional: true shows it. Read when a condition changes or on Refresh
--       onLevel = function(level, piece) end,    -- optional: runs on each step of a fade
--   }) -> piece      piece:Level(), and piece:Touch() after you moved what the mouse should be over
--   Shy.Visible.Piece(box, def)        the same for a Shy.HUD box, under its id. HUD.Create and HUD.Adopt call it when
--                                      their def has `shows`. Our boxes are hidden once fully faded out.
--   Shy.Visible.Find(id)               the piece, or nil
--   Shy.Visible.Follow(key, { of = function() return { id, ... } end, frames = function() return { ... } end, firm })
--                                      fades frames along with pieces, such as the housing behind bars. They're as
--                                      visible as the most visible of the pieces. `of` runs on every step of a fade, so
--                                      let it return the same table each time.
--   Shy.Visible.Refresh()              call it when rules or frames changed
--   Shy.Visible.Choice(id) / SetChoice(id, value)     the player's choice: a value of V.CHOICES
--   Shy.Visible.Saved(id) / SetRule(id, saved)           saved: { choice, rest = percent, all, when = { fight = true } }
--   Shy.Visible.Level(id)              how visible it is now, 0 to 1. 1 when no rule applies.
--   Shy.Visible.Is(key)                whether a condition is true now: "fight", "target", "hurt", "group", "instance",
--                                      "resting", "mounted", "foot", "raid", "battleground" or "dungeon"
--   Shy.Visible.Watch(owner, keys, fn) calls fn() when one of these conditions may have changed, when combat ends and
--                                      after loading screens. nil or empty keys: stops.
--   Shy.Visible.Taken(id)              the `takes` text of the piece that has its frames now, or nil
--   Shy.Settings.Shows(list, id, label, opts)   adds a piece's settings rows to a list. opts: shown, enabled, words
-- A rule:
--   { when = { fight = true, point = true }, all = false, rest = 0, levels = { hurt = 0.75 } }
--   when: the conditions ("point" is the mouse). all: every condition must be true, not just one. rest: how visible
--   the piece stays otherwise, 0 to 1. levels: how visible a condition makes it, if not completely.
-- Bus: SHY_VISIBLE (id, level) when a piece starts to fade, with the level it goes to.
--
-- Only SetAlpha is used, so protected frames can fade in combat too, and their key bindings keep working. A protected
-- frame can't be made click-through in combat. So when combat starts they all take the mouse again, and one that is
-- gone in combat appears under the mouse, so you never click something invisible.
-- A piece without a rule isn't touched at all.

local Shy = Shy
local core = Shy.core
local max, min = math.max, math.min

local V = {}
Shy.Visible = V

V.IN, V.OUT = Shy.UI.MOTION.fade, 0.4   -- seconds to fade in and out
V.LINGER = Shy.UI.MOTION.linger   -- seconds a piece stays after the mouse leaves it
V.LOOK = 0.05             -- seconds between checks of the mouse
V.MOST = 80               -- the highest "when away" opacity, in percent

V.CONDITIONS = {
	{ key = "fight", label = "In a fight" },
	{ key = "target", label = "With a target" },
	{ key = "hurt", label = "Hurt or low on power" },
	{ key = "group", label = "In a group" },
	{ key = "instance", label = "In a dungeon or raid" },
	{ key = "resting", label = "Resting" },
	{ key = "mounted", label = "Mounted" },
	{ key = "foot", label = "On foot" },
	{ key = "point", label = "Pointed at" },
}
V.CHOICES = {
	{ value = "always", text = "Always", says = "It stays on your screen." },
	{ value = "fight", text = "In a fight", when = { fight = true }, says = "It shows in a fight and fades out after." },
	{ value = "point", text = "On mouseover", when = { point = true },
		says = "It shows when your mouse is over its spot." },
	{ value = "fightpoint", text = "Fight or mouseover", when = { fight = true, point = true },
		says = "It shows in a fight, or when your mouse is over its spot." },
	{ value = "own", text = "Custom", says = "It shows by what you tick below. Tick nothing and it stays up." },
}
local CHOICE = {}
for _, choice in ipairs(V.CHOICES) do CHOICE[choice.value] = choice end

local EMPTY = {}
-- pieces: id -> piece. order: all pieces in the order they were registered. active: those with a rule in use. Fields of
-- a piece, besides its def:
--   list, had       its frames now, and as a set
--   level, want     how visible it is, and how visible it should be
--   use, on         it has a rule in use now; the same at the last Refresh
--   stand           `want` without the mouse
--   watch           the mouse position matters now
--   over, linger    the mouse is on it (nil: check again), seconds left since it was
--   solid           it can't be made click-through now
--   away            mouse(false) was called
--   laid            the alpha last set on its frames
--   fresh           it got a new frame, which still needs the alpha
--   snap            set the level at once, without a fade
--   rects           frame -> its last known rectangle
local pieces, order, active = {}, {}, {}
local followers = {}
local taken = {}            -- frame -> the piece with `takes` that has it
local firm, hooked = {}, {} -- frame -> the piece or follower that keeps its alpha; frames whose SetAlpha is hooked
local made = setmetatable({}, { __mode = "k" })   -- saved table -> the rule made from it, or false
local state = { fight = false }   -- condition -> true or false, at the last Read
local used = {}             -- conditions the rules in use need
local heard = {}            -- events registered for them
local cursor = { known = false }
-- writing: the SetAlpha is ours. gentle: fade a piece that gets its first rule. ready: setup has been started.
local writing, gentle, ready = false, false, false
local watching, wait = false, 0   -- a piece needs the mouse position; seconds until the next check
local driver = CreateFrame("Frame")
driver:Hide()
local events, unit = CreateFrame("Frame"), CreateFrame("Frame")
V.driver = driver

---------------------------------------------------------------------------
-- Saved choices, and the rules made from them
---------------------------------------------------------------------------

local function Db()
	local db = core.db
	db.shows = db.shows or {}
	return db.shows
end

function V.Saved(id)
	return core.db and Db()[id] or nil
end

-- The rule for a saved table. nil for "always", and for "Custom" with nothing checked.
local function Make(saved)
	if not saved or saved.choice == nil or saved.choice == "always" then return nil end
	local choice = CHOICE[saved.choice]
	if not choice then return nil end
	local own = saved.choice == "own"
	local when = own and saved.when or choice.when
	if not when or next(when) == nil then return nil end
	return { when = when, all = own and saved.all == true, rest = min(V.MOST, max(0, saved.rest or 0)) / 100 }
end

local function Rule(p)
	if p.ruleFn then
		local rule = p.ruleFn()
		if rule and rule.rest == nil then rule.rest = 0 end
		return rule
	end
	local saved = V.Saved(p.id)
	if not saved then return nil end
	local rule = made[saved]
	if rule == nil then
		rule = Make(saved) or false
		made[saved] = rule
	end
	return rule or nil
end

function V.SetRule(id, saved)
	if saved and (saved.choice == nil or saved.choice == "always") and not saved.rest and not saved.when then saved = nil end
	Db()[id] = saved
	if saved then made[saved] = nil end
	gentle = true
	V.Refresh()
	gentle = false
	Shy.Settings.Refresh()
end

function V.Choice(id)
	local saved = V.Saved(id)
	return saved and CHOICE[saved.choice] and saved.choice or "always"
end

-- Keeps `when` and `rest`, so "Custom" is as you left it when you pick it again.
function V.SetChoice(id, value)
	if not CHOICE[value] then return end
	local saved = V.Saved(id) or {}
	saved.choice = value
	V.SetRule(id, saved)
end

---------------------------------------------------------------------------
-- The conditions
---------------------------------------------------------------------------

-- Health isn't full, or power isn't at its resting level (mana and energy full, rage empty). Secret values count as
-- hurt, so the piece stays up.
local function Hurt()
	local health, most = UnitHealth("player"), UnitHealthMax("player")
	if issecretvalue(health) or issecretvalue(most) then return true end
	if health < most then return true end
	local power, top, kind = UnitPower("player"), UnitPowerMax("player"), UnitPowerType("player")
	if issecretvalue(power) or issecretvalue(top) or issecretvalue(kind) then return true end
	if kind == Enum.PowerType.Mana or kind == Enum.PowerType.Energy then return power < top end
	if kind == Enum.PowerType.Rage then return power > 0 end
	return false
end

local READ = {
	target = function()
		local there = UnitExists("target")
		return issecretvalue(there) or there == true
	end,
	group = function() return IsInGroup() == true end,
	instance = function()
		local inside, kind = IsInInstance()
		return inside == true and (kind == "party" or kind == "raid")
	end,
	mounted = function() return IsMounted() == true or UnitOnTaxi("player") == true end,
	resting = function() return IsResting() == true end,
	hurt = Hurt,
	carry = function() return GetCursorInfo() ~= nil end,
	-- Only for V.Is and V.Watch, not for rules.
	raid = function() return IsInRaid() == true end,
	battleground = function()
		local inside, kind = IsInInstance()
		return inside == true and kind == "pvp"
	end,
	dungeon = function()
		local inside, kind = IsInInstance()
		return inside == true and kind == "party"
	end,
}
-- These use another condition's events.
local HEARD_AS = { raid = "group", battleground = "instance", dungeon = "instance" }
local watchers = {}         -- owner -> { keys, fn }, from V.Watch
READ.foot = function() return not READ.mounted() end
local EVENTS = {
	target = { "PLAYER_TARGET_CHANGED" },
	group = { "GROUP_ROSTER_UPDATE" },
	instance = { "ZONE_CHANGED_NEW_AREA" },
	mounted = { "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED" },
	resting = { "PLAYER_UPDATE_RESTING" },
	carry = { "CURSOR_CHANGED" },
}
local HURT = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local ALWAYS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }

local function Read()
	for key in pairs(used) do
		local read = READ[key]
		if read then state[key] = read() end
	end
end

function V.Is(key)
	if key == "fight" then return state.fight end
	local read = READ[key]
	return read ~= nil and read() == true
end

-- Registers only the events the rules in use need.
local function Listen()
	wipe(used)
	for i = 1, #active do
		for key in pairs(active[i].rule.when) do used[key] = true end
		if active[i].carry then used.carry = true end
	end
	for _, watcher in pairs(watchers) do
		for _, key in ipairs(watcher.keys) do used[HEARD_AS[key] or key] = true end
	end
	for key, list in pairs(EVENTS) do
		local on = used[key] or (key == "mounted" and used.foot) or false
		for _, event in ipairs(list) do
			if on ~= (heard[event] or false) then
				heard[event] = on or nil
				if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
			end
		end
	end
	local hurt = used.hurt or false
	if hurt ~= (heard.hurt or false) then
		heard.hurt = hurt or nil
		if hurt then
			for _, event in ipairs(HURT) do unit:RegisterUnitEvent(event, "player") end
		else
			unit:UnregisterAllEvents()
		end
	end
end

---------------------------------------------------------------------------
-- Setting the alpha of frames
---------------------------------------------------------------------------

-- o below is a piece or a follower. This undoes a SetAlpha by other code on a frame with `firm`.
local Held = Shy.Clocked("visible: a held frame's alpha set", function(frame, a)
	if writing then return end
	local o = firm[frame]
	if not o or o.laid == nil then return end
	if issecretvalue(a) or a ~= o.laid then
		writing = true
		frame:SetAlpha(o.laid)
		writing = false
	end
end)

-- A protected frame isn't hooked in combat. The Refresh after combat does it.
local function Hold(frame, o)
	firm[frame] = o
	if hooked[frame] then return end
	if InCombatLockdown() and frame:IsProtected() then return end
	hooked[frame] = true
	hooksecurefunc(frame, "SetAlpha", Held)
end

local function Write(o, level, force)
	if not force and o.laid == level then return end
	o.laid = level
	writing = true
	for i = 1, #o.list do o.list[i]:SetAlpha(level) end
	writing = false
end

-- Sets a frame back to alpha 1, unless another piece has taken it.
local function Free(o, frame)
	if firm[frame] == o then firm[frame] = nil end
	if o.laid == nil or o.laid == 1 or taken[frame] then return end
	writing = true
	frame:SetAlpha(1)
	writing = false
end

-- Updates o.list from `frames`, and frees the frames that left it. own: also take frames that are in `taken`. Returns
-- whether one of them is protected.
local function Gather(o, frames, own)
	if type(frames) == "function" then frames = frames() end
	if type(frames) == "table" and frames.GetObjectType then frames = { frames } end
	local list, had, n, secure = o.list, o.had, 0, false
	for frame in pairs(had) do had[frame] = false end
	for _, frame in ipairs(frames or EMPTY) do
		if frame and (own or not taken[frame]) then
			n = n + 1
			list[n] = frame
			if had[frame] == nil then o.fresh = true end
			had[frame] = true
			if frame:IsProtected() then secure = true end
			if o.firm then Hold(frame, o) end
		end
	end
	for i = n + 1, #list do list[i] = nil end
	for frame, kept in pairs(had) do
		if not kept then
			had[frame] = nil
			Free(o, frame)
		end
	end
	return secure
end

local function Release(o)
	for frame in pairs(o.had) do
		o.had[frame] = nil
		Free(o, frame)
	end
	wipe(o.list)
	o.laid = nil
end

---------------------------------------------------------------------------
-- How visible each piece should be, and the fade
---------------------------------------------------------------------------

local function Unlocked()
	return Shy.HUD.IsUnlocked() or EditModeManagerFrame:IsEditModeActive() == true
end

-- How visible the rule makes it now. pointed: the mouse is on it, or left less than LINGER ago.
local function Target(p, rule, pointed)
	local level = rule.rest
	local when, levels = rule.when, rule.levels
	if rule.all then
		local every = true
		for key in pairs(when) do
			local on = state[key]
			if key == "point" then on = pointed end
			if not on then
				every = false
				break
			end
		end
		if every then level = 1 end
	else
		for key in pairs(when) do
			local on = state[key]
			if key == "point" then on = pointed end
			if on then level = max(level, levels and levels[key] or 1) end
		end
	end
	-- It still takes clicks, so it must be visible under the mouse.
	if level <= 0 and pointed and p.solid then return 1 end
	return level
end

-- Calls p.mouse when the piece is completely gone, or starts to come back.
local function Mouse(p)
	if not p.mouse then return end
	local fight = p.secure and state.fight
	local away = p.level <= 0 and p.want <= 0 and not fight
	if away == (p.away or false) then return end
	if p.secure and InCombatLockdown() then return end
	p.away = away
	p.mouse(not away, p)
end

local function Lay(p, force)
	Write(p, p.level, force)
	Mouse(p)
	if p.onLevel then p.onLevel(p.level, p) end
end

local function Want(p, want)
	if want == p.want then return end
	p.want = want
	if want > p.level then Mouse(p) end
	Shy:Fire("SHY_VISIBLE", p.id, want)
	driver:Show()
end

-- Works out p.stand and p.watch after a condition changed. forced: Edit Mode is open.
local function Judge(p, forced)
	local rule = p.rule
	p.solid = p.mouse == nil or (p.secure and state.fight) or false
	local up = (forced and not p.stays) or (p.carry and state.carry) or (p.holdFn ~= nil and p.holdFn() == true)
	p.stand = up and 1 or Target(p, rule, false)
	p.watch = p.stand < 1 and (rule.when.point == true or (p.solid and rule.rest <= 0))
	if not p.watch then
		p.over, p.linger = nil, 0
		Want(p, p.stand)
	end
	Mouse(p)
end

-- The frame's rectangle in screen pixels, or the last known one when it's secret or missing. nil if never known.
local function Rect(p, frame)
	local rect = p.rects[frame]
	local l, b, w, h = frame:GetScaledRect()
	if l and b and w and h and not (issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h)) then
		if not rect then
			rect = {}
			p.rects[frame] = rect
		end
		rect[1], rect[2], rect[3], rect[4] = l, b, w, h
	end
	return rect
end

local function Seen(frame)
	local seen = frame:IsVisible()
	return not issecretvalue(seen) and seen == true
end

local function Over(p, x, y)
	if p.overFn then return p.overFn(x, y) == true end
	local reach = (p.reach or 0) * UIParent:GetEffectiveScale()
	for i = 1, #p.list do
		local frame = p.list[i]
		-- p.away: it may be hidden by us, and then still counts.
		local rect = (p.away or Seen(frame)) and Rect(p, frame) or nil
		if rect and x >= rect[1] - reach and x <= rect[1] + rect[3] + reach and y >= rect[2] - reach
			and y <= rect[2] + rect[4] + reach then
			return true
		end
	end
	return false
end

-- Checks the mouse for the pieces with p.watch. ticked: LOOK seconds passed since the last check, so `linger` counts
-- down. afresh: check even if the mouse didn't move.
local function Look(ticked, afresh)
	local x, y = GetCursorPosition()
	local known = x ~= nil and not issecretvalue(x) and not issecretvalue(y)
	local moved = afresh or known ~= cursor.known or (known and (x ~= cursor.x or y ~= cursor.y))
	cursor.known = known
	if known then cursor.x, cursor.y = x, y end
	local carrying = GetCursorInfo() ~= nil
	-- While you drag a piece, nothing appears just because the mouse passes over it.
	local held = Shy.HUD.InHand()
	for i = 1, #active do
		local p = active[i]
		if p.watch and held then
			p.over = nil
		elseif p.watch then
			if moved or p.over == nil then p.over = known and Over(p, x, y) end
			if p.over then
				p.linger = V.LINGER
			elseif ticked and p.linger > 0 then
				-- Rounding may leave a tiny rest instead of 0.
				p.linger = p.linger - V.LOOK
				if p.linger < V.LOOK / 2 then p.linger = 0 end
			end
			local want = (p.carry and carrying) and 1 or Target(p, p.rule, p.over or p.linger > 0)
			Want(p, want)
		end
	end
end

local function Followers(force)
	for _, f in pairs(followers) do
		local level = 1
		local ids = f.of()
		if ids and #ids > 0 then
			level = 0
			for _, id in ipairs(ids) do
				local p = pieces[id]
				level = max(level, (p and p.use) and p.level or 1)
			end
		end
		if force then Gather(f, f.frames, true) end
		-- Frames that were never faded aren't touched.
		if level < 1 or f.laid ~= nil then Write(f, level, force) end
	end
end

local function Step(self, elapsed)
	wait = wait - elapsed
	if wait <= 0 then
		wait = V.LOOK
		if watching then Look(true) end
	end
	local busy, stepped = false, false
	for i = 1, #active do
		local p = active[i]
		if p.level ~= p.want then
			local step = elapsed / (p.want > p.level and V.IN or V.OUT)
			if p.want > p.level then p.level = min(p.want, p.level + step) else p.level = max(p.want, p.level - step) end
			Lay(p)
			stepped = true
			if p.level ~= p.want then busy = true end
		end
	end
	if stepped then Followers() end
	if not busy and not watching then self:Hide() end
end
driver:SetScript("OnUpdate", Shy.Clocked("visible: pieces coming and going", Step))

-- Judges every active piece again.
local function Settle(afresh)
	Read()
	local forced = Unlocked()
	watching = false
	for i = 1, #active do
		local p = active[i]
		Judge(p, forced)
		if p.watch then watching = true end
	end
	if watching then
		Look(false, afresh)
		driver:Show()
	end
end

-- Calls p.mouse(true). In combat a protected piece has to wait for the Refresh after it.
local function GiveBack(p)
	if not p.away then return end
	if p.secure and InCombatLockdown() then return end
	p.away = false
	p.mouse(true, p)
end

local function Off(p)
	GiveBack(p)
	if not p.on then return end
	p.on = false
	p.level, p.want = 1, 1
	Release(p)
	if p.onLevel then p.onLevel(1, p) end
	Shy:Fire("SHY_VISIBLE", p.id, 1)
end

function V.Refresh()
	if not ready then return end
	wipe(taken)
	for _, p in ipairs(order) do
		p.rule = Rule(p)
		p.use = p.rule ~= nil and (p.shownFn == nil or p.shownFn() == true)
		if p.use and p.takes then
			p.fresh = false
			p.secure = Gather(p, p.frames, true) or p.said
			for i = 1, #p.list do taken[p.list[i]] = p end
			if #p.list == 0 then p.use = false end
		end
	end
	wipe(active)
	for _, p in ipairs(order) do
		if p.use and not p.takes then
			p.fresh = false
			p.secure = Gather(p, p.frames) or p.said
			if #p.list == 0 then p.use = false end
		end
		if p.use then
			active[#active + 1] = p
			if not p.on then
				p.on = true
				p.level, p.want, p.snap = 1, 1, not gentle
			end
		else
			Off(p)
		end
	end
	Listen()
	Settle(true)
	for i = 1, #active do
		local p = active[i]
		if p.snap then
			p.snap = nil
			p.level = p.want
			Lay(p, true)
		elseif p.fresh then
			Lay(p, true)
		end
	end
	Followers(true)
end

local Piece = {}
Piece.__index = Piece
function Piece:Touch()
	self.over = nil
	V.Refresh()
end
function Piece:Level() return self.use and self.level or 1 end

function V.Wear(id, def)
	local p = pieces[id]
	if not p then
		p = setmetatable({ id = id, list = {}, had = {}, rects = {}, level = 1, want = 1, linger = 0 }, Piece)
		pieces[id] = p
		order[#order + 1] = p
	end
	p.title, p.frames, p.mouse, p.overFn, p.reach = def.title, def.frames, def.mouse, def.over, def.reach
	p.carry, p.ruleFn, p.takes, p.firm, p.said = def.carry, def.rule, def.takes, def.firm, def.secure == true
	p.shownFn, p.holdFn, p.onLevel, p.stays = def.shown, def.hold, def.onLevel, def.stays == true
	V.Refresh()
	return p
end

function V.Find(id) return pieces[id] end

function V.Level(id)
	local p = pieces[id]
	return (p and p.use) and p.level or 1
end

function V.Taken(id)
	local p = pieces[id]
	if not p or p.takes then return nil end
	local frames = p.frames
	if type(frames) == "function" then frames = frames() end
	if type(frames) == "table" and frames.GetObjectType then frames = { frames } end
	for _, frame in ipairs(frames or EMPTY) do
		local by = taken[frame]
		if by then return by.takes end
	end
	return nil
end

function V.Follow(key, def)
	local f = followers[key] or { list = {}, had = {} }
	followers[key] = f
	f.of, f.frames, f.firm = def.of, def.frames, def.firm
	if ready then Followers(true) end
	return f
end

-- box.foreign: a Blizzard frame, which is only faded. A box of ours is hidden by the HUD while box.gone is set.
function V.Piece(box, def)
	def = type(def) == "table" and def or {}
	local frame = box.foreign or box
	local mouse = def.mouse
	if mouse == nil and not box.foreign then
		mouse = function(on)
			box.gone = not on or nil
			Shy.HUD.Update(box)
		end
	end
	return V.Wear(box.id, {
		title = def.title or box.title, frames = def.frames or frame, mouse = mouse, over = def.over, reach = def.reach,
		carry = def.carry, hold = def.hold, onLevel = def.onLevel, shown = def.shown,
		secure = def.secure or box.secure == true,
	})
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

function V.Watch(owner, keys, fn)
	watchers[owner] = keys and #keys > 0 and fn and { keys = keys, fn = fn } or nil
	if ready then Listen() end
end
local function Tell()
	for _, watcher in pairs(watchers) do watcher.fn() end
end

local soon = false
local Due = Shy.Clocked("visible: the game's news", function()
	soon = false
	Settle()
	Tell()
end)

events:SetScript("OnEvent", Shy.Clocked("visible: the game's news", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		-- Protected frames can still be changed during this event, but not a frame later.
		state.fight = true
		for i = 1, #active do
			local p = active[i]
			if p.away and p.secure then
				p.away = false
				p.mouse(true, p)
			end
		end
		Settle()
	elseif event == "PLAYER_REGEN_ENABLED" then
		state.fight = false
		V.Refresh()
		Tell()
	elseif event == "PLAYER_ENTERING_WORLD" then
		state.fight = InCombatLockdown() == true
		V.Refresh()
		Tell()
	elseif not soon then
		soon = true
		C_Timer.After(0, Due)
	end
end))
for _, event in ipairs(ALWAYS) do events:RegisterEvent(event) end
unit:SetScript("OnEvent", function()
	if soon then return end
	soon = true
	C_Timer.After(0, Due)
end)

-- Nothing fades until this character has started setup.
Shy.OnStarted(function()
	ready = true
	V.Refresh()
end)
Shy:On("SHY_HUD_LAYOUT", function() V.Refresh() end)
hooksecurefunc(core, "ResetDB", function() V.Refresh() end)
EventRegistry:RegisterCallback("EditMode.Enter", V.Refresh, V)
EventRegistry:RegisterCallback("EditMode.Exit", V.Refresh, V)

---------------------------------------------------------------------------
-- Settings rows
---------------------------------------------------------------------------

local function None() end
local ITEMS = {}
for i, choice in ipairs(V.CHOICES) do ITEMS[i] = { value = choice.value, text = choice.text } end

-- The checkboxes under "Custom", `col` in a row, then "Any of these" or "All of these".
local EDIT = { row = 24, col = 3, seg = 26, gap = 6, wide = 220 }
local function Editor(parent, width, id)
	local UI = Shy.UI
	local f = CreateFrame("Frame", nil, parent)
	local function Kept()
		local saved = V.Saved(id) or { choice = "own" }
		saved.when = saved.when or {}
		return saved
	end
	local boxes = {}
	for i, condition in ipairs(V.CONDITIONS) do
		local key = condition.key
		boxes[i] = UI.Checkbox(f, condition.label, function()
			local saved = V.Saved(id)
			return saved ~= nil and saved.when ~= nil and saved.when[key] == true
		end, function(on)
			local saved = Kept()
			saved.when[key] = on and true or nil
			V.SetRule(id, saved)
		end)
	end
	local needs = UI.Segmented(f, { "Any of these", "All of these" }, function()
		local saved = V.Saved(id)
		return (saved and saved.all) and 2 or 1
	end, function(index)
		local saved = Kept()
		saved.all = index == 2 or nil
		V.SetRule(id, saved)
	end, { width = EDIT.wide })
	local rows = math.ceil(#boxes / EDIT.col)
	function f:Fit(wide)
		local across = math.floor(wide / EDIT.col)
		for i, box in ipairs(boxes) do
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", ((i - 1) % EDIT.col) * across, -math.floor((i - 1) / EDIT.col) * EDIT.row)
		end
		needs:ClearAllPoints()
		needs:SetPoint("TOPLEFT", 0, -(rows * EDIT.row + EDIT.gap))
		self:SetSize(wide, rows * EDIT.row + EDIT.gap + EDIT.seg)
	end
	function f:Refresh()
		for _, box in ipairs(boxes) do box:Refresh() end
		needs:Refresh()
	end
	f.boxes, f.needs = boxes, needs
	f:SetScript("OnShow", f.Refresh)
	f:Fit(width)
	f:Refresh()
	return f
end
V.EDIT_HEIGHT = math.ceil(#V.CONDITIONS / EDIT.col) * EDIT.row + EDIT.gap + EDIT.seg

function Shy.Settings.Shows(list, id, label, opts)
	opts = opts or {}
	local function Able()
		if opts.enabled then
			local on, why = opts.enabled()
			if not on then return false, why end
		end
		local why = V.Taken(id)
		if why then return false, why end
		return true
	end
	local function Ruled() return V.Choice(id) ~= "always" and (opts.shown == nil or opts.shown() == true) end
	list[#list + 1] = { id = "shows:" .. id, label = label, items = ITEMS, default = "always", dropdown = true,
		words = "show hide fade visible fight combat point mouse hover " .. (opts.words or ""),
		shown = opts.shown, enabled = Able, apply = None,
		get = function() return V.Choice(id) end, set = function(v) V.SetChoice(id, v) end,
		desc = function() return CHOICE[V.Choice(id)].says end }
	list[#list + 1] = { id = "rest:" .. id, label = label .. " when away", min = 0, max = V.MOST, step = 10, default = 0,
		sub = true, settle = true, shown = Ruled, enabled = Able, apply = None, words = "faded opacity dim strength see-through",
		format = function(v) return v <= 0 and "Gone" or ("%d%%"):format(v) end,
		get = function()
			local saved = V.Saved(id)
			return saved and saved.rest or 0
		end,
		set = function(v)
			local saved = V.Saved(id) or {}
			saved.rest = v > 0 and v or nil
			V.SetRule(id, saved)
		end,
		desc = "How much of it stays while it's away. Gone, a click there goes through it." }
	list[#list + 1] = { id = "when:" .. id, build = function(parent, width) return Editor(parent, width, id) end, height = V.EDIT_HEIGHT,
		sub = true, words = "", shown = function() return V.Choice(id) == "own" and (opts.shown == nil or opts.shown() == true) end }
	return list
end

---------------------------------------------------------------------------
-- Blizzard's action bars
---------------------------------------------------------------------------

-- One rule per bar, saved under the bar's Edit Mode id. The possess bar has none, because the game shows it only
-- while you control something. WORDS: extra search words for the settings.
local WORDS = { stance = "form aura stealth" }
local PETS = { HUNTER = true, WARLOCK = true }
local REACH = 6

-- V.Ruled(fn): calls fn(bar) for each bar of Shy.Bars that can have a rule.
local function Ruled(fn)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.kind ~= "possess" then fn(bar) end
	end
end
V.Ruled = Ruled

-- The `mouse` function for a bar. Turns the mouse back on only for the buttons it turned it off for.
local function BarMouse(bar)
	local off = {}
	return function(on)
		if on then
			for button in pairs(off) do
				button:EnableMouse(true)
				off[button] = nil
			end
			return
		end
		local function Take(button)
			if button and button:IsMouseEnabled() then
				button:EnableMouse(false)
				off[button] = true
			end
		end
		for _, cell in ipairs(bar.cells) do Take(cell.button) end
		for _, button in ipairs(bar:Extras()) do Take(button) end
	end
end

-- `enabled` for a bar's rows: false with a reason when the game's Edit Mode setting hides the bar.
local function Theirs(bar)
	if bar:Hides() then
		return false, "Edit Mode hides this bar itself. Set its Bar Visible to Always Visible first."
	end
	return true
end

local function BarId(name) return "game." .. name end
V.BarId = BarId

-- ShyBars replaces some of Blizzard's bars, and its bars have separate rules. Replaced: `def` is a replaced Blizzard bar,
-- so its rule and settings rows are off.
local function GameBars(fn)
	for _, bar in ipairs(Shy.Bars.Game()) do
		if bar.kind ~= "possess" then fn(bar) end
	end
end
local function Replaced(def) return Shy.Bars.Get(def.id) ~= def end

local list = {
	{ section = "Action bars" },
	{ note = "A bar can stay up or come in when you need it. Away, its keys still work and a click there goes through it." },
}
GameBars(function(def)
	local id = BarId(def.name)
	Shy.Settings.Shows(list, id, def.title, {
		words = "action bar buttons " .. (WORDS[def.id] or ""),
		shown = function()
			if Replaced(def) then return false end
			local bar = def
			if not bar.frame then return false end
			if V.Choice(id) ~= "always" then return true end
			if bar.kind == "pet" and PETS[UnitClassBase("player")] then return true end
			return bar:Shown() == true
		end,
		enabled = function() return Theirs(def) end,
	})
end)
core:Settings(list)

Shy:On("SHY_LOGIN", function()
	GameBars(function(bar)
		if bar.frame then
			V.Wear(BarId(bar.name), { title = bar.title, frames = bar.frame, mouse = BarMouse(bar), carry = true, reach = REACH,
				secure = true, shown = function() return not Replaced(bar) end })
		end
	end)
end)
-- what.list: the list of bars changed, so a bar may be replaced now, or no longer.
Shy:On("SHY_BARS", function(what)
	if what.list then V.Refresh() end
end)
