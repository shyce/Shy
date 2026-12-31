-- A grid of slots, either live (following the game's bags) or stored (showing saved slot strings).
--   grid:SetBags({ 0, 1, ... })                    live
--   grid:SetLists({ slots, ... }, guid, source)    stored
--   grid.columns / grid.rows fix the shape (set before either). grid.least is a minimum row count
--   grid.prefer is the column count the player chose, kept within Grid.Columns. Changing only it slides the
--     slots (grid:Lay) and reads nothing again.
--   grid:Morph(from, to, f) draws the slots a fraction f of the way between two column counts.
--   grid.order(bags, sizes) returns every slot as { bag, slot } in layout order. grid.sort names that order.
--     With grid.apart, special bags' slots follow the rest in a run per kind. The keys are always the last run.
--     The order is read only on Build, so slots don't move under the mouse. grid:Settled() turns false once
--     a new Build would lay them out differently.
--   grid:Filter(test), grid:Room() (free, total), grid:Shape() (columns, rows), grid.onChange
--   grid:Down(columns) the rows the slots take at that many columns. grid.gap is the height the run names
--     add on top of the rows
-- A live slot is a game item button (Tile.lua), one per bag slot for good (grid.where). It's made, assigned and
-- seated out of combat only. Doing any of that in combat taints the click or clears it off the window, so combat
-- only paints. What combat stopped catches up on PLAYER_REGEN_ENABLED (grid.pending).
-- While closed, a live grid only keeps its seats, so nothing is read for a window nobody sees.

local ADDON, ns = ...
local Tile = ns.Tile
local UI = Shy.UI

local Grid = {}
ns.Grid = Grid

local KEYS = Enum.BagIndex.Keyring
local STEP = Tile.SIZE + Tile.GAP
local MOST, LEAST = 10, 4   -- most columns; fewest columns, and rows filled before widening
local CAPTION = 14          -- height above a separate run, for its name
Grid.SLIDE = 0.16           -- seconds a slot takes to slide to a new place as the grid is reshaped
Grid.CAPTION = CAPTION

local Methods = {}

local function Key(bag, slot)
	return bag * 1000 + slot
end

-- GetKeyRingSize is the key ring's used length, not its mostly empty capacity. Returns nil when the count
-- can't be read (a secret value, or a bank tab asked for away from the banker). So it's never mistaken for
-- an empty bag.
local function Size(bag)
	local ok, n = pcall(bag == KEYS and GetKeyRingSize or C_Container.GetContainerNumSlots, bag)
	if not ok or type(n) ~= "number" or issecretvalue(n) then return nil end
	return n
end

-- Layout keys. Held covers bags, shape and sort. Asked adds the chosen column count, which only moves slots.
local function Held(self)
	return table.concat(self.bags or {}, ",") .. "|" .. tostring(self.rows) .. "|" .. tostring(self.columns) .. "|" .. tostring(self.sort)
		.. "|" .. tostring(self.apart)
end

local function Asked(self)
	return Held(self) .. "|" .. tostring(self.prefer)
end

-- Queues work that combat stopped. It runs once combat ends.
local function Queue(self)
	self.pending = true
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- True while a live slot must not be made, moved, shown, hidden or assigned its bag. Doing any of that in combat
-- clears it off the window for the rest of combat, or taints its click.
local function Frozen(self)
	return self.live and InCombatLockdown()
end

function Methods:SetBags(bags)
	self.bags = bags
	if Asked(self) == self.laid then return end
	if self.count > 0 and Held(self) == self.held then
		self:Lay(self:IsVisible())
	else
		self:Build()
	end
end

local function Same(a, b)
	if not a or not b or #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end

function Methods:SetLists(lists, guid, source)
	local same = self.count > 0 and guid == self.guid and source == self.source and Same(lists, self.lists)
		and Held(self) == self.held
	self.lists, self.guid, self.source = lists, guid, source
	if same and Asked(self) ~= self.laid then
		self:Lay(true)
	else
		self:Build()
	end
end

-- The fewest and most columns n slots may use. The title and footer need LEAST columns. LEAST rows are filled
-- before a grid widens, so the widest shape is LEAST rows tall.
function Grid.Columns(n)
	return LEAST, math.max(LEAST, math.ceil(n / LEAST))
end

-- The rows n slots take with `columns` across. A separate run starts on a new row.
local function Down(self, n, columns)
	local spans, rows = self.spans, 0
	if spans and #spans > 1 then
		for _, span in ipairs(spans) do rows = rows + math.ceil(span.count / columns) end
	else
		rows = math.ceil(n / columns)
	end
	return math.max(self.least or 1, rows)
end

local function Fit(self, n)
	local columns, rows
	-- The key ring's slots don't count toward the bags' width. Its run only adds rows under them.
	local body = n - (self.sizes and self.sizes[KEYS] or 0)
	if self.columns then
		columns = self.columns
	elseif self.rows then
		columns = math.max(1, math.ceil(n / self.rows))
	elseif self.prefer then
		local least, most = Grid.Columns(body)
		columns = math.max(least, math.min(most, self.prefer))
	else
		columns = math.max(LEAST, math.min(MOST, math.ceil(body / LEAST)))
	end
	rows = self.rows or Down(self, n, columns)
	return columns, rows
end

-- Returns columns and rows for n slots: as close to `prefer` columns as n slots allow, or the default shape when nil.
function Grid.Fit(n, prefer)
	return Fit({ prefer = prefer }, n)
end

-- Each slot's position is kept here by its index, not on the slot (a live one is the game's button).
-- { x, y } is its place. While it slides, { fromX, fromY } is where it started and { nowX, nowY } where it is.
local function Put(self, tile, x, y)
	if Frozen(self) then return end
	tile:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
end

local function PlaceAt(self, tile, n, x, y, slide)
	if Frozen(self) then return end
	local at = self.at[n]
	if slide and at then
		at.fromX, at.fromY = at.nowX or at.x, at.nowY or at.y
		at.x, at.y = x, y
	else
		self.at[n] = { x = x, y = y }
		tile:ClearAllPoints()
		Put(self, tile, x, y)
	end
	tile:Show()
end

local function Place(self, tile, n, columns, slide)
	local cell = n - 1
	PlaceAt(self, tile, n, (cell % columns) * STEP, math.floor(cell / columns) * STEP, slide)
end

-- The name over a separate run. Made as needed and kept. y is the middle of its line, measured down from the top.
local function Caption(self, k, span, y)
	self.heads = self.heads or {}
	local head = self.heads[k]
	if not head then
		head = { text = UI.Text(self, "", UI.TYPE.tiny, true, UI.colors.dim), rule = self:CreateTexture(nil, "ARTWORK") }
		head.text:SetWordWrap(false)
		head.rule:SetHeight(1)
		UI.Paint(head.rule, UI.colors.border, 0.9)
		self.heads[k] = head
	end
	if head.name ~= span.name or head.color ~= span.color then
		head.name, head.color = span.name, span.color
		head.text:SetText(span.name:upper())
		Shy.Theme.Ink(head.text, span.color)
	end
	head.text:ClearAllPoints()
	head.text:SetPoint("LEFT", self, "TOPLEFT", 1, -y)
	head.rule:ClearAllPoints()
	head.rule:SetPoint("LEFT", self, "TOPLEFT", head.text:GetStringWidth() + 8, -y)
	head.rule:SetPoint("RIGHT", self, "TOPRIGHT", 0, -y)
	head.text:Show()
	head.rule:Show()
end

local function HideCaptions(self, from)
	local heads = self.heads
	for k = from, heads and #heads or 0 do
		heads[k].text:Hide()
		heads[k].rule:Hide()
	end
end

-- Puts every slot in place from the top left. A separate run starts a new row under its name. Sets grid.gap.
local function Stand(self, columns, rows, slide)
	local spans = self.spans
	local runs = spans and #spans or 1
	local row, gap = 0, 0
	for k = 1, runs do
		local first, count = 1, self.count
		if spans then first, count = spans[k].first, spans[k].count end
		local down = runs == 1 and rows or math.ceil(count / columns)
		if k > 1 then
			Caption(self, k - 1, spans[k], row * STEP + gap + (CAPTION - Tile.GAP) / 2)
			gap = gap + CAPTION
		end
		for i = 1, count do
			local cell, n = i - 1, first + i - 1
			PlaceAt(self, self.tiles[n], n, (cell % columns) * STEP, (row + math.floor(cell / columns)) * STEP + gap, slide)
		end
		row = row + down
	end
	HideCaptions(self, runs)
	self.gap = gap
end

-- Puts every slot in place at once, ending any slide.
local function Arrive(self)
	self:SetScript("OnUpdate", nil)
	if not self.sliding then return end
	-- Still sliding when combat starts, so leave every button where it is. Snapping it now would clear it.
	if Frozen(self) then
		self.sliding = nil
		self:UnregisterEvent("PLAYER_REGEN_DISABLED")
		Queue(self)
		return
	end
	self.sliding = nil
	if self.live then self:UnregisterEvent("PLAYER_REGEN_DISABLED") end
	for n = 1, self.count do
		local at = self.at[n]
		if at and at.fromX then
			at.fromX, at.fromY, at.nowX, at.nowY = nil, nil, nil, nil
			Put(self, self.tiles[n], at.x, at.y)
		end
	end
end

local function Slide(self, elapsed)
	if Frozen(self) then
		Arrive(self)
		return
	end
	local t = math.min(1, self.sliding + elapsed / Grid.SLIDE)
	if t >= 1 then
		Arrive(self)
		return
	end
	self.sliding = t
	local left = 1 - t
	local eased = 1 - left * left * left   -- fast start, soft landing
	for n = 1, self.count do
		local at = self.at[n]
		if at and at.fromX then
			at.nowX, at.nowY = at.fromX + (at.x - at.fromX) * eased, at.fromY + (at.y - at.fromY) * eased
			Put(self, self.tiles[n], at.nowX, at.nowY)
		end
	end
end

-- The same slots in another shape. Each slides to its new place. Nothing is read or painted again.
function Methods:Lay(slide)
	if Frozen(self) then
		Queue(self)
		return
	end
	local columns, rows = Fit(self, self.count)
	self.laid, self.held = Asked(self), Held(self)
	Stand(self, columns, rows, slide)
	self.across, self.down = columns, rows
	self:SetSize(columns * STEP - Tile.GAP, rows * STEP - Tile.GAP + self.gap)
	-- A live slot is the game's button and can't move in combat. A slide stops where it is.
	if slide and not InCombatLockdown() then
		if self.live and not self.sliding then self:RegisterEvent("PLAYER_REGEN_DISABLED") end
		self.sliding = 0
		self:SetScript("OnUpdate", Slide)
	else
		self.sliding = self.sliding or 0
		Arrive(self)
	end
end

-- Draws each slot a fraction `f` of the way from its place at `from` columns to its place at `to`. A dragged edge
-- drives it. Nothing is read or painted.
function Methods:Morph(from, to, f)
	if Frozen(self) then return end
	Arrive(self)
	local total = self.count
	local fromRows, toRows = Down(self, total, from), Down(self, total, to)
	local spans = self.spans
	local runs = spans and #spans or 1
	local rowA, rowB, gap = 0, 0, 0
	for k = 1, runs do
		local first, count = 1, total
		if spans then first, count = spans[k].first, spans[k].count end
		local downA = runs == 1 and fromRows or math.ceil(count / from)
		local downB = runs == 1 and toRows or math.ceil(count / to)
		if k > 1 then
			Caption(self, k - 1, spans[k], (rowA + (rowB - rowA) * f) * STEP + gap + (CAPTION - Tile.GAP) / 2)
			gap = gap + CAPTION
		end
		for i = 1, count do
			local a, b, n = i - 1, i - 1, first + i - 1
			local ax, ay = (a % from) * STEP, (rowA + math.floor(a / from)) * STEP
			local at = self.at[n]
			at.x, at.y = ax + ((b % to) * STEP - ax) * f, ay + ((rowB + math.floor(b / to)) * STEP - ay) * f + gap
			Put(self, self.tiles[n], at.x, at.y)
		end
		rowA, rowB = rowA + downA, rowB + downB
	end
	self:SetSize((from + (to - from) * f) * STEP - Tile.GAP, (fromRows + (toRows - fromRows) * f) * STEP - Tile.GAP + gap)
end

function Methods:Down(columns)
	return Down(self, self.count, columns)
end

-- Assigns one permanent button to every bag slot. When a slot is gone its button is hidden and kept. Only out of
-- combat; slots missed in combat are assigned when it ends. Returns the slots assigned and whether any changed, or
-- nil when the bags can't be read, or when nothing was ever seated and combat is on.
local function Seat(self)
	local sizes, total = {}, 0
	for _, bag in ipairs(self.bags) do
		local n = Size(bag)
		if n == nil then
			if InCombatLockdown() then Queue(self) end
			return nil
		end
		sizes[bag] = n
		total = total + n
	end
	local same = self.seated ~= nil
	if same then
		for bag, n in pairs(sizes) do
			if self.sizes[bag] ~= n then same = false end
		end
		for bag in pairs(self.sizes) do
			if sizes[bag] == nil then same = false end
		end
	end
	if same then return total, false end
	if InCombatLockdown() then
		Queue(self)
		return self.seated, false
	end
	for key, tile in pairs(self.where) do
		local bag, slot = Tile.At(tile)
		if slot > (sizes[bag] or 0) then
			self.where[key], self.spare[key] = nil, tile
			tile:Hide()
		end
	end
	for _, bag in ipairs(self.bags) do
		for slot = 1, sizes[bag] do
			local key = Key(bag, slot)
			if not self.where[key] then
				local tile = self.spare[key]
				self.spare[key] = nil
				if not tile then
					tile = Tile.Live(self)
					Tile.Assign(tile, bag, slot)
				end
				self.where[key] = tile
			end
		end
	end
	self.sizes, self.seated = sizes, total
	return total, true
end

-- True once every slot in `bags` already has a live button (seated or kept aside).
function Methods:IsWarm(bags)
	local where, spare = self.where, self.spare
	if not (where and spare) then return false end
	for _, bag in ipairs(bags) do
		for slot = 1, Size(bag) or 0 do
			local key = Key(bag, slot)
			if not (where[key] or spare[key]) then return false end
		end
	end
	return true
end

-- Makes buttons ahead of time, out of combat: one for each slot of these bags that has none, kept aside until it's
-- seated. At most `most` of them, and none once debugprofilestop() reaches `stop`. Returns true once every slot
-- has one, and how many were made in this turn.
function Methods:Ahead(bags, most, stop)
	if InCombatLockdown() then return false, 0 end
	local made = 0
	local where, spare = self.where, self.spare
	for _, bag in ipairs(bags) do
		for slot = 1, Size(bag) or 0 do
			local key = Key(bag, slot)
			if not (where[key] or spare[key]) then
				if made >= most or debugprofilestop() >= stop then return false, made end
				local tile = Tile.Live(self)
				Tile.Assign(tile, bag, slot)
				tile:Hide()
				spare[key] = tile
				made = made + 1
			end
		end
	end
	return true, made
end

-- Special bags and the key ring, by bag: { color, name, plural } (BagBar.Kind). Live grids only. A stored grid
-- can't look these up.
local function Kinds(self)
	local kind = ns.BagBar and ns.BagBar.Kind
	local colors, names, many = {}, {}, {}
	if not (self.live and kind) then return colors, names, many end
	for _, bag in ipairs(self.bags or {}) do colors[bag], names[bag], many[bag] = kind(bag) end
	return colors, names, many
end

-- A kind's color as a slot's well. It's deep so the item still reads (one table per color, kept).
local DEEP = 0.26
local deep = {}
local function Deep(color)
	if not color then return nil end
	if not deep[color] then deep[color] = { color[1] * DEEP, color[2] * DEEP, color[3] * DEEP } end
	return deep[color]
end

-- Splits the list into runs. Ordinary bags come first. With grid.apart, each special kind gets a run in the order
-- its first slot came, whatever the sort. The keys come last either way. Returns the list in that order and its
-- runs ({ first, count, name, color }, ordinary first). With nothing to separate, returns the list as it came and
-- no runs. bagOf(entry) is an entry's bag.
local function Runs(self, list, bagOf)
	local colors, names, many = Kinds(self)
	if not self.apart then names = { [KEYS] = names[KEYS] } end
	if next(names) == nil then return list end
	local out, runs, byName = {}, {}, {}
	for _, entry in ipairs(list) do
		local bag = bagOf(entry)
		local name = names[bag]
		if name then
			local run = byName[name]
			if not run then
				run = { list = {}, bags = {}, held = 0, name = name, many = many[bag], color = colors[bag], keys = bag == KEYS }
				byName[name] = run
				runs[#runs + 1] = run
			end
			if not run.bags[bag] then
				run.bags[bag] = true
				run.held = run.held + 1
			end
			run.list[#run.list + 1] = entry
		else
			out[#out + 1] = entry
		end
	end
	if #runs == 0 then return list end
	-- The keys' run goes last, wherever a sort put its first key.
	for at, run in ipairs(runs) do
		if run.keys and at < #runs then
			table.remove(runs, at)
			runs[#runs + 1] = run
			break
		end
	end
	local spans = { { first = 1, count = #out } }
	for _, run in ipairs(runs) do
		spans[#spans + 1] = { first = #out + 1, count = #run.list, name = run.held > 1 and run.many or run.name, color = run.color }
		for _, entry in ipairs(run.list) do out[#out + 1] = entry end
	end
	return out, spans
end

-- The runs as a string, to tell when they change even though no slot moved (a bag swapped for another kind).
local function Told(spans)
	local out = ""
	for _, span in ipairs(spans or {}) do out = out .. span.first .. ":" .. tostring(span.name) .. ";" end
	return out
end

local function PlaceBag(place) return place[1] end
local function TileBag(tile) return (Tile.At(tile)) end

-- The seated buttons in layout order, and their runs. A sort that misses a slot or names an unseated one falls
-- back to bag order.
local function Arrange(self)
	local list
	local places = self.order and self.order(self.bags, self.sizes)
	if places and #places == self.seated then
		list = {}
		for _, place in ipairs(places) do
			local tile = self.where[Key(place[1], place[2])]
			if not tile then
				list = nil
				break
			end
			list[#list + 1] = tile
		end
	end
	if not list then
		list = {}
		for _, bag in ipairs(self.bags) do
			for slot = 1, self.sizes[bag] do list[#list + 1] = self.where[Key(bag, slot)] end
		end
	end
	return Runs(self, list, TileBag)
end

local function SameOrder(self, list)
	if #list ~= self.count then return false end
	for i, tile in ipairs(list) do
		if self.tiles[i] ~= tile then return false end
	end
	return true
end

-- Stored slots: plain frames, one per saved slot string, made as needed.
local function BuildStored(self)
	local total = 0
	for _, list in ipairs(self.lists or {}) do total = total + #list end
	self.pending = nil
	Arrive(self)
	self.laid, self.held = Asked(self), Held(self)
	self.spans, self.gap = nil, 0
	local columns, rows = Fit(self, total)
	local n = 0
	for _, list in ipairs(self.lists or {}) do
		for _, slot in ipairs(list) do
			n = n + 1
			local tile = self.tiles[n]
			if not tile then
				tile = Tile.Plain(self)
				self.tiles[n] = tile
			end
			Place(self, tile, n, columns)
			Tile.Show(tile, slot, self.guid, self.source)
		end
	end
	for i = n + 1, #self.tiles do self.tiles[i]:Hide() end
	self.count, self.across, self.down = n, columns, rows
	self:SetSize(columns * STEP - Tile.GAP, rows * STEP - Tile.GAP)
	self:Paint()
end

-- Out of combat, live slots are seated, ordered and laid out, then painted while shown. In combat they're only
-- painted. The rest waits for combat to end.
function Methods:Build()
	if not self.live then return BuildStored(self) end
	if not self.bags then return end
	local total, reseated = Seat(self)
	if total == nil then return end
	if self.pending and Frozen(self) then
		if self:IsVisible() then self:Paint() end
		return
	end
	local list, spans = Arrange(self)
	local asked, told = Asked(self), Told(spans)
	if reseated or self.pending or asked ~= self.laid or told ~= self.told or not SameOrder(self, list) then
		if Frozen(self) then
			Queue(self)
		else
			self.pending = nil
			Arrive(self)
			self.tiles, self.count = list, #list
			self.spans, self.told = spans, told
			self.laid, self.held = asked, Held(self)
			local columns, rows = Fit(self, total)
			Stand(self, columns, rows)
			self.across, self.down = columns, rows
			self:SetSize(columns * STEP - Tile.GAP, rows * STEP - Tile.GAP + self.gap)
		end
	end
	if self:IsVisible() then self:Paint() end
end

-- only = { [bag] = true } limits it to those bags.
function Methods:Paint(only)
	local free = 0
	for i = 1, self.count do
		local tile = self.tiles[i]
		if self.live and only == nil then
			Tile.Paint(tile)
		elseif self.live and only[Tile.At(tile)] then
			Tile.Repaint(tile)
		end
		if not Tile.Filled(tile) then free = free + 1 end
	end
	self.free = free
	self:Filter(self.test)
	if self.onChange then self.onChange(self) end
end

function Methods:PaintOne(bag, slot)
	local tile = self.where and self.where[Key(bag, slot)]
	if not tile then return self:Paint({ [bag] = true }) end
	local had = Tile.Filled(tile)
	Tile.Paint(tile)
	local has = Tile.Filled(tile)
	if had ~= has then self.free = (self.free or 0) + (had and 1 or -1) end
	self:Filter(self.test)
	if self.onChange then self.onChange(self) end
end

function Methods:Filter(test)
	self.test = test
	local hits = 0
	local focus = self.live and self.focus or nil
	local kinds = Kinds(self)
	for i = 1, self.count do
		local tile = self.tiles[i]
		local item = Tile.Item(tile)
		-- An empty slot never matches, so it dims too.
		local miss = test ~= nil and not (item ~= nil and test(item))
		local bag = Tile.At(tile)
		local mine = focus ~= nil and bag == focus
		Tile.Dim(tile, miss or (focus ~= nil and not mine))
		Tile.Steel(tile, mine and self.focusColor or kinds[bag])
		Tile.Well(tile, Deep(kinds[bag]))
		if test and not miss then hits = hits + 1 end
	end
	self.hits = hits
end

-- One bag's slots, empty ones too, are highlighted in `color` while the rest dim (nil clears it).
function Methods:Focus(bag, color)
	self.focus, self.focusColor = bag, color
	self:Filter(self.test)
end

-- Tints its slots in the bank's gold (Tile.Gild), or back. Covers spare slots and those made later.
function Methods:Gild(on)
	on = on and true or false
	if self.gold == on then return end
	self.gold = on
	for _, list in ipairs({ self.tiles or {}, self.where or {}, self.spare or {} }) do
		for _, tile in pairs(list) do Tile.Gild(tile, on) end
	end
end

function Methods:Room()
	return self.free or 0, self.count or 0
end

-- Clears "new" on every item, as the default bags do on closing.
function Methods:Seen()
	if not self.live then return end
	for i = 1, self.count do
		local tile = self.tiles[i]
		if Tile.Filled(tile) then C_NewItems.RemoveNewItem(Tile.At(tile)) end
	end
end

function Methods:Shape()
	return self.across or 0, self.down or 0
end

-- False once the bags have changed so that a fresh layout would differ from the one shown.
function Methods:Settled()
	local places = self.live and self.order and self.order(self.bags or {}, self.sizes)
	if not places or #places ~= self.count then return true end
	places = Runs(self, places, PlaceBag)
	for i, place in ipairs(places) do
		local tile = self.tiles[i]
		local bag, slot = Tile.At(tile)
		if bag ~= place[1] or slot ~= place[2] then return false end
	end
	return true
end

local function Resized(self, dirty)
	for bag in pairs(dirty or {}) do
		if self.sizes[bag] then
			local now = Size(bag)
			if now and now ~= self.sizes[bag] then return true end
		end
	end
	return false
end

-- Watched while shown. These are what the slots paint from.
local PAINTING = { "BAG_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "BAG_NEW_ITEMS_UPDATED" }
-- Watched always. A bag put on or taken off changes the seats. The end of a burst is when a grid with no seats
-- yet (bags unknown at login) checks again.
local SEATING = { "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE" }

local function OnEvent(self, event, bag, slot)
	if event == "PLAYER_REGEN_ENABLED" then
		self:UnregisterEvent("PLAYER_REGEN_ENABLED")
		if self.pending then self:Build() end
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		Arrive(self)
	elseif event == "BAG_CONTAINER_UPDATE" then
		-- A bag put on or taken off. The seats follow, shown or not. Only this rereads the order, so nothing moves
		-- under the mouse.
		if self.bags and Resized(self, self.sizes) then self:Build() end
	elseif event == "BAG_UPDATE" then
		self.dirty = self.dirty or {}
		self.dirty[bag] = true
	elseif event == "BAG_UPDATE_DELAYED" then
		local dirty = self.dirty
		self.dirty = nil
		if (self.seated or 0) == 0 then
			-- No seats yet (the bags weren't known when the grid was made). Check again at the end of a burst.
			if self.bags and (dirty or not self:IsVisible()) then self:Build() end
		elseif not self:IsVisible() then
			return   -- closed: nothing is read for it
		elseif Resized(self, dirty) then
			self:Build()
		elseif dirty then
			self:Paint(dirty)
		end
	elseif event == "ITEM_LOCK_CHANGED" then
		-- Without a slot, it's an equipped item.
		if slot and self.sizes[bag] then self:PaintOne(bag, slot) end
	elseif event == "BAG_NEW_ITEMS_UPDATED" then
		local all = {}
		for held in pairs(self.sizes) do all[held] = true end
		self:Paint(all)
	else
		for i = 1, self.count do Tile.Cooldown(self.tiles[i]) end
	end
end

local function OnShow(self)
	for _, event in ipairs(PAINTING) do self:RegisterEvent(event) end
	self.dirty = nil
	if self.bags then self:Build() end
end

local function OnHide(self)
	for _, event in ipairs(PAINTING) do self:UnregisterEvent(event) end
	self.dirty = nil
end

function Grid.New(parent, live)
	local grid = CreateFrame("Frame", nil, parent)
	for name, method in pairs(Methods) do grid[name] = method end
	grid.live = live ~= false
	grid.tiles, grid.sizes, grid.count, grid.at, grid.gap = {}, {}, 0, {}, 0
	if grid.live then
		grid.where, grid.spare = {}, {}   -- bag * 1000 + slot -> its button, seated; set aside
		grid:Hide()   -- a new frame starts shown, so OnShow would never fire
		grid:SetScript("OnShow", OnShow)
		grid:SetScript("OnHide", OnHide)
		grid:SetScript("OnEvent", OnEvent)
		for _, event in ipairs(SEATING) do grid:RegisterEvent(event) end
	end
	return grid
end
