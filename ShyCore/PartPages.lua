-- The pages of the parts you turned on, in setup's walk after your keys: a page for each place they show (Shy.CATEGORIES),
-- a tab a part. A tab is the part's main few settings, the Settings room's own rows, and More for the rest
-- (Shy.Settings.Rows). A change goes on at once, as in Settings: Finish keeps it, and closing without Finish puts
-- back what stood. Turn more on and there is more to set; a place with nothing on has no page. A part walked on a
-- page of its own (the console's Screen, your keys) has no tab here, nor has one with nothing to set.
local Shy = Shy
local UI = Shy.UI
local S = Shy.Setup
if not (S and S.Step) then return end

-- FEW: the settings a tab shows before More. TABS: the tabs' height; UNDER: from them to the rows. ORDER: where the
-- pages stand in the walk (after Play and your keys, before Your setup); STEP: between two.
local PAGE = { FEW = 5, TABS = 30, UNDER = 10, ORDER = 23.6, STEP = 0.01 }
-- A page's name on the rail, a word or two, and its glyph.
local NAMES = { screen = "On screen", fight = "In a fight", windows = "Windows", leveling = "Leveling", helpers = "Helpers",
	more = "The rest" }
local GLYPHS = { screen = "shows", fight = "sword", windows = "bag", leveling = "up", helpers = "use", more = "options" }
-- The kinds of setting that keep a value (Settings.lua's KEPT).
local KEPT = { toggle = true, slider = true, choice = true, color = true, text = true }

-- A part's settings that keep a value, shown or not.
local function Kept(suffix)
	local group = Shy.Settings.Group and Shy.Settings.Group(suffix)
	local out = {}
	for _, m in ipairs(group and group.entries or {}) do
		if KEPT[m.kind] and (m.e.key or m.e.id) then out[#out + 1] = m end
	end
	return out
end

-- Whether a part has something here to set: a setting on show that keeps a value.
local function Settable(suffix)
	for _, m in ipairs(Kept(suffix)) do
		if Shy.Settings.Shown(m) then return true end
	end
	return false
end

-- A part set up on a page of its own: its addon owns a step with a page, or a tab of one (ShySkin's windows made new,
-- on the theme's page). It is set there, not here as well.
local function Walked(name)
	for _, step in ipairs(S.Steps()) do
		if step.owner == name and step.Build then return true end
	end
	return false
end

-- The parts on a page now: on, here, with something to set, and no page of their own.
local function Parts(key)
	local out = {}
	for _, part in ipairs(Shy.Features and Shy.Features() or {}) do
		local suffix = part.addon and part.addon.suffix
		if part.group == key and part.on and suffix and not Walked(part.name) and Settable(suffix) then
			out[#out + 1] = part
		end
	end
	return out
end

-- What a page's parts hold now: { [suffix] = { [key] = { value... } } }. (A color is three values.)
local function Snapshot(key)
	local out = {}
	for _, part in ipairs(Parts(key)) do
		local suffix, mine = part.addon.suffix, {}
		for _, m in ipairs(Kept(suffix)) do mine[m.e.key or m.e.id] = { Shy.Settings.Get(m) } end
		out[suffix] = mine
	end
	return out
end

local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
	for i = 1, #a do
		local x, y = a[i], b[i]
		if type(x) == "number" and type(y) == "number" then
			if math.abs(x - y) > 0.0001 then return false end
		elseif x ~= y then
			return false
		end
	end
	return true
end

-- The settings that stand otherwise in `now` than in `was`: { { suffix, key, values }, ... }.
local function Differ(was, now)
	local out = {}
	for suffix, mine in pairs(now or {}) do
		local before = was and was[suffix]
		for key, values in pairs(mine) do
			if before and before[key] and not Same(before[key], values) then out[#out + 1] = { suffix, key, values } end
		end
	end
	return out
end

-- Each setting in `list` set as it holds it. (Code's way in: no step of your own to undo.)
local function Put(list)
	Shy.Settings.Batch(function()
		for _, each in ipairs(list) do Shy.Settings.Change(each[1], each[2], unpack(each[3])) end
	end)
end

-- Its names, as a sentence: "Chat, unit frames and tooltips".
local function Named(parts)
	local names = {}
	for i, part in ipairs(parts) do names[i] = i == 1 and part.title or part.title:lower() end
	if #names < 3 then return table.concat(names, " and ") end
	return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- How many settings were changed here since you first saw the page.
local function Changed(id, plan)
	local was = S.Was(id)
	return #Differ(was and was.copy, plan[id])
end

-- The page: a tab a part, its rows under it. Laid out again when the parts on it change.
local function Page(parent, width, key)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	local parts, panels, open, laid = {}, {}, 1, nil
	local function Fit()
		local panel = panels[open]
		f:SetHeight(PAGE.TABS + PAGE.UNDER + (panel and panel:GetHeight() or 0))
		S.Grew()
	end
	local function Select(i)
		open = i
		for j, panel in pairs(panels) do panel:SetShown(j == i) end
		local part = parts[i]
		if part and not panels[i] then
			local panel = Shy.Settings.Rows(f, width, part.addon.suffix, PAGE.FEW)
			panel:SetPoint("TOPLEFT", 0, -(PAGE.TABS + PAGE.UNDER))
			panel.changed = Fit
			panels[i] = panel
		end
		if panels[i] then panels[i]:Refresh() end
		Fit()
	end
	f.tabs = UI.Tabs(f, {}, function(i) Select(i) end, width, 15)
	f.tabs:SetPoint("TOPLEFT")
	local function Signature(list)
		local names = {}
		for i, part in ipairs(list) do names[i] = part.name end
		return table.concat(names, " ")
	end
	function f:Refresh()
		local now = Parts(key)
		if Signature(now) ~= laid then
			laid, parts = Signature(now), now
			for _, panel in pairs(panels) do panel:Hide() end
			wipe(panels)
			local labels = {}
			for i, part in ipairs(parts) do labels[i] = part.title end
			self.tabs:SetLabels(labels)
			open = math.min(open, math.max(1, #parts))
			if #parts > 0 then self.tabs:Select(open) end
		end
		Select(open)
	end
	-- A part's tab by its folder's name (the recap's links).
	function f:Open(name)
		for i, part in ipairs(parts) do
			if part.name == name then return self.tabs:Select(i) end
		end
	end
	f:Refresh()
	return f
end

for i, category in ipairs(Shy.CATEGORIES) do
	local key = category.key
	local id = "parts." .. key
	S.Step({
		id = id, order = PAGE.ORDER + i * PAGE.STEP, title = NAMES[key] or category.title, glyph = GLYPHS[key] or "options",
		guided = true, bare = true,
		offered = function() return #Parts(key) > 0 end,
		brief = function(plan)
			-- (The parts are named beside the page's name: this says what you did to them.)
			local n = Changed(id, plan)
			if n > 0 then return n == 1 and "1 change" or (n .. " changes") end
			return "No changes"
		end,
		changes = function(plan) return Changed(id, plan) end,
		Plan = function(plan) plan[id] = Snapshot(key) end,
		Build = function(parent, width) return Page(parent, width, key) end,
		tabs = function()
			local out = {}
			for _, part in ipairs(Parts(key)) do out[#out + 1] = { key = part.name, name = part.title } end
			return out
		end,
		OpenTab = function(page, name) page:Open(name) end,
		Lines = function(plan)
			local n = Changed(id, plan)
			return { { text = Named(Parts(key)), sub = n > 0 and (n == 1 and "1 setting changed" or (n .. " settings changed")) or "nothing changed" } }
		end,
		-- (Each change went on as it was made: Finish keeps it. Moving to another profile, they follow it after the
		-- reload.)
		Run = function(plan)
			if S.Act(plan) ~= "stay" then
				local was = S.Was(id)
				S.Wait(id, Differ(was and was.copy, plan[id]))
			end
			return false
		end,
		Later = Put,
		Worn = function() return Snapshot(key) end,
		PutBack = function(kept) Put(Differ(Snapshot(key), kept)) end,
	})
end

-- The Settings room stands in the walk too, under the walk's own rule: what your hand changes there is kept as it
-- was first, and put back when the window closes without Finish. (No page: it only keeps and gives back.)
S.Step({
	id = "hand", order = PAGE.ORDER + 0.5,
	Worn = function()
		Shy.Settings.Hand(true)
		return true
	end,
	-- (moving: Finish went to another profile. The old one gets its own back, and Run sent them after the new. The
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

-- A setting changed while setup is open: the page that holds it says so (its plan is what stands). Read once a frame:
-- a slider sets one many times.
local soon = false
Shy:On("SHY_SETTING", function()
	if soon or not (S.Current and S.Current()) then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		local plan = S.Current()
		if not plan then return end
		for _, category in ipairs(Shy.CATEGORIES) do
			local id = "parts." .. category.key
			if plan[id] then plan[id] = Snapshot(category.key) end
		end
	end)
end)
