-- Avoids doing the same thing twice when another popular quest addon is on too. Whatever that addon has switched on,
-- ShyQuest leaves to it. We only read its public API and settings, and never change them.
--
--   Y.To(what, ...)   true while the other addon does `what`:
--     "tooltips"            quest lines on the game's tooltips
--     "drops"               drop chances in those lines
--     "map", kind, mini     pins of `kind` ("pickup", "turnin", "goal", "party") on the world map, or on the minimap
--                           with `mini`. Always false for the world map while ShyMaps draws it, which covers its pins
--     "plates", unit        an icon on this unit's nameplate
--     "giver"               accepting or turning in at quest givers
--     "tracker"             the other addon's quest tracker
--     "announce", kind      the party chat line for T.db.party.tell[kind]

local ADDON, ns = ...
local T = ns.T

local Y = {}
ns.Yield = Y

local OTHER = "Questie"         -- its folder, and its global table
local SHUT_UP = "questieShutUp" -- its setting that turns off all its party lines

local EVERY = 2              -- seconds between checks of its settings

-- Our kinds to the names of its settings.
local ANNOUNCE = { objectives = "questAnnounceObjectives", accepted = "questAnnounceAccepted",
	handedIn = "questAnnounceCompleted", abandoned = "questAnnounceAbandoned" }
local KINDS = { pickup = "enableAvailable", turnin = "enableTurnins", goal = "enableObjectives", party = "showPartyQuestObjectives" }

-- Its settings, or nil until it has finished loading.
local function Profile()
	if not C_AddOns.IsAddOnLoaded(OTHER) then return nil end
	local other = _G[OTHER]
	if type(other) ~= "table" or type(other.db) ~= "table" then return nil end
	local api = other.API
	if type(api) ~= "table" or api.isReady ~= true then return nil end
	if type(other.IsEnabled) == "function" and not other:IsEnabled() then return nil end
	local profile = other.db.profile
	return type(profile) == "table" and profile or nil
end

local function On(value)
	return value == true
end

local function Plated(profile, unit)
	if not On(profile.nameplateEnabled) or IsInInstance() then return false end
	if type(unit) ~= "string" or issecretvalue(unit) then return false end
	local guid = UnitGUID(unit)
	if type(guid) ~= "string" or issecretvalue(guid) then return false end
	local ask = _G[OTHER].API.GetQuestObjectiveIconForUnit
	if type(ask) ~= "function" then return false end
	local ok, icon = pcall(ask, guid)
	return ok and icon ~= nil
end

local function Says(profile, kind)
	if On(profile[SHUT_UP]) then return false end
	-- It always announces an item that starts a quest, to the party or just to you.
	if kind == "starts" then return true end
	local channel = profile.questAnnounceChannel
	local key = ANNOUNCE[kind]
	return key ~= nil and On(profile[key]) and (channel == "party" or channel == "both")
end

function Y.To(what, a, b)
	local profile = Profile()
	if not profile then return false end
	if what == "tooltips" then
		return On(profile.enableTooltips)
	elseif what == "drops" then
		return On(profile.enableTooltips) and On(profile.enableTooltipDroprates)
	elseif what == "map" then
		if not On(profile.enabled) or not On(profile[KINDS[a] or ""]) then return false end
		if a == "party" and not On(profile.enableObjectives) then return false end
		if b then return On(profile.enableMiniMapIcons) end
		local maps = Shy.addons.Maps
		if maps and maps.IsOn and maps:IsOn() then return false end
		return On(profile.enableMapIcons)
	elseif what == "plates" then
		return Plated(profile, a)
	elseif what == "giver" then
		local accept = profile.autoAccept
		return On(profile.autocomplete) or (type(accept) == "table" and On(accept.enabled))
	elseif what == "tracker" then
		return On(profile.trackerEnabled)
	elseif what == "announce" then
		return Says(profile, a)
	end
	return false
end

-- All the answers in one number, one bit each. When it changes, ShyQuest applies its settings again.
local ASKED = { "tooltips", "drops", "giver", "tracker" }
local function Signature()
	local bits, bit = 0, 1
	for _, ask in ipairs(ASKED) do
		if Y.To(ask) then bits = bits + bit end
		bit = bit * 2
	end
	for kind in pairs(KINDS) do
		if Y.To("map", kind) then bits = bits + bit end
		if Y.To("map", kind, true) then bits = bits + bit * 2 end
		bit = bit * 4
	end
	return bits
end

local was
local function Look()
	local now = Signature()
	if was ~= nil and now ~= was then ns.Apply() end
	was = now
end
Look = Shy.Clocked("yield: the other quest addon's settings looked at", Look)

Shy:On("SHY_LOGIN", function()
	if not C_AddOns.IsAddOnLoaded(OTHER) then return end
	local other = _G[OTHER]
	local api = type(other) == "table" and other.API
	if type(api) == "table" and type(api.RegisterOnReady) == "function" then
		pcall(api.RegisterOnReady, function() C_Timer.After(0, Look) end)
	end
	Look()
	C_Timer.NewTicker(EVERY, Look)
	Shy:On("SHY_MAPS", Look)
end)
