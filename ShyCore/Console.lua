-- Shy.Console: how the other addons ask about our screen layouts. ShyDock answers (Console.Provide). While it's missing
-- or off, every question returns its default below, usually nil, so a caller needs a fallback.
--
-- Names used here:
--   housing    the frame drawn around the action bars
--   wings      chat and the damage meter when they reach down beside the bars
--   racks      the frames around the two side bars
--   cockpit    the panel under your character with cooldowns, buffs and the cast bar
--   bay        a space at the end of the cockpit for ShyTip's ping and marker buttons
--   deck       the quest panel
--
--   Shy.Contract(names, plain) -> contract   functions one addon answers for the others. Shy.Heals is one too
--     contract.Provide(addon, answers)        answers: name -> function, or nil to stop. Returns the previous two
--     contract.Present()                      true while a provider is loaded and on
--     contract.<name>(...)                    its answer, or plain[name]
--
-- Sizes are in UIParent units, and positions from the bottom left of the screen unless noted. "Our layout" is one of
-- ShyDock's, not one of the game's.
--   Active()               true while our layout is in use
--   Layout()               { style, size, grow, design } of our layout, or nil
--   Fixed()                true if a bar turned on or off moves nothing else. False on the old rules and for places that an
--                          earlier version saved, until a layout is picked
--   NewPlaces()            true if this character picked a layout, or was new to ShyDock, after version 6.3.0. False for the
--                          others: what they had on the screen stays where it was. On the game's layouts too. nil without
--                          ShyDock
--   GameLayout()           true on one of the game's presets (Modern, Classic), even with our cooldown manager
--   LayoutFits(style) -> fits, why            whether a layout fits this screen
--   LayoutName(style)      the name players see
--   SetLayout(style, size, grow, words)       call from a click. words: text for the reload prompt
--   LayoutBack()           returns to the layout used before ours
--   Housing() -> left, bottom, width, height   nil without a bottom bar
--   Reach()                how far a housing extends past its bar on each side
--   Seam()                 the gap between two pieces
--   Roof() -> y            the top of the wings or racks, or nil when nothing beside the bars is that tall
--   WingEdges() -> x, x    their inner edges, from the center of the screen
--   UnderSpan() -> left, right, top           the space under the bars
--   UnderNest(tall) -> left, right, top, gap  grows the housing around a bar `tall` high, or nil if it can't. The bar
--                          then goes in UnderSpan's space. Call with nil when the bar is gone
--   UnderWidth()           how wide that bar would be. Changes nothing
--   UnderFitsGame()        true if the game's experience bar fits under the bars
--   SideBars() -> left, right, how            whether each side bar has room. how: what would make room, "gryphons"
--                          (turn them off) or "screen" (a wider one)
--   Cockpit() -> left, bottom, right, top     nil while hidden
--   CockpitHolds(key)      whether it holds that part: "display", "essential", "utility", "stances", "blades", "cast",
--                          "buffs", "bars" or "swing"
--   CockpitCast() -> side, gap                the spell icon's size and its gap to the cast bar, or nil if there's none
--   BarsHousing() -> frame the frame around the tracked bars, or nil if you moved them out
--   StripBays() -> rest, fight                the bay now and in combat, or nil while the cockpit is hidden
--   PiecesOut() -> keys                       the pieces taken out of the cockpit, or nil if all are in it
--   TakeOut(keys)                             takes out exactly these. Call it before HUD.PutPlaces: a piece in the cockpit
--                          has no position
--   CockpitWing(out, rider)                   grows the cockpit over the bay, or shrinks it. rider: a frame to fade in
--   Exit() -> left, bottom, right, top        the slot over your character for the extra ability and the leave button,
--                          or nil without our layout
--   Character() -> left, bottom, right, top   the space around your character to keep clear
--   UnitHomes()            where unit frames go in a layout made for a role, or nil. Shared table, read only
--   GroupRoom()            the raid's space { left, bottom, right, top, rows, foot }, from the bottom center
--   BossRoom() -> x, y, scale   the boss frames' top right corner, from the screen's top right, or nil without our layout
--   PartyRoom()            the party's space { left, bottom, right, top, shape, ... }, from the bottom center
--   DeckHeader() -> frame  the deck, for buttons in its header, or nil while it's hidden
--   MapLow()               true if the layout moves the minimap away from the top right
--   MapMiddle()            true if the minimap is between two blocks of bars, right above the experience bar
--   ChatHome() -> left, bottom, width, height  the second chat window's place, or nil
--   PanelPlace()           where the info bars go: "split" (under chat and the meter), "under" (under the bars) or nil.
--                          Then true if there's only room for one
--   MeterRows()            the most rows the threat meter has room for, or nil
--   Plated() / Plate(on)   our cooldown manager in place of the game's
--   SwingOwned() / OwnSwing(on)               our swing timer in place of the game's
--   MeterPlaced() / PlaceMeter(on)            the option to place the damage meter opposite chat without our layout
--   MeterHomed()           whether the meter is opposite chat now
--   AddSwingModule(module) colors the swing bar or draws on it. Returns a handle with Overlay()
--
-- Bus:
--   SHY_CONSOLE            the layout changed, or the housing, Roof or UnderNest did
--   SHY_COCKPIT (up)       the cockpit moved, resized, appeared or hid
--   SHY_TRACKED_HOUSING (frame)   BarsHousing changed. frame is nil when it's gone
--   SHY_EXIT               Exit changed
--   SHY_METER_HOMED (homed)       MeterHomed changed

local Shy = Shy

function Shy.Contract(names, plain)
	local contract, by, given = {}, nil, nil
	local function Live()
		return given ~= nil and not Shy.Asleep(by)
	end
	function contract.Provide(addon, answers)
		local was, wasGiven = by, given
		by, given = addon, answers
		return was, wasGiven
	end
	function contract.Present()
		return Live()
	end
	for _, name in ipairs(names) do
		local default = plain[name]
		contract[name] = function(...)
			local fn = Live() and given[name]
			if not fn then return default end
			return fn(...)
		end
	end
	return contract
end

Shy.Console = Shy.Contract({
	"Active", "Housing", "Roof", "WingEdges", "Seam", "Reach", "UnderSpan", "UnderNest", "UnderWidth", "UnderFitsGame",
	"Cockpit", "CockpitHolds", "CockpitCast", "BarsHousing", "StripBays", "PiecesOut", "TakeOut", "CockpitWing", "Exit",
	"MapLow", "MapMiddle", "MeterRows", "ChatHome", "Character", "UnitHomes", "GroupRoom", "BossRoom", "PartyRoom", "DeckHeader", "SideBars",
	"Layout", "GameLayout", "PanelPlace", "LayoutFits", "LayoutName", "SetLayout", "LayoutBack",
	"Fixed", "NewPlaces", "Plated", "Plate", "SwingOwned", "OwnSwing", "MeterPlaced", "PlaceMeter", "MeterHomed", "AddSwingModule",
}, {
	Active = false, Fixed = false, GameLayout = false, CockpitHolds = false, MapLow = false, MapMiddle = false, UnderFitsGame = true,
	Plated = false, SwingOwned = false, MeterPlaced = false, MeterHomed = false,
})
