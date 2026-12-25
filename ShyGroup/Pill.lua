-- What you see while the window is closed: the run status at the top of the screen, and the minimap button.
--
-- The status shows your run and unread replies. It's drawn by ShyCore's Shy.Party, and this file only tells it what to
-- show (Say).

local ADDON, ns = ...
local T = ns.T
local B, UI = Shy.Brand, Shy.UI
local C = UI.colors
local Run, People = ns.Run, ns.People
local Pl = {}
ns.Pill = Pl

-- Whether to show the run status.
local function Wanted()
	if T.asleep or not T.db.pill or ns.char.open then return false end
	return Run.Get() ~= nil or People.Unread() > 0
end

function Pl.Init()
	-- The minimap button still works without Shy.Party.
	local Party = Shy.Party or { Setting = function() end, Toggle = function() end, Run = function() end }
	-- Goes through the setting, so an open settings window follows.
	local function Show(on)
		on = on and true or false
		if Shy.Settings and Shy.Settings.Change("Group", "pill", on) then
			if Shy.Settings.Refresh then Shy.Settings.Refresh() end
			return
		end
		T.db.pill = on
		T:Apply()
	end
	Pl.Show = Show
	Party.Setting("run", {
		label = "Your run", hint = "Your run, group size and replies waiting.",
		get = function() return T.db.pill end,
		set = Show,
	})
	-- The status's on/off switch in ShyDock's menus. `wanted` false leaves it out.
	Party.Toggle({
		label = "Your run",
		tip = "Your run: group size, roles still needed and unread replies.",
		get = function() return T.db.pill end,
		set = Show,
		alert = function() return People.Unread() > 0 end,
		wanted = function() return not T.asleep and (Run.Get() ~= nil or People.Unread() > 0) end,
	})

	-- Call from a click only, because it also searches the Group Finder.
	local function Open()
		ns.Window.SetOpen(true, People.Unread() > 0 and ns.Window.REPLIES or ns.Window.RUN, true)
	end

	-- Minimap button

	local function ButtonMenu(owner)
		Shy.UI.ContextMenu(owner, function(root)
			root:CreateTitle(B.Name(T.suffix))
			if not ns.char.open then root:CreateButton("Open window", Open):SetPrimary() end
			if Run.Get() then
				root:CreateButton("Finish the run", function() Run.Stop() end)
			end
			if ns.Listing.Available() then
				root:CreateSection("Game windows")
				root:CreateButton("Who list", function() ns.Listing.OpenWho() end)
				root:CreateButton("Group Finder", function() ns.Listing.OpenBlizzard() end)
			end
			root:CreateButton("Settings", function() T:OpenOptions() end):SetTool("options")
		end)
	end

	local button = Shy.MinimapButton({
		name = "ShyGroupMinimapButton",
		addon = T,
		icon = T.smallIcon,
		glyph = "Interface\\AddOns\\ShyGroup\\Media\\ShyGroupGlyph",
		stay = true,   -- keep it out when "Gather addon buttons" is on
		getAngle = function() return T.db.minimapAngle end,
		setAngle = function(v) T.db.minimapAngle = v end,
		onClick = function(self, mouseButton)
			if mouseButton == "RightButton" then
				ButtonMenu(self)
			elseif ns.char.open then
				ns.Window.SetOpen(false)
			else
				Open()
			end
		end,
		onEnter = function(self)
			local run, rows, text = Run.Get(), {}, nil
			if run then
				rows[#rows + 1] = { glyph = "star", text = run.name, right = Run.Count() .. "/" .. run.size, rightColor = C.hot }
				local need = Run.NeedText()
				if Run.IsFull() then
					rows[#rows + 1] = { text = "Group is full", color = C.good, indent = 1 }
				else
					rows[#rows + 1] = { text = need and ("Need " .. need) or "Recruiting", quiet = true, indent = 1 }
				end
				if ns.Listing.State() == "run" then
					rows[#rows + 1] = { text = "Listed in the Group Finder", color = C.good, indent = 1 }
				end
			else
				text = "No run yet. Click to pick a dungeon, raid or zone."
			end
			local unread = People.Unread()
			if unread > 0 then
				rows[#rows + 1] = { glyph = "talk", tint = C.alert, text = unread == 1 and "1 reply waiting" or (unread .. " replies waiting"), color = C.alert }
			end
			UI.Tip(self, "ShyGroup", text, { side = self:TipSide(), sections = #rows > 0 and { { rows = rows } } or nil })
		end,
		onLeave = function(self) UI.TipHide(self) end,
	})

	-- Updates the run status, or hides it.
	local function Say()
		if not Wanted() then
			Party.Run(nil)
			return
		end
		local run = Run.Get()
		local need
		if run then
			local missing = Run.Missing()
			need = { tank = missing.tank or 0, healer = missing.healer or 0, dps = missing.dps or 0 }
		end
		Party.Run({
			name = run and run.name or nil, count = run and Run.Count() or nil, size = run and run.size or nil,
			need = need, full = run ~= nil and Run.IsFull(), unread = People.Unread(),
			open = function(replies)
				ns.Window.SetOpen(true, (replies or not run) and ns.Window.REPLIES or ns.Window.RUN, true)
			end,
			-- Right-click menu. Shy.Party adds the title.
			menu = function(root)
				root:CreateButton("Open window", Open):SetPrimary()
				if Run.Get() then root:CreateButton("Finish the run", function() Run.Stop() end) end
				root:CreateDivider()
				root:CreateButton("Hide it", function() Show(false) end)
			end,
		})
	end

	local function Refresh()
		button:Place()
		button:SetShown(T.db.minimap)
		button:SetBadge(People.Unread())
		Say()
	end

	ns.OnChange(Refresh)
	Pl.Refresh = Refresh
end
