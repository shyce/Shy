-- Generated file. Do not edit by hand.
-- Who the Thanks room of the /shy window thanks, read by Thanks.lua.
--   note      the words to the patrons
--   patrons   tier -> its patrons. tier: a key of Enum.ItemQuality
--   helpers   everyone who helped, patrons who sent reports or ideas included
--   anonymous   how many more patrons there are who don't want to be named. nil: none
-- Each person has:
--   name    nil for an anonymous helper
--   anonymous   true for a helper who doesn't want to be named. There is no name, color, font or me then
--   color   the person's name color on Discord, as RRGGBB. nil: none
--   class   the class of the person's character, such as "DRUID". The name has its color. nil: none is shown
--   font    the person's Discord name style, which has its font in Media\ThanksNames<font>.ttf. nil: none
--   bugs    how many bug reports this person sent. nil: none
--   ideas   how many ideas this person sent. nil: none
--   line    a line about this person. nil: none
--   me      a number for each of this person's characters. nil: none are known
-- A character's number is the 32-bit FNV-1a hash of the UTF-8 bytes of "name-realm", or of "name" for a character on any
-- realm. The name is "first surname", or only the first name for a character with any surname. A to Z are in lower case, and
-- the realm has no spaces, hyphens or apostrophes.
Shy.ThanksData = {
	note = "Your support helps me keep working on ShyUI.",
	patrons = {
		Uncommon = {
			{ name = "Xo", class = "PALADIN", bugs = 1, ideas = 1, line = "Tracked down a gamepad error and asked for the auction ledger.", me = { 2455417970 } },
		},
	},
	helpers = {
		{ name = "Mantaur Windbeater", color = "E6CC80", class = "DRUID", bugs = 17, ideas = 2, line = "Super-fan and bug finding genius", me = { 3994134760 } },
		{ name = "Xo", class = "PALADIN", bugs = 1, ideas = 1, line = "Tracked down a gamepad error and asked for the auction ledger.", me = { 2455417970 } },
		{ name = "Lunae Tempestas", class = "DRUID", font = "Headbang", bugs = 1, line = "Caught the unit frames moving when you join a party.", me = { 1624245096 } },
		{ name = "DigitalDaydream", class = "PALADIN", ideas = 1, line = "Asked for a simpler start for new players.", me = { 657475152 } },
		{ name = "CunnoMuja", color = "E6CC80", line = "Gave me a chance when nobody else would" },
		{ name = "Jerry Fu", color = "E6CC80", class = "HUNTER", line = "Hunter legend who helped make it fun to play", me = { 851958676 } },
	},
}
