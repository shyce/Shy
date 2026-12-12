-- What to add: a page of setup's walk, after the theme. The extras of the parts you turned on (Features.lua: the
-- swing timer, your bag slots), a few
-- words each. A pick puts it on your screen at once, so you see what it is; Finish keeps it, and anything else puts
-- back what stood. Each is a setting of its addon's own (Shy.Settings), so the Settings room holds it too, and you
-- can come back for more or less at any time. With nothing of it turned on, the page isn't walked.
local Shy = Shy
local UI = Shy.UI
local C = UI.colors

local Pieces = {}
Shy.Pieces = Pieces

-- The pieces, in the order they are offered, each under its group. A switch: its addon and setting. A choice: one of
-- a few ways (`ask`: the question they answer, said over them where the choice stands alone), each a tile (glyph,
-- title, what you get; `brief`: its name in a list of what is added; `shown`: offered only while true), read and set
-- through settings of its addon's (`get`, `set`).
Pieces.LIST = {
	-- (Your quests are the Start page's Quests row. The minimap, square or not, and every piece of the game's own in our
	-- look or redesigned, are the Windows and bars page's table: not here.)
	-- (The game's own look's metal, bronze or silver, is the theme's: two presets, Native Bronze and Native Silver.)
	-- (Every piece is yours to tick: none comes ticked but with Everything, which ticks them all. The bar frame is the
	-- theme's: every look dresses the bars, so a theme picked brings it, Chooser.lua.)
	-- (The gryphons are the Screen page's: on, and off with a layout of ours, one choice there. Not here as well.)
	{ id = "Dock.swing", group = "Your bars", addon = "Dock", key = "swing", title = "Swing timer",
		say = "A bar for each weapon while you swing.",
		desc = "A bar for each weapon takes your cast bar's spot while you swing." },
	{ id = "Bags.bagRow", group = "Your bags", addon = "Bags", key = "bagRow", title = "Bag slots",
		say = "Your bags beside your items.",
		desc = "Each bag you carry and your key ring get a slot beside your items in your bags." },
}
-- (The groups in this order; one another part brings, after them, as they come.)
local GROUPS = { "Your bars", "Your bags" }

-- An addon's own piece, offered with the rest (ShySkin's windows made new): in its group, after those there.
-- Told once; told again by id, it takes the old one's place.
function Pieces.Add(piece)
	for i, had in ipairs(Pieces.LIST) do
		if had.id == piece.id then
			Pieces.LIST[i] = piece
			return
		end
	end
	Pieces.LIST[#Pieces.LIST + 1] = piece
end
-- GAP: between two rows or tiles; CAPTION: a group's caption and the room under it; BREAK: under a group.
local PAGE = { GAP = 8, CAPTION = 22, BREAK = 14 }

-- A piece's addon, by its folder's name.
local function Folder(piece) return "Shy" .. piece.addon end

-- Its addon is here, on, and tells its settings now (the core's own: always).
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

-- The pieces this character can have: those of a part turned on (Turn on, setup's first page), whose addon tells the
-- setting. One whose addon is off waits for it to be turned on.
function Pieces.Offered()
	local out = {}
	for _, piece in ipairs(Pieces.LIST) do
		if Ready(piece) and (piece.shown == nil or piece.shown()) then out[#out + 1] = piece end
	end
	return out
end

-- What stands now (its addon off: as the game ships, off).
local function Now(piece)
	if not Ready(piece) then return piece.choices and piece.choices[1].value or false end
	if piece.get then return piece.get() end
	return Shy.Settings.Value(piece.addon, piece.key) == true
end
-- Put on the screen; its addon brought online first, should it be off. False while it waits on a reload.
local function Put(piece, value)
	if Now(piece) == value then return true end
	if not Ready(piece) and not (Shy.Bring(Folder(piece)) and Ready(piece)) then return false end
	if piece.set then piece.set(value) else Shy.Settings.Change(piece.addon, piece.key, value and true or false) end
	return true
end

-- Turn on's Everything: every piece on its own switch put on, a choice of several at its `everything` (else as it
-- is). The open setup's plan holds them too, so its Finish keeps them.
function Pieces.Everything()
	local waits = {}
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	Shy.Settings.Batch(function()
		for _, piece in ipairs(Pieces.Offered()) do
			local value = true
			if piece.kind == "choice" then value = piece.everything end
			if value ~= nil then
				if not Put(piece, value) then waits[#waits + 1] = Folder(piece) end
				if plan and plan.pieces and not piece.mirror then plan.pieces[piece.id] = value end
			end
		end
	end)
	if #waits > 0 then Shy.Reload(("%s is ready after a quick reload."):format(waits[1]), true) end
end

-- Every pick worn on the screen as `picks` holds it.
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

-- What the plan adds to the game as it ships, in the order offered: a switch on, a choice other than the game's.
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

-- The plan holds a pick for every piece offered now (one brought online since starts as it stands).
local function Fill(plan)
	plan.pieces = plan.pieces or {}
	for _, piece in ipairs(Pieces.Offered()) do
		if plan.pieces[piece.id] == nil and not piece.mirror then plan.pieces[piece.id] = Now(piece) end
	end
end

-- Pieces laid out in a frame: a choice as tiles in a row, switches two to a row (the whole row the tick), or
-- `across` to a row. captions: a caption over each group. f.rows, f.tiles; f:Refresh() paints them as the plan holds.
-- Its height is what they take.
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
				-- One of a few ways: a tile each, in as many rows as their names need (Setup's TileRows).
				local mine = {}
				for _, choice in ipairs(piece.choices) do
					if not choice.shown or choice.shown() then
						local tile = Shy.Setup.Tile(f, width, nil, choice.title, function()
							plan.pieces[piece.id] = choice.value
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

-- An addon's own pieces offered now (by its suffix): shown under its part on the first page, Turn on.
-- (A piece of the core's that a part draws, `under` it, stands with that part's: the look's metal, ShySkin's.)
function Pieces.Of(suffix)
	local out = {}
	for _, piece in ipairs(Pieces.Offered()) do
		if piece.addon == suffix or piece.under == suffix then out[#out + 1] = piece end
	end
	return out
end

-- The pieces this page holds: those of no part (the core's own). The rest stand under their part on Turn on.
local function Loose()
	local out = {}
	for _, piece in ipairs(Pieces.Offered()) do
		if piece.core and not piece.under then out[#out + 1] = piece end
	end
	return out
end

-- The page: a caption a group, its pieces under it. Laid out again when what it holds changes.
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
	id = "pieces", order = 16, title = "Add more", glyph = "shows",
	ask = "What else would you like?",
	lead = "A few extras for what you turned on. Each shows on your screen right away. Come back for more or less any time.",
	-- (Its page holds what is no part's: the rest stand under their part on Turn on. It plans, keeps and puts back
	-- every piece either way.)
	offered = function() return #Loose() > 0 end,
	brief = function(plan)
		local names = Added(plan.pieces)
		if #names == 0 then return "Nothing added" end
		return #names == 1 and names[1] or (#names .. " added")
	end,
	-- (What stands now: a piece already on stays on.)
	Plan = function(plan)
		plan.pieces = {}
		Fill(plan)
	end,
	Build = function(parent, width, plan) return Page(parent, width, plan) end,
	Lines = function(plan)
		local names = Added(plan.pieces)
		if #names == 0 then return { { text = "Nothing added", sub = "The game's own, as it is. Add any of them later in Settings." } } end
		return { { text = "Added: " .. table.concat(names, ", "):lower() } }
	end,
	Shown = function(plan) Wear(plan.pieces) end,
	Wear = function(plan) Wear(plan.pieces) end,
	Run = function(plan)
		local answers = Shy.CopyTable(plan.pieces)
		-- (One whose addon waits on the reload is put on after it, as a new profile's are.)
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
	-- (A piece of a part turned on since the window opened stood as the game has it: off.)
	PutBack = function(kept)
		local back = Shy.CopyTable(kept)
		for _, piece in ipairs(Pieces.Offered()) do
			if back[piece.id] == nil and not piece.mirror then back[piece.id] = piece.choices and piece.choices[1].value or false end
		end
		Wear(back)
	end,
})
