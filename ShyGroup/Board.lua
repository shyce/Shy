-- LFM and LFG posts seen in chat channels: one per player, replaced by a
-- repost, expired after `expire` minutes. Secret chat lines are skipped.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local Bd = {}
ns.Board = Bd

Bd.posts = {}        -- newest first
local byName = {}
local PruneLater

function Bd.Get(name)
	return byName[name]
end

-- The zone a post came from: a channel of the game's own (zoneChannelID) named for the zone you're in, as General
-- and LocalDefense are ("2. General - Elwynn Forest"). Its name is that zone's when the post comes, and it stays the
-- post's when you move on. Trade's place is no zone ("City"), and LookingForGroup names none.
local function ZoneOf(channelName, zoneChannelID)
	local Zone = Shy.Zone
	if not Zone or issecretvalue(zoneChannelID) or issecretvalue(channelName) then return nil end
	if type(zoneChannelID) ~= "number" or zoneChannelID <= 0 or type(channelName) ~= "string" then return nil end
	local place = channelName:match(" %- (.+)$")
	local map = place and Zone.Named(place)
	if not map or map ~= Zone.Named(GetZoneText()) then return nil end
	return place
end
Bd.ZoneOf = ZoneOf

local function OnChannel(text, sender, channel, guid, channelName, zoneChannelID)
	if issecretvalue(text) or issecretvalue(sender) then return end
	if T.db.skipChannels[channel] then return end
	local name = ns.Short(sender)
	if name == ns.Me() then return end

	local class, level
	if guid and canaccessvalue(guid) and guid ~= "" then
		local _
		_, class, _, _, _, _, _, level = GetPlayerInfoByGUID(guid)
	end
	local parsed = ns.Parse.Message(text, level, UnitLevel("player"))
	if not parsed then return end

	local post = byName[name]
	if post then
		for i, other in ipairs(Bd.posts) do
			if other == post then
				table.remove(Bd.posts, i)
				break
			end
		end
	else
		post = { name = name, first = time() }
		byName[name] = post
	end
	post.text = Shy.UI.PlainText(text)
	post.foreign = ns.Parse.Foreign(post.text, GetLocale())
	post.kind, post.keys, post.roles = parsed.kind, parsed.keys, parsed.roles
	post.count, post.size = parsed.count, parsed.size
	post.class, post.level, post.guid = class or post.class, level or post.level, guid
	post.channel, post.last = channel, time()
	post.zone = ZoneOf(channelName, zoneChannelID)
	table.insert(Bd.posts, 1, post)
	ns.Changed()
	PruneLater()
end

-- Posts go when nobody reposts them in time, or when you stop reading their channel.
local function Prune()
	local cutoff = time() - T.db.expire * 60
	local skip = T.db.skipChannels
	local removed = false
	for i = #Bd.posts, 1, -1 do
		local post = Bd.posts[i]
		if post.last < cutoff or skip[post.channel] then
			table.remove(Bd.posts, i)
			byName[post.name] = nil
			removed = true
		end
	end
	if removed then ns.Changed() end
end
Bd.Prune = Prune

-- Looked over every 15 seconds while the board holds a post; empty, nothing waits.
local PRUNE = 15
local pruning = false
local Due
Due = Shy.Clocked("group: old posts let go", function()
	pruning = false
	Prune()
	if Bd.posts[1] then
		pruning = true
		C_Timer.After(PRUNE, Due)
	end
end)
function PruneLater()
	if pruning then return end
	pruning = true
	C_Timer.After(PRUNE, Due)
end
Bd.Pruning = function() return pruning end

-- Foreign posts are stored but hidden, so the option applies live.
function Bd.Readable(post)
	return not post.foreign or not T.db.myLanguage
end

-- Whether one dungeon, raid or zone is for this level (or anyone from `level` to `top`), as the game decides.
function Bd.ForLevel(d, level, top)
	return D.Fits(d, level, top)
end

-- A post that names nothing always fits.
function Bd.FitsLevel(post, level, top)
	if #post.keys == 0 then return true end
	for _, key in ipairs(post.keys) do
		local d = D.byKey[key]
		if d and Bd.ForLevel(d, level, top) then return true end
	end
	return false
end

-- Whether someone's own level is in a range: one not known always is.
function Bd.InRange(level, low, high)
	return level == nil or (level >= low and level <= high)
end

-- A chat group that named no roles may need any; a Group Finder group
-- (post.have set) lists its open roles exactly.
function Bd.HasRole(post, role)
	if next(post.roles) then return post.roles[role] or false end
	if post.kind == "lfg" then return D.CanFill(post.class, role) end
	return post.have == nil
end

function Bd.About(post, key)
	for _, k in ipairs(post.keys) do
		if k == key then return true end
	end
	return false
end

-- "Deadmines", "Scarlet Library +2": the game's short name where it has one.
function Bd.DungeonText(post)
	local first = post.keys[1] and D.byKey[post.keys[1]]
	if not first then return nil end
	local name = first.short or first.name
	if #post.keys == 1 then return name end
	return name .. " +" .. (#post.keys - 1)
end

function Bd.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("CHAT_MSG_CHANNEL")
	events:SetScript("OnEvent", function(_, _, text, sender, _, channelName, _, _, zoneChannelID, _, channel, _, _, guid)
		OnChannel(text, sender, channel, guid, channelName, zoneChannelID)
	end)
end
