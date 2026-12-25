-- Restyles the game windows that need nothing special: the frame, title bar and stock controls. Each entry in WINDOWS
-- becomes a module.
--
--   id, title, desc, words, shown   as in ns.Module
--   frame      the window's global name
--   window     options for ns.Window
--   pages      for a window made of several pages: the frames that each get a window frame
--   x          the close button, if it isn't frame.CloseButton
--   is, stands   see ns.Window. Only used with `pages`
--   stone      frames that lose all their textures
--   hide       single regions to hide
--   insets, buttons, tabs, side (side tabs), scrolls, searches, dropdowns, checks   controls to restyle
--   primary    the window's main button
--   wells      text fields with a border
--   lists      { { scroll box, function(kit, row) }, ... }
--   extra      function(kit, frame) for anything else
-- Frames are given as paths: a global's name, then keys, like "MacroFrame.Inset". A leading dot means the window.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local NONE = {}
local WASH = { hover = 0.14, picked = 0.22 }
local weak = { __mode = "k" }
local stone = setmetatable({}, weak)   -- frame -> the game's textures on it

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

-- Returns the game's textures on a frame. Call it before drawing anything of ours there, since the list is cached.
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

-- List rows: a thin line under each, and a tint for hovered and selected ones.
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
	-- The class text keeps its class color.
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
		desc = "The dressing room matches your theme, its buttons too.",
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
		desc = "The macro window matches your theme, with a frame around each macro's icon.",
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
		desc = "The game's list of your addons matches your theme, with plain rows.",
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
		desc = "The game's group finder and its Who list match your theme, with their tabs down the side.",
		words = "lfg looking for group who list dungeon",
		frame = "LFGParentFrame",
		pages = { "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame" },
		is = "group", stands = "LFGParentFramePortrait",
		x = "LFGParentFrameCloseButton",
		side = { ".ListingTab", ".BrowsingTab", ".WhoListingTab" },
		tabs = { ".Tab1", ".Tab2", ".Tab3" },
		stone = { "LFGListingFrame.RolesSection" },
		hide = {
			"LFGParentFramePortrait",   -- the eye, which would cover our title bar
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
	-- Has to come before ns.Window draws on them (see Stone).
	local stones = {}
	Each(frame, def.stone, function(holder) stones[#stones + 1] = Stone(holder) end)
	local x = def.x and At(frame, def.x) or nil
	local native = false
	if def.pages then
		Each(frame, def.pages, function(page)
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
