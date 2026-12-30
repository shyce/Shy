-- Account-wide data (ShyBagsStore). It's separate from settings so profiles never touch it.
--   ShyBagsStore = { version, chars = { [guid] = character }, items = { [itemID] = "quality;level;bind;name" },
--       checks = { [id] = { ok, at, note } }, favorites = { [itemID] = true } }
--   character = { name, surname, realm, class, race, sex, faction, level, seen, money, moneyAt,
--       race: the race ID; sex: 2 male, 3 female
--       bags = { at = time, [bag] = { slot, ... } } }     the key ring is bag -1
--   slot = "<item>;<count>[;<flags>[;<name>]]", "" when empty
--     <item>   the link after "item:" minus linker level, spec and source context and trailing colons,
--              so identical items compare equal and "item:" .. <item> is a link again
--     <flags>  b bound, q quest item, s starts a quest
--     <name>   only when it differs from the base name ("... of the Monkey")
-- `items` caches what the client may not have loaded for another character's items.
-- A store written by a newer version is left untouched. This session works on a copy.

local ADDON, ns = ...
local T = ns.T

local Store = {}
ns.Store = Store

local VERSION = 1
local STEPS = {}       -- [version] = function(db): migration to that version

local db               -- ShyBagsStore, or a copy of a newer one
local me, myGuid       -- this character
local newer = false
local fresh = {}       -- itemID -> base name, once the client has loaded it
local asked = {}       -- itemID -> load requested
local byName = {}      -- base name -> itemID, built lazily from db.items

-- Cached by link: a bag or bank read asks for every slot, and the same links come up again and again.
local strung = { by = {}, n = 0, MOST = 512 }
if Shy.Memory then
	Shy.Memory.Cache("bags: item strings by link", function()
		wipe(strung.by)
		strung.n = 0
	end, function() return strung.n end)
end
local ItemString
function Store.ItemString(link)
	local said = strung.by[link]
	if said == nil then
		if strung.n >= strung.MOST then
			wipe(strung.by)
			strung.n = 0
		end
		said = ItemString(link) or false
		strung.by[link], strung.n = said, strung.n + 1
	end
	return said or nil
end

function ItemString(link)
	local body = link:match("|Hitem:([^|]+)|h") or link:match("^item:(.+)$")
	if not body then return nil end
	local fields, n = {}, 0
	for field in (body .. ":"):gmatch("([^:]*):") do
		n = n + 1
		fields[n] = field
	end
	-- Fields 9, 10 and 12: linker level, spec and source context.
	if n >= 9 then fields[9] = "" end
	if n >= 10 then fields[10] = "" end
	if n >= 12 then fields[12] = "" end
	return (table.concat(fields, ":", 1, n):gsub(":+$", ""))
end

function Store.Pack(item, count, flags, name)
	local s = item .. ";" .. (count or 1)
	if name then return s .. ";" .. (flags or "") .. ";" .. name end
	if flags and flags ~= "" then return s .. ";" .. flags end
	return s
end

-- Returns item, count, flags, name; nil for an empty slot.
function Store.Unpack(slot)
	if not slot or slot == "" then return nil end
	local item, count, flags, name = slot:match("^([^;]*);(%d+);?([^;]*);?(.*)$")
	if not item then return nil end
	return item, tonumber(count), flags, name ~= "" and name or nil
end

function Store.ItemID(item)
	return tonumber(item:match("^(%d+)"))
end

function Store.Link(item)
	return "item:" .. item
end

function Store.Learn(id, quality, level, bind, name)
	db.items[id] = (quality or "") .. ";" .. (level or "") .. ";" .. (bind or "") .. ";" .. (name or "")
	if name and name ~= "" then byName[name] = id end
end

-- Returns an itemID whose cached base name matches `name`, or nil.
function Store.FindByName(name)
	if not name or name == "" then return nil end
	local id = byName[name]
	if id and db.items[id] then return id end
	for itemID, s in pairs(db.items) do
		local _, _, _, itemName = s:match("^(%d*);(%d*);(%d*);(.*)$")
		if itemName and itemName ~= "" then
			byName[itemName] = itemID
			if itemName == name then id = itemID end
		end
	end
	return id
end

-- Returns quality, required level, bind, name; nil where unknown.
function Store.Fact(id)
	local s = db.items[id]
	if not s then return nil end
	local quality, level, bind, name = s:match("^(%d*);(%d*);(%d*);(.*)$")
	return tonumber(quality), tonumber(level), tonumber(bind), name ~= "" and name or nil
end

-- Records an item. Returns its base name once the client has it. Until then it requests the load.
function Store.Note(id, quality, name)
	if fresh[id] then return fresh[id] end
	local base, _, q, _, level, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(id)
	if base then
		fresh[id] = base
		Store.Learn(id, q, level, bind, base)
		return base
	end
	if not db.items[id] then Store.Learn(id, quality, nil, nil, name) end
	if not asked[id] then
		asked[id] = true
		C_Item.RequestLoadItemDataByID(id)
	end
end

function Store.Me() return me end
function Store.Guid() return myGuid end
function Store.Char(guid) return db.chars[guid] end
function Store.IsNewer() return newer end

-- "First Surname".
function Store.Name(c)
	if c.surname and c.surname ~= "" then
		return c.name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. c.surname
	end
	return c.name
end

-- Your realm's ruleset while the game hasn't given the realm name yet. Uses this character's last realm, or else
-- another of yours on that realm (sorted by GUID, so the answer is always the same).
local function Ruleset()
	if me and me.realm and me.realm ~= "" then return Shy.Ruleset(me.realm) end
	local mine, guids = Shy.RealmOf(myGuid), {}
	for guid, c in pairs(db.chars) do
		if c.realm and c.realm ~= "" and Shy.RealmOf(guid) == mine then guids[#guids + 1] = guid end
	end
	table.sort(guids)
	return guids[1] and Shy.Ruleset(db.chars[guids[1]].realm) or nil
end

-- { guid, char } for each character on your realm (Shy.SameServer; only your faction on a PvP realm). This
-- character first, then by level, gold and name. Rebuilt only when something it's made from may have changed.
-- Every count and tooltip asks for it. Read it, don't change it.
local listed = { list = {} }
local function Before(a, b)
	if (a.guid == myGuid) ~= (b.guid == myGuid) then return a.guid == myGuid end
	local al, bl = a.char.level or 0, b.char.level or 0
	if al ~= bl then return al > bl end
	local ag, bg = a.char.money or 0, b.char.money or 0
	if ag ~= bg then return ag > bg end
	local an, bn = Store.Name(a.char), Store.Name(b.char)
	if an ~= bn then return an < bn end
	return a.guid < b.guid
end

local function Unlist() listed.stamp = nil end
Store.Unlist = Unlist

-- Checks the count and that each listed character is still the stored one, so one added or removed is noticed.
local function Kept(ruleset)
	if not listed.stamp or listed.ruleset ~= ruleset or listed.me ~= myGuid then return false end
	local n = 0
	for _ in pairs(db.chars) do n = n + 1 end
	if n ~= listed.chars then return false end
	for _, entry in ipairs(listed.list) do
		if db.chars[entry.guid] ~= entry.char then return false end
	end
	return true
end

function Store.List()
	local ruleset = Shy.Ruleset() or Ruleset()
	if Kept(ruleset) then return listed.list end
	local list, n = {}, 0
	for guid, c in pairs(db.chars) do
		n = n + 1
		if guid == myGuid or Shy.SameServer(guid, c, ruleset) then list[#list + 1] = { guid = guid, char = c } end
	end
	table.sort(list, Before)
	listed.list, listed.stamp, listed.ruleset, listed.me, listed.chars = list, true, ruleset, myGuid, n
	return list
end

-- Never forgets the current character.
function Store.Forget(guid)
	if guid == myGuid or not db.chars[guid] then return false end
	db.chars[guid] = nil
	Unlist()
	Shy:Fire("SHY_BAGS_SCANNED", guid, "forgotten")
	return true
end

-- Stamps a source of this character as just read.
function Store.Touch(source)
	if not me then return end
	if type(me[source]) == "table" then me[source].at = ns.Now() end
	Unlist()
	Shy:Fire("SHY_BAGS_SCANNED", myGuid, source)
end

function Store.Verdict(id, ok, note)
	db.checks[id] = { ok = ok, at = ns.Now(), note = note }
end

function Store.Checks() return db.checks end

function Store.IsFavorite(id)
	if not db or type(id) ~= "number" or issecretvalue(id) then return false end
	return db.favorites[id] == true
end

function Store.Favorites()
	return db and db.favorites or {}
end

function Store.FavoriteCount()
	if not db then return 0 end
	local n = 0
	for _ in pairs(db.favorites) do n = n + 1 end
	return n
end

function Store.SetFavorite(id, on)
	if not db or type(id) ~= "number" or issecretvalue(id) then return false end
	local want = on and true or nil
	if db.favorites[id] == want then return false end
	db.favorites[id] = want
	if ns.Tile and ns.Tile.Restyle then ns.Tile.Restyle() end
	if T.RefreshMarks then T:RefreshMarks() end
	if ns.Window and ns.Window.Refresh then
		local query = ns.Window.Query and ns.Window.Query() or ""
		local sorted = ns.Order and ns.Order.Now and ns.Order.Now() == "type"
		if query ~= "" or sorted or (ns.Room and ns.Room.On()) then ns.Window.Refresh() end
	end
	Shy:Fire("SHY_BAGS_FAVORITES", id, want == true)
	return true
end

function Store.ToggleFavorite(id)
	local on = not Store.IsFavorite(id)
	Store.SetFavorite(id, on)
	return on
end

function T:IsFavorite(id) return Store.IsFavorite(id) end
function T:SetFavorite(id, on) return Store.SetFavorite(id, on) end
function T:ToggleFavorite(id) return Store.ToggleFavorite(id) end

-- Drops cached facts for items nobody holds, has in the mail or has listed.
local function Sweep()
	local held = {}
	local function Slots(list)
		for _, slot in ipairs(list) do
			local item = Store.Unpack(slot)
			if item then held[Store.ItemID(item) or 0] = true end
		end
	end
	local function Bags(source)
		if not source then return end
		for _, list in pairs(source) do
			if type(list) == "table" then Slots(list) end
		end
	end
	for _, c in pairs(db.chars) do
		Bags(c.bags)
		Bags(c.bank)
		for _, row in ipairs(c.mail and c.mail.rows or {}) do Slots(row.items or {}) end
		for _, auction in ipairs(c.auctions or {}) do
			if auction.item then held[Store.ItemID(auction.item) or 0] = true end
		end
	end
	for id in pairs(db.items) do
		if not held[id] then db.items[id] = nil end
	end
end

function Store.Open()
	ShyBagsStore = ShyBagsStore or {}
	db = ShyBagsStore
	local version = db.version or 0
	if version > VERSION then
		newer = true
		db = Shy.CopyTable(db)
	else
		for step = version + 1, VERSION do
			if STEPS[step] then STEPS[step](db) end
		end
		db.version = VERSION
	end
	db.chars, db.items, db.checks, db.favorites = db.chars or {}, db.items or {}, db.checks or {}, db.favorites or {}
	wipe(byName)
end

-- Your realm's name, once the game gives it. Early in a session it may still be empty, and an empty one never
-- replaces a known one.
function Store.Realm(c)
	local realm = GetRealmName()
	if type(realm) == "string" and not issecretvalue(realm) and realm ~= "" then c.realm = realm end
end

-- Nothing is stored until the player's GUID is readable.
function Store.Login()
	local guid = UnitGUID("player")
	if guid == nil or issecretvalue(guid) then return end
	local c = db.chars[guid] or {}
	db.chars[guid] = c
	local name, surname = UnitNameUnmodified("player")
	if name and not issecretvalue(name) then
		c.name = name
		c.surname = (surname and not issecretvalue(surname) and surname ~= "") and surname or nil
	end
	c.name = c.name or "?"
	local _, class = UnitClass("player")
	if class and not issecretvalue(class) then c.class = class end
	local _, _, race = UnitRace("player")
	if race and not issecretvalue(race) then c.race = race end
	local sex = UnitSex("player")
	if sex and not issecretvalue(sex) then c.sex = sex end
	Store.Realm(c)
	c.ruleset = nil   -- older versions saved this from an empty realm name
	c.faction = UnitFactionGroup("player")
	c.level = UnitLevel("player")
	c.seen = ns.Now()
	me, myGuid = c, guid
	Unlist()
	if newer then
		T:Print("saved data is from a newer ShyBags. Nothing new is saved until you update.")
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, a, b)
	if not db then return end
	if event == "ITEM_DATA_LOAD_RESULT" then
		if asked[a] and b then
			asked[a] = nil
			Store.Note(a)
		end
	elseif event == "PLAYER_LEVEL_UP" then
		if me then me.level = a end
		Unlist()
	elseif event == "PLAYER_ENTERING_WORLD" then
		if me then Store.Realm(me) end
		Unlist()
	else
		ns.Guard(Sweep)
	end
end)
-- Anything scanned for a character can move it in the list, like its gold or a letter sent to it.
Shy:On("SHY_BAGS_SCANNED", Unlist)
