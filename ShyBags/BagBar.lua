-- The bag column: a band beside the ShyBags window's items with a slot for each bag you carry and the key
-- ring, shown and hidden by the rail's bag switch. The key ring's slot shows and hides your keys' run in the
-- grid (T.db.keys), lit while it shows. Hovering a bag lights its slots in the grid; a bag is
-- changed by dragging one on or off its slot, and a click with something carried puts it in. Ordinary bags
-- stand first; bags for one kind of thing (quiver, ammo pouch, soul, herb and enchanting bags) and the key
-- ring stand past a steel rule, framed in their kind's color. The reagent slot stands there too, empty or not,
-- and lights while a reagent bag waits in your bags. A bag dropped on a worn one swaps in, even from inside the
-- bag it replaces, and a right-click on a worn bag empties it into the others, so it can be taken off (Empty.lua).
-- Bags change out of a fight only. The default bag bar stands down
-- (SetRolesets, as the unit frames do) while the setting says so, or is restyled to match, or left alone.
-- Shown under the menu while our window holds your bags, its slots work as the column's: the same hover, drops,
-- right-click and lights.
--   BagBar.Apply()      after a setting changes
--   BagBar.Each(fn)     fn(entry) per slot: { button, kind = "bag" | "keys", inv, bag, filled, lit,
--                       special (past the rule), color (its kind's) }
--   BagBar.Of(button)   the column's slot (an entry, as Each's) a button is; BagBar.Pick(e) picks its bag up,
--                       BagBar.Unload(e) empties it into the others (or stops)
--   BagBar.Frame()      the band, or nil when the window failed to build
--   BagBar.NewSlot(parent, color, template)   a slot of the column's make, for the bank's bag slots too:
--                       { button, icon, slot, light, count }; BagBar.KindColor(bag); BagBar.SIZE, BagBar.GAP
--   BagBar.Kind(bag)    a special bag's color, its name and its name for several ("Herb bag", "Herb bags");
--                       the key ring's too ("Keys")
--   BagBar.KeysShown()  whether your keys stand in the grid: you carry one, and the key ring's slot (or the
--                       game's own key ring) has them up
--   BagBar.ToggleKeys() shows or hides them, remembered
--   BagBar.Fight()      whether a fight keeps a bag slot from changing; it says so when one does
-- The column or the default bar as one choice, for other addons: T:BagButtons(), T:SetBagButtons(where).

local ADDON, ns = ...
local T = ns.T
local UI, Skin, Slot = Shy.UI, Shy.Skin, Shy.Slot
local C, SC = UI.colors, Skin.colors

local BagBar = {}
ns.BagBar = BagBar

-- (As it ships the game's bag bar stays on screen as the game draws it: the column and the restyle are yours to ask for.)
T.defaults.bagRow = false        -- the column of bag slots in the window
T.defaults.bar = false           -- hide the default bag bar
T.defaults.bagbar = false        -- with the default bar shown: restyle it
T.defaults.keys = true           -- your keys stand in the grid, a run of their own

local KEYS = Enum.BagIndex.Keyring
local BLOCKED = "alwaysBlocked"
local SIZE, GAP = Slot.SIZES.compact, 4   -- compact slots: the column is a strip beside the items, not more items
BagBar.SIZE, BagBar.GAP = SIZE, GAP
local SEAM = 13                        -- across the rule, between the ordinary bags and the rest
local CROP = 0.08                      -- trims an icon's dark rim, as on action buttons
local KEYS_ICON = "Interface\\Icons\\INV_Misc_Key_05"

-- A bag's family (the bitfield the game answers with its free slots) and the color of its kind: meaning
-- colors, not the accent. Leather for arrows and shot, shadow for souls, green for herbs, arcane for
-- enchanting, ink, copper and the like for the rest. name, many: what one such bag is called, and several.
local FAMILY = {
	{ bit = 1, color = { 0.78, 0.62, 0.38 }, name = "Quiver", many = "Quivers" },
	{ bit = 2, color = { 0.78, 0.62, 0.38 }, name = "Ammo pouch", many = "Ammo pouches" },
	{ bit = 4, color = { 0.64, 0.42, 0.92 }, name = "Soul bag", many = "Soul bags" },
	{ bit = 8, color = { 0.72, 0.50, 0.32 }, name = "Leatherworking bag", many = "Leatherworking bags" },
	{ bit = 16, color = { 0.56, 0.62, 0.80 }, name = "Inscription bag", many = "Inscription bags" },
	{ bit = 32, color = { 0.44, 0.78, 0.40 }, name = "Herb bag", many = "Herb bags" },
	{ bit = 64, color = { 0.52, 0.60, 0.96 }, name = "Enchanting bag", many = "Enchanting bags" },
	{ bit = 128, color = { 0.86, 0.60, 0.30 }, name = "Engineering bag", many = "Engineering bags" },
	{ bit = 512, color = { 0.90, 0.48, 0.62 }, name = "Gem bag", many = "Gem bags" },
	{ bit = 1024, color = { 0.80, 0.52, 0.30 }, name = "Mining bag", many = "Mining bags" },
}
-- A kind not listed: steel, lighter.
local OTHER = { color = { 0.62, 0.66, 0.72 }, name = "Special bag", many = "Special bags" }
-- The reagent bag has a slot of its own and may say no family: sea green. Its slot wears that color empty too,
-- as no other bag fits there.
local REAGENTS = Enum.BagIndex.ReagentBag
local REAGENT = { color = { 0.42, 0.76, 0.70 }, name = "Reagent bag", many = "Reagent bags" }
local KEYS_COLOR = { 0.84, 0.70, 0.40 }  -- brass
-- The game's own reagent bag lesson. It waits for the game's bags to open, which never happens while ours
-- stand in for them, so its tip would stay up. The column teaches it instead.
local REAGENT_LESSON = "TutorialReagentBag"
local CARRIED = { first = Enum.BagIndex.Backpack, last = Enum.BagIndex.Bag_4 }   -- the bags that hold items
local swap                 -- a bag swap halfway: { inv, bag, slot, id, at }
local SWAP_WAIT = 5        -- seconds a bag swap waits for its first move to land
local SWAP_SAY = {
	hover = "Drop to swap. What's in this bag moves into the new one.",
	empty = "Right-click: empty it into your other bags.",
	stop = "Right-click: stop emptying it.",
	room = "make room outside the bag you're swapping out, then drop the new one again.",
	fight = "bag slots wait out a fight. Try again when it's over.",
}

local band, rule
local entries = {}         -- our slots
local own, down, refused   -- the default bar's own rolesets; whether it is stood down; the engine wouldn't
local later = {}           -- protected work waiting for the end of combat, by key
local kit = Skin.NewKit()  -- the restyle of the default bar
local hooked, painted = false, false

local function WhenFree(key, fn)
	if InCombatLockdown() then
		later[key] = fn
	else
		later[key] = nil
		fn()
	end
end

function BagBar.Each(fn)
	for _, e in ipairs(entries) do fn(e) end
end

-- The column's slot a button is, or nil.
function BagBar.Of(button)
	for _, e in ipairs(entries) do
		if e.button == button then return e end
	end
end

function BagBar.Frame()
	return band
end

-- The default bar, restyled

-- The backpack and key ring are always filled; a bag slot only with a bag equipped.
local function Filled(button)
	local name = button:GetName()
	if not (type(name) == "string" and name:find("^Character%a*Bag%d+Slot$") and button.HasBagEquipped) then return true end
	return button:HasBagEquipped() and true or false
end

local tiles = setmetatable({}, { __mode = "k" })   -- button -> what its tile is dressed with, made once
local function PaintButton(button)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Unmask(button.icon, button.SquareMask)
	kit:Crop(button.icon, CROP, 1 - CROP, CROP, 1 - CROP)
	local filled = Filled(button)
	local tile = tiles[button]
	if not tile then
		tile = { icon = button.icon, kin = true }
		tiles[button] = tile
	end
	kit:Tile(button, tile):Empty(not filled)
	kit:Fade(button.icon, filled and 1 or 0)
	kit:Lit(button:GetPushedTexture(), button, SC.lit)
	kit:Lit(button.SlotHighlightTexture, button, SC.on)   -- shown while that bag is open
	kit:Number(button.Count)
	kit:Number(button.FreeSlots)
end

-- Dividers are pooled and created as the bar lays out.
local function HideDividers()
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = BagsBar[key]
		if pool then
			for divider in pool:EnumerateActive() do kit:Hide(divider) end
		end
	end
end

local function PaintDefault()
	kit:Hide(BagsBar.BorderArt)
	for _, button in MainMenuBarBagManager:EnumerateBagButtons() do PaintButton(button) end
	kit:Button(BagBarExpandToggle, SC.glyph, SC.glyph, SC.hover)
	HideDividers()
	painted = true
end

local function Hook()
	if hooked then return end
	hooked = true
	for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
		hooksecurefunc(button, "UpdateTextures", function(self)
			if painted then PaintButton(self) end
		end)
	end
	hooksecurefunc(BagsBar, "UpdateDividers", function()
		if painted then HideDividers() end
	end)
end

-- The default containers are reparented (Takeover.lua) and never signal "open", so the lights are set here.
local function LightDefault()
	if down or not ns.Takeover.IsOn() then return end
	local open = ns.Takeover.Visible()
	for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
		button.SlotHighlightTexture:SetShown(open)
	end
end

-- Standing the default bar down

local function StandDown()
	if down or refused then return end
	local tags = BagsBar:GetRolesetNames()
	-- A frame with no tags returns "roleless".
	own = (#tags > 0 and tags[1] ~= "roleless") and table.concat(tags, ",") or false
	BagsBar:SetRolesets(BLOCKED)
	-- Only a shown frame can confirm the engine filters it.
	if BagsBar:IsShown() and not BagsBar:IsRolesetFiltered() then
		BagsBar:SetRolesets(own or nil)
		refused = true
		T:Print("the default bag bar can't be hidden on this client, so it stays.")
		return
	end
	down = true
	ns.Own("bagbar", true)
end

local function Restore()
	if not down then return end
	BagsBar:SetRolesets(own or nil)
	down = false
	ns.Own("bagbar", false)
end

-- The column

-- Never read where the game has no key ring.
local function Keys()
	local n = 0
	if C_ActionBar.ShouldShowKeyring() ~= true then return n end
	for slot = 1, C_Container.GetContainerNumSlots(KEYS) do
		if C_Container.GetContainerItemInfo(KEYS, slot) then n = n + 1 end
	end
	return n
end

-- A special bag's kind, or nil for an ordinary bag: by the family it says, and the reagent bag by its slot.
local function Kind(bag)
	local _, family = C_Container.GetContainerNumFreeSlots(bag)
	if not issecretvalue(family) and type(family) == "number" and family ~= 0 then
		for _, def in ipairs(FAMILY) do
			if math.floor(family / def.bit) % 2 == 1 then return def end
		end
		return OTHER
	end
	if bag == REAGENTS then
		local slots = C_Container.GetContainerNumSlots(bag)
		if not issecretvalue(slots) and type(slots) == "number" and slots > 0 then return REAGENT end
	end
	return nil
end

-- The color of a bag's kind, or nil for an ordinary bag.
local function KindColor(bag)
	local def = Kind(bag)
	return def and def.color
end
BagBar.KindColor = KindColor

-- The same with its name, and its name for several. The key ring is a kind of its own.
function BagBar.Kind(bag)
	if bag == KEYS then return KEYS_COLOR, "Keys", "Keys" end
	local def = Kind(bag)
	if def then return def.color, def.name, def.many end
end

-- Whether an item is a bag, and whether a reagent bag.
local function BagItem(id)
	if not id then return false, false end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
	local bag = class == Enum.ItemClass.Container or class == Enum.ItemClass.Quiver
	return bag, class == Enum.ItemClass.Container and sub == Enum.ItemContainerSubclass.Reagent
end

-- A reagent bag you carry and don't wear.
local function CarriesReagentBag()
	for bag = CARRIED.first, CARRIED.last do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local _, reagent = BagItem(C_Container.GetContainerItemID(bag, slot))
			if reagent then return true end
		end
	end
	return false
end

-- The bag a bag you carry lies in (and what it is), or nil for anything else you carry.
local function Inside()
	local loc = CursorHasItem() and C_Cursor.GetCursorItem()
	if not (loc and loc:IsBagAndSlot()) then return nil end
	local from, at = loc:GetBagAndSlot()
	local id = C_Container.GetContainerItemID(from, at)
	if BagItem(id) then return from, id end
end

-- The first free slot of a bag that holds anything, other than `skip`.
local function FreeOutside(skip)
	for bag = CARRIED.first, CARRIED.last do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if bag ~= skip and family == 0 and free > 0 then
			for slot = 1, C_Container.GetContainerNumSlots(bag) do
				if not C_Container.GetContainerItemID(bag, slot) then return bag, slot end
			end
		end
	end
end

-- A pickup or a drop of ours has the game show or hide its action bars' empty buttons, which it may not do for
-- an addon in a fight. So a bag slot changes out of one only.
function BagBar.Fight()
	if not InCombatLockdown() then return false end
	T:Print(SWAP_SAY.fight)
	return true
end

-- Something carried is let go on a slot: a key goes on the ring, and anything else is the game's to put in that
-- bag, or, a bag, to wear there (what the old one held moves into it). It can't swap a bag for the one it lies
-- in, so that one is first set down in another bag, and put on once it has landed there (Settle).
local function Drop(e)
	if not CursorHasItem() or BagBar.Fight() then return end
	if e.kind == "keys" then
		PutKeyInKeyRing()
		return
	end
	local from, id = Inside()
	if not (e.filled and from == e.bag) then
		PutItemInBag(e.inv)
		return
	end
	local bag, slot = FreeOutside(e.bag)
	if not bag then
		T:Print(SWAP_SAY.room)
		return
	end
	C_Container.PickupContainerItem(bag, slot)
	swap = { inv = e.inv, bag = bag, slot = slot, id = id, at = GetTime() }
end

-- A worn bag dragged off its slot.
local function Pick(e)
	if not e.filled or BagBar.Fight() then return end
	PickupBagFromSlot(e.inv)
end
BagBar.Pick = Pick   -- (and from a gamepad: Pad.Column)

-- A worn bag emptied into the other bags you carry, an item at a time: the game takes no bag off that still
-- holds something. Asked again while it runs, it stops.
local function Unload(e)
	if ns.Empty.Bag() == e.bag then
		ns.Empty.Stop()
		return
	end
	local into = {}
	for bag = CARRIED.first, CARRIED.last do
		if bag ~= e.bag then into[#into + 1] = bag end
	end
	ns.Empty.Start(e.bag, into)
end
BagBar.Unload = Unload

-- Once the new bag has landed outside the old one, it is put on.
local function Settle()
	if not swap then return end
	if GetTime() - swap.at > SWAP_WAIT or CursorHasItem() or InCombatLockdown() then
		swap = nil
		return
	end
	local info = C_Container.GetContainerItemInfo(swap.bag, swap.slot)
	if not info or info.itemID ~= swap.id or info.isLocked then return end
	local s = swap
	swap = nil
	C_Container.PickupContainerItem(s.bag, s.slot)
	PutItemInBag(s.inv)
end

-- Whether the keys' run is asked for: by the key ring's slot (remembered), or by the game's own key ring while
-- that is open.
local function KeysUp()
	local _, keys = ns.Takeover.Visible()
	return keys == true or T.db.keys == true
end

function BagBar.KeysShown()
	return KeysUp() and Keys() > 0
end

-- What a bag slot holds now: whether a bag is worn there, its kind's color, and (the reagent slot, empty) whether a
-- reagent bag waits in your bags. Returns the bag's picture.
local function Read(e)
	local icon = GetInventoryItemTexture("player", e.inv)
	e.filled = icon ~= nil
	e.color = e.filled and KindColor(e.bag) or (e.bag == REAGENTS and REAGENT.color) or nil
	e.special = e.color ~= nil
	e.waiting = e.bag == REAGENTS and not e.filled and CarriesReagentBag()
	return icon
end

-- The game's bag bar under the menu, while our window holds your bags: its slots work as the column's (below).
local bar = {}         -- { button, kind = "bag" | "keys" | "pack", inv, bag, filled, color, catch, light }
local barOf = {}       -- the same, by the game's button

-- (Each light is made hidden and only ever shown here: set only when it turns.)
local function Light(e)
	local lit = ((e.kind == "keys" and BagBar.KeysShown()) or e.waiting == true or (e.kind == "bag" and ns.Empty.Bag() == e.bag)) and true or false
	if lit == (e.lit or false) then return end
	e.lit = lit
	e.light:SetShown(lit)
end
local function Relight()
	for _, e in ipairs(entries) do Light(e) end
	for _, e in ipairs(bar) do
		if e.light then Light(e) end
	end
end

-- Returns true when the slot changed sides of the rule, or the key ring got its first key or lost its last (the
-- keys' run in the grid comes and goes with them): the window is laid out again.
local function Paint(e)
	local slot = e.slot
	local was = e.special
	local turned = false
	if e.kind == "keys" then
		-- Until the first key is found the ring is a dim slot, as the default one.
		local known = GetCVarBool("showKeyring") == true
		local n = Keys()
		turned = e.keyed ~= nil and e.keyed ~= (n > 0)
		e.keyed = n > 0
		e.filled = true
		e.icon:SetAlpha(known and 1 or 0.4)
		slot:Empty(not known)
		e.count:SetText(n > 0 and n or "")
	else
		local icon = Read(e)
		local locked = e.filled and IsInventoryItemLocked(e.inv) == true
		-- (Its icon set only when it changed: every bag is painted again after any bag changes.)
		if not e.drawn or e.drawnIcon ~= icon or e.drawnLocked ~= locked then
			e.drawn, e.drawnIcon, e.drawnLocked = true, icon, locked
			e.icon:SetTexture(icon)
			e.icon:SetShown(e.filled)
			e.icon:SetDesaturated(locked)
		end
		slot:Empty(not e.filled)
		slot:Steel(e.color)
		-- An ordinary bag shows its quality; a kind's color says enough.
		slot:Quality((e.filled and not e.special) and GetInventoryItemQuality("player", e.inv) or nil)
	end
	return was ~= e.special or turned
end

-- Down the band: the ordinary bags, then past the rule the bags of a kind and the key ring.
local function Layout()
	if not band then return end
	local order = {}
	local function Take(test)
		for _, e in ipairs(entries) do
			local show = e.kind ~= "keys" or C_ActionBar.ShouldShowKeyring() == true
			e.button:SetShown(show)
			if show and test(e) then order[#order + 1] = e end
		end
	end
	Take(function(e) return e.kind == "bag" and not e.special end)
	Take(function(e) return e.kind == "bag" and e.special end)
	Take(function(e) return e.kind == "keys" end)

	local at, ruleAt = 0, nil
	for i, e in ipairs(order) do
		local past = e.kind == "keys" or e.special
		if i > 1 then
			if past and not ruleAt then
				ruleAt = at + SEAM / 2
				at = at + SEAM
			else
				at = at + GAP
			end
		end
		e.button:ClearAllPoints()
		e.button:SetPoint("TOPLEFT", band, "TOPLEFT", 0, -at)
		at = at + SIZE
	end
	rule:ClearAllPoints()
	if ruleAt then rule:SetPoint("LEFT", band, "TOPLEFT", 0, -ruleAt) end
	rule:SetShown(ruleAt ~= nil)
	band:SetSize(SIZE, math.max(at, SIZE))
end

local function Repaint()
	for _, e in ipairs(bar) do
		if e.kind == "bag" then Read(e) end
	end
	local moved = false
	for _, e in ipairs(entries) do
		if Paint(e) then moved = true end
	end
	Relight()
	if moved and band then
		Layout()
		ns.Window.Refresh()
	end
end

-- Under a worn bag's tooltip: what a drop or a right-click does.
local function Hint(e, tip)
	if Inside() then
		tip:AddLine(SWAP_SAY.hover, C.alert[1], C.alert[2], C.alert[3], true)
	elseif ns.Empty.Bag() == e.bag then
		tip:AddLine(SWAP_SAY.stop, C.dim[1], C.dim[2], C.dim[3], true)
	elseif not CursorHasItem() and ns.Empty.Holds(e.bag) > 0 then
		tip:AddLine(SWAP_SAY.empty, C.dim[1], C.dim[2], C.dim[3], true)
	end
end

local function Enter(e)
	local button = e.button
	if e.kind == "keys" then
		local n = Keys()
		UI.Tip(button, "Key ring", n == 0 and "No keys yet." or (n .. (n == 1 and " key" or " keys")), {
			side = "RIGHT",
			hints = n > 0 and { { "left", KeysUp() and "Hide your keys" or "Show your keys" } } or nil,
		})
		-- Their slots in the grid, empty ones too, stand out in brass.
		if BagBar.KeysShown() then ns.Window.Focus(KEYS, KEYS_COLOR) end
	elseif e.filled then
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
		GameTooltip:SetInventoryItem("player", e.inv)
		Hint(e, GameTooltip)
		GameTooltip:Show()
		-- Its slots in the grid, empty ones too, stand out in its kind's color, or the accent's light.
		ns.Window.Focus(e.bag, e.color or C.hot)
	elseif e.bag == REAGENTS then
		UI.Tip(button, "Reagent bag slot", e.waiting and "Drag your reagent bag here." or "Only a reagent bag fits here.",
			{ side = "RIGHT" })
	else
		UI.Tip(button, "Bag slot", "Drag a bag here to carry it.", { side = "RIGHT" })
	end
end

local function Leave(e)
	UI.TipHide(e.button)
	if e.kind == "bag" then GameTooltip:Hide() end
	ns.Window.Focus(nil)
end

-- Your keys' run in the grid, shown or hidden: remembered. (The game's own key ring, if that is what has them
-- up, is closed with it.)
function BagBar.ToggleKeys()
	local show = not KeysUp()
	local _, keysUp = ns.Takeover.Visible()
	if keysUp then ns.Takeover.CloseKeys() end
	T.db.keys = show
	Relight()
	ns.Window.Refresh()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- A click with something carried puts it in. With nothing: the key ring's slot shows or hides your keys, and a
-- right-click on a worn bag empties it.
local function Click(e, button)
	if CursorHasItem() then
		Drop(e)
	elseif e.kind == "keys" then
		BagBar.ToggleKeys()
	elseif button == "RightButton" and e.filled then
		Unload(e)
	end
end

-- The game's bar under the menu
-- While our window holds your bags, the game's bag slots do what the column's do. Hovering one lights its bag in
-- the grid, and its tooltip says what a right-click does. A catch of ours lies over each slot. It takes no hover,
-- so the game's tooltip and highlight stay. A pickup or a drop the game's own slot makes stays clean, so every
-- click it handles as the column would goes through to it. The catch takes only a right-click on a bag, the key
-- ring's click, and a bag dropped on the bag it lies in. It is set again as the cursor changes, out of a fight.
-- Its handlers still do everything, for when a fight keeps it from changing. The backpack keeps the game's
-- clicks: it is only lit in the grid.

local keybinding = false   -- the game's quick keybind mode is up: its clicks are the game's

-- A light of the column's make on someone else's slot: the slot's glow in `color`.
local function Glow(texture, to, color)
	texture:SetBlendMode("BLEND")
	Slot.Follow(texture, "glow", to)
	UI.Tint(texture, color)
end

local function Ours()
	return ns.Takeover.IsOn() and not keybinding
end

local function ShowCatches()
	local on = Ours()
	for _, e in ipairs(bar) do
		if e.catch then e.catch:SetShown(on) end
	end
end

-- Which clicks a catch lets through to the game's slot: "all", "left" or "none".
local function Through(e)
	if CursorHasItem() then
		-- (A bag dropped on the bag it lies in: the game can't, so ours swaps them.)
		if e.kind == "bag" and e.filled and Inside() == e.bag then return "none" end
		return "all"
	end
	return e.kind == "bag" and "left" or "none"
end

local function Pass()
	if InCombatLockdown() then
		later.pass = Pass
		return
	end
	for _, e in ipairs(bar) do
		local catch = e.catch
		local through = catch and Through(e)
		if through and through ~= catch.through then
			catch.through = through
			if through == "all" then
				catch:SetPassThroughButtons("LeftButton", "RightButton")
			elseif through == "left" then
				catch:SetPassThroughButtons("LeftButton")
			else
				catch:SetPassThroughButtons()
			end
		end
	end
end

local function BarClick(e, click)
	if e.kind == "bag" then Read(e) end
	if CursorHasItem() or e.kind == "keys" or click == "RightButton" then
		Click(e, click)
	elseif e.filled then
		ns.Takeover.Toggle()
	end
end

local function BarEnter(e)
	if not Ours() then return end
	if e.kind == "keys" then
		local n = Keys()
		GameTooltip:AddLine(n == 0 and "No keys yet." or (n .. (n == 1 and " key" or " keys")), C.text[1], C.text[2], C.text[3])
		if n > 0 then
			GameTooltip:AddLine(KeysUp() and "Click: hide your keys." or "Click: show your keys.", C.dim[1], C.dim[2], C.dim[3], true)
		end
		GameTooltip:Show()
		if BagBar.KeysShown() then ns.Window.Focus(KEYS, KEYS_COLOR) end
	elseif e.kind == "pack" then
		ns.Window.Focus(e.bag, C.hot)
	else
		Read(e)
		if e.filled then ns.Window.Focus(e.bag, e.color or C.hot) end
	end
end

-- The tooltip the game redraws while the mouse rests: the hint goes on each time it is drawn.
local function BarTip(tip)
	if tip ~= GameTooltip or not Ours() then return end
	local e = barOf[tip:GetOwner()]
	if e and e.kind == "bag" and e.filled then Hint(e, tip) end
end

local function Catch(e)
	local source = e.button
	local catch = CreateFrame("Button", nil, source)
	e.catch = catch
	catch:SetAllPoints(source)
	catch:SetFrameLevel(source:GetFrameLevel() + 2)
	catch:SetMouseMotionEnabled(false)
	catch:RegisterForClicks("AnyUp")
	catch:SetPushedTexture(Skin.BAR)
	Glow(catch:GetPushedTexture(), source, SC.lit)
	e.light = catch:CreateTexture(nil, "OVERLAY", nil, 1)
	e.light:Hide()
	Glow(e.light, source, e.kind == "keys" and KEYS_COLOR or SC.on)
	catch:SetScript("OnClick", function(_, click) BarClick(e, click) end)
	catch:SetScript("OnReceiveDrag", function()
		if e.kind == "bag" then Read(e) end
		Drop(e)
	end)
	if e.kind == "bag" then
		catch:RegisterForDrag("LeftButton")
		catch:SetScript("OnDragStart", function()
			Read(e)
			Pick(e)
		end)
	end
end

local function BuildBar()
	for _, source in MainMenuBarBagManager:EnumerateBagButtons() do
		local e = { button = source }
		if source == KeyRingButton then
			e.kind, e.bag = "keys", KEYS
		elseif type(source.IsBackpack) == "function" and source:IsBackpack() then
			e.kind, e.bag = "pack", Enum.BagIndex.Backpack
		else
			e.kind, e.inv, e.bag = "bag", source:GetID(), source:GetBagID()
			Read(e)
		end
		if e.kind ~= "pack" then Catch(e) end
		source:HookScript("OnEnter", function() BarEnter(e) end)
		source:HookScript("OnLeave", function() ns.Window.Focus(nil) end)
		bar[#bar + 1], barOf[source] = e, e
	end
	Pass()
	Shy.OnTip(Enum.TooltipDataType.Item, "bag bar", BarTip)
	EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled", function()
		keybinding = true
		ShowCatches()
	end, bar)
	EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled", function()
		keybinding = false
		ShowCatches()
	end, bar)
	ShowCatches()
end

-- A bag slot of the column's make on `parent`: the bag's picture in a compact slot (framed in `color`), a
-- pushed glow and a light to show while it is in use. `template`: the game's own button to make it from.
function BagBar.NewSlot(parent, color, template)
	local e = {}
	local button = CreateFrame("Button", nil, parent, template)
	e.button = button
	button:SetSize(SIZE, SIZE)
	button:RegisterForClicks("AnyUp")
	e.icon = button:CreateTexture(nil, "BORDER")
	e.icon:SetAllPoints(button)
	e.icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
	-- A pushed texture is set from an asset; the slot then lays its glow over it.
	button:SetPushedTexture(Skin.BAR)
	e.light = button:CreateTexture(nil, "OVERLAY", nil, 1)
	e.light:Hide()
	e.count = button:CreateFontString(nil, "OVERLAY")
	e.slot = Slot.New(button, { icon = e.icon, color = color, size = SIZE, kin = true })
	e.slot:Light(button:GetPushedTexture(), SC.lit)
	e.slot:Light(e.light, color or SC.on)
	e.slot:Count(e.count)
	return e
end

local function Make(source)
	local kind = source == KeyRingButton and "keys" or "bag"
	local e = BagBar.NewSlot(band, kind == "keys" and KEYS_COLOR or nil)
	e.source, e.kind, e.special = source, kind, false
	if e.kind == "keys" then
		e.bag, e.color = KEYS, KEYS_COLOR
		e.icon:SetTexture(KEYS_ICON)
	else
		e.inv, e.bag = source:GetID(), source:GetBagID()
	end
	local button = e.button
	button:SetScript("OnEnter", function() Enter(e) end)
	button:SetScript("OnLeave", function() Leave(e) end)
	button:SetScript("OnClick", function(_, click) Click(e, click) end)
	button:SetScript("OnReceiveDrag", function() Drop(e) end)
	if e.kind == "bag" then
		button:RegisterForDrag("LeftButton")
		button:SetScript("OnDragStart", function() Pick(e) end)
	end
	return e
end

local function Rank(e)
	if e.kind == "keys" then return 100 end
	return e.inv
end

-- The rule across the column: a groove cut in the steel, a dark edge over a lit one, the light a
-- reflection that is brightest at the middle and fades toward the ends. No color: steel and white only.
local function MakeRule()
	rule = CreateFrame("Frame", nil, band)
	rule:SetSize(SIZE, 10)
	local wide = SIZE - 4
	rule.shade = rule:CreateTexture(nil, "ARTWORK")
	rule.shade:SetSize(wide, 1)
	rule.shade:SetPoint("CENTER", 0, 1)
	UI.Paint(rule.shade, { 0, 0, 0 }, 0.6)
	-- The lit edge in two halves, each fading away from the middle.
	rule.edge = rule:CreateTexture(nil, "ARTWORK")
	rule.edge:SetSize(wide / 2, 1)
	rule.edge:SetPoint("LEFT", rule, "CENTER", 0, 0)
	rule.edge:SetColorTexture(1, 1, 1, 1)
	rule.edge:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0.8), CreateColor(1, 1, 1, 0))
	rule.edgeLow = rule:CreateTexture(nil, "ARTWORK")
	rule.edgeLow:SetSize(wide / 2, 1)
	rule.edgeLow:SetPoint("RIGHT", rule, "CENTER", 0, 0)
	rule.edgeLow:SetColorTexture(1, 1, 1, 1)
	rule.edgeLow:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.8))
	-- A faint white bloom where the light is strongest.
	rule.glow = rule:CreateTexture(nil, "ARTWORK", nil, 1)
	rule.glow:SetTexture(Shy.Brand.GLOW)
	rule.glow:SetBlendMode("ADD")
	rule.glow:SetSize(wide, 12)
	rule.glow:SetPoint("CENTER", 0, 0.5)
	rule.glow:SetAlpha(0.16)
	rule:Hide()
end

local function Build()
	band = CreateFrame("Frame", nil, UIParent)
	band:SetSize(SIZE, SIZE)
	-- The hairline between the items and the column, as the one before a wing.
	band.line = band:CreateTexture(nil, "ARTWORK")
	band.line:SetPoint("TOPLEFT", band, "TOPLEFT", -7, 0)
	band.line:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", -7, 0)
	band.line:SetWidth(1)
	UI.Paint(band.line, C.border, UI.RULE.line)
	-- Opening the column: it comes up in a short fade.
	band.fade = band:CreateAnimationGroup()
	local alpha = band.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(0)
	alpha:SetToAlpha(1)
	alpha:SetDuration(UI.MOTION.slow)
	band.Reveal = function()
		band.fade:Stop()
		band.fade:Play()
	end
	band.OnRefresh = Relight
	if ns.Pad then ns.Pad.Column(band) end   -- (its keys on a gamepad)
	MakeRule()
	for _, source in MainMenuBarBagManager:EnumerateBagButtons() do
		if not (type(source.IsBackpack) == "function" and source:IsBackpack()) then entries[#entries + 1] = Make(source) end
	end
	table.sort(entries, function(a, b) return Rank(a) < Rank(b) end)
	for _, e in ipairs(entries) do Paint(e) end
	Layout()
	Relight()
	-- Shown for your own bags while the setting is on; the title strip's switch flips it.
	local placed = ns.Window.SetBand(band, nil,
		function(mine) return T.db.bagRow == true and mine ~= false end,
		function(on) T.db.bagRow = on and true or false end)
	if not placed then error("the window is not there to hold the bag column") end
end

-- The game's bag bar dressed as your other icons: when you ask for it (its setting), and whenever the game's action
-- bars are (ShySkin's bars part), so the two never stand apart in a theme.
local function Dressed()
	if T.asleep then return false end   -- (off: the bag bar is the game's, or ShySkin's to dress)
	if T.db.bagbar then return true end
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.Dressed ~= nil and skin:Dressed("bars") == true
end

local function Dress()
	if not down and Dressed() and not Shy.UI.LookGameArt() then
		Hook()
		PaintDefault()
	end
end

-- A new theme on the bar as it is dressed: only what wears its colors. Its slots follow the theme by themselves.
local function Recolor()
	for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
		kit:Tint(button:GetPushedTexture(), SC.lit, true)
		kit:Tint(button.SlotHighlightTexture, SC.on, true)
	end
	kit:Button(BagBarExpandToggle, SC.glyph, SC.glyph, SC.hover)
end

function BagBar.Apply()
	-- (The column in our window is what stands in for the game's bag buttons: with the window off they come back,
	-- or there would be none on the screen at all.)
	if T.db.bar and ns.Takeover.IsOn() then WhenFree("stand", StandDown) else WhenFree("stand", Restore) end
	-- (In a look that keeps the game's art its bag bar stays the game's: UI.LookGameArt.) Painted over what it wears:
	-- only what this paint leaves alone goes back (kit:Repaint).
	painted = false
	kit:Repaint(Dress)
	LightDefault()
	ShowCatches()
	Repaint()
	if band then ns.Window.Refresh() end
end

-- Where the bag buttons are, as one choice: "window" is the column beside the items with the default bar
-- off the screen, "screen" the default bar and no column.
function T:BagButtons()
	return T.db.bar and "window" or "screen"
end

function T:SetBagButtons(where)
	local window = where ~= "screen"
	T.db.bar, T.db.bagRow = window, window
	BagBar.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The key that opens the bags, as the game writes it; nil with none bound.
function T:BagsKey()
	local key = GetBindingKey("TOGGLEBACKPACK") or GetBindingKey("OPENALLBAGS")
	return key and GetBindingText(key) or nil
end

function BagBar.Init()
	-- Once per profile: carry over ShySkin's bag bar setting.
	if not T.db.adoptedBagbar then
		T.db.adoptedBagbar = true
		local old = ShySkinDB
		if type(old) == "table" and type(old.modules) == "table" and old.modules.bagbar == false then T.db.bagbar = false end
	end
	-- (The column stands in the window: made with it, in the turns after login.)
	ns.Window.Ahead(function()
		local made, why = pcall(Build)
		if not made then
			band = nil
			T:Print("the bag column failed to load: " .. tostring(why))
			geterrorhandler()(why)
		end
	end)
	local ok, err = pcall(BuildBar)
	if not ok then
		T:Print("the bag bar's extras failed to load: " .. tostring(err))
		geterrorhandler()(err)
	end
	BagBar.Apply()

	ns.Takeover.OnChange(function()
		Relight()
		LightDefault()
	end)
	ns.Empty.OnChange(Relight)   -- (a bag being emptied is lit until it is done)
	-- The game's reagent bag tip goes while our bags stand in for the game's.
	local function Unteach()
		if ns.Takeover.IsOn() then HelpTip:HideAllSystem(REAGENT_LESSON) end
	end
	hooksecurefunc(HelpTip, "Show", function(_, _, info)
		if info and info.system == REAGENT_LESSON then Unteach() end
	end)
	ns.Takeover.OnSwitch(Unteach)
	ns.Takeover.OnSwitch(function() BagBar.Apply() end)
	-- The default bags clear every bag light when the mouse leaves an item.
	EventRegistry:RegisterCallback("ContainerFrameItemButton.ExitButton", function()
		C_Timer.After(0, LightDefault)
	end, BagBar)
	-- The game's bar painted again in the theme worn, or the game's own in a look that keeps its art. (The column's
	-- slots follow the theme by themselves, and what they hold is the same: nothing of it is read again. The window
	-- lays itself out again for a look of its own: Window.lua.)
	-- (Into or out of a look that keeps the game's art, or the bar not dressed: painted again whole, a job in turns.
	-- Asked again before its turn, it runs once.)
	local function Painted()
		painted = false
		kit:Repaint(Dress)
	end
	Shy:On("SHY_THEME", function()
		if painted and not down and Dressed() and not Shy.UI.LookGameArt() then
			Recolor()
			return
		end
		-- (Nothing painted and nothing to paint: no work at all.)
		if not painted and (down or not Dressed() or Shy.UI.LookGameArt()) then return end
		Shy.Turns.Do(Painted, kit, Shy.Turns.RANK.piece)
	end)
	-- (The action bars dressed or let go of from the restyle's own rows: the bag bar goes with them.)
	Shy:On("SHY_SETTING", function(addon, key)
		local skin = Shy.addons.Skin
		if addon ~= nil and addon == skin and (key == "on" or key == "modules.bars") then BagBar.Apply() end
	end)
	-- (ShySkin turned off or on with no reload changes none of its settings: the bars go with it all the same.)
	Shy:On("SHY_SLEPT", function(addon) if addon and addon.suffix == "Skin" and not T.asleep then BagBar.Apply() end end)
	Shy:On("SHY_JOINED", function() if not T.asleep then BagBar.Apply() end end)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "CVAR_UPDATE", "PLAYER_REGEN_ENABLED", "CURSOR_CHANGED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, arg)
		if event == "CURSOR_CHANGED" then
			Pass()
		elseif event == "PLAYER_REGEN_ENABLED" then
			if not next(later) then return end
			local work = later
			later = {}
			for _, fn in pairs(work) do fn() end
		elseif event == "CVAR_UPDATE" then
			if arg == "showKeyring" then Repaint() end
		else
			Settle()
			Repaint()
			Pass()   -- (a bag put on or taken off)
		end
	end)
end
