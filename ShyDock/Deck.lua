-- The deck: one panel holding the HUD boxes that dock in the group column at the screen's top left
-- (ShyQuest's guide card, ShyGroup's status, ShyThreat's meter), under one header.
--
-- `base` is the Shy.HUD box, one unit tall: only an anchor. `column` (the panel) is its
-- child, one strata under the docked boxes, which hide their own edge and fill
-- (HUD's `docked`) and have no mover of their own: in layout mode the deck's mover
-- covers the whole column, so the stack moves as one piece. A box joins the deck
-- through the `toggle` it hands Shy.HUD.Create. A box in the deck stays in it: it has no
-- place of its own while the deck is on. Arrange.lua places the base and sizes the column (D.Stand).
-- The level is the guide's (ShyQuest's strip on its card), never the deck's.
--
-- The header is the folding box's (the quests): its title, its caret and its tools, nothing else. Every other
-- box is switched where it belongs: a checked entry by its name in the header's right-click, its own right-click,
-- and its setting. On and with something to say, it simply shows.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local C = UI.colors

local D = {}
ns.Deck = D
D.ORDER = 40   -- where it starts in the screen's order: under the pieces that stand in it
D.SEAM_ALPHA = UI.RULE.line   -- the line between two boxes in the deck

local HEADER = UI.HEAD_STRIP
local RULE = UI.LINE                    -- accent line under the header
local EDGE = 3                          -- panel edge thickness
-- Closed (the header alone): a piece folded away, UI.FOLDED tall, the base's own unit at its foot.
local SHUT = UI.FOLDED - HEADER - 1
-- What the deck is, for a look that dresses a piece's header by kind (UI.PieceDress), and that header's height
-- (nil: the core's own).
local PART = "deck"
local function Tall()
	local dress = UI.Dressed(PART)
	return dress and dress.head and dress.head.tall or nil
end
-- The boxes whose news the header or the deck's place reads (Arrange.lua's deck and its boxes).
local LOOKED = { shyquest = true, shyxp = true, ["shy.party"] = true }

local base, column, look
local up = false
local seams = {}                        -- hairlines between docked boxes

-- The header

-- What the header was last given (ShowHead), so a pass that changes nothing sets nothing. looks: how many looks
-- were worn so far; the column laid in an older one is laid again (Relook).
local head = {}
local looks = 0

-- A box's switch flipped (the fold's: a click on the header; another's: its entry in the header's menu), and
-- everything that shows it changed at once, not a frame later.
local function Flip(box)
	local toggle = box.toggle
	toggle.set(not toggle.get())
	PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
	ns.Arrange.Apply("deck switch")
	if D.fold == box then D.head:Set(toggle.get()) end
end

-- A box whose switch folds it (toggle.caret: ShyQuest's quests) is the header's own, as every piece that folds
-- (UI.PieceHead): its name where a header's title stands, the caret after it, a click anywhere across the header.
-- With none, the header names the first box it holds, with no caret: it still drags the deck and has its menu.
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

-- Show the deck holding `boxes` (top to bottom). Returns the base for the boxes it holds to stack on, or nil with
-- no boxes.
function D.Show(boxes)
	if #boxes == 0 then
		D.Hide()
		return nil
	end
	ShowHead(boxes)
	-- (Its box told only as it comes up: what it shows is the header's, set above.)
	if not up or not base:IsShown() then
		up = true
		Shy.HUD.Update(base)
	end
	return base
end

-- Size the column over the stack. rise: height of the top docked box's top above
-- the base's top, in screen units (0 with no box). edges: heights where one box
-- ends and the next begins, for the hairlines. Returns the header's height in base units.
-- right, top: where the column's top right corner stands on the screen (right: off the screen's middle, top: up
-- from its foot, in screen units), given while the deck hangs under the map's panel. Its top is held there and not
-- worked out from its foot: a box sized by its foot moves the foot at every step, and the header must not stir by
-- a hair (its words are drawn on whole pixels). Without them the column stands on its base alone.
-- What the column was last stood by (D.Stand): set again only where it changed.
local stood = { look = 0 }
local NONE = {}
-- On its base alone again: whatever moves the base next takes the header with it.
local function Loose()
	if not stood.y then return end
	stood.x, stood.y, stood.right, stood.hung = nil, nil, nil, nil
	stood.on = stood.over
	column:SetPoint("TOPRIGHT", base, "TOPRIGHT", 0, stood.over)
end
function D.Stand(rise, edges, right, top)
	local scale = base:GetScale()
	-- With no box (all folded away) the column is the header alone, a piece folded away (UI.FOLDED): no accent
	-- line under it and no strip for content, closed by its edge.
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
		Shy.HUD.Folded(base, not open)   -- nothing to size while folded: no handles to size it by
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

-- How far the column stands over the top of what it holds (its base, and the boxes on it): the header, then
-- the accent line while it is open (`open`: a box shows in it; left out, open) or its closing edge while it is
-- the header alone. The same that D.Stand puts it at, so a place worked out with it is exact either way.
-- (Dressed, the header is as tall open or alone: alone, the base's own unit is its foot.)
function D.Head(open)
	local tall = Tall()
	if tall then return (open == false) and tall - 1 or tall end
	return HEADER + ((open == false) and SHUT or RULE)
end
function D.Over() return stood.over end

-- For a docked box that keeps controls in the header (ShyQuest's pager): the deck's panel, whose header they
-- stand in through UI.OnHead as in their own. nil while the deck is down.
function T:DeckHeader()
	if not (up and column) then return nil end
	return column
end

function D.Fit(width)
	if math.abs(base:GetWidth() - width) > Console.HAIR then base:SetWidth(width) end
end

-- The deck and the boxes in it are one in the screen's order: raised and carried together, each box over the
-- deck's panel. Arrange.lua says which box stands in it.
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
	-- (Never under the panel: one that is comes over it alone, then the deck and its boxes together.)
	if Layers.Above(base, box) then
		Layers.Join(box, nil)
		Layers.Raise(box)
		Layers.Join(box, base)
		Layers.Raise(base)
	end
end

-- Whatever stood in it and is none of `boxes` is its own again.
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
	if not up then return end
	up = false
	Shy.HUD.Update(base)
end

-- The header stands for the folding box's own (ShowHead): its header entries (toggle.menu) come first. Then every
-- other box the deck holds, by its own name, checked while it is on: the one switch for it here. The console's
-- settings are the menu's Settings tool, as every piece's.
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

-- The mouse on the deck's panel.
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
		point = { "BOTTOMLEFT", "BOTTOM", -Console.DECK / 2, Console.PLACEHOLDER },   -- placeholder until Arrange.lua gives it a home
		shown = function() return up end,
		-- (The gamepad's screen has no deck: nothing is seated in it there, so Edit Mode leaves it out.)
		away = function() return not up and ns.Layout.Pad() end,
		-- Its setting, "Guide and group panel".
		switch = {
			get = function() return T.db.deck == true end,
			set = function(on)
				T.db.deck = on and true or false
				T:Apply()
				if ns.RefreshOptions then ns.RefreshOptions() end
			end,
		},
		grip = false,   -- as wide and tall as its boxes: they hold their own handles, all round
		host = true,    -- the menu docks under it
		-- (Under its boxes from the start. A press on its header is a press on it: the base is only an anchor.)
		layer = { order = D.ORDER, hit = Over },
	})
	Shy.HUD.Manage(base, base)

	column = CreateFrame("Frame", nil, base)
	-- A piece in the screen's order, its boxes stand over the panel there (D.Hold). Else it is one strata under them.
	D.layered = Shy.Layers ~= nil and Shy.Layers.Of(base) ~= nil
	if not D.layered then column:SetFrameStrata("LOW") end
	column:SetPoint("BOTTOMLEFT", base, "BOTTOMLEFT", 0, 0)
	UI.Panel(column, { cap = true, title = HEADER, facets = false, hud = true, is = PART })
	-- (What it holds opens its menu on a right-click but never drags it: the deck moves by its header alone.)
	Shy.HUD.Menu(base, column)
	Shy.HUD.Cover(base, column)   -- in layout mode the whole column is the handle

	-- The header drags the deck, and a click across all of it is the fold's (ShowHead, UI.PieceHead) while a box
	-- folds there. A docked box's tools in it (ShyQuest's pager and lens) stand over it and keep their own clicks; a
	-- drag is still a drag, and the right button still the deck's menu.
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
	-- The base about to move by another hand (carried, hung on the map as that is sized, put somewhere else): the
	-- header on it again, to go with it. Not as a box of the deck is sized by its own handle: the deck is stood
	-- again at each step, its top where it was.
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

	-- Whether a box is on offer, and the fold's caret, have no event of their own. They are looked at once whatever
	-- can change them is told (Look), then the look rests.
	look = Shy.Driver(base, "ShyDock deck: its boxes looked at", function()
		ns.Arrange.Watch()
		if D.fold then D.head:Set(D.fold.toggle.get()) end
	end)
	-- A box of the deck told again (Shy.HUD.Update: its switch, whether it is on offer), the group's run (its replies
	-- waiting), the map shown or gone.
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

-- Something the header or the deck's place reads may have changed: it is looked at next frame.
function D.Look()
	if look then look:Wake() end
end

-- Re-lay the deck header and fold line only when the look or its stamp changed.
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
	-- (A header of another height: what stands in the column is placed for it.)
	local tall = Tall()
	if tall ~= head.tall then
		head.tall = tall
		ns.Arrange.Apply("deck header")
	end
end
