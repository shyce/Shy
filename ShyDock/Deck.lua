-- The deck: one panel with one header that holds ShyQuest's quests and the group's status, stacked.
--
-- `base` is the Shy.HUD box, one unit tall and only an anchor. The boxes stack up from it. `column` is the panel you
-- see, a child of base. The boxes' backgrounds are hidden while they're in it, and the whole stack moves as one.
-- Arrange.lua picks the boxes (DECK, TABS), places the base and sizes the column (D.Stand).
--
-- The header belongs to the box that folds (toggle.caret, ShyQuest's). The other boxes are switched from its
-- right-click menu.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local C = UI.colors

local D = {}
ns.Deck = D
D.ORDER = 40   -- its layer (Shy.Layers), under its boxes
D.SEAM_ALPHA = UI.RULE.line   -- the line between two boxes

local HEADER = UI.HEAD_STRIP
local RULE = UI.LINE                    -- accent line under the header
local EDGE = 3                          -- panel edge thickness
-- Added under the header when it's folded, so the deck comes to UI.FOLDED with the base's one unit.
local SHUT = UI.FOLDED - HEADER - 1
local PART = "deck"                     -- the header's name, for looks that style it differently
-- Returns the header height the current look sets, or nil for the usual one.
local function Tall()
	local dress = UI.Dressed(PART)
	return dress and dress.head and dress.head.tall or nil
end
-- Boxes whose updates can change the header or the deck's place.
local LOOKED = { shyquest = true, shyxp = true, ["shy.party"] = true }

local base, column, look
local up = false
local away = false                      -- what Away returned at the last D.Show or D.Hide
local seams = {}                        -- hairlines between docked boxes

-- The header

local head = {}   -- the header's current title, fold and look, so unchanged ones aren't set again
local looks = 0   -- counts look changes, so D.Stand knows to lay the header out again

-- Turns a box on or off, or folds the one that folds. Applied right away so nothing lags a frame.
local function Flip(box)
	local toggle = box.toggle
	toggle.set(not toggle.get())
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
	ns.Arrange.Apply("deck switch")
	if D.fold == box then D.head:Set(toggle.get()) end
end

-- Titles the header after the box that folds. With none, it's named after the first box and has no caret.
local function ShowHead(boxes)
	local fold
	for _, box in ipairs(boxes) do
		if box.toggle.caret then
			fold = box
			break
		end
	end
	D.fold, D.boxes = fold, boxes
	local named = fold or boxes[1]
	local title = named and named.toggle.label or ""
	if head.title ~= title then
		head.title = title
		D.head:SetTitle(title)
	end
	local foldable = fold ~= nil
	if head.foldable ~= foldable then
		head.foldable = foldable
		D.head:SetFoldable(foldable, true)
	end
	if fold then D.head:Set(fold.toggle.get()) end
end

-- Whether Edit Mode leaves the deck out: it's switched on, but there's nothing to put in it. The objectives can be in its
-- place then. Switched off, it stays listed in Edit Mode, where you can turn it on. The gamepad layout has no deck.
local function Away()
	return not up and (T.db.deck == true or ns.Layout.Pad())
end

-- Shows the deck for `boxes` and returns the base. With no boxes it hides the deck and returns nil.
function D.Show(boxes)
	if #boxes == 0 then
		D.Hide()
		return nil
	end
	ShowHead(boxes)
	if not up or not base:IsShown() then
		up, away = true, false
		column:Show()
		Shy.HUD.Update(base)
	end
	return base
end

-- What D.Stand last set. x and y are its top right corner while that's pinned to the screen, `over` its height above
-- the base.
local stood = { look = 0 }
local NONE = {}
-- Anchors the column's top to the base again, so it moves with it.
local function Loose()
	if not stood.y then return end
	stood.x, stood.y, stood.right, stood.hung = nil, nil, nil, nil
	stood.on = stood.over
	column:SetPoint("TOPRIGHT", base, "TOPRIGHT", 0, stood.over)
end
-- Sizes the column around the boxes. Returns the header's height in the base's units.
--   rise         the boxes' height above the base, in screen units. 0 when folded, which leaves only the header.
--   edges        heights where one box ends and the next begins
--   right, top   pins the top right corner to the screen: right from its middle, top from its bottom. Used under the
--                minimap, so the header doesn't shake while you size a box by its bottom edge. nil: anchored to base.
function D.Stand(rise, edges, right, top)
	local scale = base:GetScale()
	local open = rise > 0
	local over = rise / scale + D.Head(open)
	stood.over = over
	if right and top then
		local x, y = right / scale, top / scale
		if stood.x ~= x or stood.y ~= y then
			stood.x, stood.y, stood.on = x, y, nil
			column:SetPoint("TOPRIGHT", UIParent, "BOTTOM", x, y)
		end
		stood.right, stood.hung = right, top
	elseif stood.y then
		Loose()
	elseif stood.on ~= over then
		stood.on = over
		column:SetPoint("TOPRIGHT", base, "TOPRIGHT", 0, over)
	end
	if stood.open ~= open or stood.look ~= looks then
		stood.open, stood.look = open, looks
		column.hit:SetHeight(Tall() or HEADER)
		UI.FoldLine(column, open)
		Shy.HUD.Folded(base, not open)
	end
	stood.rise, stood.edges = rise, edges
	edges = edges or NONE
	for i, edge in ipairs(edges) do
		local y = edge / scale
		local seam = seams[i]
		if not seam then
			seam = column:CreateTexture(nil, "ARTWORK")
			seam:SetHeight(1)
			UI.Paint(seam, C.rowEdge, D.SEAM_ALPHA)
			seams[i] = seam
		end
		if seam.y ~= y then
			seam.y = y
			seam:ClearAllPoints()
			seam:SetPoint("BOTTOMLEFT", base, "TOPLEFT", EDGE, y)
			seam:SetPoint("BOTTOMRIGHT", base, "TOPRIGHT", -EDGE, y)
		end
		if not seam.up then
			seam.up = true
			seam:Show()
		end
	end
	for i = #edges + 1, #seams do
		local seam = seams[i]
		if seam.up ~= false then
			seam.up = false
			seam:Hide()
		end
	end
	return D.Head(open)
end

-- Returns the header's height above the boxes, with the line under it. Pass open = false for the folded deck.
function D.Head(open)
	local tall = Tall()
	if tall then return (open == false) and tall - 1 or tall end
	return HEADER + ((open == false) and SHUT or RULE)
end
-- Returns how far the column's top is above the base, as last set.
function D.Over() return stood.over end

-- Returns the deck's panel, or nil while it's hidden. ShyQuest puts its page buttons in the header (UI.OnHead).
function T:DeckHeader()
	if not (up and column) then return nil end
	return column
end

function D.Fit(width)
	if math.abs(base:GetWidth() - width) > Console.HAIR then base:SetWidth(width) end
end

-- Joins a box to the deck's layer, so they're raised together with the box above the panel. `on` false lets it go.
local held = {}
function D.Hold(box, on)
	if not D.layered then return end
	local Layers = Shy.Layers
	if not on then
		if held[box] then
			held[box] = nil
			Layers.Join(box, nil)
		end
		return
	end
	if not held[box] then
		if not Layers.Of(box) then return end
		held[box] = true
		Layers.Join(box, base)
	end
	-- Under the panel: raise the box alone first, then the deck with everything in it.
	if Layers.Above(base, box) then
		Layers.Join(box, nil)
		Layers.Raise(box)
		Layers.Join(box, base)
		Layers.Raise(base)
	end
end

-- Lets go of every box that isn't in `boxes`.
function D.Only(boxes)
	for box in pairs(held) do
		local there = false
		for i = 1, #boxes do
			if boxes[i] == box then there = true end
		end
		if not there then D.Hold(box, false) end
	end
end

function D.Hide()
	for box in pairs(held) do D.Hold(box, false) end
	if not base then return end
	local was = up
	up = false
	-- Edit Mode can show the base of a hidden deck. The panel would still have the last title and height.
	if was then column:Hide() end
	local gone = Away()
	if was or away ~= gone then
		away = gone
		Shy.HUD.Update(base)
	end
end

-- The folding box's menu entries, then a checkbox for each other box.
local function HeadMenu(root)
	local menu = D.fold and D.fold.toggle.menu
	if menu then
		menu(root)
		root:CreateDivider()
	end
	for _, box in ipairs(D.boxes or NONE) do
		if box ~= D.fold then
			local toggle = box.toggle
			root:CreateCheckbox(toggle.label, function() return toggle.get() == true end, function() Flip(box) end)
		end
	end
end

-- Returns true while the mouse is over the panel.
local function Over()
	if not column then return false end
	local seen = column:IsVisible()
	if issecretvalue(seen) or seen ~= true then return false end
	local over = column:IsMouseOver()
	return not issecretvalue(over) and over == true
end

function D.Start()
	base = Shy.HUD.Create({
		id = "shydock-deck", title = "Deck", name = "ShyDockDeck", group = "screen",
		width = Console.DECK, height = 1,
		point = { "BOTTOMLEFT", "BOTTOM", -Console.DECK / 2, Console.PLACEHOLDER },   -- until Arrange.lua places it
		shown = function() return up end,
		away = Away,
		switch = {
			get = function() return T.db.deck == true end,
			set = function(on) Shy.Settings.Change("Dock", "deck", on and true or false) end,
		},
		grip = false,   -- you resize the boxes in it instead
		host = true,    -- the menu docks under it
		layer = { order = D.ORDER, hit = Over },
	})
	Shy.HUD.Manage(base, base)

	column = CreateFrame("Frame", nil, base)
	column:Hide()
	-- With Shy.Layers, D.Hold keeps the boxes above the panel. Without, the panel goes one strata lower.
	D.layered = Shy.Layers ~= nil and Shy.Layers.Of(base) ~= nil
	if not D.layered then column:SetFrameStrata("LOW") end
	column:SetPoint("BOTTOMLEFT", base, "BOTTOMLEFT", 0, 0)
	UI.Panel(column, { cap = true, title = HEADER, facets = false, hud = true, is = PART })
	Shy.HUD.Menu(base, column)    -- right-click menu, no dragging: only the header drags
	Shy.HUD.Cover(base, column)   -- in Edit Mode the whole column can be dragged

	-- The header: a left click folds, a drag moves the deck, a right-click opens its menu.
	local hit = CreateFrame("Button", nil, column)
	hit:SetPoint("TOPLEFT", EDGE, 0)
	hit:SetPoint("TOPRIGHT", -EDGE, 0)
	hit:SetHeight(HEADER)
	hit:SetFrameLevel(column:GetFrameLevel() + 1)
	D.head = UI.PieceHead(column, { button = hit })
	hit:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" or Shy.HUD.WasDragged(base) or not D.fold then return end
		Flip(D.fold)
	end)
	Shy.HUD.Manage(base, hit, HeadMenu)
	column.hit = hit
	D.Stand(0)
	D.base, D.column = base, column
	-- Something is about to move the base, so unpin the header to go with it. Resizing one of the deck's boxes keeps
	-- it pinned: Arrange.lua calls D.Stand at every step of that.
	Shy:On("SHY_HUD_MOVING", function(box)
		local whose = Shy.HUD.Sizing and select(3, Shy.HUD.Sizing())
		if box and whose == box and box.docked then
			for _, held in ipairs(D.boxes or NONE) do
				if held == box then return end
			end
		end
		Loose()
	end)
	hooksecurefunc(Shy.HUD, "Apply", function(placed)
		if placed == base then Loose() end
	end)

	-- A box's `wanted` and the caret have no event, so they're checked once after anything that can change them.
	look = Shy.Driver(base, "ShyDock deck: its boxes looked at", function()
		ns.Arrange.Watch()
		if D.fold then D.head:Set(D.fold.toggle.get()) end
	end)
	hooksecurefunc(Shy.HUD, "Update", function(box)
		if box and LOOKED[box.id] then D.Look() end
	end)
	if Shy.Party then
		hooksecurefunc(Shy.Party, "Run", D.Look)
		hooksecurefunc(Shy.Party, "Offers", D.Look)
	end
	if MinimapCluster then
		MinimapCluster:HookScript("OnShow", D.Look)
		MinimapCluster:HookScript("OnHide", D.Look)
	end
	local Theme = Shy.Theme
	head.worn, head.stamp = Theme.Look(), Theme.LookStamp()
	Shy:On("SHY_THEME", D.Relook)
end

-- Checks the header and the deck's place next frame.
function D.Look()
	if look then look:Wake() end
end

-- Lays the header out again if the look really changed. SHY_THEME also fires for colors.
function D.Relook()
	local Theme = Shy.Theme
	local worn, stamp = Theme.Look(), Theme.LookStamp()
	if worn == head.worn and stamp == head.stamp then return end
	head.worn, head.stamp = worn, stamp
	looks = looks + 1
	if up and D.boxes then
		ShowHead(D.boxes)
		if stood.rise then D.Stand(stood.rise, stood.edges, stood.right, stood.hung) end
	end
	-- A new header height moves the boxes.
	local tall = Tall()
	if tall ~= head.tall then
		head.tall = tall
		ns.Arrange.Apply("deck header")
	end
end
