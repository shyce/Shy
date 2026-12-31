-- Shows sightings in the head (Shy.Notices). A new one is a voice: its portrait in the circle, its name on the plate.
-- When its time is up it goes to the "Recent sightings" notice.
--
-- A secure button laid over the plate (headClick) targets and marks the creature. It can't change in combat.

local _, ns = ...
local T, D = ns.T, ns.Data
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors

local HeadAlert = {}
ns.Head = HeadAlert

local VOICE_ID = "scanner"
local NOTICE_ID = "scanner"
local VOICE_PRIORITY = 60        -- above the quest arrow (10), below safety alarms (100)
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local RARE_TONE = { 1.0, 0.62, 0.18 }
local WHITE = { 1, 1, 1 }

local SOUNDS = {
	raid = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959,
	ping = SOUNDKIT and SOUNDKIT.MAP_PING or 3175,
	ready = SOUNDKIT and SOUNDKIT.READY_CHECK or 8960,
}

local current                    -- the sighting in the head, or nil
local endsAt = 0                 -- GetTime() when it goes away
-- The circle, back to front.
local seatFace
local seatWeave
local seatBeam
local seatPortrait
local seatEmblem                 -- shown while the portrait loads
local headClick                  -- secure button laid over Shy.Notices.Plate()
local headState = {}             -- last values written to headClick, to skip no-op writes
local clickDirty = false

local function AgeWords(wall)
	if not (wall and wall > 0 and time) then return nil end
	local diff = math.max(0, time() - wall)
	if diff < 15 then return "Just now" end
	if diff < 60 then return ("%ds ago"):format(diff) end
	if diff < 3600 then return ("%dm ago"):format(math.floor(diff / 60)) end
	return ("%dh ago"):format(math.floor(diff / 3600))
end
HeadAlert.AgeWords = AgeWords

local SOURCE_WORDS = {
	nameplate = "Spotted nearby",
	mouseover = "Under your cursor",
	target = "Targeted",
	group = "Targeted by your group",
	chat = "Heard nearby",
	vignette = "On the minimap",
	party = "Spotted by a party member",
	test = "Sample alert",
}

local function LeadToSighting(s)
	if not (s and s.map and s.x and s.y) then return false end
	local quest = Shy.addons.Quest
	if quest and quest.Lead then
		quest:Lead({
			map = s.map,
			x = s.x,
			y = s.y,
			title = s.name,
			owner = "scanner",
			caption = "SPOTTED NEARBY",
			line = s.why,
		})
		return true
	end
	if Shy.Waypoint and Shy.Waypoint.Set then
		Shy.Waypoint.Set(s.map, s.x, s.y, true)
		return true
	end
	return false
end
HeadAlert.LeadTo = LeadToSighting

-- Where a sighting is on the minimap, in pixels from its middle, or nil if it's off the minimap.
local function OnMinimap(s)
	local view = Shy.Maps.Mini()
	local frame = view and s.map and s.x and s.y and Shy.MapFrame(s.map)
	if not frame or frame[1] ~= view.continent then return nil end
	local x, y = Shy.Maps.OnMini(view, frame[2] + s.y * frame[4], frame[3] + s.x * frame[5])
	if x * x + y * y >= 1 then return nil end
	return x * view.radius, y * view.radius
end

local function PingSighting(s)
	if not s then return end
	local x, y = OnMinimap(s)
	if x then Minimap:PingLocation(x, y) end
	local share = Shy.Way and not Shy.Way.missing and Shy.Way.Share
	if share and share.Ping and s.map and s.x and s.y then
		share.Ping({ map = s.map, x = s.x, y = s.y, title = s.name }, s.marker)
	end
end
HeadAlert.Ping = PingSighting

local function QualityColor(q)
	local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
	if col then return { col.r, col.g, col.b } end
	return C.text
end

-- Returns a Shy.Hover card for a sighting or rare creature.
function HeadAlert.HoverContent(s)
	if not s then return nil end
	local isQuest = s.kind == "quest" or s.kind == "starter"
	local tone = isQuest and C.alert or RARE_TONE
	local body = {}

	local art = Shy.Art and Shy.Art.File and Shy.Art.File("rare") or T.mark
	body[#body + 1] = {
		model = { creature = s.id, display = s.display, color = tone, art = art },
	}

	local infoRows = {}
	local lvlText = D.LevelText(s)
	if lvlText then
		local diff = s.maxLevel and s.maxLevel > 0 and GetCreatureDifficultyColor and GetCreatureDifficultyColor(s.maxLevel)
		local lcol = diff and { diff.r, diff.g, diff.b } or tone
		infoRows[#infoRows + 1] = { glyph = "kill", tint = lcol, color = lcol, text = lvlText }
	end
	if s.why and s.why ~= "" then
		infoRows[#infoRows + 1] = { glyph = "star", tint = C.alert, color = C.alert, text = s.why }
	end
	local how = SOURCE_WORDS[s.source] or "Spotted nearby"
	local age = AgeWords(s.wall)
	infoRows[#infoRows + 1] = {
		glyph = "pin",
		tint = C.dim,
		text = s.sender and (how .. " (" .. s.sender:match("^([^%-]+)") .. ")") or how,
		right = age,
	}
	if #infoRows > 0 then
		body[#body + 1] = { rows = infoRows }
	end

	-- ShyGear says if it's an upgrade. With nothing else to say, the drop chance or ShyFarm's price.
	local drops = s.drops or (D.Creature(s.id) and D.Creature(s.id).drops)
	if drops and #drops > 0 then
		local lootRows = {}
		local gear = Shy.addons.Gear
		local farm = Shy.addons.Farm
		for _, drop in ipairs(drops) do
			local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(drop.id)
			local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(drop.id)
			local qcol = QualityColor(drop.quality)
			local rightParts = {}
			if drop.starter then rightParts[#rightParts + 1] = "Starts quest" end
			if gear and gear.Judge and gear.Words then
				local verdict = gear:Judge("item:" .. drop.id)
				local better = verdict and (verdict.kind == "upgrade" or verdict.kind == "later")
				local up = better and gear:Words(verdict) or ""
				if up ~= "" then rightParts[#rightParts + 1] = up end
			end
			if #rightParts == 0 and drop.chance and drop.chance > 0 then
				rightParts[#rightParts + 1] = drop.chance .. "%"
			elseif #rightParts == 0 and farm and farm.Worth then
				local ok, copper = pcall(farm.Worth, farm, drop.id)
				if ok and type(copper) == "number" and copper > 0 and GetMoneyString then
					rightParts[#rightParts + 1] = GetMoneyString(copper, true)
				end
			end
			lootRows[#lootRows + 1] = {
				icon = icon or 134400,
				text = name or ("Item #" .. drop.id),
				color = qcol,
				right = #rightParts > 0 and table.concat(rightParts, " · ") or nil,
			}
		end
		if #lootRows > 0 then
			body[#body + 1] = { title = "Notable drops", rows = lootRows }
		end
	end

	return {
		card = true,
		about = "scanner:" .. tostring(s.id),
		title = s.name,
		light = tone,
		body = body,
	}
end

local function ShowSightingMenu(owner, s)
	if not s then return end
	UI.ContextMenu(owner, function(root)
		if s.map and s.x and s.y then
			root:CreateButton("Take me there", function() LeadToSighting(s) end)
		end
		if IsInGroup() or OnMinimap(s) then
			root:CreateButton(IsInGroup() and "Ping for your group" or "Ping minimap", function() PingSighting(s) end)
		end
		root:CreateButton("Mute " .. s.name, function()
			T:SetMuted(s.id, true)
			if current and current.id == s.id then HeadAlert.DismissVoice() end
		end)
		root:CreateDivider()
		root:CreateButton("Scanner settings", function() Shy.Settings.Show(T) end)
		if current and current.id == s.id then
			root:CreateButton("Dismiss", function() HeadAlert.DismissVoice() end)
		end
	end)
end

local function SeatLight(tone)
	local Make = Shy.Top and Shy.Top.Make
	if Make and Make.Light then return Make.Light(tone) end
	return tone
end

local function UpdateSeatVisuals()
	if not seatEmblem or not current then return end
	local isQuest = current.kind == "quest" or current.kind == "starter"
	local tone = isQuest and C.alert or RARE_TONE
	local light = SeatLight(tone)
	local ready = seatPortrait and seatPortrait:Ready() or false
	if seatFace then UI.Tint(seatFace, light) end
	if seatWeave and Shy.Skin and Shy.Skin.WeaveTint then
		Shy.Skin.WeaveTint(seatWeave, ready and Theme.skin.metal or light)
	end
	if seatBeam then
		UI.Tint(seatBeam, light, ready and 0.18 or 0.35)
		seatBeam:SetShown(not ready)
	end
	seatEmblem:SetShown(not ready)
	if not ready then
		if current.kind == "rare" and Shy.Art and Shy.Art.Set and Shy.Art.File("rare") then
			Shy.Art.Set(seatEmblem, "rare")
			Shy.Art.Seat(seatEmblem, Shy.Art.File("rare"), 46, seatFace)
			UI.Tint(seatEmblem, light)
		else
			seatEmblem:SetSize(24, 24)
			seatEmblem:ClearAllPoints()
			seatEmblem:SetPoint("CENTER", seatFace, "CENTER")
			Theme.Icon(seatEmblem, T.mark)
			UI.Tint(seatEmblem, light)
		end
	end
end

local function BuildSeat(frame)
	seatFace = frame:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(seatFace, Shy.MEDIA .. "Dial")
	seatFace:SetSize(56, 56)
	seatFace:SetPoint("CENTER")
	if Shy.Skin and Shy.Skin.Weave then
		seatWeave = Shy.Skin.Weave(frame, 41, "ARTWORK", 0)
	end
	seatBeam = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	seatBeam:SetTexture(Shy.Brand and Shy.Brand.GLOW or (Shy.MEDIA .. "Glow"))
	seatBeam:SetSize(36, 36)
	seatBeam:SetPoint("CENTER")
	if UI.LookLight then UI.LookLight(seatBeam) end
	seatEmblem = frame:CreateTexture(nil, "OVERLAY", nil, 1)
	seatEmblem:SetSize(40, 40)
	seatEmblem:SetPoint("CENTER")
	if UI.Concentric and seatWeave then
		UI.Concentric(seatFace, seatWeave, seatBeam, seatEmblem)
	end
	if Shy.Head and Shy.Head.Portrait then
		seatPortrait = Shy.Head.Portrait(frame, {
			r = 19,
			R = 21.5,
			onReady = UpdateSeatVisuals,
		})
	end
end

local function SyncHeadSecure()
	if InCombatLockdown() then
		clickDirty = true
		return
	end
	clickDirty = false
	if not (Shy.Notices and Shy.Notices.Plate) then return end
	local plate = Shy.Notices.Plate()
	local speaking = not T.asleep and current ~= nil and plate and plate:IsVisible()
		and Shy.Notices.Speaking and Shy.Notices.Speaking() == VOICE_ID
	if not speaking then
		if headClick and headClick:IsShown() then headClick:Hide() end
		return
	end
	if not headClick then
		headClick = CreateFrame("Button", "ShyScannerHeadButton", UIParent, "SecureActionButtonTemplate")
		headClick:RegisterForClicks("AnyUp", "AnyDown")
		headClick:SetAttribute("type", "macro")
		headClick:SetAttribute("type2", "none")
		local hl = headClick:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		UI.Paint(hl, WHITE, 0.08)
		headClick:SetScript("OnEnter", function(self)
			if current then
				local content = HeadAlert.HoverContent(current)
				if content then Shy.Hover.Show(plate or self, content, { side = "BOTTOM" }) end
			end
		end)
		headClick:SetScript("OnLeave", function()
			Shy.Hover.Hide(plate or headClick)
		end)
		headClick:SetScript("PostClick", function(self, button, down)
			if down then return end
			if button == "RightButton" and current then
				ShowSightingMenu(plate or self, current)
			end
		end)
	end

	local left, top = plate:GetLeft(), plate:GetTop()
	local w, h = plate:GetWidth(), plate:GetHeight()
	if not (left and top and w and h) or issecretvalue(left) or issecretvalue(top) then
		if headClick:IsShown() then headClick:Hide() end
		return
	end
	local wantMark = (T.db.autoMark and current.marker and (not (IsInGroup and IsInGroup()) or T.db.markInGroup)) and current.marker or false
	local macro = headState.macro
	if headState.name ~= current.name or headState.mark ~= wantMark then
		macro = "/targetexact " .. current.name
		if wantMark then
			macro = macro .. ("\n/tm [@target,exists,nodead] !%d"):format(wantMark)
		end
		headState.name, headState.mark, headState.macro = current.name, wantMark, macro
		headClick:SetAttribute("macrotext", macro)
	end
	local scale = plate:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if headState.scale ~= scale then
		headState.scale = scale
		headClick:SetScale(scale)
	end
	local strata = plate:GetFrameStrata()
	if headState.strata ~= strata then
		headState.strata = strata
		headClick:SetFrameStrata(strata)
	end
	local level = plate:GetFrameLevel() + 15
	if headState.level ~= level then
		headState.level = level
		headClick:SetFrameLevel(level)
	end
	-- 23 more to the left covers the head's 46px circle as well as the plate.
	local k = scale / headClick:GetScale()
	local px, py = (left - 23) * k, (top + 3) * k
	if headState.px ~= px or headState.py ~= py then
		headState.px, headState.py = px, py
		headClick:ClearAllPoints()
		headClick:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", px, py)
	end
	local pw, ph = (w + 23) * k, (h + 6) * k
	if headState.pw ~= pw or headState.ph ~= ph then
		headState.pw, headState.ph = pw, ph
		headClick:SetSize(pw, ph)
	end
	if not headClick:IsShown() then headClick:Show() end
end

local function RefreshNoticeBadge()
	if not (Shy.Notices and Shy.Notices.Post) then return end
	-- The one in the head isn't counted here until it goes away. A sample isn't in the list at all.
	local showing = current ~= nil and ns.sightings[1] == current
	local railCount = #ns.sightings - (showing and 1 or 0)
	if T.asleep or railCount <= 0 then
		Shy.Notices.Clear(NOTICE_ID)
		return
	end
	local top = ns.sightings[showing and 2 or 1]
	local isQuest = top.kind == "quest" or top.kind == "starter"
	Shy.Notices.Post(NOTICE_ID, {
		order = 25,
		icon = T.mark,
		color = isQuest and C.alert or RARE_TONE,
		count = railCount,
		title = "Recent sightings",
		says = "Click a row for directions. Right-click for options.",
		hold = 90,
		rows = function()
			local rows = {}
			for i = 1, math.min(8, #ns.sightings) do
				local s = ns.sightings[i]
				local q = s.kind == "quest" or s.kind == "starter"
				rows[#rows + 1] = {
					glyph = q and "star" or "kill",
					tint = q and C.alert or RARE_TONE,
					text = s.name .. (s.why and ("  \194\183  " .. s.why) or ""),
					right = AgeWords(s.wall),
					click = function() LeadToSighting(s) end,
				}
			end
			return rows
		end,
		menu = function(root)
			if top then
				root:CreateButton("Lead to " .. top.name, function() LeadToSighting(top) end)
				root:CreateButton("Mute " .. top.name, function() T:SetMuted(top.id, true) end)
				root:CreateDivider()
			end
			root:CreateButton("Clear sightings", function()
				wipe(ns.sightings)
				Shy.Notices.Clear(NOTICE_ID)
			end)
			root:CreateButton("Scanner settings", function() Shy.Settings.Show(T) end)
		end,
	})
end
HeadAlert.RefreshNotice = RefreshNoticeBadge

-- An item's name, or nil while the game hasn't loaded it.
local function RealItemName(id)
	local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
	if not name or issecretvalue(name) or name == "" then return nil end
	if name:match("^Item #?%d+$") then return nil end
	return name
end

-- The voice's second line. The head cuts off a line that's too wide, so one with a long name leaves out the click hint,
-- then the word "Drops".
local function UnderLine(s)
	local Fits = Shy.Notices.Fits
	local line, short = s.why, nil
	if not line or line == "" then
		short = s.drops and s.drops[1] and RealItemName(s.drops[1].id)
		line = short and "Drops " .. short or D.LevelText(s) or SOURCE_WORDS[s.source] or "Spotted nearby"
	end
	line = line:upper()
	if not InCombatLockdown() then
		local hinted = line .. "  \194\183  CLICK TO TARGET"
		if Fits(hinted) then return hinted end
	end
	if short and not Fits(line) then return short:upper() end
	return line
end

local drainFrame = CreateFrame("Frame")
local drainDriver = Shy.Driver(drainFrame, "scanner: head drain", function()
	if T.asleep or not current then return false end
	local now = GetTime()
	local hold = math.max(3, (T.db and T.db.hold) or 14)
	local left = endsAt - now
	if left <= 0 then
		HeadAlert.DismissVoice()
		return false
	end
	if Shy.Notices and Shy.Notices.Share then
		Shy.Notices.Share(VOICE_ID, math.max(0, math.min(1, left / hold)))
	end
	if headClick and headClick:IsShown() and not InCombatLockdown() then
		SyncHeadSecure()
	end
	return true
end)

function HeadAlert.DismissVoice()
	current = nil
	if seatPortrait then seatPortrait:Set(nil) end
	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice(VOICE_ID, nil)
	end
	RefreshNoticeBadge()
	SyncHeadSecure()
	if ns.ArmDirty then ns.ArmDirty() end
end

local function PlaySightingSound()
	local key = T.db and T.db.sound or "raid"
	local kit = SOUNDS[key]
	if kit and PlaySound then
		pcall(PlaySound, kit, "Master")
	end
	if T.db and T.db.flash and FlashClientIcon then
		pcall(FlashClientIcon)
	end
end

function HeadAlert.Trigger(s)
	if T.asleep or not s then return end
	PlaySightingSound()
	current = s
	local hold = math.max(3, (T.db and T.db.hold) or 14)
	endsAt = GetTime() + hold
	local isQuest = s.kind == "quest" or s.kind == "starter"
	local tone = isQuest and C.alert or RARE_TONE

	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice(VOICE_ID, {
			priority = VOICE_PRIORITY,
			seat = BuildSeat,
			color = tone,
			arc = true,
			pulse = true,
			title = s.name,
			titleColor = WHITE,
			right = D.ShortLevel(s),
			under = function() return UnderLine(s) end,
			told = true,
			click = function(button)
				if button == "RightButton" then
					ShowSightingMenu(Shy.Notices.Plate() or UIParent, s)
				else
					LeadToSighting(s)
				end
			end,
			menu = function(root)
				if s.map and s.x and s.y then
					root:CreateButton("Take me there", function() LeadToSighting(s) end)
				end
				root:CreateButton("Mute " .. s.name, function()
					T:SetMuted(s.id, true)
					HeadAlert.DismissVoice()
				end)
				root:CreateButton("Dismiss", function() HeadAlert.DismissVoice() end)
			end,
			hover = function(owner)
				local content = HeadAlert.HoverContent(s)
				if content then Shy.Hover.Show(owner, content, { side = "BOTTOM" }) end
			end,
		})
	end

	if seatPortrait then
		seatPortrait:Set({ unit = s.unit, creature = s.id, display = s.display })
	end
	UpdateSeatVisuals()
	RefreshNoticeBadge()
	C_Timer.After(0, SyncHeadSecure)
	drainDriver:Wake()
	if ns.ArmDirty then ns.ArmDirty() end
end
ns.HeadAlert = HeadAlert.Trigger

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")   -- just before combat lockdown
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		-- In combat it couldn't be hidden once the sighting's time is up.
		if headClick then headClick:Hide() end
	elseif clickDirty or current then
		SyncHeadSecure()
	end
	-- "Click to target" shows only out of combat.
	if current and Shy.Notices and Shy.Notices.Said then Shy.Notices.Said(VOICE_ID) end
end)

Shy:On("SHY_HEAD", function()
	if current then SyncHeadSecure() end
end)
Shy:On("SHY_HUD_MOVED", function() if current then SyncHeadSecure() end end)
Shy:On("SHY_HUD_LAYOUT", function() if current then SyncHeadSecure() end end)

ns.OnSleep(function()
	HeadAlert.DismissVoice()
	if Shy.Notices and Shy.Notices.Clear then Shy.Notices.Clear(NOTICE_ID) end
end)
