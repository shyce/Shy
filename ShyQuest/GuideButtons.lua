-- Secure buttons for the guide step at the top of the card (the lead):
--   Tiles for items, spells and macros (view.uses), and for quest items, in a column under the round dial.
--   Chips for creatures to fight or find (view.targets). A click targets one, a right click marks and pings it.
--
-- The buttons are in one frame, the strip. It can't be a child of the card, as the card moves and resizes in combat and
-- that would become protected. So the card leaves room for it (ns.SetCardDock), and out of combat we put it there by
-- screen coordinates (ns.CardBox). It's inside a clipping frame, `window`, that covers the part of the card that
-- scrolls. In combat the strip can't move, so the card doesn't scroll while it's up (Up).
--
-- A creature that belongs to one task of the step (target.of) has its chip under that task's count on the card. If it's
-- the only one there, the chip has no background or name. It covers the count's line, so you click that line. The code
-- calls this a bare chip, `over`. The card says which counts it shows (ns.CardClaims), where the room under each starts
-- (ns.CardSlots) and where each line is (ns.CardSpans). In combat the card works around the chips (Stood, Extent).

local ADDON, ns = ...
local T = ns.T
local D, L, G, R = ns.Data, ns.Log, ns.Guide, ns.Route
local UI = Shy.UI
local C = UI.colors

local PAD = ns.CARD_PAD
local LEFT = ns.CARD_DOCK_LEFT or PAD   -- where the chips start, right of the dial
local TILE, LINE, GAP = 28, 20, 6       -- a tile's size, a row of chips, and the space between two chips
local TILES, LINES = 5, 6               -- most tiles and chips
local UNDER, FOOT = 2, 1                -- space above and below the chips under a count
local OVER = 20                         -- frame levels above the card
local STEEP = 3                         -- levels above you that get a warning
local QUESTION = 134400                 -- question mark icon, for a macro without one
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
-- Raid marks by target.kind. "target" is someone to talk to, "scan" a creature you're waiting for.
local MARKERS = { target = { 1, 2, 3, 4 }, mob = { 8, 7, 6 }, scan = { 5 } }
local SEEN_FOR = 20                     -- seconds a chip stays lit after you see its creature
local AGAIN_AFTER = 90                  -- seconds before we say the same creature is up again

BINDING_HEADER_SHYQUEST = "ShyQuest"
_G["BINDING_NAME_CLICK ShyQuestTarget1:LeftButton"] = "Target guide step NPC or mob"
_G["BINDING_NAME_CLICK ShyQuestUse1:LeftButton"] = "Use guide step item or spell"

local box, window                      -- the strip, and the clipping frame it's in
local tiles, lines = {}, {}            -- the buttons: tiles, and chips
local uses, targets = {}, {}           -- what they show now
local markers = {}                     -- target name -> raid mark
local awaited = {}                     -- every target of the live steps, with a chip or not
local applied                          -- Signature() when the buttons were last set up
local tall = 0                         -- height of the chips that aren't under a count
local gutter = 0                       -- height of the tile column
local groups = {}                      -- target name -> key (G.TaskKey) of the count its chip goes under
local rooms, roomsSaid                 -- key -> { tall, names, over }, the room its chips need, and that as text
local stood, stoodSlots = {}, nil      -- key -> { at, tall, over }, where its chips are, and the card's slots then
local Stand, Fade
local stoodLeft, stoodTop, stoodHead   -- the card's place and heading height when the strip was last placed
local seen = {}                        -- name -> when you last saw it
-- After these events, watch the card for SETTLE seconds. A docked card moves a frame or two after its height changes.
local settle = { SETTLE = 0.5, EVENTS = { "SHY_HUD_MOVED", "SHY_HUD_LAYOUT", "SHY_CONSOLE", "SHY_WINGS", "SHY_COCKPIT",
	"SHY_TRYING", "SHY_FRAMES_FIT", "SHY_MINIMAP_PLACED" } }
local function Settle()
	if settle.driver then settle.driver:Wake(settle.SETTLE) end
end

local function Setting(key)
	local value = T.db.guide[key]
	if value == nil then return true end
	return value
end

-- What the live steps need

-- Whether you have the item or know the spell. `always` (":p" in a guide) shows it either way.
local function Ready(use)
	if use.kind == "item" then return use.always or C_Item.GetItemCount(use.id) > 0 end
	if use.kind == "spell" then return use.always or C_SpellBook.IsSpellKnown(use.id) end
	return true
end

-- A guide writes a macro on one line, with "\n" for a line break and "spell:1234" for a spell's name.
local function MacroText(body)
	local text = body:gsub("\\n", "\n")
	return (text:gsub("spell:(%d+)", function(id) return C_Spell.GetSpellName(tonumber(id)) or ("spell:" .. id) end))
end

local function Marker(kind, nth)
	local list = MARKERS[kind]
	return list[(nth - 1) % #list + 1]
end

-- Returns the live steps' targets in card order, and name -> raid mark. Plates.lua uses it too.
function ns.StepTargets()
	local list, marker, nth = {}, {}, {}
	if not ns.Following() then return list, marker end
	for _, stop in ipairs(R.stops) do
		local view = stop.kind == "guide" and stop.view
		if view and view.uses then
			for _, target in ipairs(view.targets) do
				if not marker[target.name] and #list < LINES then
					nth[target.kind] = (nth[target.kind] or 0) + 1
					marker[target.name] = Marker(target.kind, nth[target.kind])
					list[#list + 1] = target
				end
			end
		end
	end
	return list, marker
end

local function Gather()
	uses, targets, markers, awaited = {}, {}, {}, {}
	if not Setting("buttons") then return end
	-- The buttons are under the card's lead, so they'd look like part of an errand or a flight there.
	local lead = R.stops[1]
	-- `urgent` is the way back to your body.
	if lead ~= nil and lead.urgent then return end
	local aside = lead ~= nil and (lead.kind == "errand" or lead.kind == "fly")
	local known = {}
	local function Add(use)
		local key = use.kind .. tostring(use.id)
		if not known[key] and #uses < TILES and Ready(use) then
			known[key] = true
			uses[#uses + 1] = use
		end
	end
	for _, stop in ipairs(ns.Following() and not aside and R.stops or {}) do
		local view = stop.kind == "guide" and stop.view
		for _, use in ipairs(view and view.uses or {}) do Add(use) end
		for _, line in ipairs(view and view.lines or {}) do
			if line.command == "destroy" and line.id and not line.done and C_Item.GetItemCount(line.id) > 0 then
				Add({ kind = "destroy", id = line.id })
			end
		end
	end
	-- Quest items that have a button in the game's tracker, for when the card replaces it (Tracker.lua). Only the
	-- lead's, as another quest's item would look like it's for this one.
	if lead ~= nil and not aside and T.db.card.shown and ns.TrackerParked and ns.TrackerParked() then
		for _, action in ipairs(lead.actions or {}) do
			local index = action.kind ~= "pickup" and L.Has(action.id) and C_QuestLog.GetLogIndexForQuestID(action.id)
			local link = index and GetQuestLogSpecialItemInfo(index)
			local id = link and tonumber(link:match("item:(%d+)"))
			if id then Add({ kind = "item", id = id }) end
		end
	end
	local list, marks = ns.StepTargets()
	awaited = list
	-- Someone to talk to gets no chip. The card names them and Plates.lua marks their nameplate.
	-- No creature to fight or find in the lead means no chips at all, as a later step's would look like the lead's.
	local view = not aside and lead ~= nil and lead.kind == "guide" and lead.view or nil
	local own = false
	for _, target in ipairs(view and view.uses and view.targets or {}) do
		if target.kind ~= "target" then own = true end
	end
	if own then
		markers = marks
		for _, target in ipairs(list) do
			if target.kind ~= "target" then targets[#targets + 1] = target end
		end
	end
end

-- Fills `groups`.
local function Group()
	groups = {}
	local lead = R.stops[1]
	local view = lead and lead.kind == "guide" and lead.view
	local claims = view and ns.CardClaims and ns.CardClaims()
	if not claims then return end
	local shown = {}
	for _, target in ipairs(targets) do shown[target] = true end
	for _, target in ipairs(view.targets) do
		local key = target.of and shown[target] and G.TaskKey(view, target.of)
		if key and claims[key] then groups[target.name] = key end
	end
end

-- Macro lines from ShyScanner that mark creatures near you, at most 130 characters, or nil.
local function NearbyMarkLines()
	local sc = Shy.addons and Shy.addons.Scanner
	if sc and not sc.asleep and sc.MarkMacroLines then
		return sc:MarkMacroLines(130)
	end
	return nil
end

-- Everything the buttons are set up from. Apply skips the setup while this is the same.
local function Signature()
	-- Your level colors a chip's level text, and the card's width decides where the chips wrap.
	local parts = { tostring(Setting("marks") and not IsInGroup()), tostring(Setting("marks")), NearbyMarkLines() or "",
		tostring(L.Level()), tostring(math.floor(ns.CardWidth() + 0.5)) }
	for _, use in ipairs(uses) do parts[#parts + 1] = use.kind .. tostring(use.id) end
	for _, target in ipairs(targets) do parts[#parts + 1] = target.kind .. target.name .. "@" .. (groups[target.name] or "") end
	return table.concat(parts, "|")
end

-- Buttons

-- Returns the level as text ("17-18", "24+" for an elite) and the highest level, or nil.
local function Level(target)
	local npc = target.kind ~= "target" and target.npc and D.Npc(target.npc)
	if not npc or npc.maxLevel <= 0 then return nil end
	local low = npc.minLevel > 0 and npc.minLevel or npc.maxLevel
	local text = low == npc.maxLevel and tostring(low) or (low .. "-" .. npc.maxLevel)
	if npc.rank >= 1 and npc.rank <= 3 then text = text .. "+" end
	return text, npc.maxLevel
end

-- A chip's text: the name, then the level in its difficulty color.
-- `short` cuts the name to initials and its last word ("Murloc Minor Tidecaller" -> "MM. Tidecaller").
local function Label(target, short)
	local name = target.name
	if short and name:find(" ") then name = UI.ShortName(name, UI.Letters(name) - 1) end
	local text, level = Level(target)
	if not text then return name end
	local color = GetCreatureDifficultyColor(level)
	local function Part(v) return math.floor(v * 255 + 0.5) end
	return ("%s  |cff%02x%02x%02x%s|r"):format(name, Part(color.r), Part(color.g), Part(color.b), text)
end

local function Tip(self)
	if self.faded then return end
	local use, target = self.use, self.target
	if use and (use.kind == "item" or use.kind == "spell") then
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		if use.kind == "item" then GameTooltip:SetHyperlink("item:" .. use.id) else GameTooltip:SetSpellByID(use.id) end
		GameTooltip:Show()
	elseif use and use.kind == "destroy" then
		UI.Tip(self, "Destroy " .. (C_Item.GetItemNameByID(use.id) or "it"), "Your guide doesn't need it anymore.", { side = "LEFT" })
	elseif use then
		UI.Tip(self, use.name, "Macro for this step:", { side = "LEFT",
			sections = { { rows = { { glyph = "note", text = MacroText(use.body) } } } } })
	elseif target then
		local rows = {}
		local text, level = Level(target)
		local tone
		if text then
			local color = GetCreatureDifficultyColor(level)
			tone = { color.r, color.g, color.b }
			rows[#rows + 1] = { glyph = "kill", tint = tone, color = tone, text = "Level " .. text }
			local above = level - L.Level()
			if above >= STEEP then
				rows[#rows + 1] = { glyph = "up", tint = C.alert, color = C.alert,
					text = ("%d levels above you. Expect misses and resists."):format(above) }
			end
		end
		local says = target.kind == "scan" and "You're waiting for it to spawn."
		local light = tone or C.hot
		local body = {}
		if target.npc and ns.CardHover and ns.CardHover.Creature then body[1] = { model = ns.CardHover.Creature(target.npc, light) } end
		if #rows > 0 then body[#body + 1] = { rows = rows } end
		if says then body[#body + 1] = { text = says, color = C.dim } end
		Shy.Hover.Show(self, { card = true, about = "chip:" .. target.name, title = target.name, light = light, body = body },
			{ side = "LEFT" })
	end
end

local function Untip(self)
	GameTooltip:Hide()
	UI.TipHide(self)
end

-- The first click asks "Sure?". The second destroys one stack, and the game may ask again for a good item.
-- Not in combat: picking an item up makes the game show empty action buttons, which an addon can't set off then.
local SURE = 4   -- seconds you have for the second click
local function Destroy(tile)
	local use = tile.use
	if not use or use.kind ~= "destroy" then return end
	if InCombatLockdown() then
		T:Print("wait until the fight is over to destroy that.")
		return
	end
	if not tile.sure or GetTime() > tile.sure then
		tile.sure = GetTime() + SURE
		tile.count:SetText("Sure?")
		C_Timer.After(SURE, Fade)
		return
	end
	tile.sure = nil
	for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not issecretvalue(id) and id == use.id then
				C_Container.PickupContainerItem(bag, slot)
				DeleteCursorItem()
				return
			end
		end
	end
end

local function CreateTile(i)
	local tile = CreateFrame("Button", "ShyQuestUse" .. i, box, "SecureActionButtonTemplate")
	tile:SetSize(TILE, TILE)
	tile:RegisterForClicks("AnyUp", "AnyDown")
	tile:SetScript("PostClick", function(self, _, down)
		if not down then Destroy(self) end
	end)
	tile.icon = tile:CreateTexture(nil, "ARTWORK")
	tile.icon:SetPoint("TOPLEFT", 1, -1)
	tile.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	tile.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	tile.count = tile:CreateFontString(nil, "OVERLAY")
	tile.slot = Shy.Slot.New(tile, { icon = tile.icon })
	tile.slot:Count(tile.count)
	tile:SetScript("OnEnter", Tip)
	tile:SetScript("OnLeave", Untip)
	tile:Hide()
	return tile
end

-- Some looks have art for a quest item button. Use it if there is any, or our slot.
local function DressTile(tile)
	local D = ns.CardHeading and ns.CardHeading.Dress()
	local item = D and D.item or nil
	if tile.dressed == item then return end
	tile.dressed = item
	local icon = tile.icon
	icon:ClearAllPoints()
	if not item then
		icon:SetPoint("TOPLEFT", 1, -1)
		icon:SetPoint("BOTTOMRIGHT", -1, 1)
		icon:SetTexCoord(unpack(UI.ICON_TRIM))
		tile.slot:Show()
		if tile.frame then
			tile.frame:Hide()
			tile.lit:Hide()
		end
		return
	end
	icon:SetAllPoints()
	icon:SetTexCoord(0, 1, 0, 1)
	tile.slot:Hide()
	if not tile.frame then
		tile.frame = tile:CreateTexture(nil, "OVERLAY")
		tile.frame:SetPoint("CENTER")
		tile.lit = tile:CreateTexture(nil, "HIGHLIGHT")
		tile.lit:SetAllPoints()
		tile.lit:SetBlendMode("ADD")
	end
	UI.DressArt(tile.frame, D, item.frame)
	local size = TILE * item.frameSize / item.size
	tile.frame:SetSize(size, size)
	tile.frame:Show()
	tile.lit:SetTexture(item.light)
	tile.lit:Show()
end
Shy:On("SHY_THEME", function()
	for _, tile in ipairs(tiles) do DressTile(tile) end
end)

-- Runs after a right click's macro. If the macro found the creature it's your target now, so ping it: on the minimap
-- where you are, and through ShyWay for your group.
local function Ping(line)
	local target = line.target
	if not target then return end
	local name = UnitExists("target") and UnitName("target") or nil
	if name == nil or issecretvalue(name) or name ~= target.name then
		UIErrorsFrame:AddMessage(("No %s in sight."):format(target.name), RED_FONT_COLOR:GetRGBA())
		return
	end
	Minimap:PingLocation(0, 0)
	local share = Shy.Way.Share
	if Shy.Way.missing or not (share and share.Ping and share.Here) then return end
	local here = share.Here()
	if here then share.Ping({ map = here.map, x = here.x, y = here.y, title = target.name }, markers[target.name]) end
end

-- Matches a chip's background and border to the card's opacity.
local function SyncLineChrome(line)
	if not (line and UI.ScaleChrome) then return end
	local bg = ns.CardBgAlpha and ns.CardBgAlpha() or 1
	UI.ScaleChrome(line.shyBg, bg)
	if line.shyEdges then
		for _, edge in ipairs(line.shyEdges) do UI.ScaleChrome(edge, bg) end
	end
end

local function SyncAllLineChrome()
	for _, line in ipairs(lines) do SyncLineChrome(line) end
end
Shy:On("SHY_HUD_CHROME", SyncAllLineChrome)

local CHIP_TEXT, CHIP_END = 22, 7   -- space before a chip's text, and after it
local function CreateLine(i)
	local line = CreateFrame("Button", "ShyQuestTarget" .. i, box, "SecureActionButtonTemplate")
	line:SetSize(ns.CardWidth() - LEFT - PAD, LINE - 2)
	line:RegisterForClicks("AnyUp", "AnyDown")
	UI.Skin(line, C.bg, C.rowEdge)
	SyncLineChrome(line)
	line:SetAttribute("type", "macro")
	-- This runs on press and on release. The macro has always run by the release.
	line:SetScript("PostClick", function(self, button, down)
		if button == "RightButton" and not down then Ping(self) end
	end)
	line.glow = line:CreateTexture(nil, "BACKGROUND")
	line.glow:SetAllPoints()
	UI.Paint(line.glow, C.alert, 0.22)
	line.glow:Hide()
	local hover = line:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	UI.Paint(hover, C.hot, UI.HOVER.row)
	line.mark = line:CreateTexture(nil, "ARTWORK")
	line.mark:SetSize(14, 14)
	line.mark:SetPoint("LEFT", 4, 0)
	line.name = UI.Words(line, UI.NameFont(UI.TYPE.body), nil, { wrap = false })
	line.name:SetPoint("LEFT", CHIP_TEXT, 0)
	line:SetScript("OnEnter", Tip)
	line:SetScript("OnLeave", Untip)
	line:Hide()
	return line
end

-- Makes a chip bare (see the header) or normal again. Stand places a bare chip's mark. Out of combat only.
local function Bare(line, bare)
	if line.bare == bare then return end
	line.bare = bare
	line.shyBg:SetShown(not bare)
	for _, edge in ipairs(line.shyEdges) do edge:SetShown(not bare) end
	line.name:SetShown(not bare)
	if not bare then
		line.mark:ClearAllPoints()
		line.mark:SetPoint("LEFT", 4, 0)
	end
end

-- Updates item counts and glows. Safe in combat.
local function Freshen()
	local now = GetTime()
	for _, tile in ipairs(tiles) do
		local use = tile.use
		if use and (use.kind == "item" or use.kind == "destroy") then
			local count = C_Item.GetItemCount(use.id)
			if use.kind == "destroy" and tile.sure and now <= tile.sure then
				tile.count:SetText("Sure?")
			else
				tile.sure = nil
				tile.count:SetText(count > 1 and count or "")
			end
		elseif use then
			tile.count:SetText("")
		end
	end
	for _, line in ipairs(lines) do
		local target = line.target
		local at = target and seen[target.name]
		line.glow:SetShown(at ~= nil and now - at < SEEN_FOR)
	end
end

-- Timers call this when a glow or a "Sure?" is over.
function Fade()
	local now = GetTime()
	for name, at in pairs(seen) do
		if now - at > AGAIN_AFTER then seen[name] = nil end
	end
	if box then Freshen() end
end

-- Whether the strip should be up. A filter on the card can put something else at the top, and then it shouldn't.
local function Shown()
	return Setting("buttons") and (#uses + #targets) > 0 and (not ns.CardLeads or ns.CardLeads())
end

-- Puts `window` over the part of the card that scrolls, and the strip under the lead's heading. Returns false when none
-- of that part shows. Out of combat only. Never anchor to the card: a frame that a secure one is anchored to becomes
-- protected.
local function Place(host)
	local left, top = host:GetLeft(), host:GetTop()
	local from, high = ns.CardView()
	stoodLeft, stoodTop, stoodHead = left, top, ns.CARD_HEAD
	if not (left and top and from) then return false end
	window:SetScale(host:GetScale())
	if Shy.Layers then
		Shy.Layers.Follow(window, host, OVER)
	else
		window:SetFrameLevel(host:GetFrameLevel() + OVER)
	end
	window:ClearAllPoints()
	window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top - from)
	window:SetSize(ns.CardWidth(), math.max(1, high))
	box:SetFrameLevel(window:GetFrameLevel() + 1)
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top - ns.CARD_HEAD)
	return true
end

-- Places the strip and the chips under counts, and shows or hides it all. Does nothing in combat.
function Stand()
	if not box or InCombatLockdown() then return end
	local host, on = ns.CardBox()
	local show = Shown() and host ~= nil and on
	-- The card makes room first. If the sizes changed it lays itself out again, which calls Stand again.
	ns.SetCardDock(show and tall or 0, show and rooms or nil, show and roomsSaid or nil, show and gutter or 0)
	if show and Place(host) then
		box:SetAlpha(1)
	else
		stoodLeft, stoodTop, stoodHead = host and host:GetLeft(), host and host:GetTop(), ns.CARD_HEAD
		show = false
	end
	local slots = ns.CardSlots()
	local spans = ns.CardSpans and ns.CardSpans()
	stood, stoodSlots = {}, slots
	for _, line in ipairs(lines) do
		line.faded = nil
		line:SetAlpha(1)
		if line.target and line.group then
			local at = show and slots and slots[line.group]
			-- A bare chip is as tall as the count's line. The card leaves room in the line for its mark.
			local span = line.over and at and spans and spans[line.group]
			if line.over and not span then at = nil end
			line:SetShown(at ~= nil and at ~= false)
			if span then
				stood[line.group] = { at = at, tall = span.tall, over = true }
				line:ClearAllPoints()
				line:SetPoint("TOPLEFT", LEFT, -at)
				line:SetSize(ns.CardWidth() - LEFT - PAD, math.max(1, span.tall))
				line.mark:ClearAllPoints()
				line.mark:SetPoint("TOPLEFT", span.mark, 0)
			elseif at then
				stood[line.group] = { at = at, tall = rooms[line.group].tall }
				line:ClearAllPoints()
				line:SetPoint("TOPLEFT", LEFT + line.x, -(at + UNDER + line.y))
			end
		end
	end
	SyncAllLineChrome()
	-- We can't show or hide it in combat, so the game does that by this rule.
	local rule = show and (T.db.card.hideInCombat and "[combat] hide; show" or "show") or "hide"
	if box.rule ~= rule then
		box.rule = rule
		RegisterStateDriver(box, "visibility", rule)
	end
end

-- Sets up and lays out the buttons. Does nothing in combat, as Update runs when that ends.
local function Apply()
	if not box then return end
	if InCombatLockdown() then return end
	Group()
	local signature = Signature()
	if signature ~= applied then
		applied = signature
		local marking = Setting("marks") and not IsInGroup()
		-- Tiles go in a column under the dial.
		local rail = ns.CARD_GUTTER or { x = LEFT / 2, y = 0 }
		gutter = #uses > 0 and rail.y + #uses * (TILE + 4) - 4 or 0
		for i, tile in ipairs(tiles) do
			local use = uses[i]
			tile.use = use
			tile:SetShown(use ~= nil)
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", rail.x - TILE / 2, -(rail.y + (i - 1) * (TILE + 4)))
			if use then
				tile.icon:SetDesaturated(use.kind == "destroy")
				tile.sure = nil
				if use.kind == "item" then
					tile:SetAttribute("type", "item")
					tile:SetAttribute("item", "item:" .. use.id)
					tile.icon:SetTexture(C_Item.GetItemIconByID(use.id))
				elseif use.kind == "destroy" then
					-- PostClick handles this one.
					tile:SetAttribute("type", nil)
					tile.icon:SetTexture(C_Item.GetItemIconByID(use.id))
				elseif use.kind == "spell" then
					tile:SetAttribute("type", "spell")
					tile:SetAttribute("spell", use.id)
					tile.icon:SetTexture(C_Spell.GetSpellTexture(use.id))
				else
					tile:SetAttribute("type", "macro")
					tile:SetAttribute("macrotext", MacroText(use.body))
					tile.icon:SetTexture(use.icon or QUESTION)
				end
			end
		end
		-- Chips go left to right and wrap. There is one set per count (`flows`), placed by Stand. The rest go in
		-- `block`, right under the heading.
		local inner = ns.CardWidth() - LEFT - PAD
		local block = { x = 0, y = 0 }
		local flows, said = {}, {}
		rooms = {}
		-- Counts with only one creature, whose chip is bare.
		local alone = {}
		for i = 1, #lines do
			local key = targets[i] and groups[targets[i].name]
			if key then alone[key] = alone[key] == nil end
		end
		-- The width each set needs with full names. One that's too wide for a row gets short names.
		local whole = {}
		for i, line in ipairs(lines) do
			local target = targets[i]
			if target then
				local key = groups[target.name] or block
				line.name:SetWidth(0)
				line.name:SetText(Label(target))
				whole[key] = (whole[key] and whole[key] + GAP or 0) + CHIP_TEXT + math.ceil(line.name:GetStringWidth()) + CHIP_END
			end
		end
		for i, line in ipairs(lines) do
			local target = targets[i]
			line.target = target
			line.group = target and groups[target.name] or nil
			line:SetShown(target ~= nil and line.group == nil)
			if target then
				local marker = markers[target.name]
				local extraMarks = marking and NearbyMarkLines() or nil
				local text = "/cleartarget\n/targetexact " .. target.name
				-- "!" keeps a mark that's already set, which would come off otherwise. The condition avoids "You can't
				-- do that right now." when there's no such creature near. A macro holds 255 characters.
				if marking then text = text .. "\n/tm [@target,exists,nodead] !" .. marker end
				if extraMarks and (#text + 1 + #extraMarks) <= 245 then text = extraMarks .. "\n" .. text end
				line:SetAttribute("macrotext", text)
				-- The right click also marks in a group.
				local shout = "/cleartarget\n/targetexact " .. target.name
				if Setting("marks") then shout = shout .. "\n/tm [@target,exists,nodead] !" .. marker end
				if extraMarks and (#shout + 1 + #extraMarks) <= 245 then shout = extraMarks .. "\n" .. shout end
				line:SetAttribute("macrotext2", shout)
				line.mark:SetTexture(RAID_ICON .. marker)
				line.mark:SetDesaturated(not marking)
				line.mark:SetAlpha(marking and 1 or 0.6)
				line.name:SetWidth(0)
				line.name:SetText(Label(target, whole[line.group or block] > inner))
				UI.Ink(line.name, target.kind == "target" and C.good or target.kind == "scan" and C.alert or C.text)
				local wide = CHIP_TEXT + math.ceil(line.name:GetStringWidth()) + CHIP_END
				if wide > inner then
					wide = inner
					line.name:SetWidth(inner - CHIP_TEXT - CHIP_END)
				end
				local key = line.group
				line.over = key ~= nil and alone[key] == true
				Bare(line, line.over)
				local flow = block
				if line.over then
					rooms[key] = { tall = 0, over = true, names = { [target.name:lower()] = true } }
				elseif key then
					flow = flows[key] or { x = 0, y = 0 }
					flows[key] = flow
				end
				if line.over then
					line.x, line.y = 0, 0
				else
					if flow.x > 0 and flow.x + wide > inner then flow.x, flow.y = 0, flow.y + LINE end
					line:SetSize(wide, LINE - 2)
					line.x, line.y = flow.x, flow.y
					flow.x, flow.used = flow.x + wide + GAP, true
				end
				if line.over then
					-- Needs no room, as it's on the count's line.
				elseif key then
					local room = rooms[key] or { names = {} }
					rooms[key] = room
					room.names[target.name:lower()] = true
					room.tall = UNDER + flow.y + LINE - 2 + FOOT
				else
					line:ClearAllPoints()
					line:SetPoint("TOPLEFT", LEFT + line.x, -line.y)
				end
			end
		end
		local y = block.y + (block.used and LINE or 0)
		tall = y > 0 and y + 2 or 0
		for key, room in pairs(rooms) do said[#said + 1] = key .. "=" .. room.tall .. (room.over and "o" or "") end
		table.sort(said)
		roomsSaid = signature .. "||" .. table.concat(said, "|")
		box:SetSize(ns.CardWidth(), math.max(1, tall))
	end
	Freshen()
	Stand()
end

local function Update()
	Gather()
	Apply()
	Settle()
end

-- Seeing a creature you're waiting for

local function Sighted(unit)
	if not Setting("scan") or #awaited == 0 then return end
	local name = UnitName(unit)
	-- Names can be secret in instances and PvP.
	if name == nil or issecretvalue(name) then return end
	local dead = UnitIsDead(unit)
	if issecretvalue(dead) or dead then return end
	for _, target in ipairs(awaited) do
		if target.kind == "scan" and target.name == name then
			local now = GetTime()
			local last = seen[name]
			seen[name] = now
			if not last or now - last > AGAIN_AFTER then
				PlaySound(SOUNDKIT.RAID_WARNING)
				T:Print(("|cffffffff%s|r is up. Your step needs it."):format(name))
			end
			Freshen()
			C_Timer.After(SEEN_FOR, Fade)
			return
		end
	end
end

-- Neither frame takes the mouse, so the card still gets clicks between the buttons.
local function Create()
	window = CreateFrame("Frame", nil, UIParent)
	window:SetClipsChildren(true)
	window:SetSize(ns.CardWidth(), 1)
	box = CreateFrame("Frame", "ShyQuestStepButtons", window)
	box:SetSize(ns.CardWidth(), 1)
	box:Hide()
	for i = 1, TILES do
		tiles[i] = CreateTile(i)
		DressTile(tiles[i])
	end
	for i = 1, LINES do lines[i] = CreateLine(i) end
	if ns.CardHeading and UI.DressPiece then
		UI.DressPiece(box, ns.CardHeading.PART)
		UI.DressSweep(box, ns.CardHeading.PART)
	end
end

Shy:On("SHY_LOGIN", function()
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE",
		"NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, unit)
		if event == "NAME_PLATE_UNIT_ADDED" then
			Sighted(unit)
		elseif event == "UPDATE_MOUSEOVER_UNIT" then
			Sighted("mouseover")
		elseif event == "PLAYER_TARGET_CHANGED" then
			Sighted("target")
		elseif event == "PLAYER_REGEN_ENABLED" then
			-- Logging in during combat leaves the buttons to be made now. Update even if nothing is waiting: the card
			-- may have worked around the chips, and this lays it out again.
			if not box then Create() end
			Update()
		elseif box then
			Update()
		end
	end)
	Shy:On("SHY_SPELLS", function() if box then Update() end end)
	if not InCombatLockdown() then Create() end
	ns.OnRoute(function(rebuilt)
		if rebuilt and box then Update() end
	end, true)
	if ns.OnApply then ns.OnApply(function()
		applied = nil
		if box then Update() end
	end) end
	-- The strip can't follow a drag, so it fades out until the card is dropped.
	Shy:On("SHY_HUD_MOVING", function(moved)
		if box and moved == ns.CardBox() then box:SetAlpha(0) end
	end)
	Shy:On("SHY_HUD_MOVED", function(moved)
		if box and moved == ns.CardBox() then Stand() end
	end)
	Shy:On("SHY_HUD_LAYOUT", function() Stand() end)
	-- Places the strip again once the card has been still for two frames in a new place, or with a new heading height
	-- or new slots. Settle wakes this.
	local function Apart(a, b)
		if a == nil or b == nil then return a ~= b end
		return math.abs(a - b) > 0.05
	end
	local lastLeft, lastTop, hooked
	settle.driver = Shy.Driver(events, "frame: guide buttons", function()
		local host = box and ns.CardBox()
		if not host then return false end
		if hooked ~= host then
			hooked = host
			host:HookScript("OnSizeChanged", Settle)
			hooksecurefunc(host, "SetPoint", Settle)
		end
		if #uses + #targets == 0 then return false end
		local left, top = host:GetLeft(), host:GetTop()
		local still = not Apart(left, lastLeft) and not Apart(top, lastTop)
		lastLeft, lastTop = left, top
		-- The end of combat and a drop both place the strip themselves.
		if InCombatLockdown() or Shy.HUD.IsDragging(host) then return false end
		if still and (Apart(left, stoodLeft) or Apart(top, stoodTop) or Apart(ns.CARD_HEAD, stoodHead)
			or ns.CardSlots() ~= stoodSlots) then Apply() end
		return not still
	end)
	for _, event in ipairs(settle.EVENTS) do Shy:On(event, Settle) end
	Shy:On("SHY_SCANNER_MARKS", Apply)
end)

ns.GuideButtons = {
	-- The card calls this after every fill. A new route reaches the card before this file, so it has to gather again.
	Stand = function() Update() end,
	-- The card calls this when it scrolls.
	Follow = function()
		if not box or InCombatLockdown() or not Shown() then return end
		local host, on = ns.CardBox()
		if host and on then Place(host) end
		Settle()
	end,
	Up = function() return box ~= nil and Shown() and box.rule ~= nil and box.rule ~= "hide" end,
	-- For a card laid out in combat. Returns key -> how far under the strip's top that count's chips are, and
	-- key -> true for the bare ones.
	Stood = function()
		local out, bare = {}, {}
		for key, each in pairs(stood) do
			out[key] = each.at
			if each.over then bare[key] = true end
		end
		return out, bare
	end,
	-- How far down the chips reach. Bare ones don't count, as Hold can make them invisible.
	Extent = function()
		local most = tall
		for _, each in pairs(stood) do
			if not each.over then most = math.max(most, each.at + each.tall) end
		end
		return most
	end,
	-- We can't hide a bare chip in combat, so one whose count is gone turns invisible until Stand hides it. `spans` is
	-- what ns.CardSpans returns.
	Hold = function(spans)
		if not box then return end
		for _, line in ipairs(lines) do
			if line.over and line.group then
				local keep = spans ~= nil and spans[line.group] ~= nil
				line.faded = not keep or nil
				line:SetAlpha(keep and 1 or 0)
			end
		end
	end,
	Uses = function() return uses end,
	Targets = function() return targets end,
	Tiles = function() return tiles end,
	Lines = function() return lines end,
	Box = function() return box end,
}
