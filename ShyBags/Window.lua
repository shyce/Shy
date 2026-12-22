-- The bag window: a character rail, the search box as its title, the bags, and a footer of counts. The counts open
-- the wing, the bank and your auctions, each a separate window docked beside this one. These, and what other addons'
-- rail buttons open, close with your bags and come back when they open. A search and making room end with them.
-- Your own bags are live slots (Tile.lua). Other characters are drawn from the store.
-- A Shy.HUD box anchored by its top left corner. If it fails to build, the default bags stay (Takeover.lua).
--   Window.Look(guid)         show a character (nil: yourself); Window.Looked() returns c, guid, isMe
--   Window.Open(wing)         "mail", "auctions", "gold", "results", "room", "professions" or nil
--   Window.Point(bag, slot)   light one slot alone while making room (nil: all of them)
--   Window.Find(text)         search for text; Window.Seek(text) also opens results; Window.Unfind(); Window.Query()
--   Window.Typing()           whether the search box is typed in, and what; Window.Erase(), Leave(), Submit() (gamepad)

local ADDON, ns = ...
local T = ns.T
local UI, Skin = Shy.UI, Shy.Skin
local C, SC = UI.colors, Skin.colors
local Store, Tile, Grid, Takeover = ns.Store, ns.Tile, ns.Grid, ns.Takeover
local MEDIA = ns.MEDIA

local Window = {}
ns.Window = Window

T.defaults.columns = 0   -- slots across. 0: the bags fit themselves
T.defaults.apart = true  -- special bags' slots sit apart under their names

local STEP = Tile.SIZE + Tile.GAP
local TOP, RIGHT = 35, 8                  -- slot grid's top offset and right margin
local RIM = 5                             -- minimum gap between the grid and the frame's inner edge
local SPINE = 39                          -- slot grid's left edge, past the character rail
local FOOT, SEAM = 17, 13                 -- footer height, seam width
local SEAT, SEAT_TOP, SEAT_STEP = 22, 36, 27
local GRAB = 28                           -- bare stretch of the title strip between the name and the search box
local RAIL_BUTTON = 20                   -- size of the rail's buttons over the menu
local RAIL_STEP = RAIL_BUTTON + 4
local RAIL_GLYPH = 14                    -- family glyph size, to match the rail's own 11-unit glyphs
local BOX_W, BOX_H = SPINE + 10 * STEP - Tile.GAP + RIGHT, TOP + 5 * STEP + 24
local LOW = Shy.Facts and Shy.Facts.TIGHT or 3   -- free slots at which the count turns gold
local WING_EDGE = 8                       -- the wing window's margin around its content
local WING_MIN = { 2 * WING_EDGE + 220, 180 }   -- the smallest you can size the wing to: what it shows sets it (FillWing)

local box, win
local P = {}
local railed = {}                  -- other addons' rail buttons (T:RegisterRailButton), in their order
local bagsUp = false               -- your bags are open (Attach)
local Attachable, Lit
local view = { guid = nil, wing = nil }
local query, test = "", nil
local searchOpen = false           -- the search box was opened in a narrow window
local seats, doors = {}, {}
local wings = {}                   -- name -> { frame, Show(c, guid, isMe), Width(rows), Foot(), PadFirst() }

local function Me() return Store.Guid() end

-- How far the look's frame reaches in past the body (left, right), in whole pixels. The grid keeps RIM from the
-- frame's padded border. A hairline frame (HAIRLINE or less) fits in the rail's own margin, so it moves nothing.
local HAIRLINE = 2
local function Inset()
	local l = UI.BodyReach(win)
	local _, r = UI.BodyFlush(win)
	local per = UI.Per(win)
	if per and per > 0 then l, r = UI.Pixels(l, per) / per, UI.Pixels(r, per) / per end
	return l > HAIRLINE and l or 0, math.max(RIGHT, r + RIM)
end

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

local function Rounded(parent, size, color)
	return UI.Words(parent, size or UI.TYPE.note, color, { justify = "CENTER" })
end
Window.Rounded = Rounded

local function Plate(parent)
	local f = CreateFrame("Frame", nil, parent)
	UI.Skin(f, C.hudStrip, C.border)
	return f
end
Window.Plate = Plate

-- The bank's vault plate under its gold slots (Tile.GOLD), gold in every theme. The owner places v.plate. The rest
-- follow it.
local VAULT = { pad = 4, gold = C.alert, deep = { 0.42, 0.28, 0.06 }, top = 0.30, foot = 0.14, glow = 10,
	glowA = 0.28, line = 0.95, side = 0.45 }
local function Vault(parent)
	local v = {}
	local g, d = VAULT.gold, VAULT.deep
	local function Region(sub)
		local t = parent:CreateTexture(nil, "BACKGROUND", nil, sub)
		t:SetColorTexture(1, 1, 1, 1)
		v[#v + 1] = t
		return t
	end
	v.plate = Region(1)
	Shy.Gradient(v.plate, "VERTICAL", d[1], d[2], d[3], VAULT.foot, g[1], g[2], g[3], VAULT.top)
	v.glow = Region(2)
	v.glow:SetPoint("TOPLEFT", v.plate, "TOPLEFT", 1, -1)
	v.glow:SetPoint("TOPRIGHT", v.plate, "TOPRIGHT", -1, -1)
	v.glow:SetHeight(VAULT.glow)
	Shy.Gradient(v.glow, "VERTICAL", g[1], g[2], g[3], 0, g[1], g[2], g[3], VAULT.glowA)
	local line = Region(3)
	line:SetPoint("TOPLEFT", v.plate, "TOPLEFT")
	line:SetPoint("TOPRIGHT", v.plate, "TOPRIGHT")
	line:SetHeight(1)
	line:SetVertexColor(g[1], g[2], g[3], VAULT.line)
	for _, side in ipairs({ "LEFT", "RIGHT" }) do
		local t = Region(3)
		t:SetPoint("TOP" .. side, v.plate, "TOP" .. side, 0, -1)
		t:SetPoint("BOTTOM" .. side, v.plate, "BOTTOM" .. side)
		t:SetWidth(1)
		Shy.Gradient(t, "VERTICAL", d[1], d[2], d[3], VAULT.side * 0.6, g[1], g[2], g[3], VAULT.side)
	end
	local foot = Region(3)
	foot:SetPoint("BOTTOMLEFT", v.plate, "BOTTOMLEFT", 1, 0)
	foot:SetPoint("BOTTOMRIGHT", v.plate, "BOTTOMRIGHT", -1, 0)
	foot:SetHeight(1)
	foot:SetVertexColor(d[1], d[2], d[3], VAULT.side)
	function v:SetShown(on)
		for _, t in ipairs(self) do t:SetShown(on) end
	end
	return v
end
Window.Vault, Window.VAULT_PAD = Vault, VAULT.pad

local function Rule(parent)
	local t = parent:CreateTexture(nil, "ARTWORK")
	UI.Paint(t, C.border, UI.RULE.line)
	return t
end

local seenMailFrame, seenAuctionFrame = false, false

local function ShownFrame(f)
	return type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() == true
end

local function MailUp()
	if ShownFrame(MailFrame) then
		seenMailFrame = true
		return true
	end
	if seenMailFrame then return false end
	return ns.Mail ~= nil and ns.Mail.IsOpen ~= nil and ns.Mail.IsOpen() == true
end

local function AuctionUp()
	if ShownFrame(AuctionHouseFrame) or ShownFrame(AuctionFrame) then
		seenAuctionFrame = true
		return true
	end
	if seenAuctionFrame then return false end
	if ns.Auctions and ns.Auctions.IsOpen and ns.Auctions.IsOpen() then return true end
	local auction = Shy.addons.Auction
	return auction ~= nil and auction.IsOpen ~= nil and auction:IsOpen() == true
end

-- At the mailbox or auction house: your own bags stay up and the character rail dims out of the way.
local function Locked()
	return MailUp() or AuctionUp()
end
Window.Locked = Locked

-- Returns the character shown, its guid, and whether it is you.
local function Who()
	if Locked() then view.guid = nil end
	local guid = view.guid or Me()
	local c = guid and Store.Char(guid)
	if not c then guid, c = Me(), Store.Me() end
	return c, guid, guid == Me()
end
Window.Looked = Who

local function BankUp()
	return ns.BankWindow ~= nil and ns.BankWindow.IsShown()
end

-- The filter for live slots. It applies the search, and while making room it passes only the lit (or pointed) slots.
local pointed
local function Sift()
	local room = ns.Room
	if not (room and room.On()) then return test end
	local typed, only = test, pointed
	return function(item)
		if typed and not typed(item) then return false end
		if not item.live then return false end
		if only then return item.bag == only[1] and item.slot == only[2] end
		return room.Lit(item.bag, item.slot) ~= nil
	end
end

-- Makes one bag's slots, empty ones too, stand out in `color` while the rest dim (nil: none).
function Window.Focus(bag, color)
	if P.live then P.live:Focus(bag, color) end
end

local function AuctionsUp()
	return ns.AuctionWindow ~= nil and ns.AuctionWindow.IsShown()
end

local function DoorOpen(wing)
	if wing == "bank" then return BankUp() end
	if wing == "auctions" then return AuctionsUp() end
	return view.wing == wing
end

local DOOR_SAYS = {
	bank = { "Bank", "Your bank as you last saw it, in a window beside your bags." },
	mail = { "Mail", "Your mailbox as you last saw it, beside your bags." },
	auctions = { "Auctions", "Your auctions as you last saw them, beside your bags." },
}

local function GoldTip(door)
	local gold = ns.Views.Gold()
	local rows, owed = {}, {}
	for _, row in ipairs(gold.rows) do
		local c = row.char
		local class = c.class and Shy.ClassColor(c.class)
		local color = class and { class.r, class.g, class.b } or C.text
		rows[#rows + 1] = { text = Store.Name(c), color = color, right = Coins(row.hand), rightColor = C.text }
		local waiting = row.mail + row.sold
		if waiting > 0 then owed[#owed + 1] = { text = Store.Name(c), color = color, right = Coins(waiting), rightColor = C.alert } end
	end
	local sections = { { title = "On this realm", rows = rows } }
	if #owed > 0 then sections[2] = { title = "Waiting in the mail", rows = owed } end
	local held = {}
	for _, cur in ipairs(ns.Views.Currencies()) do
		held[#held + 1] = { text = cur.name, icon = cur.icon, right = BreakUpLargeNumbers(cur.total), rightColor = C.text }
		for _, row in ipairs(cur.rows) do
			local class = row.char.class and Shy.ClassColor(row.char.class)
			held[#held + 1] = { text = Store.Name(row.char), color = class and { class.r, class.g, class.b } or C.text,
				right = BreakUpLargeNumbers(row.n), rightColor = C.dim, indent = 1 }
		end
	end
	if #held > 0 then sections[#sections + 1] = { title = "Currencies", rows = held } end
	UI.Tip(door, "Gold", nil, { side = "TOP", note = Coins(gold.hand), sections = sections,
		hints = { { "left", "Open beside the bags" } } })
end

-- In the game's own look the rail's buttons are bare, like its tool buttons, and get a plate only while lit or open.
local railButtons = {}
Window.railButtons = railButtons   -- for tests
local function WearLook()
	local bare = UI.LookGameArt() == true
	for _, b in ipairs(railButtons) do b:SetBare(bare) end
end

local function Door(parent, glyph, wing)
	local d = CreateFrame("Button", nil, parent)
	d:SetHeight(15)
	d.fill = d:CreateTexture(nil, "BACKGROUND")
	d.fill:SetAllPoints()
	UI.Paint(d.fill, C.row, 0.95)
	d.fill:Hide()
	d.edge = Rule(d)
	d.edge:SetPoint("TOPLEFT")
	d.edge:SetPoint("BOTTOMLEFT")
	d.edge:SetWidth(1)
	d.lit = d:CreateTexture(nil, "OVERLAY")
	d.lit:SetPoint("BOTTOMLEFT", d, "TOPLEFT", 0, 0)
	d.lit:SetPoint("BOTTOMRIGHT", d, "TOPRIGHT", 0, 0)
	d.lit:SetHeight(2)
	UI.Paint(d.lit, C.hot)
	d.lit:Hide()
	if glyph then
		d.glyph = d:CreateTexture(nil, "ARTWORK")
		d.glyph:SetTexture(MEDIA .. glyph)
		d.glyph:SetSize(16, 16)
		d.glyph:SetPoint("CENTER", d, "LEFT", 6 + 5.5, 0)
		UI.Tint(d.glyph, C.dim)
		-- The quest mark shows while the place holds something a quest needs you to carry (DoorPins).
		d.pin = Shy.Slot.Pin(d, d.glyph, "TOPRIGHT", 10)
	end
	d.text = Rounded(d, 11)
	d.text:SetPoint("LEFT", d, "LEFT", glyph and 21 or 6, 0)
	d.wing = wing
	d:SetScript("OnEnter", function(self)
		self.fill:Show()
		if self.glyph then UI.Tint(self.glyph, C.head) end
		if self.wing == "gold" then return GoldTip(self) end
		local say = DOOR_SAYS[self.wing]
		if say then UI.Tip(self, say[1], say[2], { side = "TOP" }) end
	end)
	d:SetScript("OnLeave", function(self)
		self.fill:SetShown(DoorOpen(self.wing))
		if self.glyph then UI.Tint(self.glyph, self.urgent and C.alert or C.dim) end
		UI.TipHide(self)
	end)
	d:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		if self.wing == "bank" then
			if ns.BankWindow then ns.BankWindow.Toggle() end
		elseif self.wing == "auctions" and ns.AuctionWindow then
			ns.AuctionWindow.Toggle()
		else
			Window.Open(view.wing ~= self.wing and self.wing or nil)
		end
	end)
	-- With no text it shows the glyph alone, gold when it's urgent.
	function d:Say(text, color, urgent)
		self.text:SetText(text)
		UI.Ink(self.text, color or C.text)
		self.urgent = urgent and text == "" or nil
		if self.glyph then UI.Tint(self.glyph, self.urgent and C.alert or C.dim) end
		self:SetWidth((self.glyph and 21 or 6) + (text ~= "" and self.text:GetStringWidth() or -4) + 6)
	end
	return d
end

-- Tests from T:Holds: whether your "bank" or "mail" holds something a quest needs you to carry.
local holds = {}
local function DoorPins(isMe)
	local marked = ns.Marks.On("quest")
	for _, name in ipairs({ "bank", "mail" }) do
		local door = doors[name]
		local held = false
		for _, test in ipairs(marked and isMe and door and door:IsShown() and holds or {}) do
			local ok, yes = pcall(test, name)
			if ok and yes then held = true end
		end
		if door and door.pin then door.pin:Set(held and "quest" or nil) end
	end
end

-- One wording for free room on every footer and door, the bank window's too.
local function Room(free)
	return free == 0 and "Full" or (free .. " free")
end
Window.Room = Room

-- Each returns the long text, the short text, and whether it's urgent.
-- At a banker the bank window is open for the visit, so there's no door to it.
local function BankFact(c)
	if not c.bank or ns.Bank.IsLive() then return nil end
	local free, any = 0, false
	for key, list in pairs(c.bank) do
		if type(key) == "number" then
			any = true
			for _, slot in ipairs(list) do
				if slot == "" then free = free + 1 end
			end
		end
	end
	if not any then return nil end
	return Room(free), "", false
end

local function MailFact(c)
	local rows = c.mail and c.mail.rows or {}
	if #rows == 0 then return nil end
	local gold, soon = 0, false
	for _, row in ipairs(rows) do
		gold = gold + (row.money or 0)
		if not row.sent then
			local _, pressing = ns.Views.Left(row.exp)
			soon = soon or pressing
		end
	end
	local long
	if soon then
		local first
		for _, row in ipairs(rows) do
			if not row.sent and (not first or row.exp < first) then first = row.exp end
		end
		long = #rows .. " \194\183 " .. ns.Views.Left(first)
	elseif gold > 0 then
		long = #rows .. " \194\183 " .. Coins(gold)
	else
		long = #rows .. " \194\183 " .. (#rows == 1 and "letter" or "letters")
	end
	return long, tostring(#rows), soon
end

local function AuctionFact(c)
	local list = c.auctions or {}
	if #list == 0 then return nil end
	local up, sold = 0, 0
	for _, auction in ipairs(list) do
		if auction.sold then sold = sold + 1 else up = up + 1 end
	end
	local long = up .. " up"
	if sold > 0 then long = long .. " \194\183 " .. Shy.Theme.Wrap(C.alert, sold .. " sold") end
	return long, tostring(up + sold), false
end

-- Returns true when the foot needs a wider window (P.footNeed). The caller then lays it out again.
local function Foot(isMe, c)
	local grid = isMe and P.live or P.mem
	local free, slots = grid:Room()
	-- Your own count excludes special bags (quiver, herb bag): "Full" must mean no room for loot.
	if isMe and ns.Room then free, slots = ns.Room.Free() end
	local width = P.foot:GetWidth()

	local facts = {
		bank = { BankFact(c) }, mail = { MailFact(c) }, auctions = { AuctionFact(c) },
	}
	local coins = c.money and Coins(c.money) or ""
	-- Tight form: only the largest coin, so the gold never wraps under the slots.
	local tight = (c.money and c.money >= 10000) and Coins(math.floor(c.money / 10000) * 10000) or coins
	-- Currencies shown on its backpack, or else its largest two, go on the gold door before the gold.
	local purse = {}
	for _, cur in ipairs(ns.Views.Carried(c, 2)) do
		purse[#purse + 1] = ("|T%s:11:11:0:0|t %s"):format(tostring(cur.icon or ""), BreakUpLargeNumbers(cur.n))
	end
	purse = #purse > 0 and (table.concat(purse, "  ") .. "   ") or nil

	-- Returns whether this wording fits, and its width. If the tightest doesn't fit, the window widens (Layout).
	local function Try(longCount, longDoors, glyphs, tightGold, currencies)
		local count, of = "", ""
		if slots == 0 then
			count = "no bags saved"
		elseif isMe then
			count = Room(free)
		else
			local age = c.bags and c.bags.at and ("seen " .. ns.Ago(c.bags.at)) or ""
			if longCount then count, of = Room(free), "  " .. age else count = age end
		end
		P.free:SetText(count)
		P.of:SetText(of)
		local used = 6 + P.free:GetStringWidth() + P.of:GetStringWidth() + 6
		for _, name in ipairs({ "bank", "mail", "auctions" }) do
			local fact, door = facts[name], doors[name]
			door:SetShown(fact[1] ~= nil)
			if fact[1] then
				door:Say(glyphs and "" or (longDoors and fact[1] or fact[2]), fact[3] and C.alert or C.text, fact[3])
				used = used + door:GetWidth()
			end
		end
		doors.gold:Say((currencies and purse or "") .. (tightGold and tight or coins))
		return used + doors.gold:GetWidth() <= width, used + doors.gold:GetWidth()
	end
	-- The currencies stay while anything else can shrink. They go before the gold is cut to its largest coin.
	local fits = Try(true, true, false, false, true) or Try(false, true, false, false, true)
		or Try(false, false, false, false, true) or Try(false, false, true, false, true) or Try(false, false, true)
	if not fits then
		local ok, need = Try(false, false, true, true)
		-- Asked once. The window is laid out that much wider and the foot filled again.
		if not ok and not P.footWide then
			P.footNeed = need
			return true
		end
	end

	UI.Ink(P.free, (not isMe and C.text) or (free == 0 and C.bad) or (free <= LOW and C.alert) or C.text)

	local x = 6 + P.free:GetStringWidth() + P.of:GetStringWidth() + 6
	P.home:SetWidth(x - 1)
	local room = isMe and ns.Room or nil
	P.home:EnableMouse(room ~= nil)
	if P.homeLit then P.homeLit:SetShown(room ~= nil and room.On()) end
	for _, name in ipairs({ "bank", "mail", "auctions" }) do
		local door = doors[name]
		if door:IsShown() then
			door:ClearAllPoints()
			door:SetPoint("LEFT", P.foot, "LEFT", x, 0)
			x = x + door:GetWidth()
			door.fill:SetShown(DoorOpen(name))
			door.lit:SetShown(DoorOpen(name))
		end
	end
	doors.gold.fill:SetShown(view.wing == "gold")
	doors.gold.lit:SetShown(view.wing == "gold")
	DoorPins(isMe)
end

-- The first letters of a word, as many as `count`; UTF-8 characters are kept whole.
local function Letters(word, count)
	local letters = {}
	for letter in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		letters[#letters + 1] = letter
		if #letters == count then break end
	end
	return table.concat(letters)
end

-- The name's first letter and the surname's, upper-cased. With no surname, the name's first two.
local function Initials(c)
	if c.surname and c.surname ~= "" then return (Letters(c.name, 1) .. Letters(c.surname, 1)):upper() end
	return Letters(c.name, 2):upper()
end

-- Returns characters as UI.Menu rows.
function Window.Faces(list)
	local _, looked = Who()
	local rows = {}
	for _, entry in ipairs(list) do
		local c, guid = entry.char, entry.guid
		local color = c.class and Shy.ClassColor(c.class)
		local rgb = color and { color.r, color.g, color.b } or nil
		local on = guid == looked
		local sub
		if guid == Me() then
			sub = "this character"
		elseif c.bags and c.bags.at then
			sub = "bags seen " .. ns.Ago(c.bags.at)
		else
			sub = "not seen yet"
		end
		rows[#rows + 1] = {
			text = Store.Name(c), color = rgb, sub = sub,
			detail = c.money and Coins(c.money) or nil,
			icon = { MEDIA .. "SeatDisc", { MEDIA .. (on and "SeatRingOn" or "SeatRing"), on and rgb or SC.idle } },
			iconText = Initials(c),
			on = on,
			click = function() Window.Look(guid) end,
		}
	end
	return rows
end

-- A seat's right-click menu. Forgetting a character that's gone asks to confirm. It's never offered for you.
local function SeatMenu(seat)
	local guid = seat.guid
	local c = Store.Char(guid)
	if not c then return end
	UI.ContextMenu(seat, function(root)
		local title = root:CreateTitle(Store.Name(c))
		if c.bags and c.bags.at then title:SetSub("Bags seen " .. ns.Ago(c.bags.at)) end
		root:CreateButton("Show their bags", function() Window.Look(guid) end):SetPrimary()
		root:CreateDivider()
		local remove = root:CreateButton("Remove character", function() Window.Forget(guid) end)
		remove:SetDanger()
		remove:SetConfirm("Remove it?")
		remove:SetTooltip("For a character you've deleted. Forgets its bags, bank, mail, auctions and gold.")
	end, { row = seat })
end

local function Seat(index)
	local seat = seats[index]
	if seat then return seat end
	seat = CreateFrame("Button", nil, win)
	seat:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	seat:SetSize(SEAT, SEAT)
	seat.disc = seat:CreateTexture(nil, "BACKGROUND")
	seat.disc:SetTexture(MEDIA .. "SeatDisc")
	seat.disc:SetSize(32, 32)
	seat.disc:SetPoint("CENTER")
	seat.ring = seat:CreateTexture(nil, "ARTWORK")
	seat.ring:SetSize(32, 32)
	seat.ring:SetPoint("CENTER")
	seat.pointer = seat:CreateTexture(nil, "ARTWORK")
	seat.pointer:SetTexture(MEDIA .. "SeatPointer")
	seat.pointer:SetSize(8, 8)
	seat.pointer:SetPoint("CENTER", seat, "RIGHT", 4, 0)
	UI.Tint(seat.pointer, C.hot)
	-- A font that covers every alphabet. No shadow: it would shift the letters off centre.
	seat.text = seat:CreateFontString(nil, "OVERLAY")
	seat.text:SetFontObject(UI.NameFont(UI.TYPE.tiny))
	Shy.Theme.Centre(seat.text, seat)
	seat.text:SetJustifyV("MIDDLE")
	seat.text:SetShadowColor(0, 0, 0, 0)
	-- Search hits on this character.
	seat.badge = seat:CreateTexture(nil, "OVERLAY", nil, 1)
	seat.badge:SetTexture(MEDIA .. "Badge")
	seat.badge:SetSize(16, 16)
	seat.badge:SetPoint("CENTER", seat, "BOTTOMRIGHT", -1, 3)
	UI.Tint(seat.badge, C.alert)
	seat.hits = Rounded(seat, 8.5, C.onAlert)
	seat.hits:SetDrawLayer("OVERLAY", 2)
	Shy.Theme.Centre(seat.hits, seat.badge)
	seat:SetScript("OnClick", function(self, button)
		if self.locked or Locked() then return end
		if button == "RightButton" then
			UI.TipHide(self, true)
			if self.guid and self.guid ~= Me() then SeatMenu(self) end
		elseif self.more then
			UI.Menu(self, Window.Faces(self.more), { side = "right", icon = SEAT, art = 32 })
		else
			Window.Look(self.guid)
		end
	end)
	seat:SetScript("OnEnter", function(self)
		if self.locked then return end
		self:SetAlpha(1)
		if not self.on then UI.Tint(self.ring, C.head) end
		if not self.guid then return end
		local c = Store.Char(self.guid)
		if not c then return end
		local rows = {}
		if c.money then rows[#rows + 1] = { glyph = "coin", text = "Gold", right = Coins(c.money), color = C.dim } end
		if self.guid ~= Me() and c.bags and c.bags.at then
			rows[#rows + 1] = { glyph = "clock", text = "Bags seen", right = ns.Ago(c.bags.at), color = C.dim, rightColor = C.dim }
		end
		local sections = {}
		if #rows > 0 then sections[1] = { rows = rows } end
		local trades = ns.Professions and ns.Professions.TipRows(c) or {}
		if #trades > 0 then sections[#sections + 1] = { title = "Professions", rows = trades } end
		local class = c.class and Shy.ClassColor(c.class)
		-- Left of the rail, clear of the bags (on the right when the screen's edge leaves no room).
		UI.Tip(self, Store.Name(c), nil, { side = "LEFT", note = c.class and LOCALIZED_CLASS_NAMES_MALE[c.class] or nil,
			color = class and { class.r, class.g, class.b } or nil,
			sections = #sections > 0 and sections or nil,
			hints = self.guid ~= Me() and { { "left", "Show bags" }, { "right", "Remove" } } or { { "left", "Show bags" } } })
	end)
	seat:SetScript("OnLeave", function(self)
		if self.locked then
			UI.TipHide(self)
			return
		end
		self:SetAlpha(self.on and 1 or 0.82)
		if not self.on then UI.Tint(self.ring, SC.idle) end
		UI.TipHide(self)
	end)
	seats[index] = seat
	return seat
end

local function PlaceSeat(seat, index)
	seat:ClearAllPoints()
	seat:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", (P.inset or 0) + 5, -(SEAT_TOP + (index - 1) * SEAT_STEP))
end

-- The rail shows as many characters as fit, the rest behind a "+N" seat, and the menu button at the bottom.
local function Spine(looked, rows)
	local list = Store.List()
	local fit = math.max(2, math.floor((TOP + rows * STEP - 9 - SEAT_TOP + 5 - (2 + (P.railedShown or 0)) * RAIL_STEP) / SEAT_STEP))
	local shown, rest = {}, {}
	if #list <= fit then
		shown = list
	else
		-- One seat is the "+N". You and the character shown always keep a seat.
		local keep, place = fit - 1, {}
		for index, entry in ipairs(list) do
			place[entry] = index
			if entry.guid == Me() or entry.guid == looked then shown[#shown + 1] = entry end
		end
		for _, entry in ipairs(list) do
			if entry.guid ~= Me() and entry.guid ~= looked then
				if #shown < keep then shown[#shown + 1] = entry else rest[#rest + 1] = entry end
			end
		end
		table.sort(shown, function(a, b) return place[a] < place[b] end)
	end
	local locked = Locked()
	local n = 0
	for _, entry in ipairs(shown) do
		n = n + 1
		local seat, c = Seat(n), entry.char
		PlaceSeat(seat, n)
		seat.guid, seat.more, seat.on, seat.locked = entry.guid, nil, entry.guid == looked, locked
		seat:SetEnabled(not locked)
		seat:EnableMouse(not locked)
		if UI.PadSkip then UI.PadSkip(seat, locked) end
		if locked then UI.TipHide(seat) end
		local color = not locked and c.class and Shy.ClassColor(c.class) or nil
		seat.text:SetText(Initials(c))
		if locked then
			UI.Ink(seat.text, C.dim)
		elseif color then
			UI.Ink(seat.text, color.r, color.g, color.b)
		else
			UI.Ink(seat.text, C.text)
		end
		seat.ring:SetTexture(MEDIA .. (seat.on and "SeatRingOn" or "SeatRing"))
		if not locked and seat.on and color then
			UI.Tint(seat.ring, color.r, color.g, color.b)
		else
			UI.Tint(seat.ring, SC.idle)
		end
		UI.Tint(seat.pointer, locked and SC.idle or C.hot)
		seat.pointer:SetShown(seat.on)
		local hits = not locked and P.hits and P.hits[entry.guid] or nil
		seat.badge:SetShown(hits ~= nil)
		seat.hits:SetText(hits and tostring(hits) or "")
		if locked then
			seat:SetAlpha(seat.on and 0.55 or 0.35)
		else
			seat:SetAlpha((seat.on or hits) and 1 or 0.82)
		end
		seat:Show()
	end
	if #rest > 0 then
		n = n + 1
		local seat = Seat(n)
		PlaceSeat(seat, n)
		seat.guid, seat.more, seat.on, seat.locked = nil, rest, false, locked
		seat:SetEnabled(not locked)
		seat:EnableMouse(not locked)
		if UI.PadSkip then UI.PadSkip(seat, locked) end
		if locked then UI.TipHide(seat) end
		seat.text:SetText("+" .. #rest)
		UI.Ink(seat.text, locked and C.dim or C.head)
		seat.ring:SetTexture(MEDIA .. "SeatRing")
		UI.Tint(seat.ring, SC.idle)
		seat.pointer:Hide()
		seat.badge:Hide()
		seat.hits:SetText("")
		seat:SetAlpha(locked and 0.35 or 0.82)
		seat:Show()
	end
	for index = n + 1, #seats do seats[index]:Hide() end
end

-- The bags' shape. Only the column count is saved (0: the bags fit themselves). Rows follow from the slots.

-- The most columns and the most rows the screen has room for.
local function Room()
	local scale = box:GetEffectiveScale()
	local l, t, r, b = UI.BodyIn(win)
	local inL, inR = Inset()
	local across = math.floor((GetScreenWidth() / scale - inL - SPINE - inR - l - r + Tile.GAP) / STEP)
	local down = math.floor((GetScreenHeight() / scale - TOP - 24 - t - b - P.live.gap) / STEP)
	return math.max(1, across), math.max(1, down)
end

-- The fewest and the most columns `slots` can be laid out in here.
local function Span(slots)
	local least, most = Grid.Columns(slots)
	local across, down = Room()
	most = math.max(least, math.min(most, across))
	least = math.min(most, math.max(least, math.ceil(slots / down)))
	return least, most
end

-- The column count the player chose, or nil while the bags fit themselves.
local function Prefer()
	local columns = T.db.columns
	if columns <= 0 then return nil end
	local across = Room()
	return math.min(columns, across)
end

local function BagSlots(c, isMe)
	if isMe and P.live.count > 0 then return P.live.count end
	local slots = 0
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
		slots = slots + #(c.bags and c.bags[bag] or {})
	end
	return slots
end

-- Columns and rows of a character's bags. A stored bank shown in their place reuses the shape.
local function BagShape(c, isMe)
	if isMe then
		local columns, rows = P.live:Shape()
		if columns > 0 then return columns, rows end
	end
	return Grid.Fit(BagSlots(c, isMe), Prefer())
end

-- The shapes `slots` can take, narrowest first: for each row count, the fewest columns that give it. `grid` counts
-- the rows, since a run set apart starts a new row.
local function Shapes(slots, grid)
	local least, most = Span(slots)
	local list = {}
	for columns = least, most do
		local rows = grid and grid:Down(columns) or math.ceil(slots / columns)
		if #list == 0 or list[#list].rows ~= rows then list[#list + 1] = { columns = columns, rows = rows } end
	end
	return list
end


for name, wing in pairs(ns.Views.Wings) do wings[name] = wing end

-- The band is the bag column (BagBar.lua) beside the grid.
local function BandOpen()
	return P.band ~= nil and P.bandGet(P.mine) == true
end

-- A rail button whose window goes with your bags: it can say whether it's open, close it and open it again.
Attachable = function(def)
	return def.lit ~= nil and def.close ~= nil and def.open ~= nil
end

Lit = function(def)
	return def.lit ~= nil and def.lit() == true
end

-- Other addons' rail buttons. Each is placed as it's shown, since one made after layout would sit at the rail's foot.
-- With `only` (an id), only that button is updated and the rest are just counted.
local function Railed(mine, only)
	local shown = 0
	for _, def in ipairs(railed) do
		local on = mine == true and (def.shown == nil or def.shown() == true)
		if only ~= nil and def.id ~= only then
			if on and def.button then shown = shown + 1 end
		else
			if on and not def.button and P.RailButton then
				local b = P.RailButton(nil, 0)
				b.railBottom = nil
				if def.glyph then
					-- (A family glyph fills its cell, so it's drawn a little smaller to match the rail's own.)
					Shy.Hover.Glyph(b.glyph, def.glyph)
					b.glyph:SetSize(RAIL_GLYPH, RAIL_GLYPH)
				elseif def.icon then
					Shy.Theme.Icon(b.glyph, def.icon, 16)
				end
				b:SetScript("OnClick", function(self)
					UI.TipHide(self, true)
					def.click()
					-- What the click opened is your bags' now (Attach).
					if Attachable(def) then def.held = Lit(def) or nil end
				end)
				if def.tip then b:HookScript("OnEnter", function(self) def.tip(self) end) end
				def.button = b
			end
			local b = def.button
			if b then
				b:SetShown(on)
				if on then
					shown = shown + 1
					local bottom = 7 + FOOT + 4 + 1 + 4 + (shown + 1) * RAIL_STEP
					if b.railBottom ~= bottom then
						b.railBottom = bottom
						b:ClearAllPoints()
						b:SetPoint("BOTTOMLEFT", UI.Body(win), "BOTTOMLEFT", (P.inset or 0) + 4, bottom)
					end
					b:Lit(def.lit and def.lit() or false)
					UI.Glimmer(b, def.glimmer and def.glimmer() or false)
				else
					UI.Glimmer(b, false)
				end
			end
		end
	end
	P.railedShown = shown
end

-- The rail's buttons for your own bags. Sort turns gold once the bags changed since sorting. That's only asked here,
-- when the bags change, because Settled lays the whole sort out again.
local function Rail(mine)
	local order = ns.Order
	P.sortRail:SetShown(mine == true and order ~= nil)
	if mine and order then
		local inUse = order.Now() ~= nil
		local changed = inUse and not P.live:Settled()
		P.sortRail:Lit(inUse, changed and C.alert or nil)
	end
	P.bandToggle:SetShown(P.band ~= nil and mine == true)
	if P.band then P.bandToggle:Lit(BandOpen()) end
	Railed(mine)
end

-- The wing is a separate window docked to the bags. Beside them it's as tall as they are, rows level with theirs.
-- It's never narrower than its list needs.
local WING_FOOT = 24                       -- height of the wing's foot under its list

-- The wing shown now is pinned: it stays up when the bags close (T.db.pins.wings[name]).
local function WingPinned()
	local name = P.shown and P.shown.wing
	if name == "room" or name == "results" then return false end   -- (they live and die with the open bags)
	local pins = T.db.pins
	return name ~= nil and pins ~= nil and pins.wings ~= nil and pins.wings[name] == true
end
local function LayWing(wingWidth)
	P.wing:SetShown(wingWidth ~= nil)
	P.wingFoot:SetShown(wingWidth ~= nil)
	Shy.HUD.Update(P.wingBox)
	if not wingWidth then return end
	local l, t, r, b = UI.BodyIn(P.wingWin)
	-- With a grip, the list's width is the size the wing is made at (HUD.Made). The grip keeps your size over it.
	local want = WING_EDGE + wingWidth + WING_EDGE + l + r
	local grip = Shy.HUD.Grip and Shy.HUD.Grip(P.wingBox)
	if grip and Shy.HUD.Made then
		if not P.flowing then Shy.HUD.Made(P.wingBox, want, box:GetHeight()) end
	else
		local w = math.max(P.wingHand or 0, want)
		local h = Shy.HUD.DockTall(P.wingBox) or P.wingBox:GetHeight()
		-- While its grip is sizing it, the grip decides.
		if not P.flowing and (math.abs(w - P.wingBox:GetWidth()) > 0.5 or math.abs(h - P.wingBox:GetHeight()) > 0.5) then
			Shy.HUD.Resize(P.wingBox, w, h)
		end
	end
	local body = UI.Body(P.wingWin)
	P.wing:ClearAllPoints()
	P.wing:SetPoint("TOPLEFT", body, "TOPLEFT", WING_EDGE, -TOP)
	P.wing:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -WING_EDGE, WING_FOOT + Tile.GAP)
	P.wingFoot:ClearAllPoints()
	P.wingFoot:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", WING_EDGE, WING_FOOT - FOOT)
	P.wingFoot:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -WING_EDGE, WING_FOOT - FOOT)
	P.wingFoot:SetHeight(FOOT)
end

-- Rows of slots the wing's list has room for. Docked, it takes the height of the window it's docked to.
local function WingRows()
	local _, t, _, b = UI.BodyIn(P.wingWin)
	local h = Shy.HUD.DockTall(P.wingBox) or P.wingBox:GetHeight()
	-- (In rows of slots, a part of one too: a wing as short as its least shows its least, its one row.)
	return math.max(0, (h - t - b - TOP - WING_FOOT) / STEP)
end

local function FillWing()
	local s = P.shown
	local wing = s and s.wing and wings[s.wing]
	if P.wingPin then
		local name = s and s.wing
		local can = name ~= nil and name ~= "room" and name ~= "results"
		P.wingPin:SetShown(can)
		-- (Without the pin the title takes the corner: the head places its icon's room only while it has one.)
		local head = P.wingHead
		if head and (head.icon ~= nil) ~= can then
			head.icon = can and P.wingIcon or nil
			head:Place()
		end
		P.wingPin.Paint()
	end
	if not wing then return LayWing(nil) end
	local wingWidth, title, detail, right, least = wing.Show(s.c, s.guid, s.isMe, WingRows())
	P.wingTitle:SetText(title)
	P.wingDetail:SetText(detail or "")
	local showLedger = (s.wing == "gold") and (ns.LedgerWindow ~= nil) and (P.wingLedger ~= nil)
	if P.wingLedger then
		P.wingLedger:SetShown(showLedger)
		if showLedger then P.wingLedger:SetWidth(math.ceil(P.wingLedger.text:GetUnboundedStringWidth()) + 8) end
	end
	P.wingRight:SetShown(not showLedger)
	P.wingRight:SetText(showLedger and "" or (right or ""))
	-- Never smaller than what it shows needs: its list's least (wing.Show), its title clear of the ×, its foot's two
	-- lines side by side. (The grip reads it as it sizes the wing, and holds the wing to it as it lays out.)
	local l, t, r, b = UI.BodyIn(P.wingWin)
	local head = P.wingHead
	local named = (head.x or 0) + math.ceil(P.wingTitle:GetUnboundedStringWidth()) + 10 + (head.right or 0)
	local rightFoot = showLedger and (10 + P.wingLedger:GetWidth()) or ((right and right ~= "") and
		(10 + math.ceil(P.wingRight:GetUnboundedStringWidth())) or 0)
	local foot = 6 + math.ceil(P.wingDetail:GetUnboundedStringWidth()) + rightFoot + 6
	WING_MIN[1] = math.max(2 * WING_EDGE + math.max(least and least[1] or 0, foot) + l + r, named)
	WING_MIN[2] = TOP + (least and least[2] or 0) + WING_FOOT + t + b   -- (as WingRows counts its rows)
	wingWidth = math.max(wingWidth, WING_MIN[1] - 2 * WING_EDGE - l - r)
	s.wingWidth = wingWidth
	LayWing(wingWidth)
end

-- Lays everything out on the body (UI.Body). The window grows by the look's clearance. Returns its whole width.
local function Layout(columns, rows, wingWidth)
	local body = UI.Body(win)
	local band = BandOpen()
	local top = TOP
	local bagW = columns * STEP - Tile.GAP
	-- The names over the runs set apart take room of their own (gap).
	local tall, colW = rows * STEP + (P.live:IsShown() and P.live.gap or 0), 0
	if band then
		colW = SEAM + P.band:GetWidth()
		tall = math.max(tall, P.band:GetHeight() + Tile.GAP)
	end
	local inL, inR = Inset()
	P.inset = inL
	local gx = inL + SPINE
	local fy = top + tall
	-- Never narrower than the foot's shortest wording (Foot).
	local footW = math.max(bagW + colW, P.footNeed or 0)
	local W, H = gx + footW + inR, fy + 24
	UI.BodyFit(win, W, H)
	-- HUD.Resize keeps the top left corner in place.
	Shy.HUD.Resize(box, win:GetWidth(), win:GetHeight())

	if P.band then
		P.band:SetShown(band)
		P.band:ClearAllPoints()
		P.band:SetPoint("TOPLEFT", body, "TOPLEFT", gx + bagW + SEAM, -top)
	end
	for _, grid in ipairs({ P.live, P.mem }) do
		grid:ClearAllPoints()
		grid:SetPoint("TOPLEFT", body, "TOPLEFT", gx, -top)
	end
	P.foot:ClearAllPoints()
	P.foot:SetPoint("TOPLEFT", body, "TOPLEFT", gx, -fy)
	P.foot:SetSize(footW, FOOT)

	P.spineRule:ClearAllPoints()
	P.spineRule:SetPoint("TOPLEFT", body, "TOPLEFT", inL + 32, -30)
	P.spineRule:SetSize(1, H - 35)
	P.menu:ClearAllPoints()
	P.menu:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", inL + 5, 7)
	P.divide:ClearAllPoints()
	P.divide:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", inL + 8, 7 + FOOT + 4)
	for _, b in ipairs({ P.sortRail, P.bandToggle }) do
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", inL + 4, b.railBottom)
	end
	for _, def in ipairs(railed) do
		local b = def.button
		if b and b:IsShown() then
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", inL + 4, b.railBottom)
		end
	end
	for index, seat in pairs(seats) do PlaceSeat(seat, index) end

	return win:GetWidth()
end

-- The window never jumps between shapes. A held edge draws it in between, and a new shape glides in (Grid.SLIDE).
local morph                        -- an edge is held or was just let go (see Reshape)
local easing                       -- the next layout glides to its shape
local drawn                        -- the columns and rows the window is drawn at, as fractions between shapes
local glide
local glider = CreateFrame("Frame")

local function Glide(self, elapsed)
	local t = math.min(1, glide.t + elapsed / Grid.SLIDE)
	glide.t = t
	local left = 1 - t
	local eased = 1 - left * left * left
	local columns = glide.fromColumns + (glide.columns - glide.fromColumns) * eased
	local rows = glide.fromRows + (glide.rows - glide.fromRows) * eased
	if t >= 1 then
		columns, rows = glide.columns, glide.rows
		self:SetScript("OnUpdate", nil)
	end
	drawn = { columns, rows }
	Layout(columns, rows, glide.wingWidth)
	if t >= 1 then glide = nil end
end

-- Lays the window out for a shape and returns its width there.
local function Settle(columns, rows, wingWidth)
	-- An edge is in the player's hand, so the window stays where the drag has it.
	if morph then return Layout(drawn[1], drawn[2], wingWidth) end
	local W = Layout(columns, rows, wingWidth)
	if easing and drawn and (drawn[1] ~= columns or drawn[2] ~= rows) then
		glide = { fromColumns = drawn[1], fromRows = drawn[2], columns = columns, rows = rows,
			wingWidth = wingWidth, t = 0 }
		Layout(drawn[1], drawn[2], wingWidth)   -- drawn where it was, so it glides from there
		glider:SetScript("OnUpdate", Glide)
	else
		glide = nil
		glider:SetScript("OnUpdate", nil)
		drawn = { columns, rows }
	end
	return W
end

-- The title strip: the name, then the search box GRAB clear of it, so the strip between stays bare to drag by.
-- In a narrow window the box is a button until opened. Then it replaces the name while it has text or focus.
local SEARCH_LEAST = 120
local function Title(W, c)
	-- Start past the emblem. On a look's own title bar, start past its portrait (the emblem is hidden there).
	local band = UI.HeadBand(win)
	local x = band and band.left or 30
	P.emblem:SetShown(not band)
	local size = UI.HEAD.window
	local right = UI.HeadCloseRight(win.shyLook or win, size) + size.control + size.apart
	local room = W - x - right
	local wide = room >= 300
	local open = wide or searchOpen or query ~= ""

	local many = not Locked() and #Store.List() > 1
	local color = c.class and Shy.ClassColor(c.class)
	P.who:SetChoices(many)
	P.who:SetLabel(Store.Name(c), color and { color.r, color.g, color.b } or C.head,
		wide and (room - SEARCH_LEAST - GRAB) or (room - 18 - 4))
	P.who:SetShown(wide or not open)
	-- (The name sits 4 left of x, so its words start at x.)
	local width = wide and math.max(SEARCH_LEAST, room - (P.who:GetWidth() - 4) - GRAB) or room

	local mid = win.shyLook and -UI.HeadStripMid(win.shyLook, size, size.control) or (size.lip + size.line) / 2
	P.who:ClearAllPoints()
	P.who:SetPoint("LEFT", win, "TOPLEFT", x - 4, -mid)
	P.search:SetShown(open)
	P.search:ClearAllPoints()
	P.search:SetPoint("RIGHT", win, "TOPRIGHT", -right, -mid)
	P.search:SetSize(width, band and math.min(band.control, size.control) or size.control)
	P.glass:SetShown(not open)
	P.glass:ClearAllPoints()
	P.glass:SetPoint("RIGHT", win, "TOPRIGHT", -right, -mid)

	-- Enter searches every character, so the hint says so.
	P.hint:SetText("Search all characters")
	if P.hint:GetStringWidth() > width - 26 then P.hint:SetText("Search") end
	P.hint:SetShown(P.edit:GetText() == "")
	return width
end

-- "also 3 in your bank, 5 on other characters": search matches that aren't on screen.
local function Also(isMe, bankStands, width)
	P.hits = {}   -- guid -> search matches on that character
	if not test then
		P.also:SetText("")
		P.edit:SetPoint("BOTTOMRIGHT", P.search, "BOTTOMRIGHT", -4, 0)
		return
	end
	local mine, others = 0, 0
	for _, item in ipairs(ns.Index.All()) do
		item.known, item.kind, item.owner = nil, nil, nil
		if test(item) then
			if item.guid ~= Me() then
				others = others + 1
				P.hits[item.guid] = (P.hits[item.guid] or 0) + 1
			elseif isMe and item.source == "bank" and not bankStands then
				mine = mine + 1
			end
		end
	end
	local hot = function(n) return Shy.Theme.Wrap(C.hot, tostring(n)) end
	local text = ""
	if mine + others > 0 then
		if width < 200 then
			text = "+" .. hot(mine + others)
		elseif width < 360 then
			text = "also " .. hot(mine + others)
		elseif mine > 0 and others > 0 then
			text = "also " .. hot(mine) .. " in your bank, " .. hot(others) .. " on other characters"
		elseif mine > 0 then
			text = "also " .. hot(mine) .. " in your bank"
		else
			text = "also " .. hot(others) .. " on other characters"
		end
		if width >= 200 then text = text .. "  " .. Shy.Theme.Wrap(C.dim, "Enter") end
	end
	P.also:SetText(text)
	P.edit:SetPoint("BOTTOMRIGHT", P.search, "BOTTOMRIGHT", -(text ~= "" and (P.also:GetStringWidth() + 10) or 4), 0)
end

-- Your own bags on the live grid, in display order. Nothing in the bags moves. Also run once the slots made ahead
-- are all made, so every slot has its button before the bags open: none can be made in combat.
local function Carried()
	local bags = {}
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do bags[#bags + 1] = bag end
	if ns.BagBar and ns.BagBar.KeysShown() then bags[#bags + 1] = Enum.BagIndex.Keyring end
	return bags
end

local function Carry()
	local bags = Carried()
	local order = ns.Order
	P.live.prefer = Prefer()
	P.live.sort = order and order.Key() or nil
	P.live.order = P.live.sort and order.Places or nil
	P.live.apart = T.db.apart == true
	P.live:SetBags(bags)
end

-- Made ahead: nothing on the first screen needs your slots or the bank and auctions windows, so they're made a few a
-- frame after login. The rest is made at once when the bags are asked for or combat starts, the last moment a slot
-- can be made.
local AHEAD = { ms = 3, most = 12 }   -- the most one turn does, in milliseconds and slots
local ahead = { jobs = {} }           -- each job is function(most, stop) and returns true once done

-- Runs one job, or all of them (most = math.huge). A job may ask for the window, but Finish never runs inside a turn.
local function Turn(most, stop)
	local jobs = ahead.jobs
	ahead.busy = true
	while jobs[1] do
		if not jobs[1](most, stop) then break end
		table.remove(jobs, 1)
		if most ~= math.huge then break end
	end
	ahead.busy = nil
	return jobs[1] == nil
end

-- Makes everything still left to make, now.
local function Finish()
	if not ahead.jobs[1] or ahead.busy or InCombatLockdown() then return end
	Turn(math.huge, math.huge)
end
Window.Finish = Finish

-- One turn a frame while there's work. None in combat, since its start made the rest.
local Next
Next = Shy.Clocked("bags: made ahead", function()
	ahead.due = nil
	if not ahead.jobs[1] or InCombatLockdown() then return end
	if not Turn(AHEAD.most, debugprofilestop() + AHEAD.ms) then
		ahead.due = true
		C_Timer.After(0, Next)
	end
end)
local function Due()
	if ahead.due or not ahead.jobs[1] then return end
	ahead.due = true
	C_Timer.After(0, Next)
end

-- Queues a job for the turns after login (BankWindow.lua, AuctionWindow.lua). Outside those turns it runs now.
function Window.Ahead(fn)
	if not ahead.on then
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
		return
	end
	ahead.jobs[#ahead.jobs + 1] = function()
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
		return true
	end
	Due()
end

-- The window itself, one part a turn (most = math.huge: all of it). Returns whether it's whole, or can't be.
local Parts
local function MakeAhead()
	if InCombatLockdown() then
		Parts(math.huge)
		if win then Carry() end
		return
	end
	ahead.on = true
	ahead.jobs[1] = Parts
	ahead.jobs[2] = function(most, stop) return P.live:Ahead(Carried(), most, stop) end
	ahead.jobs[3] = function()
		Carry()
		return true
	end
	Due()
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:SetScript("OnEvent", Finish)
	-- Edit Mode shows every piece in its place, the bank and auctions windows among them.
	Shy:On("SHY_HUD_LOCK", Finish)
end

function Window.Refresh()
	-- With the bags closed, a pinned wing is kept as it is shown: its list drawn again from what it showed last.
	if win and not box:IsShown() and WingPinned() and not P.flowing then
		P.flowing = true
		pcall(FillWing)
		P.flowing = nil
		return
	end
	if not (win and box:IsShown()) then return end
	Finish()
	local c, guid, isMe = Who()
	if not c then return end
	-- Other addons' rail buttons are counted first, so the characters' seats stay clear of them.
	local railing = 0
	for _, def in ipairs(railed) do
		if isMe and (def.shown == nil or def.shown() == true) then railing = railing + 1 end
	end
	P.railedShown = railing
	-- The bank window follows the character shown. It's placed first so the search knows whether it's up.
	if ns.BankWindow then ns.BankWindow.Refresh() end
	if ns.AuctionWindow then ns.AuctionWindow.Refresh() end
	local bankUp = BankUp()

	local grid = isMe and P.live or P.mem
	P.live:SetShown(grid == P.live)
	P.mem:SetShown(grid == P.mem)
	P.live.prefer, P.mem.prefer = Prefer(), Prefer()
	if isMe then
		Carry()
	else
		local lists = {}
		for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
			local list = c.bags and c.bags[bag]
			if list then lists[#lists + 1] = list end
		end
		P.mem:SetLists(lists, guid, "bags")
	end
	if grid == P.live then grid:Filter(Sift()) else grid:Filter(test) end
	local columns, rows = grid:Shape()
	if columns == 0 then columns, rows = 4, 4 end

	local name = view.wing
	local wing = name and wings[name]
	local wingWidth
	-- Shown before it's filled, because a live grid only reads the bags once visible.
	P.wingWanted = wing ~= nil
	Shy.HUD.Update(P.wingBox)
	P.wing:SetShown(wing ~= nil)
	for other, w in pairs(wings) do
		if w.frame then w.frame:SetShown(other == name) end
	end

	P.mine = isMe
	-- What an edge drag redraws from, and the shape for Facts.
	P.shown = { c = c, guid = guid, isMe = isMe, bank = bankUp, wingWidth = wingWidth,
		wing = name, columns = columns, rows = rows, gap = isMe and P.live.gap or 0 }
	P.footNeed = nil
	local W = Settle(columns, rows, wingWidth)
	local width = Title(W, c)
	Also(isMe, bankUp, width)
	Spine(guid, rows)
	if Foot(isMe, c) then
		P.footWide = true
		W = Settle(columns, rows, wingWidth)
		width = Title(W, c)
		Also(isMe, bankUp, width)
		Foot(isMe, c)
		P.footWide = nil
	end
	Rail(P.mine)
	if P.band and P.band.OnRefresh then P.band.OnRefresh(P.mine) end
	FillWing()
end

-- The wing was resized, by hand or with the window it's docked to. Refills its list. The bags stay as they are.
function Window.FlowWing()
	-- A width counts as yours once you sized it by hand. One it took from a wider list doesn't.
	P.wingHand = Shy.HUD.HasSize(P.wingBox) and P.wingBox:GetWidth() or nil
	if P.building or P.flowing or not (P.wing and P.wingFoot) then return end
	P.flowing = true
	FillWing()
	P.flowing = nil
end

-- The bag column (BagBar.lua) registers itself here. It's a frame that sizes itself, shown beside the grid while
-- get(mine) is true. set(on) is the rail's switch. Returns false while there's no window to sit in.
function Window.SetBand(frame, _, get, set)
	if not win then return false end
	P.band, P.bandGet, P.bandSet = frame, get, set
	frame:SetParent(win)
	frame:Hide()
	Window.Refresh()
	return true
end

function Window.Look(guid)
	if Locked() and guid and guid ~= Me() then return end
	view.guid = guid ~= Me() and guid or nil
	-- Making room applies to your own bags only.
	if view.wing == "room" and view.guid then
		view.wing = nil
		if ns.Room then ns.Room.Stop() end
	end
	Window.Refresh()
end

-- Removes a character and everything remembered about it, never the one you're playing. Returns whether it did.
function Window.Forget(guid)
	if not Store.Forget(guid) then return false end
	if view.guid == guid then Window.Look(nil) else Window.Refresh() end
	return true
end

-- Leaving the room wing ends making room.
function Window.Open(wing)
	-- Your auctions are a separate window.
	if wing == "auctions" and ns.AuctionWindow then
		if not ns.AuctionWindow.IsShown() then ns.AuctionWindow.Toggle() end
		return
	end
	local was = view.wing
	view.wing = wing
	if was == "room" and wing ~= "room" then
		pointed = nil
		if ns.Room then ns.Room.Stop() end
	end
	Window.Refresh()
	-- On a gamepad the side window takes the pad as it opens, over a window that opened with it (the quest's reward).
	if wing and P.wingWin and UI.PadOn() then UI.PadGo(P.wingWin) end
end

function Window.Wing()
	return view.wing
end

function Window.Point(bag, slot)
	pointed = bag and { bag, slot } or nil
	if P.live and P.live:IsVisible() then P.live:Filter(Sift()) end
end

-- An item's tooltip from a list beside the bags, off its slot's top right so the bags stay in sight. The row owns the
-- tooltip, not the slot. A slot redraws a tooltip it owns every frame, so the two would fight.
function Window.TipAt(row, bag, slot)
	local tile = P.live and P.live:IsVisible() and P.live.where and P.live.where[bag * 1000 + slot]
	UI.GameTipAt(row, (tile and tile:IsVisible()) and tile or nil):SetBagItem(bag, slot)
	GameTooltip:Show()
end

-- The game's own bag settings, in its words and with its calls: Assign to Bag and Ignore this bag. The backpack has
-- only the second.
local BAG_FILTERS = { { "ClassEquipment", "BAG_FILTER_EQUIPMENT" }, { "ClassConsumables", "BAG_FILTER_CONSUMABLES" },
	{ "ClassProfessionGoods", "BAG_FILTER_PROFESSION_GOODS" }, { "ClassJunk", "BAG_FILTER_JUNK" },
	{ "ClassQuestItems", "BAG_FILTER_QUEST_ITEMS" }, { "ClassReagents", "BAG_FILTER_REAGENTS" } }
-- One bag's rows. A gamepad's Manage Bag uses them too (Pad.lua).
function Window.BagRows(bag)
	local F = Enum.BagSlotFlags
	local function Check(text, get, set)
		return { text = text, keep = true, on = get, click = function() set(not get()) end }
	end
	local backpack = bag == Enum.BagIndex.Backpack
	local rows = {}
	if not backpack then
		rows[#rows + 1] = { heading = BAG_FILTER_ASSIGN_TO }
		for _, def in ipairs(BAG_FILTERS) do
			local flag = F[def[1]]
			if flag then
				rows[#rows + 1] = Check(_G[def[2]] or def[1], function() return C_Container.GetBagSlotFlag(bag, flag) end,
					function(on) C_Container.SetBagSlotFlag(bag, flag, on) end)
			end
		end
	end
	rows[#rows + 1] = { heading = BAG_FILTER_IGNORE }
	rows[#rows + 1] = Check(BAG_FILTER_CLEANUP, function()
		if backpack then return C_Container.GetBackpackAutosortDisabled() end
		return C_Container.GetBagSlotFlag(bag, F.DisableAutoSort)
	end, function(on)
		if backpack then C_Container.SetBackpackAutosortDisabled(on) else C_Container.SetBagSlotFlag(bag, F.DisableAutoSort, on) end
	end)
	rows[#rows + 1] = Check(SELL_ALL_JUNK_ITEMS_EXCLUDE_FLAG, function()
		if backpack then return C_Container.GetBackpackSellJunkDisabled() end
		return C_Container.GetBagSlotFlag(bag, F.ExcludeJunkSell)
	end, function(on)
		if backpack then C_Container.SetBackpackSellJunkDisabled(on) else C_Container.SetBagSlotFlag(bag, F.ExcludeJunkSell, on) end
	end)
	return rows
end

local function BagSettings()
	local out = {}
	for bag = Enum.BagIndex.Backpack, NUM_BAG_SLOTS do
		if (C_Container.GetContainerNumSlots(bag) or 0) > 0 then
			local backpack = bag == Enum.BagIndex.Backpack
			local icon = backpack and "Interface\\Buttons\\Button-Backpack-Up"
				or GetInventoryItemTexture("player", C_Container.ContainerIDToInventoryID(bag))
			out[#out + 1] = { text = C_Container.GetBagName(bag) or (backpack and "Backpack" or ("Bag " .. bag)),
				icon = icon, items = Window.BagRows(bag) }
		end
	end
	return out
end

-- Returns rows for UI.Menu, headed by the character shown: bag actions, every wing with a summary, then search.
function Window.Menu()
	local c, _, isMe = Who()
	local items = { { heading = Store.Name(c), context = "Bags" } }
	local function Go(label, wing, glyph, fact, missing)
		local on = DoorOpen(wing)
		items[#items + 1] = {
			text = label, detail = fact, on = on,
			icon = { type(glyph) == "table" and glyph or { glyph, on and C.head or C.dim } },
			disabled = missing ~= nil, tip = missing,
			click = function()
				if wing == "bank" then
					if ns.BankWindow then ns.BankWindow.Toggle() end
				elseif wing == "auctions" and ns.AuctionWindow then
					ns.AuctionWindow.Toggle()
				else
					Window.Open(not on and wing or nil)
				end
			end,
		}
	end
	items[#items + 1] = {
		text = "Clean up bags", disabled = not isMe, primary = isMe or nil,
		tip = not isMe and "Only works on the character you're playing." or nil,
		click = function()
			PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
			C_Container.SortBags()
		end,
	}
	local room = isMe and ns.Room or nil
	if room then
		local first = room.List()[1]
		items[#items + 1] = {
			text = "Make room", on = function() return room.On() end, keep = true,
			detail = first and ("from " .. room.Coins(first.value)) or "nothing to spare",
			tip = "Highlights the cheapest items you could drop or sell, with their vendor price.",
			click = function() room.Toggle() end,
		}
	end
	-- The game keeps these for the character you play.
	if isMe then
		items[#items + 1] = { text = "Bag settings", icon = { { Skin.GLYPH.gear, C.dim } },
			tip = "What each bag is kept for, and whether Clean up and Sell Junk leave it alone.", items = BagSettings() }
	end
	items[#items + 1] = { divider = true }
	local bank, mail, auctions = BankFact(c), (MailFact(c)), (AuctionFact(c))
	Go("Bank", "bank", MEDIA .. "DoorBank", bank or (not c.bank and "not seen yet" or nil),
		not c.bank and "Visit a banker on this character to see its bank here." or nil)
	Go("Mailbox", "mail", MEDIA .. "DoorMail", mail or (c.mail and "empty" or "not seen yet"))
	Go("Auctions", "auctions", MEDIA .. "DoorAuctions", auctions or (c.auctions and "none" or "not seen yet"))
	Go("Gold", "gold", { atlas = "coin-gold" }, c.money and Coins(c.money) or nil)
	if ns.Professions then
		local trades = ns.Professions.Of(c)
		local first = trades and trades[1]
		Go("Professions", "professions", { first and first.icon, coords = UI.ICON_TRIM },
			first and (first.name .. " " .. first.rank) or (trades and "none" or "not seen yet"))
	end
	items[#items + 1] = {
		text = "Search all characters", icon = { { "Interface\\Common\\UI-Searchbox-Icon", C.dim } },
		click = function() Window.OpenSearch() end,
	}
	local favCount = Store.FavoriteCount()
	local favOn = query == "favorite" or query == "fav"
	items[#items + 1] = {
		text = "Favorites", icon = { { MEDIA .. "MarkFavorite" } },
		value = favCount > 0 and tostring(favCount) or "Alt + Right click",
		on = favOn, disabled = favCount == 0 and not favOn or nil,
		tip = "Items you starred with Alt + Right click. They sort first and never sell.",
		click = function()
			if favOn then Window.Unfind() else Window.Find("favorite") end
		end,
	}
	items[#items + 1] = { text = "Kept searches", value = #T.db.searches > 0 and tostring(#T.db.searches) or nil,
		tip = "Searches you use often, a click away. Type one, then keep it here.", items = Window.Kept() }
	items[#items + 1] = { text = "Settings", tool = true, glyph = "options", click = function() T:OpenOptions() end }
	return items
end

function Window.OpenSearch()
	Finish()
	if not P.edit then return end
	searchOpen = true
	Window.Refresh()
	P.edit:SetFocus()
end

function Window.Owns(button)
	if type(button) ~= "table" then return false end
	local grid = Tile.Grid(button)
	if grid ~= nil and grid == P.live then return true end
	return Window.IsBank(button)
end

function Window.IsBank(button)
	return ns.BankWindow ~= nil and ns.BankWindow.Owns(button)
end

-- For Check.lua.
function Window.Rebuild()
	Finish()
	P.live:Build()
	return P.live.count
end

function Window.AnyTile()
	Finish()
	return P.live.tiles[1], P.live
end

-- wing = { frame, Show, Build }.
function Window.AddWing(name, wing)
	wings[name] = wing
	if win and wing.Build then wing.Build(P.wing) end
end

local function Search(text)
	query = strtrim(text)
	test = ns.Search.Compile(query)
	ns.Views.query, ns.Views.test = query, test
	if not test and view.wing == "results" then view.wing = nil end
	Window.Refresh()
	if ns.Pad then ns.Pad.Searched() end   -- (on a gamepad, moves the pad to the first item found)
end

-- Puts words in the search box, as if you typed them.
function Window.Find(text)
	Finish()
	if not P.edit then return end
	searchOpen = true
	P.edit:SetText(text)
	Search(text)
end

-- Like Find, and also opens every character's results, as Enter does (a gamepad's search).
function Window.Seek(text)
	Window.Find(text)
	if test and wings.results then Window.Open("results") end
end

function Window.Unfind()
	if not P.edit then return end
	searchOpen = false
	P.edit:SetText("")
	P.edit:ClearFocus()
	Search("")
end

function Window.Query()
	return query
end

-- The search box on a gamepad (Pad.lua). Typing returns whether it has focus and what's typed. Leave lets go with
-- your words still searched for (B, Escape). Submit searches as Enter does.
function Window.Typing()
	if not P.edit then return false, "" end
	return P.edit:HasFocus() == true, P.edit:GetText() or ""
end

function Window.Erase()
	if not P.edit then return end
	P.edit:SetText("")
	Search("")
end

function Window.Leave()
	if not P.edit then return end
	local text = P.edit:GetText() or ""
	P.edit:ClearFocus()
	if strtrim(text) ~= query then Search(text) end
end

function Window.Submit()
	local enter = P.edit and P.edit:GetScript("OnEnterPressed")
	if enter then enter(P.edit) end
end

-- The grid the window shows: your bags (live) or another character's (stored).
function Window.Grid()
	if not P.live then return nil end
	return P.live:IsShown() and P.live or P.mem
end

-- Kept searches as menu rows (T.db.searches, in the order kept). Also offers keeping or forgetting the current one.
T.defaults.searches = {}
local KEPT_MOST = 12
function Window.Kept()
	local kept, rows, has = T.db.searches, {}, nil
	for index, text in ipairs(kept) do
		if text == query then has = index end
		rows[#rows + 1] = { text = text, on = text == query, click = function() Window.Find(text) end }
	end
	if #rows == 0 then rows[1] = { text = "None yet", disabled = true } end
	-- The search goes in `sub`, so a long one never cuts off the label.
	if has then
		rows[#rows + 1] = { divider = true }
		rows[#rows + 1] = { text = "Forget this search", sub = query, click = function() table.remove(kept, has) end }
	elseif query ~= "" then
		rows[#rows + 1] = { divider = true }
		rows[#rows + 1] = { text = "Keep this search", sub = query, disabled = #kept >= KEPT_MOST,
			tip = #kept >= KEPT_MOST and ("You can keep %d at most. Forget one first."):format(KEPT_MOST) or nil,
			click = function() kept[#kept + 1] = query end }
	end
	return rows
end

-- An edge drag. `morph.at` is where between the shapes the mouse has the window (2.4: four tenths of the way from
-- the second to the third). On release it settles on the nearest shape, which is saved.
local REST = 0.12   -- seconds to come to rest

-- Returns the columns and rows (fractions) at a place between shapes, the two shapes, and the share between them.
local function Between(list, at)
	local i = math.max(1, math.min(#list, math.floor(at)))
	local a, b = list[i], list[i + 1] or list[i]
	local f = math.max(0, math.min(1, at - i))
	return a.columns + (b.columns - a.columns) * f, a.rows + (b.rows - a.rows) * f, a, b, f
end

local function Draw(at)
	morph.at = at
	local columns, rows, a, b, f = Between(morph.list, at)
	if morph.grid then morph.grid:Morph(a.columns, b.columns, f) end
	drawn = { columns, rows }
	local s = P.shown
	local W = Layout(columns, rows, s.wingWidth)
	morph.hold()
	local width = Title(W, s.c)
	Also(s.isMe, s.bank, width)
	local whole = math.floor(rows + 0.5)
	if whole ~= morph.rows then
		morph.rows = whole
		Spine(s.guid, whole)
	end
end

-- Where between its shapes the window is asked to be. By a side: the place that wide (or tall). By a corner: the
-- place nearest the mouse.
local function Asked(wider, taller)
	local list = morph.list
	local width, height = wider and morph.width + wider, taller and morph.height + taller
	local best, off = 1, nil
	for i = 1, #list - 1 do
		local a, b = list[i], list[i + 1]
		local ax, ay = a.columns * STEP, a.rows * STEP
		local vx, vy = b.columns * STEP - ax, b.rows * STEP - ay
		local f
		if width and height then
			f = ((width - ax) * vx + (height - ay) * vy) / (vx * vx + vy * vy)
		elseif width then
			f = (width - ax) / vx
		else
			f = (height - ay) / vy
		end
		f = math.max(0, math.min(1, f))
		local dx = width and (ax + vx * f - width) or 0
		local dy = height and (ay + vy * f - height) or 0
		local d = dx * dx + dy * dy
		if not off or d < off then best, off = i + f, d end
	end
	return best
end

-- Settled on a shape, which is saved. Combat blocks moving a live slot (it would clear it off the window). So in
-- combat the shape is only saved, and the window is laid out once combat ends.
local function Rest()
	local m = morph
	glider:SetScript("OnUpdate", nil)
	glider:UnregisterEvent("PLAYER_REGEN_DISABLED")
	local shape = math.max(1, math.min(#m.list, math.floor(m.at + 0.5)))
	local columns = m.list[shape].columns
	if InCombatLockdown() then
		m.hold(true)
		morph = nil
		T.db.columns = columns
		glider:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	Draw(shape)
	m.hold(true)
	morph = nil
	T.db.columns = columns
	Window.Refresh()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

local function ComeToRest(_, elapsed)
	if InCombatLockdown() then
		Rest()
		return
	end
	local m = morph
	m.t = math.min(1, m.t + elapsed / REST)
	if m.t >= 1 then
		Rest()
		return
	end
	local left = 1 - m.t
	Draw(m.from + (m.to - m.from) * (1 - left * left * left))
end

-- Live slots are the game's own buttons and can't move in combat. If combat starts mid-drag, the shape is kept and
-- the slots wait for combat to end.
glider:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		glider:UnregisterEvent("PLAYER_REGEN_ENABLED")
		Window.Refresh()
		if ns.RefreshOptions then ns.RefreshOptions() end
		return
	end
	if morph then Rest() end
end)

local function Reshape(wider, taller, phase, point)
	if phase == "start" then
		if InCombatLockdown() or not P.shown then return end
		local c, _, isMe = Who()
		local slots = c and BagSlots(c, isMe) or 0
		if slots == 0 then return end
		local list = Shapes(slots, isMe and P.live.count > 0 and P.live or nil)
		-- Grabbed again before it settled, so start from where it is.
		local at = morph and morph.slots == slots and morph.at
		if not at then
			local columns, rows = BagShape(c, isMe)
			at = 1
			for i, shape in ipairs(list) do
				if shape.rows == rows then
					-- Keep it as it is now, even with a column to spare, so grabbing it moves nothing.
					shape.columns, at = columns, i
					break
				end
				if math.abs(shape.columns - columns) < math.abs(list[at].columns - columns) then at = i end
			end
		end
		glide = nil
		glider:SetScript("OnUpdate", nil)
		glider:RegisterEvent("PLAYER_REGEN_DISABLED")
		local grid = P.live:IsShown() and P.live or P.mem
		morph = { list = list, slots = slots, grid = grid.count > 0 and grid or nil,
			hold = Shy.HUD.Hold(box, point) }
		local columns, rows = Between(list, at)
		morph.width, morph.height = columns * STEP, rows * STEP
		Draw(at)
		return
	end
	if not morph or morph.t then return end
	Draw(Asked(wider, taller))
	if phase == "stop" then
		morph.from, morph.to, morph.t = morph.at, math.floor(morph.at + 0.5), 0
		glider:SetScript("OnUpdate", ComeToRest)
	end
end

-- Whether the bags fit themselves. Window.SetAutoShape(false) keeps their current shape.
function Window.AutoShape()
	return T.db.columns <= 0
end

function Window.SetAutoShape(on)
	local columns = 0
	if not on and win then
		local c, _, isMe = Who()
		columns = c and (BagShape(c, isMe)) or 0
	end
	T.db.columns = columns
	easing = true
	Window.Refresh()
	easing = nil
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Your own slots changed while shown. They've already repainted, so only the foot and rail update. The whole window
-- refreshes if the shape changed or it shows anything else.
local function Facts()
	local now = P.shown
	if not (box:IsShown() and now and now.isMe and not now.wing) then return Window.Refresh() end
	local columns, rows = P.live:Shape()
	if columns == 0 then columns, rows = 4, 4 end
	if columns ~= now.columns or rows ~= now.rows or P.live.gap ~= now.gap then return Window.Refresh() end
	if Foot(true, now.c) then return Window.Refresh() end
	Rail(P.mine)
	if P.band and P.band.OnRefresh then P.band.OnRefresh(P.mine) end
end

-- The window's parts, each made in its own turn after login (MakeAhead).
local Part = {}
function Part.Frame()
	box = Shy.HUD.Create({
		id = "shybags",
		title = "ShyBags window",
		width = BOX_W,
		height = BOX_H,
		-- Bottom right, anchored by its top left.
		point = { "TOPLEFT", "BOTTOMRIGHT", -(BOX_W + 8), 96 + BOX_H },
		shown = function()
			local bags, keys = Takeover.Visible()
			return Takeover.IsOn() and (bags or keys)
		end,
		window = true,
		hang = true,
	})
	-- Until you place it, each opening takes the default spot: bottom right, clear of the bars (Shy.HUD.Corner).
	box:HookScript("OnShow", function(self)
		if Shy.HUD.IsPlaced(self) then return end
		local s = self:GetScale()
		local l, _, _, t = Shy.HUD.Corner(self, self:GetWidth() * s, self:GetHeight() * s)
		if not l then return end
		-- Anchored by its top left, as it hangs, so a reshape keeps that corner in place.
		local point = { "TOPLEFT", "BOTTOMLEFT", l, t }
		local was = self.defaultPoint
		if not (was and was[1] == point[1] and math.abs(was[3] - point[3]) < 0.5 and math.abs(was[4] - point[4]) < 0.5) then
			Shy.HUD.SetHome(self, point)
		end
	end)
	win = CreateFrame("Frame", "ShyBagsWindow", box)
	if ns.Pad then ns.Pad.Init(win, { grid = Window.Grid }) end   -- the footer's keys on a gamepad
	win:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
	win:SetSize(BOX_W, BOX_H)
	win:SetToplevel(true)
	win:EnableMouse(true)
	-- Glazed like the pieces on screen, because the bags stay open as you play.
	-- In the game's own look, the portrait shows our mark in your color, or its bag icon on a flat ground.
	win.shyPortrait, win.shyPortraitTint = "Interface\\AddOns\\ShyBags\\Media\\ShyBagsMark", true
	win.shyPortraitIcon, win.shyFlatGround = "Interface\\Icons\\INV_Misc_Bag_08", true
	win.shyIs = "bags"   -- (what it is, for a look that fills portraits by that)
	-- On a gamepad, B puts back a held item first and leaves the box while typing (Pad.Back).
	UI.Head(win, { size = "window", panel = { glazed = true }, close = function()
		if not (ns.Pad and ns.Pad.Back()) then Takeover.Close() end
	end })

	Shy.HUD.DragHandle(box, win)
	-- The grip's square is small because the footer's last count ends there. Its menu is the box's, where the core adds
	-- "Fit bags automatically".
	if Shy.HUD.Grip then
		Shy.HUD.Grip(box, { over = win, core = 8, shape = Reshape, tip = "Drag to make your bags wider or taller." })
	end
end

function Part.Rail()
	local emblem = CreateFrame("Button", nil, win)
	P.emblem = emblem
	emblem:SetSize(18, 18)
	UI.OnHead(emblem, "LEFT", win, "LEFT", 7)
	-- The sack alone, drawn for these 16 units, in the accent. The round mini icon is too fine at this size.
	local icon = emblem:CreateTexture(nil, "ARTWORK")
	icon:SetSize(16, 16)
	icon:SetPoint("CENTER")
	UI.Mipped(icon, MEDIA .. "ShyBagsGlyph")
	Shy.Theme.Tint(icon, Shy.Theme.icon)
	emblem:SetScript("OnClick", function() T:OpenOptions() end)
	emblem:SetScript("OnEnter", function(self)
		UI.Tip(self, "ShyBags", nil, { side = "TOP", hints = { { "left", "Settings" } } })
	end)
	emblem:SetScript("OnLeave", function(self) UI.TipHide(self) end)

	P.menu = CreateFrame("Button", nil, win)
	P.menu:SetSize(22, FOOT)
	P.menu:SetPoint("BOTTOMLEFT", 5, 7)
	-- Three bars, each a whole number of screen pixels (UI.LineFit). Two units rarely are, so the middle one takes the
	-- remainder.
	local bars, gaps = {}, {}
	for i = 1, 3 do
		local bar = P.menu:CreateTexture(nil, "OVERLAY")
		bar:SetWidth(12)
		bar:SetColorTexture(1, 1, 1, 1)   -- white, so it can be tinted as a glyph
		UI.LineFit(bar)
		bars[i] = bar
	end
	for i = 1, 2 do
		gaps[i] = P.menu:CreateTexture(nil, "OVERLAY")
		gaps[i]:SetWidth(12)
		UI.LineFit(gaps[i])
	end
	bars[2]:SetPoint("LEFT", P.menu, "CENTER", -6, 0)
	gaps[1]:SetPoint("BOTTOMLEFT", bars[2], "TOPLEFT")
	bars[1]:SetPoint("BOTTOMLEFT", gaps[1], "TOPLEFT")
	gaps[2]:SetPoint("TOPLEFT", bars[2], "BOTTOMLEFT")
	bars[3]:SetPoint("TOPLEFT", gaps[2], "BOTTOMLEFT")
	UI.KeyPress(P.menu, { fill = C.bg, glyphs = bars, sink = { bars[2] } })
	railButtons[#railButtons + 1] = P.menu
	P.menu:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		UI.Menu(self, Window.Menu, {
			side = "right", join = true, width = 200,
			onShow = function(owner) owner:SetOpen(true) end,
			onHide = function(owner) owner:SetOpen(false) end,
		})
	end)
	P.menu:HookScript("OnEnter", function(self)
		if UI.MenuOwner() == self then return end
		UI.Tip(self, "Menu", "Clean up, the bank, the mailbox, your auctions, gold, professions, search and settings.", { side = "TOP" })
	end)
	P.menu:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	P.divide = Rule(win)
	P.divide:SetSize(16, 1)
	P.divide:SetPoint("BOTTOMLEFT", UI.Body(win), "BOTTOMLEFT", 8, 7 + FOOT + 4)

	P.who = UI.MenuButton(win, {
		font = UI.NameFont(UI.TYPE.label), height = 18, tip = "Choose a character", drag = box,
		menu = {
			icon = SEAT, art = 32, width = 210, font = UI.NameFont(UI.TYPE.body),
			foot = function()
				local gold = ns.Views.Gold()
				return "On this realm", Coins(gold.hand)
			end,
		},
		items = function() return Window.Faces(Store.List()) end,
	})
	UI.OnHead(P.who, "LEFT", win, "LEFT", 26)
	P.who.shyHeadPiece = true   -- drawn over a look's frame like its title bar text

	-- The search button, for a title too narrow for the box.
	P.glass = CreateFrame("Button", nil, win)
	P.glass:SetSize(18, 18)
	P.glass.shyHeadPiece = true
	local lens = P.glass:CreateTexture(nil, "OVERLAY")
	lens:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	lens:SetSize(12, 12)
	lens:SetPoint("CENTER", 0, -1)
	P.glass:SetScript("OnClick", function()
		if not Shy.HUD.WasDragged(box) then Window.OpenSearch() end
	end)
	P.glass:SetScript("OnEnter", function(self)
		UI.Tip(self, "Search", "Your bags and every character's.", { side = "TOP" })
	end)
	P.glass:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	UI.KeyPress(P.glass, { fill = C.bg, glyphs = { lens }, sink = { lens } })
	Shy.HUD.Carry(box, P.glass)
end

function Part.Search()
	-- Buttons go on the rail, so the title strip stays a drag handle.
	local function RailButton(glyph, bottom)
		local b = CreateFrame("Button", nil, win)
		b:SetSize(24, RAIL_BUTTON)
		b:SetPoint("BOTTOMLEFT", UI.Body(win), "BOTTOMLEFT", (P.inset or 0) + 4, bottom)
		b.railBottom = bottom
		b.glyph = b:CreateTexture(nil, "OVERLAY")
		if glyph then b.glyph:SetTexture(MEDIA .. glyph) end
		b.glyph:SetSize(16, 16)
		b.glyph:SetPoint("CENTER", 0, 0)
		UI.KeyPress(b, { fill = C.bg, glyphs = { b.glyph }, sink = { b.glyph } })
		railButtons[#railButtons + 1] = b
		b:SetBare(UI.LookGameArt() == true)
		-- on keeps the plate lit. color tints the glyph (default: lit or dim with the plate). It's called at every bag
		-- change, so it only restyles when its state changes.
		function b:Lit(on, color)
			on = on and true or false
			if self.litOn == on and self.litColor == color then return end
			self.litOn, self.litColor = on, color
			self:SetMark(color)
			self:SetOn(on)
		end
		b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		b:Hide()
		return b
	end
	P.RailButton = RailButton
	P.sortRail = RailButton("RailSort", 7 + FOOT + 4 + 1 + 4)
	P.sortRail:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	P.sortRail:SetScript("OnClick", function(self, mouseButton)
		UI.TipHide(self, true)
		local order = ns.Order
		if not order then return end
		if mouseButton == "RightButton" then
			order.Menu(self, { side = "right", join = true })
		else
			order.Set("type")
		end
	end)
	P.sortRail:HookScript("OnEnter", function(self)
		if UI.MenuOwner() == self then return end
		local kind, _, name = ns.Order.Now()
		local says = "Nothing in your bags moves."
		if kind and not P.live:Settled() then
			says = "Your bags changed since they were sorted."
		elseif kind then
			says = "Now: " .. name:lower() .. "."
		end
		UI.Tip(self, "Sort your bags", says, { side = "TOP", hints = { { "left", "Sort by type" }, { "right", "More sorts" } } })
	end)
	P.bandToggle = RailButton("RailBags", 7 + FOOT + 4 + 1 + 4 + RAIL_STEP)
	P.bandToggle:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		if not P.band then return end
		P.bandSet(not BandOpen())
		if BandOpen() and P.band.Reveal then P.band.Reveal() end
		Window.Refresh()
		if ns.RefreshOptions then ns.RefreshOptions() end
	end)
	P.bandToggle:HookScript("OnEnter", function(self)
		UI.Tip(self, "Bag slots", "The bags you carry, in a column beside your items. Hover one to see what's in it, or drag a bag to swap it.",
			{ side = "TOP", hints = { { "left", BandOpen() and "Hide" or "Show" } } })
	end)

	P.search = Plate(win)
	UI.Field(P.search)
	P.search:SetHeight(18)
	P.search.shyHeadPiece = true
	local glass = P.search:CreateTexture(nil, "ARTWORK")
	glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	glass:SetSize(12, 12)
	glass:SetPoint("LEFT", 5, -1)
	UI.Tint(glass, C.dim)
	P.edit = CreateFrame("EditBox", nil, P.search)
	P.edit:SetPoint("TOPLEFT", 20, 0)
	P.edit:SetPoint("BOTTOMRIGHT", -4, 0)
	P.edit:SetAutoFocus(false)
	P.edit:SetFontObject(UI.TextFont(UI.TYPE.note))
	P.edit:SetMaxLetters(80)
	P.hint = UI.Text(P.search, "", UI.TYPE.note, false, C.dim)
	P.hint:SetPoint("LEFT", 20, 0)
	P.hint:SetPoint("RIGHT", -6, 0)
	P.hint:SetWordWrap(false)
	P.also = UI.Text(P.search, "", UI.TYPE.small, false, C.dim)
	P.also:SetPoint("RIGHT", -6, 0)
	P.also:SetWordWrap(false)
	local pending
	P.edit:SetScript("OnTextChanged", function(self, userInput)
		P.hint:SetShown(self:GetText() == "")
		if not userInput then return end
		-- Debounced.
		local mine = {}
		pending = mine
		C_Timer.After(0.15, function()
			if pending == mine then Search(self:GetText()) end
		end)
	end)
	P.edit:SetScript("OnEnterPressed", function(self)
		Search(self:GetText())
		if test and wings.results then Window.Open("results") end
		self:ClearFocus()
	end)
	P.edit:SetScript("OnEscapePressed", function(self)
		-- On a gamepad, Escape dismisses the game's keyboard. What you typed stays searched for, as with B.
		if UI.PadOn() then return Window.Leave() end
		self:SetText("")
		self:ClearFocus()
		Search("")
	end)
	-- A search held while you look elsewhere keeps the lens lit, so a filtered window never looks like a plain one.
	local function SearchLook()
		local typing, over = P.edit:HasFocus(), P.searchOver
		UI.SetBorder(P.search, typing and C.hot or (over and C.dim or C.border))
		UI.Tint(glass, typing and C.hot or ((over or P.edit:GetText() ~= "") and C.head or C.dim))
	end
	P.edit:HookScript("OnTextChanged", SearchLook)
	-- On a gamepad the footer's keys follow the box's keyboard focus (Pad.lua).
	P.edit:SetScript("OnEditFocusGained", function()
		SearchLook()
		if UI.PadOn() then UI.PadFootSoon() end
	end)
	P.edit:SetScript("OnEditFocusLost", function(self)
		SearchLook()
		if UI.PadOn() then UI.PadFootSoon() end
		if searchOpen and self:GetText() == "" then
			searchOpen = false
			C_Timer.After(0, Window.Refresh)
		end
	end)
	-- Until it's typed in, the search box drags the window like the strip it sits on.
	local cover = Shy.HUD.CarryEdit(box, P.edit, P.search)
	-- Hover goes to the cover while nobody types, and to the box itself once they do.
	for _, part in ipairs({ cover, P.edit }) do
		part:HookScript("OnEnter", function() P.searchOver = true; SearchLook() end)
		part:HookScript("OnLeave", function() P.searchOver = false; SearchLook() end)
	end
	-- The cover lies over the whole box, so a click anywhere on it (the lens too) puts the cursor in.
end

function Part.Body()
	P.spineRule = Rule(win)

	P.live = Grid.New(win, true)
	P.mem = Grid.New(win, false)
	P.live.onChange = function()
		if P.building then return end
		Facts()
	end

	P.foot = Plate(win)
	P.home = CreateFrame("Button", nil, P.foot)
	P.home:SetPoint("TOPLEFT", 1, -1)
	P.home:SetPoint("BOTTOMLEFT", 1, 1)
	P.home:SetWidth(40)
	-- The hover fill sits under the count, like a door's. A highlight layer would cover the words.
	P.home.fill = P.home:CreateTexture(nil, "BACKGROUND")
	P.home.fill:SetAllPoints()
	UI.Paint(P.home.fill, C.row, 0.95)
	P.home.fill:Hide()
	P.homeLit = P.home:CreateTexture(nil, "OVERLAY")
	P.homeLit:SetPoint("BOTTOMLEFT", P.foot, "TOPLEFT", 0, 0)
	P.homeLit:SetPoint("BOTTOMRIGHT", P.home, "TOPRIGHT", 0, 1)
	P.homeLit:SetHeight(2)
	UI.Paint(P.homeLit, C.alert)
	P.homeLit:Hide()
	P.home:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		if ns.Room then ns.Room.Toggle() end
	end)
	P.home:SetScript("OnEnter", function(self)
		self.fill:Show()
		local room = ns.Room
		if not room then return end
		if room.On() then
			UI.Tip(self, "Making room", nil, { side = "TOP", hints = { { "left", "Stop" } } })
		else
			if #room.List() == 0 then
				UI.Tip(self, "Make room", "Nothing is safe to drop.", { side = "TOP" })
			else
				UI.Tip(self, "Make room", "Highlights the cheapest items you could drop or sell.", { side = "TOP",
					hints = { { "left", "Highlight them" } } })
			end
		end
	end)
	P.home:SetScript("OnLeave", function(self)
		self.fill:Hide()
		UI.TipHide(self)
	end)
	P.home:EnableMouse(false)
	P.free = Rounded(P.home, 11)
	P.free:SetPoint("LEFT", P.foot, "LEFT", 6, 0)
	P.of = Rounded(P.home, 11, C.dim)
	P.of:SetPoint("LEFT", P.free, "RIGHT", 0, 0)
	doors.bank = Door(P.foot, "DoorBank", "bank")
	doors.mail = Door(P.foot, "DoorMail", "mail")
	doors.auctions = Door(P.foot, "DoorAuctions", "auctions")
	doors.gold = Door(P.foot, nil, "gold")
	doors.gold:SetPoint("RIGHT", P.foot, "RIGHT", -1, 0)
	WearLook()
end

function Part.Wing()
	local function CloseWing()
		-- (Closing it unpins it. With the bags closed there is no refresh to take it down: it goes now.)
		if WingPinned() then T.db.pins.wings[P.shown.wing] = nil end
		Window.Open(nil)
		if not box:IsShown() then
			P.wingWanted = false
			if P.shown then P.shown.wing = nil end
			Shy.HUD.Update(P.wingBox)
		end
	end
	P.wingBox = Shy.HUD.Create({
		id = "shybags.wing",
		title = "ShyBags side window",
		width = WING_EDGE + 256 + WING_EDGE,   -- the lists' width
		height = BOX_H,
		-- Where it goes when dragged away from the bags with no saved place: the screen's middle.
		point = { "TOP", "CENTER", 0, 200 },
		shown = function() return P.wingWanted == true and (box:IsShown() or WingPinned()) end,
		window = true,
		hang = true,
		dock = { to = "shybags", side = "RIGHT", label = "Beside the bags", tall = true },
	})
	P.wingWin = CreateFrame("Frame", "ShyBagsWing", P.wingBox)
	P.wingWin:SetAllPoints(P.wingBox)
	P.wingWin:SetToplevel(true)
	P.wingWin:EnableMouse(true)
	local head = UI.Head(P.wingWin, { size = "window", title = "", close = CloseWing, panel = { glazed = true },
		icon = Shy.Skin.GLYPH.unpinned })
	P.wingIcon = head.icon
	P.wingPin = UI.PinHead(head, WingPinned, function()
		local name = P.shown and P.shown.wing
		if not name then return end
		T.db.pins = T.db.pins or {}
		T.db.pins.wings = T.db.pins.wings or {}
		T.db.pins.wings[name] = not WingPinned() or nil
		P.wingPin.Paint()
		Shy.HUD.Update(P.wingBox)
	end, "Keeps it up when your bags close. Dock it anywhere on the HUD.")
	Shy.HUD.DragHandle(P.wingBox, P.wingWin)
	-- On a gamepad, the shown wing says where the pad goes first.
	UI.PadFirst(P.wingWin, function()
		local wing = view.wing and wings[view.wing]
		return wing and wing.PadFirst and wing.PadFirst() or nil
	end)
	P.wing = CreateFrame("Frame", nil, P.wingWin)
	P.wingFoot = Plate(P.wingWin)
	P.wingHead, P.wingTitle = head, head.title
	P.wingDetail = Rounded(P.wingFoot, 10.5, C.dim)
	P.wingDetail:SetPoint("LEFT", 6, 0)
	P.wingRight = Rounded(P.wingFoot, 10.5, C.dim)
	P.wingRight:SetPoint("RIGHT", -6, 0)
	P.wingLedger = CreateFrame("Button", nil, P.wingFoot)
	P.wingLedger:SetHeight(FOOT)
	P.wingLedger:SetPoint("RIGHT", P.wingFoot, "RIGHT", -2, 0)
	P.wingLedger.text = Rounded(P.wingLedger, 10.5, C.head)
	P.wingLedger.text:SetPoint("RIGHT", -4, 0)
	P.wingLedger.text:SetText("Ledger \226\128\186")
	P.wingLedger:SetWidth(math.ceil(P.wingLedger.text:GetUnboundedStringWidth()) + 8)
	P.wingLedger:SetScript("OnEnter", function(self)
		UI.Ink(self.text, C.text)
		UI.Tip(self, "Gold Ledger", "Gold history across characters and your best sources of profit.", { side = "TOP" })
	end)
	P.wingLedger:SetScript("OnLeave", function(self)
		UI.Ink(self.text, C.head)
		UI.TipHide(self)
	end)
	P.wingLedger:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if ns.LedgerWindow and ns.LedgerWindow.Open then ns.LedgerWindow.Open() end
	end)
	P.wingLedger:Hide()
	function Window.LedgerButton() return P.wingLedger end
	-- Added last, because the grip reflows the wing as it takes hold.
	if Shy.HUD.Grip then
		Shy.HUD.Grip(P.wingBox, { over = P.wingWin, flow = function() Window.FlowWing() end, min = WING_MIN,
			tip = "Drag to make it wider or taller." })
	end
end

function Part.Wings()
	for name, wing in pairs(wings) do
		if wing.Build then wing.Build(P.wing, name) end
	end
end
local PARTS = { Part.Frame, Part.Rail, Part.Search, Part.Body, Part.Wing, Part.Wings }
local made, broken = 0, false   -- parts made so far. broken: one failed, so the game's bags stay

Parts = function(most)
	while made < #PARTS do
		made = made + 1
		local ok, err = pcall(PARTS[made])
		if not ok then
			made, broken, win = #PARTS, true, nil
			wipe(ahead.jobs)   -- (everything here depends on the window)
			T:Print("the window failed to load, so the default bags stay. See your error log.")
			geterrorhandler()(err)
			Takeover.Set(false)
			return false
		end
		if most ~= math.huge then return made == #PARTS end
	end
	return true
end

-- Re-entrancy guard: painting a grid calls Refresh, and Refresh paints grids.
local refresh = Window.Refresh
function Window.Refresh()
	if P.building then return end
	P.building = true
	local ok, err = pcall(refresh)
	P.building = false
	if not ok then geterrorhandler()(err) end
end

-- The look changed (waits while the bags are closed). Heritage Frame moves HeadCloseReserve, where the search box
-- sits. A frame of another width moves the rail and grid (Inset), so the whole window is laid out again.
local function Rewear()
	WearLook()
	if not (win and P.shown and box and box:IsShown()) then return end
	if Inset() ~= P.inset then return Window.Refresh() end
	local s = P.shown
	Title(win:GetWidth(), s.c)
end
Shy:On("SHY_THEME", function()
	if not (box and Shy.WhenSeen(box, "bags: the look", Rewear)) then Rewear() end
end)
-- The look's clearance around the body changed (UI.Body).
Shy:On("SHY_BODY", function(f)
	if f ~= win or not (P.shown and box and box:IsShown()) then return end
	Window.Refresh()
end)

local function Run(fn)
	local ok, err = pcall(fn)
	if not ok then geterrorhandler()(err) end
end

-- What you opened from the rail goes with your bags and comes back with them. Each opens where you left it. Only
-- what a click on the rail opened is the bags': a window you opened some other way stays as you left it.
local function Attach(up)
	if up == bagsUp then return end
	bagsUp = up
	for _, def in ipairs(railed) do
		if Attachable(def) then
			if up then
				local back = def.stowed and (def.shown == nil or def.shown() == true)
				def.stowed = nil
				if back then
					def.held = true
					Run(def.open)
				end
			elseif def.held and Lit(def) then
				-- (Pinned, it stays up when the bags close; still held so unpinning later closes it with them.)
				if not (def.pinned and def.pinned()) then
					Run(def.close)
					def.stowed = true
				end
			else
				def.held = nil
			end
		end
	end
end

local stationSoon = false
local function ApplyStation()
	if Locked() and view.guid then view.guid = nil end
	if not (win and box and box:IsShown()) then return end
	Window.Refresh()
	if UI.PadOn() then
		local at = UI.PadAt and UI.PadAt()
		for _, seat in ipairs(seats) do
			if at == seat and ns.Pad and ns.Pad.First then
				UI.PadAim(win, function() return ns.Pad.First(P.live) end)
				break
			end
		end
		if UI.PadFootSoon then UI.PadFootSoon() end
	end
end

function Window.OnStation()
	ApplyStation()
	if stationSoon then return end
	stationSoon = true
	C_Timer.After(0, function()
		stationSoon = false
		ApplyStation()
	end)
end

-- Nothing is made at login, since the first screen never shows the window. MakeAhead makes it over the frames after.
function Window.Init()
	Shy:On("SHY_AUCTION", function(why)
		if why == "shown" or why == "closed" then Window.OnStation() end
	end)
	local station = CreateFrame("Frame")
	station:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
	station:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
	station:SetScript("OnEvent", function(_, _, kind)
		local kinds = Enum and Enum.PlayerInteractionType
		if kinds and (kind == kinds.MailInfo or kind == kinds.Auctioneer) then Window.OnStation() end
	end)
	for _, event in ipairs({ "UIParentPanelManager.ShowUIPanel", "UIParentPanelManager.HideUIPanel", "UIParentPanelManager.ForcePanelHide" }) do
		EventRegistry:RegisterCallback(event, function(_, frame)
			if frame ~= nil and (frame == MailFrame or frame == AuctionHouseFrame or frame == AuctionFrame) then
				Window.OnStation()
			end
		end, Window)
	end
	-- Blizzard's bags clear "new" on closing. Reparented, they never do, so it's cleared here.
	C_NewItems.ClearAll()
	if ns.Fresh then ns.Fresh.Seen() end
	EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton", function(_, button)
		if Window.Owns(button) then Tile.Paint(button) end
	end, Window)

	Takeover.OnChange(function(visible, keysUp)
		-- This runs first when the bags open, so the window is whole before anything else hears it.
		if visible or keysUp then Finish() end
		if not (win and P.live) then return end
		if not visible and not keysUp then
			P.live:Seen()
			if ns.Fresh then ns.Fresh.Seen() end
			view.guid = nil
			if (view.wing == "results" or view.wing == "room") and not WingPinned() then view.wing = nil end
			pointed = nil
			if ns.Room then ns.Room.Stop() end
			searchOpen = false
			if query ~= "" then
				P.edit:SetText("")
				query, test = "", nil
				ns.Views.query, ns.Views.test = "", nil
			end
		end
		Shy.HUD.Update(box)
		Shy.HUD.Update(P.wingBox)
		Window.Refresh()
		Attach(visible or keysUp)
	end)
	Takeover.OnSwitch(function()
		if box then Shy.HUD.Update(box) end
		if P.wingBox then Shy.HUD.Update(P.wingBox) end
	end)
	ns.Bank.OnChange(function(_, justOpened) if not justOpened then Window.Refresh() end end)
	ns.Marks.OnRefresh(function(only)
		if not (box and box:IsShown()) then return end
		if only then
			for key in pairs(only) do
				local tile = P.live.where and P.live.where[key]
				if tile and P.live:IsVisible() then Tile.Paint(tile) end
			end
		else
			P.live:Paint()
			-- What a quest needs changed, so which doors it's behind may have changed too.
			DoorPins(select(3, Who()))
		end
		if ns.BankWindow then ns.BankWindow.Paint(only) end
	end)
	Shy:On("SHY_BAGS_SCANNED", function(guid, source)
		if not (box and box:IsShown()) or P.soon then return end
		-- Your own bags changed while shown. Their slots already repainted and reported it (onChange, Facts).
		local s = P.shown
		if source == "bags" and guid == Me() and s and s.isMe and not s.wing then return end
		P.soon = true
		C_Timer.After(0, function()
			P.soon = false
			Window.Refresh()
		end)
	end)
	-- Every slot gets its button before the bags first open, since combat blocks making, moving or retargeting one.
	MakeAhead()
	Takeover.Set(not ns.T.asleep)
end

-- Your bags are always this window, on a gamepad too. Only ShyBags asleep gets the game's bags back (Takeover.lua).
function Window.Apply()
	Takeover.Set(not broken and not ns.T.asleep)
	if win and not ns.T.asleep then Window.Refresh() end   -- the bags' shape, after a reset
end

function T:OpenWindow()
	Takeover.Open()
end

function T:OpenGold()
	Takeover.Open()
	Window.Open("gold")
end

function T:OpenMail()
	Takeover.Open()
	Window.Open("mail")
end

function T:GoldGlance()
	local gold = ns.Views.Gold()
	local mine, others = UnitGUID("player"), 0
	for _, row in ipairs(gold.rows) do
		if row.guid ~= mine then others = others + row.hand end
	end
	return { today = gold.today, week = gold.week, waiting = gold.mail + gold.sold, others = others }
end

-- ShyPanel's info bars. While asleep, they keep their own clicks, which open the game's bags.
local function Awake() return Shy.addons.Bags == T end
if Shy.Panel then Shy.Panel.Add({ id = "gold",
	hint = function() return Awake() and "Open your gold" or "Open your bags" end,
	click = function()
		if Awake() then return T:OpenGold() end
		if not InCombatLockdown() then ToggleAllBags() end
	end,
	more = function()
		if not Awake() then return {} end
		local C, glance, rows = Shy.UI.colors, T:GoldGlance(), {}
		local function Made(label, copper)
			if copper == 0 then return end
			rows[#rows + 1] = { text = label, color = C.dim, right = (copper > 0 and "+" or "-") .. Shy.UI.Money(math.abs(copper)),
				rightColor = copper > 0 and C.good or C.bad }
		end
		Made("Today", glance.today)
		Made("This week", glance.week)
		if glance.waiting > 0 then
			rows[#rows + 1] = { text = "In the mail", color = C.dim, right = Shy.UI.Money(glance.waiting), rightColor = C.alert }
		end
		if glance.others > 0 then
			rows[#rows + 1] = { text = "All characters", color = C.dim, right = Shy.UI.Money(Shy.Money() + glance.others), rightColor = C.text }
		end
		return rows
	end })
Shy.Panel.Add({ id = "bags",
	click = function()
		if Awake() then return T:OpenWindow() end
		if not InCombatLockdown() then ToggleAllBags() end
	end })

-- Your mailbox as you last saw it: its letters, the gold in them, and the first to go back.
local function Box()
	local c = Awake() and Store.Me()
	local rows = c and c.mail and c.mail.rows
	if not rows or #rows == 0 then return nil end
	local gold, first = 0, nil
	for _, row in ipairs(rows) do
		gold = gold + (row.money or 0)
		if not row.sent and row.exp and (not first or row.exp < first) then first = row.exp end
	end
	return #rows, gold, first
end

Shy.Panel.Add({ id = "mail",
	hint = function() return Awake() and "Open your mail" or nil end,
	click = function() if Awake() then T:OpenMail() end end,
	say = function()
		local C = Shy.UI.colors
		local color = Shy.Facts.Mail() and C.alert or C.dim
		local n = Box()
		return n and tostring(n) or "", color
	end,
	more = function()
		local n, gold, first = Box()
		if not n then return {} end
		local C, rows = Shy.UI.colors, {}
		rows[#rows + 1] = { text = "Letters", color = C.dim, right = tostring(n), rightColor = C.text }
		if gold > 0 then rows[#rows + 1] = { text = "Gold", color = C.dim, right = Shy.UI.Money(gold), rightColor = C.alert } end
		if first then
			local left, soon = ns.Views.Left(first)
			rows[#rows + 1] = { text = "First to go back", color = C.dim, right = left, rightColor = soon and C.bad or C.text }
		end
		return rows
	end })

-- Your auctions as you last saw them: how many are up, how many sold.
local function Auctions()
	local c = Awake() and Store.Me()
	local list = c and c.auctions or {}
	local up, sold = 0, 0
	for _, auction in ipairs(list) do
		if auction.sold then sold = sold + 1 else up = up + 1 end
	end
	return list, up, sold
end

local AUCTIONS_LISTED = 12   -- auctions a hover names before it counts the rest

Shy.Panel.Add({ id = "auctions", group = "goods", priority = 45, order = 62, bar = "left", at = "right", side = "mid", glyph = "auction",
	label = "Auctions", desc = "How many of your auctions are up, and how many sold. Click it to see them.",
	hint = "Your auctions",
	events = { "OWNED_AUCTIONS_UPDATED" },
	click = function() if Awake() then Window.Open("auctions") end end,
	say = function()
		local _, up, sold = Auctions()
		if up + sold == 0 then return nil end
		local C = Shy.UI.colors
		if sold == 0 then return tostring(up), C.text end
		return up .. " " .. Shy.Theme.Wrap(C.alert, sold .. " sold"), C.text
	end,
	tip = function(owner)
		local list, up, sold = Auctions()
		if #list == 0 then return end
		local C, rows = Shy.UI.colors, {}
		for i, auction in ipairs(list) do
			if i > AUCTIONS_LISTED then
				rows[#rows + 1] = { text = ("and %d more"):format(#list - AUCTIONS_LISTED), quiet = true }
				break
			end
			local id = Store.ItemID(auction.item or "")
			local name = id and (select(4, Store.Fact(id)) or C_Item.GetItemNameByID(id)) or "?"
			if (auction.n or 1) > 1 then name = name .. " x" .. auction.n end
			local left, soon
			if auction.sold then left = "Sold" elseif auction.exp then left, soon = ns.Views.Left(auction.exp) end
			rows[#rows + 1] = { text = name, color = C.text, wrap = false, right = left or "",
				rightColor = auction.sold and C.good or soon and C.alert or C.dim }
		end
		local note = up .. " up" .. (sold > 0 and (", " .. sold .. " sold") or "")
		Shy.UI.Tip(owner, "Auctions", nil, { side = "TOP", note = note, sections = { { rows = rows } },
			hints = { { "left", "Your auctions" } } })
	end })

Shy:On("SHY_BAGS_SCANNED", function(_, source)
	if source ~= "mail" and source ~= "sent" and source ~= "auctions" then return end
	Shy.Panel.Changed("mail")
	Shy.Panel.Changed("auctions")
end)
end

-- For other addons. Adds a button to the rail, above the bag row's switch, while your own bags are shown.
--   T:RegisterRailButton({ id, order, click = function() end,
--       icon = an addon's mark, or glyph = one of the family's by name (Shy.Hover.GLYPHS: "object", "clock"),
--       shown = function() return bool end, lit = function() return bool end,
--       glimmer = function() return bool end,   -- it has something for you (UI.Glimmer)
--       tip = function(button) end,            -- its hover
--       close = function() end, open = function() end })
-- With lit, close and open, what a click opens is tied to your bags. It closes with them and opens again with them.
-- Opened or closed some other way, it's yours again. Call T:RefreshRail(id) as it opens or closes.
-- The functions are called again at every bag change and on T:RefreshRail([id]), so keep them cheap.
function T:RegisterRailButton(def)
	assert(type(def) == "table" and def.id and def.click, "a rail button needs an id and a click")
	for index, other in ipairs(railed) do
		if other.id == def.id then
			table.remove(railed, index)
			break
		end
	end
	def.wasPinned = def.pinned ~= nil and def.pinned() == true
	railed[#railed + 1] = def
	table.sort(railed, function(a, b)
		if (a.order or 99) ~= (b.order or 99) then return (a.order or 99) < (b.order or 99) end
		return tostring(a.id) < tostring(b.id)
	end)
	if win then Window.Refresh() end
end

-- A rail button's state changed outside the bags (a price, a purchase), so ask again while the window is up. Only
-- other addons' buttons are asked (with an id, only that one). The bags' own sort check waits for the bags to change.
function T:RefreshRail(id)
	-- Closed by hand while your bags are up, or opened again while they're away: it's not theirs any more.
	for _, def in ipairs(railed) do
		if (id == nil or def.id == id) and Attachable(def) then
			local lit = Lit(def)
			if def.held and not lit then def.held = nil end
			if not bagsUp and def.stowed and lit then def.stowed, def.held = nil, nil end
			-- Unpinning while the bags are up ties it back to them, even if kept across a reload or opened elsewhere.
			local pin = def.pinned ~= nil and def.pinned() == true
			if def.wasPinned and not pin and bagsUp and lit then def.held = true end
			def.wasPinned = pin
		end
	end
	if not (box and box:IsShown()) then return end
	local was = P.railedShown
	Railed(P.mine, id)
	if P.railedShown ~= was then Window.Refresh() end
end

-- For other addons. test(place) returns true while your "bank" or "mail" holds something a quest needs you to
-- carry. The quest mark then shows on that door in the window's foot.
function T:Holds(test)
	holds[#holds + 1] = test
	if win then Window.Refresh() end
end

-- For an addon that shows the bags for a moment (ShyCore's quest dialog, at a reward). These say whether the window
-- takes the place of the bags and whether it's up, and close it again.
function T:WindowOn()
	return Takeover.IsOn() == true
end

function T:WindowShown()
	return (Takeover.Visible()) == true
end

function T:CloseWindow()
	Takeover.Close()
end
