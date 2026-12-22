-- What you gain, drawn like hit numbers: experience, reputation, looted coin, skill ups and honor.
-- Gains from a kill rise from the mob a moment after the killing blow. The rest show by your character.
-- Experience comes from PLAYER_XP_UPDATE. It's drawn only while the game's own XP text is off (Feed.OwnsXP),
-- so it never shows twice. It also tells us a mob died.
-- Coin is the rise in GetMoney when CHAT_MSG_MONEY says you looted. The rest is matched from the game's chat lines,
-- with patterns built from its global strings. Secret values are skipped.

local ADDON, ns = ...
local T, Stage, Where, Feed = ns.T, ns.Stage, ns.Where, ns.Feed
local UI = Shy.UI
local Secret = issecretvalue

local G = {}
ns.Gains = G

-- Each kind has its own color, never the accent. Reputation uses the palette's good and bad.
G.COLOR = {
	xp    = { 0.80, 0.62, 1.00 },
	coin  = { 1.00, 0.86, 0.36 },
	skill = { 0.52, 0.74, 1.00 },
	honor = { 1.00, 0.64, 0.28 },
}
-- These are drawn dimmer than experience.
G.LESSER = { rep = true, loss = true, coin = true, skill = true, honor = true }
G.KEY = { xp = "gainXP", rep = "gainRep", loss = "gainRep", coin = "gainCoin", skill = "gainSkill", honor = "gainHonor" }
G.AFTER = 0.3        -- seconds a kill's gains wait, so the killing blow shows first
local WORD = 0.74    -- a gain's word is this share of its color's brightness
local NEAR = 1       -- seconds within which a money rise and the loot line count as one

local function Word(color, word)
	return ("|cff%02x%02x%02x%s|r"):format(math.floor(color[1] * WORD * 255), math.floor(color[2] * WORD * 255),
		math.floor(color[3] * WORD * 255), word)
end

-- Draws a gain in a lane `wait` seconds from now. `name` is the faction or skill.
function G.Show(kind, amount, name, lane, wait)
	local color = kind == "rep" and UI.colors.good or kind == "loss" and UI.colors.bad or G.COLOR[kind]
	local text
	if kind == "xp" then
		text = "+" .. amount .. " " .. Word(color, XP)
	elseif kind == "rep" then
		text = "+" .. amount .. " " .. Word(color, name)
	elseif kind == "loss" then
		text = "-" .. amount .. " " .. Word(color, name)
	elseif kind == "coin" then
		text = "+" .. C_CurrencyInfo.GetCoinTextureString(amount)
	elseif kind == "skill" then
		text = Word(color, name) .. " " .. amount
	else
		text = "+" .. amount .. " " .. Word(color, HONOR)
	end
	local function Add()
		if T:IsOn() then Stage.Add(lane, G.LESSER[kind] and "note" or "gain", nil, color[1], color[2], color[3], "%s", text) end
	end
	if wait and wait > 0 and T.db.motion ~= "calm" then C_Timer.After(wait, Add) else Add() end
end

local function Gained(kind, amount, name)
	if not (T:IsOn() and T.db[G.KEY[kind]]) then return end
	local lane, pair = Where.Gain(kind ~= "skill")
	G.Show(kind, amount, name, lane, pair and G.AFTER or 0)
end

local xp, xpMax

local function Experience(quiet)
	local is, max = UnitXP("player"), UnitXPMax("player")
	-- While zoning the game can briefly report no XP. Keep the last reading.
	if Secret(is) or Secret(max) or type(is) ~= "number" or type(max) ~= "number" or max <= 0 then return end
	local was, wasMax = xp, xpMax
	xp, xpMax = is, max
	if quiet or not was then return end
	local gained = is - was
	-- Less than before means you leveled. Add what was left of the last level.
	-- More than a whole level is a bad reading, so it's dropped.
	if gained < 0 then gained = gained + wasMax end
	if gained <= 0 or gained > wasMax then return end
	-- XP right after a hit on a mob means that mob died.
	local _, pair = Where.Gain(true)
	if pair then Where.Slain(pair) end
	if Feed.OwnsXP() then Gained("xp", gained) end
end

local coin, looted, owed, owedAt

local function Coin()
	local is = GetMoney()
	if Secret(is) or type(is) ~= "number" then return end
	local more = coin and is - coin or 0
	coin = is
	if more <= 0 then return end
	local now = GetTime()
	if looted and now - looted <= NEAR then
		looted = nil
		Gained("coin", more)
	else
		owed, owedAt = more, now   -- may be loot the game hasn't announced yet. Sales and mail never are
	end
end

local function Looted()
	local now = GetTime()
	if owed and now - owedAt <= NEAR then
		Gained("coin", owed)
		owed = nil
	else
		looted = now
	end
end

-- Turns a global string's %s and %d into captures. It isn't anchored at the end, so a trailing bonus still matches.
local function Pattern(made)
	local p = made:gsub("%%%d+%$", "%%")                       -- positional args like %1$s, in other locales
	p = p:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
	p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. p
end

local lines   -- event -> { { pattern, kind }, ... }

-- Returns the amount (the captured number) and the name (the first capture that isn't a number).
local function Read(text, pattern)
	local a, b, c, d = text:match(pattern)
	if not a then return nil end
	local amount, name
	for _, part in ipairs({ a, b, c, d }) do
		if part:match("^%d+$") then amount = tonumber(part) elseif not name then name = part end
	end
	return amount, name
end

-- A faction that's only a header with no standing of its own, like a whole side. Its cities gain with it.
local function Unseen(name)
	for i = 1, C_Reputation.GetNumFactions() do
		local faction = C_Reputation.GetFactionDataByIndex(i)
		if faction and faction.name == name then return faction.isHeader and not faction.isHeaderWithRep end
	end
	return false
end

local function Line(event, text)
	if Secret(text) or type(text) ~= "string" then return end
	for _, line in ipairs(lines[event]) do
		local amount, name = Read(text, line[1])
		if amount then
			if amount > 0 and not (name and G.KEY[line[2]] == "gainRep" and Unseen(name)) then Gained(line[2], amount, name) end
			return
		end
	end
end

function G.Start()
	lines = {
		CHAT_MSG_COMBAT_FACTION_CHANGE = {
			{ Pattern(FACTION_STANDING_INCREASED), "rep" },
			{ Pattern(FACTION_STANDING_DECREASED), "loss" },
		},
		CHAT_MSG_SKILL = { { Pattern(SKILL_RANK_UP), "skill" } },
		CHAT_MSG_COMBAT_HONOR_GAIN = {
			{ Pattern(COMBATLOG_HONORGAIN), "honor" },
			{ Pattern(COMBATLOG_HONORGAIN_NO_RANK), "honor" },
			{ Pattern(COMBATLOG_HONORAWARD), "honor" },
		},
	}
	local events = CreateFrame("Frame")
	for event in pairs(lines) do events:RegisterEvent(event) end
	for _, event in ipairs({ "PLAYER_XP_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "CHAT_MSG_MONEY" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event, text)
		if lines[event] then
			Line(event, text)
		elseif event == "PLAYER_XP_UPDATE" then
			Experience()
		elseif event == "PLAYER_MONEY" then
			Coin()
		elseif event == "CHAT_MSG_MONEY" then
			Looted()
		else
			Experience(true)   -- a new zone: read the current XP without showing it
			coin = nil
			Coin()
		end
	end)
	Experience(true)
	Coin()
	Where.Sample(Where.You().gain, "BOTTOM", "+120 " .. XP, G.COLOR.xp)
end
