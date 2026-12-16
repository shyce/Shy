-- The bars' addresses in the game's numbering. Bar N here is the game's bar N: its action slots and the binding
-- command each button answers, so key binds, the keys a class addon lays out and saved setups all match.
--
--   Slots.List()               every bar's address, bar1 to bar8: { id, page, command, key, title }
--   Slots.Get(id)              one ("bar2"); nil for none
--   Slots.Slot(id, index)      the action slot that button holds on the bar's own page
--   Slots.Command(id, index)   the binding command of that button ("MULTIACTIONBAR1BUTTON3")
--   Slots.ByCommand(command)   id, index for a binding command; nil for one of no bar here
--   Slots.Name(id, index)      the button's global name ("ShyBarsBar2Button3")

local ADDON, ns = ...

local Slots = {}
ns.Slots = Slots

-- page: the game's action page for the bar (Blizzard_ActionBar's MultiActionBars.lua). command: the binding
-- commands of its buttons, the number left off (Bindings.xml). The main bar's page is the first.
local LIST = {
	{ id = "bar1", page = 1, command = "ACTIONBUTTON" },
	{ id = "bar2", page = BOTTOMLEFT_ACTIONBAR_PAGE, command = "MULTIACTIONBAR1BUTTON" },
	{ id = "bar3", page = BOTTOMRIGHT_ACTIONBAR_PAGE, command = "MULTIACTIONBAR2BUTTON" },
	{ id = "bar4", page = RIGHT_ACTIONBAR_PAGE, command = "MULTIACTIONBAR3BUTTON" },
	{ id = "bar5", page = LEFT_ACTIONBAR_PAGE, command = "MULTIACTIONBAR4BUTTON" },
	{ id = "bar6", page = MULTIBAR_5_ACTIONBAR_PAGE, command = "MULTIACTIONBAR5BUTTON" },
	{ id = "bar7", page = MULTIBAR_6_ACTIONBAR_PAGE, command = "MULTIACTIONBAR6BUTTON" },
	{ id = "bar8", page = MULTIBAR_7_ACTIONBAR_PAGE, command = "MULTIACTIONBAR7BUTTON" },
}
local BY_ID, BY_COMMAND = {}, {}
for n, slot in ipairs(LIST) do
	slot.key = "Bar" .. n
	-- (The words the family lists the bar by, from the one list of bars.)
	local known = Shy.Bars and Shy.Bars.Get(slot.id)
	slot.title = known and known.title or slot.key
	BY_ID[slot.id] = slot
	BY_COMMAND[slot.command] = slot
end

function Slots.List() return LIST end

function Slots.Get(id) return BY_ID[id] end

function Slots.Slot(id, index)
	local slot = BY_ID[id]
	if not slot then return nil end
	return (slot.page - 1) * NUM_ACTIONBAR_BUTTONS + index
end

function Slots.Command(id, index)
	local slot = BY_ID[id]
	return slot and slot.command .. index or nil
end

function Slots.ByCommand(command)
	if type(command) ~= "string" then return nil end
	local prefix, n = command:match("^(.-)(%d+)$")
	local slot = prefix and BY_COMMAND[prefix]
	n = tonumber(n)
	if not slot or n < 1 or n > NUM_ACTIONBAR_BUTTONS then return nil end
	return slot.id, n
end

function Slots.Name(id, index)
	local slot = BY_ID[id]
	return slot and ("ShyBars" .. slot.key .. "Button" .. index) or nil
end
