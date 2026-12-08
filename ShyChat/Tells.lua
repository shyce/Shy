-- A whisper's own window of the game's: the window or tab it opens for each person you whisper with (its New
-- Whispers setting). It is one of the game's chat windows, so it wears the chat's look, stands in the rows and is
-- carried, docked and stood with others as any of them. What the game doesn't do for it is done here, as it opens:
--   - it stands where you last kept that person: with the windows they stood with, or alone where their window
--     stood. Someone new joins your conversations: a whisper window of their own, away from the chat, unless you
--     put them in the chat's row (Shells.lua). The game opens every one docked in the chat.
--   - who they are and what you said to each other before is written into it, each line at the time it was said.
--     The game opens it empty.
-- The game opens them, never we: one opened from addon code would be the addon's, and so would every whisper in it.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Te = {}
ns.Tells = Te

local written = setmetatable({}, { __mode = "k" })   -- whisper window -> who its lines were last written for

-- Where a new one goes, by the setting: with your conversations (where that person was kept, first), or left a
-- tab of the chat's row.
local function Seat(frame)
	local Sh, db = ns.Shells, ns.T.db
	if not (Sh and Sh.Seat) or (db and db.whisperOpen == "chat") then return end
	Sh.Seat(frame)
end

-- Who they are, then the lines kept of that person, over what the game has put in it since it opened: older ones
-- first, in the dim ink. Once a window: the game uses a window again for someone else, and for the same person
-- after it was closed.
local function Earlier(frame, id)
	local Wh = ns.Whispers
	if written[frame] == id or not (Wh and Wh.Earlier) then return end
	written[frame] = id
	local dim = C.dim
	local who = Wh.Who and Wh.Who(id)
	if who then frame:AddMessage(who, dim[1], dim[2], dim[3]) end
	local F = ns.Format
	Wh.Earlier(id, function(text, t) F.AddAt(frame, text, dim[1], dim[2], dim[3], t) end)
end

function Te.Opened(chatType, chatTarget)
	if issecretvalue(chatType) or issecretvalue(chatTarget) or type(chatTarget) ~= "string" then return end
	local Row = ns.Row
	if not (Row and Row.FrameOf) then return end
	local id = (chatType == "WHISPER" and "w:" or chatType == "BN_WHISPER" and "bn:" or nil)
	local frame = id and Row.FrameOf(id .. chatTarget)
	if not frame then return end
	Earlier(frame, id .. chatTarget)
	Seat(frame)
end

function Te.Init()
	if Te.hooked then return end
	Te.hooked = true
	hooksecurefunc("FCF_OpenTemporaryWindow", Te.Opened)
	-- (Closed: the next one it is opened for starts afresh, the same person too.)
	hooksecurefunc("FCF_Close", function(frame, fallback)
		local closed = fallback or frame
		if closed then written[closed] = nil end
	end)
end
