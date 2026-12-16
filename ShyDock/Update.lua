-- Console updates (Layout.lua, L.SHAPE): a console set up before a release moved what a setup writes is offered the
-- new places on the family's change card (Shy.Changes), at every login until the player picks. "Update" moves
-- only what is as the setup left it, and the card reloads to finish; "Keep mine" asks no more for this update; ×
-- asks again next login. An update that would move nothing marks the console current with no card. After the
-- update's reload a notice says it is done; its row and its right click put the old layout back.

local ADDON, ns = ...

local U = {}
ns.Update = U

-- "Your layout has new places for 3 pieces. Anything you moved stays where you put it."
function U.Words(moved)
	local pieces = moved == 1 and "one piece" or (moved .. " pieces")
	return ("Your layout has new places for %s. Anything you moved stays where you put it."):format(pieces)
end

function U.Check()
	local card = Shy.Changes
	if card then card.Check() end
end

local card = Shy.Changes
if card and card.Add then
	card.Add({
		id = "console", order = 20, title = "Layout update",
		rows = function()
			if ns.T.asleep or not ns.char then return nil end
			local n = ns.Layout.UpdateWaiting()
			if not n or n <= 0 then return nil end
			return { { id = "console", main = true, reload = true, label = "New places for your layout", says = U.Words(n) } }
		end,
		apply = function() return ns.Layout.Update() end,
		report = function(ok, why) ns.Layout.Report(ok, why) end,
		skip = function() ns.Layout.SkipUpdate() end,
		told = function()
			if not (ns.char and ns.char.updated) then return false end
			ns.char.updated = nil
			return true
		end,
		notice = { title = "Layout updated", says = "Click to put the old layout back or dismiss this.",
			back = "Put the old layout back" },
		undo = function() return ns.Layout.Report(ns.Layout.UndoUpdate()) end,
	})
end
