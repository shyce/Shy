-- Shy.UI's fades (UI.FadeIn, UI.FadeOut, UI.Going, UI.StayIn) and the rail (UI.Rail).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors
local RAIL, Sound = P.RAIL, P.Sound

-- A page coming up: its alpha from none to what it had over `seconds`, in a straight line. One driver steps
-- every page fading in: one alpha set a frame on each, whatever it holds, and it rests when none is. (An
-- animation begun on a page went through all it holds, the pages out of sight too: 40 ms on a full room.)
-- frame.shyFade is its fade: { spent, span, to }, kept for the next.
local FADE_IN = { going = {} }
function FADE_IN.Step(elapsed)
	local left = false
	for frame, fade in pairs(FADE_IN.going) do
		fade.spent = fade.spent + elapsed
		if fade.spent >= fade.span then
			FADE_IN.going[frame] = nil
			frame:SetAlpha(fade.to)
		else
			frame:SetAlpha(fade.to * fade.spent / fade.span)
			left = true
		end
	end
	return left
end
-- A fade cut short: the page whole at once.
function FADE_IN.Done(frame)
	local fade = FADE_IN.going[frame]
	if not fade then return end
	FADE_IN.going[frame] = nil
	frame:SetAlpha(fade.to)
end
function UI.FadeIn(frame, seconds)
	if frame.shyOut and frame.shyOut:IsPlaying() then frame.shyOut:Stop() end
	local fade = frame.shyFade
	if not fade then
		fade = {}
		frame.shyFade = fade
	end
	-- (Begun again while it fades: to where it was going.)
	if not FADE_IN.going[frame] then
		-- A secret alpha (a range fade on it or a parent) can't be stepped: it just shows.
		local to = frame:GetAlpha()
		if issecretvalue(to) then return end
		fade.to = to
	end
	fade.spent, fade.span = 0, math.max(seconds or 0, 0.01)
	FADE_IN.going[frame] = fade
	frame:SetAlpha(0)
	if not FADE_IN.driver then
		FADE_IN.driver = Shy.Driver(CreateFrame("Frame"), "ui: a page faded in", FADE_IN.Step)
	end
	FADE_IN.driver:Wake()
end

-- A piece going: its alpha to none over `seconds`, then hidden, then `done()`. Shown again first (UI.FadeIn or
-- UI.StayIn), it stays. Already going, it goes on as it was.
function UI.FadeOut(frame, seconds, done)
	frame.shyGone = done
	FADE_IN.Done(frame)
	if not frame:IsShown() then
		if done then done() end
		return
	end
	local out = frame.shyOut
	if not out then
		out = frame:CreateAnimationGroup()
		local alpha = out:CreateAnimation("Alpha")
		alpha:SetFromAlpha(1)
		alpha:SetToAlpha(0)
		alpha:SetDuration(seconds)
		out:SetScript("OnFinished", function()
			frame:Hide()
			local gone = frame.shyGone
			frame.shyGone = nil
			if gone then gone() end
		end)
		frame.shyOut = out
	end
	if not out:IsPlaying() then out:Play() end
end

-- Whether a piece is going (UI.FadeOut).
function UI.Going(frame)
	return frame.shyOut ~= nil and frame.shyOut:IsPlaying()
end

-- A piece that was going stays: whole again at once.
function UI.StayIn(frame)
	if frame.shyOut and frame.shyOut:IsPlaying() then
		frame.shyGone = nil
		frame.shyOut:Stop()
	end
	frame:Show()
end

function UI.Rail(parent, onSelect, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(opts.width or 220, opts.height or 400)
	f.rows, f.captions, f.done, f.byKey, f.tall = {}, {}, {}, {}, 0
	f.order = {}             -- what stands down the rail, top down: { row = } or { caption = }
	f.kids, f.share, f.goal = {}, {}, {}   -- by row's key: its held lines; how far they are unfolded (0 to 1); where to
	f.sizes = RAIL           -- a row's height and a held line's: the rail's, or a slim one's (SetSlim)
	f.at = 0                 -- how far it is scrolled, where its rows are taller than the room it has (Fit)

	local function Row()
		local row = CreateFrame("Button", nil, f)
		row:SetHeight(f.sizes.ROW)
		-- The lift under the open row and the one under the mouse; over it the open row's wash, your color in
		-- from its left edge, and the bar of it there.
		row.lift = row:CreateTexture(nil, "BACKGROUND")
		row.lift:SetAllPoints()
		row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		row.wash:SetAllPoints()
		row.wash:SetColorTexture(1, 1, 1, 1)
		row.bar = row:CreateTexture(nil, "ARTWORK")
		row.bar:SetWidth(3)
		row.bar:SetPoint("TOPLEFT")
		row.bar:SetPoint("BOTTOMLEFT")
		row.bar:SetColorTexture(1, 1, 1, 1)
		row.glow = row:CreateTexture(nil, "ARTWORK")
		row.glow:SetTexture(B.GLOW)
		row.glow:SetBlendMode("ADD")
		row.glow:SetSize(RAIL.ROW + 6, RAIL.ROW + 6)
		row.glow:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
		row.glyph = row:CreateTexture(nil, "OVERLAY")
		row.glyph:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
		row.check = row:CreateTexture(nil, "OVERLAY")
		UI.Mipped(row.check, Shy.MEDIA .. "GlyphCheck")
		row.check:SetSize(12, 12)
		row.check:SetPoint("RIGHT", -12, 0)
		-- The caret of a row that holds lines: across while they are folded, down once they hang.
		row.caret = row:CreateTexture(nil, "OVERLAY")
		UI.Mipped(row.caret, Shy.Skin.GLYPH.caret)
		row.caret:SetSize(RAIL.CARET, RAIL.CARET)
		row.caret:SetPoint("RIGHT", -12, 0)
		row.label = UI.TitleText(row, "", UI.TYPE.title, C.dim)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.sub:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -3)
		row.sub:SetPoint("RIGHT", row, "RIGHT", -10, 0)
		row.sub:SetJustifyH("LEFT")
		row.sub:SetWordWrap(false)
		-- What it holds: a frame under it that cuts its lines to how far they are unfolded.
		row.hold = CreateFrame("Frame", nil, f)
		row.hold:SetClipsChildren(true)
		row.hold:SetPoint("TOPLEFT", row, "BOTTOMLEFT")
		row.hold:SetPoint("RIGHT", f, "RIGHT")
		row.hold:SetHeight(1)
		row.hold:Hide()
		row.hold.lines = {}
		row.hold.trunk = row.hold:CreateTexture(nil, "ARTWORK")
		row.hold.trunk:SetWidth(1)
		row:SetScript("OnClick", function(self)
			if f.selected == self.key and f.kids[self.key] then   -- the open row: what it holds folds or unfolds
				Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
				f:Fold(self.key, f.goal[self.key] == 1)
				return
			end
			if f.selected == self.key and not opts.again then return end
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			f:Select(self.key)
		end)
		-- (f.over: the key of the row under the mouse, for whoever does work ahead for what you may pick)
		row:SetScript("OnEnter", function(self)
			self.hover = true
			f.over = self.key
			f:Paint()
		end)
		row:SetScript("OnLeave", function(self)
			self.hover = false
			if f.over == self.key then f.over = nil end
			f:Paint()
		end)
		f.rows[#f.rows + 1] = row
		return row
	end

	-- A held line: its words where a row's begin, a tick from the branch to them, a mark on the branch while it is
	-- the one in view.
	local function Line(row, i)
		local line = row.hold.lines[i]
		if line then return line end
		line = CreateFrame("Button", nil, row.hold)
		line:SetHeight(f.sizes.KID)
		line:SetPoint("TOPLEFT", 0, -(i - 1) * f.sizes.KID)
		line:SetPoint("RIGHT")
		line.lift = line:CreateTexture(nil, "BACKGROUND")
		line.lift:SetAllPoints()
		line.tick = line:CreateTexture(nil, "ARTWORK")
		line.tick:SetHeight(1)
		line.tick:SetWidth(RAIL.TICK)
		line.tick:SetPoint("LEFT", RAIL.MID, 0)
		line.mark = line:CreateTexture(nil, "OVERLAY")
		line.mark:SetSize(3, RAIL.KID - 10)
		line.mark:SetPoint("CENTER", line, "LEFT", RAIL.MID, 0)
		line.mark:SetColorTexture(1, 1, 1, 1)
		line.label = UI.Text(line, "", UI.TYPE.body)
		line.label:SetPoint("LEFT", RAIL.WORDS, 0)
		line.label:SetPoint("RIGHT", -12, 0)
		line.label:SetJustifyH("LEFT")
		line.label:SetWordWrap(false)
		line:SetScript("OnClick", function(self)
			Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
			f.kid = self.key
			f:Paint()
			if opts.onKid then opts.onKid(row.key, self.key) end
		end)
		line:SetScript("OnEnter", function(self)
			self.hover = true
			f:Paint()
		end)
		line:SetScript("OnLeave", function(self)
			self.hover = false
			f:Paint()
		end)
		row.hold.lines[i] = line
		return line
	end

	local function Caption()
		local fs = UI.Text(f, "", UI.TYPE.note, true, C.dim)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs.rule = f:CreateTexture(nil, "ARTWORK")
		fs.rule:SetHeight(1)
		Theme.Paint(fs.rule, C.border, UI.RULE.faint)
		f.captions[#f.captions + 1] = fs
		return fs
	end

	-- Every row as it stands: open, done, under the mouse, or none of them; and the lines it holds.
	-- (Asked at every coming and going of the mouse: only a row, or a line, that stands otherwise than it was
	-- last painted is painted. Every row painted each time was some fifteen colors a row through the theme
	-- and two color objects for its wash, for one row's change.)
	function f:Paint()
		local r, g, b = Theme.Accent()
		for _, row in ipairs(self.rows) do
			local on, done = self.selected == row.key, row.key and self.done[row.key]
			local holds = row.key and self.kids[row.key] ~= nil
			local state = (on and 1 or 0) + (row.hover and 2 or 0) + (done and 4 or 0) + (holds and 8 or 0)
			local was = row.painted
			if not was then
				was = {}
				row.painted = was
			end
			local same = was.state == state and was.key == row.key and was.r == r and was.g == g and was.b == b
			if row.key then
				for _, line in ipairs(row.hold.lines) do
					local lit = line.key ~= nil and line.key == self.kid and on
					local stands = (lit and 1 or 0) + (line.hover and 2 or 0)
					if line.painted ~= stands then
						line.painted = stands
						line.lift:SetShown(line.hover or false)
						Theme.Paint(line.lift, C.row, 0.5)
						Theme.Paint(line.tick, C.border, UI.RULE.line)
						line.mark:SetShown(lit)
						Theme.Tint(line.mark, Theme.Accent)
						Theme.Ink(line.label, lit and C.head or line.hover and C.text or C.dim)
					end
				end
			end
			if row.key and not same then
				was.state, was.key, was.r, was.g, was.b = state, row.key, r, g, b
				row.lift:SetShown(on or row.hover or false)
				Theme.Paint(row.lift, C.row, on and 1 or 0.5)
				row.wash:SetShown(on)
				Shy.Gradient(row.wash, "HORIZONTAL", r, g, b, 0.18, r, g, b, 0.02)
				row.bar:SetShown(on)
				Theme.Tint(row.bar, Theme.Accent)
				Theme.Tint(row.glow, Theme.Accent, 0.4)
				row.glow:SetShown(on)
				Theme.Tint(row.glyph, on and Theme.light or row.hover and C.text or C.dim)
				if row.step then row.number:Set(row.step, on) end
				Theme.Ink(row.label, on and C.head or (done or row.hover) and C.text or C.dim)
				Theme.Ink(row.sub, on and C.text or C.dim)
				Theme.Tint(row.check, C.good)
				row.check:SetShown(done and not on and not holds or false)
				row.caret:SetShown(holds)
				Theme.Tint(row.caret, (on or row.hover) and C.text or C.dim, on and 1 or 0.7)
				Theme.Paint(row.hold.trunk, C.border, UI.RULE.line)
			end
		end
	end

	-- A row's words: its name alone on the row's middle, or over the few words under it.
	local function Words(row, sub)
		-- (Kept up several times a second: re-anchored only when the words change.)
		if row.said == (sub or "") then return end
		row.said = sub or ""
		row.sub:SetText(sub or "")
		row.sub:SetShown(sub ~= nil and sub ~= "" and not f.slim)
		row.label:ClearAllPoints()
		-- (Both sides at one height: two sides at two heights leave which one holds to the game.)
		local up = row.sub:IsShown() and 7 or 0
		row.label:SetPoint("LEFT", row, "LEFT", RAIL.WORDS, up)
		row.label:SetPoint("RIGHT", row, "RIGHT", -26, up)
	end

	-- Down the rail as it stands now: each row, the lines it holds as far as they are unfolded, each caption.
	-- (Asked again by every change to the rows, several in a row as the window's rooms are told again: each row and
	-- caption is placed only where it stands otherwise than it was last placed. laid: where; folded: how far open.)
	local function Ease(t) return t * t * (3 - 2 * t) end
	-- How far the rail is scrolled: nowhere while its rows fit the room it has (Fit). Until the wheel is turned the
	-- open row is kept in sight, with as many of its lines as there is room for.
	local function Scroll()
		local y, from, to = 0, nil, nil
		for _, item in ipairs(f.order) do
			local top, key = y, item.row and item.row.key
			if key then
				local kids = f.kids[key]
				y = y + f.sizes.ROW + (kids and math.floor(#kids * f.sizes.KID * Ease(f.share[key] or 0) + 0.5) or 0)
				if key == f.selected then from, to = top, y end
			else
				y = y + RAIL.CAPTION
			end
		end
		local over = f.room and math.max(0, y - f.room) or 0
		if over > 0 and from and not f.wheeled then
			if to > f.at + f.room then f.at = to - f.room end
			if from < f.at then f.at = from end
		end
		f.at = math.max(0, math.min(f.at, over))
		if (over > 0) ~= (f.clips == true) then
			f.clips = over > 0
			f:SetClipsChildren(f.clips)
			f:EnableMouseWheel(f.clips)
		end
	end
	function f:Layout()
		Scroll()
		local y = -self.at
		for _, item in ipairs(self.order) do
			local row, fs = item.row, item.caption
			if row then
				if row.laid ~= y then
					row.laid = y
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", 0, -y)
					row:SetPoint("RIGHT", f, "RIGHT", 0, 0)
				end
				y = y + self.sizes.ROW
				local kids = self.kids[row.key]
				local share = kids and Ease(self.share[row.key] or 0) or 0
				local full = kids and #kids * self.sizes.KID or 0
				local open = math.floor(full * share + 0.5)
				if row.folded ~= share or row.foldedTo ~= open then
					row.folded, row.foldedTo = share, open
					row.hold:SetShown(open > 0)
					row.hold:SetHeight(math.max(open, 1))
					row.hold:SetAlpha(share)
					row.caret:SetRotation((1 - share) * math.pi / 2)
				end
				y = y + open
			elseif fs then
				if fs.laid ~= y then
					fs.laid = y
					fs:ClearAllPoints()
					fs:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 14, -(y + RAIL.CAPTION) + 5)
					fs.rule:ClearAllPoints()
					fs.rule:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y - 4)
					fs.rule:SetPoint("RIGHT", f, "RIGHT", 0, 0)
					fs.rule:SetShown(y > 0)
				end
				y = y + RAIL.CAPTION
			end
		end
		self.tall = y + self.at
	end

	-- The room the rail has, down the window: its rows scroll in it where they are taller.
	-- (Rows that fit before and after stand where they were: nothing is laid again.)
	function f:Fit(height)
		if self.room == height then return end
		self.room = height
		self:SetHeight(height)
		if self.clips or self.tall > height then self:Layout() end
	end
	f:SetScript("OnMouseWheel", function(self, by)
		self.wheeled = true
		self.at = self.at - by * RAIL.WHEEL
		self:Layout()
	end)
	f:EnableMouseWheel(false)

	-- The branch a row's lines hang on: from under its glyph to the middle of the last line.
	local function Trunk(row, kids)
		row.hold.trunk:ClearAllPoints()
		row.hold.trunk:SetPoint("TOP", row.hold, "TOPLEFT", RAIL.MID, 0)
		row.hold.trunk:SetHeight(math.max(1, (#(kids or {}) - 0.5) * f.sizes.KID))
	end

	-- A narrow window's rail: a row is its glyph and its name on one line. What each holds is said in its room.
	function f:SetSlim(slim, width)
		slim = slim and true or false
		self:SetWidth(width)
		if slim == (self.slim == true) then return end
		self.slim, self.sizes = slim, slim and RAIL.SLIM or RAIL
		for _, row in ipairs(self.rows) do
			row:SetHeight(self.sizes.ROW)
			for i, line in ipairs(row.hold.lines) do
				line:SetHeight(self.sizes.KID)
				line:SetPoint("TOPLEFT", 0, -(i - 1) * self.sizes.KID)
			end
			local said = row.said
			row.said = nil
			if row.key then
				Words(row, said)
				Trunk(row, self.kids[row.key])
			end
		end
		self:Layout()
	end

	-- The folding: each row's share moves to its goal over RAIL.FOLD, eased; the clock stops once all arrive.
	local function Step(self, elapsed)
		local moving = false
		for key, goal in pairs(self.goal) do
			local share = self.share[key] or 0
			if share ~= goal then
				local step = elapsed / RAIL.FOLD
				share = goal > share and math.min(goal, share + step) or math.max(goal, share - step)
				self.share[key] = share
				moving = moving or share ~= goal
			end
		end
		self:Layout()
		if not moving then self:SetScript("OnUpdate", nil) end
	end

	-- What a row holds unfolds (open) or folds; at once with `now`.
	function f:Fold(key, shut, now)
		if not self.kids[key] then return end
		self.goal[key] = shut and 0 or 1
		if now then
			self.share[key] = self.goal[key]
			self:Layout()
		else
			self:SetScript("OnUpdate", Step)
		end
	end

	function f:SetItems(items)
		local rows, captions = 0, 0
		wipe(self.byKey)
		wipe(self.order)
		for _, item in ipairs(items) do
			if item.key then
				rows = rows + 1
				local row = self.rows[rows] or Row()
				if row.key ~= item.key then
					row.flagged = nil
					if row.flag then row.flag:Hide() end
				end
				row.key = item.key
				self.byKey[item.key] = row
				row.label:SetText(item.label or "")
				local sized = UI.GlyphArt(row.glyph, item.glyph or "note")
				if not sized then row.glyph:SetSize(RAIL.MENU, RAIL.MENU) end
				-- A numbered row: the pin in the glyph's place (made the first time a row is one).
				row.step = item.step
				if row.step and not row.number then
					row.number = UI.NumberMark(row, RAIL.PIN)
					row.number:SetPoint("CENTER", row, "LEFT", RAIL.MID, 0)
				end
				row.glyph:SetShown(not row.step)
				if row.number then row.number:SetShown(row.step ~= nil) end
				if row.painted then row.painted.state = nil end
				Words(row, item.sub)
				row:Show()
				self.order[#self.order + 1] = { row = row }
			else
				captions = captions + 1
				local fs = self.captions[captions] or Caption()
				fs:SetText((item.caption or ""):upper())
				fs:Show()
				self.order[#self.order + 1] = { caption = fs }
			end
		end
		-- (Put away: placed and folded again as they next stand.)
		for i = rows + 1, #self.rows do
			local row = self.rows[i]
			row.key, row.laid, row.folded = nil, nil, nil
			row:Hide()
			row.hold:Hide()
		end
		for i = captions + 1, #self.captions do
			self.captions[i].laid = nil
			self.captions[i]:Hide()
			self.captions[i].rule:Hide()
		end
		if self.selected and not self.byKey[self.selected] then self.selected = nil end
		self:Layout()
		self:Paint()
	end

	function f:SetKids(key, kids, held)
		local row = self.byKey[key]
		if not row then return end
		if kids and #kids == 0 then kids = nil end
		-- (None held, and none told: nothing changes. Every row is told so as the rooms are told again.)
		if not kids and not self.kids[key] then return end
		self.kids[key] = kids
		for i, kid in ipairs(kids or {}) do
			local line = Line(row, i)
			line.key = kid.key
			line.label:SetText(kid.label or "")
			line:Show()
		end
		for i = #(kids or {}) + 1, #row.hold.lines do
			row.hold.lines[i].key = nil
			row.hold.lines[i]:Hide()
		end
		Trunk(row, kids)
		if not kids then
			self.goal[key], self.share[key] = nil, nil
		elseif self.selected == key and self.goal[key] == nil then
			self:Fold(key, false)
		end
		if held then return end
		self:Layout()
		self:Paint()
	end

	function f:SetKid(kid)
		if self.kid == kid then return end
		self.kid = kid
		self:Paint()
	end

	function f:SetSubs(subs)
		for key, row in pairs(self.byKey) do Words(row, subs[key]) end
	end

	-- Opening a row unfolds what it holds and folds every other's.
	function f:Select(key, quiet)
		if self.selected ~= key then
			self.kid = nil
			for other in pairs(self.kids) do
				if other ~= key then self:Fold(other, true) end
			end
			self:Fold(key, false)
		end
		self.selected, self.wheeled = key, nil   -- (the row opened is brought into sight)
		if self.clips then self:Layout() end
		self:Paint()
		if not quiet and onSelect then onSelect(key) end
	end

	function f:SetDone(key, done)
		done = done and true or nil
		if self.done[key] == done then return end
		self.done[key] = done
		self:Paint()
	end

	-- A number on the family's pin at a row's right end, lit in `color` (a stuck way's red, issues' gold); nil or 0
	-- takes it away. The mark is made the first time a row carries one.
	function f:SetFlag(key, n, color)
		local row = self.byKey[key]
		if not row then return end
		n = tonumber(n)
		local on = n ~= nil and n > 0
		row.flagged = on and n or nil
		if on and not row.flag and UI.NumberMark then
			row.flag = UI.NumberMark(row, RAIL.PIN)
			row.flag:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		end
		if not row.flag then return end
		row.flag:SetShown(on)
		if on then row.flag:Set(n, true, color or C.bad) end
	end

	RAIL.lists[f] = true
	return f
end
do
	local function PaintList(list) list:Paint() end
	Shy:On("SHY_THEME", function() Shy.EachSeen(RAIL.lists, PaintList) end)
end
