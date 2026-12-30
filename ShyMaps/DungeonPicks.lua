-- The journal's list of dungeons, on its left side, and the insights at the top of a dungeon's overview.
-- What they show comes from DungeonWorth.lua.
--   Picks.List(parent, width, opts) -> height, top, bottom   lays out the list: the best dungeons for you with a picture
--                                       each, then all the others by level, then the raids. top and bottom: where the
--                                       open dungeon's row is, or nil if none is open. opts:
--                                         dungeons     records from J.List, or for one wing of an instance
--                                         Open(one)    runs on a click
--                                         Here(one)    whether it's the open dungeon
--   Picks.Found(parent, width, found, Go) -> height   the search results instead. found: from J.Search. Go(each) runs on
--                                       a click
--   Picks.Stats(parent, y, width, stats) -> y   a row of figures. stats: { { value, label, color } }
--   Picks.Needs(parent, y, width, map, needs) -> y   a tag for each of Worth.Needs. Hovering lists the bosses
--   Picks.Clear()                       hides the figures and the tags

local ADDON, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors
local Journal = ns.Journal
local Worth = Journal.Worth
local Take, Rest = Journal.Take, Journal.Rest

local Picks = { MOST = 3 }             -- MOST: how many dungeons are picked for you
Journal.Picks = Picks

local L = {
	caption = 19, gap = 9,                 -- a heading's height, and the space above it
	pick = 46, art = 52, tall = 36,        -- a picked dungeon's row, and the size of its picture
	row = 23, result = 32,                 -- any other dungeon's row, and a search result's
	inset = 8, beside = 6,                 -- a row's margin, and the space between its parts
	stat = 38, tag = 20, tagGap = 5,
}
local captions, picked, rows, results = {}, {}, {}, {}
local stats, tags = {}, {}

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------
-- Puts an instance's picture on a texture, cropped to `shape` (width / height, at most 2).
local function Crop(texture, one, shape)
	if not Shy.Instances.Picture(texture, one) then
		texture:SetTexCoord(0, 1, 0, 1)
		return
	end
	-- The cut is 2:1.
	local l, t, r, b = one.cut[1], one.cut[2], one.cut[3], one.cut[4]
	local across = (r - l) * shape / 2
	local left = l + ((r - l) - across) / 2
	texture:SetTexCoord(left, left + across, t, b)
end

-- Gives a text `room` units, and makes it smaller if it needs more. The text is measured at a whole pixel size, which can
-- come out a little narrower than it's drawn, so it aims for 3 units less.
local function Fit(text, room)
	UI.FitWords(text, room - 3, 0.7)
	text:SetWidth(room)
end

-- The tooltip: what the dungeon has for you.
local function Tell(row)
	local one = row.one
	local worth = Worth.Of(one)
	local lines = UI.Lines()
	lines:AddLine(one.name)
	if worth.zone then lines:AddLine("In " .. worth.zone, C.dim[1], C.dim[2], C.dim[3]) end
	for _, reason in ipairs(Worth.Reasons(worth)) do
		local color = type(reason.color) == "table" and reason.color or C.text
		lines:AddLine(reason.text, color[1], color[2], color[3], true)
	end
	UI.Tip(row, lines, { side = "RIGHT" })
end

local function Row(parent)
	local row = CreateFrame("Button", nil, parent)
	Journal.Line(row)
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.head)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.levels = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.levels:SetJustifyH("RIGHT")
	row:SetScript("OnEnter", function(self)
		self:Glow(true)
		if self.one then Tell(self) end
	end)
	row:SetScript("OnLeave", function(self)
		self:Glow(self.here)
		UI.TipHide(self)
	end)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		self.Go(self.one or self.found)
	end)
	return row
end

local function Pick(parent)
	local row = Row(parent)
	row.art = row:CreateTexture(nil, "ARTWORK")
	row.art:SetSize(L.art, L.tall)
	row.art:SetPoint("LEFT", L.inset, 0)
	row.name:SetPoint("TOPLEFT", row.art, "TOPRIGHT", L.beside, -3)
	row.why = UI.Text(row, "", UI.TYPE.small, false, C.text)
	row.why:SetPoint("BOTTOMLEFT", row.art, "BOTTOMRIGHT", L.beside, 3)
	row.why:SetJustifyH("LEFT")
	row.why:SetWordWrap(false)
	row.levels:SetPoint("BOTTOMRIGHT", -L.inset, 8)
	return row
end

local function Plain(parent)
	local row = Row(parent)
	row.name:SetPoint("LEFT", L.inset, 0)
	row.levels:SetPoint("RIGHT", -L.inset, 0)
	return row
end

local function Result(parent)
	local row = Row(parent)
	row.name:SetPoint("TOPLEFT", L.inset, -4)
	row.levels:SetPoint("BOTTOMLEFT", L.inset, 4)
	return row
end

local function Stand(row, y, width, tall)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, -y)
	row:SetSize(width, tall)
	return y + tall
end

-- The row of the open dungeon, or nil without one in the list.
function Picks.Row()
	for _, pool in ipairs({ picked, rows }) do
		for _, row in ipairs(pool) do
			if row:IsVisible() and row.here then return row end
		end
	end
end

local function Clean()
	for _, pool in ipairs({ captions, picked, rows, results }) do Rest(pool) end
end

function Picks.List(parent, width, opts)
	Clean()
	local y, top, bottom = 0, nil, nil
	local function Caption(word, aside)
		local caption = Take(captions, Journal.Kicker, parent)
		if y > 0 then y = y + L.gap end
		caption:Say(word, aside)
		Stand(caption, y, width, L.caption)
		y = y + L.caption
	end
	local function Fill(row, one, tall)
		row.one, row.Go, row.here = one, opts.Open, opts.Here(one)
		local levels, hue = ns.Levels(one.low, one.high > 0 and one.high or one.low)
		row.levels:SetText(levels or "")
		if hue then UI.Ink(row.levels, { hue.r, hue.g, hue.b }) else UI.Ink(row.levels, C.dim) end
		row.name:SetText(one.name)
		row:Glow(row.here)
		if row.here then top, bottom = y, y + tall end
		y = Stand(row, y, width, tall)
	end

	local best, above = Worth.Best(opts.dungeons, Picks.MOST), {}
	if #best > 0 then
		Caption("For you", ("level %d"):format(UnitLevel("player")))
		for _, pick in ipairs(best) do
			above[pick.one] = true
			local row = Take(picked, Pick, parent)
			Fill(row, pick.one, L.pick)
			Crop(row.art, pick.one, L.art / L.tall)
			local room = width - 2 * L.inset - L.art - L.beside
			Fit(row.name, room)
			local why, color = Worth.Short(pick.worth)
			row.why:SetText(why)
			UI.Ink(row.why, color)
			room = room - row.levels:GetStringWidth() - L.beside
			Fit(row.why, room)
		end
	end
	for _, group in ipairs({ { "dungeon", "Dungeons" }, { "raid", "Raids" } }) do
		local of = {}
		for at, one in ipairs(opts.dungeons) do
			if one.kind == group[1] and not above[one] then of[#of + 1] = { one = one, at = at } end
		end
		table.sort(of, function(a, b)
			if a.one.low ~= b.one.low then return a.one.low < b.one.low end
			return a.at < b.at
		end)
		if #of > 0 then Caption(group[2]) end
		for _, each in ipairs(of) do
			local one = each.one
			local row = Take(rows, Plain, parent)
			Fill(row, one, L.row)
			-- The ones that don't suit your level are dim.
			local fits = Worth.Fits(one)
			UI.Ink(row.name, (row.here or fits == "now" or fits == "soon") and C.head or C.dim)
			local room = width - 2 * L.inset - row.levels:GetStringWidth() - L.beside
			Fit(row.name, room)
		end
	end
	return y, top, bottom
end

function Picks.Found(parent, width, found, Go)
	Clean()
	local y = 0
	for _, each in ipairs(found) do
		local row = Take(results, Result, parent)
		row.found, row.Go, row.here = each, Go, false
		row.name:SetText(each.name)
		row.levels:SetText(each.under)
		row:Glow(false)
		Fit(row.name, width - 2 * L.inset)
		y = Stand(row, y, width, L.result)
	end
	return y
end

---------------------------------------------------------------------------
-- The overview's insights
---------------------------------------------------------------------------
function Picks.Stats(parent, y, width, list)
	local each = width / math.max(1, #list)
	for i, stat in ipairs(list) do
		local f = stats[i]
		if not f then
			f = CreateFrame("Frame", nil, parent)
			f.value = UI.Text(f, "", UI.TYPE.figure, true, C.head)
			f.value:SetPoint("TOPLEFT", 2, -2)
			f.label = UI.Text(f, "", UI.TYPE.small, false, C.dim)
			f.label:SetPoint("TOPLEFT", 2, -22)
			for _, text in ipairs({ f.value, f.label }) do
				text:SetJustifyH("LEFT")
				text:SetWordWrap(false)
			end
			stats[i] = f
		end
		f:SetSize(each, L.stat)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", (i - 1) * each, -y)
		f.value:SetWidth(each - 6)
		f.label:SetWidth(each - 6)
		f.value:SetText(stat.value)
		UI.Ink(f.value, stat.color or C.head)
		f.label:SetText(stat.label)
		f:Show()
	end
	for i = #list + 1, #stats do stats[i]:Hide() end
	return y + L.stat
end

function Picks.Needs(parent, y, width, map, needs)
	local x = 0
	for i, need in ipairs(needs) do
		local tag = tags[i]
		if not tag then
			tag = UI.Badge(parent)
			tag:EnableMouse(true)
			tag:SetScript("OnEnter", function(self)
				local names = {}
				for _, index in ipairs(self.need.bosses) do names[#names + 1] = J.Book(self.map).bosses[index].name end
				UI.Tip(self, self.need.mine and "You can do this" or self.need.word, table.concat(names, "\n"), { side = "TOP" })
			end)
			tag:SetScript("OnLeave", function(self) UI.TipHide(self) end)
			tags[i] = tag
		end
		tag.need, tag.map = need, map
		tag:Set({ text = ("%s  %d"):format(need.word, #need.bosses), color = need.mine and C.hot or C.text })
		if x > 0 and x + tag:GetWidth() > width then x, y = 0, y + L.tag end
		tag:ClearAllPoints()
		tag:SetPoint("TOPLEFT", x, -y)
		tag:Show()
		x = x + tag:GetWidth() + L.tagGap
	end
	for i = #needs + 1, #tags do tags[i]:Hide() end
	return y + (#needs > 0 and L.tag or 0)
end

function Picks.Clear()
	for _, f in ipairs(stats) do f:Hide() end
	for _, tag in ipairs(tags) do tag:Hide() end
end
