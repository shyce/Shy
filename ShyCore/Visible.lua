-- Shy.Visible: when a piece of the screen shows. One set of rules any piece can wear: a few plain conditions,
-- any of them or all of them, how much of the piece stays while it is away, a quick fade in and a slower one out.
--
--   Shy.Visible.Wear(id, {
--       title = "Main bar",
--       frames = frame | { frame, ... } | function() return { ... } end,   -- what is faded: alpha and nothing else
--       mouse = function(on) end,   -- optional: hand the mouse away while the piece is gone, and take it back.
--                                   -- Never called in a fight for a piece with a protected frame
--       secure = true,              -- optional: said for a piece whose frames don't tell (IsProtected)
--       over = function(x, y) return true end,   -- optional: the mouse is on it (as GetCursorPosition gives it);
--                                   -- without one, on any of its frames
--       reach = 6,                  -- optional: how far past its frames pointing counts, UIParent units
--       carry = true,               -- optional: it shows while you carry something to drop on it (a bar)
--       rule = function() return rule end,   -- optional: a rule of the caller's own; else the one kept for `id`
--       takes = "why",              -- optional, with rule: its frames are its alone while it is in use. A piece
--                                   -- kept for one of them stands down, and its setting says why
--       firm = true,                -- optional: an alpha another gives one of its frames is laid over at once
--       stays = true,               -- optional: Edit Mode doesn't bring it up (a piece the gamepad's screen puts away)
--       shown = function() return true end,      -- optional: whether it is in use at all
--       hold = function() return false end,      -- optional: true keeps it up (looked at as things change)
--       onLevel = function(level, piece) end,    -- optional: each step of its fade
--   }) -> piece
--   Shy.Visible.Piece(box, def)        a Shy.HUD box wears the rules, by its id (HUD.Create and HUD.Adopt do it for a
--                                      def with `shows`). One of ours is hidden for good while it is gone
--   Shy.Visible.Follow(key, { of = function() return { id, ... } end, frames = function() return { ... } end, firm })
--                                      frames that go with pieces (a housing behind bars): as shown as the most
--                                      shown of them. `of` is asked at every step: it gives a list it keeps
--   Shy.Visible.Refresh()              rules, frames or a layout changed: looked at again
--   Shy.Visible.Choice(id) / SetChoice(id, value)     one of CHOICES' values
--   Shy.Visible.Saved(id) / SetRule(id, saved)        { choice, rest, all, when = { fight = true } }
--   Shy.Visible.Level(id)              how much of it shows now, 0 to 1 (1 for a piece not in use)
--   Shy.Visible.Is(key)                a condition now ("fight", "target", "hurt", "group", "instance", "resting",
--                                      "mounted", "foot"; and "raid", "battleground", "dungeon")
--   Shy.Visible.Watch(owner, keys, fn) fn() after the game's news of those conditions, as a fight ends and as the
--                                      world loads. They are heard while it watches. No keys: it stops
--   Shy.Visible.Taken(id)              why another piece has its frames now, or nil
--   Shy.Settings.Shows(list, id, label, opts)   its rows in an addon's settings: the choice, how much stays, and
--                                      the whole rule under "Custom". opts: shown, enabled, words
-- A rule (the caller's, or made from what is kept):
--   { when = { fight = true, point = true }, all = false, rest = 0, levels = { hurt = 0.75 } }
--   when: the conditions; all: every one must hold (else any); rest: what stays while none does; levels: how much
--   shows for a condition, when not all of it
-- Bus: "SHY_VISIBLE" (id, level wanted) as a piece is wanted more or less.
--
-- Rules of the engine. A frame is faded with SetAlpha and nothing else, so a protected frame (an action bar) may
-- come and go in a fight, and its keys work all the while: a key goes to its button by name, not through the mouse.
-- A piece all the way gone gives the mouse away, so a click there reaches the world: a box of ours is hidden, a
-- bar's buttons stop taking the mouse. A protected frame's mouse can't be changed in a fight, so every one has it
-- back as the fight starts, and one that is gone in a fight comes up under the mouse: nothing unseen is clicked.
-- Edit Mode shows every piece but one that `stays` away. Nothing runs while nothing changes: the conditions are heard from
-- the game, and the mouse is looked at only while a piece waits to be pointed at. A piece with no rule is never
-- touched: no alpha set, nothing hooked, no mouse given away.

local Shy = Shy
local core = Shy.core
local max, min = math.max, math.min

local V = {}
Shy.Visible = V

V.IN, V.OUT = Shy.UI.MOTION.fade, 0.4   -- seconds to come up, and to go
V.LINGER = Shy.UI.MOTION.linger   -- seconds a piece stays after the mouse leaves it
V.LOOK = 0.05             -- seconds between looks at the mouse
V.MOST = 80               -- the most that stays of a piece while it is away, percent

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
local pieces, order, active = {}, {}, {}
local followers = {}
local taken = {}            -- frame -> the piece that has it by a rule of its caller's
local firm, hooked = {}, {} -- frame -> who holds its alpha; frames whose SetAlpha is followed
local made = setmetatable({}, { __mode = "k" })   -- what is kept for a piece -> the rule made from it
local state = { fight = false }
local used = {}             -- conditions a rule in use reads
local heard = {}            -- events registered for them
local cursor = { known = false }
local writing, gentle, ready = false, false, false
local watching, wait = false, 0
local driver = CreateFrame("Frame")
driver:Hide()
local events, unit = CreateFrame("Frame"), CreateFrame("Frame")
V.driver = driver

---------------------------------------------------------------------------
-- What is kept, and the rule made from it
---------------------------------------------------------------------------

local function Db()
	local db = core.db
	db.shows = db.shows or {}
	return db.shows
end

function V.Saved(id)
	return core.db and Db()[id] or nil
end

-- Nothing kept, "always", or a rule of your own with nothing ticked: no rule, and the piece is left alone.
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

-- (What you ticked under your own rule and how much stays are kept through a change of the choice.)
function V.SetChoice(id, value)
	if not CHOICE[value] then return end
	local saved = V.Saved(id) or {}
	saved.choice = value
	V.SetRule(id, saved)
end

---------------------------------------------------------------------------
-- The conditions
---------------------------------------------------------------------------

-- Health below full, or power off where it rests: mana and energy rest full, rage empty. What the game keeps
-- counts as hurt, so the piece stays up.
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
	-- (Something on the cursor to drop on a bar: a spell, an item, a macro.)
	carry = function() return GetCursorInfo() ~= nil end,
	-- (For what watches without a piece, V.Watch: heard as the group and the instance are.)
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
-- A condition heard through another's news.
local HEARD_AS = { raid = "group", battleground = "instance", dungeon = "instance" }
local watchers = {}         -- owner -> { keys, fn }: what asks what holds without a piece (V.Watch)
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

-- The game's news is heard only for what a rule in use reads.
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
-- Laying a level on frames
---------------------------------------------------------------------------

-- Another's alpha on a frame held firm: ours again, at once.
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

-- (A protected frame isn't hooked in a fight: it is at the next look after it.)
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

-- A frame no longer faded has its alpha back, unless another has it now.
local function Free(o, frame)
	if firm[frame] == o then firm[frame] = nil end
	if o.laid == nil or o.laid == 1 or taken[frame] then return end
	writing = true
	frame:SetAlpha(1)
	writing = false
end

-- The frames it fades now, listed anew; the ones it had and has no longer are let go.
local function Gather(o, frames, own)
	if type(frames) == "function" then frames = frames() end
	if type(frames) == "table" and frames.GetObjectType then frames = { frames } end
	local list, had, n, secure = o.list, o.had, 0, false
	for frame in pairs(had) do had[frame] = false end
	for _, frame in ipairs(frames or EMPTY) do
		if frame and (own or not taken[frame]) then
			n = n + 1
			list[n] = frame
			if had[frame] == nil then o.fresh = true end   -- (a new frame: laid whatever the level)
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
-- A piece: what it wants, and its way there
---------------------------------------------------------------------------

local function Unlocked()
	return Shy.HUD.IsUnlocked() or EditModeManagerFrame:IsEditModeActive() == true
end

-- How much of it the rule shows now. pointed: the mouse is on it, or was a moment ago.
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
	-- (It can't give the mouse away now: under the mouse it comes up, so nothing unseen is clicked.)
	if level <= 0 and pointed and p.solid then return 1 end
	return level
end

-- The mouse given away while it is all the way gone, and taken back the moment it is wanted.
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

-- As something changes: what it wants with no mouse on it, and whether the mouse is worth a look.
local function Judge(p, forced)
	local rule = p.rule
	p.solid = p.mouse == nil or (p.secure and state.fight) or false
	local up = (forced and not p.stays) or (p.carry and state.carry) or (p.holdFn ~= nil and p.holdFn() == true)
	p.stand = up and 1 or Target(p, rule, false)
	p.watch = p.stand < 1 and (rule.when.point == true or (p.solid and rule.rest <= 0))
	if not p.watch then
		p.over, p.linger = nil, 0   -- (where the mouse is: looked for afresh when it next counts)
		Want(p, p.stand)
	end
	Mouse(p)
end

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
		-- (One we hid ourselves is found where it last stood.)
		local rect = (p.away or Seen(frame)) and Rect(p, frame) or nil
		if rect and x >= rect[1] - reach and x <= rect[1] + rect[3] + reach and y >= rect[2] - reach
			and y <= rect[2] + rect[4] + reach then
			return true
		end
	end
	return false
end

-- A look at the mouse, for the pieces that wait on it. ticked: a look's time has passed.
local function Look(ticked, afresh)
	local x, y = GetCursorPosition()
	local known = x ~= nil and not issecretvalue(x) and not issecretvalue(y)
	local moved = afresh or known ~= cursor.known or (known and (x ~= cursor.x or y ~= cursor.y))
	cursor.known = known
	if known then cursor.x, cursor.y = x, y end
	local carrying = GetCursorInfo() ~= nil
	-- (A piece in hand has the mouse until it is let go, as with the drawers: what was coming or going goes on, and
	-- nothing comes up for a mouse that only passes over it. Where the mouse is gets looked up again after.)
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
				-- (Counted down in steps that don't sum exactly: what is left under half a step is none, never a crumb
				-- that keeps it shown.)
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
		-- (One never faded is left as it stands.)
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

-- Every piece in use judged again: as the game says something, or a rule or a layout changes.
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

-- (Its mouse is given back. A protected one's can't be in a fight: owed until its end.)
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
-- (What it is pointed at by may have moved: where the mouse is, looked at afresh, not only once it moves.)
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

-- A box of the HUD's: one of the game's is faded where it stands; one of ours is hidden while it is gone, by the
-- HUD (box.gone), so it takes no click and runs nothing.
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
-- The game's news
---------------------------------------------------------------------------

-- Something that isn't a piece and asks what holds: a layout that comes up in a raid. Its conditions are heard
-- while it watches and no longer. fn() runs after the game's news of them, and as a fight ends or the world loads.
--   V.Watch(owner, keys, fn)   keys: { "raid", "group", ... } of V.Is's. nil or none: it stops watching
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
		-- A fight: looked at now, not a frame on. The mouse is taken back while it still may be.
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

-- (A character that hasn't started setup sees the game as it ships, whatever rules the account keeps.)
Shy.OnStarted(function()
	ready = true
	V.Refresh()
end)
Shy:On("SHY_HUD_LAYOUT", function() V.Refresh() end)
-- (The core's settings back as they shipped: every rule goes with them.)
hooksecurefunc(core, "ResetDB", function() V.Refresh() end)
EventRegistry:RegisterCallback("EditMode.Enter", V.Refresh, V)
EventRegistry:RegisterCallback("EditMode.Exit", V.Refresh, V)

---------------------------------------------------------------------------
-- Its rows in the settings
---------------------------------------------------------------------------

local function None() end
local ITEMS = {}
for i, choice in ipairs(V.CHOICES) do ITEMS[i] = { value = choice.value, text = choice.text } end

-- Your own rule, to tick: the conditions three across, then whether it takes any of them or all.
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
	list[#list + 1] = { build = function(parent, width) return Editor(parent, width, id) end, height = V.EDIT_HEIGHT,
		sub = true, words = "", shown = function() return V.Choice(id) == "own" and (opts.shown == nil or opts.shown() == true) end }
	return list
end

---------------------------------------------------------------------------
-- The game's action bars
---------------------------------------------------------------------------

-- Each bar wears a rule of its own, kept by the id layout mode knows it by. Nothing is kept for a bar until you
-- pick something, and until then nothing of it is touched. (The possess bar comes and goes with what you possess:
-- it has no rule. WORDS: what a search finds a bar by past its name.)
local WORDS = { stance = "form aura stealth" }
local PETS = { HUNTER = true, WARLOCK = true }
local REACH = 6

-- Each bar that wears a rule, in Shy.Bars' order.
local function Ruled(fn)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.kind ~= "possess" then fn(bar) end
	end
end
V.Ruled = Ruled

-- A bar's buttons stop taking the mouse while it is gone, and take it again: only the ones that did.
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

-- (Edit Mode's own Bar Visible hides a bar for good: ours has nothing to fade then, and says so.)
local function Theirs(bar)
	if bar:Hides() then
		return false, "Edit Mode hides this bar itself. Set its Bar Visible to Always Visible first."
	end
	return true
end

local function BarId(name) return "game." .. name end
V.BarId = BarId

-- (These rules are the game's bars'. A bar addon of ours that fills Shy.Bars puts the game's bars it replaces away,
-- and its own wear their own rules: these stand down for those. Replaced: the list names another bar for its id.)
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
-- (A bar addon came or went: the game's bars that wear a rule are in use again, or not.)
Shy:On("SHY_BARS", function(what)
	if what.list then V.Refresh() end
end)
