-- Shy.Cost: a thin line on your power bar at the cost of your main ability, which lights up while you can afford it.
-- The ability comes from Data/Costs.lua (by class, power type and build), or is the player's pick.
--
-- power below is an Enum.PowerType. Left out, it's the one you're using now.
--   Shy.Cost.Of(spell [, power])   -> amount, powerType: what a spell costs you now. With several costs, prefers the one
--                                  in `power`. nil when it's free, unknown or secret.
--   Shy.Cost.Spell([power])        -> spellID, key: the marked ability at your highest rank, or nil. Your pick if you
--                                  know it, else the first one you know from your build's list.
--   Shy.Cost.Now([power])          -> nil, or { spell, key, cost, power, max, share, afford }. share = cost / max, at most
--                                  1. afford: what Affordable last returned. The table is reused, so don't keep it.
--                                  If your max power is secret, the last known one is used.
--   Shy.Cost.Affordable([power])   -> true, false, or nil when nothing is marked or it's unusable for another reason.
--                                  Asks the game, because your power can be secret.
--   Shy.Cost.Choices([power])      -> { { value = key, text = name }, ... } for a dropdown: "auto" (your build's) first,
--                                  then the abilities you know, by name
--   Shy.Cost.Picked([power])       -> your pick for this class and power, or "auto"
--   Shy.Cost.Pick(key [, power])   sets it ("auto": your build's)
--   Shy.Cost.On() / Shy.Cost.SetOn(on)   the "Cost mark" setting
--   Shy.Cost.Mark(parent, opts)    -> a line for a power bar. parent: a frame of ours exactly over the bar's fill.
--       opts.power      the bar's power type, if it isn't the one you're using (a druid's separate mana bar)
--       mark:Refresh()  redraws it if something changed
--       mark:SetShown(on)  shows or hides it for your own reasons
--       mark:Fit(w, h)  sets the bar's size, instead of reading it from the parent
--       mark.frame      its frame, a child of parent. Raise its frame level if the bar has text.
-- Bus: SHY_COST when anything Now returns changed, or the setting did.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local min, max = math.min, math.max

local Cost = {}
Shy.Cost = Cost

local AUTO = "auto"
local SOLID = "Interface\\Buttons\\WHITE8X8"
local RECAST = 0.5   -- seconds after your cast in which a cost may still change (some spells cost more each cast)
-- The line is `line` wide in color `ink`, with a dark one (`shade`) beside it. The light reaches `glow` to each side,
-- with opacity `lit`.
local M = { line = 1, glow = 7, ink = { 0.97, 0.98, 1, 0.95 }, shade = { 0, 0, 0, 0.8 }, lit = 0.5 }
local TOKEN = { [Enum.PowerType.Mana] = "MANA", [Enum.PowerType.Rage] = "RAGE", [Enum.PowerType.Energy] = "ENERGY" }

local states = {}    -- power type -> the table Now returns. Without `read` it hasn't been filled yet.
local known = {}     -- a power's data -> { [key] = the highest rank you know, or false }
local maxes = {}     -- power type -> the last max power that wasn't secret
local marks = {}
local current        -- your power type at the last Tell
local cast = -RECAST -- GetTime() of your last cast

---------------------------------------------------------------------------
-- What is marked
---------------------------------------------------------------------------

local function Db()
	local db = Shy.core.db
	if not db then return nil end
	local cost = db.cost
	if type(cost) ~= "table" then
		cost = { on = true, pick = {} }
		db.cost = cost
	end
	if type(cost.pick) ~= "table" then cost.pick = {} end
	return cost
end

local function Current()
	local kind = UnitPowerType("player")
	if issecretvalue(kind) or kind == nil then return nil end
	return kind
end

-- Your class's entry in Data/Costs.lua for a power, and the key its pick is saved under.
local function Data(power)
	local token = power and TOKEN[power]
	local class = UnitClassBase("player")
	local all = Shy.CostKeys and class and Shy.CostKeys[class]
	local data = token and all and all[token]
	if not data then return nil end
	return data, class .. ":" .. token
end

local function Known(data, key)
	local have = known[data]
	if not have then
		have = {}
		known[data] = have
	end
	local id = have[key]
	if id == nil then
		id = false
		local ranks = data.spells[key]
		for i = ranks and #ranks or 0, 1, -1 do
			if C_SpellBook.IsSpellKnown(ranks[i]) then
				id = ranks[i]
				break
			end
		end
		have[key] = id
	end
	return id or nil
end

local function First(data, list)
	for _, key in ipairs(list or {}) do
		local id = Known(data, key)
		if id then return id, key end
	end
end

-- The first spell you know from your build's list, else from the class's.
local function Auto(data)
	local build = Shy.Build and Shy.Build.Played and Shy.Build.Played()
	local own = build and data.builds and data.builds[build.id]
	local id, key
	if own then id, key = First(data, own) end
	if not id then id, key = First(data, data.default) end
	return id, key
end

function Cost.Spell(power)
	local data, where = Data(power or Current())
	if not data then return nil end
	local db = Db()
	local pick = db and db.pick[where]
	if pick and data.spells[pick] then
		local id = Known(data, pick)
		if id then return id, pick end
	end
	return Auto(data)
end

function Cost.Of(spell, power)
	if issecretvalue(spell) or spell == nil then return nil end
	local costs = C_Spell.GetSpellPowerCost(spell)
	if issecretvalue(costs) or costs == nil then return nil end
	if power == nil then power = Current() end
	local need, kind
	for _, c in ipairs(costs) do
		if not canaccessvalue(c.minCost, c.cost, c.type, c.requiredAuraID, c.hasRequiredAura) then return nil end
		local amount = c.minCost > 0 and c.minCost or c.cost
		if amount > 0 and (c.requiredAuraID == 0 or c.hasRequiredAura) then
			if c.type == power then return amount, c.type end
			if not need then need, kind = amount, c.type end
		end
	end
	return need, kind
end

-- IsSpellUsable's second value is true when only power is missing.
local function Afford(spell)
	local usable, lacking = C_Spell.IsSpellUsable(spell)
	if not canaccessvalue(usable, lacking) then return nil end
	if lacking then return false end
	if usable then return true end
	return nil
end

-- Updates a power's state. Returns true if something a mark shows changed.
local function Read(power)
	local s = states[power]
	if not s then
		s = { power = power }
		states[power] = s
	end
	local spell, key = Cost.Spell(power)
	local cost, kind
	if spell then cost, kind = Cost.Of(spell, power) end
	if kind ~= power then cost = nil end
	local most = UnitPowerMax("player", power)
	if not issecretvalue(most) and most ~= nil and most > 0 then maxes[power] = most end
	most = maxes[power]
	local share = cost and most and min(1, cost / most) or nil
	local afford
	if share then afford = Afford(spell) end
	local changed = s.read ~= true or s.spell ~= spell or s.cost ~= cost or s.max ~= most or s.afford ~= afford
	s.read, s.spell, s.key, s.cost, s.max, s.share, s.afford = true, spell, key, cost, most, share, afford
	return changed
end

local Heard

local function State(power)
	power = power or Current()
	if not (power and TOKEN[power]) then return nil end
	local s = states[power]
	if not (s and s.read) then
		Heard()   -- from now on, events keep it up to date
		Read(power)
		s = states[power]
	end
	return s
end

function Cost.Now(power)
	local s = State(power)
	return s and s.share and s or nil
end

function Cost.Affordable(power)
	local s = State(power)
	if not (s and s.share) then return nil end
	return Afford(s.spell)
end

local function Tell()
	local changed = false
	local now = Current()
	if now ~= current then
		current, changed = now, true
		Shy.Settings.Refresh()   -- the "Marked ability" choices depend on the power
	end
	-- Without a mark, only powers someone asked for are read.
	if now and TOKEN[now] and not states[now] and #marks > 0 then states[now] = { power = now } end
	for power in pairs(states) do
		if Read(power) then changed = true end
	end
	if changed then Shy:Fire("SHY_COST") end
end

function Cost.On()
	local db = Db()
	return not db or db.on ~= false
end

function Cost.SetOn(on)
	local db = Db()
	if not db then return end
	db.on = on and true or false
	for power in pairs(states) do Read(power) end   -- SPELL_UPDATE_USABLE is ignored while it's off
	Shy:Fire("SHY_COST")
	Shy.Settings.Refresh()
end

function Cost.Picked(power)
	local data, where = Data(power or Current())
	local db = Db()
	local pick = data and db and db.pick[where]
	if pick and data.spells[pick] and Known(data, pick) then return pick end
	return AUTO
end

function Cost.Pick(key, power)
	local data, where = Data(power or Current())
	local db = Db()
	if not (data and db) then return end
	db.pick[where] = key ~= AUTO and data.spells[key] and key or nil
	Tell()
	Shy.Settings.Refresh()
end

local function ByName(a, b) return a.text < b.text end

local function Name(spell)
	local name = spell and C_Spell.GetSpellName(spell)
	if issecretvalue(name) or not name then return nil end
	return name
end

function Cost.Choices(power)
	local data = Data(power or Current())
	local name = Name(data and Auto(data))
	local out = { { value = AUTO, text = name and ("Your build's (%s)"):format(name) or "Your build's" } }
	if not data then return out end
	local named = {}
	for key in pairs(data.spells) do
		local text = Name(Known(data, key))
		if text then named[#named + 1] = { value = key, text = text } end
	end
	table.sort(named, ByName)
	for _, one in ipairs(named) do out[#out + 1] = one end
	return out
end

---------------------------------------------------------------------------
-- The mark
---------------------------------------------------------------------------

local Mark = {}
Mark.__index = Mark

local function Glow(texture, from, to)
	local c = Theme.light
	Shy.Gradient(texture, "HORIZONTAL", c[1], c[2], c[3], from, c[1], c[2], c[3], to)
end

function Mark:Tint()
	local c = Theme.light
	if self.tinted == c and self.r == c[1] and self.g == c[2] and self.b == c[3] then return end
	self.tinted, self.r, self.g, self.b = c, c[1], c[2], c[3]
	Glow(self.glowLeft, 0, M.lit)
	Glow(self.glowRight, M.lit, 0)
end

function Mark:Refresh()
	local frame = self.frame
	local now = self.gate and Cost.On() and Cost.Now(self.power) or nil
	local wide = self.wide
	if not (now and wide and wide > 0) then
		if self.shown then
			self.shown = false
			frame:Hide()
		end
		return
	end
	local per = Shy.Per(frame)
	if now.share ~= self.share or wide ~= self.laid or per ~= self.per then
		local line = UI.Px(M.line, per, 1)
		local at = max(0, min(UI.Px(now.share * wide, per), wide - line * 2))
		self.line:SetPoint("TOPLEFT", frame, "TOPLEFT", at, 0)
		self.line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", at, 0)
		if per ~= self.per or not self.share then
			self.line:SetWidth(line)
			self.shade:SetWidth(line)
		end
		self.share, self.laid, self.per, self.at = now.share, wide, per, at
	end
	local lit = now.afford == true
	if lit ~= self.lit then
		self.lit = lit
		self.glowLeft:SetShown(lit)
		self.glowRight:SetShown(lit)
	end
	if not self.shown then
		self.shown = true
		frame:Show()
	end
end

function Mark:SetShown(on)
	if issecretvalue(on) then return end
	on = on and true or false
	if on == self.gate then return end
	self.gate = on
	self:Refresh()
end

function Mark:Fit(wide, high)
	if issecretvalue(wide) or wide == nil then return end
	self.fitted = true
	if wide == self.wide then return end
	self.wide, self.high = wide, high
	self:Refresh()
end

local Sized = Shy.Clocked("cost: a bar sized", function(frame, wide, high)
	local mark = frame.mark
	if mark.fitted or issecretvalue(wide) or wide == nil or wide == mark.wide then return end
	mark.wide, mark.high = wide, high
	mark:Refresh()
end)

function Cost.Mark(parent, opts)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetAllPoints(parent)
	frame:SetClipsChildren(true)   -- the light stays on the bar
	frame:Hide()
	local mark = setmetatable({ frame = frame, power = opts and opts.power, gate = true, shown = false, lit = false }, Mark)
	frame.mark = mark

	local line = frame:CreateTexture(nil, "OVERLAY", nil, 2)
	line:SetColorTexture(M.ink[1], M.ink[2], M.ink[3], M.ink[4])
	local shade = frame:CreateTexture(nil, "OVERLAY", nil, 2)
	shade:SetColorTexture(M.shade[1], M.shade[2], M.shade[3], M.shade[4])
	shade:SetPoint("TOPLEFT", line, "TOPRIGHT", 0, 0)
	shade:SetPoint("BOTTOMLEFT", line, "BOTTOMRIGHT", 0, 0)
	-- The light, fading out to each side of the line.
	local left = frame:CreateTexture(nil, "OVERLAY", nil, 1)
	left:SetTexture(SOLID)
	left:SetBlendMode("ADD")
	left:SetPoint("TOPRIGHT", line, "TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMRIGHT", line, "BOTTOMLEFT", 0, 0)
	left:SetWidth(M.glow)
	left:Hide()
	local right = frame:CreateTexture(nil, "OVERLAY", nil, 1)
	right:SetTexture(SOLID)
	right:SetBlendMode("ADD")
	right:SetPoint("TOPLEFT", line, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMLEFT", line, "BOTTOMRIGHT", 0, 0)
	right:SetWidth(M.glow)
	right:Hide()
	mark.line, mark.shade, mark.glowLeft, mark.glowRight = line, shade, left, right
	mark:Tint()

	local wide, high = parent:GetSize()
	if not issecretvalue(wide) and wide ~= nil then mark.wide, mark.high = wide, high end
	frame:SetScript("OnSizeChanged", Sized)
	marks[#marks + 1] = mark
	Heard()
	mark:Refresh()
	return mark
end

---------------------------------------------------------------------------
-- What changes it
---------------------------------------------------------------------------

local Changed = Shy.Clocked("cost: read", Tell)

local function Forget()
	wipe(known)
	Changed()
end

-- Runs on SPELL_UPDATE_USABLE. Just after a cast everything is read, because the cost itself may have changed.
local Usable = Shy.Clocked("cost: can you afford it", function()
	if not Cost.On() then return end
	if GetTime() - cast < RECAST then return Tell() end
	for _, s in pairs(states) do
		if s.share and Afford(s.spell) ~= s.afford then return Tell() end
	end
end)

-- Out of combat the event comes many times a second while your power refills, so Usable runs at most every SOON seconds
-- there. In combat and just after your casts it runs at once.
local asking = { SOON = 0.3, at = -1, waiting = false }
function asking.Later()
	asking.waiting, asking.at = false, GetTime()
	Usable()
end
function asking.Heard()
	local now = GetTime()
	if InCombatLockdown() or now - cast < RECAST then
		asking.at = now
		Usable()
	elseif not asking.waiting then
		local wait = asking.at + asking.SOON - now
		if wait <= 0 then
			asking.at = now
			Usable()
		else
			asking.waiting = true
			C_Timer.After(wait, asking.Later)
		end
	end
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", function(_, event)
	if event == "SPELL_UPDATE_USABLE" then
		asking.Heard()
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		cast = GetTime()
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		for _, mark in ipairs(marks) do mark:Refresh() end
	else
		Changed()
	end
end)
Shy.Entered(events)

-- Registers the frequent events. Called once there's a mark, or something asked for a cost.
local heard = false
function Heard()
	if heard then return end
	heard = true
	events:RegisterEvent("SPELL_UPDATE_USABLE")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
end

Shy:On("SHY_SPELLS", Forget)
Shy:On("SHY_BUILD", Changed)
Shy:On("SHY_COST", function()
	for _, mark in ipairs(marks) do mark:Refresh() end
end)
Shy:On("SHY_THEME", function()
	for _, mark in ipairs(marks) do mark:Tint() end
end)

if Shy.Memory then
	Shy.Memory.Cache("cost: ranks you know", function() wipe(known) end, function()
		local n = 0
		for _, have in pairs(known) do
			for _ in pairs(have) do n = n + 1 end
		end
		return n
	end)
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- Whether one of our power bars can show the mark.
local function Drawn()
	return Shy.Console.Present() or Shy.addons.Frames ~= nil
end

Shy.core:Settings({
	{ section = "Can I afford it", shown = Drawn },
	{ id = "costMark", label = "Cost mark", words = "afford cost rage energy mana power bar ability line enough", shown = Drawn,
		default = true, get = Cost.On, set = Cost.SetOn,
		desc = "A fine line on your power bar marks what your main ability costs. It lights up when you can afford it." },
	{ id = "costSpell", label = "Marked ability", words = "afford cost spell finisher heal pick", sub = true, dropdown = true,
		shown = Drawn, default = AUTO, items = function() return Cost.Choices() end,
		enabled = function() return Cost.On(), "Switch Cost mark on first." end,
		get = function() return Cost.Picked() end, set = function(v) Cost.Pick(v) end,
		desc = function()
			if UnitClassBase("player") == "DRUID" then
				return "Which ability the line marks in the form you're in now. Until you pick one, it goes by your build."
			end
			return "Which ability the line marks. Until you pick one, it goes by your build."
		end },
	-- This one belongs to Regen.lua.
	{ id = "regenSpark", label = "Five-second spark", words = "mana regen spirit rule 5 second fsr tick", default = true,
		shown = function() return Drawn() and Shy.Regen ~= nil and Shy.Regen.Has() end,
		get = function() return Shy.Regen ~= nil and Shy.Regen.On() end,
		set = function(on) if Shy.Regen then Shy.Regen.SetOn(on) end end,
		desc = "After a spell costs you mana, a spark crosses your mana bar until spirit gives mana back again." },
})
