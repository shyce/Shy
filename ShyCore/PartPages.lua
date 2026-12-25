-- A setup step without a page. While setup is open, you can still change addon settings in the /shy window's Settings
-- room. This step saves the old values of the ones you change there (Shy.Settings.Hand), and restores them if setup
-- closes without Finish.
local Shy = Shy
local S = Shy.Setup
if not (S and S.Step) then return end

-- Changes settings. list: { { suffix, key, { value, ... } }, ... }.
local function Put(list)
	Shy.Settings.Batch(function()
		for _, each in ipairs(list) do Shy.Settings.Change(each[1], each[2], unpack(each[3])) end
	end)
end

S.Step({
	id = "hand", order = 24.1,
	Worn = function()
		Shy.Settings.Hand(true)
		return true
	end,
	-- moving: Finish switched to another profile. Restore the old profile's settings, but keep the ones that aren't saved
	-- in a profile. Run has already saved the new values for the new profile.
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
