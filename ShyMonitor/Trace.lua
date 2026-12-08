-- The trace: what a window does under your hands, the moment it happens and the code that asked for it.
-- /shy monitor trace [piece] starts it and stops it: the quests unless another piece's id is given. The last few
-- hundred lines are kept with the monitor's settings, so they outlive a reload.
--   Every press: the frame that took it, and how it hangs from the piece.
--   The piece's own setters (its points, its size, a move), post-hooked: each line names its caller.
--   The core's word on it (moving, sizing, moved, turned), and its place and size once a frame when they change.

local _, ns = ...
local TR = {}
ns.Trace = TR

local KEEP = 3000   -- lines kept, the oldest dropped first
local on = false
local box          -- the piece traced
local hooked = {}  -- piece -> true once its setters are hooked
local start = 0
local frames = 0   -- frames since the trace started: lines in one frame share a number
local seen = {}    -- what the frame-by-frame look last read

local format = string.format

local function Short(v)
	if type(v) ~= "number" then return tostring(v) end
	if issecretvalue(v) then return "?" end
	local s = format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")
	return s
end

-- Where a change came from: the first few lines of the stack outside this file, as file:line.
local function From()
	local stack = debugstack(3, 14, 0) or ""
	local out = {}
	for path, line in stack:gmatch("Interface[/\\]AddOns[/\\]([^%]\"]-%.lua)\"?%]?:(%d+)") do
		if not path:find("ShyMonitor", 1, true) then
			out[#out + 1] = path:gsub("\\", "/") .. ":" .. line
			if #out == 4 then break end
		end
	end
	return #out > 0 and table.concat(out, " < ") or "the game"
end

local function Note(what, from)
	if not on then return end
	local log = ns.T.db.trace
	log[#log + 1] = format("%8.3f #%-5d %s%s", GetTime() - start, frames, what, from and ("  <- " .. from) or "")
	if #log > KEEP then table.remove(log, 1) end
end

local function Rect(f)
	local l, b, w, h = f:GetRect()
	if not l or issecretvalue(l) then return "?" end
	return format("%s,%s %sx%s", Short(l), Short(b + h), Short(w), Short(h))
end

-- A frame as the trace names it: its name, its kind and size, what it answers, and how deep in the piece it hangs.
local function Named(f)
	if not f then return "nothing" end
	local name = f.GetDebugName and f:GetDebugName() or "?"
	if #name > 70 then name = "..." .. name:sub(-67) end
	local depth, p = 0, f
	while p and p ~= box do
		depth = depth + 1
		p = p:GetParent()
	end
	local where = p == box and (depth == 0 and "the piece itself" or ("in the piece, " .. depth .. " deep")) or "outside the piece"
	local answers = {}
	if f.GetScript then
		for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick", "OnDragStart" }) do
			if f:HasScript(script) and f:GetScript(script) then answers[#answers + 1] = script end
		end
	end
	return format("%s [%s %s, %s; %s]", name, f:GetObjectType(), Rect(f), where,
		#answers > 0 and table.concat(answers, " ") or "no scripts")
end

local function Hook(piece)
	if hooked[piece] then return end
	hooked[piece] = true
	for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetWidth", "SetHeight", "SetScale",
		"StartMoving", "StartSizing", "StopMovingOrSizing" }) do
		hooksecurefunc(piece, method, function(_, a, b, c, d, e)
			if not on or piece ~= box then return end
			local said = {}
			for _, v in ipairs({ a, b, c, d, e }) do
				said[#said + 1] = type(v) == "table" and (v.GetDebugName and "frame" or "table") or Short(v)
			end
			Note(format("piece:%s(%s)", method, table.concat(said, ", ")), From())
		end)
	end
end

local listening = false
local function Listen()
	if listening then return end
	listening = true
	for _, event in ipairs({ "SHY_HUD_MOVING", "SHY_HUD_SIZING", "SHY_HUD_RESIZED", "SHY_HUD_MOVED", "SHY_HUD_TURNED" }) do
		Shy:On(event, function(moved)
			if not on or moved ~= box then return end
			Note(format("%s (sizing %s) at %s", event, tostring(Shy.HUD.Sizing and Shy.HUD.Sizing() or false), Rect(box)))
		end)
	end
end

-- Presses anywhere: the frame that took it.
local mouse = CreateFrame("Frame")
mouse:SetScript("OnEvent", function(_, event, button)
	local focus = GetMouseFoci and GetMouseFoci()[1]
	Note(format("%s %s on %s", event == "GLOBAL_MOUSE_DOWN" and "press" or "let go", tostring(button), Named(focus)))
end)

-- Once a frame while on: the piece's place and size, and any change noted.
local looker = CreateFrame("Frame")
looker:Hide()
looker:SetScript("OnUpdate", Shy.Clocked("monitor: a piece traced", function()
	frames = frames + 1
	local now = Rect(box)
	if now ~= seen.rect then
		if seen.rect then Note(format("piece now %s (was %s)", now, seen.rect)) end
		seen.rect = now
	end
end))

function TR.On()
	return on
end

-- Starts on the piece `id` (the quests unless told). False when there is no such piece.
function TR.Start(id)
	local piece = Shy.HUD.Find(id ~= "" and id or "shyquest")
	if not piece then return false end
	box = piece
	Hook(piece)
	Listen()
	ns.T.db.trace = {}
	start, frames, on = GetTime(), 0, true
	wipe(seen)
	mouse:RegisterEvent("GLOBAL_MOUSE_DOWN")
	mouse:RegisterEvent("GLOBAL_MOUSE_UP")
	local points = {}
	for i = 1, piece:GetNumPoints() do
		local point, _, relative, x, y = piece:GetPoint(i)
		points[#points + 1] = format("%s to %s %s,%s", point, relative, Short(x), Short(y))
	end
	Note(format("trace on: %s at %s, scale %s, held by %s", piece.id, Rect(piece), Short(piece:GetScale()),
		table.concat(points, "; ")))
	looker:Show()
	return true
end

function TR.Stop()
	Note("trace off")
	on = false
	mouse:UnregisterAllEvents()
	looker:Hide()
end
