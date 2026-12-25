-- Shy.Lineup: sets up the game's cooldown manager for a leveling build. A "lineup" says which cooldowns go in which row
-- and in what order (Data/Lineups.lua, by class and build). It's saved as an extra layout among the game's cooldown
-- layouts. The game only reads those while the UI loads, so a new lineup shows after a reload. The manager only shows
-- cooldowns the character has learned, so it fills up while leveling.
-- Only C_CooldownViewer.SetLayoutData is used to write, so none of our code runs inside the game's layout code.
--
--   Shy.Lineup.Has(build)          whether there's a lineup for this class and build id
--   Shy.Lineup.Write(build, name)  saves it, and makes it active unless you use a layout you made. Returns true (and
--                                  "kept" if yours stays active), or false and why
--   Shy.Lineup.Own()               whether you use a layout you made in the game's Cooldown Settings
--   Shy.Lineup.Current()           the build id last saved for this character
--   Shy.Lineup.Refresh()           at login: saves it again if the lineup changed since
--   Shy.Lineup.Report()            the state of the cooldown manager, as text

local P = Shy.Profiles

local L = {}
Shy.Lineup = L

local PREFIX = Shy.Brand.FAMILY .. " - "   -- our layouts' names start with this. Write replaces them
local WAS = Shy.Brand.OLD .. " - "         -- the older prefix, also ours
local FORMAT, ENCODING = 5, 1   -- the version of the game's save format, and its encoding

-- The keys in the game's save data (CooldownViewerSettingsDataStoreSerialization.lua). In ACTIVE and LAYOUTS, the next
-- key is `tag`: class id * 10 + specialization.
local VERSION, ACTIVE, LAYOUTS, NAMES = 1, 2, 3, 4
local ORDER, CATEGORIES = 1, 2

local function Mine()
	local db = ShyCoreDB
	db.lineups = db.lineups or {}
	return db.lineups
end

-- The build's name from one of our layouts' names, or nil if it isn't ours.
local function Ours(name)
	if type(name) ~= "string" then return end
	for _, prefix in ipairs({ PREFIX, WAS }) do
		if name:sub(1, #prefix) == prefix then return name:sub(#prefix + 1) end
	end
end

-- What Mark returned for the last saved lineup, by character. Refresh saves again when it's different now.
local function Marks()
	local db = ShyCoreDB
	db.lineupMarks = db.lineupMarks or {}
	return db.lineupMarks
end

local function Lineup(build)
	local class = UnitClassBase("player")
	local all = Shy.CooldownLineups and class and Shy.CooldownLineups[class]
	return all and build and all[build]
end

function L.Has(build)
	return Lineup(build) ~= nil
end

function L.Current()
	return Mine()[P.Character()]
end

-- Returns all cooldown ids in the game's order, and { [id] = its default category }.
local function Sets()
	local C = Enum.CooldownViewerCategory
	local order, default = {}, {}
	local kinds = { C.Essential, C.Utility, C.TrackedBuff, C.TrackedBar,
		C.EquipSlotEssential, C.EquipSlotTracked, C.SpecAgnosticEssential, C.SpecAgnosticTracked }
	for _, kind in ipairs(kinds) do
		for _, id in ipairs(C_CooldownViewer.GetCooldownViewerCategorySet(kind, true)) do
			local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
			if info and not default[id] then
				order[#order + 1] = id
				default[id] = info.category
			end
		end
	end
	return order, default
end

local function Decode(text)
	if text == nil or text == "" then return {} end
	local bar = text:find("|", 1, true)
	if not bar or tonumber(text:sub(1, bar - 1)) ~= ENCODING then return nil end
	local packed = C_EncodingUtil.DecodeBase64(text:sub(bar + 1))
	local plain = packed and C_EncodingUtil.DecompressString(packed, Enum.CompressionMethod.Deflate)
	local data = plain and C_EncodingUtil.DeserializeCBOR(plain)
	return type(data) == "table" and data or nil
end

local function Encode(data)
	local plain = C_EncodingUtil.SerializeCBOR(data)
	local packed = C_EncodingUtil.CompressString(plain, Enum.CompressionMethod.Deflate)
	return ENCODING .. "|" .. C_EncodingUtil.EncodeBase64(packed)
end

-- Builds the layout: the lineup's cooldowns first, row by row. Class cooldowns that aren't in the lineup are hidden.
-- Racials and trinkets stay where the game puts them.
-- Lineups use cooldown ids, not spell ids: the game returns the spell id of the rank you know, and only after the
-- spellbook has loaded, so spell ids could differ between logins.
local function Layout(lineup)
	local C = Enum.CooldownViewerCategory
	local list, category = Sets()
	local hidden = {
		[C.Essential] = C.HiddenActive, [C.Utility] = C.HiddenActive,
		[C.TrackedBuff] = C.HiddenPassive, [C.TrackedBar] = C.HiddenPassive,
	}
	local order, placed, categories = {}, {}, {}
	local function Put(id, category)
		if placed[id] then return end
		placed[id] = true
		order[#order + 1] = id
		categories[category] = categories[category] or {}
		table.insert(categories[category], id)
	end
	local rows = {
		{ "essential", C.Essential }, { "utility", C.Utility }, { "bars", C.TrackedBar }, { "buffs", C.TrackedBuff },
		{ "hideCooldowns", C.HiddenActive }, { "hideAuras", C.HiddenPassive },
	}
	for _, row in ipairs(rows) do
		-- Skip ids the game doesn't have, for example after a patch removed one.
		for _, id in ipairs(lineup[row[1]] or {}) do
			if category[id] then Put(id, row[2]) end
		end
	end
	for _, id in ipairs(list) do
		if not placed[id] then
			local away = hidden[category[id]]
			if away then Put(id, away) else order[#order + 1] = id end
		end
	end
	return { [ORDER] = order, [CATEGORIES] = categories }
end

-- A layout as one string, to see if it changed. Don't compare with the game's save data: it sorts it differently.
local function Mark(layout)
	local parts, categories = { table.concat(layout[ORDER], ",") }, {}
	for category in pairs(layout[CATEGORIES]) do categories[#categories + 1] = category end
	table.sort(categories)
	for _, category in ipairs(categories) do
		parts[#parts + 1] = category .. ":" .. table.concat(layout[CATEGORIES][category], ",")
	end
	return table.concat(parts, "|")
end

-- Saves this character's lineup again if an update changed it, and asks for a reload. Only while our layout is active.
-- The player's changes to it are kept until then.
function L.Refresh()
	if not Enum.CooldownViewerCategory.HiddenActive then return end
	local build = L.Current()
	local lineup = Lineup(build)
	if not lineup or not C_CooldownViewer.IsCooldownViewerAvailable() then return end
	local data = Decode(C_CooldownViewer.GetLayoutData())
	local spec = C_SpecializationInfo.GetSpecialization()
	if not (data and spec) then return end
	local tag = select(3, UnitClass("player")) * 10 + spec
	local active = (data[ACTIVE] or {})[tag]
	local known = active and (data[NAMES] or {})[active]
	local name = Ours(known)
	if not name then return end
	if Marks()[P.Character()] == Mark(Layout(lineup)) then return end
	if L.Write(build, name) then
		Shy.Reload("Your cooldown manager is laid out for your build. Reload to see it.", true)
	end
end

Shy:On("SHY_LOGIN", function() L.Refresh() end)

-- Replaces the lineup we saved before. The player's layouts aren't changed.
function L.Write(build, name)
	local lineup = Lineup(build)
	if not lineup then return false, "There is no cooldown lineup for this build." end
	local available, why = C_CooldownViewer.IsCooldownViewerAvailable()
	if not available then return false, why ~= "" and why or "The cooldown manager isn't available." end
	-- The game's cooldown manager adds HiddenActive and HiddenPassive to this enum when it loads.
	if not Enum.CooldownViewerCategory.HiddenActive then return false, "The cooldown manager isn't on." end
	local spec = C_SpecializationInfo.GetSpecialization()
	if not spec then return false, "The game has no specialization for this character yet." end
	local tag = select(3, UnitClass("player")) * 10 + spec

	local data = Decode(C_CooldownViewer.GetLayoutData())
	if not data then return false, "The game's cooldown layouts couldn't be read." end
	local version = data[VERSION]
	if version ~= nil and (version < 4 or version > FORMAT) then
		return false, "Your cooldown layouts are saved in a format this can't write."
	end
	data[VERSION] = FORMAT
	data[ACTIVE] = data[ACTIVE] or {}
	data[LAYOUTS] = data[LAYOUTS] or {}
	data[NAMES] = data[NAMES] or {}
	local names, mine = data[NAMES], data[LAYOUTS][tag] or {}
	data[LAYOUTS][tag] = mine

	-- If you use a layout you made, it stays active. You can pick ours in the game's Cooldown Settings.
	local using = data[ACTIVE][tag]
	local theirs = using ~= nil and mine[using] ~= nil and not Ours(names[using])
	-- Remove our old lineups, and reuse the id of one.
	local id
	for layoutID in pairs(mine) do
		if Ours(names[layoutID]) then
			mine[layoutID], names[layoutID] = nil, nil
			id = id or layoutID
		end
	end
	if not id then
		id = 0
		for _, layouts in pairs(data[LAYOUTS]) do
			for layoutID in pairs(layouts) do id = math.max(id, layoutID) end
		end
		id = id + 1
	end
	mine[id] = Layout(lineup)
	names[id] = PREFIX .. (name or build)
	if not theirs then data[ACTIVE][tag] = id end

	C_CooldownViewer.SetLayoutData(Encode(data))
	Mine()[P.Character()] = build
	Marks()[P.Character()] = Mark(mine[id])
	if theirs then return true, "kept" end
	return true
end

function L.Own()
	if not C_CooldownViewer.IsCooldownViewerAvailable() then return false end
	local spec = C_SpecializationInfo.GetSpecialization()
	if not spec then return false end
	local data = Decode(C_CooldownViewer.GetLayoutData())
	-- If it can't be read, treat it as the player's, so nothing changes it.
	if not data then return true end
	local tag = select(3, UnitClass("player")) * 10 + spec
	local using = (data[ACTIVE] or {})[tag]
	local layouts = (data[LAYOUTS] or {})[tag] or {}
	return using ~= nil and layouts[using] ~= nil and not Ours((data[NAMES] or {})[using])
end

function L.Report()
	local out = {}
	local function Add(text, ...) out[#out + 1] = select("#", ...) > 0 and text:format(...) or text end
	local available, why = C_CooldownViewer.IsCooldownViewerAvailable()
	Add("Cooldown manager: %s%s", available and "available" or "not available", (why and why ~= "") and (" (" .. why .. ")") or "")
	Add("Switched on: %s", tostring(C_CVar.GetCVarBool("cooldownViewerEnabled")))
	local spec = C_SpecializationInfo.GetSpecialization()
	Add("Class %s, specialization %s, layout tag %s", tostring(UnitClassBase("player")), tostring(spec),
		spec and tostring(select(3, UnitClass("player")) * 10 + spec) or "none")
	Add("Lineup written: %s (has data: %s)", tostring(L.Current()), tostring(L.Has(L.Current())))
	local data = Decode(C_CooldownViewer.GetLayoutData())
	if data then
		Add("Saved layouts (format %s):", tostring(data[VERSION]))
		for tag, layouts in pairs(data[LAYOUTS] or {}) do
			for id in pairs(layouts) do
				Add("  %s: %s%s", tostring(tag), tostring((data[NAMES] or {})[id]), (data[ACTIVE] or {})[tag] == id and "  (active)" or "")
			end
		end
	else
		Add("Saved layouts: unreadable")
	end
	if not available then return table.concat(out, "\n") end
	local C = Enum.CooldownViewerCategory
	for _, kind in ipairs({ { "Essential", C.Essential }, { "Utility", C.Utility }, { "Tracked buffs", C.TrackedBuff }, { "Tracked bars", C.TrackedBar } }) do
		local learned, all = {}, C_CooldownViewer.GetCooldownViewerCategorySet(kind[2], true)
		for _, id in ipairs(all) do
			local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
			if info and info.isKnown then
				learned[#learned + 1] = ("%s (%d)"):format(C_Spell.GetSpellName(info.spellID) or "?", info.spellID or 0)
			end
		end
		Add("%s by default: %d, learned %d: %s", kind[1], #all, #learned, table.concat(learned, ", "))
	end
	return table.concat(out, "\n")
end

-- For debugging. With no description, /shy doesn't list it.
Shy.Command("cooldowns", nil, function()
	Shy.UI.ShowCopyBox("The cooldown manager", L.Report())
end)
