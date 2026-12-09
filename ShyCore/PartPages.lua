-- The Settings room in setup's walk. A part's settings are set there, as they are once you are set up: the walk has
-- no page of its own for them. What your hand changes there stands under the walk's own rule: it is kept as it was
-- first, and put back when the window closes without its foot's button.
local Shy = Shy
local S = Shy.Setup
if not (S and S.Step) then return end

-- Each setting in `list` set as it holds it: { suffix, key, values }. (Code's way in: no step of your own to undo.)
local function Put(list)
	Shy.Settings.Batch(function()
		for _, each in ipairs(list) do Shy.Settings.Change(each[1], each[2], unpack(each[3])) end
	end)
end

-- (No page: it only keeps and gives back.)
S.Step({
	id = "hand", order = 24.1,
	Worn = function()
		Shy.Settings.Hand(true)
		return true
	end,
	-- (moving: the walk ended on another profile. The old one gets its own back, and Run sent them after the new. The
	-- game's own settings are no profile's: they stay as your hand left them.)
	PutBack = function(_, moving)
		Shy.Settings.HandBack(moving)
		Shy.Settings.Hand(false)
	end,
	Run = function(plan)
		if S.Act(plan) ~= "stay" then
			S.Wait("hand", Shy.Settings.HandNow())
		else
			Shy.Settings.Hand(false)
		end
		return false
	end,
	Later = Put,
})
