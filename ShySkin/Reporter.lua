-- Replaces the game's bug reporter (PTR_IssueReporter) with a minimap button.
--
-- A click goes to the game's button through a secure action. If our code opened the survey, it couldn't be sent.
-- The game's frame stays shown at alpha 0, shrunk to fit under our button so you can't click it by accident.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local R = {}
ns.Reporter = R

local GLYPH = Shy.MEDIA .. "GlyphBug"
local ICON = "Interface\\HelpFrame\\HelpIcon-Bug"
local FIT = 0.2          -- scale at which the game's frame fits under our button
local button
local parking = false    -- Park is hooked on the SetPoint it calls

local function Park()
	if parking or not (R.on and button) then return end
	parking = true
	local frame = PTR_IssueReporter
	frame:SetScale(button:GetEffectiveScale() / UIParent:GetEffectiveScale() * FIT)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", button, "CENTER", 0, 0)
	parking = false
end

-- What a click reports right now, like "Zone Bug", or nil. The text is the game's.
local function Context()
	local data = PTR_IssueReporter.Data
	local context = data and data.CurrentBugButtonContext
	if type(context) ~= "string" or issecretvalue(context) or context == "" then return nil end
	return context
end

local function Build()
	if button then return end
	button = Shy.MinimapButton({
		name = "ShySkinReporterButton",
		label = "Report a bug",
		detail = Context,
		icon = ICON,
		glyph = GLYPH,
		getAngle = function() return T.db.reporterAngle or 200 end,
		setAngle = function(v) T.db.reporterAngle = v end,
		secure = { type = "click", clickbutton = PTR_IssueReporter.ReportBug },
		onClick = function(self, mouseButton)
			if mouseButton == "RightButton" then return end
			UI.TipHide(self, true)
		end,
		onEnter = function(self)
			UI.Tip(self, "Report a bug", Context(), { side = self:TipSide() })
		end,
		onLeave = function(self) UI.TipHide(self) end,
	})
	hooksecurefunc(PTR_IssueReporter, "SetPoint", Park)
	PTR_IssueReporter:HookScript("OnShow", Park)
end

function R.Button() return button end

ns.Module({
	id = "reporter",
	title = "Issue reporter",
	desc = "The game's bug reporter becomes a small button by your minimap.",
	group = "screen",
	words = "bug report",
	-- Only test builds of the game have it.
	shown = function() return PTR_IssueReporter ~= nil end,

	Ready =function() return PTR_IssueReporter ~= nil and PTR_IssueReporter.ReportBug ~= nil end,

	Hook = function() Build() end,

	Paint = function(m, kit)
		kit:Hide(PTR_IssueReporter)
		R.on = true
		button:Place()
		button:SetShown(true)
		Park()
	end,

	Clear = function(m)
		if m.on then return end
		R.on = false
		if button then button:SetShown(false) end
		-- The game's OnShow puts its frame back in place.
		PTR_IssueReporter:SetScale(1)
		local place = PTR_IssueReporter:GetScript("OnShow")
		if place then place(PTR_IssueReporter) end
	end,
})
