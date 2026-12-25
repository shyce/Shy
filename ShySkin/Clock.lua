-- The tooltip on the minimap's clock and calendar buttons: your time, realm time, today's events and the weekly reset.
-- It replaces the game's tooltips while the minimap is restyled.

local ADDON, ns = ...

local Clock = {}
ns.Clock = Clock

local K = {
	day = 86400,
	hour = 3600,
	week = 7 * 86400,
	tick = 1,           -- seconds between checks for a new minute
}

-- The calendar's event types we show, and their icons.
local KINDS = { HOLIDAY = "star", PLAYER = "note", GUILD_EVENT = "note", GUILD_ANNOUNCEMENT = "note", COMMUNITY_EVENT = "note" }

local standing = false   -- the minimap is restyled
local clock = false      -- Blizzard_TimeManager has loaded
local over               -- the button the mouse is on
local ticker
local shown              -- the "HH:MM" the tooltip was built for
local asked = false      -- C_Calendar.OpenCalendar was called

-- Returns "2 d 5 h", "5 h 12 min" or "12 min".
local function Span(s)
	local d, h, m = math.floor(s / K.day), math.floor(s % K.day / K.hour), math.floor(s % K.hour / 60)
	if d > 0 then return d .. " d " .. h .. " h" end
	if h > 0 then return h .. " h " .. m .. " min" end
	return math.max(m, 1) .. " min"
end

local function DaysTo(from, to)
	local a = time({ year = from.year, month = from.month, day = from.monthDay, hour = 12 })
	local b = time({ year = to.year, month = to.month, day = to.monthDay, hour = 12 })
	return math.floor((b - a) / K.day + 0.5)
end

-- Adds the weekday if it's a different day there.
local function RealmTime(realm, now)
	local at = GameTime_GetGameTime(true)
	if realm.monthDay ~= now.day then return CALENDAR_WEEKDAY_NAMES[realm.weekday] .. " " .. at end
	return at
end

-- Returns when a holiday ends, or when any other event starts.
local function When(e, realm)
	if e.calendarType ~= "HOLIDAY" then return GameTime_GetFormattedTime(e.startTime.hour, e.startTime.minute, true) end
	if e.sequenceType == "END" then return "Last day" end
	if e.dontDisplayEnd then return nil end
	local ends = e.endTime
	local days = DaysTo(realm, ends)
	if days < 1 then return "Ends today" end
	if days < 7 then return "Until " .. CALENDAR_WEEKDAY_NAMES[ends.weekday] end
	return "Until " .. CALENDAR_FULLDATE_MONTH_NAMES[ends.month] .. " " .. ends.monthDay
end

-- Adds a row for each of today's events (by realm time), and one for your pending invites.
local function Today(realm, rows)
	local month = C_Calendar.GetMonthInfo(0)
	local offset = (realm.year - month.year) * 12 + realm.month - month.month
	for i = 1, C_Calendar.GetNumDayEvents(offset, realm.monthDay) do
		local e = C_Calendar.GetDayEvent(offset, realm.monthDay, i)
		local kind = e and not issecretvalue(e) and e.calendarType
		local glyph = kind and not issecretvalue(kind) and KINDS[kind]
		if glyph and not issecretvalue(e.title) then
			rows[#rows + 1] = { glyph = glyph, text = e.title, right = When(e, realm) }
		end
	end
	local invites = C_Calendar.GetNumPendingInvites()
	if invites > 0 then
		rows[#rows + 1] = { glyph = "mail", text = invites == 1 and "An invite to answer" or invites .. " invites to answer", lit = true }
	end
end

-- Returns the tooltip as a table for Shy.Hover.Show.
function Clock.Card()
	local now, realm = date("*t"), C_DateAndTime.GetCurrentCalendarTime()
	local times = {
		{ glyph = "clock", text = "Your time", right = GameTime_GetLocalTime(true) },
		{ glyph = "zone", text = "Realm time", right = RealmTime(realm, now) },
	}
	if clock and TimeManager_IsAlarmFiring() then
		local says = (GetCVar("timeMgrAlarmMessage") or ""):match("^%s*(.-)%s*$")
		table.insert(times, 1, { glyph = "clock", text = says ~= "" and says or "Your alarm", lit = true })
	end
	local sections = { { rows = times } }
	local today = {}
	Today(realm, today)
	if #today > 0 then sections[#sections + 1] = { title = "Today", rows = today } end
	-- The bar fills up as the week passes.
	local reset = C_DateAndTime.GetSecondsUntilWeeklyReset()
	if reset > 0 and reset <= K.week then
		sections[#sections + 1] = { rows = { { glyph = "dungeon", text = "Weekly reset", right = "In " .. Span(reset) } },
			bar = { have = 1 - reset / K.week } }
	end
	return {
		title = CALENDAR_WEEKDAY_NAMES[now.wday] .. ", " .. CALENDAR_FULLDATE_MONTH_NAMES[now.month] .. " " .. now.day,
		sections = sections,
	}
end

local function Show()
	if not asked then
		asked = true
		C_Calendar.OpenCalendar()   -- loads the month's events. Despite its name, it doesn't open the calendar
	end
	shown = date("%H:%M")
	Shy.Hover.Show(over, Clock.Card(), { side = "LEFT", outside = Shy.HUD.HousingOf(MinimapCluster) or MinimapCluster, keep = false })
end

-- Hides the game's tooltip. Changing its owner stops the game from updating it for the calendar button.
local function LetGo()
	GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
	GameTooltip:Hide()
end

local Tick = Shy.Clocked("skin: the clock's card, a minute on", function()
	if over and date("%H:%M") ~= shown then Show() end
end)

local function Enter(button)
	if not standing then return end
	over = button
	LetGo()
	Show()
	ticker = ticker or C_Timer.NewTicker(K.tick, Tick)
end

local function Leave(button)
	if over ~= button then return end
	over = nil
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
	Shy.Hover.Hide(button)
end

-- Minimap.lua calls this when the minimap is restyled or restored.
function Clock.Stand(on)
	standing = on
	if not on and over then Leave(over) end
end

-- For tests.
function Clock.Over()
	return over
end

local function Hook(button)
	button:HookScript("OnEnter", Enter)
	button:HookScript("OnLeave", Leave)
end

Hook(GameTimeFrame)
EventUtil.ContinueOnAddOnLoaded("Blizzard_TimeManager", function()
	clock = true
	Hook(TimeManagerClockButton)
	-- The clock shows its tooltip again every second.
	hooksecurefunc("TimeManagerClockButton_UpdateTooltip", function()
		if over == TimeManagerClockButton then LetGo() end
	end)
end)

local events = CreateFrame("Frame")
events:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
events:RegisterEvent("CALENDAR_UPDATE_PENDING_INVITES")
events:SetScript("OnEvent", Shy.Clocked("ShySkin clock", function()
	if over then Show() end
end))
