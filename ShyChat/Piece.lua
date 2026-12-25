-- HUD pieces for chat windows out of the dock, so ShyCore drags, snaps and docks them like any other piece.
--
-- Each lone window, and each shell (Shells.lua), gets an empty HUD piece the size of its visible panel. The chat window
-- is anchored to that piece at a fixed offset, so it follows when the piece is dragged, docked or moved by its host.
-- Nothing here docks or undocks a window in the game's chat dock, or writes a field on a game frame. In gamepad mode
-- that would taint the dock (Row.lua).
--
-- Other code in this addon still places windows with SetPoint. The next P.Sync sees that the window is no longer
-- anchored to its piece, and moves the piece there.
--
-- Ids are "shychat.out1", "shychat.out2" and so on, and "shychat.second" for a layout's second chat, which info bars
-- dock to. ShyCore's saved places are shared by all characters, so a copy is also saved per character (Record).
-- API: P.Sync, P.Take, P.Dragging, P.Docked, P.Rect.

local ADDON, ns = ...
local HUD = Shy.HUD
local Row, Sh = ns.Row, ns.Shells
if not (Sh and HUD and HUD.Create and HUD.TakeUp) then return end
local abs = math.abs
local P = {}
ns.Piece = P

-- NEAR: a window this close to its piece's place counts as there. SAME: a smaller difference is rounding. UIParent units.
local C = { NEAR = 1, SAME = 0.05, SECOND = "second" }
-- A unit: { key, frame, id, members, n, box }. key: the shell's saved entry, or the window itself. frame: the window
-- that shows. n: the number in the piece's id, or C.SECOND.
local units = {}
local boxes = {}                                      -- n -> piece. Made once and reused.
local unitOf = setmetatable({}, { __mode = "k" })     -- piece -> the unit it's assigned to
local wanted = {}
local panel, body = {}, {}                            -- Read's results: left, bottom, width, height
local busy = false

-- Reads a region's rect into `into`, in UIParent units. Returns false if it can't be read.
function P.Rect(region, into)
	local l, b, w, h = region:GetRect()
	if not l or issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return false end
	local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	into[1], into[2], into[3], into[4] = l * k, b * k, w * k, h * k
	return true
end

-- Reads a window's visible panel and the window itself.
local function Read(frame)
	return P.Rect(HUD.HousingOf(frame) or frame.Background, panel) and P.Rect(frame, body)
end

local function Hung(frame, box)
	local _, to = frame:GetPoint(1)
	return to == box and frame:GetNumPoints() == 1
end

local function Fixed(frame)
	return frame:IsProtected() and InCombatLockdown()
end

-- Anchors a window to its piece with the offset between `panel` and `body`, so call Read first.
local function Hang(unit)
	local frame = unit.frame
	if Fixed(frame) then return end
	local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", unit.box, "TOPLEFT", (body[1] - panel[1]) * k, (body[2] + body[4] - panel[2] - panel[4]) * k)
end

-- Anchors a window to the screen where it is now.
local function Unhang(frame)
	if Fixed(frame) or not P.Rect(frame, body) then return end
	local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", body[1] * k, body[2] * k)
end

-- The piece's home is always where it is now. A layout or a reset that deletes its saved place then doesn't move it.
local function Home(box, l, b)
	local home = box.defaultPoint
	if abs(home[3] - l) < C.SAME and abs(home[4] - b) < C.SAME and home[1] == "BOTTOMLEFT" then return end
	HUD.SetHome(box, { "BOTTOMLEFT", "BOTTOMLEFT", l, b })
end

local function Box(n)
	local box = boxes[n]
	if box then return box end
	local second = n == C.SECOND
	box = HUD.Create({
		id = second and "shychat.second" or "shychat.out" .. n,
		title = second and "Second chat" or "Chat window",
		width = 200, height = 100, point = { "CENTER", "CENTER", 0, 0 },
		group = "screen", grip = false, apart = true, host = second or nil,
		shown = function()
			local unit = unitOf[boxes[n]]
			return unit ~= nil and unit.frame:IsVisible()
		end,
		away = function() return unitOf[boxes[n]] == nil end,
	})
	box.ownSize = true    -- resized by the window's edges (Look.lua)
	box.homeReach = 0     -- the home follows the piece, so a drop near it must not count as going back
	boxes[n] = box
	return box
end

-- What a character keeps for a window or shell: { n, place }. place: a copy of the piece's saved entry in ShyCore, with
-- its dock, or nil. A shell's is in its saved entry, a lone window's in ShyChatHistory.stands by id.
local function Lone()
	ShyChatHistory = ShyChatHistory or {}
	if type(ShyChatHistory.stands) ~= "table" then ShyChatHistory.stands = {} end
	return ShyChatHistory.stands
end
local function Record(key, id)
	local kept
	if type(key.ids) == "table" then kept = key.stand else kept = Lone()[id] end
	return type(kept) == "table" and kept or nil
end
local function Store(unit)
	local entry = HUD.Entry(unit.box)
	local kept = { n = unit.n, place = entry and Shy.CopyTable(entry) or nil }
	if type(unit.key.ids) == "table" then unit.key.stand = kept else Lone()[unit.id] = kept end
end

local function Assign(unit, n, place)
	local box = Box(n)
	unit.n, unit.box = n, box
	unitOf[box] = unit
	HUD.Resize(box, panel[3], panel[4])
	Home(box, panel[1], panel[2])
	HUD.PutPlace(box, place)
	HUD.Update(box)
	Hang(unit)
end

local function Unassign(unit)
	local box = unit.box
	unitOf[box] = nil
	HUD.PutPlace(box, nil)
	HUD.Update(box)
end

-- The smallest free number, or `first` if that one is free.
local function Number(first)
	local used = {}
	for _, unit in ipairs(units) do
		if unit.n then used[unit.n] = true end
	end
	if type(first) == "number" and not used[first] then return first end
	local n = 1
	while used[n] do n = n + 1 end
	return n
end

local function KeyOf(frame)
	local sh = Sh.Of(frame)
	return sh and sh.entry or frame
end

local function UnitOf(frame)
	for _, unit in ipairs(units) do
		if unit.frame == frame then return unit end
	end
end

local function Fill(unit, frame)
	unit.key, unit.frame, unit.id = KeyOf(frame), frame, Row.Id(frame)
	unit.members = Sh.Company(frame, unit.members or {})
end

local function New(frame, second)
	if not Read(frame) then return nil end
	local unit = {}
	Fill(unit, frame)
	local kept = Record(unit.key, unit.id)
	Assign(unit, second and C.SECOND or Number(kept and kept.n), kept and kept.place or nil)
	units[#units + 1] = unit
	return unit
end

local function Drop(unit)
	local frame = unit.frame
	-- A closed whisper window comes back to its place later (Sh.Return), so its record stays. A shell's goes with its
	-- saved entry.
	if type(unit.key.ids) == "table" or (frame.isTemporary and not frame.inUse) then
		Store(unit)
	else
		Lone()[unit.id] = nil
	end
	if Hung(frame, unit.box) and not frame.isDocked then Unhang(frame) end
	Unassign(unit)
end

-- Brings a window and its piece together. If the window was moved or resized without its piece, the piece follows, and
-- its dock ends unless the window still touches the host.
local function Fit(unit)
	local frame, box = unit.frame, unit.box
	if HUD.IsDragging(box) then return end
	local hung = Hung(frame, box)
	-- While it glides the window is drawn off its place.
	if (hung and HUD.Sliding(box)) or not Read(frame) then return end
	local l, b, w, h = HUD.Act.Rect(box)
	if not l then return end
	local sized = abs(panel[3] - w) > C.SAME or abs(panel[4] - h) > C.SAME
	if sized then
		HUD.Resize(box, panel[3], panel[4])
		l, b = HUD.Act.Rect(box)
	end
	local dx, dy = panel[1] - l, panel[2] - b
	local near = abs(dx) <= C.NEAR and abs(dy) <= C.NEAR
	if near and hung and not sized then return Home(box, l, b) end
	if not near and sized and HUD.HostOf(box) then
		-- Resized while docked. `along` is { level, offset }: how far it is along the host's side.
		local upright = box.dockedOn == "LEFT" or box.dockedOn == "RIGHT"
		local entry = HUD.Entry(box)
		if abs(upright and dx or dy) <= C.NEAR and entry and type(entry.along) == "table" then
			entry.along[2] = entry.along[2] + (upright and dy or dx)
			HUD.Apply(box)
			near = true
		end
	end
	if not near then
		Home(box, panel[1], panel[2])
		HUD.Forget(box)
	end
	Hang(unit)
end

local function Want(frame)
	if frame == DEFAULT_CHAT_FRAME or frame.isDocked then return end
	local sh = Sh.Of(frame)
	if sh then
		if sh.open == frame then wanted[#wanted + 1] = frame end
	elseif Sh.Loose(Row.Id(frame)) then
		wanted[#wanted + 1] = frame
	end
end

-- Whether a unit that is going away can pass its piece to `frame`'s group: they share a window, and it's in the same
-- place. That happens when a window joins a lone one, or a shell of two ends.
local function Passes(unit, frame, with)
	local shares = false
	for _, one in ipairs(unit.members) do
		for _, other in ipairs(with) do shares = shares or one == other end
	end
	if not shares or not Read(frame) then return false end
	local l, b = HUD.Act.Rect(unit.box)
	return l ~= nil and abs(l - panel[1]) <= C.NEAR and abs(b - panel[2]) <= C.NEAR
end

local function Swap(unit, n)
	if not Read(unit.frame) then return end
	local entry = HUD.Entry(unit.box)
	local place = entry and Shy.CopyTable(entry) or nil
	Unassign(unit)
	unit.n = nil
	Assign(unit, n or Number(), place)
end

local with = {}
local function Sync(on, second)
	wipe(wanted)
	if on then ChatFrameUtil.ForEachChatFrame(Want) end
	for _, unit in ipairs(units) do unit.seen = false end
	for i = #wanted, 1, -1 do
		local frame, key = wanted[i], KeyOf(wanted[i])
		for _, unit in ipairs(units) do
			-- The game reuses a closed whisper window for someone else, so a lone window's id has to match too.
			if unit.key == key and (key ~= frame or unit.id == Row.Id(frame)) then
				unit.seen = true
				Fill(unit, frame)
				table.remove(wanted, i)
				break
			end
		end
	end
	for i = #wanted, 1, -1 do
		local frame = wanted[i]
		-- One pulled out of its row this moment gets a piece from P.Take.
		if Row.Carries(frame) then
			table.remove(wanted, i)
		else
			Sh.Company(frame, with)
			for _, unit in ipairs(units) do
				if not unit.seen and Passes(unit, frame, with) then
					if type(unit.key.ids) ~= "table" then Lone()[unit.id] = nil end
					unit.seen = true
					Fill(unit, frame)
					table.remove(wanted, i)
					break
				end
			end
		end
	end
	for i = #units, 1, -1 do
		if not units[i].seen then Drop(table.remove(units, i)) end
	end
	for _, unit in ipairs(units) do
		if unit.n == C.SECOND and unit.frame ~= second and not HUD.IsDragging(unit.box) then Swap(unit) end
	end
	for _, unit in ipairs(units) do
		if unit.frame == second and unit.n ~= C.SECOND and not HUD.IsDragging(unit.box) and not unitOf[boxes[C.SECOND] or false] then
			Swap(unit, C.SECOND)
		end
	end
	-- Those with a saved number first, so no other takes it.
	for pass = 1, 2 do
		for i = #wanted, 1, -1 do
			local frame = wanted[i]
			if pass == 2 or Record(KeyOf(frame), Row.Id(frame)) then
				New(frame, frame == second)
				table.remove(wanted, i)
			end
		end
	end
	for _, unit in ipairs(units) do
		Fit(unit)
		if unit.box:IsShown() ~= unit.frame:IsVisible() then HUD.Update(unit.box) end
	end
end

-- Matches the pieces to the windows out of the dock. `on`: the chat's look is on. `second`: the window of a layout's
-- second chat that shows, or nil.
function P.Sync(on, second)
	if busy then return end
	busy = true
	local ok, err = pcall(Sync, on, second)
	busy = false
	if not ok then geterrorhandler()(err) end
end

-- Snapping and docking pause while the mouse is over a row or header the window could join.
local function Lines()
	return not Row.Aiming()
end

-- Starts a drag of a window out of the dock, with the mouse button already down. x, y: the spot of the window to hold,
-- in screen pixels. The game must not be moving the window. Returns false if ShyCore refused, and nothing was started.
function P.Take(frame, x, y)
	local unit = UnitOf(frame) or New(frame, false)
	if not unit then return false end
	Fit(unit)
	if not Hung(frame, unit.box) then return false end
	return HUD.TakeUp(unit.box, x, y, Lines)
end

function P.Dragging(frame)
	local unit = UnitOf(frame)
	return unit ~= nil and HUD.IsDragging(unit.box)
end

function P.Docked(frame)
	local unit = UnitOf(frame)
	return unit ~= nil and HUD.HostOf(unit.box) ~= nil
end

-- The game puts a window back at the place it saved, which doesn't know about docks. The piece's place counts.
hooksecurefunc("FCF_RestorePositionAndDimensions", function(frame)
	local unit = UnitOf(frame)
	if not unit or frame.isDocked or HUD.IsDragging(unit.box) or not Read(frame) then return end
	HUD.Resize(unit.box, panel[3], panel[4])
	Hang(unit)
end)

-- Moved without a chat drag: in Edit Mode, with the arrow keys or by a reset. A chat drag is saved by Row.lua.
Shy:On("SHY_HUD_MOVED", function(box)
	local unit = box and unitOf[box]
	if busy or not unit or Row.Carries(unit.frame) then return end
	Sh.Save(unit.frame)
end)

local leaving = CreateFrame("Frame")
leaving:RegisterEvent("PLAYER_LOGOUT")
leaving:SetScript("OnEvent", function()
	for _, unit in ipairs(units) do Store(unit) end
	-- Whisper windows forgotten in Shells.lua are forgotten here too.
	local tells = type(ShyChatHistory.tells) == "table" and ShyChatHistory.tells or {}
	for id in pairs(Lone()) do
		if type(id) == "string" and not tells[id] then ShyChatHistory.stands[id] = nil end
	end
end)
