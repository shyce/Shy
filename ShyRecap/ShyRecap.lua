-- ShyRecap: a death recap that stays after you release. Settings, text helpers and the death history.
-- Settings are in ShyRecapDB (per profile). Deaths are in ShyRecapCharDB (per character, the last 20).
--
-- API, as Shy.addons.Recap:
--   :IsOn()                   true while deaths are recorded
--   :Latest()                 the newest death record or nil (fields in Death.lua)
--   :ShareText(death, spot)   the chat line for a death. `spot` ("45, 62") defaults to where the death was.
--   :Open()                   shows the last death's line. Returns false when there is none.
--   :Test()                   shows a sample death

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyRecap\\Media\\"
local UI = Shy.UI
local C = UI.colors

local T = Shy:NewAddon(ADDON, {
	suffix = "Recap",
	category = "combat",
	rest = { on = false },   -- off without a reload, so no line comes up when you die
	icon = MEDIA .. "ShyRecap",
	smallIcon = MEDIA .. "ShyRecapSmall",
	savedVariables = "ShyRecapDB",
	share = { settings = "creatures on stay" },   -- what a setup code carries
	defaults = {
		on = true,
		stay = "closed",     -- "closed" (until closed) | "alive" (until alive again)
		creatures = true,
	},
})
ns.T = T

ns.KEEP = 20   -- deaths kept per character

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

function ns.Apply()
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
	Shy:Fire("SHY_SWITCH", "shyrecap")   -- so its Edit Mode switch follows the setting
end

-- "just now", "12 min ago", "1 h 20 min ago", "7 h ago", "3 days ago"
function ns.Ago(at, now)
	local seconds = math.max(0, (now or time()) - at)
	if seconds < 60 then return "just now" end
	local minutes = math.floor(seconds / 60)
	if minutes < 60 then return minutes .. " min ago" end
	local hours = math.floor(minutes / 60)
	if hours < 24 then
		local rest = minutes % 60
		if hours < 6 and rest > 0 then return ("%d h %d min ago"):format(hours, rest) end
		return hours .. " h ago"
	end
	local days = math.floor(hours / 24)
	return days == 1 and "1 day ago" or days .. " days ago"
end

-- "8:45 pm", or "20:45" with the 24-hour clock setting.
function ns.Clock(at)
	if GetCVarBool("timeMgrUseMilitaryTime") then return date("%H:%M", at) end
	local hour = tonumber(date("%H", at))
	return ("%d:%s %s"):format((hour - 1) % 12 + 1, date("%M", at), hour < 12 and "am" or "pm")
end

function ns.Day(at)
	return date("%Y%m%d", at)
end

-- "2nd", "3rd", "11th"
function ns.Nth(n)
	local tens, ones = n % 100, n % 10
	if tens >= 11 and tens <= 13 then return n .. "th" end
	return n .. (ones == 1 and "st" or ones == 2 and "nd" or ones == 3 and "rd" or "th")
end

-- Environmental deaths: { headline, chat text }.
local WORLD = {
	FALLING = { "You fell to your death", "Fell to my death" },
	DROWNING = { "You drowned", "Drowned" },
	FATIGUE = { "You died of fatigue", "Died of fatigue" },
	FIRE = { "You burned to death", "Burned to death" },
	LAVA = { "You died in lava", "Died in lava" },
	SLIME = { "You died in slime", "Died in slime" },
}

local classColors = {}
function ns.NameColor(a)
	if a.class then
		local c = classColors[a.class]
		if c == nil then
			local color = Shy.ClassColor(a.class)
			c = color and { color.r, color.g, color.b } or false
			classColors[a.class] = c
		end
		if c then return c end
	end
	if a.player == false then return C.bad end
	return C.text
end

local function Level(level)
	return level > 0 and tostring(level) or "??"   -- a skull-level unit is -1
end

-- "14 Orc Rogue", "Level 6 creature", or "" when only the name is known.
function ns.Describe(a)
	if a.player then
		local parts = {}
		if a.level then parts[#parts + 1] = Level(a.level) end
		if a.race then parts[#parts + 1] = a.race end
		if a.classText then parts[#parts + 1] = a.classText end
		return table.concat(parts, " ")
	elseif a.player == false then
		return a.level and ("Level %s creature"):format(Level(a.level)) or "A creature"
	end
	return ""
end

function ns.Killer(death)
	if death.killed then return death.who[1] end
end

-- Returns text, color, the count of other attackers, and the verb after a name (nil after a sentence).
function ns.Headline(death)
	local killer = ns.Killer(death)
	if killer then return killer.name, ns.NameColor(killer), #death.who - 1, "killed you" end
	local world = death.env and WORLD[death.env]
	return world and world[1] or "You died", C.text, 0, nil
end

function ns.Short(death)
	local killer = ns.Killer(death)
	if killer then return killer.name, ns.NameColor(killer) end
	local word = death.env and _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. death.env]
	return word or "Unknown", C.dim
end

function ns.Place(death)
	if death.sub and death.sub ~= "" then return death.sub, "at" end
	if death.zone and death.zone ~= "" then return death.zone, "in" end
end

-- Map, x, y as shares of the map, for a pin. Nil for an older record or inside a dungeon.
function ns.Where(death)
	if death.map and death.x and death.y then return death.map, death.x, death.y end
end

-- The order a shared death names attackers. Players first, highest level first, a skull above all.
-- Then the rest in the record's order (the killer, then by damage).
local TOLD = { players = 3, skull = 1000 }   -- most players named; the rank a skull-level player sorts at

local function Told(death)
	local order, at = {}, {}
	for i, a in ipairs(death.who) do
		order[i], at[a] = a, i
	end
	local function Rank(a)
		if not a.player then return -1 end
		local level = a.level or 0
		return level < 0 and TOLD.skull or level
	end
	table.sort(order, function(x, y)
		local rx, ry = Rank(x), Rank(y)
		if rx ~= ry then return rx > ry end
		return at[x] < at[y]
	end)
	return order
end

local function Named(a)
	local line = ns.Describe(a)
	return line ~= "" and (a.name .. " (" .. line .. ")") or a.name
end

-- `spot` ("45, 62") defaults to where the death was. Players come first, each with who they are. The rest are counted.
function ns.ShareText(death, spot)
	if not spot and death.x and death.y then spot = ("%.0f, %.0f"):format(death.x * 100, death.y * 100) end
	local killer = ns.Killer(death)
	local world = death.env and WORLD[death.env]
	local text = "Died"
	if killer then
		local who = Told(death)
		local names = { Named(who[1]) }
		for i = 2, #who do
			if not (who[i].player and #names < TOLD.players) then break end
			names[#names + 1] = Named(who[i])
		end
		local others = #who - #names
		if others == 1 then
			names[#names + 1] = who[#who].name
		elseif others > 1 then
			names[#names + 1] = others .. " others"
		end
		text = "Killed by " .. names[1]
		if #names == 2 then
			text = text .. " and " .. names[2]
		elseif #names > 2 then
			text = text .. ", " .. table.concat(names, ", ", 2, #names - 1) .. " and " .. names[#names]
		end
	elseif world then
		text = world[2]
	end
	local place, how = ns.Place(death)
	if place then text = text .. " " .. how .. " " .. place end
	if spot then text = text .. " (" .. spot .. ")" end
	return text .. ", " .. ns.Ago(death.at)
end

function ns.Share(death)
	if not death then return end
	local text = ns.ShareText(death)
	local map, x, y = ns.Where(death)
	local link = map and UI.PinLink(map, x, y)
	if link then text = text .. " " .. link end
	text = text .. " " .. UI.CHAT_TAG
	Shy.UI.ChatSay(text)
end

function ns.Latest()
	return ns.char.deaths[1]
end

function ns.Keep(death)
	local deaths = ns.char.deaths
	table.insert(deaths, 1, death)
	while #deaths > ns.KEEP do table.remove(deaths) end
end

-- Same killer: a player by GUID, a creature by name (every spawn has a different GUID).
local function KillerKey(death)
	local killer = ns.Killer(death)
	if not killer then return nil end
	return killer.player and killer.guid or killer.name
end

-- Returns { death, again, earlier }. `again` is the killer's kill count that day (nil for the first).
-- `earlier` is the day's previous deaths, newest first, two at most.
function ns.View(death)
	local day, key = ns.Day(death.at), KillerKey(death)
	local again, earlier = 1, {}
	for _, other in ipairs(ns.char.deaths) do
		if other ~= death and other.at <= death.at and ns.Day(other.at) == day then
			if #earlier < 2 then earlier[#earlier + 1] = other end
			if key and KillerKey(other) == key then again = again + 1 end
		end
	end
	return { death = death, again = again > 1 and again or nil, earlier = earlier }
end

-- With "creatures" off, only deaths to players show, and deaths with no named killer (it may be a player).
function ns.Wanted(death)
	if T.db.creatures then return true end
	if death.env then return false end
	local killer = ns.Killer(death)
	return not killer or killer.player ~= false
end

function T:Latest() return ns.Latest() end
function T:ShareText(death, spot) return ns.ShareText(death, spot) end
function T:Open() return ns.Open() end
function T:Test() ns.Test() end

function T:OnLoad()
	ShyRecapCharDB = ShyRecapCharDB or {}
	ns.char = ShyRecapCharDB
	if type(ns.char.deaths) ~= "table" then ns.char.deaths = {} end
end

function T:OnLogin()
	ns.Seen.Start()
	ns.Blows.Start()
	ns.SetupLine()
	ns.Death.Start()
end

T:Command("", "show your last death again", function(rest)
	if rest ~= "" or not ns.Open() then T:OpenOptions() end
end)
-- For debugging: a sample death, and the game's raw data for the last one. Not listed.
T:Command("test", nil, function() ns.Test() end)
T:Command("raw", nil, function()
	UI.ShowCopyBox("ShyRecap: raw data for your last death", ns.Death.RawText())
end)
