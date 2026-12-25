-- The padlock button by the minimap. While locked, you can only move and resize pieces in Edit Mode. Minimap.lua's menu
-- has the same switch.

local Shy = Shy
local UI, HUD = Shy.UI, Shy.HUD
local GLYPH = Shy.Skin.GLYPH
local core = Shy.core

-- On a round minimap it's a button on the rim. On a square one it's in the strip, drawn with stripGlyph.
local FACE = 27       -- the round button, the size of the other minimap buttons
local SIGN = 15       -- the padlock on it
local ANGLE = 160     -- where on the rim it starts, in degrees
local STEEL = Shy.Theme.MARK.steel

local button, sign

local function Art()
	return HUD.Locked() and GLYPH.locked or GLYPH.unlocked
end

local function Tip(owner)
	local locked = HUD.Locked()
	UI.Tip(owner, locked and "Screen locked" or "Screen unlocked", nil, {
		side = owner:TipSide(),
		sections = { { rows = { { text = locked and "Nothing moves until you unlock it" or "Drag things by their headers and handles", quiet = true } } } },
	})
end

local function Lock() Shy.Settings.Change("Core", "locked", not HUD.Locked()) end

local function Show()
	if not button then return end
	UI.Mipped(button.stripGlyph, Art())
	if sign then UI.Mipped(sign, Art()) end
	if Shy.Hover.Owner() == button then Tip(button) end
end

local function Start()
	button = Shy.MinimapButton({
		name = "ShyLockButton",
		stay = true,
		rank = Shy.MINIMAP_RANK.lock,   -- the first to go when the strip is too short
		listed = true,   -- the minimap menu has a row for it already
		icon = function(parent)
			local mark = Shy.Maps.Mark(parent, FACE)
			mark:Set(nil, STEEL, false)
			sign = mark:CreateTexture(nil, "ARTWORK")
			sign:SetSize(SIGN, SIGN)
			sign:SetPoint("CENTER")
			UI.Tint(sign, STEEL)
			UI.Mipped(sign, Art())
			return mark
		end,
		glyph = function(texture) UI.Mipped(texture, Art()) end,
		getAngle = function() return core.db.lockAngle or ANGLE end,
		setAngle = function(v) core.db.lockAngle = v end,
		onClick = function(self, mouseButton)
			if mouseButton == "LeftButton" then
				Lock()
			elseif mouseButton == "RightButton" then
				UI.ContextMenu(self, function(root)
					root:CreateTitle("Screen lock")
					root:CreateCheckbox("Lock the screen", HUD.Locked, Lock)
					root:CreateCheckbox("Show lock icons", HUD.LockHints, function()
						Shy.Settings.Change("Core", "lockHints", not HUD.LockHints())
					end)
				end)
			end
		end,
		onEnter = Tip,
		onLeave = function(self) UI.TipHide(self) end,
	})
	-- Shown and hidden along with the Shy button.
	local function Stand()
		button:Place()
		button:SetShown(core.db.minimap)
	end
	Stand()
	hooksecurefunc(Shy, "UpdateMinimapButton", Stand)
	Shy:On("SHY_HUD_LOCK", Show)
end

Shy.OnStarted(Start)
