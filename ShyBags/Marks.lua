-- Item marks. Each mark has a channel. One shows per channel, and the first registered (or `after`) wins.
--   border quality; glow new; tr quest; bl junk or bind on equip; tl upgrade (Gear.lua); top count (Fresh.lua);
--   tint unusable; favorite starred item
-- A test takes an item and returns what to show, or nil. item = { id, quality, count, bound, quest, starter,
--   bind, live, bag, slot (when live), guid, source, over, needed, ahead }
-- The quest mark has three states: needed now (`quest`, `needed`, `starter`), needed later (`ahead`: it can wait in
-- the bank) and no longer needed (`over`). The game only says "quest item". The rest comes from other addons' tests,
-- asked only about this character's items. T:Needed answers "now" or "later" (any other true value counts as "now"),
-- plus an optional number for how soon, used by the sort by type. T:Leftover says yes for a leftover quest item.
--   Marks.Register({ id, channel, after, title, desc, default, with, test, make, show, dim })
--       title, desc: its switch in the settings. with: another mark's id, whose switch it follows instead
--       make(tile) creates custom art once per slot; show(mark, kind) shows it, or hides it when kind is nil
--       dim(mark, alpha) sets the opacity of the custom art. It is below 1 on a slot that doesn't match the search
--   Marks.For(item)        channel -> { id, kind, def } for the enabled marks that apply

local ADDON, ns = ...
local T = ns.T
local Store = ns.Store

local Marks = {}
ns.Marks = Marks

Marks.CHANNELS = { "border", "glow", "tr", "bl", "tl", "top", "tint", "favorite" }

T.defaults.marks = {}   -- mark id -> shown; nil means the mark's default

local list = {}         -- in test order
local byId = {}
local changed = {}      -- refresh listeners
local leftovers = {}    -- other addons' leftover tests
local needs = {}        -- other addons' "a quest needs this" tests

function Marks.Leftover(id, bag, slot)
	for _, test in ipairs(leftovers) do
		local ok, yes = pcall(test, id, bag, slot)
		if ok and yes then return true end
	end
	return false
end

-- Returns "now", "later" or nil, from the first test that says a quest needs it. If that test gives one, also
-- returns how soon its quest comes, as a number to sort by (lower is sooner).
function Marks.Needed(id, bag, slot)
	for _, test in ipairs(needs) do
		local ok, when, soon = pcall(test, id, bag, slot)
		if ok and when then return when == "later" and "later" or "now", type(soon) == "number" and soon or nil end
	end
	return nil
end

-- How the item relates to your quests, as its mark shows it. Returns "now", "later", "over" or nil, and with the
-- first two how soon (Marks.Needed). `quest` means the game calls it a quest item.
local function Standing(id, quest, bag, slot)
	if quest and Marks.Leftover(id, bag, slot) then return "over" end
	local when, soon = Marks.Needed(id, bag, slot)
	if when then return when, soon end
	return quest and "now" or nil
end

-- The same for a live slot, for callers that aren't drawing it (the sort by type).
function Marks.Stands(id, bag, slot)
	local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
	return Standing(id, quest ~= nil and (quest.questID or quest.isQuestItem) and true or false, bag, slot)
end

function Marks.Register(def)
	assert(def.id and def.channel and def.test, "a mark needs an id, a channel and a test")
	if byId[def.id] then return end
	byId[def.id] = def
	local at = #list + 1
	if def.after then
		for index, other in ipairs(list) do
			if other.id == def.after then at = index + 1 end
		end
	end
	table.insert(list, at, def)
	-- A mark registered after the settings were built (another addon's, at login) is added to them.
	if ns.TellMark then ns.TellMark(def) end
end

-- A mark with `with` has no switch. It's on while the mark it names is.
function Marks.IsOn(def)
	def = def.with and byId[def.with] or def
	local set = T.db.marks[def.id]
	if set == nil then return def.default ~= false end
	return set
end

-- The same by id, for marks shown outside a slot (on a door of the window).
function Marks.On(id)
	local def = byId[id]
	return def ~= nil and Marks.IsOn(def)
end

function Marks.SetOn(id, on)
	local def = byId[id]
	T.db.marks[def and def.with or id] = on and true or false
	Marks.Refresh()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function Marks.List() return list end

function Marks.For(item)
	local out = {}
	for _, def in ipairs(list) do
		if not out[def.channel] and Marks.IsOn(def) then
			local kind = def.test(item)
			if kind then out[def.channel] = { id = def.id, kind = kind, def = def } end
		end
	end
	return out
end

function Marks.OnRefresh(fn) changed[#changed + 1] = fn end

-- only: { [bag * 1000 + slot] = true }, the slots whose marks changed. nil means every slot.
function Marks.Refresh(only)
	for _, fn in ipairs(changed) do ns.Guard(fn, only) end
end
-- Another part was turned off or on, so its quest or gear marks go or come back.
Shy:On("SHY_SLEPT", function(a) if a ~= T and not T.asleep then Marks.Refresh() end end)
Shy:On("SHY_JOINED", function() if not T.asleep then Marks.Refresh() end end)

-- Whether a live slot's item is new (picked up since the bags were last opened). False when the answer is secret,
-- since a secret value can't be truth-tested.
function Marks.IsNew(bag, slot)
	local new = C_NewItems.IsNewItem(bag, slot)
	if issecretvalue(new) then return false end
	return new == true
end

-- A live slot as an item, or nil.
function Marks.Item(bag, slot)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if not info or not info.itemID then return nil end
	local item = { id = info.itemID, quality = info.quality, count = info.stackCount, bound = info.isBound,
		noValue = info.hasNoValue, locked = info.isLocked, live = true, bag = bag, slot = slot, guid = Store.Guid(),
		source = (bag >= Enum.BagIndex.CharacterBankTab_1 and "bank") or (bag == Enum.BagIndex.Keyring and "keys") or "bags" }
	local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
	if quest then
		item.starter = (quest.questID and not quest.isActive) and true or false
		item.quest = (item.starter or quest.questID or quest.isQuestItem) and true or false
	end
	local how = Standing(item.id, item.quest, bag, slot)
	if how == "over" then
		item.over, item.starter = true, false
	elseif how then
		if not item.quest then item.needed = true end
		if how == "later" then item.ahead = true end
	end
	local _, _, bind = Store.Fact(item.id)
	item.bind = bind
	return item
end

-- A stored slot string as an item, or nil.
function Marks.Remembered(slot, guid, source)
	local link, count, flags, name = Store.Unpack(slot)
	if not link then return nil end
	local id = Store.ItemID(link)
	local quality, _, bind = Store.Fact(id or 0)
	local item = { id = id, item = link, name = name, quality = quality, count = count, bind = bind, guid = guid, source = source,
		bound = flags:find("b", 1, true) ~= nil, quest = flags:find("[qs]") ~= nil, starter = flags:find("s", 1, true) ~= nil }
	if Marks.Over(item) then
		item.over, item.starter = true, false
	elseif id and needs[1] and guid == Store.Guid() then
		local when = Marks.Needed(id)
		if when and not item.quest then item.needed = true end
		if when == "later" then item.ahead = true end
	end
	return item
end

-- Only this character's stored items. Other characters' quests are unknown.
function Marks.Over(item)
	return item.quest == true and item.id ~= nil and item.guid == Store.Guid() and Marks.Leftover(item.id)
end

Marks.Register({
	id = "quality", channel = "border", title = "Quality",
	desc = "Each slot's border shows the item's quality color. Grays get a dull one.",
	test = function(item)
		local quality = item.quality
		if quality and quality ~= Enum.ItemQuality.Common then return quality end
	end,
})

Marks.Register({
	id = "new", channel = "glow", title = "New items",
	desc = "Anything new since you last opened your bags glows until you point at it.",
	test = function(item)
		return item.live and Marks.IsNew(item.bag, item.slot) or false
	end,
})

-- One switch covers every state: turning off one alone would leave the mark in place.
-- Registered before "starter" and "quest", which it replaces on a leftover.
Marks.Register({
	id = "over", channel = "tr", with = "quest",
	test = function(item) return item.over end,
})

Marks.Register({
	id = "starter", channel = "tr", with = "quest",
	test = function(item) return item.starter end,
})

-- Registered before "quest" and "needed", which it replaces on what can wait.
Marks.Register({
	id = "ahead", channel = "tr", with = "quest",
	test = function(item) return item.ahead end,
})

Marks.Register({
	id = "quest", channel = "tr", title = "Quest marks",
	desc = "Items a quest needs or starts get a quest mark. It's an outline if it can wait, and broken once you can drop it.",
	test = function(item) return item.quest end,
})

Marks.Register({
	id = "needed", channel = "tr", with = "quest",
	test = function(item) return item.needed end,
})

Marks.Register({
	id = "junk", channel = "bl", title = "Junk",
	desc = "Greys and quest leftovers a vendor will buy get a coin.",
	test = function(item)
		if item.over then return item.noValue == false end
		return item.quality == Enum.ItemQuality.Poor and not item.noValue
	end,
})

Marks.Register({
	id = "boe", channel = "bl", title = "Bind on equip",
	desc = "Gear that binds when equipped gets a tag while you can still trade it.",
	test = function(item) return item.bind == Enum.ItemBind.OnEquip and not item.bound end,
})

Marks.Register({
	id = "favorite", channel = "favorite", title = "Favorite",
	desc = "Alt + Right click an item to star it. Favorites sort first and never sell.",
	test = function(item) return Store.IsFavorite(item.id) and true or nil end,
})

-- For other addons.
function T:RegisterMark(def)
	Marks.Register(def)
	Marks.Refresh()
end

-- Also invalidates Room's list, which depends on the leftover tests.
function T:RefreshMarks()
	if ns.Room and ns.Room.Forget then ns.Room.Forget() end
	Marks.Refresh()
end

function T:Leftover(test)
	leftovers[#leftovers + 1] = test
	self:RefreshMarks()
end

function T:Needed(test)
	needs[#needs + 1] = test
	self:RefreshMarks()
end

-- Whether one of your quests needs the item in that slot, now or later. A leftover from a finished quest isn't needed.
function T:QuestNeeds(id, bag, slot)
	local when = Marks.Stands(id, bag, slot)
	return when == "now" or when == "later"
end
