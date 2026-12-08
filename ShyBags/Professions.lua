-- Every character's professions and how far each has come, kept with the bags so you can see them from any
-- character: the Professions wing beside the bags, and the hover over a character's seat.
--   character.professions = { at = time, { line, name, icon, rank, max, primary }, ... }   primary ones first
--   Professions.Of(c)     its list, or nil before it was first read
--   Professions.Rows()    the wing's lines: a character, then each of its professions (Store.List's order)
--   Professions.Capped(p) true while a profession is at the most its rank allows and a trainer can raise that

local ADDON, ns = ...
local T = ns.T
local Store = ns.Store

local Professions = {}
ns.Professions = Professions

-- The highest rank any profession reaches here: a profession at its rank's most below this wants its trainer.
local TOP = 300
local PRIMARY = 2   -- GetProfessions gives the two primary first, then the secondary ones

-- Read now: { { line, name, icon, rank, max, primary } }, or nil while the game can't say.
local function Read()
	local slots = { GetProfessions() }
	local out = {}
	for i = 1, 5 do
		local index = slots[i]
		if index and not issecretvalue(index) then
			local name, icon, rank, max, _, _, line = GetProfessionInfo(index)
			if name and not issecretvalue(name) and not issecretvalue(rank) and not issecretvalue(max) then
				out[#out + 1] = { line = line, name = name, icon = icon, rank = rank or 0, max = max or 0, primary = i <= PRIMARY }
			end
		end
	end
	return out
end

local function Same(a, b)
	if #a ~= #b then return false end
	for i, p in ipairs(a) do
		local q = b[i]
		if p.line ~= q.line or p.rank ~= q.rank or p.max ~= q.max or p.name ~= q.name then return false end
	end
	return true
end

-- This character's professions read again; the window told only when one changed.
function Professions.Scan()
	local me = Store.Me()
	if not me or Store.IsNewer() then return end
	local list = Read()
	local old = me.professions
	local changed = not old or not Same(old, list)
	list.at = ns.Now()
	me.professions = list
	if changed then Shy:Fire("SHY_BAGS_SCANNED", Store.Guid(), "professions") end
end

function Professions.Of(c)
	return c and c.professions
end

function Professions.Capped(p)
	return p.max > 0 and p.rank >= p.max and p.max < TOP
end

-- What the wing lists: each character of your realm, then its professions, or a word on why there are none.
function Professions.Rows()
	local out, people = {}, 0
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		if not c.skip then
			people = people + 1
			out[#out + 1] = { guid = entry.guid, char = c }
			local list = c.professions
			if not list then
				out[#out + 1] = { note = "Not seen yet. Log in on this character once." }
			elseif #list == 0 then
				out[#out + 1] = { note = "No professions" }
			else
				for _, p in ipairs(list) do out[#out + 1] = { prof = p } end
			end
		end
	end
	return out, people
end

-- Rows for a hover: each profession, its icon and rank, gold while a trainer can raise it.
function Professions.TipRows(c)
	local rows = {}
	for _, p in ipairs(Professions.Of(c) or {}) do
		local C = Shy.UI.colors
		rows[#rows + 1] = { icon = p.icon, text = p.name, color = C.dim, right = p.rank .. " / " .. p.max,
			rightColor = Professions.Capped(p) and C.alert or C.text }
	end
	return rows
end

-- The wing

local UI = Shy.UI
local C = UI.colors
local WIDTH = 256
local ROW = 17
local STEP = ns.Tile.SIZE + ns.Tile.GAP
local NUMBERS = 54   -- "225 / 300"

local wing, plate = {}, nil

local function Make(row)
	row:EnableMouse(true)
	row.fill = row:CreateTexture(nil, "BACKGROUND")
	row.fill:SetAllPoints()
	UI.Paint(row.fill, C.row)
	row.fill:Hide()
	-- A character: its name in its class color, its level and when it was last seen at the right.
	row.name = UI.Words(row, UI.NameFont(UI.TYPE.body), nil, { wrap = false })
	row.name:SetPoint("LEFT", 2, 0)
	row.seen = UI.Words(row, 9.5, C.dim, { justify = "RIGHT" })
	row.seen:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.name:SetPoint("RIGHT", row.seen, "LEFT", -6, 0)
	row.name:SetJustifyH("LEFT")
	-- A profession: its icon and name, its rank and the most it can reach for now.
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(13, 13)
	row.icon:SetPoint("LEFT", 12, 0)
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	row.rank = UI.Words(row, UI.TYPE.detail, C.text, { justify = "RIGHT" })
	row.rank:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.rank:SetWidth(NUMBERS)
	row.prof = UI.Words(row, UI.TYPE.detail, C.text, { wrap = false })
	row.prof:SetJustifyH("LEFT")
	row:SetScript("OnEnter", function(self)
		if not self.guid then return end
		self.fill:Show()
		local c = Store.Char(self.guid)
		UI.Tip(self, c and Store.Name(c) or "A character", nil, { side = "RIGHT", hints = { { "left", "Show bags" } } })
	end)
	row:SetScript("OnLeave", function(self)
		self.fill:Hide()
		UI.TipHide(self)
	end)
	row:SetScript("OnMouseUp", function(self)
		if self.guid then ns.Window.Look(self.guid) end
	end)
end

local function Fill(row, thing)
	local c, p = thing.char, thing.prof
	row.guid = thing.guid
	row.name:SetShown(c ~= nil)
	row.seen:SetShown(c ~= nil)
	for _, part in ipairs({ row.icon, row.rank }) do part:SetShown(p ~= nil) end
	row.prof:SetShown(p ~= nil or thing.note ~= nil)
	if c then
		row.name:SetText(Store.Name(c))
		local color = c.class and C_ClassColor.GetClassColor(c.class)
		if color then row.name:SetTextColor(color.r, color.g, color.b) else UI.Ink(row.name, C.text) end
		local list = c.professions
		local seen = (thing.guid ~= Store.Guid() and list and list.at) and ns.Ago(list.at) or ""
		row.seen:SetText((c.level and ("level " .. c.level) or "") .. (seen ~= "" and ("  \194\183  " .. seen) or ""))
	elseif p then
		row.icon:SetTexture(p.icon or 134400)
		row.prof:SetText(p.name)
		UI.Ink(row.prof, p.primary and C.text or C.dim)
		row.prof:ClearAllPoints()
		row.prof:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
		row.prof:SetPoint("RIGHT", row.rank, "LEFT", -6, 0)
		-- Gold while a trainer can raise what the rank allows; mint once it is as high as it goes.
		local capped = Professions.Capped(p)
		local done = p.max >= TOP and p.rank >= p.max
		row.rank:SetText(p.rank .. " / " .. p.max)
		UI.Ink(row.rank, capped and C.alert or (done and C.good) or C.text)
	else
		row.prof:SetText(thing.note)
		UI.Ink(row.prof, C.dim)
		row.prof:ClearAllPoints()
		row.prof:SetPoint("LEFT", row, "LEFT", 12, 0)
		row.prof:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	end
end

function wing.Build(parent)
	plate = CreateFrame("Frame", nil, parent)
	plate:SetAllPoints(parent)
	UI.Skin(plate, C.bg, C.border)
	plate:Hide()
	plate.list = ns.Rows.New(plate, ROW, Make, Fill)
	plate.list:SetPoint("TOPLEFT", 6, -3)
	plate.list:SetPoint("RIGHT", plate, "RIGHT", -3, 0)
	wing.frame = plate
end

function wing.Show(_, _, _, rows)
	local things, people = Professions.Rows()
	plate.list:SetShownRows(math.max(1, (rows * STEP - 5 - 6) / ROW))
	plate.list:SetThings(things)
	local train = 0
	for _, thing in ipairs(things) do
		if thing.prof and Professions.Capped(thing.prof) then train = train + 1 end
	end
	return WIDTH, "Professions", people .. (people == 1 and " character" or " characters"),
		train > 0 and Shy.Theme.Wrap(C.alert, train .. " to train") or ""
end

ns.Window.AddWing("professions", wing)

T:Command("professions", "every character's professions, beside your bags", function()
	ns.Takeover.Open()
	ns.Window.Open("professions")
end)

-- Read as you log in, and again as a skill moves (a skill-up, a profession learnt or dropped). The game says so in
-- bursts: read once after them.
local soon = false
local function Later()
	soon = false
	ns.Guard(Professions.Scan)
end
function Professions.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("SKILL_LINES_CHANGED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:SetScript("OnEvent", function()
		if soon then return end
		soon = true
		C_Timer.After(0, Later)
	end)
	Professions.Scan()
end
