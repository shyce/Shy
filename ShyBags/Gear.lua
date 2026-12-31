-- ShyGear's upgrade arrow in a slot's top left corner. Only live items of this character are judged.

local ADDON, ns = ...
local T = ns.T

local Gear = {}
ns.Gear = Gear

function Gear.Init()
	local gear = Shy.addons.Gear
	if not (gear and gear.Judge and gear.MarkFor and gear.Mark) then return end

	-- Runs once. Carries over ShyGear's old bag setting.
	if not T.db.adoptedGear then
		T.db.adoptedGear = true
		if type(ShyGearDB) == "table" and ShyGearDB.bags == false then T.db.marks.upgrade = false end
	end

	T:RegisterMark({
		id = "upgrade", channel = "tl", title = "Upgrades",
		desc = "Gear better than what you wear gets an arrow. It's an outline if you need more levels for it. Two arrows mean it's for your other spec.",
		test = function(item)
			-- ShyGear can be turned off without a reload.
			if not item.live or not Shy.addons.Gear then return nil end
			local link = C_Container.GetContainerItemLink(item.bag, item.slot)
			return link and gear:MarkFor(gear:Judge(link), link) or nil
		end,
		make = function(tile) return gear:Mark(tile) end,
		show = function(mark, kind) mark:Set(kind) end,
		dim = function(mark, alpha)
			for _, texture in ipairs(mark.parts) do texture:SetAlpha(alpha) end
		end,
	})

	-- SHY_GEAR fires when ShyGear's verdicts may have changed. Slots painted before are redrawn.
	local due = false
	Shy:On("SHY_GEAR", function()
		if due then return end
		due = true
		C_Timer.After(0.2, function()
			due = false
			ns.Marks.Refresh()
		end)
	end)
end
