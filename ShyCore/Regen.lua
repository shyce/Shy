-- Shy.Regen: the five second rule. After a spell that cost you mana, none comes back from spirit for five seconds.
-- A spark crosses your mana bar for as long. One reading and one drawing for every bar of the family.
--
--   Shy.Regen.Since()             -> seconds since that cast while the rule runs (under five, your mana not full),
--                                 else nil. The first call starts the listening (so does a spark)
--   Shy.Regen.Spark(parent, opts) -> the spark on a mana bar, or nil for a class with no mana. parent: a frame of
--                                 ours over the bar's fill, end to end. The spark goes left to right over the five
--                                 seconds, and is away while your mana is full or kept from addons, and while the
--                                 bar isn't showing mana.
--       opts.mana()      whether the bar shows mana now (your power is mana, unless told: a druid's own mana bar)
--       spark:SetShown(on)  the owner's own gate
--       spark:Fit(w, h)  the bar's size from the owner's plan, where it would rather not be measured
--       spark.frame      its frame, a child of parent (give it a frame level where words stand over the bar)
--   Shy.Regen.On() / Shy.Regen.SetOn(on)   the Five-second spark setting (the core's db.regen; its row is Cost.lua's)
--   Shy.Regen.Has()               whether your class has mana at all
-- Bus SHY_REGEN (running): true as the rule starts, false as it ends or your mana fills.
--
-- A cast started the rule if your mana fell within half a second of it. Nothing runs each frame but while the rule
-- runs and a spark is up in sight.

local Shy = Shy

local Regen = {}
Shy.Regen = Regen

local SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local RULE = 5        -- seconds
local SPENT = 0.5     -- a mana drop this soon after a cast was its cost
local LATE = 0.05     -- a timer may come this much early
local WIDE = 20       -- the spark's width; it is twice the bar's height
local ALPHA = 0.6
local MANA = Enum.PowerType.Mana
local NONE = { WARRIOR = true, ROGUE = true }   -- classes with no mana

local sparks = {}
local running = false
local start, cast = 0, 0   -- when the rule's cast was; a cast whose cost hasn't shown yet
local last                 -- your mana as last read
local away = false         -- your mana is kept from addons: no spark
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

-- Whether its bar shows mana now.
local function Mana(spark)
	local says = spark.mana
	if says then return says() and true or false end
	local kind = UnitPowerType("player")
	return not issecretvalue(kind) and kind == MANA
end

local function Move(spark, since)
	spark.art:SetPoint("CENTER", spark.frame, "LEFT", since / RULE * (spark.wide - 1), 0)
end

-- The clock runs while a spark is up on a bar in sight.
local function Drive()
	local any = false
	for _, spark in ipairs(sparks) do
		if spark.up and spark.sight then any = true end
	end
	-- (A plain flag of ours, never one of the game's answers. Shown by hand so it stays that way.)
	if any then driver:Show() else driver:Hide() end
end

function Regen.On()
	local db = Shy.core.db
	return not db or db.regen ~= false
end

-- Up while the rule runs on a bar of mana.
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

-- (A frame hears these as its bar comes into sight and leaves it.)
local function Sighted(frame)
	frame.spark.sight = true
	Show(frame.spark)
	Drive()
end
local function Unsighted(frame)
	frame.spark.sight = false
	Drive()
end

-- Whether your class has mana at all.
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

-- Five seconds on: over, unless a later cast began it again.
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
	-- (Rage and energy move far more often than mana.)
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

-- Listened for once something asks.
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
