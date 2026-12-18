-- Shares which blessing each person wants between copies of ShyBuffs. GroupBuffs.lua (Suits) reads it.
--
-- Messages, after the addon prefix:
--   wish kings,might,wisdom   the blessings you want, best first
--   wish?                     asks for theirs. Answered by whisper.
--
-- Nothing is sent while you're solo.

local ADDON, ns = ...
local T = ns.T

local W = {}
ns.Wish = W

local SETTLE = 2       -- seconds a change waits, so a burst of changes sends once
local ANSWER = { 0.5, 2 }   -- random delay before answering, so a raid doesn't reply all at once
local RETRY = 2        -- seconds before retrying a send the game held back
local ASK_AGAIN = 600  -- seconds before a stranger is asked again
local FORGET = 3600    -- seconds a stranger's wish is kept

local KNOWN = { kings = true, might = true, wisdom = true }

local heard = {}       -- full name -> { list, at }
local asked = {}       -- stranger's full name -> when they were asked
local said             -- what you last sent to the group
local members = {}     -- full names in your group
local pending

local function Now() return GetTime() end

-- The known blessings in a message, or nil if none.
local function Parse(text)
	local list, seen = {}, {}
	for kind in text:gmatch("[^,]+") do
		if KNOWN[kind] and not seen[kind] then
			seen[kind] = true
			list[#list + 1] = kind
		end
		if #list >= 3 then break end
	end
	return #list > 0 and list or nil
end

-- What someone said they'd like, best first; nil if they didn't.
function W.Of(unit)
	if not unit or unit == "player" then return nil end
	local name = ns.GroupBuffs.FullName(unit)
	local got = name and heard[name]
	if not got then return nil end
	if not members[name] and Now() - got.at > FORGET then
		heard[name] = nil
		return nil
	end
	return got.list
end

-- Yours: your pick first, then the rest in your spec's order.
function W.Mine()
	return ns.GroupBuffs.Suits("player")
end

local function Group()
	return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
end

local function Send(text, channel, target)
	if Shy.commDeaf then return end
	local how, why = Shy.CommSaid(T:SendComm(text, channel, target))
	if how == "later" then
		C_Timer.After(RETRY, function() T:SendComm(text, channel, target) end)
	end
	return how, why
end

local function Line()
	return "wish " .. table.concat(W.Mine(), ",")
end

-- Sends yours to the group if it changed. With `ask`, always sends it and asks for theirs too.
local function Say(ask)
	local channel = Group()
	if not channel then
		said = nil
		return
	end
	local line = Line()
	if ask or line ~= said then
		said = line
		Send(line, channel)
	end
	if ask then Send("wish?", channel) end
end

-- Call when yours changes. Sends once, after SETTLE.
function W.Changed()
	if pending then return end
	pending = true
	C_Timer.After(SETTLE, function()
		pending = false
		Say(false)
	end)
	Shy:Fire("SHY_BUFFS_WISH")
end

local function Roster()
	local was = next(members) ~= nil
	wipe(members)
	local prefix, count = IsInRaid() and "raid" or "party", GetNumGroupMembers()
	for i = 1, count do
		local name = ns.GroupBuffs.FullName(prefix .. i)
		if name then members[name] = true end
	end
	local now = next(members) ~= nil
	if now and not was then
		C_Timer.After(SETTLE, function() Say(true) end)
	elseif not now then
		said = nil
	end
end

-- A friendly player you target from outside your group. Paladins ask them now and then.
function W.Target(unit)
	if not unit or not ns.GroupBuffs.Yours(ns.GroupBuffs.BLESSING) then return end
	local name = ns.GroupBuffs.FullName(unit)
	if not name or members[name] or heard[name] then return end
	local last = asked[name]
	if last and Now() - last < ASK_AGAIN then return end
	asked[name] = Now()
	Send("wish?", "WHISPER", name)
end

function W.Heard(body, sender, channel)
	if issecretvalue(body) or issecretvalue(sender) or Shy.IsMe(sender) then return end
	local name = Ambiguate(sender, "none")
	if body == "wish?" then
		-- Always answer by whisper. Your group already got yours when you joined.
		local wait = ANSWER[1] + math.random() * (ANSWER[2] - ANSWER[1])
		C_Timer.After(wait, function() Send(Line(), "WHISPER", sender) end)
		return
	end
	local text = body:match("^wish (.+)$")
	if not text then return end
	if channel == "WHISPER" and not members[name] and not asked[name] then return end
	local list = Parse(text)
	if not list then return end
	local got = heard[name]
	if got and table.concat(got.list, ",") == table.concat(list, ",") then
		got.at = Now()
		return
	end
	heard[name] = { list = list, at = Now() }
	Shy:Fire("SHY_BUFFS_WISH", name)
end

function W.Start()
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:SetScript("OnEvent", Roster)
	Roster()
	Shy:On("SHY_BUILD", W.Changed)
	Shy:On("SHY_THREAT_ROLE", W.Changed)
end

-- For tests.
function W.Forget()
	wipe(heard)
	wipe(asked)
	wipe(members)
	said = nil
end
