-- Verdicts in item tooltips (a section, Shy.Tips: the game's and a clicked link's, not the comparison tooltips): a
-- row for each of your specs, read at a glance (its icon, its name, the bags' mark, "Upgrade  +6%"); with more detail
-- asked for, what it changes under each. Last, dim, only what changes how to take it. What each stat is worth is
-- ShyTip's comparison's, shown with Shift or with every stat asked for.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local function Add(tip, text, color)
	tip:AddLine(text, color[1], color[2], color[3], true)
end

-- What a section said is kept while ShyGear's stamp holds (T:Stamp: your gear, stats, talents, level, settings).
-- An item with no verdict yet (the game still loading it) is asked again at each SHY_GEAR instead.
local told = 0         -- SHY_GEAR heard
local undecided = {}   -- link -> true: no verdict when its section was made
local unsure = 0
local MOST = 200       -- undecided links kept before all are let go

-- The item's own link: two rolls of one item ("of the Bear") weigh apart.
local function Link(about)
	local link = about.link
	if not link and type(about.guid) == "string" then link = C_Item.GetItemLinkByGUID(about.guid) end
	if type(link) ~= "string" or issecretvalue(link) then return nil end
	return link
end

local function Undecided(link, on)
	if not on then
		undecided[link] = nil
		return
	end
	if undecided[link] then return end
	unsure = unsure + 1
	if unsure > MOST then
		wipe(undecided)
		unsure = 1
	end
	undecided[link] = true
end

local function Stamp(about)
	local link = Link(about)
	if link and undecided[link] then return -1 - told end
	local compares = Shy.Tip ~= nil and Shy.Tip.Compares ~= nil and Shy.Tip.Compares() and 1 or 0
	local detail = T.db.detail == "stats" and 2 or T.db.detail == "changes" and 1 or 0
	return ((T:Stamp() * 3 + detail) * 2 + (T.db.worse and 1 or 0)) * 2 + compares
end

-- A row for each of your specs (dual spec), the one you're in first and lit: a swap of specs swaps them. Each leads
-- with its talent tree's icon and its name; at its right the bags' own mark and what the item is to it:
--   [Arms]        Arms           ^ Upgrade  +6%
--   [Protection]  Protection    ^^ Big upgrade  +9%
-- Shown once the item is better for either; worse or the same only with that setting on.
local BIG = 5          -- a gain this many percent or more is a big upgrade
local PIN = "|T" .. "Interface\\AddOns\\ShyCore\\Media\\SlotPin%s:14:14|t "
local MARK = { upgrade = PIN:format("Upgrade"), later = PIN:format("Later"), spec = PIN:format("Spec") }

local function Better(v) return v ~= nil and (v.kind == "upgrade" or v.kind == "later") end

-- What it is to one spec, as the row's right says it, and that side's color.
local function Says(v, other)
	local C = UI.colors
	local figure = (v.kind == "upgrade" or v.kind == "later" or v.kind == "worse") and ns.Overall(v) or ""
	if figure ~= "" then figure = "  " .. figure end
	if v.kind == "upgrade" then
		local word = v.score >= BIG and "Big upgrade" or "Upgrade"
		return (other and MARK.spec or MARK.upgrade) .. word .. figure, C.good
	elseif v.kind == "later" then
		return MARK.later .. ("Upgrade at %d"):format(v.later) .. figure, C.alert
	elseif v.kind == "worse" then
		return "Worse" .. figure, C.dim
	elseif v.kind == "cant" then
		return "Not for it", C.dim
	end
	return "About the same", C.dim
end

-- A spec's row, and under it with more detail asked for, what it changes for that spec ("+4% damage, -2%
-- survival", what an upgrade takes away in red). With every stat asked for, ShyTip's comparison says each stat.
local function SpecRow(tip, v, name, icon, other, lit)
	local C = UI.colors
	local right, color = Says(v, other)
	tip:Row({ icon = icon, text = name or "Your gear", right = right, rightColor = color, lit = lit or nil,
		quiet = other or nil, color = other and C.dim or nil })
	if T.db.detail == "verdict" or v.kind == "cant" or v.kind == "same" then return end
	local compared = T.db.detail == "stats" and v.over ~= nil and Shy.Tip ~= nil and Shy.Tip.Compares ~= nil
		and Shy.Tip.Compares()
	if compared then return end
	local words = ns.Words(v, Better(v) and C.bad or nil)
	if words ~= "" then tip:Row({ text = words, indent = 1, quiet = true, color = C.dim }) end
end

-- Under the rows, dim, only what changes how to take it: the slot was empty, lighter armor, effects not counted.
local notesBuf = {}

local function Notes(v, tip)
	if not Better(v) then return end
	local C = UI.colors
	local n = 0
	if not v.over then n = n + 1; notesBuf[n] = "Fills an empty slot." end
	local light, own = ns.Stopgap(v)
	if light and own then n = n + 1; notesBuf[n] = ("%s is a stopgap until you find %s."):format(light, own) end
	if v.extra then n = n + 1; notesBuf[n] = "Its effects aren't counted." end
	if n > 0 then Add(tip, table.concat(notesBuf, " ", 1, n), C.dim) end
end

local function OnItem(about, tip)
	local link = about.link
	if type(link) ~= "string" or issecretvalue(link) or C_Item.IsEquippedItem(link) then return end
	local v = ns.Judge(link)
	local other = ns.OtherSpec()
	local w = other and ns.Judge(link, other.target)
	-- (Asked again once the game has given what either still waits on.)
	Undecided(link, v == nil or (other ~= nil and w == nil))
	if not v then return end
	if other and not w then other = nil end
	if not (Better(v) or Better(w) or T.db.worse) then return end
	if v.kind == "cant" and not Better(w) then return end
	local name, icon = ns.WeighedFor()
	SpecRow(tip, v, name, icon, false, other ~= nil)
	if other and (w.kind ~= "cant" or Better(v)) then SpecRow(tip, w, other.name, other.icon, true, false) end
	Notes(Better(v) and v or w, tip)
end

function ns.SetupTooltip()
	-- (Worse gear's line and the card's own comparison are in the stamp too.)
	Shy.Tips.Add({ id = "is it better", order = 10, on = function() return T.db.tooltip == true end,
		stamp = Stamp, per = Link, build = OnItem })
	Shy:On("SHY_GEAR", function() told = told + 1 end)
end
