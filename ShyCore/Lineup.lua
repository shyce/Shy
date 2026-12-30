-- Shy.Lineup: sets up the game's cooldown manager for a leveling build. A "lineup" says which cooldowns go in which row
-- and in what order (Data/Lineups.lua, by class and build). It's saved as an extra layout among the game's cooldown
-- layouts. The game only reads those while the UI loads, so a new lineup shows after a reload.
-- A row lists its cooldowns by importance and tracks the first few you've learned (L.MOST). The last ones in a row stand
-- in until you learn the ones before them. While a row has room, the game shows a new spell at once. When a stand-in has
-- to go, Refresh saves the lineup again without asking for a reload.
-- Only C_CooldownViewer.SetLayoutData is used to write, so none of our code runs inside the game's layout code.
--
--   Shy.Lineup.Has(build)          whether there's a lineup for this class and build id
--   Shy.Lineup.Write(build, name)  saves it, and makes it active unless you use a layout you made. Returns true (and
--                                  "kept" if yours stays active), or false and why
--   Shy.Lineup.Own()               whether you use a layout you made in the game's Cooldown Settings
--   Shy.Lineup.Current()           the build id last saved for this character
--   Shy.Lineup.Refresh()           after login and when your spells or talents change (Build.lua): saves it again if
--                                  something else should be tracked now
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

-- How many learned cooldowns each row tracks.
L.MOST = { essential = 5, utility = 4, bars = 3, buffs = 3 }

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

-- By character. lineupPlans: what Plan returned for the last saved lineup. lineupDue: true from saving a lineup until
-- the UI has loaded with it. Until then the game can still save its older copy over ours.
local function Kept(key)
	local db = ShyCoreDB
	db[key] = db[key] or {}
	return db[key]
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

-- Returns all cooldown ids in the game's order, { [id] = its default category }, and { [id] = true if learned }.
local function Sets()
	local C = Enum.CooldownViewerCategory
	local order, default, known = {}, {}, {}
	local kinds = { C.Essential, C.Utility, C.TrackedBuff, C.TrackedBar,
		C.EquipSlotEssential, C.EquipSlotTracked, C.SpecAgnosticEssential, C.SpecAgnosticTracked }
	for _, kind in ipairs(kinds) do
		for _, id in ipairs(C_CooldownViewer.GetCooldownViewerCategorySet(kind, true)) do
			local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
			if info and not default[id] then
				order[#order + 1] = id
				default[id] = info.category
				known[id] = info.isKnown == true or nil
			end
		end
	end
	return order, default, known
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
-- Also returns how many cooldowns of the lineup you've learned. It's 0 until the spellbook has loaded.
local function Layout(lineup)
	local C = Enum.CooldownViewerCategory
	local list, category, known = Sets()
	local learned = 0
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
		-- Skip ids the game doesn't have, for example after a patch removed one. Once a row has its number of learned
		-- spells, the rest is hidden below. Spells you haven't learned before that stay in the row, so the game shows
		-- them once you do.
		local most, n = L.MOST[row[1]], 0
		for _, id in ipairs(lineup[row[1]] or {}) do
			if category[id] and not placed[id] and (not most or n < most) then
				Put(id, row[2])
				if most and known[id] then n = n + 1 end
			end
		end
		learned = learned + n
	end
	for _, id in ipairs(list) do
		if not placed[id] then
			local away = hidden[category[id]]
			if away then Put(id, away) else order[#order + 1] = id end
		end
	end
	return { [ORDER] = order, [CATEGORIES] = categories }, learned
end

-- A lineup as one string, to see if an update changed it.
local function Plan(lineup)
	local parts = {}
	for i, row in ipairs({ "essential", "utility", "bars", "buffs", "hideCooldowns", "hideAuras" }) do
		parts[i] = table.concat(lineup[row] or {}, ",")
	end
	return table.concat(parts, "|")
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

-- Reads the categories back from a string made by Mark: { [id] = category }.
local function Marked(mark)
	local out = {}
	for category, ids in mark:gmatch("|(%-?%d+):([%d,]*)") do
		for id in ids:gmatch("%d+") do out[tonumber(id)] = tonumber(category) end
	end
	return out
end

-- Whether a saved layout has a cooldown in another category than in `marked`.
local function Moved(layout, marked)
	for category, ids in pairs(layout[CATEGORIES] or {}) do
		for _, id in ipairs(ids) do
			if marked[id] and marked[id] ~= category then return true end
		end
	end
	return false
end

-- Whether to save a lineup for a character that has none: our cooldown manager is in use, and there are talents to go by.
local function Lacks()
	local S = Shy.Setup
	return S ~= nil and S.Done() and not S.IsOpen() and not Shy.Bare() and Shy.Console.Plated() and Shy.Build.Spent() > 0
		and not L.Own()
end

-- Saves this character's lineup again when other cooldowns should be tracked: you learned a spell, your talents fit
-- another build, or an update changed the lineup. Only while our layout is active, and never over one you changed in the
-- game's Cooldown Settings. Asks for a reload only for a first lineup or after an update.
local loaded = false   -- the lineup was checked since the UI loaded
function L.Refresh()
	if not Enum.CooldownViewerCategory.HiddenActive or not C_CooldownViewer.IsCooldownViewerAvailable() then return end
	local me, saved = P.Character(), L.Current()
	local Build = Shy.Build
	local followed = Build and Build.Now() and Build.Followed()
	local build = followed and L.Has(followed.id) and followed.id or saved
	local lineup = Lineup(build)
	if not lineup then return end
	local layout, learned = Layout(lineup)
	if learned == 0 then return end
	if not saved then
		if Lacks() and L.Write(build, followed.name) then Shy.Reload(L.RELOAD, true) end
		return
	end

	local mark, due = Marks()[me], Kept("lineupDue")
	local same = build == saved and mark == Mark(layout)
	if same and not due[me] then return end
	local data = Decode(C_CooldownViewer.GetLayoutData())
	local spec = C_SpecializationInfo.GetSpecialization()
	if not (data and spec) then return end
	local tag = select(3, UnitClass("player")) * 10 + spec
	local active = (data[ACTIVE] or {})[tag]
	local name = active and Ours((data[NAMES] or {})[active])
	if not name then return end
	local stored = ((data[LAYOUTS] or {})[tag] or {})[active] or {}
	local was = mark and Marked(mark) or {}
	local moved = Moved(stored, was)
	if not loaded and not moved then due[me] = nil end
	loaded = true
	-- Moved, but not by the game saving an older copy: you changed it yourself.
	if moved and not due[me] then return end
	if same and not moved then return end

	local asks = mark == nil or (build == saved and Kept("lineupPlans")[me] ~= Plan(lineup))
	if build ~= saved then name = followed.name end
	if not L.Write(build, name) then return end
	if asks then return Shy.Reload(L.RELOAD, true) end
	if build ~= saved then
		Shy.core:Print(("your cooldown manager goes by %s now. You'll see it after your next login or reload."):format(name))
		return
	end
	local C, left, listed = Enum.CooldownViewerCategory, {}, {}
	for category, ids in pairs(layout[CATEGORIES]) do
		if category == C.HiddenActive or category == C.HiddenPassive then
			for _, id in ipairs(ids) do
				local info = was[id] and was[id] ~= category and C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
				local spell = info and C_Spell.GetSpellName(info.spellID)
				if spell and not listed[spell] then left[#left + 1], listed[spell] = spell, true end
			end
		end
	end
	if #left > 0 then
		table.sort(left)
		Shy.core:Print(("your cooldown manager makes room for what you learned. %s will be gone after your next login or reload.")
			:format(table.concat(left, ", ")))
	end
end
L.RELOAD = "Your cooldown manager is laid out for your build. Reload to see it."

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
	-- Remove our old lineups, and reuse the id of one. Its other fields are kept: alerts and group
	-- buffs you set in the game's Cooldown Settings.
	local id
	local new = Layout(lineup)
	for layoutID, layout in pairs(mine) do
		if Ours(names[layoutID]) then
			for field, value in pairs(layout) do
				if new[field] == nil then new[field] = value end
			end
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
	mine[id] = new
	names[id] = PREFIX .. (name or build)
	if not theirs then data[ACTIVE][tag] = id end

	C_CooldownViewer.SetLayoutData(Encode(data))
	Mine()[P.Character()] = build
	Marks()[P.Character()] = Mark(mine[id])
	Kept("lineupPlans")[P.Character()] = Plan(lineup)
	Kept("lineupDue")[P.Character()] = true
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
