-- A section in an item's tooltip (Shy.Tips) listing where else on the account you have it.
-- Lines are kept per item with what your bank and mailbox held of it. Rereading those recounts only items whose
-- count there changed. Reading any other place recounts every item.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Store = ns.Store

local Tooltip = {}
ns.Tooltip = Tooltip

T.defaults.tooltip = true

local MOST = 4       -- other characters named before the rest are summed into one line
local KEPT = 256     -- items whose lines are kept at once, before all are dropped
local others = 0     -- bumped by every scan but your own bank and mailbox
local kept = { by = {}, n = 0 }   -- item -> { lines, others, bank, mail }
local classes = {}   -- class token -> its color, as a table a line can hold

local function ClassColor(class)
	local color = classes[class]
	if color == nil then
		local made = Shy.ClassColor(class)
		color = made and { made:GetRGB() } or false
		classes[class] = color
	end
	return color or nil
end

-- Returns a list of { place, count, color }. Your bank, mailbox and auctions, then other characters in class color.
local function Count(id)
	local _, places = ns.Index.Count(id)
	local lines, named, more, rest = {}, 0, 0, 0
	for _, place in ipairs(places) do
		if place.guid == Store.Guid() then
			if place.bank > 0 then lines[#lines + 1] = { "Your bank", place.bank } end
			if place.mail > 0 then lines[#lines + 1] = { "Your mailbox", place.mail } end
			if place.auction > 0 then lines[#lines + 1] = { "Your auctions", place.auction } end
		else
			local count = place.bags + place.keys + place.bank + place.mail + place.auction
			if count > 0 and named < MOST then
				named = named + 1
				lines[#lines + 1] = { Store.Name(place.char), count, place.char.class and ClassColor(place.char.class) or nil }
			elseif count > 0 then
				more, rest = more + 1, rest + count
			end
		end
	end
	if #lines == 0 then return false end
	if more > 0 then lines[#lines + 1] = { more == 1 and "1 more character" or (more .. " more characters"), rest } end
	return lines
end

local function Alike(a, b)
	if not (a and b) or #a ~= #b then return a == b end
	for i, line in ipairs(a) do
		local other = b[i]
		if line[1] ~= other[1] or line[2] ~= other[2] or line[3] ~= other[3] then return false end
	end
	return true
end

-- The kept lines for an item, while what they were counted from hasn't changed. A recount that comes out the same
-- returns the same table.
local function Lines(id)
	local bank, mail = T:Banked()[id] or 0, T:Mailed()[id] or 0
	local was = kept.by[id]
	if was and was.others == others and was.bank == bank and was.mail == mail then return was.lines end
	local lines = Count(id)
	if was and Alike(lines, was.lines) then lines = was.lines end
	if not was then
		if kept.n >= KEPT then
			wipe(kept.by)
			kept.n = 0
		end
		was = {}
		kept.by[id], kept.n = was, kept.n + 1
	end
	was.lines, was.others, was.bank, was.mail = lines, others, bank, mail
	return lines
end

function Tooltip.Build(about, out)
	if type(about.id) ~= "number" then return end
	local lines = Lines(about.id)
	if not lines then return end
	local dim, text = UI.colors.dim, UI.colors.text
	out:Section("You also have")
	for _, line in ipairs(lines) do
		out:Row({ text = line[1], color = line[3] or dim, right = tostring(line[2]), rightColor = text })
	end
end

function Tooltip.Init()
	Shy.Tips.Add({ id = "favorite", order = 45, on = function() return not T.asleep end,
		stamp = function(about)
			local id = about.id
			if type(id) ~= "number" or issecretvalue(id) then return false end
			local ours = about.owner ~= nil and ns.Tile and ns.Tile.Grid(about.owner) ~= nil
			if Store.IsFavorite(id) then return ours and 2 or 1 end
			if ours and (Store.FavoriteCount() == 0 or (IsAltKeyDown and IsAltKeyDown())) then return 3 end
			return false
		end,
		per = function(about)
			local ours = about.owner ~= nil and ns.Tile and ns.Tile.Grid(about.owner) ~= nil
			if not ours then return "other" end
			return (IsAltKeyDown and IsAltKeyDown()) and "bag-alt" or "bag"
		end,
		build = function(about, out)
			local id = about.id
			if type(id) ~= "number" or issecretvalue(id) then return end
			local ours = about.owner ~= nil and ns.Tile and ns.Tile.Grid(about.owner) ~= nil
			if Store.IsFavorite(id) then
				out:Row({ text = "Favorite", color = UI.colors.alert,
					right = ours and "Alt + Right click to remove" or "Kept from selling",
					rightColor = UI.colors.dim })
			elseif ours and (Store.FavoriteCount() == 0 or (IsAltKeyDown and IsAltKeyDown())) then
				out:Row({ text = "Alt + Right click to favorite", color = UI.colors.dim })
			end
		end })
	Shy.Tips.Add({ id = "where else you have it", order = 50, on = function() return T.db.tooltip == true end,
		stamp = function(about)
			local id = about.id
			return type(id) == "number" and Lines(id) or false
		end, build = Tooltip.Build })
	-- Your own bags, gold and the like aren't in the section. Reading them leaves it alone.
	local KEEPS = { bags = true, money = true, currency = true, ledger = true, professions = true }
	local OWN = { bank = true, mail = true }
	Shy:On("SHY_BAGS_SCANNED", function(guid, source)
		local mine = guid == Store.Guid()
		if KEEPS[source] and mine then return end
		if not (mine and OWN[source]) then others = others + 1 end
	end)
	if Shy.Memory and Shy.Memory.Cache then
		Shy.Memory.Cache("bags: where else you have each item", function()
			wipe(kept.by)
			kept.n = 0
		end, function() return kept.n end)
	end
end
