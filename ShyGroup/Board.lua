-- Looking-for-group posts read from chat channels. Each player has one, and a newer post replaces it. Posts are dropped
-- after `expire` minutes. Secret messages can't be read, so they're skipped.
--
-- Search.lua makes Group Finder listings in the same shape, with `finder` set, so the functions here take both.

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

-- Returns the zone a post came from, or nil. Only channels named after your zone tell us, like
-- "2. General - Elwynn Forest". Trade says "City" and LookingForGroup says nothing.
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

-- Drops old posts, and posts from channels you've stopped reading.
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

-- Prune runs on a timer, but only while there are posts.
local PRUNE = 15   -- seconds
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

-- Foreign posts are kept and hidden here, so changing the setting works on posts you already have.
function Bd.Readable(post)
	return not post.foreign or not T.db.myLanguage
end

function Bd.ForLevel(d, level, top)
	return D.Fits(d, level, top)
end

-- True if any place it names suits these levels, or if it names none.
function Bd.FitsLevel(post, level, top)
	if #post.keys == 0 then return true end
	for _, key in ipairs(post.keys) do
		local d = D.byKey[key]
		if d and Bd.ForLevel(d, level, top) then return true end
	end
	return false
end

-- True if the level is unknown.
function Bd.InRange(level, low, high)
	return level == nil or (level >= low and level <= high)
end

-- Returns whether a group wants this role, or a player offers it. With no roles in the post, a player counts for any
-- their class can play, and a chat group counts for any.
function Bd.HasRole(post, role)
	if next(post.roles) then return post.roles[role] or false end
	if post.kind == "lfg" then return D.CanFill(post.class, role) end
	return post.have == nil   -- a Group Finder group with no open roles is full
end

-- Returns whether a post names this place.
function Bd.About(post, key)
	for _, k in ipairs(post.keys) do
		if k == key then return true end
	end
	return false
end

-- Returns "Deadmines", or "Deadmines +2" if the post names two more. nil if it names none.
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
