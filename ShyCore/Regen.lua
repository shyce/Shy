-- Shy.Regen: the five second rule. After you spend mana on a spell, spirit restores none for five seconds. A spark
-- moves across your mana bars to show it.
--
--   Shy.Regen.Since()             -> seconds since the spell, or nil when the rule isn't running
--   Shy.Regen.Spark(parent, opts) -> a spark, or nil if your class has no mana. parent: a frame of ours exactly over
--                                 the bar's fill. It hides itself when your mana is full or secret, and when the
--                                 bar isn't showing mana.
--       opts.mana()      whether the bar shows mana now. Without it, whether mana is your main power.
--       spark:SetShown(on)  shows or hides it for your own reasons
--       spark:Fit(w, h)  sets the bar's size, instead of reading it from the parent
--       spark.frame      its frame, a child of parent. Raise its frame level if the bar has text.
--   Shy.Regen.On() / Shy.Regen.SetOn(on)   the "Five-second spark" setting (db.regen; its row is in Cost.lua)
--   Shy.Regen.Has()               whether your class has mana
-- Bus SHY_REGEN (running): true when the rule starts, false when it ends or your mana is full.
--
-- The game doesn't say which casts cost mana, so a cast counts if your mana drops within SPENT seconds after it.

local Shy = Shy

local Regen = {}
Shy.Regen = Regen

local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local RULE = 5        -- seconds
local SPENT = 0.5     -- seconds
local LATE = 0.05     -- a timer may fire this many seconds early
local WIDE = 20       -- the spark's width. Its height is twice the bar's.
local ALPHA = 0.6
local MANA = Enum.PowerType.Mana
local NONE = { WARRIOR = true, ROGUE = true }   -- classes with no mana

local sparks = {}
local running = false
local start, cast = 0, 0   -- when the rule started; your last cast, 0 once it has started the rule
local last                 -- your mana at the last event
local away = false         -- your mana is secret
local driver = CreateFrame("Frame")
driver:Hide()
local Watch

function Regen.Since()
	Watch()
	if not running then return nil end
	local since = GetTime() - start
	if since >= RULE then return nil end
	return since
end

---------------------------------------------------------------------------
-- The sparks
---------------------------------------------------------------------------

local Spark = {}
Spark.__index = Spark

-- up: the spark should show. sight: its bar is visible. fitted: Fit gave the size. wide, high: the bar's size.
local function Mana(spark)
	local says = spark.mana
	if says then return says() and true or false end
	local kind = UnitPowerType("player")
	return not issecretvalue(kind) and kind == MANA
end

local function Move(spark, since)
	spark.art:SetPoint("CENTER", spark.frame, "LEFT", since / RULE * (spark.wide - 1), 0)
end

-- Runs the OnUpdate only while a spark can be seen.
local function Drive()
	local any = false
	for _, spark in ipairs(sparks) do
		if spark.up and spark.sight then any = true end
	end
	-- Not SetShown: this frame has a script, so it must never be shown with a value that could be secret.
	if any then driver:Show() else driver:Hide() end
end

function Regen.On()
	local db = Shy.core.db
	return not db or db.regen ~= false
end

local function Show(spark)
	local up = running and not away and spark.wide ~= nil and Regen.On() and Mana(spark)
	if up == spark.up then return end
	spark.up = up
	if up then Move(spark, math.min(RULE, GetTime() - start)) end
	spark.art:SetShown(up)
end

local function ShowAll()
	for _, spark in ipairs(sparks) do Show(spark) end
	Drive()
end

function Regen.SetOn(on)
	Shy.core.db.regen = on and true or false
	ShowAll()
end

driver:SetScript("OnUpdate", Shy.Clocked("regen: the spark", function()
	local since = GetTime() - start
	if since > RULE then since = RULE end
	for _, spark in ipairs(sparks) do
		if spark.up and spark.sight then Move(spark, since) end
	end
end))

local function Size(spark, wide, high)
	if issecretvalue(wide) or issecretvalue(high) or wide == nil or high == nil then return end
	if wide == spark.wide and high == spark.high then return end
	spark.wide, spark.high = wide, high
	spark.art:SetSize(WIDE, high * 2)
	Show(spark)
	Drive()
end

function Spark:SetShown(on)
	if issecretvalue(on) then return end
	if on then self.frame:Show() else self.frame:Hide() end
end

function Spark:Fit(wide, high)
	self.fitted = true
	Size(self, wide, high)
end

local Sized = Shy.Clocked("regen: a bar sized", function(frame, wide, high)
	if not frame.spark.fitted then Size(frame.spark, wide, high) end
end)

local function Sighted(frame)
	frame.spark.sight = true
	Show(frame.spark)
	Drive()
end
local function Unsighted(frame)
	frame.spark.sight = false
	Drive()
end

function Regen.Has()
	return not NONE[UnitClassBase("player")]
end

function Regen.Spark(parent, opts)
	if NONE[UnitClassBase("player")] then return nil end
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetAllPoints(parent)
	local art = frame:CreateTexture(nil, "OVERLAY")
	art:SetTexture(SPARK)
	art:SetVertexColor(1, 1, 1, ALPHA)
	art:SetBlendMode("ADD")
	art:SetPoint("CENTER", frame, "LEFT", 0, 0)
	art:Hide()
	local spark = setmetatable({ frame = frame, art = art, mana = opts and opts.mana, up = false, sight = false }, Spark)
	frame.spark = spark
	sparks[#sparks + 1] = spark
	Size(spark, parent:GetSize())
	frame:SetScript("OnSizeChanged", Sized)
	frame:SetScript("OnShow", Sighted)
	frame:SetScript("OnHide", Unsighted)
	Watch()
	if frame:IsVisible() then Sighted(frame) end
	return spark
end

---------------------------------------------------------------------------
-- The rule
---------------------------------------------------------------------------

local function End()
	if not running then return end
	running = false
	ShowAll()
	Shy:Fire("SHY_REGEN", false)
end

-- Each cast starts a timer, so this one may be from before the latest.
local Over = Shy.Clocked("regen: five seconds on", function()
	if running and GetTime() - start >= RULE - LATE then End() end
end)

local function Begin(at)
	start, running = at, true
	ShowAll()
	C_Timer.After(RULE - (GetTime() - at), Over)
	Shy:Fire("SHY_REGEN", true)
end

local Heard = Shy.Clocked("regen: your mana", function(_, event, _, kind)
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		cast = GetTime()
		return
	elseif event == "UNIT_DISPLAYPOWER" then
		ShowAll()
		return
	end
	-- Rage and energy change far more often than mana.
	if event ~= "UNIT_MAXPOWER" and not issecretvalue(kind) and kind ~= nil and kind ~= "MANA" then return end
	local mana, most = UnitPower("player", MANA), UnitPowerMax("player", MANA)
	if issecretvalue(mana) or issecretvalue(most) or mana == nil or most == nil then
		if not away then
			away = true
			ShowAll()
		end
		return
	end
	local back = away
	away = false
	if last ~= nil and mana < last and GetTime() - cast < SPENT then
		local at = cast
		cast, last = 0, mana
		Begin(at)
		return
	end
	last = mana
	if running and mana >= most then
		End()
	elseif back then
		ShowAll()
	end
end)

-- Starts listening, on the first call of Since or Spark.
local watch
function Watch()
	if watch or NONE[UnitClassBase("player")] then return end
	watch = CreateFrame("Frame")
	watch:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	watch:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
	watch:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
	watch:RegisterUnitEvent("UNIT_MAXPOWER", "player")
	watch:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
	watch:SetScript("OnEvent", Heard)
	local mana = UnitPower("player", MANA)
	if not issecretvalue(mana) and mana ~= nil then last = mana end
end
