-- Settings. Every tweak is a switch under its category, with its options under it while it runs.
-- A tweak another addon does for now hides, and so do its options.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function AtWork(feature)
	return feature:IsOn() and not feature:Away()
end

-- An option of one tweak, indented under it and shown while the tweak runs.
local function Option(feature, o)
	local entry = { sub = true, label = o.label, desc = o.desc, words = feature.title, settle = o.settle,
		shown = function() return AtWork(feature) and (not o.shown or o.shown(feature)) and true or false end,
		enabled = o.enabled and function() return o.enabled(feature) end or nil }
	if o.kind == "button" then
		entry.id, entry.button, entry.confirm = o.id, o.button, o.confirm
		entry.run = function()
			o.run(feature)
			Shy.Settings.Refresh()
		end
		return entry
	end
	entry.key = "options." .. feature.id .. "." .. o.key
	entry.set = function(v) feature:SetOption(o.key, v) end
	if o.kind == "slider" then
		entry.min, entry.max, entry.step, entry.format, entry.widest = o.min, o.max, o.step, o.format, o.widest
	elseif o.kind == "dropdown" then
		entry.items = o.items
	elseif o.kind == "input" then
		entry.text, entry.placeholder = true, o.placeholder
	end
	return entry
end

-- Called at load, after every tweak file has registered.
function ns.TellSettings()
	local list = {
		apply = function() end,
		reset = function() T:ResetAll() end,
	}
	for _, category in ipairs(ns.CATEGORIES) do
		list[#list + 1] = { section = category }
		for _, feature in ipairs(ns.features) do
			if feature.category == category then
				list[#list + 1] = { key = "features." .. feature.id, label = feature.title, desc = feature.desc, words = feature.keywords,
					set = function(v) feature:SetOn(v) end,
					shown = (feature.yields or feature.leftOut) and function() return not feature:Away() end or nil,
					says = feature.says and function() return feature.says(feature) end or nil }
				for _, o in ipairs(feature.options or {}) do list[#list + 1] = Option(feature, o) end
			end
		end
	end
	T:Settings(list)
end
