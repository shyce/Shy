-- Bag space.
--   - The "sell" errand shows when your bags are nearly full. It leads to the nearest vendor, and with ShyBags a
--     click opens your bags with the cheapest items lit so you can drop them.
--   - When a quest item or reward won't fit, a chat line names the cheapest item, and the card warns you beforehand.
--   - A small panel under the game's delete dialog says which quest still needs the item.
--   - ShyBags learns from here which items your quests need (Keep, further down).
-- ShyBags is optional. Without it, item values aren't known and the errand only shows near a vendor.
--
-- Free slots only count ordinary bags, not quivers or profession bags.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R = ns.Data, ns.World, ns.Log, ns.Route
local UI = Shy.UI

local Bags = {}
ns.Bags = Bags

T.defaults.bags = {
	sell = true,             -- the errand
	room = true,             -- the chat line and the card's warning
}

local BACKPACK, LAST_BAG = 0, 4    -- Enum.BagIndex.Backpack to Bag_4
local LOW_SHARE, LOW_LEAST = 0.1, 2   -- nearly full: this share of the slots free, or this many if that's more
local LISTED = 800           -- yards: how close a vendor must be for a row when bags are nearly full
local LISTED_FULL = 2500     -- the same when they're full
local FULL_REACH = 300       -- yards: when bags are full, a vendor this close counts as on the way
local TOLD_EVERY = 8         -- seconds between chat lines about bag space

local free, total, stale = 0, 0, true
local put = false            -- true after "Not now", until there's room again
local shop                   -- the vendor the row last led to, or false for none. Kept through combat
local told = -TOLD_EVERY     -- GetTime() of the last chat line

local function Shy_Bags()
	local bags = Shy.addons.Bags
	return bags and bags.Room and bags.Cheapest and bags.MakeRoom and bags.Sort and bags or nil
end

local function Count()
	stale = false
	local shy = Shy_Bags()
	if shy then
		free, total = shy:Room()
		free, total = free or 0, total or 0
		return
	end
	free, total = 0, 0
	for bag = BACKPACK, LAST_BAG do
		local open, family = C_Container.GetContainerNumFreeSlots(bag)
		if family == 0 then
			free = free + (open or 0)
			total = total + C_Container.GetContainerNumSlots(bag)
		end
	end
end

-- Free and total slots in ordinary bags.
function Bags.Free()
	if stale then Count() end
	return free, total
end

local function Low(slots)
	return math.max(LOW_LEAST, math.floor(slots * LOW_SHARE))
end

-- The cheapest item you could drop: { name, link, value, ... }, or nil. Needs ShyBags.
local function Cheapest()
	local shy = Shy_Bags()
	return shy and shy:Cheapest(1)[1] or nil
end

local function Sellable()
	local shy = Shy_Bags()
	return shy ~= nil and shy:Sellable()
end

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- The vendor errand

-- Every friendly vendor position: { npc, map, x, y, continent, north, west }.
local vendors, vendorsFor, vendorsAt
local function Vendors()
	local side = L.Side()
	if vendorsFor ~= side or vendorsAt ~= D.shopsVersion then
		vendors, vendorsFor, vendorsAt = {}, side, D.shopsVersion
		local seen = {}
		for _, kind in ipairs({ "vendor", "repair" }) do
			for _, id in ipairs(D.Town(kind)) do
				local npc = not seen[id] and D.Npc(id)
				seen[id] = true
				for _, place in ipairs(npc and L.Friendly(npc) and npc.places or {}) do
					for i = 1, place.dungeon and 0 or #place.points, 2 do
						local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
						if north then
							vendors[#vendors + 1] = { npc = npc, map = place.map, x = place.points[i], y = place.points[i + 1],
								continent = continent, north = north, west = west }
						end
					end
				end
			end
		end
	end
	return vendors
end

local function Nearest()
	if not W.Known() then return nil end
	local best, least
	for _, at in ipairs(Vendors()) do
		if at.continent == W.continent then
			local yards = W.Between(W.north, W.west, at.north, at.west)
			if not least or yards < least then best, least = at, yards end
		end
	end
	return best, least
end

-- The "sell" errand.
local function Find(lead)
	if not T.db.bags.sell then return nil end
	local open, slots = Bags.Free()
	if slots == 0 then return nil end
	local low = Low(slots)
	if open > low then
		put, shop = false, nil
		return nil
	end
	if put then return nil end
	local shy = Shy_Bags()
	-- Nothing you could sell or drop.
	if shy and not Cheapest() then return nil end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local at, yards = Nearest()
	local passing = at ~= nil and not busy and R.Passing("sell", at.map, at.x, at.y, lead, open == 0 and FULL_REACH or nil)
	if busy and shop ~= nil then
		-- Keep the same vendor, so the row doesn't change with every pull.
		at = shop or nil
	else
		if at and ((not passing and yards > (open == 0 and LISTED_FULL or LISTED)) or (shy and not Sellable())) then at, passing = nil, false end
		if not busy then shop = at or false end
	end
	-- With ShyBags there's still a row without a vendor, because you can drop things anywhere.
	if not at and not shy then return nil end
	local who = at and (at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name) or nil
	local left = open == 0 and "bags full" or ("%d slot%s left"):format(open, open == 1 and "" or "s")
	local full = open == 0 and "BAGS FULL" or "BAGS NEARLY FULL"
	local function Sort()
		shy:Sort("worth")
	end
	local function Drop()
		shy:MakeRoom({ need = low + 1, why = open == 0 and "Your bags are full" or "Your bags are nearly full" })
	end
	local title, caption, lines, todo
	if not shy then
		title, caption, lines = "Sell: " .. left, full .. "  \194\183  SELL HERE", { who }
		todo = { { glyph = "coin", lit = true, text = "Sell what you don't need" } }
	elseif at then
		title, caption = "Make room: " .. left, full .. "  \194\183  SELL OR DROP"
		lines = { who, "Sell here, or click to drop the cheapest" }
		todo = { { glyph = "coin", lit = true, text = "Sell what you don't need" },
			{ glyph = "bag", text = "Or click to drop the cheapest" } }
	else
		title, caption = "Make room: " .. left, full .. "  \194\183  DROP SOMETHING"
		lines = { "No shop nearby", "Click to drop the cheapest" }
		todo = { { glyph = "bag", lit = true, text = "Click to drop the cheapest" },
			{ quiet = true, indent = 2, text = "No shop is near. Sell at the next one you pass." } }
	end
	todo[#todo + 1] = { quiet = true, indent = 2, text = "Quest items and rewards need a free slot." }
	return {
		title = title,
		lines = lines,
		caption = caption,
		map = at and at.map, x = at and at.x, y = at and at.y, thing = at and at.npc, who = at and at.npc.name,
		mark = "sell",
		first = passing or nil,
		click = shy and Drop or nil,
		hover = function()
			return {
				{ title = "To do", rows = todo },
				{ title = "Room", rows = { { glyph = "bag", text = ("%d of %d slots free"):format(open, slots) } },
					bar = { have = (slots - open) / slots } },
			}
		end,
		tip = function(tip)
			tip:AddLine(("%d of %d slots free."):format(open, slots), 1, 1, 1)
			if shy then tip:AddLine(at and "Sell at a shop, or click to drop the cheapest." or "Click to drop the cheapest.", 1, 1, 1, true) end
			tip:AddLine("Quest items and rewards need a free slot.", 0.6, 0.6, 0.6, true)
		end,
		menu = function(root)
			if shy then root:CreateButton("Sort my bags", Sort):SetDetail("least worth first") end
			if at then
				root:CreateButton("Find another vendor", function()
					D.NoteShop(at.npc.id, D.NO_SHOP, true)
					ns.Refresh()
				end):SetDetail(("%s won't buy"):format(at.npc.name))
			end
			ns.NotNow(root, "until they fill up again", function()
				put = true
				ns.Refresh()
			end)
		end,
	}
end

-- Who is a vendor
-- The data can't say for sure, so this notes what each NPC offers when you talk to them. A merchant window means a
-- vendor. Gossip without a shop option, or a quest window without gossip, means they aren't one.

local BROWSE = 132060        -- the icon of a gossip option that opens a shop (VendorGossipIcon)
local gossiped = {}          -- [npc] = true once their gossip window has opened this session

local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	return kind == "Creature" and tonumber(id) or nil
end

-- Whether the open gossip window has a shop option. An icon that can't be read counts as one.
local function Browses()
	for _, option in ipairs(C_GossipInfo.GetOptions()) do
		local icon = option.overrideIconID or option.icon
		if icon == nil or issecretvalue(icon) or icon == BROWSE then return true end
	end
	return false
end

local function Shop(event)
	local id = Talker()
	if not id then return end
	local what
	if event == "MERCHANT_SHOW" then
		what = CanMerchantRepair() and D.REPAIRS or D.SHOP
	elseif event == "GOSSIP_SHOW" then
		gossiped[id] = true
		if not Browses() then what = D.NO_SHOP end
	elseif not gossiped[id] then
		what = D.NO_SHOP
	end
	if what and D.NoteShop(id, what) then ns.Refresh() end
end

-- No room for a quest

-- Prints `why` with the cheapest item, and lights the items to drop in ShyBags until `need` slots are free.
local function Tell(need, why)
	if not T.db.bags.room then return end
	local shy = Shy_Bags()
	local lit = shy and shy:MakeRoom({ need = need, why = why }) or nil
	if GetTime() - told < TOLD_EVERY then return end
	told = GetTime()
	local least = lit and lit[1] or Cheapest()
	if least and (least.value or 0) == 0 then
		T:Print(("%s. %s is from a finished quest, so you can toss it."):format(why, least.link or least.name or "?"))
	elseif least then
		T:Print(("%s. Cheapest item in your bags: %s (%s)."):format(why, least.link or least.name or "?", Coins(least.value or 0)))
	else
		T:Print(why .. ".")
	end
end

-- Whether you get an item for accepting the quest. A goal of kind "s" is an item the quest needs but doesn't count.
local function Gives(quest)
	for _, token in ipairs(quest and quest.goals or {}) do
		if token.kind == "s" then return true end
	end
	return false
end

-- Whether an error message says your bags are full.
local function NoRoom(message)
	if type(message) ~= "string" or issecretvalue(message) then return false end
	if message == ERR_INV_FULL or message == INVENTORY_FULL then return true end
	-- "%s failed: Inventory is full."
	local pattern = ERR_QUEST_FAILED_BAG_FULL_S:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", ".+")
	return message:find("^" .. pattern .. "$") ~= nil
end

local talking = false        -- a quest window is open

-- Deleting an item a quest still needs
-- The game only warns about items it marks as quest items (questWarn). For the rest, this panel shows under the
-- delete dialog and names the quest.
local DIALOGS = { "DELETE_ITEM", "DELETE_GOOD_ITEM", "DELETE_GOOD_ITEM_GAMEPAD" }
local plate

-- The title of the quest in your log that needs an item, or nil. Includes quests that have enough of it, because
-- they still have to be turned in.
function Bags.NeededBy(id)
	for _, tie in ipairs(id and ns.Index and ns.Index.Item(id) or {}) do
		if tie.kind ~= "pickup" and tie.id and L.Has(tie.id) then return tie.title end
	end
end

local function Plate()
	if plate then return plate end
	local C = UI.colors
	plate = CreateFrame("Frame", nil, UIParent)
	plate:SetSize(320, 30)
	plate:SetFrameStrata("DIALOG")
	plate:SetIgnoreParentAlpha(true)     -- immersive quest text fades the screen, but not the game's dialog
	UI.Panel(plate, { window = true })
	plate.text = UI.Text(plate, "", UI.TYPE.body, false, C.bad)
	plate.text:SetPoint("LEFT", 12, 0)
	plate.text:SetPoint("RIGHT", -12, 0)
	plate.text:SetWordWrap(false)
	plate:Hide()
	plate:SetScript("OnUpdate", Shy.Clocked("frame: bags plate", function(self)
		local dialog = self.dialog
		if not dialog or not dialog:IsShown() or dialog.which ~= self.which then self:Hide() end
	end))
	return plate
end

-- itemGUID: nil if the game doesn't send it. Then the item is on the cursor. In gamepad mode it never is.
local function Deleting(questWarn, itemGUID)
	if questWarn == 1 then return end
	local id = itemGUID and C_Item.GetItemIDByGUID(itemGUID)
	if not id then
		local kind, held = GetCursorInfo()
		if kind ~= "item" then return end
		id = held
	end
	local title = Bags.NeededBy(id)
	if not title then return end
	for _, which in ipairs(DIALOGS) do
		local dialog = StaticPopup_FindVisible(which)
		if dialog then
			local p = Plate()
			p.dialog, p.which = dialog, which
			p.text:SetText(("Needed for %s"):format(title))
			p:SetFrameLevel(dialog:GetFrameLevel() + 5)
			p:ClearAllPoints()
			p:SetPoint("TOP", dialog, "BOTTOM", 0, -4)
			p:Show()
			return
		end
	end
end

-- The card's warning under the first stop (ns.cardNotes).
local function Note(stop)
	if not T.db.bags.room or stop.kind == "errand" then return nil end
	local open, slots = Bags.Free()
	if slots == 0 or open > 0 then return nil end
	local takes, hands = false, false
	for _, action in ipairs(stop.view and stop.view.actions or stop.actions or {}) do
		if not action.done then
			if action.kind == "pickup" and Gives(D.Quest(action.id)) then takes = true end
			if action.kind == "turnin" then hands = true end
		end
	end
	if takes then return "Bags full: no room for the quest item" end
	if hands then return "Bags full: a reward may not fit" end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "QUEST_DETAIL", "QUEST_COMPLETE", "QUEST_FINISHED",
	"UI_ERROR_MESSAGE", "MERCHANT_SHOW", "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_PROGRESS", "DELETE_ITEM_CONFIRM" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
local SHOPS = { MERCHANT_SHOW = true, GOSSIP_SHOW = true, QUEST_GREETING = true, QUEST_DETAIL = true, QUEST_PROGRESS = true,
	QUEST_COMPLETE = true }
events:SetScript("OnEvent", function(_, event, _, message, _, questWarn, itemGUID)
	if not ns.char then return end
	if event == "DELETE_ITEM_CONFIRM" then
		-- The game may not have shown its dialog yet.
		C_Timer.After(0, function() Deleting(questWarn, itemGUID) end)
		return
	end
	if SHOPS[event] then Shop(event) end
	if event == "PLAYER_ENTERING_WORLD" or event == "BAG_UPDATE_DELAYED" then
		stale = true
	elseif event == "QUEST_FINISHED" then
		talking = false
	elseif event == "QUEST_DETAIL" then
		talking = true
		local open = Bags.Free()
		if open == 0 and Gives(D.Quest(GetQuestID())) then
			Tell(1, ("No room for the item from %s"):format(GetTitleText() or "this quest"))
		end
	elseif event == "QUEST_COMPLETE" then
		talking = true
		local open = Bags.Free()
		local need = GetNumQuestRewards() + (GetNumQuestChoices() > 0 and 1 or 0)
		if need > open then
			Tell(need - open, ("No room for the reward from %s"):format(GetTitleText() or "this quest"))
		end
	elseif event == "UI_ERROR_MESSAGE" then
		-- The game shows the same error when you loot, so only listen while a quest window is open.
		if talking and NoRoom(message) then Tell(1, "No room in your bags for that quest") end
	end
end)

Shy:On("SHY_BAGS_ROOM", function()
	stale = true
	if ns.char then ns.RefreshErrands() end
end)

-- What ShyBags learns about your items, mostly from Stash.Status:
--   Keep              items a quest needs now or later are never offered to sell or drop
--   Needed            "now" or "later" for the quest mark, and how soon, for the bags' sorting
--   Leftover          quest items no quest needs anymore count as junk
--   RegisterBankJob   the bank window's buttons that take out, put away and clear out
--   Holds             whether the bank or mailbox has something to fetch, for the mark on its button
local kept = false           -- registered with ShyBags
local function Stands(id)
	local stash = ns.Stash
	if not (stash and stash.Status) then return nil end
	return stash.Status(id)
end
-- Runs after the first route build, when every addon has loaded. ShyBags can't unregister these, so they check
-- T.asleep (this addon is switched off). Keep doesn't, so quest items stay safe.
local function Keep()
	local shy = Shy.addons.Bags
	if kept or not (shy and shy.Keep) then return end
	kept = true
	shy:Keep(function(id)
		local ties = ns.Index and ns.Index.Item(id)
		if type(ties) == "table" and next(ties) ~= nil then return true end
		local how = Stands(id)
		return how == "now" or how == "later"
	end)
	if shy.Needed then
		shy:Needed(function(id)
			if T.asleep then return nil end
			local how, _, soon = Stands(id)
			if how == "now" or how == "later" then return how, soon end
		end)
	end
	if shy.Leftover and ns.Index and ns.Index.Quests then
		shy:Leftover(function(id)
			if T.asleep then return false end
			if ns.Stash and ns.Stash.Status then return ns.Stash.Status(id) == "over" end
			local _, behind = ns.Index.Quests(id, true)
			return behind == true
		end)
	end
	for _, job in ipairs(shy.RegisterBankJob and ns.Stash and ns.Stash.BankJobs and ns.Stash.BankJobs() or {}) do
		shy:RegisterBankJob(job)
	end
	if shy.Holds and ns.Stash and ns.Stash.Plan then
		shy:Holds(function(place)
			if T.asleep then return false end
			local found = ns.Stash.Plan()
			return #(place == "bank" and found.take or place == "mail" and found.post or {}) > 0
		end)
	end
end
-- What an item is for can change without a bag event, when your log or the guide's step changes.
local logged, needed         -- the log version and Stash stamp the marks were last drawn for
ns.OnRoute(function(rebuilt)
	if not rebuilt then return end
	Keep()
	local needs = ns.Stash and ns.Stash.Stamp and ns.Stash.Stamp()
	if logged ~= L.version or needed ~= needs then
		logged, needed = L.version, needs
		local shy = Shy.addons.Bags
		if shy and shy.RefreshMarks then shy:RefreshMarks() end
	end
end, true)

ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Note)

ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Sell or drop", function() return T.db.bags.sell end, function()
		Shy.Settings.Change("Quest", "bags.sell", not T.db.bags.sell)
	end):SetDetail("when bags are nearly full")
end)
ns.CardSwitch("advice", function(root)
	root:CreateCheckbox("What to drop", function() return T.db.bags.room end, function()
		Shy.Settings.Change("Quest", "bags.room", not T.db.bags.room)
	end):SetDetail("when a quest item needs room")
end)

R.AddErrand("sell", Find, "Making room when bags fill")
