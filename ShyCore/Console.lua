-- Shy.Console: what the console (the bars' housing, the cooldown manager under your character, the layout round
-- them) tells the rest of the family.
--
-- One addon provides it as it loads (Console.Provide). Every other addon asks here and never reaches into the
-- provider. With no provider, or with the provider turned off, each question has a plain answer: no console, no rect,
-- nothing held. A caller takes nil as "not known" and keeps its own fallback.
--
--   Shy.Contract(names, plain) -> contract   questions answered by whoever provides them (Shy.Heals is one too)
--     contract.Provide(addon, answers)        answers: question -> function; nil answers lets go. Returns the
--                                             addon and answers it held before
--     contract.Present()                      true while a provider is here and on
--     contract.<name>(...)                    its answer, or plain[name] with no provider
--
-- The console's questions (UIParent units throughout; rects from the screen's bottom left unless told):
--   Active()               the console's layout is the one in use
--   Housing() -> left, bottom, width, height   the bars' housing; nil with no bottom bar
--   Roof() -> y            top of the wings, or of the flanks' racks; nil in the layouts with nothing beside the bars
--   WingEdges() -> x, x    inner edges of the left and right wings (or racks), from the screen's center
--   Seam()                 the gap between any two pieces
--   Reach()                how far a housing reaches past its bar's sides
--   UnderSpan() -> left, right, top           the room kept under the floor
--   UnderNest(tall) -> left, right, top, gap  a strip `tall` high taken into the housing's foot; nil when it can't
--                          be (it stands in the room under the floor); tall nil: the strip is gone
--   UnderWidth()           how wide that strip stands when it is free: the housing's foot where it would be taken in,
--                          else the room under the floor. Asks nothing of the housing
--   UnderFitsGame()        the game's experience bar fits the room under the bars (true with no console)
--   Cockpit() -> left, bottom, right, top     the plate under your character; nil while hidden
--   CockpitHolds(key)      "display" | "essential" | "utility" | "stances" | "blades" | "cast" | "buffs" | "bars" | "swing"
--   CockpitCast() -> side, gap                spell icon size and its gap to the cast bar; nil unless the plate holds it
--   BarsHousing() -> frame the housing the tracked bars stand in; nil while they stand loose
--   StripBays() -> rest, fight                the Shift strip's bay at the plate's end, now and as a fight has it
--   CockpitWing(out, rider)                   the plate grows over the bay (false: back in); rider fades in with it
--   Exit() -> left, bottom, right, top        the slot over your character where the extra ability comes up and a
--                          leave button stands, clear of every bar that comes and goes; nil while the console isn't in use
--   MapLow()               the layout in use stands the map away from the top right
--   MeterRows()            the threat meter's most rows in its slot; nil while the console isn't in use
--   ChatHome() -> left, bottom, width, height  the second chat's place in the layout in use; nil with none. ShyChat
--                          stands the chat's tabs there, all but General and whispers, while the layout is on
--   Character() -> left, bottom, right, top   your character's room; nothing of your group stands in it
--   UnitHomes()            where the unit frames stand in a layout by role; nil otherwise. Read it, never write it
--   GroupRoom()            the raid's room { left, bottom, right, top, rows, foot }, from the screen's middle
--   PartyRoom()            the party's room { left, bottom, right, top, shape, ... }, from the screen's middle
--   DeckHeader() -> frame  the deck's panel, for controls kept in its header; nil while the deck is down
--   SideBars() -> left, right, how            whether both side bars have a place in the console
--   Layout()               { style, size, grow } of the layout in use; nil while the console's isn't
--   GameLayout()           the layout in use is one of the game's (Modern, Classic), the plate alone over it or not
--   PanelPlace()           where the info bars go: "split" or "under"; nil while the console isn't in use. The
--                          gamepad's screen with our cooldown manager says "split" too
--   LayoutFits(style) -> fits, why            whether a layout fits this screen
--   LayoutName(style)      a layout's name in the player's words
--   SetLayout(style, size, grow, words)       set it up, from a click; it asks for the reload in `words`
--   LayoutBack()           back on the layout you had before the console's
--   Plated() / Plate(on)   our cooldown manager under your character
--   SwingOwned() / OwnSwing(on)               our swing timer in the game's place
--   MeterPlaced() / PlaceMeter(on)            the damage meter placed as chat's pair
--   MeterHomed()           the damage meter stands as chat's pair now (Bus: SHY_METER_HOMED (homed) as that turns)
--   AddSwingModule(module) a color or something drawn on the swing bar; returns a handle with Overlay()
-- Bus: SHY_CONSOLE when the housing, the roof or the strip's nest changed; SHY_COCKPIT (up) when the plate did;
-- SHY_TRACKED_HOUSING (frame) when the tracked bars' housing came or went; SHY_EXIT when the slot Exit() gives moved,
-- came or went.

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
	"Cockpit", "CockpitHolds", "CockpitCast", "BarsHousing", "StripBays", "CockpitWing", "Exit",
	"MapLow", "MeterRows", "ChatHome", "Character", "UnitHomes", "GroupRoom", "PartyRoom", "DeckHeader", "SideBars",
	"Layout", "GameLayout", "PanelPlace", "LayoutFits", "LayoutName", "SetLayout", "LayoutBack",
	"Plated", "Plate", "SwingOwned", "OwnSwing", "MeterPlaced", "PlaceMeter", "MeterHomed", "AddSwingModule",
}, {
	Active = false, GameLayout = false, CockpitHolds = false, MapLow = false, UnderFitsGame = true,
	Plated = false, SwingOwned = false, MeterPlaced = false, MeterHomed = false,
})
