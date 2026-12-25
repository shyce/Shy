-- Restyles the game's alerts next to the chat, like a friend coming online (BNToastFrame): our border, close button and
-- fonts. The game still shows, sizes and places them, and picks each line's color.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local CLEAR = { 0, 0, 0, 0 }
-- All made from the game's SocialToastTemplate.
local ALERTS = { "BNToastFrame", "TimeAlertFrame", "ShardTransferImminentFrame" }
-- The pieces of the game's BackdropTemplate.
local BACKDROP = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
-- The line with a name, and the other lines.
local NAME, SAID = "TopLine", { "MiddleLine", "BottomLine", "DoubleLine", "Text" }
local TEXT, SMALL = UI.TYPE.body, UI.TYPE.note      -- font sizes of the lines, and of the tooltip with a long message
local CROSS = 8                 -- the close icon's size
local HOUSING = { key = "alert", panel = true, hud = true, mini = true, brackets = false, fill = C.tip }

-- Setting a font object also sets the text's color and alignment. The game picks those for each alert, so we put them
-- back after setting our font (Face), and after the kit restores the game's (Keep).
local faced = setmetatable({}, { __mode = "k" })   -- the strings that have our font

local function Wearing(fontString)
	return { fontString:GetJustifyH(), fontString:GetJustifyV(), fontString:GetTextColor() }
end

local function Wear(fontString, was)
	fontString:SetJustifyH(was[1])
	fontString:SetJustifyV(was[2])
	fontString:SetTextColor(was[3], was[4], was[5], was[6])
end

local function Face(kit, fontString, object)
	if not fontString then return end
	local was = Wearing(fontString)
	kit:FontObject(fontString, object)
	Wear(fontString, was)
	faced[fontString] = true
end

-- Wraps kit.Restore. The kit is our table, not Blizzard's, so that doesn't taint anything.
local function Keep(kit)
	local restore = kit.Restore
	kit.Restore = function(self)
		local was = {}
		for fontString in pairs(faced) do was[fontString] = Wearing(fontString) end
		wipe(faced)
		restore(self)
		for fontString, wore in pairs(was) do Wear(fontString, wore) end
	end
end

local function Close(kit, button)
	if not button then return end
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Plate(button, { fill = CLEAR, border = CLEAR, hover = true, icon = UI.CLOSE_GLYPH, iconSize = CROSS })
end

-- Returns a piece of an alert, or nil. Not every alert has every piece.
local function Part(alert, key)
	local part = alert[key]
	return type(part) == "table" and part or nil
end

local function PaintAlert(kit, alert)
	for _, piece in ipairs(BACKDROP) do kit:Hide(Part(alert, piece)) end
	kit:Plate(alert, HOUSING)
	local flare = Part(alert, "glow")
	if flare then kit:Tint(flare, C.hot) end
	Close(kit, Part(alert, "CloseButton"))
	Face(kit, Part(alert, NAME), UI.NameFont(TEXT))
	for _, key in ipairs(SAID) do Face(kit, Part(alert, key), UI.TextFont(TEXT)) end

	-- The game shows a long message in this tooltip while the mouse is on the alert.
	local note = Part(alert, "TooltipFrame")
	if note then
		kit:Hide(note.NineSlice)
		kit:Plate(note, HOUSING)
		Face(kit, note.Text, UI.TextFont(SMALL))
	end
end

local function Alerts()
	local list = {}
	for _, name in ipairs(ALERTS) do
		local alert = _G[name]
		if alert then list[#list + 1] = alert end
	end
	return list
end

ns.Module({
	id = "alerts",
	title = "Chat alerts",
	desc = "Alerts that come up by the chat, like a friend coming online, match your theme.",
	group = "screen",
	words = "toast friend online",

	Ready = function() return BNToastFrame ~= nil end,
	opens = function() return unpack(Alerts()) end,

	Hook = function(m) Keep(m.kit) end,

	Paint = function(_, kit)
		for _, alert in ipairs(Alerts()) do PaintAlert(kit, alert) end
	end,
})
