-- The waypoint arrow, and /way. It's drawn in the head at the top of the screen (Shy.Notices.Voice), or in a separate
-- movable box if there's no head.
--
--   ns.Arrow.Point(place)              -- see the comment above it for the fields
--   ns.Arrow.ToStop(stop)              -- follows a route stop until it's gone
--   ns.Arrow.Clear()
--   ns.Arrow.Target()                  -- current target or nil
--   ns.Arrow.Astray()                  -- whether it points somewhere else than your current step
--   ns.Arrow.Back()                    -- clears that target, so that it points at your step again
--   ns.Arrow.Pieces()                  -- the box's parts: box, dial, title, sub
--   ns.Arrow.Seat()                    -- the head's parts, or nil
--   ns.Arrow.Sample(parent, widest)    -- a picture of the arrow, with :Set(on). `widest` limits the text's width
--
-- The hand points along the path on the map (W.Heading), so it turns with each bend. A smaller marker on the ring
-- points straight at the target when that's a different direction.
-- In the area where a quest objective is found (stop.among), or within ARRIVED yards of any other stop, there's
-- nowhere to point. The hand hides and an icon of what to do there replaces the yards.
--
--   /way 45.2 33.1 [name]            current map
--   /way Darnassus 45.2 33.1 [name]  another zone (or #1457, a map ID)
--   /way clear
-- A /way target is saved per character until you reach or clear it. It also sets the game's waypoint.

local ADDON, ns = ...
local T = ns.T
local W, R = ns.World, ns.Route
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors

local A = {}
ns.Arrow = A

local MEDIA = Shy.MEDIA
local UNITS = 10000
local DIAL, DIAL_ART = 46, 56        -- the ring, and the size of its texture (the same in ShyCore's Hover.lua)
local FACE_INNER = 40                -- the face inside the ring
local HAND_ART = 64                  -- the hand's texture, which reaches past the ring
local POINT, PLAQUE = 8, 23          -- the plaque behind the name: width of its pointed end, height
local LIGHT = 12                     -- height of the plaque's top light (the same in ShyCore's Hover.lua)
local WIDTH = 196
local OFF = 0.35                     -- alpha of A.Sample's picture while the arrow is off
local SAMPLE = { title = "Your next step", sub = "The zone and the place", yards = "120", turn = -0.7, heading = 0.35 }
local HEADING_ALPHA = 0.85           -- alpha of the small marker
local APART = math.rad(25)           -- the small marker shows once it's this far from the hand
local FADE = 8                       -- how fast it fades, as a share a second
local ARRIVED = 10                   -- yards
local EVERY = 0.2                    -- seconds between distance updates

local box, dial, title, sub
local target                         -- made in A.Point
local held                           -- your own target, kept while an urgent stop (your body, as a ghost) has the arrow
local since = 0
local drivers = {}                   -- the box's and the head's. They stop while nothing changes
local Busy

-- While you stand still the drivers stop. If a path or a portrait is still loading, LookLater wakes them for one
-- frame every EVERY seconds. `looking`: one is scheduled. `glance`: the GetTime() of that frame. Step then only checks
-- what's loading, and doesn't ask for your position.
local looking, glance = false, nil

-- Call when anything the arrow shows changed. The drivers run and update on the next frame.
local function Wake()
	glance = nil
	since = EVERY
	for _, driver in ipairs(drivers) do driver:Wake() end
end

local function LookAgain()
	looking = false
	if Shy.Moving() then
		since = EVERY
	else
		glance = GetTime()
	end
	for _, driver in ipairs(drivers) do driver:Wake() end
end
local function LookLater()
	if looking then return end
	looking = true
	C_Timer.After(EVERY, LookAgain)
end

local function Words(parent, size, color, named)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFontObject(named and UI.TitleFont(size) or UI.TextFont(size))
	UI.Follow(fs)
	Shy.Theme.Wear(fs)
	UI.Ink(fs, color or C.text)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- Whether `place` (the target by default) is on your continent, so its distance can be measured.
local function Near(place)
	place = place or target
	return place.north ~= nil and W.Known() and place.continent == W.continent
end

local function Yards(place)
	place = place or target
	return Near(place) and W.Between(W.north, W.west, place.north, place.west) or nil
end

-- Text is updated five times a second, so the last strings are kept here and only remade when something changed.
local shown = {}
local function Far(yards)
	local key = yards >= 1000 and -math.floor(yards / 100 + 0.5) or math.floor(yards + 0.5)
	if shown.key ~= key then
		shown.key, shown.far = key, yards >= 1000 and ("%.1fk"):format(yards / 1000) or ("%d"):format(key)
	end
	return shown.far
end

-- Turns the hand to `turn` and the small marker to `heading`, in radians. A nil `turn` hides the hand. Without
-- `elapsed` the marker shows at once instead of fading.
-- Runs every frame, so it sets only what changed (dial.aimed holds the last values). Returns whether anything did.
local HAIR = 0.002                   -- radians. Smaller turns are skipped
local function Aim(dial, turn, heading, elapsed)
	local aimed = dial.aimed
	if not aimed then
		aimed = {}
		dial.aimed = aimed
	end
	local moved = false
	local on = turn ~= nil
	if aimed.on ~= on then
		aimed.on, aimed.turn = on, nil
		dial.hand:SetShown(on)
		dial.beam:SetShown(on)
	end
	if turn and (aimed.turn == nil or math.abs(aimed.turn - turn) > HAIR) then
		aimed.turn, moved = turn, true
		dial.hand:SetRotation(turn)
		dial.beam:SetRotation(turn)
	end
	local apart = turn ~= nil and heading ~= nil and math.abs((heading - turn + math.pi) % (2 * math.pi) - math.pi) > APART
	local want = apart and 1 or 0
	local alpha = dial.headingAlpha or 0
	if alpha ~= want then
		alpha = elapsed and alpha + (want - alpha) * math.min(1, elapsed * FADE) or want
		if math.abs(alpha - want) < 0.02 then alpha = want end
		dial.headingAlpha = alpha
		dial.heading:SetAlpha(alpha)
		moved = true
	end
	local showing = alpha > 0
	if aimed.heading ~= showing then
		aimed.heading, aimed.bearing = showing, nil
		dial.heading:SetShown(showing)
	end
	if heading and showing and (aimed.bearing == nil or math.abs(aimed.bearing - heading) > HAIR) then
		aimed.bearing, moved = heading, true
		dial.heading:SetRotation(heading)
	end
	return moved
end

-- The zone's name, or the text a stop from another addon sets instead (`say`).
local function Where(place)
	return place.say or W.MapName(place.map) or ""
end

-- "437 yd  ·  Teldrassil"
local function Away(yards, place)
	local where, far = Where(place), Far(yards)
	if shown.awayFar ~= far or shown.where ~= where then
		shown.awayFar, shown.where = far, where
		shown.away = far .. " yd" .. (where ~= "" and ("  \194\183  " .. where) or "")
	end
	return shown.away
end

-- What a stop is for, the same as on the card. Returns the icon that fills the dial when you arrive
-- (ns.SeatEmblem), its color, then the kind and tone for the small icon on the head's circle (ns.CreateMark).
local function Emblem(stop)
	local sign, tone = ns.StopSign(stop)
	if not sign then
		-- A stop that's only a place to go.
		local kind = ns.StopMark(stop)
		if kind == "fly" then return "flight", ns.SignColor("flight"), kind end
		-- The zone mark is a map pin with a count, so the guide's mark is used here.
		if kind == "zone" then return "go", ns.ToneColor("go"), "guide" end
		if kind == "guide" or kind == "errand" or kind == "way" then return "go", ns.ToneColor("go"), kind end
		return nil
	end
	if sign == "goal" then return ns.ToneSign(tone), ns.ToneColor(tone), sign, tone end
	if sign == "found" then return "find", ns.ToneColor("find"), sign end
	if sign == "pickup" then return "!", ns.MARK.gold, sign end
	if sign == "turnin" then return "?", ns.MARK.gold, sign end
	local cell = sign == "fly" and "flight" or sign
	local color = ns.SignColor(cell)
	if color then return cell, color, sign end
	return nil
end

-- The objective a stop is for, or nil: { name, count = "0/1" or nil, several = the quest has more than one,
-- creature = an NPC ID for the portrait, shade = its color }.
local function Leading(stop)
	local action = stop and stop.kind == "goal" and stop.objective and stop.actions and stop.actions[1]
	local goal = action and ns.Log.Has(action.id) and ns.Log.Goals(action.id)[stop.objective]
	if not (goal and goal.text and goal.text ~= "") then return nil end
	local source = stop.source
	local one = ns.Objective(action.id, stop.objective)
	local name = (goal.text:gsub("^%s*%d+/%d+%s+", ""):gsub("%s*:%s*%d+/%d+%s*$", ""))
	return { name = name, count = (goal.need or 0) > 0 and ("%d/%d"):format(goal.have or 0, goal.need) or nil, several = one ~= nil,
		shade = one and one.shade or nil,
		creature = source and (source.how == "kill" or source.how == "drops") and source.id or nil }
end

-- The arrow's title: the objective if the quest has several, else the card's title.
local function Named(stop, leading)
	if leading and leading.several then
		return leading.name .. (leading.count and ("  " .. UI.Wrap(C.dim, leading.count)) or "")
	end
	return (R.Describe(stop))
end

-- The creature's portrait, shown in the circle in the area where you find it. Models can't be masked, so the circle is
-- built from strips, each with a model clipped by its frame (Shy.Head.Strips). Until every strip has loaded, the
-- icon shows instead.
local HEAD = { r = 19, R = 21.5 }    -- half the model's width, and the circle's radius (its edge is under the ring)
local PATIENCE = 1.0                 -- seconds to wait before trying the display ID alone
local function Loaded(self)
	self.loaded = true
	self:SetPortraitZoom(0.9)
	self:SetFacing(0)
	self:SetAlpha(1)
end
local function Portrait(frame, d)
	local host = CreateFrame("Frame", nil, frame)
	host:SetSize(2 * HEAD.R, 2 * HEAD.R)
	host:SetPoint("CENTER")
	host:SetFrameLevel(frame:GetFrameLevel() + 1)
	host:Hide()
	local head = { host = host }
	for i, band in ipairs(Shy.Head.Strips(HEAD.r, HEAD.R)) do
		local clip = CreateFrame("Frame", nil, host)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(host:GetFrameLevel())
		clip:SetPoint("BOTTOMLEFT", host, "CENTER", -band[3], band[1])
		clip:SetPoint("TOPRIGHT", host, "CENTER", band[3], band[2])
		local model = CreateFrame("PlayerModel", nil, clip)
		model:SetFrameLevel(host:GetFrameLevel())
		model:SetPoint("TOPLEFT", host, "CENTER", -HEAD.r, HEAD.r - 1)
		model:SetPoint("BOTTOMRIGHT", host, "CENTER", HEAD.r, -HEAD.r - 1)
		model:SetScript("OnModelLoaded", Loaded)
		head[i] = model
	end
	d.portrait = head
end

-- Starts loading a strip's model. Follow returns whether it has loaded.
local function Ask(model, creature, display)
	model.loaded, model.asked = false, GetTime()
	model:SetAlpha(0)
	model:ClearModel()
	model.display = display or nil
	if creature then model:SetCreature(creature, display or 0) end
end
local function Follow(model)
	if model.loaded then return true end
	-- Some models load without OnModelLoaded firing.
	local ok, file = pcall(model.GetModelFileID, model)
	if ok and type(file) == "number" and file > 0 then
		Loaded(model)
	elseif model.display and GetTime() - model.asked > PATIENCE then
		-- SetCreature loads nothing for a creature the client hasn't seen yet.
		local display = model.display
		model.display = nil
		model:ClearModel()
		model:SetDisplayInfo(display)
	end
	return model.loaded == true
end

-- Shows `creature`'s portrait, or none for nil. Returns whether it has loaded.
local function Face(d, creature)
	local head = d.portrait
	if not head then return false end
	if head.creature ~= creature then
		head.creature = creature
		local display = creature and ns.Data.Look("n", creature)
		for _, model in ipairs(head) do Ask(model, creature, display) end
	end
	head.host:SetShown(creature ~= nil)
	d.loading = false
	if not creature then return false end
	local all = true
	for _, model in ipairs(head) do
		if not Follow(model) then all = false end
	end
	d.loading = not all
	return all
end

-- Fills the box's dial with the icon `sign`, or shows the yards again for nil. Returns whether there's an icon.
-- `words` and `ink` are the line under the name and its color. nil `words` leaves the line alone.
local function Found(d, under, sign, _, words, ink)
	d.mark:SetShown(sign ~= nil)
	d.yards:SetShown(sign == nil)
	d.unit:SetShown(sign == nil)
	UI.Ink(under, ink or C.dim)
	if sign ~= d.among then
		d.among = sign
		if sign then ns.SeatEmblem(d.mark, sign, DIAL, d.face) end
	end
	if sign and words then under:SetText(words) end
	return sign ~= nil
end

-- target.among, or nil if you're on another level, such as above the cave.
local function Among(t)
	local among = t.among
	if among and t.about and ns.OnItsLevel and not ns.OnItsLevel(t.about) then return nil end
	return among
end

-- Returns the icon to show here, its color, and the line under the name with its color. nil while there's still
-- somewhere to point. The line is nil at an ordinary stop.
local lighter = setmetatable({}, { __mode = "k" })   -- color -> a lighter one for text
local function Here(yards)
	local among = Among(target)
	if among then
		-- With several objectives, there is one color per objective.
		local leading = target.leading
		local own = leading and leading.several and leading.shade
		if own then
			local light = lighter[own]
			if not light then
				light = { own[1] + (1 - own[1]) * 0.35, own[2] + (1 - own[2]) * 0.35, own[3] + (1 - own[3]) * 0.35 }
				lighter[own] = light
			end
			return ns.ToneSign(among), own, target.found or "Found around here", light
		end
		return ns.ToneSign(among), ns.ToneColor(among), target.found or "Found around here", C.good
	end
	if target.sign and yards and yards <= ARRIVED then return target.sign, target.hue end
	return nil
end

-- On a boat, zeppelin, tram or flight there's nowhere to point, so the arrow shows the ride instead. Returns its icon,
-- color, name ("Zeppelin to Undercity") and the time left as text. nil on foot.
local carried                        -- whether you're on a ride, as of the last update
local lead                           -- the ride's name, shown as the title
local function Aboard()
	local ride = Shy.Way.Riding()
	local label, _, share, said
	local sign
	if ride then
		label, _, share, said = Shy.Way.RideLeft()
		local look = label and Shy.Way.RIDES[ride.by]
		sign = label and (look and look.sign or "flight") or nil
	elseif UnitOnTaxi("player") then
		label, _, share, said = Shy.Way.Flight.Left()
		sign = label and "flight" or nil
	end
	carried = sign ~= nil
	lead = sign and label or nil
	if not sign then return nil end
	return sign, ns.SignColor(sign), label, said
end

-- The line under the ride's name: "Lands in about 2:24", or the next stop of a boat that makes one on the way.
local function Landing(said)
	local way = Shy.Way
	local halt = way.RideHalt and way.RideHalt()
	if halt and not halt.off then
		local name = halt.stop.name or ""
		local goal = halt.goal == true
		if shown.landKind ~= 1 or shown.landA ~= name or shown.landB ~= goal then
			shown.landKind, shown.landA, shown.landB = 1, name, goal
			shown.landOut = "At " .. name .. (goal and ". Stay aboard" or ". Get off or stay on")
		end
		return shown.landOut
	end
	local stop, seconds = way.RideNext and way.RideNext()
	if stop and seconds then
		local name = stop.name or ""
		local sec = math.floor(seconds)
		if shown.landKind ~= 2 or shown.landA ~= name or shown.landB ~= sec then
			shown.landKind, shown.landA, shown.landB = 2, name, sec
			shown.landOut = ("Stops at %s in %d:%02d"):format(name, math.floor(sec / 60), sec % 60)
		end
		return shown.landOut
	end
	local words = said or "Aboard"
	if shown.landKind ~= 3 or shown.landA ~= words then
		shown.landKind, shown.landA, shown.landB = 3, words, nil
		local out = words
		if out:match("^%d+:%d%d$") or out:match("^about %d+:%d%d$") then out = "Lands in " .. out end
		shown.landOut = (out:gsub("^%l", string.upper))
	end
	return shown.landOut
end

-- After a ride, the line says "Landed" or "Off the boat" for a moment.
local OFF_SAID = 4                   -- seconds
local off                            -- { text, color, till }
local riding                         -- the current ride (SHY_RIDE)
local function OffDone()
	shown.offWaits = false
	if off and GetTime() >= off.till then off = nil end
	Wake()
end
local function ScheduleOff()
	if shown.offWaits or not off then return end
	local left = off.till - GetTime()
	if left <= 0 then
		off = nil
		return
	end
	shown.offWaits = true
	C_Timer.After(left, OffDone)
end
local function JustOff()
	if off and GetTime() < off.till then return off.text, off.color end
	off = nil
	return nil
end

local function Ride(d, under)
	local sign, color, _, said = Aboard()
	if not sign then return false end
	return Found(d, under, sign, color, Landing(said))
end

-- Writes the title, in smaller text if it's too long for the plaque. Write calls it five times a second.
local function Title(fs, text)
	if fs.said == text then return end
	fs:SetText(text)
	local room = fs:GetWidth()
	UI.FitWords(fs, room)
	fs.said = room > 0 and text or nil   -- without a width yet, it's measured again next time
end

local function Write()
	if not (box and target) then return end
	if Ride(dial, sub) then
		Title(title, lead)
		return
	end
	Title(title, target.title)
	local yards = Yards()
	Found(dial, sub, Here(yards))
	if Face(dial, Among(target) and target.leading and target.leading.creature or nil) then dial.mark:Hide() end
	if Among(target) then return end
	local offText, offColor = JustOff()
	if offText then
		dial.yards:SetText(yards and Far(yards) or "?")
		sub:SetText(offText)
		UI.Ink(sub, offColor)
		return
	end
	if yards then
		dial.yards:SetText(Far(yards))
		sub:SetText(Where(target))
	else
		dial.yards:SetText("?")
		sub:SetText(Where(target) .. (W.Known() and "  (another continent)" or ""))
	end
	-- The spell to cast near a cliff to jump off or water to walk on.
	local cue = yards and ns.Glide and ns.Glide.Cue(target.continent, target.north, target.west, target.floor, target.up)
	if cue then
		sub:SetText(cue.icon and (ns.Glide.IconText(cue.icon, 12) .. " " .. cue.text) or cue.text)
		UI.Ink(sub, cue.on and C.good or C.alert)
	end
end

-- Whether the game's waypoint is still the one /way set.
local function OurPin()
	if not (target and target.pin) then return false end
	local point = Shy.Waypoint.Get()
	if not point or point.uiMapID ~= target.map then return false end
	-- Read x and y directly. A waypoint set from a chat link has a plain table here, without GetXY.
	local pos = point.position
	local x, y = pos and pos.x, pos and pos.y
	if not (x and y) then return false end
	return math.abs(x * UNITS - target.x) < 2 and math.abs(y * UNITS - target.y) < 2
end

-- Following: the arrow stays up and points at your current step. A /way target or a stop you pick takes the arrow
-- until you reach or clear it. In guided modes (Zone, Guide, a dungeon run) it follows unless you turned it off
-- (ns.char.arrowOff). With only your quests, it follows once you turn it on (ns.char.arrow).
local ToLead

local function Guided()
	return T.db ~= nil and T:QuestStyle() ~= "quests"
end

function A.Following()
	local char = ns.char
	if char == nil then return false end
	return char.arrow == true or (Guided() and not char.arrowOff)
end

-- Fills the card again when A.Astray changes, because its header has the way back (ns.WayBack). On the next frame,
-- because the arrow can change while the route is being built.
local function TellCard(before)
	if A.Astray() == before then return end
	C_Timer.After(0, function() if ns.ApplyCard then ns.ApplyCard() end end)
end

function A.Clear()
	if not target then return end
	local before = A.Astray()
	local was = target
	if OurPin() then Shy.Waypoint.Clear() end
	target = nil
	ns.char.way = nil
	if box then Shy.HUD.Update(box) end
	A.Voice()
	if A.Following() and not was.lead then ToLead() end
	TellCard(before)
end

-- A target can belong to something on your route: `owner` names it ("errand:bank", "plan:3"), and `release` removes
-- it from the route when you clear the arrow. When the route removes it first, it calls A.Let(owner), which clears the
-- arrow without calling `release`.
local function Released()
	local release = target and target.release
	if target then target.release = nil end
	return release
end

function A.Let(owner)
	if owner and held and held.owner == owner then
		if held.typed then ns.char.way = nil end
		held = nil
	end
	if not (owner and target and target.owner == owner) then return end
	target.release = nil
	A.Clear()
end

-- Clears the arrow and removes what it was for from the route.
local function Dropped()
	local release = Released()
	A.Clear()
	if release then release() end
end

-- Hides the arrow and stops following. In guided modes it only clears your own waypoint and goes back to your step.
local function PutAway()
	ns.char.arrow = nil
	held = nil
	if not (A.Following() and target and target.lead) then Dropped() end
	if ns.ApplyCard then ns.ApplyCard() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function A.Target()
	return target
end

-- True while a target of yours has the arrow, unless it is the stop the route leads to anyway. False while the arrow
-- doesn't follow your steps, because there is nothing to go back to then.
function A.Astray()
	if not target or target.lead or not A.Following() then return false end
	local lead = R.stops[1]
	return not (lead and target.key and ns.CardHover and ns.CardHover.Key(lead) == target.key)
end

function A.Back()
	if not A.Astray() then return end
	Dropped()
	if ns.ApplyPins then ns.ApplyPins(true) end
end

function A.Pieces()
	return box, dial, title, sub
end

-- If the target is one you chose, returns its index in your route (0 if it isn't there) and whether the arrow's
-- target needs clearing too. nil otherwise.
local function Yours()
	if not target then return nil end
	local stop = ns.Plan and ns.Plan.Has(target.map, target.x, target.y) or 0
	local own = target.typed or not target.lead
	if stop > 0 or own then return stop, own end
end

local function RemoveWaypoint()
	local stop, own = Yours()
	if not stop then return end
	-- Look the entry up again afterwards. Dropped can remove it and shift the list.
	local entry = stop > 0 and ns.Plan.List()[stop] or nil
	if own then Dropped() end
	local at = entry and ns.Plan.IndexOf(entry)
	if at then ns.Plan.Remove(at) end
end
A.Remove = RemoveWaypoint

-- The right-click menu. In guided modes the arrow can only be turned off in Settings.
local function Menu(root)
	if Yours() then root:CreateButton("Remove my waypoint", RemoveWaypoint):SetIcon(UI.MenuGlyph("back")) end
	if Guided() then return end
	root:CreateCheckbox("Follow my route", A.Following, function() A.Follow(not A.Following()) end)
	root:CreateButton("Hide the arrow", PutAway):SetIcon(UI.MenuGlyph("hide"))
end

local EMPTY = {}
local busy, busyWords = false, nil   -- whether the path is still being found, and Busy()'s text, at the last update
local busySaid                       -- the last such text the head showed
local headed = false                 -- the arrow is in the head
-- Whether the portrait is still loading.
local function Loading(d)
	for _, model in ipairs(d.portrait or EMPTY) do
		if not Follow(model) then return true end
	end
	return false
end
-- On a ride only the time left changes, so the drivers stop and wake every ALOFT seconds.
local ALOFT = 1
local aloftWaits = false
local AloftAgain = Shy.Clocked("arrow: the time left", function()
	aloftWaits = false
	since = EVERY
	for _, driver in ipairs(drivers) do driver:Wake() end
end)
local function Aloft()
	for _, driver in ipairs(drivers) do driver:Rest() end
	if aloftWaits then return end
	aloftWaits = true
	C_Timer.After(ALOFT, AloftAgain)
end

-- The drivers' update. Turns dial `d`'s hand every frame, and calls `write` for the text every EVERY seconds.
-- Returns whether the driver should run next frame. Moving, turning or Wake starts it again.
local function Step(d, elapsed, write)
	if not target then return false end
	if glance == GetTime() then
		-- Standing still: go on only if what's loading changed.
		local words = Busy(W.north, W.west)
		local loading = d.loading == true and Loading(d)
		-- The head waits BUSY_SAID seconds before showing this text.
		local unsaid = headed and words ~= nil and busySaid ~= words
		if words == busyWords and loading == (d.loading == true) and not unsaid then
			if words ~= nil or loading then LookLater() end
			return false
		end
		since = EVERY
	end
	local yards = Yards()
	since = since + elapsed
	local due = since >= EVERY
	if due then
		since = 0
		shown.hasBusy = false
		write()
		busyWords = shown.hasBusy and shown.lastBusy or Busy()
		busy = busyWords ~= nil
	end
	local turn, heading
	if not Among(target) and not carried and yards and yards > ARRIVED then
		turn, heading = W.Heading(target.continent, target.north, target.west, d.keep, elapsed)
	end
	local moved = Aim(d, turn, heading, elapsed)
	if due and yards and yards <= ARRIVED and not target.following then
		-- Reached. A target that follows a route stop stays until the route removes the stop.
		local name = target.title
		Dropped()
		T:Print((A.Following() and "reached |cffffffff%s|r. The arrow points at your step again." or "reached |cffffffff%s|r, arrow hidden."):format(name))
		return false
	end
	if carried and not moved then
		Aloft()
		return false
	end
	if off ~= nil then
		if GetTime() < off.till then ScheduleOff() else off = nil end
	end
	if moved or carried then return true end
	if busy or d.loading == true then LookLater() end
	return false
end

local function Tick(elapsed)
	return Step(dial, elapsed, Write)
end

local plaques = setmetatable({}, { __mode = "k" })
-- Font strings to restyle when the theme changes. Some looks set a different font and colors (UI.LookLetters).
local lettered = setmetatable({}, { __mode = "k" })   -- font string -> { size, role, named }
local function Letter(fs)
	local how = lettered[fs]
	local letters = UI.LookLetters()
	if letters then
		fs:SetFont(letters.file, how.size, "")
		UI.Ink(fs, how.role == "title" and letters.title or letters.under)
	else
		fs:SetFontObject(how.named and UI.TitleFont(how.size) or UI.TextFont(how.size))
		UI.Ink(fs, how.role == "title" and C.text or C.dim)
	end
	fs.said = nil   -- Title measures the text again in the new font
end
-- A hidden plaque is redrawn when it's next shown.
Shy:On("SHY_THEME", function()
	for plaque in pairs(plaques) do
		local Again = Shy.Top.Make.Look
		if not (plaque.owner and Shy.WhenSeen(plaque.owner, plaque, Again)) then Again(plaque) end
	end
	for fs in pairs(lettered) do Letter(fs) end
end)
-- Draws the arrow on `f` (WIDTH by DIAL + 2). Returns the dial, the name, the line under it and the plaque.
local function Draw(f)
	local plaque = { strip = f:CreateTexture(nil, "ARTWORK", nil, -2), point = f:CreateTexture(nil, "ARTWORK", nil, -2) }
	UI.Mipped(plaque.strip, MEDIA .. "HoverPlaqueMid")
	UI.Mipped(plaque.point, MEDIA .. "HoverPlaqueEnd")
	plaque.point:SetSize(POINT, PLAQUE)
	plaque.point:SetPoint("TOPRIGHT", 0, -2)
	plaque.strip:SetPoint("TOPLEFT", DIAL / 2, -2)
	plaque.strip:SetPoint("BOTTOMRIGHT", plaque.point, "BOTTOMLEFT")
	plaque.light = f:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(plaque.light, MEDIA .. "HoverLight")
	plaque.light:SetHeight(LIGHT)
	plaque.light:SetPoint("TOPLEFT", DIAL - 4, -2)
	plaque.light:SetPoint("TOPRIGHT", plaque.point, "TOPLEFT", 2, 0)
	UI.Tint(plaque.light, Theme.Accent)
	UI.LookLight(plaque.light)
	-- Every look but Forged replaces the plaque with a different material (Top.lua).
	local Make = Shy.Top and Shy.Top.Make
	if Make and Make.Material then
		plaque.mid = plaque.strip
		plaque.tail = plaque.point
		-- Taller than the plaque, so it covers the line under the name too.
		local area = CreateFrame("Frame", nil, f)
		area:SetPoint("TOPLEFT", plaque.strip, "TOPLEFT")
		area:SetPoint("RIGHT", plaque.point, "RIGHT")
		area:SetPoint("BOTTOM", f, "BOTTOM", 0, 1)
		Make.Material(f, plaque, area)
		Make.Look(plaque)
		plaques[plaque] = true
	end

	local d = CreateFrame("Frame", nil, f)
	d:SetSize(DIAL, DIAL)
	d:SetPoint("TOPLEFT", 0, -1)
	d.face = d:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(d.face, MEDIA .. "Dial")
	d.face:SetSize(DIAL_ART, DIAL_ART)
	d.face:SetPoint("CENTER")
	UI.Tint(d.face, Theme.skin.metal)
	d.weave = Shy.Skin.Weave(d, FACE_INNER, "ARTWORK", 0)
	Shy.Skin.WeaveTint(d.weave, Theme.skin.metal)
	-- The hand's glow. It turns with the hand.
	d.beam = d:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(d.beam, ns.MEDIA .. "ArrowBeam")
	d.beam:SetSize(DIAL_ART, DIAL_ART)
	d.beam:SetPoint("CENTER")
	UI.Tint(d.beam, C.hot)
	UI.LookLight(d.beam)
	-- The small marker, drawn under the hand.
	d.heading = d:CreateTexture(nil, "OVERLAY", nil, -1)
	UI.Mipped(d.heading, ns.MEDIA .. "ArrowGoal")
	d.heading:SetSize(HAND_ART, HAND_ART)
	d.heading:SetPoint("CENTER")
	UI.Tint(d.heading, Theme.Accent, HEADING_ALPHA)
	d.heading:SetAlpha(0)
	d.heading:Hide()
	d.keep = {}
	d.hand = d:CreateTexture(nil, "OVERLAY")
	UI.Mipped(d.hand, ns.MEDIA .. "ArrowHand")
	d.hand:SetSize(HAND_ART, HAND_ART)
	d.hand:SetPoint("CENTER")
	UI.Tint(d.hand, C.hot)
	d.yards = Words(d, 12, C.head, true)
	d.yards:SetJustifyH("CENTER")
	d.yards:SetPoint("CENTER", 0, 3)
	d.unit = Words(d, 8, C.dim)
	d.unit:SetText("YARDS")
	d.unit:SetPoint("TOP", d.yards, "BOTTOM", 0, 0)
	d.mark = d:CreateTexture(nil, "OVERLAY")   -- ns.SeatEmblem sizes and places it
	d.mark:Hide()
	UI.Concentric(d.face, d.weave, d.beam, d.heading, d.hand, d.mark)
	Portrait(d, d)

	-- Leaves room for the hand when it points right.
	local name = Words(f, 13, C.text, true)
	name:SetPoint("LEFT", plaque.strip, "LEFT", DIAL / 2 + 10, 0)
	name:SetPoint("RIGHT", plaque.point, "LEFT", -2, 0)
	local under = Words(f, 10, C.dim)
	under:SetPoint("TOPLEFT", f, "TOPLEFT", DIAL + 6, -(PLAQUE + 5))
	under:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	lettered[name] = { size = 13, role = "title", named = true }
	lettered[under] = { size = 10, role = "under" }
	Letter(name)
	Letter(under)
	return d, name, under, plaque
end

-- The arrow in the head (Shy.Notices.Voice). The hand turns in the head's circle, with the stop's icon at its lower
-- right. The head's plate shows the title and one line, usually the yards and the zone. The box is hidden.
local POINT_ART = 26                 -- size of the hand (ArrowPoint is 52 texels)
local TAG, TAG_AT = 18, 16           -- the stop's icon: its size, and how far right and down of the middle

local function Headed()
	return Shy.Notices ~= nil and Shy.Notices.Voice ~= nil
end

local seat                           -- the parts in the head's circle (Seated)
local saying = ""                    -- the line under the title
local voice
local deed                           -- the first stop, if you do it where you are, such as using your hearthstone

-- For tests and drawings.
function A.Seat()
	return seat
end

-- Upper-cases a-z but leaves these escape codes alone. In capitals they'd break.
local ESCAPES = { "|T.-|t", "|A.-|a", "|c%x%x%x%x%x%x%x%x", "|r", "|n", "||" }
local Upper
function Upper(text)
	if issecretvalue(text) then return text end
	local out, at = {}, 1
	while true do
		local from, to
		for _, pattern in ipairs(ESCAPES) do
			local s, e = text:find(pattern, at)
			if s and (not from or s < from) then from, to = s, e end
		end
		if not from then break end
		out[#out + 1] = text:sub(at, from - 1):gsub("[a-z]+", string.upper)
		out[#out + 1] = text:sub(from, to)
		at = to + 1
	end
	out[#out + 1] = text:sub(at):gsub("[a-z]+", string.upper)
	return table.concat(out)
end
ns.Upper = Upper      -- Route.lua measures the head's line with it

Shy:On("SHY_THEME", function()
	if seat then seat.told = nil end
	Wake()
end)
-- A path was found.
Shy:On("SHY_TERRAIN", function()
	if target and not carried then Wake() end
end)
-- ShyWay's progress on the way to the target, for the line under the title.
Shy:On("SHY_JOURNEY", function(to, journey, state)
	if not (target and target.about and target.about.finding and to and to.world == target.continent) then return end
	if not target.north or math.abs(to.north - target.north) > 1 or math.abs(to.west - target.west) > 1 then return end
	target.working = state == "working" and R.Doing(journey, true) or nil
	Wake()
end)

-- Upper with the last result kept, since the text rarely changes.
local lined = {}
local function Line(text)
	if issecretvalue(text) then return text end
	if lined.text ~= text then lined.text, lined.said = text, Upper(text) end
	return lined.said
end

-- The text while a path is being found, or nil when none is. The head shows it, with its spinner, only after BUSY_SAID
-- seconds, so a quick search doesn't flicker. `north` and `west` are your position. Without them it asks for it.
local BUSY_SAID = 0.3
local busySince
function Busy(north, west)
	-- ShyWay looks for nothing under a loading screen or in a dungeon.
	if not target or Shy.Way.Held() then return nil end
	local about = target.about
	if about and about.finding == true then return target.working or about.doing or "Finding the quickest way" end
	if target.north == nil or target.continent == nil then return nil end
	if not north then north, west = W.Here() end
	local trailing, toward = Shy.Way.Trailing(target.continent, target.north, target.west, north, west)
	if not trailing then return nil end
	if not toward then return "Finding the path" end
	if shown.toward ~= toward then shown.toward, shown.finding = toward, "Finding the path to " .. toward end
	return shown.finding
end

-- WriteHead for a `deed`: its icon fills the circle.
local function WriteDeed(d)
	voice.underColor = nil
	Aim(d, nil)
	Face(d, nil)
	local told = d.told
	if not told then
		told = {}
		d.told = told
	end
	local sign, color = Emblem(deed)
	if not sign then sign, color = "go", ns.ToneColor("go") end
	if told.marked ~= true then
		told.marked = true
		d.mark:SetShown(true)
	end
	if told.sign ~= sign or told.hue ~= C.hot or told.faced ~= false then
		told.sign, told.hue, told.faced = sign, C.hot, false
		ns.SeatEmblem(d.mark, sign, DIAL, d.face)
		UI.Tint(d.face, C.hot)
		Shy.Skin.WeaveTint(d.weave, C.hot)
	end
	if told.tagged ~= false then
		told.tagged = false
		d.tag:SetShown(false)
	end
	local said = deed.deed
	local picture = said.picture and Shy.Art.File(said.picture)
	if picture and ns.Glide then
		if shown.deedPic ~= picture or shown.deedText ~= said.text then
			shown.deedPic, shown.deedText = picture, said.text
			shown.deedOut = ns.Glide.IconText(picture, 11) .. " " .. Line(said.text)
		end
		saying = shown.deedOut
	else
		saying = Line(said.text)
	end
	voice.underColor = color
end

-- Updates the head's circle and the line under the title (`saying`). It runs five times a second, so it sets only what
-- changed (d.told holds the last values).
local function WriteHead()
	local d = seat
	if not d then return end
	if not target then
		shown.hasBusy, shown.lastBusy = true, nil
		if deed then WriteDeed(d) end
		return
	end
	voice.underColor = nil
	local sign, color, label, said = Aboard()
	local yards = Yards()
	local words, ink
	if not sign then sign, color, words, ink = Here(yards) end
	-- There, or on a ride: an icon fills the circle, or the creature's portrait with the ring in the objective's color.
	local there = sign ~= nil
	local among = Among(target)
	local faced = Face(d, not label and among and target.leading and target.leading.creature or nil)
	local told = d.told
	if not told then
		told = {}
		d.told = told
	end
	local marked = there and not faced
	if told.marked ~= marked then
		told.marked = marked
		d.mark:SetShown(marked)
	end
	local hue = there and faced and color or target.color or C.hot
	if told.sign ~= sign or told.hue ~= hue or told.faced ~= faced then
		told.sign, told.hue, told.faced = sign, hue, faced
		if there then ns.SeatEmblem(d.mark, sign, DIAL, d.face) end
		UI.Tint(d.face, hue)
		Shy.Skin.WeaveTint(d.weave, faced and Theme.skin.metal or hue)
	end
	local mark = not label and target.mark or nil
	if mark and (told.mark ~= mark or told.tone ~= target.tone) then
		told.mark, told.tone = mark, target.tone
		d.tag:Set(mark, false, nil, target.tone)
	end
	local tagged = not there and target.mark ~= nil
	if told.tagged ~= tagged then
		told.tagged = tagged
		d.tag:SetShown(tagged)
	end
	if label then
		shown.hasBusy, shown.lastBusy = true, nil
		saying = Line(Landing(said))
		return
	end
	local doing = Busy()
	shown.hasBusy, shown.lastBusy = true, doing
	if not doing then
		busySince, busySaid = nil, nil
	else
		busySince = busySince or GetTime()
		if GetTime() - busySince >= BUSY_SAID then
			saying = Line(doing)
			busySaid = doing
			return
		end
	end
	-- The card says why there's no path and what to do (NoPath.lua).
	local blocked = not there and target.about and target.about.noWay
	if blocked then
		saying = Line(blocked.shut and "You're stuck" or "No path found")
		voice.underColor = C.alert
		return
	end
	if among then
		saying = Line(words or target.found or "Found around here")
		voice.underColor = ink or C.good
		return
	end
	local offText, offColor = JustOff()
	if offText then
		saying = Line(offText)
		voice.underColor = offColor
		return
	end
	if yards then
		saying = Line(Away(yards, target))
	else
		saying = Line(Where(target) .. (W.Known() and "  (another continent)" or ""))
	end
	-- The spell to cast near a cliff to jump off or water to walk on.
	local cue = yards and ns.Glide and ns.Glide.Cue(target.continent, target.north, target.west, target.floor, target.up)
	if cue then
		if shown.cueIcon ~= cue.icon or shown.cueText ~= cue.text then
			shown.cueIcon, shown.cueText = cue.icon, cue.text
			shown.cueOut = cue.icon and (ns.Glide.IconText(cue.icon, 11) .. " " .. cue.text) or cue.text
		end
		saying = shown.cueOut
		voice.underColor = cue.on and C.good or C.alert
	end
	-- A gate you can only open with its lever, in the pass between Loch Modan and the Searing Gorge.
	if yards and target.continent then
		local north, west = W.Here()
		local lever = north and Shy.Way.Lever(target.continent, north, west, target.north, target.west)
		if lever then
			local key = lever.wrong and -1 or lever.pull and -2 or math.floor(lever.yards + 0.5)
			local icon = Shy.Art.File("lever")
			if shown.leverKey ~= key or shown.leverIcon ~= icon then
				shown.leverKey, shown.leverIcon = key, icon
				local said
				if lever.wrong then
					said = "Wrong gate. Use the other lever"
				elseif lever.pull then
					said = "Pull the lever to open the gate"
				else
					said = ("Go to the gate lever  \194\183  %d yd"):format(key)
				end
				shown.leverOut = icon and ns.Glide and (ns.Glide.IconText(icon, 11) .. " " .. Line(said)) or Line(said)
			end
			saying = shown.leverOut
			voice.underColor = C.alert
		end
	end
end
-- WriteHead, then tells the head to read `voice` again if something changed.
local function HeadWrite()
	shown.hasBusy = false
	WriteHead()
	local busy = (shown.hasBusy and shown.lastBusy or Busy()) or false
	if shown.lead ~= lead or shown.saying ~= saying or shown.color ~= voice.underColor or shown.busy ~= busy then
		shown.lead, shown.saying, shown.color, shown.busy = lead, saying, voice.underColor, busy
		if Shy.Notices.Said then Shy.Notices.Said("guide") end
	end
end

-- Draws the arrow in the head's circle. `over` is a frame above the head's ring, for the parts that overlap it.
local function Seated(frame, over)
	local d = { keep = {} }
	d.face = frame:CreateTexture(nil, "ARTWORK", nil, -1)
	UI.Mipped(d.face, MEDIA .. "Dial")
	d.face:SetSize(DIAL_ART, DIAL_ART)
	d.face:SetPoint("CENTER")
	UI.Tint(d.face, C.hot)
	d.weave = Shy.Skin.Weave(frame, FACE_INNER, "ARTWORK", 0)
	Shy.Skin.WeaveTint(d.weave, C.hot)
	-- The stop's icon, at the lower right.
	d.tag = ns.CreateMark(over, TAG)
	d.tag:SetPoint("CENTER", frame, "CENTER", TAG_AT, -TAG_AT)
	d.tag:Hide()
	d.beam = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	d.beam:SetTexture(Shy.Brand.GLOW)
	d.beam:SetSize(DIAL * 0.8, DIAL * 0.8)
	d.beam:SetPoint("CENTER")
	UI.Tint(d.beam, C.hot, 0.35)
	UI.LookLight(d.beam)
	-- The small marker, just outside the ring.
	d.heading = over:CreateTexture(nil, "OVERLAY", nil, -1)
	UI.Mipped(d.heading, ns.MEDIA .. "ArrowBearing")
	d.heading:SetSize(HAND_ART, HAND_ART)
	d.heading:SetPoint("CENTER", frame, "CENTER")
	UI.Tint(d.heading, Theme.Accent)
	d.heading:SetAlpha(0)
	d.heading:Hide()
	d.hand = frame:CreateTexture(nil, "OVERLAY")
	UI.Mipped(d.hand, ns.MEDIA .. "ArrowPoint")
	d.hand:SetSize(POINT_ART, POINT_ART)
	d.hand:SetPoint("CENTER")
	UI.Tint(d.hand, C.hot)
	d.mark = frame:CreateTexture(nil, "OVERLAY", nil, 1)   -- ns.SeatEmblem sizes and places it
	d.mark:Hide()
	UI.Concentric(d.face, d.weave, d.beam, d.heading, d.hand, d.mark)
	Portrait(frame, d)
	return d
end

local function SeatIn(frame, over)
	local d = Seated(frame, over)
	seat, headed = d, true
	if A.inked ~= C.hot then A.inked = nil A.Ink() end
	since = EVERY
	drivers[#drivers + 1] = Shy.Driver(frame, "frame: arrow head", function(elapsed)
		local more = Step(d, elapsed, HeadWrite)
		-- Clear the spinner before the driver stops.
		if not more and shown.busy then HeadWrite() end
		return more
	end, "afoot")
end

voice = {
	priority = 10, arc = true,
	seat = SeatIn,
	-- The head reads these only when HeadWrite calls Shy.Notices.Said, not on its timer.
	told = true,
	title = function() return target and (lead or target.title) or deed and (lead or deed.title) or "" end,
	under = function() return saying end,
	-- Shows the head's spinner.
	busy = function()
		return Busy() or false
	end,
	menu = Menu,
	hover = function(owner)
		if not target and deed and ns.CardHover then ns.CardHover.Beside(owner, deed, "BOTTOM") end
		if not target then return end
		local H = ns.CardHover
		if H and target.key then
			for _, stop in ipairs(R.stops) do
				if H.Key(stop) == target.key then
					if H.Beside(owner, stop, "BOTTOM") then return end
					break
				end
			end
		end
		UI.Tip(owner, "Waypoint", "To " .. target.title .. ".", { side = "BOTTOM" })
	end,
}

Shy:On("SHY_RIDE", function(ride)
	if ride then
		if riding == ride then return end
		riding = ride
	elseif riding then
		local look = Shy.Way.RIDES[riding.by]
		off = { text = "Off the " .. (look and look.word or "ride"):lower(), color = ns.SignColor(look and look.sign or "flight"),
			till = GetTime() + OFF_SAID }
		riding = nil
	else
		return
	end
	Wake()
end)
local flying                         -- where the current flight goes, or true (SHY_FLIGHT)
Shy:On("SHY_FLIGHT", function(flight)
	if flight then
		local to = flight.to or true
		if flying == to then return end
		flying = to
	elseif flying then
		off = { text = "Landed", color = ns.SignColor("flight"), till = GetTime() + OFF_SAID }
		flying = nil
	else
		return
	end
	Wake()
end)

-- Shows the arrow in the head, or removes it with no target. Shy.Notices.Voice lays the plate out again, so it's
-- skipped while the title is the same.
local voiced                         -- the last title
local function Voice()
	if not Headed() then return end
	if target or deed then
		since = EVERY
		Wake()
		HeadWrite()
		local name = lead or (target or deed).title
		if voiced == name and Shy.Notices.Speaking and Shy.Notices.Speaking() == "guide" then return end
		voiced = name
		Shy.Notices.Voice("guide", voice)
	else
		voiced = nil
		Shy.Notices.Voice("guide", nil)
	end
end
A.Voice = Voice

local function Build()
	box = Shy.HUD.Create({
		id = "shyquest-arrow",
		group = "trackers",
		title = "Quest arrow",
		width = WIDTH,
		height = DIAL + 2,
		point = { "TOP", "TOP", 0, -190 },
		shown = function() return target ~= nil and not Headed() end,
		away = Headed,
		-- Its place in the column at the top of the screen (Top.lua).
		top = { order = 30, sample = A.Sample },
	})
	Shy.HUD.Manage(box, box, Menu)
	dial, title, sub = Draw(box)
	if A.inked ~= C.hot then A.inked = nil A.Ink() end

	drivers[#drivers + 1] = Shy.Driver(box, "frame: arrow box", Tick, "afoot")
	UI.Help(box, "Waypoint", function()
		if not target then return nil end
		local more = Yours() ~= nil and " Right-click to remove it." or not Guided() and " Right-click to hide." or ""
		return "To " .. target.title .. ". Drag to move." .. more
	end)
end

local function Show()
	if not box then Build() end
	since = EVERY
	Wake()
	Write()
	Shy.HUD.Update(box)
	Voice()
end

-- The pictures A.Sample returns point at your current step, or show SAMPLE without one.

-- Returns the route's first stop, and the place the arrow would point at or nil.
local function Lead()
	local stop = R.stops[1]
	if not (stop and stop.map and stop.x) then return stop, nil end
	local continent, north, west = W.ToWorld(stop.map, stop.x, stop.y)
	if stop.north then continent, north, west = stop.continent, stop.north, stop.west end
	local among = stop.among and (not ns.OnItsLevel or ns.OnItsLevel(stop)) and stop.among or nil
	return stop, { map = stop.map, x = stop.x, y = stop.y, continent = continent, north = north, west = west, among = among }
end

-- Turns the picture's hand toward `place`, or as in SAMPLE if the distance is unknown. Returns the yards.
local function AimAt(d, place, elapsed)
	local yards = place and Yards(place)
	if yards then
		local turn, heading
		if not place.among and yards > ARRIVED then
			turn, heading = W.Heading(place.continent, place.north, place.west, d.keep, elapsed)
		end
		Aim(d, turn, heading, elapsed)
	else
		Aim(d, SAMPLE.turn, SAMPLE.heading)
	end
	return yards
end

local function BoxSample(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(WIDTH, DIAL + 2)
	local d, name, under = Draw(f)
	local stop, place, clock, built = nil, nil, EVERY, nil

	local function Read()
		stop, place, built = Lead()
		built = R.built
		if place then
			Title(name, (R.Describe(stop)))
			local among = place.among
			if not Found(d, under, among and ns.ToneSign(among), among and ns.ToneColor(among), R.Found(stop) or "Found around here", C.good) then
				under:SetText(Where(place))
			end
		else
			Found(d, under, nil)
			Title(name, SAMPLE.title)
			under:SetText(SAMPLE.sub)
			d.yards:SetText(SAMPLE.yards)
			Aim(d, SAMPLE.turn, SAMPLE.heading)
		end
		clock = EVERY
	end

	f:SetScript("OnUpdate", Shy.Clocked("frame: arrow", function(_, elapsed)
		-- A rebuild can keep the same stop table, so check R.built too.
		if R.stops[1] ~= stop or R.built ~= built then Read() end
		if not place then return end
		local yards = AimAt(d, place, elapsed)
		clock = clock + elapsed
		if clock < EVERY then return end
		clock = 0
		d.yards:SetText(yards and Far(yards) or "?")
	end))

	function f:Set(on)
		self:SetAlpha(on and 1 or OFF)
	end
	f.dial, f.title, f.sub = d, name, under
	Read()
	return f
end

local function HeadSample(parent, widest)
	local d
	local f = Shy.Notices.Picture(parent, { seat = function(frame, over) d = Seated(frame, over) end, widest = widest })
	local stop, place, clock, built = nil, nil, EVERY, nil

	local function Write(yards)
		if not place then
			d.mark:Hide()
			d.tag:Hide()
			UI.Tint(d.face, C.hot)
			Shy.Skin.WeaveTint(d.weave, C.hot)
			f:Say(SAMPLE.title, Upper(SAMPLE.yards .. " yd  ·  " .. SAMPLE.sub))
			return
		end
		local sign, _, mark, tone = Emblem(stop)
		local among = place.among
		local there = among ~= nil or (yards ~= nil and yards <= ARRIVED)
		if among then sign = ns.ToneSign(among) end
		there = there and sign ~= nil
		d.mark:SetShown(there)
		if there then ns.SeatEmblem(d.mark, sign, DIAL, d.face) end
		UI.Tint(d.face, C.hot)
		Shy.Skin.WeaveTint(d.weave, C.hot)
		if mark then d.tag:Set(mark, false, nil, tone) end
		d.tag:SetShown(not there and mark ~= nil)
		local title = (R.Describe(stop))
		if among then
			f:Say(title, Upper(R.Found(stop) or "Found around here"), C.good)
		elseif yards then
			f:Say(title, Upper(Away(yards, place)))
		else
			f:Say(title, Upper(Where(place)))
		end
	end

	f:SetScript("OnUpdate", Shy.Clocked("frame: arrow", function(_, elapsed)
		if R.stops[1] ~= stop or R.built ~= built then
			stop, place = Lead()
			clock, built = EVERY, R.built
		end
		local yards = AimAt(d, place, elapsed)
		clock = clock + elapsed
		if clock < EVERY then return end
		clock = 0
		Write(yards)
	end))

	function f:Set(on)
		self:SetAlpha(on and 1 or OFF)
	end
	f.dial, f.sub = d, f.under
	stop, place = Lead()
	Write(AimAt(d, place))
	return f
end

function A.Sample(parent, widest)
	if Headed() then return HeadSample(parent, widest) end
	return BoxSample(parent)
end

-- Colors the hand: the target's color, or the accent.
function A.Ink()
	local ink = target and target.color or C.hot
	if A.inked == ink then return end
	A.inked = ink
	if dial then
		UI.Tint(dial.hand, ink)
		UI.Tint(dial.beam, ink)
	end
	if seat then
		UI.Tint(seat.hand, ink)
		UI.Tint(seat.beam, ink, 0.35)
	end
end
A.inked = C.hot   -- the color both are drawn in

-- Points the arrow at `place`. Only map, x and y are needed:
--   map, x, y (0-9999), title, color
--   continent, north, west          its world position, if you have it
--   floor, up                       its level (W.Prefer), so the arrow follows the same path as the maps
--   key, about, following           the route stop it follows: CardHover's key, the stop, and true
--   lead                            it's your current step
--   typed                           from /way. It's saved, and sets the game's waypoint
--   among, found, leading           the stop's `among`, R.Found's text, and Leading
--   sign, hue, mark, tone           see Emblem
--   owner, release, plan            see Released. `plan` is the id of its stop on your route
--   say                             shown instead of the zone
--   holding                         it has the arrow only for now, so keep the saved /way and its waypoint
function A.Point(place)
	if not (place and place.map and place.x and place.y) then return false end
	local before = A.Astray()
	-- Clear the last target's waypoint, but not if it's the same place. Clearing it would remove its stop (Plan.lua).
	local same = target and target.map == place.map and math.abs(target.x - place.x) < 2 and math.abs(target.y - place.y) < 2
	if OurPin() and not place.holding and not same then Shy.Waypoint.Clear() end
	local continent, north, west = place.continent, place.north, place.west
	if not north then continent, north, west = W.ToWorld(place.map, place.x, place.y) end
	local sign, hue, mark = place.sign, place.hue, place.mark
	if place.typed and not sign then sign, hue, mark = "go", ns.ToneColor("go"), "guide" end
	target = {
		map = place.map, x = place.x, y = place.y, title = place.title or "Waypoint",
		key = place.key, about = place.about, following = place.following, typed = place.typed, lead = place.lead, among = place.among, found = place.found,
		owner = place.owner, release = place.release, plan = place.plan,
		sign = sign, hue = hue, mark = mark, tone = place.tone, leading = place.leading,
		continent = continent, north = north, west = west, floor = place.floor, up = place.up,
		color = place.color, say = place.say,
	}
	A.Ink()
	if not place.holding then
		ns.char.way = place.typed and { map = place.map, x = place.x, y = place.y, title = target.title, plan = place.plan } or nil
	end
	if place.typed and Shy.Waypoint.Set(place.map, place.x / UNITS, place.y / UNITS) then
		target.pin = true
	end
	Show()
	TellCard(before)
	return true
end

local function Key(stop)
	return ns.CardHover and ns.CardHover.Key(stop) or nil
end

-- The route stop with this key, or nil. A quest's stop gets a new key when it moves, so pass the old stop as `about`
-- to find it anyway.
local function InRoute(key, about)
	if not (key and ns.CardHover) then return nil end
	return ns.CardHover.Follow(about, key)
end

-- A stop's map, x and y. If the data has no map for it (some docks), its spot on the map you're on, or nil.
local function Placed(stop)
	if not stop then return nil end
	if stop.map and stop.x then return stop.map, stop.x, stop.y end
	if not (stop.north and stop.continent and W.Known() and stop.continent == W.continent) then return nil end
	local map = C_Map.GetBestMapForUnit("player")
	if not map then return nil end
	local x, y = Shy.Maps.ToMap(map, stop.continent, stop.north, stop.west)
	if not x or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
	return map, math.floor(x * UNITS + 0.5), math.floor(y * UNITS + 0.5)
end

-- Follows a route stop. Any other stop (a later guide step, a map pin) is just a place. For `owner` and `release`, see
-- Released.
function A.ToStop(stop, owner, release)
	local map, x, y = Placed(stop)
	if not map then return false end
	local key = Key(stop)
	local following = InRoute(key) ~= nil
	local floor, up = W.Prefer(stop)
	local sign, hue, mark, tone = Emblem(stop)
	local leading = Leading(stop)
	return A.Point({ map = map, x = x, y = y, title = Named(stop, leading), key = key, about = following and stop or nil, following = following, leading = leading,
		among = following and stop.among or nil, found = R.Found(stop), sign = sign, hue = hue, mark = mark, tone = tone,
		continent = stop.continent, north = stop.north, west = stop.west, floor = floor, up = up, owner = owner, release = release,
		color = stop.color, say = stop.say })
end

-- Points at your current step, or hides if it has no place.
function ToLead()
	local stop = R.stops[1]
	local map, x, y = Placed(stop)
	local was = deed
	deed = not map and stop and stop.deed and stop or nil
	if map then
		local sign, hue, mark, tone = Emblem(stop)
		local leading = Leading(stop)
		local floor, up = W.Prefer(stop)
		A.Point({ map = map, x = x, y = y, title = Named(stop, leading), key = Key(stop), about = stop, following = true, lead = true, leading = leading,
			among = stop.among, found = R.Found(stop), sign = sign, hue = hue, mark = mark, tone = tone,
			holding = held ~= nil, color = stop.color, say = stop.say,
			continent = stop.continent, north = stop.north, west = stop.west, floor = floor, up = up })
	elseif target and target.lead then
		target = nil
		if box then Shy.HUD.Update(box) end
		Voice()
	elseif not target and (deed or was) then
		Voice()
	end
end

-- The setting's switch. Off works in guided modes too, and leaves a target of your own up.
function A.Follow(on)
	ns.char.arrow = on and true or nil
	ns.char.arrowOff = (not on) or nil
	if on then
		if not (target and target.typed) then ToLead() end
	else
		if target and target.lead then A.Clear() end
		if deed then
			deed = nil
			Voice()
		end
	end
	if ns.ApplyCard then ns.ApplyCard() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function A.Toggle()
	A.Follow(not A.Following())
end

-- For the card's dial: turns the arrow on, or brings it back to your step. Returns whether it did anything.
function A.ToStep()
	if not A.Following() then
		A.Follow(true)
		return true
	end
	if target and target.lead then return false end
	ToLead()
	return true
end

-- What ToStep would do: "on", "step" or nil.
function A.StepWould()
	if not A.Following() then return "on" end
	if target and target.lead then return nil end
	return "step"
end

-- For the key binding (Bindings.xml).
function ShyQuestToggleArrow()
	A.Toggle()
end
BINDING_NAME_SHYQUEST_ARROW = "Show or hide the waypoint arrow"

-- Changing the quest mode can change whether the arrow follows.
ns.OnApply(function()
	if not ns.char then return end
	if A.Following() then
		if not target then ToLead() end
	else
		if target and target.lead then A.Clear() end
		if deed then
			deed = nil
			Voice()
		end
	end
end)

ns.OnRoute(function(rebuilt, measured)
	if not rebuilt then
		-- Which level a stop is on can change as you get near. Keep the same one as the maps.
		local stop = measured and target and target.following and InRoute(target.key, target.about)
		if stop then target.floor, target.up = W.Prefer(stop) end
		if measured and target then Wake() end
		return
	end
	-- Even for the same target, what Busy returns can have changed.
	if target then Wake() end
	-- An urgent first stop, such as your body when you're a ghost, takes the arrow. Your own target gets it back after.
	local lead = R.stops[1]
	local urgent = lead ~= nil and lead.urgent and lead.map ~= nil and lead.x ~= nil
	if urgent and (target or A.Following()) then
		if target and not target.lead then held = target end
		ToLead()
		return
	end
	if held then
		local back = held
		held = nil
		A.Point(back)
	end
	-- `measured.same`: the rebuild changed nothing.
	local same = measured ~= nil and measured.same and target ~= nil
	if A.Following() and (not target or target.lead) then
		if not (same and target.about == lead) then ToLead() end
		return
	end
	if not (target and target.following) or same then return end
	local stop = InRoute(target.key, target.about)
	if not (stop and stop.map and stop.x) then
		A.Clear()
		return
	end
	target.key, target.about = Key(stop), stop
	if stop.map ~= target.map or stop.x ~= target.x or stop.y ~= target.y then
		target.map, target.x, target.y = stop.map, stop.x, stop.y
		target.continent, target.north, target.west = W.ToWorld(stop.map, stop.x, stop.y)
	end
	if stop.north then target.continent, target.north, target.west = stop.continent, stop.north, stop.west end
	target.floor, target.up = W.Prefer(stop)
	target.leading = Leading(stop)
	target.title, target.among, target.found = Named(stop, target.leading), stop.among, R.Found(stop)
	target.sign, target.hue, target.mark, target.tone = Emblem(stop)
	Write()
	Wake()
end, true)

local function Number(text)
	return tonumber((text:gsub(",", "."):gsub("%.$", "")))
end

-- Reads "[zone or #map ID] 45.2 33.1 [name]". "45,2 33,1" and "45.2, 33.1" work too. nil without two numbers from 0
-- to 100.
function A.Parse(text)
	text = strtrim(text or "")
	local id, rest = text:match("^#(%d+)%s+(.+)$")
	if id then text = rest end
	local from, to, a, b = text:find("(%d+[%.,]?%d*)[,%s]+(%d+[%.,]?%d*)")
	if not from then return nil end
	local x, y = Number(a), Number(b)
	if not (x and y) or x > 100 or y > 100 then return nil end
	local zone = strtrim(text:sub(1, from - 1))
	local name = strtrim(text:sub(to + 1))
	return { id = id and tonumber(id) or nil, zone = zone ~= "" and zone or nil, x = x, y = y, name = name ~= "" and name or nil }
end

-- Every map in the world, as { name = lower-case name, map }.
local named

local function Maps()
	if named then return named end
	local top = W.map or C_Map.GetBestMapForUnit("player")
	local info = top and Shy.MapInfo(top)
	while info and info.parentMapID and info.parentMapID > 0 do
		top = info.parentMapID
		info = Shy.MapInfo(top)
	end
	local list = {}
	for _, child in ipairs(top and C_Map.GetMapChildrenInfo(top, nil, true) or {}) do
		if child.name and child.name ~= "" then list[#list + 1] = { name = child.name:lower(), map = child.mapID } end
	end
	if #list > 0 then named = list end
	return list
end

-- Exact name first, then a prefix, then a substring.
function A.MapNamed(text)
	text = text:lower()
	local starts, holds
	for _, entry in ipairs(Maps()) do
		if entry.name == text then return entry.map end
		if not starts and entry.name:sub(1, #text) == text then starts = entry.map end
		if not holds and entry.name:find(text, 1, true) then holds = entry.map end
	end
	return starts or holds
end

local function Usage()
	T:Print("waypoint arrow:")
	print("  /way 45.2 33.1 [name]  - waypoint on the current map")
	print("  /way Darnassus 45.2 33.1 [name]  - in another zone (#1457 for a map ID)")
	print("  /way follow  - keep the arrow up, pointing at your current step")
	print("  /way clear  - hide the arrow")
end

-- The stop on your route with this id, or nil.
local function Planned(id)
	for _, stop in ipairs(ns.Plan and ns.Plan.List() or {}) do
		if stop.id == id then return stop end
	end
end

-- Ties a /way target to its stop on your route, so removing either removes both.
local function Owned(place, id)
	if not id then return place end
	place.plan, place.owner = id, ns.Plan.Owner({ id = id })
	place.release = function() ns.Plan.Drop(id) end
	return place
end

function A.Command(text)
	text = strtrim(text or "")
	local word = text:lower()
	if word == "clear" or word == "reset" or word == "off" or word == "stop" then
		if target or A.Following() then
			local mine = target ~= nil and not target.lead
			PutAway()
			if A.Following() then
				T:Print(mine and "waypoint cleared. The arrow points at your step again." or "the arrow follows your steps while you're guided. Settings turns it off.")
			else
				T:Print("arrow hidden.")
			end
		else
			T:Print("no waypoint set.")
		end
		return
	end
	if word == "follow" then
		A.Toggle()
		T:Print(A.Following() and "the arrow follows your steps now." or "the arrow no longer follows your steps.")
		return
	end
	local way = A.Parse(text)
	if not way then
		Usage()
		return
	end
	local map = way.id
	if not map and way.zone then
		map = A.MapNamed(way.zone)
		if not map then
			T:Print(("no map named |cffffffff%s|r. Use the name on the world map, or leave it out for the current map."):format(way.zone))
			return
		end
	end
	map = map or W.map or C_Map.GetBestMapForUnit("player")
	if not map or not Shy.MapInfo(map) then
		T:Print("no map for this area. Put the zone name before the coordinates.")
		return
	end
	local x, y = math.floor(way.x * 100 + 0.5), math.floor(way.y * 100 + 0.5)
	local title = way.name or ("%s %.1f, %.1f"):format(W.MapName(map) or "Map", way.x, way.y)
	local stop = ns.Plan and ns.Plan.Way({ map = map, x = x, y = y, title = title })
	A.Point(Owned({ map = map, x = x, y = y, title = title, typed = true }, stop and stop.id))
	local yards = Yards()
	T:Print(("arrow set to |cffffffff%s|r%s. |cff888888/way clear|r removes it."):format(
		target.title, yards and (", " .. W.Yards(yards) .. " from here") or ""))
end

SLASH_SHYWAY1 = "/way"
SlashCmdList.SHYWAY = A.Command

-- With no target, show an example in Edit Mode so there's something to place.
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not (on and box) or target then return end
	Found(dial, sub, nil)
	Title(title, SAMPLE.title)
	sub:SetText(SAMPLE.sub)
	dial.yards:SetText(SAMPLE.yards)
	Aim(dial, SAMPLE.turn, SAMPLE.heading)
end)

-- The box is built at login so Edit Mode can place it before its first use.
Shy:On("SHY_LOGIN", function()
	if not box then Build() end
	local way = ns.char and ns.char.way
	-- A saved /way without its stop is out of date.
	if type(way) == "table" and way.plan and not (ns.Plan and Planned(way.plan)) then
		ns.char.way, way = nil, nil
	end
	if type(way) == "table" and way.map and way.x and way.y then
		A.Point(Owned({ map = way.map, x = way.x, y = way.y, title = way.title, typed = true }, way.plan))
	elseif A.Following() then
		ToLead()
	end
end)
