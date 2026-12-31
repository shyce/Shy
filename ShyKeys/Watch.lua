-- Keeps your keys up to date when you learn an ability, your bags change, or your talents change.
-- Class addons call Keys.Watch(addon, jobs, opts) to use it. Changes that come up in combat wait until it ends,
-- because macros and keys can't change then.

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local Bags, Before, Macro, Pick, Several = ns.Bags, ns.Before, ns.Macro, ns.Pick, ns.Several
local SOON, loading, watched, HOT = ns.SOON, ns.loading, ns.watched, ns.HOT

-- waiting, turning, growing: Follow, Turn or Grow is due once combat ends.
-- soon: Grow is already scheduled.
local watch, waiting, turning, growing, soon

-- Your class's entry { addon, jobs, opts }, or nil without its addon.
function Keys.Mine()
	return watched[1]
end

function Keys.NoneSaid()
	return "No keys for this class yet."
end

-- The name of the first spell in a job's macro, or the job's name if it has none.
local function Spoken(job)
	for _, line in ipairs(job) do
		local id = line:match("{(%d+)}")
		if id then return C_Spell.GetSpellName(tonumber(id)) or job.name end
	end
	return job.name
end

-- The options to update your keys with. With "Follow my talents" off, they keep the build your keys were set up
-- for, even if your talents have changed.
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

-- Which keys to keep up to date. true: all that are set up. "pad": only the gamepad, while the keyboard is paused
-- (Keys.Paused) or has an older layout. false: none. Keys.Apply leaves out a gamepad with an older layout.
local function Laid(addon)
	if Keys.Has(addon) and not Keys.Old(addon) and not Keys.Paused(addon) then return true end
	return Keys.Has(addon, "pad") and not Keys.Old(addon, "pad") and "pad"
end

local function SayMoves(entry, result, pad)
	local where = pad and " on your gamepad" or ""
	for _, job in ipairs(result.new) do
		entry.addon:Print(("%s is on %s%s now."):format(job.name, Keys.Key(result.at[job.name]), where))
	end
	for _, job in ipairs(result.moved) do
		entry.addon:Print(("%s moved to %s%s."):format(job.name, Keys.Key(result.at[job.name]), where))
	end
end

-- Puts abilities you just gained on their keys and takes off the ones you lost, and tells you in chat.
-- entry.waiting is how many jobs had nothing to do at the last layout. entry.stale forces a new layout.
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

-- Rewrites the mount's macro for the mount you'd get now, on every surface that has it, even one with an older layout.
-- Returns false if you have no mount key yet or can't ride anything.
local function Remount(entry, made, before)
	if not (made.Mount and HOT.Riding()) then return false end
	for _, job in ipairs(entry.jobs) do
		if job.name == "Mount" then
			Macro(job, made, nil, before)
			return true
		end
	end
	return false
end

-- Your mounts changed: a new favorite, or a place where you can ride something else.
-- "Can't ride" is ignored here, because the game also says so while it's still loading your mounts.
local function Rode()
	if InCombatLockdown() then return end   -- HOT.riding stays set, so it runs after the fight
	HOT.riding = nil
	if ns.T.asleep then return end
	local now
	for _, entry in ipairs(watched) do
		local made = entry.addon.db and entry.addon.db.keysMade
		made = made and made[UnitGUID("player")]
		if made and next(made) then
			now = now or HOT.Riding()
			if not now then return end
			if entry.rode ~= now then
				entry.rode = now   -- one try for each mount, in case there's no button for it
				if not Remount(entry, made, Before(entry.addon)) then
					entry.stale = true
					Later()
				end
			end
		end
	end
end

-- Updates the keys that use something from your bags, such as food or potions, after your bags change.
local function Follow()
	if ns.T.asleep then return end
	if InCombatLockdown() then
		waiting = true
		return
	end
	waiting = false
	local best   -- what Bags() found, read only if a job needs it
	for _, entry in ipairs(watched) do
		local made = entry.addon.db and entry.addon.db.keysMade
		made = made and made[UnitGUID("player")]
		-- Once a session.
		if made and next(made) and not entry.owned then
			entry.owned = true
			local before = Before(entry.addon)
			if ns.Owned(made, before) then
				-- The mount's macro was taken back, and it can have a mount you can't ride. Don't wait for the next
				-- layout, because keys from an older version don't get one.
				if not Remount(entry, made, before) then ns.Remove("Mount", made, before) end
				entry.stale = true
				Later()
			end
		end
		-- With an older keyboard layout, only a current gamepad layout is kept up to date.
		local old = made and next(made) and Keys.Old(entry.addon)
		if made and next(made) and not (old and (not Keys.Has(entry.addon, "pad") or Keys.Old(entry.addon, "pad"))) then
			local before, opts = Before(entry.addon), Kept(entry)
			for _, job in ipairs(Keys.Jobs(entry.jobs, opts.build and (opts.build()), old and "pad" or nil)) do
				if job.supply and job.key then
					best = best or Bags()
					if made[job.name] and job.item then
						-- The item is on the button itself, so changing it takes a new layout, not a new macro.
						if Pick(job, best, before) ~= before.last[job.name] then
							entry.stale = true
							Later()
						end
					elseif made[job.name] then
						Macro(job, made, best, before)
					else
						-- One layout per item found. If the job still has no button after that, another won't help.
						local item
						for _, kind in ipairs(job.supply) do item = item or best[kind] end
						entry.tried = entry.tried or {}
						if item and entry.tried[job.name] ~= item then
							entry.waiting = nil
							Later()
						end
						entry.tried[job.name] = item
					end
				elseif job.live and job.key and made[job.name] then
					Macro(job, made, nil, before)   -- its macro changes with the situation, such as a dead pet
				end
			end
		end
	end
end
Keys.Follow = Follow

-- Your talents now fit another build. Sets your keys up again for it with "Follow my talents" on, or else says so.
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
					-- Once per change.
					entry.told = build or ""
					entry.addon:Print(("your talents are %s now. Set up your keys again to match, or turn on Follow my talents in /shy keys."):format(
						name or "another build"))
				end
			end
		end
	end
end
Keys.Turn = Turn

-- Calling it again for the same addon replaces its jobs and options.
function Keys.Watch(addon, jobs, opts)
	local entry
	for _, one in ipairs(watched) do
		if one.addon == addon then entry = one end
	end
	if entry then
		entry.jobs, entry.opts, entry.keptFor, entry.keptOpts = jobs, opts or {}, nil, nil
	else
		watched[#watched + 1] = { addon = addon, jobs = jobs, opts = opts or {} }
	end
	Keys.gen = Keys.gen + 1
	if watch then return end
	watch = CreateFrame("Frame")
	-- ShyCore sends this only when the spellbook really changed. A lost spell has to come off its key, so mark
	-- every entry stale.
	Shy:On("SHY_SPELLS", function()
		Keys.gen = Keys.gen + 1
		for _, entry in ipairs(watched) do entry.stale = true end
		Later()
	end)
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "LEARNED_SPELL_IN_SKILL_LINE",
		"ITEM_DATA_LOAD_RESULT", "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_SEARCH_UPDATED", "MOUNT_JOURNAL_USABILITY_CHANGED" }) do
		watch:RegisterEvent(event)
	end
	watch:RegisterUnitEvent("UNIT_PET", "player")
	watch:SetScript("OnEvent", function(_, event, item)
		if event == "PLAYER_REGEN_ENABLED" then
			if waiting then Follow() end
			if turning then Turn() end
			if growing then Later() end
			if HOT.riding then Rode() end
		elseif event == "ITEM_DATA_LOAD_RESULT" then
			-- An item Bags() couldn't read earlier because the game hadn't loaded it.
			if loading[item] then
				loading[item] = nil
				Keys.bars = Keys.bars + 1
				Follow()
			end
		elseif event == "BAG_UPDATE_DELAYED" or event == "UNIT_PET" then
			Follow()   -- pets eat different foods
		elseif event == "MOUNT_JOURNAL_SEARCH_UPDATED" or event == "MOUNT_JOURNAL_USABILITY_CHANGED" then
			-- These come in bursts, such as one for each letter typed in the mount journal's search box.
			if HOT.riding or #watched == 0 then return end
			HOT.riding = true
			C_Timer.After(SOON, Rode)
		else
			Keys.gen = Keys.gen + 1
			-- These also change which items you can use and what you can ride.
			if event == "PLAYER_LEVEL_UP" or event == "NEW_MOUNT_ADDED" then
				for _, entry in ipairs(watched) do entry.stale = true end
			end
			Later()
		end
	end)
	Shy:On("SHY_BUILD", Turn)
end

-- For the files after this one.
ns.Follow, ns.Turn = Follow, Turn
