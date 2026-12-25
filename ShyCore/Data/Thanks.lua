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
--   font    the person's Discord name style, which has its font in Media\ThanksNames<font>.ttf. nil: none
--   bugs    how many bug reports this person sent. nil: none
--   ideas   how many ideas this person sent. nil: none
--   line    a line about this person. nil: none
--   me      a number for each of this person's characters. nil: none are known
-- A character's number is the 32-bit FNV-1a hash of the UTF-8 bytes of "name-realm", or of "name" for a character on any
-- realm. A to Z are in lower case, and the realm has no spaces, hyphens or apostrophes.
Shy.ThanksData = {
	note = "Your support helps me keep working on ShyUI.",
	patrons = {
		Uncommon = {
			{ name = "Xo", bugs = 1, ideas = 1, line = "Tracked down a gamepad error and asked for the auction ledger." },
		},
	},
	helpers = {
		{ name = "Trev", color = "E6CC80", bugs = 16, ideas = 2, line = "Helped fix bank bags, trainers, flight paths and Wailing Caverns." },
		{ name = "Xo", bugs = 1, ideas = 1, line = "Tracked down a gamepad error and asked for the auction ledger." },
		{ name = "Rina", font = "Headbang", bugs = 1, line = "Caught the unit frames moving when you join a party." },
		{ name = "𓂃𓈒⛥༝DayDream°❀⋆࿔*", ideas = 1, line = "Asked for a simpler start for new players." },
	},
}
