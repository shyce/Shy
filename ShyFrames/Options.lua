-- ShyFrames settings: looks, which frames you have, party, raid and click casting.

local ADDON, ns = ...

-- Redraws every frame after the border or fill setting changes. Also places the boxes again, because your pet's place
-- depends on the art. Place.Home runs out of combat only.
local function Redrawn()
	if ns.Frames and ns.Frames.list then ns.Frames.Redraw() end
	if ns.Place and not InCombatLockdown() then ns.Place.Home() end
end
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function RefreshNumbers()
	if ns.Frames and ns.Frames.list then
		for _, frame in ipairs(ns.Frames.list) do
			local plate = ns.Frames.Built(frame)
			if plate and plate.RefreshTexts then plate:RefreshTexts() end
		end
		if ns.Frames.SyncHover then ns.Frames.SyncHover() end
	end
	if ns.Raid and ns.Raid.cells then
		for _, cell in ipairs(ns.Raid.cells) do
			local plate = rawget(cell, "plate")
			if plate and plate.RefreshTexts then plate:RefreshTexts() end
		end
	end
end

-- Re-anchors bar texts after an alignment change. Re-letters after a number size or outline change.
local function Rehang()
	ns.Plate.Reboost()
	if ns.Frames and ns.Frames.list then
		for _, frame in ipairs(ns.Frames.list) do
			local plate = ns.Frames.Built(frame)
			if plate and plate:ArrangeSeen() and plate.RefreshTexts then plate:RefreshTexts() end
		end
		if ns.Frames.SyncHover then ns.Frames.SyncHover() end
	end
	if ns.Raid then ns.Raid.Redraw() end
end

local SINGLE_PIECES = { "shyframes-player", "shyframes-target", "shyframes-targettarget", "shyframes-pet", "shyframes-focus", "shyframes-boss" }

local HOVER_ITEMS = {
	{ value = "exact", text = "Exact current and max" },
	{ value = "exactcur", text = "Exact current" },
	{ value = "exactall", text = "Exact and percent" },
	{ value = "exactmiss", text = "Exact missing" },
	{ value = "both", text = "Compact current and max" },
	{ value = "curpct", text = "Compact and percent" },
	{ value = "percent", text = "Percent" },
	{ value = "off", text = "No change" },
}

local function Percent(v) return math.floor(v * 100 + 0.5) .. "%" end
local function Partied() return T.db.units.party end
local function Counting(suffix)
	local addon = Shy.addons[suffix]
	return addon ~= nil and addon.IsOn ~= nil and addon:IsOn()
end

-- The portrait code is in a separate file (Portrait.lua). These rows are hidden until it's loaded.
local function Portraits() return ns.Portrait ~= nil end
-- Returns a row's display function for a portrait setting: turns "look" into the value it stands for right now.
local function Worn(key)
	return function(v)
		if v ~= "look" then return v end
		return ns.Portrait and ns.Portrait.Look(key) or ns.PORTRAIT_OURS[key]
	end
end
local function Pick(key)
	if ns.Portrait then return ns.Portrait.Pick(key) end
	return Worn(key)(T.db.portrait[key])
end
local function Pictured()
	return Pick("pair") ~= "none" or Pick("small") ~= "none" or Pick("party") ~= "none"
end
local Faces = {
	{ value = "none", text = "None" },
	{ value = "class", text = "Class icon" },
	{ value = "face", text = "2D face" },
	{ value = "head", text = "3D head" },
}
local Styles = {
	{ value = "ours", text = "Set in the frame" },
	{ value = "blizzard", text = "Like the game's" },
}
local Rings = {
	{ value = "look", text = "Your look's" },
	{ value = "accent", text = "Your color" },
	{ value = "class", text = "Class color" },
}
local function Ringed() return Pictured() and Pick("style") == "blizzard" end

local function Bound()
	local count = 0
	for _ in pairs(ns.Clicks.Binds()) do count = count + 1 end
	return count == 0 and "None" or (count .. " bound")
end

local rows = {
	{ key = "size", label = "Size", min = 0.6, max = 1.4, step = 0.02, settle = true, format = Percent, words = "scale big small",
		desc = "How big every frame is." },
	{ note = "At 94% your frame and your target's are as wide as your action bars.", shown = function() return Shy.Console.Present() end },
	-- Until you pick, the theme picks a size to suit its letters, and that shows.
	-- Any other pick is yours in every theme.
	{ key = "nameSize", piece = { "shyframes-player", "shyframes-target", "shyframes-targettarget", "shyframes-pet", "shyframes-focus", "shyframes-boss", "shyframes-party" }, label = "Name size", words = "names text font big bigger larger readable see read pet small",
		shows = function(v) if v == "theme" then return Shy.Theme.NameBoost() end return v end,
		items = {
			{ value = -1, text = "Small" }, { value = 0, text = "Normal" },
			{ value = 1, text = "Large" }, { value = 2, text = "Larger" }, { value = 3, text = "Largest" },
		},
		apply = function()
			ns.Plate.Reboost()
			if ns.Frames and ns.Frames.list then
				for _, frame in ipairs(ns.Frames.list) do
					local plate = ns.Frames.Built(frame)
					if plate then plate:Arrange() end
				end
			end
			if ns.Raid then ns.Raid.Redraw() end
		end,
		desc = "How big names are on your frames, your pet's too." },
	-- The HUD's idle fade fades your frame too, so this row hides while that's on.
	{ key = "fade", piece = "shyframes-player", label = "Fade out of combat", words = "hide transparent",
		shown = function() return not ns.Fader.Yields() end,
		apply = function() ns.Fader.Apply() end,
		desc = "Out of a fight your frame fades away once you have no target and you're back to full. Point at it and it comes back." },
	{ key = "height", label = "Frame height", words = "tall taller stock default size portrait",
		items = { { value = "compact", text = "Compact" }, { value = "game", text = "Like the game's" } },
		desc = "How tall your frame and your target's are. Your layout makes room either way." },
	-- Tracking the marks is the other addon's switch. These rows say where they show.
	{ key = "doom", label = "DoT marks", needs = "Dots", words = "dots damage over time kill dead",
		shown = function() return Counting("Dots") end,
		apply = function() if ns.Doom then ns.Doom() end end,
		desc = "Your DoT marks show on an enemy's health bar on these frames too. You turn tracking them on or off under Dots." },
	{ key = "mend", label = "HoT marks", words = "hots heal over time healing to come",
		shown = function() return Shy.Heals.IsOn() end,
		apply = function() if ns.Mend then ns.Mend() end end,
		desc = "Your HoT marks show on a friend's health bar on these frames too. You turn tracking them on or off under Hots." },
	Shy.Settings.Layout("Move and size your frames."),

	{ section = "Bar numbers" },
	{ key = "healthText", piece = SINGLE_PIECES, label = "Health text", words = "health numbers percent current max missing deficit",
		apply = RefreshNumbers,
		items = {
			{ value = "percent", text = "Percent" }, { value = "current", text = "Current" },
			{ value = "both", text = "Current and max" }, { value = "curpct", text = "Current and percent" },
			{ value = "bothpct", text = "Current, max and percent" }, { value = "missing", text = "Missing" },
			{ value = "smart", text = "Smart" }, { value = "full", text = "Everything" }, { value = "none", text = "None" },
		},
		desc = "What health bars say at rest. Smart shows your health, a friend's missing and an enemy's percent." },
	{ key = "hurtOnly", label = "Health when hurt", sub = true, words = "health text numbers full hide",
		enabled = function() return T.db.healthText ~= "none" end, apply = RefreshNumbers,
		desc = "Health numbers stay hidden at full health until someone takes damage or you point at the bar." },
	{ key = "healthHover", label = "Health on hover", words = "mouseover hover exact health numbers current max",
		items = HOVER_ITEMS, apply = RefreshNumbers,
		desc = "What pointing at a health bar reveals, even when numbers are hidden at rest." },
	{ key = "powerText", piece = SINGLE_PIECES, label = "Resource text", words = "mana rage energy focus power numbers percent current max",
		apply = RefreshNumbers,
		items = {
			{ value = "percent", text = "Percent" }, { value = "current", text = "Current" },
			{ value = "both", text = "Current and max" }, { value = "curpct", text = "Current and percent" },
			{ value = "bothpct", text = "Current, max and percent" }, { value = "missing", text = "Missing" },
			{ value = "smart", text = "Smart" }, { value = "none", text = "None" },
		},
		desc = "What mana, rage, energy and focus bars say at rest. Smart uses percent for mana and points for the rest." },
	{ key = "powerIdle", label = "Hide resting resource", sub = true, words = "mana rage energy full empty hide rest",
		enabled = function() return T.db.powerText ~= "none" end, apply = RefreshNumbers,
		desc = "Hides full mana or energy and empty rage until it moves or you point at the bar." },
	{ key = "powerHover", label = "Resource on hover", words = "mouseover hover exact mana rage energy focus power",
		items = HOVER_ITEMS, apply = RefreshNumbers,
		desc = "What pointing at a mana, rage, energy or focus bar reveals." },
	{ key = "druidText", piece = "shyframes-player", label = "Druid mana text", words = "druid bear cat shapeshift mana form",
		shown = function() return UnitClassBase("player") == "DRUID" end, apply = RefreshNumbers,
		items = {
			{ value = "percent", text = "Percent" }, { value = "current", text = "Current" },
			{ value = "both", text = "Current and max" }, { value = "plain", text = "Exact" }, { value = "none", text = "None" },
		},
		desc = "How your mana reads while shapeshifted. Pointing at your mana bar still reveals the hover format." },
	{ key = "hoverScope", label = "Hover reveals", words = "mouseover hover bar both whole frame",
		enabled = function() return T.db.healthHover ~= "off" or T.db.powerHover ~= "off" or T.db.cell.hover ~= "off" end,
		apply = RefreshNumbers,
		items = {
			{ value = "bar", text = "Hovered bar" },
			{ value = "frame", text = "Both bars" },
		},
		desc = "Hovered bar reveals only the bar under your cursor. Both bars reveals the whole frame at once." },
	{ key = "numberStyle", label = "Number format", words = "abbreviate short compact exact commas k m",
		apply = RefreshNumbers,
		items = {
			{ value = "short", text = "Compact (32.0k)" },
			{ value = "veryshort", text = "Minimal (32k)" },
			{ value = "exact", text = "Commas (32,000)" },
			{ value = "plain", text = "Plain (32000)" },
		},
		desc = "How numbers are written at rest. Exact hover choices always show every digit." },
	{ key = "decimals", label = "Percent decimals", words = "precision decimal tenths execute whole round",
		apply = RefreshNumbers,
		items = {
			{ value = 0, text = "Whole (78%)" },
			{ value = "low", text = "Under 10% (4.2%)" },
			{ value = 1, text = "One decimal (78.1%)" },
		},
		desc = "Under 10% keeps percentages whole until a fight comes down to the last few percent." },
	{ key = "separator", label = "Number divider", words = "slash bar parentheses brackets compact separator",
		apply = RefreshNumbers,
		items = {
			{ value = "slash", text = "Slash and bar" },
			{ value = "parens", text = "Parentheses" },
			{ value = "compact", text = "Tight" },
		},
		desc = "How current, max and percent are joined when a bar shows more than one number." },
	{ key = "barAlign", piece = SINGLE_PIECES, label = "Number position", words = "align left center right split mirror portrait",
		apply = Rehang,
		items = {
			{ value = "look", text = "Your look's" },
			{ value = "right", text = "Right" },
			{ value = "center", text = "Center" },
			{ value = "left", text = "Left" },
			{ value = "outer", text = "Away from portrait" },
			{ value = "inner", text = "Near portrait" },
			{ value = "split", text = "Split ends" },
		},
		desc = "Where numbers sit on your bars. Split ends puts percent at one end and values at the other." },
	{ key = "numberSize", piece = SINGLE_PIECES, label = "Number size", min = -2, max = 4, step = 1, settle = true, widest = 0,
		words = "font size bigger smaller text digits",
		format = function(v) return v == 0 and "Normal" or (v > 0 and "+" .. v or tostring(v)) end,
		apply = Rehang,
		desc = "How big the numbers on health and resource bars are." },
	{ key = "numberOutline", label = "Number outline", words = "outline shadow thick bold crisp text",
		apply = Rehang,
		items = {
			{ value = "outline", text = "Crisp outline" },
			{ value = "shadow", text = "Soft shadow" },
			{ value = "thick", text = "Bold outline" },
		},
		desc = "How bar numbers are outlined so they stay readable over bright fills." },
	{ key = "healthInk", label = "Health number color", words = "color tint white gradient class low",
		apply = RefreshNumbers,
		items = {
			{ value = "warm", text = "Warm when low" },
			{ value = "clean", text = "Crisp white" },
			{ value = "gradient", text = "By health left" },
			{ value = "class", text = "Class or standing" },
		},
		desc = "How health numbers are colored as life drops." },
	{ key = "powerInk", label = "Resource number color", words = "color tint mana rage energy white steps",
		apply = RefreshNumbers,
		items = {
			{ value = "match", text = "Crisp white" },
			{ value = "power", text = "Resource type" },
			{ value = "gradient", text = "By resource left" },
			{ value = "steps", text = "Classic steps" },
		},
		desc = "How mana, rage, energy and focus numbers are colored." },

	{ section = "Frames" },
	{ key = "units.player", label = "Player", desc = "Your own health and power." },
	{ key = "rest", label = "Resting zzz", sub = true, words = "rested xp inn city sleep logout",
		enabled = function() return T.db.units.player end,
		apply = function() if ns.Rest then ns.Rest.Update() end end,
		desc = "A zzz floats over your frame in an inn or a city. Log out there and you build rested XP." },
	-- Your pet's frame glows for its attack and its threat, so the switch works with either frame on.
	{ key = "glow", label = "Rest and fight glow", sub = true, words = "status glow resting attacking combat gold red pulse pet threat aggro",
		enabled = function() return T.db.units.player or T.db.units.pet end,
		apply = function() if ns.Glow then ns.Glow.All() end end,
		desc = "Your frame glows gold while you rest and red while you attack. Your pet's is green while it tanks, or red if your group has a tank." },
	{ key = "units.target", label = "Target", words = "combo points",
		desc = "Whoever you have targeted, with your combo points along the top." },
	{ key = "units.targettarget", label = "Target's target", words = "tot", desc = "Who your target is targeting, in a smaller frame beside it." },
	{ key = "units.pet", label = "Pet", desc = "Your pet, in a small frame beside yours." },
	{ key = "mood", label = "Pet mood", sub = true, words = "happiness happy content unhappy feed diet loyalty hunter",
		shown = function() return UnitClassBase("player") == "HUNTER" end,
		enabled = function() return T.db.units.pet end,
		apply = function() if ns.Mood then ns.Mood.Update() end end,
		desc = "Your pet's mood shows before its name. Its ring turns gold when it's content, red when it's unhappy." },
	-- They stand where the game's player frame had them, so they need ours in its place.
	{ key = "hawks", label = "Hawks", piece = "shyframes-pet", words = "hunter hawk summon pet life health time timer",
		shown = function() return UnitClassBase("player") == "HUNTER" end,
		enabled = function() return T.db.units.player and T.db.hideBlizzard end,
		apply = function() if ns.Totems then ns.Totems.Apply() end end,
		desc = "Shows your hawks beside your pet's frame, with their health and time left." },
	{ key = "totems", label = "Totems", piece = "shyframes-player", words = "shaman totem time timer earth fire water air",
		shown = function() return UnitClassBase("player") == "SHAMAN" end,
		enabled = function() return T.db.units.player and T.db.hideBlizzard end,
		apply = function() if ns.Totems then ns.Totems.Apply() end end,
		desc = "Shows your totems beside your frame, with their time left." },
	{ key = "units.focus", label = "Focus", desc = "Your focus, in a small frame beside yours." },
	{ key = "units.boss", label = "Boss frames", piece = "shyframes-boss", words = "bosses raid dungeon encounter cast bar interrupt",
		desc = "Each boss you fight gets a frame like your target's. What they cast shows under it." },
	-- Each part uses Forever's art or ours, where your frames sit in the game's places. Until you pick, it follows your
	-- theme ("look": Forever's with a Native one). The row's way back returns to that.
	{ key = "border", label = "Border", words = "frame art game blizzard native theme forever shyui", apply = Redrawn,
		dropdown = true, shows = function(v) return Shy.UI.StylePart("frames", "border", v) end,
		items = {
			{ value = "game", text = "Forever" },
			{ value = "theme", text = "ShyUI" },
			{ value = "none", text = "None" },
		},
		desc = "The border around your frame, your target's and your pet's." },
	{ key = "fill", label = "Bars", words = "fill texture game blizzard native hatch theme forever shyui", apply = Redrawn,
		dropdown = true, shows = function(v) return Shy.UI.StylePart("frames", "fill", v) end,
		items = {
			{ value = "game", text = "Forever" },
			{ value = "theme", text = "ShyUI" },
		},
		desc = "How their health and power bars are filled." },
	{ key = "hideBlizzard", label = "Hide default frames", words = "blizzard unit",
		desc = "Hides the game's frame for each one you switch on here. The cast bar stays, and raid frames have a separate switch." },

	{ section = "Portrait", shown = Portraits },
	-- Until you pick, each follows your theme's frames. The row's way back returns to that.
	{ key = "portrait.pair", label = "You and your target", items = Faces, words = "face head 3d class icon picture player",
		shown = Portraits, shows = Worn("pair"),
		desc = "A picture at the end of your frame, and at the far end of your target's and each boss's." },
	{ key = "portrait.small", label = "Small frames", items = Faces, words = "face head 3d class icon picture pet focus tot target's target",
		shown = Portraits, shows = Worn("small"),
		desc = "A picture on your pet, your focus and your target's target." },
	{ key = "portrait.party", label = "Party", items = Faces, words = "face head 3d class icon picture group",
		shown = Portraits, shows = Worn("party"),
		desc = "A picture at the end of each party member's frame. The healing grid has none." },
	{ key = "portrait.style", label = "Style", items = Styles, words = "portrait round circle ring square game blizzard",
		shown = Portraits, enabled = Pictured, shows = Worn("style"),
		desc = "Pick Like the game's to put each picture in a round ring at the very end of its frame." },
	{ key = "portrait.ring", label = "Ring", items = Rings, sub = true, words = "portrait round circle color",
		shown = Portraits, enabled = Ringed,
		desc = "The ring from your theme, or a plain one in your color or a player's class color." },
	{ key = "portrait.level", label = "Level circle", sub = true, words = "portrait level number ring",
		shown = Portraits, enabled = function() return Ringed() and Pick("pair") ~= "none" end,
		desc = "Your level and your target's sit in a small ring on the picture." },
	{ key = "control", label = "Crowd control", words = "sheep polymorph fear stun cc loss of control",
		shown = Portraits, enabled = Pictured,
		desc = "When someone's sheeped, feared or stunned, their picture shows what's holding them and for how long." },

	{ section = "Party" },
	{ key = "units.party", label = "Party frames", words = "group range aggro",
		desc = "Your party, where your layout has room for it. Someone out of range fades, and aggro turns their edge red." },
	-- First row of the party panel: what the handles and the panel's Width and Height don't change.
	{ key = "partyShape", piece = "shyframes-party", label = "Shape", enabled = Partied,
		words = "row column grid horizontal vertical layout direction stack square",
		items = {
			{ value = "console", text = "Auto" },
			{ value = "row", text = "Row" },
			{ value = "column", text = "Column" },
			{ value = "grid", text = "Grid" },
		},
		desc = "How your party lines up. Auto fits the space your layout gives it." },
	{ key = "partyYou", piece = "shyframes-party", label = "You in the party", enabled = Partied,
		words = "self me own frame player heal myself click",
		items = {
			{ value = "grid", text = "In the healing grid" },
			{ value = "on", text = "Always" },
			{ value = "off", text = "Never" },
		},
		desc = "Your frame goes first in your party, so you can click it to heal yourself." },
	{ key = "units.partypet", piece = "shyframes-party", label = "Party pets", sub = true, enabled = Partied,
		desc = "Each pet gets a green bar at the end of its owner's health. Click it to target the pet." },
	{ key = "grid", piece = "shyframes-party", label = "Healing grid", enabled = Partied, words = "healer raid cells",
		items = {
			{ value = "auto", text = "While you're the healer" },
			{ value = "on", text = "Always" },
			{ value = "off", text = "Never" },
		},
		desc = "Your party in a small grid, tanks first. You count as the healer by your group role or a healing layout." },
	{ note = "In the grid your own heals show along the bottom of each frame, and a debuff you can remove lights the whole frame.",
		needs = "Buffs" },
	{ id = "testParty", label = "Test party", button = "Show / hide", enabled = Partied, words = "sample preview",
		says = function() return T:Testing() and "On" or "Off" end,
		run = function() T:Test() end,
		desc = "Fills the empty party seats with samples, so you can set them up without a group. Edit Mode shows them too." },
	{ note = "Party frames hide while you're in a raid." },
}
local function Add(row) rows[#rows + 1] = row end
if Shy.Settings.Shows then
	Shy.Settings.Shows(rows, "shyframes-party", "Your party", { enabled = Partied, words = "party group frames" })
end

for _, row in ipairs({
	-- Party frames, grid cells and raid cells show health one way, so one choice covers them all.
	{ section = "Grid and raid cells" },
	{ key = "cell.text", piece = { "shyframes-party", "shyframes-raid" }, label = "Health numbers", words = "health text missing deficit percent current raid grid cell", apply = RefreshNumbers,
		items = { { value = "missing", text = "What's missing" }, { value = "percent", text = "Percent" }, { value = "current", text = "Current" }, { value = "none", text = "None" } },
		desc = "What a party or raid member's frame says about health. Dead, ghost and offline always show." },
	{ key = "cell.hover", piece = { "shyframes-party", "shyframes-raid" }, label = "Cell hover", words = "mouseover hover exact party raid grid cell health", apply = RefreshNumbers,
		items = { { value = "exact", text = "Exact" }, { value = "both", text = "Compact" }, { value = "percent", text = "Percent" }, { value = "off", text = "No change" } },
		desc = "What pointing at a party or raid member's health bar reveals." },
	{ key = "cell.power", piece = "shyframes-raid", label = "Power bars", words = "mana rage energy healer raid grid cell", apply = Redrawn,
		items = { { value = "auto", text = "Healers only" }, { value = "all", text = "Everyone" }, { value = "none", text = "No one" } },
		desc = "Whose mana, rage or energy shows as a thin line under their health in the grid and your raid." },
	{ key = "cell.fill", label = "Health color", words = "class color dark missing deficit raid grid cell", apply = Redrawn,
		items = { { value = "class", text = "Class color" }, { value = "dark", text = "Dark until hurt" } },
		desc = "Dark until hurt keeps full health dark, so the health someone is missing lights up in their class color." },
}) do
	Add(row)
end

-- The raid code is in a separate file (Raid.lua). These rows are left out if it isn't loaded.
local Raid = ns.Raid
if Raid then
	local RAID = ns.Layout.RAID
	local function Ours() return Raid.On() end
	local function Side(index)
		return {
			get = function() return (select(index, Raid.Cell())) end,
			set = function(v)
				local w, h = Raid.Cell()
				if index == 1 then w = v else h = v end
				Raid.SetCell(w, h)
			end,
			default = function() return (select(index, Raid.Planned())) end,
		}
	end
	local wide, tall = Side(1), Side(2)
	local sizes = { { value = 0, text = "Off" } }
	for _, size in ipairs(Raid.SIZES) do sizes[#sizes + 1] = { value = size, text = tostring(size) } end
	Add({ section = "Raid" })
	Add({ key = "raid.on", label = "Raid frames", words = "raid group cells 40 forty healer grid",
		preset = { all = "ours", default = "game" },
		items = { { value = "game", text = "The game's" }, { value = "ours", text = "Ours" } },
		desc = function()
			local dock = Shy.addons.Dock
			if not Ours() and dock and dock.GameRaidFits and not dock:GameRaidFits() then
				return "The game's frames can cover your chat in a raid of 40. Ours fit this screen."
			end
			return "Ours sit where the game's raid frames were and match your theme. The game's hide while ours are on."
		end })
	Add({ id = "arrangement", label = "Arrangements", button = "Pick", shown = Ours,
		words = "preset ready made healer tank damage compact layout",
		says = function()
			local _, picked = Raid.Arranged()
			return picked and picked.title or "Your own"
		end,
		run = function() Raid.Pick() end,
		desc = "Ready-made raids for healing, tanking and damage, each with a preview. Pick one, then change what you like." })
	Add({ key = "raid.order", piece = "shyframes-raid", label = "Order", shown = Ours, words = "sort group role class tanks first healers",
		items = { { value = "group", text = "By group" }, { value = "role", text = "Tanks first" }, { value = "class", text = "By class" } },
		desc = "By group gives you one line per group. Tanks first goes tanks, healers, then everyone else." })
	Add({ key = "raid.shape", piece = "shyframes-raid", label = "Shape", shown = Ours, words = "rows columns horizontal vertical grow direction",
		items = { { value = "auto", text = "Auto" }, { value = "columns", text = "Columns" }, { value = "rows", text = "Rows" } },
		desc = "Columns stack each group down, and rows run each one across. Auto fits the space your layout gives it." })
	Add({ key = "raid.line", piece = "shyframes-raid", label = "Per line", min = 2, max = 10, step = 1, settle = true, sub = true, shown = Ours,
		enabled = function() return T.db.raid.order ~= "group" end, words = "across wide per row column how many",
		desc = "How many frames go in each line when your raid is sorted tanks first or by class." })
	Add({ id = "raid.width", label = "Cell width", min = RAID.least[1], max = RAID.most[1], step = 1, settle = true, shown = Ours,
		get = wide.get, set = wide.set, default = wide.default, words = "size wide wider narrow raid",
		desc = "The widest each raid member's frame gets. A full raid may get narrower ones, so it stays clear of the rest." })
	Add({ id = "raid.height", label = "Cell height", min = RAID.least[2], max = RAID.most[2], step = 1, settle = true, shown = Ours,
		get = tall.get, set = tall.set, default = tall.default, words = "size tall taller short raid",
		desc = "The tallest each raid member's frame gets. A full raid may get shorter ones." })
	Add({ key = "raid.pets", piece = "shyframes-raid", label = "Raid pets", shown = Ours, words = "hunter warlock pet",
		desc = "Pets show in a line of small frames under the raid." })
	Add({ id = "raid.test", label = "Test raid", items = sizes, shown = Ours, words = "sample preview 5 10 20 25 40",
		get = function() return Raid.Testing() end,
		set = function(v) Raid.Test(v) end,
		default = 0,
		desc = "Fills the raid with that many samples, so you can set it up without one. Edit Mode shows twenty." })
	Add({ note = "A debuff you can remove lights the whole cell, and your own heals show along its bottom.", needs = "Buffs", shown = Ours })
	if Shy.Settings.Shows then
		Shy.Settings.Shows(rows, "shyframes-raid", "Your raid", { shown = Ours, words = "raid frames cells" })
	end
end

for _, row in ipairs({
	{ section = "Click casting" },
	{ id = "clicks", label = "Clicks and keys", button = "Set up", words = "bind mouse heal spell spellbook",
		says = Bound,
		run = function() ns.Clicks.Open() end,
		-- The secure spellbook button opens the book only while it's shut. Then it shows the click casting tab.
		secure = function() return ns.Clicks.Paged() and "spellbook" or nil end, open = true,
		desc = function()
			if ns.Clicks.Paged() then return "Opens your spellbook at its click casting page. Pick a spell there, then give it a click or a key." end
			return "Opens the list of what your clicks and keys cast. Binding a spell needs the restyled spellbook, under Skin."
		end },
	{ key = "press", label = "Cast on press", words = "mouse down release",
		apply = function() ns.Clicks.Apply() end,
		desc ="A bound click casts as the button goes down, not when you let go. A menu click still waits." },

	{ note = "Left-click a frame to target it, right-click for its menu. If you change these in a fight, they kick in after it." },
}) do
	Add(row)
end

T:Settings(rows)
