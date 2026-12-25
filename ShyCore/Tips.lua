-- Shy.Tips: sections that addons add to the game's tooltips. Each addon registers a build function, and its result is
-- cached because the game redraws a tooltip about five times a second. ShyTip draws the sections on its cards
-- (Tips.For). A tooltip without a card gets them as plain lines (Write).
--
--   Shy.Tips.Add({ id, order, kind, on, build, stamp, fresh, per })
--     id      a unique name. Adding the same id again replaces it. Shy Monitor lists it as "tip sections: <id>"
--     order   lowest first, below the game's lines (default 50)
--     kind    "item" (default), "unit" or "object"
--     on      function() -> whether to show it now. Never cached
--     build   function(about, out). about = { tip, data, id, link, owner }. Add to `out`, described below
--     stamp   function(about) -> any value. The cached result is used while this stays the same. It runs on every
--             redraw, so keep it cheap and specific to this item. Without a stamp, it builds again every `fresh` seconds
--     fresh   default 0.5
--     per     function(about) -> an extra cache key. The cache goes by item id, so give a `per` if the result also
--             depends on the stack, or on the link (two rolls of an item share an id). about.link can be nil here
--   If a new build comes out the same, the old blocks and their sig are kept, so a card that shows them isn't redrawn.
--
--   `out` takes tooltip lines. They become card rows: Shy.Hover.Heading text starts a section, a leading icon becomes
--   the row's icon, and "3/5" becomes its count.
--     out:AddLine(text, r, g, b)   out:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
--   Or card rows directly, with Shy.Hover's row fields (text, color, right, rightColor, icon, seat, count...):
--     out:Section(title)   out:Row(row)   out:Text(words, color) for a wrapped note
--
--   Shy.Tips.For(tip, data)   the sections as card body blocks, each with a `sig` that changes with its content, or nil.
--                             The next call for this tooltip refills the same list, so don't keep it
--   Shy.Tips.Lines(tip, data) the same as tooltip lines: { { left, right, color, rightColor } }, or nil
--   Shy.Tips.Drawn(fn)        fn(tip) returns true if a card draws this tooltip, so no lines are added to it
--   Shy.Tips.Changed()        empties the cache, for when a setting changes what sections say

local Shy = Shy

local Tips = {}
Shy.Tips = Tips

local KINDS = {}       -- Enum.TooltipDataType value -> "item", "unit" or "object"
for kind, ours in pairs({ Item = "item", Unit = "unit", Object = "object" }) do
	local value = Enum.TooltipDataType[kind]
	if value ~= nil then KINDS[value] = ours end
end
local FRESH = 0.5      -- seconds
local MOST = 256       -- the cache is emptied past this many entries

local providers = { item = {}, unit = {}, object = {} }
-- kept[provider id][id, link or GUID] is an entry { at, stamp, blocks, lines }, or a table of entries by `per` key.
local kept, count = {}, 0
local made = 0              -- counts new builds, to make each sig unique
local drawn                 -- ShyTip's function from Tips.Drawn
local NONE = false          -- stands for nil as a table key
local EMPTY = {}            -- shared by builds that add nothing. Never write to it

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
	def.owner = def.owner or Shy.AddonOf(2)   -- the addon that called this, so Wanted can skip it while it's off
	list[#list + 1] = def
	table.sort(list, Ordered)
end

function Tips.Drawn(fn) drawn = fn end

function Tips.Changed()
	wipe(kept)
	count = 0
end

-- The `out` that build functions add to. It collects card blocks, and tooltip lines too when wantLines is set.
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

-- Turns a tooltip line into a card row. A blank line ends the section and a heading starts one. ShyTip reads other
-- addons' lines the same way.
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

-- Returns what a tooltip shows as { tip, data, id, link, owner, guid, kind }, or nil if sections don't go on it.
-- Every call returns the same table, since this runs on every redraw.
local scratch = {}
local function About(tip, data)
	if not (tip == GameTooltip or tip == ItemRefTooltip) or issecretvalue(data) or type(data) ~= "table" then return nil end
	local kind = data.type
	if issecretvalue(kind) or not KINDS[kind] then return nil end
	local id = data.id
	if issecretvalue(id) then id = nil end
	local link = data.hyperlink
	if issecretvalue(link) then link = nil end
	local guid = data.guid
	if issecretvalue(guid) then return nil end
	if id == nil and not link and kind == Enum.TooltipDataType.Item and type(guid) == "string" then
		link = C_Item.GetItemLinkByGUID(guid)
	end
	local owner = tip:GetOwner()
	if issecretvalue(owner) then owner = nil end
	scratch.tip, scratch.data, scratch.id, scratch.link, scratch.owner, scratch.guid, scratch.kind = tip, data, id, link, owner, guid, KINDS[kind]
	return scratch
end

-- Builds share one `about` and one `out`. A build that runs inside another gets new ones (`building`).
local givenScratch = {}
local scratchOut = setmetatable({}, Out)
local building = false

-- Fills in the `about` for a build. Unlike the one stamp and per get, it finds a missing item link by GUID.
local function Given(about, target)
	local link = about.link
	if not link and about.kind == "item" and type(about.guid) == "string" then link = C_Item.GetItemLinkByGUID(about.guid) end
	target.tip, target.data, target.id, target.link, target.owner, target.kind = about.tip, about.data, about.id, link, about.owner, about.kind
	return target
end

-- Whether two builds have the same content. Any two functions count as equal, `sig` is ignored, and a secret value
-- counts as different.
local DEEP = 8   -- levels of tables. Deeper ones count as different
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

-- Returns a provider's cache entry for `about`, building it if needed. entry.lines is nil unless wantLines was set.
local function Built(def, about, wantLines)
	local hasPer = def.per ~= nil
	local per
	if hasPer then
		per = def.per(about)
		if per == nil then per = NONE end
	end
	local thing = about.id or about.link or about.guid   -- a unit has only a GUID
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
	-- Same content: keep the old entry, so the sig doesn't change.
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
	-- Cards compare this instead of every row.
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

-- Returns the addon with this folder name, or nil if it isn't in Shy.order.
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

local function Wanted(def)
	local a = def.owner and def.owner ~= "ShyCore" and Owner(def.owner)
	return not (a and Shy.Asleep(a)) and (def.on == nil or def.on())
end

local function Each(about, fn, wantLines)
	for _, def in ipairs(providers[about.kind]) do
		if Wanted(def) then fn(Built(def, about, wantLines)) end
	end
end

-- Runs on every redraw, so each tooltip has one list that is refilled.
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

-- Adds the sections as lines to a tooltip that has no ShyTip card.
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
