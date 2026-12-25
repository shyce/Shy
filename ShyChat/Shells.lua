-- Chat windows grouped out of the dock. A shell is a group of the game's windows under one tab row (Row.lua), with one
-- showing. A lone window uses its tab as its header.
--
-- The game saves a hidden chat window as closed. Its next pass closes it for good and wipes its text. So a hidden
-- window is marked shown again at once (Sh.Away). Switching tabs only shows and hides windows, so it works in combat.
-- Saved per character in ShyChatHistory.shells. A shell's place is its open window's, saved by the game.
-- API: Sh.Stand, Sh.Open, Sh.Join, Sh.Leave, Sh.Of, Sh.With. After a drag: Sh.Settled. Whisper windows: Sh.Seat,
-- Sh.Return, Sh.Gather.

local ADDON, ns = ...
local UI = Shy.UI
local Row = ns.Row
local abs = math.abs
if not (Row and Row.New) then return end
local Sh = {}
ns.Shells = Sh

local on = false                                      -- the chat's look is on
local shells = {}                                     -- every shell made. One with no `entry` is free.
local shellOf = setmetatable({}, { __mode = "k" })
local followed = setmetatable({}, { __mode = "k" })   -- windows with OnShow and OnHide hooked
local taken = {}                                      -- window id -> the saved entry it is in
local owed = setmetatable({}, { __mode = "k" })       -- windows whose place is saved once combat ends
local away = setmetatable({}, { __mode = "k" })       -- windows a shell has hidden
-- NEAR: how far off a header a drop still counts. SAME: closer than this is the same place. Both in units.
-- PEOPLE: how many closed whisper windows keep their place.
local K = { soon = false, none = {}, with = {}, NEAR = 10, SAME = 0.05, PEOPLE = 24,
	seen = {},                                        -- saved entries with two or more windows here. Only these show.
	waiting = setmetatable({}, { __mode = "k" }),     -- whisper windows to place once combat ends
	unowned = setmetatable({}, { __mode = "k" }) }   -- windows whose own tab is set as header once combat ends

-- Id is a window's number, or who a whisper window is for (Row.lua). FrameOf goes the other way.
local FrameOf, Id = Row.FrameOf, Row.Id
local EntryOf   -- defined below

local function TabOf(frame)
	return _G[frame:GetName() .. "Tab"]
end

-- Saved shells: { { ids = { 3, 5 }, open = 5 }, ... }. Each `ids` is in row order.
local function Saved()
	ShyChatHistory = ShyChatHistory or {}
	local kept = ShyChatHistory.shells
	if type(kept) ~= "table" then
		kept = {}
		ShyChatHistory.shells = kept
	end
	return kept
end

-- Whether a window can be in a shell. It must be out of the dock and shown, hidden by a shell, or saved as shown.
local function Loose(id)
	local frame = FrameOf(id)
	if not frame or frame == DEFAULT_CHAT_FRAME or frame.isDocked then return false end
	-- The game saves nothing for a whisper window. It's open while `inUse`.
	if frame.isTemporary then return frame.inUse == true end
	if away[frame] or frame:IsShown() then return true end
	local _, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(id)
	return (shown and not docked) and true or false
end

-- The ids of windows held by the minimap's screen lock: those out of the dock when you lock the screen. Kept across
-- reloads. A held window or shell won't move, but you can still add and remove tabs.
function K.HeldIds()
	ShyChatHistory = ShyChatHistory or {}
	local held = ShyChatHistory.held
	if type(held) ~= "table" then
		held = {}
		ShyChatHistory.held = held
	end
	return held
end

function Sh.Held(frame)
	if not (frame and ns.Look.Locked()) then return false end
	if frame == DEFAULT_CHAT_FRAME or frame.isDocked then return true end
	return K.HeldIds()[Id(frame)] == true
end

-- ShyCore's padlock on a held piece under the mouse shows on a held window's panel too.
K.marked = setmetatable({}, { __mode = "k" })
function K.Mark(frame)
	local held = on and frame ~= DEFAULT_CHAT_FRAME and not frame.isDocked and K.HeldIds()[Id(frame)] == true
	if (K.marked[frame] or false) == held then return end
	K.marked[frame] = held or nil
	Shy.HUD.LockMark(ns.Look.Under(frame), held)
	if ns.Look.Corner then ns.Look.Corner(frame) end
end
function K.Marks()
	ChatFrameUtil.ForEachChatFrame(K.Mark)
end

function K.HoldOne(frame)
	local id = Id(frame)
	if Loose(id) then K.HeldIds()[id] = true end
end
function Sh.Hold()
	wipe(K.HeldIds())
	ChatFrameUtil.ForEachChatFrame(K.HoldOne)
	K.Marks()
end
Shy:On("SHY_HUD_LOCK", function(locked)
	if locked then
		Sh.Hold()
	else
		wipe(K.HeldIds())
		K.Marks()
	end
end)

-- Lays out rows, click areas, the toolbar and levels at once, not on a later frame or event. Call it after every shell
-- change.
function K.Settle()
	Row.Rest()
	local W = ns.Window
	if W and W.Wake then W.Wake() end
	if ns.Order then ns.Order.Settle() end
	K.Berth()
end

-- Marks a window as shown in the game's settings, because the game saves a hidden one as closed.
function Sh.Shown(frame)
	-- The game saves nothing for a whisper window.
	if frame.isTemporary then return end
	local id = frame:GetID()
	local _, _, _, _, _, _, shown = GetChatWindowInfo(id)
	if not shown then SetChatWindowShown(id, true) end
end

-- Hides a window but keeps it shown in the game's settings.
-- In gamepad mode its tab stays, invisible over the row's, to take the mouse (Row.lua).
function Sh.Away(frame)
	away[frame] = true
	local tab = TabOf(frame)
	if tab and tab:IsShown() and not Row.TabLevel(frame) then tab:Hide() end
	if frame:IsShown() then frame:Hide() end
	Sh.Shown(frame)
end

-- Makes a window's tab its header, as the game does after undocking. Until then the tab stays where it was in the
-- dock. In combat it waits until combat ends.
local function Own(frame)
	if InCombatLockdown() then
		K.unowned[frame] = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	K.unowned[frame] = nil
	if frame.isDocked or frame == DEFAULT_CHAT_FRAME then return end
	FCF_SetTabPosition(frame, 0)
	ns.Look.FitTab(frame)
end

-- Shows a window that left its shell, with its tab.
local function Back(frame)
	away[frame] = nil
	if not frame:IsShown() then frame:Show() end
	local tab = TabOf(frame)
	if tab and not tab:IsShown() then tab:Show() end
	Own(frame)
end

-- Shows a shell's open window. The window's tab is hidden, because it would cover the row and take its clicks.
local function Up(frame)
	away[frame] = nil
	if not frame:IsShown() then frame:Show() end
	Sh.Shown(frame)
	local tab = TabOf(frame)
	if tab and tab:IsShown() and not Row.TabLevel(frame) then tab:Hide() end
end

-- How far a window's background reaches above its top. The game sets the combat log's higher for its filter bar.
local function Rise(frame)
	local bg = frame.Background
	local over, top = bg and bg:GetTop(), frame:GetTop()
	if not (over and top) or issecretvalue(over) or issecretvalue(top) then return 0 end
	return over - top
end

-- Places a window on another at the same size, so the row sits at one height whichever is open. A docked window is
-- skipped: the game anchors it to the dock's first window, and other anchors would stop it following the chat.
-- shellOf can still list a window that was docked a moment ago, until the next Sync.
local function Lay(frame, onto)
	if frame == onto or frame.isDocked then return end
	local left, foot, wide, tall = onto:GetLeft(), onto:GetBottom(), onto:GetWidth(), onto:GetHeight()
	if not (left and foot) or issecretvalue(left) or issecretvalue(foot) or issecretvalue(wide) or issecretvalue(tall) then return end
	local k = onto:GetEffectiveScale() / frame:GetEffectiveScale()
	left, foot, wide, tall = left * k, foot * k, wide * k, (tall + Rise(onto)) * k - Rise(frame)
	-- Skip it if it's already there. Not if it's still anchored to the dock's first window, which would move it.
	local l, f, w, t = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	local _, hung = frame:GetPoint(1)
	if frame:GetNumPoints() == 1 and (hung == nil or hung == UIParent)
		and l and f and not (issecretvalue(l) or issecretvalue(f) or issecretvalue(w) or issecretvalue(t))
		and abs(l - left) < K.SAME and abs(f - foot) < K.SAME and abs(w - wide) < K.SAME and abs(t - tall) < K.SAME then
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, foot)
	frame:SetSize(wide, tall)
end

-- Saves a window's place with the game, as on a drop. In combat it waits until combat ends.
local function Save(frame)
	if InCombatLockdown() then
		owed[frame] = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	owed[frame] = nil
	-- The game's save reads its edges. Skip a window not laid out yet.
	local left, foot = frame:GetLeft(), frame:GetBottom()
	if not (left and foot) or issecretvalue(left) or issecretvalue(foot) then return end
	if frame:IsShown() and not frame.isDocked then FCF_SavePositionAndDimensions(frame) end
end
Sh.Loose, Sh.Save = Loose, Save   -- for Piece.lua
K.watch = CreateFrame("Frame")
K.watch:SetScript("OnEvent", Shy.Clocked("chat: a shell's place kept", function(self, event)
	self:UnregisterEvent(event)
	for frame in pairs(K.unowned) do Own(frame) end
	for frame in pairs(owed) do Save(frame) end
	-- If you switched to a gamepad meanwhile, they stay docked (Sh.Seat).
	local docked = UI.PadOn()
	for frame, how in pairs(K.waiting) do
		K.waiting[frame] = nil
		if docked then
			-- nothing to move
		elseif how == 3 then
			Sh.Gather(frame)
		else
			Sh.Return(frame, how == 2)
		end
	end
	if K.homing and not on then K.Docked() end
	if K.secondOwed then
		K.secondOwed = nil
		K.Look()
	end
end))

-- The game saved a window's place after a move or resize. The shell's hidden windows follow it.
local function Kept(frame)
	if not on then return end
	K.Note(frame)
	-- Not while it's dragged or Sync is halfway. Both update the pieces when they're done.
	if not (K.building or Row.Carries(frame)) then K.Berth() end
	local sh = shellOf[frame]
	if not (sh and sh.open == frame) then return end
	for _, other in ipairs(sh.list) do Lay(other, frame) end
end

-- The shell's body covers its open window's background at the same scale and shows with it. The row is anchored to
-- the body.
local function Seat(sh)
	local open, body = sh.open, sh.body
	if not open then
		body:Hide()
		return
	end
	if sh.seated ~= open then
		sh.seated = open
		body:ClearAllPoints()
		body:SetAllPoints(open.Background)
		-- Another window shows the shell, so Order.lua restacks it.
		if ns.Order then ns.Order.Stir() end
	end
	local scale = open:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if sh.scale ~= scale then
		sh.scale = scale
		body:SetScale(scale)
	end
	local up = open:IsVisible()
	if body:IsShown() ~= up then body:SetShown(up) end
end

local function Show(sh, frame)
	local was = sh.open
	if was and was ~= frame and was:IsShown() then Lay(frame, was) end
	sh.open = frame
	sh.entry.open = Id(frame)
	for _, other in ipairs(sh.list) do
		if other ~= frame then Sh.Away(other) end
	end
	Up(frame)
	Seat(sh)
	if was ~= frame then Save(frame) end
end

-- A shell's window showed or hid. Check once on the next frame.
local function Later()
	if K.soon or not on then return end
	K.soon = true
	C_Timer.After(0, K.tidy)
end

local function Follow(frame)
	if followed[frame] then return end
	followed[frame] = true
	frame:HookScript("OnShow", Later)
	frame:HookScript("OnHide", Later)
	local tab = TabOf(frame)
	if tab then tab:HookScript("OnShow", Later) end
end

local function Make()
	local sh = { list = {} }
	sh.body = CreateFrame("Frame", nil, UIParent)
	sh.body:Hide()
	sh.row = Row.New({
		kept = function() return sh.entry and sh.entry.ids or sh.list end,
		list = function() return sh.list end,
		selected = function() return sh.open end,
		has = function(frame) return shellOf[frame] == sh end,
		leaves = function() return true end,
		-- A tab pulled clear of the row leaves the shell. x, y are its tab's left and bottom in UIParent units.
		out = function(frame, tab, x, y)
			if sh.open and sh.open ~= frame then Lay(frame, sh.open) end
			if not Sh.Leave(frame) then return end
			Back(frame)
			Row.ByTab(frame, tab, x, y)
			Row.Start(frame)
		end,
		-- A dragged window dropped on the row joins at the gap the row showed. One that came with another (`after`)
		-- joins hidden, so the other stays open.
		take = function(frame, after) Sh.Join(frame, sh.open, nil, after ~= nil) end,
		-- Dragging the header where no tab sits moves the open window, and the row with it.
		made = function(row)
			row:HookScript("OnMouseDown", Row.Press)
			row:RegisterForDrag("LeftButton")
			row:SetScript("OnDragStart", function()
				if sh.open then Row.Carry(sh.open) end
			end)
		end,
		parent = function() return sh.body end,
		stand = function(row, start)
			local foot = ns.Look.STRIP_FOOT - UI.LINE
			row:SetPoint("BOTTOMLEFT", sh.body, "TOPLEFT", start or 0, foot)
			row:SetPoint("BOTTOMRIGHT", sh.body, "TOPRIGHT", 0, foot)
		end,
		-- Stop short of the open window's toolbar while it covers the row's end.
		seenTo = function()
			local W = ns.Window
			return sh.open and W and W.RowEnd and W.RowEnd(sh.open) or nil
		end,
		clicked = function(frame, button)
			if button == "LeftButton" then Sh.Open(frame) end
		end,
	})
	-- The gamepad's View button steps to it like the other pieces. Its tabs are the stops.
	if UI.PadPiece then UI.PadPiece(sh.body) end
	shells[#shells + 1] = sh
	return sh
end

local function For(entry)
	local free
	for _, sh in ipairs(shells) do
		if sh.entry == entry then return sh end
		if not sh.entry then free = free or sh end
	end
	local sh = free or Make()
	sh.entry, sh.open, sh.seated = entry, nil, nil
	return sh
end

local function Free(sh)
	sh.entry, sh.open, sh.seated = nil, nil, nil
	wipe(sh.list)
	sh.row.Stand(false)
	sh.body:Hide()
end

-- Rebuilds every shell from the saved entries and the game's windows. A shell left with one window ends.
local function Sync()
	K.building = true
	local kept = Saved()
	wipe(taken)
	wipe(K.seen)
	for i = #kept, 1, -1 do
		local entry = kept[i]
		local ids = type(entry) == "table" and entry.ids
		if type(ids) ~= "table" then
			table.remove(kept, i)
		else
			-- Whisper windows that are gone keep their place, up to K.PEOPLE of them.
			local here, gone = 0, 0
			for j = #ids, 1, -1 do
				local id = ids[j]
				if K.Gone(id) then
					gone = gone + 1
					if gone > K.PEOPLE then table.remove(ids, j) end
				elseif taken[id] or not Loose(id) then
					table.remove(ids, j)
				else
					taken[id] = entry
					here = here + 1
				end
			end
			if here < 2 then
				for _, id in ipairs(ids) do taken[id] = nil end
				-- Keep it unseen while a gone whisper window may come back to another member.
				if gone == 0 or #ids < 2 then table.remove(kept, i) end
			else
				K.seen[entry] = true
			end
		end
	end
	for _, sh in ipairs(shells) do
		if sh.entry and not (on and K.seen[sh.entry]) then Free(sh) end
	end
	for frame in pairs(shellOf) do
		if not (on and taken[Id(frame)]) then
			shellOf[frame] = nil
			if Loose(Id(frame)) then Back(frame) end
			away[frame] = nil
		end
	end
	for _, entry in ipairs(on and kept or K.none) do
		local sh = K.seen[entry] and For(entry)
		if sh then wipe(sh.list) end
		for _, id in ipairs(sh and entry.ids or K.none) do
			if taken[id] == entry then
				local frame = FrameOf(id)
				sh.list[#sh.list + 1] = frame
				shellOf[frame] = sh
				Follow(frame)
			end
		end
		K.Up(sh, entry)
	end
	local held = K.HeldIds()
	for id in pairs(held) do
		local frame = FrameOf(id)
		if frame and frame.isDocked then held[id] = nil end
	end
	K.Marks()
	ChatFrameUtil.ForEachChatFrame(ns.Look.Veil)
	K.building = false
	K.Settle()
end

-- Shows a rebuilt shell and fills its row.
function K.Up(sh, entry)
	if not sh then return end
	local open = FrameOf(entry.open)
	if not (open and shellOf[open] == sh) then
		-- The game closed the open window. The first one left opens in its place.
		local was = open
		open = sh.list[1]
		if was and sh.open == was and not was.isDocked then Lay(open, was) end
		sh.open = nil
	end
	Show(sh, open)
	sh.row.Stand(true)
	sh.row.Fill(true)
	sh.row.Picked()
end

-- Whether a saved id is a whisper window that isn't here now. It may be closed, not opened yet, or docked until
-- Sh.Return moves it. Its place in the shell is kept.
function K.Gone(id)
	if type(id) ~= "string" then return false end
	local frame = FrameOf(id)
	return frame == nil or frame.isDocked ~= nil
end

-- The game saves nothing for whisper windows. The place of each one outside a shell is saved here by id, up to K.PEOPLE.
-- Format { ["w:Name"] = { left, bottom, width, height, time } } in UIParent units.
local function Places()
	ShyChatHistory = ShyChatHistory or {}
	local kept = ShyChatHistory.tells
	if type(kept) ~= "table" then
		kept = {}
		ShyChatHistory.tells = kept
	end
	return kept
end

local function Rect(frame, into)
	local l, f, w, t = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (l and f and w and t) or issecretvalue(l) or issecretvalue(f) or issecretvalue(w) or issecretvalue(t) then return false end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	into[1], into[2], into[3], into[4] = l * k, f * k, w * k, t * k
	return true
end

local function Stand(frame, rect)
	local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect[1] * k, rect[2] * k)
	frame:SetSize(rect[3] * k, rect[4] * k)
end

-- Where new whisper windows go. ShyChatHistory.tellsHome is "chat" (you docked them) or the last place you put one,
-- { left, bottom, width, height }.
function K.HomeAt(rect)
	ShyChatHistory.tellsHome = { rect[1], rect[2], rect[3], rect[4] }
end

-- The game saved a window's place. Kept in sh.entry for a shell's open window, in Places() for a lone whisper window.
function K.Note(frame)
	if frame.isDocked then return end
	local id = frame.isTemporary and Id(frame)
	local sh = shellOf[frame]
	if sh then
		if sh.open ~= frame or not sh.entry then return end
		sh.entry.rect = sh.entry.rect or {}
		Rect(frame, sh.entry.rect)
		if type(id) == "string" then K.HomeAt(sh.entry.rect) end
		return
	end
	if type(id) ~= "string" then return end
	local places = Places()
	local place = places[id] or {}
	if not Rect(frame, place) then return end
	K.HomeAt(place)
	place[5] = time()
	places[id] = place
	local n, oldest = 0, nil
	for who, other in pairs(places) do
		n = n + 1
		if who ~= id and (not oldest or (other[5] or 0) < (places[oldest][5] or 0)) then oldest = who end
	end
	if n > K.PEOPLE and oldest then places[oldest] = nil end
end

-- A dragged window was dropped in the chat's row or with others. A whisper window loses its lone place.
function Sh.Docked(frame)
	if not frame.isTemporary then return end
	local id = Id(frame)
	if type(id) ~= "string" then return end
	local entry, at = EntryOf(Saved(), id)
	if frame.isDocked then
		Places()[id] = nil
		if entry then
			table.remove(entry.ids, at)
			-- The last member docked in the chat, so the gone ones come back there too.
			local left = false
			for _, other in ipairs(entry.ids) do left = left or Loose(other) end
			if not left then wipe(entry.ids) end
		end
		-- Docked by hand, so new whisper windows go to the chat now.
		ShyChatHistory.tellsHome = "chat"
	elseif entry then
		Places()[id] = nil
	end
end

-- Call after a docked window is undocked by hand. A whisper window that opened docked (in gamepad mode, or with new
-- whispers set to open in the chat) can still be listed in a saved shell. Left there, Sh.Join refuses to join it to
-- another member, and Sync groups the two wherever it's dropped.
function Sh.Pulled(frame)
	local entry, at = EntryOf(Saved(), Id(frame))
	if entry then table.remove(entry.ids, at) end
end

-- Moves a whisper window the game just opened (docked, as it opens all) to that person's saved shell or lone place.
-- With `alone`, someone with no saved place goes alone over the chat. In combat it waits docked until combat ends.
-- Returns true if it left the chat.
function Sh.Return(frame, alone)
	if not on or not frame.isTemporary or not frame.isDocked then return false end
	local id = Id(frame)
	if type(id) ~= "string" then return false end
	local entry = EntryOf(Saved(), id)
	local place = not entry and Places()[id] or nil
	if not (entry or place or alone) then return false end
	if InCombatLockdown() then
		K.waiting[frame] = alone and 2 or 1
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return false
	end
	K.waiting[frame] = nil
	FCF_UnDockFrame(frame)
	if frame.isDocked then return false end
	FCF_SetLocked(frame, false)
	if entry then
		local _, at = EntryOf(Saved(), id)
		table.remove(entry.ids, at)
		entry.ids[#entry.ids + 1] = id
	end
	local beside
	for _, other in ipairs(entry and entry.ids or K.none) do
		local with = other ~= id and Loose(other) and FrameOf(other)
		if with then
			beside = shellOf[with] and shellOf[with].open or with
			break
		end
	end
	if beside then
		Lay(frame, beside)
	elseif entry and entry.rect then
		Stand(frame, entry.rect)
	elseif place then
		Stand(frame, place)
	else
		-- Just above the chat, same size, so it stays on screen.
		local home = DEFAULT_CHAT_FRAME
		Lay(frame, home)
		local l, f, t = frame:GetLeft(), frame:GetBottom(), frame:GetHeight()
		if l and f and t and not (issecretvalue(l) or issecretvalue(f) or issecretvalue(t)) then
			frame:ClearAllPoints()
			frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, f + t + 2 * ns.Look.STRIP)
		end
	end
	Back(frame)
	Sync()
	Save(frame)
	return true
end

-- Where your whisper windows are now, ignoring `but`. Returns "chat" if more are docked than in any one group out of
-- it, else a window in the biggest group. A tie goes where you last put one. Nil with none open.
K.people = { groups = {} }
function K.Person(frame)
	local P = K.people
	if frame == P.but or not (frame.isTemporary and frame.inUse) or type(Id(frame)) ~= "string" then return end
	if frame.isDocked then
		if not K.waiting[frame] then P.chat = P.chat + 1 end
		return
	end
	local group = shellOf[frame] or frame
	local n = (P.groups[group] or 0) + 1
	P.groups[group] = n
	if n > P.most then P.most, P.with = n, frame end
end
function K.People(but)
	local P = K.people
	P.but, P.chat, P.most, P.with = but, 0, 0, nil
	wipe(P.groups)
	ChatFrameUtil.ForEachChatFrame(K.Person)
	P.but = nil
	if P.chat > P.most or (P.chat == P.most and P.chat > 0 and ShyChatHistory.tellsHome == "chat") then return "chat" end
	return P.with
end

-- A new whisper window with no saved place joins your others, hidden and last in their row. If they're docked it stays
-- docked. In combat it waits docked. Returns true if it left the chat.
function Sh.Gather(frame)
	if not on or not frame.isTemporary or not frame.isDocked then return false end
	if type(Id(frame)) ~= "string" then return false end
	local home = ShyChatHistory.tellsHome
	local with = K.People(frame)
	if with == "chat" or (not with and home == "chat") then
		ShyChatHistory.tellsHome = "chat"
		return false
	end
	if InCombatLockdown() then
		K.waiting[frame] = 3
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return false
	end
	if not with and type(home) ~= "table" then return Sh.Return(frame, true) end
	K.waiting[frame] = nil
	FCF_UnDockFrame(frame)
	if frame.isDocked then return false end
	FCF_SetLocked(frame, false)
	Back(frame)
	if with and Sh.Join(frame, with, nil, true) then return true end
	if type(home) == "table" then Stand(frame, home) end
	Sync()
	Save(frame)
	return true
end

-- Fills `into` with the windows in this window's shell, itself included. A lone window gives just itself.
function Sh.Company(frame, into)
	wipe(into)
	local sh = shellOf[frame]
	if sh then
		for i, other in ipairs(sh.list) do into[i] = other end
	else
		into[1] = frame
	end
	return into
end

-- Windows closed by their header (Window.lua). Any whisper windows are closed by the game already. The rest dock back.
-- Returns false in combat, and in gamepad mode, where only the game docks (Row.lua).
function Sh.Shut(list)
	if InCombatLockdown() or UI.PadOn() then return false end
	for _, frame in ipairs(list) do
		if not frame.isTemporary and not frame.isDocked and frame ~= DEFAULT_CHAT_FRAME then FCF_DockFrame(frame, nil, false) end
	end
	if on then Sync() end
	return true
end

-- Moves a whisper window the game just opened to its place out of the dock. In gamepad mode it stays docked: undocking
-- it from our code taints the game's dock, and at the next tab press the game would refuse its gamepad keys
-- (SetPreferredGamepadInteractTarget).
function Sh.Seat(frame)
	if UI.PadOn() then return false end
	if Sh.Return(frame, false) then return true end
	return K.waiting[frame] == nil and Sh.Gather(frame)
end

K.tidy = Shy.Clocked("chat: the windows of a shell", function()
	K.soon = false
	if not on then return end
	for _, sh in ipairs(shells) do
		if sh.entry then
			for _, frame in ipairs(sh.list) do
				if not Loose(Id(frame)) then return Sync() end
			end
			-- The game shows hidden windows when it checks them. Hide them again, and the open one's tab.
			for _, frame in ipairs(sh.list) do
				if frame ~= sh.open then
					Sh.Away(frame)
					Lay(frame, sh.open)
				else
					Up(frame)
				end
			end
			Seat(sh)
		end
	end
	K.Settle()
end)

-- The shell a window is in, or nil for one alone or docked.
function Sh.Of(frame)
	return shellOf[frame]
end

-- Opens a shell's window under the row and hides the others. Returns false if it isn't in a shell.
function Sh.Open(frame)
	local sh = shellOf[frame]
	if not (on and sh) then return false end
	if sh.open ~= frame then
		Show(sh, frame)
		sh.row.Picked()
		K.Settle()
	end
	return true
end

function EntryOf(kept, id)
	for _, entry in ipairs(kept) do
		for at, other in ipairs(entry.ids) do
			if other == id then return entry, at end
		end
	end
end

-- Takes a window out of its shell. If it was open, its neighbor opens in its place.
function Sh.Leave(frame)
	local kept = Saved()
	local id = Id(frame)
	local entry, at = EntryOf(kept, id)
	if not entry then return false end
	local next
	if entry.open == id then
		local beside = entry.ids[at + 1] or entry.ids[at - 1]
		next = beside and FrameOf(beside)
		if next then
			Lay(next, frame)
			entry.open = beside
		end
		local sh = shellOf[frame]
		if sh and sh.open == frame then sh.open = nil end
	end
	table.remove(entry.ids, at)
	K.HeldIds()[id] = nil
	Sync()
	-- The neighbor is alone now, so its place is saved.
	if next and not shellOf[next] then Save(next) end
	return true
end

-- The other windows in a window's shell, in row order. They move with it when it's dragged.
function Sh.With(frame)
	local with = K.with
	wipe(with)
	local sh = shellOf[frame]
	for _, id in ipairs(sh and sh.entry.ids or K.none) do
		local other = FrameOf(id)
		if other and other ~= frame and shellOf[other] == sh then with[#with + 1] = other end
	end
	return with
end

-- Sets K.hit when the mouse is on a lone window's header band. Sets K.over to any visible window under the mouse.
function K.Under(other)
	if K.hit or other == K.carried or not other:IsVisible() then return end
	-- The chat is dragged and its docked windows move with it.
	if other.isDocked and K.carried == DEFAULT_CHAT_FRAME then return end
	local bg = other.Background
	if not bg then return end
	local left, right, foot, top = bg:GetLeft(), bg:GetRight(), bg:GetBottom(), bg:GetTop()
	if not (left and right and foot and top) then return end
	if issecretvalue(left) or issecretvalue(right) or issecretvalue(foot) or issecretvalue(top) then return end
	local s = bg:GetEffectiveScale()
	local x, y = K.x / s, K.y / s
	local head = top + ns.Look.STRIP + K.NEAR
	if x < left or x > right or y < foot or y > head then return end
	if not K.over then K.over = other end
	if y < top - K.NEAR or shellOf[other] or not Loose(Id(other)) then return end
	local tab = TabOf(other)
	if tab and tab:IsVisible() then K.hit, K.over = other, other end
end

-- A dragged window off every row lights up the lone window under the mouse. Nil clears it. Returns the one lit before.
function Sh.Aim(frame)
	local was, hit = K.aimed, nil
	K.over = nil
	if on and frame then
		K.carried, K.hit = frame, nil
		K.x, K.y = GetCursorPosition()
		ChatFrameUtil.ForEachChatFrame(K.Under)
		hit = K.hit
	end
	if hit ~= was then
		K.aimed = hit
		local tab = was and TabOf(was)
		if tab then tab:UnlockHighlight() end
		tab = hit and TabOf(hit)
		if tab then tab:LockHighlight() end
	end
	return was
end
function Sh.Aimed() return K.aimed end
function Sh.Over() return K.over end

-- Call after a drag with the dropped window, or with nil to only rebuild the shells.
function Sh.Settled(frame)
	if frame then Sh.Docked(frame) end
	if frame then K.Carried(frame) end
	Sync()
end

-- Adds a window out of the dock to `to`'s shell at row position `at` (the end by default) and opens it. With `quiet` it
-- joins hidden. Not in combat, since the row's click areas can't be laid then. Returns true if it joined.
function Sh.Join(frame, to, at, quiet)
	if not on or frame == to or InCombatLockdown() then return false end
	local id, toId = Id(frame), Id(to)
	if not (Loose(id) and Loose(toId)) then return false end
	local kept = Saved()
	local entry = EntryOf(kept, toId)
	if EntryOf(kept, id) then
		if EntryOf(kept, id) == entry then return false end
		Sh.Leave(frame)
		-- A shell of two left with one ends, so `to` may be alone now.
		entry = EntryOf(kept, toId)
	end
	if not entry then
		entry = { ids = { toId }, open = toId }
		kept[#kept + 1] = entry
	end
	local sh = shellOf[to]
	Lay(frame, sh and sh.open or to)
	table.insert(entry.ids, math.max(1, math.min(at or #entry.ids + 1, #entry.ids + 1)), id)
	local held = K.HeldIds()
	held[id] = held[toId]
	if not quiet then
		entry.open = id
		if sh then sh.open = nil end
	end
	Sync()
	if not quiet then Save(frame) end
	return true
end

-- The game never undocks its first chat window. So the dock moves with it and its docked windows trade places with it.
-- Pull its tab off and the others stay behind as a shell. Drop the chat on a shell and those dock into it.

-- Not in gamepad mode, where only the game undocks (Row.lua).
function Sh.CanSplit()
	local L = ns.Look
	return on and not UI.PadOn() and L.CanTake ~= nil and L.CanTake()
end

-- Pulls the chat away from its docked windows. x, y (UIParent units) is where its header starts, so the point you
-- grabbed stays under the mouse.
function Sh.Split(x, y)
	K.Stay()
	ns.Look.Take(x, y)
	return true
end

-- The windows docked with the first stay where the dock is, as a shell if two or more. Not in combat.
function K.Stay()
	if InCombatLockdown() then return end
	local home, stay = DEFAULT_CHAT_FRAME, K.with
	wipe(stay)
	for _, frame in ipairs(Row.Frames()) do
		if frame ~= home then stay[#stay + 1] = frame end
	end
	local was = GeneralDockManager.selected
	local ids, open = {}, nil
	for _, frame in ipairs(stay) do
		FCF_UnDockFrame(frame)
		if not frame.isDocked then
			FCF_SetLocked(frame, false)
			Lay(frame, home)
			Back(frame)
			ids[#ids + 1] = Id(frame)
			if frame == was then open = Id(frame) end
		end
	end
	if #ids >= 2 then
		local kept = Saved()
		kept[#kept + 1] = { ids = ids, open = open or ids[1] }
	end
	Sync()
	for _, frame in ipairs(stay) do
		if not frame.isDocked then Save(frame) end
	end
end

-- The chat was dropped on a shell's row or a lit lone window. The dock takes their place and they dock into it.
-- In combat the chat stays where it was dropped.
function K.Home()
	local x, y = GetCursorPosition()
	local home = DEFAULT_CHAT_FRAME
	local to = Row.Landing(home, x, y, not InCombatLockdown())
	local onto = Sh.Aim(nil)
	if InCombatLockdown() then return end
	local sh
	for _, each in ipairs(shells) do
		if each.entry and each.row == to then sh = each end
	end
	local where = sh and sh.open or (not to and onto) or nil
	if not where then return end
	local at = sh and to.Room() or 2
	local left, top, scale = where:GetLeft(), where:GetTop(), where:GetEffectiveScale()
	local known = left and top and not issecretvalue(left) and not issecretvalue(top)
	-- Match visible tops. The combat log's background reaches above its top.
	if known then top = top + Rise(where) - Rise(home) * home:GetEffectiveScale() / scale end
	-- The new row: the shell's tabs before the gap, the dock's tabs, then the rest of the shell's.
	local theirs, ids = K.with, {}
	wipe(theirs)
	for _, id in ipairs(sh and sh.entry.ids or K.none) do theirs[#theirs + 1] = FrameOf(id) end
	if not sh then theirs[1] = onto end
	for i = 1, at - 1 do
		if theirs[i] then ids[#ids + 1] = Id(theirs[i]) end
	end
	for _, frame in ipairs(Row.Frames()) do ids[#ids + 1] = Id(frame) end
	for i = math.max(1, at), #theirs do ids[#ids + 1] = Id(theirs[i]) end
	if sh then
		local kept = Saved()
		for i, entry in ipairs(kept) do
			if entry == sh.entry then
				table.remove(kept, i)
				break
			end
		end
		Sync()
	end
	for _, frame in ipairs(theirs) do FCF_DockFrame(frame, nil, false) end
	Row.Order(ids)
	if known then ns.Look.StandAt(left * scale, top * scale) end
	Sync()
	-- Dropped by hand, so every tab that came with it shows in full at once.
	Row.Rest(true)
	if ns.Order then ns.Order.Press(home) end
end

-- While the chat is dragged, rows and lone windows react as for any dragged window. Checked only as the mouse moves.
K.carry = Shy.Driver(K.watch, "chat: the chat carried to a shell", function()
	if not (on and K.inHand) then return false end
	if not ns.Look.Carried() then
		K.inHand = nil
		K.Home()
		return false
	end
	local x, y = Shy.Hover.Cursor()
	if x == K.atX and y == K.atY then return true end
	K.atX, K.atY = x, y
	Row.Aimed(DEFAULT_CHAT_FRAME, x, y)
	return true
end)
K.carry:Rest()

Shy:On("SHY_HUD_MOVING", function(box)
	local L = ns.Look
	-- K.Home docks the windows it's dropped on. In gamepad mode only the game docks.
	if not (on and L.IsChat and L.IsChat(box)) or UI.PadOn() then return end
	K.inHand, K.atX, K.atY = true, nil, nil
	K.carry:Wake()
end)

-- A layout can have a home for a second chat window (Shy.Console.ChatHome). The chat's tabs undock there, except
-- General and whispers. With tabs of your own, only the combat log goes. Each tab goes once. One you dock back stays
-- until you pick a layout, this one again included (K.Try).
-- Saved per character: ShyChatHistory.second = { known = { [id] = true }, out = { [id] = true }, rect = { left,
-- bottom, width, height } }. Those are tabs already checked, tabs taken out, and the home in UIParent units.
-- With the layout off, or in gamepad mode: ShyChatHistory.lastSecond = { ids = row order, open = id, pad = true if
-- they docked for gamepad mode, stay = tabs you had docked back }. `stay` counts only with `pad`, when the layout is still
-- the one you docked them back in. Older saves have `stay` without `pad`.
K.SECOND = { SOON = 0.05, HAND = 0.3, LOGIN = 2 }

function K.StaysHome(frame)
	if frame == DEFAULT_CHAT_FRAME or frame == GeneralDockManager.primary or frame.isTemporary then return true end
	local setup = Shy.Setup
	return setup ~= nil and setup.TellsWindow ~= nil and setup.TellsWindow() == frame:GetID()
end

-- Whether you arranged the chat's tabs. True with tabs of your own, or a window you undocked that the home didn't take.
function K.Apart(frame)
	if not frame.isTemporary and not frame.isDocked and Loose(Id(frame)) and not K.knownIds[Id(frame)] then K.apart = true end
end
function K.Yours(known)
	local setup = Shy.Setup
	if setup and setup.OwnTabs and setup.OwnTabs() then return true end
	K.apart, K.knownIds = false, known
	ChatFrameUtil.ForEachChatFrame(K.Apart)
	return K.apart
end

function K.AtHome(frame)
	if K.found or frame == DEFAULT_CHAT_FRAME or frame.isDocked or not frame:IsShown() or not Loose(Id(frame)) then return end
	local at, home = K.atHome, K.homeRect
	if not Rect(frame, at) then return end
	local x, y = at[1] + at[3] / 2, at[2] + at[4] / 2
	if x > home[1] and x < home[1] + home[3] and y > home[2] and y < home[2] + home[4] then K.found = frame end
end
K.atHome = {}
-- Returns a shown window out of the dock whose center is inside `rect`, or nil.
function K.Standing(rect)
	if type(rect) ~= "table" or not rect[4] then return nil end
	K.found, K.homeRect = nil, rect
	ChatFrameUtil.ForEachChatFrame(K.AtHome)
	return K.found
end

-- Ids taken out to the home. An old save without `out` uses the checked tabs at the home.
function K.OutIds(second)
	local out = second.out
	if type(out) ~= "table" then
		out = {}
		second.out = out
		local there = K.Standing(second.rect)
		for _, frame in ipairs(there and Sh.Company(there, {}) or K.none) do
			if second.known[Id(frame)] then out[Id(frame)] = true end
		end
	end
	for id in pairs(out) do
		if not Loose(id) then out[id] = nil end
	end
	return out
end
-- K.There: the shown window among those taken out, wherever it is. Else the one at the home.
function K.Showing(frame)
	for _, other in ipairs(Sh.Company(frame, {})) do
		if other:IsShown() then return other end
	end
	return nil
end
function K.There(second, rect)
	for id in pairs(K.OutIds(second)) do
		local open = K.Showing(FrameOf(id))
		if open then return open end
	end
	return K.Standing(second.rect) or (rect and K.Standing(rect)) or nil
end

-- A dragged window was dropped. Away from the home it's yours and no layout docks it back.
function K.Carried(frame)
	local second = ShyChatHistory.second
	if type(second) ~= "table" or type(second.known) ~= "table" or frame.isDocked then return end
	local out, at, rect = K.OutIds(second), K.atHome, second.rect
	local home = false
	if type(rect) == "table" and rect[4] and Rect(frame, at) then
		local x, y = at[1] + at[3] / 2, at[2] + at[4] / 2
		home = x > rect[1] and x < rect[1] + rect[3] and y > rect[2] and y < rect[2] + rect[4]
	end
	for _, other in ipairs(Sh.Company(frame, {})) do
		local id = Id(other)
		if out[id] and not home then second.mine = id end
		if second.known[id] then out[id] = home or nil end
		if K.trial then K.trial.hand[other] = not home or nil end
	end
end

-- Updates the HUD pieces of the windows out of the dock (Piece.lua). The second chat's is "shychat.second", which an info
-- bar docks to. Fires SHY_SECOND_CHAT (up).
K.berthAt = {}
function K.Berthed()
	local second = on and ShyChatHistory.second
	if type(second) ~= "table" or type(second.known) ~= "table" then return nil end
	local frame = K.There(second)
	if frame or not (second.mine and Loose(second.mine)) then return frame end
	return K.Showing(FrameOf(second.mine))
end
function K.Berth()
	local Piece = ns.Piece
	if not Piece then return end
	local frame = K.Berthed()
	local up = frame ~= nil and Piece.Rect(Shy.HUD.HousingOf(frame) or frame.Background, K.berthAt)
	-- No readable rect, as mid-move. Keep the last one.
	if frame and not up then return end
	K.berthOf = up and frame or nil
	Piece.Sync(on, K.berthOf)
	if (K.berthUp or false) ~= up then
		K.berthUp = up
		Shy:Fire("SHY_SECOND_CHAT", up)
	end
end
-- A window changed size. Its piece follows once a frame, after whatever resizes the window has also placed it.
function K.Followed()
	K.following = false
	if on then K.Berth() end
end
function Sh.Follows(frame)
	if K.following or frame == DEFAULT_CHAT_FRAME or frame.isDocked or Row.Carries(frame) then return end
	K.following = true
	C_Timer.After(0, K.Followed)
end

-- Places a window at the home with its header level with the chat's. The combat log's background sits higher.
function K.StandAt(frame, rect)
	local over = (Rise(frame) - Rise(DEFAULT_CHAT_FRAME)) * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	Stand(frame, { rect[1], rect[2], rect[3], rect[4] - over })
end

-- Older versions lost `second` at logout, so tabs a layout had taken out looked like windows you had moved. A window
-- exactly at the home was put there by the layout, so it and its shell count as taken out again.
function K.Reclaim(second, rect)
	local there, at = K.Standing(rect), K.atHome
	if not (there and Rect(there, at)) then return end
	if abs(at[1] - rect[1]) > 1 or abs(at[2] - rect[2]) > 1 or abs(at[3] - rect[3]) > 1 then return end
	second.out = {}
	for _, frame in ipairs(Sh.Company(there, {})) do
		if not K.StaysHome(frame) then second.known[Id(frame)], second.out[Id(frame)] = true, true end
	end
end

-- The layout has a home at `rect`. Moves what's already out to it, and takes out the docked tabs not checked before.
function K.FillHome(rect)
	local second = ShyChatHistory.second
	local last = type(ShyChatHistory.lastSecond) == "table" and ShyChatHistory.lastSecond or K.none
	if type(second) ~= "table" or type(second.known) ~= "table" then
		second = { known = {} }
		ShyChatHistory.second = second
		for _, id in ipairs(last.pad and last.stay or K.none) do second.known[id] = true end
		if last == K.none then K.Reclaim(second, rect) end
	end
	local known, was = second.known, second.rect
	local there = K.There(second, rect)
	local moved = type(was) ~= "table"
	for i = 1, 4 do moved = moved or abs((was[i] or 0) - rect[i]) > 0.5 end
	-- It's off the home and you didn't move it, so the game put it elsewhere.
	if there and not moved then moved = second.out[Id(there)] == true and K.Standing(rect) ~= there end
	second.rect = rect
	if there and moved then
		for _, frame in ipairs(Sh.Company(there, {})) do K.Touch(frame) end
		K.StandAt(there, rect)
		Save(there)
	end
	-- The game reuses a closed window's number for a new one. That one is checked again.
	for id in pairs(known) do
		local frame = FrameOf(id)
		if not (frame and (frame.isDocked or Loose(id))) then known[id] = nil end
	end
	local out, yours = {}, K.Yours(known)
	for _, frame in ipairs(Row.Frames()) do
		local id = Id(frame)
		if frame.isDocked and not known[id] and not K.StaysHome(frame) then
			known[id] = true
			if not yours or IsCombatLog(frame) then out[#out + 1] = frame end
		end
	end
	if #out == 0 then return end
	local rank, n = {}, #out
	for i, frame in ipairs(out) do rank[frame] = n + i end
	for i, id in ipairs(last.ids or K.none) do
		local frame = FrameOf(id)
		if frame and rank[frame] then rank[frame] = i - n end
	end
	table.sort(out, function(a, b) return rank[a] < rank[b] end)
	-- The one you were reading opens, else the one open there last, else the first that isn't the combat log.
	local selected, open = GeneralDockManager.selected, nil
	for _, frame in ipairs(out) do
		if frame == selected or (not open and Id(frame) == last.open) then open = frame end
	end
	for _, frame in ipairs(out) do open = open or (not IsCombatLog(frame) and frame) or nil end
	open = there or open or out[1]
	local ids, held = {}, ns.Look.Locked()
	for _, frame in ipairs(out) do
		K.Touch(frame)
		FCF_UnDockFrame(frame)
		if not frame.isDocked then
			FCF_SetLocked(frame, false)
			K.StandAt(frame, rect)
			Back(frame)
			second.out[Id(frame)] = true
			ids[#ids + 1] = Id(frame)
			if held then K.HeldIds()[Id(frame)] = true end
		end
	end
	local kept = Saved()
	local entry = there and EntryOf(kept, Id(there))
	if not entry and #ids + (there and 1 or 0) >= 2 then
		entry = { ids = there and { Id(there) } or {}, open = Id(open) }
		kept[#kept + 1] = entry
	end
	for _, id in ipairs(entry and ids or K.none) do entry.ids[#entry.ids + 1] = id end
	Sync()
	for _, frame in ipairs(out) do
		if not frame.isDocked then Save(frame) end
	end
end

-- Returns the windows taken out to the home, in row order, and the open one. Whispers added to their row count too. One
-- you moved away doesn't.
function K.Taken(second)
	if type(second.known) ~= "table" then second.known = {} end
	local outs, there = K.OutIds(second), K.There(second)
	local list, back = {}, {}
	for _, frame in ipairs(there and next(outs) and Sh.Company(there, {}) or K.none) do
		if frame.isTemporary or outs[Id(frame)] then back[Id(frame)], list[#list + 1] = true, frame end
	end
	for id in pairs(outs) do
		if not back[id] then back[id], list[#list + 1] = true, FrameOf(id) end
	end
	return list, there
end
-- Moves ShyChatHistory.second to lastSecond and takes its windows out of the saved shells. Docks nothing. Returns the
-- windows to dock. pad: true when it's for gamepad mode.
function K.Release(pad)
	local second = ShyChatHistory.second
	local list, there = K.Taken(second)
	ShyChatHistory.second = nil
	local entry = there and EntryOf(Saved(), Id(there))
	local last = { stay = {}, ids = entry and Shy.CopyTable(entry.ids) or {}, open = there and Id(there) or nil, pad = pad }
	-- K.toPad: ids stored as docked on the way to gamepad mode. If the game docked them already, you didn't.
	local back = Shy.CopyTable(K.toPad or K.none)
	for _, frame in ipairs(list) do back[Id(frame)] = true end
	for id in pairs(second.known) do
		local frame = FrameOf(id)
		if frame and frame.isDocked and not back[id] then last.stay[#last.stay + 1] = id end
	end
	ShyChatHistory.lastSecond = last
	for _, kept in ipairs(Saved()) do
		for i = #kept.ids, 1, -1 do
			if back[kept.ids[i]] then table.remove(kept.ids, i) end
		end
	end
	return list
end
-- The layout has no home. Tabs taken to the last one dock back. One you moved away stays.
function K.EmptyHome()
	local list = K.Release()
	if #list == 0 then return end
	Sync()
	for _, frame in ipairs(list) do
		K.Touch(frame)
		FCF_DockFrame(frame, nil, false)
	end
	Sync()
end

-- Going to gamepad mode. Its screen has no second chat, so the tabs taken out go back into the dock. FCF_DockFrame called
-- from here would taint the dock (see Row.lua), and gamepad mode reads it. But turning gamepad mode on reloads the UI, and
-- while loading the game docks windows by its saved chat settings, without taint. So only those settings are written.
-- They're written on the click that turns it on, and again at logout, since a window hidden or saved in between writes
-- them too. The logout also covers gamepad mode turned on from the game's settings.
function K.StoreDocked(list)
	local n = #GeneralDockManager.DOCKED_CHAT_FRAMES
	for _, frame in ipairs(list) do
		-- The game saves nothing for a whisper window.
		if not frame.isTemporary then
			local id = Id(frame)
			n = n + 1
			SetChatWindowDocked(id, n)
			SetChatWindowLocked(id, true)
			SetChatWindowShown(id, false)   -- as the game saves a docked tab that isn't open
		end
	end
end
if Shy.PadScreen and Shy.PadScreen.Along then
	Shy.PadScreen.Along("chat", {
		says = function()
			local second = on and ShyChatHistory.second
			if type(second) ~= "table" or #K.Taken(second) == 0 then return nil end
			return "Your second chat's tabs go back into the main chat."
		end,
		take = function()
			local list = K.Taken(ShyChatHistory.second)
			K.toPad = {}
			for _, frame in ipairs(list) do K.toPad[Id(frame)] = true end
			K.StoreDocked(list)
		end,
	})
end
K.leaving = CreateFrame("Frame")
K.leaving:RegisterEvent("PLAYER_LOGOUT")
K.leaving:SetScript("OnEvent", function()
	if not (on and (K.toPad or UI.PadOn()) and type(ShyChatHistory.second) == "table") then return end
	K.StoreDocked(K.Release(true))
	K.toPad = nil
end)

-- Trying layouts (the Screen room, setup) moves the chat each time. Cancelling restores it as before the first try.
-- A window you moved by hand meanwhile stays.
-- K.trial: `at` is where each window was (true for docked), `touched` those a layout moved, `hand` those you moved.
function K.Touch(frame)
	if K.trial then K.trial.touched[frame] = true end
end
function K.Stood(frame)
	local at = K.trial.at
	if frame.isDocked then
		at[frame] = true
	elseif Loose(Id(frame)) then
		local rect = {}
		if Rect(frame, rect) then at[frame] = rect end
	end
end
function K.Try()
	if K.trial or not on then return end
	local H = ShyChatHistory
	K.trial = { touched = {}, hand = {}, at = {}, selected = GeneralDockManager.selected, shells = Shy.CopyTable(Saved()),
		held = Shy.CopyTable(K.HeldIds()), second = H.second and Shy.CopyTable(H.second), last = H.lastSecond and Shy.CopyTable(H.lastSecond) }
	ChatFrameUtil.ForEachChatFrame(K.Stood)
	-- Picking the layout you're on shows it as designed too, so the tabs you docked back go out again. Canceling restores
	-- the copy above.
	local known = H.second and H.second.known
	for id in pairs(type(known) == "table" and known or K.none) do
		local frame = FrameOf(id)
		if frame and frame.isDocked then known[id] = nil end
	end
end
function K.Cancel()
	local trial, H = K.trial, ShyChatHistory
	K.trial = nil
	if not (trial and on) then return end
	H.lastSecond = trial.last
	if not next(trial.touched) then
		H.second = trial.second
		K.Berth()
		return
	end
	-- Dropped for now. It's restored once everything is back.
	H.second = nil
	local dock, out = {}, {}
	for frame in pairs(trial.touched) do
		local at = trial.at[frame]
		if at == nil or (trial.hand[frame] and Loose(Id(frame))) then
			local entry, i = EntryOf(trial.shells, Id(frame))
			if entry then table.remove(entry.ids, i) end
		elseif at == true then
			if not frame.isDocked then dock[#dock + 1] = frame end
		else
			out[#out + 1] = frame
		end
	end
	-- Clear the rows while they go back, then restore them.
	wipe(Saved())
	Sync()
	for _, frame in ipairs(dock) do FCF_DockFrame(frame, nil, frame == trial.selected) end
	for _, frame in ipairs(out) do
		if frame.isDocked then
			FCF_UnDockFrame(frame)
			FCF_SetLocked(frame, false)
		end
		if not frame.isDocked then
			Stand(frame, trial.at[frame])
			Back(frame)
		end
	end
	H.shells, H.held, H.second = trial.shells, trial.held, trial.second
	Sync()
	for _, frame in ipairs(out) do
		if not frame.isDocked then Save(frame) end
	end
end
Shy:On("SHY_TRYING", function(trying, cancelled)
	if trying then
		K.Try()
	elseif cancelled then
		K.Cancel()
	else
		K.trial = nil
	end
end)

-- Runs a moment after the layout changes. Waits out combat and any tab or window being dragged.
-- In gamepad mode nothing is docked or undocked (see Sh.Seat). The tabs went back into the dock before the reload that
-- turned it on (K.StoreDocked), and on the keyboard K.FillHome takes them out again.
K.second = Shy.Clocked("chat: the layout's second chat", function()
	K.looking = false
	if not on then return end
	if UI.PadOn() then
		K.Berth()
		return
	end
	if InCombatLockdown() then
		K.secondOwed = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	if Row.InHand() or Shy.HUD.InHand() then return K.Look(K.SECOND.HAND) end
	local l, b, w, h = Shy.Console.ChatHome()
	if l then
		K.FillHome({ l, b, w, h })
	elseif ShyChatHistory.second then
		K.EmptyHome()
	elseif type(ShyChatHistory.lastSecond) == "table" then
		ShyChatHistory.lastSecond.pad = nil   -- the layout changed while in gamepad mode
	end
	K.Berth()
end)
function K.Look(wait)
	if not on or K.looking then return end
	K.looking = true
	C_Timer.After(type(wait) == "number" and wait or K.SECOND.SOON, K.second)
end
for _, word in ipairs({ "SHY_CONSOLE", "SHY_WINGS", "SHY_LAYOUTS" }) do
	Shy:On(word, function() K.Look() end)
end
-- Gamepad mode turned on or off. Catches up on what K.second and K.Docked left undone in it. The wait lets the game
-- change its Edit Mode layout first.
Shy:On("SHY_PAD_SCREEN", function(pad)
	Later()   -- hides or keeps the tabs of a shell's windows
	if pad then return end
	if on then K.Look(K.SECOND.LOGIN) elseif K.homing then K.Docked() end
end)

-- Without the chat's look there are no rows. Every shell's windows dock back into the chat in row order.
-- In combat it waits until combat ends, and in gamepad mode until you leave it (see Sh.Seat).
function K.Docked()
	if UI.PadOn() then
		K.homing = true
		return
	end
	if InCombatLockdown() then
		K.homing = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	K.homing = nil
	-- A lone tab at the second home docks too. It goes back when the look returns.
	local second = ShyChatHistory.second
	if type(second) == "table" then
		if type(second.known) ~= "table" then second.known = {} end
		local alone = {}
		for id in pairs(K.OutIds(second)) do
			if not EntryOf(Saved(), id) then alone[#alone + 1] = FrameOf(id) end
		end
		ShyChatHistory.second = nil
		for _, frame in ipairs(alone) do FCF_DockFrame(frame, nil, false) end
	end
	local kept = Saved()
	for i = #kept, 1, -1 do
		local entry = table.remove(kept, i)
		for _, id in ipairs(type(entry) == "table" and type(entry.ids) == "table" and entry.ids or K.none) do
			if Loose(id) then FCF_DockFrame(FrameOf(id), nil, false) end
		end
	end
end

-- Turns the shells on or off with the chat's look.
function Sh.Stand(up)
	local was = on
	on = up == true
	if not K.hooked then
		K.hooked = true
		-- Docking from the game's menu leaves the window shown. Nothing else says it left.
		hooksecurefunc("FCF_DockFrame", Later)
		-- Closing a hidden whisper window hides nothing. Nothing else says it's gone.
		hooksecurefunc("FCF_Close", Later)
		hooksecurefunc("FCF_SavePositionAndDimensions", Kept)
	end
	-- The screen was locked before anything was saved. Hold what's there now.
	ShyChatHistory = ShyChatHistory or {}
	if on and ShyChatHistory.held == nil and ns.Look.Locked() then Sh.Hold() end
	Sync()
	if was and not on then K.Docked() end
	K.Berth()
	-- At login the layout isn't read yet. Check once it is.
	if on and not was then K.Look(K.SECOND.LOGIN) end
end

-- For tests: every shell made, and the window -> shell map.
function Sh.State() return shells, shellOf end

-- For bug reports: every window and shell with its row, as text to copy.
function Sh.Report()
	local out = {}
	local function V(x)
		if issecretvalue(x) then return "secret" end
		if type(x) == "number" then return ("%.0f"):format(x) end
		return tostring(x)
	end
	local function Box(region)
		if not region then return "none" end
		return ("%s,%s %sx%s"):format(V(region:GetLeft()), V(region:GetBottom()), V(region:GetWidth()), V(region:GetHeight()))
	end
	local function Layer(frame)
		return frame:GetFrameStrata() .. " " .. V(frame:GetFrameLevel())
	end
	local function Add(...) out[#out + 1] = table.concat({ ... }, " ") end
	Add("look", V(on), "fight", V(InCombatLockdown()), "locked", V(ns.Look.Locked()))
	ChatFrameUtil.ForEachChatFrame(function(frame)
		local tab = TabOf(frame)
		local id = frame:GetID()
		local _, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(id)
		if not (frame:IsShown() or shown or shellOf[frame] or (tab and tab:IsShown())) then return end
		local name = tab and tab:GetText()
		Add(V(Id(frame)), V(name), "| docked", V(frame.isDocked), "shown", V(frame:IsShown()), "game", V(shown), V(docked),
			"away", V(away[frame]), "shell", V(shellOf[frame] ~= nil), "|", Box(frame), Layer(frame), "| ground", Box(frame.Background))
		local words, panel, box = frame.FontStringContainer, ns.Look.Panel(frame), frame.editBox
		Add("   words", type(words) == "table" and Layer(words) or "none", "| panel", panel and Layer(panel) or "none",
			"shown", V(panel and panel:IsVisible()), "| box", type(box) == "table" and Layer(box) or "none",
			"| raised by a press", V(frame:IsToplevel()))
		if tab then
			local point, on_, _, x, y = tab:GetPoint(1)
			Add("   tab", "shown", V(tab:IsShown()), "name alpha", V(tab:GetFontString():GetAlpha()), "|", Box(tab), Layer(tab),
				"| hangs", V(point), V(on_ and on_.GetName and on_:GetName()), V(x), V(y))
		end
	end)
	for i, sh in ipairs(shells) do
		local row, _, order = sh.row.State()
		Add("shell", i, "| kept", V(sh.entry and table.concat(sh.entry.ids, ",")), "open", V(sh.open and Id(sh.open)),
			"seated", V(sh.seated and Id(sh.seated)), "| body", V(sh.body:IsShown()), Box(sh.body),
			"| row", V(row and row:IsShown()), Box(row), row and Layer(row) or "")
		for _, slot in ipairs(order or K.none) do
			Add("   tab", V(slot.frame and Id(slot.frame)), V(slot.name), "| x", V(slot.x), "rise", V(slot.rise), "out", V(slot.out),
				"shown", V(slot.tabs and slot.tabs:IsShown()), Box(slot.tabs))
		end
	end
	local O = ns.Order
	if O and O.Wrong then
		Add("order", "| off its level:", V(O.Wrong()))
		local list, of = O.State()
		for i = #list, 1, -1 do
			local u = of[list[i]]
			local names = {}
			for j, frame in ipairs(u.frames) do names[j] = V(Id(frame)) end
			Add("   stand", V(u.unit.id), "from", V(u.unit:Level(0)), "| windows", table.concat(names, ","))
		end
	end
	return table.concat(out, "\n")
end
