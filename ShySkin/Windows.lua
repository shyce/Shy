-- Game windows that only need dressing: the theme's frame, title bar and ×, and their stock controls in the
-- family's make. Each is a part of its own, told as a row of WINDOWS; what a window shows stays where the game
-- lays it. Regions only, but for a window's side tabs (ns.SideTabs sizes them).
--
-- A row: id, title, desc, words; frame (the game's name for it); shown() where a client may not have it;
--   window = ns.Window's opts, or pages = the frames that each wear the window's frame (a window made of pages)
--   x = its × where that isn't the frame's CloseButton
--   stone = frames whose own textures all go; hide = single regions put away
--   insets, buttons, primary (a button that is the window's one action), tabs, side (side tabs), scrolls,
--   searches, dropdowns, checks, wells (a boxed field: its edge away, a plain well in its place)
--   lists = { { the scroll box, how one of its rows is dressed } }
--   extra(kit, frame) = whatever is the window's alone
-- A path is a global's name, then keys: "MacroFrame.Inset". One starting with a dot starts at the window.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local NONE = {}
local WASH = { hover = 0.14, picked = 0.22 }
local weak = { __mode = "k" }
local stone = setmetatable({}, weak)   -- frame -> the game's textures on it, listed the first time it is seen

local function At(frame, path)
	local node, rest
	if path:sub(1, 1) == "." then
		node, rest = frame, path:sub(2)
	else
		local head = path:match("^[^.]+")
		node, rest = rawget(_G, head), path:sub(#head + 2)
	end
	for key in rest:gmatch("[^.]+") do
		if type(node) ~= "table" then return nil end
		node = node[key]
	end
	if type(node) == "table" then return node end
end

local function Each(frame, paths, fn)
	for _, path in ipairs(paths or NONE) do
		local found = At(frame, path)
		if found then fn(found) end
	end
end

-- Listed before anything of ours is drawn there, so only the game's own art is ever put away.
local function Stone(frame)
	local list = stone[frame]
	if not list then
		list = {}
		for _, region in ipairs({ frame:GetRegions() }) do
			if region:IsObjectType("Texture") and not Skin.IsOwn(region) then list[#list + 1] = region end
		end
		stone[frame] = list
	end
	return list
end

local function Part(owner, key)
	local part = owner[key]
	if type(part) == "table" then return part end
end

local function Wash(color, alpha) return { color[1], color[2], color[3], alpha } end

-- A list's row: no plate, a hairline under it, a wash under the mouse and on the one picked.
local function Line(kit, row)
	local rule = ns.Hairline(kit, row, "rule", "BACKGROUND")
	rule:ClearAllPoints()
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
end

local function Picked(kit, texture)
	if not texture then return end
	local r, g, b = Shy.Theme.Accent()
	kit:Art(texture, { r, g, b, WASH.picked }, { blend = "BLEND" })
end

local function AddonRow(kit, row)
	kit:Art(row:GetHighlightTexture(), Wash(C.hover, WASH.hover), { blend = "BLEND" })
	local check, load, fold = Part(row, "Enabled"), Part(row, "LoadAddonButton"), Part(row, "CollapseExpand")
	if check then ns.Check(kit, check) end
	if load then ns.Button(kit, load) end
	if fold then kit:Button(fold, C.glyph, C.lit, C.hover) end
end

local function WhoRow(kit, row)
	kit:Hide(Part(row, "Background"))
	Picked(kit, Part(row, "Selected"))
	Line(kit, row)
	local hot = ns.Own(kit, row, "hot", function(o)
		local t = o:CreateTexture(nil, "HIGHLIGHT")
		t:SetAllPoints(o)
		return t
	end)
	hot:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], WASH.hover)
	kit:Text(Part(row, "Name"), C.text)
	-- (Class keeps the class's color, as the game gives it.)
	for _, key in ipairs({ "Level", "Race", "Variable", "GuildName" }) do kit:Text(Part(row, key), UI.colors.dim) end
end

local function GroupRow(kit, row)
	kit:Hide(Part(row, "ResultBG"))
	Picked(kit, Part(row, "Selected"))
	local light = Part(row, "Highlight")
	if light then kit:Art(light, Wash(C.hover, WASH.hover), { blend = "BLEND" }) end
	Line(kit, row)
end

local function MacroButton(kit, button) ns.SelectorButton(kit, button) end

local WINDOWS = {
	{
		id = "dressup",
		title = "Dressing room",
		desc = "The dressing room goes dark in your theme's frame, with its buttons in the same make as the rest.",
		words = "try on preview wardrobe model",
		frame = "DressUpFrame",
		window = { portrait = false },
		insets = { ".Inset" },
		buttons = { "DressUpFrameCancelButton", ".ResetButton", ".LinkButton" },
		dropdowns = { ".CustomSetDropdown" },
	},
	{
		id = "macros",
		title = "Macros",
		desc = "The macro window goes dark, with your macros in slots and its tabs and buttons in your theme.",
		words = "macro commands icons",
		frame = "MacroFrame",
		window = { portrait = false },
		stone = { "." },
		insets = { ".Inset" },
		tabs = { "MacroFrameTab1", "MacroFrameTab2" },
		buttons = { "MacroEditButton", "MacroCancelButton", "MacroSaveButton", "MacroDeleteButton", "MacroNewButton", "MacroExitButton" },
		scrolls = { "MacroFrameScrollFrame.ScrollBar", ".MacroSelector.ScrollBar" },
		wells = { "MacroFrameTextBackground" },
		lists = { { ".MacroSelector.ScrollBox", MacroButton } },
		extra = function(kit, frame)
			local picked = Part(frame, "SelectedMacroButton")
			if picked then ns.SelectorButton(kit, picked) end
			local popup = At(frame, "MacroPopupFrame")
			if popup then ns.IconPicker(kit, popup) end
		end,
	},
	{
		id = "addonlist",
		title = "Addons list",
		desc = "The game's list of your addons goes dark, with plain rows and its boxes and buttons in your theme.",
		words = "addons enable disable load",
		frame = "AddonList",
		window = { portrait = false },
		insets = { ".Inset" },
		hide = { ".Performance.Divider" },
		dropdowns = { ".Dropdown" },
		checks = { ".ForceLoad" },
		searches = { ".SearchBox" },
		buttons = { ".CancelButton", ".EnableAllButton", ".DisableAllButton" },
		primary = { ".OkayButton" },
		scrolls = { ".ScrollBar" },
		lists = { { ".ScrollBox", AddonRow } },
	},
	{
		id = "finder",
		title = "Group finder",
		desc = "The game's group finder and its Who list go dark, with plain rows and its pages as slots down the edge.",
		words = "lfg looking for group who list dungeon",
		frame = "LFGParentFrame",
		pages = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" },
		is = "group", stands = "LFGParentFramePortrait",
		x = "LFGParentFrameCloseButton",
		side = { ".ListingTab", ".BrowsingTab", ".WhoListingTab" },
		tabs = { ".Tab1", ".Tab2", ".Tab3" },
		stone = { "LFGListingFrame.RolesSection" },
		hide = {
			"LFGParentFramePortrait",   -- the eye in the corner, where the title bar is now
			"LFGListingFrame.Inset.CustomBG", "LFGListingFrame.Inset.Border", "LFGListingFrame.DividerFrame.Divider",
			"LFGListingFrame.ActivityView.BarTop", "LFGListingFrame.ActivityView.BarMiddle",
			"LFGBrowseFrame.BackgroundArt", "LFGBrowseFrame.BarTop", "LFGBrowseFrame.BarMiddle",
			"LFGBrowseFrame.Inset.CustomBG", "LFGBrowseFrame.Inset.Border",
			"LFGWhoListFrame.BackgroundArt", "LFGWhoListFrame.headerBackground", "LFGWhoListFrame.insideFrame",
			"LFGWhoListFrame.BarTop", "LFGWhoListFrame.BarMiddle",
		},
		buttons = { "LFGListingFrame.BackButton", "LFGListingFrame.GroupRoleButtons.RolePollButton",
			"LFGBrowseFrame.SendMessageButton", "LFGBrowseFrame.GroupInviteButton" },
		primary = { "LFGListingFrame.PostButton" },
		dropdowns = { "LFGListingFrame.GroupRoleButtons.RoleDropdown", "LFGListingFrame.ActivityView.PlayStyleDropdown",
			"LFGListingFrame.ActivityView.VoiceChatDropdown", "LFGBrowseFrame.CategoryDropdown", "LFGBrowseFrame.ActivityDropdown",
			"LFGWhoListFrame.FilterDropdown" },
		checks = { "LFGListingFrame.ActivityView.LevelRangesCheckbox.Checkbox" },
		searches = { "LFGWhoListFrame.EditBox" },
		scrolls = { "LFGListingFrame.ActivityView.ScrollBar", "LFGBrowseFrame.ScrollBar", "LFGWhoListFrame.ScrollBar" },
		wells = { "LFGListingFrame.ActivityView.Comment" },
		lists = { { "LFGWhoListFrame.ScrollBox", WhoRow }, { "LFGBrowseFrame.ScrollBox", GroupRow } },
	},
}

local function Paint(m, kit, def)
	local frame = At(nil, def.frame)
	-- (Before the window's frame is drawn: what is on these now is the game's.)
	local stones = {}
	Each(frame, def.stone, function(holder) stones[#stones + 1] = Stone(holder) end)
	local x = def.x and At(frame, def.x) or nil
	local native = false
	if def.pages then
		Each(frame, def.pages, function(page)
			-- (def.is, def.stands: what the window is, and the piece of the game's that stands in its portrait ring.)
			local opts = { portrait = false, game = true, x = x, is = def.is, stands = def.stands and At(nil, def.stands) or nil }
			if ns.Window(kit, page, opts).native then native = true end
		end)
	else
		local opts = { game = true, x = x }
		for key, value in pairs(def.window or NONE) do opts[key] = value end
		native = ns.Window(kit, frame, opts).native == true
	end
	m.native = native
	if native then return end
	for _, list in ipairs(stones) do
		for _, region in ipairs(list) do kit:Hide(region) end
	end
	Each(frame, def.hide, function(region) kit:Hide(region) end)
	Each(frame, def.insets, function(inset) ns.Inset(kit, inset) end)
	Each(frame, def.buttons, function(button) ns.Button(kit, button) end)
	Each(frame, def.primary, function(button) ns.Button(kit, button, nil, nil, true) end)
	Each(frame, def.scrolls, function(bar) ns.ScrollBar(kit, bar) end)
	Each(frame, def.searches, function(box) ns.SearchBox(kit, box) end)
	Each(frame, def.dropdowns, function(dropdown) ns.Dropdown(kit, dropdown) end)
	Each(frame, def.checks, function(check) ns.Check(kit, check) end)
	Each(frame, def.wells, function(well)
		kit:Hide(Part(well, "NineSlice"))
		for _, region in ipairs(Stone(well)) do kit:Hide(region) end
		kit:Plate(well, { fill = UI.colors.bg })
	end)
	local tabs, side = {}, {}
	Each(frame, def.tabs, function(tab) tabs[#tabs + 1] = tab end)
	Each(frame, def.side, function(tab) side[#side + 1] = tab end)
	if #tabs > 0 then ns.Tabs(kit, tabs) end
	if #side > 0 then ns.SideTabs(kit, frame, side) end
	for _, list in ipairs(def.lists or NONE) do
		local box = At(frame, list[1])
		if box and box:HasView() then
			box:ForEachFrame(function(row) list[2](kit, row) end)
		end
	end
	if def.extra then def.extra(kit, frame) end
end

for _, def in ipairs(WINDOWS) do
	ns.Module({
		id = def.id,
		title = def.title,
		desc = def.desc,
		group = "window",
		words = def.words,
		shown = def.shown,
		Ready = function() return At(nil, def.frame) ~= nil end,
		opens = function() return At(nil, def.frame) end,
		Hook = function(m)
			local frame = At(nil, def.frame)
			for _, list in ipairs(def.lists or NONE) do
				local box = At(frame, list[1])
				if box then
					box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
						if m.on and not m.native then list[2](m.kit, row) end
					end, m)
				end
			end
		end,
		Paint = function(m, kit) Paint(m, kit, def) end,
	})
end
