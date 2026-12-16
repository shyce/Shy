-- Chat windows standing together out of the dock. A shell is a group of the game's windows on one place, a tab each
-- in a row of ours over them (Row.lua), one window showing. No window is the others' home: the row is the shell's,
-- and whichever is open stands under it. The game's dock is the first shell and its row the first row; a window
-- alone out of the dock is a shell of one, its own tab its header as the game has it. Only a shell of two or more
-- is anything here.
--
-- A shell's windows are the game's own, out of its dock. The one open is shown where the shell stands and the rest
-- are put away. A tab's click is the game's on that window's tab, as in the dock's row, and the shell then shows the
-- window: only showing and hiding, so it works in a fight.
--
-- Put away: a window of the game's hidden is saved by the game as closed, and closed for good at its next look over
-- its windows, with what it receives wiped. So one put away is told shown again at once (Away). When the game shows
-- it at one of those looks, it is put away again. A window the game says is docked or closed is no longer a
-- shell's: nothing here closes a window or docks one.
--
-- Kept for the character: which windows stand together, in their row's order, and which is open. Where a shell
-- stands is the open window's own place, kept by the game.

local ADDON, ns = ...
local UI = Shy.UI
local Row = ns.Row
local abs = math.abs
-- (Without the rows there are no shells: every window out of the dock stands alone.)
if not (Row and Row.New) then return end
local Sh = {}
ns.Shells = Sh

local on = false                                      -- the look is on: shells stand
local shells = {}                                     -- every shell made: one with no `entry` is free
local shellOf = setmetatable({}, { __mode = "k" })    -- chat window -> its shell
local followed = setmetatable({}, { __mode = "k" })   -- chat windows whose showing and hiding is followed
local taken = {}                                      -- a window's number -> the kept shell it is in
local owed = setmetatable({}, { __mode = "k" })       -- chat windows whose place is to be kept once a fight ends
local away = setmetatable({}, { __mode = "k" })       -- chat windows a shell has put out of sight
local K = { soon = false, none = {}, with = {}, NEAR = 10, SAME = 0.05, PEOPLE = 24,
	seen = {},                                        -- the kept shells with two or more windows here: the ones shown
	waiting = setmetatable({}, { __mode = "k" }),     -- whisper windows to stand where they were kept once a fight ends
	unowned = setmetatable({}, { __mode = "k" }) }   -- windows whose own tab is to stand on them once a fight ends

-- A window by what it is kept by, and what that is (Row.lua): its number, or who a whisper's own window is for.
local FrameOf, Id = Row.FrameOf, Row.Id
local EntryOf   -- (said further down)

local function TabOf(frame)
	return _G[frame:GetName() .. "Tab"]
end

-- The shells kept: { { ids = { 3, 5 }, open = 5 }, ... }, each `ids` its row's order.
local function Saved()
	ShyChatHistory = ShyChatHistory or {}
	local kept = ShyChatHistory.shells
	if type(kept) ~= "table" then
		kept = {}
		ShyChatHistory.shells = kept
	end
	return kept
end

-- Whether a window can be a shell's: one of the game's own kept windows, out of the dock, and open: showing, put
-- away by a shell, or kept as shown by the game (before it has shown its windows). Never the dock's first.
local function Loose(id)
	local frame = FrameOf(id)
	if not frame or frame == DEFAULT_CHAT_FRAME or frame.isDocked then return false end
	-- (A whisper's own window: the game keeps nothing of it, and it is open for as long as it is in use.)
	if frame.isTemporary then return frame.inUse == true end
	if away[frame] or frame:IsShown() then return true end
	local _, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(id)
	return (shown and not docked) and true or false
end

-- Held by the screen's lock (the lock on the minimap: there is no other). The windows open out of the dock at the
-- moment the screen is locked are held where they stand, each by what it is kept by, and so over a reload. A held
-- window alone doesn't move, and neither does a held shell as a whole. It still takes tabs put down on it, and a
-- shell gives up any of its tabs. A window that came to stand since (a tab pulled off) is free until the screen is
-- locked again. Unlocked, nothing is held. The chat itself is held by the same lock (Look.CanTake).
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

-- The padlock the core shows on a held piece under the mouse shows on a held window's panel too.
K.marked = setmetatable({}, { __mode = "k" })
function K.Mark(frame)
	local held = on and frame ~= DEFAULT_CHAT_FRAME and not frame.isDocked and K.HeldIds()[Id(frame)] == true
	if (K.marked[frame] or false) == held then return end
	K.marked[frame] = held or nil
	Shy.HUD.LockMark(ns.Look.Under(frame), held)
end
function K.Marks()
	ChatFrameUtil.ForEachChatFrame(K.Mark)
end

function K.HoldOne(frame)
	local id = Id(frame)
	if Loose(id) then K.HeldIds()[id] = true end
end
-- The screen locked, or locked again from a window's menu: every window open out of the dock is held from now.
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

-- Everything of the chat's windows where it stands, before this returns: each row measured where it is and what
-- takes its tabs' clicks laid on them, the tools looked at, every level set (Order.lua). Whatever changes what
-- stands together ends here, so nothing waits on a later frame or on the game saying something.
function K.Settle()
	Row.Rest()
	local W = ns.Window
	if W and W.Wake then W.Wake() end
	if ns.Order then ns.Order.Settle() end
	K.Berth()
end

-- A shell's window is one of the game's shown windows, whatever the game last saved of it: hidden (put away here,
-- or not the dock's open one before it came out), the game saves it as closed. The one place that is asked of the
-- game.
function Sh.Shown(frame)
	-- (A whisper's own window is none of the game's kept windows.)
	if frame.isTemporary then return end
	local id = frame:GetID()
	local _, _, _, _, _, _, shown = GetChatWindowInfo(id)
	if not shown then SetChatWindowShown(id, true) end
end

-- A window put out of sight, still one of the game's shown windows: told shown again at once.
function Sh.Away(frame)
	away[frame] = true
	local tab = TabOf(frame)
	if tab and tab:IsShown() then tab:Hide() end
	if frame:IsShown() then frame:Hide() end
	Sh.Shown(frame)
end

-- A window's own tab is its header: stood on its own background, as wide. The game's step after it takes a window
-- out of the dock (the tab hangs where the dock had it until then). Not in a fight: owed until it ends.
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

-- A window a shell's no longer: it shows, its own tab its header again.
local function Back(frame)
	away[frame] = nil
	if not frame:IsShown() then frame:Show() end
	local tab = TabOf(frame)
	if tab and not tab:IsShown() then tab:Show() end
	Own(frame)
end

-- The open window of a shell shows under the row. Its own tab is put away with the others': out of the dock it
-- stands over the header, where it would take the row's clicks.
local function Up(frame)
	away[frame] = nil
	if not frame:IsShown() then frame:Show() end
	Sh.Shown(frame)
	local tab = TabOf(frame)
	if tab and tab:IsShown() then tab:Hide() end
end

-- How far a window's background stands over its own top. The game keeps the combat log's higher than the others',
-- for the row of filters over its text.
local function Rise(frame)
	local bg = frame.Background
	local over, top = bg and bg:GetTop(), frame:GetTop()
	if not (over and top) or issecretvalue(over) or issecretvalue(top) then return 0 end
	return over - top
end

-- A window stood where another stands, as big: its background on the other's, so the header over it stands at one
-- height whichever window is open under it.
local function Lay(frame, onto)
	if frame == onto then return end
	local left, foot, wide, tall = onto:GetLeft(), onto:GetBottom(), onto:GetWidth(), onto:GetHeight()
	if not (left and foot) or issecretvalue(left) or issecretvalue(foot) or issecretvalue(wide) or issecretvalue(tall) then return end
	local k = onto:GetEffectiveScale() / frame:GetEffectiveScale()
	left, foot, wide, tall = left * k, foot * k, wide * k, (tall + Rise(onto)) * k - Rise(frame)
	-- (Already there by itself: nothing is asked of it. One the dock let go of still hangs on the dock's first
	-- window, and would go where that goes.)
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

-- The place a window now stands is the one the game keeps for it: where its shell stands, when it is the one open.
-- The game's own step for a window let go of. Not in a fight: owed until it ends.
local function Save(frame)
	if InCombatLockdown() then
		owed[frame] = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	owed[frame] = nil
	-- (The game's step reads its sides: nothing to keep of one not yet laid out.)
	local left, foot = frame:GetLeft(), frame:GetBottom()
	if not (left and foot) or issecretvalue(left) or issecretvalue(foot) then return end
	if frame:IsShown() and not frame.isDocked then FCF_SavePositionAndDimensions(frame) end
end
K.watch = CreateFrame("Frame")
K.watch:SetScript("OnEvent", Shy.Clocked("chat: a shell's place kept", function(self, event)
	self:UnregisterEvent(event)
	for frame in pairs(K.unowned) do Own(frame) end
	for frame in pairs(owed) do Save(frame) end
	for frame, how in pairs(K.waiting) do
		K.waiting[frame] = nil
		if how == 3 then Sh.Gather(frame) else Sh.Return(frame, how == 2) end
	end
	if K.homing and not on then K.Docked() end
	if K.secondOwed then
		K.secondOwed = nil
		K.Look()
	end
end))

-- The game kept a window's place (it was moved or sized): the windows put away under it stand there too, so
-- whichever opens next is where the shell is.
local function Kept(frame)
	if not on then return end
	K.Note(frame)
	Sh.Follows(frame)
	local sh = shellOf[frame]
	if not (sh and sh.open == frame) then return end
	for _, other in ipairs(sh.list) do Lay(other, frame) end
end

-- The shell's own frame stands on its open window's ground, as big on the screen, and shows with it: the row
-- hangs on it.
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
		-- (Another window shows the shell: it stands where the shell does among the chat's windows.)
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

-- A shell shows one of its windows, where the one open stood, and puts the rest away.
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
	-- (The second chat's other tab opened: the info bar under it goes by that window's panel.)
	if was and was ~= frame and K.berthOf == was then K.Berth() end
end

-- Something showed or hid a window of a shell's: looked at once, after whatever is happening now.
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
		-- A carried tab pulled clear of the row: its window is the shell's no longer. It comes out with its tab's
		-- left and foot at x, y (the screen's, in UIParent's units), and follows the mouse from there.
		out = function(frame, tab, x, y)
			-- (As big as the shell, whenever it was last open.)
			if sh.open and sh.open ~= frame then Lay(frame, sh.open) end
			if not Sh.Leave(frame) then return end
			Back(frame)
			Row.ByTab(frame, tab, x, y)
			frame:StartMoving()
		end,
		-- A carried window let go of on the row: it joins, where the row showed it its room. One that came with
		-- another (`after`) leaves that other the open one.
		take = function(frame, after) Sh.Join(frame, sh.open, nil, after ~= nil) end,
		-- The header where no tab stands carries the shell: its open window, and the row with it.
		made = function(row)
			row:HookScript("OnMouseDown", Row.Press)
			row:RegisterForDrag("LeftButton")
			row:SetScript("OnDragStart", function()
				if sh.open then Row.Carry(sh.open) end
			end)
		end,
		parent = function() return sh.body end,
		stand = function(row)
			local foot = ns.Look.STRIP_FOOT - UI.LINE
			row:SetPoint("BOTTOMLEFT", sh.body, "TOPLEFT", 0, foot)
			row:SetPoint("BOTTOMRIGHT", sh.body, "TOPRIGHT", 0, foot)
		end,
		-- Short of the open window's toolbar while that is up over the row's end.
		seenTo = function()
			local W = ns.Window
			return sh.open and W and W.RowEnd and W.RowEnd(sh.open) or nil
		end,
		clicked = function(frame, button)
			if button == "LeftButton" then Sh.Open(frame) end
		end,
	})
	shells[#shells + 1] = sh
	return sh
end

-- The shell a kept entry is shown by: its own, else a free one, else one made.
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

-- Everything put right from what is kept and what the game says of its windows. A window the game has docked or
-- closed is in no shell; a shell left with one window is none, and that window stands alone again.
local function Sync()
	local kept = Saved()
	wipe(taken)
	wipe(K.seen)
	for i = #kept, 1, -1 do
		local entry = kept[i]
		local ids = type(entry) == "table" and entry.ids
		if type(ids) ~= "table" then
			table.remove(kept, i)
		else
			-- (Someone whose window is gone keeps their place: the last so many of them.)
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
				-- (Kept unseen while someone of it may come back to another of it.)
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
			-- (One the game closed or docked is the game's to show.)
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
	-- (A window docked is the chat's: held by itself no longer.)
	local held = K.HeldIds()
	for id in pairs(held) do
		local frame = FrameOf(id)
		if frame and frame.isDocked then held[id] = nil end
	end
	K.Marks()
	-- A window's own tab is out of sight in a row and its header alone: each as it now stands.
	ChatFrameUtil.ForEachChatFrame(ns.Look.Veil)
	K.Settle()
end

-- A shell shown as kept: the window kept open, if it is here.
function K.Up(sh, entry)
	if not sh then return end
	local open = FrameOf(entry.open)
	if not (open and shellOf[open] == sh) then
		-- The one open is gone (closed by the game): the first left opens where it stood.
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

-- Whether what a shell keeps is someone whose own window is not here for now: closed, not yet opened since you
-- logged in, or in the chat's row where the game opens every one (until Sh.Return has it leave). Their place is
-- kept. It is given up only by taking their window out of the shell, or putting it down in the chat's row.
function K.Gone(id)
	if type(id) ~= "string" then return false end
	local frame = FrameOf(id)
	return frame == nil or frame.isDocked ~= nil
end

-- A whisper's own window

-- The game keeps nothing of a whisper's own window: where each person's stood alone is kept here, by who it is
-- for, the last so many of them: { ["w:Name"] = { left, foot, wide, tall, when } } in UIParent's units.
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

-- Where your conversations are, for someone new: "chat" (you put them in the chat's row), or where a whisper's own
-- window last stood out of it: ShyChatHistory.tellsHome = "chat" or { left, foot, wide, tall }.
function K.HomeAt(rect)
	ShyChatHistory.tellsHome = { rect[1], rect[2], rect[3], rect[4] }
end

-- A window's place was kept by the game (it was moved, sized or put down): a shell's is kept with it, for whoever
-- of it comes back alone, and so is the place of a whisper's own window that stands alone.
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

-- A carried window was put down in the chat's own row, or with others: a whisper's stands alone nowhere from now on.
-- Nor, in the chat's row, with anyone.
function Sh.Docked(frame)
	if not frame.isTemporary then return end
	local id = Id(frame)
	if type(id) ~= "string" then return end
	local entry, at = EntryOf(Saved(), id)
	if frame.isDocked then
		Places()[id] = nil
		if entry then
			table.remove(entry.ids, at)
			-- (The last of them put in the chat: whoever of them is away comes back there too.)
			local left = false
			for _, other in ipairs(entry.ids) do left = left or Loose(other) end
			if not left then wipe(entry.ids) end
		end
		-- (Put in the chat by your hand: your conversations are there now.)
		ShyChatHistory.tellsHome = "chat"
	elseif entry then
		Places()[id] = nil
	end
end

-- A whisper's own window the game just opened, docked in the chat as it opens every one, stands where that person
-- was last kept: with the windows they stood with, or alone where their window stood. `alone`: someone kept nowhere
-- stands alone too, over the chat. The game's own steps for a window taken out of its dock. Not in a fight: it
-- waits docked, and goes when the fight ends. True when it left the chat.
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
	-- (Back with them: last in their row, as anyone who comes.)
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
		-- (Over the chat, as big: the screen keeps it in sight.)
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

-- Where your conversations are now, but for `but`: "chat" while more of them are tabs of the chat's row than
-- stand together anywhere out of it, else one of the most that stand together. With as many each way, where you
-- last put one. Nil with none open.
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

-- Someone new, kept nowhere yet: their window joins your conversations, last in their row and put away under the
-- one you are reading. Those are in the chat's row: it stays there. None is open: it stands where they last stood
-- out of the chat, or over the chat the first time. The game's own steps for a window taken out of its dock. Not in
-- a fight: it waits docked, and goes when the fight ends. True when it left the chat.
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

-- The windows a window stands with under one row, itself among them, into `into`. Alone: itself.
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

-- Windows out of the chat's row closed by their header (Window.lua), the people among them closed by the game
-- already: the chat's own go back to the chat's row, last, by the game's own step for a window let go of on it.
-- Not in a fight.
function Sh.Shut(list)
	if InCombatLockdown() then return false end
	for _, frame in ipairs(list) do
		if not frame.isTemporary and not frame.isDocked and frame ~= DEFAULT_CHAT_FRAME then FCF_DockFrame(frame, nil, false) end
	end
	if on then Sync() end
	return true
end

-- A whisper's own window the game just opened: where that person was kept, else with your conversations.
function Sh.Seat(frame)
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
			-- (One the game showed at a look over its windows is put away again, and the open one's own tab.)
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

-- A window of a shell's opened: shown under the row, the others put away.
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

-- A window out of a shell: the one beside it opens where it stood if it was the open one. It stays where it is,
-- for whoever takes it out to place.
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
	-- (Out of a held shell it is free: the shell stays held by the windows it keeps.)
	K.HeldIds()[id] = nil
	Sync()
	-- (Left alone, it stands where the shell stood from now on.)
	if next and not shellOf[next] then Save(next) end
	return true
end

-- The windows that stand with one, in their row's order: carried, they go where it goes.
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

-- Whether the mouse is on the header of a window that stands alone: its own tab's band, across the window.
-- And, for any window in sight, whether the mouse is anywhere on it (K.over): its header or what is under it.
function K.Under(other)
	if K.hit or other == K.carried or not other:IsVisible() then return end
	-- (The chat carried: the windows docked in it go with it.)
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
	-- (A window alone has its own tab for a header, standing on its background.)
	if y < top - K.NEAR or shellOf[other] or not Loose(Id(other)) then return end
	local tab = TabOf(other)
	if tab and tab:IsVisible() then K.hit, K.over = other, other end
end

-- A window carried, the mouse off every row: a window that stands alone lights under it, as one to stand with.
-- With none carried (nil) the light goes. Returns the one that was lit.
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
-- The window alone that lit, and the window the mouse is anywhere on, as last looked for.
function Sh.Aimed() return K.aimed end
function Sh.Over() return K.over end

-- A carried window was put down: every shell is as the game's windows now are.
function Sh.Settled(frame)
	if frame then Sh.Docked(frame) end
	if frame then K.Carried(frame) end
	Sync()
end

-- A window out of the dock joins the shell `to` is in, at `at` in its row (its end, with none), and is the one
-- open. `to` alone becomes a shell of the two. The window stands where the shell does. `quiet`: it joins put away,
-- and the one open stays so. Not in a fight: what takes a row's clicks couldn't be laid for it.
function Sh.Join(frame, to, at, quiet)
	if not on or frame == to or InCombatLockdown() then return false end
	local id, toId = Id(frame), Id(to)
	if not (Loose(id) and Loose(toId)) then return false end
	local kept = Saved()
	local entry = EntryOf(kept, toId)
	if EntryOf(kept, id) then
		if EntryOf(kept, id) == entry then return false end
		Sh.Leave(frame)
		-- (A shell of two left with one is gone: `to` may stand alone now.)
		entry = EntryOf(kept, toId)
	end
	if not entry then
		entry = { ids = { toId }, open = toId }
		kept[#kept + 1] = entry
	end
	local sh = shellOf[to]
	Lay(frame, sh and sh.open or to)
	table.insert(entry.ids, math.max(1, math.min(at or #entry.ids + 1, #entry.ids + 1)), id)
	-- (It is held as what it joined is.)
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

-- The dock's first window

-- The game keeps its first chat window in the dock: it can't come out. So the dock goes where that window is taken,
-- moved as ShyCore moves the chat, and the windows docked with it change places with it. Its tab pulled off the
-- row: they stay where the dock stood, a shell of their own, and the dock follows the mouse with that window
-- alone. The chat let go of on a shell's row, or on a window that stands alone: the dock goes to stand where they
-- stood, and they dock into it in their row's order, the dock's own windows together where the room was shown.
-- (Conversations docked in the chat are the dock's: they go where it goes.)

-- Whether the dock's first window can be pulled off its row: only while the chat can be moved.
function Sh.CanSplit()
	local L = ns.Look
	return on and L.CanTake ~= nil and L.CanTake()
end

-- Its tab was pulled off the row: the others stay, and the chat comes away with its header's start at x, y (the
-- screen's, in UIParent's units), so the spot the tab was taken by is still under the mouse. It is in hand from
-- there, as taken by its header.
function Sh.Split(x, y)
	K.Stay()
	ns.Look.Take(x, y)
	return true
end

-- The windows docked with the first stay where the dock stands, out of it: together, if there are two or more.
-- The game's own steps for a window out of its dock, at the moment the tab is pulled clear. Not in a fight.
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

-- The chat let go of. On a shell's row that showed it its room, or on a window alone that lit for it: the dock
-- stands where they stood, and they are its windows. Not in a fight: the chat stays where it was let go of.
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
	-- (By what shows of each: the combat log's own top stands lower than its background's.)
	if known then top = top + Rise(where) - Rise(home) * home:GetEffectiveScale() / scale end
	-- Their windows, in their row's order; the dock's own, in its row's.
	local theirs, ids = K.with, {}
	wipe(theirs)
	for _, id in ipairs(sh and sh.entry.ids or K.none) do theirs[#theirs + 1] = FrameOf(id) end
	if not sh then theirs[1] = onto end
	for i = 1, at - 1 do
		if theirs[i] then ids[#ids + 1] = Id(theirs[i]) end
	end
	for _, frame in ipairs(Row.Frames()) do ids[#ids + 1] = Id(frame) end
	for i = math.max(1, at), #theirs do ids[#ids + 1] = Id(theirs[i]) end
	-- The shell is no more: each of its windows is the game's own again, and docks.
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
	-- (Put down by hand: every tab that came with it is in full at once.)
	Row.Rest(true)
	if ns.Order then ns.Order.Press(home) end
end

-- The chat in hand: a shell's row shows it its room, a window alone lights, as for any window carried. Looked for
-- only as the mouse moves, and only while the chat is carried.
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
	if not (on and L.IsChat and L.IsChat(box)) then return end
	K.inHand, K.atX, K.atY = true, nil, nil
	K.carry:Wake()
end)

-- The layout's second chat

-- A layout can have a home for a second chat window (Shy.Console.ChatHome: Tavern's bottom right corner). When it
-- comes on, the chat's tabs come out of the dock and stand there together. General and your whispers stay in the
-- chat. With tabs of your own, or a window you took out of the dock yourself, only the combat log goes: the rest is
-- as you arranged it. Each tab is taken there once: one you put back in the chat stays in it. Another layout docks
-- them back, wherever they stand, but not a window you carried away from the home.
-- Kept for the character: ShyChatHistory.second = { known = { [id] = true }, out = { [id] = true }, rect = { left,
-- foot, wide, tall } }: the tabs already looked at, those taken out that are to dock back, and the home they were
-- stood at (UIParent's units). As the layout goes off, what you had made of it is kept for its next time:
-- ShyChatHistory.lastSecond = { stay = the tabs you had put back in the chat, ids = the row's order, open = the one
-- open }.
K.SECOND = { SOON = 0.05, HAND = 0.3, LOGIN = 2 }

-- What stays in the chat: General, the Whispers tab, and a whisper's own window.
function K.StaysHome(frame)
	if frame == DEFAULT_CHAT_FRAME or frame == GeneralDockManager.primary or frame.isTemporary then return true end
	local setup = Shy.Setup
	return setup ~= nil and setup.TellsWindow ~= nil and setup.TellsWindow() == frame:GetID()
end

-- Whether the chat's tabs are arranged by you: tabs of your own, or one out of the dock that the home didn't take.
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

-- The window showing at a home: out of the dock, its middle on it.
function K.AtHome(frame)
	if K.found or frame == DEFAULT_CHAT_FRAME or frame.isDocked or not frame:IsShown() or not Loose(Id(frame)) then return end
	local at, home = K.atHome, K.homeRect
	if not Rect(frame, at) then return end
	local x, y = at[1] + at[3] / 2, at[2] + at[4] / 2
	if x > home[1] and x < home[1] + home[3] and y > home[2] and y < home[2] + home[4] then K.found = frame end
end
K.atHome = {}
function K.Standing(rect)
	if type(rect) ~= "table" or not rect[4] then return nil end
	K.found, K.homeRect = nil, rect
	ChatFrameUtil.ForEachChatFrame(K.AtHome)
	return K.found
end

-- The tabs taken out to the home, by what each is kept by: one docked again is not out. A save from before they were
-- kept: those looked at that stand at the home.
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
-- The window showing of those taken out, or of what you put with them, wherever it stands; else the one standing at
-- the home.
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

-- A window you carried was let go of. Away from the home it is yours, with what stands with it: no other layout docks
-- it back. Put down at the home it is the home's again.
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

-- Where the second chat stands, as a piece of the screen: an unseen frame as big as its panel, so an info bar docks
-- under it as under the chat (Shy.HUD.Find("shychat.second")). It follows whichever window of it is open, wherever
-- you carry or size it. Away, it is hidden. Bus: SHY_SECOND_CHAT (up) as it comes or goes.
K.berthAt, K.berthWas = {}, {}
function K.Berthed()
	local second = on and ShyChatHistory.second
	if type(second) ~= "table" or type(second.known) ~= "table" then return nil end
	local frame = K.There(second)
	-- (Else the one you carried away from the home.)
	if frame or not (second.mine and Loose(second.mine)) then return frame end
	return K.Showing(FrameOf(second.mine))
end
function K.Berth()
	local frame, at, was = K.Berthed(), K.berthAt, K.berthWas
	local up = frame ~= nil and Rect(Shy.HUD.HousingOf(frame) or frame.Background or frame, at)
	-- (Between two places, it has none to follow.)
	if frame and not up then return end
	K.berthOf = up and frame or nil
	local stand = K.berth
	if not stand then
		if not up then return end
		stand = CreateFrame("Frame", nil, UIParent)
		stand:Hide()
		K.berth = stand
		K.berthBox = Shy.HUD.Adopt(stand, { id = "shychat.second", title = "Second chat", group = "screen", mover = false,
			host = true, active = function() return K.berthOf ~= nil end })
	end
	if up and not (was[1] == at[1] and was[2] == at[2] and was[3] == at[3] and was[4] == at[4]) then
		for i = 1, 4 do was[i] = at[i] end
		stand:ClearAllPoints()
		stand:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
		stand:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", at[1] + at[3], at[2] + at[4])
	end
	if stand:IsShown() ~= up then
		stand:SetShown(up)
		Shy.HUD.Apply(K.berthBox)
		Shy:Fire("SHY_SECOND_CHAT", up)
	end
end
-- The window it stands on was sized, or is in your hand.
function Sh.Follows(frame)
	if K.berthOf == frame then K.Berth() end
end

-- A window stood at the home, its header where the chat's is: the combat log's background stands higher over it.
function K.StandAt(frame, rect)
	local over = (Rise(frame) - Rise(DEFAULT_CHAT_FRAME)) * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	Stand(frame, { rect[1], rect[2], rect[3], rect[4] - over })
end

-- The layout has a home: what stands there follows it, and each tab not looked at yet comes out to it.
function K.FillHome(rect)
	local second = ShyChatHistory.second
	local last = type(ShyChatHistory.lastSecond) == "table" and ShyChatHistory.lastSecond or K.none
	if type(second) ~= "table" or type(second.known) ~= "table" then
		second = { known = {} }
		ShyChatHistory.second = second
		for _, id in ipairs(last.stay or K.none) do second.known[id] = true end
	end
	local known, was = second.known, second.rect
	local there = K.There(second, rect)
	local moved = type(was) ~= "table"
	for i = 1, 4 do moved = moved or abs((was[i] or 0) - rect[i]) > 0.5 end
	-- (Off the home and not carried there by you: the game put it back elsewhere.)
	if there and not moved then moved = second.out[Id(there)] == true and K.Standing(rect) ~= there end
	second.rect = rect
	if there and moved then
		for _, frame in ipairs(Sh.Company(there, {})) do K.Touch(frame) end
		K.StandAt(there, rect)
		Save(there)
	end
	-- (A closed window's number is used again for a new one: that one is looked at.)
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
	-- (In the order they had there last, any new one after.)
	local rank, n = {}, #out
	for i, frame in ipairs(out) do rank[frame] = n + i end
	for i, id in ipairs(last.ids or K.none) do
		local frame = FrameOf(id)
		if frame and rank[frame] then rank[frame] = i - n end
	end
	table.sort(out, function(a, b) return rank[a] < rank[b] end)
	-- (The one you were reading is the one open, else the one open there last, else the first that isn't the combat
	-- log.)
	local selected, open = GeneralDockManager.selected, nil
	for _, frame in ipairs(out) do
		if frame == selected or (not open and Id(frame) == last.open) then open = frame end
	end
	for _, frame in ipairs(out) do open = open or (not IsCombatLog(frame) and frame) or nil end
	open = there or open or out[1]
	-- The game's own steps for a window taken out of its dock.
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

-- The layout has none: what was taken to the last one's home docks back, where the chat's row keeps it, and the
-- whispers put with it. One you carried away stays, and so does a window of yours that stood at the home before.
function K.EmptyHome()
	local second = ShyChatHistory.second
	if type(second.known) ~= "table" then second.known = {} end
	local outs, there = K.OutIds(second), K.There(second)
	ShyChatHistory.second = nil
	local entry, list = there and EntryOf(Saved(), Id(there)), {}
	local last = { stay = {}, ids = entry and Shy.CopyTable(entry.ids) or {}, open = there and Id(there) or nil }
	for id in pairs(second.known) do
		local frame = FrameOf(id)
		if frame and frame.isDocked then last.stay[#last.stay + 1] = id end
	end
	ShyChatHistory.lastSecond = last
	-- (In their row's order, and any that stands in another row or alone after.)
	local back = {}
	for _, frame in ipairs(there and next(outs) and Sh.Company(there, {}) or K.none) do
		if frame.isTemporary or outs[Id(frame)] then back[Id(frame)], list[#list + 1] = true, frame end
	end
	for id in pairs(outs) do
		if not back[id] then back[id], list[#list + 1] = true, FrameOf(id) end
	end
	if #list == 0 then return end
	for _, kept in ipairs(Saved()) do
		for i = #kept.ids, 1, -1 do
			if back[kept.ids[i]] then table.remove(kept.ids, i) end
		end
	end
	Sync()
	for _, frame in ipairs(list) do
		K.Touch(frame)
		FCF_DockFrame(frame, nil, false)
	end
	Sync()
end

-- A layout tried (the Screen room, setup): the chat follows each one you try. Cancelled, it stands as it did before
-- the first: every tab the homes took or docked back, its place, its row and the one open. A window you moved by hand
-- meanwhile is yours and stays.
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
	-- (What was taken out then is docked for now: kept again once everything stands.)
	H.second = nil
	local dock, out = {}, {}
	for frame in pairs(trial.touched) do
		local at = trial.at[frame]
		if at == nil or (trial.hand[frame] and Loose(Id(frame))) then
			-- (Carried by you meanwhile. Out of every row kept: it stands alone where you put it.)
			local entry, i = EntryOf(trial.shells, Id(frame))
			if entry then table.remove(entry.ids, i) end
		elseif at == true then
			if not frame.isDocked then dock[#dock + 1] = frame end
		else
			out[#out + 1] = frame
		end
	end
	-- In no row while they go back, then in the rows they had.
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
-- (Kept, what stands is the answer.)
Shy:On("SHY_TRYING", function(trying, cancelled)
	if trying then
		K.Try()
	elseif cancelled then
		K.Cancel()
	else
		K.trial = nil
	end
end)

-- Looked at a moment after the layout says something, once it is done. Not in a fight, nor with a tab or a window in
-- your hand: once that is over.
K.second = Shy.Clocked("chat: the layout's second chat", function()
	K.looking = false
	if not on then return end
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

-- Without the chat's look there are no rows to stand windows together under: every window of a shell docks back
-- into the game's chat, in its row's order, and none is kept. Not in a fight: owed until it ends, the windows
-- showing meanwhile.
function K.Docked()
	if InCombatLockdown() then
		K.homing = true
		K.watch:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	K.homing = nil
	-- (A tab alone at the layout's second home goes with them. With the look back they are taken there again.)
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

-- Shells up with the chat's look, away without it.
function Sh.Stand(up)
	local was = on
	on = up == true
	if not K.hooked then
		K.hooked = true
		-- (Docked from the game's menu, a window still shows: nothing else tells it left.)
		hooksecurefunc("FCF_DockFrame", Later)
		-- (Closed while put away, a whisper's own window hides nothing: nothing else tells it is gone.)
		hooksecurefunc("FCF_Close", Later)
		hooksecurefunc("FCF_SavePositionAndDimensions", Kept)
	end
	-- (A screen locked before anything was kept of it: what stands now is held.)
	ShyChatHistory = ShyChatHistory or {}
	if on and ShyChatHistory.held == nil and ns.Look.Locked() then Sh.Hold() end
	Sync()
	if was and not on then K.Docked() end
	K.Berth()
	-- (At login the layout has yet to be read: looked at once it has.)
	if on and not was then K.Look(K.SECOND.LOGIN) end
end

-- For whoever looks at how the shells stand (their tests): every shell made, and the window -> shell list.
function Sh.State() return shells, shellOf end

-- For finding faults: every window as it stands and every shell with its row, as text to copy.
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
		-- (What its words are drawn on, its panel and its typing box: each where it stands now.)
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
	-- (The order's own word on it: what stands off the level it is kept at, and each stand's slot.)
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
