-- Our ready check card, in place of Blizzard's (ReadyCheckFrame). It also lists who is waiting and who isn't ready.
-- Unlike Blizzard's, you see it too when you started the check. It stays up for a few seconds after the check ends.
--
-- Blizzard's two buttons are placed invisibly over ours (Shop.Theirs), so your click runs Blizzard's code. Our buttons
-- also work without them.
-- On a gamepad, View goes to the card. There A is Ready and B is Not Ready, as on Blizzard's.
-- Names can be secret. Those people are counted but not listed.

local ADDON, ns = ...
if not ns.TimeLine then return end   -- from Rolls.lua
local UI = Shy.UI
local C = UI.colors
local Shop = ns.Shop

local M
local L = { w = 323, pad = 11, title = 15, row = 16, key = 26, gap = 6, label = 70 }
local LINGER = { ready = 4, short = 9 }   -- seconds the result stays up. short: someone wasn't ready
local MOST = 14                           -- names per list
local SAY = {
	asks = "%s asks if you're ready.", asksPlain = "Are you ready?",
	tally = "%d of %d ready", all = "Everyone is ready", waiting = "Waiting", no = "Not ready", away = "No answer",
}
local own = {}
local S = { running = false, finished = false, answered = false, rows = {}, ends = 0, total = 0, token = 0 }

local function Open(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

-- status: "waiting", "ready" or "notready". name and class are nil if they're secret.
local function Roster()
	local rows = {}
	local n = math.max(GetNumGroupMembers() or 0, 1)
	local raid = IsInRaid()
	for i = 1, n do
		local unit = (raid and ("raid" .. i)) or (i == 1 and "player") or ("party" .. (i - 1))
		local status = Open(GetReadyCheckStatus(unit))
		if status then
			local _, class = UnitClass(unit)
			rows[#rows + 1] = { name = Open(UnitName(unit)), class = Open(class), status = status }
		end
	end
	return rows
end

local function Named(row)
	local cc = row.class and RAID_CLASS_COLORS[row.class]
	if not cc then return row.name end
	return ("|cff%02x%02x%02x%s|r"):format(math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5), row.name)
end

local function Names(rows, status)
	local names, all = {}, 0
	for _, row in ipairs(rows) do
		if row.status == status then
			all = all + 1
			if row.name and #names < MOST then names[#names + 1] = Named(row) end
		end
	end
	return ns.NameList(names, all), all
end

-- The gamepad presses Blizzard's buttons, through secure ones, because ConfirmReadyCheck is restricted.
local function OnNo(at) return at ~= nil and at == own.no end
local function Press(button) return { type = "click", clickbutton = button } end
local PADKEYS = {
	A = { text = function(at) return OnNo(at) and NOT_READY or READY end,
		secure = function(at) return Press(OnNo(at) and ReadyCheckFrameNoButton or ReadyCheckFrameYesButton) end },
	B = { text = function() return NOT_READY end, secure = function() return Press(ReadyCheckFrameNoButton) end },
}
local PADASK = { can = function() return S.owe == true end, first = function() return own.yes end }

-- owe: whether you still have to answer.
local function Owe(owe)
	if (S.owe == true) == owe then return end
	S.owe = owe
	UI.PadAsk(own.card, PADASK)
end

local function Close()
	S.running, S.finished = false, false
	if not own.card then return end
	Owe(false)
	own.card:Hide()
end

-- Returns the height used.
local function List(list, word, color, text, y)
	list.word:SetShown(text ~= "")
	list.names:SetShown(text ~= "")
	if text == "" then return 0 end
	list.word:SetText(word)
	UI.Ink(list.word, color)
	list.names:SetText(text)
	list.word:ClearAllPoints()
	list.word:SetPoint("TOPLEFT", own.card, "TOPLEFT", L.pad, -y)
	list.names:ClearAllPoints()
	list.names:SetPoint("TOPLEFT", own.card, "TOPLEFT", L.pad + L.label, -y)
	return math.max(L.row, math.ceil(list.names:GetStringHeight()) + 3)
end

local function Draw()
	local card = own.card
	if not card or not (S.running or S.finished) then return end
	-- GetReadyCheckStatus only works during a check. Afterwards we show the last rows we read.
	if S.running then
		local rows = Roster()
		if #rows > 0 then S.rows = rows end
	end
	local rows = S.rows
	local owe = S.running and not S.answered and Open(GetReadyCheckStatus("player")) == "waiting"
	local y = L.pad + L.title + 8
	if not owe then Owe(false) end   -- the pad leaves the buttons before they hide
	own.ask:SetShown(owe)
	own.yes:SetShown(owe)
	own.no:SetShown(owe)
	if owe then
		if issecretvalue(S.asker) then
			own.ask:SetFormattedText(SAY.asks, S.asker)
		elseif S.asker == nil then
			own.ask:SetText(SAY.asksPlain)
		else
			own.ask:SetText(SAY.asks:format(S.asker))
		end
		own.ask:ClearAllPoints()
		own.ask:SetPoint("TOPLEFT", L.pad, -y)
		y = y + L.row + 4
		own.yes:ClearAllPoints()
		own.yes:SetPoint("TOPLEFT", L.pad, -y)
		y = y + L.key + 8
	end
	local waitWord, waitColor = SAY.waiting, C.dim
	if S.finished then waitWord, waitColor = SAY.away, C.alert end
	local waiting, nWaiting = Names(rows, "waiting")
	local no, nNo = Names(rows, "notready")
	local ready = #rows - nWaiting - nNo
	local all = #rows > 0 and ready == #rows
	own.tally:SetText((all and S.finished) and SAY.all or SAY.tally:format(ready, #rows))
	UI.Ink(own.tally, all and C.good or C.text)
	own.tally:ClearAllPoints()
	own.tally:SetPoint("TOPLEFT", L.pad, -y)
	y = y + L.row + 2
	y = y + List(own.waiting, waitWord, waitColor, waiting, y)
	y = y + List(own.notready, SAY.no, C.bad, no, y)
	card:SetHeight(y + L.pad)
	own.time:SetShown(S.running)
	own.line:SetShown(S.running)
	S.allReady = all
	if owe then Owe(true) end
end

local function Finish()
	if not S.running then return end
	S.running, S.finished = false, true
	Draw()
	S.token = S.token + 1
	local token = S.token
	C_Timer.After(S.allReady and LINGER.ready or LINGER.short, function()
		if S.token == token and S.finished then Close() end
	end)
end

local function Start(asker, left)
	left = Open(left) or 0
	if left <= 0 then left = Open(GetReadyCheckTimeLeft()) or 0 end
	S.running, S.finished, S.answered = true, false, false
	S.asker, S.total, S.ends, S.second = asker, left, GetTime() + left, nil
	S.rows = {}
	S.token = S.token + 1
	own.card:Show()
	Draw()
	-- Blizzard's listener frame does this in OnShow, which doesn't run while its parent is hidden (Shop.Empty).
	if own.yes:IsShown() then
		PlaySound(SOUNDKIT.READY_CHECK)
		FlashClientIcon()
	end
end

-- Draws next frame, when GetReadyCheckStatus has your answer.
local Soon = Shop.Later(function() Draw() end)
local function Answered()
	if not S.running then return end
	S.answered = true
	Soon()
end

local function Answer(ready)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	C_PartyInfo.ConfirmReadyCheck(ready)
	Answered()
end

local Tick = Shy.Clocked("ShySkin ready check", function()
	if not S.running then return end
	local left = math.max(0, S.ends - GetTime())
	own.line:Set(left, S.total)
	local second = math.ceil(left)
	if second ~= S.second then
		S.second = second
		own.time:SetText(second > 0 and second or "")
	end
end)

local function Build()
	local card = CreateFrame("Frame", nil, UIParent)
	own.card = card
	card:SetFrameStrata("DIALOG")
	card:SetSize(L.w, 80)
	card:SetPoint("TOP", ReadyCheckFrame, "TOP", 0, 0)
	card:EnableMouse(true)
	card:Hide()
	UI.Panel(card, { hud = true, is = "tool" })
	own.title = UI.Text(card, READY_CHECK, L.title - 2, true, C.text)
	own.title:SetPoint("TOPLEFT", L.pad, -L.pad)
	own.time = Shop.Text(card, UI.TextFont(UI.TYPE.note), C.dim)
	own.time:SetPoint("TOPRIGHT", -L.pad, -L.pad)
	own.rule = Shop.Rule(card)
	own.rule:SetPoint("TOPLEFT", L.pad, -(L.pad + L.title + 3))
	own.rule:SetPoint("RIGHT", card, "RIGHT", -L.pad, 0)
	own.ask = Shop.Text(card, UI.TextFont(UI.TYPE.body), C.text)
	own.ask:SetWidth(L.w - 2 * L.pad)
	own.ask:SetJustifyH("LEFT")
	local wide = (L.w - 2 * L.pad - L.gap) / 2
	own.yes = UI.Button(card, READY, wide, function() Answer(true) end)
	own.yes:SetHeight(L.key)
	own.yes:SetPrimary(true)
	own.no = UI.Button(card, NOT_READY, wide, function() Answer(false) end)
	own.no:SetHeight(L.key)
	own.no:SetPoint("LEFT", own.yes, "RIGHT", L.gap, 0)
	own.tally = Shop.Text(card, UI.TextFont(UI.TYPE.body), C.text)
	for _, key in ipairs({ "waiting", "notready" }) do
		local list = { word = Shop.Text(card, UI.TextFont(UI.TYPE.note), C.dim), names = Shop.Text(card, UI.NameFont(UI.TYPE.note), C.text) }
		list.names:SetWidth(L.w - 2 * L.pad - L.label)
		list.names:SetJustifyH("LEFT")
		list.names:SetWordWrap(true)
		own[key] = list
	end
	own.line = ns.TimeLine(card, L.pad)
	for key, action in pairs(PADKEYS) do UI.PadAction(card, key, action) end
	card:SetScript("OnUpdate", Tick)
	card:SetScript("OnMouseUp", function()
		if S.finished then Close() end
	end)
end

local function Hook()
	local watch = CreateFrame("Frame")
	for _, event in ipairs({ "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "GROUP_LEFT" }) do
		if not pcall(watch.RegisterEvent, watch, event) then geterrorhandler()("ready check: no event " .. event) end
	end
	watch:SetScript("OnEvent", function(_, event, a, b)
		if not (M.on and own.card) then return end
		if event == "READY_CHECK" then
			Start(a, b)
		elseif event == "READY_CHECK_CONFIRM" then
			Draw()
		elseif event == "READY_CHECK_FINISHED" then
			Finish()
		else
			Close()
		end
	end)
	for _, button in ipairs({ ReadyCheckFrameYesButton, ReadyCheckFrameNoButton }) do
		button:HookScript("OnClick", function()
			if M.on then Answered() end
		end)
	end
end

local function Paint(m, kit)
	Shop.Try(m, function()
		if not own.card then Build() end
		Shop.Empty(kit, ReadyCheckFrame, nil)
		Shop.Theirs(own.yes, ReadyCheckFrameYesButton)
		Shop.Theirs(own.no, ReadyCheckFrameNoButton)
		-- Or the pad would stop on Blizzard's buttons as well as ours.
		UI.PadSkip(ReadyCheckFrameYesButton, true)
		UI.PadSkip(ReadyCheckFrameNoButton, true)
		-- A check is already running, after a reload or if you just turned this on. We don't know who started it.
		if not (S.running or S.finished) and (Open(GetReadyCheckTimeLeft()) or 0) > 0 then Start(nil, 0) end
	end)
end

local function Clear(m)
	if m.on then return end   -- only a refresh
	if own.card then
		Shop.Ours(own.yes)
		Shop.Ours(own.no)
		UI.PadSkip(ReadyCheckFrameYesButton, false)
		UI.PadSkip(ReadyCheckFrameNoButton, false)
	end
	Shop.Refill(ReadyCheckFrame)
	Close()
end

M = ns.Module({
	id = "readycheck",
	title = "Ready check",
	desc = "A ready check names who is still waiting and who said no, and stays up a moment after it ends.",
	group = "screen",
	made = true,
	words = "ready check raid party leader waiting afk",
	Ready = function() return ReadyCheckFrame ~= nil and ReadyCheckFrameYesButton ~= nil and ReadyCheckFrameNoButton ~= nil end,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
	own = own,   -- own and state are only for tests
	state = S,
})
