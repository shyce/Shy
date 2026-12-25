-- ShyPet: a small fox that lives on your UI. ShyCore's Fox.lua loads this addon once it has been turned on, and has its
-- settings, which are saved in ShyCoreDB.fox.
--
--   ShyPet.lua       the addon and its functions for ShyCore
--   Data\Frames.lua  generated: the animation clips and where each frame is on the sheets
--   Ground.lua       finds the edges of the HUD the fox can stand on, and ways between them
--   Body.lua         the frame: plays clips, tints, moves
--   Things.lua       the hearts and the strawberry around it
--   Temper.lua       its energy, and what it's in the mood for outside of fights
--   Life.lua         decides what the fox does next, and handles the mouse, the menu and fights
--   Idle.lua         more things it does by itself or as a trick: dancing, rolling over, running around, chasing a butterfly
--   Toys.lua         the toy you can throw, and how the fox plays with it. The ball
--   Yarn.lua         the ball of yarn he holds on to
--
-- API, as Shy.addons.Pet:
--   :Appear(x, y)   shows the fox. It drops in from x, y (UIParent units), or where it last was if they are nil
--   :Vanish()       hides it and stops everything it runs
--   :Resize()       applies the size setting
--   :Recolor()      applies the color setting
--   :Stay()         applies the setting that it stays in one place
--   :Describe()     the pieces and ledges around it, as text

local ADDON, ns = ...

-- internal: it's left out of the lists of addons.
local T = Shy:NewAddon(ADDON, { suffix = "Pet", icon = Shy.ICON, internal = true })
ns.T = T

-- The saved table (see ShyCore's Fox.lua). For its place, x is a share of the screen's width, y is in UIParent units.
function ns.Saved() return Shy.Fox.Saved() end

function T:Appear(x, y) ns.Life.Start(x, y) end
function T:Vanish() ns.Life.Stop() end
function T:Resize() ns.Life.Resize() end
function T:Recolor() ns.Body.Recolor() end
function T:Stay() ns.Life.Stay() end
function T:Describe() return ns.Life.Describe() end
