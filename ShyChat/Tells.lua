-- Whisper windows. The game opens one for each person you whisper (its New Whispers setting) and docks it in the chat.
-- This places it where you last kept that person (Shells.lua) and writes in who they are and your earlier lines.
-- Only the game may open them. A window opened from addon code would taint every whisper in it.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Te = {}
ns.Tells = Te

local written = setmetatable({}, { __mode = "k" })   -- whisper window -> id its earlier lines were written for

local function Seat(frame)
	local Sh, db = ns.Shells, ns.T.db
	if not (Sh and Sh.Seat) or (db and db.whisperOpen == "chat") then return end
	Sh.Seat(frame)
end

-- Runs once per window and person. The game reuses a window for someone else, and for the same person after it closes.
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
	hooksecurefunc("FCF_Close", function(frame, fallback)
		local closed = fallback or frame
		if closed then written[closed] = nil end
	end)
end
