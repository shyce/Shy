-- The screen's lock: a padlock in the minimap's strip (on the round map, on its rim), shut while nothing on the
-- screen can be dragged or sized out of layout mode, open while pieces move by their headers and handles. A click
-- turns it. The core's menu has it too (Minimap.lua): beside Edit Mode, or among the minimap's tools while the
-- strip has no room for the button.

local Shy = Shy
local UI, HUD = Shy.UI, Shy.HUD
local GLYPH = Shy.Skin.GLYPH
local core = Shy.core

local FACE = 27       -- the round face on the rim (the minimap buttons' icon size)
local SIGN = 15       -- the padlock on it
local ANGLE = 160     -- its place on the rim at first, degrees
local STEEL = Shy.Theme.MARK.steel   -- (our metal: a look's own where it has one)

local button, sign

local function Art()
	return HUD.Locked() and GLYPH.locked or GLYPH.unlocked
end

local function Tip(owner)
	local locked = HUD.Locked()
	UI.Tip(owner, locked and "Screen locked" or "Screen unlocked", nil, {
		side = owner:TipSide(),
		sections = { { rows = { { text = locked and "Nothing moves until you unlock it" or "Drag things by their headers and handles", quiet = true } } } },
		hints = { { "left", locked and "Unlock" or "Lock" }, { "right", "Options" } },
	})
end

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
		rank = Shy.MINIMAP_RANK.lock,   -- (the first to give way in a strip short of room)
		listed = true,   -- (the core menu writes its row: folded in, it is not listed twice)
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
				HUD.SetLocked(not HUD.Locked())
			elseif mouseButton == "RightButton" then
				UI.ContextMenu(self, function(root)
					root:CreateTitle("Screen lock")
					root:CreateCheckbox("Lock the screen", HUD.Locked, function() HUD.SetLocked(not HUD.Locked()) end)
					root:CreateCheckbox("Show lock icons", HUD.LockHints, function() HUD.SetLockHints(not HUD.LockHints()) end)
				end)
			end
		end,
		onEnter = Tip,
		onLeave = function(self) UI.TipHide(self) end,
	})
	-- (Where the family's own button is: shown and hidden with it.)
	local function Stand()
		button:Place()
		button:SetShown(core.db.minimap)
	end
	Stand()
	hooksecurefunc(Shy, "UpdateMinimapButton", Stand)
	Shy:On("SHY_HUD_LOCK", Show)
end

Shy.OnStarted(Start)
