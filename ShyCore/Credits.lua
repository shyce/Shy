-- Sources: who Shy is built with, at the foot of /shy's Tools room. Each work a row: its name and who made it,
-- what it gives Shy, its license; a click on the row lays its link over it, selected to copy. The words above
-- the rows say whose Shy is and under what license. The credit at the rail's foot opens here
-- (Hub.OpenAt("tools", Credits.HEAD)). ShyCore\CREDITS.txt says the same at more length, for the files.

local Shy = Shy
local UI = Shy.UI
local C = UI.colors

local Credits = {}
Shy.Credits = Credits

Credits.HEAD = "Sources"
Credits.LEAD = Shy.Brand.FAMILY .. " is free software under the GNU GPL, version 3. World of Warcraft and its art belong to Blizzard."

-- name, by whom (or nil), what it gives Shy, its license, its link (or nil).
Credits.WORKS = {
	{ name = "QuestieDB and Questie", by = "the Questie team", gives = "Quests, who gives them and where things are",
		license = "GPL 3", link = "https://github.com/Questie/QuestieDB" },
	{ name = "CMaNGOS classic-db", by = "the CMaNGOS team", gives = "Escorts, summons, loot, bosses, where creatures stand and the gates a key opens",
		license = "GPL 3", link = "https://github.com/cmangos/classic-db" },
	{ name = "Data from ForeverDB.net", by = "ForeverDB.net", gives = "What drops in this game's dungeons and for its quests, and how long a kill takes, as its players recorded it",
		license = "GPL 3 with credit", link = "https://foreverdb.net" },
	{ name = "ForeverDungeonRoutes", by = "Checkov23", gives = "Rough boss places and routes of the newest dungeons",
		license = "MIT", link = "https://github.com/Checkov23/ForeverDungeonRoutes" },
	{ name = "OpenMap", by = "the OpenMap contributors", gives = "The painted land between the zones on the drawn map",
		license = "MIT", link = "https://www.curseforge.com/wow/addons/openmap" },
	{ name = "Google Fonts", gives = "Nunito, Noto, Lilita One and the theme's lettering",
		license = "OFL 1.1", link = "https://github.com/google/fonts" },
	{ name = "BigNoodle Titling", by = "James Arboghast, Sentinel Type", gives = "The names on your unit frames",
		license = "Free to share" },
}

local L = { row = 34, gap = 2, name = UI.TYPE.body, words = UI.TYPE.note, glyph = 14, pad = 8, lead = 10 }

local function Row(page, work)
	local row = CreateFrame("Button", nil, page)
	row:SetSize(page.width, L.row)
	local name = UI.Text(row, work.name, L.name, false, C.text)
	name:SetPoint("TOPLEFT", L.pad, -4)
	if work.by then
		local by = UI.Text(row, "by " .. work.by, L.words, false, C.dim)
		by:SetPoint("LEFT", name, "RIGHT", 6, 0)
	end
	local gives = UI.Text(row, work.gives, L.words, false, C.dim)
	gives:SetPoint("TOPLEFT", L.pad, -19)
	local right = -L.pad
	local sink = { name, gives }
	if work.link then
		local glyph = row:CreateTexture(nil, "OVERLAY")
		glyph:SetSize(L.glyph, L.glyph)
		UI.GlyphArt(glyph, "link")
		glyph:SetPoint("RIGHT", right, 0)
		right = right - L.glyph - 8
		sink[#sink + 1] = glyph
		row:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			UI.CopyField(self, work.link)
		end)
	else
		row:EnableMouse(false)
	end
	local license = UI.Text(row, work.license, L.words, false, C.dim)
	license:SetPoint("RIGHT", right, 0)
	-- (What it gives stops short of the license, on as many lines as it needs: the row as tall as they are.)
	gives:SetWidth(page.width + right - L.pad - math.ceil(license:GetStringWidth() or 0) - L.lead)
	gives:SetJustifyH("LEFT")
	gives:SetWordWrap(true)
	row:SetHeight(math.max(L.row, L.name + 10 + math.ceil(gives:GetStringHeight() or 0) + 4))
	UI.Press(row, { bare = true, sink = sink })
	row.name, row.gives, row.license = name, gives, license
	return row
end

Shy.HubSection("tools", function(page, top)
	local head = Shy.HubHead(page, top, Credits.HEAD)
	local lead = UI.Text(page, Credits.LEAD, L.words, false, C.dim)
	lead:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -L.lead)
	lead:SetWidth(page.width)
	lead:SetWordWrap(true)
	local last = lead
	Credits.rows = {}
	for i, work in ipairs(Credits.WORKS) do
		if Shy.HubTurn then Shy.HubTurn() end
		local row = Row(page, work)
		row:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, i == 1 and -6 or -L.gap)
		Credits.rows[i] = row
		last = row
	end
	return last
end, 90)
