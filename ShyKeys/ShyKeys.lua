-- Registers ShyKeys and moves its older saved settings over from ShyCore.
-- The other files build one shared table, Shy.Keys. Each class addon's Keys.lua adds its class's abilities.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyKeys\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Keys",
	category = "interface",
	icon = MEDIA .. "ShyKeys",
	smallIcon = MEDIA .. "ShyKeysSmall",
	savedVariables = "ShyKeysDB",
	-- Account-wide: profiles don't copy these, and a settings reset leaves them.
	keep = { hotkeys = true, keysLog = true, keysOwn = true },
	defaults = {},
})
ns.T = T

-- Settings that older versions saved in ShyCore. They're moved here once.
local MOVED = { "hotkeys", "keysMove", "keysGuide", "keysLog" }

local function Inherit(from, to)
	if not (from and to) then return end
	for _, name in ipairs(MOVED) do
		if to[name] == nil and from[name] ~= nil then to[name] = from[name] end
		from[name] = nil
	end
end

function T:OnLoad()
	-- Left in older saves. Nothing reads it.
	if ShyKeysCharDB then ShyKeysCharDB.pending = nil end
	if self.db.keysOwn then return end
	self.db.keysOwn = true
	Inherit(Shy.core.db, self.db)
	-- Each profile has a copy too.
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

-- Turning the addon off keeps your keys as they are and hides the How to play card. OnWake catches up with what
-- you learned while it was off.
function T:OnSleep()
	if ns.cardBox then Shy.HUD.Update(ns.cardBox) end
end

function T:OnWake()
	if ns.cardBox then Shy.HUD.Update(ns.cardBox) end
	local Keys = Shy.Keys
	if Keys and Keys.Later then Keys.Later() end
	-- Your talents may have changed while it was off.
	if Keys and Keys.Turn then Keys.Turn() end
	local Hot = Keys and Keys.Hotkeys
	if Hot and Hot.Follow then Hot.Follow() end
end
