-- ShyKeys: Kept up: new abilities, the bags, the build
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local Bags, Before, Macro, Pick, Several = ns.Bags, ns.Before, ns.Macro, ns.Pick, ns.Several
local SOON, loading, watched, HOT = ns.SOON, ns.loading, ns.watched, ns.HOT

---------------------------------------------------------------------------
-- Kept up: new abilities, the bags, the build
---------------------------------------------------------------------------

local watch, waiting, turning, growing, soon

-- The class's keys for this character, when its addon is here: { addon, jobs, opts }.
function Keys.Mine()
	return watched[1]
end

-- What to say with no keys to lay out: this class has none of ours. (A class's own addon hands its keys over
-- whenever this one comes in, so there is nothing to wait for.)
function Keys.NoneSaid()
	return "No keys for this class yet."
end

-- A job's spell by the game's name: the first it names (the best it comes to), else the job's own name.
local function Spoken(job)
	for _, line in ipairs(job) do
		local id = line:match("{(%d+)}")
		if id then return C_Spell.GetSpellName(tonumber(id)) or job.name end
	end
	return job.name
end

-- Not following your talents, a layout made on its own keeps the build your keys were laid out for (one you ask
-- for, or follow, takes the build you play now). The options for it, kept by the entry.
local function Kept(entry)
	local db, who = entry.addon.db, UnitGUID("player")
	local kept = db.keysBuild and db.keysBuild[who]
	if db.keysFollow == true or kept == nil or not entry.opts.build then return entry.opts end
	if (entry.opts.build() or "") == kept then return entry.opts end
	if entry.keptFor ~= kept then
		local one = kept ~= "" and Shy.Build and Shy.Build.Find(kept)
		local opts = setmetatable({}, { __index = entry.opts })
		opts.build = function() return kept ~= "" and kept or nil, one and one.name or nil end
		entry.keptFor, entry.keptOpts = kept, opts
	end
	return entry.keptOpts
end

-- Whether a character's keys are kept up, and which: true for every surface laid out, "pad" for the gamepad alone
-- (the keyboard waits for your hotkeys: Keys.Paused), false for none (none laid out, or an older layout's).
local function Laid(addon)
	if not Keys.Has(addon, "any") or Keys.Old(addon) then return false end
	if Keys.Has(addon) and Keys.Paused(addon) then return Keys.Has(addon, "pad") and "pad" end
	return true
end

-- What came to a key or moved, said (the gamepad's said as its own).
local function SayMoves(entry, result, pad)
	local where = pad and " on your gamepad" or ""
	for _, job in ipairs(result.new) do
		entry.addon:Print(("%s is on %s%s now."):format(job.name, Keys.Key(result.at[job.name]), where))
	end
	for _, job in ipairs(result.moved) do
		entry.addon:Print(("%s moved to %s%s."):format(job.name, Keys.Key(result.at[job.name]), where))
	end
end

-- Jobs that had nothing to do may have now (a spell trained, food bought): they come to their keys, each said.
-- One whose spells you've lost (a talent dropped) leaves its key, said once for all of them.
local function Grow()
	soon = false
	if ns.T.asleep then return end
	if InCombatLockdown() then
		growing = true
		return
	end
	growing = false
	for _, entry in ipairs(watched) do
		local laid = Laid(entry.addon)
		if laid and (entry.waiting ~= 0 or entry.stale) then
			entry.stale = nil
			local result = Keys.Apply(entry.addon, entry.jobs, Kept(entry), laid ~= true and laid or nil)
			if result then
				if #result.gone > 0 then
					local names = {}
					for i, job in ipairs(result.gone) do names[i] = Spoken(job) end
					entry.addon:Print(("you don't have %s now, so %s off your keys."):format(Several(names, HOT.named),
						#names == 1 and "it's" or "they're"))
				end
				SayMoves(entry, result, result.surface == "pad")
				if result.pad then SayMoves(entry, result.pad, true) end
			end
		end
	end
end
Keys.Grow = Grow

local function Later()
	if soon or ns.T.asleep then return end
	soon = true
	C_Timer.After(SOON, Grow)
end
Keys.Later = Later

-- Every watched job from the bags whose macro was made here is written again where the bags hold better (or
-- another) now; one not yet on its key comes to it when the bags first hold what it uses. Macros can't be
-- written in a fight: it waits for the end of one.
local function Follow()
	if ns.T.asleep then return end   -- (turned off with no reload: your keys are left as they are)
	if InCombatLockdown() then
		waiting = true
		return
	end
	waiting = false
	local best               -- the bags, read once and only when a job needs them
	for _, entry in ipairs(watched) do
		local made = entry.addon.db and entry.addon.db.keysMade
		made = made and made[UnitGUID("player")]
		-- (Once a session: the character's macros made here are known by its own file too, ns.Owned.)
		if made and next(made) and not entry.owned then
			entry.owned = true
			ns.Owned(made, Before(entry.addon))
		end
		if made and next(made) and not Keys.Old(entry.addon) then
			local before = Before(entry.addon)
			for _, job in ipairs(Keys.Jobs(entry.jobs, entry.opts.build and (entry.opts.build()))) do
				if job.supply and job.key then
					best = best or Bags()
					if made[job.name] and job.item then
						-- (the item itself: another goes on its button, which only a layout may do)
						if Pick(job, best, before) ~= before.last[job.name] then
							entry.stale = true
							Later()
						end
					elseif made[job.name] then
						Macro(job, made, best, before)
					else
						for _, kind in ipairs(job.supply) do
							if best[kind] then
								entry.waiting = nil
								Later()
							end
						end
					end
				elseif job.live and job.key and made[job.name] then
					Macro(job, made, nil, before)   -- (its lines follow what's going on: a hunter's dead pet)
				end
			end
		end
	end
end
Keys.Follow = Follow

-- The build changed (another was picked, or the talents now fit another): a character whose keys were laid
-- out here has them laid out again for it, and is told. In a fight it waits for the end of it.
local function Turn()
	if ns.T.asleep then return end
	if InCombatLockdown() then
		turning = true
		return
	end
	turning = false
	local who = UnitGUID("player")
	for _, entry in ipairs(watched) do
		local opts, db = entry.opts, entry.addon.db
		local laid = opts and opts.build and Laid(entry.addon)
		if laid then
			local build, name = opts.build()
			if (db.keysBuild and db.keysBuild[who]) ~= (build or "") then
				if db.keysFollow == true then
					local result = Keys.Apply(entry.addon, entry.jobs, opts, laid ~= true and laid or nil)
					if result then
						entry.addon:Print(("your keys are set up for %s now."):format(name or "your talents"))
					end
				elseif entry.told ~= (build or "") then
					-- (said once a change: your keys stay as they are until you lay them out)
					entry.told = build or ""
					entry.addon:Print(("your talents are %s now. Set up your keys again to match, or turn on Follow my talents in /shy Keys."):format(
						name or "another build"))
				end
			end
		end
	end
end
Keys.Turn = Turn

function Keys.Watch(addon, jobs, opts)
	-- (One entry an addon: told again, it keeps the one it has, with what it gives now.)
	local entry
	for _, one in ipairs(watched) do
		if one.addon == addon then entry = one end
	end
	if entry then
		entry.jobs, entry.opts, entry.keptFor, entry.keptOpts = jobs, opts or {}, nil, nil
	else
		watched[#watched + 1] = { addon = addon, jobs = jobs, opts = opts or {} }
	end
	Keys.gen = Keys.gen + 1   -- (whose keys are drawn has changed)
	if watch then return end
	watch = CreateFrame("Frame")
	-- (The spellbook from ShyCore, said only when it really changed: what the keys show is worked out again, and
	-- laid out again, as a spell lost leaves its key even when nothing waits for one.)
	Shy:On("SHY_SPELLS", function()
		Keys.gen = Keys.gen + 1
		for _, entry in ipairs(watched) do entry.stale = true end
		Later()
	end)
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "LEARNED_SPELL_IN_SKILL_LINE",
		"ITEM_DATA_LOAD_RESULT", "NEW_MOUNT_ADDED" }) do
		watch:RegisterEvent(event)
	end
	watch:RegisterUnitEvent("UNIT_PET", "player")
	watch:SetScript("OnEvent", function(_, event, item)
		if event == "PLAYER_REGEN_ENABLED" then
			if waiting then Follow() end
			if turning then Turn() end
			if growing then Later() end
		elseif event == "ITEM_DATA_LOAD_RESULT" then
			-- (something in the bags the game hadn't loaded when they were read: it may be food)
			if loading[item] then
				loading[item] = nil
				Follow()
			end
		elseif event == "BAG_UPDATE_DELAYED" or event == "UNIT_PET" then
			Follow()   -- (another pet eats other things)
		else
			Keys.gen = Keys.gen + 1   -- (what you know changed: what the keys show is worked out again)
			if event == "PLAYER_LEVEL_UP" or event == "NEW_MOUNT_ADDED" then   -- (and what in your bags you can use, what you can ride)
				for _, entry in ipairs(watched) do entry.stale = true end
			end
			Later()
		end
	end)
	Shy:On("SHY_BUILD", Turn)
end

-- What the files after this one use.
ns.Follow, ns.Turn, ns.soon, ns.waiting = Follow, Turn, soon, waiting
ns.watch = watch
