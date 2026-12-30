-- Shy.Setup: sets up a character. It borrows the /shy window and walks through a few "steps", each with a page:
-- profile, game settings, and the ones other addons register. Every step starts on the recommended choices. S.Run
-- applies them with at most one reload. For a character already set up, it runs only the steps you changed (S.Moved).
--
-- Setup is offered at every login until it's finished. Until then, everything that opens the /shy window opens setup
-- (Shy.Hub.Open calls S.Enter). Each page shows in the window's room for its subject. The "rail" is the list of rooms
-- on the window's left, and the "foot" is the bar of buttons at the bottom.
--
-- "Finish" below is the button at the bottom right: Start playing, Save changes or Done. Picks show on your screen as
-- you make them, but nothing is saved until Finish. Closing the window puts everything back.
--
--   Shy.Setup.Step{ id, order, title,     registers a step. ask, lead and brief: a string or function(plan)
--       ask, lead,                        the page's heading: a question, and a sentence under it
--       brief,                            the current pick in a few words ("Forged"), shown on the rail
--       changes(plan),                    how many things Finish would change. If every tab of a page has it, the
--                                         rail shows the total ("5 changes") instead of one brief
--       Plan(plan),                       fills in the recommended choices
--       Build(parent, width, plan, room), makes the page: a frame with :Refresh(). Read the plan each time, don't
--                                         copy it. room: the height available. If the page has :Fit(room), it's
--                                         called when that changes. A step without Build has no page and always runs
--       Check(plan),                      true, or false and a sentence saying why
--       Run(plan),                        applies it. Returns true if it needs a reload
--       Follow(plan),                     called when the picked build (plan.talents.build) changes
--       bare = true,                      no heading over the page
--       guided = true,                    a page Next and Back stop at. They skip the others, which you reach from
--                                         the rail
--       last = true,                      runs after the others
--       inside = id,                      a strip at the top of that step's page instead of a page
--       tab = id,                         a tab on that step's page, if that step has one
--       tabTitle,                         the tab's name, if `title` doesn't fit
--       walk = id,                        an extra page after that step's, while its `walks(plan)` is true
--       walks(plan),                      see `walk` and S.Walk
--       Later(answers),                   gets the answers saved with S.Wait, after the reload
--       Shown(plan),                      called when the page opens. Puts the plan's picks on the screen
--       Restate(plan),                    reads the current state again after something outside setup changed it
--                                         (S.Restate). Returns false if nothing changed
--       now(plan),                        what Finish would replace ("the game's layout"), or nil. Finish then runs
--                                         the step even if you changed nothing
--       owes(plan),                       true if something on the screen still needs Run, though the plan is the same
--       stirred(plan),                    true if the picks changed the screen since the window opened, though the plan
--                                         is the same
--       whole = true,                     Later runs after every other step's
--       atOpen = true,                    Shown also runs when the window opens, whatever page is up
--       Worn(),                           returns the current state, saved when the window opens. nil: nothing to save
--       PutBack(kept, moving) }           restores what Worn returned, when the window closes without Finish. moving:
--                                         Finish switched profile, so restore only the old profile's settings
--   Shy.Setup.Act(plan)        what happens to the profile: "stay", "use" (an existing one) or "fresh". nil if the
--                              pick isn't valid
--   Shy.Setup.Wait(id, answers)   saves a step's answers for its Later, after the reload to a new profile
--   Shy.Setup.Tile(parent, width, glyph, name, onClick, height, icon)   a choice tile, as on the profile page
--   Shy.Setup.TileRows(tiles, width, y, gap) -> height, tiles in a row   lays tiles out so no text is cut
--   Shy.Setup.Row(parent, width, item, get, set)   a checkbox row you can click anywhere: item = { title, desc, say }
--   Shy.Setup.Questions{ ... }            an addon's switches as a step: see "Questions"
--   Shy.Setup.Plan(plan)       fills `plan` (or a new table) with the recommended choices
--   Shy.Setup.Check(plan)      true, or false and why
--   Shy.Setup.Run(plan)        applies the plan. Returns true, or false and why
--   Shy.Setup.Baseline(plan, fresh) / Rebase(id, plan)   remembers every step's picks, to compare with / one step's
--   Shy.Setup.Moved(step, plan)   whether a step's picks changed since Baseline
--   Shy.Setup.Holding()        true while setup or the invitation is open. Reloads wait for it
--   Shy.Setup.Open(at) / Close() / IsOpen()   at: a step's id, Home by default
--   Shy.Setup.Start()          opens setup, or the /shy window at Home if the character is already set up
--   Shy.Setup.Again()          opens setup for a character already set up
--   Shy.Setup.Enter(room)      opens setup at a room of the /shy window
--   Shy.Setup.PageOf(room)     the id of a room's first setup page, or nil
--   Shy.Setup.Back()           goes to Home and keeps your picks
--   Shy.Setup.Fresh()          forgets that this character was set up, and starts again (/shy setup fresh)
--   Shy.Setup.Greet() / Greeting()   opens setup at Home, or the invitation / whether either is up
--   Shy.Setup.Invite() / Invited()   the small welcome window for a character that hasn't started setup, when only
--                              ShyCore is loaded (Shy.Bare) / whether it's up. If your other addons do the same jobs,
--                              their window comes first (Shy.Others.Clear)
--   Shy.Setup.Pending()        true if setup isn't finished and wasn't closed this session
--   Shy.Setup.Follow(plan)     calls every step's Follow
--   Shy.Setup.At()             the open step's id, or nil while closed
--   Shy.Setup.First()          the first page's id: Home
--   Shy.Setup.Relabel()        updates the open page's heading
--   Shy.Setup.Grew()           call when the open page's height changed
--   Shy.Setup.Walk(id)         call after a step's `walks` changed. Adds or removes its extra pages and opens the first
--   Shy.Setup.Show(id)         goes to a step's page
--   Shy.Setup.Done()           whether this character has been set up
--   Shy.Setup.Away()           whether you closed setup this session. It isn't offered again until the next login
--   Shy.Setup.Untouched()      whether only one character has ever used the Global profile
--
--   Shy.Setup.GAME             the game settings (see "Game settings")
--   Shy.Setup.Listed(def)      whether its row shows
--   Shy.Setup.Owned(def)       whether an addon or tweak controls it right now
--   Shy.Setup.Offered()        the settings this client has that nothing else controls
--   Shy.Setup.Is(def)          whether it's on now
--   Shy.Setup.Can(def)         whether an addon can set it here
--   Shy.Setup.Take(def)        turns it on and saves the old value. Returns true if it worked
--   Shy.Setup.Return(def)      restores the old value, or the game's default
--   Shy.Setup.GiveBack(count)  restores every CVar changed here. Returns how many. count: only counts them
--   Shy.Setup.Forget()         forgets that this character was set up, and closes setup for the session
--   Shy.Setup.Unstart()        if setup was never finished, the next login shows the invitation again
--   Shy.Setup.GameList(parent, width, plan)   the list of game settings. Without a plan, each one switches at once
--   Shy.Setup.Picked(key)      whether the open window's plan turns that game setting on. nil while closed
--   Shy.Setup.Live(key, on)    turns a picked game setting on now, or restores it. Closing without Finish restores all
--   Shy.Setup.RepairDock()     fixes saved chat tab positions the game would load wrong. Returns true if it did
--
-- Saved for the account, outside profiles:
--   ShyCoreDB.setup = { untouched, loads, chars = { [character] = {
--                         done (when Finish ran), settled (set up without it), said (the send-off was shown),
--                         left (settings that couldn't be changed), pending (answers saved by S.Wait),
--                         round (the newest recommendations it has seen), started (all its addons load),
--                         guided (setup began with the invitation), start ("game" | "default" | "all"),
--                         coded (the profile made by a friend's code, if that's what set it up) } },
--                       locked = { [cvar] = true } for CVars the game refused,
--                       refused = the last ten blocked actions: { at, addon, what, during } }
--   ShyCoreDB.game  = { [cvar] = the value before it was changed here, ["cvar:index"] = "0" or "1" for a flag }

local Shy = Shy
local B, UI, Theme, P, Skin = Shy.Brand, Shy.UI, Shy.Theme, Shy.Profiles, Shy.Skin
local core = Shy.core
local C = UI.colors
local MEDIA = Shy.MEDIA
local max = math.max

local S = {}
Shy.Setup = S
core.keep.setup, core.keep.game = true, true

S.GLYPH = { star = MEDIA .. "GlyphStar", globe = MEDIA .. "GlyphGlobe", people = MEDIA .. "GlyphPeople", check = MEDIA .. "GlyphCheck" }

local function First() return (UnitName("player")) end

-- The name with the surname, if the character has one.
local function Full()
	local name, surname = UnitName("player")
	if surname and not issecretvalue(surname) and surname ~= "" then
		name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

-- "a", "a and b", "a, b and c".
local function Listed(items)
	if #items < 3 then return table.concat(items, " and ") end
	return table.concat(items, ", ", 1, #items - 1) .. " and " .. items[#items]
end

local function Changes(n)
	return n == 0 and "No changes" or n == 1 and "1 change" or (n .. " changes")
end

-- Joins the first `most` titles, in lower case for use in a sentence, and adds "3 more" if there are others.
local function Named(defs, most)
	local names = {}
	for i, def in ipairs(defs) do
		if i > most then
			names[#names + 1] = (#defs - most) .. " more"
			break
		end
		names[i] = (def.title:gsub("^%u", string.lower))
	end
	return Listed(names)
end

-- Setup records

local function Book()
	local db = ShyCoreDB
	db.setup = db.setup or {}
	db.setup.chars = db.setup.chars or {}
	return db.setup
end

local function Mine()
	local chars, me = Book().chars, P.Character()
	chars[me] = chars[me] or {}
	return chars[me]
end

-- For a player who closes setup before ever finishing it: the next login shows the invitation again.
function S.Unstart()
	if S.Done() then return end
	Mine().guided = nil
	Shy.Unbegin()
end

-- Finds characters that were deleted and made again with the same name. The setup record is saved for the account, so
-- it's still there. A copy of its time is saved for the character (ShyCoreCharDB), and that one goes with the old
-- character. If a login has seen both match (`stamped`) and the copy is now gone, the record is dropped.
local function Stamps()
	ShyCoreCharDB = ShyCoreCharDB or {}
	return ShyCoreCharDB
end
local function Proven()
	local book, me = Book(), P.Character()
	local mine = book.chars[me]
	if not (mine and mine.done) then return end
	local stamps = Stamps()
	if stamps[me] == mine.done then
		mine.stamped = true
	elseif mine.stamped and stamps[me] == nil then
		book.chars[me] = nil
	else
		stamps[me] = mine.done
	end
end

-- True while only one character has ever logged in.
function S.Untouched()
	return Book().untouched == true
end

-- Other characters on a profile, as "First Surname" (first names alone can collide).
local function Others(name)
	local out, me = {}, P.Character()
	for character in pairs(Book().chars) do
		if character ~= me and (ShyCoreDB.uses[character] or P.GLOBAL) == name then
			out[#out + 1] = character:match("^(.-) %- ") or character
		end
	end
	table.sort(out)
	return out
end

-- Game settings
--
-- Fields of an S.GAME entry:
--   want       { cvar = value } to set. off: the values for off, when there's no old value and the game's default is
--              the same as `want`. Without it, "0" or "1"
--   flags      { cvar = index } for a CVar that holds several switches (index as in C_CVar.GetCVarBitfield)
--   is(), take(kept), back(kept)   instead of want, for one that isn't a CVar. kept: ShyCoreDB.game
--   can()      false when the game or an addon it needs doesn't offer it
--   on         true: recommended. false: recommended off. nil: up to the player, never offered later
--   round      the set of recommendations it came with, 1 if not given. Characters set up before that round are offered
--              it on Shy.Recommend's card. Once a round has been released, new entries need the next one, or
--              nobody is offered them
--   offered    true: characters set up before its round are asked on the card, even if it's in S.BROUGHT
--   ask()      recommended only while this is true (you're in a guild). When it changes, the card offers the change
--              once. askOn: the event that can change it
--   owner      an addon's suffix: no row while it's loaded, because it has a switch for this. Or a function: while true,
--              the row is dimmed and `holder` says why
--   via()      returns suffix, key, on value and off value of an addon's setting to switch instead, or nil
--   cover      an addon's suffix: no row while that addon is on, because it replaces what the row changes (S.Covered)
--   start      also on Home (Features.lua), so it isn't on setup's Game page
--   reload     what to say when it needs a reload to show. fail: why it couldn't be set
--
-- Personal choices like mouse speed, field of view and key bindings are left out on purpose. Instant Quest Text is on
-- the immersion page.

local function MeterOffered() return (C_DamageMeter.IsDamageMeterAvailable()) end
local function CooldownsOffered() return (C_CooldownViewer.IsCooldownViewerAvailable()) end
local function SwingOffered()
	local overrides = rawget(_G, "InterfaceOverrides")
	if overrides and overrides.HasSwingTimer then return overrides.HasSwingTimer() == true end
	return true
end
local function PersonalOffered() return not C_GameRules.IsGameRuleActive(Enum.GameRule.PersonalResourceDisplayDisabled) end

-- Returns a function that is true while any of these ShyTweaks tweaks is on. They set the same CVar themselves.
local function Tweaks(...)
	local ids = { ... }
	return function()
		local tweaks = Shy.addons.Tweaks
		if not (tweaks and tweaks.IsTweakOn) then return false end
		for _, id in ipairs(ids) do
			if tweaks:IsTweakOn(id) then return true end
		end
		return false
	end
end

-- Chat windows

-- Returns whether a chat window is in use, and its place in the dock (nil if it isn't docked). The game saves docked
-- tabs that aren't selected as not shown, so those count too.
local function Shown(id)
	local _, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(id)
	docked = tonumber(docked)
	if docked == 0 then docked = nil end
	return (shown or docked) and true or false, docked
end

-- The window the tab menu's New Window would use, or nil if all are taken.
local function FreeWindow()
	for id = C_ChatInfo.GetNumReservedChatWindows() + 1, Constants.ChatFrameConstants.MaxChatWindows do
		if not Shown(id) then return id end
	end
end

-- The order of the docked chat tabs. General must be first.
--
-- The game saves plain positions (1, 2, 3...), but doesn't load them that way. At login it docks the windows by number,
-- and inserts each at its saved position among the tabs docked so far. Some orders come back shuffled. So we save the
-- position each window needs for that to come out right, and save it again each time the game saves the order.
local DOCK = { COMBAT = 2,
	-- The order of the tabs setup makes, by name. New ones go before Combat.
	OURS = { Party = 1, Whispers = 2, Tells = 2, Guild = 3, LFG = 4, LD = 5 } }
S.Dock = DOCK

-- Returns the window ids in the order the game will show them after a reload. A second window saved at position 1
-- counts as 2, because the game raises an error for it and loses the tab.
function DOCK.List()
	local list = { 1 }
	for id = 2, Constants.ChatFrameConstants.MaxChatWindows do
		local _, rank = Shown(id)
		if rank then
			local at = max(rank, 2)
			if at <= #list + 1 then table.insert(list, at, id) else list[#list + 1] = id end
		end
	end
	return list
end

-- Saves an order so the game loads it right. Returns true if anything changed.
function DOCK.Write(list)
	local changed = false
	for i, id in ipairs(list) do
		local rank = 1
		for j = 1, i - 1 do
			if list[j] < id then rank = rank + 1 end
		end
		local _, _, _, _, _, _, _, _, was = GetChatWindowInfo(id)
		if tonumber(was) ~= rank then
			SetChatWindowDocked(id, rank)
			changed = true
		end
	end
	return changed
end

local function Without(list, id)
	for i = #list, 1, -1 do
		if list[i] == id then table.remove(list, i) end
	end
	return list
end

-- Fixes saved positions the game can't load (a second one at 1, or a gap). Must run as the addon loads.
local function RepairDock()
	return DOCK.Write(DOCK.List())
end
S.RepairDock = RepairDock

-- Docks one of setup's tabs: after the ones that come before it in OURS, or else before Combat or the ones that come
-- after it, or else last.
function DOCK.Place(id)
	local list, mine = Without(DOCK.List(), id), DOCK.OURS[(GetChatWindowInfo(id))] or math.huge
	local after, before
	for i = 2, #list do
		local other = list[i]
		local rank = DOCK.OURS[(GetChatWindowInfo(other))]
		if rank and rank <= mine then
			after = i
		elseif not before and (other == DOCK.COMBAT or rank) then
			before = i
		end
	end
	local at = after and after + 1 or before or #list + 1
	table.insert(list, at, id)
	DOCK.Plan(list)
end

-- Saves an order that shows after the reload. The game saves its current tabs again before then, so DOCK.Saved writes
-- this one back, until you drag a tab.
function DOCK.Plan(list)
	DOCK.plan = list
	DOCK.Write(list)
	Shy:Fire("SHY_CHAT_ROW", list)   -- ShyChat orders its tabs by it
end

function DOCK.Undock(id)
	local list = Without(DOCK.List(), id)
	SetChatWindowDocked(id, nil)
	DOCK.Plan(list)
end

-- Returns the list with setup's tabs together in OURS order, Combat after them. They start where the first of them was.
function DOCK.Sorted(list)
	local group, out, at = {}, {}, nil
	for i, id in ipairs(list) do
		local rank = id == DOCK.COMBAT and math.huge or (id ~= 1 and DOCK.OURS[(GetChatWindowInfo(id))])
		if rank then
			group[#group + 1] = { id = id, rank = rank, i = i }
			at = at or #out + 1
		else
			out[#out + 1] = id
		end
	end
	table.sort(group, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.i < b.i
	end)
	for k, g in ipairs(group) do table.insert(out, at + k - 1, g.id) end
	return out
end

function DOCK.InOrder()
	local list = DOCK.List()
	local sorted = DOCK.Sorted(list)
	for i = 1, #list do
		if list[i] ~= sorted[i] then return false end
	end
	return true
end

-- True if the order is still the one older versions made: General, Combat, then only setup's tabs by window number. A
-- moved tab or one of your own makes it false.
function DOCK.AsMade()
	local list = DOCK.List()
	if list[2] ~= DOCK.COMBAT then return false end
	local last = DOCK.COMBAT
	for i = 3, #list do
		local id = list[i]
		if not DOCK.OURS[(GetChatWindowInfo(id))] or id < last then return false end
		last = id
	end
	return true
end

-- Turns an order into text to save ("1 4 5 2"), and back. Kept skips undocked tabs and adds new ones at the end.
function DOCK.Keep(list) return table.concat(list, " ") end
function DOCK.Kept(text)
	local now, out, seen = DOCK.List(), {}, {}
	local docked = {}
	for _, id in ipairs(now) do docked[id] = true end
	for word in tostring(text):gmatch("%d+") do
		local id = tonumber(word)
		if docked[id] and not seen[id] then out[#out + 1], seen[id] = id, true end
	end
	for _, id in ipairs(now) do
		if not seen[id] then out[#out + 1] = id end
	end
	return out
end

-- Runs after the game saves its tabs, and saves the positions again so they load right.
function DOCK.Saved()
	if DOCK.plan then
		DOCK.Write(DOCK.plan)
		return
	end
	local list = {}
	for _, frame in ipairs(FCFDock_GetChatFrames(GENERAL_CHAT_DOCK)) do
		local id = frame:GetID()
		if id <= Constants.ChatFrameConstants.MaxChatWindows then list[#list + 1] = id end
	end
	if list[1] == 1 then DOCK.Write(list) end
end

-- Runs after you drag a tab. Your order replaces the one setup planned.
function DOCK.Dragged()
	DOCK.plan = nil
	DOCK.Saved()
end

-- Clears a free chat window for a new tab: name, default colors, General's font size, no messages and no channels
-- (except `keep`).
local function Blank(id, tab, keep)
	local _, size = GetChatWindowInfo(1)
	SetChatWindowName(id, tab)
	SetChatWindowColor(id, DEFAULT_CHATFRAME_COLOR.r, DEFAULT_CHATFRAME_COLOR.g, DEFAULT_CHATFRAME_COLOR.b)
	SetChatWindowAlpha(id, DEFAULT_CHATFRAME_ALPHA)
	if size > 0 then SetChatWindowSize(id, size) end
	for _, group in ipairs({ GetChatWindowMessages(id) }) do RemoveChatWindowMessages(id, group) end
	local list = { GetChatWindowChannels(id) }
	for i = 1, #list, 2 do
		if list[i] ~= keep then RemoveChatWindowChannel(id, list[i]) end
	end
end

-- Puts a channel in a separate chat tab, and removes it from every other window. This only changes the saved chat settings,
-- not the live dock, so the tab shows after a reload.
-- ShyCoreDB.game[key] holds the window that showed the channel before, or "0" if there was none (with `join`: if you
-- weren't in the channel).
--   join: join the channel too, because the game doesn't by itself. Turning the tab off leaves it if we joined it.
--   stay: never leave the channel, because another addon reads it.
-- Returns is, take and back for an S.GAME entry.
local function ChannelTab(channel, tab, key, join, stay)
	local function Joined() return (GetChannelName(channel)) > 0 end

	-- Returns whether the window shows the channel, and whether it shows nothing else.
	local function Carries(id)
		local has, alone = false, select("#", GetChatWindowMessages(id)) == 0
		local list = { GetChatWindowChannels(id) }
		for i = 1, #list, 2 do
			if list[i] == channel then has = true else alone = false end
		end
		return has, alone
	end

	-- The window that shows only this channel, or nil.
	local function Window()
		for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
			if Shown(id) then
				local has, alone = Carries(id)
				if has and alone then return id end
			end
		end
	end

	local function Is()
		if join and not Joined() then return false end
		local own = Window()
		if not own then return false end
		for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
			if id ~= own and Shown(id) and Carries(id) then return false end
		end
		return true
	end

	local function Take(kept)
		local own, fresh = Window(), false
		if not own then
			own, fresh = FreeWindow(), true
			if not own then return false end
		end
		if kept[key] == nil then
			local was = "0"
			if not join or Joined() then
				if join then was = "1" end
				for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
					if id ~= own and Carries(id) then was = tostring(id) break end
				end
			end
			kept[key] = was
		end
		if join and not Joined() and not JoinPermanentChannel(channel, nil, own, 1) then return false end
		if fresh then
			Blank(own, tab, channel)
			AddChatWindowChannel(own, channel)
			SetChatWindowShown(own, true)
			DOCK.Place(own)
		end
		for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
			if id ~= own and Carries(id) then RemoveChatWindowChannel(id, channel) end
		end
		return Is()
	end

	local function Back(kept)
		local was = kept[key] or "0"
		kept[key] = nil
		local own = Window()
		if own then
			RemoveChatWindowChannel(own, channel)
			SetChatWindowShown(own, false)
			DOCK.Undock(own)
		end
		if was ~= "0" then
			AddChatWindowChannel(tonumber(was) or 1, channel)
		elseif join and not stay then
			LeaveChannelByName(channel)
		end
	end

	return Is, Take, Back
end

-- The game doesn't join LookingForGroup by itself. ShyGroup posts and reads there, so turning off the tab keeps you in
-- the channel. ShyGroup shows the posts itself, so joining doesn't need a tab.
local LFG = { NAME = "LookingForGroup" }
LFG.Is, LFG.Take, LFG.Back = ChannelTab(LFG.NAME, "LFG", "chat:lfg", true, true)
function LFG.Joined() return (GetChannelName(LFG.NAME)) > 0 end
function LFG.Join()
	if not LFG.Joined() then JoinPermanentChannel(LFG.NAME) end
	return LFG.Joined()
end
function LFG.Leave() LeaveChannelByName(LFG.NAME) end
-- The name is short so more tabs fit.
local DefenseIs, DefenseTake, DefenseBack = ChannelTab("LocalDefense", "LD", "chat:defense")

-- Puts some message groups (whispers, guild chat) in a separate chat tab. General keeps showing them too. Like ChannelTab,
-- it changes the saved chat settings, so the tab shows after a reload.
--   general: also turn these groups on in General.
--   also: more groups for the tab to show. They don't count when looking for the tab.
-- Returns a function that finds the tab's window (nil if there is none), and is, take and back for an S.GAME entry.
local function KindTab(tab, groups, general, also)
	local mine, along = {}, {}
	also = also or {}
	for _, group in ipairs(groups) do mine[group] = true end
	for _, group in ipairs(also) do along[group] = true end

	-- Returns whether the window shows any of the groups, and whether it shows nothing else (except `also`). It makes no
	-- table, because the /shy window calls this twice a second.
	local function Walk(has, alone, ...)
		for i = 1, select("#", ...) do
			local kind = (select(i, ...))
			if mine[kind] then has = true elseif not along[kind] then alone = false end
		end
		return has, alone
	end
	local function Carries(id)
		return Walk(false, select("#", GetChatWindowChannels(id)) == 0, GetChatWindowMessages(id))
	end

	local function Window()
		for id = 2, Constants.ChatFrameConstants.MaxChatWindows do
			if Shown(id) then
				local has, alone = Carries(id)
				if has and alone then return id end
			end
		end
	end

	local function Is()
		return Window() ~= nil
	end

	local function Take()
		local own = Window()
		if not own then
			own = FreeWindow()
			if not own then return false end
			Blank(own, tab)
			for _, group in ipairs(groups) do AddChatWindowMessages(own, group) end
			for _, group in ipairs(also) do AddChatWindowMessages(own, group) end
			SetChatWindowShown(own, true)
			DOCK.Place(own)
		end
		if general then
			for _, group in ipairs(groups) do AddChatWindowMessages(1, group) end
		end
		return Is()
	end

	local function Back()
		local own = Window()
		if not own then return end
		for _, group in ipairs(groups) do RemoveChatWindowMessages(own, group) end
		for _, group in ipairs(also) do RemoveChatWindowMessages(own, group) end
		SetChatWindowShown(own, false)
		DOCK.Undock(own)
	end

	return Window, Is, Take, Back
end

-- The Whispers tab. It was named Tells before, and S.CHANGES renames it.
local TellsWindow, TellsIs, TellsTake, TellsBack = KindTab("Whispers", { "WHISPER", "BN_WHISPER" }, true)
S.TellsWindow = TellsWindow
-- Whether the player customized the chat tabs: there's a tab setup didn't make, or the Whispers tab shows other chat.
function S.OwnTabs()
	for id = C_ChatInfo.GetNumReservedChatWindows() + 1, Constants.ChatFrameConstants.MaxChatWindows do
		if Shown(id) then
			local rank = DOCK.OURS[(GetChatWindowInfo(id))]
			if not rank or (rank == DOCK.OURS.Whispers and TellsWindow() ~= id) then return true end
		end
	end
	return false
end
local _, GuildIs, GuildTake, GuildBack = KindTab("Guild", { "GUILD", "OFFICER", "GUILD_ACHIEVEMENT" })
-- The Party tab shows group chat (KINDS), and other messages you need in a group (ALSO). SYSTEM has /roll, ready checks
-- and who joins or leaves. Older tabs don't have ALSO: S.CHANGES adds them, and saves which ones it added in
-- ShyCoreDB.game["chat:party"]. QUIET: the events of ALSO.
local PARTY = { KEY = "chat:party", QUIET = {},
	KINDS = { "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER" },
	ALSO = { "SAY", "YELL", "EMOTE", "LOOT", "SYSTEM", "MONSTER_BOSS_EMOTE", "MONSTER_BOSS_WHISPER", "TARGETICONS" } }
PARTY.Window, PARTY.Is, PARTY.Take, PARTY.Back = KindTab("Party", PARTY.KINDS, false, PARTY.ALSO)

-- True if the Party tab is still the way older versions made it: same name, all of KINDS and none of ALSO.
function PARTY.AsMade()
	local id = PARTY.Window()
	if not id or (GetChatWindowInfo(id)) ~= "Party" then return false end
	local has = {}
	for _, kind in ipairs({ GetChatWindowMessages(id) }) do has[kind] = true end
	for _, kind in ipairs(PARTY.KINDS) do
		if not has[kind] then return false end
	end
	for _, kind in ipairs(PARTY.ALSO) do
		if has[kind] then return false end
	end
	return true
end

-- Returns the ALSO groups missing from the tab. Empty without a tab.
function PARTY.Lacks()
	local id, has, lacks = PARTY.Window(), {}, {}
	if not id then return lacks end
	local function Note(...)
		for i = 1, select("#", ...) do has[(select(i, ...))] = true end
	end
	Note(GetChatWindowMessages(id))
	for _, kind in ipairs(PARTY.ALSO) do
		if not has[kind] then lacks[#lacks + 1] = kind end
	end
	return lacks
end

function PARTY.Widen(kept)
	local id, lacks = PARTY.Window(), PARTY.Lacks()
	for _, kind in ipairs(lacks) do AddChatWindowMessages(id, kind) end
	if #lacks > 0 then kept[PARTY.KEY] = table.concat(lacks, ",") end
	return id ~= nil
end

function PARTY.Narrow(kept)
	local id, gave = PARTY.Window(), kept[PARTY.KEY]
	kept[PARTY.KEY] = nil
	if not (id and gave) then return end
	for kind in gave:gmatch("[^,]+") do RemoveChatWindowMessages(id, kind) end
end

-- S.NoNews: true if a message shouldn't make the Party tab flash. Only group chat should, not loot or /say.
for _, kind in ipairs(PARTY.ALSO) do
	for _, event in ipairs(ChatTypeGroup[kind]) do PARTY.QUIET[event] = true end
end
function S.NoNews(id, event)
	if issecretvalue(event) or type(event) ~= "string" or not PARTY.QUIET[event] then return false end
	return id ~= 1 and id == PARTY.Window()
end

-- Renames the Combat Log tab to Combat, so more tabs fit. ShyCoreDB.game["chat:combat"] holds its old name. Older
-- versions also renamed General to Gen, with the old name in ["chat:gen"]. S.CHANGES undoes that.

local COMBAT = DOCK.COMBAT
local TABS = { GEN = "Gen", COMBAT = "Combat", GEN_KEY = "chat:gen", COMBAT_KEY = "chat:combat" }

function TABS.Is()
	return (GetChatWindowInfo(COMBAT)) == TABS.COMBAT
end

-- True while General is still named Gen.
function TABS.Short()
	return (GetChatWindowInfo(1)) == TABS.GEN
end

-- Renames Gen back to its old name, or the game's name for it. Leaves any other name alone.
function TABS.Whole(kept)
	if not TABS.Short() then return end
	local was = kept[TABS.GEN_KEY]
	SetChatWindowName(1, was ~= nil and was ~= TABS.GEN and was or GENERAL)
end

function TABS.Take(kept)
	if kept[TABS.COMBAT_KEY] == nil then kept[TABS.COMBAT_KEY] = (GetChatWindowInfo(COMBAT)) or COMBAT_LOG end
	SetChatWindowName(COMBAT, TABS.COMBAT)
	return TABS.Is()
end

function TABS.Back(kept)
	TABS.Whole(kept)
	SetChatWindowName(COMBAT, kept[TABS.COMBAT_KEY] or COMBAT_LOG)
	kept[TABS.GEN_KEY], kept[TABS.COMBAT_KEY] = nil, nil
end

-- `desc` is one sentence, then where the game's Options have it in brackets. Fields: see "Game settings" above.
S.GAME = {
	{ key = "cameraFollow", group = "Camera", title = "Camera never follows", on = true,
		desc = "The camera stays where you put it instead of swinging behind you. (Options > Controls > Camera Following Style)",
		want = { cameraSmoothStyle = "0" }, off = { cameraSmoothStyle = "4" } },
	{ key = "headBob", group = "Camera", title = "No head bob", on = true,
		desc = "Your view doesn't bounce as you walk in first person. (Options > Controls > Head Bob)",
		want = { cameraBobbing = "0" } },
	{ key = "waterCamera", group = "Camera", title = "Camera free in water", on = true, round = 6,
		desc = "You can move the camera above and below the water's surface. (Options > Controls > Water Collision, off)",
		want = { cameraWaterCollision = "0" }, off = { cameraWaterCollision = "1" } },
	{ key = "zoomOut", group = "Camera", title = "Zoom out further", on = true, owner = "Tweaks",
		desc = "You can zoom the camera out past the end of its slider. (Options > Controls > Max Camera Distance)",
		want = { cameraDistanceMaxZoomFactor = "2.6" } },
	{ key = "dropTarget", group = "Controls", title = "Click ground to deselect", on = true,
		desc = "Clicking empty ground clears your target. (Options > Controls > Sticky Targeting, off)",
		want = { deselectOnClick = "1" } },
	{ key = "oneBag", group = "Controls", title = "Combined bags", on = true, cover = "Bags",
		desc = "Your bags open as one window. (Options > Controls > Use Combined Inventory Bags)",
		want = { combinedBags = "1" } },
	{ key = "autoLoot", group = "Loot", title = "Auto loot", on = true,
		desc = "You take everything in one click. (Options > Controls > Auto Loot)",
		want = { autoLootDefault = "1" } },
	{ key = "lootAtMouse", group = "Loot", title = "Loot window at cursor",
		desc = "The loot window opens where your cursor is. (Options > Controls > Open Loot Window at Mouse)",
		want = { lootUnderMouse = "1" } },
	{ key = "tutorials", group = "Fewer interruptions", title = "No tutorial pop-ups", on = true,
		desc = "You don't get the game's tutorial tips. (Options > Interface > Tutorials)",
		want = { showTutorials = "0" } },
	{ key = "toasts", group = "Fewer interruptions", title = "No item pop-ups", on = true,
		desc = "Loot, collections and recipes show in chat instead of a banner. (Options > Interface, the three Toasts)",
		want = { enableLootToasts = "0", enableCollectionToasts = "0", enableLearnedRecipeToasts = "0" } },
	{ key = "errorSpeech", group = "Fewer interruptions", title = "No spoken error messages", on = true,
		desc = "Your character stops saying \"Not enough energy\", but the red text stays. (Options > Audio > Error Speech)",
		want = { Sound_EnableErrorSpeech = "0" } },
	{ key = "errorWindow", group = "Fewer interruptions", title = "No error pop-ups", on = true, round = 8,
		desc = "Addon errors wait in /shy errors instead of popping up mid-screen.",
		is = function() return not Shy.Errors.Popup() end,
		take = function() Shy.Errors.SetPopup(false) return true end,
		back = function() Shy.Errors.SetPopup(true) end },
	{ key = "cooldownNumbers", group = "On screen", title = "Cooldown numbers", on = true,
		desc = "Your buttons show the time left on a cooldown. (Options > Action Bars > Show Numbers for Cooldowns)",
		want = { countdownForCooldowns = "1" } },
	{ key = "statusText", group = "On screen", title = "Health and mana numbers", on = true, cover = "Frames",
		desc = "Your health and mana bars show the number and percent. (Options > Interface > Status Text, Both)",
		want = { statusTextDisplay = "BOTH", statusText = "1" }, off = { statusTextDisplay = "NONE", statusText = "0" } },
	{ key = "chatClassColors", group = "On screen", title = "Class colors in chat", on = true, owner = "Chat",
		desc = "Names in chat show in their class color in every channel.",
		want = { chatClassColorOverride = "0" }, off = { chatClassColorOverride = "1" } },
	{ key = "soundInBackground", group = "Sound", title = "Sound in background", on = true,
		desc = "You still hear whispers, queue pops and combat while you're tabbed out. (Options > Audio > Sound in Background)",
		want = { Sound_EnableSoundWhenGameIsInBG = "1" } },
	{ key = "musicLoop", group = "Sound", title = "Loop music", on = true,
		desc = "Zone music plays on without a silence between songs. (Options > Audio > Loop Music)",
		want = { Sound_ZoneMusicNoDelay = "1" } },
	{ key = "lossOfControl", group = "On screen", title = "Loss of control alerts", on = true, round = 2,
		desc = "A banner tells you when you're stunned, silenced or feared, and for how long. (Options > Combat)",
		want = { lossOfControl = "1" } },
	{ key = "raidColors", group = "On screen", title = "Raid frame class colors", round = 2,
		desc = "Raid frames show each player's health in their class color. (Options > Interface > Raid Frames)",
		want = { raidFramesDisplayClassColor = "1" } },
	{ key = "raidAggro", group = "On screen", title = "Aggro on raid frames", on = true, round = 9,
		desc = "Raid frames outline whoever has aggro or is about to pull it. (Options > Interface > Raid Frames > Display Aggro Highlight)",
		want = { raidFramesDisplayAggroHighlight = "1" } },
	{ key = "loadingTips", group = "Fewer interruptions", title = "No loading screen tips", on = true, round = 2,
		desc = "Loading screens show only their art. (Options > Interface > Loading Screen Tips)",
		want = { showLoadingScreenTips = "0" } },
	{ key = "damageMeter", group = "Features", title = "Damage meter", round = 2, can = MeterOffered, start = true,
		desc = "The game's meter shows damage and healing for you and your group. (Options > Advanced Options > Damage Meter)",
		want = { damageMeterEnabled = "1" }, off = { damageMeterEnabled = "0" } },
	{ key = "meterReset", group = "Features", title = "Fresh meter each dungeon", on = true, round = 2, can = MeterOffered,
		desc = "The damage meter starts over as you enter a dungeon or raid. (Options > Advanced Options > Damage Meter)",
		want = { damageMeterResetOnNewInstance = "1" } },
	{ key = "cooldowns", group = "Features", title = "Cooldown manager", round = 2, can = CooldownsOffered, owner = "Dock",
		start = true,
		desc = "Your main cooldowns show in a row under your character. (Options > Advanced Options > Cooldown Manager)",
		want = { cooldownViewerEnabled = "1" }, off = { cooldownViewerEnabled = "0" } },
	{ key = "swingTimer", group = "Features", title = "Swing timer", round = 2, can = SwingOffered, start = true,
		desc = "A bar for each weapon fills while you swing. (Options > Advanced Options > Swing Timer)",
		want = { showSwingTimer = "1" }, off = { showSwingTimer = "0" } },
	{ key = "personalResource", group = "Features", title = "Personal resource display", on = true, round = 2, can = PersonalOffered, owner = "Dock",
		desc = "Your health and power show just under your character, where you look in a fight. (Options > Combat)",
		want = { nameplateShowSelf = "1" }, off = { nameplateShowSelf = "0" } },
	{ key = "enemyPlates", group = "Nameplates", title = "Enemy nameplates", on = true, round = 2,
		owner = Tweaks("npcNames"), holder = "The Restyle NPC names tweak sets this while it's on.",
		desc = "Every enemy near you gets a nameplate with its health, casts and your debuffs. (Options > Nameplates)",
		want = { nameplateShowEnemies = "1" } },
	{ key = "friendPlates", group = "Nameplates", title = "Friendly nameplates", on = true, round = 2,
		owner = Tweaks("classNames"), holder = "The Restyle player names tweak sets this while it's on.",
		desc = "Players on your side get a nameplate too, so a group is easy to read. (Options > Nameplates)",
		want = { nameplateShowFriendlyPlayers = "1" } },
	{ key = "alwaysPlates", group = "Nameplates", title = "Nameplates out of combat", on = true, round = 2,
		owner = Tweaks("npcNames"), holder = "The Restyle NPC names tweak sets this while it's on.",
		desc = "Nameplates show all the time, not only once a fight starts. (Options > Nameplates)",
		want = { nameplateShowAll = "1" } },
	{ key = "plateAggro", group = "Nameplates", title = "Threat colors on nameplates", on = true, round = 9,
		-- ShyPlates has a Threat colors setting too, so switch that one while it draws the nameplates.
		via = function()
			local plates = Shy.addons.Plates
			if plates ~= nil and plates.IsOn ~= nil and plates:IsOn() == true then return "Plates", "threat", true, false end
		end,
		desc = "Enemy bars change color when you lose threat as a tank, or pull it as anyone else. (Options > Nameplates > Aggro Display > Health Bar Color)",
		flags = { nameplateThreatDisplay = Enum.NamePlateThreatDisplay.HealthBarColor } },
	{ key = "stackPlates", group = "Nameplates", title = "Stack nameplates", on = true, round = 2,
		-- The same for ShyPlates' Stacking setting.
		via = function()
			local plates = Shy.addons.Plates
			if plates ~= nil and plates.IsOn ~= nil and plates:IsOn() == true then return "Plates", "stack", "all", "none" end
		end,
		desc = "Nameplates stack instead of piling up, so you can always see each one. (Options > Nameplates)",
		flags = { nameplateStackingTypes = Enum.NamePlateStackType.Enemy } },
	{ key = "npcPlates", group = "Nameplates", title = "Friendly NPC nameplates", on = true, round = 11,
		owner = Tweaks("npcNames"), holder = "The Restyle NPC names tweak sets this while it's on.",
		desc = "Guards, vendors and quest givers get a nameplate with their name. (Options > Nameplates)",
		want = { nameplateShowFriendlyNpcs = "1" } },
	-- Not in the game's Options. ShyPlates' Guild names setting changes the same CVar.
	{ key = "guildNames", group = "Nameplates", title = "Guild names", on = true, round = 13,
		desc = "A player's guild shows under their name.",
		want = { UnitNamePlayerGuild = "1" }, off = { UnitNamePlayerGuild = "0" } },
	{ key = "castNames", group = "Nameplates", title = "Spell names on cast bars", on = true, round = 18, offered = true,
		desc = "An enemy's cast bar says which spell it is. (Options > Nameplates > Cast Bar Information > Spell Name)",
		flags = { nameplateCastBarDisplay = Enum.NamePlateCastBarDisplay.SpellName } },
	{ key = "castIcons", group = "Nameplates", title = "Spell icons on cast bars", on = true, round = 18, offered = true,
		desc = "The spell's icon shows with the cast bar. (Options > Nameplates > Cast Bar Information > Spell Icon)",
		flags = { nameplateCastBarDisplay = Enum.NamePlateCastBarDisplay.SpellIcon } },
	{ key = "castTargets", group = "Nameplates", title = "Cast targets", on = true, round = 18, offered = true,
		-- The same for ShyPlates' Cast target setting.
		via = function()
			local plates = Shy.addons.Plates
			if plates ~= nil and plates.IsOn ~= nil and plates:IsOn() == true then return "Plates", "castTarget", true, false end
		end,
		desc = "You see who an enemy's spell is aimed at. (Options > Nameplates > Cast Bar Information > Spell Target)",
		flags = { nameplateCastBarDisplay = Enum.NamePlateCastBarDisplay.SpellTarget } },
	{ key = "minionPlates", group = "Nameplates", title = "Enemy pet nameplates", round = 2,
		desc = "Pets, totems and other minions of your enemies get nameplates too. (Options > Nameplates)",
		want = { nameplateShowEnemyMinions = "1" } },
	{ key = "chatTabs", group = "Chat", title = "Short combat tab", on = true, round = 4,
		desc = "Your Combat Log tab reads Combat after a reload, so more tabs fit. (Right-click a chat tab > Settings)",
		is = TABS.Is, take = TABS.Take, back = TABS.Back,
		reload = "The Combat tab's name changes after a reload." },
	{ key = "lfgJoin", group = "Chat", title = "Join LookingForGroup", on = true, round = 15,
		can = function() return Shy.addons.Group ~= nil end,
		desc = ("You join LookingForGroup with no tab, so %s can post and read there for you."):format(B.Plain("Group")),
		is = LFG.Joined, take = LFG.Join, back = LFG.Leave },
	{ key = "lfgTab", group = "Chat", title = "LookingForGroup tab", on = false, round = 15,
		desc = "You join LookingForGroup in a new chat tab after a reload. (Right-click a chat tab > Settings)",
		is = LFG.Is, take = LFG.Take, back = LFG.Back,
		reload = "The LookingForGroup tab changes after a reload.", fail = "needs a free chat window. Close one first." },
	{ key = "tellsTab", group = "Chat", title = "Whispers tab", on = true, round = 4,
		desc = "Your whispers get a separate chat tab after a reload, so they never scroll away. (Right-click a chat tab > Settings)",
		is = TellsIs, take = TellsTake, back = TellsBack,
		reload = "The Whispers tab changes after a reload.", fail = "needs a free chat window. Close one first." },
	-- These two are ShyChat settings. ShyChat offers them to older setups, so they need no round.
	{ key = "whisperWindows", group = "Chat", title = "Whisper windows", on = true,
		can = function() return Shy.addons.Chat ~= nil end,
		via = function() return "Chat", "whispers", true, false end,
		desc = "Each person you whisper gets a tab in a whisper window, like a messenger." },
	{ key = "whispersInChat", group = "Chat", title = "Whispers as chat tabs", on = false,
		can = function() return Shy.addons.Chat ~= nil end,
		via = function() return "Chat", "whisperOpen", "chat", "shell" end,
		desc = "A new whisper opens as a tab in your chat instead of a separate window." },
	{ key = "guildTab", group = "Chat", title = "Guild chat tab", on = true, round = 10,
		ask = function() return IsInGuild() end, askOn = "PLAYER_GUILD_UPDATE",
		desc = "Guild and officer chat move to a tab named Guild after a reload. (Right-click a chat tab > Settings)",
		is = GuildIs, take = GuildTake, back = GuildBack,
		reload = "The Guild tab changes after a reload.", fail = "needs a free chat window. Close one first." },
	{ key = "partyTab", group = "Chat", title = "Party chat tab", on = true, round = 15,
		desc = "Your group's chat, loot and rolls move to a tab named Party after a reload. (Right-click a chat tab > Settings)",
		is = PARTY.Is, take = PARTY.Take, back = PARTY.Back,
		reload = "The Party tab changes after a reload.", fail = "needs a free chat window. Close one first." },
	{ key = "defenseTab", group = "Chat", title = "LocalDefense tab", on = false, round = 14,
		desc = "Calls about attacks on the zone's towns move to a tab named LD after a reload. (Right-click a chat tab > Settings)",
		is = DefenseIs, take = DefenseTake, back = DefenseBack,
		reload = "The LocalDefense tab changes after a reload.", fail = "needs a free chat window. Close one first." },
	{ key = "partyBubbles", group = "Chat", title = "Party chat bubbles", on = true, round = 5,
		desc = "Party chat shows in bubbles over heads, as /say does. (Options > Interface > Chat Bubbles > Party Chat)",
		want = { chatBubbles = "1", chatBubblesParty = "1" } },
	{ key = "interactKey", group = "Controls", title = "Interact key", on = true, round = 12,
		desc = "Once you bind it, your Interact key talks to, loots or gathers what's in front of you. (Options > Controls > Enable Interact Key)",
		want = { softTargetInteract = tostring(Enum.SoftTargetEnableFlags.Any) },
		off = { softTargetInteract = tostring(Enum.SoftTargetEnableFlags.Gamepad) } },
	{ key = "cameraThrough", group = "Camera", title = "Camera past small things", on = true, round = 12,
		desc = "The camera slides past trees, posts and lamps instead of zooming in on you.",
		want = { cameraIndirectVisibility = "1", cameraIndirectOffset = "10" } },
	{ key = "farPlates", group = "Nameplates", title = "Nameplates further out", on = true, round = 12,
		desc = "Nameplates show for enemies further away, so you see a pull coming.",
		want = { nameplateMaxDistance = "41" } },
	{ key = "sharpen", group = "Graphics", title = "Sharper picture", on = true, round = 12,
		desc = "Edges and text look crisp at full render scale.",
		want = { ResampleAlwaysSharpen = "1" } },
	{ key = "grass", group = "Graphics", title = "Fuller grass", round = 12,
		desc = "You see thicker grass further out, for a little frame rate.",
		want = { groundEffectDensity = "128", groundEffectDist = "320" } },
	{ key = "weather", group = "Graphics", title = "Heavier weather", round = 12,
		desc = "Rain and snow fall thicker when the zone has them.",
		want = { weatherDensity = "3" } },
}
-- Which groups go in which column, for a list with three columns and one with two.
local COLUMNS = {
	[3] = { { "Camera", "Controls", "Loot", "Chat" }, { "On screen", "Fewer interruptions", "Sound" }, { "Features", "Nameplates", "Graphics" } },
	[2] = { { "Camera", "Controls", "Loot", "Chat", "Features" }, { "On screen", "Fewer interruptions", "Sound", "Nameplates", "Graphics" } },
}
local WIDE = 700   -- a list at least this wide has three columns

-- The game settings that Home's Recommended and Everything turn on, even if the Game page's switch is off.
S.BROUGHT = { "cameraFollow", "dropTarget", "autoLoot", "guildNames", "castNames", "castIcons", "castTargets" }

-- One-time fixes for things older versions set up. They have no row in the list. Shy.Recommend's card offers each once,
-- by its round. Fields are the same as in S.GAME, plus:
--   made()     true if the player hasn't changed the thing since. Finish then makes the fix without asking.
local WHISPERS = { OLD = "Tells", NEW = "Whispers" }
function WHISPERS.Named(name)
	local id = TellsWindow()
	if id then SetChatWindowName(id, name) end
	return id ~= nil
end
S.CHANGES = {
	{ key = "whispersName", round = 14, title = "Tells tab renamed Whispers",
		can = function() return TellsWindow() ~= nil end,
		is = function()
			local id = TellsWindow()
			return not id or (GetChatWindowInfo(id)) ~= WHISPERS.OLD
		end,
		take = function() return WHISPERS.Named(WHISPERS.NEW) end,
		back = function() WHISPERS.Named(WHISPERS.OLD) end,
		made = function() return true end,   -- is() already leaves out a tab with another name
		reload = "The Whispers tab's name changes after a reload." },
	{ key = "tabOrder", round = 16, title = "Chat tabs in order, Combat after them",
		can = function() return (select(2, Shown(COMBAT))) ~= nil end,
		is = DOCK.InOrder,
		made = DOCK.AsMade,
		take = function(kept)
			local list = DOCK.List()
			if kept["chat:order"] == nil then kept["chat:order"] = DOCK.Keep(list) end
			DOCK.Plan(DOCK.Sorted(list))
			return true
		end,
		back = function(kept)
			local was = kept["chat:order"]
			kept["chat:order"] = nil
			if was then DOCK.Plan(DOCK.Kept(was)) end
		end,
		reload = "The tabs move after a reload." },
	{ key = "generalName", round = 17, title = "Gen tab renamed General",
		is = function() return not TABS.Short() end,
		made = function() return true end,   -- the same here
		take = function(kept)
			TABS.Whole(kept)
			return not TABS.Short()
		end,
		back = function() SetChatWindowName(1, TABS.GEN) end,
		reload = "The General tab's name changes after a reload." },
	{ key = "partyKinds", round = 17, title = "Party tab shows say, loot and rolls",
		can = function() return PARTY.Window() ~= nil end,
		is = function() return #PARTY.Lacks() == 0 end,
		take = PARTY.Widen, back = PARTY.Narrow, made = PARTY.AsMade,
		reload = "The Party tab changes after a reload." },
}

-- The newest round of recommendations.
local ROUND = 1
for _, def in ipairs(S.GAME) do ROUND = max(ROUND, def.round or 1) end
for _, def in ipairs(S.CHANGES) do ROUND = max(ROUND, def.round or 1) end

-- CVars are text, so "0" and "0.000000" must count as the same.
local function Same(a, b)
	if a == b then return true end
	local x, y = tonumber(a), tonumber(b)
	return x ~= nil and x == y
end

-- Whether an addon can set a CVar. Ones the game refused before are in ShyCoreDB.setup.locked.
local function Settable(setting)
	local value, _, _, _, locked, _, readOnly = C_CVar.GetCVarInfo(setting)
	return value ~= nil and not locked and not readOnly and not (Book().locked and Book().locked[setting])
end

local NONE = {}

function S.Can(def)
	for setting in pairs(def.want or NONE) do
		if not Settable(setting) then return false end
	end
	for setting in pairs(def.flags or NONE) do
		if not Settable(setting) then return false end
	end
	return not def.can or def.can() and true or false
end

-- Whether it's recommended on right now.
function S.Recommended(def)
	if def.ask then return def.ask() == true end
	return def.on == true
end

local function Owned(def)
	if type(def.owner) == "function" then return def.owner() end
	return def.owner ~= nil and Shy.addons[def.owner] ~= nil
end

-- plan: only used to tell which addons will be on. nil: the open window's plan, or what's on now.
function S.Offered(plan)
	local offered = {}
	for _, def in ipairs(S.GAME) do
		if not Owned(def) and not S.Covered(def, plan) and S.Can(def) then offered[#offered + 1] = def end
	end
	return offered
end

-- Whether it has a row in the list. One with an `owner` function keeps its row, dimmed while the function is true.
function S.Listed(def, plan)
	return S.Can(def) and not S.Covered(def, plan) and (type(def.owner) == "function" or not Owned(def))
end

function S.Owned(def)
	return Owned(def) == true
end

-- Switches a game setting right away. Prints why if it can't, and offers a reload if it needs one. Not in combat, where
-- the game refuses most of them. Returns true if it worked.
function S.Switch(def, on)
	if InCombatLockdown() then
		Shy.core:Print("you can't change game settings in a fight.")
		return false
	end
	if on then S.Take(def) else S.Return(def) end
	if S.Is(def) ~= on then
		Shy.core:Print("\"" .. def.title .. "\" " .. (def.fail or "is locked. The game won't let addons change it."))
		return false
	end
	if def.reload then Shy.Reload(def.reload) end
	return true
end


-- The rows to list. Setup (plan) leaves out the ones Home has, and /shy's Game room lists them all.
local function Rows(plan)
	local rows = {}
	for _, def in ipairs(S.GAME) do
		if S.Listed(def, plan) and not (plan and def.start) then rows[#rows + 1] = def end
	end
	return rows
end

-- The addon setting to switch instead (def.via): its Shy.Settings entry, suffix, key, on value and off value. nil if
-- there is none.
local function Via(def)
	if not def.via then return nil end
	local suffix, key, on, off = def.via()
	local m = suffix and Shy.Settings and Shy.Settings.Entry and Shy.Settings.Entry(suffix, key)
	if not m then return nil end
	return m, suffix, key, on, off
end

function S.Is(def)
	local m, _, _, _, off = Via(def)
	if m then return Shy.Settings.Get(m) ~= off end
	if def.is then return def.is() end
	for setting, value in pairs(def.want or NONE) do
		if not Same(C_CVar.GetCVar(setting), value) then return false end
	end
	for setting, index in pairs(def.flags or NONE) do
		if not C_CVar.GetCVarBitfield(setting, index) then return false end
	end
	return true
end

local function Kept()
	ShyCoreDB.game = ShyCoreDB.game or {}
	return ShyCoreDB.game
end

-- Remembers that the game refused a CVar, so it's never tried or offered again.
local function Lock(setting)
	local book = Book()
	book.locked = book.locked or {}
	book.locked[setting] = true
end

-- SetCVar fails without an error for CVars addons may not set, so check that it worked. Returns true if it did.
local function Write(setting, value)
	C_CVar.SetCVar(setting, value)
	if Same(C_CVar.GetCVar(setting), value) then return true end
	-- Some of the game's options are the opposite of their CVar (Sticky Targeting). The options window answers
	-- CVAR_UPDATE for those by writing the opposite back, so they have to be set through it.
	local option = Settings.GetSetting(setting)
	if option and option.valueTransformer then
		Settings.SetValue(setting, option:TransformValue(Same(value, "1")), true)
		if Same(C_CVar.GetCVar(setting), value) then return true end
	end
	Lock(setting)
	return false
end

-- The same for one switch in a CVar that holds several.
local function Flag(setting, index, on)
	if Shy.SetFlags(setting, { [index] = on }) then return true end
	Lock(setting)
	return false
end

function S.Take(def)
	local m, suffix, key, on, off = Via(def)
	if m then
		-- If it has another value that counts as on, keep that one.
		if Shy.Settings.Get(m) == off then Shy.Settings.Change(suffix, key, on) end
		return true
	end
	if def.take then return def.take(Kept()) end
	local kept, took = Kept(), true
	for setting, value in pairs(def.want or NONE) do
		local now = C_CVar.GetCVar(setting)
		if not Same(now, value) then
			if Write(setting, value) then
				if kept[setting] == nil then kept[setting] = now end
			else
				took = false
			end
		end
	end
	for setting, index in pairs(def.flags or NONE) do
		if not C_CVar.GetCVarBitfield(setting, index) then
			if Flag(setting, index, true) then
				local key = setting .. ":" .. index
				if kept[key] == nil then kept[key] = "0" end
			else
				took = false
			end
		end
	end
	return took
end

-- Restores the saved value. If that wouldn't change anything, tries the CVar's default, then `off`, then the opposite,
-- because unticking must always do something. Flags just go off.
function S.Return(def)
	local m, suffix, key, _, off = Via(def)
	if m then
		Shy.Settings.Change(suffix, key, off)
		return
	end
	local kept = Kept()
	if def.back then
		def.back(kept)
		return
	end
	for setting, value in pairs(def.want or NONE) do
		local was = kept[setting]
		if was == nil or Same(was, value) then was = C_CVar.GetCVarDefault(setting) end
		if was == nil or Same(was, value) then was = def.off and def.off[setting] or (Same(value, "1") and "0" or "1") end
		kept[setting] = nil
		Write(setting, was)
	end
	for setting, index in pairs(def.flags or NONE) do
		kept[setting .. ":" .. index] = nil
		Flag(setting, index, false)
	end
end

-- CVars that older versions set and the list no longer has, with the value they set. S.Retire restores the old value if
-- there's one saved and the CVar hasn't changed since.
S.RETIRED = { worldPreloadNonCritical = "0" }

function S.Retire()
	local kept = Kept()
	for setting, set in pairs(S.RETIRED) do
		local was = kept[setting]
		if was ~= nil then
			if Same(C_CVar.GetCVar(setting), set) then C_CVar.SetCVar(setting, was) end
			-- If the game refused it (in combat), keep the old value so the next login tries again.
			if not Same(C_CVar.GetCVar(setting), set) then kept[setting] = nil end
		end
	end
end

-- Restores every CVar changed here, for Shy.Leave. Chat tabs stay, because they work without the addons. Returns how
-- many. count: only counts them.
function S.GiveBack(count)
	local kept, n = Kept(), 0
	for key, was in pairs(kept) do
		local setting, index = tostring(key):match("^(.-):(%d+)$")
		local flag = setting ~= nil and C_CVar.GetCVar(setting) ~= nil
		if flag or (type(was) == "string" and C_CVar.GetCVar(key) ~= nil) then
			n = n + 1
			if not count then
				if flag then C_CVar.SetCVarBitfield(setting, tonumber(index), was == "1") else C_CVar.SetCVar(key, was) end
				kept[key] = nil
			end
		end
	end
	return n
end

-- Game settings changed while the setup window is open: turned on (took) and turned off (dropped). Closing without
-- Finish puts them back.
local took = {}
local dropped = {}

local function Entry(key)
	for _, entry in ipairs(S.GAME) do
		if entry.key == key then return entry end
	end
end

-- Switches a game setting right away for a row ticked or unticked in the setup window. Returns true if it changed.
function S.Try(key, on)
	if InCombatLockdown() then return false end
	-- Ones that need a reload wait for Finish.
	local entry = Entry(key)
	if not entry or entry.reload then return false end
	if on then
		local def = dropped[key]
		if def then
			dropped[key] = nil
			S.Take(def)
			return true
		end
		return S.Live(key, true)
	end
	if S.Live(key, false) then return true end
	if dropped[key] or not S.Is(entry) then return false end
	dropped[key] = entry
	S.Return(entry)
	return true
end

-- Undoes what S.Try did for a row.
function S.Undo(key)
	S.Live(key, false)
	local def = dropped[key]
	if def then
		dropped[key] = nil
		S.Take(def)
	end
end

-- on: turns it on if the plan picks it and it's off. Off: restores it, but only if this turned it on. Returns true if
-- it changed.
function S.Live(key, on)
	local def = took[key]
	if not on then
		if not def then return false end
		took[key] = nil
		S.Return(def)
		return true
	end
	if def or not S.Picked(key) then return false end
	for _, entry in ipairs(S.GAME) do
		if entry.key == key then
			if S.Is(entry) or not S.Take(entry) then return false end
			took[key] = entry
			return true
		end
	end
	return false
end

-- Steps

local steps = {}

-- owner: the addon that registered it. If you turn that addon off on Home, its pages go right away (Unoffered).
function S.Step(def)
	def.owner = def.owner or Shy.AddonOf(2)
	for i, step in ipairs(steps) do
		if step.id == def.id then table.remove(steps, i) break end
	end
	steps[#steps + 1] = def
	table.sort(steps, function(a, b) return a.order < b.order end)
	return def
end

-- Each step's picks as they were when the window opened (S.Baseline): { copy } by id. Finish compares with them to
-- skip steps that didn't change.
local was = {}

-- Compares two values. Tables by their contents.
local function Alike(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not Alike(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- Remembers every step's picks to compare with later. fresh: forget the old ones first. Otherwise it only adds steps
-- that have none yet.
function S.Baseline(plan, fresh)
	if fresh then wipe(was) end
	for _, step in ipairs(steps) do
		if not was[step.id] then
			was[step.id] = { copy = plan[step.id] ~= nil and Shy.CopyTable(plan[step.id]) or nil }
		end
	end
end

-- Remembers one step's picks again. Does nothing if S.Baseline hasn't run yet.
function S.Rebase(id, plan)
	was[id] = nil
	if next(was) ~= nil then S.Baseline(plan) end
end

-- Whether a step's picks changed since S.Baseline. A step it didn't see counts as changed.
function S.Moved(step, plan)
	local base = was[step.id]
	if not base then return true end
	return not Alike(base.copy, plan[step.id])
end

-- Whether Finish has to run a step. all: run every step (a first setup, or a new profile). Otherwise a step with a page
-- runs only if its picks changed or its now, owes or stirred says so. A step without a page always runs.
local function Due(step, plan, all)
	if all or not step.Build or S.Moved(step, plan) then return true end
	for _, name in ipairs({ "now", "owes", "stirred" }) do
		local ask = step[name]
		if type(ask) == "function" then
			local ok, said = pcall(ask, plan)
			if ok and said then return true end
		end
	end
	return false
end

-- [plan] = { [step] = true }: the steps that have filled in the plan. Steps of an addon loaded later do it then.
S.planned = setmetatable({}, { __mode = "k" })
-- A step whose Plan fails is removed, so the window still opens with the others.
function S.Plan(plan)
	plan = plan or {}
	plan.act = nil   -- left from an earlier Finish
	local failed
	local by = {}
	S.planned[plan] = by
	for _, step in ipairs(steps) do
		by[step] = true
		if step.Plan then
			local ok, err = pcall(step.Plan, plan)
			if not ok then
				failed = failed or {}
				failed[step] = true
				geterrorhandler()(err)
			end
		end
	end
	for i = #steps, 1, -1 do
		if failed and failed[steps[i]] then table.remove(steps, i) end
	end
	return plan
end

function S.Follow(plan)
	for _, step in ipairs(steps) do
		if step.Follow then
			local ok, err = pcall(step.Follow, plan)
			if not ok then geterrorhandler()(err) end
		end
	end
end

function S.Check(plan)
	if InCombatLockdown() then return false, "You're in combat. Run setup after the fight." end
	for _, step in ipairs(steps) do
		if step.Check then
			local ok, why = step.Check(plan)
			if not ok then return false, why end
		end
	end
	return true
end

-- Go by the record only, never by what's on the screen. The game saves Edit Mode layouts even when a crash loses our
-- saved variables.
function S.Done()
	local mine = Mine()
	return mine.done ~= nil or mine.settled == true
end

-- The start this character picked on Home ("game", "default" or "all"), or nil before setup.
function S.Preset()
	local mine = Mine()
	return mine.start
end
-- Saves the start. `sure` tells Core.lua's Carried.Own it was really picked, not guessed.
function S.Chose(start)
	local mine = Mine()
	mine.start, mine.sure = start, true
end
-- This character's saved record. Features.lua stores fields in it too.
function S.Record() return Mine() end

-- Runs when setup is over, after its reload if it had one. Shows the send-off window the first time. Returns true if
-- it's up, for Shy.Queue.
local function Tell()
	local mine = Mine()
	if mine.said then
		if mine.left then
			core:Print("these stayed as they were. Only the game's Options window can change them: " .. mine.left .. ".")
			mine.left = nil
		end
		return false
	end
	mine.said = true
	if Shy.Recommend then Shy.Recommend.Fresh() end
	core:Print(First() .. " is set up. Change anything later with /shy.")
	if mine.left then
		core:Print("these stayed as they were. Only the game's Options window can change them: " .. mine.left .. ".")
		mine.left = nil
	end
	S.SendOff()
	return S.Sent()
end
local function Told()
	Shy.Queue.Ask("sendoff", 10, Tell, function() return S.Sent() end)
end

-- The game's "Interface action failed because of an AddOn" doesn't say what failed. For bug reports, the last ten
-- blocked actions of Shy addons are saved in ShyCoreDB.setup.refused.
local running
local refusals = CreateFrame("Frame")
refusals:RegisterEvent("ADDON_ACTION_BLOCKED")
refusals:RegisterEvent("ADDON_ACTION_FORBIDDEN")
refusals:SetScript("OnEvent", function(_, event, addon, what)
	if not ShyCoreDB or type(addon) ~= "string" or issecretvalue(addon) or not addon:find("^Shy") then return end
	local book = Book()
	book.refused = book.refused or {}
	table.insert(book.refused, 1, { at = time(), addon = addon, what = tostring(what), during = running })
	book.refused[11] = nil
end)

-- With pcall, so a failing step doesn't stop the others or the reload.
local function RunStep(step, plan)
	running = step.id
	local ok, result = pcall(step.Run, plan)
	running = nil
	if not ok then geterrorhandler()(result) end
	return ok and result
end

local DONE = "Setup complete. Reload to apply it."

-- Applies the plan, then asks for one reload if any step needs it. The `last` steps run after the others.
-- held: the caller reloads and closes the window itself (the Finish button). The third result then says whether it
-- needs a reload.
function S.Run(plan, held)
	local ok, why = S.Check(plan)
	if not ok then return false, why end
	-- Must be read before the record below says done.
	local all = not S.Done() or S.Act(plan) ~= "stay"
	local mine = Mine()
	if not S.Done() then mine.said = nil end
	local seen = mine.round or (mine.done and 1 or 0)
	mine.done, mine.left = time(), nil
	mine.carried = true   -- tells Core.lua not to turn all addons on, as it does for setups from older versions
	Stamps()[P.Character()] = mine.done
	mine.round = ROUND
	if plan.start then S.Chose(plan.start) end
	Shy:Fire("SHY_SETUP_SAVED", plan)
	plan.act = nil
	local reload = false
	if held then Shy.HoldReload(true) end
	local due = {}
	for _, step in ipairs(steps) do due[step] = step.Run ~= nil and not S.Unoffered(step) and Due(step, plan, all) end
	wipe(was)
	for _, step in ipairs(steps) do
		if not step.last and due[step] and RunStep(step, plan) then reload = true end
	end
	-- Make the one-time fixes now. The card won't offer them, because the round counts as seen.
	for _, def in ipairs(S.CHANGES) do
		if (def.round or 1) > seen and def.made and def.made() and S.Can(def) and not S.Is(def) and S.Take(def)
			and def.reload then reload = true end
	end
	if not held then S.Close() end
	for _, step in ipairs(steps) do
		if step.last and due[step] and RunStep(step, plan) then reload = true end
	end
	if held then
		-- Include reloads that were waiting for setup to close.
		reload = Shy.HoldReload(false) or reload or Shy.ReloadOwed()
		if not reload then Told() end
		return true, nil, reload
	end
	if reload or Shy.ReloadOwed() then Shy.Reload(DONE) else Told() end
	return true
end

-- The profile step

-- Returns act ("stay", "use" or "fresh"), profile name, why it can't (act is nil then), and the new profile's kind.
local function Target(plan)
	local pick, current, me = plan.profile, P.Current(), P.Character()
	if pick.choice == "global" then
		return current == P.GLOBAL and "stay" or "use", P.GLOBAL
	elseif pick.choice == "other" then
		if not pick.other then return nil, nil, "Pick the profile to use." end
		return current == pick.other and "stay" or "use", pick.other
	elseif pick.choice == "new" then
		local name, why = P.Free(pick.name)
		if not name then
			return nil, nil, why == "empty" and "Enter a name for the new profile." or ("There is already a profile called " .. strtrim(pick.name) .. ".")
		end
		return "fresh", name, nil, "custom"
	end
	return "fresh", me, nil, "character"
end

-- After the profile step has run, plan.act has the answer. Target would say "stay" by then.
function S.Act(plan)
	return plan.act or (Target(plan))
end

-- Every step, in order.
function S.Steps()
	return steps
end

local function OtherProfiles()
	local items = {}
	for _, entry in ipairs(P.List()) do
		if entry.kind ~= "global" and not entry.new then
			items[#items + 1] = { value = entry.name, text = P.Label(entry) .. (entry.current and "  (in use)" or "") }
		end
	end
	return items
end

local TILE_H, GAP = 76, 8

-- Makes a tile to pick: a picture, a name, a sentence (b.say), a second one as a warning (b.note) and a short word on
-- the right (b.tag). The caller sets say and note.
--   glyph   one of S.GLYPH. Or change b.glyph yourself
--   icon    true: a game icon instead of a glyph. Set it with b:SetIcon(texture)
--   tall    a tall card with the picture on top, and a line for the role: b:SetKind(atlas, words). b:Fit() returns the
--           height it needs
--   b:Paint(on, tag, off, tagColor)   on: picked. tag: true shows the text b.tag already has ("in use" at first), a
--                                     string shows that. off: can't be picked
-- CARD: IN to CHIP are for tall cards. For the others, TEXT and RIGHT are the text's side margins, SAY is how far down
-- the sentence starts, and LEAST is the smallest height.
local CARD = { IN = 12, WELL = 52, CHIP = 16, TEXT = 58, RIGHT = 8, SAY = 28, LEAST = 56 }
local function Tile(parent, width, glyph, name, onClick, height, icon, tall)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, height or TILE_H)
	UI.Skin(b)
	b.glow = b:CreateTexture(nil, "BORDER", nil, -1)
	b.glow:SetTexture(Skin.GLOW)
	b.glow:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
	b.glow:SetPoint("TOPLEFT", -3, 3)
	b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	UI.Tint(b.glow, C.hot, 0.6)
	b.well = CreateFrame("Frame", nil, b)
	b.well:SetSize(tall and CARD.WELL or 40, tall and CARD.WELL or 40)
	b.well:SetPoint("TOPLEFT", tall and CARD.IN or 8, -(tall and CARD.IN or 8))
	if icon then
		b.icon = b.well:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.slot = Shy.Slot.New(b.well, { icon = b.icon, hover = false })
	else
		UI.Skin(b.well, C.bg, C.border)
		b.glyph = b.well:CreateTexture(nil, "ARTWORK")
		UI.Mipped(b.glyph, glyph)
		b.glyph:SetSize(24, 24)
		b.glyph:SetPoint("CENTER")
	end
	b.name = UI.Text(b, name, UI.TYPE.card, true)
	b.name:SetPoint("TOPLEFT", 58, -8)
	b.tag = UI.Text(b, "in use", UI.TYPE.small, true, C.good)
	b.tag:SetPoint("TOPRIGHT", -8, -10)
	b.say = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOPLEFT", 58, -28)
	b.say:SetWidth(width - 66)
	b.say:SetWordWrap(true)
	b.note = UI.Text(b, "", UI.TYPE.note, false, C.alert)
	b.note:SetPoint("TOPLEFT", b.say, "BOTTOMLEFT", 0, -3)
	b.note:SetWidth(width - 66)
	b.note:SetWordWrap(true)
	b.tall = tall
	if tall then
		local x = CARD.IN
		-- A tint from the top when it's picked.
		b.wash = b:CreateTexture(nil, "BACKGROUND", nil, 2)
		b.wash:SetPoint("TOPLEFT", 1, -1)
		b.wash:SetPoint("TOPRIGHT", -1, -1)
		b.wash:SetHeight(90)
		b.wash:SetColorTexture(1, 1, 1, 1)
		b.wash:SetGradient("VERTICAL", CreateColor(C.hot[1], C.hot[2], C.hot[3], 0), CreateColor(C.hot[1], C.hot[2], C.hot[3], 0.16))
		b.wash:Hide()
		b.chip = CreateFrame("Frame", nil, b)
		b.chip:SetHeight(CARD.CHIP)
		b.chip:SetPoint("TOPRIGHT", -10, -10)
		UI.Skin(b.chip, C.bg, C.border)
		b.tag:SetParent(b.chip)
		b.tag:ClearAllPoints()
		b.tag:SetPoint("CENTER", 0, 0)
		b.name:ClearAllPoints()
		b.name:SetPoint("TOPLEFT", x, -(CARD.IN + CARD.WELL + 10))
		b.kindGlyph = b:CreateTexture(nil, "ARTWORK")
		b.kindGlyph:SetSize(14, 14)
		b.kindGlyph:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -5)
		b.kind = UI.Text(b, "", UI.TYPE.note, false, C.dim)
		b.kind:SetPoint("LEFT", b.kindGlyph, "RIGHT", 4, 0)
		b.say:ClearAllPoints()
		b.say:SetPoint("TOPLEFT", b.kindGlyph, "BOTTOMLEFT", 0, -8)
		b.say:SetWidth(width - 2 * x)
		UI.Ink(b.say, C.text)
		b.mark = b:CreateTexture(nil, "ARTWORK")
		UI.Mipped(b.mark, Shy.MEDIA .. "GlyphAlert")
		b.mark:SetSize(11, 11)
		b.mark:SetPoint("TOPLEFT", b.say, "BOTTOMLEFT", 0, -8)
		UI.Tint(b.mark, C.alert)
		b.note:ClearAllPoints()
		b.note:SetPoint("TOPLEFT", b.mark, "TOPRIGHT", 5, 1)
		b.note:SetWidth(width - 2 * x - 16)
		function b:SetKind(atlas, words)
			self.kind:SetText(words or "")
			self.kindGlyph:SetShown(atlas ~= nil)
			if atlas then self.kindGlyph:SetAtlas(atlas, false) end
		end
		function b:Fit()
			local note = self.note:GetText() or ""
			self.mark:SetShown(note ~= "")
			local h = CARD.IN + CARD.WELL + 10 + 18 + 5 + 14 + 8 + math.ceil(self.say:GetStringHeight())
			if note ~= "" then h = h + 8 + math.ceil(self.note:GetStringHeight()) end
			return h + CARD.IN + 2
		end
	else
		-- For S.TileRows. Needs returns the width that fits the name. Wide sets a width and returns the height it needs.
		function b:Needs()
			return CARD.TEXT + math.ceil(self.name:GetUnboundedStringWidth()) + CARD.RIGHT
		end
		function b:Wide(wide)
			self:SetWidth(wide)
			self.say:SetWidth(wide - CARD.TEXT - CARD.RIGHT)
			self.note:SetWidth(wide - CARD.TEXT - CARD.RIGHT)
			local h = CARD.SAY + math.ceil(self.say:GetStringHeight())
			local note = self.note:GetText() or ""
			if note ~= "" then h = h + 3 + math.ceil(self.note:GetStringHeight()) end
			return math.max(CARD.LEAST, h + CARD.RIGHT)
		end
	end

	-- Only for tiles made with `icon`. nil shows an empty slot.
	function b:SetIcon(texture)
		self.icon:SetTexture(texture)
		self.slot:Empty(texture == nil)
	end

	function b:Paint(on, tag, off, tagColor)
		self.on, self.dimmed = on, off
		self:SetAlpha(off and 0.45 or 1)
		self.tag:SetShown(tag and true or false)
		if type(tag) == "string" then
			self.tag:SetText(self.tall and (tag:gsub("^%l", string.upper)) or tag)
			UI.Ink(self.tag, tagColor or C.dim)
		end
		if self.tall then
			-- Only set the text's width if it's too long. A set width can cut off text that just fits.
			local room = self:GetWidth() - 2 * CARD.IN - CARD.WELL - 8
			self.tag:SetWidth(0)
			self.tag:SetWordWrap(false)
			local word = math.ceil(self.tag:GetStringWidth())
			local chip = math.min(word + 14, room)
			if word + 14 > room then self.tag:SetWidth(chip - 12) end
			self.chip:SetShown(tag and true or false)
			self.chip:SetWidth(chip)
			UI.SetBorder(self.chip, tagColor or C.border)
			self.wash:SetShown(on and true or false)
		end
		UI.SetFill(self, on and C.row or C.bg)
		UI.SetBorder(self, (on or self.hover) and C.hot or C.border)
		if self.glyph then
			UI.SetBorder(self.well, on and C.hot or C.border)
			UI.Tint(self.glyph, on and Theme.light or C.dim)
		end
		UI.Ink(self.name, on and (self.tall and C.hot or C.head) or C.text)
		self.glow:SetShown(on and true or false)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick()
	end)
	b:SetScript("OnEnter", function(self)
		self.hover = true
		UI.SetBorder(self, C.hot)
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		UI.SetBorder(self, self.on and C.hot or C.border)
	end)
	return b
end
S.Tile = Tile

-- Lays out tiles (not tall ones) starting `y` down, in as few rows as fit their names. All get the height the longest
-- sentence needs. Returns the total height and how many are in a row.
function S.TileRows(tiles, width, y, gap)
	local n, need = #tiles, 0
	gap = gap or GAP
	for _, tile in ipairs(tiles) do need = math.max(need, tile:Needs()) end
	local across = 1
	for rows = 1, n do
		across = math.ceil(n / rows)
		if (width - (across - 1) * gap) / across >= need then break end
	end
	local each = (width - (across - 1) * gap) / across
	local tall = 0
	for _, tile in ipairs(tiles) do tall = math.max(tall, tile:Wide(each)) end
	for i, tile in ipairs(tiles) do
		tile:SetHeight(tall)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", ((i - 1) % across) * (each + gap), -(y + math.floor((i - 1) / across) * (tall + gap)))
	end
	local rows = math.ceil(n / across)
	return rows * tall + (rows - 1) * gap, across
end

local function ProfilePage(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 2 * TILE_H + GAP)
	local half = (width - GAP) / 2

	local tiles, others, name = {}, nil, nil
	local function Paint()
		local choice, current = plan.profile.choice, P.Current()
		tiles.default:Paint(choice == "default")
		tiles.global:Paint(choice == "global", current == P.GLOBAL)
		tiles.other:Paint(choice == "other", current ~= P.GLOBAL, f.none)
		tiles.new:Paint(choice == "new")
	end
	local function Choose(choice)
		return function()
			plan.profile.choice = choice
			Paint()
		end
	end
	tiles.default = Tile(f, half, S.GLYPH.star, "Default setup", Choose("default"))
	tiles.default:SetPoint("TOPLEFT", 0, 0)
	tiles.global = Tile(f, half, S.GLYPH.globe, "Global", Choose("global"))
	tiles.global:SetPoint("TOPLEFT", half + GAP, 0)
	tiles.other = Tile(f, half, S.GLYPH.people, "Another profile", Choose("other"))
	tiles.other:SetPoint("TOPLEFT", 0, -TILE_H - GAP)
	tiles.new = Tile(f, half, Skin.GLYPH.plus, "A new profile", Choose("new"))
	tiles.new:SetPoint("TOPLEFT", half + GAP, -TILE_H - GAP)

	-- No label: the tile's name is the label.
	others = UI.Dropdown(tiles.other, "", {}, function() return plan.profile.other end, function(v)
		plan.profile.other, plan.profile.choice = v, "other"
		Paint()
	end, { width = half - 66 - 4, desc = "Use a profile another character has, or one you named. A change on one character shows on all of them." })
	others:SetPoint("TOPLEFT", 58, -8)

	name = UI.Input(tiles.new, nil, function() return plan.profile.name end, function(v)
		plan.profile.name, plan.profile.choice = v, "new"
		Paint()
	end, { width = half - 66 - 4, maxLetters = 24, live = true, placeholder = function() return "Name" end,
		desc = "Give it a name. It starts on default settings, and your other characters can pick it too." })
	name:SetPoint("TOPLEFT", 58, -28)
	name.box:HookScript("OnEditFocusGained", Choose("new"))
	-- There's only room for one line under the box.
	tiles.new.say:ClearAllPoints()
	tiles.new.say:SetPoint("TOPLEFT", 58, -57)
	tiles.new.say:SetWordWrap(false)
	tiles.new.say:SetText("Starts from the defaults.")

	function f:Refresh()
		local first, untouched, users = First(), S.Untouched(), Others(P.GLOBAL)
		tiles.default.say:SetText(untouched and (first .. " starts fresh on default settings, in a separate profile.")
			or (first .. " starts fresh on default settings. Your other characters keep theirs."))
		tiles.global.say:SetText(untouched and "One setup for every character. Nobody has changed it yet."
			or #users > 2 and ("One setup for every character. " .. #users .. " of yours use it.")   -- a list of names wouldn't fit the tile
			or #users > 0 and ("One setup for every character. " .. Listed(users) .. (#users == 1 and " uses it." or " use it."))
			or "One setup for every character that hasn't picked another.")
		local items, found = OtherProfiles(), false
		for _, item in ipairs(items) do
			if item.value == plan.profile.other then found = true end
		end
		if not found then plan.profile.other = items[1] and items[1].value end
		self.none = #items == 0
		if self.none and plan.profile.choice == "other" then plan.profile.choice = "global" end
		others:SetItems(items)
		others:SetShown(not self.none)
		tiles.other.say:SetText(self.none and "No other profiles yet." or "")
		name:Refresh()
		Paint()
	end
	return f
end

S.Step({
	id = "profile", order = 10, title = "Profile",
	ask = function() return "Which profile should " .. First() .. " use?" end,
	lead = "A profile saves all your addon settings and your layout. Characters on the same profile share them.",
	brief = function(plan)
		local act, name = Target(plan)
		if not act then return nil end
		return name == P.GLOBAL and "Global" or name == P.Character() and "Own profile" or name
	end,
	-- New characters get a separate profile. One that already has a profile, or was set up on Global, stays there.
	Plan = function(plan)
		local current = P.Current()
		plan.profile = { name = "", choice = "default" }
		if current ~= P.GLOBAL then
			plan.profile.choice, plan.profile.other = "other", current
		elseif S.Done() then
			plan.profile.choice = "global"
		end
	end,
	Build = ProfilePage,
	Check = function(plan)
		local act, _, why = Target(plan)
		return act ~= nil, why
	end,
	Run = function(plan)
		local act, name, _, kind = Target(plan)
		-- For later steps. Target would say "stay" once the profile has changed.
		plan.act = act
		if act == "use" then return P.Use(name) end
		if act == "fresh" then return P.Fresh(name, kind) end
		return false
	end,
})

-- The game step

-- Returns the entries a plan would turn on, and the ones it would turn off. The plan starts with every one that's on
-- already ticked, so an unticked one goes off. plan.claimed: ones another step needs on, whatever is ticked here (a
-- screen layout with a damage meter).
local function Changing(plan)
	local on, off = {}, {}
	local claimed, all = plan.claimed or NONE, plan.game.on
	if all or next(claimed) ~= nil then
		for _, def in ipairs(S.Offered(plan)) do
			-- Home switches the `start` ones itself, so here they only count if they're claimed.
			local mine = not def.start
			local pick, is = claimed[def.key] or (mine and all and plan.game.pick[def.key]), S.Is(def)
			if pick and not is then
				on[#on + 1] = def
			elseif mine and all and not pick and is then
				off[#off + 1] = def
			end
		end
	end
	return on, off
end

local function Changed(plan)
	local on, off = Changing(plan)
	return #on + #off
end

S.Step({
	id = "game", order = 30, title = "Game", tabTitle = "Game settings",   -- the rail only has room for one word
	ask = "Which game settings do you want?",
	lead = "Nothing here changes until you tick the switch at the top. The ticked ones are recommended. Green ones are already on.",
	brief = function(plan) return Changes(Changed(plan)) end,
	changes = Changed,
	-- A start picked on Home turns on S.BROUGHT, even if the switch at the top is off.
	owes = function(plan)
		if not plan.start then return false end
		for _, def in ipairs((Changing(plan))) do
			for _, key in ipairs(S.BROUGHT) do
				if def.key == key and plan.claimed and plan.claimed[key] then return true end
			end
		end
		return false
	end,
	-- plan.game.on is the switch at the top. While it's off, nothing here changes.
	Plan = function(plan)
		plan.game = { on = false, pick = {} }
		for _, def in ipairs(S.GAME) do plan.game.pick[def.key] = S.Recommended(def) or S.Is(def) end
	end,
	Build = function(parent, width, plan) return S.GameList(parent, width, plan) end,
	-- Uses S.Take and S.Return instead of S.Switch, so nothing is printed or reloaded for each one. Tell prints the ones
	-- that failed.
	Run = function(plan)
		local left, reload = {}, false
		local on, off = Changing(plan)
		for _, def in ipairs(on) do
			if not S.Take(def) then
				left[#left + 1] = def.title
			elseif def.reload then
				reload = true
			end
		end
		for _, def in ipairs(off) do
			S.Return(def)
			if S.Is(def) then
				left[#left + 1] = def.title
			elseif def.reload then
				reload = true
			end
		end
		Mine().left = #left > 0 and Listed(left) or nil
		return reload
	end,
})

-- Questions: an addon's switches as a setup step
--
-- The page lists every item by group, with a search box.
--
--   Shy.Setup.Questions{ id, order, title, tab,
--       noun = "tweaks",                 plural, for the page's text
--       ask = "Which tweaks do you want?",   the page's heading. Default: "Which <noun> do you want?"
--       lead = "...",                    the sentence under it
--       groups = { "Windows", ... },     in the order they're listed
--       items = function() return { {
--           key, group, title,
--           say, desc,                   say: the text under the title, up to two lines. desc: the tooltip
--           words,                       text to search in instead of desc
--           ask = true,                  applied even if the player didn't touch it (see below)
--           get = function() end, set = function(on) end,
--       }, ... } end }
--
-- Finish applies every switch the player touched. The ones with `ask` are applied too, unless the character joins an
-- existing profile. If the profile changes, the answers wait in ShyCoreDB.setup.chars[character].pending until the new
-- profile has loaded after the reload.

local questions = {}   -- by step id
local Q_ROW, Q_GAP = 38, 6
local Q_LINE = 13   -- added to a row whose text needs a second line
local Q_SLIM, Q_SLIM_GAP = 28, 4   -- rows with only a title (the game settings)
local Q_COL, Q_CAPTION, Q_BREAK = 280, 17, 8   -- narrowest column, a group's caption, space between groups
local Q_SEARCH, Q_FIND = 26, 360   -- the search box's height, and its largest width

-- Starts with every switch as it is now.
local function FillAnswers(def, plan)
	local state = { pick = {}, touched = {} }
	for _, item in ipairs(def.items()) do
		state.pick[item.key] = item.get() and true or false
	end
	plan[def.id] = state
end

local function Answers(def, plan)
	local state, act = plan[def.id], plan.act or Target(plan)
	local out = {}
	for _, item in ipairs(def.items()) do
		if state.touched[item.key] or (item.ask and act ~= "use") then out[item.key] = state.pick[item.key] end
	end
	return out
end

local function SetAnswers(def, answers)
	for _, item in ipairs(def.items()) do
		local want = answers[item.key]
		if want ~= nil and (item.get() and true or false) ~= want then
			local ok, err = pcall(item.set, want)
			if not ok then geterrorhandler()(err) end
		end
	end
end

-- A checkbox row you can click anywhere. opts:
--   height      a taller row. The text stays in the middle, on one line if it fits
--   slim        a shorter row with only the title
--   enabled()   false: dimmed, and clicks do nothing
--   ink(on)     the title's color, or nil for the default
local function QuestionRow(parent, width, item, Get, Set, opts)
	local slim = opts and opts.slim
	local tall = slim and Q_SLIM or (opts and opts.height or Q_ROW)
	local lift = (tall - Q_ROW) / 2
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, tall)
	UI.Skin(b)
	b.lit = b:CreateTexture(nil, "ARTWORK")
	b.lit:SetPoint("TOPLEFT", 1, -1)
	b.lit:SetPoint("BOTTOMLEFT", 1, 1)
	b.lit:SetWidth(2)
	UI.Paint(b.lit, Theme.Accent)
	-- The row takes the clicks, the box only shows the state.
	b.box = UI.Checkbox(b, "", Get, Set)
	b.box:EnableMouse(false)
	b.box:SetPoint("LEFT", 10, 0)
	local x = 38
	b.name = UI.Text(b, item.title, UI.TYPE.label)
	if slim then
		b.name:SetPoint("LEFT", x, 0)
		b.name:SetPoint("RIGHT", -6, 0)
		b.name:SetJustifyH("LEFT")
		b.name:SetWordWrap(false)
	else
		b.name:SetPoint("TOPLEFT", x, -5 - lift)
		b.say = UI.Text(b, item.say or "", UI.TYPE.note, false, C.dim)
		b.say:SetPoint("TOPLEFT", x, -21 - lift)
		b.say:SetWidth(width - x - 6)
		-- Long text wraps to a second line, and the row grows.
		local room = width - x - 6
		local long = (b.say:GetUnboundedStringWidth() or 0) > room
		b.say:SetWordWrap(long)
		b.say:SetMaxLines(2)
		if long and not (opts and opts.height) then
			b:SetHeight(tall + Q_LINE)
			-- Keep the box next to the title.
			b.box:ClearAllPoints()
			b.box:SetPoint("LEFT", b, "TOPLEFT", 10, -tall / 2)
		end
	end

	local enabled, ink = opts and opts.enabled, opts and opts.ink
	-- Only repaint when something changed, because a page refreshes all its rows each time it opens. A theme change
	-- repaints them by itself.
	local was = {}
	function b:Refresh()
		local on = Get() and true or false
		local dimmed = enabled ~= nil and not enabled()
		local color = ink and ink(on) or (on and C.head or C.text)
		self.dimmed = dimmed
		if was.on == on and was.dimmed == dimmed and was.color == color then return end
		was.on, was.dimmed, was.color = on, dimmed, color
		self:SetAlpha(dimmed and 0.4 or 1)
		self.box:Refresh()
		self.lit:SetShown(on)
		UI.SetFill(self, on and C.row or C.bg)
		UI.Ink(self.name, color)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		Set(not Get())
		PlaySound(Get() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		self:Refresh()
	end)
	b:SetScript("OnEnter", function(self)
		UI.SetBorder(self, C.hot)
		UI.Tip(self, item.title, item.desc, { side = "RIGHT" })
	end)
	b:SetScript("OnLeave", function(self)
		UI.SetBorder(self, C.border)
		UI.TipHide(self)
	end)
	return b
end
S.Row = QuestionRow

-- A game setting's row, with only its name. The tooltip says what it does. With a plan, ticking changes the plan and
-- tries the setting, and a green name means it was already on. Without a plan, it switches the setting for good.
-- changed: called after each click.
local function GameRow(f, def, plan, enabled, changed)
	local get, set
	if plan then
		get = function() return plan.game.pick[def.key] == true end
		set = function(v)
			plan.game.pick[def.key] = v
			S.Try(def.key, v)
			changed()
		end
	else
		get = function() return S.Is(def) end
		set = function(v)
			S.Switch(def, v)
			changed()
		end
	end
	local row = QuestionRow(f, 100, def, get, set, { slim = true, enabled = function()
		return (not enabled or enabled()) and not Owned(def)
	end, ink = plan and function()
		if S.Is(def) and not took[def.key] and not dropped[def.key] then return C.good end
	end })
	row.text = row.name
	-- The tooltip also says what controls it.
	if def.holder then
		row:SetScript("OnEnter", function(self)
			UI.SetBorder(self, C.hot)
			UI.Tip(self, def.title, Owned(def) and (def.desc .. "\n" .. def.holder) or def.desc, { side = "RIGHT" })
		end)
	end
	return row
end

-- A group's name, with a line to the column's edge.
local function GameCaption(f, name, width)
	local cap = CreateFrame("Frame", nil, f)
	cap:SetSize(width, Q_CAPTION - 4)
	cap.text = UI.Text(cap, name:upper(), UI.TYPE.note, true, C.dim)
	cap.text:SetPoint("LEFT")
	local rule = cap:CreateTexture(nil, "ARTWORK")
	UI.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", cap.text, "RIGHT", 8, 0)
	rule:SetPoint("RIGHT")
	return cap
end

-- The switch at the top of setup's list (plan.game.on).
local MASTER = { title = "Use the recommended game settings", say = "Left unticked, every game setting stays as it is.",
	desc = "Finish changes the ones ticked below. Green ones are already on. You can undo any of them later in /shy." }

-- plan: nil for /shy's Game room. cut: made while the /shy window is being built, so pause between rows (Shy.HubTurn).
function S.GameList(parent, width, plan, cut)
	local f = CreateFrame("Frame", nil, parent)
	local rows = {}
	local function Changed() f:Refresh() end
	local top, enabled = 0, nil
	if plan then
		local all = QuestionRow(f, width, MASTER, function() return plan.game.on end, function(v)
			plan.game.on = v
			-- Try the ticked ones now, or undo what was tried.
			for _, def in ipairs(S.GAME) do
				if S.Listed(def, plan) and not def.start then
					if not v then S.Undo(def.key) elseif plan.game.pick[def.key] then S.Try(def.key, true) end
				end
			end
			Changed()
		end)
		all.text = all.name
		all:SetPoint("TOPLEFT")
		rows[#rows + 1] = all
		top = Q_ROW + Q_BREAK + 4
		enabled = function() return plan.game.on end
	end
	-- Lay works out where each row goes, and Make places them. It runs again when a row has to come or go, like when an
	-- addon it depends on is turned on or off. Rows are made once and reused.
	-- spots: { def, x, y } for each row. made: how many are placed. laid: which rows are left out, as bits. rowOf: rows
	-- by key. caps: captions by group.
	local spots, made, laid, rowOf, caps = {}, 0, nil, {}, {}
	local columns = COLUMNS[width >= WIDE and 3 or 2]
	local col = (width - (#columns - 1) * GAP) / #columns
	local function Lay()
		local bits = 0
		for _, def in ipairs(S.GAME) do
			-- Not S.Can: that turns false when the game refuses a change, and the clicked row would vanish.
			if def.cover or def.can or type(def.owner) == "string" then
				local away = S.Covered(def, plan) or (type(def.owner) == "string" and Owned(def)) or (def.can and not def.can())
				bits = bits * 2 + (away and 1 or 0)
			end
		end
		if bits == laid then return false end
		laid = bits
		wipe(spots)
		made = 0
		for _, cap in pairs(caps) do cap:Hide() end
		for _, row in pairs(rowOf) do row:Hide() end
		local tallest, list = top, Rows(plan)
		for column, names in ipairs(columns) do
			local x, y = (column - 1) * (col + GAP), top
			for _, name in ipairs(names) do
				local any = false
				for _, def in ipairs(list) do
					if def.group == name then
						if not any then
							any = true
							local existed = caps[name] ~= nil
							caps[name] = caps[name] or GameCaption(f, name, col)
							caps[name]:ClearAllPoints()
							caps[name]:SetPoint("TOPLEFT", x, -y)
							caps[name]:Show()
							if cut and not existed then Shy.HubTurn() end
							y = y + Q_CAPTION
						end
						spots[#spots + 1] = { def = def, x = x, y = y }
						y = y + Q_SLIM + Q_SLIM_GAP
					end
				end
				if any then y = y + Q_BREAK end
			end
			tallest = max(tallest, y - Q_BREAK - Q_SLIM_GAP)
		end
		f:SetSize(width, tallest)
		return true
	end
	Lay()
	if cut then Shy.HubTurn() end
	local function Make()
		made = made + 1
		local spot = spots[made]
		local row = rowOf[spot.def.key]
		if not row then
			row = GameRow(f, spot.def, plan, enabled, Changed)
			row:SetWidth(col)
			rowOf[spot.def.key], rows[#rows + 1] = row, row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", spot.x, -spot.y)
		row:Show()
		row:Refresh()
	end
	-- Makes all rows, but not before the list is visible.
	local function All()
		if cut then
			while made < #spots do
				Make()
				Shy.HubTurn()
			end
			return
		end
		if Shy.WhenSeen(f, f, All) then return end
		while made < #spots do Make() end
	end
	All()
	if not cut and made < #spots and not plan then
		Shy.HubWarm(function(deadline)
			while made < #spots do
				Make()
				if debugprofilestop() > deadline then break end
			end
			return made >= #spots
		end)
	end
	function f:Refresh()
		if Lay() then All() end
		for _, row in ipairs(rows) do
			row:Refresh()
			if cut then Shy.HubTurn() end
		end
	end
	return f
end


-- The page of a Questions step: every switch by group, with a search box (Shy.Search) and a count of how many are on.
-- Rows fill the page one column at a time. When the last column is full, more columns start below, and the page
-- scrolls. A group that continues in the next column gets its caption again.
local function QuestionsPage(parent, width, plan, def, room)
	local f = CreateFrame("Frame", nil, parent)
	local items = def.items()
	room = room or 420
	local captions, groups, rows = {}, {}, {}
	local function Getter(item)
		return function() return plan[def.id].pick[item.key] end
	end
	local function Setter(item)
		return function(v)
			local state = plan[def.id]
			state.pick[item.key], state.touched[item.key] = v, true
			f:Refresh()
		end
	end

	-- The numbers are weights: a match in the title counts most.
	local index = Shy.Search.Text({ { "title", 4 }, { "say", 2 }, { "group", 2 }, { "words", 1 } })
	for i, item in ipairs(items) do
		index:Add(i, { title = item.title, say = item.say, group = item.group, words = item.words or item.desc })
	end
	local found   -- { [item's index] = true } while searching, else nil

	local all = UI.ScrollArea(f, width, max(Q_ROW, room - Q_SEARCH - Q_BREAK))
	all:SetPoint("TOPLEFT", 0, -(Q_SEARCH + Q_BREAK))
	for _, name in ipairs(def.groups) do
		local group = { name = name, rows = {} }
		for i, item in ipairs(items) do
			if item.group == name then
				local row = QuestionRow(all.content, Q_COL, item, Getter(item), Setter(item))
				row.index = i
				group.rows[#group.rows + 1] = row
				rows[#rows + 1] = row
			end
		end
		if #group.rows > 0 then groups[#groups + 1] = group end
	end
	local none = UI.Text(all.content, "Nothing matches. Try fewer words.", UI.TYPE.body, false, C.dim)
	none:SetPoint("TOPLEFT", 0, -4)

	-- Places the rows in columns `view` tall. Returns the last band: 0 if everything fits without scrolling.
	local function Flow(inner, view)
		local n = max(1, math.floor((inner + GAP) / (Q_COL + GAP)))
		local col = (inner - (n - 1) * GAP) / n
		local band, column, y, heads = 0, 1, 0, 0
		local function Spot()
			return (column - 1) * (col + GAP), -(band * (view + Q_BREAK) + y)
		end
		-- Moves to the next column if `need` doesn't fit in this one.
		local function Next(need)
			if y == 0 or y + need <= view then return false end
			y, column = 0, column + 1
			if column > n then column, band = 1, band + 1 end
			return true
		end
		local function Caption(name)
			heads = heads + 1
			local cap = captions[heads]
			if not cap then
				cap = CreateFrame("Frame", nil, all.content)
				cap:SetHeight(Q_CAPTION - 4)
				cap.text = UI.Text(cap, "", UI.TYPE.note, true, C.dim)
				cap.text:SetPoint("LEFT")
				cap.rule = cap:CreateTexture(nil, "ARTWORK")
				UI.Paint(cap.rule, C.border, UI.RULE.faint)
				cap.rule:SetHeight(1)
				cap.rule:SetPoint("LEFT", cap.text, "RIGHT", 8, 0)
				cap.rule:SetPoint("RIGHT")
				captions[heads] = cap
			end
			cap.text:SetText(name:upper())
			cap:SetWidth(col)
			cap:ClearAllPoints()
			cap:SetPoint("TOPLEFT", Spot())
			cap:Show()
			y = y + Q_CAPTION
		end
		local any = false
		for _, group in ipairs(groups) do
			local shown = {}
			for _, row in ipairs(group.rows) do
				local on = not found or found[row.index] == true
				row:SetShown(on)
				if on then shown[#shown + 1] = row end
			end
			if #shown > 0 then
				any = true
				if y > 0 then y = y + Q_BREAK end
				Next(Q_CAPTION + Q_ROW)
				Caption(group.name)
				for _, row in ipairs(shown) do
					if Next(Q_ROW) then Caption(group.name) end
					row:SetWidth(col)
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", Spot())
					y = y + Q_ROW + Q_GAP
				end
			end
		end
		for i = heads + 1, #captions do captions[i]:Hide() end
		none:SetShown(not any)
		return band
	end
	-- If it has to scroll, lay it out again with 14 less for the scroll bar.
	local function Lay()
		local view = all:GetHeight()
		local band = Flow(width, view)
		if band > 0 then band = Flow(width - 14, view) end
		all.content:SetWidth(band > 0 and width - 14 or width)
		all.content:SetHeight((band + 1) * (view + Q_BREAK) - Q_BREAK)
		all:Update()
	end

	local noun = def.noun:gsub("s$", "")
	f.search = UI.SearchBox(f, math.min(Q_FIND, width - 140), {
		height = Q_SEARCH, placeholder = "Find a " .. noun,
		onChange = function(text)
			local typed = strtrim(text)
			if typed == (f.typed or "") then return end
			f.typed = typed
			found = nil
			if typed ~= "" then
				found = {}
				local ids, n = index:Find(Shy.Search.Parse(typed))
				for i = 1, n do found[ids[i]] = true end
			end
			all:SetVerticalScroll(0)
			Lay()
		end,
	})
	f.search:SetPoint("TOPLEFT")
	local count = UI.Text(f, "", UI.TYPE.body, false, C.dim)
	count:SetPoint("RIGHT", f, "TOPRIGHT", 0, -Q_SEARCH / 2)

	function f:Fit(height)
		room = height
		all:SetHeight(max(Q_ROW, room - Q_SEARCH - Q_BREAK))
		Lay()
		self:Refresh()
	end

	function f:Refresh()
		self:SetSize(width, Q_SEARCH + Q_BREAK + all:GetHeight())
		for _, row in ipairs(rows) do row:Refresh() end
		all:Update()
		local state, on = plan[def.id], 0
		for _, item in ipairs(items) do
			if state.pick[item.key] then on = on + 1 end
		end
		count:SetText(on .. " of " .. #items .. " on")
	end
	Lay()
	f:Refresh()
	return f
end

function S.Questions(def)
	questions[def.id] = def
	return S.Step({
		owner = Shy.AddonOf(2),
		id = def.id, order = def.order, title = def.title, tab = def.tab,
		ask = def.ask or ("Which " .. def.noun .. " do you want?"),
		lead = def.lead,
		brief = function(plan)
			local state, items, on = plan[def.id], def.items(), 0
			for _, item in ipairs(items) do
				if state.pick[item.key] then on = on + 1 end
			end
			return on .. " of " .. #items .. " on"
		end,
		changes = function(plan)
			local n, answers = 0, Answers(def, plan)
			for _, item in ipairs(def.items()) do
				local want = answers[item.key]
				if want ~= nil and want ~= (item.get() and true or false) then n = n + 1 end
			end
			return n
		end,
		Plan = function(plan) FillAnswers(def, plan) end,
		Build = function(parent, width, plan, room) return QuestionsPage(parent, width, plan, def, room) end,
		Run = function(plan)
			local answers = Answers(def, plan)
			if (plan.act or Target(plan)) == "stay" then
				SetAnswers(def, answers)
			else
				local mine = Mine()
				mine.pending = mine.pending or {}
				mine.pending[def.id] = answers
			end
			return false
		end,
	})
end

function S.Wait(id, answers)
	local mine = Mine()
	mine.pending = mine.pending or {}
	mine.pending[id] = answers
end

-- Runs at login: applies the answers saved before the reload, now that the new profile has loaded. Steps with `whole`
-- go last.
local function SetPending()
	local mine = Mine()
	local pending = mine.pending or {}
	local function Give(step)
		local answers = pending[step.id]
		if answers == nil then return end
		if questions[step.id] then
			SetAnswers(questions[step.id], answers)
		elseif step.Later then
			local ok, err = pcall(step.Later, answers)
			if not ok then geterrorhandler()(err) end
		end
	end
	for _, whole in ipairs({ false, true }) do
		for _, step in ipairs(steps) do
			if (step.whole == true) == whole then Give(step) end
		end
	end
	mine.pending = nil
end

-- The window
--
-- Setup uses the /shy window (Shy.Hub.Lend). The rail keeps the same rooms, and each room that setup has a page for
-- shows that page (ROOMS). If a room has several pages, they're listed under it on the rail. A room setup has no page
-- for (Settings, Tools) shows its normal content, with setup's foot still there. Steps on the same subject can share a
-- page as tabs.
--
-- It opens on Home (Features.lua), and a new character can press Start playing there right away. Next and Back go
-- through the `guided` pages. For a character already set up, the buttons are Save changes and Put it back.

local TABS_H = 42          -- height of a page's tabs, with the space under them
-- The foot's buttons: space from both ends, their widths, space between two, and space on each side of the divider.
local FEET = { EDGE = 14, NEXT = 110, BACK = 76, FINISH = 110, LATER = 86, HOME = 170, GAP = 8, DIVIDE = 12 }
local STRIP_GAP = 22 -- under a strip at the top of a page (a step with `inside`)
local FADE = UI.MOTION.fade   -- seconds
-- The order of the pages within a room.
local GROUPS = {
	{ steps = { "features" } },
	{ steps = { "talents", "profile" } },
	{ steps = { "theme", "pieces", "screen", "xp" } },
	{ steps = { "immersion", "keys", "dungeons" } },
	{ steps = { "game" } },
}
-- The window's state. A page's key is its step's id.
--   box, plan        the /shy window, and what's picked. planned: the plan is filled in
--   pages, built     each page at the current width, and at every width it was built for ([key][width])
--   at, shown        the current page, and the one that's visible (nil while a room of the /shy window is)
--   aside            a room of the /shy window is showing instead of a page
--   tabs, done       each page's open tab, and the steps you've been past
--   order, byRoom    the page keys in rail order, and by room. last: the last page open in each room
--   pageW, pageH     the size a page has
--   kept             the state from before setup opened, for PutBack. doneWas, wasDone: the record then
--   back             opened from the /shy window, so closing goes back to it. spot: where it was
--   trail            the pages Back goes through
--   away             closed by the player this session. fight: hidden because of combat
--   owed             something asked for a reload while setup was open
--   keys             the secure buttons over the finish button (FinishKey)
local win = { open = false, plan = {}, pages = {}, built = {}, tabs = {}, order = {}, done = {}, pageW = 700, pageH = 538,
	keys = {} }

-- Whether an addon replaces what a game setting changes (its `cover`). Goes by the plan, or the open window's plan, or
-- by whether the addon is on now.
function S.Covered(def, plan)
	if not def.cover then return false end
	plan = plan or (win.open and win.plan)
	local features = plan and plan.features
	local on = features and features[B.STEM .. def.cover]
	if on == nil then on = Shy.addons[def.cover] ~= nil end
	return on == true
end

-- Whether there is anything to save: a changed step, or a change that needs a reload.
function S.Dirty(plan)
	if win.owed then return true end
	-- Settings changed in the Settings room while setup is open.
	if Shy.Settings and Shy.Settings.HandMoved and Shy.Settings.HandMoved() then return true end
	for _, step in ipairs(steps) do
		if was[step.id] and S.Moved(step, plan) then return true end
		for _, name in ipairs({ "owes", "stirred" }) do
			if type(step[name]) == "function" then
				local ok, said = pcall(step[name], plan)
				if ok and said then return true end
			end
		end
	end
	return false
end


-- The height of a page's heading (shorter in a short window), and of the space under it.
local function HeadTall() return Shy.Hub.Short() and UI.LEAD_BRIEF or UI.LeadTall(win.pageW) end
local function Room() return win.pageH - HeadTall() end

-- The steps shown as strips on this step's page.
local function Insides(host)
	local out = {}
	for _, step in ipairs(steps) do
		if step.inside == host.id then out[#out + 1] = step end
	end
	return out
end

local function Step(id)
	for _, step in ipairs(steps) do
		if step.id == id then return step end
	end
end

-- The step whose page this one is a tab on, or nil if it isn't a tab.
local function Host(step)
	local host = step.tab and Step(step.tab)
	return host and host.Build and not host.inside and not host.tab and host or nil
end

-- Which room of the /shy window each page is in. PLACES: by step id. A step can also set `room`. RAIL: the rooms in
-- order.
--   ROOMS.Of(id)      a step's room: its `room`, PLACES, the room of the step it belongs to, or else Home
--   ROOMS.Has(room)   whether setup has a page for a room
local ROOMS = {
	PLACES = { features = "home", pieces = "home", theme = "theme", screen = "screen", talents = "play", immersion = "play",
		dungeons = "play", keys = "keys", game = "game", profile = "profiles" },
	RAIL = { "home", "theme", "screen", "play", "keys", "game", "settings", "profiles", "tools" },
	RAILED = {},
}
for _, room in ipairs(ROOMS.RAIL) do ROOMS.RAILED[room] = true end
function ROOMS.Of(id)
	local step = Step(id)
	if not step then return nil end
	if step.room and ROOMS.RAILED[step.room] then return step.room end
	if ROOMS.PLACES[id] then return ROOMS.PLACES[id] end
	-- Look in PLACES first: that step may not exist (the XP bar goes in Screen even without the screen step).
	local of = step.walk or step.inside or step.tab
	if of and of ~= id then return ROOMS.PLACES[of] or (Step(of) and ROOMS.Of(of)) or "home" end
	return "home"
end

-- A page's steps in tab order: `host`, then the ones that are tabs on it.
local function Parts(host)
	local out = { host }
	for _, step in ipairs(steps) do
		if step.Build and Host(step) == host then out[#out + 1] = step end
	end
	return out
end

-- Returns GROUPS with the steps that have a page. Steps no group names go in one before the last (the game).
local function Groups()
	local out, placed = {}, {}
	for _, step in ipairs(steps) do
		if step.inside or Host(step) or not step.Build or step.walk then placed[step] = true end
	end
	for _, def in ipairs(GROUPS) do
		local group = { steps = {} }
		for _, id in ipairs(def.steps) do
			for _, step in ipairs(steps) do
				if step.id == id and not placed[step] then
					group.steps[#group.steps + 1] = step
					placed[step] = true
				end
			end
		end
		out[#out + 1] = group
	end
	local more = { steps = {} }
	for _, step in ipairs(steps) do
		if not placed[step] then more.steps[#more.steps + 1] = step end
	end
	table.insert(out, #out, more)
	for i = #out, 1, -1 do
		if #out[i].steps == 0 then table.remove(out, i) end
	end
	return out
end

local function Said(value, plan)
	if type(value) == "function" then return value(plan) end
	return value
end

-- True if a step has nothing to set: step.offered() returns false, or its addon was turned off for this character and is
-- only still loaded until the reload.
local function Unoffered(step)
	if step.offered and not step.offered() then return true end
	local owner = step.owner
	return owner ~= nil and owner ~= "ShyCore" and C_AddOns.GetAddOnMetadata(owner, "X-Shy-Load") == "setup"
		and C_AddOns.GetAddOnEnableState(owner, UnitGUID("player")) == Enum.AddOnEnableState.None
end
S.Unoffered = Unoffered

-- True during a cinematic or movie, like a new character's intro.
local function Watching()
	return InCinematic() or CinematicFrame:IsShown() or MovieFrame:IsShown()
end

-- Stops the screen from fading out while the window is open, so you can see your picks on it.
local function Awake(on)
	if Shy.Immersion then Shy.Immersion.Hold("setup", on) end
end

-- Worn collects the state from before setup, from every step's Worn. PutBack restores it when the window closes without
-- Finish. moving: Finish switched to another profile, so only restore the old profile's settings. The picks go to the
-- new profile after the reload (S.Wait).
local function Worn()
	local kept = {}
	for _, step in ipairs(steps) do
		if step.Worn then
			local ok, worn = pcall(step.Worn)
			if ok then kept[step.id] = worn else geterrorhandler()(worn) end
		end
	end
	-- [0]: where every HUD piece is, and its size.
	kept[0] = Shy.HUD.Places()
	return kept
end
local function PutBack(moving)
	local kept = win.kept
	win.kept = nil
	-- If setup has run since, keep the picks.
	if not kept or (not moving and Mine().done ~= win.doneWas) then return end
	local function Steps()
		for _, step in ipairs(steps) do
			if step.PutBack and kept[step.id] ~= nil then
				local ok, err = pcall(step.PutBack, kept[step.id], moving)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
	-- With ReloadBack, the reload panel says the reload puts your game back.
	if moving then Steps() else Shy.ReloadBack(Steps) end
	-- Restore the HUD pieces only if one has changed, because placing them all is slow.
	local places = kept[0]
	if not moving and places then
		local now, same = Shy.HUD.Places(), true
		for id, was in pairs(places) do
			local entry = now[id]
			if type(entry) ~= "table" then same = false break end
			for key, value in pairs(was) do
				if entry[key] ~= value then same = false end
			end
			for key in pairs(entry) do
				if was[key] == nil then same = false end
			end
		end
		for id in pairs(now) do
			if places[id] == nil then same = false end
		end
		if not same then Shy.HUD.PutPlaces(places) end
	end
	-- Game settings don't belong to a profile, so they stay when switching.
	if not moving then
		for key in pairs(took) do S.Live(key, false) end
		for key, def in pairs(dropped) do
			dropped[key] = nil
			S.Take(def)
		end
	end
end

local Go, RailRows, guest, Walked, Branches, FinishKey   -- defined below

local function Brief(step)
	local ok, said = pcall(Said, step.brief, win.plan)
	return ok and said or nil
end

-- The words for a page on the rail: its brief, or the total number of changes if it has tabs that all count them.
local function PageBrief(step)
	local parts, n = Parts(step), 0
	if #parts < 2 then return Brief(step) end
	for _, part in ipairs(parts) do
		if not part.changes then return Brief(step) end
		local ok, c = pcall(part.changes, win.plan)
		if not ok or type(c) ~= "number" then return Brief(step) end
		n = n + c
	end
	return Changes(n)
end

-- The words under each room on the rail: from the open page if it's in that room, else from the room's first page. For
-- a room without a page, the /shy window's words (Keys: "Off").
local function Briefs()
	local out = {}
	for room, ids in pairs(win.byRoom or {}) do
		local id = ids[1]
		for _, each in ipairs(ids) do
			if each == win.at then id = each end
		end
		local step = Step(id)
		if step then out[room] = PageBrief(step) end
	end
	local hub = Shy.Hub
	for _, room in ipairs(hub.Rooms()) do
		if out[room.key] == nil then out[room.key] = hub.IdleWord(room.key) end
	end
	return out
end

-- Returns the key of the page a step is on, and its tab number.
local function Place(id)
	local step = Step(id)
	if not step then return nil end
	if step.inside then return Place(step.inside) end
	local host = Host(step) or step
	for i, part in ipairs(Parts(host)) do
		if part == step then return host.id, i end
	end
end

-- Builds a page. From the top: the strips (steps `inside` it), the tabs, the heading, and the open tab's section.
local function StepPage(parent, host)
	local width = win.pageW
	local f = CreateFrame("Frame", nil, parent)
	f.width = width
	f:SetSize(width, win.pageH)
	f.step, f.parts, f.strips, f.sections, f.top, f.open = host, Parts(host), {}, {}, 0, 1
	for _, inner in ipairs(Insides(host)) do
		local strip = inner.Build(f, width, win.plan, Room())
		strip:ClearAllPoints()
		strip:SetPoint("TOPLEFT", 0, -f.top)
		f.strips[#f.strips + 1] = strip
		f.top = f.top + strip:GetHeight() + STRIP_GAP
	end
	f.head = 0   -- the heading's height, 0 for a `bare` step
	if #f.parts > 1 then
		local labels = {}
		for i, part in ipairs(f.parts) do labels[i] = part.tabTitle or part.title end
		f.tabs = UI.Tabs(f, labels, function(i)
			if win.tabs[host.id] ~= i and win.shown == host.id then Go(host.id, i) end
		end, width, 15)
		f.tabs:SetPoint("TOPLEFT", 0, -f.top)
		f.top = f.top + TABS_H
	end
	f.lead = UI.Lead(f, width)
	f.lead:SetPoint("TOPLEFT", 0, -f.top)
	f.lead:SetShown(not f.parts[1].bare)
	-- A short window drops the heading's sentence, and the sections move up.
	local function Heading()
		local tall = f.parts[1].bare and 0 or HeadTall()
		if f.head == tall then return end
		f.head = tall
		if tall > 0 then f.lead:Brief(tall == UI.LEAD_BRIEF) end
		for _, section in ipairs(f.sections) do section:SetPoint("TOPLEFT", 0, -f.top - tall) end
	end
	Heading()
	for i, part in ipairs(f.parts) do
		local section = part.Build(f, width, win.plan, Room() - f.top)
		section:ClearAllPoints()
		section:SetPoint("TOPLEFT", 0, -f.top - f.head)
		if section.Fit then section:Fit(Room() - f.top) end
		f.sections[i] = section
	end
	-- Opens tab i.
	function f:Open(i)
		self.open = math.min(max(i or 1, 1), #self.parts)
		for j, section in ipairs(self.sections) do section:SetShown(j == self.open) end
		if self.tabs and self.tabs.selected ~= self.open then self.tabs:Select(self.open) end
	end
	-- If a step's `ask` fails, the page still opens with its title.
	function f:Relabel()
		local part = self.parts[self.open]
		local ok, ask = pcall(Said, part.ask, win.plan)
		if not ok then geterrorhandler()(ask) end
		local fine, lead, must = pcall(Said, part.lead, win.plan)
		if not fine then geterrorhandler()(lead) end
		self.lead:Set(ok and ask or part.title, fine and lead or "", fine and must)
	end
	function f:Fit()
		Heading()
		for _, section in ipairs(self.sections) do
			if section.Fit then section:Fit(Room() - self.top) end
		end
	end
	function f:Refresh()
		for _, strip in ipairs(self.strips) do strip:Refresh() end
		local section = self.sections[self.open]
		section:Refresh()
		local h = section:GetHeight()
		self:SetHeight(max(win.pageH, self.top + self.head + ((type(h) == "number" and not issecretvalue(h)) and h or 0)))
	end
	f:Open(1)
	return f
end

-- Sets the scroll area's height to the page's.
local function Tall(f)
	local box, tall = win.box, f:GetHeight()
	tall = max(win.pageH, (type(tall) == "number" and not issecretvalue(tall)) and tall or win.pageH)
	-- Setting the same height again still makes the game lay out every page.
	if box.content.shyTall ~= tall then
		box.content.shyTall = tall
		box.content:SetHeight(tall)
	end
	box.scroll:Update()
end

-- Call when the open page's height changed.
function S.Grew()
	local f = win.open and win.shown and win.pages[win.shown]
	if not (f and f.sections) then return end
	local section = f.sections[f.open]
	local h = section and section:GetHeight()
	f:SetHeight(max(win.pageH, f.top + f.head + ((type(h) == "number" and not issecretvalue(h)) and h or 0)))
	Tall(f)
end

-- Times one part of opening a page, for the task manager. Returns the time now.
local function Lap(name, from)
	local now = debugprofilestop()
	Shy.Clock(name):Lap(now - from)
	return now
end

local function Index(key)
	for i, at in ipairs(win.order) do
		if at == key then return i end
	end
end

-- Back
--
-- Back goes to the place you were before, with the same tab and scroll position. Every move adds the old place to
-- win.trail, except going back. When the trail is empty:
--   setup was opened from the /shy window   closes setup, but only if nothing changed. Otherwise there's no Back, so it
--                                           can't throw your picks away
--   any other time                          goes to the guided page before this one
local Trail = { MOST = 40 }

-- The current place: { at, tab, scroll } for a page, or { spot } for a room of the /shy window.
function Trail.Here()
	if win.aside then
		local spot = Shy.Hub.Spot()
		return spot and { spot = spot } or nil
	end
	return { at = win.at, tab = win.tabs[win.at] or 1, scroll = win.box and win.box.scroll:At() or 0 }
end

function Trail.Same(a, b)
	if not (a and b) then return false end
	if a.spot or b.spot then
		return a.spot ~= nil and b.spot ~= nil and a.spot.room == b.spot.room and a.spot.part == b.spot.part
	end
	return a.at == b.at and a.tab == b.tab
end

-- Adds the current place to the trail. The same place twice in a row is only added once.
function Trail.Remember()
	if win.retracing or not (win.open and win.box) then return end
	local here = Trail.Here()
	if not here then return end
	local trail = win.trail or {}
	win.trail = trail
	if Trail.Same(trail[#trail], here) then
		trail[#trail] = here
		return
	end
	trail[#trail + 1] = here
	if #trail > Trail.MOST then table.remove(trail, 1) end
end

-- Runs a move without adding to the trail.
function Trail.Quietly(fn, ...)
	win.retracing = true
	local ok, err = pcall(fn, ...)
	win.retracing = nil
	if not ok then geterrorhandler()(err) end
end

-- Goes to a place on the trail. Returns false if that page is gone, because its addon was turned off.
function Trail.Retrace(to)
	if to.spot then
		Trail.Quietly(Shy.Hub.Stand, to.spot)
		return true
	end
	if not Index(to.at) then return false end
	Trail.Quietly(Go, to.at, to.tab or 1)
	Shy.Hub.Scroll(to.scroll)
	return true
end

-- Returns to an earlier page and removes everything after it from the trail, so Back there doesn't open the page you
-- just left. If you haven't been there, it's a normal move.
function Trail.Return(key)
	local trail = win.trail
	for i = trail and #trail or 0, 1, -1 do
		local to = trail[i]
		if to.at == key then
			for j = #trail, i, -1 do trail[j] = nil end
			if Trail.Retrace(to) then return end
		end
	end
	Go(key)
end

-- Whether closing setup goes back to the /shy window's rooms.
function Trail.FromWindow()
	return win.back == true and S.Done()
end

-- The page Next goes to (back: the one before this): the nearest that's `guided` or part of a walk. nil if there is
-- none, or if the character was already set up.
function Trail.Onward(back)
	if win.wasDone then return nil end
	local at = Index(win.at) or 1
	for i = at + (back and -1 or 1), back and 1 or #win.order, back and -1 or 1 do
		local step = Step(win.order[i])
		if step and (step.guided or step.walk) then return win.order[i] end
	end
end

-- Whether Back has anywhere to go. finish.idle: nothing to save (S.FootWord).
function Trail.Behind()
	if win.aside or (win.trail and #win.trail > 0) then return true end
	if Trail.FromWindow() then
		local finish = win.box and win.box.finish
		return finish ~= nil and finish.idle == true
	end
	return Trail.Onward(true) ~= nil
end

function Trail.Back()
	local trail, here = win.trail, Trail.Here()
	while trail and #trail > 0 do
		local to = table.remove(trail)
		if not Trail.Same(to, here) and Trail.Retrace(to) then return end
	end
	-- From a room of the /shy window, go to the last setup page.
	if win.aside then return Trail.Quietly(Go, win.at) end
	if Trail.FromWindow() then
		if not S.Dirty(win.plan) then return S.Close(true) end
	else
		local before = Trail.Onward(true)
		if before then return Trail.Quietly(Go, before, 1) end
	end
	S.Feet()   -- nowhere to go, so update the button
end

-- Updates the text of the finish button, the button that cancels, and the line in the header. The finish button is
-- Start playing before the character is set up, then Save changes, or Done if there's nothing to save.
function S.FootWord()
	local box = win.box
	local finish = box and box.finish
	if not finish then return end
	local setUp = S.Done()
	finish.idle = setUp and not S.Dirty(win.plan)
	finish.text:SetText(not setUp and "Start playing" or finish.idle and "Done" or "Save changes")
	finish:SetWidth(math.max(FEET.FINISH, math.ceil(finish.text:GetStringWidth()) + 24))
	local later = box.later
	later.text:SetText(setUp and "Put it back" or "Not now")
	later:SetWidth(math.max(FEET.LATER, math.ceil(later.text:GetStringWidth()) + 24))
	later:SetShown(not finish.idle)
	Shy.Hub.Keeps(finish.idle and "Nothing has changed."
		or ("Nothing is kept until you press %s. Closing puts it back."):format(finish.text:GetText()), not finish.idle)
	-- A pick can change whether Back has anywhere to go.
	if win.shown and box.behind ~= Trail.Behind() then S.Feet() end
end

-- Places a button on the foot, `x` in from one side (point: "LEFT" or "RIGHT") and centred vertically. Rounded to whole
-- pixels, so the margins left and right are equal.
function S.FootAt(b, point, x)
	local foot = b:GetParent()
	local per = UI.Per(foot)
	local up = (foot:GetHeight() - b:GetHeight()) / 2
	if per then
		up = math.floor((UI.Pixels(foot:GetHeight(), per) - UI.Pixels(b:GetHeight(), per)) / 2) / per
		x = UI.Px(x, per)
	end
	b:ClearAllPoints()
	b:SetPoint("BOTTOM" .. point, foot, "BOTTOM" .. point, point == "LEFT" and x or -x, up)
end

-- Lays out the foot. From the right end: Next, Back, a divider, the finish button. If there is no next page, the finish
-- button takes Next's place. If there is a next page but nothing to go back to, Back is dimmed instead of hidden, so
-- the other buttons don't move.
function S.Feet()
	local box = win.box
	if not (box and box.back and win.open) then return end
	local last = Trail.Onward() == nil
	local behind = Trail.Behind()
	box.behind = behind
	box.back:SetShown(behind or not last)
	box.back:SetUsable(behind)
	local walk = FEET.EDGE + FEET.NEXT + FEET.GAP + FEET.BACK
	S.FootAt(box.back, "RIGHT", FEET.EDGE + (last and box.finish:GetWidth() or FEET.NEXT) + FEET.GAP)
	box.divider:ClearAllPoints()
	box.divider:SetPoint("RIGHT", box.foot, "RIGHT", -(walk + FEET.DIVIDE), 0)
	S.FootAt(box.finish, "RIGHT", last and FEET.EDGE or walk + 2 * FEET.DIVIDE + 1)
	S.FootAt(box.next, "RIGHT", FEET.EDGE)
	S.FootAt(box.later, "LEFT", FEET.EDGE)
end
for _, bus in ipairs({ "SHY_SETTING", "SHY_JOINED", "SHY_SLEPT" }) do
	Shy:On(bus, function()
		if win.open and win.planned then S.FootWord() end
	end)
end

local function Show()
	local box = win.box
	local at = Index(win.at) or 1
	local key = win.order[at]
	local host = key and Step(key)
	if not host then return end
	win.at = key
	local lap = debugprofilestop()
	-- Hide the /shy window's room, if one is open.
	Shy.Hub.Theirs()
	win.aside = nil
	-- The rail: each room's words, a check on rooms where you've been past every page, and the current room and page.
	local room = ROOMS.Of(key)
	win.last = win.last or {}
	win.last[room] = key
	box.rail:SetSubs(Briefs())
	for each, ids in pairs(win.byRoom) do
		local done = true
		for _, id in ipairs(ids) do
			local step = Step(id)
			for _, part in ipairs(step and Parts(step) or {}) do done = done and win.done[part.id] == true end
		end
		box.rail:SetDone(each, done)
	end
	box.rail:Select(room, true)
	box.rail:SetKid(key)
	lap = Lap("setup: the rail told", lap)
	-- A page is built on the first visit, and once for each width of the window (normal and maximized). All are kept,
	-- because the game can't delete frames.
	local f = win.pages[key]
	if f and f.width ~= win.pageW then
		f:Hide()
		f = win.built[key] and win.built[key][win.pageW]
		if f then
			win.pages[key] = f
			f:Fit()   -- the window's height may have changed since
		end
	end
	if not f then
		f = StepPage(box.content, host)
		f:SetPoint("TOPLEFT", Shy.Hub.IN, 0)
		win.pages[key] = f
		win.built[key] = win.built[key] or {}
		win.built[key][win.pageW] = f
		lap = Lap("setup: a page made", lap)
	end
	-- Hide every other page, including the ones built for another width.
	for _, widths in pairs(win.built) do
		for _, other in pairs(widths) do other:SetShown(other == f) end
	end
	lap = Lap("setup: the page shown, the others put away", lap)
	local parts = f.parts
	local tab = math.min(max(win.tabs[key] or 1, 1), max(#parts, 1))
	win.tabs[key] = tab
	win.shown = key
	f:Open(tab)
	-- With a gamepad, start on the page (UI.PadStart), or on Next if the page has nothing to select.
	if not f.padFirst then
		f.padFirst = function(page) return UI.PadStart(page) or (box.next:IsShown() and box.next) or nil end
		UI.PadFirst(f, f.padFirst)
	end
	-- A step's Shown applies its plan to the screen when its page opens. Steps with `atOpen` do so as soon as the window
	-- opens (win.fresh): the UI size, so the rest is drawn at that size.
	do
		local each = Insides(host)
		each[#each + 1] = parts[tab]
		local among = {}
		for _, step in ipairs(each) do among[step] = true end
		for _, step in ipairs(win.fresh and steps or {}) do
			if step.atOpen and not among[step] then each[#each + 1] = step end
		end
		win.fresh = nil
		for _, shown in ipairs(each) do
			if shown.Shown then
				local ok, err = pcall(shown.Shown, win.plan)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
	lap = Lap("setup: the page opened, its plan put on the screen", lap)
	-- Fade in only when it's another page or tab.
	S.Relabel()
	local section = key .. " " .. tab
	local fresh = win.section ~= section
	if fresh then
		win.section = section
		UI.FadeIn(f, FADE)
	end
	lap = Lap("setup: the page's heading, its fade begun", lap)
	f:Refresh()
	lap = Lap("setup: the page read again", lap)
	-- A new page starts at its top. The same page shown again keeps its scroll position. Only set the scroll if it's
	-- different, because setting it makes the game lay out the page again.
	local scrolled = box.scroll:GetVerticalScroll()
	if fresh then Shy.Hub.Scroll() end   -- stops a scroll still running for the page before
	if fresh and (issecretvalue(scrolled) or scrolled ~= 0) then box.scroll:SetVerticalScroll(0) end
	Tall(f)
	lap = Lap("setup: the page scrolled to its top and measured", lap)
	-- The finish button is dimmed while a step isn't ready (S.Check), and its tooltip says why.
	local last = Trail.Onward() == nil
	box.next:SetShown(not last)
	box.divider:SetShown(not last)
	local finish = box.finish
	local ok, why = S.Check(win.plan)
	finish.dimmed = not ok
	finish.why = why
	finish:SetAlpha(ok and 1 or 0.4)
	S.FootWord()
	S.Feet()
	if not InCombatLockdown() then finish.key:SetAttribute("type", nil) end
	finish.key.armed = nil
end

-- The step that's showing, or nil if no page is.
local function Showing()
	local f = win.pages[win.at]
	return f and f.parts and f.parts[win.tabs[win.at] or 1] or nil
end

-- Marks the current page and all its tabs as done, for the checks on the rail.
local function Leave()
	local f = win.pages[win.at]
	for _, step in ipairs(f and f.parts or {}) do win.done[step.id] = true end
end

-- Opens a page by its key. tab: a number, "last", or nil for the tab it had open.
function Go(key, tab)
	if not key then return end
	if key == win.at and (not tab or tab == win.tabs[key]) then
		-- The same page, but a room of the /shy window is showing instead: bring the page back.
		if win.aside then
			Trail.Remember()
			Show()
		end
		return
	end
	Trail.Remember()
	Leave()
	win.at = key
	if win.from ~= key then win.from = nil end
	if tab then
		local step = Step(key)
		win.tabs[key] = tab == "last" and (step and #Parts(step) or 1) or tab
	end
	Show()
end

-- Next: opens the first tab of the next page, skipping the current page's other tabs. From a room of the /shy window it
-- goes back to the page you left.
local function Forward()
	if win.aside then return Go(win.at) end
	local to = Trail.Onward()
	if to then Go(to, 1) end
end

local function Backward() Trail.Back() end

-- Call when a step's `walks` changed, so its extra pages (steps with `walk = id`) come or go. Opens the first of them.
function S.Walk(id)
	local host = Step(id)
	if not (win.open and host) then return end
	local first = Walked(host)[1]
	-- Opened from Home (win.from) and answered with No, so there are no extra pages: go back to Home.
	if win.from == id and not first then return S.Back() end
	guest.items = RailRows()
	Shy.Hub.Retell(guest)
	Branches()
	if first then Go(first.id) else Show() end
end
function S.Show(id)
	if win.open then Go(Place(id)) end
end

-- Updates the page's heading.
function S.Relabel()
	local box = win.box
	if not (box and win.open) then return end
	local f = win.pages[win.at]
	if f then f:Relabel() end
end

-- The open window's plan, or nil while it's closed.
function S.Current()
	return win.open and win.plan or nil
end

-- The id of the step that's showing, or nil while the window is closed.
function S.At()
	if not win.open then return nil end
	local step = Showing()
	return step and step.id or S.First()
end

-- Fits the pages to the window. A new height goes to the built pages. A new width shows a page built for that width.
-- sizing: the window is still being dragged, so this runs every frame and skips Refresh.
local function Lay(sizing)
	if not win.box then return end
	win.pageW, win.pageH = Shy.Hub.Size()
	for _, f in pairs(win.pages) do
		if f.width == win.pageW then f:Fit() end
	end
	local f = win.shown and win.pages[win.shown]
	if f and win.open then
		if f.width ~= win.pageW then
			Show()
		else
			if not sizing then f:Refresh() end
			Tall(f)
		end
	end
end

-- GetTime() when the game last closed all windows itself (see "When setup opens by itself"). GetTime returns the same
-- value for a whole frame, so equal means it happened in this frame.
local gameAt

-- Closes setup and puts back everything that wasn't saved. back: go to the /shy window's rooms, otherwise the window
-- closes too.
local function Out(back)
	win.open, win.aside, win.greeted, win.planned, win.last = false, nil, nil, nil, nil
	win.fromHub = nil
	local spot = win.spot
	win.spot, win.trail = nil, nil
	Awake(false)
	PutBack()
	local key = win.box and win.box.finish.key
	if key and not InCombatLockdown() then key:Hide() end
	-- Setup's pages share the scroll area with the /shy window's rooms, so hide them first.
	for _, f in pairs(win.pages) do f:Hide() end
	win.shown, win.section = nil, nil
	-- Only go back to the rooms if the character is set up. Before that, the /shy window always opens setup.
	Shy.Hub.Return(not (back and S.Done()), spot)
end

function ROOMS.Has(room)
	for _, step in ipairs(steps) do
		if step.Build and not step.inside and not step.walk and not Host(step) and not Unoffered(step)
			and ROOMS.Of(step.id) == room then
			return true
		end
	end
	return false
end

-- The functions the /shy window calls while setup is using it (Shy.Hub.Lend).
guest = { words = "Setup" }   -- words: shown in the header after the window's name
-- Opens setup's page for a room: the last one you had open there, or its first. room nil: the current page. Returns
-- false if setup has no page for the room. The window then shows its normal content.
function guest.Go(room)
	if room == nil then
		if win.aside then Show() end
		return true
	end
	local ids = win.byRoom and win.byRoom[room]
	if not ids then
		Trail.Remember()
		return false
	end
	local to = win.last and win.last[room]
	if not (to and Index(to) and ROOMS.Of(to) == room) then to = ids[1] end
	Go(to)
	return true
end
-- A page listed under a room on the rail was clicked.
function guest.Kid(_, kid) Go(Place(kid)) end
function guest.Lay(sizing) Lay(sizing) end
function guest.Close() S.Close() end
-- Called before the /shy window shows one of its rooms.
function guest.Aside()
	win.aside = true
	for _, widths in pairs(win.built) do
		for _, f in pairs(widths) do f:Hide() end
	end
	win.shown, win.section = nil, nil
	S.Feet()
end
function guest.Leave() S.Close(true) end
function guest.Away() return win.fight == true end
-- The window was hidden. If the player pressed Esc, setup stays closed until the next login. If the game closed it (a
-- loading screen, dying, a cinematic), it opens again later. If a fight started, it stays open and comes back after.
-- This waits a frame because InCombatLockdown isn't true yet when the fight starts.
function guest.Hidden(box)
	local at = GetTime()
	C_Timer.After(0, function()
		if box:IsShown() or InCombatLockdown() or win.fight or not win.open then return end
		Out(false)
		if at ~= gameAt and not Watching() then
			win.away = true
			S.Unstart()
			Shy.ReloadAsk()
		end
	end)
end

-- Makes the finish button able to reload in the same click. Addons can't reload the UI, but a secure button running
-- /reload can. So an invisible secure button is placed over the finish button while the mouse is on it. Its PreClick
-- runs setup, and turns on the /reload macro only if a reload is needed.
--
-- The secure button is a child of UIParent, placed by coordinates. As a child of the window, or anchored to it, it
-- would make the window protected. It gets both the press and the release, because the game can run the macro on
-- either. `armed` makes sure setup runs once per click.
function FinishKey(finish, name)
	local key = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	win.keys[#win.keys + 1] = key
	key:SetFrameStrata("FULLSCREEN_DIALOG")
	key:SetFrameLevel(500)
	key:RegisterForClicks("AnyUp", "AnyDown")
	key:SetAttribute("macrotext", SLASH_RELOAD1)
	key:Hide()
	-- Pass the mouse on to the finish button, so it still lights up and shows its tooltip.
	local function Tell(script)
		return function(_, ...)
			local fn = finish:GetScript(script)
			if fn then fn(finish, ...) end
		end
	end
	key:SetScript("OnEnter", Tell("OnEnter"))
	key:SetScript("OnLeave", function(self)
		Tell("OnLeave")(self)
		if not InCombatLockdown() and self.armed ~= "reload" then self:Hide() end
	end)
	key:HookScript("OnMouseDown", Tell("OnMouseDown"))
	key:HookScript("OnMouseUp", Tell("OnMouseUp"))
	-- armed: nil before a click; "reload" (the macro fires), "done" (nothing to reload) or "failed".
	key:SetScript("PreClick", function(self)
		if self.armed ~= nil or finish.dimmed or InCombatLockdown() then return end
		-- Check again whether there is anything to save. If not, just close.
		S.FootWord()
		if finish.idle then
			self.armed = "done"
			return
		end
		local ok, why, reload = S.Run(win.plan, true)
		-- The picks are saved, so don't put them back on closing. If the profile changes, restore the old one.
		if ok and S.Act(win.plan) ~= "stay" then PutBack(true) elseif ok then win.kept = nil end
		if ok then wipe(took) wipe(dropped) win.planned = nil end
		self.armed = not ok and "failed" or reload and "reload" or "done"
		if reload and ok then
			self:SetAttribute("type", "macro")
			-- If the macro didn't run (the mouse was released off the button), ask for the reload instead.
			C_Timer.After(1, function()
				if self.armed ~= "reload" then return end
				self.armed = nil
				S.Close()
				Shy.Reload(DONE)
			end)
		elseif not ok then
			core:Print(why)
		end
	end)
	key:SetScript("PostClick", function(self, _, down)
		if down or self.armed == "reload" then return end
		local done = self.armed == "done"
		self.armed = nil
		if not InCombatLockdown() then
			self:SetAttribute("type", nil)
			if done then self:Hide() end
		end
		-- With a reload coming, don't close the window here: hiding the button would lose the click.
		if done then S.Close(win.back) elseif win.open then Show() end
	end)
	finish:HookScript("OnEnter", function(self)
		if InCombatLockdown() then return end
		local left, bottom, width, height = self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight()
		if not left then return end
		local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
		key:ClearAllPoints()
		key:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
		key:SetSize(width * s, height * s)
		key:Show()
	end)
	finish.key = key
	-- With a gamepad, A has to click the secure button, because the finish button itself does nothing.
	UI.PadAction(finish, "A", {
		text = "Select",
		off = function() return finish.dimmed end,
		secure = function() return { type = "click", clickbutton = key } end,
	})
end

-- Builds the foot's buttons, and watches for fights and screen changes. Runs once. S.FootWord sets the buttons' text.
local function Build(box)
	local foot = box.foot
	-- Closes without saving.
	local later = UI.Button(foot, "Not now", FEET.LATER, function() S.Close(win.back) end)
	S.FootAt(later, "LEFT", FEET.EDGE)
	later:HookScript("OnEnter", function(self)
		UI.Tip(self, self.text:GetText(), S.Done() and (win.back and "Puts back what you picked here. Your pages stay open."
				or "Puts back what you picked here and closes this.")
			or "Puts back what you picked and closes this until you next log in. Type /shy to open it again.", { side = "TOP" })
	end)
	later:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	box.later = later

	-- Its click is handled by FinishKey.
	local finish = UI.Button(foot, "Start playing", FEET.FINISH, function() end)
	S.FootAt(finish, "RIGHT", FEET.EDGE)
	finish:SetPrimary(true)
	finish:HookScript("OnEnter", function(self)
		UI.Tip(self, self.text:GetText(), self.dimmed and self.why or "Saves everything you picked, with one reload if it needs one. You can change any of it later in /shy.", { side = "TOP" })
	end)
	finish:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	FinishKey(finish, "ShySetupFinish")
	box.finish = finish

	box.next = UI.Button(foot, "Next", FEET.NEXT, function() Forward() end)
	S.FootAt(box.next, "RIGHT", FEET.EDGE)
	box.back = UI.Button(foot, "Back", FEET.BACK, function() Backward() end)
	S.FootAt(box.back, "RIGHT", FEET.EDGE + FEET.NEXT + FEET.GAP)
	box.divider = foot:CreateTexture(nil, "ARTWORK")
	UI.Paint(box.divider, C.border, UI.RULE.line)
	box.divider:SetSize(1, 22)

	-- Updates the words on the rail four times a second while setup is open. It uses a separate frame, so it can stop while
	-- the /shy window stays open. S.Open restarts it.
	local since = 0
	win.briefs = Shy.Driver(CreateFrame("Frame", nil, box), "setup: the rail's words", function(elapsed)
		if not win.open then return false end
		since = since + elapsed
		if since < 0.25 then return true end
		since = 0
		box.rail:SetSubs(Briefs())
		return true
	end)

	-- Hide the window during a fight, because nothing can be set up then. Refresh the page when the layout or the UI size
	-- has changed.
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_REGEN_DISABLED")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	watch:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	watch:RegisterEvent("UI_SCALE_CHANGED")
	watch:RegisterEvent("DISPLAY_SIZE_CHANGED")
	watch:SetScript("OnEvent", function(_, event)
		if not win.open then return end
		if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
			win.fight = event == "PLAYER_REGEN_DISABLED" or nil
			if win.fight and not InCombatLockdown() then
				for _, key in ipairs(win.keys) do key:Hide() end
			end
			Shy.HUD.Update(box)
			if not win.aside then Show() end
			return
		end
		local f = win.shown and win.pages[win.shown]
		if f and f:IsShown() then f:Refresh() end
	end)
end

function S.IsOpen() return win.open end
function S.Away() return win.away == true end
-- True if the character isn't set up and the player hasn't closed setup this session. Shy.Reload then waits for setup's
-- reload, and Shy.Queue holds back other windows.
function S.Pending() return not S.Done() and not win.away end
Shy.Queue.Hold(function() return S.Pending() or win.open end)

-- Opening
--
-- The order for a new character:
--   1. "Your addons" (Others.lua), if other addons overlap with this UI. They're kept, or turned off with a reload.
--   2. The invitation (S.Invite), a small window, while only ShyCore is loaded.
--   3. Setup.
--
--   S.Greet()      opens the step that comes next
--   S.Greeting()   whether the invitation is showing, or setup as Greet opened it
--
-- GREET: sizes for the invitation and the send-off. TOP: space above the mark. MARK: the mark's size. BAND: the foot's
-- height. START: the invitation's button. SENT: the send-off's width. DOOR: the height of its cards. NATIVE: where the
-- text starts in a look with a title bar, which has no mark.
local GREET = { PAD = 16, TOP = 34, MARK = 44, GAP = 8, BAND = 40, START = 130, SENT = 640, DOOR = 118, NATIVE = 6 }
local invite   -- the invitation

-- Returns true if the "Your addons" window has to be answered first. go: called once they're kept. If the player closes
-- it without an answer, setup stays closed too, until the next login.
local function Clearing(go)
	local O = Shy.Others
	if win.open or S.Done() or not (O and O.Clear) then return false end
	return O.Clear(go, function(at)
		if at and (at == gameAt or Watching()) then return false end   -- closed by the game, not the player
		win.away = true
	end)
end

-- True while setup or the invitation is open. Shy.Reload then waits, and the finish button does the reload.
function S.Holding() return win.open or (invite ~= nil and invite:IsShown()) end
Shy:On("SHY_RELOAD", function()
	if S.Holding() then win.owed = true end
end)

-- The foot of a small window.
local function Band(body)
	local band = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(band, body:GetParent())
	band:SetHeight(GREET.BAND)
	return UI.FootBand(band)
end

-- name: a glyph for UI.GlyphArt. color: the accent by default.
local function Glyph(parent, name, size, color)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	if name then UI.GlyphArt(t, name) end
	t:SetSize(size, size)
	UI.Tint(t, color or C.hot)
	return t
end

-- Makes the window for the invitation and the send-off. Call box:Put(true) to show it, never Show.
-- No portrait is given, so a look with a round one shows our fox.
local function SmallWindow(id, width, close, title)
	local box
	box = UI.Window({
		id = id, title = title or "Setup", corner = "centred", width = width, height = 200, point = { "CENTER", "CENTER", 0, 70 }, strata = "DIALOG",
		shown = function() return box ~= nil and box.up == true end,
		-- bare: only a close button instead of a title bar, so the mark has room.
		close = close, head = { bare = true, panel = { glazed = true } }, grip = false,
	})
	box.width = width
	-- Centred three quarters up the screen, or as high as it fits.
	function box:Put(on)
		if on then
			local room = UIParent:GetHeight()
			local y = math.max(0, math.min(room / 4, (room - self:GetHeight()) / 2 - GREET.PAD))
			Shy.HUD.SetHome(self, { "CENTER", "CENTER", 0, y })
		end
		self.up = on and true or false
		Shy.HUD.Update(self)
	end
	box:HookScript("OnHide", function(self) self.up = false end)
	box:Hide()
	return box
end

-- True if the invitation is showing, or setup is still on the first page after Greet opened it.
function S.Greeting()
	return (invite ~= nil and invite:IsShown())
		or (win.open and win.greeting == true and win.at == S.First()
			and win.box ~= nil and win.box:IsShown())   -- hidden during a fight
end

-- Call when something a step's plan is based on changed outside setup, like a layout saved in Edit Mode. The step's
-- Restate updates the plan and keeps the player's picks. What it says now becomes the new baseline, so it doesn't count
-- as a change.
function S.Restate(id)
	if not win.planned then return end
	local step = Step(id)
	if not (step and step.Restate) then return end
	local ok, changed = pcall(step.Restate, win.plan)
	if not ok then
		geterrorhandler()(changed)
		return
	end
	-- Don't show the page again if nothing changed. That would apply its plan, which saves the layout and calls this
	-- function again, forever.
	if changed == false then return end
	S.Rebase(id, win.plan)
	if win.open and not win.aside then Show() end
end

-- The id of setup's first page in a room, or nil if it has none.
function S.PageOf(room)
	for _, group in ipairs(Groups()) do
		for _, step in ipairs(group.steps) do
			if not Unoffered(step) and ROOMS.Of(step.id) == room then return step.id end
		end
	end
end

-- The id of setup's first page. Usually Home's.
function S.First()
	for _, room in ipairs(ROOMS.RAIL) do
		local id = S.PageOf(room)
		if id then return id end
	end
end

-- Goes back to Home. Picks on the other pages are kept.
function S.Back()
	if not win.open then return end
	Trail.Return(S.First())
end

-- The send-off
--
-- A small window shown once after setup, and after its reload if there was one. It has cards ("doors") that open the
-- theme, Edit Mode, the keys and the settings.
--   S.SendOff()    show it          S.Sent()   whether it's showing
local sent

-- A card with a glyph, a name and a sentence.
local function Door(parent, width, glyph, name, words, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, GREET.DOOR)
	UI.Skin(b, C.row, C.border)
	b.well = CreateFrame("Frame", nil, b)
	b.well:SetSize(36, 36)
	b.well:SetPoint("TOP", 0, -14)
	UI.Skin(b.well, C.bg, C.border)
	b.glyph = Glyph(b.well, glyph, 20, C.hot)
	b.glyph:SetPoint("CENTER")
	b.name = UI.Text(b, name, UI.TYPE.label, true, C.head)
	b.name:SetPoint("TOP", b.well, "BOTTOM", 0, -10)
	b.say = UI.Text(b, words, UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOP", b.name, "BOTTOM", 0, -5)
	b.say:SetWidth(width - 20)
	b.say:SetJustifyH("CENTER")
	b.say:SetWordWrap(true)
	b.glow = b:CreateTexture(nil, "BORDER", nil, -1)
	b.glow:SetTexture(Skin.GLOW)
	b.glow:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
	b.glow:SetPoint("TOPLEFT", -3, 3)
	b.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	UI.Tint(b.glow, C.hot, 0.6)
	b.glow:Hide()
	b:SetScript("OnEnter", function(self)
		UI.SetBorder(self, C.hot)
		self.glow:Show()
	end)
	b:SetScript("OnLeave", function(self)
		UI.SetBorder(self, C.border)
		self.glow:Hide()
	end)
	b:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick()
	end)
	return b
end

function S.Sent() return sent ~= nil and sent:IsShown() end

function S.SendOff()
	-- In a fight, wait until it's over.
	if InCombatLockdown() then
		local wait = CreateFrame("Frame")
		wait:RegisterEvent("PLAYER_REGEN_ENABLED")
		wait:SetScript("OnEvent", function(self)
			self:UnregisterAllEvents()
			S.SendOff()
		end)
		return
	end
	if not sent then
		local f
		local function Close() f:Hide() end
		f = SmallWindow("shysetup.sendoff", GREET.SENT, Close)
		_G.ShySetupSendOff = f
		UI.Esc(f, Close)
		local body = f.shyBody or UI.Body(f)
		local inner = GREET.SENT - 2 * GREET.PAD
		local y = GREET.TOP
		f.light = body:CreateTexture(nil, "BACKGROUND", nil, 3)
		f.light:SetTexture(Shy.MEDIA .. "TalkStageGlow")
		f.light:SetTexCoord(0, 1, 1, 0)
		f.light:SetPoint("TOP", body, "TOP", 0, -26)
		f.light:SetSize(GREET.SENT - 100, 190)
		UI.Tint(f.light, C.hot, 0.22)
		f.mark = B.CreateEmblem(body, core.mark, 72)
		f.mark:SetPoint("CENTER", body, "TOP", 0, -(y + 36))
		y = y + 72 + 10
		f.name = UI.Words(body, UI.NameFont(UI.TYPE.display), C.hot, { wrap = false })
		f.name:SetPoint("TOP", body, "TOP", 0, -y)
		f.name:SetWidth(inner)
		f.name:SetJustifyH("CENTER")
		y = y + 36
		f.heroUnder = y   -- where the text starts under the mark and the name
		-- The word "Saved" with a line on each side.
		f.said = CreateFrame("Frame", nil, body)
		f.said:SetSize(inner, 18)
		f.saved = UI.Text(f.said, "Saved", UI.TYPE.body, true, C.good)
		f.saved:SetPoint("CENTER", 8, 0)
		f.tick = Glyph(f.said, S.GLYPH.check, 10, C.good)
		f.tick:SetPoint("RIGHT", f.saved, "LEFT", -5, 0)
		for side = -1, 1, 2 do
			local rule = f.said:CreateTexture(nil, "ARTWORK")
			rule:SetSize(110, 1)
			rule:SetColorTexture(1, 1, 1, 1)
			local near, far = CreateColor(C.good[1], C.good[2], C.good[3], 0.7), CreateColor(C.good[1], C.good[2], C.good[3], 0)
			if side < 0 then
				rule:SetPoint("RIGHT", f.tick, "LEFT", -10, 0)
				rule:SetGradient("HORIZONTAL", far, near)
			else
				rule:SetPoint("LEFT", f.saved, "RIGHT", 10, 0)
				rule:SetGradient("HORIZONTAL", near, far)
			end
		end
		f.words = UI.Text(body, "If you want to change something later, start here.", UI.TYPE.label, false, C.text)
		f.words:SetWidth(inner)
		f.words:SetJustifyH("CENTER")
		f.doors = {}
		local function Add(glyph, name, words, onClick)
			f.doors[#f.doors + 1] = { glyph, name, words, onClick }
		end
		Add("star", "Change the theme", "Colors, frames and fonts.", function()
			Close()
			Shy.Hub.Open("theme")
		end)
		-- EditModeKey below puts a secure button over this card that opens Edit Mode. This function only runs when that
		-- button isn't there: in a fight, or while Edit Mode needs a reload.
		Add("window", "Move things around", "Drag any part of your screen.", function()
			Close()
			Shy.HUD.SetUnlocked(true)
		end)
		local keys = Shy.Keys
		if keys and Shy.addons.Keys and keys.Mine and keys.Mine() then
			Add("action", "Your keys", "See and change your keys.", function()
				Close()
				Shy.Hub.Open("keys")
			end)
		end
		Add("options", "All settings", "Everything, by subject.", function()
			Close()
			Shy.Hub.Open("settings")
		end)
		local n = #f.doors
		local each = math.floor((inner - (n - 1) * GREET.GAP) / n)
		for i, one in ipairs(f.doors) do
			local door = Door(body, each, one[1], one[2], one[3], one[4])
			door.at = GREET.PAD + (i - 1) * (each + GREET.GAP)
			f.doors[i] = door
		end
		Shy.HUD.EditModeKey(f.doors[2])
		Shy:On("SHY_HUD_LAYOUT", function(on)
			if on then f:Hide() end
		end)
		local band = Band(body)
		f.done = UI.Button(band, "Got it", FEET.NEXT, Close)
		f.done:SetPoint("RIGHT", -GREET.PAD, 0)
		f.done:SetPrimary(true)
		f.back = UI.Text(band, "/shy opens these any time.", UI.TYPE.note, false, C.dim)
		f.back:SetPoint("LEFT", GREET.PAD, 0)
		-- Places everything from `top` down, and sizes the window to fit.
		function f:Lay(top)
			local at = top
			self.said:ClearAllPoints()
			self.said:SetPoint("TOP", body, "TOP", 0, -at)
			at = at + 26
			self.words:ClearAllPoints()
			self.words:SetPoint("TOP", body, "TOP", 0, -at)
			at = at + 30
			for _, door in ipairs(self.doors) do
				door:ClearAllPoints()
				door:SetPoint("TOPLEFT", door.at, -at)
			end
			at = at + GREET.DOOR + 18
			UI.BodyFit(self, GREET.SENT, at + GREET.BAND)
		end
		sent = f
	end
	sent.name:SetText("You're ready to play")
	-- A look with a title bar shows the title and the mark there, so hide ours.
	local native = UI.LookSays("titleBar") == true
	UI.WindowTitle(sent, native and "You're ready to play" or nil)
	for _, hero in ipairs({ sent.light, sent.mark, sent.name }) do hero:SetShown(not native) end
	sent:Lay(native and GREET.NATIVE or sent.heroUnder)
	sent:Put(true)
	UI.FadeIn(sent, FADE)
	-- "Saved" fades in after the window has.
	sent.said:SetAlpha(0)
	C_Timer.After(FADE, function()
		sent.said:SetAlpha(1)   -- FadeIn ends at the alpha it finds
		if sent:IsShown() then UI.FadeIn(sent.said, FADE) end
	end)
end

-- For /shy setup and other ways to ask for setup by name. A character that's already set up gets the /shy window at
-- Home instead.
function S.Start()
	if win.open then
		S.Open()
		return
	end
	if S.Done() and not (Shy.Bare and Shy.Bare()) then return Shy.Hub.Open("home") end
	S.Greet()
end

-- Opens setup again for a character that's already set up, when a different start is picked on Home. Nothing is saved
-- until Save changes.
function S.Again()
	if win.open then
		S.Open()
		return
	end
	win.fromHub = Shy.Hub.IsOpen() and not Shy.Hub.Lent() or nil
	-- The window's room, tab and scroll position, to go back to.
	win.spot = win.fromHub and Shy.Hub.Spot() or nil
	if win.fromHub then Shy.Hub.Close() end
	S.Greet()
end

-- Shy.Hub.Open calls this for a character that isn't set up yet: it opens setup instead, on its page for that room. If
-- setup has no page for the room, it opens on its first page, and the caller then shows the room.
function S.Enter(room)
	if win.open then return end
	if not room or InCombatLockdown() or (Shy.Bare and Shy.Bare()) then return S.Greet() end
	S.Open(S.PageOf(room))
end

local waiting   -- a frame that opens setup after the fight

-- The invitation. Before setup starts only ShyCore is loaded and the game looks unchanged (Shy.Bare). "Set it up"
-- calls Shy.Join, turns on the default parts (S.Defaults) and opens setup, usually without a reload. "Not now" and the
-- close button close it until the next login.
--   S.Invite()   show it        S.Invited()   whether it's showing
local INVITE = { W = 520, WORDS = 44 }
function S.Invited() return invite ~= nil and invite:IsShown() end
function S.Invite()
	if Clearing(S.Invite) then return end
	if not invite then
		local f
		local function Later()
			win.away = true
			f:Hide()
			Shy.ReloadAsk()
		end
		f = SmallWindow("shysetup.invite", INVITE.W, Later, "Welcome")
		_G.ShySetupInvite = f
		UI.Esc(f, Later)
		local body = f.shyBody or UI.Body(f)
		local inner = INVITE.W - 2 * GREET.PAD
		local y = GREET.TOP
		f.mark = B.CreateEmblem(body, core.mark, GREET.MARK)
		f.mark:SetPoint("CENTER", body, "TOP", 0, -(y + GREET.MARK / 2))
		y = y + GREET.MARK + 8
		f.name = UI.Words(body, UI.NameFont(UI.TYPE.display), C.hot, { wrap = false })
		f.name:SetPoint("TOP", body, "TOP", 0, -y)
		f.name:SetWidth(inner)
		f.name:SetJustifyH("CENTER")
		y = y + 34
		f.line = B.CreateLine(body, 140, 2, 16, true)
		f.line:SetPoint("TOP", body, "TOP", 0, -y)
		y = y + 12
		f.words = UI.Text(body, "Your game looks the way it always has. Nothing changes until you set it up, and you pick what you want as you go.", UI.TYPE.label, false, C.text)
		f.words:SetPoint("TOP", body, "TOP", 0, -y)
		f.wordsAt = y
		f.words:SetWidth(inner)
		f.words:SetJustifyH("CENTER")
		f.words:SetWordWrap(true)
		y = y + INVITE.WORDS + 18
		f.band = Band(body)
		f.later = UI.Button(f.band, "Not now", FEET.LATER, Later)
		f.later:SetPoint("LEFT", GREET.PAD, 0)
		f.back = UI.Text(f.band, "Type /shy to open this again.", UI.TYPE.note, false, C.dim)
		f.back:SetPoint("LEFT", f.later, "RIGHT", GREET.GAP + 4, 0)
		f.go = UI.Button(f.band, "Set it up", GREET.START, function()
			f:Hide()
			Mine().guided = true
			if Shy.Join() then
				if S.Defaults then S.Defaults() end
				win.away, win.planned = nil, nil
				S.Greet()
				return
			end
			-- An addon couldn't be loaded without a reload. S.Greet applies the defaults after it (owed).
			Mine().owed = true
			win.away = true
			Shy.Reload("Reload to load your UI. Setup starts right after.")
		end)
		f.go:SetPrimary(true)
		f.go:SetPoint("RIGHT", -GREET.PAD, 0)
		UI.BodyFit(f, INVITE.W, y + GREET.BAND)
		invite = f
	end
	invite.name:SetText("Welcome, " .. Full())
	-- A look with a title bar shows the title and the mark there, so hide ours.
	local native = UI.LookSays("titleBar") == true
	UI.WindowTitle(invite, native and ("Welcome, " .. Full()) or "Welcome")
	invite.mark:SetShown(not native)
	invite.name:SetShown(not native)
	invite.line:SetShown(not native)
	local top = native and GREET.NATIVE or invite.wordsAt
	invite.words:ClearAllPoints()
	invite.words:SetPoint("TOP", invite.shyBody or invite, "TOP", 0, -top)
	UI.BodyFit(invite, INVITE.W, top + INVITE.WORDS + 18 + GREET.BAND)
	invite:Put(true)
	UI.FadeIn(invite, FADE)
end

function S.Greet()
	if Shy.Bare and Shy.Bare() then return S.Invite() end
	if InCombatLockdown() then
		core:Print("you're in combat. Setup opens after the fight.")
		if not waiting then
			waiting = CreateFrame("Frame")
			waiting:SetScript("OnEvent", function(self)
				self:UnregisterAllEvents()
				if not win.open then S.Greet() end
			end)
		end
		waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	if Clearing(S.Greet) then return end
	-- "Set it up" needed a reload first. Turn on the defaults before making the plan, which reads what is on.
	local mine = Mine()
	if mine.owed then
		mine.owed = nil
		if S.Defaults and not S.Done() then
			S.Defaults()
			win.planned = nil
		end
	end
	-- Make the plan only once, so picks are kept until setup is finished or closed.
	if not win.planned then
		S.Plan(win.plan)
		win.planned, win.owed = true, nil
		wipe(was)   -- S.Open sets the baseline from the new plan
	end
	win.greeted = true
	S.Open(win.open and win.at or S.First(), nil, true)
end

-- Whether the open window's plan turns a game setting on, or nil while it's closed. For pages that draw the result.
function S.Picked(key)
	if not win.open then return nil end
	local game, claimed = win.plan.game, win.plan.claimed
	if not ((claimed and claimed[key]) or (game and game.on and game.pick[key])) then return false end
	for _, def in ipairs(S.Offered()) do
		if def.key == key then return true end
	end
	return false
end

-- The extra pages of a step (steps with `walk = host.id`), in order. Empty unless the step's `walks` is true.
function Walked(host)
	local out = {}
	local ok, on = pcall(Said, host.walks, win.plan)
	if not (ok and on) then return out end
	for _, step in ipairs(steps) do
		if step.walk == host.id and step.Build and not Unoffered(step) then out[#out + 1] = step end
	end
	return out
end

-- Lists a room's pages under its row on the rail, if it has more than one. win.hung: the rooms this was done for.
function Branches()
	local box = win.box
	if not box then return end
	win.hung = win.hung or {}
	for _, room in ipairs(ROOMS.RAIL) do
		local kids = {}
		for _, id in ipairs(win.byRoom[room] or {}) do
			local step = Step(id)
			if step then
				kids[#kids + 1] = { key = id, label = step.title }
				for _, page in ipairs(Walked(step)) do kids[#kids + 1] = { key = page.id, label = page.title } end
			end
		end
		-- Don't change other rooms: the /shy window lists sections under them.
		if #kids > 1 then
			win.hung[room] = true
			box.rail:SetKids(room, kids)
		elseif win.hung[room] then
			win.hung[room] = nil
			box.rail:SetKids(room, nil)
		end
	end
end

-- Fills win.order (all pages in rail order) and win.byRoom (the pages of each room). Returns the extra rows setup adds
-- to the rail, which is none.
function RailRows()
	win.order, win.byRoom = {}, {}
	local by = {}
	for _, group in ipairs(Groups()) do
		for _, step in ipairs(group.steps) do
			if not Unoffered(step) then
				local room = ROOMS.Of(step.id)
				by[room] = by[room] or {}
				table.insert(by[room], step)
			end
		end
	end
	for _, room in ipairs(ROOMS.RAIL) do
		for _, step in ipairs(by[room] or {}) do
			win.byRoom[room] = win.byRoom[room] or {}
			table.insert(win.byRoom[room], step.id)
			win.order[#win.order + 1] = step.id
			for _, page in ipairs(Walked(step)) do win.order[#win.order + 1] = page.id end
		end
	end
	return {}
end

-- Opens setup.
--   at         the id of the step to open on. Home by default
--   asked      opened from Home for this one page, so it goes back to Home when done (S.Walk)
--   greeting   opened by S.Greet
-- win.plan is refilled and never replaced, because the pages keep a reference to it.
function S.Open(at, asked, greeting)
	if Shy.Bare and Shy.Bare() then return S.Invite() end
	if Clearing(function() S.Open(at, asked, greeting) end) then return end
	win.greeting = greeting or nil
	win.from = asked and at or nil
	if at == nil and not win.open then at = S.First() end
	-- If the game closes it, Offer opens setup again and not the invitation.
	win.walked = true
	if not win.open then
		win.back = (Shy.Hub.IsOpen() and not Shy.Hub.Lent()) or win.fromHub == true
		win.spot = not Shy.Hub.Lent() and Shy.Hub.Spot() or win.spot
		-- Keep the plan S.Greet just made, or make a new one.
		if not (win.planned and win.greeted) then
			S.Plan(win.plan)
			win.planned, win.owed = true, nil
			S.Baseline(win.plan, true)
		end
		S.Baseline(win.plan)
		win.at, win.fresh = nil, true
		win.fight = nil
		wipe(win.tabs)
		wipe(win.done)
		-- Only if there's no saved state yet: otherwise the screen already shows picks.
		if win.kept == nil then
			win.kept, win.doneWas, win.wasDone = Worn(), Mine().done, S.Done()
			wipe(took)
			wipe(dropped)
		end
		guest.items, guest.name, guest.words = RailRows(), nil, "Setup"
	end
	local key, tab = Place(at)
	if key and Index(key) then
		if win.open and (key ~= win.at or (tab or 1) ~= (win.tabs[key] or 1)) then Trail.Remember() end
		win.at = key
		win.tabs[key] = tab
	end
	win.open = true
	Shy.ReloadAway()
	local box = Shy.Hub.Lend(guest)
	if not win.box then
		win.box = box
		Build(box)
	end
	win.briefs:Wake()
	Awake(true)
	Branches()
	Lay()
	Show()
end

-- Closes setup without saving. It won't open by itself again this session. back: keep the /shy window open.
function S.Close(back)
	win.away = true
	if invite then invite:Hide() end
	if win.open then Out(back) end
	S.Unstart()
	Shy.ReloadAsk()   -- a reload that waited for setup
end

-- Using a friend's share code counts as being set up, for as long as the character uses the profile made from it.
-- Otherwise setup would open and move the character to another profile. coded: that profile's name.
Shy:On("SHY_SHARE", function()
	local share = Shy.Share
	local trying = share and share.Trying and share.Trying()
	local mine = Mine()
	if trying and trying.mode == "code" then
		if not S.Done() then mine.settled, mine.coded = true, trying.to end
	elseif mine.coded then
		if P.Current() ~= mine.coded then mine.settled = nil end
		mine.coded = nil
	end
end)

-- When setup opens by itself
--
-- At every login until the character is set up, after the game's splash screen and the intro. If the player closes it,
-- it stays closed until the next login.
--
-- The game also closes windows itself (CloseAllWindows): on a loading screen, when you die, and at the start and end of
-- a cinematic. That isn't the player's choice, so setup opens again afterwards. It never opens in a fight, during a
-- cinematic or while dead.

-- After login, wait until Edit Mode's layouts are loaded and no splash screen is open, then SETTLE more seconds.
-- Checked every POLL seconds, for WAIT seconds at most.
local LOGIN = { WAIT = 7, SETTLE = 1, POLL = 0.25 }
function LOGIN.Splash()
	local splash = _G.SplashFrame
	return splash ~= nil and splash:IsShown()
end
function LOGIN.Settled()
	return EditModeManagerFrame ~= nil and EditModeManagerFrame.layoutInfo ~= nil and not LOGIN.Splash()
end
local AFTER = 2  -- seconds to wait after a cinematic, a movie or a loading screen
local ready      -- the wait after login is over
local offer = CreateFrame("Frame")   -- tries again when a fight, a cinematic, a movie or death is over
local AGAIN = { "PLAYER_REGEN_ENABLED", "CINEMATIC_STOP", "STOP_MOVIE", "PLAYER_ENTERING_WORLD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }

-- Whether the character was set up with Recommended or Everything, so S.BROUGHT applies to it. "game" is "Choose your
-- own". Old records have no `start`: then having our nameplates on counts as yes.
local function Brings(mine)
	if mine.start then return mine.start ~= "game" end
	local plates = Shy.addons.Plates
	return plates ~= nil and plates.IsOn ~= nil and plates:IsOn() == true
end

-- The last round of recommendations this character saw.
local function Seen(mine) return mine.round or (mine.done and 1 or 0) end

-- The game settings for Shy.Recommend's card. It offers the ones from a newer round than Seen returns.
--   def.on true or false   recommended on or off
--   def.on nil             never offered
--   def.ask                offered each time its recommendation changes. mine.answered[key]: the last one answered
-- S.CHANGES are all recommended on.
function S.Recommends()
	local mine, list, events = Mine(), {}, {}
	local function Add(def, on)
		local e = {
			round = def.round or 1, key = def.key, label = def.title, off = not on, reload = def.reload ~= nil,
			is = function() return S.Is(def) == on end,
			take = function() return S.Switch(def, on) end,
			back = function() S.Switch(def, not on) end,
		}
		if def.ask then
			mine.answered = mine.answered or {}
			e.open = function() return mine.answered[def.key] ~= on end
			e.answer = function() mine.answered[def.key] = on end
			if def.askOn then events[#events + 1] = def.askOn end
		end
		list[#list + 1] = e
	end
	for _, def in ipairs(S.Offered()) do
		if def.ask then Add(def, S.Recommended(def)) elseif def.on ~= nil then Add(def, def.on) end
	end
	for _, def in ipairs(S.CHANGES) do
		if S.Can(def) then Add(def, true) end
	end
	return {
		list = list, events = events,
		Seen = function() return Seen(mine) end,
		Mark = function() mine.round = ROUND end,
	}
end

-- Turns on new recommended settings from S.BROUGHT, once per round, and says so in chat. The other new ones, and those
-- with `offered`, are offered on Shy.Recommend's card.
local function Remind()
	local mine = Mine()
	if not S.Done() or not Brings(mine) then return end
	local seen = max(mine.brought or 0, Seen(mine))
	if seen >= ROUND then return end
	mine.brought = ROUND
	local brought = {}
	for _, key in ipairs(S.BROUGHT) do brought[key] = true end
	local taken = {}
	for _, def in ipairs(S.Offered()) do
		if S.Recommended(def) and brought[def.key] and not def.offered and (def.round or 1) > seen and not S.Is(def) and S.Take(def) then
			taken[#taken + 1] = def
		end
	end
	if #taken > 0 then
		core:Print(First() .. " has " .. Named(taken, 6) .. " on now, as part of your setup. You can untick "
			.. (#taken == 1 and "it" or "them") .. " on the Game page in /shy.")
	end
end

local function Offer()
	if not ready or win.open or S.Greeting() or InCombatLockdown() or Watching() or UnitIsDeadOrGhost("player") then return end
	if Shy.Brand.Splashing() then return end   -- SHY_SPLASH_OVER offers again
	if LOGIN.Splash() then
		if not LOGIN.hooked then
			LOGIN.hooked = true
			_G.SplashFrame:HookScript("OnHide", function() C_Timer.After(AFTER, Offer) end)
		end
		return
	end
	if S.Done() or win.away then
		offer:UnregisterAllEvents()
		return
	end
	-- While you're away with the screen faded, a window would bring it back. Try again later.
	local I = Shy.Immersion
	if I and I.Depth and I.Depth() > 0 then
		C_Timer.After(AFTER, Offer)
		return
	end
	if win.walked then S.Open() else S.Greet() end
end

offer:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then Offer() else C_Timer.After(AFTER, Offer) end
end)
Shy:On("SHY_SPLASH_OVER", Offer)
-- There's no event when the player skips a movie.
MovieFrame:HookScript("OnHide", function() C_Timer.After(AFTER, Offer) end)

-- Records when the game closes all windows (gameAt): on these events, and when UIParent is shown again.
local closer = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "CINEMATIC_START" }) do closer:RegisterEvent(event) end
closer:SetScript("OnEvent", function() gameAt = GetTime() end)
UIParent:HookScript("OnShow", function()
	gameAt = GetTime()
	C_Timer.After(AFTER, Offer)
end)

Shy:On("SHY_ADDON_LOADED", function(a)
	if a ~= core then return end
	if core.isNew then Book().untouched = true end
	win.away = nil
	ShyCoreDB.setupSpot = nil   -- an old saved value
	RepairDock()
	hooksecurefunc("FCF_SaveDock", DOCK.Saved)
	hooksecurefunc("FCF_StopDragging", DOCK.Dragged)
end)

Shy:On("SHY_LOGIN", function()
	RepairDock()   -- again, now that the chat windows have loaded
	S.Retire()
	Proven()
	local book, mine = Book(), Mine()
	if next(book.chars, (next(book.chars))) then book.untouched = nil end   -- there's a second character
	-- Old records have `asked`. With `round` and without `done`, it means the character already had its screen set up.
	-- `asked` alone means the window was closed.
	if mine.asked then
		if mine.round and not mine.done then mine.settled = true end
		mine.asked = nil
	end
	SetPending()
	win.away, win.walked, win.planned, ready = nil, nil, nil, nil
	if mine.done and not mine.said then Told() end
	if S.Done() then
		C_Timer.After(LOGIN.WAIT, Remind)
		return
	end
	for _, event in ipairs(AGAIN) do offer:RegisterEvent(event) end
	local waited = 0
	local function Wait()
		if LOGIN.Settled() or waited >= LOGIN.WAIT then
			C_Timer.After(LOGIN.SETTLE, function()
				ready = true
				Offer()
			end)
			return
		end
		waited = waited + LOGIN.POLL
		C_Timer.After(LOGIN.POLL, Wait)
	end
	Wait()
end)

-- The nil keeps a command out of the list of commands.
Shy.Command("setup", nil, function() S.Start() end)

-- Forgets that this character was set up, and opens setup again. Changes nothing on the screen.
function S.Fresh()
	if win.open then S.Close() end
	Book().chars[P.Character()] = nil
	Stamps()[P.Character()] = nil
	win.away, win.walked, win.planned = nil, nil, nil
	S.Start()
end
-- Forgets that this character was set up, and keeps setup closed for this session (Shy.Leave).
function S.Forget()
	S.Close()
	Book().chars[P.Character()] = nil
	Stamps()[P.Character()] = nil
end
Shy.Command("setup fresh", nil, function() S.Fresh() end)
Shy.Command("fresh", nil, function() S.Fresh() end)

-- The /shy window's Game room. Without a plan, each row changes the setting right away.
Shy.HubSection("game", function(page, top)
	local list = S.GameList(page, page.width, nil, true)
	Shy.HubPlace(page, list, top)
	if Shy.HubSized then Shy.HubSized(list) end
	return list, function() list:Refresh() end
end)
Shy.HubAhead("game")   -- build it before it's opened

-- The words under Game on the rail. Called twice a second while the window is open, so only make a new string when the
-- counts change.
do
	local said = {}
	Shy.HubBrief("game", function()
		local on, of = 0, 0
		for _, def in ipairs(S.GAME) do
			if S.Recommended(def) and not Owned(def) and not S.Covered(def) and S.Can(def) then
				of = of + 1
				if S.Is(def) then on = on + 1 end
			end
		end
		if said.on ~= on or said.of ~= of then
			said.on, said.of = on, of
			said.words = on == of and "All recommended on" or ("%d of %d recommended on"):format(on, of)
		end
		return said.words
	end)
end

-- An addon was turned on (Shy.Bring): add its steps to the open plan and its pages to the rail.
Shy:On("SHY_JOINED", function()
	local plan = win.plan
	local by = plan and S.planned[plan]
	if not (by and win.planned) then return end
	local joined = false
	for _, step in ipairs(steps) do
		if step.Plan and not by[step] then
			by[step] = true
			joined = true
			local ok, err = pcall(step.Plan, plan)
			if not ok then geterrorhandler()(err) end
		end
	end
	-- Set the new steps' baseline now, before the player can change anything. Later, a pick could end up in the baseline
	-- and wouldn't be saved.
	if joined and next(was) ~= nil then S.Baseline(plan) end
	if win.open and guest then
		guest.items = RailRows()
		Shy.Hub.Retell(guest)
		Branches()
	end
end)
-- An addon was turned off: remove its pages.
Shy:On("SHY_SLEPT", function()
	if win.open and guest then
		guest.items = RailRows()
		Shy.Hub.Retell(guest)
		Branches()
	end
end)
