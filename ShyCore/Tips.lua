-- Shy.Tips: what addons add to the game's tooltips, as sections of a card. Each addon tells once what it adds; what it
-- builds for a thing is kept until it says it changed, so a tooltip the game redraws five times a second asks nothing
-- again. ShyTip draws the sections on its cards as they are (Shy.Tips.For); where no card of ShyTip's stands in for a
-- tooltip, one hook here writes them on it as lines.
--
--   Shy.Tips.Add({ id, order, kind, on, build, stamp, fresh, per })
--     id      a name for it (the monitor's clock: "tip sections: <id>")
--     order   where its sections stand among the others, lowest first (the game's own lines always lead)
--     kind    "item" (the default), "unit" or "object"
--     on      function() -> whether it adds anything now (its setting); asked each time, never kept
--     build   function(about, out): about = { tip, data, id, link, owner }; out takes what it adds (below)
--     stamp   function(about) -> a value; what it built for that thing is kept while this is the same. Give one wherever
--             you can: without it what was built is asked again every `fresh` seconds, the one way left to see it
--             change. Asked at every look: cheap, and of the thing alone where it can (an item's own count, its price)
--     fresh   seconds what it built is kept without a stamp (default 0.5)
--     per     function(about) -> a key, where what it builds depends on more than the thing (a bag slot's stack; the
--             item's link, for a build that reads its stats: sections are kept by item id, and two rolls share one);
--             its `about` has a link only where the tooltip's data gives one
--   Built again and the same (a stamp moved, or `fresh` ran out, with nothing new to say), a section keeps what it was:
--   its blocks and its sig, so a card that holds it stands as it is.
--   out, as a tooltip takes lines (read once into a card's rows, the way ShyTip reads a tooltip's: a heading made
--   with Shy.Hover.Heading starts a section, a leading picture or a mark is the row's lead, "3/5" its count):
--     out:AddLine(text, r, g, b)   out:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
--   or as a card's rows, as they are (Shy.Hover's row fields: text, color, right, rightColor, icon, seat, count...):
--     out:Section(title)   out:Row(row)   out:Text(words, color) a line of its own, wrapped (a note)
--   Shy.Tips.For(tip, data)   the sections for that tooltip's thing, a card's body blocks (each with its .sig), or nil;
--                             the list is the tooltip's own and is filled again at the next ask: read it, don't keep it
--   Shy.Tips.Lines(tip, data) the same as the lines written where no card stands in: { { left, right, color, rightColor } }
--   Shy.Tips.Drawn(fn)        fn(tip) true where a card draws the tooltip (ShyTip's): the lines aren't written there
--   Shy.Tips.Changed()        what was kept goes (a setting changed what a section says)

local Shy = Shy

local Tips = {}
Shy.Tips = Tips

local KINDS = {}       -- the game's kind of tooltip -> ours
for kind, ours in pairs({ Item = "item", Unit = "unit", Object = "object" }) do
	local value = Enum.TooltipDataType[kind]
	if value ~= nil then KINDS[value] = ours end
end
local FRESH = 0.5      -- seconds a section without a stamp is kept
local MOST = 256       -- sections kept at once, before all are let go

local providers = { item = {}, unit = {}, object = {} }
local kept, count = {}, 0   -- provider id -> the thing (its id or link) -> per -> { at, stamp, sig, blocks, lines }
local made = 0              -- what was built anew, counted: each new build's sig is its own
local drawn                 -- ShyTip's: whether its card stands in for a tooltip
local NONE = false          -- the key for a thing or a per that is nil
local EMPTY = {}            -- shared empty list for providers that emit nothing

local function Ordered(a, b)
	if (a.order or 50) ~= (b.order or 50) then return (a.order or 50) < (b.order or 50) end
	return a.id < b.id
end

function Tips.Add(def)
	assert(type(def) == "table" and def.id and def.build, "a tip section needs an id and a build")
	local list = providers[def.kind or "item"]
	for i, other in ipairs(list) do
		if other.id == def.id then
			table.remove(list, i)
			break
		end
	end
	def.build = Shy.Clocked("tip sections: " .. def.id, def.build)
	def.owner = def.owner or Shy.AddonOf(2)   -- (the addon whose file added it: none of it while that one sleeps)
	list[#list + 1] = def
	table.sort(list, Ordered)
end

function Tips.Drawn(fn) drawn = fn end

function Tips.Changed()
	wipe(kept)
	count = 0
end

-- What a provider writes: kept as lines (for a tooltip without a card) and as a card's blocks.
local Out = {}
Out.__index = Out

local function Color(r, g, b)
	if type(r) ~= "number" then return nil end
	return { r, g, b }
end

local function Blocks(out)
	local blocks = out.blocks
	if not blocks then
		blocks = {}
		out.blocks = blocks
	end
	return blocks
end

local function LinesOf(out)
	local lines = out.lines
	if not lines then
		lines = {}
		out.lines = lines
	end
	return lines
end

local function Rows(out)
	local rows = out.rows
	if not rows then
		rows = {}
		out.rows = rows
		local blocks = Blocks(out)
		blocks[#blocks + 1] = { rows = rows }
	end
	return rows
end

-- A line read as ShyTip reads another addon's: a blank ends a section, a heading starts one, a leading picture or
-- a mark is the row's lead, "3/5" its count.
local function Read(out, left, right, color, rightColor)
	if type(left) ~= "string" or issecretvalue(left) then return end
	local Hover = Shy.Hover
	if right == "" then right = nil end
	if (left == "" or left == " ") and not right then
		out.rows = nil
	elseif not right and Hover and Hover.Headed(left) then
		out.rows = {}
		local blocks = Blocks(out)
		blocks[#blocks + 1] = { title = left, rows = out.rows }
	else
		local blanks = #left:match("^ *")
		local words = left:sub(blanks + 1)
		local mark, rest
		if Hover then mark, rest = Hover.Lead(words) end
		if mark then words = rest end
		local row = { text = words, indent = math.floor(blanks / 3), color = color, right = right, rightColor = rightColor }
		if mark then row.seat = mark end
		if Hover then Hover.Tally(row) end
		local rows = Rows(out)
		rows[#rows + 1] = row
	end
end

function Out:AddLine(text, r, g, b)
	local color = Color(r, g, b)
	if self.wantLines then
		local lines = LinesOf(self)
		lines[#lines + 1] = { text, nil, color }
	end
	Read(self, text, nil, color)
end

function Out:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
	local color, rightColor = Color(lr, lg, lb), Color(rr, rg, rb)
	if self.wantLines then
		local lines = LinesOf(self)
		lines[#lines + 1] = { left, right, color, rightColor }
	end
	Read(self, left, right, color, rightColor)
end

function Out:Section(title)
	self.rows = {}
	local blocks = Blocks(self)
	blocks[#blocks + 1] = { title = title, rows = self.rows }
	if self.wantLines then
		local lines = LinesOf(self)
		local dim = Shy.UI.colors.dim
		lines[#lines + 1] = { " " }
		lines[#lines + 1] = { Shy.Hover.Heading(title), nil, dim }
	end
end

function Out:Row(row)
	local rows = Rows(self)
	rows[#rows + 1] = row
	if self.wantLines then
		local lines = LinesOf(self)
		local lead = row.icon and ("|T" .. tostring(row.icon) .. ":0|t ") or ""
		lines[#lines + 1] = { (" "):rep((row.indent or 0) * 3) .. lead .. (row.text or ""), row.right, row.color, row.rightColor }
	end
end

function Out:Text(words, color)
	self.rows = nil
	local blocks = Blocks(self)
	blocks[#blocks + 1] = { text = words, color = color }
	if self.wantLines then
		local lines = LinesOf(self)
		lines[#lines + 1] = { " " }
		lines[#lines + 1] = { words, nil, color }
	end
end

-- The thing a tooltip shows: { tip, data, id, link, owner, kind }, or nil for one we don't add to. Asked at every
-- look at a tooltip, so it is read into one table used again; a provider's build is given a copy of its own (Given).
local scratch = {}
local function About(tip, data)
	-- (The tooltips sections are added to: the mouse's, and a clicked link's.)
	if not (tip == GameTooltip or tip == ItemRefTooltip) or issecretvalue(data) or type(data) ~= "table" then return nil end
	local kind = data.type
	if issecretvalue(kind) or not KINDS[kind] then return nil end
	local id = data.id
	if issecretvalue(id) then id = nil end
	local link = data.hyperlink
	if issecretvalue(link) then link = nil end
	local guid = data.guid
	if issecretvalue(guid) then return nil end   -- (the game keeps the thing itself back: nothing is said of it)
	if id == nil and not link and kind == Enum.TooltipDataType.Item and type(guid) == "string" then
		link = C_Item.GetItemLinkByGUID(guid)
	end
	local owner = tip:GetOwner()
	if issecretvalue(owner) then owner = nil end
	scratch.tip, scratch.data, scratch.id, scratch.link, scratch.owner, scratch.guid, scratch.kind = tip, data, id, link, owner, guid, KINDS[kind]
	return scratch
end

-- What a provider's build is given: the thing, an item's link found by its GUID where the data has none.
-- Reuses a single scratch table for non-nested builds so providers that emit nothing allocate zero tables.
local givenScratch = {}
local scratchOut = setmetatable({}, Out)
local building = false

local function Given(about, target)
	local link = about.link
	if not link and about.kind == "item" and type(about.guid) == "string" then link = C_Item.GetItemLinkByGUID(about.guid) end
	target.tip, target.data, target.id, target.link, target.owner, target.kind = about.tip, about.data, about.id, link, about.owner, about.kind
	return target
end

-- Whether two builds say the same: their tables alike all through, functions taken as alike, a block's sig left out.
-- A secret anywhere is a change.
local DEEP = 8
local function Same(a, b, depth)
	if issecretvalue(a) or issecretvalue(b) then return false end
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b or (type(a) == "function" and type(b) == "function")
	end
	if a == b then return true end
	if depth > DEEP then return false end
	local n = 0
	for k, v in pairs(a) do
		if issecretvalue(k) then return false end
		if k ~= "sig" then
			n = n + 1
			if not Same(v, b[k], depth + 1) then return false end
		end
	end
	for k in pairs(b) do
		if k ~= "sig" then n = n - 1 end
	end
	return n == 0
end

-- One provider's sections for a thing, from what was kept or built now.
local function Built(def, about, wantLines)
	local hasPer = def.per ~= nil
	local per
	if hasPer then
		per = def.per(about)
		if per == nil then per = NONE end
	end
	local thing = about.id or about.link
	if thing == nil then thing = NONE end
	local stamp = def.stamp and def.stamp(about)
	local mine = kept[def.id]
	if not mine then
		mine = {}
		kept[def.id] = mine
	end
	local pers, entry
	if hasPer then
		pers = mine[thing]
		if pers then entry = pers[per] end
	else
		entry = mine[thing]
	end
	local now = GetTime()
	if entry and (not wantLines or entry.lines ~= nil) then
		if def.stamp then
			if entry.stamp == stamp then return entry end
		elseif now - entry.at < (def.fresh or FRESH) then
			return entry
		end
	end
	local nested = building
	local out = nested and setmetatable({}, Out) or scratchOut
	local arg = nested and {} or givenScratch
	out.blocks, out.lines, out.rows, out.wantLines = nil, nil, nil, wantLines == true
	building = true
	local ok, err = pcall(def.build, Given(about, arg), out)
	building = nested
	local builtBlocks = out.blocks or EMPTY
	local builtLines = wantLines and (out.lines or EMPTY) or nil
	if not nested then
		out.blocks, out.lines, out.rows = nil, nil, nil
		arg.tip, arg.data, arg.id, arg.link, arg.owner, arg.kind = nil, nil, nil, nil, nil, nil
	end
	if not ok then geterrorhandler()(err) end
	-- (The same as before: what was kept stands, its sig and all.)
	if entry and (not wantLines or (entry.lines ~= nil and Same(builtLines, entry.lines, 1)))
		and Same(builtBlocks, entry.blocks, 1) then
		entry.at, entry.stamp = now, stamp
		return entry
	end
	if not entry then
		count = count + 1
		if count > MOST then
			wipe(kept)
			count = 1
			mine = {}
			kept[def.id] = mine
			pers = nil
		end
	end
	-- (A block says what it is by its provider and build: a card that holds it signs it so, not by its rows.)
	if #builtBlocks > 0 then
		made = made + 1
		local sig = def.id .. "\031" .. made
		for i = 1, #builtBlocks do builtBlocks[i].sig = sig .. "\031" .. i end
	end
	entry = { at = now, stamp = stamp, blocks = builtBlocks, lines = builtLines }
	if hasPer then
		if not pers then
			pers = {}
			mine[thing] = pers
		end
		pers[per] = entry
	else
		mine[thing] = entry
	end
	return entry
end

-- The addon a section is of, by its folder's name (nil: the core's, or one not in the family's order).
local owners = {}
local function Owner(name)
	if owners[name] == nil then
		owners[name] = false
		for _, a in ipairs(Shy.order) do
			if a.name == name then owners[name] = a end
		end
	end
	return owners[name] or nil
end

-- Whether a provider adds anything now: its addon awake, its setting on.
local function Wanted(def)
	local a = def.owner and def.owner ~= "ShyCore" and Owner(def.owner)
	return not (a and Shy.Asleep(a)) and (def.on == nil or def.on())
end

local function Each(about, fn, wantLines)
	for _, def in ipairs(providers[about.kind]) do
		if Wanted(def) then fn(Built(def, about, wantLines)) end
	end
end

-- (Asked at every look at a card: filled in place, one list a tooltip.)
local listed = setmetatable({}, { __mode = "k" })
function Tips.For(tip, data)
	local about = About(tip, data)
	if not about then return nil end
	local blocks = listed[tip]
	if not blocks then
		blocks = {}
		listed[tip] = blocks
	end
	local n = 0
	for _, def in ipairs(providers[about.kind]) do
		if Wanted(def) then
			local list = Built(def, about, false).blocks
			for i = 1, #list do
				n = n + 1
				blocks[n] = list[i]
			end
		end
	end
	for i = #blocks, n + 1, -1 do blocks[i] = nil end
	return n > 0 and blocks or nil
end

function Tips.Lines(tip, data)
	local about = About(tip, data)
	if not about then return nil end
	local lines = {}
	Each(about, function(entry)
		for _, line in ipairs(entry.lines) do lines[#lines + 1] = line end
	end, true)
	return lines
end

-- Where no card stands in for the tooltip (ShyTip off, or a tooltip it leaves the game's): the sections as lines.
local function Write(tip, data)
	if tip:IsForbidden() or tip:GetPrimaryTooltipData() ~= data then return end
	if drawn and drawn(tip) then return end
	local about = About(tip, data)
	if not about then return end
	Each(about, function(entry)
		for _, line in ipairs(entry.lines) do
			local text, right, color, rightColor = line[1], line[2], line[3], line[4]
			color, rightColor = color or Shy.UI.colors.text, rightColor or Shy.UI.colors.text
			if right then
				tip:AddDoubleLine(text, right, color[1], color[2], color[3], rightColor[1], rightColor[2], rightColor[3])
			else
				tip:AddLine(text, color[1], color[2], color[3], true)
			end
		end
	end, true)
end

Shy:On("SHY_LOGIN", function()
	for kind in pairs(KINDS) do Shy.OnTip(kind, "sections", Write) end
	if Shy.Memory then Shy.Memory.Cache("tip sections", Tips.Changed, function() return count end) end
end)
