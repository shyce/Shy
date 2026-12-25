-- The lines about a key on its button's tooltip, what runs at login, the /shy commands, and a log of changes to
-- your bindings.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local Action, Bags, C, Does = ns.Action, ns.Bags, ns.C, ns.Does
local EMPTY, HOT, Hot, KeyAt = ns.EMPTY, ns.HOT, ns.Hot, ns.KeyAt
local Learns, MakeCard, Owns, Pressable = ns.Learns, ns.MakeCard, ns.Owns, ns.Pressable
local SOON, SUPPLIES, Scheme, Seat = ns.SOON, ns.SUPPLIES, ns.Scheme, ns.Seat
local watched = ns.watched

---------------------------------------------------------------------------
-- Tooltips on the bars
---------------------------------------------------------------------------

-- The bars cut macro names short ("Bles..."), so a button from your key layout gets extra tooltip lines.
--   Keys.On(slot)       returns { name, key, what, next }, or nil if the button isn't part of the layout.
--                       `key` is nil if no key presses it, `what` if it would repeat the name. `key` is a button on
--                       the gamepad's bars.
--   Keys.Carded()       ShyTip replaces this to show Keys.On itself. While it's true, Keys.Tip adds nothing.
local tipped = {}            -- the jobs by name, with the state they were read in
local leadCache = {}         -- slot -> what Keys.On returned, with the state it was made in
local oneSlot = { 0 }        -- reused, so KeyAt gets a list without making one

local function Named()
	local mine = watched[1]
	if not mine then return nil end
	local build = mine.opts.build and (mine.opts.build())
	local scheme = Keys.Scheme()
	if tipped.gen ~= Keys.gen or tipped.build ~= build or tipped.scheme ~= scheme or tipped.mine ~= mine then
		tipped.gen, tipped.build, tipped.scheme, tipped.mine = Keys.gen, build, scheme, mine
		tipped.ver = (tipped.ver or 0) + 1
		tipped.jobs = {}
		wipe(leadCache)
		for _, job in ipairs(Keys.Jobs(mine.jobs, build)) do tipped.jobs[job.name] = job end
	end
	return tipped.jobs, mine, build, tipped.ver
end

local function HasSlot(slots, slot)
	if not slots then return false end
	for i = 1, #slots do
		if slots[i] == slot then return true end
	end
	return false
end

-- Returns the next ability this job will cast after `level`, and the level it comes at. Much cheaper than
-- Keys.Story, which works out every job.
local function NextFor(job, opts, build, level)
	if job.supply or #job == 0 then return nil end
	local top = GetMaxLevelForPlayerExpansion()
	if level >= top then return nil end
	local turns = { [1] = true }
	local current = math.max(1, math.min(top, level))
	turns[current] = true
	turns[math.min(top, current + 1)] = true
	local any = false
	for _, line in ipairs(job) do
		for id in line:gmatch("(%d+)") do
			local learned = Keys.Learned(tonumber(id), build)
			if learned and learned >= 1 and learned <= top then
				turns[learned] = true
				if learned > level then any = true end
			end
		end
	end
	local learns = Learns(opts.knows)
	if not any and not learns then return nil end
	local levels = {}
	for at in pairs(turns) do levels[#levels + 1] = at end
	table.sort(levels)
	local real = learns and { learns = true, known = {} } or nil
	local seen = {}
	for _, at in ipairs(levels) do
		local known = ns.KnownAt(at, build, at <= current and real or nil)
		local does = Does(job, known, opts.shifts)
		if does then
			for _, spellName in ipairs(does) do
				if not seen[spellName] then
					seen[spellName] = true
					if at > level then return spellName, at end
				end
			end
		end
	end
	return nil
end

-- ShyTip calls Keys.On about five times a second while a tooltip is up, hence the cache and the timing.
local LEAD = Shy.Clock("keys: what a button's card leads with")

function Keys.On(slot)
	local from = debugprofilestop()
	local jobs, mine, build, ver = Named()
	local who = UnitGUID("player")
	local made = jobs and mine.addon.db.keysMade and mine.addon.db.keysMade[who]
	if not made then
		LEAD:Lap(debugprofilestop() - from)
		return nil
	end
	local level = UnitLevel("player")
	local actionText = C_ActionBar.GetActionText(slot)
	local kind, id
	if not (actionText and made[actionText]) then kind, id = GetActionInfo(slot) end
	local cached = leadCache[slot]
	if cached and cached.ver == ver and cached.bars == Keys.bars and cached.who == who and cached.level == level
		and cached.made == made and cached.text == actionText and cached.kind == kind and cached.id == id then
		LEAD:Lap(debugprofilestop() - from)
		return cached.lead
	end
	local name = actionText
	local pad = ns.OnPad(slot)
	if not (name and made[name]) then
		name = nil
		local before = mine.addon.db.keysBefore and mine.addon.db.keysBefore[who]
		-- Where the jobs are. The gamepad's buttons are saved apart from the keyboard's.
		local book = before and (pad and before.pad or before) or EMPTY
		local placed, pinned = book.placed or EMPTY, book.pinned or EMPTY
		-- Some jobs are a plain spell or item, not a macro. The same spell on another button is one you put there.
		for held in pairs(before and before.last or EMPTY) do
			if made[held] and Owns(held, before, kind, id)
				and (HasSlot(placed[held], slot) or HasSlot(pinned[held], slot)) then
				name = held
				break
			end
		end
	end
	local job = name and jobs[name]
	local lead
	if job then
		local nextName, nextLevel = NextFor(job, mine.opts, build, level)
		oneSlot[1] = slot
		local spot = pad and ns.SURFACE.pad.KeyOf(oneSlot)
		lead = { name = job.name, key = spot and Keys.Key(spot) or KeyAt(oneSlot, mine.opts), what = job.what ~= job.name and job.what or nil,
			next = nextName and ("Next: %s at level %d"):format(nextName, nextLevel) or nil }
	end
	if not cached then
		cached = {}
		leadCache[slot] = cached
	end
	cached.ver, cached.bars, cached.who, cached.level = ver, Keys.bars, who, level
	cached.made, cached.text, cached.kind, cached.id, cached.lead = made, actionText, kind, id, lead
	LEAD:Lap(debugprofilestop() - from)
	return lead
end

function Keys.Carded() return false end

function Keys.Tip(tooltip)
	if tooltip ~= GameTooltip or Keys.Carded() or ns.T.asleep then return end
	local owner = tooltip:GetOwner()
	if not owner or owner:IsForbidden() then return end
	local slot = owner.action
	if type(slot) ~= "number" or issecretvalue(slot) then return end
	local lead = Keys.On(slot)
	if not lead then return end
	tooltip:AddLine(" ")
	tooltip:AddDoubleLine(lead.name, lead.key or "", C.head[1], C.head[2], C.head[3], C.dim[1], C.dim[2], C.dim[3])
	if lead.what then tooltip:AddLine(lead.what, C.dim[1], C.dim[2], C.dim[3], true) end
	if lead.next then tooltip:AddLine(lead.next, C.dim[1], C.dim[2], C.dim[3], true) end
	tooltip:Show()
end
Shy.OnTip(TooltipDataProcessor.AllTypes, "a key's job", Keys.Tip)

Shy:On("SHY_LOGIN", function()
	C_Timer.After(SOON, Hot.Follow)
	C_Timer.After(SOON, function()
		HOT.entered = true
		local mine = watched[1]
		if mine and Keys.Old(mine.addon) then
			mine.addon:Print("there's a new key layout. Look at it in /shy keys. Your keys stay as they are until you update them.")
		end
		if mine and Keys.Viewing() == "pad" and Keys.Old(mine.addon, "pad") then
			mine.addon:Print("there's a new gamepad layout, with food and water on page 1. Look at it in /shy keys. Your buttons stay as they are until you update them.")
		end
	end)
	-- The number row's bindings depend on the shape of the two side bars, so a layout change rechecks them. The game
	-- can send the event several times in one frame. HOT.laying makes that one check on the next frame, or after
	-- SOON seconds while still logging in.
	local Follow = Shy.Clocked("keys: the number row follows its bar", function()
		HOT.laying = nil
		Hot.Follow()
	end)
	local function Turned()
		Keys.gen = Keys.gen + 1
		if HOT.laying then return end
		HOT.laying = true
		C_Timer.After(HOT.entered and 0 or SOON, Follow)
	end
	local keyboard = CreateFrame("Frame")
	EventRegistry:RegisterCallback("EditMode.Exit", Turned, keyboard)
	-- While you try out a layout or are in Edit Mode, the bars may still change back. Follow does nothing until then.
	Shy:On("SHY_TRYING", function(on)
		HOT.trying = on or nil
		if not on then Turned() end
	end)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on == nil then return end   -- fired without a value when a piece only wants the others to line up again
		HOT.arranging = on or nil
		if not on then Turned() end
	end)
	keyboard:RegisterEvent("UPDATE_BINDINGS")
	keyboard:RegisterEvent("PLAYER_REGEN_ENABLED")
	keyboard:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	keyboard:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
	keyboard:SetScript("OnEvent", function(_, event)
		if event == "UPDATE_BINDINGS" then
			Keys.gen = Keys.gen + 1
		elseif event == "UPDATE_SHAPESHIFT_FORMS" then
			-- A new form can change the numbers of the others, and some macros use those numbers.
			Keys.gen = Keys.gen + 1
			for _, entry in ipairs(watched) do entry.stale = true end
			Keys.Later()
			C_Timer.After(SOON, Hot.Follow)
		elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
			Turned()
		elseif HOT.follow then
			Hot.Follow()
		end
	end)
	MakeCard()
	-- Everything below redraws the guide.
	local watch, soon = CreateFrame("Frame"), false
	for _, event in ipairs({ "PLAYER_LEVEL_UP", "LEARNED_SPELL_IN_SKILL_LINE", "TRAINER_CLOSED",
		"UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS" }) do
		watch:RegisterEvent(event)
	end
	local function Soon()
		if soon then return end
		soon = true
		C_Timer.After(0.2, function()
			soon = false
			ns.cardBox:Fill()
			Shy:Fire("SHY_KEYS_STANCE")
		end)
	end
	watch:SetScript("OnEvent", Soon)
	-- Keys.goldMost is what all your training would cost. With more gold than that, the guide can't change.
	Shy:On("SHY_MONEY", function(now, was)
		local most = Keys.goldMost
		if not most or (now >= most and (was or 0) >= most) then return end
		Soon()
	end)
	for _, event in ipairs({ "SHY_BUILD", "SHY_KEYS_SCHEME" }) do
		Shy:On(event, function() ns.cardBox:Fill() end)
	end
end)

Shy.Command("guide", "show or hide the how-to-play guide", function()
	Keys.ShowGuide(not Keys.GuideShown())
end)

Shy.Command("keys", "your keys, and what comes to them as you level", function()
	Shy.Hub.Open("keys")
end)

-- The text for /shy why: every job with its key or what it's waiting for, then the bag items the layout found.
function Keys.Report()
	local mine = watched[1]
	if not mine then return "No keys for this class." end
	local opts = mine.opts
	local build, buildName
	if opts.build then build, buildName = opts.build() end
	local who = UnitGUID("player")
	local made = mine.addon.db.keysMade and mine.addon.db.keysMade[who] or EMPTY
	local before = mine.addon.db.keysBefore and mine.addon.db.keysBefore[who]
	local pinned = before and before.pinned or EMPTY
	local jobs = Keys.Jobs(mine.jobs, build)
	local best, known = Bags(), {}
	local seats = Seat(jobs, opts, made, best, Learns(opts.knows), known, pinned, before and before.last)
	local lines = {
		("Level %d %s, %s, moving with %s."):format(UnitLevel("player"), (UnitClass("player")), buildName or "no build", Scheme().name),
		Keys.Has(mine.addon) and (Keys.Old(mine.addon) and "Set up with an older layout. Nothing changes until you update your keys."
			or ("Set up, on %s."):format(Keys.Mode() == "shy" and "the hotkeys set up for you" or "your own hotkeys"))
			or "Not set up. This is what setting up would do.",
		"",
	}
	for _, job in ipairs(jobs) do
		local seat = seats[job]
		local says
		if not job.key then
			says = "no key for the way you move"
		elseif seat and pinned[job.name] then
			says = (KeyAt(pinned[job.name], opts) or "no key") .. "  (where you put it)"
		elseif seat then
			local busy = not Pressable(seat, opts, seat == job.key and job.spare or nil) and Action(seat)
			says = Keys.Key(seat) .. (seat ~= job.key and ("  (its usual key is %s. It's here until you learn that key's ability)"):format(Keys.Key(job.key)) or "")
				.. (busy and busy ~= "" and ("  (that key does %s now, so it doesn't work)"):format(GetBindingName(busy)) or "")
		elseif job.supply then
			says = ("waits on %s: none in your bags (%s)"):format(Keys.Key(job.key), table.concat(job.supply, " or "))
		elseif job.make then   -- only the mount has one
			says = ("waits on %s: you have no mount you can ride yet"):format(Keys.Key(job.key))
		else
			local does = Does(job, known, opts.shifts)
			says = ("waits on %s: %s"):format(Keys.Key(job.key), does and #does > 0 and "another key already casts what it would" or "not learned yet")
		end
		lines[#lines + 1] = ("%-18s %s"):format(job.name, says)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "In your bags:"
	local kinds = {}
	for kind in pairs(SUPPLIES) do kinds[#kinds + 1] = kind end
	table.sort(kinds)
	for _, kind in ipairs(kinds) do
		local item = best[kind]
		lines[#lines + 1] = ("%-18s %s"):format(kind, item and (C_Item.GetItemNameByID(item) or ("item " .. item)) or "none you can use")
	end
	return table.concat(lines, "\n")
end

Shy.Command("why", "why each of your keys is where it is, or what it waits for", function()
	UI.ShowCopyBox("Your keys", Keys.Report())
end)

---------------------------------------------------------------------------
-- The binding log
---------------------------------------------------------------------------

-- Records every change to your bindings and the addon file that made it, in ShyKeysDB.keysLog. For finding out
-- what changed someone's keys. /shy bindings shows it.
HOT.logMost = 80
local function Noted(what)
	local db = DB()
	if not db then return end
	db.keysLog = db.keysLog or {}
	local log = db.keysLog
	-- "?" means the change didn't come from an addon.
	local who = "?"
	for line in (debugstack(3) or ""):gmatch("[^\n]+") do
		local file, at = line:match("Interface/AddOns/([^%]\"]+%.lua)[^:]*:(%d+)")
		if file then
			who = file .. ":" .. at
			break
		end
	end
	log[#log + 1] = ("%s  set %s  %s  (%s)"):format(date("%H:%M:%S"), tostring(GetCurrentBindingSet()), what, who)
	while #log > HOT.logMost do table.remove(log, 1) end
end
for _, name in ipairs({ "SetBinding", "SetBindingClick", "SetBindingSpell", "SetBindingMacro", "SetBindingItem" }) do
	if type(_G[name]) == "function" then
		hooksecurefunc(name, function(key, command)
			Noted(("%s %s = %s"):format(name, tostring(key), tostring(command)))
		end)
	end
end
for _, name in ipairs({ "LoadBindings", "SaveBindings" }) do
	if type(_G[name]) == "function" then
		hooksecurefunc(name, function(set) Noted(("%s(%s)"):format(name, tostring(set))) end)
	end
end
do
	local login = CreateFrame("Frame")
	login:RegisterEvent("PLAYER_LOGIN")
	Shy.Entered(login)
	login:RegisterEvent("NOTIFY_TURN_STRAFE_CHANGE")   -- the game rebinds these keys itself, which the hooks can't see
	login:SetScript("OnEvent", function(_, event)
		if event == "NOTIFY_TURN_STRAFE_CHANGE" then
			Noted(("the game moved turning and strafing: Q = %s, E = %s, A = %s, D = %s"):format(GetBindingAction("Q"),
				GetBindingAction("E"), GetBindingAction("A"), GetBindingAction("D")))
			return
		end
		Noted(("logged in: Q = %s, E = %s, 1 = %s, C = %s, Mouse 4 = %s"):format(GetBindingAction("Q"), GetBindingAction("E"),
			GetBindingAction("1"), GetBindingAction("C"), GetBindingAction("BUTTON4")))
	end)
end

-- No help text (nil), so the command isn't listed.
Shy.Command("bindings", nil, function()
	local log = DB() and DB().keysLog
	UI.ShowCopyBox("Your key bindings, as they changed", log and #log > 0 and table.concat(log, "\n") or "No change to your key bindings yet.")
end)
