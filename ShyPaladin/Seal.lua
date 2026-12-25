-- The seal in place, and its color on ShyDock's swing bar. This is ShyPaladin's one swing bar module. It passes the
-- bar on to Twist.lua, which adds the light.
-- In combat an addon can't read auras at all, so the game shows the color. The bar holds an aura container with one
-- group per kind of seal. Each group's one frame is a hatch in that seal's color over the fill. The game hides it
-- when the seal goes, so a cancelled seal loses its color at once, even in combat.
-- Which seal is up is also tracked for Twist.lua and the report. It's read from the auras where
-- C_Secrets.ShouldSpellAuraBeSecret allows, and from your casts while they're secret.
-- Judgement doesn't spend a seal on this client.

local ADDON, ns = ...
local T = ns.T
local Skin = Shy.Skin

local S = {}
ns.Seal = S

local SEAL_TIME = 30          -- seconds, the same for every rank

-- Fixed for every player and every theme. Different from the bar's white, red and gold, and from the steel and mana
-- blue it has with a stone or oil.
S.COLORS = {
	righteousness = { 1.00, 0.95, 0.35 },
	command       = { 1.00, 0.58, 0.22 },
	crusader      = { 0.45, 0.95, 0.85 },
	fury          = { 1.00, 0.32, 0.62 },
	justice       = { 0.70, 0.50, 1.00 },
	light         = { 0.55, 0.95, 0.45 },
	wisdom        = { 0.30, 0.68, 1.00 },
	martyrdom     = { 0.64, 0.38, 0.50 },
}
local OTHER = { 0.85, 0.80, 0.95 }   -- a seal the table doesn't know

S.kind, S.ends = nil, nil   -- the seal in place, and when it runs out (GetTime)
S.groups = {}               -- per kind of seal: { kind, ids = { [spell] = true }, color, make }
local up = false
local watchers = {}
local run = 0               -- counts expiry timers. Only the latest counts.
local swing                 -- the swing bar's handle, once joined
local attached = false      -- the main-hand bar exists
local over                  -- the handle's frame over the fill
local events

function S.Color(kind)
	return S.COLORS[kind] or OTHER
end

-- fn(kind, was) runs when the seal changes. kind is nil when it ran out. was is the seal a cast replaced while it
-- still ran, or nil.
function S.Watch(fn)
	watchers[#watchers + 1] = fn
end

-- The frame itself is a point in the container's layout. Its hatch covers the whole fill.
local function Maker(group)
	return function(button)
		-- The game's button. Don't set scripts on it, and don't call it while auras are secret.
		Shy.Scriptless(button)
		local tex = button:CreateTexture(nil, "ARTWORK")
		Skin.Hatch(tex)
		tex:SetAllPoints(over)
		tex:SetVertexColor(group.color[1], group.color[2], group.color[3])
		return tex
	end
end

local function Build()
	local byKind = {}
	for spell, kind in pairs(ns.seals) do
		local group = byKind[kind]
		if not group then
			group = { kind = kind, ids = {}, color = S.Color(kind) }
			byKind[kind] = group
			S.groups[#S.groups + 1] = group
		end
		group.ids[spell] = true
	end
	table.sort(S.groups, function(a, b) return a.kind < b.kind end)
	local c = CreateFrame("AuraContainer", nil, over, "CustomAuraContainerTemplate")
	c:SetPoint("LEFT")
	c:SetFlowLayoutAnchorPoint("LEFT")
	c:SetEnabled(false)
	c:Hide()
	for _, group in ipairs(S.groups) do
		group.make = Maker(group)
		c:AddAuraGroup("seal-" .. group.kind, "HELPFUL", {
			maxFrameCount = 1, initializeFrame = group.make, candidateFilters = { includeSpellIDs = group.ids },
			sortMethod = AuraContainerSortMethod.Default, layout = { elementWidth = 1, elementHeight = 1 },
		})
	end
	S.container = c
end

local function Show()
	local c = S.container
	if not c then return end
	if up and T.db.color then
		c:SetUnit("player")
		c:SetEnabled(true)
		c:Show()
	else
		c:SetEnabled(false)
		c:Hide()
	end
end

-- The container needs both the bar and the handle. Whichever comes second builds it.
local function Ready()
	if over or not (attached and swing) then return end
	over = swing.Overlay()
	Build()
	Show()
end

local Set

local function Expire(this)
	if run == this and S.kind then Set(nil, nil) end
end

function Set(kind, ends, was)
	local changed, retimed = kind ~= S.kind, ends ~= S.ends
	S.kind, S.ends = kind, ends
	if retimed then
		run = run + 1
		if ends then
			local this = run
			-- An end already past (an aura read as you log in) expires on the next frame.
			C_Timer.After(math.max(0, ends - GetTime() + 0.05), function() Expire(this) end)
		end
	end
	if not changed then return end
	for _, fn in ipairs(watchers) do xpcall(fn, geterrorhandler(), kind, was) end
end

-- GetPlayerAuraBySpellID returns nil for a secret aura too. So "no seal" counts only when no seal is secret now.
local function Read()
	local kind, ends, sure = nil, nil, true
	for spell, k in pairs(ns.seals) do
		if C_Secrets.ShouldSpellAuraBeSecret(spell) then
			sure = false
		else
			local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
			if issecretvalue(aura) or aura then
				kind = k
				local at = not issecretvalue(aura) and aura.expirationTime
				if at and not issecretvalue(at) and at > 0 then
					ends = at
				else
					ends = k == S.kind and S.ends or GetTime() + SEAL_TIME
				end
				break
			end
		end
	end
	if kind then
		Set(kind, ends)
	elseif sure then
		Set(nil, nil)
	end
end

local function Cast(spell)
	local kind = ns.seals[spell]
	if not kind then return end
	local now = GetTime()
	local was = S.kind ~= kind and S.ends and S.ends > now and S.kind or nil
	Set(kind, now + SEAL_TIME, was)
end

local function OnEvent(_, event, a, b, c)
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if not issecretvalue(c) then Cast(c) end
	else
		Read()
	end
end

local WATCHED = { "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }

local function Follow(now)
	if now then
		events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		events:RegisterUnitEvent("UNIT_AURA", "player")
		for _, event in ipairs(WATCHED) do events:RegisterEvent(event) end
		Read()
	else
		events:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		events:UnregisterEvent("UNIT_AURA")
		for _, event in ipairs(WATCHED) do events:UnregisterEvent(event) end
		Set(nil, nil)
	end
end

-- For ShyDock's swing bar. The fields are explained in ShyDock's Swing.lua.
local module = {}

function module.Attach(bar)
	attached = true
	ns.Twist.Attach(bar)
	Ready()
end

function module.Shown(shown)
	up = shown and true or false
	ns.Twist.Shown(up)
	Follow(up)
	Show()
end

function S.Apply()
	Show()
end

-- For the copy box.
function S.Report()
	return ("Swing bar: %s  seal: %s (%s s left)  colors the bar: %s (%s)  auras secret now: %s"):format(
		swing and (up and "showing" or "hidden") or "none (ShyDock)", tostring(S.kind),
		S.ends and ("%.0f"):format(S.ends - GetTime()) or "-", tostring(T.db.color),
		S.container and (S.container:IsShown() and "container up" or "container down") or "no container",
		tostring(C_Secrets.ShouldAurasBeSecret()))
end

function S.Start()
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", OnEvent)
end

-- Joins the swing bar after login, or as soon as ShyDock is turned on.
T:With("ShyDock", nil, function()
	if not ns.isPaladin then return end
	swing = Shy.Console.AddSwingModule(module)
	Ready()
end)
