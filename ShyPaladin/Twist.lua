-- Seal twisting on ShyDock's swing bar, with Unsealed Wrath. Each main-hand swing stores the seal in place as an
-- Echo for a while, if the talent echoes it. The first swing under another seal, or none, spends it.
-- While the next swing would spend one, a light breathes at the main-hand bar's right end. The swing that spends
-- it flashes the bar and plays the sound in T.db.twist.
-- The seal in place comes from Seal.lua (S.Watch). Echo auras are read where the game allows, and tracked from
-- your swings where it doesn't.

local ADDON, ns = ...
local T = ns.T
local Theme = Shy.Theme

local TW = {}
ns.Twist = TW

-- Shy.Alerts sound keys, worded for this choice.
TW.SOUNDS = {
	{ key = "ding", text = "Light and a ding" },
	{ key = "chime", text = "Light and a chime" },
	{ key = "bell", text = "Light and a bell" },
}
local PIP_W = 10              -- the light's width at the bar's end
local BREATH = 0.9            -- seconds for the light to swell or fade
local FLASH, FLASH_TIME = 0.9, 0.35

local MAIN = Enum.PlayerSwingType.MainHand
local ECHOED = {}             -- kind -> true for the seals Unsealed Wrath echoes
for kind in pairs(ns.twist.echoes) do ECHOED[kind] = true end

local stored, ends            -- the kind your swings stored, and when it runs out (GetTime)
local echo                    -- the kind the next swing spends, set while another seal is in place
local asked = 0               -- the last expiry timer. An older one finds itself stale.
local up = false
local on = false              -- talent known, setting on and the row showing
local pip, breath, lands, flash, events

local function Talent()
	return C_SpellBook.IsSpellKnown(ns.twist.talent) == true
end

function TW.Play(key)
	Shy.Alerts.Play(key)
end

local function Show()
	if not pip then return end
	local now = on and echo ~= nil
	if now == pip:IsShown() then return end
	pip:SetShown(now)
	if now then breath:Play() else breath:Stop() end
end

-- Works out what the next swing spends, then updates the light.
local Settle
local function Expire(mine)
	if mine == asked then Settle() end
end

function Settle()
	local now = GetTime()
	if stored and ends and ends <= now then stored, ends = nil, nil end
	local seal = ns.Seal and ns.Seal.kind
	echo = (stored and stored ~= seal) and stored or nil
	if stored and ends then
		asked = asked + 1
		local mine = asked
		C_Timer.After(ends - now + 0.05, function() Expire(mine) end)
	end
	Show()
end

local function Store(kind)
	if kind and ECHOED[kind] then
		stored, ends = kind, GetTime() + ns.twist.seconds
	else
		stored, ends = nil, nil
	end
end

-- A secret aura reads as nil, so "none" counts only when every Echo could be read.
-- An aura's own end time wins when it can be read. Otherwise the time from your swings stays.
local function Read()
	local found, at, sure = nil, nil, true
	for kind, spell in pairs(ns.twist.echoes) do
		if C_Secrets.ShouldSpellAuraBeSecret(spell) then
			sure = false
		else
			local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
			if issecretvalue(aura) or aura then
				found = kind
				local last = not issecretvalue(aura) and aura.expirationTime
				at = type(last) == "number" and not issecretvalue(last) and last > 0 and last or nil
			end
		end
	end
	if found then
		if found ~= stored or at then stored, ends = found, at or ends or GetTime() + ns.twist.seconds end
	elseif sure then
		stored, ends = nil, nil
	else
		return
	end
	Settle()
end

-- What's stored now waits for the next swing, or matches the seal again.
local function Replaced()
	Settle()
end

local function OnEvent(_, event, a, b)
	if event == "PLAYER_SWING" then
		if not issecretvalue(b) and b == MAIN then
			-- This swing spends what another seal stored, and stores the seal in place.
			local spent = echo ~= nil
			Store(ns.Seal and ns.Seal.kind)
			Settle()
			if spent and on and lands then
				flash:Stop()
				flash:Play()
				TW.Play(T.db.twist)
			end
		end
	else
		Read()
	end
end

local WATCHED = { "PLAYER_SWING", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }

local function Paint()
	if not pip then return end
	local r, g, b = Theme.Accent()
	Shy.Gradient(pip, "HORIZONTAL", r, g, b, 0, r, g, b, 1)
	lands:SetColorTexture(r, g, b)
end

local function OnTheme()
	if not pip or Shy.WhenSeen(pip, "theme", OnTheme) then return end
	Paint()
end

function TW.Apply()
	if not events then return end
	local now = up and T.db.twist ~= "off" and Talent()
	if now ~= on then
		on = now
		if on then
			events:RegisterUnitEvent("UNIT_AURA", "player")
			for _, event in ipairs(WATCHED) do events:RegisterEvent(event) end
			Read()
		else
			events:UnregisterEvent("UNIT_AURA")
			for _, event in ipairs(WATCHED) do events:UnregisterEvent(event) end
		end
	end
	Paint()
	Show()
end

-- Seal.lua's module hands on the main-hand bar. The light and the flash go on it.
function TW.Attach(bar)
	local clip = CreateFrame("Frame", nil, bar)
	clip:SetAllPoints(bar)
	clip:SetClipsChildren(true)
	clip:SetFrameLevel(bar:GetFrameLevel() + 3)
	pip = clip:CreateTexture(nil, "OVERLAY")
	pip:SetColorTexture(1, 1, 1)
	pip:SetBlendMode("ADD")
	pip:SetPoint("TOPRIGHT")
	pip:SetPoint("BOTTOMRIGHT")
	pip:SetWidth(PIP_W)
	pip:Hide()
	breath = pip:CreateAnimationGroup()
	breath:SetLooping("BOUNCE")
	local swell = breath:CreateAnimation("Alpha")
	swell:SetFromAlpha(0.35)
	swell:SetToAlpha(1)
	swell:SetDuration(BREATH)
	swell:SetSmoothing("IN_OUT")
	lands = clip:CreateTexture(nil, "OVERLAY", nil, 1)
	lands:SetAllPoints(clip)
	lands:SetBlendMode("ADD")
	lands:SetAlpha(0)
	flash = lands:CreateAnimationGroup()
	local fade = flash:CreateAnimation("Alpha")
	fade:SetFromAlpha(FLASH)
	fade:SetToAlpha(0)
	fade:SetDuration(FLASH_TIME)
	fade:SetSmoothing("OUT")
	TW.art = { pip = pip, lands = lands, flash = flash }
	TW.Apply()
end

function TW.Shown(shown)
	up = shown and true or false
	TW.Apply()
end

-- For the copy box.
function TW.Report()
	local lines = {
		ns.Seal and ns.Seal.Report() or "",
		("Twist: talent known: %s  setting: %s  watching: %s  stored: %s for %s s  echo waiting: %s"):format(tostring(Talent()),
			tostring(T.db.twist), tostring(on), tostring(stored), ends and ("%.1f"):format(ends - GetTime()) or "-", tostring(echo)),
	}
	-- Secrecy is 0 never, 1 always, 2 in restricted situations like combat. The aura's secrecy is what the color and
	-- the Echo can read. The cast's is what tracking falls back on.
	for spell, kind in pairs(ns.seals) do
		if C_SpellBook.IsSpellKnown(spell) then
			lines[#lines + 1] = ("%s %d: aura %s, secret now %s; casts %s"):format(kind, spell,
				tostring(C_Secrets.GetSpellAuraSecrecy(spell)), tostring(C_Secrets.ShouldSpellAuraBeSecret(spell)),
				tostring(C_Secrets.GetSpellCastSecrecy(spell)))
		end
	end
	for kind, spell in pairs(ns.twist.echoes) do
		lines[#lines + 1] = ("echo of %s %d: aura %s, secret now %s"):format(kind, spell,
			tostring(C_Secrets.GetSpellAuraSecrecy(spell)), tostring(C_Secrets.ShouldSpellAuraBeSecret(spell)))
	end
	return table.concat(lines, "\n")
end

function TW.Start()
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", OnEvent)
	-- Registered always, so learning the talent or a respec turns the twist on or off.
	Shy:On("SHY_SPELLS", TW.Apply)
	Shy:On("SHY_THEME", OnTheme)
	if ns.Seal then ns.Seal.Watch(Replaced) end   -- a newly added file only loads after the client restarts
	TW.Apply()
end
