-- Shy.Pieces: setup's extras, such as the swing timer and your bag slots.
--
-- Each is an existing setting of an addon (Shy.Settings). Picking one turns it on right away. Finish keeps it, and
-- leaving setup any other way puts it back.
--
-- An addon's extras show under its row on setup's first page (Features.lua). ShyCore's extras, unless they have `under`,
-- get the "Add more" page at the bottom of this file. It's skipped while there are none.
local Shy = Shy
local UI = Shy.UI
local C = UI.colors

local Pieces = {}
Shy.Pieces = Pieces

-- In the order they're shown. A piece is a switch, or one choice out of `choices`.
--   id, group, title      group: the caption it goes under
--   addon, key            its setting: the addon's suffix, and the setting's key. keys: a list, if it needs several
--   say, desc             a few words, and a full sentence
--   shown()               offered only while true
--   get(), set(value)     instead of addon and key. Needed with `choices`
--   choices               list of { value, title, say, glyph, brief, shown }. The first one is the game's. brief: a
--                         shorter title for the rail
--   core                  belongs to ShyCore, not to an addon
--   under                 shows with this addon's (or group's) extras
--   mirror                a switch that isn't saved with setup's plan, only passed to get and set
Pieces.LIST = {
	{ id = "Dock.swing", group = "Your bars", addon = "Dock", key = "swing", title = "Swing timer",
		say = "A bar for each weapon while you swing.",
		desc = "A bar for each weapon takes your cast bar's spot while you swing." },
	{ id = "Bags.bagRow", group = "Your bags", addon = "Bags", key = "bagRow", title = "Bag slots",
		say = "Your bags beside your items.",
		desc = "Each bag you carry and your key ring get a slot beside your items." },
}
-- These come first. Groups that other addons add follow in the order they're added.
local GROUPS = { "Your bars", "Your bags" }

-- Adds an addon's piece, or replaces the one with the same id.
function Pieces.Add(piece)
	for i, had in ipairs(Pieces.LIST) do
		if had.id == piece.id then
			Pieces.LIST[i] = piece
			return
		end
	end
	Pieces.LIST[#Pieces.LIST + 1] = piece
end
-- GAP: between rows and tiles. CAPTION: a caption's height, with the space below it. BREAK: after a group.
local PAGE = { GAP = 8, CAPTION = 22, BREAK = 14 }

local function Folder(piece) return "Shy" .. piece.addon end

-- Whether its addon is running and has its settings registered.
local function Ready(piece)
	if piece.core then return true end
	if not Shy.addons[piece.addon] then return false end
	local settings = Shy.Settings
	if not (settings and settings.Entry) then return false end
	for _, key in ipairs(piece.keys or { piece.key }) do
		if not settings.Entry(piece.addon, key) then return false end
	end
	return true
end

-- The pieces you can pick right now.
function Pieces.Offered()
	local out = {}
	for _, piece in ipairs(Pieces.LIST) do
		if Ready(piece) and (piece.shown == nil or piece.shown()) then out[#out + 1] = piece end
	end
	return out
end

-- Its current value. If its addon isn't running, off or the first choice.
local function Now(piece)
	if not Ready(piece) then return piece.choices and piece.choices[1].value or false end
	if piece.get then return piece.get() end
	return Shy.Settings.Value(piece.addon, piece.key) == true
end
-- Sets it, turning its addon on first if needed. Returns false if that needs a reload.
local function Put(piece, value)
	if Now(piece) == value then return true end
	if not Ready(piece) and not (Shy.Bring(Folder(piece)) and Ready(piece)) then return false end
	if piece.set then piece.set(value) else Shy.Settings.Change(piece.addon, piece.key, value and true or false) end
	return true
end

-- Features.lua sets Pieces.Picked, so that Recommended and Everything don't change what you picked yourself.
local function Picked(piece)
	if Pieces.Picked then Pieces.Picked(piece.id) end
end

-- Applies `picks` (id -> value). Returns false if some need a reload, after offering one.
local function Wear(picks)
	local waits = {}
	Shy.Settings.Batch(function()
		for _, piece in ipairs(Pieces.Offered()) do
			local value = picks[piece.id]
			if value ~= nil and not Put(piece, value) then waits[#waits + 1] = Folder(piece) end
		end
	end)
	if #waits > 0 then Shy.Reload(("%s is ready after a quick reload."):format(waits[1]), true) end
	return #waits == 0
end

-- The titles of what's turned on, for the step's brief.
local function Added(picks)
	local names = {}
	for _, piece in ipairs(Pieces.Offered()) do
		local value = picks[piece.id]
		if piece.choices then
			for _, choice in ipairs(piece.choices) do
				if choice.value == value and value ~= "game" then names[#names + 1] = choice.brief or choice.title end
			end
		elseif value then
			names[#names + 1] = piece.title
		end
	end
	return names
end

-- Adds the current value of any piece the plan doesn't have yet.
local function Fill(plan)
	plan.pieces = plan.pieces or {}
	for _, piece in ipairs(Pieces.Offered()) do
		if plan.pieces[piece.id] == nil and not piece.mirror then plan.pieces[piece.id] = Now(piece) end
	end
end

-- Returns a frame with the pieces of `list`, as tall as they need. Picks go into `plan`, and onto the screen.
-- captions: show the group names. across: switches in a row, 2 by default.
-- The frame has .rows (switches), .tiles (choices), :Refresh(), and calls .changed() after a pick if you set it.
function Pieces.Panel(parent, width, plan, list, captions, across)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	f.rows, f.tiles = {}, {}
	Fill(plan)
	across = across or 2
	local half = (width - (across - 1) * PAGE.GAP) / across
	local y = 0
	local function Lay(mine)
		local column, tall = 0, 0
		for _, piece in ipairs(mine) do
			if piece.choices then
				if column > 0 then
					column = 0
					y = y + tall + PAGE.GAP
				end
				local mine = {}
				for _, choice in ipairs(piece.choices) do
					if not choice.shown or choice.shown() then
						local tile = Shy.Setup.Tile(f, width, nil, choice.title, function()
							plan.pieces[piece.id] = choice.value
							Picked(piece)
							Put(piece, choice.value)
							f:Refresh()
							if f.changed then f.changed() end
						end)
						Shy.Hover.Glyph(tile.glyph, choice.glyph)
						tile.say:SetText(choice.say)
						tile.piece, tile.value = piece, choice.value
						mine[#mine + 1] = tile
						f.tiles[#f.tiles + 1] = tile
					end
				end
				y = y + Shy.Setup.TileRows(mine, width, y, PAGE.GAP) + PAGE.GAP
			else
				local Get = function() return plan.pieces[piece.id] == true end
				local Set = function(v)
					plan.pieces[piece.id] = v and true or false
					Picked(piece)
					Put(piece, v)
				end
				if piece.mirror then Get, Set = piece.get, piece.set end
				local row = Shy.Setup.Row(f, half, piece, Get, function(v)
					Set(v)
					f:Refresh()
					if f.changed then f.changed() end
				end)
				row:SetPoint("TOPLEFT", column * (half + PAGE.GAP), -y)
				tall = column == 0 and row:GetHeight() or math.max(tall, row:GetHeight())
				f.rows[#f.rows + 1] = row
				column = column + 1
				if column == across then
					column = 0
					y = y + tall + PAGE.GAP
				end
			end
		end
		if column > 0 then y = y + tall + PAGE.GAP end
	end
	if captions then
		local groups, seen = {}, {}
		for _, group in ipairs(GROUPS) do
			groups[#groups + 1], seen[group] = group, true
		end
		for _, piece in ipairs(list) do
			if piece.group and not seen[piece.group] then groups[#groups + 1], seen[piece.group] = piece.group, true end
		end
		for _, group in ipairs(groups) do
			local mine = {}
			for _, piece in ipairs(list) do
				if piece.group == group then mine[#mine + 1] = piece end
			end
			if #mine > 0 then
				local caption = UI.Text(f, group:upper(), UI.TYPE.note, true, C.dim)
				caption:SetPoint("TOPLEFT", 0, -y)
				y = y + PAGE.CAPTION
				Lay(mine)
				y = y + PAGE.BREAK - PAGE.GAP
			end
		end
	else
		Lay(list)
		y = y - PAGE.GAP
	end
	f:SetHeight(math.max(1, y))
	function f:Refresh()
		for _, row in ipairs(self.rows) do row:Refresh() end
		for _, tile in ipairs(self.tiles) do tile:Paint(plan.pieces[tile.piece.id] == tile.value) end
	end
	f:Refresh()
	return f
end

-- The pieces you can pick now that belong to an addon, by its suffix.
function Pieces.Of(suffix)
	local out = {}
	for _, piece in ipairs(Pieces.Offered()) do
		if piece.addon == suffix or piece.under == suffix then out[#out + 1] = piece end
	end
	return out
end

-- The pieces for the "Add more" page.
local function Loose()
	local out = {}
	for _, piece in ipairs(Pieces.Offered()) do
		if piece.core and not piece.under then out[#out + 1] = piece end
	end
	return out
end

-- The page itself. Built again when its pieces change.
local function Page(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	local laid, panel
	local function Signature()
		local ids = {}
		for _, piece in ipairs(Loose()) do ids[#ids + 1] = piece.id end
		return table.concat(ids, " ")
	end
	local function Lay()
		laid = Signature()
		if panel then panel:Hide() end
		panel = Pieces.Panel(f, width, plan, Loose(), true)
		panel:SetPoint("TOPLEFT")
		f.rows, f.tiles = panel.rows, panel.tiles
		f:SetHeight(panel:GetHeight())
	end
	function f:Refresh()
		if Signature() ~= laid then Lay() end
		panel:Refresh()
	end
	Lay()
	return f
end

if not (Shy.Setup and Shy.Setup.Step) then return end

Shy.Setup.Step({
	id = "pieces", order = 16, title = "Add more",
	ask = "What else would you like?",
	lead = "A few extras for what you turned on. Each shows on your screen right away. Come back for more or less any time.",
	-- Even when the page is skipped, this step plans, keeps and puts back all pieces, the addons' included.
	offered = function() return #Loose() > 0 end,
	brief = function(plan)
		local names = Added(plan.pieces)
		if #names == 0 then return "Nothing added" end
		return #names == 1 and names[1] or (#names .. " added")
	end,
	Plan = function(plan)
		plan.pieces = {}
		Fill(plan)
	end,
	Build = function(parent, width, plan) return Page(parent, width, plan) end,
	Shown = function(plan) Wear(plan.pieces) end,
	Run = function(plan)
		local answers = Shy.CopyTable(plan.pieces)
		-- Whatever needs a reload is applied after it, by Later.
		if Shy.Setup.Act(plan) ~= "stay" or not Wear(answers) then Shy.Setup.Wait("pieces", answers) end
		return false
	end,
	Later = function(answers) Wear(answers) end,
	Worn = function()
		local kept = {}
		for _, piece in ipairs(Pieces.Offered()) do
			if not piece.mirror then kept[piece.id] = Now(piece) end
		end
		return kept
	end,
	-- A piece that isn't in `kept` belongs to an addon you turned on during setup, so it was off.
	PutBack = function(kept)
		local back = Shy.CopyTable(kept)
		for _, piece in ipairs(Pieces.Offered()) do
			if back[piece.id] == nil and not piece.mirror then back[piece.id] = piece.choices and piece.choices[1].value or false end
		end
		Wear(back)
	end,
})
