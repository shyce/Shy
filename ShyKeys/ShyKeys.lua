-- ShyKeys: a class's keys laid out once for every level, and the hotkeys to press them with. A class addon
-- gives its jobs (ShyPaladin's Keys.lua, and one for every other class); this lays them out the same way for
-- all of them. Keys.lua is the whole of it; this registers the addon and keeps its settings.
--
-- Switched off, nothing of a layout happens: a class addon's own keys file waits for this one (T:With), the /shy
-- window has no Keys room, and the keys and buttons you have are left exactly as they are. Switched on in a session,
-- your class's keys come over at once: no reload.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyKeys\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Keys",
	category = "interface",
	icon = MEDIA .. "ShyKeys",
	smallIcon = MEDIA .. "ShyKeysSmall",
	savedVariables = "ShyKeysDB",
	-- The keys you keep, where what a key did goes, and the log: yours, not a setting a profile carries.
	keep = { hotkeys = true, keysLog = true, keysOwn = true },
	defaults = {},
})
ns.T = T

-- The core kept these while the keys were part of it. They come across once, so a character's layout, the keys
-- you keep, where what each did went and the way you move are all exactly as they were.
local MOVED = { "hotkeys", "keysMove", "keysGuide", "keysLog" }

local function Inherit(from, to)
	if not (from and to) then return end
	for _, name in ipairs(MOVED) do
		if to[name] == nil and from[name] ~= nil then to[name] = from[name] end
		from[name] = nil
	end
end

function T:OnLoad()
	-- (An older save's pick for after a reload: nothing reads it.)
	if ShyKeysCharDB then ShyKeysCharDB.pending = nil end
	if self.db.keysOwn then return end
	self.db.keysOwn = true
	Inherit(Shy.core.db, self.db)
	-- (and every profile's copy, so a character on another profile still moves the way it did)
	for _, profile in pairs(ShyCoreDB and ShyCoreDB.profiles or {}) do
		local data = profile.data
		if data and data.ShyCore then
			data.ShyKeys = data.ShyKeys or {}
			Inherit(data.ShyCore, data.ShyKeys)
		end
	end
end

function T:OpenWindow()
	Shy.Hub.Open("keys")
end

-- Turned off with no reload: nothing laid on your keys from now on, no key hints on a hover; your keys stay as you
-- have them, and the How to play card goes. On again, it catches up with what you learned meanwhile.
function T:OnSleep()
	if ns.cardBox then Shy.HUD.Update(ns.cardBox) end
end

function T:OnWake()
	if ns.cardBox then Shy.HUD.Update(ns.cardBox) end
	local Keys = Shy.Keys
	if Keys and Keys.Later then Keys.Later() end
	-- (Talents changed while it was off: laid out again for them, or said, as on any change.)
	if Keys and Keys.Turn then Keys.Turn() end
	local Hot = Keys and Keys.Hotkeys
	if Hot and Hot.Follow then Hot.Follow() end
end
