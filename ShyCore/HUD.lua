-- Shy.HUD: the pieces on the screen, and the Edit Mode that arranges them.
--
-- A piece is a "box": a frame made with HUD.Create, or a Blizzard frame taken over with HUD.Adopt. Its position, scale
-- and size are saved in ShyCoreDB.hud by id. In Edit Mode a click picks a piece and opens its panel. Another click in
-- the same spot picks the piece below. A drag moves a piece, and the arrow keys nudge the picked one.
-- Related files: LayoutBar.lua (the Edit Mode panel), PiecePanel.lua (a piece's panel), Grip.lua (resizing), Undo.lua,
-- Match.lua (sizing one piece like another), Glide.lua (the movement when pieces make room).
--
-- Docking. A piece dropped against another one docks to it and moves with it from then on (saved as dockTo, dock and
-- along). Windows only dock to windows. During a drag an outline shows the seat, the spot where the piece would dock.
-- Held there a moment, it is previewed: the pieces that have to make room glide away, and back if the drag goes on.
-- Escape puts the piece back. While a host is turned off, the piece docked to it takes its place (Vacant).
--
-- Snapping. A dragged piece lines up with the visible edges of other pieces and the middle and edges of the screen.
-- Dropped near its home it goes home: the saved position is deleted and HUD.IsPlaced is false again. So code that
-- arranges the screen should keep calling HUD.SetHome for a piece the player has moved. That doesn't move it.
--
-- Creating a piece. Everything after `shown` is optional.
--   local box = Shy.HUD.Create({
--       id = "xp", title = "XP stats",               -- the title is its name in Edit Mode
--       width = 260, height = 90,
--       point = { "TOP", "TOP", 0, -140 },           -- its home: box point, screen point, x, y
--       shown = function() return db.box end,
--       name = "GlobalName",
--       addon = "ShyBuffs",                          -- the addon it belongs to, if another addon's file creates it
--
--     When it shows
--       comes = true,                                -- it shows and hides during play. Pieces docked to it stay
--       away = function() return docked end,         -- while true another piece shows its content, so it is hidden
--       shows = true,                                -- it has a "When it shows" rule (Visible.lua). Or a table with
--                                                    -- options for Visible.Piece. Shy.Settings.Shows makes its rows
--       secure = true,                               -- it contains secure buttons, see "Secure boxes"
--       inCombat = true,                             -- with secure: stays shown in combat
--       switch = {                                   -- it can be turned off with the "On" box in its panel
--           get = function() return on end,          -- If the setting is changed anywhere else, "SHY_SWITCH" (id)
--           set = function(on) end,                  -- has to be fired
--           hint = "Hold Shift on a target." },      -- optional: what it does and when
--       toggle = {                                   -- an on/off switch other addons can show, like the deck's tabs
--           label = "Stats", tip = "...",
--           get = function() return db.box end,
--           set = function(on) db.box = on end,
--           alert = function() return waiting end,   -- optional: true: it wants attention
--           wanted = function() return run end,      -- optional: the switch is only offered while true
--           caret = true,                            -- optional: the tab shows a caret, like a row that folds
--           menu = function(root) end,               -- optional, with caret: menu rows for the deck's header
--           onText = "Just what's next",             -- optional: what a click does while it is on and while it is
--           offText = "The whole guide" },           -- off, if that isn't just hide and show
--
--     In Edit Mode
--       group = "trackers",                          -- "screen" for a piece that is visible in normal play, else one
--                                                    -- of Show.ORDER. An adopted frame gets it from Frames.lua
--       sample = function(on, box) end,              -- shows or hides example content, see Samples
--       extent = frame,                              -- what its outline covers, if that is more than the box, like
--                                                    -- tabs above it. Or a function(box) that returns a frame or nil.
--                                                    -- For a Shy box it has to be a Shy frame, because it is raised
--                                                    -- with the box
--       empty = function() return true end,          -- true while it shows but has nothing in it, like a target frame
--                                                    -- without a target. It is then only outlined when asked for
--       grey = function() return words end,          -- while it returns text, the piece is grey with that text
--       window = true,                               -- a window: it has no mover and "Reset all" leaves it alone
--       free = true,                                 -- the screen lock doesn't apply to it. It never does to a window
--
--     Docking
--       dock = {                                     -- it is docked by default. false: a window that can't dock
--           to = box,                                -- its host: a box, an id or a function
--           side = "LEFT",                           -- without room there it uses the other side. It lines up with
--                                                    -- the host's top, or its bottom if there is no room
--           label = "Beside ...",                    -- the name of the switch in its menu, or a function
--           tall = true,                             -- docked, it is as high as its host. For a window that flows
--           wide = true,                             -- the same for the width, above or below the host. Such a piece
--                                                    -- is its host's skirt: both dock as one. Or a function(box)
--           back = "Over the debuffs" },             -- the text when the host is dragged to this piece instead
--       nodock = true,                               -- it can't dock to anything
--       host = true,                                 -- pieces with `dock` can dock to it. Can be set on an adopted box
--       seat = false,                                -- nothing can dock to it, except a piece that has it as dock.to
--       stack = true,                                -- it stacks: it is always next to its host, and other pieces on
--                                                    -- that side come after it. Above or below the host it is as wide
--                                                    -- as that. It docks to HUD.ScreenEdge, a `host`, a `stack` or
--                                                    -- `bars` piece, and the game's minimap, chat and damage meter.
--                                                    -- Fires "SHY_HUD_STACK" (host)
--       bars = true,                                 -- `stack` pieces can dock above and below it
--       housed = true,                               -- it gets a housing like an action bar (Housings.lua)
--       apart = true,                                -- docked to action bars, it isn't merged into their housing
--       over = true,                                 -- docked to action bars, it lies over their housing without
--                                                    -- making it bigger, like the leave button
--       docked = function(box, on) end,              -- the deck took it in or let it out (HUD.SetDocked)
--       fit = function(box, width, own) end,         -- it can get another width, see HUD.Fit
--       claims = function() return false end,        -- while true its addon handles the drop, so no seat is offered
--       strata = "LOW",                              -- its frame strata. nil: MEDIUM, which most windows are in too, so
--                                                    -- the piece can be drawn over an open window
--
--     Size and position
--       grip = { flow = true, min = { 300, 200 } },  -- how its handles resize it (Grip.lua). nil: they scale it.
--                                                    -- false: it has none
--       grab = true,                                 -- a drag handle next to it, for a piece that is small or covered
--                                                    -- by its buttons
--       hang = true,                                 -- it keeps its top when it is resized and grows down while there
--                                                    -- is room. Dropped low on the screen it keeps its bottom and
--                                                    -- grows up
--       top = { order = 30 },                        -- it is part of the column at the top of the screen (Top.lua).
--                                                    -- `empty` goes in this table then. Read it with HUD.TopOf(box)
--       follow = function() return point end,        -- a home that depends on something else. Asked twice a second.
--                                                    -- nil keeps the last one. HUD.SetHome overrides it
--       place = function(box) end,                   -- its addon places it, not the HUD. It can save its numbers in
--                                                    -- HUD.Entry, so that layouts, undo and reset include them
--       carry = function(box, dx, dy, done, px, py) end,
--                                                    -- its addon moves it. During a drag: the distance from the press
--                                                    -- (px, py) in UIParent units, on each frame, and at the end with
--                                                    -- done = true. For an arrow key: one step, done = "nudge"
--   })
-- Fields an addon can set on a box:
--   box.ownSize = true       its addon has size settings, so its menu and panel show no Size
--   box.panel = function(panel, Put, group, width)   adds controls to its panel. Create them once, and call
--                            Put(widget, height) each time (PiecePanel.lua)
--   box.more = function(root)   adds rows to its menu, after those from HUD.Manage
--   box.menuOpts             options of UI.ContextMenu for its menu
--   box.dockSlack = true     pieces dock below it when dropped anywhere from its top to its bottom. For the buffs,
--                            whose rows can't be measured
--   box.parts = function()   returns a list of the frames that draw the piece but aren't children of the box, like secure
--                            unit buttons laid over it. For code that measures what is visible
--
-- Adopting a Blizzard frame. The fields group, sample, extent, empty, host and seat work as above.
--   local box = Shy.HUD.Adopt(DamageMeter, {
--       id = "shyskin.meter", title = "Damage meter",
--       active = function() return db.move end,      -- while false the game places the frame
--       editMode = true,                             -- a frame of the game's Edit Mode. Moved there, Shy lets it go
--       taken = function(box) end,                   -- with editMode: it was moved in the game's Edit Mode
--       reset = function(box) end,                   -- with editMode: "Reset To Default Position" was pressed there
--       plain = true,                                -- anchor it with SetPointBase, see Anchor
--       scale = true,                                -- it can be scaled in Edit Mode
--       mover = false,                               -- no mover. Nothing docks to it unless `host` is set
--       vacant = function(frame) return true end,    -- true while the game shows the frame with nothing in it. It then has
--                                                    -- no outline unless its group is on
--       ghost = true,                                -- Edit Mode can show its place while the game hides the frame,
--                                                    -- like a cast bar. Or a function(box)
--   })
-- The box is a proxy table that forwards calls to the frame, and nothing is written on the frame itself. The game still
-- shows and hides it, and sizes it unless `scale` is set. When the game anchors it again, it is moved back to its saved
-- position or home. ShyCore adopts all Edit Mode frames (Frames.lua). If an addon adopts one of them later, the frame
-- first goes back to the game's place and size, and the addon's box replaces ShyCore's.
--
-- Secure boxes contain secure buttons, so they can't be shown, hidden, moved or resized in combat. They hide in combat
-- through a state driver unless `inCombat` is set, and changes made in combat are applied after it. Don't resize one in
-- combat.
--
-- Functions. "Units" are the box's; most positions are in UIParent units. Details are at each function.
-- Showing and size
--   Update(box)                        checks `shown` again
--   Apply(box)                         places it again. Call it after `active` has changed
--   Switched(box)                      its `switch` was changed. Fires "SHY_SWITCH"
--   Resize(box, w, h)                  sets its size
--   SetScale(box, scale)               sets its scale from an addon's setting
--   HasSize(box)                       whether the player has set its size
--   ForgetSize(box)                    deletes that size
--   Folded(box, on)                    it is folded to its header, so it can't be resized
--   OpensUp(box)                       whether a piece that folds opens upwards
--   Grip(box, opts)                    gives it resize handles (Grip.lua)
--   Sized(frame)                       lets the player set the width and height of an adopted frame
--   Tall(box, height)                  gives such a frame another height for now
--   Lift(box, units, foot)             raises the bottom edge of an adopted frame for now. Lifted(frame) says how far
--   InLayout(box, comes)               whether it is part of the layout, even if it is hidden now
-- Dragging and menus
--   DragHandle(box, titleBar)          the title bar drags the window
--   Carry(box, control)                a button on the title bar drags it too. UI.MenuButton does this with opts.drag
--   CarryEdit(box, editBox, over)      the same for an edit box
--   Manage(box, frame, menu, when)     a frame drags the box and opens its menu with a right click
--   Menu(box, frame, menu)             only the menu
--   MenuOn(frame, open)                registers a frame's menu for the gamepad
--   RowMenu(box, row, menu)            opens the menu for a row inside the piece
--   ButtonMenu(box, button)            opens the menu from a button
--   ScreenTools(root, before)          adds the lock and Edit Mode to a menu
--   TakeUp(box, byX, byY, lines)       starts a drag from code
--   WasDragged(box)                    in a click handler: whether this press was a drag
--   IsDragging(box)                    whether it is being dragged
--   InHand()                           whether anything is being dragged or resized
--   Hand(who, on)                      reports a drag of something that isn't a piece, like a chat tab
--   DRAG_START                         how far the mouse has to move for a drag, in pixels (UI.MOTION.pull)
--   Regrab(box)                        has to be called if it repositions itself during a drag
--   Guide(frame), Unguide()            snapping for a game window that an addon drags itself
--   GridStep(v)                        rounds a distance to the grid, unless Shift is held
--   HangFrom(box, to, point, x, y)     the frame to anchor to if `to` is a texture, and the offsets from it
-- The lock
--   SetLocked(on), Locked()            the screen lock: nothing can be moved or resized outside Edit Mode
--   IsHeld(box)                        whether it can't be moved now because of the lock
--   Holding()                          whether the lock is in effect: it is on and Edit Mode isn't open. Says nothing
--                                      about combat
-- Position
--   SetHome(box, point, scale, size)   sets its home. point nil: back to its normal home
--   HomeShift(box, game)               the distance from where it is to its home
--   IsPlaced(box)                      whether the player has moved it
--   IsChanged(box)                     whether the player has moved, sized, scaled or docked it
--   Release(box)                       saves where it is now as the player's position
--   Forget(box, size)                  deletes its saved position, and its size with `size`
--   Spot(box), SetSpot(box, spot)      a copy of its saved position, and putting that back
--   Places(), PutPlaces(kept)          the same for all pieces. PutPlace(box, saved) for one of them
--   Entry(box, make)                   its table in ShyCoreDB.hud
--   Inherit(id, from)                  moves the saved entry of an old id to a new one
--   ResetAll()                         resets all pieces except windows
--   LetStand(box)                      forgets where an adopted frame was, without moving it
--   StandAs(box, other)                gives an adopted frame the place of another
--   Seated(box)                        whether a Shy addon has given an adopted frame its home
--   LinkTopLeft(flag, ids, heights)    makes windows share one position
--   KeepOnScreen(frame, region)        only this region of an adopted frame has to stay on the screen. nil: all of it
--   WhenPlaced(id, fn)                 calls fn(id) whenever this piece was placed, once nothing glides or is dragged.
--                                      Only for Shy's boxes, which can be created later
--   Attach(box, to, point, relativePoint, x, y)   anchors it to another box for now
-- Docking
--   Dock(box, side)                    docks a box to its host, or undocks it with false
--   DockTo(box, host, side)            docks it to any host
--   Docked(box)                        the side of its host it is on, or nil
--   HostOf(box)                        its host, or nil
--   DockedByHand(box)                  its host, if the player docked it there
--   Refused(box, other)                why it can't dock to `other`, or nil
--   Stuck(box)                         where on its host's side it is: host, side, level, offset
--   StickAt(box, offset, level)        moves it along that side
--   Against(box)                       which of its sides touches something
--   Stacked(host, side)                the height of the `stack` pieces there. Pieces an addon places on that side have
--                                      to start after it
--   ScreenEdge(edge)                   the "top" or "foot" (bottom) of the screen as a host for `stack` pieces. All
--                                      pieces at a home measured from that edge move to make room for its stack
--   EdgeLaid(fn)                       fn(edge) tells how much of that room a layout has already left
--   DockTall(box), DockWide(box)       the height or width it takes from its host now, or nil
--   TallHost(box)                      the host it takes its height from, or nil
--   DockRoom(box, tall, own, also)     how wide it can get next to its host
--   Turning()                          whether the bars docked to the dragged piece are moving to its other side
--   SetHousing(frame, region)          the panel drawn around an adopted frame. HousingOf(frame) returns it
--   SetBlock(region, frames, title)    makes several frames in one panel dock as one. BlockOf(frame) returns it
--   Turns(box, region, tall)           its body opens above its header if there is no room below. TurnedUp(box) says
--                                      whether it does now, DragTurn(box) checks again during a drag
-- Pieces that belong to others
--   Lead(box, leader), Leader(box)     the box is part of another piece and moves with it
--   SetCarried(box, on)                another piece moves it, but it keeps its size
--   SetStill(box, on)                  it is built into another piece
--   SetPart(box, group, out)           it is a part of `group`, joined or taken out. PartOf(box) -> group, out
--   SetDocked(box, on, hold)           it is in the deck. During a resize, hold(box, dx, dy, done) gets how far the
--                                      edge that should stay still has drifted, in UIParent units
--   Fit(box, width, own)               gives it the width of its column
--   GoesWith(box, other)               its home is next to `other` and follows it, so `other` can't dock or snap to it.
--                                      nil or SetHome ends that
--   Cover(box, frame)                  its mover covers another frame, like the deck's column
--   SetOver(box, over)                 how high that column is above the box
-- Finding pieces and room
--   Find(id), Adopted(frame)           the box with that id, or of an adopted frame. nil if there is none
--   Each(fn)                           calls fn(box) for every box
--   TopOf(box)                         its `top` table
--   Stands(box)                        which part of the screen it is in
--   Room(except)                       the empty area in the middle of the screen
--   Corner(window, w, h)               a free spot at the bottom right for a window
--   Clear(l, b, r, t, except)          whether no piece is in that rect
--   OverWindow()                       whether the mouse is over a window
--   WindowOn(l, b, r, t)               whether a window is in that rect
--   AnyWindow()                        whether one of Shy's windows is open
--   Settled()                          has to be called after laying out the whole screen
-- Edit Mode
--   SetUnlocked(on), IsUnlocked()      opens or closes it
--   Toggle()                           the same for its key binding (HUD.TOGGLE)
--   OpenAt(box, words)                 opens it with a piece picked. OpenFor(addon, id) for a piece of an addon
--   Light(box, words)                  lights up a piece
--   Picked()                           the picked piece, and whether it can be changed
--   WantPanel(on), PanelWanted()       opens or closes the panel of the picked piece. Always use this, so there is only
--                                      one way in. PiecePanel.lua provides OnOpen(box) and OnShut()
--   Tab()                              the name tab of the picked piece
--   GripReach()                        how far the handles on the sides and in the corners reach, in screen pixels
--   Extent(box)                        the region its outline goes around, and how far outside of it the line is
--   Sample(box, fn)                    adds an example after Create. Sampling(box) says whether to show it, Samples()
--                                      lists all pieces that have one
--   Groups(), SetGroup(id, on)         which groups of pieces show
--   Overlay(frame, opts)               the look of a mover, also used for the highlights of the game's Edit Mode
--   Veil()                             how dark the world is now, nil if it isn't
--   IsCovered()                        whether the world map is maximized, which hides all pieces
--   LayoutButton(parent, width)        creates an "Edit Mode" button. EditModeKey(button) for an existing one
--   Act                                more functions for the other HUD files
-- Functions another HUD file can wrap. It has to call the one from before.
--   KeyDown(key)                       true: it has handled this key
--   OnPress(box)                       true: it has handled this left press on a mover
--   OnLook(box)                        the look of a mover has changed
--   Sifted(box)                        true: hide this mover, for the search by name
--
-- Bus messages
--   SHY_HUD_LAYOUT (on)                Edit Mode has opened or closed
--   SHY_HUD_CLOSING                    it is about to close and nothing is hidden yet. IsUnlocked() is already false
--   SHY_HUD_PICKED (box, was)          another piece was picked
--   SHY_HUD_PANEL (on, box)            the panel of the picked piece should open or close
--   SHY_HUD_SAMPLES (on)               examples were shown or hidden
--   SHY_HUD_GROUPS                     a group was turned on or off
--   SHY_HUD_BARE (on)                  Alt shows the screen without Edit Mode
--   SHY_HUD_LOCK (on)                  the screen lock
--   SHY_HUD_MOVING, SHY_HUD_MOVED (box)   a drag or resize starts and ends. MOVED also comes when a piece got another
--                                      position in another way
--   SHY_HUD_DRAGGING (box)             on each frame in which the dragged box has moved
--   SHY_HUD_CARRIED (box, host)        the same for a box docked to the dragged one, directly or not
--   SHY_HUD_AGAINST (box, side, level) what HUD.Against returns has changed during a drag
--   SHY_HUD_PREVIEW (box, host, was)   the dragged piece is previewed on `host` (nil: on none). was: the host before.
--                                      Fired inside of HUD.Glide, so what a listener moves glides too
--   SHY_HUD_SIZING (box)               after each step of a resize with a handle
--   SHY_HUD_RESIZED (box)              HUD.Resize has changed the size
--   SHY_HUD_SCALED (box)               its scale was set. For art that is drawn in whole screen pixels
--   SHY_HUD_TALL (box, height)         the player dragged the height while HUD.Tall was in effect
--   SHY_HUD_RESET (box, what)          the player has reset its "place", its "size", or both (nil)
--   SHY_HUD_STACK (host)               the stack on a host has changed
--   SHY_HUD_TURNED (box, up)           its body has turned above or below its header during a drag
--   SHY_HUD_FOLDED (box)               it was folded or opened
--   SHY_HUD_STILL (box)                HUD.SetStill has changed
--   SHY_HUD_PART (box)                 HUD.SetPart has changed
--   SHY_HUD_PLACES                     HUD.PutPlaces has put back all pieces
--   SHY_HUD_RELAID                     the game has laid out its frames again (HUD.Relaid)
--   SHY_SETTLED                        the whole screen was laid out (HUD.Settled), so it can be measured now
--   SHY_HUD_COVERED (on)               the world map was maximized or made small

local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local core = Shy.core
local HUD = {}
Shy.HUD = HUD

local boxes = {}
-- The windows: Shy's, and the game windows with resize corners (HUD.Window). seen: those on screen at the last lookup,
-- at: when that was, stale: one opened or closed since, KEEP: the most seconds a lookup is used.
local windows = { seen = {}, at = 0, stale = true, KEEP = 0.5 }
local owners = {}          -- Blizzard frame -> its adopted box
local unlocked = false     -- Edit Mode is open, ours or the game's
local alongside = false    -- unlocked because the game's Edit Mode is open
local covered = false      -- the world map is full screen, so no box shows (see Covered)
local selected             -- the piece picked in Edit Mode. The arrow keys move it
local waiting = {}         -- secure boxes with changes to apply after combat
-- Set further down:
local Follow               -- places everything docked to a box again
local Rect                 -- a box's rectangle in UIParent units
local Face                 -- the edges a box has on screen, which can differ from its frame's
local MoverShown           -- whether a box's mover shows
local Look                 -- updates a mover's look
local dragging             -- the box being dragged
local keeps = false        -- true: the dragged box follows the mouse and only snaps when dropped (HUD.TakeUp).
                           -- A function: it snaps while that returns true
local Show = {}            -- pieces Edit Mode shows that aren't visible in play
local Samples = { list = {}, by = {}, on = false, up = 0 }   -- example content for pieces that are empty
local Measure = {}         -- the moved piece's distances to the other pieces and the screen's edges
local GRID = 16
-- How dragging feels. Distances are UIParent units, speeds units per second. A "seat" is a spot to dock at.
--   snap        a dragged edge this close to a line (the screen's, the grid's, another piece's edge) snaps to it
--   seam        the gap between two pieces
--   seat        a box dropped this close to its home goes home
--   rejoin      a piece this close to a seat docks there
--   stay        the current line or seat counts as this much closer, so the piece doesn't flicker between two
--   push        a piece pushed past the spot where its skirt lands moves on by at least this much (Hand.Need)
--   keep        this much of a piece dragged off the screen with Shift stays visible, so you can grab it again
-- The reach grows with the drag's speed. slow and fast are the speeds at the two ends. At slow, snapSlow and rejoinSlow
-- replace snap and rejoin.
--   smooth      the share of the newest sample in the measured speed
--   hold        the least distance needed to pull a piece out of its seat, however slow the drag
-- Rails: a piece on a seat or line that moves mostly along it stays on it.
--   rail        "mostly along": this many times as far along as across
--   breakSlow, breakFast   how far across the mouse must go to leave the rail, at the slow and the fast speed
--   border      strong lines (a twin's, see Hand.Like, or a border that a resized edge meets) reach this share of a
--               seat's reach
--   twinPull    a twin's distance is multiplied by this when compared with a seat's other places
-- A window next to another docks within a fixed distance, whatever the speed (Snap):
--   windowIn    it docks within this distance of the side, after the seam
--   windowOut   it undocks this far away (plus stay). Larger than windowIn, so it doesn't flicker
--   align       within this of the host's near edge, middle or far edge it lines up with it
--   near        two pieces are near twins if the smaller is at least this share of the larger in both directions
local FEEL = { snap = 5, seam = 4, seat = 12, rejoin = 36, stay = 2, push = 8, keep = 16,
	slow = 90, fast = 900, smooth = 0.4, snapSlow = 1, rejoinSlow = 6, hold = 12, windowIn = 12, windowOut = 16, align = 10,
	rail = 2.5, breakSlow = 6, breakFast = 22, border = 0.6, twinPull = 0.5, near = 0.75 }
HUD.FEEL = FEEL
local SNAP = FEEL.snap
local SEAM = FEEL.seam
HUD.SEAM = SEAM
-- Where the boss frames go without a layout of ours: their top right corner, from the screen's top right corner.
HUD.BOSSES = { x = -316, y = -196 }
-- The seam in UIParent units, rounded to whole screen pixels.
function HUD.Seam()
	local per = Shy.Per(UIParent)
	return per and math.floor(SEAM * per + 0.5) / per or SEAM
end
local SEAT = FEEL.seat
local REJOIN = FEEL.rejoin
local STAY = FEEL.stay
local PUSH = FEEL.push
local KEEP = FEEL.keep
local MIN_SCALE, MAX_SCALE = 0.5, 2

local function Saved(box)
	return core.db.hud[box.id]
end

-- The piece a box is part of (HUD.Lead), or the box itself. Dragging the box drags this.
local function Lead(box)
	local n = 0
	while box.leader and n < 8 do box, n = box.leader, n + 1 end
	return box
end

-- Drops a box's saved entry when nothing in it differs from the defaults.
local function Tidy(box)
	local saved = Saved(box)
	if not saved or saved.x or saved.w or saved.dock ~= nil or saved.dockTo or saved.along or saved.order or saved.chrome then return end
	if saved.scale and math.abs(saved.scale - (box.foreign and (box.homeScale or 1) or box.givenScale or 1)) > 0.001 then return end
	core.db.hud[box.id] = nil
end

local function Keep(box)
	local saved = core.db.hud[box.id] or {}
	core.db.hud[box.id] = saved
	return saved
end

-- Undocks a box in its saved entry. A piece made to dock saves `dock = false`, since nil would mean its default side.
-- The host is always cleared: with dockTo kept, the box would still count as docked and its old host could never dock
-- to it.
local function Loosen(box)
	local saved = Keep(box)
	saved.snug = nil
	if box.dock then
		saved.dock, saved.dockTo, saved.along = false, nil, nil
	else
		saved.dock, saved.dockTo, saved.along = nil, nil, nil
	end
end

-- Adds an undo step (Undo.lua). box: nil when any piece may have changed. what: a word for the step. run: true to
-- continue the last step (a key held down).
local function Changed(box, what, run)
	if HUD.Undo then HUD.Undo.Note(box, what, run) end
end

-- The box's scale relative to UIParent. Divide UIParent units by it to get the box's units, which anchor offsets use.
-- An adopted frame can have a scaled parent (the objective tracker).
-- carry.ui: UIParent's scale, read once per drag (Hand.Scale).
local carry = {}
local function Scaled(box)
	return box:GetEffectiveScale() / (carry.ui or UIParent:GetEffectiveScale())
end

-- True if the box can't be moved, shown or hidden right now, because it's protected and you're in combat. A frame also
-- becomes protected by holding a protected frame, or by having one anchored to it (a window with a secure × button).
local function Busy(box)
	if box.secure or (box.foreign ~= nil and box.foreign:IsProtected()) then return InCombatLockdown() end
	return InCombatLockdown() and box:IsProtected()
end

local function Active(box)
	return not box.activeFn or box.activeFn() == true
end

local function Scalable(box)
	return not box.foreign or box.scalable == true
end

-- False when it can't be told: an adopted frame's visibility can be secret.
local function Visible(frame)
	local shown = frame:IsVisible()
	return not issecretvalue(shown) and shown == true
end

-- On an Edit Mode frame, SetPoint is EditModeSystemMixin:SetPointOverride, which also calls Edit Mode's manager. The
-- original is SetPointBase (SetScaleBase for SetScale). A `plain` box uses those, so that no Edit Mode code runs
-- tainted. Protected frames (action bars) need this.
local function Clear(box)
	if box.plain and box.ClearAllPointsBase then box:ClearAllPointsBase() else box:ClearAllPoints() end
end
-- The game refuses to anchor a protected frame to a texture, or to a frame that is itself anchored to one. This finds
-- a frame to use instead of `to`. Returns frame, x, y: the offset from that frame's `rel` point, in the box's units.
-- Returns to, x, y unchanged if `to` is a frame.
--   A texture anchored to one frame by its two corners: that frame, so the box still follows when it moves or resizes.
--   Any other texture: its parent, with the distance between the two as it is now.
function HUD.HangFrom(box, to, rel, x, y)
	x, y = x or 0, y or 0
	if to == UIParent or type(to) ~= "table" or not to.IsObjectType or to:IsObjectType("Frame") then return to, x, y end
	rel = rel or "CENTER"
	-- `rel` as fractions of the size: 0 is left or bottom, 1 is right or top.
	local ax = rel:find("LEFT", 1, true) and 0 or rel:find("RIGHT", 1, true) and 1 or 0.5
	local ay = rel:find("BOTTOM", 1, true) and 0 or rel:find("TOP", 1, true) and 1 or 0.5
	local own = box:GetEffectiveScale()
	if to:GetNumPoints() == 2 then
		local p1, t1, r1, x1, y1 = to:GetPoint(1)
		local p2, t2, r2, x2, y2 = to:GetPoint(2)
		local secret = issecretvalue(p1) or issecretvalue(t1) or issecretvalue(r1) or issecretvalue(x1) or issecretvalue(y1)
			or issecretvalue(p2) or issecretvalue(t2) or issecretvalue(r2) or issecretvalue(x2) or issecretvalue(y2)
		if not secret and p1 == "BOTTOMRIGHT" then p1, r1, x1, y1, p2, r2, x2, y2 = p2, r2, x2, y2, p1, r1, x1, y1 end
		if not secret and p1 == "TOPLEFT" and r1 == p1 and p2 == "BOTTOMRIGHT" and r2 == p2 and t1 and t1 == t2
			and t1:IsObjectType("Frame") then
			local k = to:GetEffectiveScale() / own
			return t1, x + (x1 + (x2 - x1) * ax) * k, y + (y2 + (y1 - y2) * ay) * k
		end
	end
	local on = to:GetParent()
	local l, b, w, h = to:GetLeft(), to:GetBottom(), to:GetWidth(), to:GetHeight()
	local fl, fb, fw, fh = on:GetLeft(), on:GetBottom(), on:GetWidth(), on:GetHeight()
	if not (l and b and w and h and fl and fb and fw and fh) or issecretvalue(l) or issecretvalue(b) or issecretvalue(w)
		or issecretvalue(h) or issecretvalue(fl) or issecretvalue(fb) or issecretvalue(fw) or issecretvalue(fh) then
		return on, x, y
	end
	local s, fs = to:GetEffectiveScale(), on:GetEffectiveScale()
	return on, x + ((l + w * ax) * s - (fl + fw * ax) * fs) / own, y + ((b + h * ay) * s - (fb + fh * ay) * fs) / own
end
local function Anchor(box, point, to, ...)
	if to ~= UIParent and type(to) == "table" and to.IsObjectType and not to:IsObjectType("Frame") then
		local rel, x, y = ...
		rel = rel or point
		to, x, y = HUD.HangFrom(box, to, rel, x, y)
		if box.plain and box.SetPointBase then box:SetPointBase(point, to, rel, x, y) else box:SetPoint(point, to, rel, x, y) end
		return
	end
	if box.plain and box.SetPointBase then box:SetPointBase(point, to, ...) else box:SetPoint(point, to, ...) end
end
local function ScaleTo(box, scale)
	if box.plain and box.SetScaleBase then box:SetScaleBase(scale) else box:SetScale(scale) end
	Shy:Fire("SHY_HUD_SCALED", box)
end

-- Blizzard frames the player can resize (HUD.Sized) -> the size Blizzard last gave them.
local sized = setmetatable({}, { __mode = "k" })

-- Sets an adopted frame's size: the saved one, else the one its home gives it, else Blizzard's. A lift (HUD.Lift) is
-- subtracted from the height.
local function ApplySize(box, saved, active)
	local own = sized[box.foreign]
	local lift = box.lift or 0
	if not own and lift == 0 and not box.lifted then return end
	local w, h
	if own and active and saved and saved.w and saved.h then
		w, h = saved.w, saved.h
		box.resized = true
	elseif own and active and box.givenSize then
		w, h = box.givenSize[1], box.givenSize[2]
		box.resized = true
	elseif box.resized or lift > 0 or box.lifted then
		box.resized = nil
		local base = own or box.unlifted
		if base then w, h = base.w, base.h end
	end
	-- A height set by HUD.Tall wins over all of those.
	if own and active and box.tallAs then
		w, h = w or own.w, box.tallAs
		box.resized = true
	end
	if not (w and h) then return end
	box.applying = true
	box:SetSize(w, h - lift)
	box.applying = false
end

-- The share of a lift to add to an anchor's y so that the frame's top stays in place: 1 for a bottom point, 0.5 for a
-- middle one, 0 for a top one.
local function Rise(point)
	if type(point) ~= "string" or point:find("TOP") then return 0 end
	return point:find("BOTTOM") and 1 or 0.5
end

-- Whether a box already has exactly this one anchor to UIParent. Blizzard's layout passes set an adopted frame's scale
-- and points over and over, and each call leads back here. Setting the same point again would run every SetPoint hook
-- for nothing.
local function Stands(box, point, relativePoint, x, y)
	if box:GetNumPoints() ~= 1 then return false end
	local p, to, rp, px, py = box:GetPoint(1)
	if issecretvalue(px) or issecretvalue(py) or issecretvalue(p) or issecretvalue(rp) then return false end
	return p == point and to == UIParent and rp == relativePoint and type(px) == "number" and type(py) == "number"
		and math.abs(px - x) < 0.01 and math.abs(py - y) < 0.01
end

-- A placed piece is anchored to the nearest screen edge, corner or the middle, so it keeps its distance at any
-- resolution and UI scale. Its saved entry has:
--   ax, ay    which screen point: 0, 0.5 or 1 across and up
--   dx, dy    how far the piece's corner is from it, in the piece's units
--   over      the height of the column over it when it was placed (Edge.Grown)
--   x, y, top its left, bottom and top. Older entries have only these. They get the rest when their piece is next on
--             screen (Edge.Sweep)
-- Near the right edge the piece is anchored by its right side and near the top by its top, so it grows away from them.
-- Anywhere else it's by its left and bottom. A window always is, so its left edge stays when its width changes (Across
-- keeps it on the screen). A `hang` piece is anchored by its top or its bottom, whichever screen edge is nearer.
-- FAR: the largest offset you can type, UIParent units.
local Edge = { ACROSS = { [0] = "LEFT", [0.5] = "", [1] = "RIGHT" }, UP = { [0] = "BOTTOM", [0.5] = "", [1] = "TOP" }, WAIT = 0.5, FAR = 4000 }

function Edge.Third(middle, whole)
	return middle < whole / 3 and 0 or middle > 2 * whole / 3 and 1 or 0.5
end

function Edge.Point(ax, ay)
	local point = Edge.UP[ay] .. Edge.ACROSS[ax]
	return point == "" and "CENTER" or point
end

-- The piece's corner to anchor: 0 or 1 across, 0 or 1 up.
function Edge.Own(box, saved)
	local across = saved.ax == 1 and not box.window and 1 or 0
	if box.hang then return across, saved.top and 1 or 0 end
	if box.window then return across, 0 end
	return across, saved.ay == 1 and 1 or 0
end

function Edge.Drop(saved)
	saved.ax, saved.ay, saved.dx, saved.dy, saved.over = nil, nil, nil, nil, nil
end

-- The height of the column above a piece that is at the bottom of one (HUD.SetOver), or nil. For a piece created with
-- `over`, box.over is true instead of a height.
function Edge.Column(box)
	local over = box.over
	return type(over) == "number" and over or nil
end

-- How much that column has grown since the piece was placed. The piece moves down by that much, so the column's top
-- stays where you put it.
function Edge.Grown(box, saved)
	local over = Edge.Column(box)
	return over and saved.over and over - saved.over or 0
end

-- Limits `y` so the whole column stays on the screen. If it's too tall, its top wins.
function Edge.Under(box, saved, point, relativePoint, y)
	local over = Edge.Column(box)
	if not over or saved.off then return y end
	local s, tall, height = Scaled(box), UIParent:GetHeight(), box:GetHeight()
	local level = relativePoint:sub(1, 3) == "TOP" and tall or relativePoint:sub(1, 6) == "BOTTOM" and 0 or tall / 2
	local foot = level / s + y - (point:sub(1, 3) == "TOP" and height or 0)
	local kept = math.min(math.max(foot, 0), tall / s - height - over)
	return y + kept - foot
end

-- Works out ax, ay, dx and dy from an entry's x, y and top, for the piece's current size.
function Edge.Keep(box, saved)
	local s = Scaled(box)
	local w, h = box:GetWidth(), box:GetHeight()
	if not (saved.x and saved.y) or issecretvalue(w) or issecretvalue(h) or issecretvalue(s) or s <= 0 then return Edge.Drop(saved) end
	local wide, tall = UIParent:GetWidth() / s, UIParent:GetHeight() / s
	local bottom = saved.top and box.hang and saved.top - h or saved.y
	-- An older version could save `true` here.
	if type(saved.over) ~= "number" then saved.over = Edge.Column(box) end
	saved.ax, saved.ay = Edge.Third(saved.x + w / 2, wide), Edge.Third(bottom + (h + (saved.over or 0)) / 2, tall)
	local across, up = Edge.Own(box, saved)
	saved.dx = saved.x + across * w - saved.ax * wide
	saved.dy = bottom + up * h - saved.ay * tall
end

-- The anchor for an entry: the piece's point, the screen's point, x, y.
function Edge.Held(box, saved)
	local point, to = Edge.Point(Edge.Own(box, saved)), Edge.Point(saved.ax, saved.ay)
	return point, to, saved.dx, Edge.Under(box, saved, point, to, saved.dy - Edge.Grown(box, saved))
end

-- Sets only the anchor. HUD.Apply also does size, scale and docking.
function Edge.Seat(box, saved)
	if not saved.ax or Busy(box) then return end
	local point, to, x, y = Edge.Held(box, saved)
	if Stands(box, point, to, x, y) then return end
	box.applying = true
	if box.foreign then
		Clear(box)
		Anchor(box, point, UIParent, to, x, y)
	else
		box:ClearAllPoints()
		box:SetPoint(point, UIParent, to, x, y)
	end
	box.applying = false
end

-- While the game applies a layout it measures its frames: the side bars get the room between the minimap and the menu.
-- If we move the minimap low during that, there's no room and the bars are never placed. So game frames stay where the
-- game puts them until it's done, and then go to our positions.
Edge.late = {}   -- the boxes that wait, in order, and each as a key
function Edge.Aside(box)
	if EditModeManagerFrame.layoutApplyInProgress ~= true or Edge.late[box] then return end
	Edge.late[box] = true
	Edge.late[#Edge.late + 1] = box
	-- In case the game's code errors and UpdateLayoutInfo never finishes.
	if #Edge.late == 1 then C_Timer.After(0, Edge.Rejoin) end
end
function Edge.Rejoin()
	local late = Edge.late
	if #late == 0 then return end
	Edge.late = {}
	for _, box in ipairs(late) do
		if not box.retired then HUD.Apply(box) end
	end
end
hooksecurefunc(EditModeManagerFrame, "UpdateLayoutInfo", function() Edge.Rejoin() end)

-- Updates an entry's x, y and top to where the piece is now.
function Edge.Mirror(box, saved)
	local left, bottom = box:GetLeft(), box:GetBottom()
	if not left or issecretvalue(left) or issecretvalue(bottom) then return end
	saved.x, saved.y = left, bottom + Edge.Grown(box, saved)
	if saved.top then saved.top = box:GetTop() end
end

-- Adds ax, ay, dx and dy to older entries, for pieces that are on screen. After the screen changed size (Edge.stale) it
-- also places the others again and updates their x, y and top. Skipped in Edit Mode, where it would count as a change
-- you made.
function Edge.Sweep()
	Edge.armed = nil
	if unlocked then return end
	-- Placing a piece during a drag would pull it from the mouse. Edge.due runs this again after the drop.
	if HUD.InHand() then
		Edge.due = true
		return Edge.Later()
	end
	Edge.due = nil
	local stale = Edge.stale
	Edge.stale, Edge.sweeping = nil, true
	for _, box in ipairs(boxes) do
		local saved = not box.leader and box.id and core.db.hud[box.id] or nil
		if saved and saved.x and not Busy(box) and Visible(box) then
			local w, h = box:GetWidth(), box:GetHeight()
			if saved.ax ~= nil then
				if stale then
					HUD.Apply(box)
					Edge.Mirror(box, saved)
				end
			elseif not issecretvalue(w) and not issecretvalue(h) and w > 0 and h > 0 then
				Edge.Keep(box, saved)
				HUD.Apply(box)
			end
		end
	end
	Edge.sweeping = nil
end
Edge.Swept = Shy.Clocked("hud: places take their edge", function() Edge.Sweep() end)

function Edge.Later()
	if Edge.armed or Edge.sweeping then return end
	Edge.armed = true
	C_Timer.After(Edge.WAIT, Edge.Swept)
end

-- The screen's top and bottom as hosts that `stack` pieces can dock to. Each is a frame one unit tall just off the
-- screen, a seam narrower on the left and right. Pieces dock on the side facing the screen (host.edge) and are as wide
-- as the host. They aren't in `boxes` and Edit Mode never shows them. Get one by id with HUD.Find, by name with
-- HUD.ScreenEdge.
Edge.hosts, Edge.NAMES = {}, { "top", "foot" }
Edge.byId = {}   -- the first box in `boxes` with each id, for HUD.Find
function Edge.Host(name, id, edge, title, words)
	local host = CreateFrame("Frame", nil, UIParent)
	host.id, host.edge, host.title, host.says, host.host = id, edge, title, words, true
	host:SetSize(1, 1)
	host:SetPoint(edge == "BOTTOM" and "BOTTOM" or "TOP", UIParent, edge == "BOTTOM" and "TOP" or "BOTTOM", 0, 0)
	Edge.hosts[name], Edge.hosts[id] = host, host
end
Edge.Host("top", "screen.top", "BOTTOM", "Top of the screen", "top of the screen")
Edge.Host("foot", "screen.foot", "TOP", "Bottom of the screen", "bottom of the screen")
-- Sizes both hosts to the screen.
function Edge.Fit()
	local wide = math.max(1, UIParent:GetWidth() - 2 * SEAM)
	for _, name in ipairs(Edge.NAMES) do
		local host = Edge.hosts[name]
		if math.abs(host:GetWidth() - wide) > 0.01 then
			host:SetWidth(wide)
			if Follow then Follow(host) end
		end
	end
end
Edge.Fit()
function HUD.ScreenEdge(name)
	return Edge.hosts[name]
end

-- The frame scale one of the game's anchors was set at. The game divides its offsets by the frame's current scale, which
-- can be Shy's, so each anchor remembers it.
local function SetAt(box, point)
	return point.scale or box.homeScale or 1
end

-- The room an edge's stack takes, minus what a layout already left for it in the game frames' positions (HUD.EdgeLaid).
-- UIParent units, never below 0.
function Edge.Room(name)
	local done = Edge.laid and Edge.laid(name) or 0
	return math.max(0, HUD.Stacked(Edge.hosts[name], name == "top" and "BOTTOM" or "TOP") - done)
end

-- How far down a game frame at its home moves to clear the bars docked to a screen edge, in UIParent units. Negative is
-- up, for the bottom edge. Every frame the game anchored to that edge moves by the same amount, so they keep their
-- places relative to each other. 0 for a frame anchored to the screen's middle.
function Edge.Sink(box)
	local home = box.home
	if #home ~= 1 then return 0 end
	local at = home[1]
	local to, relative = at[2], at[3]
	if not ((to == UIParent or to == "UIParent") and type(relative) == "string") then return 0 end
	if relative:sub(1, 3) == "TOP" then return Edge.Room("top") end
	if relative:sub(1, 6) == "BOTTOM" then return -Edge.Room("foot") end
	return 0
end

-- The same as Edge.Sink for one of our pieces, but only while it's at the home its addon created it with. If a layout
-- gave it another one, that already leaves room for the bars. 0 for windows and for boxes with `follow`, and in a layout
-- where nothing moves for the bars (HUD.EdgeLaid's fn returns math.huge).
function Edge.Made(box)
	local p, made = box.defaultPoint, box.madePoint
	if box.window or box.followFn or type(p) ~= "table" or type(made) ~= "table" then return 0 end
	if p ~= made and not (p[1] == made[1] and p[2] == made[2] and p[3] == made[3] and p[4] == made[4]) then return 0 end
	local relative = p[2]
	if type(relative) ~= "string" or Edge.laid and Edge.laid("top") == math.huge then return 0 end
	if relative:sub(1, 3) == "TOP" then return HUD.Stacked(Edge.hosts.top, "BOTTOM") end
	if relative:sub(1, 6) == "BOTTOM" then return -HUD.Stacked(Edge.hosts.foot, "TOP") end
	return 0
end

-- Places everything again that moves with an edge's stack. Call it when a stack or HUD.EdgeLaid's result changed.
function Edge.Resink()
	for _, box in ipairs(boxes) do
		if box.foreign then
			if box.sunk or Edge.Sink(box) ~= 0 then HUD.Apply(box) end
		elseif box.edged or Edge.Made(box) ~= 0 then
			HUD.Apply(box)
		end
	end
end

-- The game's two managed containers: the bottom one over its action bars (the cast bar, the extra ability) and the right
-- one next to its side bars (the objectives). The game places them clear of its visible bars only. When a ShyBars bar
-- replaces a game bar, the game's is hidden, so the container would overlap Shy's. Frames in it then move up or left by
-- the room the game would have left. Only counts for a bar that overlaps the game bar it replaces.
-- gap: the game's distance between the right container and the side bars (EditModeUtil:GetRightContainerAnchor).
-- rise, aside: how far the bottom one moves up and the right one left, UIParent units (Stacks.Measure).
local Stacks = { BARS = { bar1 = "bottom", bar2 = "bottom", bar3 = "bottom", bar4 = "right", bar5 = "right" },
	FRAMES = { bottom = "BottomManagedFrameContainer", right = "RightManagedFrameContainer" }, gap = 5, rise = 0, aside = 0 }

-- A frame's rect in UIParent units: left, bottom, right, top. nil when it can't be read.
function Stacks.Rect(frame)
	local l, b, r, t = frame:GetLeft(), frame:GetBottom(), frame:GetRight(), frame:GetTop()
	if not (l and b and r and t) or issecretvalue(l) or issecretvalue(b) or issecretvalue(r) or issecretvalue(t) then return nil end
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return { l * k, b * k, r * k, t * k }
end

-- Fills in the SetPoint arguments the game left out: point, frame, relativePoint, x, y. No frame means the parent, no
-- relativePoint means the same point. The containers anchor their frames with just point, x, y.
function Stacks.Full(box, at)
	local point, to, rel, x, y = at[1], at[2], at[3], at[4], at[5]
	local parent = box.foreign and box.foreign:GetParent()
	if type(to) == "number" then return point, parent, point, to, rel end
	if type(to) == "string" then to = rawget(_G, to) end
	if to == nil then to = parent end
	if type(rel) == "number" then return point, to, point, rel, x end
	return point, to, rel or point, x or 0, y or 0
end

-- Which container a frame is: "bottom", "right", or nil.
function Stacks.Of(to)
	if type(to) ~= "table" then return nil end
	for side, name in pairs(Stacks.FRAMES) do
		local stack = rawget(_G, name)
		if stack and (to == stack or to == stack.BottomManagedLayoutContainer) then return side end
	end
	return nil
end

-- Returns rise, aside. Measured once per frame.
function Stacks.Measure()
	local now = GetTime()
	if Stacks.at == now then return Stacks.rise, Stacks.aside end
	Stacks.at, Stacks.rise, Stacks.aside = now, 0, 0
	local bars = Shy.Bars
	if not (bars and bars.StandIn) then return 0, 0 end
	local top, left
	for _, game in ipairs(bars.Game()) do
		local side, frame = Stacks.BARS[game.id], game.frame
		local mine = side and frame and bars.StandIn(game.id)
		if mine and mine ~= frame and game:Visible() == false and mine:IsVisible() == true
			and (not frame.IsInDefaultPosition or frame:IsInDefaultPosition()) then
			local a, b = Stacks.Rect(frame), Stacks.Rect(mine)
			if a and b and a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then
				if side == "bottom" then
					top = math.max(top or a[4], a[4], b[4])
				else
					left = math.min(left or a[1], a[1], b[1])
				end
			end
		end
	end
	local foot = top and rawget(_G, Stacks.FRAMES.bottom)
	local at = foot and Stacks.Rect(foot)
	if at then Stacks.rise = math.max(0, top + (BOTTOM_FRAME_CONTAINER_MARGIN or 0) - at[2]) end
	local beside = left and rawget(_G, Stacks.FRAMES.right)
	at = beside and Stacks.Rect(beside)
	if at then Stacks.aside = math.max(0, at[3] - (left - Stacks.gap)) end
	return Stacks.rise, Stacks.aside
end

-- How far a game frame moves for its container: x (negative is left) and y, UIParent units. 0, 0 if it isn't in one.
function Edge.Stack(box)
	local which
	for _, at in ipairs(box.home) do
		local _, to = Stacks.Full(box, at)
		local side = Stacks.Of(to)
		if not side or (which and side ~= which) then return 0, 0 end
		which = side
	end
	if not which then return 0, 0 end
	local rise, aside = Stacks.Measure()
	if which == "bottom" then return 0, rise end
	return -aside, 0
end

-- Places the containers' frames again, after an action bar changed or the game moved a container.
function Edge.Restack()
	Stacks.soon = nil
	Stacks.at = nil
	for _, box in ipairs(boxes) do
		if box.foreign and not box.retired then
			local x, y = Edge.Stack(box)
			if box.stacked or x ~= 0 or y ~= 0 then HUD.Apply(box) end
		end
	end
end
function Stacks.Soon()
	if Stacks.soon then return end
	Stacks.soon = true
	C_Timer.After(0, Edge.Restack)
end
Shy:On("SHY_BARS", Stacks.Soon)
for _, name in pairs(Stacks.FRAMES) do
	local stack = rawget(_G, name)
	if stack then hooksecurefunc(stack, "SetPoint", Stacks.Soon) end
end

-- fn(edge) returns the room a layout already left for the bars docked to that edge ("top" or "foot") when it placed the
-- game's frames, in UIParent units. Those frames then move only by the rest (Edge.Sink). math.huge: no frame and none of
-- our pieces move for the bars. Call it again when the result changes.
function HUD.EdgeLaid(fn)
	Edge.laid = fn
	Edge.Resink()
end

-- Places an adopted frame. Position: the saved one, else its home (SetHome), else Blizzard's anchors. Scale: the same
-- order, and a home's scale is relative to Blizzard's.
-- docked: sets only size and scale. HUD.Apply anchors it to its host.
local function ApplyForeign(box, docked)
	if box.handSized then return end
	local saved = Saved(box)
	local active = Active(box)
	ApplySize(box, saved, active)
	local ours = not docked and saved ~= nil and saved.x ~= nil and active
	local given = not docked and not ours and box.given ~= nil and active
	local scale = box.scalable and active and saved and saved.scale or nil
	local lift = box.lift or 0
	local sink = not docked and not ours and not given and Edge.Sink(box) or 0
	local across, rise = 0, 0
	if not docked and not ours and not given then across, rise = Edge.Stack(box) end
	local stacked = across ~= 0 or rise ~= 0
	if not docked and not ours and not given and not box.placed and not scale and not box.scaled and lift == 0
		and not box.lifted and sink == 0 and not box.sunk and not stacked and not box.stacked then return end
	box.applying = true
	if box.scalable then
		local homed = given and box.givenScale and (box.homeScale or 1) * box.givenScale or nil
		local want = scale or homed or box.homeScale
		if want and math.abs(box:GetScale() - want) > 0.001 then ScaleTo(box, want) end
		box.scaled = scale ~= nil or homed ~= nil
	end
	if docked then
		box.applying = false
		return
	end
	if ours then
		local point, to, x, y = "BOTTOMLEFT", "BOTTOMLEFT", saved.x, saved.y
		if saved.ax then point, to, x, y = Edge.Held(box, saved) else Edge.Later() end
		if not Stands(box, point, to, x, y + lift) then
			Clear(box)
			Anchor(box, point, UIParent, to, x, y + lift)
		end
	elseif given then
		-- A home is in UIParent units, anchor offsets are in the frame's.
		local p, s = box.given, Scaled(box)
		local y = p[4] / s + Rise(p[1]) * lift
		if not Stands(box, p[1], p[2], p[3] / s, y) then
			Clear(box)
			Anchor(box, p[1], UIParent, p[2], p[3] / s, y)
		end
	elseif #box.home > 0 then
		-- The game's offsets, converted from the scale they were set at to the frame's scale now.
		local now, s = box:GetScale(), Scaled(box)
		local down, dx, dy = sink / s, across / s, rise / s
		Clear(box)
		for _, point in ipairs(box.home) do
			local k = SetAt(box, point) / now
			local up = Rise(point[1]) * lift - down + dy
			if k ~= 1 or up ~= 0 or dx ~= 0 then
				local p, to, rel, x, y = Stacks.Full(box, point)
				Anchor(box, p, to, rel, x * k + dx, y * k + up)
			else
				Anchor(box, unpack(point))
			end
		end
	end
	box.applying = false
	box.placed = ours or given
	box.lifted = lift > 0 or nil
	box.sunk = sink ~= 0 or nil
	box.stacked = stacked or nil
end

-- Turns a `hang` box's anchor around when it doesn't fit. Anchored by its top it grows down. If that goes off the screen
-- it's put on the screen's bottom and grows up instead. The same the other way around for one anchored by its bottom. A
-- box taller than the screen keeps its anchor. y is in the box's units.
local function Room(box, point, relativePoint, y)
	if not box.hang or box.docked or box.carried then return point, relativePoint, y end
	local up = point:sub(1, 6) == "BOTTOM"
	if not up and point:sub(1, 3) ~= "TOP" then return point, relativePoint, y end
	local s, tall = Scaled(box), UIParent:GetHeight()
	local level = relativePoint:sub(1, 3) == "TOP" and tall or relativePoint:sub(1, 6) == "BOTTOM" and 0 or tall / 2
	local height = box:GetHeight() * s
	if height >= tall then return point, relativePoint, y end
	if up and level + y * s + height <= tall then return point, relativePoint, y end
	if not up and level + y * s - height >= 0 then return point, relativePoint, y end
	-- Swaps TOP and BOTTOM and keeps LEFT or RIGHT: "TOPLEFT" becomes "BOTTOMLEFT".
	local across = relativePoint:gsub("^TOP", ""):gsub("^BOTTOM", "")
	if across == "CENTER" then across = "" end
	if up then return "TOP" .. point:sub(7), "TOP" .. across, 0 end
	return "BOTTOM" .. point:sub(4), "BOTTOM" .. across, 0
end

-- Limits a window's x so it stays on the screen as its width changes. This isn't saved, so the window goes back when
-- it's narrower again. x is in the box's units.
local function Across(box, point, relativePoint, x)
	if not box.window then return x end
	local s, sw = Scaled(box), UIParent:GetWidth()
	local w = box:GetWidth() * s
	local base = relativePoint:find("LEFT") and 0 or relativePoint:find("RIGHT") and sw or sw / 2
	local left = base + x * s - (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2)
	box.across = nil
	if left + w > sw then left = math.max(0, sw - w) elseif left < 0 then left = 0 else return x end
	box.across = true   -- moved aside, so it has to be placed again when its width changes
	return (left - base + (point:find("LEFT") and 0 or point:find("RIGHT") and w or w / 2)) / s
end

-- Docking: a piece anchored to a side of another one (its host), a seam away, so the two move together.
--
-- "Made host" and "made side" are the ones in its definition (`dock`). The saved entry has:
--   dock      "LEFT", "RIGHT", "TOP" or "BOTTOM". nil: the made side. false: not docked
--   dockTo    the host's id, if it isn't the made host
-- When placed it tries, in this order: its side, past what's already docked there, the opposite side, then the other two
-- sides (more room first). If nothing fits it goes where most of it is visible. Windows on one host are placed in the
-- order they opened, so an open one keeps its spot.

local SIDES = { "LEFT", "RIGHT", "TOP", "BOTTOM" }
local OTHER_SIDE = { LEFT = "RIGHT", RIGHT = "LEFT", TOP = "BOTTOM", BOTTOM = "TOP" }
local UPRIGHT = { LEFT = true, RIGHT = true }   -- the host's left and right side
local STUCK = { TOP = "over ", BOTTOM = "under ", LEFT = "left of ", RIGHT = "right of " }
-- Text for where a docked piece is ("under Objectives"), shown next to its name in Edit Mode. Each is built once and
-- cached. A piece on its made host uses the label in its definition ("under the quests").
local Words = { seats = setmetatable({}, { __mode = "k" }), labels = setmetatable({}, { __mode = "k" }) }
function Words.Title(box)
	local title = box.title
	if type(title) == "function" then title = title() end
	return type(title) == "string" and title or "it"
end
-- box: the docked piece. If the host is in a panel of several frames, the text has the panel's name.
function Words.Seat(host, side, box)
	if host.edge then return host.says end
	local block = box and Words.Block(host, box)
	local title = block and block.title or Words.Title(host)
	local kept = Words.seats[host]
	if not kept or kept.title ~= title then
		kept = { title = title }
		Words.seats[host] = kept
	end
	local words = kept[side]
	if not words then
		words = STUCK[side] .. title
		kept[side] = words
	end
	return words
end
-- The same for a bar that has a housing, with how the piece joins it (Hand.Band): "under Bar 1, joined".
Words.BAND = { attached = ", inside", flyout = ", joined", apart = ", apart" }
function Words.Band(host, side, box, kind)
	local seat = Words.Seat(host, side, box)
	local kept = Words.seats[host]
	if not kept then return seat end
	local bands = kept.bands
	if not bands then
		bands = {}
		kept.bands = bands
	end
	local by = bands[kind]
	if not by then
		by = {}
		bands[kind] = by
	end
	-- Cached in the host's entry, which is replaced when its title changes.
	local words = by[side]
	if not words then
		words = seat .. Words.BAND[kind]
		by[side] = words
	end
	return words
end
function Words.Label(declared)
	local label = declared.label
	if type(label) == "function" then label = label() end
	if type(label) ~= "string" or label == "" then return nil end
	local kept = Words.labels[declared]
	if not kept or kept.label ~= label then
		kept = { label = label, bare = label:sub(1, 1):lower() .. label:sub(2) }
		Words.labels[declared] = kept
	end
	return kept.bare
end
-- A docked piece's anchor: by side, then by the edge the two line up on.
local DOCK_POINTS = {
	RIGHT = { TOP = { "TOPLEFT", "TOPRIGHT" }, BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" } },
	LEFT = { TOP = { "TOPRIGHT", "TOPLEFT" }, BOTTOM = { "BOTTOMRIGHT", "BOTTOMLEFT" } },
	TOP = { LEFT = { "BOTTOMLEFT", "TOPLEFT" }, RIGHT = { "BOTTOMRIGHT", "TOPRIGHT" }, MIDDLE = { "BOTTOM", "TOP" } },
	BOTTOM = { LEFT = { "TOPLEFT", "BOTTOMLEFT" }, RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" }, MIDDLE = { "TOP", "BOTTOM" } },
}
local DOCK_OFF = { RIGHT = { 1, 0 }, LEFT = { -1, 0 }, TOP = { 0, 1 }, BOTTOM = { 0, -1 } }
local DEPTH = 8            -- the longest chain of docked pieces that is followed
local opened = 0           -- counts windows as they open
local made = 0             -- counts boxes as they are created
-- made, opened: box -> its count when it was created and last opened. hosts: see MadeHost. Not kept on the box, whose
-- fields belong to the window's code.
local seq = { made = setmetatable({}, { __mode = "k" }), opened = setmetatable({}, { __mode = "k" }),
	hosts = setmetatable({}, { __mode = "k" }) }

-- The host in the box's definition (dock.to), or nil.
local function MadeHost(box)
	local host = box.dock and box.dock.to
	if type(host) == "function" then
		-- Needed many times per frame during a drag, and the answer doesn't change then, so it's cached per drag.
		local kept = seq.hosts
		if dragging then
			if kept.of ~= dragging then
				wipe(kept)
				kept.of = dragging
			end
			local was = kept[box]
			if was == nil then
				was = host() or false
				kept[box] = was
			end
			host = was or nil
		else
			if kept.of then wipe(kept) end
			host = host()
		end
	end
	if type(host) == "string" then host = HUD.Find(host) end
	return host
end

-- The host a box would dock to: the one you docked it to, else its made one. Doesn't check for loops or whether the host
-- is off (Host does). Also cleans up entries that are no longer valid.
local function RawHost(box)
	local saved = Saved(box)
	if box.nodock then
		if saved and (saved.dockTo or saved.dock ~= nil or saved.along or saved.snug) then
			saved.dockTo, saved.dock, saved.along, saved.snug = nil, nil, nil, nil
			Tidy(box)
		end
		return nil
	end
	-- Older versions kept the host of an undocked box. Loosen clears it now.
	if saved and saved.dock == false and (saved.dockTo or saved.along) then
		saved.dockTo, saved.along = nil, nil
	end
	local stuck = saved and saved.dockTo and HUD.Find(saved.dockTo) or nil
	-- Docked to a piece that has since been made with `seat = false`. The box goes to its made host or its home. A saved
	-- `dock = false` stays.
	if stuck and stuck.seatless and stuck ~= MadeHost(box) then
		saved.dockTo, saved.along, saved.snug, stuck = nil, nil, nil, nil
		if saved.dock then saved.dock = nil end
		Tidy(box)
	end
	local host
	if not box.dock then
		if box.leader or not (saved and saved.dockTo) then return nil end
		host = stuck
	elseif saved and saved.dockTo then
		host = stuck
	else
		host = MadeHost(box)
		if host == box then return nil end
		return host
	end
	if host == box then return nil end
	if host then host.holds = true end   -- tells the code that hides and shows it to call Released
	return host
end

-- True if a host is switched off or retired. Pieces you docked to it then take its place until it's back (Vacant), so a
-- row of pieces closes up. If its place isn't known they go to their homes. A host that's only hidden for now (the
-- target frame without a target) isn't gone.
local function Gone(host)
	return host.retired or not Active(host) or (host.switch ~= nil and host.switch.get() ~= true)
end

-- Whether a box stays docked to a host that's off: its layout has fixed places and wrote the dock (Docks.Keeps).
function seq.Keeps(box, host)
	local docks = HUD.Docks
	return docks ~= nil and docks.Keeps ~= nil and docks.Keeps(box) and host ~= nil and not host.retired and host:GetNumPoints() > 0
end

-- The host a box is docked to, or nil. nil if that host is gone, or if following the hosts leads back to the box.
local function Host(box)
	local host = RawHost(box)
	if host and not box.window and host ~= MadeHost(box) and Gone(host) and not seq.Keeps(box, host) then return nil end
	local up, n = host, 0
	while up and n < DEPTH do
		up, n = RawHost(up), n + 1
		if up == box then return nil end
	end
	return host
end

-- Places a host's docked pieces again after it was switched off or on.
local function Released(host)
	local gone = Gone(host) and true or false
	if host.heldGone == gone then return end
	host.heldGone = gone
	for _, other in ipairs(boxes) do
		if other ~= host and not other.window and RawHost(other) == host then HUD.Apply(other) end
	end
end

-- The switched-off host whose place `box` takes, or nil. Only for one of our pieces that you docked it to and that still
-- has an anchor.
local function Vacant(box)
	if box.window or box.leader then return nil end
	local saved = Saved(box)
	if not (saved and saved.dockTo) or saved.dock == false or saved.x then return nil end
	local host = RawHost(box)
	if not host or host == MadeHost(box) or host.foreign or host.retired or not Gone(host) or seq.Keeps(box, host) then return nil end
	if host:GetNumPoints() == 0 then return nil end
	return host
end

-- The host's side it docks on, or nil if it isn't docked.
local function DockSide(box)
	local saved = Saved(box)
	if saved and saved.dock == false then return nil end
	local host = Host(box)
	if not host then return nil end
	if host.edge then return host.edge end
	return (saved and saved.dock) or (box.dock and box.dock.side) or "LEFT"
end

-- Stacks: `stack` pieces (info bars) are docked nearest their host. Other pieces on that side come after them.
function seq.First(box)
	return box.stack == true
end
-- Whether a `stack` piece takes up room in its stack: while it's visible, or while only its "when it shows" rule hides
-- it (box.gone). That way the pieces after it don't move each time the rule changes.
function seq.Stands(box)
	-- A dragged piece has left the stack, unless it's being tried in a seat.
	if box == dragging and seq.tried ~= box then return false end
	if box.gone and box.kept then return true end
	local shown = box:IsShown()
	return not issecretvalue(shown) and shown == true
end
-- Whether a docked piece takes up room: while it's visible. A `comes` piece (it shows and hides during play, like the
-- threat meter) also does while hidden, so the pieces next to it don't move.
function seq.Holds(other)
	if seq.First(other) then return seq.Stands(other) end
	local shown = other:IsVisible()
	if not issecretvalue(shown) and shown == true then return true end
	return other.comes == true and HUD.InLayout(other)
end
-- Whether `stack` pieces can dock over or under a piece: the screen's edges, a `host`, another `stack` piece, one made
-- with `bars = true`, and the game's map, chat and damage meter. Not unit frames, cast bars or buffs. A `stack` piece
-- can always dock to its made host.
-- seq.takes caches the answer for each game frame.
seq.TAKES = { "MinimapCluster", "ChatFrame1", "DamageMeter" }
seq.takes = setmetatable({}, { __mode = "k" })
function seq.Takes(host)
	if host.edge or host.host or host.stack or host.bars then return true end
	local frame = host.foreign
	if not frame then return false end
	local takes = seq.takes[host]
	if takes == nil then
		takes = false
		for i = 1, #seq.TAKES do
			if _G[seq.TAKES[i]] == frame then takes = true end
		end
		seq.takes[host] = takes
	end
	return takes
end
-- A docked `stack` piece is as wide as its host (HUD.DockWide). When you pick it up, this restores its undocked width.
-- If the mouse (cx, in screen pixels) would then be past its end, the piece is centered under the mouse.
-- box.lifted: HUD.DockWide returns nil for it until it's dropped.
function seq.Lift(box, cx)
	box.lifted = nil
	if box.foreign or not (seq.First(box) and HUD.OwnWidth and HUD.DockWide(box)) then return end
	local l, b, w, h = Rect(box)
	local own = HUD.OwnWidth(box)
	if not (l and own) then return end
	box.lifted = true
	local s = Scaled(box)
	own = own * s
	if own >= w - 0.5 then return end
	local x = (cx or GetCursorPosition()) / UIParent:GetEffectiveScale()
	local left = l
	if x - l > own - SEAM or x < l then left = x - own / 2 end
	left = math.max(0, math.min(left, UIParent:GetWidth() - own))
	box.applying = true
	box:ClearAllPoints()
	box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left / s, b / s)
	box.applying = false
	HUD.Resize(box, own / s, h / s)
end
-- Whether `a` is nearer the host than `b` on the same side. `stack` pieces come first, by their rank if they have one.
-- Everything else goes in the order it opened.
function seq.Ahead(a, b)
	local fa, fb = seq.First(a), seq.First(b)
	if fa ~= fb then return fa end
	if fa then
		local ra, rb = seq.Rank(a), seq.Rank(b)
		if ra ~= rb then return (ra or math.huge) < (rb or math.huge) end
	end
	return seq.Before(a, b)
end
-- A `stack` piece's position in its stack: saved.order, set when it's dropped there. While a dragged piece is tried in a
-- stack (Hand.Try), seq.ranks has the order that includes it.
seq.ranks = setmetatable({}, { __mode = "k" })
function seq.Rank(box)
	local rank = seq.ranks[box]
	if rank then return rank end
	local saved = Saved(box)
	return saved and saved.order
end
-- box -> the host it was last stacked on.
seq.stood = setmetatable({}, { __mode = "k" })
-- The host whose stack it takes room in now, or nil.
function seq.StandsOn(box)
	return DockSide(box) and box.dockedOn and seq.Stands(box) and Host(box) or nil
end
-- Call it after a `stack` piece was placed, shown or hidden. If its host changed, everything docked to the old and the
-- new one is placed again, and "SHY_HUD_STACK" is fired for each.
function seq.Restack(box)
	local host = seq.StandsOn(box)
	local was = seq.stood[box]
	if host == was then return end
	seq.stood[box] = host
	if was == Edge.hosts.top or host == Edge.hosts.top or was == Edge.hosts.foot or host == Edge.hosts.foot then Edge.Resink() end
	if was and not was.retired then
		Follow(was)
		Shy:Fire("SHY_HUD_STACK", was)
	end
	if host then
		Follow(host)
		Shy:Fire("SHY_HUD_STACK", host)
	end
	-- Pieces docked to this one take its place when it leaves the stack (DockSeat).
	Follow(box)
end

-- The default width of the minimap's panel, the quests and the menu under it, so that their edges line up.
HUD.COLUMN = 270
-- The least width of that column. The quests and the guide are still readable at it.
HUD.COLUMN_LEAST = 214

-- The height a `tall` window takes from the host it's docked beside, in the window's units (the two can have different
-- scales). nil if it isn't docked beside one. Code that sizes a flowing box asks this first (Flow in Grip.lua,
-- UI.Window), so the height never has to be corrected afterwards.
function HUD.DockTall(box)
	if not (box.dock and box.dock.tall) then return nil end
	local side = DockSide(box)
	if not side or not UPRIGHT[box.dockedOn or side] then return nil end
	local host = Host(box)
	return host:GetHeight() * Scaled(host) / Scaled(box)
end

-- The host a window takes its height from (HUD.DockTall), or nil. The two fold together (UI.SetFolded).
function HUD.TallHost(box)
	if not HUD.DockTall(box) then return nil end
	return Host(box)
end

-- State of the current drag: the dragged piece and what it can line up with (Hand.Take fills it). Every field exists
-- from the start, false when unused, because adding one during a drag would grow the table and make garbage.
--   sw, sh   the screen's size when the drag began
--   sl, sb   the piece's left and bottom, set on each step of the drag. `at` is true while they're valid
--   rides    the frames that move with the piece (itself, its face, its outline), each { x, y from its bottom left,
--            width, height }. With sl and sb, Rect can work out their rectangles without asking the game
local Hand = { others = {}, n = 0, held = false, rides = {}, kept = {}, slack = setmetatable({}, { __mode = "k" }),
	at = false, box = false, faced = false, loose = false, l = false, b = false, w = false, h = false, oHost = false, oSide = false,
	sl = false, sb = false, sw = false, sh = false, fx = false, fy = false, fw = false, fh = false,
	hx = false, hy = false, hw = false, hh = false, homeL = false, homeB = false,
	xd = false, yd = false, xg = false, yg = false, xto = false, yto = false,
	lowB = 0, highT = 0, skB = 0, skT = 0, flB = false, flT = false, pushed = false,
	full = { LEFT = {}, RIGHT = {}, TOP = {}, BOTTOM = {} },
	-- wide: the piece becomes as wide as a host it's docked over or under (Skirts).
	-- past[side][host]: the height of the other `stack` pieces on that side of a host, read once per drag.
	wide = false, past = { TOP = {}, BOTTOM = {} },
	-- blocks: game frame -> the panel it shares with others (HUD.SetBlock): { region, lead, title, n }. panels: the same
	-- by region.
	blocks = setmetatable({}, { __mode = "k" }), panels = setmetatable({}, { __mode = "k" }),
	-- a housing's region -> how it was last anchored (Hand.Relaid): { number of points, then two offsets for each }
	laid = setmetatable({}, { __mode = "k" }),
	-- frame -> its glide while it's moving (Glide.lua). Rect then returns where it will end up.
	shift = setmetatable({}, { __mode = "k" }),
	-- t*: the seat being tried (Hand.Try). tSide, tHost, tIns: its side, its host, and the stack piece it goes before
	-- (false: at the end). tl, tb, tw, th: the outline's rectangle. tKind: how it joins the housing (Hand.Band; false:
	-- the side's default).
	-- w*: the seat in reach now, which will be tried in `due` seconds.
	-- ax, ay, aim: the mouse's last position and its distance to the seat then, to tell which way it's moving.
	-- keyed: the keyboard was turned on for this drag, for Escape.
	-- aHost, aSide: the host and side it was "apart" from on the last step (Hand.Band), else false.
	tSide = false, tHost = false, tIns = false, tKind = false, tl = 0, tb = 0, tw = 0, th = 0,
	wSide = false, wHost = false, wIns = false, wKind = false, due = 0, ax = 0, ay = 0, aim = 0, keyed = false, why = false,
	aHost = false, aSide = false,
	-- The `stack` pieces when the drag began: { host, side, box, h, at }. at: the height of the ones before it.
	rows = {}, nrows = 0 }
-- An entry for another piece, reused for every drag. All fields exist from the start here too.
--   pd, pa, pf, px   extra distances for each side (Hand.Pads). padded: they've been read for this drag
--   ll, lb, lw, lh   the border other pieces line up with (Hand.Lines)
--   block, grows     its seat and face are the housing it's in, so they're read again when the housings change
function Hand.Entry()
	return { box = false, dock = false, line = false, mate = false, shown = false, cover = false, hl = 0, hb = 0, hw = 0, hh = 0,
		l = 0, b = 0, w = 0, h = 0, pl = 0, pb = 0, pw = 0, ph = 0, sb = 0, st = 0, why = false, padded = false, like = false,
		ll = false, lb = 0, lw = 0, lh = 0, grows = false, block = false,
		pd = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		pa = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		pf = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false },
		px = { LEFT = false, RIGHT = false, TOP = false, BOTTOM = false } }
end
-- Reads how far past the seam `box` docks on each side of e's piece (Housings.Facing). Done once per drag.
-- pd is the normal distance. Next to a bar that has a housing, a bar has three seats instead (Hand.Band):
--   pa  inside the host's housing
--   pf  joined to it, in a second housing. false: this side has only one seat
--   px  apart from it, by the look's gap
function Hand.Pads(e, box)
	e.padded = true
	local facing, H = HUD.ArtFacing, Shy.Housings
	local other = e.box
	local gap = false
	for s = 1, #SIDES do
		local side = SIDES[s]
		local pf = facing and H and not other.edge and facing(box, other, side, "flyout") or false
		e.pd[side], e.pf[side], e.pa[side], e.px[side] = facing and facing(box, other, side) or false, pf, false, false
		if pf then
			if not gap then
				local look = H.Worn(other)
				local per = Shy.Per(UIParent)
				gap = H.Gap(look) + 2 * UI.LookOut(look)
				if per then gap = math.floor(gap * per + 0.5) / per end
			end
			e.pa[side], e.px[side] = facing(box, other, side, "attached") or 0, pf + gap
		end
	end
end
-- Which of those three seats is nearest: "attached" (inside), "flyout" (joined) or "apart". t: how far out the piece is,
-- UIParent units past the seam. held: the seat of the last step, which counts as STAY nearer to avoid flicker.
Hand.BANDS = { "attached", "flyout", "apart" }
Hand.BAND_PADS = { attached = "pa", flyout = "pf", apart = "px" }
Hand.OUT = { BOTTOM = -1, TOP = 1, LEFT = -1, RIGHT = 1 }   -- the direction away from the host on each side
function Hand.Band(e, side, t, held)
	local best, bd
	for i = 1, #Hand.BANDS do
		local kind = Hand.BANDS[i]
		local d = math.abs(t - e[Hand.BAND_PADS[kind]][side])
		if kind == held then d = d - STAY end
		if not bd or d < bd then best, bd = kind, d end
	end
	return best
end
-- The stack rows are created here so that a drag makes no tables. Pieces past the 16th get no row, so you can't drop
-- between them.
for i = 1, 16 do Hand.rows[i] = { host = false, side = false, box = false, h = 0, at = 0 } end
function Hand.Row(host, side, box, h)
	local n = Hand.nrows + 1
	local r = Hand.rows[n]
	if not r then return end
	Hand.nrows = n
	r.host, r.side, r.box, r.h, r.at = host, side, box, h, 0
end
-- Sets each row's `at`: the height of the rows before it in its stack, seams included.
function Hand.Rows()
	local rows, n = Hand.rows, Hand.nrows
	for i = 1, n do
		local r = rows[i]
		for j = 1, n do
			local q = rows[j]
			if j ~= i and q.host == r.host and q.side == r.side and seq.Ahead(q.box, r.box) then r.at = r.at + q.h end
		end
	end
end
-- Trying a seat writes these fields of the piece's saved entry. Hand.back has their old values, to restore them.
Hand.KEYS = { "x", "y", "top", "foot", "along", "snug", "off", "dock", "dockTo", "order", "ax", "ay", "dx", "dy", "over", "kind" }
Hand.back = { had = false, opened = false, on = false, by = false, level = false, hostSnug = false }
for _, key in ipairs(Hand.KEYS) do Hand.back[key] = false end
Hand.along = { false, 0 }
-- HOLD: seconds a seat must be in reach before it's tried. LEAVE: the distance at which a tried seat is left, in
-- UIParent units. It's more than REJOIN, which is the most a seat can be taken from.
Hand.HOLD, Hand.LEAVE = UI.MOTION.slow, 56
Hand.refusals = setmetatable({}, { __mode = "k" })   -- see Hand.Why
-- Fills an entry for a screen edge, which can only be docked to. sb, st: the height of the `stack` pieces already there.
function Hand.Edge(e, host, box)
	e.box, e.grows, e.block, e.ll = host, false, false, false
	e.dock, e.line, e.mate, e.shown, e.cover, e.why, e.padded, e.like = false, false, false, false, false, false, false, false
	e.near = false
	e.hl, e.hb, e.hw, e.hh = Rect(host)
	e.dock = e.hl ~= nil
	e.sb, e.st = Hand.past.BOTTOM[host] or 0, Hand.past.TOP[host] or 0
end

-- Where a box of `width` by `height` goes on `side` of the rectangle (l, b, w, h), in UIParent units. Returns its left,
-- its bottom, and the edge the two line up on. Left and right of it that's "TOP", or "BOTTOM" if the box would go off
-- the bottom of the screen. Over and under it, it's the edge nearer the side of the screen: "LEFT" or "RIGHT".
local function Beside(l, b, w, h, side, width, height)
	local sw, sh = Hand.sw, Hand.sh
	if not Hand.held then sw, sh = UIParent:GetWidth(), UIParent:GetHeight() end
	if UPRIGHT[side] then
		local left = side == "RIGHT" and l + w + SEAM or l - SEAM - width
		local level, bottom = "TOP", b + h - height
		if bottom < 0 and b + height <= sh then level, bottom = "BOTTOM", b end
		return left, bottom, level
	end
	local bottom = side == "TOP" and b + h + SEAM or b - SEAM - height
	local level, left = "LEFT", l
	if (l + w / 2 > sw / 2 or left + width > sw) and l + w - width >= 0 then level, left = "RIGHT", l + w - width end
	return left, bottom, level
end

-- The area of a rectangle that is on the screen.
local function Shows(left, bottom, width, height)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local w = math.min(left + width, sw) - math.max(left, 0)
	local h = math.min(bottom + height, sh) - math.max(bottom, 0)
	return math.max(0, w) * math.max(0, h)
end

local function Overlaps(l1, b1, w1, h1, l2, b2, w2, h2)
	return l1 < l2 + w2 - 0.5 and l2 < l1 + w1 - 0.5 and b1 < b2 + h2 - 0.5 and b2 < b1 + h1 - 0.5
end

-- Whether `a` opened before `b`. If they never opened, whether it was created first.
local function Before(a, b)
	local oa, ob = seq.opened[a] or 0, seq.opened[b] or 0
	if oa ~= ob then return oa < ob end
	return (seq.made[a] or 0) < (seq.made[b] or 0)
end
seq.Before = Before

-- Whether `other` is anchored to `box` now, directly or through other pieces. Anchoring `box` to it would make a loop.
-- Can happen when the opening order changed after `other` was placed.
local function HangsFrom(other, box)
	local by, steps = other.dockedBy, 0
	while by and steps < #boxes do
		if by == box then return true end
		by, steps = by.dockedBy, steps + 1
	end
	return false
end

-- The region whose edges `box` docks to on a host: the panel the host shares with others (HUD.SetBlock), an adopted
-- frame's housing (the minimap's panel), the frame that covers it (ShyDock's column), or the host itself. Without `box`,
-- shared panels are ignored.
local function HostFace(host, box)
	local block = Hand.Block(host, box)
	if block then return block.region end
	if host.foreign then return HUD.HousingOf(host.foreign) or host.foreign end
	return Face(host)
end

-- The region a piece docks with if it isn't the piece itself: the panel around a game frame (chat, the minimap) or the
-- frame that covers it. That way two pieces meet border to border. nil: the piece itself.
function Hand.DocksBy(box)
	if box.foreign then return HUD.HousingOf(box.foreign) end
	return box.cover
end

-- Whether a piece is a "skirt": docked over or under its host it's as wide as the host (the info bar under chat). If
-- there's no room for it, it moves to the host's other side. While its host is dragged, the skirt's edge is what lines
-- up. All `stack` pieces are skirts.
local function Skirts(box)
	if box.stack then return true end
	local wide = box.dock and box.dock.wide
	if type(wide) == "function" then wide = wide(box) end
	return wide and true or false
end
HUD.Skirts = Skirts

-- The width a `wide` or `stack` piece takes from the host it's docked over or under, in the piece's units. nil if it
-- isn't docked that way, or while it's dragged (seq.Lift). Used like HUD.DockTall.
function HUD.DockWide(box)
	local wide = box.dock and box.dock.wide
	if type(wide) == "function" then wide = wide(box) end
	if box.lifted or (not wide and not seq.First(box)) then return nil end
	local side = DockSide(box)
	if not side or UPRIGHT[box.dockedOn or side] then return nil end
	local _, _, w = Rect(HostFace(Host(box), box))
	if not w or issecretvalue(w) or w <= 0 then return nil end
	return w / Scaled(box)
end

-- Whether a piece is protected: a secure box or a protected game frame.
local function Guarded(box)
	return box.secure or (box.foreign ~= nil and box.foreign:IsProtected()) or false
end

-- The panel `box` docks to in place of `other` (see HUD.SetBlock), as a block { region, lead, title }. nil means `other`
-- itself. That's the case when both are in the same panel, and for a protected `box`: anchored to the panel, it would
-- make the panel protected and so impossible to move in combat.
function Hand.Block(other, box)
	if not box or box == other then return nil end
	local block = Hand.Followed(other, box) or (other.foreign and Hand.blocks[other.foreign]) or Hand.Group(other, box)
	if not block or Guarded(box) or (box.foreign and Hand.blocks[box.foreign] == block) then return nil end
	return block
end
-- The housing a bar is in (Shy.Housings). nil if there's none, or while it's hidden or sliding into its drawer.
function Hand.Housing(box)
	local groups = Shy.Housings and Shy.Housings.Groups
	local h = groups and groups.Of(box)
	if not (h and h.root and h.rect) or (h.k or 1) < 1 or not h.frame:IsShown() then return nil end
	return h
end
-- The block for bars docked together in one housing. Only for a `box` that has a window's border (chat, the damage
-- meter, the quests). It docks to the housing, not to one of the bars inside.
function Hand.Group(other, box)
	if not (Shy.Housings and Shy.Housings.Windowed(box)) then return nil end
	local h = Hand.Housing(other)
	if not h or Shy.Housings.Groups.Of(box) == h then return nil end
	-- Not if a piece in that housing is docked to `box`. Both would move further on every layout pass.
	for _, member in ipairs(h.members or {}) do
		if HangsFrom(member, box) then return nil end
	end
	local block = h.block or {}
	h.block = block
	block.region, block.lead, block.group = h.frame, h.root.foreign or h.root, true
	return block
end
-- The block for a housing that is fitted around its bars (Shy.Housings.Around): the side bars' and the main bar's in the
-- game's layouts. It has no `group`, because bars stacked over the main bar are outside it.
function Hand.Followed(other, box)
	local housings = Shy.Housings
	local h = housings and housings.Around(other)
	if not (h and h.lead) or housings.Around(box) == h or not housings.Windowed(box) then return nil end
	local block = h.block or {}
	h.block = block
	block.region, block.lead = h.frame, h.lead.foreign or h.lead
	return block
end
-- The bar of such a housing that is outermost on `side`, or `host` if none reaches farther. `box` docks to that one, so
-- it's still clear of all the bars if the housing is turned off.
function Hand.Outer(host, side, box)
	if not Hand.Followed(host, box) then return host end
	local h = Shy.Housings.Around(host)
	local function Reach(other)
		local l, b, w, t = Rect(Face(other))
		if not l then return nil end
		return side == "LEFT" and -l or side == "RIGHT" and l + w or side == "TOP" and b + t or -b
	end
	local best, far = host, Reach(host)
	for _, other in ipairs(boxes) do
		local at = far and other ~= host and Shy.Housings.Around(other) == h and Visible(other) and Reach(other)
		if at and at > far + 0.5 then best, far = other, at end
	end
	return best
end
-- Whether `other` is the piece that represents its panel.
function Hand.Leads(block, other)
	return block.lead == (other.foreign or other)
end
Words.Block = Hand.Block
-- The region `box` lines up with for `other`: its face, or its panel. Only the panel's lead returns it. The others in
-- the panel return nil, so it isn't counted twice.
function Hand.Seen(other, box)
	local block = Hand.Block(other, box)
	if not block then return Face(other) end
	if not Hand.Leads(block, other) then return nil end
	return block.region
end

-- Whether `box` can dock to `other` though neither was made for it (the "Pieces stick together" setting). A protected
-- piece only docks to another protected one: it would make its host protected, and you couldn't move that in combat.
local function Sticks(box, other)
	if box.leader or box.nodock then return false end
	-- A `still` piece has no mover, its addon moves it. Pieces dock to it only if it's a `host`.
	if (other.window and not box.window) or other.leader or (other.still and not other.host) or other.carried or other.retired then return false end
	if Guarded(box) and not Guarded(other) then return false end
	local grid = core.db.grid
	return not (grid and grid.stick == false)
end

-- Whether `other` is docked to `box`, directly or through other pieces.
local function Hangs(other, box)
	local up = other
	for _ = 1, DEPTH do
		up = HUD.HostOf(up)
		if not up then return false end
		if up == box then return true end
	end
	return false
end

-- Whether `box` can dock to `other`. HUD.Refused gives the reason when it can't.
local function CanDock(box, other)
	if box.nodock or other == box or Hangs(other, box) then return false end
	if other.edge then return seq.First(box) end
	if other.seatless and other ~= MadeHost(box) then return false end
	if seq.First(box) and other ~= MadeHost(box) and not seq.Takes(other) then return false end
	if box.window then
		if box.dock == nil then return false end
		if other.window then return not other.foreign end
		return Sticks(box, other)
	end
	if other.window then return false end
	return (box.dock ~= nil and other.host and not (Guarded(box) and not Guarded(other))) or Sticks(box, other)
end

-- The reason `box` can't dock to `other`, or nil if it can.
function HUD.Refused(box, other)
	if CanDock(box, other) then return nil end
	if box.nodock then return "not a piece" end
	if other.edge then return "only a bar docks there" end
	if other.seatless and other ~= MadeHost(box) then return "nothing docks to it" end
	if other == box or Hangs(other, box) then return "it hangs from this one" end
	if seq.First(box) and other ~= MadeHost(box) and not seq.Takes(other) then return "no bar docks there" end
	if box.window and box.dock == nil then return "made not to dock" end
	if other.window and not box.window then return "a window with a piece" end
	if box.window and other.foreign then return "a game window" end
	if box.leader or other.leader or other.carried or (other.still and not other.host) then return "moves with another" end
	if other.retired then return "put away" end
	if Guarded(box) and not Guarded(other) then return "guarded by the game" end
	local grid = core.db.grid
	if grid and grid.stick == false then return "pieces don't stick" end
	return "no seat"
end

-- Whether a piece stays exactly where along the host's side you dropped it. If not, DockSeat finds its place: for
-- windows, `stack` pieces, and a piece on the side of its made host that it was made for.
local function OwnSeat(box, host, side)
	return host ~= nil and not box.window and not (host == MadeHost(box) and side == (box.dock and box.dock.side or "LEFT"))
		and not seq.First(box) and not host.edge
end

-- Whether two sizes are "twins": the smaller is at least half of the larger both ways (chat and the damage meter). A
-- dragged piece lines up with its twin's top and bottom anywhere on the screen, and with its mirror image across the
-- screen's middle.
function Hand.Like(w, h, ow, oh)
	return math.min(w, ow) >= math.max(w, ow) / 2 and math.min(h, oh) >= math.max(h, oh) / 2
end
-- Whether two sizes are almost the same both ways. Docked side by side, such pieces are always level.
function Hand.Near(w, h, ow, oh)
	return math.min(w, ow) >= math.max(w, ow) * FEEL.near and math.min(h, oh) >= math.max(h, oh) * FEEL.near
end

-- Offers a place `to` along a host's side for a piece that is at `at` and `size` long. It's kept in Hand.lvTo, lvD and
-- lvG if it's in reach, on the screen and nearer than the best one so far.
--   most    the screen's length in that direction
--   pull    a factor for the distance
--   guide   the guide line to show for it
--   reach   how near it must be. nil: REJOIN
function Hand.Level(at, to, size, most, pull, guide, reach)
	local d = math.abs(at - to)
	if d * pull >= (reach or REJOIN) or (size <= most and (to < 0 or to + size > most)) then return end
	if d * pull < Hand.lvD then Hand.lvTo, Hand.lvD, Hand.lvG = to, d * pull, guide end
end

-- Where along a host's side a dropped piece goes: the nearest place in reach, or where it is if there's none. Places are
-- the host's two ends and its middle, the housing's ends, and the lines of twins (Hand.Like).
--   at, size     the piece's position and length along the side
--   from, span   the same for the host
--   upright      true for the left and right side
--   twin         true if host and piece are almost the same size (Hand.Near). They're then always level
-- Returns the place, and the guide line to show or nil.
local function AlongSide(at, size, from, span, upright, reach, twin)
	local most = upright and Hand.sh or Hand.sw
	reach = reach or REJOIN
	at = Hand.Inside(at, size, most)
	Hand.lvTo, Hand.lvD, Hand.lvG = at, reach, nil
	if twin then
		-- Bottoms level in the lower half of the screen, tops level in the upper half. Doesn't depend on the mouse, so the
		-- piece doesn't jump between the two.
		local foot, top = from, from + span - size
		local to = from + span / 2 < most / 2 and foot or top
		if to < 0 or to + size > most then to = to == foot and top or foot end
		Hand.lvTo, Hand.lvD = to, 0
	else
		Hand.Level(at, from, size, most, 1, nil, reach)
		Hand.Level(at, from + span - size, size, most, 1, nil, reach)
		Hand.Level(at, from + (span - size) / 2, size, most, 1, nil, reach)
	end
	if not upright then Hand.Level(at, most / 2 - size / 2, size, most, 1, most / 2, reach) end
	-- Next to a piece with a housing (Bar 5 beside the main bar), the outer borders of the two can also line up.
	local inset, face = upright and Hand.ly or Hand.lx, upright and Hand.lh or Hand.lw
	if Hand.byFace then inset = inset - (upright and Hand.fy or Hand.fx) end
	if Hand.hFrom and Hand.hSpan then
		Hand.Level(at, Hand.hFrom - inset, size, most, 1, Hand.hFrom, reach)
		Hand.Level(at, Hand.hFrom + Hand.hSpan - face - inset, size, most, 1, Hand.hFrom + Hand.hSpan, reach)
	end
	local ends = Hand.lvD < reach
	for i = 1, Hand.n do
		local e = Hand.others[i]
		if e.like then
			if upright then
				Hand.Level(at, e.lb - inset, size, most, FEEL.twinPull, e.lb, reach)
				Hand.Level(at, e.lb + e.lh - face - inset, size, most, FEEL.twinPull, e.lb + e.lh, reach)
			else
				-- The twin's outer edge, mirrored across the screen's middle. Only if none of the host's places is in
				-- reach.
				local left = e.ll + e.lw / 2 < most / 2
				local line = left and most - e.ll or most - e.ll - e.lw
				if not ends then Hand.Level(at, (left and line - face or line) - inset, size, most, 1, line, reach) end
			end
		end
	end
	return Hand.Inside(Hand.lvTo, size, most), Hand.lvG
end

-- Limits `at` so a piece of `size` stays on a screen of `most`. One longer than the screen is left where it is.
function Hand.Inside(at, size, most)
	if size > most then return at end
	return math.max(0, math.min(at, most - size))
end

-- The seat's bottom to compare the piece's `bottom` with. Under a host with box.dockSlack that's the nearest height
-- between the host's bottom and its top, so the piece docks from anywhere along it. tall: the host's height.
local function Slack(host, side, seatB, tall, bottom)
	if not (host.dockSlack and side == "BOTTOM") then return seatB end
	return math.max(seatB, math.min(seatB + tall, bottom))
end

-- Hand.Take reads the position of every other piece once, when a drag begins, so its steps don't ask the game. Pieces
-- docked to the dragged one move with it and get no entry. Hand.others[i]:
--   box
--   l, b, w, h       the rectangle of its face
--   hl, hb, hw, hh   the rectangle that pieces dock to (HostFace)
--   line             the dragged piece can line up with it
--   dock             the dragged piece can dock to it
--   mate             it's made to dock to the dragged piece, but isn't docked. pl, pb, pw, ph: its rectangle
--   shown            its outline is visible, so distances to it are shown
-- For the dragged piece, Hand.fx, fy, fw, fh are its face (offset from its bottom left, and size), and Hand.hx, hy, hw,
-- hh the same for the rectangle that pieces dock to.

-- The piece nearest to docking among those made for `box` but not docked to it, with `box` at left, bottom. Returns the
-- piece, how far `box` is from the position where the piece would be in its seat, and that position's left and bottom.
-- nil if there's none.
local function Mate(box, left, bottom)
	if Hand.box ~= box or not Hand.hw then return nil end
	local fl, fb, fw, fh = left + Hand.hx, bottom + Hand.hy, Hand.hw, Hand.hh
	local mate, best, bestL, bestB
	for i = 1, Hand.n do
		local e = Hand.others[i]
		if e.mate then
			local other, pl, pb, pw, ph = e.box, e.pl, e.pb, e.pw, e.ph
			local side = other.dock.side or "LEFT"
			local sl, sb = Beside(fl, fb, fw, fh, side, pw, ph)
			if other.dock and other.dock.offset then
				local ox, oy = other.dock.offset(other, box, side)
				if ox then sl = fl + ox end
				if oy then sb = sb + oy end
			end
			local ml, mb = pl - sl, pb - sb
			-- At that position the two may line up by other edges, so work it out again from there.
			sl, sb = Beside(fl + ml, fb + mb, fw, fh, side, pw, ph)
			if other.dock and other.dock.offset then
				local ox, oy = other.dock.offset(other, box, side)
				if ox then sl = fl + ml + ox end
				if oy then sb = sb + oy end
			end
			ml, mb = ml + pl - sl, mb + pb - sb
			-- With dockSlack the piece can be anywhere from the host's bottom to its top (see Slack).
			if box.dockSlack and side == "BOTTOM" then mb = math.max(mb - fh, math.min(mb, 0)) end
			local d = math.max(math.abs(ml), math.abs(mb))
			if not best or d < best then mate, best, bestL, bestB = other, d, left + ml, bottom + mb end
		end
	end
	return mate, best, bestL, bestB
end

-- Whether a seat at that rectangle would cover another visible piece. Like Hand.Over, but for when nothing is dragged.
-- Windows, pieces that are part of another one, and pieces with nothing in them (traced == false) don't count.
local function Lies(box, host, l, b, w, h)
	for _, other in ipairs(boxes) do
		if other ~= box and other ~= host and not other.window and not other.leader and not other.retired and not other.cover
			and other.traced ~= false and other.dockedBy ~= box and Visible(other) then
			local ol, ob, ow, oh = Rect(Face(other))
			if ol and math.min(l + w, ol + ow) - math.max(l, ol) > SEAM and math.min(b + h, ob + oh) - math.max(b, ob) > SEAM
				and Hand.Lit(other.foreign or other) then
				return true
			end
		end
	end
	return false
end

-- The height of the pieces docked over or under `box` on `side`, seams included. If `box` has a host on that side it
-- leaves this much room. Counts by the side they're meant for, which can differ from the one they're on now.
local function Between(box, side)
	local tall = 0
	for _, other in ipairs(boxes) do
		if other.dockedBy == box and seq.Holds(other) and DockSide(other) == side then
			local h = other:GetHeight()
			if not issecretvalue(h) then tall = tall + h * Scaled(other) + SEAM end
		end
	end
	return tall
end

-- The side of `host` its skirts must be on, or nil if they can choose. When you push a piece all the way against its
-- host or a screen edge, there's no room between them, so its skirts go to the other side. During a drag that's
-- known from the drag itself (Hand.pushed, host.docking), otherwise from saved.snug: "FOOT" or "TOP" for the screen's
-- edges, true for a host.
Hand.EDGE_TURN = { FOOT = "TOP", TOP = "BOTTOM" }
function Hand.Forced(host)
	local side, snug
	if dragging == host then
		if Hand.box == host and Hand.EDGE_TURN[Hand.pushed] then return Hand.EDGE_TURN[Hand.pushed] end
		local d = host.docking
		if d then side, snug = d[1], d.snug end
	elseif DockSide(host) then
		local saved = Saved(host)
		side, snug = host.dockedOn, saved and saved.snug
	else
		local saved = Saved(host)
		local turn = saved and Hand.EDGE_TURN[saved.snug]
		if turn then return turn end
	end
	if snug and side and not UPRIGHT[side] then return side end
	return nil
end

-- Finds the place for a docked box of `width` by `height` (UIParent units) that wants to be on `side` of its host.
-- Returns its left and bottom, the side it gets, the edge they line up on (Beside), and the piece to anchor it to: the
-- host or one that's already docked there. nil if the host can't be measured.
-- exact: use that side no matter what is there.
-- Seat: scratch tables by depth, because placing one box can place others. Filled in place, since this runs every frame
-- during a drag.
local Seat = { depth = 0 }
local function DockSeat(box, side, width, height, exact)
	local host = Host(box)
	-- A hidden host takes no room if it's itself docked on the same side, so use its host instead.
	local n = 0
	while host and not host.edge and not host.foreign and not UPRIGHT[side] and host.dockedOn == side and Host(host)
		and n < DEPTH and host ~= dragging do
		local shown = host:IsShown()
		if issecretvalue(shown) or shown then break end
		-- A `comes` piece keeps its room while hidden.
		if host.comes == true and HUD.InLayout(host) or seq.Keeps(box, host) then break end
		host, n = Host(host), n + 1
	end
	local hl, hb, hw, hh = Rect(HostFace(host, box))
	if not hl then return nil end
	if exact then
		local by, l, b, w, h = host, hl, hb, hw, hh
		local block = Hand.Block(host, box)
		if not UPRIGHT[side] and not (block and block.group) then   -- a group's housing already includes its stack
			-- Go past any `stack` pieces on this side.
			for _, other in ipairs(boxes) do
				if other ~= box and (other ~= dragging or seq.tried == other) and other.dockedOn == side
					and seq.First(other) and seq.stood[other] == host and not HangsFrom(other, box) then
					local ol, ob, ow, oh = Rect(other)
					if other == dragging then ol, ob, ow, oh = Hand.tl, Hand.tb, Hand.tw, Hand.th end
					if ol and ((side == "BOTTOM" and ob < b) or (side == "TOP" and ob + oh > b + h)) then
						by, l, b, w, h = other, ol, ob, ow, oh
					end
				end
			end
		end
		local left, bottom, level = Beside(l, b, w, h, side, width, height)
		return left, bottom, side, level, by
	end
	-- The side of a skirt (see Skirts):
	--   the one it's forced to (Hand.Forced)
	--   else the one you dropped it on (saved.dock), even if something is there
	--   else its made side, or the opposite one if it would cover another piece there. If neither is free it stays.
	-- While it's dragged along with its host, only Hand.Forced changes its side.
	local skirt = not box.window and not host.host and not UPRIGHT[side] and Skirts(box)
	local forced = skirt and Hand.Forced(host)
	local saved = skirt and Saved(box)
	local looks = skirt and not (saved and saved.dock) and not (dragging and HUD.Riding(box))
	-- taken: the pieces docked to the same host that come before this one (seq.Ahead).
	Seat.depth = Seat.depth + 1
	local S = Seat[Seat.depth] or { taken = {}, order = {}, best = {} }
	Seat[Seat.depth] = S
	local taken, nt = S.taken, 0
	for _, other in ipairs(boxes) do
		-- The dragged piece only counts while it's tried in a seat. It then takes the room of its outline.
		if other ~= box and (other ~= dragging or seq.tried == other) and other.dockedOn and RawHost(other) == host
			and (seq.Holds(other) or seq.stood[other] == host) and seq.Ahead(other, box) and not HangsFrom(other, box) then
			local l, b, w, h = Rect(other)
			if other == dragging then l, b, w, h = Hand.tl, Hand.tb, Hand.tw, Hand.th end
			if l then
				nt = nt + 1
				local t = taken[nt] or {}
				taken[nt] = t
				t.box, t.side, t[1], t[2], t[3], t[4] = other, other.dockedOn, l, b, w, h
			end
		end
	end
	S.n = nt
	-- On a forced side it goes past everything that's already there.
	if forced then
		local by, l, b, w, h = host, hl, hb, hw, hh
		for i = 1, nt do
			local t = taken[i]
			if t.side == forced and (forced == "TOP" and t[2] + t[4] > b + h or forced == "BOTTOM" and t[2] < b) then
				by, l, b, w, h = t.box, t[1], t[2], t[3], t[4]
			end
		end
		Seat.depth = Seat.depth - 1
		local left, bottom, level = Beside(l, b, w, h, forced, width, height)
		return left, bottom, forced, level, by
	end
	S.box, S.host, S.width, S.height, S.looks = box, host, width, height, looks
	S.sw, S.sh, S.most = UIParent:GetWidth(), UIParent:GetHeight(), nil
	local order, no = S.order, 1
	order[1] = side
	-- order: the sides to try. Over or under a `host` (the minimap's panel) a piece stays on its side however little room
	-- there is, and gets shorter. On the other side it would cover the minimap. A `stack` piece can't get shorter, so it
	-- may switch.
	if host.host and (UPRIGHT[side] or (box.stack and not host.edge)) then
		order[2], no = OTHER_SIDE[side], 2
	elseif skirt then
		order[2], no = OTHER_SIDE[side], 2
	elseif not host.host then
		order[2] = OTHER_SIDE[side]
		if UPRIGHT[side] then
			local up = S.sh - (hb + hh) > hb
			order[3], order[4] = up and "TOP" or "BOTTOM", up and "BOTTOM" or "TOP"
		else
			local right = S.sw - (hl + hw) > hl
			order[3], order[4] = right and "RIGHT" or "LEFT", right and "LEFT" or "RIGHT"
		end
		no = 4
	end
	local got = false
	for i = 1, no do
		local s = order[i]
		got = Seat.Try(S, s, host, hl, hb, hw, hh)
		-- Then past each piece on that side, nearest first.
		for k = 1, nt do
			if got then break end
			local t = taken[k]
			if t.side == s then got = Seat.Try(S, s, t.box, t[1], t[2], t[3], t[4]) end
		end
		if got then break end
	end
	Seat.depth = Seat.depth - 1
	local best = S.best
	-- Clears the scratch table's references to boxes. best[5] stays, it's part of the result.
	S.box, S.host = nil, nil
	for i = 1, nt do taken[i].box = nil end
	if got or S.most then return best[1], best[2], best[3], best[4], best[5] end
end

-- Tries one side for DockSeat. Returns true if the box fits on the screen and covers nothing. S.best is then that place.
-- Otherwise S.best keeps the best one so far: preferably clear of the other docked pieces, then the most visible.
function Seat.Try(S, s, anchor, l, b, w, h)
	local width, height, sw, sh = S.width, S.height, S.sw, S.sh
	local left, bottom, level = Beside(l, b, w, h, s, width, height)
	local fits = left >= 0 and bottom >= 0 and left + width <= sw and bottom + height <= sh
	local clear = true
	local taken = S.taken
	for i = 1, S.n do
		local t = taken[i]
		if Overlaps(left, bottom, width, height, t[1], t[2], t[3], t[4]) then
			clear = false
			break
		end
	end
	local open = not (fits and clear and S.looks) or not Lies(S.box, S.host, left, bottom, width, height)
	local best = S.best
	if fits and clear and open then
		best[1], best[2], best[3], best[4], best[5] = left, bottom, s, level, anchor
		return true
	end
	local shows = Shows(left, bottom, width, height) + (clear and sw * sh or 0)
	if not S.most or shows > S.most + 0.5 then
		best[1], best[2], best[3], best[4], best[5], S.most = left, bottom, s, level, anchor, shows
	end
	return false
end

-- Anchors a docked box. Sets box.dockedOn (the side it's on), box.dockedBy (the piece it's anchored to) and
-- box.dockedLevel (the edge they line up on).
-- saved.along = { edge, offset }: a position along the side that you chose. The box's edge ("LEFT", "RIGHT" or "MIDDLE"
-- over and under, "TOP" or "BOTTOM" left and right) is that far from the host's same edge, UIParent units.
-- box.alongNow replaces it while a handle is dragged.
local function ApplyDocked(box, side)
	-- Reads UIParent's scale only once, since every piece that is measured needs it.
	if not carry.ui then
		carry.ui = UIParent:GetEffectiveScale()
		local ok, err = pcall(ApplyDocked, box, side)
		carry.ui = nil
		if not ok then error(err, 0) end
		return
	end
	local s = Scaled(box)
	-- These can be secret when the size comes from the game's frames. It then goes on `side` without checking for room.
	local w, h = box:GetWidth(), box:GetHeight()
	-- The region it docks by (f*) relative to the box (b*), if that's not the box itself.
	local fx, fy, bw, bh, fw, fh = 0, 0, nil, nil, nil, nil
	local by = Hand.DocksBy(box)
	if by then
		local bl, bb, rw, rh = Rect(box)
		if bl then
			local fl, fb, rfw, rfh = Rect(by)
			if fl then fx, fy, bw, bh, fw, fh = fl - bl, fb - bb, rw, rh, rfw, rfh end
		end
	elseif HUD.ArtPads and not (issecretvalue(w) or issecretvalue(h)) then
		-- A bar with a separate housing docks by the housing's art.
		local al, ab, ar, at = HUD.ArtPads(box, side)
		if al then fx, fy, bw, bh, fw, fh = -al, -ab, w * s, h * s, w * s + al + ar, h * s + ab + at end
		-- Housings compares these to know when the bar has to be placed again.
		local seat = box.shyArtSeat
		if seat then seat[1], seat[2], seat[3], seat[4] = al, ab, ar, at end
	end
	local left, bottom, took, level, anchor
	if fw then
		left, bottom, took, level, anchor = DockSeat(box, side, fw, fh, OwnSeat(box, Host(box), side))
	elseif not (issecretvalue(w) or issecretvalue(h)) then
		left, bottom, took, level, anchor = DockSeat(box, side, w * s, h * s, OwnSeat(box, Host(box), side))
	end
	if not took then took, level, anchor = side, UPRIGHT[side] and "TOP" or "LEFT", Host(box) end
	-- Next to a dragged piece that's being tried in a seat: anchor to the screen, or the box would follow the mouse.
	-- Hand.Landed anchors it to the piece after the drop.
	if anchor == dragging and left and anchor ~= Host(box) then
		box.dockedOn, box.dockedBy, box.dockedLevel = took, anchor, level
		Clear(box)
		Anchor(box, "BOTTOMLEFT", UIParent, "BOTTOMLEFT", (left - fx) / s, (bottom - fy) / s)
		return
	end
	local wasBy, wasOn = box.dockedBy, box.dockedOn
	box.dockedOn, box.dockedBy = took, anchor
	local saved = Saved(box)
	local along = box.alongNow or (saved and saved.along)
	if along and not DOCK_POINTS[took][along[1]] then along = nil end   -- it's for a side of the other direction
	if along then level = along[1] end
	local dockOx, dockOy
	if not along and box.dock and box.dock.offset and anchor == MadeHost(box) then
		dockOx, dockOy = box.dock.offset(box, anchor, took)
		if dockOx then level = "LEFT" end
	end
	local pair, off = DOCK_POINTS[took][level], DOCK_OFF[took]
	-- A seam of whole screen pixels looks the same everywhere: both edges then have the same fraction of a pixel.
	local seam = HUD.Seam()
	local x, y = off[1] * seam / s, off[2] * seam / s
	if along and UPRIGHT[took] then y = y + along[2] / s elseif along then x = x + along[2] / s end
	if dockOx then x = x + dockOx / s end
	if dockOy then y = y + dockOy / s end
	-- Shift the anchor so that the region it docks by is a seam away, not the box.
	if fw then
		if pair[1]:find("LEFT", 1, true) then x = x - fx / s
		elseif pair[1]:find("RIGHT", 1, true) then x = x - (fx + fw - bw) / s
		elseif level == "MIDDLE" then x = x - (fx + (fw - bw) / 2) / s end
		if pair[1]:find("BOTTOM", 1, true) then y = y - fy / s
		elseif pair[1]:find("TOP", 1, true) then y = y - (fy + fh - bh) / s end
	end
	-- Leave room for its skirts between it and the host. With saved.snug they're on its other side (Hand.Forced).
	if not UPRIGHT[took] and not (saved and saved.snug) then
		local room = Between(box, OTHER_SIDE[took])
		if room > 0 then y = y + off[2] * room / s end
	end
	box.dockedLevel = level
	local face = HostFace(anchor, box)
	face, x, y = HUD.HangFrom(box, face, pair[2], x, y)
	local stands = false
	if box:GetNumPoints() == 1 then
		local p, to, rp, px, py = box:GetPoint(1)
		local secret = issecretvalue(p) or issecretvalue(rp) or issecretvalue(px) or issecretvalue(py)
		stands = not secret and p == pair[1] and to == face and rp == pair[2] and type(px) == "number" and type(py) == "number"
			and math.abs(px - x) < 0.01 and math.abs(py - y) < 0.01
	end
	if not stands then
		Clear(box)
		-- Not Anchor(), which would call HangFrom again.
		if box.plain and box.SetPointBase then box:SetPointBase(pair[1], face, pair[2], x, y)
		else box:SetPoint(pair[1], face, pair[2], x, y) end
	end
	-- If it arrived at or left the side between its host and the host's host, the host has to change the room it
	-- leaves there.
	local faces = anchor.dockedOn and not UPRIGHT[anchor.dockedOn] and OTHER_SIDE[anchor.dockedOn]
	if faces and (anchor ~= wasBy or took ~= wasOn) and (took == faces or (anchor == wasBy and wasOn == faces))
		and anchor ~= dragging and not Busy(anchor) then
		HUD.Apply(anchor)
	end
end

-- How wide a piece docked beside its host can get before it meets another piece or the screen's edge, in UIParent units.
-- nil if it isn't docked beside one. Used to limit the width of rows (the buffs next to the minimap).
--   tall        how far down from its top to look, UIParent units. nil: its height
--   own, also   pieces to ignore, such as ones docked to it. Windows are always ignored
function HUD.DockRoom(box, tall, own, also)
	local side, anchor = box.dockedOn, box.dockedBy
	if not (UPRIGHT[side] and anchor and DockSide(box)) then return nil end
	local hl, _, hw = Rect(HostFace(anchor, box))
	local _, bb, _, bh = Rect(box)
	if not (hl and bb) then return nil end
	local top = bb + bh
	local foot = top - (tall or bh)
	local edge = side == "LEFT" and hl - SEAM or hl + hw + SEAM
	local room = side == "LEFT" and edge or UIParent:GetWidth() - edge
	for _, other in ipairs(boxes) do
		if other ~= box and other ~= anchor and other ~= own and other ~= also and not other.window
			and other.dockedBy ~= box and Visible(other)
			-- A game frame that one of our pieces replaces still counts as visible. InLayout knows it isn't.
			and (not other.foreign or HUD.InLayout(other)) then
			local face = other.foreign and HUD.HousingOf(other.foreign) or other.cover or other
			local l, b, w, h = Rect(face)
			if l and b < top - 0.5 and b + h > foot + 0.5 then
				if side == "LEFT" and l + w <= edge + 0.5 then
					room = math.min(room, edge - (l + w) - SEAM)
				elseif side == "RIGHT" and l >= edge - 0.5 then
					room = math.min(room, l - edge - SEAM)
				end
			end
		end
	end
	return math.max(0, room)
end

-- Call it after placing a box. Its glide goes on from where it was drawn, then everything docked to it is placed again.
-- In this order, since Rect needs the new glide.
function Hand.Placed(box)
	if HUD.GlideAfter then HUD.GlideAfter(box) end
	if Follow then Follow(box) end
end

-- Gives a box its scale, size and position from its saved entry, its dock or its home, then places everything docked to
-- it. A protected box waits until combat ends.
function HUD.Apply(box)
	if Edge.late[box] then return end   -- Edge.Rejoin places it later
	if Busy(box) then
		waiting[box] = true
		return
	end
	-- If it's gliding, the glide continues from where it's drawn now (Glide.lua).
	if Hand.shift[box] and HUD.GlideBefore then HUD.GlideBefore(box) end
	-- saved.off: you dropped it partly off the screen with Shift. It isn't clamped to the screen then.
	if not dragging then
		local kept = core.db.hud[box.id]
		local off = kept ~= nil and kept.off == true
		if off ~= (box.slack ~= nil) then Hand.Loose(box, off) end
	end
	if box.foreign then
		-- While a handle resizes it, only Grip.lua sizes and places it.
		if box.handSized then
			if Follow then Follow(box) end
			return
		end
		local side = DockSide(box)
		if side then
			box.lastDock = side
			ApplyForeign(box, true)
			box.applying = true
			ApplyDocked(box, side)
			box.applying = false
			box.placed = true
		else
			ApplyForeign(box)
		end
		Hand.Placed(box)
		return
	end
	if box.placeFn then
		box.placeFn(box)
		Hand.Placed(box)
		return
	end
	-- It's anchored to the dragged piece for the drag, and placed again after the drop.
	if box.leader and dragging and Lead(box) == dragging then return end
	-- An entry of a box that has a leader is out of date, so it's ignored.
	local saved = not box.leader and Saved(box) or nil
	local scale = saved and saved.scale or box.givenScale or 1
	if math.abs(box:GetScale() - scale) > 0.0001 then
		box:SetScale(scale)
		Shy:Fire("SHY_HUD_SCALED", box)
	end
	box.edged = nil   -- set below if Edge.Made moved it
	local side = DockSide(box)
	if side then
		box.lastDock = side   -- HUD.Dock(box, true) uses it
		box.vacant = nil
		ApplyDocked(box, side)
	elseif Vacant(box) then
		-- The corner it docks with goes on the host's same corner, with the same offset along the side.
		local host = Vacant(box)
		local to = saved.dock or (box.dock and box.dock.side) or "LEFT"
		local along = saved.along
		if not DOCK_POINTS[to] then to = "LEFT" end
		local level = along and DOCK_POINTS[to][along[1]] and along[1] or (UPRIGHT[to] and "TOP" or "LEFT")
		local point, s = DOCK_POINTS[to][level][1], Scaled(box)
		local x, y = 0, 0
		if along and along[1] == level then
			if UPRIGHT[to] then y = along[2] / s else x = along[2] / s end
		end
		box.dockedOn, box.dockedBy, box.vacant = nil, nil, host
		box:ClearAllPoints()
		box:SetPoint(point, host, point, x, y)
	else
		local by = box.dockedBy
		box.dockedOn, box.dockedBy, box.vacant = nil, nil, nil
		-- The piece it was docked to may have left room for it (Between).
		if by and by.dockedOn and not UPRIGHT[by.dockedOn] and by ~= dragging and not Busy(by) then HUD.Apply(by) end
		local point, relativePoint, x, y
		if saved and saved.x and saved.ax then
			point, relativePoint, x, y = Edge.Held(box, saved)
		elseif saved and saved.x and box.hang and saved.top then
			point, relativePoint, x, y = "TOPLEFT", "BOTTOMLEFT", saved.x, saved.top
			Edge.Later()
		elseif saved and saved.x then
			point, relativePoint, x = "BOTTOMLEFT", "BOTTOMLEFT", saved.x
			y = Edge.Under(box, saved, point, relativePoint, saved.y - Edge.Grown(box, saved))
			Edge.Later()
		else
			local p, s = box.defaultPoint, Scaled(box)
			local edged = Edge.Made(box)
			point, relativePoint, x, y = p[1], p[2], p[3] / s, (p[4] - edged) / s
			box.edged = edged ~= 0 or nil
		end
		if not (saved and saved.off) then
			point, relativePoint, y = Room(box, point, relativePoint, y)
			x = Across(box, point, relativePoint, x)
		end
		if not Stands(box, point, relativePoint, x, y) then
			box:ClearAllPoints()
			box:SetPoint(point, UIParent, relativePoint, x, y)
		end
	end
	Hand.Placed(box)
	if Follow and seq.First(box) then seq.Restack(box) end
end

-- Shows or hides a box by its `shown`, `switch`, `away` and "when it shows" rule. Sets:
--   box.up       it should be visible
--   box.traced   Edit Mode draws its outline: it's drawn in play, or was asked for
--   box.kept     for `stack` pieces: it would be visible without its "when it shows" rule (seq.Stands)
function HUD.Update(box)
	if box.holds then
		-- Switched off or on: the pieces docked to it glide to their new places while it fades.
		local gone = Gone(box) and true or false
		if (box.heldGone or false) ~= gone then
			Hand.turning = box
			Hand.Glide(Hand.Release, Hand.Fade(gone))
		else
			Released(box)
		end
	end
	if box.foreign then return end   -- Blizzard's code shows and hides these
	-- away: another piece shows its content. plays: visible in play. draws: and there's something in it (a target frame
	-- has nothing without a target). asked: Edit Mode wants it visible (Show.Asked).
	local away = box.awayFn ~= nil and box.awayFn() == true
	Samples.asking = box
	local plays = box.shownFn() and not (box.switch ~= nil and box.switch.get() ~= true)
	local draws = plays and not (box.emptyFn ~= nil and box.emptyFn() == true)
	Samples.asking = nil
	local asked = not box.window and not box.ownDrag and not away and Show.Asked(box)
	local show = plays or asked
	if covered and not box.window then show = false end
	if box.stack then box.kept = show and true or false end
	if box.gone and not unlocked then show = false end
	box.up = show and true or false
	box.traced = (show and (draws or asked)) and true or false
	-- The mover may have to change too. m.drawn: something of the piece is visible under it.
	local m = box.mover
	if m and unlocked then
		local drawn = (draws or Samples.Sampled(box) or (show and Show.Headed(box))) and true or false
		local on = MoverShown(box)
		if m.drawn ~= drawn or (on and not m:IsShown()) then
			m.drawn = drawn
			Look(box)
		end
		m:SetShown(on)
	end
	if not box.secure then
		-- Only if it changes: in combat the game even refuses to show a protected frame that's already visible.
		-- A protected box waits until combat ends (Hand.Flush).
		if (box:IsShown() and true or false) ~= box.up then
			if Busy(box) then
				waiting[box] = true
			else
				-- Take the gamepad's cursor off a box before it's hidden.
				if not box.up and Shy.UI and Shy.UI.PadLetGo then Shy.UI.PadLetGo(box) end
				box:SetShown(box.up)
			end
		end
	elseif InCombatLockdown() then
		waiting[box] = true
	else
		-- Only when the rule changes: Update is called often.
		local rule = show and (box.inCombat and "show" or "[combat] hide; show") or "hide"
		if box.rule ~= rule then
			box.rule = rule
			RegisterStateDriver(box, "visibility", rule)
		end
	end
	-- When a `stack` piece appears or disappears, the pieces after it glide to their new places while it fades.
	if Follow and seq.First(box) and not box.secure then
		-- Only while it stays docked. When it's docked or undocked, other code moves it.
		local on, was = seq.StandsOn(box), seq.stood[box]
		if (on == nil) ~= (was == nil) and box.dockedOn and DockSide(box) and Host(box) then
			Hand.turning = box
			Hand.Glide(Hand.Restack, Hand.Fade(on == nil))
		else
			seq.Restack(box)
		end
	end
end

-- Edit Mode: snap guides, toolbar. The grid is in Grid.lua.

-- The lines that show what a dragged box snaps to.
local guides = CreateFrame("Frame", nil, UIParent)
guides:SetAllPoints()
guides:SetFrameStrata("DIALOG")
local guideV, guideH = guides:CreateTexture(nil, "ARTWORK"), guides:CreateTexture(nil, "ARTWORK")
guideV:Hide()
guideH:Hide()
-- Sets the guides' color and width: the accent, or in a look with the game's art (UI.LookGameArt) the red of the snap
-- lines in the game's Edit Mode. WIDE, GAME: the width in units with the accent, and in screen pixels in red.
guides.WIDE, guides.GAME = 2, 1.5
function guides.Dress()
	guides.dressed = true
	local wide = guides.WIDE
	if UI.LookGameArt() then
		wide = PixelUtil.GetNearestPixelSize(guides.GAME, guides:GetEffectiveScale(), guides.GAME)
		Theme.Paint(guideV, 1, 0, 0, 1)
		Theme.Paint(guideH, 1, 0, 0, 1)
	else
		Theme.Paint(guideV, UI.colors.hot)
		Theme.Paint(guideH, UI.colors.hot)
	end
	guideV:SetWidth(wide)
	guideH:SetHeight(wide)
end
-- seat: the outline of where a dragged box will go when dropped. beckon: a fainter one, at the spot where it would join
-- the piece it was made for.
local seat = CreateFrame("Frame", nil, guides)
UI.Skin(seat, function()
	local r, g, b = Theme.Accent()
	return r, g, b, 0.12
end, UI.colors.hot)
seat:Hide()
local beckon = CreateFrame("Frame", nil, guides)
UI.Skin(beckon, function()
	local r, g, b = Theme.Accent()
	return r, g, b, 0.05
end, function()
	local r, g, b = Theme.Accent()
	return r, g, b, 0.45
end)
beckon:Hide()

-- Shows or hides a guide. Runs on every frame of a drag, so it only calls the game when something changes. Always use
-- this one, or frame.up is wrong.
function guides.Lit(frame, on)
	if frame.up == on then return end
	frame.up = on
	frame:SetShown(on)
end

-- Shows seat or beckon at a rectangle. words: optional text in its middle.
local function Mark(frame, left, bottom, width, height, words)
	if frame.up and frame.ml == left and frame.mb == bottom and frame.mw == width and frame.mh == height and frame.said == words then return end
	frame.ml, frame.mb, frame.mw, frame.mh, frame.said = left, bottom, width, height, words
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", guides, "BOTTOMLEFT", left, bottom)
	frame:SetSize(width, height)
	if words and not frame.words then
		frame.words = UI.Text(frame, "", UI.TYPE.body, true, UI.colors.text)
		frame.words:SetPoint("CENTER")
		frame.words:SetWordWrap(false)
	end
	if frame.words then
		frame.words:SetText(words or "")
		frame.words:SetShown(words ~= nil)
	end
	guides.Lit(frame, true)
end

-- Shows the vertical guide at x and the horizontal one at y. nil hides it.
function guides.At(x, y)
	if not guides.dressed and (x ~= nil or y ~= nil) then guides.Dress() end
	if x ~= nil and guideV.at ~= x then
		guideV.at = x
		guideV:SetHeight(UIParent:GetHeight())
		guideV:ClearAllPoints()
		guideV:SetPoint("BOTTOM", guides, "BOTTOMLEFT", x, 0)
	end
	if y ~= nil and guideH.at ~= y then
		guideH.at = y
		guideH:SetWidth(UIParent:GetWidth())
		guideH:ClearAllPoints()
		guideH:SetPoint("LEFT", guides, "BOTTOMLEFT", 0, y)
	end
	-- The screen's size may change while a line is hidden, so it's set up again when it's next shown.
	if x == nil then guideV.at = nil end
	if y == nil then guideH.at = nil end
	guides.Lit(guideV, x ~= nil)
	guides.Lit(guideH, y ~= nil)
end

-- A line along the side of the host that the dragged piece would dock to. l, b, w, h: the host. side nil hides it.
local join = guides:CreateTexture(nil, "OVERLAY")
Theme.Paint(join, UI.colors.hot)
join:Hide()
guides.JOIN = 2   -- its width, UIParent units
function guides.Join(side, l, b, w, h)
	if side and not (join.side == side and join.l == l and join.b == b and join.w == w and join.h == h) then
		join.side, join.l, join.b, join.w, join.h = side, l, b, w, h
		local wide = guides.JOIN
		join:ClearAllPoints()
		if side == "LEFT" or side == "RIGHT" then
			join:SetSize(wide, h)
			join:SetPoint("BOTTOMLEFT", guides, "BOTTOMLEFT", side == "RIGHT" and l + w - wide or l, b)
		else
			join:SetSize(w, wide)
			join:SetPoint("BOTTOMLEFT", guides, "BOTTOMLEFT", l, side == "TOP" and b + h - wide or b)
		end
	end
	guides.Lit(join, side ~= nil)
end

local function Unseat()
	guides.At(nil, nil)
	guides.Lit(seat, false)
	guides.Lit(beckon, false)
	guides.Join(nil)
end

-- When a piece docks, the seam between it and its host lights up and fades, with a click sound. HOLD and FADE are in
-- seconds.
local Joined = { HOLD = 0.2, FADE = 0.7, WIDE = 2, at = 0 }
function Joined.Step()
	local f = Joined.frame
	local t = GetTime() - Joined.at - Joined.HOLD
	if t >= Joined.FADE then
		f:Hide()
		return false
	end
	f.seam:SetAlpha(t <= 0 and 1 or 1 - t / Joined.FADE)
	return true
end
function Joined.Flash(box)
	local side, by, host = box.dockedOn, box.dockedBy, Host(box)
	if not (side and by and host) then return end
	local l, b, w, h = Rect(box)
	local hl, hb, hw, hh = Rect(HostFace(by, box))
	if not (l and hl) then return end
	local f = Joined.frame
	if not f then
		f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetSize(1, 1)
		f:SetPoint("BOTTOMLEFT")
		f.seam = f:CreateTexture(nil, "OVERLAY")
		Theme.Paint(f.seam, UI.colors.hot)
		f:Hide()
		Joined.frame = f
	end
	-- As long as the part where the two are next to each other.
	local seam, wide = SEAM, Joined.WIDE
	f.seam:ClearAllPoints()
	if UPRIGHT[side] then
		local lo, hi = math.max(b, hb), math.min(b + h, hb + hh)
		local x = side == "RIGHT" and hl + hw + seam / 2 or hl - seam / 2
		f.seam:SetSize(wide, math.max(wide, hi - lo))
		f.seam:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x - wide / 2, lo)
	else
		local lo, hi = math.max(l, hl), math.min(l + w, hl + hw)
		local y = side == "TOP" and hb + hh + seam / 2 or hb - seam / 2
		f.seam:SetSize(math.max(wide, hi - lo), wide)
		f.seam:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", lo, y - wide / 2)
	end
	f.seam:SetAlpha(1)
	Joined.at = GetTime()
	f:Show()
	if Joined.driver then Joined.driver:Wake() else Joined.driver = Shy.Driver(f, "hud: a dock lit", Joined.Step) end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end

-- The frame of Edit Mode's toolbar. LayoutBar.lua fills it and places it. This file shows it and handles dragging it.
local Bar = {}
local toolbar = CreateFrame("Frame", nil, UIParent)
toolbar:SetSize(1, 1)
toolbar:SetPoint("TOP", 0, -40)
toolbar:SetFrameStrata("FULLSCREEN_DIALOG")
toolbar:SetMovable(true)
toolbar:SetClampedToScreen(true)
toolbar:Hide()

-- Dragging with snapping

local function Round(v, step) return math.floor(v / step + 0.5) * step end

-- True while a dragged piece must not snap or dock: Shift is held, snapping is off in Edit Mode (Grid.lua), HUD.TakeUp's
-- caller says no (keeps), the piece's addon handles the drop itself (`claims`), or a drop would put the part back into
-- its group (Show.Home).
function HUD.Free()
	if dragging and Show.lands then return true end
	if keeps and dragging and (keeps == true or not keeps()) then return true end
	if dragging and dragging.claimFn and dragging.claimFn() then return true end
	local grid = Shy.Grid
	if grid and grid.Free then return grid.Free() end
	return IsShiftKeyDown()
end

function HUD.GridStep(v)
	if IsShiftKeyDown() then return v end
	return Round(v, GRID / 2)
end

-- A box's or frame's rectangle in UIParent units: left, bottom, width, height. nil if it can't be read.
function Rect(box)
	local k = Hand.at and Hand.rides[box]
	if k then return Hand.sl + k[1], Hand.sb + k[2], k[3], k[4] end
	-- An adopted box forwards every method. Asking the frame directly is cheaper.
	local f = box.foreign or box
	local left, bottom, width, height = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
	if left == nil or bottom == nil or width == nil or height == nil then return nil end
	if issecretvalue(left) or issecretvalue(bottom) or issecretvalue(width) or issecretvalue(height) then return nil end
	local s = Scaled(box)
	-- While it glides, or is anchored to a piece that does, return where it will end up.
	local g = next(Hand.shift) and (Hand.shift[box] or Hand.Carrier(box))
	if g then return left * s - g.vx, bottom * s - g.vy, width * s, height * s end
	return left * s, bottom * s, width * s, height * s
end

-- A box's face: the region whose edges you see as the box's border. Snapping, sizing and docking all use it. It's the
-- first of these that exists:
--   the panel an addon draws around a game frame (HUD.SetHousing: the minimap, chat, the damage meter)
--   the frame its mover covers (HUD.Cover: a deck's column)
--   the look's border, if that isn't the same size as the box (UI.LookOutline)
--   the box
function Face(box)
	if box.foreign then return HUD.HousingOf(box.foreign) or box end
	if box.cover then return box.cover end
	local h = box.shyLook
	if h and not h.bare and (h.to ~= box or h.inset[1] ~= 0 or h.inset[2] ~= 0 or h.inset[3] ~= 0 or h.inset[4] ~= 0)
		and not Shy.UI.LookSays("forged", h.look) then
		return Shy.UI.LookOutline(h)
	end
	return box
end
HUD.Face = Face

-- The region of a piece's whole window. In Edit Mode its outline and its fade cover this, and a click on it picks the
-- piece. It's the first of these that exists:
--   `extent` from its definition, for a window that's bigger than the box (tabs or a header over it)
--   its face
--   the frame its handles are on (HUD.Grip's `over`)
--   the box
local function Extent(box)
	local e = box.extent
	if type(e) == "function" then e = e(box) end
	if e and e:IsShown() then return e end
	local face = Face(box)
	if box.foreign then return face == box and box.foreign or face end
	if face ~= box then return face end
	local g = HUD.Grip and HUD.Grip(box)
	local on = g and g.on
	if on and on ~= box and on ~= box.mover and on:IsShown() then return on end
	return box
end

-- The left and bottom of a box of that size at its home, in UIParent units. The home is the default position of our box,
-- or for an adopted frame the one from HUD.SetHome, else the game's anchor. nil if the game anchors it to something
-- other than the screen.
-- game: true to use the game's anchor even if it was given a home.
local function HomeAt(box, width, height, game)
	local p
	if not box.foreign then
		p = box.defaultPoint
	elseif box.given and not game then
		p = box.given
	elseif #box.home == 1 then
		-- The game's offsets are in the scale they were set at.
		local at = box.home[1]
		if (at[2] == UIParent or at[2] == "UIParent") and type(at[3]) == "string" and type(at[4]) == "number" and type(at[5]) == "number" then
			local k = Scaled(box) * SetAt(box, at) / box:GetScale()
			p = { at[1], at[3], at[4] * k, at[5] * k - (game and 0 or Edge.Sink(box)) }
		end
	end
	if not p or type(p[1]) ~= "string" or type(p[2]) ~= "string" then return nil end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local x = (p[2]:find("LEFT") and 0 or p[2]:find("RIGHT") and sw or sw / 2) + p[3]
	local y = (p[2]:find("BOTTOM") and 0 or p[2]:find("TOP") and sh or sh / 2) + p[4]
	return x - (p[1]:find("LEFT") and 0 or p[1]:find("RIGHT") and width or width / 2),
		y - (p[1]:find("BOTTOM") and 0 or p[1]:find("TOP") and height or height / 2)
end

-- Whether a frame isn't faded out. Doesn't check that it's shown.
function Hand.Lit(frame)
	local alpha = frame:GetEffectiveAlpha()
	return not issecretvalue(alpha) and alpha >= 0.05
end

-- Measures the pieces docked under and over the dragged one (its skirts, like the info bar under chat), once when the
-- drag begins. They move along and are dropped with it. Seams are included:
--   skB, skT     the height of those under and over it
--   lowB, highT  how far they reach past the piece's bottom and top
--   flB, flT     true if they can move to the other side (HUD.Skirts, and not placed there by hand)
function Hand.Skirt(box, bl, bh)
	Hand.lowB, Hand.highT, Hand.skB, Hand.skT, Hand.flB, Hand.flT, Hand.pushed = 0, 0, 0, 0, false, false, false
	if not bl then return end
	for _, other in ipairs(boxes) do
		if other ~= box and other.dockedBy and RawHost(other) == box and Visible(other) then
			local side = DockSide(other)
			if side == "BOTTOM" or side == "TOP" then
				local l, _, _, h = Rect(other)
				if l then
					local turns = not box.host and not OwnSeat(other, box, side) and Skirts(other)
					if side == "BOTTOM" then
						Hand.flB = turns and (Hand.skB == 0 or Hand.flB)
						Hand.skB = Hand.skB + h + SEAM
					else
						Hand.flT = turns and (Hand.skT == 0 or Hand.flT)
						Hand.skT = Hand.skT + h + SEAM
					end
				end
			end
		end
	end
	-- They're docked to the piece's host face, which can be larger or smaller than the piece.
	if Hand.skB > 0 then Hand.lowB = math.max(0, Hand.skB - Hand.hy) end
	if Hand.skT > 0 then Hand.highT = math.max(0, Hand.skT + Hand.hy + Hand.hh - bh) end
	-- If it was pushed against the screen's edge, the skirts stay on the other side until it's pulled away.
	local saved = Saved(box)
	local was = saved and not DockSide(box) and saved.snug
	if (was == "FOOT" and Hand.flB) or (was == "TOP" and Hand.flT) then Hand.pushed = was end
end

-- Whether the skirts fit on the screen on the piece's other side, after the ones already there. db: the piece's bottom
-- in its seat. side: the host's side it's on. Other pieces that may be there aren't checked.
function Hand.Room(db, side)
	if side == "TOP" then return db + Hand.hy + Hand.hh + Hand.skT + Hand.skB <= Hand.sh end
	return db + Hand.hy - Hand.skT - Hand.skB >= 0
end

-- How far you must push a piece past the spot where its skirt lines up, before the piece itself does: until its edge is
-- within SNAP of the line, and at least PUSH. lift: the skirt's height.
function Hand.Need(lift)
	return math.max(PUSH, math.abs(lift) - SNAP)
end

-- The seat over ("TOP") or under ("BOTTOM") a host for a dragged piece with skirts. First the skirts line up with the
-- host, between it and the piece. If you push further (Hand.Need), the piece itself docks to the host and the skirts
-- move to its other side if they fit. That lasts until you pull back to within SNAP of the first seat.
--   db      the piece's bottom when it's docked itself
--   bottom  the piece's bottom now
--   was     true if it was docked itself on the last step
-- Returns the seat's bottom, true if the piece itself docks ("snug"), and the distance to the nearer of the two seats.
function Hand.Body(side, db, bottom, was)
	-- When it docks by its panel, the skirts start at the panel's edge, so their whole height counts.
	local low, high = Hand.lowB, Hand.highT
	if Hand.byFace then low, high = Hand.skB, Hand.skT end
	local lift = side == "TOP" and low or -high
	if lift == 0 then return db, false, math.abs(bottom - db) end
	local turns, push
	if side == "TOP" then turns, push = Hand.flB, db + lift - bottom else turns, push = Hand.flT, bottom - (db + lift) end
	local near = math.min(math.abs(bottom - db), math.abs(bottom - db - lift))
	if turns and push >= (was and SNAP or Hand.Need(lift)) and Hand.Room(db, side) then return db, true, near end
	return db + lift, false, near
end

-- Reads everything a drag of `box` needs into Hand. held: true for a whole drag or resize, until Hand.Drop. Otherwise
-- it's only for one Snap.
function Hand.Take(box, held)
	Hand.box, Hand.held = box, held or false
	Hand.sw, Hand.sh = UIParent:GetWidth(), UIParent:GetHeight()
	local bl, bb, bw, bh = Rect(box)
	Hand.w, Hand.h = bw, bh
	Hand.Fit(box, bl, bb, bw, bh)
	Hand.homeL, Hand.homeB = nil, nil
	if bw and not box.dock then Hand.homeL, Hand.homeB = HomeAt(box, bw, bh) end
	Hand.Skirt(box, bl, bh)
	Hand.Border(box, bl, bb, bw, bh)
	Hand.refit = false
	Hand.Others(box)
end

-- Reads the dragged piece's face and host face, relative to its bottom left. Done again if its shape changes.
function Hand.Fit(box, bl, bb, bw, bh)
	Hand.faced = false
	local face = Face(box)
	if face ~= box and bl then
		local fl, fb, fw, fh = Rect(face)
		if fl then Hand.faced, Hand.fx, Hand.fy, Hand.fw, Hand.fh = true, fl - bl, fb - bb, fw, fh end
	end
	Hand.byFace = Hand.faced and Hand.DocksBy(box) ~= nil
	Hand.hx, Hand.hy, Hand.hw, Hand.hh = 0, 0, bw, bh
	local hf = HostFace(box)
	if hf ~= box and bl then
		local hl, hb, hw, hh = Rect(hf)
		if hl then Hand.hx, Hand.hy, Hand.hw, Hand.hh = hl - bl, hb - bb, hw, hh end
	end
end

-- Reads the border the dragged piece lines up by (lx, ly from its bottom left, lw, lh): its face, or its housing if it's
-- the root of one. Bars docked to it are in that housing too and already counted in lowB and highT. padB and padT are
-- how far the housing goes past those.
function Hand.Border(box, bl, bb, bw, bh)
	Hand.lx, Hand.ly, Hand.lw, Hand.lh, Hand.padB, Hand.padT = 0, 0, bw, bh, 0, 0
	if Hand.faced then Hand.lx, Hand.ly, Hand.lw, Hand.lh = Hand.fx, Hand.fy, Hand.fw, Hand.fh end
	local h = bl and Hand.Housing(box)
	if not h or h.root ~= box then return end
	local l, b, w, t = Rect(h.frame)
	if not l then return end
	local foot, head = bb - b, b + t - bb - bh
	if Hand.lowB > 0 and foot >= Hand.lowB then
		foot = foot - Hand.lowB
		Hand.padB = foot
	end
	if Hand.highT > 0 and head >= Hand.highT then
		head = head - Hand.highT
		Hand.padT = head
	end
	Hand.lx, Hand.ly, Hand.lw, Hand.lh = l - bl, -foot, w, bh + foot + head
end

-- Sets the border other pieces line up with (e.ll, lb, lw, lh): the piece's edges, or its housing's. Only the housing's
-- root returns that, e.ll is false for the rest. If `box` is in the same housing, the pieces' edges are used.
function Hand.Lines(e, box)
	local h = not e.block and Hand.Housing(e.box)
	if h and Shy.Housings.Groups.Of(box) ~= h then
		e.ll = false
		if h.root == e.box then
			local l, b, w, t = Rect(h.frame)
			if l then e.ll, e.lb, e.lw, e.lh = l, b, w, t end
		end
	else
		e.ll, e.lb, e.lw, e.lh = e.l, e.b, e.w, e.h
	end
	e.like = e.ll and Hand.lw ~= nil and Hand.Like(Hand.lw, Hand.lh, e.lw, e.lh) or false
	e.near = e.like and Hand.Near(Hand.lw, Hand.lh, e.lw, e.lh)
end

-- Fills Hand.others for a drag of `box`.
function Hand.Others(box)
	local made = MadeHost(box)
	-- Hand.full[side][piece]: that side is taken, by a docked piece or by the piece's host.
	local full = Hand.full
	for _, taken in pairs(full) do
		for k in pairs(taken) do taken[k] = nil end
	end
	-- Hand.past: how high the `stack` pieces on each side of a host are. Other pieces dock past them.
	local stacks = seq.First(box)
	Hand.wide = stacks or Skirts(box)
	Hand.nrows = 0
	for side, past in pairs(Hand.past) do
		for k in pairs(past) do past[k] = nil end
		for _, other in ipairs(boxes) do
			local host = other ~= box and seq.First(other) and other.dockedOn == side and seq.stood[other]
			local h = host and other:GetHeight()
			if h and not issecretvalue(h) then
				h = h * Scaled(other) + SEAM
				past[host] = (past[host] or 0) + h
				if stacks then Hand.Row(host, side, other, h) end
			end
		end
	end
	Hand.Rows()
	local n = 0
	for _, other in ipairs(boxes) do
		if other ~= box and Visible(other) and not (other.leader ~= nil and Lead(other) == box)
			and not (other.goesWith == box and not HUD.IsPlaced(other)) then
			-- hosted: it would dock to `box`, directly or through others, so it can't be its host.
			-- rides: it's docked to `box`, so it moves along.
			local hosted, rides = false, false
			local up, k = other, 0
			while up and k < DEPTH and not hosted do
				up, k = RawHost(up), k + 1
				if up == box then hosted = true end
			end
			up, k = other, 0
			while up and k < DEPTH and not rides and DockSide(up) do
				up, k = Host(up), k + 1
				if up == box then rides = true end
			end
			if not rides then
				local on, by = other.dockedOn, other.dockedBy
				if on and by and by ~= box and DockSide(other) and Visible(by) then
					if not seq.First(other) then full[on][by] = true end
					full[OTHER_SIDE[on]][other] = true
				end
			end
			do
				-- drawn: there's something to see. False for an empty piece (a pet frame without a pet) and for the
				-- pieces of a panel that don't lead it. Only the made host still counts when it's empty: the debuffs
				-- dock under the buffs even with no buff showing.
				local block = Hand.Block(other, box)
				local drawn = other.traced ~= false and not (block and not Hand.Leads(block, other))
				-- A `stack` piece doesn't dock to another one that's in a stack. It joins that stack, through its host.
				local dock = (drawn or other == made) and not hosted and CanDock(box, other) and not (stacks and seq.stood[other])
				local line = drawn and not rides and not other.still and not other.carried and not other.leader and not other.window
				local mate = other.dock ~= nil and not other.foreign and MadeHost(other) == box and not DockSide(other)
					and CanDock(other, box) and not Busy(other)
				local m = other.mover
				local shown = not rides and m ~= nil and m:IsShown() and Visible(m)
				-- cover: a visible piece that `box` shouldn't be placed on top of. Windows float over everything, a
				-- piece with a leader counts as its leader, and in a deck (`cover`) the pieces inside count instead.
				-- A faded out frame doesn't count (a game swing bar that Shy's replaces).
				local cover = drawn and not box.window and not rides and not hosted and not other.window and not other.leader
					and not other.retired and not other.cover and Hand.Lit(other.foreign or other)
				if dock or line or mate or shown or cover then
					n = n + 1
					local e = Hand.others[n]
					if not e then
						e = Hand.Entry()
						Hand.others[n] = e
					end
					e.box = other
					e.dock, e.line, e.mate, e.shown, e.cover, e.padded, e.like = false, false, false, false, false, false, false
					e.near = false
					e.sb, e.st = 0, 0
					e.block = block ~= nil and block.group == true
					e.grows, e.ll = e.block and block.region or false, false
					-- The reason it can't dock here, shown when you drag it onto that piece.
					e.why = not dock and drawn and not hosted and not rides and not box.window and not other.window
						and HUD.Refused(box, other) or false
					if dock then
						e.hl, e.hb, e.hw, e.hh = Rect(HostFace(other, box))
						e.dock = e.hl ~= nil
						if not (block and block.group) then   -- a group's housing already includes its stack
							e.sb, e.st = Hand.past.BOTTOM[other] or 0, Hand.past.TOP[other] or 0
						end
					end
					if line or shown or cover then
						e.l, e.b, e.w, e.h = Rect(drawn and block and block.region or Face(other))
						local seen = e.l ~= nil
						e.line, e.shown, e.cover = line and seen, shown and seen, cover and seen
						if e.line then Hand.Lines(e, box) end
					end
					if mate then
						e.pl, e.pb, e.pw, e.ph = Rect(other)
						e.mate = e.pl ~= nil
					end
				end
			end
		end
	end
	-- The screen's top and bottom.
	if stacks and not box.nodock then
		for _, name in ipairs(Edge.NAMES) do
			n = n + 1
			local e = Hand.others[n]
			if not e then
				e = Hand.Entry()
				Hand.others[n] = e
			end
			Hand.Edge(e, Edge.hosts[name], box)
		end
	end
	for i = n + 1, Hand.n do Hand.others[i].box = nil end
	Hand.n = n
end

-- Reads the borders again after the housings or the dragged piece changed shape during a drag (Hand.refit). Not done on
-- every step: Hand.w and Hand.h keep the size from the start of the drag, so the face has to match that.
Hand.refit = false
function Hand.Grown()
	if not Hand.refit then return end
	Hand.refit = false
	local box = Hand.box
	local bl, bb, bw, bh = Rect(box)
	if bl then
		Hand.Fit(box, bl, bb, bw, bh)
		Hand.Border(box, bl, bb, bw, bh)
	end
	for i = 1, Hand.n do
		local e = Hand.others[i]
		if e.block then
			local l, b, w, h = Rect(e.grows)
			if l then
				if e.dock then e.hl, e.hb, e.hw, e.hh = l, b, w, h end
				if e.l then e.l, e.b, e.w, e.h = l, b, w, h end
			end
		end
		if e.line then Hand.Lines(e, box) end
	end
end
Shy:On("SHY_HOUSINGS", function() Hand.refit = Hand.held == true end)

-- Whether a face at that rectangle would cover another visible piece by more than a seam both ways. Ignores `host`
-- and the pieces that move along.
function Hand.Over(l, b, w, h, host)
	local others = Hand.others
	for i = 1, Hand.n do
		local e = others[i]
		if e.cover and e.box ~= host and math.min(l + w, e.l + e.w) - math.max(l, e.l) > SEAM
			and math.min(b + h, e.b + e.h) - math.max(b, e.b) > SEAM then
			return true
		end
	end
	return false
end

function Hand.Drop()
	Hand.box, Hand.held, Hand.at, Hand.loose, Hand.again = nil, false, nil, nil, false
	for i = 1, Hand.n do Hand.others[i].box = nil end
	Hand.n = 0
	for i = #Hand.pairs, 1, -1 do Hand.pairs[i] = nil end
	for f in pairs(Hand.rides) do Hand.rides[f] = nil end
end

-- Fills Hand.rides: the frames that move with the dragged piece.
function Hand.Rides(box)
	Hand.at, Hand.loose = nil, nil
	local rides, kept = Hand.rides, Hand.kept
	for f in pairs(rides) do rides[f] = nil end
	local bl, bb = Rect(box)
	if not bl then return end
	local m = box.mover
	local o = m and m.overlay
	for i = 1, 5 do
		local f
		if i == 1 then f = box elseif i == 2 then f = Face(box) elseif i == 3 then f = m
		elseif i == 4 then f = o and o.frame elseif i == 5 then f = o and o.over end
		if f and not rides[f] then
			local l, b, w, h = Rect(f)
			if l then
				local k = kept[i] or {}
				kept[i] = k
				k[1], k[2], k[3], k[4] = l - bl, b - bb, w, h
				rides[f] = k
			end
		end
	end
end
-- A piece that flips over its header changes its layout, so everything is read again on the next step.
Shy:On("SHY_HUD_TURNED", function(box)
	if Hand.box ~= box then return end
	-- Hand.again: take the next step even if the mouse doesn't move. It may fit in places now that it didn't before.
	Hand.at, Hand.loose, Hand.refit, Hand.again = nil, true, Hand.held == true, Hand.held == true
end)

-- Snapping to lines. Hand.X and Hand.Y offer a line and keep the nearest one in reach: Hand.xd (distance), xto (where
-- the face's left goes) and xg (the guide), and the same with y for its bottom.

-- The distance to compare, or nil if out of reach. The line it was on in the last step (held) reaches STAY further and
-- counts as STAY nearer, so the piece doesn't flicker between two close lines.
function Hand.Reached(d, held, reach)
	if held then
		if d > reach + STAY then return nil end
		return d - STAY
	end
	if d >= reach then return nil end
	return d
end
-- The reach of a strong line (FEEL.border) at the current speed. held: it's on that line already.
function Hand.Strong(held)
	local reach = math.max(FEEL.rejoinSlow, Hand.rejoinR * FEEL.border)
	return held and math.max(reach, FEEL.hold) or reach
end
-- Lines that would take the face off the screen are ignored. Hand.across, Hand.up: the face's width and height.
function Hand.X(to, guide, reach)
	if Hand.Inside(to, Hand.across, Hand.sw) ~= to then return end
	local d = Hand.Reached(math.abs(Hand.l - to), to == Hand.onX, reach or Hand.snapR)
	if d and not (Hand.xd and Hand.xd <= d) then Hand.xd, Hand.xto, Hand.xg = d, to, guide end
end
function Hand.Y(to, guide, reach)
	if Hand.Inside(to, Hand.up, Hand.sh) ~= to then return end
	local d = Hand.Reached(math.abs(Hand.b - to), to == Hand.onY, reach or Hand.snapR)
	if d and not (Hand.yd and Hand.yd <= d) then Hand.yd, Hand.yto, Hand.yg = d, to, guide end
end

-- Resets speed, lines and rails for a new drag. Until there's a speed, the reach is the largest.
function Hand.Fresh()
	Hand.px, Hand.py, Hand.v, Hand.onX, Hand.onY, Hand.railed, carry.ui = nil, nil, nil, nil, nil, false, nil
	Hand.aHost, Hand.aSide = false, false
	Hand.snapR, Hand.rejoinR = SNAP, REJOIN
end
function Hand.Scale()
	local ui = carry.ui
	if not ui then
		ui = UIParent:GetEffectiveScale()
		carry.ui = ui
	end
	return ui
end
Hand.Fresh()

-- Measures the mouse's speed on each frame of a drag (x, y: from GetCursorPosition), and from it the reach of lines
-- (Hand.snapR) and seats (Hand.rejoinR).
-- free: HUD.Free(). The speed starts over, so when snapping is allowed again the reach is the largest.
function Hand.Pace(x, y, elapsed, free)
	local ui = Hand.Scale()
	x, y = x / ui, y / ui
	if free then
		Hand.px, Hand.py, Hand.v, Hand.snapR, Hand.rejoinR = nil, nil, nil, SNAP, REJOIN
		return
	end
	local px, py = Hand.px, Hand.py
	Hand.px, Hand.py = x, y
	if not px then return end
	local dx, dy = x - px, y - py
	local v = math.sqrt(dx * dx + dy * dy) / ((elapsed and elapsed > 0) and elapsed or 1 / 60)
	v = Hand.v and Hand.v + (v - Hand.v) * FEEL.smooth or v
	Hand.v = v
	local k = math.max(0, math.min(1, (v - FEEL.slow) / (FEEL.fast - FEEL.slow)))
	Hand.snapR = FEEL.snapSlow + (SNAP - FEEL.snapSlow) * k
	Hand.rejoinR = FEEL.rejoinSlow + (REJOIN - FEEL.rejoinSlow) * k
end

-- Rails: a piece that is on a seat or line and moves mostly along it stays on it. Call it after snapping, with where the
-- piece would go (l, b) and the mouse (x, y). Returns the corrected l, b.
-- Pulling clearly across the rail, or moving about equally both ways, leaves it. Another seat in reach always wins.
-- Windows have no rails, because after leaving one they would jump to the mouse.
function Hand.Rail(box, x, y, l, b)
	Hand.onX, Hand.onY = Hand.xto, Hand.yto
	if not l or HUD.Free() or box.window then
		Hand.railed = false
		return l, b
	end
	local ui = Hand.Scale()
	x, y = x / ui, y / ui
	local seated = box.docking or box.homing or box.rejoin or box.stays or Hand.aHost
	if Hand.railed and not seated then
		local ax, ay = math.abs(x - Hand.rx), math.abs(y - Hand.ry)
		local along, across = math.max(ax, ay), math.min(ax, ay)
		local k = math.max(0, math.min(1, ((Hand.v or 0) - FEEL.slow) / (FEEL.fast - FEEL.slow)))
		local away = FEEL.breakSlow + (FEEL.breakFast - FEEL.breakSlow) * k
		-- off: the mouse isn't over the piece anymore, which also leaves the rail.
		local w, h = Hand.w or math.huge, Hand.h or math.huge
		local off = ax >= ay and (y < Hand.rb or y > Hand.rb + h) or ax < ay and (x < Hand.rl or x > Hand.rl + w)
		if off or across >= away or (along < FEEL.rail * across and across >= FEEL.breakSlow / 2) then
			Hand.railed = false
		elseif ax >= ay then
			return l, Hand.rb
		else
			return Hand.rl, b
		end
	end
	-- In a seat the rail always starts from the current position.
	if seated or (not Hand.railed and (Hand.xto or Hand.yto)) then
		Hand.railed, Hand.rx, Hand.ry, Hand.rl, Hand.rb = true, x, y, l, b
	end
	return l, b
end

-- Lines up a piece with skirts at the bottom and top of the screen. Works like Hand.Body: first the skirt is a seam from
-- the edge. If you push further it stays there, until the piece itself snaps to the edge and the skirt moves to its
-- other side. If the skirt doesn't fit there, the piece stays where it is however far you push.
-- dy, fh: the bottom of the piece's face relative to the piece, and the face's height.
function Hand.Edges(left, dy, fh)
	local b = Hand.b
	local low, high = Hand.lowB + Hand.padB, Hand.highT + Hand.padT
	if low > 0 then
		local own, body = SEAM, SEAM + low + dy
		local push, on = body - b, Hand.pushed == "FOOT"
		local turns = Hand.flB and Hand.Room(own - dy, "TOP")
		if turns and push >= (on and SNAP or Hand.Need(low)) then
			Hand.pushed = "FOOT"
			Hand.yd, Hand.yto, Hand.yg = 0, own, SEAM
			return
		end
		if on then Hand.pushed = false end
		if push >= 0 then
			Hand.yd, Hand.yto, Hand.yg = 0, body, SEAM
		else
			Hand.Y(body, SEAM)
		end
	end
	if high > 0 then
		local edge = Hand.sh - SEAM
		local own, body = edge - fh, edge - Hand.h - high + dy
		local push, on = b - body, Hand.pushed == "TOP"
		local turns = Hand.flT and Hand.Room(own - dy, "BOTTOM")
		if turns and push >= (on and SNAP or Hand.Need(high)) then
			Hand.pushed = "TOP"
			Hand.yd, Hand.yto, Hand.yg = 0, own, edge
			return
		end
		if on then Hand.pushed = false end
		if push >= 0 then
			Hand.yd, Hand.yto, Hand.yg = 0, body, edge
		else
			Hand.Y(body, edge)
		end
	end
end

-- Called at the end of Snap: hides the outlines that aren't in use and sets the guide lines.
-- joined: true to keep the line on the host's side.
local function Shows(seatOn, beckonOn, x, y, joined)
	if not seatOn then guides.Lit(seat, false) end
	if not beckonOn then guides.Lit(beckon, false) end
	if not joined then guides.Join(nil) end
	guides.At(x, y)
end

-- Returns the value for box.docking: { side, host, level, along }. off: how far it is from the host's `level` edge along
-- the side, or nil. The tables are reused, since this runs every frame of a drag.
function Hand.Docking(box, side, host, level, off)
	local d = box.dockingKept or { false, false, false, false, words = false, snug = false, ins = false, kind = false }
	box.dockingKept = d
	local along
	if off then
		along = d.along or {}
		d.along = along
		along[1], along[2] = level, off
	end
	d[1], d[2], d[3], d[4] = side, host, level, along
	return d
end

-- When you drag action bars next to an undocked chat or damage meter, the housing snaps to that window, and on the drop
-- the window docks to the bars (box.rejoin). Hand.pair says how: root (the housing's root), side (its side the window
-- goes on), level and off (the edge the two line up on, and how far from it).
-- was: the window from the last step, which has a longer reach. Returns the window, the bars' left and bottom, and the
-- housing's rectangle there. nil if none is in reach.
Hand.pair = { mate = false, root = false, side = false, level = false, off = 0 }
function Hand.Pair(left, bottom, was)
	local best, mate, toL, toB, fl, fb, fw, fh
	local pair, reach = Hand.pair, Hand.rejoinR
	for _, e in ipairs(Hand.pairs) do
		for _, body in ipairs(Hand.bodies) do
			local bb = bottom + body.y
			if Hand.Beside(e.b, e.h, bb, body.h) then
				Hand.lvTo, Hand.lvD = bb, REJOIN
				Hand.Level(bb, e.b, body.h, Hand.sh, 1)
				Hand.Level(bb, e.b + e.h - body.h, body.h, Hand.sh, 1)
				Hand.Level(bb, e.b + (e.h - body.h) / 2, body.h, Hand.sh, 1)
				local at = Hand.lvTo
				for s = 1, 2 do
					-- 1: the window is right of the housing, 2: left of it.
					local bl = s == 1 and e.l - SEAM - body.w or e.l + e.w + SEAM
					local l, b = bl - body.x, at - body.y
					local d = math.abs(l - left)
					local held = was == e.box and pair.root == body.root and pair.side == (s == 1 and "RIGHT" or "LEFT")
					if d < (held and math.max(reach, FEEL.hold) or reach) and Hand.Inside(bl, body.w, Hand.sw) == bl
						and not Hand.Covers(e, body, l, b) then
						if held then d = d - STAY end
						if not best or d < best then
							best, mate, toL, toB, fl, fb, fw, fh = d, e, l, b, bl, at, body.w, body.h
							Hand.pairRoot, Hand.pairSide = body.root, s == 1 and "RIGHT" or "LEFT"
						end
					end
				end
			end
		end
	end
	if not mate then return nil end
	local high = mate.b + mate.h / 2 > fb + fh / 2
	pair.mate, pair.root, pair.side, pair.level = mate.box, Hand.pairRoot, Hand.pairSide, high and "TOP" or "BOTTOM"
	pair.off = high and (mate.b + mate.h) - (fb + fh) or mate.b - fb
	return mate.box, toL, toB, fl, fb, fw, fh
end
-- Whether another dragged housing than `but` would cover the window `e`, with the bars at l, b.
function Hand.Covers(e, but, l, b)
	for _, body in ipairs(Hand.bodies) do
		local x, y = l + body.x, b + body.y
		if body ~= but and math.min(x + body.w, e.l + e.w) - math.max(x, e.l) > SEAM
			and math.min(y + body.h, e.b + e.h) - math.max(y, e.b) > SEAM then
			return true
		end
	end
	return false
end

-- Where a dragged box at (left, bottom) goes: returns the snapped left and bottom, and shows the outlines and guides. It
-- takes the first of these that's in reach:
--   its home. Sets box.homing
--   a seat on another piece. Sets box.docking (Hand.Docking)
--   a spot where a piece made for this box can dock to it. Sets box.rejoin, that piece
--   lines: the screen's middle and edges, other pieces' borders, then the grid
-- The drop code reads those fields.
local function Snap(box, left, bottom, width, height)
	-- The state of the last step. What it was in then has a longer reach.
	local was = box.docking
	local wasSide, wasHost = was and was[1], was and was[2]
	local wasSnug = was and was.snug
	local wasIns = was and was.ins
	local wasKind = was and was.kind
	local apartHost, apartSide = Hand.aHost, Hand.aSide
	local wasMate = box.rejoin
	box.homing, box.docking, box.rejoin = nil, nil, nil
	Hand.why, Hand.xto, Hand.yto, Hand.aHost, Hand.aSide = false, nil, nil, false, false
	if not left or HUD.Free() then
		Shows(false, false)
		return left, bottom
	end
	if Hand.held and Hand.box == box then Hand.Grown() else Hand.Take(box) end
	-- Moved less than a seam from the seat it was in when the drag began: it stays there.
	local at = box.leftSeat and box.leftAt
	box.stays = nil
	if at and at[1] and math.abs(left - at[1]) < SEAM and math.abs(bottom - at[2]) < SEAM then
		box.stays = true
		Shows(false, false)
		return left, bottom
	end
	local sw, sh = Hand.sw, Hand.sh
	local others = Hand.others
	-- Where it would join the piece it's made for: distance, left and bottom. Outlined while nothing is in reach.
	local callD, callL, callB

	local declared = box.dock
	-- dx, dy, fw, fh: the face relative to the box. Lines and covering go by it.
	-- ddx, ddy, dfw, dfh: the region it docks by. The box itself, or the face with Hand.byFace.
	local dx, dy, fw, fh = 0, 0, width, height
	if Hand.faced then dx, dy, fw, fh = Hand.fx, Hand.fy, Hand.fw, Hand.fh end
	local ddx, ddy, dfw, dfh = 0, 0, width, height
	if Hand.byFace then ddx, ddy, dfw, dfh = dx, dy, fw, fh end
	local faceL, faceB = left + ddx, bottom + ddy
	-- The home is checked before the seats, or it would dock to a neighbor that's right next to its home. Not for pieces
	-- made to dock. `stack` pieces check it after the seats.
	local hl, hb = Hand.homeL, Hand.homeB
	if not box.dock and (width ~= Hand.w or height ~= Hand.h) then hl, hb = HomeAt(box, width, height) end
	-- box.homeReach: a longer reach that the piece's addon can set.
	local reach = box.homeReach or SEAT
	-- leftHome: the drag began at its home, whose reach is then only a seam so that it comes loose. It has the normal
	-- reach again once the piece was far enough away.
	if box.leftHome and hl and math.max(math.abs(left - hl), math.abs(bottom - hb)) >= math.max(reach, REJOIN) then
		box.leftHome = nil
	end
	local home = box.leftHome and SEAM or reach
	if not box.stack and hl and math.abs(left - hl) < home and math.abs(bottom - hb) < home then
		box.homing = true
		Mark(seat, hl + dx, hb + dy, fw, fh)
		Shows(true, false)
		return hl, hb
	end
	if not box.nodock then
		local made, own = MadeHost(box), declared and declared.side or "LEFT"
		local from = box.leftSeat
		local near, fromD, nearOver
		local fSide, fHost, fl, fb, fOb, fOh, fLevel, fOff, fOl, fOw, fMate, fSnug, fSpans, fIns, fKind, fLine
		local aD, aHost, aSide, aL, aB
		-- f*: the best seat so far. a*: the best "apart" spot (Hand.Band).
		for i = 1, Hand.n do
			local e = others[i]
			if e.dock then
				local other = e.box
				local ol, ob, ow, oh = e.hl, e.hb, e.hw, e.hh
				do
					local edge = other.edge   -- the side to dock on, if it's one of the screen's edges
					for s = 1, #SIDES do
						local side = SIDES[s]
						-- isMate: the seat it's made for. chosen: any other seat, where you pick the place along the side.
						local isMate = other == made and side == own
						local yours = not box.window and not isMate
						local chosen = yours and not edge
						local dl, db, level = Beside(ol, ob, ow, oh, side, dfw, dfh)
						if other == made and declared and declared.offset then
							local ox, oy = declared.offset(box, other, side)
							if ox then dl, level = ol + ox, "LEFT" end
							if oy then db = db + oy end
						end
						-- Past the `stack` pieces that are already there.
						if side == "BOTTOM" then db = db - e.sb elseif side == "TOP" then db = db + e.st end
						-- Past the housings (Hand.Pads). A bar next to a bar with a housing has three seats (Hand.Band).
						if not e.padded then Hand.Pads(e, box) end
						local out, pad, band, rowsDb = Hand.OUT[side], e.pd[side], false, db
						if e.pf[side] then
							band = Hand.Band(e, side, out * (UPRIGHT[side] and faceL - dl or faceB - db),
								(other == wasHost and side == wasSide and wasKind)
								or (other == apartHost and side == apartSide and "apart") or nil)
							pad = e[Hand.BAND_PADS[band]][side]
						end
						if pad then
							if UPRIGHT[side] then dl = dl + out * pad else db = db + out * pad end
						end
						-- rowsDb: the same without the seat picked by Hand.Band, for Hand.Between.
						if e.pd[side] and not UPRIGHT[side] then rowsDb = rowsDb + out * e.pd[side] end
						-- d: how far it is from this seat. nil: no seat here.
						local d, off, snug, spans, line
						local stood = wasSnug and other == wasHost and side == wasSide
						if chosen and Hand.full[side][other] and not box.stack then
							-- Taken: it can dock to the piece that's there instead. A `stack` piece goes in between.
						elseif chosen then
							-- The two must be next to each other for at least half of the shorter one.
							local upright = UPRIGHT[side]
							local at, size, lo, span = faceL, dfw, ol, ow
							if upright then at, size, lo, span = faceB, dfh, ob, oh end
							Hand.hFrom, Hand.hSpan = nil, nil
							if band ~= "attached" then
								local hh = Hand.Housing(other)
								if hh and Shy.Housings and Shy.Housings.Groups.Of(box) ~= hh then
									local hl2, hb2, hw2, hh2 = Rect(hh.frame)
									if hl2 then
										if upright then Hand.hFrom, Hand.hSpan = hb2, hh2 else Hand.hFrom, Hand.hSpan = hl2, hw2 end
									end
								end
							end
							local spanLo, spanHi = lo, lo + span
							if Hand.hFrom then spanLo, spanHi = math.min(spanLo, Hand.hFrom), math.max(spanHi, Hand.hFrom + Hand.hSpan) end
							if math.min(at + size, spanHi) - math.max(at, spanLo) >= math.min(size, spanHi - spanLo) / 2 then
								at, line = AlongSide(at, size, lo, span, upright, math.max(FEEL.align, Hand.rejoinR), upright and e.near)
								Hand.hFrom, Hand.hSpan = nil, nil
								local far = at + size / 2 > lo + span / 2
								off = far and (at + size) - (lo + span) or at - lo
								-- Only the distance to the side counts, not the one along it.
								if upright then
									d, db, level = math.abs(faceL - dl), at, far and "TOP" or "BOTTOM"
								else
									dl, level = at, far and "RIGHT" or "LEFT"
									db, snug, d = Hand.Body(side, db, faceB, stood)
								end
							end
						else
							db = Slack(other, side, db, oh, faceB)
							local near = math.abs(faceB - db)
							if not UPRIGHT[side] then db, snug, near = Hand.Body(side, db, faceB, stood) end
							local upright = UPRIGHT[side]
							local across, along = math.abs(faceL - dl), near
							if not upright then across, along = near, across end
							-- A window docks where you have it along the side. Only the distance to the side counts, and it's
							-- moved along the side by at most FEEL.align, to line up with the host.
							if box.window then
								local at, size, lo, span = faceL, dfw, ol, ow
								if upright then at, size, lo, span = faceB, dfh, ob, oh end
								if math.min(at + size, lo + span) - math.max(at, lo) >= math.min(size, span) / 2 then
									at, line = AlongSide(at, size, lo, span, upright, FEEL.align)
									local far = at + size / 2 > lo + span / 2
									off = far and (at + size) - (lo + span) or at - lo
									local was = level
									if upright then
										db, level, along = at, far and "TOP" or "BOTTOM", 0
									else
										dl, level, along = at, far and "RIGHT" or "LEFT", 0
									end
									-- If that's the edge Beside picks anyway, save no offset. Beside can then pick the other edge
									-- when the host moves near the side of the screen.
									if math.abs(off) < 0.01 and level == was then off = nil end
								else
									across = nil
								end
							elseif isMate and not (from and from[1] == side and from[2] == other) then
								-- In its made seat the place along the side doesn't matter if they overlap by half the shorter one.
								local at, size, lo, span = faceL, dfw, ol, ow
								if upright then at, size, lo, span = faceB, dfh, ob, oh end
								if math.min(at + size, lo + span) - math.max(at, lo) >= math.min(size, span) / 2 then
									along = 0
								end
							end
							d = across and math.max(across, along) or nil
						end
						-- No seat on:
						--   the side of a screen edge that faces away from the screen
						--   for a `stack` piece, the side of a docked piece that faces its host. That's the host's stack.
						--   (an adopted frame keeps dockedBy and dockedOn after an undock, so DockSide is checked too)
						--   a side without enough room on the screen
						-- A piece that gets as wide as this host goes to the host's left edge. Only its distance to the side
						-- counts.
						if (edge and side ~= edge) or (box.stack and other.dockedBy and other.dockedOn == OTHER_SIDE[side] and DockSide(other))
							or (chosen and not edge and not box.stack and (UPRIGHT[side] and Hand.Inside(dl, dfw, sw) ~= dl
								or not UPRIGHT[side] and Hand.Inside(db, dfh, sh) ~= db)) then
							d = nil
						elseif d and (edge or Hand.wide) and not UPRIGHT[side]
							and math.min(faceL + dfw, ol + ow) - math.max(faceL, ol) >= math.min(dfw, ow) / 2 then
							dl, off, level, spans, line = ol, nil, "LEFT", ow, nil
							d = math.abs(faceB - db)
						end
						if d then
							if other == made then d = d - 1 end
							-- held: the seat it was in when the drag began. Its reach is only a seam, so it comes loose.
							local held = from and from[1] == side and from[2] == other
								and (not band or (pad or 0) == (e.pd[side] or 0))
							-- ins: the `stack` piece it would go before, or false (Hand.Between).
							local ins = false
							if box.stack and not UPRIGHT[side] and not held then
								d, db, ins = Hand.Between(e, side, d, db, faceL, dl, faceB, dfh, spans,
									other == wasHost and side == wasSide, wasIns, rowsDb)
							elseif other == wasHost and side == wasSide and not held then
								d = d - STAY
							end
							local mate = other == made and side == own
							if mate then callD, callL, callB = d, dl - ddx, db - ddy end
							if held then fromD = d end
							-- The reach is the same for every seat, longer for the one being tried and the one of the last step.
							-- Seats that would cover another piece aren't refused, or a full screen would have few left, but a
							-- free one is preferred. Windows and the made seat don't check that.
							local reach = held and SEAM or (seq.tried == box and other == Hand.tHost and side == Hand.tSide
								and ins == Hand.tIns) and Hand.LEAVE
								or ((other == wasHost and side == wasSide) or mate) and math.max(Hand.rejoinR, FEEL.hold) or Hand.rejoinR
							-- A window has fixed reaches, so it never jumps far and doesn't flicker when you slow down to drop it.
							if box.window and not held then
								local tried = seq.tried == box and other == Hand.tHost and side == Hand.tSide and ins == Hand.tIns
								reach = (tried or (other == wasHost and side == wasSide)) and FEEL.windowOut or FEEL.windowIn
							end
							if d < reach and band == "apart" and not ins then
								-- "apart" doesn't dock, and is only used if no seat is in reach.
								if not aD or d < aD then aD, aHost, aSide, aL, aB = d, other, side, dl, db end
							elseif d < reach then
								local tall = declared and declared.tall and UPRIGHT[side]
								local over = not (box.window or mate)
									and Hand.Over(dl - ddx + dx, tall and ob or db - ddy + dy, fw, tall and oh or fh, other)
								if not near or (nearOver and not over) or (over == nearOver and d < near) then
									near, nearOver = d, over
									fSide, fHost, fl, fb, fOb, fOh, fLevel, fOff = side, other, dl, db, ob, oh, level, off
									fOl, fOw, fMate, fSnug, fSpans, fIns = ol, ow, mate, snug, spans, ins
									fKind, fLine = not ins and band or false, line
								end
							end
						end
					end
				end
			end
		end
		-- Far enough away from its first seat, that one gets the normal reach again.
		if fromD and fromD >= REJOIN then box.leftSeat = nil end
		if fSide then
			box.docking = Hand.Docking(box, fSide, fHost, fLevel, fOff)
			box.docking.snug = fSnug or false
			box.docking.ins = fIns or false
			box.docking.kind = fKind or false
			Hand.pushed = false
			-- The text for its name tab in Edit Mode: "under Objectives". Hand.said also mentions pieces that move for it.
			box.docking.words = fMate and Words.Label(declared) or fKind and Words.Band(fHost, fSide, box, fKind)
				or Words.Seat(fHost, fSide, box)
			if seq.tried == box and Hand.said and fHost == Hand.tHost and fSide == Hand.tSide and box.docking.ins == Hand.tIns then
				box.docking.words = Hand.said
			end
			-- The outline has the size it will get there: the host's height if it's `tall`, the host's width with fSpans.
			local tall = declared and declared.tall and UPRIGHT[fSide]
			Mark(seat, fl, tall and fOb or fb, fSpans or dfw, tall and fOh or dfh)
			-- The hosts for the screen's edges are off the screen, so their line is drawn just inside it.
			if fHost.edge then
				guides.Join(fSide, fOl, fSide == "TOP" and guides.JOIN - fOh or Hand.sh - guides.JOIN, fOw, fOh)
			else
				guides.Join(fSide, fOl, fOb, fOw, fOh)
			end
			local up = UPRIGHT[fSide]
			Shows(true, false, not up and fLine or nil, up and fLine or nil, true)
			return fl - ddx, fb - ddy
		end
		-- "apart": it snaps next to the bar's housing but isn't docked.
		if aHost then
			Hand.aHost, Hand.aSide = aHost, aSide
			Hand.why = Words.Band(aHost, aSide, box, "apart")
			Mark(seat, aL, aB, dfw, dfh)
			Shows(true, false)
			return aL - ddx, aB - ddy
		end
		-- Over a piece it can't dock to, its name tab says why.
		Hand.why = Hand.Why(left + dx, bottom + dy, fw, fh)
	end

	-- Action bars next to chat or the damage meter (Hand.Pair).
	if Hand.held and #Hand.pairs > 0 then
		local other, l, b, hl, hb, hw, hh = Hand.Pair(left, bottom, wasMate)
		if other then
			box.rejoin = other
			Mark(seat, hl, hb, hw, hh)
			Shows(true, false)
			return l, b
		end
	end
	-- A host next to a piece that's made for it but undocked (Mate).
	local mate, md, ml, mb = Mate(box, left, bottom)
	if mate and md < Hand.rejoinR then
		box.rejoin, Hand.pair.mate = mate, false
		Mark(seat, ml + ddx, mb + ddy, dfw, dfh)
		Shows(true, false)
		return ml, mb
	end
	if mate and not (callD and callD < md) then callD, callL, callB = md, ml, mb end
	local beckoned = callD ~= nil and not box.foreign
	if beckoned then Mark(beckon, callL, callB, width, height) end

	if box.stack and hl and math.abs(left - hl) < home and math.abs(bottom - hb) < home then
		box.homing = true
		Mark(seat, hl + dx, hb + dy, fw, fh)
		Shows(true, beckoned)
		return hl, hb
	end

	-- Lines go by the border, which for a bar is its housing's (Hand.Border).
	local X, Y = Hand.X, Hand.Y
	dx, dy, fw, fh = Hand.lx, Hand.ly, Hand.lw, Hand.lh
	if not fw or math.abs(width - Hand.w) > 0.5 or math.abs(height - Hand.h) > 0.5 then dx, dy, fw, fh = 0, 0, width, height end
	Hand.l, Hand.b, Hand.across, Hand.up = left + dx, bottom + dy, fw, fh
	Hand.xd, Hand.xto, Hand.xg, Hand.yd, Hand.yto, Hand.yg = nil, nil, nil, nil, nil, nil

	-- The screen's middle, and a seam in from its edges.
	X(sw / 2 - fw / 2, sw / 2)
	Y(sh / 2 - fh / 2, sh / 2)
	X(SEAM, SEAM)
	X(sw - SEAM - fw, sw - SEAM)
	Y(SEAM, SEAM)
	Y(sh - SEAM - fh, sh - SEAM)
	local low, high = Hand.lowB + Hand.padB, Hand.highT + Hand.padT
	local skirted = low > 0 or high > 0
	if skirted then Hand.Edges(left, dy, fh) end

	-- Other pieces: edges level, touching, or a seam apart.
	for i = 1, Hand.n do
		local e = others[i]
		if e.line and e.ll then
			local ol, ob = e.ll, e.lb
			local right, top = ol + e.lw, ob + e.lh
			if skirted then
				-- Its skirt a seam away.
				if low > 0 then Y(top + SEAM + low + dy, top) end
				if high > 0 then Y(ob - SEAM - Hand.h - high + dy, ob) end
			end
			X(ol, ol)
			X(right - fw, right)
			X(right, right)
			X(ol - fw, ol)
			X(right + SEAM, right)
			X(ol - SEAM - fw, ol)
			Y(ob, ob)
			Y(top - fh, top)
			Y(top, top)
			Y(ob - fh, ob)
			Y(top + SEAM, top)
			Y(ob - SEAM - fh, ob)
			-- A twin has a longer reach: tops or bottoms level, or its mirror image across the screen.
			if e.like then
				local l, r = sw - right, sw - ol - fw
				Y(ob, ob, Hand.Strong(ob == Hand.onY))
				Y(top - fh, top, Hand.Strong(top - fh == Hand.onY))
				X(l, l, Hand.Strong(l == Hand.onX))
				X(r, sw - ol, Hand.Strong(r == Hand.onX))
			end
		end
	end

	-- The grid's lines, for the border's edges and middle. Only in a direction where nothing else is in reach.
	local grid = Shy.Grid
	if grid and grid.Snaps() then
		local step, gx, gy = grid.Lines()
		local free, open = not Hand.xd, not Hand.yd
		local l, b = Hand.l, Hand.b
		for edge = 0, 2 do
			local across, up = fw * edge / 2, fh * edge / 2
			if free then
				local x = gx + Round(l + across - gx, step)
				X(x - across, x)
			end
			if open then
				local y = gy + Round(b + up - gy, step)
				Y(y - up, y)
			end
		end
	end

	-- Without a line it stays where it is, but on the screen.
	local l, b = Hand.xto or Hand.Inside(Hand.l, fw, sw), Hand.yto or Hand.Inside(Hand.b, fh, sh)
	Shows(false, beckoned, Hand.xg, Hand.yg)
	return l - dx, b - dy
end

-- followPool: tables for Follow to reuse. following[host]: Follow is running for it.
Hand.followPool = {}
Hand.following = {}

function Hand.HasDocked(host)
	local db = core.db.hud
	for i = 1, #boxes do
		local other = boxes[i]
		if other ~= host and other ~= dragging then
			local saved = db[other.id]
			if (saved and saved.dockTo) or rawget(other, "dock") then
				if Host(other) == host and DockSide(other) then return true end
			end
		end
	end
	return false
end

-- Places everything docked to `host` again, after it moved or changed size. They're anchored to it, but may need another
-- side or edge now. Done in seating order, so that each finds its room past the ones before it.
function Follow(host)
	if Hand.following[host] then return end
	local docked
	local db = core.db.hud
	for i = 1, #boxes do
		local other = boxes[i]
		if other ~= host and other ~= dragging then
			local saved = db[other.id]
			if (saved and saved.dockTo) or rawget(other, "dock") then
				if Host(other) == host and DockSide(other) then
					if not docked then docked = table.remove(Hand.followPool) or {} end
					docked[#docked + 1] = other
				end
			end
		end
	end
	if not docked then return end
	if #docked > 1 then table.sort(docked, seq.Ahead) end
	Hand.following[host] = true
	for i = 1, #docked do HUD.Apply(docked[i]) end
	Hand.following[host] = nil
	for i = #docked, 1, -1 do docked[i] = nil end
	Hand.followPool[#Hand.followPool + 1] = docked
end

-- Places the box with its bottom left corner at left, bottom (UIParent units). `corner` is the point it is anchored by,
-- without moving it. A frame that sizes itself to its content (a game frame's Layout) grows away from that corner.
local function Place(box, left, bottom, corner)
	if not left then return end
	local s = Scaled(box)
	local x, y = left, bottom
	corner = corner or "BOTTOMLEFT"
	if corner ~= "BOTTOMLEFT" then
		local w, h = box:GetWidth() * s, box:GetHeight() * s
		if corner:find("RIGHT", 1, true) then x = left + w elseif not corner:find("LEFT", 1, true) then x = left + w / 2 end
		if corner:find("TOP", 1, true) then y = bottom + h elseif not corner:find("BOTTOM", 1, true) then y = bottom + h / 2 end
	end
	box.applying = true
	if box.foreign then
		Clear(box)
		Anchor(box, corner, UIParent, "BOTTOMLEFT", x / s, y / s)
	else
		box:ClearAllPoints()
		box:SetPoint(corner, UIParent, "BOTTOMLEFT", x / s, y / s)
	end
	box.applying = false
	box.placed = true
end

-- Whether the middle of a piece is in the lower half of the screen.
local function Low(box)
	local _, bottom, _, height = Rect(Face(box))
	return bottom ~= nil and bottom + height / 2 < UIParent:GetHeight() / 2
end

-- Fires "SHY_HUD_MOVED" only when the box's rect, scale or saved place differs from the last time it fired.
-- A box that was dragged ("SHY_HUD_MOVING") always fires again when it is dropped. Code that places boxes without
-- this event (another layout, the screen laid out again) clears what was remembered.
local Told = { by = setmetatable({}, { __mode = "k" }), NONE = {},
	FIELDS = { "x", "y", "top", "foot", "ax", "ay", "dx", "dy", "dock", "dockTo", "snug", "off", "w", "h", "scale" } }
function Told.Moved(box)
	local t = Told.by[box]
	if not t then
		t = {}
		Told.by[box] = t
	end
	local saved = Saved(box) or Told.NONE
	local l, b, w, h = Rect(box)
	local scale = box:GetScale()
	local along = saved.along
	local a1, a2 = along and along[1], along and along[2]
	local same = t.said and t.l == l and t.b == b and t.w == w and t.h == h and t.scale == scale and t.a1 == a1 and t.a2 == a2
	local fields = Told.FIELDS
	for i = 1, #fields do
		local key = fields[i]
		if same and t[i] ~= saved[key] then same = false end
		t[i] = saved[key]
	end
	t.said, t.l, t.b, t.w, t.h, t.scale, t.a1, t.a2 = true, l, b, w, h, scale, a1, a2
	if same then return false end
	Shy:Fire("SHY_HUD_MOVED", box)
	return true
end
function Told.Forget(box)
	local t = box and Told.by[box]
	if t then t.said = false end
end
function Told.ForgetAll()
	for _, t in pairs(Told.by) do t.said = false end
end
Shy:On("SHY_HUD_MOVING", Told.Forget)
for _, event in ipairs({ "SHY_HUD_RESIZED", "SHY_HUD_SCALED" }) do Shy:On(event, Told.Forget) end
for _, event in ipairs({ "SHY_HUD_RELAID", "SHY_HUD_PLACES" }) do Shy:On(event, Told.ForgetAll) end

local function Remember(box)
	local saved = Keep(box)
	-- An adopted frame keeps Blizzard's scale until you scale it here.
	if not box.foreign or box.scaled then saved.scale = box:GetScale() end
	if DockSide(box) then
		-- A docked piece has no saved position, so it goes back against its host.
		HUD.Apply(box)
	else
		saved.x, saved.y, saved.over = box:GetLeft(), box:GetBottom(), Edge.Column(box)
		-- A piece that folds is saved by its top and grows down. Dropped low on the screen, it is saved by its bottom
		-- and grows up. A window that opens above its header is saved by its bottom while it does (UI.WindowFold).
		local low
		if box.foldTurns then low = HUD.TurnedUp(box) else low = (box.hang or box.folds) and Low(box) or false end
		saved.foot = low or nil
		saved.top = box.hang and not low and box:GetTop() or nil
		Edge.Keep(box, saved)
		-- Anchors it to the edge it is now saved by. A `hang` box needs a full Apply, because its height depends on
		-- the room under it.
		if box.hang then HUD.Apply(box) else Edge.Seat(box, saved) end
		-- A `stack` piece left its host, so the rest of that stack closes up.
		if seq.First(box) then seq.Restack(box) end
	end
	Told.Moved(box)
	if box == selected then Bar.Readout() end
end

-- Saves that a box is docked on `side` of `host`. It only writes the entry and places nothing. Dock and a previewed
-- seat (Hand.Sit) both use it. The box's free position is cleared. Its made host and made side are saved as nil.
--   host    nil: the host it has now
--   along, snug    saved as given
--   chose   the player picked this side. A skirt then keeps it saved even if it is the made side, so only pushing
--           its host home turns it over.
--   kind    how it is placed next to a bar's housing (Hand.Band). nil keeps what was saved.
function Hand.Write(box, side, host, along, snug, chose, kind)
	local saved = Keep(box)
	saved.x, saved.y, saved.top, saved.along = nil, nil, nil, along
	saved.planned = nil   -- Docks.Apply sets this again after it writes a layout's dock
	if kind then saved.kind = kind end
	-- snug: it touches its host directly, with no skirt in between.
	saved.snug, saved.off = snug or nil, nil
	Edge.Drop(saved)
	host = host or RawHost(box)
	if host then host = Hand.Outer(host, side, box) end
	saved.dockTo = (host and host ~= MadeHost(box)) and host.id or nil
	chose = chose and host ~= nil and not UPRIGHT[side] and Skirts(box)
	saved.dock = (saved.dockTo or chose or side ~= (box.dock and box.dock.side or "LEFT")) and side or nil
	-- Dropped between its host and the piece the host is docked to. The host was snug there, so it has to make room.
	if chose and DockSide(host) and host.dockedOn == OTHER_SIDE[side] then
		local kept = Saved(host)
		if kept then kept.snug = nil end
	end
end

-- Previewing a seat during a drag:
-- Once the piece has been in reach of a seat for Hand.HOLD, its saved entry, order and place in the stack are written
-- as if it had been dropped there. The other pieces are laid out with it and glide to their new places (HUD.Glide), so
-- the preview is exactly what a drop gives. Only the dragged piece isn't placed: Snap keeps it at the seat.
-- Out of reach, the old entry is written back and the others glide back. Dropping it keeps the entry, so nothing moves.
Hand.NONE = {}   -- in Hand.back: the entry didn't have this field
Hand.sides = setmetatable({}, { __mode = "k" })   -- the side each docked piece was on before the preview
Hand.SIDE_RANK = { TOP = 0, BOTTOM = 100 }        -- order in a stack: first the pieces over a host, then those under it
Hand.said = false
Hand.wl, Hand.wb, Hand.ww, Hand.wh = 0, 0, 0, 0      -- the piece's rect when the drag began
Hand.cancel = false

-- Finds the nearest seat in a stack: before one of its rows, or at the stack's end.
--   d, db         distance and bottom of the seat at the end
--   left, dl      where the piece is and where the seat is; not used for a piece that `spans` its host
--   here, wasIns  `here` is true if the last step picked this side of this host, before `wasIns`. That seat then wins
--                 against one that is slightly nearer (STAY).
--   rowsDb        the bottom the rows are counted from, if `db` is a band's (Hand.Band)
-- Returns the distance, the bottom, and the piece it would go before (false: the end).
-- The seat before a row counts when the mouse is within a quarter of the piece's height of the gap ahead of that row.
-- The middle half of a row has no seat, so a bar can be dropped on that row to join it. The seat the piece came from
-- is measured from the piece instead, so it opens again when the piece is back where it was.
function Hand.Between(e, side, d, db, left, dl, bottom, height, spans, here, wasIns, rowsDb)
	local host = e.box
	rowsDb = rowsDb or db
	local base = side == "BOTTOM" and rowsDb + e.sb or rowsDb - e.st
	local best, at, ins = d - ((here and not wasIns) and STAY or 0), db, false
	local _, my = GetCursorPosition()
	local rows, middle, band = Hand.rows, my / UIParent:GetEffectiveScale(), SEAM / 2 + height / 4
	-- The seat it came from is before the nearest row that was further out than it.
	local own, ownAt = false, math.huge
	if host == Hand.oHost and side == Hand.oSide then
		for i = 1, Hand.nrows do
			local r = rows[i]
			if r.host == host and r.side == side and r.at < ownAt and seq.Ahead(dragging, r.box) then own, ownAt = r, r.at end
		end
	end
	for i = 1, Hand.nrows do
		local r = rows[i]
		-- The first row at a screen edge has no seat before it: a mouse at the edge means the stack's end.
		if r.host == host and r.side == side and not (host.edge and r.at == 0 and r ~= own) then
			local rb = side == "BOTTOM" and base - r.at or base + r.at
			-- The gap is above the seat under a host, and below it over a host.
			local seam = side == "BOTTOM" and rb + height + SEAM / 2 or rb - SEAM / 2
			local rd = math.abs(middle - seam)
			if r == own then rd = math.abs(bottom - rb) end
			if rd <= band then
				if not spans then rd = math.max(math.abs(left - dl), rd) end
				if here and r.box == wasIns then rd = rd - STAY end
				if rd < best then best, at, ins = rd, rb, r.box end
			end
		end
	end
	return best, at, ins
end

-- The reason the piece under the dragged rect refuses it, with its name: "Player: no bar docks there". False if the
-- rect covers no piece that refuses.
function Hand.Why(l, b, w, h)
	local others = Hand.others
	for i = 1, Hand.n do
		local e = others[i]
		if e.why and (e.line or e.shown or e.cover) and math.min(l + w, e.l + e.w) - math.max(l, e.l) > SEAM
			and math.min(b + h, e.b + e.h) - math.max(b, e.b) > SEAM then
			local kept = Hand.refusals[e.box]
			if not kept or kept.why ~= e.why then
				kept = kept or {}
				kept.why, kept.said = e.why, Words.Title(e.box) .. ": " .. e.why
				Hand.refusals[e.box] = kept
			end
			return kept.said
		end
	end
	return false
end

-- Fills seq.ranks with the order of `host`'s stack: its docked pieces (Hand.rows) and the dragged box, which goes
-- before `ins` (false: at the end of `side`).
function Hand.Rank(box, host, side, ins)
	local rows, n = Hand.rows, Hand.nrows
	local last = Hand.SIDE_RANK[side] or 0
	for i = 1, n do
		local r = rows[i]
		if r.host == host then
			local rank = (Hand.SIDE_RANK[r.side] or 0) + 1
			for j = 1, n do
				local q = rows[j]
				if j ~= i and q.host == host and q.side == r.side and q.at < r.at then rank = rank + 1 end
			end
			seq.ranks[r.box] = rank
			if r.side == side and rank > last then last = rank end
		end
	end
	local before = ins and seq.ranks[ins]
	seq.ranks[box] = before and before - 0.5 or last + 0.5
end

-- Saves seq.ranks to each piece's entry (saved.order) as whole numbers, then empties it.
function Hand.Order()
	local ranks = seq.ranks
	for piece, rank in pairs(ranks) do
		local side = rank >= Hand.SIDE_RANK.BOTTOM and Hand.SIDE_RANK.BOTTOM or Hand.SIDE_RANK.TOP
		local n = side + 1
		for other, r in pairs(ranks) do
			if other ~= piece and r < rank and r >= side and (side ~= Hand.SIDE_RANK.TOP or r < Hand.SIDE_RANK.BOTTOM) then
				n = n + 1
			end
		end
		Keep(piece).order = n
	end
	for piece in pairs(ranks) do ranks[piece] = nil end
end

-- Previews a seat: keeps the old entry in Hand.back, then writes the new one like Dock does. `ins == box` means the
-- seat it came from, which leaves the entry as it was. kind: see Hand.Write (false: as saved).
function Hand.Sit(box, host, side, ins, kind)
	local saved, back, none = Saved(box), Hand.back, Hand.NONE
	back.had = saved ~= nil
	for _, key in ipairs(Hand.KEYS) do
		local v = saved and saved[key]
		if v == nil then v = none end
		back[key] = v
	end
	back.opened = seq.opened[box] or none
	back.on, back.by, back.level = box.dockedOn or none, box.dockedBy or none, box.dockedLevel or none
	local kept = not host.edge and Saved(host)
	back.hostSnug = kept and kept.snug or none
	Hand.tSide, Hand.tHost, Hand.tIns, Hand.tKind = side, host, ins, kind or false
	for _, other in ipairs(boxes) do
		if other ~= box then Hand.sides[other] = other.dockedOn or false end
	end
	if ins == box then
		Hand.tl, Hand.tb, Hand.tw, Hand.th = Hand.wl, Hand.wb, Hand.ww, Hand.wh
		box.dockedOn, box.dockedBy, box.dockedLevel = back.on ~= none and back.on or nil, back.by ~= none and back.by or nil,
			back.level ~= none and back.level or nil
	else
		Hand.tl, Hand.tb, Hand.tw, Hand.th = seat.ml, seat.mb, seat.mw, seat.mh
		local d = box.docking
		local along = d and d[4]
		if along then
			Hand.along[1], Hand.along[2] = along[1], along[2]
			along = Hand.along
		end
		Hand.Write(box, side, host, along, d and d.snug, true, kind or nil)
		opened = opened + 1
		seq.opened[box] = opened
		box.dockedOn, box.dockedBy = side, host
		if seq.First(box) then Hand.Rank(box, host, side, ins) end
	end
	seq.tried = box
	if seq.First(box) then seq.Restack(box) else Follow(host) end
	-- If a piece had to turn to the host's other side, the name tab says so: "under Map, Quests goes over it".
	Hand.said = false
	for _, other in ipairs(boxes) do
		local was = Hand.sides[other]
		if was and other.dockedOn and other.dockedOn ~= was and Host(other) == host and DockSide(other) then
			Hand.said = Words.Seat(host, side, box) .. ", " .. Words.Title(other) .. " goes " .. STUCK[other.dockedOn] .. "it"
			break
		end
	end
end

-- Ends a preview by writing the old entry back. `quiet` doesn't lay the others out again, for a caller that places the
-- box right after.
function Hand.Unseat(box, quiet)
	local host, back, none = Hand.tHost, Hand.back, Hand.NONE
	if seq.tried ~= box then return end
	if back.had then
		local saved = Keep(box)
		for _, key in ipairs(Hand.KEYS) do
			local v = back[key]
			if v == none then v = nil end
			saved[key] = v
		end
	else
		core.db.hud[box.id] = nil
	end
	if host and not host.edge and back.hostSnug ~= none then Keep(host).snug = back.hostSnug end
	seq.opened[box] = back.opened ~= none and back.opened or nil
	box.dockedOn, box.dockedBy, box.dockedLevel = back.on ~= none and back.on or nil, back.by ~= none and back.by or nil,
		back.level ~= none and back.level or nil
	for piece in pairs(seq.ranks) do seq.ranks[piece] = nil end
	seq.tried = nil
	Hand.tSide, Hand.tHost, Hand.tIns, Hand.tKind, Hand.said = false, false, false, false, false
	if quiet or not host then return end
	if seq.First(box) then seq.Restack(box) else Follow(host) end
end

-- Moves the preview to the wanted seat (Hand.w*), or ends it if none is wanted. Fires "SHY_HUD_PREVIEW" (box, host or
-- nil, the previous host or nil) inside the glide, so what is laid out around it (ShyDock's column) glides too.
function Hand.Seat()
	local box = dragging
	if not box then return end
	Hand.sat = false   -- the pieces docked to it have to be placed again
	local was = seq.tried == box and Hand.tHost or nil
	if was then Hand.Unseat(box) end
	local host = Hand.wHost
	if host then Hand.Sit(box, host, Hand.wSide, Hand.wIns, Hand.wKind) end
	Shy:Fire("SHY_HUD_PREVIEW", box, host or nil, was)
end

-- HUD.Glide calls this for each piece it moves. The rects the drag has stored for that piece move by the same
-- distance, so seats are offered where the piece will end up.
function Hand.Moved(box, dx, dy)
	if not dragging then return end
	local others = Hand.others
	for i = 1, Hand.n do
		local e = others[i]
		if e.box == box then
			if e.dock then e.hl, e.hb = e.hl + dx, e.hb + dy end
			if e.line or e.shown or e.cover then e.l, e.b = e.l + dx, e.b + dy end
			if e.ll then e.ll, e.lb = e.ll + dx, e.lb + dy end
			if e.mate then e.pl, e.pb = e.pl + dx, e.pb + dy end
		end
	end
end

function Hand.Glide(fn, seconds)
	local glide = HUD.Glide
	if glide then return glide(fn, seconds, Hand.Moved) end
	return fn()
end

-- Seconds the others glide when a piece is shown (or hidden, `out`): the same as its fade in Visible.lua.
function Hand.Fade(out)
	local V = Shy.Visible
	if not V then return nil end
	return out and V.OUT or V.IN
end
-- Passed to Hand.Glide by HUD.Update, which sets Hand.turning first. Named functions, so it makes no closure per call.
function Hand.Restack() seq.Restack(Hand.turning) end
function Hand.Release() Released(Hand.turning) end

-- Places the protected pieces that HUD.Apply and HUD.Update put off in combat.
function Hand.Flush()
	for box in pairs(waiting) do
		waiting[box] = nil
		HUD.Apply(box)
		HUD.Update(box)
	end
end

-- Closes the gap the dragged piece left in its old stack.
function Hand.Close()
	local box = dragging
	if not box then return end
	local host = Host(box)
	if seq.First(box) then
		seq.Restack(box)
	elseif host then
		Follow(host)
	end
	-- Same event as a preview that ended, so what is laid out around it closes up in the same glide.
	Shy:Fire("SHY_HUD_PREVIEW", box, nil, host)
end

-- Reads some rects again after a preview: those of pieces HUD.Glide skips (the game's Edit Mode frames), and those of
-- pieces whose cover changes size (a deck whose column shrinks for the previewed bar).
function Hand.Refresh()
	if not dragging then return end
	local box, others = dragging, Hand.others
	for i = 1, Hand.n do
		local e = others[i]
		local other = e.box
		if other and not (other.lift and other.lift > 0) and ((other.foreign and other.SetPointBase and not other.plain) or other.cover) then
			if e.dock then
				e.hl, e.hb, e.hw, e.hh = Rect(HostFace(other, box))
				e.dock = e.hl ~= nil
			end
			if e.line or e.shown or e.cover then
				local block = Hand.Block(other, box)
				local l, b, w, h = Rect(block and block.region or Face(other))
				if l then e.l, e.b, e.w, e.h = l, b, w, h end
				if e.line then Hand.Lines(e, box) end
			end
		end
	end
end

-- Starts the preview of the wanted seat, or ends the current one if none is wanted.
function Hand.Try()
	if not dragging then return end
	Hand.Glide(Hand.Seat)
	Hand.Refresh()
	Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind = false, false, false, false
end

-- Runs after each step of a drag and decides when to preview the seat Snap found. The mouse must stay in reach of it
-- for Hand.HOLD seconds without moving away: every MOTION.aim pixels it may not be further from the seat than before,
-- or the wait starts over. So a sweep across the screen previews nothing. With no seat in reach, the preview ends at
-- once, before the piece moves off it.
function Hand.Intent(box)
	local d = box.docking
	local side, host, ins, kind = false, false, false, false
	if d then
		side, host, ins, kind = d[1], d[2], d.ins or false, d.kind or false
	elseif box.stays and box.leftSeat then
		-- Back where the drag began: `ins == box` is the seat it came from.
		side, host, ins = box.leftSeat[1], Host(box) or false, box
	end
	if host == Hand.tHost and side == Hand.tSide and ins == Hand.tIns and kind == Hand.tKind then
		Hand.wHost = false
		return
	end
	if not host then
		Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind = false, false, false, false
		if seq.tried == box then Hand.Try() end
		return
	end
	local x, y = GetCursorPosition()
	local ui = UIParent:GetEffectiveScale()
	local mx, my = Hand.wl + Hand.ww / 2, Hand.wb + Hand.wh / 2
	if ins ~= box then mx, my = seat.ml + seat.mw / 2, seat.mb + seat.mh / 2 end
	mx, my = mx * ui - x, my * ui - y
	local far = mx * mx + my * my
	if host ~= Hand.wHost or side ~= Hand.wSide or ins ~= Hand.wIns or kind ~= Hand.wKind then
		Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind = host, side, ins, kind
		Hand.due, Hand.ax, Hand.ay, Hand.aim = Hand.HOLD, x, y, far
		Hand.wait:Wake()
		return
	end
	local step = UI.MOTION.aim
	local sx, sy = x - Hand.ax, y - Hand.ay
	if sx * sx + sy * sy >= step * step then
		if far > Hand.aim + 1 then Hand.due = Hand.HOLD end
		Hand.ax, Hand.ay, Hand.aim = x, y, far
	end
end

-- Per-frame driver while a seat waits for its preview. Hand.due is the seconds left.
function Hand.Waited(elapsed)
	if not (dragging and Hand.wHost) then return false end
	Hand.due = Hand.due - elapsed
	if Hand.due > 0 then return true end
	Hand.Try()
	return false
end
Hand.wait = Shy.Driver(CreateFrame("Frame"), "hud: a seat held a moment", Hand.Waited)

local function Dock(box, side, host, along, snug, chose, kind)
	box.docking = nil
	Hand.Write(box, side, host, along, snug, chose, kind)
	-- The highest `opened` is placed last on that side, past the pieces already there.
	opened = opened + 1
	seq.opened[box] = opened
	Tidy(box)
	HUD.Apply(box)
	Told.Moved(box)
	if box == selected then Bar.Readout() end
end

-- Dropped near its home (Snap sets box.homing): forgets the saved position, so the piece is back at its home and the
-- layout places it again. For a piece that isn't made to dock, it also forgets the dock the player gave it.
local function GoHome(box)
	box.homing = nil
	local saved = Saved(box)
	if saved then
		saved.x, saved.y, saved.top, saved.off = nil, nil, nil, nil
		if not box.dock then saved.dock, saved.dockTo, saved.along, saved.snug, saved.order = nil, nil, nil, nil, nil end
		Edge.Drop(saved)
	end
	Tidy(box)
	HUD.Apply(box)
	Told.Moved(box)
	if box == selected then Bar.Readout() end
end

local driver = CreateFrame("Frame")
local pending   -- a box with the mouse down on it, not yet dragged
-- The drag of a box that moves itself (box.carryFn). x, y: where the press was, in screen pixels.
local Own = { box = nil, x = 0, y = 0 }

-- Whether the lock (HUD.SetLocked) applies now. It stops every piece from being moved or resized outside Edit Mode.
-- Windows and boxes made `free` ignore it.
local function Holding()
	return core.db.locked == true and not unlocked
end
local function Held(box)
	return Holding() and not box.window and not box.free
end

-- The outline of a piece in Edit Mode. ShySkin puts the same one on the game's Edit Mode frames.
--   A piece that draws something gets a thin accent line on its edge, so a panel's edge lights up instead of getting a
--   second border. Pieces that are docked together or in one housing share one line around all of them (Plate.Groups).
--   Its name only shows while the mouse is over it.
--   A place with nothing to show gets a dashed line, a dim fill and its name.
--   In a look with the game's art (UI.LookGameArt) both get the game's Edit Mode highlight instead.
--   local o = Shy.HUD.Overlay(frame, { label = "Title", box = box, late = true })
--     label  the name; without it no name is shown. late: make the name's frame only when it first shows
--   o:Look("idle" | "empty" | "hover" | "picked")   o:SetShown(on)   o:Say(words)   o:Fit(region)   o.label
local Overlay = {}
Overlay.__index = Overlay
-- WIDE, EDGE: width of the line and of the dark edges on both sides of it, rounded to whole pixels. HELD: width of the
-- line around the picked piece. A, EDGE_A: opacity of the line and of its edges. DASH, DASH_A: length of a dash with its
-- gap, and its opacity. BACK: opacity of the other outlines while a piece is picked. GLOW: reach of the glow around the
-- picked piece. GLOW_A: its opacity around an outline without a box. HELD_A: around one with a box. FADE: seconds to fade
-- in. PICKED: frame level of a picked mover. HOVER_A: accent fill under the mouse. EMPTY_A: dark fill of an empty place.
-- COVERED: an empty place that always shows isn't outlined at rest if this share of its area is on pieces that draw
-- something, or on one larger empty place.
local LINE = { WIDE = 1.5, HELD = 2, EDGE = 1, A = 0.95, EDGE_A = 0.45, DASH = 11, DASH_A = 0.8, DASH_ART = Shy.MEDIA .. "Dash",
	BACK = 0.45, GLOW = 12, GLOW_SLICE = 20, GLOW_A = 0.45, HELD_A = 0.9, FADE = UI.MOTION.fade, PICKED = 9000, HOVER_A = 0.1,
	EMPTY_A = 0.35, COVERED = 0.5 }
-- The game's Edit Mode highlight: its texture kits, the opacity of the second copy under the mouse, and the layout from
-- EditModeSystemTemplates.lua, which is local there.
LINE.ART = { rest = "editmode-actionbar-highlight", held = "editmode-actionbar-selected", over = 0.4, layout = {
	TopRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = 8 },
	TopLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = 8 },
	BottomLeftCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = -8, y = -8 },
	BottomRightCorner = { atlas = "%s-NineSlice-Corner", mirrorLayout = true, x = 8, y = -8 },
	TopEdge = { atlas = "_%s-NineSlice-EdgeTop" }, BottomEdge = { atlas = "_%s-NineSlice-EdgeBottom" },
	LeftEdge = { atlas = "!%s-NineSlice-EdgeLeft" }, RightEdge = { atlas = "!%s-NineSlice-EdgeRight" },
	Center = { atlas = "%s-NineSlice-Center", x = -8, y = 8, x1 = 8, y1 = -8 } } }
local RAISE = 20                 -- frame levels a hovered or picked mover rises

-- The names of the empty places in Edit Mode, on a layer above every outline. Plate.Lay places them all together: each in
-- the middle of its place, never cut and never touching another. Other pieces show their name on the chip (Plate.Chip).
--   SIZE: font size. TALL: height of a line. FIT: smallest margin on each side inside the piece. GAP: smallest gap
--   between two names. BACK: how far the soft shade behind a name (UI.WordShade) extends past it, across and up. DIM: a
--   name's opacity while another piece is picked.
local Plate = { SIZE = UI.TYPE.label, TALL = 18, FIT = 2, GAP = 4, LEVEL = 300, all = {}, order = {}, items = {}, at = {},
	dirty = false, BACK = { x = 6, y = 1 }, DIM = 0.75, WAYS = { "CENTER", "ABOVE", "BELOW" },
	-- Set later. They are false and never nil, so the table doesn't grow during a drag.
	theirs = false, held = false, hold = false, chip = false, chipOn = false, chipSoon = false, clicked = false, sizing = false,
	sized = false, inHand = false, wAcross = false, wX = false, wUp = false, wY = false, wFree = false, wStr = false }
Plate.layer = CreateFrame("Frame", nil, UIParent)
Plate.layer:SetAllPoints()
Plate.layer:SetFrameStrata("HIGH")
Plate.driver = CreateFrame("Frame")
-- Asks for the names to be laid out on the next frame. Outside Edit Mode none show, so it only marks them.
function Plate.Dirty()
	Plate.dirty = true
	if unlocked and Plate.run then Plate.run:Wake() end
end
function Plate.Shown(o, on)
	local p = o.plate
	if p and p.on ~= on then
		p.on = on
		p:SetShown(on)
	end
end

-- The frame around the picked piece, which is raised above the rest while it is picked.
--   GROUND, BOX   frame levels in STRATA of the frame and of a raised piece, above every outline and name
--   TOP           the highest frame level the game allows
--   MARGIN        gap between the piece and the frame on every side. Only the frame's edge is drawn (UI.GROUND.focus is
--                 empty), so the piece itself looks the same.
--   TWICE         most seconds between two clicks of a double click
--   TOUCH         outlines that overlap by this much or less count as only touching
--   TAB           the name tab. tall, pad, gap: its height, side margins and gaps. rise, over: frame levels above the
--                 outline for the tab and its button. more: font size next to the name. button: the button's height.
--                 band, corner: how far side and corner handles catch the mouse, if HUD.GripReach doesn't say.
--                 clear: gap between the tab and the handles.
local Focus = { STRATA = "HIGH", GROUND = 400, BOX = 402, TOP = 9999, MARGIN = 6, TWICE = 0.35, TOUCH = 6,
	n = 0, raised = {}, asides = 0, aside = {}, turn = 0, nest = { due = false, list = {} },
	TAB = { tall = 26, pad = 9, gap = 10, rise = 20, over = 60, more = 11, button = 22, band = 6, corner = 20, clear = 2 },
	ORDER = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" } }

-- Sets a frame's strata and level and fixes them, so they don't change with its parent's. A fixed value has to be
-- unfixed before it can be set. nil leaves the strata or the level.
function Focus.Stand(frame, strata, level)
	frame:SetFixedFrameStrata(false)
	frame:SetFixedFrameLevel(false)
	if strata then frame:SetFrameStrata(strata) end
	if level then frame:SetFrameLevel(level) end
	frame:SetFixedFrameStrata(true)
	frame:SetFixedFrameLevel(true)
end

function HUD.Overlay(frame, opts)
	opts = opts or {}
	-- All fields are listed, even the nil ones, so the table gets its full size at once and doesn't grow later.
	local o = setmetatable({ lines = {}, darks = {}, frame = frame, fill = nil, said = nil, box = nil,
		state = nil, was = nil, off = nil, wide = nil, round = nil, dressed = nil, drawn = nil, filled = nil, ink = nil,
		hidden = nil, aside = nil, over = nil, plate = nil, label = nil, l = nil, b = nil, w = nil, h = nil, laid = nil,
		vacant = nil, fits = nil, way = nil, under = nil, stood = nil, dashes = nil, art = nil, segs = nil, runs = nil,
		grouped = nil, joined = nil, inside = nil, rl = nil, rb = nil, rr = nil, rt = nil, gl = nil, gb = nil, gr = nil,
		gt = nil }, Overlay)
	o.fill = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
	o.fill:SetAllPoints()
	-- Dress makes the rest when the outline first shows.
	frame:HookScript("OnShow", function() o:Dress() end)
	if opts.label then
		o.said, o.box = opts.label, opts.box
		Plate.all[#Plate.all + 1] = o
		Plate.order[o] = #Plate.all
		frame:HookScript("OnShow", Plate.Dirty)
		frame:HookScript("OnHide", function()
			Plate.Shown(o, false)
			Plate.Hold(o, false)
			if Plate.theirs == o then Plate.theirs = false end
			if Plate.chipOn == o then Plate.Chip(nil) end
			Plate.Dirty()
		end)
		frame:HookScript("OnSizeChanged", Plate.Dirty)
		if not opts.late then o:Named() end
	end
	o:Look("idle")
	if frame:IsShown() then o:Dress() end
	return o
end

-- Makes the line and its dark edges. Most outlines are made long before they first show, so this waits until then.
function Overlay:Dress()
	if self.dressed then return end
	self.dressed = true
	local frame = self.frame
	for i = 1, 4 do
		self.lines[i] = frame:CreateTexture(nil, "BORDER")
		self.darks[i] = frame:CreateTexture(nil, "BORDER", nil, -1)
		self.lines[i]:Hide()
		self.darks[i]:Hide()
		Theme.Paint(self.darks[i], 0, 0, 0, LINE.EDGE_A)
	end
	self:Paint()
end

-- Makes the frame for the name. Plate.Put gives it a size and a position, and makes the dark chip behind it (`back`)
-- when the name can't be on its place.
function Overlay:Named()
	if self.plate or not Plate.order[self] then return end
	local plate = CreateFrame("Frame", nil, Plate.layer)
	plate:Hide()
	plate.on = false
	self.plate = plate
	self.label = UI.Words(plate, UI.TitleFont(Plate.SIZE), UI.colors.text, { world = true, wrap = false, justify = "CENTER" })
	self.label:SetPoint("CENTER")
	self.label:SetText(self.said)
	local shade = UI.WordShade(plate)
	shade:SetPoint("TOPLEFT", self.label, "TOPLEFT", -Plate.BACK.x, Plate.BACK.y)
	shade:SetPoint("BOTTOMRIGHT", self.label, "BOTTOMRIGHT", Plate.BACK.x, -Plate.BACK.y)
end

-- Lays the four textures in `e` as a border around `to`: `wide` thick, starting `near` outside its edge.
-- Every call sets the same two anchor points on each texture, which replaces the old ones, so none need clearing.
function Overlay.Ring(e, to, near, wide)
	local far = near + wide
	e[1]:SetPoint("TOPLEFT", to, "TOPLEFT", -far, far)
	e[1]:SetPoint("TOPRIGHT", to, "TOPRIGHT", far, far)
	e[1]:SetHeight(wide)
	e[2]:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", -far, -far)
	e[2]:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", far, -far)
	e[2]:SetHeight(wide)
	e[3]:SetPoint("TOPLEFT", to, "TOPLEFT", -far, near)
	e[3]:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", -far, -near)
	e[3]:SetWidth(wide)
	e[4]:SetPoint("TOPRIGHT", to, "TOPRIGHT", far, near)
	e[4]:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", far, -near)
	e[4]:SetWidth(wide)
end

-- Lays the line on the inside of the region's edge, with a dark edge on both sides.
function Overlay:Edge()
	local to = self.over or self.frame
	local per = UI.Per(self.frame)
	local wide = UI.Px(LINE.WIDE, per, 1)
	if self.wide == wide and self.round == to then return end
	self.wide, self.round = wide, to
	local edge = UI.Px(LINE.EDGE, per, 1)
	Overlay.Ring(self.lines, to, -wide, wide)
	Overlay.Ring(self.darks, to, -wide - edge, wide + 2 * edge)
end

-- Lays the dashed line of an empty place on the same edge. Its texture has one dash and a gap along its length.
function Overlay:Dash()
	local dashes, to = self.dashes, self.over or self.frame
	local wide = 2 * UI.Px(LINE.WIDE, UI.Per(self.frame), 1)   -- half of the texture's height is a soft edge
	if not dashes then
		dashes = {}
		self.dashes = dashes
		for i = 1, 4 do
			dashes[i] = self.frame:CreateTexture(nil, "BORDER")
			dashes[i]:SetTexture(LINE.DASH_ART, "REPEAT", "CLAMP")
		end
	end
	if dashes.to ~= to or dashes.wide ~= wide then
		dashes.to, dashes.wide = to, wide
		Overlay.Ring(dashes, to, -wide, wide)
	end
	-- The 0.34 leaves out the last gap, so both ends of a side have a dash.
	local across, up = (self.w or 0) / LINE.DASH, (self.h or 0) / LINE.DASH
	across, up = math.max(1, math.floor(across + 0.5)) - 0.34, math.max(1, math.floor(up + 0.5)) - 0.34
	if dashes.across ~= across or dashes.up ~= up then
		dashes.across, dashes.up = across, up
		for i = 1, 2 do dashes[i]:SetTexCoord(0, across, 0, 1) end
		for i = 3, 4 do dashes[i]:SetTexCoord(0, 0, up, 0, 0, 1, up, 1) end
	end
end

-- One copy of the game's Edit Mode highlight around `to`.
function LINE.ART.Make(parent, to)
	local f = CreateFrame("Frame", nil, parent, "NineSliceCodeTemplate")
	f.shyOver = true
	f:SetAllPoints(to)
	return f
end
function LINE.ART.Set(f, kit)
	if f.kit == kit then return end
	f.kit = kit
	NineSliceUtil.ApplyLayout(f, LINE.ART.layout, kit)
end

-- Shows the game's highlight: blue, gold when picked, and brighter under the mouse. false hides it.
function Overlay:Art(on)
	local art = self.art
	if not on then
		if art and art:IsShown() then art:Hide() end
		return
	end
	local A, to = LINE.ART, self.over or self.frame
	if not art then
		art = A.Make(self.frame, to)
		self.art, art.to = art, to
	end
	if art.to ~= to then
		art.to = to
		art:SetAllPoints(to)
	end
	A.Set(art, self.state == "picked" and A.held or A.rest)
	art:SetAlpha(self.off and LINE.BACK or 1)
	art:Show()
	local lit = self.state == "hover"
	if lit and not art.lit then
		art.lit = A.Make(art, art)
		A.Set(art.lit, A.rest)
		art.lit:SetBlendMode("ADD")
		art.lit:SetAlpha(A.over)
	end
	if art.lit then art.lit:SetShown(lit) end
end

-- Whether the piece draws nothing under the outline. Under the mouse or picked, the state before that counts.
function Overlay:Empty()
	local state = self.state
	return state == "empty" or (state ~= "idle" and self.was == "empty")
end

-- Shows what the outline's state needs and hides the rest. o.drawn is what is drawn now:
--   "line"    the line on the piece's edge
--   "group"   its part of the line around a group (o.segs), which can be nothing
--   "dash"    the dashed line of an empty place
--   "art"     the game's highlight
--   false     nothing. The outline is hidden or aside, its box is picked and has Focus's frame, or in a look with the
--             game's art it is inside another piece. Also an empty place that lies on another piece (o.inside).
function Overlay:Paint()
	if not self.dressed then return end
	local state, empty = self.state, self:Empty()
	local on = not self.hidden and not self.aside
	local bare = state == "picked" and self.box ~= nil
	local game = UI.LookGameArt()
	local drawn = false
	-- A piece's line waits for Plate.Lay, which knows what it shares a line with.
	if on and not bare and (self.laid or not self.box or game) and not (self.inside and empty and state == "empty") then
		drawn = game and (not (self.inside and state == "idle") and "art") or not game and ((empty and state ~= "picked" and "dash")
			or (self.grouped and state == "idle" and "group") or "line")
	end
	local off = self.off == true
	local color = off and UI.colors.dim or UI.colors.hot
	local fill = on and not game and not bare and (state == "hover" and "hover" or (empty and not self.inside and "empty")) or false
	if self.filled ~= fill then
		self.filled = fill
		self.fill:SetShown(fill ~= false)
		if fill == "hover" then
			Theme.Paint(self.fill, Theme.Accent, LINE.HOVER_A)
		elseif fill == "empty" then
			Theme.Paint(self.fill, UI.colors.bg, LINE.EMPTY_A)
		end
	end
	local was = self.drawn
	self.drawn = drawn
	if drawn == "line" then
		self:Edge()
		if self.ink ~= color then
			self.ink = color
			for i = 1, 4 do Theme.Paint(self.lines[i], color, LINE.A) end
		end
	elseif drawn == "dash" then
		self:Dash()
		if self.dashes.ink ~= color then
			self.dashes.ink = color
			for i = 1, 4 do Theme.Tint(self.dashes[i], color, LINE.DASH_A) end
		end
	end
	if was ~= drawn then
		if was == "line" or drawn == "line" then
			for i = 1, 4 do
				self.lines[i]:SetShown(drawn == "line")
				self.darks[i]:SetShown(drawn == "line")
			end
		end
		if self.dashes then
			for i = 1, 4 do self.dashes[i]:SetShown(drawn == "dash") end
		end
	end
	self:Art(drawn == "art")
	-- Its part of a group's line stays where the group is, so it's hidden while the piece is dragged.
	if self.segs then
		Plate.Segs(self, on and not game and self.grouped and self.box ~= dragging and self.runs or 0, color, bare)
	end
end

-- state: "idle"    the piece or its example is drawn
--        "empty"   the piece has nothing to show
--        "hover", "picked"
-- off: draw the line grey. For a piece that is switched off (box.switch) or has no use now (`grey`).
function Overlay:Look(state, off)
	local was = self.state
	if state == "idle" or state == "empty" then self.was = state end
	off = off and true or false
	local vacant = self:Empty()
	if was == state and self.off == off and self.stood == vacant then return end
	self.state, self.off = state, off
	self.stood = self:Empty()
	self:Paint()
	Plate.Hold(self, state == "picked" and not self.hidden and self.box == nil and not UI.LookGameArt())
	if was ~= state then Plate.Looked(self) end
end

-- Whether the chip shows this outline's name: under the mouse, and for a game frame (no box) also while it is selected, as
-- its settings dialog has no tab on the frame.
function Plate.Chips(o)
	return o.laid and not o.hidden and not o.way and (o.state == "hover" or (o.state == "picked" and o.box == nil))
end

-- Updates the names after an outline's state changed. The mouse and a pick only change the chip and that piece's name.
-- All names are laid out again when a place becomes empty or filled.
--   Plate.theirs   the outline of the selected game frame, or false
function Plate.Looked(o)
	local state = o.state
	if o.box == nil then
		if state == "picked" then Plate.theirs = o elseif Plate.theirs == o then Plate.theirs = false end
	end
	if not o.laid or o.vacant ~= o:Empty() then
		Plate.Dirty()
		return
	end
	Plate.Shown(o, o.way ~= nil and state ~= "picked" and not o.aside and not o.under)
	local hand = o.box ~= nil and (o.box == dragging or o.box == Plate.sizing)
	local was = Plate.chipOn
	if Plate.Chips(o) and not HUD.InHand() then
		Plate.Chip(o, o.said, nil, not o.vacant)
	elseif Plate.chipOn == o and not hand then
		local theirs = Plate.theirs
		if theirs and Plate.Chips(theirs) then Plate.Chip(theirs, theirs.said, nil, true) else Plate.Chip(nil) end
	end
	if Plate.chipOn ~= was then Plate.Under() end
end

function Overlay:SetShown(on)
	on = on and true or false
	local was = self.hidden
	self.hidden = not on
	if was ~= not on then
		self:Paint()
		if not on then Plate.Hold(self, false) end
		if Plate.order[self] then Plate.Dirty() end
	end
end

-- Hides the outline and its name while the picked piece is underneath it. Focus sets and clears this.
function Overlay:Aside(on)
	on = on or nil
	if self.aside == on then return end
	self.aside = on
	self:Paint()
	Plate.Shown(self, not on and not self.hidden and self.way ~= nil and self.state ~= "picked" and not self.under)
end

-- Changes the name's text.
function Overlay:Say(text)
	if self.said == text then return end
	self.said = text
	if self.label then
		self.label:SetText(text)
		self.plate.said = text
	end
	Plate.Dirty()
end

-- Puts the outline around `region` instead of the frame it was made on. For a piece whose panel is bigger than the
-- frame Edit Mode highlights, like ShyChat's window.
function Overlay:Fit(region)
	if self.over == region then return end
	self.over = region
	self.fill:ClearAllPoints()
	self.fill:SetPoint("TOPLEFT", region, "TOPLEFT")
	self.fill:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT")
	self:Paint()
	if Plate.held == self then Plate.Hold(self, true) end
	if Plate.order[self] then Plate.Dirty() end
end

-- The glow around a picked outline that has no box, like the game's Edit Mode highlights. There is one glow for all of
-- them. A picked box has Focus's frame instead.
function Plate.Hold(o, on)
	local hold = Plate.hold
	if not on then
		if Plate.held == o and hold then
			Plate.held = false
			hold:Hide()
		end
		return
	end
	if not hold then
		hold = CreateFrame("Frame", nil, UIParent)
		Plate.hold = hold
		hold.glow = hold:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(hold.glow, Shy.MEDIA .. "Halo")
		hold.glow:SetTextureSliceMargins(LINE.GLOW_SLICE, LINE.GLOW_SLICE, LINE.GLOW_SLICE, LINE.GLOW_SLICE)
		hold.glow:SetBlendMode("ADD")
		hold.glow:SetPoint("TOPLEFT", -LINE.GLOW, LINE.GLOW)
		hold.glow:SetPoint("BOTTOMRIGHT", LINE.GLOW, -LINE.GLOW)
		Theme.Tint(hold.glow, UI.colors.hot, LINE.GLOW_A)
	end
	local to, out = o.over or o.frame, 0
	local strata, level = o.frame:GetFrameStrata(), o.frame:GetFrameLevel() + 1
	if Plate.held == o and hold.to == to and hold.out == out and hold.strata == strata and hold.level == level then return end
	Plate.held = o
	hold.to, hold.out, hold.strata, hold.level = to, out, strata, level
	hold:SetFrameStrata(strata)
	hold:SetFrameLevel(level)
	hold:ClearAllPoints()
	hold:SetPoint("TOPLEFT", to, "TOPLEFT", -out, out)
	hold:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", out, -out)
	hold:Show()
end

-- What has the glow now: its box, true for an outline without a box, or nil.
function HUD.Holds()
	local o, hold = Plate.held, Plate.hold
	if not (o and hold and hold:IsShown()) then return nil end
	return o.box or true
end

-- Where a piece's border line is, for the handles that go on it. Returns a region and how far outside its edge the
-- middle of the line is (negative: inside). For the picked piece that is Focus's frame, for others their outline in Edit Mode.
function HUD.Extent(box)
	local f = Focus.frame
	if f and Focus.box == box and f:IsShown() then return f, 0 end
	local m = box.mover
	if m and m:IsShown() then return m, -(m.overlay.wide or LINE.WIDE) / 2 end
	return Extent(box), 0
end

-- Returns the piece picked in Edit Mode, and whether it can be moved and sized (not locked). nil if its outline is
-- hidden. The bus fires "SHY_HUD_PICKED" (box, previous box) when the pick changes.
function HUD.Picked()
	local m = unlocked and selected and selected.mover
	if not (m and m:IsShown()) then return nil end
	return selected, not Held(selected)
end

-- Updates a mover's outline, name and frame level. A dragged piece looks the same as a picked one.
function Look(box)
	local m = box.mover
	if not m then return end
	local held = box == selected or dragging == box
	m.overlay.was = m.drawn and "idle" or "empty"
	local state = held and "picked" or (m.over and "hover" or (m.drawn and "idle" or "empty"))
	-- box.says is a note from a tool, shown after the name: "as wide as Chat".
	m.overlay:Say(box.says and (box.title .. "  \194\183  " .. box.says) or box.title)
	-- Under the mouse it is above its neighbors. Picked, it is above everything, so the next click there gets it
	-- first (Mover's Next).
	if m.baseLevel then
		local level = held and math.max(LINE.PICKED, (m.top or 0) + 1) or (m.baseLevel + (m.over and RAISE or 0))
		if m.level ~= level then
			m.level = level
			Focus.Stand(m, nil, level)
		end
	end
	-- A grey line for a piece that is switched off or `grey`. Its panel says why (HUD.Hint).
	local switch = box.switch
	if box.greyFn and box.greyFn() then
		m.overlay:Look(state, true)
	elseif switch then
		m.overlay:Look(state, not switch.get())
	else
		m.overlay:Look(state)
	end
	Plate.Dim(box)
	if HUD.OnLook then HUD.OnLook(box) end
end

-- Sets the opacity of a piece's outline and name. While another piece is picked or dragged they step back, except under
-- the mouse. Plate.fade is how far the outlines have faded in since Edit Mode opened (0 to 1).
Plate.fade = 1
function Plate.Dim(box)
	local m = box.mover
	local back = (selected or dragging) and box ~= selected and box ~= dragging and not m.over
	local dim = back and LINE.BACK or 1
	local a = dim * Plate.fade
	if m.dim ~= a then
		m.dim = a
		m:SetAlpha(a)
	end
	local plate = m.overlay.plate
	local faint = back and Plate.DIM or 1
	if plate and plate.dim ~= faint then
		plate.dim = faint
		plate:SetAlpha(faint)
	end
end
function Plate.Dims()
	for _, box in ipairs(boxes) do
		if box.mover then Plate.Dim(box) end
	end
end

-- The short text for a piece's panel that says why its line is grey: the box's `grey` text, or the `hint` of a switch
-- that is off. nil if it isn't grey.
function HUD.Hint(box)
	local grey = box.greyFn and box.greyFn()
	if grey then return grey end
	local switch = box.switch
	if switch and switch.hint and not switch.get() then return switch.hint end
	return nil
end

local function Select(box)
	local was = selected
	selected = box
	-- Only one thing is picked at a time. While the game's Edit Mode is open (`alongside`), picking a piece here clears
	-- the game's selection. Editor.lua does it the other way round. Not in combat, where nothing here can be moved.
	if box and was ~= box and alongside and not InCombatLockdown() then EditModeManagerFrame:ClearSelectedSystem() end
	-- A picked piece stays visible. When the pick ends, it follows its group's visibility again.
	if was ~= box then
		if unlocked then Show.Parts(was, box) end
		if was then
			was.found = nil
			Show.Follow(was)
		end
		if box then Show.Follow(box) end
		if unlocked then Samples.Look() end
	end
	if was then Look(was) end
	if box then Look(box) end
	-- From one piece to another only those two change.
	if (was == nil) ~= (box == nil) then Plate.Dims() end
	Bar.Readout()
	if was ~= box then
		-- Closes the panel or menu of the piece picked before. A pick doesn't open one.
		Focus.Shut(was)
		Focus.Pick(box)
		Measure.Lay()
		if HUD.OnSelect then HUD.OnSelect(box) end
		Shy:Fire("SHY_HUD_PICKED", box, was)
	end
end

-- How many docks `other` is away from `box`: 1 if docked to it, 2 if docked to a piece that is, and so on. nil if it
-- doesn't move with `box`.
local function Rides(other, box)
	local up, n = other, 0
	while up and n < DEPTH do
		if not DockSide(up) then return nil end
		up, n = Host(up), n + 1
		if up == box then return n end
	end
	return nil
end

-- Riders(box, out) lists every piece that moves with `box`, the nearest docks first. A drag reads it once at the start
-- (driver.riders). The lists and the sort function are reused, so it makes no garbage. Without `out`, the returned
-- list is Hand.riderTmp, which the next call overwrites.
Hand.riders, Hand.riderTmp, Hand.riderDeep = {}, {}, {}
function Hand.RiderBefore(a, b)
	local deep = Hand.riderDeep
	if deep[a] ~= deep[b] then return deep[a] < deep[b] end
	return seq.Ahead(a, b)
end
local function Riders(box, out)
	local list = out or Hand.riderTmp
	for i = #list, 1, -1 do list[i] = nil end
	local deep = Hand.riderDeep
	for k in pairs(deep) do deep[k] = nil end
	local n = 0
	for i = 1, #boxes do
		local other = boxes[i]
		local d = other ~= box and Rides(other, box)
		if d then
			n = n + 1
			list[n] = other
			deep[other] = d
		end
	end
	if n > 1 then table.sort(list, Hand.RiderBefore) end
	return list
end

-- Whether a protected piece moves with `box`. In combat that piece can't be placed, so it stays where it is when `box`
-- moves. `each(other)`, if given, is called for every such piece.
function HUD.GuardedOn(box, each)
	local any = false
	for i = 1, #boxes do
		local other = boxes[i]
		if other ~= box and not other.retired and Guarded(other) and Rides(other, box) then
			if not each then return true end
			any = true
			each(other)
		end
	end
	return any
end

-- Moving chat and the damage meter together with the action bars:
-- In many layouts these two windows are right beside the bars' housing without being docked. When the bars are dragged
-- or nudged with a key, each window one SEAM away is docked to them first, so it moves along. If the bars are dropped
-- next to a window that was further away, it is docked then. The window docks to the bars and never the other way
-- round: the bars can't be moved in combat, and neither can what they are anchored to.
Hand.WINDOWS = { "ChatFrame1", "DamageMeter" }
Hand.gathered, Hand.pairs, Hand.bodies = {}, {}, {}
Hand.bodyPool, Hand.pairPool = {}, {}

function Hand.AddBody(h, left, bottom)
	if not (h and h.root and h.frame:IsShown()) or (h.k or 1) < 1 then return end
	local list = Hand.bodies
	for i = 1, #list do
		if list[i].root == h.root then return end
	end
	local l, b, w, hh = Rect(h.frame)
	if not l then return end
	local n = #list + 1
	local rec = Hand.bodyPool[n]
	if not rec then
		rec = {}
		Hand.bodyPool[n] = rec
	end
	rec.root, rec.l, rec.b, rec.w, rec.h, rec.x, rec.y = h.root, l, b, w, hh, l - left, b - bottom
	list[n] = rec
end

-- Lists the housings that move with `box`: the one behind it and those of the bars docked to it. Each is
-- { root, l, b, w, h, x, y }, x and y measured from the box's bottom left corner. Empty unless `box` is
-- the first bar of a housing.
function Hand.Bodies(box, riders)
	local list = Hand.bodies
	for i = #list, 1, -1 do list[i] = nil end
	local groups = Shy.Housings and Shy.Housings.Groups
	local own = groups and Guarded(box) and groups.Of(box)
	local left, bottom = Rect(box)
	if not (own and own.root == box and left) then return list end
	Hand.AddBody(own, left, bottom)
	for i = 1, #riders do Hand.AddBody(groups.Of(riders[i]), left, bottom) end
	return list
end

function Hand.TellWindow(fn, other, face)
	if face and Visible(other) and not DockSide(other) and not Busy(other) and not Guarded(other) then
		local l, b, w, h = Rect(face)
		if l then fn(other, l, b, w, h) end
	end
end

-- Calls fn(window, l, b, w, h) for each undocked window that may dock to the bars, with the rect of its border: chat
-- and the damage meter. `all` adds Shy's windows, like the quests, but only those the player has moved. The others are
-- placed by the layout.
function Hand.EachWindow(fn, all)
	for i = 1, #Hand.WINDOWS do
		local frame = rawget(_G, Hand.WINDOWS[i])
		local other = frame and HUD.Adopted(frame)
		if other then Hand.TellWindow(fn, other, HUD.HousingOf(frame)) end
	end
	if not (all and Shy.Housings) then return end
	for i = 1, #boxes do
		local other = boxes[i]
		if not rawget(other, "foreign") and not other.still and not other.carried
			and Shy.Housings.Windowed(other) and HUD.IsPlaced(other) then
			Hand.TellWindow(fn, other, Face(other))
		end
	end
end

-- Whether two pieces beside each other share at least half of the shorter one's height.
function Hand.Beside(b, h, ob, oh)
	return math.min(b + h, ob + oh) - math.max(b, ob) >= math.min(h, oh) / 2
end

-- Docks a window to `root` without moving it. Its offset is saved from the top or bottom of the housing, whichever is
-- nearer.
function Hand.Hang(other, root, side, b, h, rb, rh)
	local high = b + h / 2 > rb + rh / 2
	Dock(other, side, root, { high and "TOP" or "BOTTOM", high and (b + h) - (rb + rh) or b - rb }, nil, true)
end

function Hand.GatherOne(other, l, b, w, h)
	local bodies = Hand.bodies
	for i = 1, #bodies do
		local body = bodies[i]
		local left = math.abs(body.l - (l + w) - SEAM) < Hand.FLUSH
		if (left or math.abs(l - (body.l + body.w) - SEAM) < Hand.FLUSH) and Hand.Beside(b, h, body.b, body.h)
			and CanDock(other, body.root) then
			local saved = Saved(other)
			Hand.gathered[other] = { saved = saved and Shy.CopyTable(saved) or false, placed = HUD.IsPlaced(other) }
			Hand.Hang(other, body.root, left and "LEFT" or "RIGHT", b, h, body.b, body.h)
			Hand.gatherAny = true
			return
		end
	end
end

-- Docks the windows that are one SEAM away from the housings of `box`. Returns whether there were any. Hand.gathered
-- keeps what they had before, for Hand.Scatter.
function Hand.Gather(box)
	local bodies = Hand.Bodies(box, Riders(box, Hand.riderTmp))
	if #bodies == 0 then return false end
	Hand.gatherAny = false
	Hand.EachWindow(Hand.GatherOne)
	return Hand.gatherAny
end
Hand.FLUSH = 1.5   -- how far a gap may differ from SEAM, because edges are rounded to whole pixels

-- After the bars are dropped: undoes Hand.Gather for a window if the bars are back where they were (`stays`), or if
-- both the bars and the window are at home. The layout places it again then.
function Hand.Scatter(box, stays)
	local home = not HUD.IsPlaced(box) and not DockSide(box)
	for other, was in pairs(Hand.gathered) do
		Hand.gathered[other] = nil
		if (stays or (home and not was.placed)) and not Busy(other) then
			core.db.hud[other.id] = was.saved or nil
			HUD.Apply(other)
			Told.Moved(other)
		end
	end
end

function Hand.ApartOne(other, l, b, w, h)
	if not CanDock(other, Hand.apartBox) then return end
	local list = Hand.pairs
	local n = #list + 1
	local rec = Hand.pairPool[n]
	if not rec then
		rec = {}
		Hand.pairPool[n] = rec
	end
	rec.box, rec.l, rec.b, rec.w, rec.h = other, l, b, w, h
	list[n] = rec
end

-- Lists the windows the bars could be brought to in this drag, with their rects, for Hand.Pair.
function Hand.Apart(box)
	local list = Hand.pairs
	for i = #list, 1, -1 do list[i] = nil end
	if #Hand.Bodies(box, driver.riders) == 0 then return end
	Hand.apartBox = box
	Hand.EachWindow(Hand.ApartOne, true)
	Hand.apartBox = nil
end

-- Places the pieces that move with the dragged box (driver.riders) and fires SHY_HUD_CARRIED for each, so it can lay
-- itself out for its new spot. The riders are anchored to the box, so the engine already moves them. They only need
-- placing when their side may change, which happens near a screen edge. Away from the edges it is done once
-- (Hand.sat) and only the event fires. The box and the turn come in through Hand.seating and Hand.seatTurning, so the
-- function can be passed to HUD.Glide without a closure.
function Hand.SeatRiders()
	local riders = driver.riders
	if not riders then return end
	local box, turning = Hand.seating, Hand.seatTurning
	local roomy = not turning and Hand.Roomy(box)
	local seated = roomy and Hand.sat
	local all = true
	for _, rider in ipairs(riders) do
		if Visible(rider) and not Busy(rider) then
			if turning or not (HUD.Sliding and HUD.Sliding(rider)) then
				if not seated then
					local side = not rider.foreign and DockSide(rider)
					if side then ApplyDocked(rider, side) else HUD.Apply(rider) end
				end
				Shy:Fire("SHY_HUD_CARRIED", rider, box)
			else
				all = false
			end
		end
	end
	Hand.sat = roomy and all
end

-- Whether the dragged box is far enough from the screen's edges for its riders to fit on every side. Hand.Reaches
-- sets reachX and reachY when the drag starts: the furthest the riders stick out past the box.
function Hand.Roomy(box)
	-- The box's current size, because some grow during a drag (the deck's column).
	local l, b, w, h = Hand.rideL, Hand.rideB, Hand.rideW, Hand.rideH
	if not (l and w) then return false end
	local x, y = Hand.reachX, Hand.reachY
	return l - x >= 0 and b - y >= 0 and l + w + x <= Hand.sw and b + h + y <= Hand.sh
end
function Hand.Reaches(box, riders)
	local x, y = 0, 0
	local l, b, w, h = Rect(box)
	for _, rider in ipairs(riders) do
		local rl, rb, rw, rh = Rect(Face(rider))
		if l and rl then
			x = math.max(x, l - rl, rl + rw - l - w)
			y = math.max(y, b - rb, rb + rh - b - h)
		end
	end
	Hand.reachX, Hand.reachY, Hand.sat = x, y, false
end

-- Runs on each step of a drag. Once the box has moved a unit or more, fires SHY_HUD_DRAGGING and places its riders.
local function Ride(box, left, bottom, width, height)
	if not left then left, bottom, width, height = Rect(box) end
	if not left then return end
	if driver.rodeX and math.abs(driver.rodeX - left) < 1 and math.abs(driver.rodeY - bottom) < 1 then return end
	driver.rodeX, driver.rodeY = left, bottom
	Hand.rideL, Hand.rideB, Hand.rideW, Hand.rideH = left, bottom, width, height
	Shy:Fire("SHY_HUD_DRAGGING", box)
	-- When the box is pushed home past its skirt, or pulled off again, the skirt turns to the other side and glides
	-- there. A rider that is still gliding is skipped until it is done.
	local turn = Hand.pushed or (box.docking and box.docking.snug and box.docking[1]) or false
	local turning = turn ~= driver.turned
	driver.turned = turn
	Hand.seating, Hand.seatTurning = box, turning
	if turning and HUD.Glide then
		Hand.turning = true
		HUD.Glide(Hand.SeatRiders)
		Hand.turning = false
	else
		Hand.SeatRiders()
	end
	Hand.seating = nil
end
-- Whether the dragged piece's riders are changing sides right now. Glide.lua lets them glide only then.
function HUD.Turning() return Hand.turning == true end

-- Whether `box` moves with the dragged box, docked to it directly or through other pieces.
function HUD.Riding(box)
	local riders = dragging and driver.riders
	if not riders then return false end
	for i = 1, #riders do
		if riders[i] == box then return true end
	end
	return false
end

-- The total height of the pieces docked under `box`, gaps included, in UIParent units. A window that grows down stops
-- that far above the screen's bottom, like the quests with the menu under them.
function HUD.Below(box)
	local tall = 0
	for _, other in ipairs(Riders(box, Hand.riderTmp)) do
		local up, under = other, true
		while up and up ~= box do
			if up.dockedOn ~= "BOTTOM" or not Visible(up) then
				under = false
				break
			end
			up = Host(up)
		end
		local h = under and other:GetHeight()
		if h and not issecretvalue(h) then tall = tall + h * Scaled(other) + SEAM end
	end
	return tall
end

-- Clears the `wasDragged` mark (HUD.WasDragged) one frame after a drag. The mark keeps the mouse release that ended the
-- drag from counting as a click.
local function Unmark()
	local box = driver.marked
	driver.marked, driver.unmarking = nil, nil
	if box then
		box.wasDragged = false
		Lead(box).wasDragged = false
	end
end

-- Places the dropped piece. StopDrag sets Hand.dropBox and Hand.dropTried and passes this to HUD.Glide, so no closure
-- is made per drop.
function Hand.SettleDrop()
	local box, tried = Hand.dropBox, Hand.dropTried
	local applied = false
	if box.stays and not Busy(box) then
		HUD.Apply(box)
		applied = true
	elseif box.docking and not Busy(box) then
		if seq.First(box) then
			Hand.Rank(box, box.docking[2], box.docking[1], box.docking.ins or false)
			Hand.Order()
		end
		local along = box.docking[4]
		Dock(box, box.docking[1], box.docking[2], along and { along[1], along[2] }, box.docking.snug, true,
			box.docking.kind or nil)
		Joined.Flash(box)
		applied = true
	elseif box.homing and not Busy(box) then
		GoHome(box)
		local pushed = box.edgePushed
		if pushed or (Saved(box) and Saved(box).snug) then Keep(box).snug = pushed end
		applied = true
	else
		local saved = Saved(box)
		if box.dock or (saved and saved.dockTo) then Loosen(box) end
		if saved and seq.First(box) then saved.order = nil end
		Remember(box)
		if box.hang or DockSide(box) then applied = true end
		local pushed = box.edgePushed
		if pushed or (Saved(box) and Saved(box).snug) then Keep(box).snug = pushed end
	end
	local mate = box.rejoin
	box.rejoin = nil
	if mate and not Busy(mate) then
		local pair = Hand.pair
		if pair.mate == mate then
			pair.mate = false
			Dock(mate, pair.side, pair.root, { pair.level, pair.off }, nil, true)
		else
			Dock(mate, mate.dock.side or "LEFT", box)
		end
		Joined.Flash(mate)
	end
	Hand.Scatter(box, box.stays == true)
	box.leftSeat, box.leftHome, box.wasSeated, box.stays = nil, nil, nil, nil
	if not applied then Follow(box) end
	if not box.window then
		for i = 1, #boxes do
			local other = boxes[i]
			if other.leader and Lead(other) == box then HUD.Apply(other) end
		end
	end
	if tried and not tried.retired then Follow(tried) end
end

-- Ends the press or the drag, and drops the piece. Called through StopDrag only.
function Hand.End()
	carry.ui = nil
	if driver.marked and not driver.unmarking then
		driver.unmarking = true
		C_Timer.After(0, Unmark)
	end
	if pending then
		pending = nil
		driver:SetScript("OnUpdate", nil)
		driver:UnregisterEvent("GLOBAL_MOUSE_UP")
	end
	if Own.box then
		Own.Stop()
		return
	end
	if not dragging then
		driver:SetScript("OnUpdate", nil)
		driver:UnregisterEvent("GLOBAL_MOUSE_UP")
		return
	end
	local box = dragging
	local kept = keeps
	local cancel = Hand.cancel
	Hand.cancel = false
	local tried = seq.tried == box and Hand.tHost or nil
	Hand.Unseat(box, true)
	Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind = false, false, false, false
	dragging = nil
	keeps = false
	driver.riders, driver.rodeX, driver.rodeY = nil, nil, nil
	box.landAt, box.leansOn, box.leansLevel = nil, nil, nil
	driver:SetScript("OnUpdate", nil)
	driver:UnregisterEvent("GLOBAL_MOUSE_UP")
	if Hand.keyed then
		Hand.keyed = false
		if not unlocked then HUD.keys:Hide() end
	end
	Hand.at = nil
	if not box.foreign then
		box:StopMovingOrSizing()
		box:SetUserPlaced(false)
		if not cancel and (driver.cx == nil or kept == true) and (not box.docking or HUD.Free()) then Place(box, Snap(box, Rect(box))) end
	elseif kept == true and not cancel then
		local l, b, w, h = Rect(box)
		if l then Place(box, Snap(box, l, b, w, h)) end
	end
	if cancel then box.docking, box.homing, box.rejoin, box.stays = nil, nil, nil, true end
	driver.pinned = false
	box.edgePushed = not cancel and Hand.box == box and Hand.EDGE_TURN[Hand.pushed] and Hand.pushed or nil
	Hand.Drop()
	box.lifted = nil
	if not cancel then Hand.Landed(box) end
	if Shy.Layers then Shy.Layers.Land(box) end
	Hand.dropBox, Hand.dropTried = box, tried
	-- A window with nothing docked moves nothing else when it is dropped, so it skips HUD.Glide, which reads the rects
	-- of the whole screen.
	local plainWindow = box.window and not box.stays and not box.docking and not box.homing and not box.rejoin
		and not tried and not next(Hand.gathered) and not box.hang and not seq.First(box) and not DockSide(box)
		and not Hand.HasDocked(box)
	if plainWindow then
		Hand.SettleDrop()
	else
		Hand.Glide(Hand.SettleDrop)
	end
	Hand.dropBox, Hand.dropTried = nil, nil
	if box.mover then Look(box) end
	Unseat()
	Show.Home(nil)
	if Shy.Grid then
		Shy.Grid.Hide("drag")
		Shy.Grid.See(box.foreign or box, false)
	end
	if unlocked then Plate.Dirty() end
	if unlocked and selected and Focus.wanted and HUD.OnOpen then HUD.OnOpen(selected) end
	if Edge.due then Edge.Sweep() end
	Hand.Fresh()
end

-- Ends a drag even if Hand.End errors. The error goes to the error handler, and the drag's state is cleared here, so
-- the piece doesn't keep following the mouse.
function Hand.Told(err) geterrorhandler()(err) end
local function StopDrag()
	local box = dragging
	if xpcall(Hand.End, Hand.Told) then return end
	if dragging == box then dragging = nil end
	keeps, pending = false, nil
	driver.riders, driver.rodeX, driver.rodeY, driver.pinned = nil, nil, nil, false
	driver:SetScript("OnUpdate", nil)
	driver:UnregisterEvent("GLOBAL_MOUSE_UP")
	if box and not box.foreign and not Busy(box) then box:StopMovingOrSizing() end
	if box then box.lifted, box.landAt = nil, nil end
	Show.Home(nil)
end
StopDrag = Shy.Clocked("hud: a piece let go", StopDrag)

-- Ends the drag if the left button is up. Returns true if it did. Every drag handler asks this each frame, because both
-- OnMouseUp and GLOBAL_MOUSE_UP can get lost (button released outside the game window or behind a loading screen).
function Hand.LetGo()
	if IsMouseButtonDown("LeftButton") then return false end
	StopDrag()
	return true
end

-- Drops the dragged piece when combat starts, if it or one of its riders is protected. Once combat locks it, it
-- couldn't be dropped and would follow the mouse until a reload. It checks IsProtected and not InCombatLockdown,
-- because the lockdown starts only after the event that says combat began.
function Hand.Fight()
	local box = dragging
	if not box then return end
	local guarded = box.secure or (box.foreign or box):IsProtected()
	for _, rider in ipairs(driver.riders or {}) do
		guarded = guarded or rider.secure or (rider.foreign or rider):IsProtected()
	end
	if guarded then StopDrag() end
end

-- The OnUpdate while one of Shy's boxes is dragged. The game moves the box (StartMoving) until Snap has a place for it.
-- Then the box is `pinned`: the engine lets go and Place puts it there, until it is pulled away again.
local Guides = Shy.Clocked("hud: guides for a box in hand", function(self, elapsed)
	local box = dragging
	if not box then
		self:SetScript("OnUpdate", nil)
		return
	end
	if Hand.LetGo() then return end
	local x, y = GetCursorPosition()
	local shift = HUD.Free()
	Hand.Pace(x, y, elapsed, shift)
	if x == self.cx and y == self.cy and shift == self.shift and not Hand.again then return end
	self.cx, self.cy, self.shift, Hand.again = x, y, shift, false
	if Shy.Grid and Shy.Grid.Cursor then Shy.Grid.Cursor(x, y) end
	-- With Shift held it may go off the screen.
	local loose = IsShiftKeyDown()
	if loose ~= self.loose then
		self.loose = loose
		Hand.Shift(box, loose)
	end
	if Hand.loose then Hand.Rides(box) end
	Hand.at = nil
	-- Pinned: where the mouse would have it. Otherwise the engine's rect, which may be held inside the screen.
	local left, bottom, width, height
	if self.pinned then
		local ui = self.ui or UIParent:GetEffectiveScale()
		left, bottom, width, height = x / ui - self.grabX, y / ui - self.grabY, Hand.w, Hand.h
	else
		left, bottom, width, height = Rect(box)
	end
	-- Rail keeps it on a seat or line while the mouse moves mostly along it.
	local l, b = Hand.Rail(box, x, y, Snap(box, left, bottom, width, height))
	-- Before the piece is placed, so a preview ends before the piece leaves that seat.
	Hand.Intent(box)
	local standL, standB = left, bottom
	if l and (math.abs(l - left) > 0.01 or math.abs(b - bottom) > 0.01) then
		if not self.pinned then
			self.pinned = true
			box:StopMovingOrSizing()
		end
		if l ~= self.atL or b ~= self.atB then
			self.atL, self.atB = l, b
			Place(box, l, b)
		end
		standL, standB = l, b
	elseif self.pinned and l then
		self.pinned, self.atL, self.atB = false, nil, nil
		Place(box, l, b)
		box:StartMoving()
		standL, standB = l, b
	end
	-- Code that asks for its rect during this step gets this one, without asking the engine (Hand.at).
	if standL and next(Hand.rides) then Hand.sl, Hand.sb, Hand.at = standL, standB, true end
	local at = box.landKept or {}
	box.landKept = at
	at[1], at[2] = l, b
	box.landAt = l and at or nil
	HUD.DragTurn(box)   -- opens a folding window above its header once there is no room below
	Ride(box, standL, standB, width, height)
	-- Fires when what it would be against changes, for pieces whose layout depends on it.
	local side, level = HUD.Against(box)
	if side ~= box.leansOn or level ~= box.leansLevel then
		box.leansOn, box.leansLevel = side, level
		Shy:Fire("SHY_HUD_AGAINST", box, side, level)
	end
	if box.partOf then Show.Home(box) end
	if unlocked then Plate.Hand() end
	-- Before the next step the engine may have moved it.
	Hand.at = nil
end)

-- Starts a drag. cx, cy: where the press began, in screen pixels. The piece starts from there, so it doesn't lag the
-- mouse by the distance a press travels before it counts as a drag.
-- The engine moves Shy's boxes (StartMoving, see Guides), because re-anchoring a frame every frame is said to draw its
-- text one frame behind its art on this client. Adopted frames aren't movable, so they are re-anchored.
local function StartDrag(box, cx, cy)
	box = Lead(box)
	if dragging or (box.still and not Show.Inside(box)) or box.carried or Busy(box) or (Held(box) and not keeps) or not Rect(box) then return end
	dragging = box
	Hand.Fresh()
	-- If it was still gliding, the glide ends and jumps to its target. sx, sy is that jump, taken off the press point so
	-- the mouse keeps holding the spot it pressed.
	local sx, sy
	if HUD.GlideStop then sx, sy = HUD.GlideStop(box) end
	if sx then
		if not cx then cx, cy = GetCursorPosition() end
		local ui = UIParent:GetEffectiveScale()
		cx, cy = cx - sx * ui, cy - sy * ui
	end
	-- Remembers where the drag began: { side, host } if it was docked.
	if DockSide(box) and box.dockedOn then
		local seatBuf = box.leftSeatBuf or {}
		box.leftSeatBuf = seatBuf
		seatBuf[1], seatBuf[2] = box.dockedOn, box.dockedBy or Host(box)
		box.leftSeat = seatBuf
	else
		box.leftSeat = nil
	end
	box.wasSeated = box.leftSeat ~= nil   -- once pulled off, the name tab says it is free
	Hand.oHost = box.leftSeat and box.leftSeat[2] or false
	Hand.oSide = box.leftSeat and box.leftSeat[1] or false
	-- Read before Lift may change its width: the size its old seat opens with (Hand.Intent).
	Hand.wl, Hand.wb, Hand.ww, Hand.wh = Rect(box)
	Hand.wHost, Hand.wSide, Hand.wIns, Hand.wKind, Hand.cancel = false, false, false, false, false
	-- Lift gives a piece that was as wide as its host its normal width back. This and closing the gap it left come first,
	-- because the drag measures the pieces after them.
	seq.Lift(box, cx)
	if box.leftSeat then Hand.Glide(Hand.Close) end
	-- Escape puts it back where it was. The key frame can't be shown in combat.
	if not HUD.keys:IsShown() and not InCombatLockdown() then
		Hand.keyed = true
		HUD.keys:Show()
	end
	-- Dropped within a SEAM of leftAt, it stays docked as it was.
	box.stays = nil
	if box.leftSeat then
		local at = box.leftAt or {}
		at[1], at[2] = Rect(box)
		box.leftAt = at
	end
	box.leftHome = not box.leftSeat and not HUD.IsPlaced(box) or nil
	Hand.Gather(box)
	driver.riders, driver.loose = Riders(box, Hand.riders), nil
	Hand.Reaches(box, driver.riders)
	-- Read before the first step, which may already snap it.
	driver.rodeX, driver.rodeY = Rect(box)
	HUD.Hush()
	Shy:Fire("SHY_HUD_MOVING", box)
	-- A listener may have ended the drag.
	if dragging ~= box then return end
	Look(box)
	Plate.Dirty()
	-- Anchors the pieces it leads to it, so the engine moves them together. This has to happen before it moves, or they
	-- would be off by what the mouse has moved since the press.
	local bl, bb = Rect(box)
	for _, other in ipairs(boxes) do
		local ol, ob = Rect(other)
		if other.leader and Lead(other) == box and not Focus.Within(other, box) and bl and ol then
			local s = Scaled(other)
			HUD.Attach(other, box, "BOTTOMLEFT", "BOTTOMLEFT", (ol - bl) / s, (ob - bb) / s)
		end
	end
	-- The rects of everything it can line up with or dock to, read once for the whole drag.
	Hand.Take(box, true)
	Hand.Apart(box)
	driver.turned = Hand.pushed or false   -- Ride turns its skirt over when this changes
	-- Raises it and its riders above every other piece, but below open windows.
	if Shy.Layers then Shy.Layers.Carry(box, driver.riders) end
	if not box.foreign then Hand.Rides(box) end
	-- Ends the glides of its riders, which now move with it.
	if HUD.GlideTaken then HUD.GlideTaken() end
	if box.foreign then
		if not cx then cx, cy = GetCursorPosition() end
		local ui = UIParent:GetEffectiveScale()
		local left, bottom = Rect(box)
		if not left then
			dragging = nil
			if Shy.Layers then Shy.Layers.Land(box) end
			if Shy.Grid then
				Shy.Grid.Hide("drag")
				Shy.Grid.See(box.foreign, false)
			end
			-- SHY_HUD_MOVING has fired already, so SHY_HUD_MOVED has to follow.
			Look(box)
			Told.Forget(box)
			Told.Moved(box)
			return
		end
		local off = box.dragOffset or {}
		box.dragOffset = off
		off[1], off[2] = cx / ui - left, cy / ui - bottom
		driver.cx, driver.cy, driver.shift, driver.atL, driver.atB = nil, nil, nil, nil, nil
		driver:SetScript("OnUpdate", function(self, elapsed)
			if dragging ~= box then
				self:SetScript("OnUpdate", nil)
				return
			end
			if Hand.LetGo() then return end
			local x, y = GetCursorPosition()
			local free = HUD.Free()
			Hand.Pace(x, y, elapsed, free)
			if x == driver.cx and y == driver.cy and free == driver.shift and not Hand.again then return end
			driver.cx, driver.cy, driver.shift, Hand.again = x, y, free, false
			if Shy.Grid and Shy.Grid.Cursor then Shy.Grid.Cursor(x, y) end
			local loose = IsShiftKeyDown()
			if loose ~= driver.loose then
				driver.loose = loose
				Hand.Shift(box, loose)
			end
			local w, h = Hand.w, Hand.h
			if not w then return end
			local l, b = Hand.Rail(box, x, y, Snap(box, x / ui - box.dragOffset[1], y / ui - box.dragOffset[2], w, h))
			Hand.Intent(box)
			if l ~= driver.atL or b ~= driver.atB then
				driver.atL, driver.atB = l, b
				Place(box, l, b)
			end
			HUD.DragTurn(box)
			Ride(box, l, b, w, h)
			if box.partOf then Show.Home(box) end
			if unlocked then Plate.Hand() end
		end)
	else
		-- A docked box is anchored to its host, so it is anchored to the screen for the drag. StartMoving starts from where
		-- the mouse is now, so the box first moves by what the mouse travelled since the press.
		local x, y = GetCursorPosition()
		local ui = UIParent:GetEffectiveScale()
		driver.ui = ui
		cx, cy = cx or x, cy or y
		local dx, dy = (x - cx) / ui, (y - cy) / ui
		driver.grabX, driver.grabY = bl and cx / ui - bl or 0, bl and cy / ui - bb or 0
		if bl and (box.dockedOn or dx ~= 0 or dy ~= 0) then
			box.applying = true
			box:ClearAllPoints()
			box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", (bl + dx) / Scaled(box), (bb + dy) / Scaled(box))
			box.applying = false
		end
		box:StartMoving()
		driver.cx, driver.cy, driver.shift, driver.pinned, driver.atL, driver.atB = nil, nil, nil, false, nil, nil
		driver:SetScript("OnUpdate", Guides)
	end
	if box.partOf then Show.Home(box) end
	-- In this client a dragged frame sometimes gets no OnMouseUp, so GLOBAL_MOUSE_UP ends the drag too.
	driver:RegisterEvent("GLOBAL_MOUSE_UP")
	if Shy.Grid then
		Shy.Grid.Show("drag")
		Shy.Grid.See(box.foreign or box, true)
	end
end
StartDrag = Shy.Clocked("hud: a piece taken in hand", StartDrag)
driver:SetScript("OnEvent", StopDrag)

local strays = {}   -- game window -> its proxy; strays.held: the one being dragged

-- For a game window that an addon drags itself. Returns the left and bottom it should be placed at to line up like a
-- dragged piece, or nil. Call it on every step, then HUD.Unguide when the drag ends. It lines up but never docks.
function HUD.Guide(frame)
	local box = strays[frame]
	if not box then
		-- A proxy, so nothing is written to the game's window. Each method's forwarder is kept, because this runs every
		-- frame of a drag.
		box = setmetatable({ foreign = frame, home = {}, nodock = true }, { __index = function(proxy, key)
			local value = frame[key]
			if type(value) ~= "function" then return value end
			local forward = function(_, ...) return frame[key](frame, ...) end
			rawset(proxy, key, forward)
			return forward
		end })
		strays[frame] = box
	end
	local left, bottom = Snap(box, Rect(box))
	if Shy.Grid then
		if strays.held ~= frame then
			if strays.held then Shy.Grid.See(strays.held, false) end
			strays.held = frame
			Shy.Grid.Show("drag")
			Shy.Grid.See(frame, true)
		elseif Shy.Grid.Cursor then
			Shy.Grid.Cursor()
		end
	end
	if not left then return nil end
	local s = Scaled(box)
	return left / s, bottom / s
end

function HUD.Unguide()
	Unseat()
	if Shy.Grid and strays.held then
		Shy.Grid.See(strays.held, false)
		strays.held = nil
		if not dragging then Shy.Grid.Hide("drag") end
	end
end

-- Whether `other` lines up with the edge of `box` that a resize keeps still, so its sides on that axis don't move and
-- `box` can be sized to them. For example, the quests under the map. That is so for a piece docked to `box`, or one at
-- its home beside it. holds: the corner that stays in place (HUD.Hold). Returns "x" for a piece above or below `box`,
-- "y" for one beside it, else nil.
local function Level(other, box, holds)
	if not holds or other == box or other.still or other.carried or other.leader or other.window then return nil end
	if other.dockedBy == box and other.dockedLevel and DockSide(other) then
		if not holds:find(other.dockedLevel, 1, true) then return nil end
		return UPRIGHT[other.dockedOn] and "y" or "x"
	end
	if not box.host or (HUD.IsPlaced(other) and not DockSide(other)) then return nil end
	local hl, hb, hw, hh = Rect(HostFace(box))
	local ol, ob, ow, oh = Rect(Face(other))
	if not (hl and ol) then return nil end
	local flush = 1
	if ob + oh <= hb + flush or ob >= hb + hh - flush then
		if holds:find("RIGHT", 1, true) and math.abs(ol + ow - (hl + hw)) < flush then return "x" end
		if holds:find("LEFT", 1, true) and math.abs(ol - hl) < flush then return "x" end
	elseif ol + ow <= hl + flush or ol >= hl + hw - flush then
		if holds:find("TOP", 1, true) and math.abs(ob + oh - (hb + hh)) < flush then return "y" end
		if holds:find("BOTTOM", 1, true) and math.abs(ob - hb) < flush then return "y" end
	end
	return nil
end

-- HUD.EdgeLines' records. EdgeRecycle empties a list into the pool, EdgeAdd and EdgeMeet take a table from it or make
-- a new one.
function Hand.EdgeRecycle(pool, list)
	local lines, meets = pool.lines, pool.meets
	local ln, mn = pool.lineN, pool.meetN
	for i = #list, 1, -1 do
		local rec = list[i]
		list[i] = nil
		local m = rec[5]
		if m then
			rec[5] = nil
			mn = mn + 1
			meets[mn] = m
		end
		ln = ln + 1
		lines[ln] = rec
	end
	pool.lineN, pool.meetN = ln, mn
end

function Hand.EdgeAdd(pool, list, a, b, c, d, e, f)
	local rec
	if pool then
		local ln = pool.lineN
		if ln > 0 then
			rec = pool.lines[ln]
			pool.lines[ln] = nil
			pool.lineN = ln - 1
		else
			rec = { false, false, false, false, false, false }
		end
		rec[1], rec[2], rec[3], rec[4], rec[5], rec[6] = a, b, c, d, e, f
	else
		rec = { a, b, c, d, e, f }
	end
	list[#list + 1] = rec
end

function Hand.EdgeMeet(pool, side, ol, ob, ow, oh)
	if not pool then return { side, ol, ob, ow, oh } end
	local mn = pool.meetN
	local m
	if mn > 0 then
		m = pool.meets[mn]
		pool.meets[mn] = nil
		pool.meetN = mn - 1
	else
		m = {}
	end
	m[1], m[2], m[3], m[4], m[5] = side, ol, ob, ow, oh
	return m
end

-- The lines the edges of `box` snap to while it is resized: the screen's edges and middle, and the edges of the other
-- pieces, both flush and one SEAM away. Read once when the resize starts. In UIParent units:
--   { x = { line, ... }, y = { line, ... } }
--   line = { at, guide, soft, strong, meets, side }
--     at      where the edge goes
--     guide   where the guide is drawn
--     soft    true for the screen's middle, which is not an edge
--     strong  true or a reach in units: a line HUD.EdgeSnap prefers
--     meets   { side, l, b, w, h }: the other piece's border that the edge would touch
--     side    the only edge of `box` this line is for
-- holds   the corner that stays in place. Pieces docked to `box` move with it, so only those Level finds give lines.
-- sized   the box is resized where it is. A line one SEAM away is then only given for pieces beside it (for x) or above
--         and below it (for y).
-- out     a table to reuse. It is returned and overwritten by the next call with it. Without it the tables are new.
function HUD.EdgeLines(box, holds, sized, out)
	local xs, ys
	if out then
		if not out.x then out.x, out.y, out.lines, out.meets, out.lineN, out.meetN = {}, {}, {}, {}, 0, 0 end
		xs, ys = out.x, out.y
		Hand.EdgeRecycle(out, xs)
		Hand.EdgeRecycle(out, ys)
	else
		xs, ys = {}, {}
	end
	local Add, Meet = Hand.EdgeAdd, Hand.EdgeMeet
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local bl, bb, bw, bh
	if sized then bl, bb, bw, bh = Rect(Face(box)) end
	Add(out, xs, SEAM, SEAM)
	Add(out, xs, sw - SEAM, sw - SEAM)
	Add(out, xs, sw / 2, sw / 2, true)
	Add(out, ys, SEAM, SEAM)
	Add(out, ys, sh - SEAM, sh - SEAM)
	Add(out, ys, sh / 2, sh / 2, true)
	for _, other in ipairs(boxes) do
		local level = Level(other, box, holds)
		if level and Visible(other) then
			local ol, ob, ow, oh = Rect(Face(other))
			if ol and level == "x" then
				Add(out, xs, ol, ol)
				Add(out, xs, ol + ow, ol + ow)
			elseif ol then
				Add(out, ys, ob, ob)
				Add(out, ys, ob + oh, ob + oh)
			end
		end
		if other ~= box and not other.still and not other.carried and not other.leader and (box.window or not other.window)
			and Visible(other)
			and not (box.host and not DockSide(box) and not HUD.IsPlaced(other)) and not Rides(other, box) then
			local seen = Hand.Seen(other, box)
			local ol, ob, ow, oh
			if seen then ol, ob, ow, oh = Rect(seen) end
			if ol then
				local right, top = ol + ow, ob + oh
				local over = bl ~= nil and ol < bl + bw and right > bl
				local beside = bl ~= nil and ob < bb + bh and top > bb
				local nearX = bl ~= nil and math.max(ol - bl - bw, bl - right) < SEAM + FEEL.windowIn
				local nearY = bl ~= nil and math.max(ob - bb - bh, bb - top) < SEAM + FEEL.windowIn
				local facesX = not (box.window and bl) or beside or nearY
				local facesY = not (box.window and bl) or over or nearX
				if facesX then
					Add(out, xs, ol, ol, false, nil, nil, beside and "LEFT" or nil)
					Add(out, xs, right, right, false, nil, nil, beside and "RIGHT" or nil)
				end
				if facesY then
					Add(out, ys, ob, ob, false, nil, nil, over and "BOTTOM" or nil)
					Add(out, ys, top, top, false, nil, nil, over and "TOP" or nil)
				end
				local meets = bl ~= nil
				local pull = meets and (box.window and FEEL.windowIn or true)
				if not bl or (ob < bb + bh and top > bb) then
					Add(out, xs, ol - SEAM, ol, false, pull, meets and Meet(out, "LEFT", ol, ob, ow, oh) or nil, meets and "RIGHT" or nil)
					Add(out, xs, right + SEAM, right, false, pull, meets and Meet(out, "RIGHT", ol, ob, ow, oh) or nil, meets and "LEFT" or nil)
				end
				if not bl or (ol < bl + bw and right > bl) then
					Add(out, ys, ob - SEAM, ob, false, pull, meets and Meet(out, "BOTTOM", ol, ob, ow, oh) or nil, meets and "TOP" or nil)
					Add(out, ys, top + SEAM, top, false, pull, meets and Meet(out, "TOP", ol, ob, ow, oh) or nil, meets and "BOTTOM" or nil)
				end
				if bl and not box.window then
					local like = Hand.Like(bw, bh, ow, oh)
					local on = DockSide(box) and Host(box)
					local block = on and on ~= other and Hand.Block(on, box)
					if like or (on and (on == other or (block and Hand.Leads(block, other)))) then
						Add(out, ys, ob, ob, false, true, nil, "BOTTOM")
						Add(out, ys, top, top, false, true, nil, "TOP")
						Add(out, xs, ol, ol, false, true, nil, "LEFT")
						Add(out, xs, right, right, false, true, nil, "RIGHT")
					end
					if like then
						local by = FEEL.rejoinSlow
						local t, b, r, l = bb + oh, bb + bh - oh, bl + ow, bl + bw - ow
						Add(out, ys, t, t, false, by, nil, "TOP")
						Add(out, ys, b, b, false, by, nil, "BOTTOM")
						Add(out, xs, r, r, false, by, nil, "RIGHT")
						Add(out, xs, l, l, false, by, nil, "LEFT")
						l, r = sw - right, sw - ol
						Add(out, xs, l, l, false, true, nil, "LEFT")
						Add(out, xs, r, r, false, true, nil, "RIGHT")
					end
				end
			end
		end
	end
	return out or { x = xs, y = ys }
end

-- Finds the line an edge at `v` snaps to. lines: the x or y list of HUD.EdgeLines.
--   firm    skip soft lines (the screen's middle)
--   held    where the edge was a step ago. That line reaches further and wins against one that is slightly nearer, so
--           the edge doesn't flicker between two.
--   left    where the edge was when the resize began. A line there only reaches one SEAM, so a small change works at
--           once. With the edge back there, lines further than a SEAM are ignored, so the piece gets its old size.
--   side    which edge of the box moves
-- Returns where the edge goes, its guide and the border it touches (`meets`), or nil if no line is in reach.
-- The reach depends on the mouse speed, as in a drag (Hand.Pace). A line with `strong` = true reaches further
-- (Hand.Strong) and wins over all others. Next come those with a number, then the rest.
function HUD.EdgeSnap(lines, v, firm, held, left, side)
	local best, rank, at, guide, meets = math.huge, 0, nil, nil, nil
	local back = left ~= nil and math.abs(v - left) < 1
	for i = 1, #lines do
		local line = lines[i]
		if not (firm and line[3]) and not (line[6] and side and line[6] ~= side) then
			local strong, on = line[4], line[1] == held
			local reach = strong == true and Hand.Strong(on) or strong or Hand.snapR
			if back or (left and math.abs(line[1] - left) < 1) then reach = math.min(reach, SEAM) end
			local d = Hand.Reached(math.abs(line[1] - v), on and not back, reach)
			local order = strong == true and 2 or strong and 1 or 0
			if d and (order > rank or (order == rank and d < best)) then
				best, rank, at, guide, meets = d, order, line[1], line[2], line[5]
			end
		end
	end
	return at, guide, meets
end

-- Shows the guide lines of a resize. x, y: the guides from HUD.EdgeSnap, nil hides one. meets: from HUD.EdgeSnap too,
-- lights the border the edge touches.
function HUD.ShowGuides(x, y, meets)
	guides.At(x, y)
	if meets then guides.Join(meets[1], meets[2], meets[3], meets[4], meets[5]) else guides.Join(nil) end
end

-- Scales a box around its center and saves it.
local function SetScale(box, scale)
	if Busy(box) or not Scalable(box) then return end
	local left, bottom, width, height = Rect(box)
	if not left then return end
	local cx, cy = left + width / 2, bottom + height / 2
	scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
	if box.foreign then
		box.applying = true
		ScaleTo(box, scale)
		box.applying = false
		box.scaled = true
	else
		box:SetScale(scale)
		Shy:Fire("SHY_HUD_SCALED", box)
	end
	local s = Scaled(box)
	local nw, nh = box:GetWidth() * s, box:GetHeight() * s
	Place(box, cx - nw / 2, cy - nh / 2)
	Remember(box)
end

-- Shows an outline of the box as big as SetScale would make it, while a slider is dragged. No scale hides it.
local function Outline(box, scale)
	local left, bottom, width, height
	if box and scale then left, bottom, width, height = Rect(box) end
	if not left then
		guides.Lit(seat, false)
		return
	end
	local k = math.max(MIN_SCALE, math.min(MAX_SCALE, scale)) / box:GetScale()
	Mark(seat, left + width * (1 - k) / 2, bottom + height * (1 - k) / 2, width * k, height * k)
end

-- Only sets the scale, without moving or saving anything. For each step of a corner drag. `quiet` doesn't fire
-- SHY_HUD_SCALED: its listeners fit every region to whole pixels, which is too much work per step. The drag fires it
-- once at the end. Returns the scale after the limits.
local function Rescale(box, scale, quiet)
	scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
	if box.foreign then
		box.applying = true
		if box.plain and box.SetScaleBase then box:SetScaleBase(scale) else box:SetScale(scale) end
		if not quiet then Shy:Fire("SHY_HUD_SCALED", box) end
		box.applying = false
		box.scaled = true
	else
		box:SetScale(scale)
		if not quiet then Shy:Fire("SHY_HUD_SCALED", box) end
	end
	return scale
end

-- Forgets the width and height the player gave a game frame (HUD.Sized).
local function ResetSize(box)
	local saved = Saved(box)
	if not saved or not saved.w or Busy(box) then return end
	saved.w, saved.h = nil, nil
	Tidy(box)
	HUD.Apply(box)
	Told.Moved(box)
end

-- Back to its original size, around its center.
local function ResetScale(box)
	ResetSize(box)
	local saved = Saved(box)
	if not saved or not saved.scale then return end
	-- givenScale is the scale the box's addon set, homeScale the one an adopted frame had.
	SetScale(box, box.foreign and (box.homeScale or 1) or box.givenScale or 1)
	saved.scale, box.scaled = nil, nil
	Tidy(box)
end

-- Moves a box by an arrow key. A docked piece slides along its host's side and stays docked. A step away from that side
-- undocks it.
local function Nudge(box, dx, dy)
	if Busy(box) or Held(box) then return end
	if box.carryFn then
		box.carryFn(box, dx, dy, "nudge")
		Changed(box, "moved", true)
		return
	end
	local left, bottom = Rect(box)
	if not left then return end
	local side = DockSide(box)
	if side and OwnSeat(box, Host(box), side) then
		side = box.dockedOn or side
		local by, off = dx, dy
		if UPRIGHT[side] then by, off = dy, dx end
		if off == 0 then
			local saved = Keep(box)
			local along = saved.along or { box.dockedLevel, 0 }
			saved.along = { along[1], along[2] + by }
			HUD.Apply(box)
			Told.Moved(box)
			Changed(box, "moved", true)
			if box == selected then Bar.Readout() end
			return
		end
		Loosen(box)
	end
	Hand.Gather(box)
	Place(box, left + dx, bottom + dy)
	Remember(box)
	Hand.Scatter(box)
	Changed(box, "moved", true)
end

-- Where a docked piece is on its host: host, side, level, offset. nil if it isn't docked, or if its host places it.
--   side     the side of the host it is on
--   level    the host's edge its offset is measured from: "TOP" or "BOTTOM" beside the host, "LEFT", "RIGHT" or "MIDDLE"
--            above or below it
--   offset   in UIParent units, positive is up or right
function HUD.Stuck(box)
	local side = DockSide(box)
	local host = side and Host(box)
	if not (host and OwnSeat(box, host, side)) then return nil end
	side = box.dockedOn or side
	local saved = Saved(box)
	local along = saved and saved.along
	if along and not DOCK_POINTS[side][along[1]] then along = nil end
	return host, side, along and along[1] or box.dockedLevel, along and along[2] or 0
end

-- Slides a docked piece along its host's side to an offset (see HUD.Stuck). `level` can be left out to keep the current
-- one. It is one step to undo. Returns false if the piece isn't docked, is locked, or can't be moved in combat.
function HUD.StickAt(box, offset, level)
	local host, side, now = HUD.Stuck(box)
	if not host or type(offset) ~= "number" or offset ~= offset or Busy(box) or Held(box) then return false end
	if level ~= nil and not DOCK_POINTS[side][level] then return false end
	Keep(box).along = { level or now, math.max(-Edge.FAR, math.min(Edge.FAR, offset)) }
	HUD.Apply(box)
	Told.Moved(box)
	Changed(box, "moved", true)
	if box == selected then Bar.Readout() end
	return true
end

-- Centers a box on the screen, horizontally (`across`) or vertically.
local function Center(box, across)
	if Busy(box) then return end
	local left, bottom, width, height = Rect(box)
	if not left then return end
	if across then left = UIParent:GetWidth() / 2 - width / 2 else bottom = UIParent:GetHeight() / 2 - height / 2 end
	Place(box, left, bottom)
	Remember(box)
end

-- Pressing a box and its menu

-- The drag of a box that moves itself, without snapping. Each frame it calls box.carryFn(box, dx, dy, done, px, py):
--   dx, dy   how far the mouse is from the press, in UIParent units
--   done     true for the last call, when the button is released. An arrow key passes "nudge" (Nudge).
--   px, py   where the press was, in UIParent units
function Own.At()
	local x, y = GetCursorPosition()
	local ui = UIParent:GetEffectiveScale()
	return (x - Own.x) / ui, (y - Own.y) / ui, Own.x / ui, Own.y / ui
end
function Own.Step()
	local box = Own.box
	if not box then return end
	if Hand.LetGo() then return end
	local dx, dy, px, py = Own.At()
	box.carryFn(box, dx, dy, false, px, py)
end
function Own.Stop()
	local box = Own.box
	driver:SetScript("OnUpdate", nil)
	driver:UnregisterEvent("GLOBAL_MOUSE_UP")
	if not box then return end
	local dx, dy, px, py = Own.At()
	Own.box = nil
	box.carryFn(box, dx, dy, true, px, py)
	Changed(box, "moved")
	Shy:Fire("SHY_HUD_MOVED", box)
end
function Own.Start(box, x, y)
	Own.box, Own.x, Own.y = box, x or 0, y or 0
	driver:SetScript("OnUpdate", Own.Step)
	driver:RegisterEvent("GLOBAL_MOUSE_UP")
	Shy:Fire("SHY_HUD_MOVING", box)
end

-- UI.Pull calls this when the mouse has moved far enough from a press to count as a drag.
Shy.UI.Pull.On(function(widget, fromX, fromY)
	if not pending or pending.box ~= widget then return end
	local box = widget
	pending = nil
	box.wasDragged = true
	Lead(box).wasDragged = true
	driver.marked = box
	if box.mover then box.mover.moved = true end
	if box.carryFn then
		if not (Held(box) or Busy(box)) then Own.Start(box, fromX, fromY) end
		return
	end
	StartDrag(box, fromX, fromY)
end)

HUD.DRAG_START = Shy.UI.MOTION.pull

function HUD.IsHeld(box)
	return Held(Lead(box))
end

-- Starts dragging a piece from code while the mouse button is already down, like a chat tab pulled out of its row. The
-- piece follows the mouse freely, and only lines up with other pieces when it is dropped. Nothing is saved before that.
--   byX, byY   the spot of the piece to hold, in screen pixels. Left out, it is the spot under the mouse now.
--   lines      a function called on each step. While it returns true the piece snaps and docks like in a normal drag.
--              A chat window returns false while it is over a row of tabs it could join.
-- Returns false if it can't start, for example because another piece is being dragged. It ignores the screen's lock, so
-- the caller has to check HUD.Holding() if it matters.
function HUD.TakeUp(box, byX, byY, lines)
	if dragging or pending then return false end
	if not Rect(Lead(box)) then return false end
	-- A box that moves itself may start this from its carryFn. Its drag ends here.
	local by = Own.box
	if by then
		Own.box = nil
		Shy:Fire("SHY_HUD_MOVED", by)
	end
	local x, y = GetCursorPosition()
	if byX and byY then x, y = byX, byY end
	box.wasDragged = true
	Lead(box).wasDragged = true
	driver.marked = box
	if box.mover then box.mover.moved = true end
	keeps = type(lines) == "function" and lines or true
	StartDrag(box, x, y)
	if not dragging then
		-- StartDrag refused it, or a listener ended the drag.
		keeps = false
		StopDrag()
	end
	return dragging ~= nil
end

local function Press(box)
	-- For a piece that is still gliding: notes how far it is from its target, for StartDrag.
	if HUD.GlidePress then HUD.GlidePress(Lead(box)) end
	local x, y = GetCursorPosition()
	local p = driver.press or {}
	driver.press = p
	p.box, p.x, p.y = box, x, y
	pending = p
	Shy.UI.Pull.Down(box)
	driver:RegisterEvent("GLOBAL_MOUSE_UP")   -- see StartDrag
	-- Starts making the grid now, so it is ready if this becomes a drag.
	if Shy.Grid and Shy.Grid.Warm then Shy.Grid.Warm() end
end

-- Turns a piece off from its menu. Because the piece is gone then, a notice (one click turns it back on) and a line in
-- chat say how to get it back.
function HUD.TurnOff(box)
	local switch = box.switch
	if not switch then return end
	switch.set(false)
	HUD.Switched(box)
	local function Back()
		switch.set(true)
		HUD.Switched(box)
		if Shy.Notices then Shy.Notices.Clear("shy.switch") end
	end
	if Shy.Notices then
		Shy.Notices.Post("shy.switch", {
			order = 5, glyph = "power", color = UI.colors.alert, text = "Off",
			title = box.title .. " is off", says = "Click to turn it back on.",
			hold = HUD.OFF_HOLD, click = Back,
		})
	end
	core:Print(box.title .. " is off. To turn it back on, open Edit Mode and find it by its name.")
end
HUD.OFF_HOLD = 30   -- seconds that notice stays

-- Adds the rows every piece's menu has, below the rows the caller already added:
--   its settings             the checkboxes and choices its addon marked with `piece = id` in its settings list
--   When it shows            its visibility rule (Shy.Visible)
--   Reset place and size     only if you changed it (HUD.IsChanged); asks first
--   Turn it off              only for a piece with a switch (box.switch), outside Edit Mode; asks first
-- and the Settings button at the menu's bottom, which opens the settings of the piece's addon. A row whose text is
-- already in the menu is skipped. Sliders and the game's Edit Mode settings are only in Edit Mode's panel.
--   toolsOnly   only add the Settings button. For the menu of one row inside a piece.
function HUD.PieceRows(root, box, toolsOnly)
	local written = {}
	for _, item in ipairs(root.list) do
		if item.text then written[item.text] = true end
		if item.glyph == "options" then written.Settings = true end
	end
	local panel = HUD.Panel
	local function Tools()
		local door = panel and panel.Door(box)
		if door and not written.Settings then
			root:CreateButton("Settings", function() Shy.Settings.Show(door) end):SetTool("options")
		end
	end
	if toolsOnly then return Tools() end
	-- Greys out a row that can't be used now, with the reason in its tooltip. Returns whether it can be used.
	local function Able(entry, each)
		local on, why = each.enabled()
		if on ~= false then return true end
		entry:SetEnabled(false)
		if type(why) == "string" then entry:SetTooltip(why) end
		return false
	end
	-- Adds a row that shows the picked choice and opens a flyout with all of them. `only` is a value that is left out
	-- unless it is the picked one. A greyed row gets no flyout, so its tooltip can show.
	local function Choice(label, each, only)
		local entry = root:CreateButton(label)
		entry:SetValue(function()
			local now = each.get()
			for _, item in ipairs(each.items or {}) do
				if item.value == now then return item.text end
			end
			return nil
		end)
		if not Able(entry, each) then return end
		local now = each.get()
		for _, item in ipairs(each.items or {}) do
			if item.value ~= only or now == only then
				entry:CreateRadio(item.text, function() return each.get() == item.value end, function() each.set(item.value) end)
			end
		end
	end
	local shows
	for _, each in ipairs(panel and panel.Ours(box) or {}) do
		if not written[each.label] then
			if each.shows then
				if each.kind == "choice" then shows = each end
			elseif each.kind == "toggle" then
				Able(root:CreateCheckbox(each.label, function() return each.get() == true end, function() each.set(not each.get()) end), each)
			elseif each.kind == "choice" then
				Choice(each.label, each)
			end
		end
	end
	-- "own" is a custom rule, which can only be put together in the Settings window.
	if shows and not written["When it shows"] then Choice("When it shows", shows, "own") end
	local backgrounds = panel and panel.Backgrounds and panel.Backgrounds(box)
	if backgrounds and not written[backgrounds.label] then Choice(backgrounds.label, backgrounds) end
	if panel and HUD.IsChanged(box) then
		local reset = root:CreateButton("Reset place and size", function() panel.Reset(box) end)
		reset:SetDanger()
		reset:SetConfirm("Reset it?")
		if Busy(box) then
			reset:SetEnabled(false)
			reset:SetDetail("not in a fight")
		end
	end
	-- Only off, because a piece has to be on to have a menu. In Edit Mode the panel has a switch for both.
	local switch = box.switch
	if switch and not unlocked and switch.get() == true then
		local off = root:CreateButton("Turn it off", function() HUD.TurnOff(box) end)
		off:SetDanger()
		off:SetConfirm("Turn it off?")
		off:SetTooltip("You can turn it back on in Edit Mode: find it there by its name.")
	end
	Tools()
end

-- Opens a box's menu: its title, the rows from `extra` (given by the caller) and box.more, HUD.PieceRows, and the
-- screen's two buttons. If `extra` starts with a title, that is the menu's header and the box's title goes last.
--   row   the row inside the piece that was clicked. The menu opens next to it (UI.ContextMenu's opts.row). Without it
--         the menu opens at the cursor.
local function OpenMenu(box, owner, extra, row)
	Select(unlocked and box or selected)
	local opts = box.menuOpts
	if row then
		opts = {}
		for key, value in pairs(box.menuOpts or opts) do opts[key] = value end
		opts.row = row
	end
	UI.ContextMenu(owner, function(root)
		root:CreateTitle(box.title)
		if extra then extra(root) end
		if box.more then
			if root:Count() > 0 then root:CreateDivider() end
			box.more(root)
		end
		if root:Count() > 0 then root:CreateDivider() end
		-- With `row`, or a second title from `extra`, the menu is about a row inside the piece. The piece's rows
		-- are left out then.
		local titles = 0
		for _, item in ipairs(root.list) do
			if item.heading and not item.section then titles = titles + 1 end
		end
		HUD.PieceRows(root, box, row ~= nil or titles > 1)
		HUD.ScreenTools(root)
	end, opts)
end

-- Adds the square buttons for the whole screen to the bottom of a menu: the lock, and Edit Mode unless it is open.
-- `before` runs before Edit Mode opens, for a caller that has to close something first (the game menu).
function HUD.ScreenTools(root, before)
	root:CreateCheckbox("Lock the screen", HUD.Locked, function() Shy.Settings.Change("Core", "locked", not HUD.Locked()) end)
		:SetTool("lock")
	if unlocked then return end
	root:CreateButton("Edit Mode", function()
		if before then before() end
		HUD.SetUnlocked(true)
	end):SetTool("window")
end

-- Boxes

-- Whether a box's mover shows in Edit Mode now.
function MoverShown(box)
	if not unlocked or HUD.bare or box.ownDrag or box.carried or box.leader or box.retired or not Active(box) then return false end
	local inside = box.partOf and Show.Inside(box)
	if box.still and not inside then return false end
	if box.awayFn ~= nil and box.awayFn() == true then return false end
	if Show.Off(box) then return false end
	-- The search by name hides the pieces that don't match, except the picked one.
	if HUD.Sifted and box ~= selected and HUD.Sifted(box) then return false end
	local frame = box.foreign
	-- One of Shy's boxes: HUD.Update sets `traced`.
	if not frame then return box.traced == true end
	local seen = Visible(frame)
	-- The game's Edit Mode shows its frames itself. A ghost it doesn't show keeps the mover from here.
	if alongside and box.editMode and not (box.ghost == true and not seen) then return false end
	local left, _, wide, tall = Rect(box)
	if left == nil then return false end
	local asked = inside or Show.Asked(box)
	if seen then
		if (wide < Show.LEAST or tall < Show.LEAST) and not asked then return false end
		-- Not over a frame that is faded out, like the game's swing bars while ShyDock's swing row replaces them.
		local alpha = frame:GetEffectiveAlpha()
		if issecretvalue(alpha) or alpha < 0.05 then return false end
		return box.vacant == nil or asked or box.vacant(frame) ~= true
	end
	-- The frame is hidden now. Its empty place shows if hidden pieces were asked for (Show.Asked) and `ghost` allows it.
	if not asked then return false end
	local ghost = box.ghost
	if type(ghost) == "function" then return ghost(box) == true end
	return ghost == true
end

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- When pieces overlap, a click on the picked one goes to the next one below it under the mouse. After the last one it
-- starts at the top again. Under sorts from the top down, Next returns the next one, or nil if there is only one.
-- From a group (HUD.SetPart) it goes to the part under the mouse, and from a joined part to what is below the group.
local function Under(a, b)
	local sa, sb = STRATA[a.mover:GetFrameStrata()] or 0, STRATA[b.mover:GetFrameStrata()] or 0
	if sa ~= sb then return sa > sb end
	local la, lb = a.mover.baseLevel or 0, b.mover.baseLevel or 0
	if la ~= lb then return la > lb end
	return a.seq < b.seq
end
local function Next(box)
	local stack = {}
	for seq, other in ipairs(boxes) do
		local m = other.mover
		if m and m:IsShown() and (other == box or Visible(m)) then
			local over = other == box or m:IsMouseOver()
			if not issecretvalue(over) and over == true then
				other.seq = seq
				stack[#stack + 1] = other
			end
		end
	end
	if #stack < 2 then return nil end
	table.sort(stack, Under)
	local group = Show.Group(box)
	if group == box then
		for _, other in ipairs(stack) do
			if other.partOf == box and not other.partOut then return other end
		end
	end
	local from = group or box
	for i, other in ipairs(stack) do
		if other == from then
			for k = 0, #stack - 1 do
				local to = stack[(i + k) % #stack + 1]
				if to ~= box and not (group and to.partOf == group and not to.partOut) then return to end
			end
		end
	end
	-- A part can reach past its group's outline.
	return from ~= box and from or nil
end

-- After a click on the picked piece, waits until it can't become a double click any more, then picks the piece below
-- it. nil cancels the wait.
function Focus.Wait(box)
	local w = Focus.waiter
	if not w then
		if not box then return end
		w = CreateFrame("Frame")
		Focus.waiter = w
		w:SetScript("OnUpdate", function(self, dt)
			self.left = self.left - dt
			if self.left > 0 then return end
			self:Hide()
			local from = self.box
			self.box = nil
			if not (unlocked and selected == from and not dragging) then return end
			local to = Next(from)
			if to then
				Select(to)
				Plate.clicked = to
			end
		end)
	end
	w.box, w.left = box, Focus.TWICE
	w:SetShown(box ~= nil)
end

-- The picked piece's panel in Edit Mode. Only HUD.WantPanel opens it (Settings on the name tab, a double click, a right
-- click). It closes with WantPanel(false) and whenever the pick changes, and so does an open menu. The bus fires
-- "SHY_HUD_PANEL" (on, box).
--   Shy.HUD.OnShut()   set by PiecePanel.lua: closes the panel while its piece stays picked
function Focus.Shut(box)
	UI.CloseMenu()
	if not Focus.wanted then return end
	Focus.wanted = false
	if HUD.OnShut then
		HUD.OnShut()
	elseif HUD.OnSelect then
		-- Without OnShut, telling it nothing is picked closes the panel. The second call restores the pick.
		HUD.OnSelect(nil)
		if selected == box then HUD.OnSelect(box) end
	end
	Shy:Fire("SHY_HUD_PANEL", false, box)
end
function HUD.WantPanel(on)
	if not (on and selected) then return Focus.Shut(selected) end
	UI.CloseMenu()
	local was = Focus.wanted == true
	Focus.wanted = true
	if HUD.OnOpen then HUD.OnOpen(selected) end
	if not was then Shy:Fire("SHY_HUD_PANEL", true, selected) end
end
-- The piece whose panel is open, or nil.
function HUD.PanelWanted()
	return Focus.wanted and selected or nil
end

-- Makes a box's mover: the frame over it in Edit Mode that takes the mouse and has the outline. An adopted frame's
-- mover is a child of UIParent, not of Blizzard's frame, because the game's bars lay out their children.
local function Mover(box)
	local m
	if box.foreign then
		m = CreateFrame("Frame", nil, UIParent)
		m:SetAllPoints(box.foreign)
		local strata = box.foreign:GetFrameStrata()
		-- A ghost can be inside another piece, so its mover has to be above that piece's to be reached.
		Focus.Stand(m, (STRATA[strata] or 0) > STRATA.HIGH and strata or "HIGH", box.ghost == true and 120 or 50)
	else
		m = CreateFrame("Frame", nil, box)
		m:SetAllPoints()
		Focus.Stand(m, "HIGH", 100)
	end
	-- Fields for Focus.Nest and Focus.Settle:
	--   ownStrata, ownBase   its strata and level over its piece alone; 0 until set
	--   atL .. atArea        its rect and area when Focus.Nest last read them
	--   atState              0: has to be read, 1: read, 2: couldn't be read
	--   strata               what Focus.Settle last set, or false
	-- They and the slot in Nest's list are made here, so no table grows later.
	m.least, m.moved, m.ownStrata, m.ownBase, m.strata = m:GetFrameLevel(), false, 0, 0, false
	m.atL, m.atB, m.atW, m.atH, m.atArea, m.atState = 0, 0, 0, 0, 0, 0
	local nest = Focus.nest.list
	nest[#nest + 1] = false
	m:Hide()
	m:HookScript("OnShow", function() Focus.Seen(box) end)
	m:HookScript("OnHide", function() Focus.Seen(box) end)
	m.overlay = HUD.Overlay(m, { label = box.title, box = box, late = true })
	m:EnableMouse(true)
	m:SetScript("OnMouseDown", function(self, button)
		-- A right click during a press or drag of the left button must not open the panel.
		self.pressedOver = button ~= "LeftButton" and (dragging ~= nil or pending ~= nil)
		if button ~= "LeftButton" then return end
		-- A tool may take the click, like the one that asks which piece to match.
		if HUD.OnPress and HUD.OnPress(box) then return end
		-- again: this piece was already picked by the last click. twice: that click was at most TWICE seconds ago.
		local twice = selected == box and Focus.clicked == box and GetTime() - (Focus.clickedAt or 0) <= Focus.TWICE
		Focus.Wait(nil)
		self.again, self.moved, self.pressed, self.twice = selected == box and Plate.clicked == box, false, true, twice
		Select(box)
		if not Held(box) and not Busy(box) then Press(box) end
	end)
	m:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" then
			StopDrag()
			if not self.pressed then return end
			self.pressed = nil
			if self.moved then
				Plate.clicked, Focus.clicked = false, nil
				return
			end
			-- A double click opens the panel. A single click on the picked piece goes to the one below it (Focus.Wait).
			Plate.clicked = box
			if self.twice then
				Focus.clicked = nil
				HUD.WantPanel(true)
				return
			end
			Focus.clicked, Focus.clickedAt = box, GetTime()
			if self.again then Focus.Wait(box) end
		elseif button == "RightButton" and not self.pressedOver and not dragging then
			if HUD.OnOpen then
				Select(box)
				HUD.WantPanel(true)
			else
				OpenMenu(box, m, box.menu)
			end
		end
	end)
	m.baseLevel = m:GetFrameLevel()
	m:SetScript("OnEnter", function(self)
		self.over = true
		Look(box)
	end)
	m:SetScript("OnLeave", function(self)
		self.over = nil
		Look(box)
	end)
	box.mover = m
	Look(box)
	return m
end

-- A hidden game frame can be too small to grab, like a row with nothing in it. Its mover is then at least GHOST_LEAST
-- wide and high, centered on the frame.
local GHOST_LEAST = 24
local function GhostFit(box)
	local m, frame = box.mover, box.foreign
	local _, _, w, h = Rect(box)
	local small = w ~= nil and not Visible(frame) and (w < GHOST_LEAST or h < GHOST_LEAST)
	if not small then
		m.small = nil
		return
	end
	local wide, tall = math.max(w, GHOST_LEAST), math.max(h, GHOST_LEAST)
	if m.small == wide * 4096 + tall then return end
	m.small = wide * 4096 + tall
	m.round = nil
	m:ClearAllPoints()
	m:SetPoint("CENTER", frame, "CENTER")
	m:SetSize(wide, tall)
end

-- Anchors a mover to the region that is its piece's whole window now (Extent). That changes when a housing is shown or
-- hidden. Returns whether it changed.
local function Span(box)
	local m = box.mover
	if m.small then return false end
	local to = Extent(box)
	if m.round == to then return false end
	m.round = to
	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", to, "TOPLEFT")
	m:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT")
	return true
end

---------------------------------------------------------------------------
-- The picked piece, above the rest
---------------------------------------------------------------------------
-- The picked piece is shown above every other piece, without shade, inside a frame with a name tab.
--   A Shy piece is raised: its box, and its window if that is a separate frame. Each gets its old strata and level back
--   when the pick changes, Edit Mode closes or combat starts.
--   A game frame's strata and level are never changed. The frame around it goes right below it. Other pieces that
--   overlap it lose their outline and name while it is picked, and a Shy piece that would be drawn above it is made
--   invisible.

-- Whether `frame` is `from` or one of its descendants.
function Focus.Within(frame, from)
	local n = 0
	while frame and n < DEPTH do
		if frame == from then return true end
		frame, n = frame:GetParent(), n + 1
	end
	return false
end

-- Raises a frame and keeps its old strata and level in Focus.raised. Focus.Put restores them.
function Focus.Raise(frame, level)
	local n = Focus.n + 1
	Focus.n = n
	local e = Focus.raised[n]
	if not e then
		e = {}
		Focus.raised[n] = e
	end
	e.frame, e.strata, e.level = frame, frame:GetFrameStrata(), frame:GetFrameLevel()
	frame:SetFrameStrata(Focus.STRATA)
	frame:SetFrameLevel(level)
end

function Focus.Put(e)
	e.frame:SetFrameStrata(e.strata)
	e.frame:SetFrameLevel(e.level)
	e.frame = nil
end

-- Returns the strata and level right below a game frame, and below its housing if it has one.
function Focus.Under(frame)
	local strata, level = frame:GetFrameStrata(), frame:GetFrameLevel()
	local house = HUD.HousingOf(frame)
	if house and house.GetFrameLevel then
		local hs, hl = house:GetFrameStrata(), house:GetFrameLevel()
		local a, b = STRATA[hs] or 0, STRATA[strata] or 0
		if a < b or (a == b and hl < level) then strata, level = hs, hl end
	end
	if level > 0 then return strata, level - 1 end
	local s = STRATA[strata] or 0
	if s > 1 then return Focus.ORDER[s - 1], Focus.TOP end
	return strata, 0
end

-- Hides the outlines of the pieces that overlap a picked game frame, and the Shy pieces drawn above it.
function Focus.Cross(box)
	local l, b, w, h = Rect(box.mover)
	if not l then return end
	local frame = box.foreign
	local fs, fl = STRATA[frame:GetFrameStrata()] or 0, frame:GetFrameLevel()
	for _, other in ipairs(boxes) do
		local m = other.mover
		if other ~= box and m and m:IsShown() then
			local ol, ob, ow, oh = Rect(m)
			if ol and ol < l + w and l < ol + ow and ob < b + h and b < ob + oh then
				local n = Focus.asides + 1
				Focus.asides = n
				local e = Focus.aside[n]
				if not e then
					e = {}
					Focus.aside[n] = e
				end
				e.box, e.alpha = other, nil
				m.overlay:Aside(true)
				if not other.foreign then
					local s = STRATA[other:GetFrameStrata()] or 0
					if s > fs or (s == fs and other:GetFrameLevel() >= fl) then
						e.alpha = other:GetAlpha()
						other:SetAlpha(0)
					end
				end
			end
		end
	end
end

-- Undoes everything Raise and Cross did.
function Focus.Back()
	local fight = InCombatLockdown()
	for i = Focus.n, 1, -1 do
		local e = Focus.raised[i]
		if fight and e.frame:IsProtected() then
			-- A protected frame can't be changed in combat. Focus.late is done when combat ends.
			Focus.late = Focus.late or {}
			Focus.late[#Focus.late + 1] = { frame = e.frame, strata = e.strata, level = e.level }
			e.frame = nil
		else
			Focus.Put(e)
		end
	end
	Focus.n = 0
	for i = 1, Focus.asides do
		local e = Focus.aside[i]
		local other = e.box
		if other.mover then other.mover.overlay:Aside(false) end
		-- Not if the alpha changed since: a piece that fades itself has set it already.
		if e.alpha and other:GetAlpha() == 0 then other:SetAlpha(e.alpha) end
		e.box, e.alpha = nil, nil
	end
	Focus.asides = 0
end

-- Finds the highest frame among `...` and all their descendants. Returns its strata (as a number) and level.
--   skip    the piece's mover, left out with its descendants
--   grips   the piece's handles, left out too, because Grip.lua puts them above the outline
--   ask     true if some frames may not be readable: checks each one (Shy.CanReach) and leaves those out
--   s, l    the highest strata and level found so far
function Focus.Top(skip, grips, ask, s, l, ...)
	for i = 1, select("#", ...) do
		local f = select(i, ...)
		local own = f ~= skip and not f.shyOver
		if own and grips then
			for g = 1, #grips do
				if grips[g] == f then
					own = false
					break
				end
			end
		end
		if own and (not ask or Shy.CanReach(f)) then
			local fs, fl = STRATA[f:GetFrameStrata()] or 0, f:GetFrameLevel()
			if fs > s or (fs == s and fl > l) then s, l = fs, fl end
			s, l = Focus.Top(skip, grips, ask, s, l, f:GetChildren())
		end
	end
	return s, l
end

-- Returns the strata and level an outline needs to be above every bigger outline it overlaps.
-- So the smaller of two pieces is the one under the mouse, even while the bigger one is lit (RAISE).
function Focus.Nested(box, strata, base)
	local m, ui = box.mover, carry.ui or UIParent:GetEffectiveScale()
	if not Focus.Read(m, ui) then return strata, base end
	for _, other in ipairs(boxes) do
		local o = other.mover
		if other ~= box and o and o.baseLevel and o:IsShown() and Focus.Read(o, ui) then
			strata, base = Focus.Clear(m, o, strata, base)
		end
	end
	return strata, base
end

-- Reads a mover's rect and area into its `at` fields, in UIParent units. ui: UIParent's effective scale. Returns false
-- if it can't be read.
function Focus.Read(m, ui)
	local l, b, w, h = m:GetRect()
	m.atState = 2
	if l == nil or b == nil or w == nil or h == nil then return false end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return false end
	local s = m:GetEffectiveScale() / ui
	m.atL, m.atB, m.atW, m.atH, m.atArea, m.atState = l * s, b * s, w * s, h * s, w * h * s * s, 1
	return true
end

-- Returns the strata and base level for mover m, raised above mover o if o is bigger and they overlap by more than
-- Focus.TOUCH. Both need a Focus.Read first.
function Focus.Clear(m, o, strata, base)
	local least, l, b = Focus.TOUCH, m.atL, m.atB
	local ol, ob = o.atL, o.atB
	if m.atArea < o.atArea and math.min(l + m.atW, ol + o.atW) - math.max(l, ol) > least
		and math.min(b + m.atH, ob + o.atH) - math.max(b, ob) > least then
		local os, over = STRATA[o:GetFrameStrata()] or 0, o.baseLevel + RAISE + 1
		if os > strata then return os, over end
		if os == strata and over > base then return strata, over end
	end
	return strata, base
end

-- Focus.Nest raises every shown outline above the bigger outlines it overlaps. It goes from the biggest to the
-- smallest, so the ones to be above are already done. fresh: read all rects again, not only those Focus.Over marked as
-- changed. The unused slots at the end of the list hold false, and Focus.Bigger sorts them last.
function Focus.Bigger(x, y)
	if not x then return false end
	if not y then return true end
	return x.mover.atArea > y.mover.atArea
end
function Focus.Nest(fresh)
	local N = Focus.nest
	if not N.due or InCombatLockdown() then return end
	N.due = false
	local list, ui, n = N.list, carry.ui or UIParent:GetEffectiveScale(), 0
	local picked = Focus.n > 0 and Focus.box or nil
	for _, box in ipairs(boxes) do
		local m = box.mover
		if m and m.ownStrata ~= 0 and m:IsShown() then
			if fresh or m.atState == 0 then Focus.Read(m, ui) end
			if m.atState == 1 then
				n = n + 1
				list[n] = box
			elseif box ~= picked then
				-- Its rect can't be read, so it is only put above its piece.
				Focus.Settle(box, m.ownStrata, m.ownBase)
			end
		end
	end
	for i = n + 1, #list do list[i] = false end
	table.sort(list, Focus.Bigger)
	for i = 1, n do
		local box = list[i]
		-- Focus.Over takes care of the picked piece.
		if box ~= picked then
			local m = box.mover
			local strata, base = m.ownStrata, m.ownBase
			for j = 1, i - 1 do strata, base = Focus.Clear(m, list[j].mover, strata, base) end
			Focus.Settle(box, strata, base)
		end
	end
end

-- Sets a mover's strata (an index of Focus.ORDER) and base level. Returns whether anything changed.
function Focus.Settle(box, strata, base)
	local m = box.mover
	local name = Focus.ORDER[strata]
	if m.strata == name and m.baseLevel == base then return false end
	m.strata, m.baseLevel, m.level, m.top = name, base, nil, nil
	Focus.Stand(m, name, nil)
	Look(box)
	Plate.Restand(box)
	return true
end

-- Puts a piece's mover above everything the piece draws: its box, its window, its housing and all their descendants.
-- Otherwise a cell or button of the piece would show above the shade or take the mouse. later: only note what it
-- needs, because the caller runs Focus.Nest after a whole pass. Returns whether the mover changed.
function Focus.Over(box, later)
	local m = box.mover
	if not m or InCombatLockdown() then return false end
	local g = HUD.Grip and HUD.Grip(box)
	local grips = g and g.all
	local root = box.foreign or box
	-- A game frame can have forbidden frames in it. Ours can't, but a piece of ours can have aura buttons, which can't be
	-- read while auras are secret.
	local ask = box.foreign ~= nil or C_Secrets.ShouldAurasBeSecret()
	local s, l = Focus.Top(m, grips, ask, 0, 0, root)
	local e = Extent(box)
	if e ~= root and e.GetChildren and not Focus.Within(e, root) then s, l = Focus.Top(m, grips, ask, s, l, e) end
	local house = box.foreign and HUD.HousingOf(box.foreign)
	if house and house ~= e and house.GetChildren then s, l = Focus.Top(m, grips, ask, s, l, house) end
	-- The picked piece may be raised into the mover's strata. Look then puts the mover above m.top.
	if Focus.n > 0 and Focus.box == box then
		local top = s == (STRATA[m:GetFrameStrata()] or 0) and l or 0
		if m.top == top then return false end
		m.top = top
		Look(box)
		return true
	end
	local strata, base = STRATA.HIGH, m.least
	if s > strata then strata, base = s, l + 1 elseif s == strata and l >= base then base = l + 1 end
	m.ownStrata, m.ownBase = strata, base
	if later then
		Focus.nest.due, m.atState = true, 0
		return false
	end
	return Focus.Settle(box, Focus.Nested(box, strata, base))
end

-- UI.Panel options for the frame and the tab: the look's thin border with an accent edge. The tab's fill is always
-- opaque, so its text can be read at any Background setting.
function Focus.Face()
	local c = UI.colors.hud
	return c[1], c[2], c[3], UI.GROUND.focus
end
Focus.DRESS = { mini = true, looks = true, brackets = false, line = false, fill = Focus.Face, border = UI.colors.hot }
function Focus.TabFace()
	local c = UI.colors.hud
	return c[1], c[2], c[3], 1
end
Focus.TAB_DRESS = { mini = true, looks = true, brackets = false, line = false, fill = Focus.TabFace, border = UI.colors.hot }
Focus.rect, Focus.tabRect = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }

-- Passes a press on the tab to the piece's mover.
function Focus.Pass(script)
	return function(_, button)
		local m = Focus.box and Focus.box.mover
		if m then m:GetScript(script)(m, button) end
	end
end

-- In a look with the game's art the frame is the game's gold selection instead of the look's border.
function Focus.Art()
	local f = Focus.frame
	if not f then return end
	local game = UI.LookGameArt()
	if game and not f.art then
		f.art = LINE.ART.Make(f, f)
		f.art:SetFrameLevel(f:GetFrameLevel())
		LINE.ART.Set(f.art, LINE.ART.held)
	end
	if f.art then f.art:SetShown(game) end
	f.edge:SetShown(not game)
	f.glow:SetShown(not game)
	for i = 1, 4 do
		f.lines[i]:SetShown(not game)
		f.darks[i]:SetShown(not game)
	end
end

function Focus.Build()
	local f = CreateFrame("Frame", nil, UIParent)
	Focus.frame = f
	f:Hide()
	-- glow: around the frame. Normal blending, because added light can't be seen on snow or a bright sky.
	f.glow = f:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(f.glow, Shy.MEDIA .. "Halo")
	f.glow:SetTextureSliceMargins(LINE.GLOW_SLICE, LINE.GLOW_SLICE, LINE.GLOW_SLICE, LINE.GLOW_SLICE)
	f.glow:SetPoint("TOPLEFT", -LINE.GLOW, LINE.GLOW)
	f.glow:SetPoint("BOTTOMRIGHT", LINE.GLOW, -LINE.GLOW)
	Theme.Tint(f.glow, Theme.Accent, LINE.HELD_A)
	-- edge: the look's border, on a child frame so that Focus.Art can hide it.
	f.edge = CreateFrame("Frame", nil, f)
	f.edge:SetAllPoints()
	f.edge:SetFrameLevel(f:GetFrameLevel())
	UI.Panel(f.edge, Focus.DRESS)
	f.shyLook = f.edge.shyLook
	-- The same line as at rest, but wider, over the look's border. Focus.Lay sets its width.
	f.lines, f.darks = {}, {}
	for i = 1, 4 do
		f.lines[i] = f.edge:CreateTexture(nil, "OVERLAY", nil, 7)
		f.darks[i] = f.edge:CreateTexture(nil, "OVERLAY", nil, 6)
		Theme.Paint(f.lines[i], UI.colors.hot, 1)
		Theme.Paint(f.darks[i], 0, 0, 0, LINE.EDGE_A)
	end
	-- The look's face goes on a frame that never shows, so only the border is drawn.
	f.away = CreateFrame("Frame", nil, f)
	f.away:Hide()
	if f.shyLook then UI.LookFace(f.shyLook, f.away, f.away) end
	Focus.Art()
	local T = Focus.TAB
	local tab = CreateFrame("Frame", nil, f)
	f.tab = tab
	tab:SetHeight(T.tall)
	UI.Panel(tab, Focus.TAB_DRESS)
	tab:EnableMouse(true)
	tab:SetScript("OnMouseDown", Focus.Pass("OnMouseDown"))
	tab:SetScript("OnMouseUp", Focus.Pass("OnMouseUp"))
	tab.name = UI.Text(tab, "", UI.HEAD.window.text, true, UI.colors.head)
	tab.name:SetWordWrap(false)
	tab.name:SetPoint("LEFT", T.pad, 0)
	tab.settings = UI.Button(tab, "Settings", 80, function() HUD.WantPanel(true) end)
	Focus.Fit()   -- Focus.Say anchors it
	tab.more = UI.Text(tab, "", T.more, false, UI.colors.dim)
	tab.more:SetWordWrap(false)
	tab.more:SetPoint("LEFT", tab.settings, "RIGHT", T.gap, 0)
	return f
end

-- Sizes the tab's Settings button to its text.
function Focus.Fit()
	local b, T = Focus.frame.tab.settings, Focus.TAB
	local wide = b.text and Theme.LetterNow(b.text):GetUnboundedStringWidth()
	if not wide or issecretvalue(wide) then wide = 60 end
	b:SetSize(math.ceil(wide) + 2 * T.pad, T.button)
end

-- Sets the tab's text: the piece's name, and next to it its place or size during a drag or resize (nil: nothing).
-- Everything is measured again when tab.wide is nil (Plate.Refit).
function Focus.Say(name, more)
	local tab = Focus.frame.tab
	if tab.said == name and tab.also == more and tab.wide then return end
	local T = Focus.TAB
	if tab.said ~= name or not tab.wide then
		if not tab.wide then Focus.Fit() end
		tab.name:SetText(name or "")
		-- The name gets no width: a string with one is cut when its last letter leans out of the measured width, as in a
		-- slanted font. So the button is anchored to the tab, at the measured width.
		local wide = Theme.LetterNow(tab.name):GetUnboundedStringWidth()
		if not wide or issecretvalue(wide) then wide = 40 end
		wide = math.ceil(wide)
		tab.settings:SetPoint("LEFT", tab, "LEFT", T.pad + wide + T.gap, 0)
		tab.named = T.pad + wide + T.gap + tab.settings:GetWidth() + T.pad
	end
	if tab.also ~= more then
		tab.more:SetText(more or "")
		if (tab.also ~= nil) ~= (more ~= nil) then tab.more:SetShown(more ~= nil) end
	end
	tab.said, tab.also = name, more
	local also = more and tab.more:GetStringWidth() or 0
	if not also or issecretvalue(also) then also = 0 end
	local wide = tab.named + (more and math.ceil(also) + T.gap or 0)
	if tab.wide ~= wide then
		tab.wide = wide
		tab:SetWidth(wide)
	end
end

-- Lays the frame around the picked piece, MARGIN outside its window and on whole pixels, and places the tab. The frame
-- is anchored to the mover, so the engine moves and sizes both. Only what changed is set.
function Focus.Lay()
	local box, f = Focus.box, Focus.frame
	if not (box and f and f:IsShown()) then return end
	local m = box.mover
	local l, b, w, h = Rect(m)
	if not l then return end
	local per, M = UI.Per(UIParent) or 1, Focus.MARGIN
	local L, B, R, T = UI.Px(l - M, per), UI.Px(b - M, per), UI.Px(l + w + M, per), UI.Px(b + h + M, per)
	local x1, y1 = Round(L - l, Focus.FINE), Round(T - (b + h), Focus.FINE)
	local x2, y2 = Round(R - (l + w), Focus.FINE), Round(B - b, Focus.FINE)
	if f.to ~= m or f.x1 ~= x1 or f.y1 ~= y1 or f.x2 ~= x2 or f.y2 ~= y2 then
		f.to, f.x1, f.y1, f.x2, f.y2 = m, x1, y1, x2, y2
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", m, "TOPLEFT", x1, y1)
		f:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", x2, y2)
	end
	if f.per ~= per then
		f.per = per
		local line, edge = UI.Px(LINE.HELD, per, 1), UI.Px(LINE.EDGE, per, 1)
		Overlay.Ring(f.lines, f, -line, line)
		Overlay.Ring(f.darks, f, -line - edge, line + 2 * edge)
	end
	local r = Focus.rect
	r[1], r[2], r[3], r[4] = L, B, R - L, T - B
	-- The tab keeps further from the border than the handles reach, so it never overlaps one.
	local tab, TB = f.tab, Focus.TAB
	local tall, wide = TB.tall, tab.wide or 0
	local sw, sh
	if Hand.held then sw, sh = Hand.sw, Hand.sh else sw, sh = UIParent:GetWidth(), UIParent:GetHeight() end
	local band, corner = TB.band, TB.corner
	if HUD.GripReach then band, corner = HUD.GripReach() end
	-- band and corner are in screen pixels.
	local off = UI.Px(math.max(band, corner / 2) / per + TB.clear, per)
	-- The first place on the screen where it covers no other piece: above, below, right or left. Otherwise inside.
	local outX = UI.Px(math.max(0, math.min(L + off, sw - wide)) - L, per)
	local where, dx = "inside", math.max(off, outX)
	if T + off + tall <= sh and Plate.Free(L + outX, T + off, wide, tall, box) then
		where, dx = "above", outX
	elseif B - off - tall >= 0 and Plate.Free(L + outX, B - off - tall, wide, tall, box) then
		where, dx = "below", outX
	elseif T <= sh and R + off + wide <= sw and Plate.Free(R + off, T - tall, wide, tall, box) then
		where, dx = "right", R - L + off
	elseif T <= sh and L - off - wide >= 0 and Plate.Free(L - off - wide, T - tall, wide, tall, box) then
		where, dx = "left", -off - wide
	end
	if tab.where ~= where or tab.dx ~= dx or tab.off ~= off then
		tab.where, tab.inside, tab.dx, tab.off = where, where == "inside", dx, off
		tab:ClearAllPoints()
		if where == "inside" then
			tab:SetPoint("TOPLEFT", f, "TOPLEFT", dx, -off)
		elseif where == "below" then
			tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", dx, -off)
		elseif where == "above" then
			tab:SetPoint("BOTTOMLEFT", f, "TOPLEFT", dx, off)
		else
			tab:SetPoint("TOPLEFT", f, "TOPLEFT", dx, 0)
		end
	end
	r = Focus.tabRect
	r[1], r[3], r[4] = L + dx, wide, tall
	r[2] = (where == "inside" and T - off - tall) or (where == "below" and B - off - tall) or (where == "above" and T + off)
		or T - tall
end
Focus.FINE = 1 / 64   -- the frame's offsets are rounded to this, so tiny differences don't set its points again

-- Whether the frame or its tab overlaps a rect. A name there is hidden during the pick.
function Focus.Covers(x, y, w, h)
	local f = Focus.frame
	if not (Focus.box and f and f:IsShown()) then return false end
	local r = Focus.rect
	if x < r[1] + r[3] and r[1] < x + w and y < r[2] + r[4] and r[2] < y + h then return true end
	r = Focus.tabRect
	return x < r[1] + r[3] and r[1] < x + w and y < r[2] + r[4] and r[2] < y + h
end

-- Puts the frame around `box` and raises it. nil, or a box whose mover is hidden, only undoes the last one.
function Focus.Pick(box)
	local m = box and box.mover
	if not (unlocked and m and m:IsShown()) then box, m = nil, nil end
	if Focus.box == box then return end
	local was = Focus.box
	Focus.Back()
	Focus.box = box
	if was and was.mover then was.mover.top = nil end
	local f = Focus.frame
	if not box then
		if f then f:Hide() end
		Plate.Under()
		return
	end
	f = f or Focus.Build()
	local strata, level = Focus.STRATA, Focus.GROUND
	if box.foreign then
		strata, level = Focus.Under(box.foreign)
		Focus.Cross(box)
	else
		local e = Extent(box)
		if e == box or Focus.Within(e, box) then
			Focus.Raise(box, Focus.BOX)
		elseif Focus.Within(box, e) then
			Focus.Raise(e, Focus.BOX)
		else
			Focus.Raise(e, Focus.BOX)
			Focus.Raise(box, Focus.BOX + 1)
		end
	end
	if f.strata ~= strata then
		f.strata = strata
		f:SetFrameStrata(strata)
	end
	if f.level ~= level then
		f.level = level
		f:SetFrameLevel(level)
	end
	-- From bottom to top: the piece, its mover, the tab, the handles, the tab's button.
	Focus.Over(box)
	local tab = f.tab
	local ts, tl = m:GetFrameStrata(), m:GetFrameLevel() + Focus.TAB.rise
	if tab.strata ~= ts or tab.level ~= tl then
		tab.strata, tab.level = ts, tl
		Focus.Stand(tab, ts, tl)
		Focus.Stand(tab.settings, ts, m:GetFrameLevel() + Focus.TAB.over)
	end
	f:Show()
	Focus.Say(m.overlay.said, nil)
	Focus.Lay()
	Plate.Under()
end

-- Runs when a mover shows or hides, so the frame shows and hides with the picked piece's mover.
function Focus.Seen(box)
	if box == selected or box == Focus.box then Focus.Pick(selected) end
end

-- Returns the piece shown above the rest, the frame around it, how many frames were raised and how many overlapping
-- pieces were hidden for it. nil if there is none.
function HUD.Focused()
	local f = Focus.frame
	if not (Focus.box and f and f:IsShown()) then return nil end
	return Focus.box, f, Focus.n, Focus.asides
end

-- That frame's left, bottom, width and height on whole pixels, and its margin around the piece's window.
function HUD.FocusRect()
	if not HUD.Focused() then return nil end
	Focus.Lay()
	local r = Focus.rect
	return r[1], r[2], r[3], r[4], Focus.MARGIN
end

-- The picked piece's name tab as a new table, or nil if nothing is picked:
--   words, more                 the name, and the text next to it
--   where                       "above", "below", "right", "left" or "inside" (the frame); inside: where == "inside"
--   left, bottom, width, tall   its rect
--   button                      the Settings button's rect { left, bottom, width, height }
--   frame, settings             the tab's frame and the Settings button
function HUD.Tab()
	if not HUD.Focused() then return nil end
	Focus.Lay()
	local tab, r, T = Focus.frame.tab, Focus.tabRect, Focus.TAB
	local wide = tab.settings:GetWidth()
	return { words = tab.said, more = tab.also, where = tab.where, inside = tab.inside, left = r[1], bottom = r[2], width = r[3], tall = r[4],
		settings = tab.settings, frame = tab,
		button = { r[1] + tab.named - T.pad - wide, r[2] + (T.tall - T.button) / 2, wide, T.button } }
end

-- The frame's border in the current look: its thickness on the left, top, right and bottom in units, and its color. The
-- handles on the border use the same.
Focus.rimOpts = { look = nil, mini = true }
function HUD.Rim()
	local f = Focus.frame
	local opts = f and f.shyLook
	if not opts then
		opts = Focus.rimOpts
		opts.look = Theme.Look()
	end
	local l, t, r, b = UI.LookBorder(opts)
	return l, t, r, b, UI.colors.hot
end

-- The watch updates a piece's mover while Edit Mode is open, when something reports a change (explained further down).
--   TURN   most milliseconds of work per frame. A piece with many descendant frames takes long.
--   SLOW   seconds between two checks of what can change without any event (watch.Slow)
local watch = CreateFrame("Frame")
watch:Hide()
watch.TURN, watch.SLOW = 3, 1
watch.due, watch.dueSet, watch.head, watch.tail = {}, {}, 1, 0

-- Updates one piece's mover. Returns whether anything changed, and whether the mover was shown before and still is.
function Show.Mover(box)
	local m = box.mover
	if not m then return false, false end
	-- A box with emptyFn can become empty at any time, like the target frame.
	if box.emptyFn and not box.foreign then HUD.Update(box) end
	local on = MoverShown(box)
	local was = m:IsShown()
	local changed = false
	if on then
		if box.foreign and (box.ghost or m.small) then GhostFit(box) end
		if Span(box) then
			changed = true
			-- Watch the housing or window it is anchored to now, for when that is hidden or shown.
			local to = m.round
			if to ~= box and to ~= box.foreign then watch.Listen(to, box, false) end
		end
	end
	if on and box.foreign then
		local drawn = Visible(box.foreign)
		if m.drawn ~= drawn or not was then
			m.drawn = drawn
			changed = true
			Look(box)
		end
	elseif on and not was then
		Look(box)
	end
	if on and not was then
		Focus.Over(box, true)   -- the caller runs Focus.Nest
		watch.dueSet[box] = nil   -- Focus.Over has just done what the watch would do
	end
	if was ~= on then
		changed = true
		m:SetShown(on)
	end
	return changed, on and was
end

-- Updates every mover. The names are only laid out again if something changed.
local function ShowMovers()
	local changed = false
	for _, box in ipairs(boxes) do
		if Show.Mover(box) then changed = true end
	end
	Focus.Nest(true)
	if changed then Plate.Dirty() end
end

-- Keeping the movers up to date while Edit Mode is open:
-- watch.Due(box) queues a piece whose mover may be wrong now (nil: all pieces). That happens when
--   the piece is made, or its frame is shown, hidden or resized
--   it is moved, sized or scaled, or its example is shown or hidden (Samples.Tell)
--   another layout is applied or the game lays its frames out again (all pieces)
--   the target, focus, pet or group changes (pieces with emptyFn)
-- watch.looker then updates the queued pieces, at most TURN ms per frame, and sleeps when the queue is empty. During a
-- drag the queue waits.
function watch.Due(box)
	if not unlocked then return end
	if box == nil then
		for _, each in ipairs(boxes) do watch.Due(each) end
		return
	end
	if type(box) ~= "table" or not box.mover or watch.dueSet[box] then return end
	watch.dueSet[box] = true
	watch.tail = watch.tail + 1
	watch.due[watch.tail] = box
	watch.looker:Wake()
end
-- HUD.WhenPlaced. placed: piece id -> the functions to call. moved: ids placed since the last call. SetPoint is hooked
-- because layouts place pieces with no bus event.
watch.placed, watch.moved, watch.WAIT = {}, {}, 0.1
watch.Tell = Shy.Clocked("hud: pieces placed", function()
	local held = HUD.InHand()
	-- A new table, because a listener may place a watched piece.
	local moved = watch.moved
	watch.moved, watch.telling = {}, true
	for id in pairs(moved) do
		if held or HUD.Sliding(HUD.Find(id)) then
			watch.moved[id] = true
		else
			for _, fn in ipairs(watch.placed[id]) do fn(id) end
		end
	end
	watch.telling = next(watch.moved) ~= nil
	if watch.telling then C_Timer.After(watch.WAIT, watch.Tell) end
end)
function watch.Placed(box)
	local id = box.id
	hooksecurefunc(box, "SetPoint", function()
		watch.moved[id] = true
		if watch.telling then return end
		watch.telling = true
		C_Timer.After(0, watch.Tell)
	end)
end
function HUD.WhenPlaced(id, fn)
	local fns = watch.placed[id]
	if fns then
		fns[#fns + 1] = fn
		return
	end
	watch.placed[id] = { fn }
	local box = HUD.Find(id)
	if box then watch.Placed(box) end
end

function watch.Forget()
	wipe(watch.due)
	wipe(watch.dueSet)
	watch.head, watch.tail = 1, 0
end
watch.looker = Shy.Driver(CreateFrame("Frame"), "hud: pieces looked at", function()
	if not unlocked then
		watch.Forget()
		return false
	end
	if HUD.InHand() then return true end
	local list, set = watch.due, watch.dueSet
	local from, changed, i = debugprofilestop(), false, watch.head
	while i <= watch.tail do
		local box = list[i]
		list[i] = nil
		i = i + 1
		if set[box] then
			set[box] = nil
			local moved, stayed = Show.Mover(box)
			if moved then changed = true end
			if stayed then Focus.Over(box, true) end
		end
		if debugprofilestop() - from >= watch.TURN then break end
	end
	Focus.Nest()   -- reads only the rects of the pieces updated here
	if i > watch.tail then watch.head, watch.tail = 1, 0 else watch.head = i end
	if changed then Plate.Dirty() end
	return watch.tail > 0
end)

-- Runs every SLOW seconds while Edit Mode is open and finds changes that have no event: what an addon's functions
-- return for its piece (away, active, ghost), a game frame that faded out, a housing shown or hidden, new frames inside
-- a piece with another strata or level, and a piece its addon moved or sized itself. It queues the pieces whose mover is
-- wrong, puts the movers above their pieces again (taking turns, TURN ms each time), and lays the names out again if a
-- piece moved (Plate.Moved).
watch.Slow = Shy.Clocked("hud: pieces looked at slowly", function()
	if not unlocked then
		watch.slow = false
		return
	end
	C_Timer.After(watch.SLOW, watch.Slow)
	if HUD.InHand() then return end
	local set = watch.dueSet
	for _, box in ipairs(boxes) do
		local m = box.mover
		if m and not set[box] then
			local on = MoverShown(box)
			if on ~= m:IsShown() or (on and not m.small and Extent(box) ~= m.round) then watch.Due(box) end
		end
	end
	local n = #boxes
	local from = debugprofilestop()
	for _ = 1, n do
		Focus.turn = Focus.turn % n + 1
		local box = boxes[Focus.turn]
		if box.mover and box.mover:IsShown() then Focus.Over(box, true) end
		if debugprofilestop() - from >= watch.TURN then break end
	end
	Focus.Nest(true)
	Plate.Moved()
end)

-- Queues `box` when `frame` is shown or hidden, and with `sized` also when its size changes. Blizzard's frames, adopted
-- ones (`foreign`) and scriptless ones get hooks on their methods instead of scripts: in combat the engine refuses
-- Blizzard's SetShown and SetSize calls with secret values on a frame that has an addon's script.
watch.hooked = setmetatable({}, { __mode = "k" })
function watch.Listen(frame, box, sized, foreign)
	local over = watch.hooked[frame]
	if over then
		for i = 1, #over do
			if over[i] == box then return end
		end
		over[#over + 1] = box
		return
	end
	if InCombatLockdown() and frame:IsProtected() then return end
	local noScript = foreign or owners[frame] ~= nil or (Shy.IsScriptless and Shy.IsScriptless(frame))
		or (box.foreign ~= nil and frame:IsProtected())
	if not noScript and not frame.HookScript then return end
	over = { box }
	watch.hooked[frame] = over
	local function Due()
		if not unlocked then return end
		for i = 1, #over do watch.Due(over[i]) end
	end
	if noScript then
		if type(frame.Show) == "function" then hooksecurefunc(frame, "Show", Due) end
		if type(frame.Hide) == "function" then hooksecurefunc(frame, "Hide", Due) end
		if type(frame.SetShown) == "function" then hooksecurefunc(frame, "SetShown", Due) end
		if sized then
			if type(frame.SetSize) == "function" then hooksecurefunc(frame, "SetSize", Due) end
			if type(frame.SetWidth) == "function" then hooksecurefunc(frame, "SetWidth", Due) end
			if type(frame.SetHeight) == "function" then hooksecurefunc(frame, "SetHeight", Due) end
		end
	else
		frame:HookScript("OnShow", Due)
		frame:HookScript("OnHide", Due)
		if sized then frame:HookScript("OnSizeChanged", Due) end
	end
end
function watch.Hook(box)
	if box.mover then watch.Listen(box.foreign or box, box, box.foreign ~= nil, box.foreign ~= nil) end
end

-- Queues the pieces with emptyFn when the target, focus, pet or group changes.
watch.unit = CreateFrame("Frame")
watch.unit:SetScript("OnEvent", Shy.Clocked("hud: a unit came or went", function()
	for _, box in ipairs(boxes) do
		if box.emptyFn and not box.foreign then watch.Due(box) end
	end
end))
watch.UNITS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "GROUP_ROSTER_UPDATE" }
function watch.Units(on)
	local f = watch.unit
	for _, event in ipairs(watch.UNITS) do
		if on then f:RegisterEvent(event) else f:UnregisterEvent(event) end
	end
	if on then
		f:RegisterUnitEvent("UNIT_PET", "player")
		f:RegisterUnitEvent("UNIT_TARGET", "target")
	else
		f:UnregisterEvent("UNIT_PET")
		f:UnregisterEvent("UNIT_TARGET")
	end
end

for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED", "SHY_HUD_SCALED" }) do
	Shy:On(event, function(box) watch.Due(type(box) == "table" and box or nil) end)
end
for _, event in ipairs({ "SHY_HUD_PLACES", "SHY_HUD_RELAID" }) do
	Shy:On(event, function() watch.Due(nil) end)
end

-- watch.run fades the outlines in over LINE.FADE seconds when Edit Mode opens, and flashes the piece HUD.OpenAt goes to.
watch.FLASH = { ON = 0.18, TIMES = 2 }   -- seconds a flash is on (and off), and how many flashes
function watch.Fade(k)
	Plate.fade = k
	Plate.Dims()
	Plate.layer:SetAlpha(k)
end
watch.runner = CreateFrame("Frame")
watch.run = Shy.Driver(watch.runner, "hud: lines come up", function(elapsed)
	if watch.fade then
		watch.fade = watch.fade + elapsed
		local k = math.min(1, watch.fade / LINE.FADE)
		if k >= 1 then watch.fade = nil end
		watch.Fade(k)
	end
	local flash = watch.flash
	if flash then
		flash.at = flash.at + elapsed
		local step = math.floor(flash.at / watch.FLASH.ON)
		if HUD.InHand() then
			watch.flash = nil   -- the drag uses `seat` now, so it isn't hidden here
		elseif step >= 2 * watch.FLASH.TIMES - 1 then
			watch.flash = nil
			guides.Lit(seat, false)
		elseif step ~= flash.step then
			flash.step = step
			local left, bottom, width, height = Rect(Face(flash.box))
			if step % 2 == 0 and left then Mark(seat, left, bottom, width, height, flash.words) else guides.Lit(seat, false) end
		end
	end
	return watch.fade ~= nil or watch.flash ~= nil
end)

-- A click on the world ends the pick.
watch:SetScript("OnEvent", function(_, _, button)
	if button ~= "LeftButton" or not selected or HUD.InHand() then return end
	if GetMouseFoci()[1] == WorldFrame then Select(nil) end
end)

-- A window can be dragged partly off the screen, but REACH units of its width and height stay on it, and its top edge
-- always does, so you can still grab its header. The clamp insets shrink the rect the engine keeps on the screen.
-- Positive left and bottom and negative right insets shrink it.
local REACH = 96
local function Reach(box)
	if Hand.slack[box] then return Hand.Slacken(box) end
	local w, h = box:GetWidth(), box:GetHeight()
	if issecretvalue(w) or issecretvalue(h) then return end
	local across, down = math.max(0, w - REACH), math.max(0, h - REACH)
	local top = 0
	-- A window that can open above its header has the header at either end, so it gives the insets (UI.WindowFold).
	if box.headClamp then top, down = box.headClamp(h) end
	box:SetClampRectInsets(across, -across, top, down)
end

-- Boxes whose home depends on another frame (def.follow). There is no event when that frame moves, for example when the
-- game lays its frames out or a panel grows, so one ticker asks for all homes every half second.
local follow = { every = 0.5 }

function follow.Near(a, b)
	if not (a and b) or a[1] ~= b[1] or a[2] ~= b[2] then return false end
	return math.abs(a[3] - b[3]) < 0.05 and math.abs(a[4] - b[4]) < 0.05
end

function HUD.Follow()
	for _, box in ipairs(boxes) do
		if box.followFn and not box.homeTaken then
			local point = box.followFn()
			if point and not follow.Near(box.defaultPoint, point) then
				box.defaultPoint = point
				HUD.Apply(box)
			end
		end
	end
end

-- Call this after laying out the whole screen, for example when another layout is applied. It runs what would otherwise
-- wait a frame, so the screen is drawn only once in its new shape: the bars, then the housings, then SHY_SETTLED.
function HUD.Settled()
	if Shy.Bars and Shy.Bars.Flush then Shy.Bars.Flush() end
	if Shy.Housings and Shy.Housings.Measure then Shy.Housings.Measure() end
	Shy:Fire("SHY_SETTLED")
end

-- The addon that makes a piece, even through one of ShyCore's kits like UI.Window. Only for HUD.Create and HUD.Adopt,
-- because it starts at stack level 3, their caller.
local function MadeBy()
	for level = 3, 6 do
		local addon = Shy.AddonOf(level)
		if addon ~= "ShyCore" then return addon end
	end
	return "ShyCore"
end

-- The pieces of the column at the top of the screen (Top.lua): box -> def.top. Not a field on the box, because some
-- boxes use a `top` field for something else.
local columned = setmetatable({}, { __mode = "k" })
function HUD.TopOf(box)
	return columned[box]
end
function HUD.Count()
	return #boxes
end

function HUD.Create(def)
	local box = CreateFrame("Frame", def.name, UIParent)
	box.id, box.title, box.defaultPoint, box.shownFn = def.id, def.title, def.point, def.shown
	box.comes = def.comes == true or nil
	if def.sample then HUD.Sample(box, def.sample, true) end
	if def.follow then
		box.followFn = def.follow
		box.defaultPoint = def.follow() or def.point
		if not follow.ticker then
			follow.ticker = C_Timer.NewTicker(follow.every, Shy.Clocked("hud: homes that follow", function() HUD.Follow() end))
			-- The minimap does have an event, so its followers don't wait for the ticker.
			Shy:On("SHY_MINIMAP_PLACED", HUD.Follow)
		end
	end
	box.awayFn = def.away
	box.secure, box.inCombat = def.secure, def.inCombat
	box.hang, box.window = def.hang, def.window
	-- Every window can be docked, unless it is made with `dock = false`.
	box.dock = def.window and (def.dock or (def.dock ~= false and {} or nil)) or def.dock or nil
	box.host = def.host
	box.stack = def.stack == true or nil
	box.bars = def.bars == true or nil
	-- Not joined to the housing of a bar it is docked to (Housings.Apart).
	box.apart = def.apart == true or nil
	box.over = def.over == true or nil
	box.housed = def.housed == true or nil
	box.seatless = def.seat == false or nil
	box.nodock = def.nodock == true or nil
	made = made + 1
	seq.made[box] = made
	box.toggle, box.dockedFn, box.fitFn, box.switch, box.greyFn = def.toggle, def.docked, def.fit, def.switch, def.grey
	box.group, box.extent = def.group, def.extent
	box.grip, box.free, box.grab, box.claimFn = def.grip, def.free, def.grab, def.claims
	box.placeFn, box.carryFn = def.place, def.carry
	columned[box], box.madePoint = def.top, def.point   -- madePoint stays as made; defaultPoint can change
	box.emptyFn = def.empty or (def.top and def.top.empty) or nil
	box:SetSize(def.width, def.height)
	box.madeWidth = def.width
	box:SetFrameStrata(def.strata or "MEDIUM")
	box:SetClampedToScreen(def.place == nil)   -- with def.place its addon decides where it goes
	box:SetMovable(true)   -- for StartMoving (StartDrag)
	if box.window then
		-- Like the game's windows, it comes to the front of its strata when it opens or is clicked.
		box:SetToplevel(true)
		windows[#windows + 1] = box
		windows.stale = true
		Reach(box)
		box:HookScript("OnSizeChanged", Reach)
		-- When a docked window opens it goes after the pieces already on that side. When it closes, the ones after it
		-- move up.
		box:HookScript("OnShow", function(self)
			opened = opened + 1
			seq.opened[self] = opened
			HUD.WindowsChanged()
			if DockSide(self) then HUD.Apply(self) end
		end)
		box:HookScript("OnHide", function(self)
			HUD.WindowsChanged()
			local host = self.dockedOn and RawHost(self)
			if host then Follow(host) end
		end)
	else
		Mover(box)
	end
	boxes[#boxes + 1] = box
	if box.id ~= nil and not Edge.byId[box.id] then Edge.byId[box.id] = box end
	box.addon = def.addon or MadeBy()
	if watch.placed[box.id] then watch.Placed(box) end
	HUD.Apply(box)
	HUD.Update(box)
	if def.shows and Shy.Visible then Shy.Visible.Piece(box, def.shows) end
	if def.top and Shy.Top and Shy.Top.Created then Shy.Top.Created(box) end
	if Shy.Chrome then Shy.Chrome.Apply(box) end
	-- Edit Mode hooks all pieces when it opens. One made after that is hooked here.
	if unlocked then watch.Hook(box) end
	watch.Due(box)
	return box
end

-- Adds a box to the list of windows. HUD.Create does that already, so this is for other boxes, like the proxy
-- HUD.GripFrame makes for a game window. A piece that puts something above the game's frames, like a drawer's handle,
-- asks HUD.OverWindow or HUD.WindowOn and hides it where a window is, or it would take that window's clicks.
function HUD.Window(box)
	for _, each in ipairs(windows) do
		if each == box then return end
	end
	windows[#windows + 1] = box
	HUD.WindowsChanged()
end

-- Call this when a window was shown or hidden. Boxes from HUD.Create do it themselves.
function HUD.WindowsChanged()
	windows.stale = true
end

-- The windows that show now. The list is kept until HUD.WindowsChanged or for KEEP seconds, since some callers ask on
-- every mouse move.
local function Showing()
	local seen, now = windows.seen, GetTime()
	if windows.stale or now - windows.at > windows.KEEP then
		wipe(seen)
		for _, box in ipairs(windows) do
			if Visible(box) then seen[#seen + 1] = box end
		end
		windows.stale, windows.at = false, now
	end
	return seen
end

-- Whether the mouse is over a window.
function HUD.OverWindow()
	local seen = Showing()
	for i = 1, #seen do
		local over = seen[i]:IsMouseOver()
		if not issecretvalue(over) and over == true then return true end
	end
	return false
end

-- Whether a window overlaps that rectangle, in UIParent units.
function HUD.WindowOn(left, bottom, right, top)
	local seen = Showing()
	for i = 1, #seen do
		local l, b, w, h = Rect(seen[i])
		if l and l < right and l + w > left and b < top and b + h > bottom then return true end
	end
	return false
end

-- Whether one of Shy's windows is open. It asks IsVisible, because a window parented to a game window (mail, vendor)
-- stays shown when that one closes. Adopted game windows don't count, because chat and the damage meter always show.
function HUD.AnyWindow()
	for _, box in ipairs(windows) do
		if not box.foreign and Visible(box) then return true end
	end
	return false
end

function HUD.Folded(box, on)
	on = on and true or nil
	if box.folded == on then return end
	box.folded = on
	Shy:Fire("SHY_HUD_FOLDED", box)
end

-- Whether a box that folds opens upwards: it is saved by its bottom, or its home is anchored by the bottom.
function HUD.OpensUp(box)
	if not box or box.leader then return false end
	local saved = Saved(box)
	if saved and saved.x then return saved.foot == true end
	if DockSide(box) then return false end
	local p = box.foreign and box.given or box.defaultPoint
	return type(p) == "table" and type(p[1]) == "string" and p[1]:find("^BOTTOM") ~= nil
end

-- Sets a box's size and places it and everything docked to it again. A folded box (foldTo) keeps its folded height, and
-- `height` is kept for when it opens. A `hang` box keeps its top edge, or its bottom if it was dropped low. An old saved
-- position with neither gets its top saved here.
function HUD.Resize(box, width, height)
	if box.foldTo and math.abs(height - box.foldTo) > 0.01 then
		box.foldOpen = height
		height = box.foldTo
	end
	local changed = math.abs(box:GetWidth() - width) > 0.01 or math.abs(box:GetHeight() - height) > 0.01
	box:SetSize(width, height)
	local saved = Saved(box)
	if box.hang and saved and saved.x and not saved.top and not saved.foot and box:GetTop() and not Busy(box) then
		saved.top = box:GetTop()
		if saved.ax then Edge.Keep(box, saved) end
		HUD.Apply(box)
	elseif box.hang and changed then
		HUD.Apply(box)
	elseif changed and box.window and not box.dockedOn and not Busy(box) then
		local l, _, w = Rect(box)
		if l and (l < -0.5 or l + w > UIParent:GetWidth() + 0.5 or box.across) then HUD.Apply(box) end
	end
	if changed then
		local host = box.dockedOn and RawHost(box)
		if host and not Busy(box) and not Hand.following[host] then Follow(host) end
		Follow(box)
		Shy:Fire("SHY_HUD_RESIZED", box)
	end
end

-- Drops the box ShyCore made for a game frame (`generic`), because an addon adopts the same frame now. The frame first
-- goes back to Blizzard's place and size, so the new box reads Blizzard's anchors.
local function Retire(box)
	box.retired = true
	for i, each in ipairs(boxes) do
		if each == box then
			table.remove(boxes, i)
			break
		end
	end
	if box.id ~= nil and Edge.byId[box.id] == box then
		Edge.byId[box.id] = nil
		for _, each in ipairs(boxes) do
			if each.id == box.id then
				Edge.byId[box.id] = each
				break
			end
		end
	end
	if box.mover then box.mover:Hide() end
	if selected == box then Select(nil) end
	box.activeFn = function() return false end
	if not Busy(box) then ApplyForeign(box) end
end

function HUD.Adopt(frame, def)
	local held = owners[frame]
	if held and held.generic then Retire(held) end
	-- The frame's global name is not a title a player should see.
	local title = def.title
	if (title == nil or title == frame:GetName()) and HUD.Frames and HUD.Frames.Title then title = HUD.Frames.Title(frame) end
	-- A proxy that forwards methods to the frame, so Shy's fields are never written to Blizzard's frame.
	local box = setmetatable({
		id = def.id, title = title, foreign = frame, activeFn = def.active, home = {},
		plain = def.plain, still = def.mover == false, editMode = def.editMode, generic = def.generic, ghost = def.ghost,
		vacant = def.vacant or (HUD.Frames and frame.itemFramePool ~= nil and HUD.Frames.Vacant) or nil,
		group = def.group or (HUD.Frames and HUD.Frames.Group and HUD.Frames.Group(frame)) or nil,
		extent = def.extent, seatless = def.seat == false or nil, bars = def.bars == true or nil, host = def.host or nil,
		scalable = def.scale == true, homeScale = frame:GetScale(),
		addon = def.addon or MadeBy(),
	}, { __index = function(proxy, key)
		local value = frame[key]
		if type(value) ~= "function" then return value end
		-- Looks the method up on each call, so a hook added later still runs.
		local forward = function(_, ...) return frame[key](frame, ...) end
		rawset(proxy, key, forward)
		return forward
	end })
	owners[frame] = box
	if def.sample then HUD.Sample(box, def.sample, true) end
	for i = 1, frame:GetNumPoints() do
		box.home[i] = { frame:GetPoint(i) }
		box.home[i].scale = frame:GetScale()
	end

	-- Once the player moves or resizes the frame in the game's Edit Mode, the game places it and the saved place here is
	-- dropped. Theirs: that is happening now. Taken: drops it.
	local function Theirs()
		return box.editMode and frame.isSelected == true and EditModeManagerFrame:IsEditModeActive()
	end
	local function Taken()
		local saved = Saved(box)
		if saved then
			saved.x, saved.y, saved.top = nil, nil, nil
			if saved.dockTo then saved.dock, saved.dockTo, saved.along = nil, nil, nil end
			Edge.Drop(saved)
		end
		Tidy(box)
		box.placed = nil
		if def.taken then def.taken(box) end
	end

	-- Keeps the anchors Blizzard sets in box.home, then puts the frame back where Shy has it.
	hooksecurefunc(frame, "ClearAllPoints", Shy.Clocked("hud: " .. tostring(def.id) .. " cleared by the game", function()
		if not box.applying and not box.retired then wipe(box.home) end
	end))
	hooksecurefunc(frame, "SetPoint", Shy.Clocked("hud: " .. tostring(def.id) .. " moved by the game", function(_, point, ...)
		if box.applying or box.retired then return end
		box.laid = (box.laid or 0) + 1   -- for HUD.Laid
		if Theirs() and Saved(box) and (Saved(box).x or Saved(box).dockTo) then Taken() end
		-- For a new scale Blizzard reads the frame's anchors and sets them again. If Shy placed the frame, those are
		-- Shy's anchors, so they aren't kept as its home.
		if not (box.rescaling and box.placed) then
			local entry = { point, ... }
			entry.scale = frame:GetScale()
			for i, each in ipairs(box.home) do
				if each[1] == point then
					table.remove(box.home, i)
					break
				end
			end
			box.home[#box.home + 1] = entry
		end
		Edge.Aside(box)
		HUD.Apply(box)
	end))
	if box.scalable then
		-- Edit Mode's SetScale calls SetScaleBase and then sets each anchor again for the new scale.
		if type(frame.SetScaleBase) == "function" then
			hooksecurefunc(frame, "SetScaleBase", function()
				if not box.applying then box.rescaling = true end
			end)
		end
		hooksecurefunc(frame, "SetScale", Shy.Clocked("hud: " .. tostring(def.id) .. " scaled by the game", function(_, scale)
			box.rescaling = false
			if box.applying or box.retired then return end
			local was = box.homeScale
			box.homeScale = scale
			local saved = Saved(box)
			if Theirs() and saved and saved.scale then saved.scale, box.scaled = nil, nil end
			-- A saved place is in the frame's scaled units, so it is converted to keep the same spot on the screen.
			if saved and saved.x and not saved.scale and was and was ~= scale then
				saved.x, saved.y = saved.x * was / scale, saved.y * was / scale
				if saved.top then saved.top = saved.top * was / scale end
				if saved.ax then saved.dx, saved.dy = saved.dx * was / scale, saved.dy * was / scale end
			end
			Edge.Aside(box)
			HUD.Apply(box)
		end))
	end
	if def.editMode and type(frame.OnDragStart) == "function" then
		-- Not every Edit Mode frame has OnDragStart (the objective tracker doesn't), and hooking a missing method errors.
		hooksecurefunc(frame, "OnDragStart", function()
			if not box.retired then Taken() end
		end)
	end
	if def.reset and type(frame.ResetToDefaultPosition) == "function" then
		hooksecurefunc(frame, "ResetToDefaultPosition", function()
			if not box.retired then def.reset(box) end
		end)
	end
	if not box.still then Mover(box) end
	boxes[#boxes + 1] = box
	if box.id ~= nil and not Edge.byId[box.id] then Edge.byId[box.id] = box end
	HUD.Apply(box)
	if def.shows and Shy.Visible then Shy.Visible.Piece(box, def.shows) end
	if def.top and Shy.Top and Shy.Top.Created then Shy.Top.Created(box) end
	if Shy.Chrome then Shy.Chrome.Apply(box) end
	if unlocked then watch.Hook(box) end
	watch.Due(box)
	return box
end

function HUD.Adopted(frame)
	return owners[frame]
end

-- Returns the frame of the piece or window that `frame` is or is inside of, or nil.
function HUD.PieceOver(frame)
	while frame and frame ~= UIParent do
		if owners[frame] then return frame end
		for _, list in ipairs({ boxes, windows }) do
			for _, box in ipairs(list) do
				if box == frame or box.foreign == frame then return frame end
			end
		end
		frame = frame:GetParent()
	end
end

-- The width and height the game's Edit Mode settings give the chat or the damage meter. nil for any other frame.
function HUD.GameSize(frame)
	if not (frame.system and frame.GetSettingValue) then return nil end
	local set, wide, tall = nil, nil, nil
	if frame.system == Enum.EditModeSystem.DamageMeter then
		set = Enum.EditModeDamageMeterSetting
		wide, tall = set.FrameWidth, set.FrameHeight
	elseif frame.system == Enum.EditModeSystem.ChatFrame then
		set = Enum.EditModeChatFrameDisplayOnlySetting
		wide, tall = set.Width, set.Height
	else
		return nil
	end
	local w, h = frame:GetSettingValue(wide), frame:GetSettingValue(tall)
	if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then return w, h end
end

-- Lets the player set the width and height of a Blizzard frame (chat, the damage meter). They are saved as w and h in
-- the entry of the box that owns the frame, and set again whenever Blizzard sizes the frame. Resizing it in the game's
-- Edit Mode clears them. sized[frame] keeps the size the game gave it.
function HUD.Sized(frame)
	if sized[frame] then return end
	local own = {}
	own.w, own.h = frame:GetSize()
	sized[frame] = own
	hooksecurefunc(frame, "SetSize", Shy.Clocked("hud: " .. (frame:GetName() or "a frame") .. " sized by the game", function(_, w, h)
		local box = owners[frame]
		if not box or box.applying or box.retired then return end
		if type(w) ~= "number" or type(h) ~= "number" or issecretvalue(w) or issecretvalue(h) then return end
		local saved = Saved(box)
		if saved and saved.w and box.editMode and frame.isSelected == true and EditModeManagerFrame:IsEditModeActive() then
			saved.w, saved.h = nil, nil
			Tidy(box)
			saved = Saved(box)
		end
		-- Blizzard changes one of the two and passes the frame's current value for the other. That one can be Shy's: the
		-- saved size, the size its home gives it, a height shortened by HUD.Lift, or the height from HUD.Tall. Such a
		-- value must not be kept as the game's size.
		local given = box.givenSize
		local keptW = saved and saved.w or (given and given[1])
		local keptH = saved and saved.w and saved.h or (given and given[2])
		local lift = box.lift or 0
		local short = lift > 0 and math.abs(h - ((keptH or own.h) - lift)) <= 0.5
		local stood = box.tallAs ~= nil and math.abs(h - (box.tallAs - lift)) <= 0.5
		if not keptW or math.abs(w - keptW) > 0.5 then own.w = w end
		if not short and not stood and (not keptH or math.abs(h - keptH) > 0.5) then own.h = h end
		-- The game may also really choose the same size as Shy's. Its Edit Mode settings tell which it is.
		local setW, setH = HUD.GameSize(frame)
		if setW then own.w, own.h = setW, setH end
		HUD.Apply(box)
	end))
	local box = owners[frame]
	if box then HUD.Apply(box) end
end

-- The width and height of a HUD.Sized frame, not counting HUD.Tall: the player's, else its home's, else the game's. In
-- the frame's units. nil for a frame without HUD.Sized.
function HUD.KeptSize(box)
	local own = box and box.foreign and sized[box.foreign]
	if not own then return nil end
	local saved, given = Saved(box), box.givenSize
	if saved and saved.w and saved.h then return saved.w, saved.h end
	if given then return given[1], given[2] end
	return own.w, own.h
end

-- HUD.Tall(box, height) gives a HUD.Sized frame another height without saving it, like the damage meter as high as its
-- bars. In the frame's units. nil goes back to its normal height. In combat it waits until combat ends.
-- If the player drags the height while this is set, Grip.lua doesn't save it. It fires "SHY_HUD_TALL" (box, height)
-- instead, and the addon that called this decides what to do.
do
	local wants = {}   -- box -> the height asked for in combat (false: nil)
	local events = CreateFrame("Frame")
	events:SetScript("OnEvent", function(self, event)
		self:UnregisterEvent(event)
		for box, height in pairs(wants) do
			wants[box] = nil
			HUD.Tall(box, height or nil)
		end
	end)
	function HUD.Tall(box, height)
		if not (box and box.foreign and sized[box.foreign]) or box.retired then return end
		if InCombatLockdown() then
			wants[box] = height or false
			events:RegisterEvent("PLAYER_REGEN_ENABLED")
			return
		end
		wants[box] = nil
		local was = box.tallAs
		if was == height or (was and height and math.abs(was - height) < 0.01) then return end
		box.tallAs = height
		HUD.Apply(box)
	end
end

-- Raises the bottom edge of an adopted frame by `units` while its top stays, so it gets shorter for a while. 0 ends it.
-- The chat window makes room for its edit box like this. Nothing is saved, and it stays in effect wherever the frame is
-- placed. In the frame's units.
--   foot   called once, for moving what is drawn below the frame's new bottom edge (the chat's panel). It runs after the
--          frame is lifted and before the pieces docked to it are placed. In any other order they would measure a panel
--          and a frame that don't match, and a bar docked under the panel could jump to its top.
function HUD.Lift(box, units, foot)
	local frame = box.foreign
	units = math.max(0, math.floor((units or 0) + 0.5))
	if not frame or (box.lift or 0) == units then
		if foot then foot() end
		return
	end
	-- If only the game places the frame, its anchors are read again when a lift starts. The game may have moved it without
	-- the hooks noticing.
	if units > 0 and (box.lift or 0) == 0 and not box.placed and not box.lifted and not box.sunk then
		local now = {}
		for i = 1, frame:GetNumPoints() do
			now[i] = { frame:GetPoint(i) }
			now[i].scale = frame:GetScale()
		end
		if #now > 0 then
			box.home = now
			box.homeScale = frame:GetScale()
		end
	end
	-- Without HUD.Sized, the size from before the lift has to be kept to restore it.
	if units > 0 and (box.lift or 0) == 0 and not sized[frame] then
		local w, h = frame:GetSize()
		if type(w) == "number" and type(h) == "number" and not issecretvalue(w) and not issecretvalue(h) then
			box.unlifted = { w = w, h = h }
		end
	end
	box.lift = units
	if not foot then return HUD.Apply(box) end
	-- If it can't be moved now, HUD.Apply queues it.
	if Busy(box) then
		HUD.Apply(box)
		return foot()
	end
	ApplyForeign(box)
	foot()
	-- A docked frame is placed by its panel's edges, which `foot` has just moved.
	if DockSide(box) and box ~= dragging then HUD.Apply(box) elseif Follow then Follow(box) end
end

-- Reads the home of an adopted frame again from its current anchors, if only the game has placed it. The game can move
-- a frame without the hooks noticing, like chat when the game lays its windows out after login. Without this, the next
-- HUD.Apply would move it back.
function HUD.Settle(box)
	local frame = box and box.foreign
	if not frame then return end
	if not (box.placed or box.lifted or box.sunk or box.given or (box.lift or 0) > 0) then
		local now = {}
		for i = 1, frame:GetNumPoints() do
			now[i] = { frame:GetPoint(i) }
			now[i].scale = frame:GetScale()
		end
		if #now > 0 then
			box.home = now
			box.homeScale = frame:GetScale()
		end
	end
	HUD.Apply(box)
end

-- Anchors an Edit Mode frame where the game would. The arguments after `frame` are SetPoint's. Use this instead of
-- frame:SetPoint, which also writes fields the game's layout code reads later. Written by an addon they are tainted,
-- and the game's protected calls are then blocked in combat. An adopted frame that Shy has placed stays there, and only its
-- home changes. Not in combat for a protected frame.
function HUD.AnchorGame(frame, point, to, toPoint, x, y)
	local box = owners[frame]
	if box then
		box.home = { { point, to, toPoint, x, y, scale = box.homeScale } }
		box.laid = (box.laid or 0) + 1
	end
	if not (box and (box.placed or DockSide(box))) then
		if frame.ClearAllPointsBase and frame.SetPointBase then
			frame:ClearAllPointsBase()
			frame:SetPointBase(point, to, toPoint, x, y)
		else
			frame:ClearAllPoints()
			frame:SetPoint(point, to, toPoint, x, y)
		end
	end
	if box then HUD.Apply(box) end
end

-- How far HUD.Lift has raised a frame's bottom edge now, in UIParent units. Code that measures the frame to dock
-- something to it takes this off again, because a lift is only temporary.
function HUD.Lifted(frame)
	local box = owners[frame]
	if not box or (box.lift or 0) == 0 then return 0 end
	return box.lift * Scaled(box)
end

function HUD.IsSized(frame)
	return sized[frame] ~= nil
end

local housings = setmetatable({}, { __mode = "k" })   -- game frame -> the region its panel covers
local onScreen = setmetatable({}, { __mode = "k" })   -- game frame -> the region of it that stays on the screen
local clampHooked = setmetatable({}, { __mode = "k" })

-- Clamps a frame to the screen by its region in onScreen instead of its whole rect. The insets are the distance from
-- the frame's edges to the region's, in the frame's units.
local function ClampTo(frame)
	if Hand.slack[frame] then return Hand.Slacken(frame) end
	local region = onScreen[frame]
	if not region then
		frame:SetClampRectInsets(0, 0, 0, 0)
		return
	end
	local fl, fb, fr, ft = frame:GetLeft(), frame:GetBottom(), frame:GetRight(), frame:GetTop()
	local rl, rb, rr, rt = region:GetLeft(), region:GetBottom(), region:GetRight(), region:GetTop()
	if not (fl and fb and fr and ft and rl and rb and rr and rt) then return end
	if issecretvalue(fl) or issecretvalue(fb) or issecretvalue(fr) or issecretvalue(ft)
		or issecretvalue(rl) or issecretvalue(rb) or issecretvalue(rr) or issecretvalue(rt) then return end
	local k = region:GetEffectiveScale() / frame:GetEffectiveScale()
	frame:SetClampRectInsets(rl * k - fl, rr * k - fr, rt * k - ft, rb * k - fb)
end

function HUD.KeepOnScreen(frame, region)
	local was = onScreen[frame]
	onScreen[frame] = region or nil
	if region and not clampHooked[frame] then
		clampHooked[frame] = true
		if owners[frame] ~= nil or (Shy.IsScriptless and Shy.IsScriptless(frame)) then
			if type(frame.SetSize) == "function" then hooksecurefunc(frame, "SetSize", ClampTo) end
			if type(frame.SetWidth) == "function" then hooksecurefunc(frame, "SetWidth", ClampTo) end
			if type(frame.SetHeight) == "function" then hooksecurefunc(frame, "SetHeight", ClampTo) end
		else
			frame:HookScript("OnSizeChanged", ClampTo)
		end
	end
	if region or was then ClampTo(frame) end
end

-- Dragging off the screen with Shift:
-- Normally a whole piece stays on the screen, of a window only a part (Reach), and a game frame as the game clamps it.
-- With Shift held, only KEEP units have to stay on it. The piece stays there after the drop (saved.off) until it is
-- dragged without Shift.
-- Hand.Slacken sets those loose clamp insets on a frame.
function Hand.Slacken(frame)
	local w, h = frame:GetWidth(), frame:GetHeight()
	if issecretvalue(w) or issecretvalue(h) then return end
	local across, down = math.max(0, w - KEEP), math.max(0, h - KEEP)
	frame:SetClampRectInsets(across, -across, -down, down)
end

-- Adds the frames inside `frame` that are clamped to the screen themselves to `list`, `deep` levels down. The damage
-- meter's window is one: it would hold the meter's frame back.
Hand.DEEP = 2
function Hand.Clamped(frame, list, deep)
	local kids = { frame:GetChildren() }
	for i = 1, #kids do
		local kid = kids[i]
		if Shy.CanReach(kid) then
			local clamped = kid:IsClampedToScreen()
			if not issecretvalue(clamped) and clamped == true and not (kid:IsProtected() and InCombatLockdown()) then
				list[#list + 1] = kid
			end
			if deep > 1 then Hand.Clamped(kid, list, deep - 1) end
		end
	end
	return list
end

-- Loosens a piece's clamping (`on`) or restores it.
--   box.slack           the frames that were loosened for it; empty if none was clamped
--   Hand.slack[frame]   the insets that frame had before, or true for one of Shy's boxes
function Hand.Loose(box, on)
	on = on and true or false
	if not on and not box.slack then return end
	local frame = box.foreign or box
	if Busy(box) then return end
	if on then
		local held = box.slack
		if not held then
			held = {}
			local clamped = frame:IsClampedToScreen()
			if not box.foreign or (not issecretvalue(clamped) and clamped == true) then held[1] = frame end
			Hand.Clamped(frame, held, Hand.DEEP)
			for i = #held, 1, -1 do
				local f = held[i]
				local l, r, t, b = f:GetClampRectInsets()
				if issecretvalue(l) or issecretvalue(r) or issecretvalue(t) or issecretvalue(b) then
					table.remove(held, i)
				elseif not Hand.slack[f] then
					Hand.slack[f] = (f == frame and not box.foreign) or { l, r, t, b }
				end
			end
			box.slack = held
		end
		for i = 1, #held do Hand.Slacken(held[i]) end
		return
	end
	local held = box.slack
	box.slack = nil
	for i = 1, #held do
		local f = held[i]
		local was = Hand.slack[f]
		Hand.slack[f] = nil
		if onScreen[f] then
			ClampTo(f)
		elseif type(was) == "table" then
			f:SetClampRectInsets(was[1], was[2], was[3], was[4])
		elseif box.window then
			Reach(box)
		else
			f:SetClampRectInsets(0, 0, f == box and Edge.Column(box) or 0, 0)
		end
	end
end

-- Runs when Shift changes during a drag, for the piece and its riders.
function Hand.Shift(box, on)
	Hand.Loose(box, on)
	for _, rider in ipairs(driver.riders or {}) do Hand.Loose(rider, on) end
end

-- After a drop. A piece dropped partly off the screen with Shift held gets saved.off, which HUD.Apply reads. All other
-- pieces are clamped again.
function Hand.Landed(box)
	local off = false
	if IsShiftKeyDown() and not box.docking and not box.stays and not box.homing then
		local l, b, w, h = Rect(box)
		off = l ~= nil and (l < 0 or b < 0 or l + w > UIParent:GetWidth() or b + h > UIParent:GetHeight())
	end
	local saved = Saved(box)
	if off then
		saved = Keep(box)
		saved.off = true
	elseif saved then
		saved.off = nil
	end
	Hand.Loose(box, off)
	for _, other in ipairs(boxes) do
		if other ~= box and other.slack then
			local kept = Saved(other)
			if not (kept and kept.off) then Hand.Loose(other, false) end
		end
	end
end

-- Pieces whose body opens above their header when there is no room below (HUD.Turns): box -> { region, tall, up }.
local turning = setmetatable({}, { __mode = "k" })
local TURN_STAY = 24   -- it turns back only with this much extra room, so it doesn't flicker at the limit

-- Returns whether its body is above the header now. `say` fires SHY_HUD_TURNED if that changed, for a drag. Otherwise
-- the caller is its addon, which places it itself.
local function Turn(box, say)
	local t = box and turning[box]
	if not t then return false end
	local _, bottom, _, height = Rect(t.region)
	if bottom then
		local up
		if box.standsUp then
			-- standsUp: its body is above the header whenever there is room.
			up = bottom + height + t.tall() <= UIParent:GetHeight() - (t.up and 0 or TURN_STAY)
		else
			up = bottom - t.tall() < (t.up and TURN_STAY or 0)
		end
		if up ~= t.up then
			t.up = up
			if say then Shy:Fire("SHY_HUD_TURNED", box, up) end
		end
	end
	return t.up
end

-- region: the header. tall(): the height of the body in UIParent units. No region ends it.
function HUD.Turns(box, region, tall)
	local was = turning[box]
	turning[box] = region and { region = region, tall = tall, up = was and was.up or false } or nil
	if box.foreign then HUD.KeepOnScreen(box.foreign, region) end
end

-- Runs on every step of a drag.
function HUD.DragTurn(box)
	if turning[box] then Turn(box, true) end
end

function HUD.TurnedUp(box)
	return Turn(box, false)
end

-- Whether a housing's region got other anchor offsets since the last call. A piece docked to it is anchored to the frame
-- behind it with those offsets added (HUD.HangFrom), so it has to be placed again.
function Hand.Relaid(region)
	local kept = Hand.laid[region]
	if not kept then
		kept = { 0, 0, 0, 0, 0 }
		Hand.laid[region] = kept
	end
	local n = region:GetNumPoints()
	local changed = kept[1] ~= n
	kept[1] = n
	for i = 1, 2 do
		local x, y, _
		if i <= n then _, _, _, x, y = region:GetPoint(i) end
		if issecretvalue(x) or issecretvalue(y) or type(x) ~= "number" or type(y) ~= "number" then x, y = 0, 0 end
		if kept[2 * i] ~= x or kept[2 * i + 1] ~= y then changed = true end
		kept[2 * i], kept[2 * i + 1] = x, y
	end
	return changed
end

-- Sets the panel that is drawn around a game frame. Other pieces dock to its edges instead of the frame's while it
-- shows. nil removes it. Call it again after laying the panel out differently.
function HUD.SetHousing(frame, region)
	local was = housings[frame]
	housings[frame] = region
	local relaid = region ~= nil and Hand.Relaid(region)
	local box = HUD.Adopted(frame)
	if not box then return end
	watch.Due(box)   -- its outline goes around the housing
	-- The same housing with another layout: place what is docked to it again.
	if was == region and relaid and Follow then Follow(box) end
	-- Another housing: place the piece too, since it docks by its housing's edges.
	if was == region or not Follow then return end
	if DockSide(box) and box ~= dragging then HUD.Apply(box) else Follow(box) end
end

-- The panel's region, or nil while it is hidden.
function HUD.HousingOf(frame)
	local region = housings[frame]
	if region and region:IsShown() then return region end
	return nil
end

-- Makes several game frames in one panel a block, like the action bars in their housing. Other pieces dock to the
-- panel's edges, line up with them and follow it when it grows. Between each other the frames still count as single
-- pieces, and each keeps its outline and handles.
--   region   the panel
--   frames   the game frames in it. The first one is the lead: pieces dock to it, the others can't be docked to. nil or
--            an empty list ends the block. The caller has to do that when the panel is hidden for good.
--   title    the panel's name in the text for a seat ("under the action bars")
-- Call it whenever the frames in the panel change. A call that changes nothing costs little.
function HUD.SetBlock(region, frames, title)
	local blocks, panels = Hand.blocks, Hand.panels
	local n = frames and #frames or 0
	local old = panels[region]
	if not old and n == 0 then return end
	if old and old.n == n and old.title == title and old.lead == frames[1] then
		local same = true
		for i = 1, n do
			if blocks[frames[i]] ~= old then same = false end
		end
		if same then return end
	end
	local block = n > 0 and { region = region, lead = frames[1], title = title, n = n } or nil
	local touched = {}
	if old then
		for frame, was in pairs(blocks) do
			if was == old then blocks[frame], touched[frame] = nil, true end
		end
	end
	for i = 1, n do blocks[frames[i]], touched[frames[i]] = block, true end
	panels[region] = block
	-- Places the pieces docked to these frames again, because they are anchored to the panel now, or no longer.
	if dragging then return end
	for _, box in ipairs(boxes) do
		local by = box.dockedBy
		if by and by.foreign and touched[by.foreign] and DockSide(box) then HUD.Apply(box) end
	end
end

-- The region `box` should measure when it is sized to `other`: the panel if `other` is in a block, else its face.
function HUD.FaceFor(other, box)
	local block = Hand.Block(other, box)
	return block and block.region or Face(other)
end

-- Whether a docked piece is anchored to the right region of its host: the host's face or its housing. False if the
-- housing was shown or hidden after the piece was placed.
function HUD.HungRight(box)
	local by = box.dockedBy
	if not by or box:GetNumPoints() ~= 1 then return true end
	local _, to = box:GetPoint(1)
	if issecretvalue(to) then return true end
	-- HangFrom returns the frame that is anchored to when a face is not a frame itself.
	if to == HUD.HangFrom(box, HostFace(by, box)) then return true end
	local plain = by.foreign and (HUD.HousingOf(by.foreign) or by.foreign) or Face(by)
	return to ~= HUD.HangFrom(box, plain) and not (Shy.Housings and Shy.Housings.Is(to))
end

-- Returns the region of the block a frame is in and the block's lead frame, or nil.
function HUD.BlockOf(frame)
	local block = Hand.blocks[frame]
	if block then return block.region, block.lead end
	return nil
end

-- The mouse scripts of a header made with HUD.DragHandle. handle.shyDrags is its box.
local Header = {}
Header.Down = Shy.Clocked("hud: a header pressed", function(handle, button)
	local box = handle.shyDrags
	box.wasDragged = false
	if button ~= "LeftButton" or Busy(box) then return end
	if Held(box) then
		if HUD.OnLocked then HUD.OnLocked(box) end
		return
	end
	Press(box)
end)
Header.Up = Shy.Clocked("hud: a header let go", function(_, button)
	if button == "LeftButton" then StopDrag() end
end)
-- Handles a left press on something that drags a box outside Edit Mode: a frame given to HUD.Manage, or the box's drag
-- handle (Grip.lua). It becomes a drag once the mouse moves (UI.Pull). In Edit Mode the mover does the dragging, so
-- nothing happens here. A locked box shows its padlock (Grip.lua). Returns whether the press was taken.
function Header.Take(box)
	box.wasDragged = false
	if box.still or box.carried then return false end
	-- For a box that is led by another piece, that piece is moved, so its lock counts.
	local held = Lead(box)
	if unlocked or not Active(box) or Busy(held) then return false end
	if Held(held) then
		if HUD.OnLocked then HUD.OnLocked(held) end
		return false
	end
	Press(box)
	return true
end

function HUD.DragHandle(box, handle)
	-- You can move it by its header at any time, so Edit Mode shows no mover for it and doesn't open it (MoverShown,
	-- HUD.Update).
	box.ownDrag = true
	if box.mover then box.mover:Hide() end
	handle:EnableMouse(true)
	handle.shyDrags = box
	handle:SetScript("OnMouseDown", Header.Down)
	handle:SetScript("OnMouseUp", Header.Up)
	-- The gamepad cursor skips the header, but not the buttons and tabs on it.
	Shy.UI.PadSkip(handle, true)
end

-- Lets a button on a window's title bar also drag the window. A click still works. After a drag, HUD.WasDragged(box) is
-- true in the control's click handler, which then has to do nothing. Call this after setting the control's scripts.
function HUD.Carry(box, control)
	local held = false
	control:HookScript("OnMouseDown", function(_, button)
		box.wasDragged = false
		if button ~= "LeftButton" or Busy(box) or Held(box) then return end
		held = true
		Press(box)
	end)
	control:HookScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" then return end
		held = false
		StopDrag()
	end)
	-- A dragged frame sometimes gets no OnMouseUp (see StartDrag). Its script is called here then, so the control doesn't
	-- keep looking pressed.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if moved ~= box or not held then return end
		local up = control:GetScript("OnMouseUp")
		if up then up(control, "LeftButton") end
	end)
end

-- The same for an edit box, like a search box on a title bar. A cover lies over it until it has focus: a click on the
-- cover focuses the edit box, a drag moves the window. With focus the cover is hidden, so the mouse can select text.
-- `over` is a bigger region for the cover, if the edit box is inside one. Call this after setting the edit box's focus
-- scripts. Returns the cover.
function HUD.CarryEdit(box, edit, over)
	local cover = CreateFrame("Button", nil, edit)
	cover:SetAllPoints(over or edit)
	cover:SetFrameLevel(edit:GetFrameLevel() + 2)
	cover:SetScript("OnClick", function(_, button)
		if button == "LeftButton" and not HUD.WasDragged(box) then edit:SetFocus() end
	end)
	HUD.Carry(box, cover)
	edit:HookScript("OnEditFocusGained", function() cover:Hide() end)
	edit:HookScript("OnEditFocusLost", function() cover:Show() end)
	cover:SetShown(not edit:HasFocus())
	return cover
end

-- The function that opens each frame's right-click menu. The gamepad's X button opens the same menu through HUD.MenuOf.
-- An addon that handles a frame's right click itself has to register the function with HUD.MenuOn(frame, open).
local menus = setmetatable({}, { __mode = "k" })
function HUD.MenuOn(frame, open) menus[frame] = open end
-- The function of `at` or its nearest parent that has one, up to and including `stop`, or nil.
function HUD.MenuOf(at, stop)
	local f = at
	while f do
		local open = menus[f]
		if open then return open end
		if f == stop then return nil end
		f = f:GetParent()
	end
end

-- Lets a frame of a box drag it and open its menu with a right click.
--   frame   nil: the box
--   menu    function(root): rows for the menu, above the usual ones. false: only drag, for a frame that already has a
--           right click (a chat tab).
--   when    a function. While it returns false, neither works.
-- Clicks still reach the frame, because a press only becomes a drag once the mouse moves. Not for secure boxes, whose
-- buttons take the mouse.
function HUD.Manage(box, frame, menu, when)
	frame = frame or box
	if menu ~= false then box.menu = menu end
	if menu ~= false then
		menus[frame] = function()
			if unlocked or not Active(box) or (when and not when()) then return end
			OpenMenu(box, frame, menu)
		end
	end
	frame:EnableMouse(true)
	frame:HookScript("OnMouseDown", function(_, button)
		-- Another button during a press or drag isn't a new press. It is remembered, so releasing it opens no menu, even
		-- if the drag has ended by then.
		if button ~= "LeftButton" and (dragging or pending) then
			box.pressedOver = button
			return
		end
		box.wasDragged, box.pressedOver = false, nil
		if button ~= "LeftButton" or (when and not when()) then return end
		Header.Take(box)
	end)
	frame:HookScript("OnMouseUp", function(_, button)
		-- Has to be read before StopDrag.
		local carried = dragging ~= nil or box.pressedOver == button
		if box.pressedOver == button then box.pressedOver = nil end
		StopDrag()
		if button ~= "RightButton" or carried or menu == false or unlocked or not Active(box) then return end
		if when and not when() then return end
		OpenMenu(box, frame, menu)
	end)
end

-- Like HUD.Manage, but without dragging. For a window's contents, since a window is only moved by its header.
function HUD.Menu(box, frame, menu)
	menus[frame] = function()
		if unlocked or not Active(box) then return end
		OpenMenu(box, frame, menu)
	end
	frame:EnableMouse(true)
	frame:HookScript("OnMouseDown", function() box.wasDragged = false end)
	frame:HookScript("OnMouseUp", function(_, button)
		if button ~= "RightButton" or unlocked or not Active(box) then return end
		OpenMenu(box, frame, menu)
	end)
end

-- Opens a menu for one row inside a piece, next to the row, which looks pressed until it closes. menu(root) adds the
-- row's entries. They can start with a title that names the row.
function HUD.RowMenu(box, row, menu)
	OpenMenu(box, row, menu, row)
end
-- Opens the box's full menu from a button in the piece, like the cog in a header.
function HUD.ButtonMenu(box, button)
	OpenMenu(box, button)
end

function HUD.WasDragged(box)
	return box.wasDragged == true
end

-- Sets the height of the column above a box that is the column's bottom piece, in the box's units. Call it when that
-- changes. If you placed the column yourself, its top stays where it is and on the screen while it grows or shrinks.
-- Returns whether the box was placed again.
function HUD.SetOver(box, over)
	local saved = Saved(box)
	local placed = saved ~= nil and saved.x ~= nil and dragging ~= box
	-- Old entries have no height.
	if placed and not saved.over then saved.over = over end
	local was = Edge.Column(box)
	if was and math.abs(was - over) < 0.01 then return false end
	box.over = over
	if not Hand.slack[box] then box:SetClampRectInsets(0, 0, over, 0) end
	if not placed then return false end
	HUD.Apply(box)
	return true
end

-- Uses another frame's rect for the box's mover and for everything that lines up with it. For a box that is only an
-- anchor, like the one under the deck's column.
function HUD.Cover(box, frame)
	box.cover = frame
	local m = box.mover
	if not m then return end
	m.round = frame
	m:ClearAllPoints()
	m:SetPoint("TOPLEFT", frame, "TOPLEFT")
	m:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
end

-- Saves the box's current position as if the player had put it there. Used when a box is taken out of the deck, so it
-- stays put when the deck moves.
function HUD.Release(box)
	if Busy(box) or not Rect(box) then return end
	HUD.SetCarried(box, false)
	Remember(box)
end

-- Marks a box that another piece moves, like one in the deck. It gets no mover and nothing snaps to it. Unlike a
-- `still` box it keeps its saved size.
function HUD.SetCarried(box, on)
	on = on and true or false
	if box.carried == on then return end
	box.carried = on
	if box.mover then box.mover:SetShown(MoverShown(box)) end
end

function HUD.GoesWith(box, other) box.goesWith = other end
-- Makes a box part of another piece, its leader. Its saved entry is deleted. The addon that calls this has to call
-- HUD.SetHome when the leader moves or changes size. No leader ends it.
function HUD.Lead(box, leader)
	if leader == box then leader = nil end
	if box.leader == leader then return end
	box.leader = leader
	if Shy.Layers then Shy.Layers.Join(box, leader) end
	if leader then
		core.db.hud[box.id] = nil
		if selected == box then Select(nil) end
	end
	if box.mover then box.mover:SetShown(MoverShown(box)) end
	HUD.Apply(box)
end

function HUD.Leader(box)
	return box.leader
end

function HUD.IsDragging(box)
	return dragging == box
end

-- Has to be called when a piece repositions itself while it is dragged, like a shelf that flips around its handle.
-- Otherwise it would jump to where the mouse grabbed it before.
function HUD.Regrab(box)
	if dragging ~= box then return end
	local bl, bb = Rect(box)
	if not bl then return end
	local x, y = GetCursorPosition()
	local ui = driver.ui or UIParent:GetEffectiveScale()
	driver.grabX, driver.grabY = x / ui - bl, y / ui - bb
	driver.atL, driver.atB, box.landAt = nil, nil, nil
	driver.rodeX, driver.rodeY = bl, bb
	if driver.pinned then box:StopMovingOrSizing() end
end

-- Whether the mouse is dragging a piece, resizing one (HUD.Sizing in Grip.lua) or dragging something else
-- (HUD.Hand). Tooltips, hovers and drawers don't open meanwhile.
local hands = { n = 0 }   -- who called HUD.Hand(who, true), and how many
function HUD.InHand()
	-- IsMouseButtonDown covers a caller that never reported the end of its drag.
	return dragging ~= nil or (hands.n > 0 and IsMouseButtonDown()) or (HUD.Sizing ~= nil and HUD.Sizing() == true)
end

-- Closes the open hover and the game's tooltip as a drag starts.
function HUD.Hush()
	if Shy.Hover then Shy.Hover.Close() end
	GameTooltip:Hide()
end

-- Reports a drag of something that isn't a piece, like a chat tab, so that HUD.InHand is true for it. Call it with
-- false at the end. `who` is a name for the caller.
function HUD.Hand(who, on)
	on = on == true or nil
	if hands[who] == on then return end
	hands[who] = on
	hands.n = hands.n + (on and 1 or -1)
	if on then HUD.Hush() end
end
GameTooltip:HookScript("OnShow", function(self)
	if HUD.InHand() then self:Hide() end
end)

-- Anchors a box to another for a while, so that the game moves both together. HUD.Apply undoes it. x and y are in the
-- box's units. Does nothing for a frame that is protected in combat.
function HUD.Attach(box, to, point, relativePoint, x, y)
	if Busy(box) then return end
	box.applying = true
	Clear(box)
	Anchor(box, point, to, relativePoint, x, y)
	box.applying = false
end

-- For an addon that arranges the whole screen

function HUD.Each(fn)
	for i = 1, #boxes do fn(boxes[i]) end
end

function HUD.Find(id)
	local edge = Edge.hosts[id]   -- the screen's top or bottom edge as a host
	if edge then return edge end
	local box = Edge.byId[id]
	if box and box.id == id then return box end
	-- No box has this id, or an id was changed after its box was added.
	for i = 1, #boxes do
		if boxes[i].id == id then
			Edge.byId[id] = boxes[i]
			return boxes[i]
		end
	end
end

-- Where on the screen a piece is. Returns:
--   across, x   "LEFT", "RIGHT" or "CENTER", the third of the screen its middle is in, and the distance to that edge
--   up, y       "BOTTOM", "TOP" or "CENTER", and the distance to that edge
--   w, h        the size of its face
-- For "CENTER" the distance is from middle to middle, positive to the right and up. nil if it can't be measured.
function HUD.Stands(box)
	local l, b, w, h = Rect(Face(box))
	if not l then return nil end
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local cx, cy = l + w / 2, b + h / 2
	local across = cx < sw / 3 and "LEFT" or cx > sw * 2 / 3 and "RIGHT" or "CENTER"
	local up = cy < sh / 3 and "BOTTOM" or cy > sh * 2 / 3 and "TOP" or "CENTER"
	local x = across == "LEFT" and l or across == "RIGHT" and sw - (l + w) or cx - sw / 2
	local y = up == "BOTTOM" and b or up == "TOP" and sh - (b + h) or cy - sh / 2
	return across, x, up, y, w, h
end

-- The empty area in the middle of the screen, SEAM away from all visible pieces except windows. Pieces that cross the
-- vertical middle line limit it from above and below, then the others from the sides. Returns left, bottom, right and
-- top in UIParent units. `except`: a box to ignore, like the window that is to be placed there.
function HUD.Room(except)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local cx, cy = sw / 2, sh / 2
	local rects = {}
	for _, box in ipairs(boxes) do
		if box ~= except and not box.window and not box.still and not box.carried and not box.leader and Visible(box) then
			local l, b, w, h = Rect(Face(box))
			if l and w > 0 and h > 0 then rects[#rects + 1] = { l, b, l + w, b + h } end
		end
	end
	local left, bottom, right, top = SEAM, SEAM, sw - SEAM, sh - SEAM
	for _, r in ipairs(rects) do
		if r[1] < cx and r[3] > cx then
			if (r[2] + r[4]) / 2 < cy then bottom = math.max(bottom, r[4] + SEAM) else top = math.min(top, r[2] - SEAM) end
		end
	end
	for _, r in ipairs(rects) do
		if not (r[1] < cx and r[3] > cx) and r[2] < top and r[4] > bottom then
			if r[3] <= cx then left = math.max(left, r[3] + SEAM) else right = math.min(right, r[1] - SEAM) end
		end
	end
	return left, bottom, right, top
end

-- Numbers for HUD.Corner:
--   pad     distance from the corner of the screen
--   gap     distance from other pieces
--   tries   how many times it may step past a piece
--   high    as a part of the screen's height, how far up it may step
--   game    game frames to avoid, adopted or not. All action bars are avoided too.
local CORNER = { pad = 12, gap = 8, tries = 12, high = 0.92,
	game = { "MicroMenuContainer", "BagsBar", "MainStatusTrackingBarContainer",
		"SecondaryStatusTrackingBarContainer", "ChatFrame1", "DamageMeter", "MinimapCluster", "ObjectiveTrackerFrame" } }
local function GameRect(frame)
	if not (frame and frame.IsVisible and frame.GetScaledRect) then return nil end
	local l, b, r, t = UI.ScreenRect(frame)
	if not l then return nil end
	return { l, b, r, t }
end
-- Rects of every visible HUD piece and of the game frames in CORNER.game, each { left, bottom, right, top } in
-- UIParent units. `except`: a box to skip, along with the game frame it adopted.
function CORNER.Rects(except)
	local rects = {}
	for _, box in ipairs(boxes) do
		if box ~= except and not box.window and not box.still and not box.carried and not box.leader and Visible(box) then
			local l, b, bw, bh = Rect(Face(box))
			if l and bw > 0 and bh > 0 then rects[#rects + 1] = { l, b, l + bw, b + bh } end
		end
	end
	local function Add(frame)
		local r = not (except and frame and owners[frame] == except) and GameRect(frame)
		if r and r[3] > r[1] and r[4] > r[2] then rects[#rects + 1] = r end
	end
	for _, bar in ipairs(Shy.Bars.List()) do Add(bar.frame) end
	for _, name in ipairs(CORNER.game) do Add(rawget(_G, name)) end
	return rects
end

-- True if a rect (UIParent units) overlaps no visible HUD piece or listed game frame. Used to place a notice
-- card. `except`: a box to ignore (the piece the notice belongs to).
function HUD.Clear(left, bottom, right, top, except)
	for _, r in ipairs(CORNER.Rects(except)) do
		if r[1] < right and r[3] > left and r[2] < top and r[4] > bottom then return false end
	end
	return true
end

-- Finds a free spot for a window at the bottom right of the screen. It steps up over pieces along the bottom, and left
-- past pieces that are too high for that, like the side bars. w, h: the window's size in UIParent units. `except`: the
-- window. Returns left, bottom, right and top as whole UIParent units, or nil if there is no spot.
function HUD.Corner(except, w, h)
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local rects = CORNER.Rects(except)
	local gap = CORNER.gap
	local right, bottom = sw - CORNER.pad, CORNER.pad
	for _ = 1, CORNER.tries do
		local left, top = right - w, bottom + h
		if left < 0 or top > sh then return nil end
		local hit
		for _, r in ipairs(rects) do
			if r[1] < right + gap and r[3] > left - gap and r[2] < top + gap and r[4] > bottom - gap then
				hit = r
				break
			end
		end
		if not hit then
			right, bottom = math.floor(right + 0.5), math.floor(bottom + 0.5)
			return right - w, bottom, right, bottom + h
		end
		if hit[4] + gap + h <= sh * CORNER.high then bottom = hit[4] + gap else right = hit[1] - gap end
	end
	return nil
end

function HUD.IsPlaced(box)
	if box.leader then return false end
	local saved = Saved(box)
	return saved ~= nil and saved.x ~= nil
end

-- The distance (x, y) from where a piece is now to its home, 0, 0 if the player hasn't moved it. Pieces that are placed
-- relative to another one's home add this, so they stay when the player moves that one.
-- `game`: the distance to where the game's anchors put the frame, even if a Shy addon has given it a home. Returns nil
-- if that can't be worked out, because the frame has several anchors or isn't anchored to UIParent.
function HUD.HomeShift(box, game)
	-- During a drag the piece already counts as moved. Otherwise the others would follow it and jump back on the drop.
	if not (box and (game or HUD.IsPlaced(box) or dragging == box)) then return 0, 0 end
	local left, bottom, width, height = Rect(box)
	if not left then if game then return nil end return 0, 0 end
	local hl, hb = HomeAt(box, width, height, game)
	if not hl then if game then return nil end return 0, 0 end
	return hl - left, hb - bottom
end

-- Whether the player has moved, sized, scaled, docked or undocked the box.
function HUD.IsChanged(box)
	if box.leader then return false end
	local saved = Saved(box)
	if not saved then return false end
	if saved.x or saved.w or saved.dock ~= nil then return true end
	return saved.scale ~= nil and math.abs(saved.scale - (box.foreign and (box.homeScale or 1) or 1)) > 0.001
end

-- A copy of the position the player gave a box, or nil without one. HUD.SetSpot puts it back. For a window that has to
-- stay in place while the profile changes, like setup.
function HUD.Spot(box)
	if box.leader then return nil end
	local saved = Saved(box)
	if not (saved and saved.x) then return nil end
	return { x = saved.x, y = saved.y, scale = saved.scale, top = saved.top, foot = saved.foot,
		ax = saved.ax, ay = saved.ay, dx = saved.dx, dy = saved.dy, over = saved.over }
end

function HUD.SetSpot(box, spot)
	if not (spot and spot.x) then return end
	local saved = Keep(box)
	saved.x, saved.y, saved.scale, saved.top, saved.foot = spot.x, spot.y, spot.scale, spot.top, spot.foot
	saved.ax, saved.ay, saved.dx, saved.dy, saved.over = spot.ax, spot.ay, spot.dx, spot.dy, spot.over
	-- Undocks it, or its dock would win over the position.
	if box.dock then saved.dock, saved.dockTo, saved.along = false, nil, nil elseif saved.dockTo then Loosen(box) end
	HUD.Apply(box)
end

-- Forgets the saved position and dock of a game frame, but leaves it where it is. The game may place it again, like a
-- whisper window that is reused for someone else. Returns false if it can't be moved now, in combat.
function HUD.LetStand(box)
	if not box.foreign or Busy(box) then return false end
	local left, bottom = Rect(box)
	local saved = Saved(box)
	if saved then
		saved.x, saved.y, saved.top, saved.foot, saved.off = nil, nil, nil, nil, nil
		saved.dock, saved.dockTo, saved.along, saved.snug = nil, nil, nil, nil
		Edge.Drop(saved)
	end
	Tidy(box)
	-- Anchors it to the screen instead of its host. HUD.Settle then reads that as its home.
	if left then Place(box, left, bottom) end
	box.dockedOn, box.dockedBy, box.placed = nil, nil, nil
	HUD.Settle(box)
	return true
end

-- Gives a game frame the position or dock of another, for a chat window that replaces another one. Pieces docked to
-- `other` are docked to `box` then, and the position saved for `other` is deleted. Give `box` the same size first.
-- Returns false if one of them can't be moved now, in combat.
function HUD.StandAs(box, other)
	if box == other or not (box.foreign and other.foreign) or Busy(box) or Busy(other) then return false end
	local left, bottom = Rect(other)
	local from, saved = Saved(other), Keep(box)
	saved.x, saved.y, saved.top, saved.foot, saved.off = nil, nil, nil, nil, nil
	saved.dock, saved.dockTo, saved.along, saved.snug = nil, nil, nil, nil
	Edge.Drop(saved)
	if from then
		saved.x, saved.y, saved.top, saved.foot, saved.off = from.x, from.y, from.top, from.foot, from.off
		saved.ax, saved.ay, saved.dx, saved.dy = from.ax, from.ay, from.dx, from.dy
		saved.dock, saved.dockTo, saved.snug = from.dock, from.dockTo, from.snug
		saved.along = from.along and { from.along[1], from.along[2] } or nil
	end
	Tidy(box)
	local riders
	for _, each in ipairs(boxes) do
		local kept = each ~= box and each ~= other and Saved(each)
		if kept and kept.dockTo == other.id then
			kept.dockTo = box.id
			riders = riders or {}
			riders[#riders + 1] = each
		end
	end
	HUD.LetStand(other)
	if Saved(box) then
		HUD.Apply(box)
	elseif left then
		-- Nothing was saved for the other one, so nothing is saved for this one.
		Place(box, left, bottom)
		box.dockedOn, box.dockedBy, box.placed = nil, nil, nil
		HUD.Settle(box)
	end
	for i = 1, riders and #riders or 0 do
		if not Busy(riders[i]) then HUD.Apply(riders[i]) end
	end
	Told.Moved(box)
	return true
end

-- Sets a box's home: its position as long as the player hasn't moved it, and after a reset.
--   point   { boxPoint, screenPoint, x, y }. nil: an adopted frame goes back to the game's anchors, a box with `follow`
--           to what that function returns.
--   scale   the scale at home until the player changes it. For an adopted frame it multiplies the game's scale.
--   size    { width, height } at home, only for an adopted frame with HUD.Sized
function HUD.SetHome(box, point, scale, size)
	box.givenScale, box.goesWith = scale, nil
	if box.foreign then
		box.given = point
		box.givenSize = size
	else
		if box.followFn then
			box.homeTaken = point ~= nil
			point = point or box.followFn() or box.madePoint
		end
		box.defaultPoint = point
	end
	HUD.Apply(box)
	watch.Due(box)   -- a game frame with a home given by an addon gets no outline
end

-- Makes a piece use its home (HUD.SetHome) instead of docking to the host in its definition. The player can still dock it.
-- Fires "SHY_HUD_FIXED" when that changes. Call it before HUD.SetHome.
--   room   { width, height, growsRight, growsUp, scale }: the room it has there, in UIParent units, kept as box.fixed.
--          scale: the one its home has (HUD.SetHome), nil for 1. nil: it docks to the host in its definition again
function HUD.Fix(box, room)
	local was = box.fixed
	if room == nil and was == nil then return end
	if room and was and was[1] == room[1] and was[2] == room[2] and was[3] == room[3] and was[4] == room[4]
		and was[5] == room[5] then return end
	if room and not was then
		box.madeDock, box.dock = box.dock, nil
	elseif not room then
		box.madeDock, box.dock = nil, box.madeDock
	end
	box.fixed = room and { room[1], room[2], room[3], room[4], room[5] } or nil
	Shy:Fire("SHY_HUD_FIXED", box)
end

-- Whether a Shy addon has given a game frame its home, so the game's layout has no say in its position.
function HUD.Seated(box)
	return box.foreign ~= nil and box.given ~= nil
end

-- Whether Shy decides a game frame's position, and whether it decides its size. The game's settings for that have no
-- effect then. Returns both.
function HUD.Decides(box)
	if not box.foreign then return false, false end
	local how = HUD.SizeHow and HUD.SizeHow(box)
	return HUD.Seated(box), box.ownSize == true or how == "flow" or how == "shape"
end

-- A counter that goes up each time the game places an adopted frame. Compare it before and after a call to see whether
-- the game moved the frame.
function HUD.Laid(box)
	return box.laid or 0
end

-- Call this after the game has laid out its frames again, like when it loads an Edit Mode layout. Places all adopted
-- frames again in the same frame, so nothing flickers, and fires "SHY_HUD_RELAID" for addons that place others.
function HUD.Relaid()
	for _, box in ipairs(boxes) do
		if box.foreign and not Busy(box) then HUD.Apply(box) end
	end
	Shy:Fire("SHY_HUD_RELAID")
end

-- Sets the point of a piece that stays in place when it is resized with a handle (HUD.Hold in Grip.lua), if that isn't
-- the corner its home uses. A minimap at the bottom of the screen uses "BOTTOM", for example. Afterwards its home is
-- moved to match (HUD.KeepHeld). For the addon that calls HUD.SetHome. nil removes it.
function HUD.HeldBy(box, point)
	box.heldBy = point
end

-- Moves the home of a game frame to where the frame is now, after it was resized with a handle. The old home would no
-- longer fit, because the distance between the frame and its panel changes with the size. The addon that set the home
-- can read the new one from box.given.
function HUD.KeepHeld(box)
	local p = box.foreign and box.given
	if not p then return end
	local left, bottom, width, height = Rect(box)
	if not left then return end
	local hl, hb = HomeAt(box, width, height)
	if not hl then return end
	-- ApplyForeign adds the lift to a home, so it is part of the difference.
	hb = hb + Rise(p[1]) * (box.lift or 0) * Scaled(box)
	local dx, dy = left - hl, bottom - hb
	if math.abs(dx) < 0.01 and math.abs(dy) < 0.01 then return end
	box.given = { p[1], p[2], p[3] + dx, p[4] + dy }
end

-- For a piece with HUD.Turns: opens its body above the header even if there is room below, like a minimap at the bottom
-- of the screen. It only opens below if there is no room above. false or nil: back to normal.
function HUD.StandsUp(box, up)
	up = up and true or nil
	if box.standsUp == up then return end
	box.standsUp = up
	HUD.DragTurn(box)
end

-- Gives a box the width of the column it is in, by calling its `fit` function. `own`: it has left the column, and
-- `width` is the width from before. The function is always called then, because the box may use a width the player set.
function HUD.Fit(box, width, own)
	if box.fitFn and (own or math.abs(box:GetWidth() - width) > 0.5) then box.fitFn(box, width, own) end
end

-- Marks a box as part of the deck, which places it, and calls its `docked` function. Not the same as HUD.Dock.
-- `hold`: a function that moves the deck while the box is resized with a handle (Grip.lua).
function HUD.SetDocked(box, on, hold)
	on = on and true or false
	box.dockedHold = on and hold or nil
	if box.docked == on then return end
	box.docked = on
	if box.dockedFn then box.dockedFn(box, on) end
end

-- Marks a box that is built into another piece and moves with it. It has no mover, nothing snaps to it, and its saved
-- position and scale are deleted.
function HUD.SetStill(box, on)
	on = on and true or false
	if on then
		local saved = Saved(box)
		if saved and (saved.x or saved.scale or (box.partOf and saved.dockTo)) then
			saved.x, saved.y, saved.top, saved.scale = nil, nil, nil, nil
			-- A part can have been dropped against another piece.
			if box.partOf then saved.dock, saved.dockTo, saved.along, saved.snug, saved.order = nil, nil, nil, nil, nil end
			Edge.Drop(saved)
			HUD.Apply(box)
		end
	end
	if box.still == on then return end
	box.still = on
	if box.mover then box.mover:SetShown(MoverShown(box)) end
	Shy:Fire("SHY_HUD_STILL", box)
end

-- Sets a box's scale from a setting of its addon, like a window's Scale. Replaces a scale the player gave it here.
function HUD.SetScale(box, scale)
	box.givenScale = scale
	local saved = Saved(box)
	if saved then saved.scale = scale end
	HUD.Apply(box)
end

-- Returns a copy of the saved positions and sizes of all pieces, for HUD.PutPlaces. Used to try a layout and go back.
-- The fields for the edge a piece keeps its distance to are left out, because they are worked out again on return.
function HUD.Places()
	local kept = Shy.CopyTable(core.db.hud or {})
	for _, saved in pairs(kept) do
		if type(saved) == "table" then
			local over = saved.over   -- y only makes sense together with this height of the column
			Edge.Drop(saved)
			saved.over = over
		end
	end
	-- Writes down the order of each stack. Bars docked by code have no saved order, only the time each was last shown, so
	-- on return they would stack in the order they happen to show.
	local stacked = {}
	for _, box in ipairs(boxes) do
		local side = box.id and seq.First(box) and DockSide(box) and (box.dockedOn or DockSide(box))
		local host = side and RawHost(box)
		if host and Hand.SIDE_RANK[side] then stacked[#stacked + 1] = { box = box, host = host, side = side } end
	end
	for _, s in ipairs(stacked) do
		local n = Hand.SIDE_RANK[s.side] + 1
		for _, o in ipairs(stacked) do
			if o ~= s and o.host == s.host and o.side == s.side and seq.Ahead(o.box, s.box) then n = n + 1 end
		end
		local saved = kept[s.box.id]
		if saved == nil then
			saved = {}
			kept[s.box.id] = saved
		end
		if type(saved) == "table" then saved.order = n end
	end
	return kept
end
-- Puts back what HUD.Places returned, for all pieces but windows. A window like setup may have been moved since and
-- stays where it is.
function HUD.PutPlaces(kept)
	if type(kept) ~= "table" then return end
	local hud = core.db.hud
	local windows = {}
	for _, box in ipairs(boxes) do
		if box.window and box.id then windows[box.id] = hud[box.id] or false end
	end
	wipe(hud)
	for id, saved in pairs(kept) do
		if windows[id] == nil then hud[id] = Shy.CopyTable(saved) end
	end
	for id, saved in pairs(windows) do
		if saved then hud[id] = saved end
	end
	-- These describe the dock in the layout that is being left. HUD.Apply sets them again.
	for _, box in ipairs(boxes) do
		if not box.window and box.dockedOn then
			box.dockedOn, box.dockedBy, box.dockedLevel = nil, nil, nil
		end
	end
	for _, box in ipairs(boxes) do
		if not box.window then HUD.Apply(box) end
	end
	-- Older undo steps belong to the other layout.
	if HUD.Undo then HUD.Undo.Restart() end
	Shy:Fire("SHY_HUD_PLACES")
end

-- The same for one piece. `saved` is its entry from HUD.Places, or nil if it had none.
function HUD.PutPlace(box, saved)
	if not (box and box.id) or box.window then return end
	core.db.hud[box.id] = type(saved) == "table" and Shy.CopyTable(saved) or nil
	box.dockedOn, box.dockedBy, box.dockedLevel = nil, nil, nil
	HUD.Apply(box)
end

-- Deletes the saved position and dock, so the box goes back to its home. With `size` also its scale, width and height.
function HUD.Forget(box, size)
	local saved = Saved(box)
	if not saved then return end
	saved.x, saved.y, saved.top, saved.foot, saved.snug, saved.dock, saved.dockTo, saved.along, saved.order, saved.off =
		nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
	saved.kind = nil
	Edge.Drop(saved)
	if size then saved.scale, saved.w, saved.h = nil, nil, nil end
	HUD.Apply(box)
	if Edge.links and Edge.links.byId[box.id] then Edge.SyncGroup(box) end
end

-- A piece's entry in ShyCoreDB.hud, or nil. `make` creates it. A piece with a `place` function saves its numbers there,
-- so layouts, undo and reset include them.
function HUD.Entry(box, make)
	if not (box and box.id) then return nil end
	local hud = core.db.hud
	if make and type(hud[box.id]) ~= "table" then hud[box.id] = {} end
	local saved = hud[box.id]
	return type(saved) == "table" and saved or nil
end

-- Deletes the width and height the player gave a box, but not its position. Returns whether there was one.
function HUD.ForgetSize(box)
	local saved = Saved(box)
	if not (saved and (saved.w or saved.h)) then return false end
	saved.w, saved.h = nil, nil
	HUD.Apply(box)
	return true
end

-- Windows that share one position (HUD.LinkTopLeft), like the windows an NPC can open. Moving or resetting one of them
-- does the same to the others.
Edge.links = { groups = {}, byId = {}, busy = false }

-- Writes that position into the entry of window `id` in `hud`, the table of one layout. uiLeft and uiTop are in
-- UIParent units; without them the position is deleted. defaultH: the window's height if it isn't known yet.
function Edge.WriteLinked(hud, id, uiLeft, uiTop, defaultH)
	if uiLeft == nil then
		local saved = hud[id]
		if not saved then return end
		saved.x, saved.y, saved.top, saved.foot, saved.off = nil, nil, nil, nil, nil
		saved.dock, saved.dockTo, saved.along, saved.snug, saved.order = nil, nil, nil, nil, nil
		Edge.Drop(saved)
		local target = hud == core.db.hud and HUD.Find(id) or nil
		if target then
			Tidy(target)
		elseif next(saved) == nil then
			hud[id] = nil
		end
		return
	end
	local target = hud == core.db.hud and HUD.Find(id) or nil
	local saved = hud[id] or {}
	hud[id] = saved
	local s2 = target and Scaled(target) or saved.scale or 1
	if issecretvalue(s2) or type(s2) ~= "number" or s2 <= 0 then s2 = 1 end
	local th = target and target:GetHeight() or nil
	if issecretvalue(th) or type(th) ~= "number" or th <= 0 then th = saved.h or defaultH or 600 end
	saved.x = uiLeft / s2
	saved.top = uiTop / s2
	saved.y = saved.top - th
	saved.foot = nil
	-- false means undocked. Without it, a piece that docks by default would dock again.
	saved.dock = nil
	if not target or target.dock ~= nil then saved.dock = false end
	saved.dockTo, saved.along, saved.snug, saved.order, saved.off = nil, nil, nil, nil, nil
	Edge.Drop(saved)
end

-- Copies the position of `box` to the other windows of its group, in all layouts.
function Edge.SyncGroup(box)
	local links = Edge.links
	if links.busy or not (box and box.id) then return end
	local group = links.byId[box.id]
	if not group or DockSide(box) then return end
	local fromSaved = Saved(box)
	local uiLeft, uiTop
	if fromSaved and type(fromSaved.x) == "number" then
		local left, top = box:GetLeft(), box:GetTop()
		local s1 = Scaled(box)
		if issecretvalue(s1) or type(s1) ~= "number" or s1 <= 0 then s1 = fromSaved.scale or 1 end
		if not left or issecretvalue(left) or type(left) ~= "number" then left = fromSaved.x end
		if not top or issecretvalue(top) or type(top) ~= "number" then
			local h = box:GetHeight()
			if issecretvalue(h) or type(h) ~= "number" or h <= 0 then h = fromSaved.h or group.heights[box.id] or 600 end
			top = fromSaved.top or (type(fromSaved.y) == "number" and (fromSaved.y + h) or nil)
		end
		if not (left and top) then return end
		uiLeft, uiTop = left * s1, top * s1
	end
	links.busy = true
	local db = core.db
	local activeHud = db and db.hud
	if type(activeHud) == "table" then
		for _, id in ipairs(group.ids) do
			if id ~= box.id then Edge.WriteLinked(activeHud, id, uiLeft, uiTop, group.heights[id]) end
		end
	end
	if db and type(db.layouts) == "table" then
		for _, layoutHud in pairs(db.layouts) do
			if type(layoutHud) == "table" and layoutHud ~= activeHud then
				for _, id in ipairs(group.ids) do
					if id ~= box.id then Edge.WriteLinked(layoutHud, id, uiLeft, uiTop, group.heights[id]) end
				end
			end
		end
	end
	for _, id in ipairs(group.ids) do
		if id ~= box.id then
			local target = HUD.Find(id)
			if target then
				if not Busy(target) then HUD.Apply(target) end
				if target.mover then Look(target) end
				Told.Moved(target)
			end
		end
	end
	links.busy = false
end

-- Gives all windows of a group the position of the first one that has one, in one layout's table.
function Edge.MigrateHud(hud, group)
	if type(hud) ~= "table" then return false end
	local srcId, src
	for _, id in ipairs(group.ids) do
		local entry = hud[id]
		if type(entry) == "table" and type(entry.x) == "number" and not entry.dockTo and (entry.dock == nil or entry.dock == false) then
			srcId, src = id, entry
			break
		end
	end
	if not src then return false end
	local s1 = (type(src.scale) == "number" and src.scale > 0) and src.scale or 1
	local h1 = (type(src.h) == "number" and src.h > 0) and src.h or group.heights[srcId] or 600
	local srcTop = type(src.top) == "number" and src.top or (type(src.y) == "number" and (src.y + h1) or nil)
	if not srcTop then return false end
	local uiLeft, uiTop = src.x * s1, srcTop * s1
	for _, id in ipairs(group.ids) do
		Edge.WriteLinked(hud, id, uiLeft, uiTop, group.heights[id])
	end
	return true
end

function Edge.MigrateGroup(group)
	if not (group.flag and core.db) then return end
	local links = Edge.links
	links.busy = true
	core:Once(group.flag, function(db)
		local activeHud = type(db.hud) == "table" and db.hud or nil
		if activeHud then Edge.MigrateHud(activeHud, group) end
		if type(db.layouts) == "table" then
			for _, layoutHud in pairs(db.layouts) do
				if type(layoutHud) == "table" and layoutHud ~= activeHud then
					Edge.MigrateHud(layoutHud, group)
				end
			end
		end
	end)
	for _, id in ipairs(group.ids) do
		local target = HUD.Find(id)
		if target and not Busy(target) then HUD.Apply(target) end
	end
	links.busy = false
end

-- Links windows so they share one top left corner.
--   flag      name for core:Once, which lines up positions saved before the link once per account. nil: not done.
--   ids       box ids. The windows may be made later.
--   heights   id -> height in the window's units, used until the window exists
function HUD.LinkTopLeft(flag, ids, heights)
	if type(ids) ~= "table" or #ids < 2 then return end
	if flag and core.keep then core.keep[flag] = true end
	local group = { flag = flag, ids = ids, heights = heights or {} }
	local links = Edge.links
	links.groups[#links.groups + 1] = group
	for _, id in ipairs(ids) do links.byId[id] = group end
	if core.adopted then Edge.MigrateGroup(group) end
end

Shy:On("SHY_ADDON_LOADED", function(addon)
	if addon ~= core then return end
	for _, group in ipairs(Edge.links.groups) do Edge.MigrateGroup(group) end
end)
Shy:On("SHY_HUD_MOVED", Edge.SyncGroup)
Shy:On("SHY_HUD_RESET", function(box, what)
	if what ~= "size" then Edge.SyncGroup(box) end
end)

HUD.LinkTopLeft("npcTopLeftSync",
	{ "shytalk.window", "shyskin.merchant", "shyskin.trainer", "shyskin.flights" },
	{ ["shytalk.window"] = 600, ["shyskin.merchant"] = 600, ["shyskin.trainer"] = 560, ["shyskin.flights"] = 560 })

-- Docks a box made with `dock` to its host. side: "LEFT", "RIGHT", or true for the side it was on last. false undocks it
-- where it is.
function HUD.Dock(box, side)
	if not Host(box) or Busy(box) then return end
	if side then
		if not OTHER_SIDE[side] then side = box.lastDock or (box.dock and box.dock.side) or "LEFT" end
		Dock(box, side)
		return
	end
	if not DockSide(box) then return end
	local left, bottom = Rect(box)
	Loosen(box)
	if left then Place(box, left, bottom) end
	Remember(box)
end

-- Docks a piece to `host` on `side` (nil: "BOTTOM"), like dropping it there. No host: the host and side from its `dock`
-- field. Returns true, or false and the reason, like HUD.Refused.
function HUD.DockTo(box, host, side)
	if Busy(box) then return false, "in a fight" end
	if not host then
		host, side = MadeHost(box), box.dock and box.dock.side
		if not host then return false, "no seat" end
	end
	local why = HUD.Refused(box, host)
	if why then return false, why end
	Dock(box, host.edge or side or "BOTTOM", host, nil, nil, true)
	return true
end

-- The piece it is docked to now, or nil.
function HUD.HostOf(box)
	if not DockSide(box) then return nil end
	return Host(box)
end

-- The piece whose place it takes while that one is turned off, or nil (Vacant).
function HUD.Vacated(box) return Vacant(box) end
-- Whether a piece keeps its seat beside a host that's off or hidden (seq.Keeps). Housings ask for every piece, so the
-- check without frame calls comes first.
function HUD.Keeping(box)
	local docks = HUD.Docks
	if not (docks and docks.Keeps and docks.Keeps(box)) then return false end
	local host = Host(box)
	if not host or host.edge or host.foreign then return false end
	local shown = host:IsShown()
	return not issecretvalue(shown) and not shown and seq.Keeps(box, host)
end

-- Whether a `stack` piece takes up room in its stack now: it shows, or only its "When it shows" rule hides it.
function HUD.TakesRoom(box)
	return seq.Stands(box)
end

-- Moves the saved entry of a piece that no longer exists (id `from`) to the piece that replaced it (`id`), unless that
-- one already has an entry. Returns whether it was moved. Call it before HUD.Create.
function HUD.Inherit(id, from)
	local hud = core.db.hud
	local was = hud[from]
	if not was then return false end
	hud[from] = nil
	if hud[id] then return false end
	hud[id] = was
	return true
end

-- The height of all `stack` pieces docked on `side` of `host` with their gaps, in UIParent units. 0 if there are none.
function HUD.Stacked(host, side)
	local tall = 0
	if not host then return tall end
	for _, other in ipairs(boxes) do
		if other ~= host and seq.First(other) and other.dockedOn == side and seq.stood[other] == host then
			local h = other:GetHeight()
			if not issecretvalue(h) then tall = tall + h * Scaled(other) + SEAM end
		end
	end
	return tall
end

-- The side of its host a docked box is on now, or nil. It can differ from the saved side if there was no room there.
function HUD.Docked(box)
	if not DockSide(box) then return nil end
	return box.dockedOn
end

-- The host the player docked a box to, if it isn't the one from its `dock` field, else nil. Code that arranges the
-- screen has to leave such a box alone, like one with HUD.IsPlaced.
function HUD.DockedByHand(box)
	local saved = Saved(box)
	if not (saved and saved.dockTo and DockSide(box)) then return nil end
	return Host(box)
end

-- Returns which side of a piece touches something. During a drag it answers for the spot where the piece would land.
-- Docked: the side facing the host, and above or below a host also the edge both line up with ("LEFT" or "RIGHT").
-- Undocked: "LEFT" or "RIGHT", if another piece or the edge of the screen is at most about SEAM away there. nil for
-- nothing, and for a piece at its home.
function HUD.Against(box)
	if dragging == box and box.docking then return OTHER_SIDE[box.docking[1]], box.docking[3] end
	if dragging ~= box and DockSide(box) and box.dockedOn then return OTHER_SIDE[box.dockedOn], box.dockedLevel end
	if dragging ~= box and not HUD.IsPlaced(box) then return nil end
	local l, b, w, h = Rect(Face(box))
	if not l then return nil end
	if dragging == box and box.landAt then
		local bl, bb = Rect(box)
		l, b = l + box.landAt[1] - bl, b + box.landAt[2] - bb
	end
	local Try = Hand.Nearer
	local side, near = Try(nil, nil, "LEFT", math.abs(l))
	-- During a drag the other pieces were measured once, at its start.
	if Hand.box == box and Hand.held then
		side, near = Try(side, near, "RIGHT", math.abs(Hand.sw - (l + w)))
		for i = 1, Hand.n do
			local e = Hand.others[i]
			if e.line and b < e.b + e.h - 0.5 and e.b < b + h - 0.5 then
				side, near = Try(side, near, "RIGHT", math.abs(e.l - (l + w)))
				side, near = Try(side, near, "LEFT", math.abs(e.l + e.w - l))
			end
		end
		return side
	end
	side, near = Try(side, near, "RIGHT", math.abs(UIParent:GetWidth() - (l + w)))
	for _, other in ipairs(boxes) do
		if other ~= box and not other.still and not other.carried and not other.leader and not other.window and Visible(other)
			and Lead(other) ~= box and other.dockedBy ~= box then
			local seen = Hand.Seen(other, box)
			local ol, ob, ow, oh
			if seen then ol, ob, ow, oh = Rect(seen) end
			if ol and b < ob + oh - 0.5 and ob < b + h - 0.5 then
				side, near = Try(side, near, "RIGHT", math.abs(ol - (l + w)))
				side, near = Try(side, near, "LEFT", math.abs(ol + ow - l))
			end
		end
	end
	return side
end

-- For HUD.Against: returns side `s` at distance `d` if it is nearer than the best one so far and within SEAM + 1.
function Hand.Nearer(side, near, s, d)
	if d <= SEAM + 1 and (not near or d < near) then return s, d end
	return side, near
end

function HUD.IsUnlocked() return unlocked end

-- The lock for the whole screen. While it is on, pieces can only be moved and resized in Edit Mode (Held).
-- HUD.SetLocked fires "SHY_HUD_LOCK" (on).
function HUD.Locked() return core.db.locked == true end
HUD.Holding = Holding

-- Pieces used to have a lock each. This deletes those from the saved variables of all layouts and profiles.
local function Unpin(set)
	if type(set) ~= "table" then return end
	for id, saved in pairs(set) do
		if type(saved) == "table" and saved.locked ~= nil then
			saved.locked = nil
			if next(saved) == nil then set[id] = nil end
		end
	end
end
Shy:On("SHY_ADDON_LOADED", function(a)
	if a ~= core or type(core.db) ~= "table" then return end
	local function Each(db)
		if type(db) ~= "table" then return end
		Unpin(db.hud)
		if type(db.layouts) == "table" then
			for _, set in pairs(db.layouts) do Unpin(set) end
		end
	end
	Each(core.db)
	if type(core.db.profiles) == "table" then
		for _, profile in pairs(core.db.profiles) do
			Each(type(profile) == "table" and type(profile.data) == "table" and profile.data[core.name] or nil)
		end
	end
end)

function HUD.SetLocked(on)
	on = on and true or false
	if HUD.Locked() == on then return end
	core.db.locked = on or nil
	Shy:Fire("SHY_HUD_LOCK", on)
end

-- Whether locked pieces show a padlock outside Edit Mode (Grip.lua). Off by default, because the padlocks take clicks.
function HUD.LockHints() return core.db.lockHints == true end
function HUD.SetLockHints(on)
	on = on and true or false
	if HUD.LockHints() == on then return end
	core.db.lockHints = on or nil
	Shy:Fire("SHY_HUD_LOCK", HUD.Locked())
end

-- Lowers a piece above strata HIGH to HIGH in Edit Mode, so that the Edit Mode panel and the piece's panel, which are
-- dialogs, stay on top of it.
local function StepDown(box, on)
	if box.foreign or box.secure then return end
	if on then
		local strata = box:GetFrameStrata()
		if (STRATA[strata] or 0) > STRATA.HIGH then
			box.ownStrata = strata
			box:SetFrameStrata("HIGH")
		end
	elseif box.ownStrata then
		box:SetFrameStrata(box.ownStrata)
		box.ownStrata = nil
	end
end

-- Examples ("samples" in code). A piece that has nothing to show in Edit Mode shows made-up content instead, in its real
-- place and size. An addon provides it with `sample = function(on, box)` in the def for Create or Adopt, or later with
-- HUD.Sample(box, fn).
--   fn(true)    when the piece's group is shown, the piece was found by name or it is picked (Show.Asked)
--   fn(false)   when that ends, when Edit Mode closes, combat starts or the screen is shown bare (HUD.Bare)
-- fn must not save anything. The piece checks HUD.Sampling(box) to decide between real and made-up content. Its `shown`
-- function can check it too, since it runs again after each fn. Without a box, HUD.Sampling answers for the piece whose
-- function is running. A piece without `sample` can use HUD.Sampling as well, like a row that stays open in Edit Mode.
-- Rules for examples: one for each piece, only where the piece is in play, never over another one, and not busier than
-- the real thing. A piece that has no place on the screen gets none, the outline is enough.

-- Whether a piece's example is showing now.
function Samples.Sampled(box)
	local entry = box.id and Samples.by[box.id]
	return entry ~= nil and entry.on == true
end

-- Whether a piece's example should be showing now.
function Samples.Wants(entry)
	local box = entry.box
	if not box or box.retired then return false end
	return Samples.on and Show.Asked(box)
end

function Samples.Tell(entry, on)
	if (entry.on == true) ~= on then Samples.up = Samples.up + (on and 1 or -1) end
	entry.on = on
	local was = Samples.asking
	Samples.asking = entry.box
	local ok, err = pcall(entry.fn, on, entry.box)
	Samples.asking = was
	if not ok then geterrorhandler()(err) end
	if entry.box and entry.box.shownFn then HUD.Update(entry.box) end
	watch.Due(entry.box)
end

-- Turns one piece's example on or off when needed.
function Samples.Follow(box)
	local entry = box.id and Samples.by[box.id]
	if not entry or box.retired then return end
	local on = Samples.Wants(entry)
	if (entry.on == true) ~= on then
		Samples.Tell(entry, on)
		Shy:Fire("SHY_HUD_SAMPLES", Samples.on)
	end
end

-- Updates and returns whether examples may show at all now. Has to run before the pieces' `shown` functions, because
-- those can call HUD.Sampling.
function Samples.Mode()
	local mode = unlocked and not HUD.bare and not InCombatLockdown()
	if Samples.on ~= mode then
		Samples.on = mode
		Samples.turned = true
	end
	return mode
end

function Samples.Look()
	local mode = Samples.Mode()
	local changed = Samples.turned == true
	Samples.turned = nil
	for _, entry in ipairs(Samples.list) do
		local box = entry.box
		if not (box and box.retired) then
			local on = Samples.Wants(entry)
			if (entry.on == true) ~= on then
				changed = true
				Samples.Tell(entry, on)
			end
		end
	end
	if changed then Shy:Fire("SHY_HUD_SAMPLES", mode) end
end

-- `later`: calls fn on the next frame. HUD.Create needs that, because its caller doesn't have the box yet.
function HUD.Sample(box, fn, later)
	local key = type(box) == "table" and box.id
	if type(key) ~= "string" or type(fn) ~= "function" then return end
	local entry = Samples.by[key]
	if not entry then
		entry = { key = key }
		Samples.by[key] = entry
		Samples.list[#Samples.list + 1] = entry
	end
	entry.fn, entry.box = fn, box
	if not Samples.Wants(entry) then return end
	if not later then return Samples.Tell(entry, true) end
	C_Timer.After(0, function()
		if entry.fn == fn and Samples.Wants(entry) then Samples.Tell(entry, true) end
	end)
end

-- Whether a piece should show made-up content now. No box: the piece whose `sample` or `shown` function is running, or
-- outside of those, whether any example is showing.
function HUD.Sampling(box)
	box = box or Samples.asking
	if not box then return Samples.on and Samples.up > 0 end
	return Samples.on and Show.Asked(box)
end

function HUD.Asked(box)
	return Show.Asked(box)
end

-- Whether a piece is part of the layout, even if it is hidden right now. Code that places pieces uses this instead of
-- IsVisible. `comes`: also true for a hidden game frame, for ones the game shows when needed, like the pet bar.
function HUD.InLayout(box, comes)
	if not box or box.window or box.retired or not Active(box) then return false end
	if box.switch ~= nil and box.switch.get() ~= true then return false end
	if box.awayFn ~= nil and box.awayFn() == true then return false end
	local frame = box.foreign
	if Shy.PadScreen and Shy.PadScreen.Gone(frame or box) then return false end
	if not frame then return true end
	if type(frame.IsRolesetFiltered) == "function" and frame:IsRolesetFiltered() == true then return false end
	return comes == true or Visible(frame)
end

function HUD.Samples()
	local keys = {}
	for _, entry in ipairs(Samples.list) do
		if not (entry.box and entry.box.retired) then keys[#keys + 1] = entry.key end
	end
	return keys
end

---------------------------------------------------------------------------
-- Show: which pieces Edit Mode shows
---------------------------------------------------------------------------
-- Each piece has a group, from `group` in its def or, for a game frame, from its Edit Mode system (Frames.lua).
-- Pieces of the group "screen" are visible in normal play and always show in Edit Mode. The others only show in play
-- at times, like the target, party or loot. In Edit Mode they show if their group is turned on under Show, if the player
-- found them by name, or if they are picked. Show.START has the groups that are on at first. The player's choice is
-- saved in core.db.hudUp, so it belongs to the profile.
-- A piece that is turned off (its `switch`) doesn't show and isn't counted in its group. When found by name or picked it
-- shows in grey, so the player can turn it on.
--   HUD.Groups()           returns { { id, label, count, on }, ... } in the order of the panel, "everything" last
--   HUD.SetGroup(id, on)   fires "SHY_HUD_GROUPS"
Show.ORDER = { "target", "cast", "swing", "buffs", "party", "raid", "pet", "boss", "special", "alerts", "loot", "trackers" }
Show.LABEL = { target = "Target and focus", cast = "Cast bars", swing = "Swing timers", buffs = "Buffs and debuffs", party = "Party", raid = "Raid",
	pet = "Pet", boss = "Boss and arena", special = "Special bars", alerts = "Alerts and warnings", loot = "Loot",
	trackers = "Trackers", everything = "Everything" }
Show.ALWAYS = "screen"
Show.lands = false   -- whether a drop now would put the dragged part back into its group (Show.Home)
Show.LEAST = 4   -- a visible game frame narrower or lower than this has nothing in it, so it only gets an outline if asked for
Show.START = { target = true, cast = true }

function Show.Kept()
	return core.db.hudUp or Show.START
end

-- Whether a piece always shows in Edit Mode. One without a group does too, or the player couldn't reach it. So does a part
-- that was taken out of its group (HUD.SetPart).
function Show.Screen(box)
	return box.group == nil or box.group == Show.ALWAYS or box.partOut == true
end

-- The group a piece belongs to: the piece itself if it has parts, the group of a joined part, else nil.
function Show.Group(box)
	if not box then return nil end
	if rawget(box, "partSet") then return box end
	return not box.partOut and box.partOf or nil
end

-- Whether a joined part can be reached now: its group or a part joined to it is picked, and it has a place there.
function Show.Inside(box)
	local group = not box.partOut and box.partOf
	local parts = group and rawget(group, "partSet")
	if not parts or Show.Group(dragging or selected) ~= group then return false end
	return parts.seat(box) ~= nil
end

-- Updates the movers of a group's joined parts. nil does nothing.
function Show.Joined(group)
	local parts = group and rawget(group, "partSet")
	if not parts then return end
	for _, box in ipairs(parts.list()) do
		if box.still then Show.Mover(box) end
	end
	Focus.Nest()
	Plate.Dirty()
end

-- The same after the pick went from `was` to `now`. Both can be nil.
function Show.Parts(was, now)
	local from, to = Show.Group(was), Show.Group(now)
	if from == to then return end
	Show.Joined(from)
	Show.Joined(to)
end

-- Outlines the place a dragged part has in its group: dashed with its name, and a full line while a drop would put it
-- back. nil hides it. Show.lands: whether it would go back now.
function Show.Home(box)
	local h = Show.home
	local parts = box and box.partOf and rawget(box.partOf, "partSet")
	local l, b, w, tall
	if parts then l, b, w, tall = parts.seat(box) end
	if not l then
		Show.lands = false
		if h and h:IsShown() then
			h.overlay:Look("empty")
			h:Hide()
		end
		return
	end
	if not h then
		h = CreateFrame("Frame", nil, UIParent)
		Show.home = h
		h:Hide()
		Focus.Stand(h, "HIGH", Plate.LEVEL)
		h.overlay = HUD.Overlay(h)
		h.name = UI.Words(h, UI.TitleFont(Plate.SIZE), UI.colors.text, { world = true, wrap = false, justify = "CENTER" })
	end
	if h.words ~= box.title then
		h.words = box.title
		h.name:SetText(box.title or "")
		h.l = nil
	end
	if h.l ~= l or h.b ~= b or h.w ~= w or h.tall ~= tall then
		h.l, h.b, h.w, h.tall = l, b, w, tall
		h:ClearAllPoints()
		h:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
		h:SetSize(w, tall)
		h.name:ClearAllPoints()
		-- Above the place if it's too small for the name.
		local wide = h.name:GetStringWidth()
		if issecretvalue(wide) or not wide or wide + 2 * Plate.FIT > w or tall < Plate.TALL then
			h.name:SetPoint("BOTTOM", h, "TOP", 0, Plate.GAP)
		else
			h.name:SetPoint("CENTER")
		end
		h.overlay.w, h.overlay.h = w, tall
		h.overlay:Paint()
	end
	Show.lands = parts.lands(box) == true
	h.overlay:Look(Show.lands and "picked" or "empty")
	h:Show()
end

-- Parts of a piece, like the rows of the cooldown manager. A part is joined (built into its group, and moved with it) or
-- out (placed by the player like any other piece).
--   HUD.SetPart(box, group, out)   group: the group's box, or nil for a part this character doesn't have. Does nothing
--                                  if nothing changed. A part that is out always shows in Edit Mode, whatever is picked
--                                  under Show. Call it after the part's state and SetStill, because it asks box.hidesRow
--   group.partSet                    a table from the group's addon:
--     list() -> { box, ... }       the parts this character has, joined and out, in order. It can be the same table each time
--     seat(box) -> l, b, w, h      the part's place in the group in UIParent units, also while it's out. nil: it has none
--     lands(box) -> bool           whether the dragged part would go back if dropped now. Runs on every step of a drag
--     take(box), back(box), all()  take a part out, put it back, put all back
--     move(box, step, ask) -> bool moves a joined part one place in the order (-1 up, 1 down). false if it can't. ask: only
--                                  check
--   box.hidesRow(setting) -> bool  hides one of the game's settings from the part's panel (Theirs.lua)
-- A joined part has a mover only while its group or another joined part is picked, even if it's `still`. A drag takes it
-- out: its addon changes the part's state on SHY_HUD_MOVED.
-- Bus: "SHY_HUD_PART" (box) after a change.
function HUD.SetPart(box, group, out)
	group = group or false
	out = group and out == true
	if (box.partOf or false) == group and (box.partOut or false) == out then return end
	local was, before = box.partOut == true, box.partOf or nil
	box.partOf, box.partOut = group, out
	-- Unsaved values of settings the panel hides now couldn't be seen or undone there.
	if was and not out and HUD.Theirs and HUD.Theirs.DropHidden then HUD.Theirs.DropHidden(box) end
	if unlocked then
		Show.Follow(box)
		-- The picked part may have been the reason the others could be reached.
		if box == selected then Show.Joined(group or before) end
		Plate.Dirty()
	end
	Shy:Fire("SHY_HUD_PART", box)
end

-- Returns the group of a part, and whether it's out. nil for any other piece.
function HUD.PartOf(box)
	local group = box and box.partOf
	if not (group and rawget(group, "partSet")) then return nil end
	return group, box.partOut == true
end

function Show.On(group)
	-- Edit Mode was opened for one piece (HUD.Only).
	if Show.only then return false end
	local kept = Show.Kept()
	return kept.everything == true or (group ~= nil and kept[group] == true)
end

-- Whether a piece is hidden because it is turned off. False while it is picked, dragged or found by name.
function Show.Off(box)
	local switch = box.switch
	if not switch or switch.get() then return false end
	return not (box == selected or box == dragging or box.found)
end

-- Whether Edit Mode should show a piece, even if normal play wouldn't now.
function Show.Asked(box)
	if not unlocked or HUD.bare then return false end
	if box == selected or box == dragging or box.found then return true end
	if Show.Off(box) then return false end
	return Show.Screen(box) or Show.On(box.group)
end

-- Whether a Shy box has a visible header. It counts as drawn then, even with nothing in it. This runs before the box
-- shows, so the header's IsShown is checked and not IsVisible.
function Show.Headed(box)
	if box.foreign then return false end
	local g = HUD.Grip and HUD.Grip(box)
	local on = g and g.on or box
	local strip = on.shyStrip
	return strip ~= nil and not on.shyHeadless and strip:IsShown() and (on == box or on:IsShown())
end

-- Shows or hides a piece and its example after Show.Asked may have changed for it.
function Show.Follow(box)
	if not unlocked then return end
	Samples.Follow(box)
	if box.foreign then
		if box.mover then box.mover:SetShown(MoverShown(box)) end
	else
		HUD.Update(box)
	end
end

-- Whether Edit Mode could show a piece at all, for the counts in HUD.Groups. A hidden game frame only counts if it has a
-- place to show (`ghost`).
function Show.Could(box)
	if not box.mover or box.retired or box.still or box.carried or box.leader or box.ownDrag or not Active(box) then return false end
	local switch = box.switch
	if switch and not switch.get() then return false end
	if not box.foreign or Visible(box.foreign) then return true end
	local ghost = box.ghost
	if type(ghost) == "function" then return ghost(box) == true end
	return ghost == true
end

function Show.Changed()
	if unlocked then
		for _, box in ipairs(boxes) do HUD.Update(box) end
		Samples.Look()
		ShowMovers()
	end
	Shy:Fire("SHY_HUD_GROUPS")
end

function HUD.Groups()
	local kept, counts, all = Show.Kept(), {}, 0
	for _, box in ipairs(boxes) do
		if not Show.Screen(box) and Show.Could(box) then
			all = all + 1
			counts[box.group] = (counts[box.group] or 0) + 1
		end
	end
	local list = {}
	for i, id in ipairs(Show.ORDER) do
		list[i] = { id = id, label = Show.LABEL[id], count = counts[id] or 0, on = kept[id] == true }
	end
	list[#list + 1] = { id = "everything", label = Show.LABEL.everything, count = all, on = kept.everything == true }
	return list
end

-- Returns how many groups are turned on, and whether Everything is. Creates no tables, unlike HUD.Groups.
function HUD.GroupsOn()
	local kept, n = Show.Kept(), 0
	for _, id in ipairs(Show.ORDER) do
		if kept[id] == true then n = n + 1 end
	end
	return n, kept.everything == true
end

function HUD.SetGroup(id, on)
	if not Show.LABEL[id] then return end
	local kept = Show.Kept()
	if kept == Show.START then
		kept = {}
		for group in pairs(Show.START) do kept[group] = true end
		core.db.hudUp = kept
	end
	on = on and true or nil
	local waited = Show.only
	Show.only = nil
	if kept[id] == on and not waited then return end
	kept[id] = on
	Show.Changed()
end

-- Whether Edit Mode was opened for one piece (HUD.OpenAt). The groups stay hidden then, until the player changes one of
-- them or closes Edit Mode.
function HUD.Only()
	return Show.only == true
end

---------------------------------------------------------------------------
-- Plate: the names of the pieces in Edit Mode
---------------------------------------------------------------------------
-- Only empty places have a name at rest, in the middle. If the place is smaller than its name, the name goes above it on
-- a dark plate, or below it at the top of the screen. Names are never cut and never touch. Where two would, the one of
-- the smaller place goes above. Every other piece, and a place without room for its name, shows it on the chip while the
-- mouse is over it. The picked piece has its name on its tab. A dragged piece has the chip above it, with its position or
-- size.

-- The left and bottom of a name (wide x tall) for one way: "CENTER", "ABOVE" or "BELOW". nil if there is no room.
-- sw, sh: the size of the screen. All in UIParent units.
function Plate.At(o, way, wide, tall, sw, sh)
	local x = math.max(0, math.min(o.l + o.w / 2 - wide / 2, sw - wide))
	local off = Plate.GAP + LINE.EDGE
	local y
	if way == "CENTER" then
		if wide > o.w then return nil end
		y = o.b + o.h / 2 - tall / 2
	elseif way == "ABOVE" then
		y = o.b + o.h + off
		if y + tall > sh then return nil end
	else
		y = o.b - off - tall
		if y < 0 then return nil end
	end
	return math.floor(x + 0.5), math.floor(y + 0.5)
end

-- Whether a name there would be closer than Plate.GAP to one of the first `n` names in Plate.at.
function Plate.Touches(x, y, wide, tall, n)
	local at, gap = Plate.at, Plate.GAP
	for i = 1, n do
		local q = at[i]
		local p = q.plate
		if x < p.x + p.wide + gap and p.x < x + wide + gap and y < p.y + p.tall + gap and p.y < y + tall + gap then
			return true
		end
	end
	return false
end

-- Places a name or the chip (`p`). It is anchored to its piece, so it moves with it.
function Plate.Put(p, o, way, x, y, wide, tall, level)
	local to = o.over or o.frame
	local strata = o.frame:GetFrameStrata()
	if (STRATA[strata] or 0) < STRATA.HIGH then strata = "HIGH" end
	if p.strata ~= strata then
		p.strata = strata
		p:SetFrameStrata(strata)
	end
	if p.level ~= level then
		p.level = level
		p:SetFrameLevel(level)
	end
	if p.wide ~= wide or p.tall ~= tall then
		p.wide, p.tall = wide, tall
		p:SetSize(wide, tall)
	end
	local dx = x + wide / 2 - (o.l + o.w / 2)
	local dy = way == "CENTER" and 0 or (y - (way == "ABOVE" and o.b + o.h or o.b - tall))
	if p.way == way and p.to == to and p.dx == dx and p.dy == dy then return end
	p.way, p.to, p.dx, p.dy = way, to, dx, dy
	p:ClearAllPoints()
	if way == "CENTER" then
		p:SetPoint("CENTER", to, "CENTER", dx, 0)
	elseif way == "ABOVE" then
		p:SetPoint("BOTTOM", to, "TOP", dx, dy)
	else
		p:SetPoint("TOP", to, "BOTTOM", dx, dy)
	end
end

-- The frame level of a name, above its piece's outline.
function Plate.Level(o)
	return math.max(Plate.LEVEL, (o.frame.baseLevel or 0) + RAISE + 1)
end

-- Raises a piece's name above its outline again after the outline got another strata or level. Other names aren't
-- touched.
function Plate.Restand(box)
	local o = box.mover and box.mover.overlay
	if not (o and o.plate and o.way) then return end
	local p = o.plate
	Plate.Put(p, o, o.way, p.x, p.y, p.wide, p.tall, Plate.Level(o))
end

-- Sorts the biggest pieces first, so that the name of the smaller one has to make room.
function Plate.Before(a, b)
	local aa, ba = a.w * a.h, b.w * b.h
	if aa ~= ba then return aa > ba end
	return Plate.order[a] < Plate.order[b]
end

-- The chip is a small panel above all names. It shows the name and position of the dragged piece, or the name of the
-- piece under the mouse if that had no room. There is only one.
function Plate.MakeChip()
	local chip = Plate.chip
	if chip then return chip end
	chip = CreateFrame("Frame", nil, Plate.layer)
	Plate.chip = chip
	chip:Hide()
	-- The values Plate.Chip and Plate.Put compare with. Created here, so the table doesn't grow during a drag.
	chip.up, chip.fits, chip.words, chip.said, chip.px, chip.py = false, false, false, false, false, false
	chip.strata, chip.level, chip.wide, chip.tall, chip.way, chip.to, chip.dx, chip.dy = false, false, false, false, false, false, false, false
	UI.Panel(chip, { looks = true, brackets = false, line = false })
	chip.name = UI.Text(chip, "", UI.HEAD.window.text, true, UI.colors.head)
	chip.name:SetWordWrap(false)
	chip.name:SetPoint("TOP", 0, -Plate.CHIP.top)
	chip.more = UI.Text(chip, "", UI.TYPE.note, false, UI.colors.dim)
	chip.more:SetWordWrap(false)
	chip.more:SetPoint("TOP", chip.name, "BOTTOM", 0, -2)
	return chip
end

-- Shows the chip for overlay `o`, or hides it without one. more: a second line, or nil. above: never in the middle.
function Plate.Chip(o, words, more, above)
	local chip = Plate.chip
	if not o then
		if chip and chip.up then
			chip.up = false
			chip:Hide()
		end
		Plate.chipOn = false
		return
	end
	if not chip then chip = Plate.MakeChip() end
	if chip.words ~= words or chip.said ~= more or not chip.fits then
		if chip.words ~= words or not chip.fits then
			chip.name:SetText(words)
			Theme.LetterNow(chip.name)
		end
		chip.more:SetText(more or "")
		chip.more:SetShown(more ~= nil)
		local wide, also = chip.name:GetStringWidth(), more and chip.more:GetStringWidth() or 0
		if not wide or issecretvalue(wide) then wide = 40 end
		if not also or issecretvalue(also) then also = 0 end
		chip.fits = math.ceil(math.max(wide, also)) + 2 * Plate.CHIP.pad
	end
	local wide = chip.fits
	local tall = more and Plate.CHIP.two or Plate.CHIP.one
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local way, x, y
	if not above and tall <= o.h then
		way = "CENTER"
		x, y = Plate.At(o, way, wide, tall, sw, sh)
	end
	if not x then
		way = "ABOVE"
		x, y = Plate.At(o, way, wide, tall, sw, sh)
	end
	if not x then
		way = "BELOW"
		x, y = Plate.At(o, way, wide, tall, sw, sh)
	end
	if not x then way, x, y = "CENTER", math.floor(o.l + o.w / 2 - wide / 2 + 0.5), math.floor(o.b + o.h / 2 - tall / 2 + 0.5) end
	Plate.Put(chip, o, way, x, y, wide, tall, Plate.CHIP.level)
	chip.px, chip.py, chip.words, chip.said = x, y, words, more
	Plate.chipOn = o
	if not chip.up then
		chip.up = true
		chip:Show()
	end
end
-- Makes the chip and the tab measure their text again. A theme can change the font.
function Plate.Refit()
	if Plate.chip then Plate.chip.fits = false end
	local tab = Focus.frame and Focus.frame.tab
	if not tab then return end
	tab.wide = nil
	if unlocked and Focus.box then
		Focus.Say(tab.said, tab.also)
		Focus.Lay()
	end
end
-- one, two: its height with one or two lines. level: above the picked piece and its handles.
Plate.CHIP = { pad = 10, top = 5, one = 24, two = 40, level = 9600,
	soon = 0.1 }   -- seconds after Edit Mode first opens that it is made

-- A piece's position as text for the player. The last one is kept, because this runs on every step of a drag.
function Plate.Where(box)
	if box == dragging and Show.lands then return Plate.HOME end
	if box == dragging and box.docking and box.docking.words then return box.docking.words end
	if box == dragging and Hand.why then return Hand.why end
	local across, x, up, y = HUD.Stands(box)
	if not across then return nil end
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)
	local free = box == dragging and box.wasSeated == true
	if Plate.wAcross == across and Plate.wX == x and Plate.wUp == up and Plate.wY == y and Plate.wFree == free then
		return Plate.wStr
	end
	local a = across == "LEFT" and (x .. " from the left") or across == "RIGHT" and (x .. " from the right")
		or x == 0 and "in the middle" or x > 0 and (x .. " right of middle") or (-x .. " left of middle")
	local b = up == "BOTTOM" and (y .. " up") or up == "TOP" and (y .. " down")
		or y == 0 and "level with the middle" or y > 0 and (y .. " above middle") or (-y .. " below middle")
	local text = free and (Plate.FREE .. a .. ", " .. b) or (a .. ", " .. b)
	Plate.wAcross, Plate.wX, Plate.wUp, Plate.wY, Plate.wFree, Plate.wStr = across, x, up, y, free, text
	return text
end
Plate.FREE = "Free, "
Plate.HOME = "goes back in"

-- Pieces of a group up to this far apart, in UIParent units, share one line.
Plate.REACH = 16

-- Follows the hosts of a docked piece up to the last one, the root of its group. Stops at a dragged piece, because that
-- has left its group.
function Plate.Root(box)
	local root = box
	for _ = 1, DEPTH do
		if root == dragging then return root end
		local host = root.dockedOn and DockSide(root) and Host(root)
		if not host or host == dragging then return root end
		root = host
	end
	return root
end

-- Strip number `i` of a piece's part of the group's line, created when needed: the line and its dark edge.
function Plate.Strip(o, i)
	local segs = o.segs
	if not segs then
		segs = {}
		o.segs = segs
	end
	local s = segs[i]
	if not s then
		s = { line = o.frame:CreateTexture(nil, "BORDER"), dark = o.frame:CreateTexture(nil, "BORDER", nil, -1), up = false }
		s.line:Hide()
		s.dark:Hide()
		Theme.Paint(s.dark, 0, 0, 0, LINE.EDGE_A)
		segs[i] = s
	end
	return s
end

-- Shows the first n strips. back: its piece is picked, so the strips step back like the other outlines.
function Plate.Segs(o, n, color, back)
	local segs = o.segs
	local a = back and LINE.A * LINE.BACK or LINE.A
	for i = 1, #segs do
		local seg = segs[i]
		local up = i <= n
		if seg.up ~= up then
			seg.up = up
			seg.line:SetShown(up)
			seg.dark:SetShown(up)
		end
		if up and (seg.ink ~= color or seg.a ~= a) then
			seg.ink, seg.a = color, a
			Theme.Paint(seg.line, color, a)
			Theme.Paint(seg.dark, 0, 0, 0, back and LINE.EDGE_A * LINE.BACK or LINE.EDGE_A)
		end
	end
end

-- Finds the parts of one edge that other pieces cover, so the outline can leave them out. The edge goes
-- from a to b at position `at`; `flat` means it is horizontal. Fills Plate.cut with pairs of start and end, sorted by
-- start, and returns how many there are.
Plate.cut = { n = 0 }
function Plate.Runs(a, b, at, flat, own, all)
	local n = 0
	local spans = Plate.cut
	for _, q in ipairs(all) do
		if q ~= own and not q.inside then
			local lo, hi, across1, across2
			if flat then lo, hi, across1, across2 = q.gl, q.gr, q.gb, q.gt else lo, hi, across1, across2 = q.gb, q.gt, q.gl, q.gr end
			if at > across1 and at < across2 and hi > a and lo < b then
				n = n + 1
				spans[2 * n - 1], spans[2 * n] = math.max(a, lo), math.min(b, hi)
			end
		end
	end
	-- Insertion sort, there are only a few.
	for i = 2, n do
		local s, e, j = spans[2 * i - 1], spans[2 * i], i - 1
		while j >= 1 and spans[2 * j - 1] > s do
			spans[2 * j + 1], spans[2 * j + 2] = spans[2 * j - 1], spans[2 * j]
			j = j - 1
		end
		spans[2 * j + 1], spans[2 * j + 2] = s, e
	end
	spans.n = n
	return n
end

-- Places strip `i` of a piece's outline from x1, y1 to x2, y2 (UIParent units), with its dark edge around it. It is
-- anchored to `to`, whose scale relative to UIParent is `s`.
function Plate.Run(o, i, x1, y1, x2, y2, s, to)
	local seg = Plate.Strip(o, i)
	local ox, oy, w, h = (x1 - o.l) / s, (y1 - o.b) / s, (x2 - x1) / s, (y2 - y1) / s
	if seg.to == to and seg.ox == ox and seg.oy == oy and seg.w == w and seg.h == h and seg.s == s then return end
	seg.to, seg.ox, seg.oy, seg.w, seg.h, seg.s = to, ox, oy, w, h, s
	local E = LINE.EDGE
	seg.line:ClearAllPoints()
	seg.line:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", ox, oy)
	seg.line:SetSize(w, h)
	seg.dark:ClearAllPoints()
	seg.dark:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", (x1 - E - o.l) / s, (y1 - E - o.b) / s)
	seg.dark:SetSize((x2 - x1 + 2 * E) / s, (y2 - y1 + 2 * E) / s)
end

-- The housing behind a piece, if it is visible, and its left, bottom, right and top.
function Plate.House(box)
	local H = Shy.Housings
	local h = H and (H.Around(box) or H.Groups.Of(box))
	if not (h and h.frame and h.frame:IsShown()) then return nil end
	local alpha = h.frame:GetEffectiveAlpha()
	if issecretvalue(alpha) or alpha < 0.05 then return nil end
	local l, b, r, t = h:Rect()
	if not l then return nil end
	return h, l, b, r, t
end

-- Whether a piece's line is just its four edges, which its normal outline draws: nothing covers a part of it, it isn't in
-- a housing and it hasn't grown toward another one (Plate.Meet).
function Plate.Alone(o, drawn, W)
	if o.gl ~= o.l or o.gb ~= o.b or o.gr ~= o.l + o.w or o.gt ~= o.b + o.h then return false end
	local half = W / 2
	return Plate.Runs(o.gl, o.gr, o.gt - half, true, o, drawn) + Plate.Runs(o.gl, o.gr, o.gb + half, true, o, drawn)
		+ Plate.Runs(o.gb, o.gt, o.gl + half, false, o, drawn) + Plate.Runs(o.gb, o.gt, o.gr - half, false, o, drawn) == 0
end

-- Closes the gap between two rects of a group that are side by side, by growing the smaller one into the other. gl, gb, gr
-- and gt are what grows, rl, rb, rr and rt the rects before. W: width of the line.
function Plate.Meet(a, b, W)
	local across = math.min(a.rr, b.rr) - math.max(a.rl, b.rl)
	local up = math.min(a.rt, b.rt) - math.max(a.rb, b.rb)
	if up > 0 and across <= W and across >= -Plate.REACH then
		local small, big = a, b
		if a.rt - a.rb > b.rt - b.rb then small, big = b, a end
		if small.rl < big.rl then
			small.gr = math.max(small.gr, big.rl + 2 * W)
		else
			small.gl = math.min(small.gl, big.rr - 2 * W)
		end
	elseif across > 0 and up <= W and up >= -Plate.REACH then
		local small, big = a, b
		if a.rr - a.rl > b.rr - b.rl then small, big = b, a end
		if small.rb < big.rb then
			small.gt = math.max(small.gt, big.rb + 2 * W)
		else
			small.gb = math.min(small.gb, big.rt - 2 * W)
		end
	end
end

-- Draws one line around each group of docked pieces, on the edges of their panels. A housing counts as one panel, for all
-- pieces in it, and the first of them draws its part of the line. Where pieces overlap, no line goes through the other
-- one, so a small piece inside a bigger one has no line until the mouse is over it (o.inside is set on it). Empty places
-- keep their dashes and don't count. Runs when Edit Mode opens and when a piece or a dock changes, but not on the steps
-- of a drag, since a group moves as one.
--   pool     the lists in byRoot, reused each time
--   drawn    every piece with a rect
--   houses   housing -> the `turn` it was last counted in
Plate.groups = { byRoot = {}, roots = {}, pool = {}, houses = setmetatable({}, { __mode = "k" }), drawn = {}, turn = 0 }
function Plate.Groups()
	local G = Plate.groups
	local byRoot, roots, pool, houses, cut = G.byRoot, G.roots, G.pool, G.houses, Plate.cut
	for i = #roots, 1, -1 do
		local list = byRoot[roots[i]]
		for k = #list, 1, -1 do list[k] = nil end
		byRoot[roots[i]] = nil
		roots[i] = nil
	end
	local turn = G.turn + 1
	G.turn = turn
	local drawn, count = G.drawn, 0
	for _, o in ipairs(Plate.all) do
		o.joined, o.inside = nil, nil
		local box = o.box
		if box and o.laid and not o.hidden and not o.vacant and box ~= dragging then
			local root = Plate.Root(box)
			local list = byRoot[root]
			if not list then
				local n = #roots + 1
				list = pool[n] or {}
				pool[n] = list
				byRoot[root] = list
				roots[n] = root
			end
			local h, l, b, r, t = Plate.House(box)
			o.joined = true
			local first = not (h and houses[h] == turn)
			if h then
				houses[h] = turn
			else
				l, b, r, t = o.l, o.b, o.l + o.w, o.b + o.h
			end
			if first then
				o.rl, o.rb, o.rr, o.rt = l, b, r, t
				list[#list + 1] = o
				count = count + 1
				drawn[count] = o
			end
		end
	end
	for i = #drawn, count + 1, -1 do drawn[i] = nil end
	local W, game = UI.Px(LINE.WIDE, UI.Per(UIParent), 1), UI.LookGameArt()
	for _, o in ipairs(drawn) do
		o.gl, o.gb, o.gr, o.gt = o.rl, o.rb, o.rr, o.rt
		for _, q in ipairs(drawn) do
			-- Of two with the same rect only the later one keeps its line.
			if q ~= o and not q.inside and q.rl <= o.rl + W and q.rb <= o.rb + W and q.rr >= o.rr - W and q.rt >= o.rt - W then
				o.inside = true
				break
			end
		end
	end
	for _, o in ipairs(Plate.all) do
		if o.laid and o.vacant and o.box and o.box.still then
			-- A joined part is on its group. Only the one under the mouse or picked is outlined.
			o.inside = true
		elseif o.laid and o.vacant and o.box and Show.Screen(o.box) then
			local covered = 0
			for _, q in ipairs(drawn) do
				local w = math.min(o.l + o.w, q.rr) - math.max(o.l, q.rl)
				local h = math.min(o.b + o.h, q.rt) - math.max(o.b, q.rb)
				if w > 0 and h > 0 and not q.inside then covered = covered + w * h end
			end
			if covered >= LINE.COVERED * o.w * o.h then o.inside = true end
		end
	end
	-- Of two empty places on each other, only the larger one keeps its outline and name. A smaller one whose group the
	-- player turned on under Show keeps them too, or the choice would seem to do nothing.
	local every = Show.On("everything")
	for i, o in ipairs(Plate.all) do
		if o.laid and o.vacant and o.box and not o.inside and (Show.Screen(o.box) or not every and Show.START[o.box.group]) then
			local size = o.w * o.h
			for k, q in ipairs(Plate.all) do
				if q ~= o and q.laid and q.vacant and q.box and not q.hidden and not q.inside then
					local w = math.min(o.l + o.w, q.l + q.w) - math.max(o.l, q.l)
					local h = math.min(o.b + o.h, q.b + q.h) - math.max(o.b, q.b)
					local more = q.w * q.h - size
					if w > 0 and h > 0 and w * h >= LINE.COVERED * size and (more > 0 or more == 0 and k < i) then
						o.inside = true
						break
					end
				end
			end
		end
	end
	for _, root in ipairs(roots) do
		local list = byRoot[root]
		for i = 1, #list do
			for k = i + 1, #list do
				if not (list[i].inside or list[k].inside) then Plate.Meet(list[i], list[k], W) end
			end
		end
	end
	for _, o in ipairs(drawn) do
		o.runs = nil
		if not (o.inside or game) and Plate.Alone(o, drawn, W) then
			o.joined = nil
		elseif not (o.inside or game) then
			local runs, to = 0, o.over or o.frame
			local s = o.frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
			if issecretvalue(s) or not s or s <= 0 then s = 1 end
			-- Sides: 1 top, 2 bottom, 3 left, 4 right.
			for side = 1, 4 do
				local flat = side <= 2
				local at = side == 1 and o.gt or side == 2 and o.gb or side == 3 and o.gl or o.gr
				local a, b = flat and o.gl or o.gb, flat and o.gr or o.gt
				local mid = (side == 1 or side == 4) and at - W / 2 or at + W / 2
				local n = Plate.Runs(a, b, mid, flat, o, drawn)
				local from = a
				for k = 1, n + 1 do
					local stop = k <= n and cut[2 * k - 1] or b
					if stop - from > W then
						runs = runs + 1
						if flat then
							local y1 = side == 1 and at - W or at
							Plate.Run(o, runs, from, y1, stop, y1 + W, s, to)
						else
							local x1 = side == 3 and at or at - W
							Plate.Run(o, runs, x1, from, x1 + W, stop, s, to)
						end
					end
					if k <= n then from = math.max(from, cut[2 * k]) end
				end
			end
			o.runs = runs
		end
	end
	for _, o in ipairs(Plate.all) do
		if o.laid or o.joined or o.grouped then
			o.grouped = o.joined
			if not o.joined then o.runs = nil end
			o:Paint()
		end
	end
end

-- Whether a rect (UIParent units) overlaps neither the Edit Mode panel nor the outline of a piece other than `own`. Uses
-- the positions from the last Plate.Lay.
function Plate.Free(x, y, w, h, own)
	local reach = Plate.GAP
	if toolbar:IsShown() then
		local l, b, tw, th = Rect(toolbar)
		if l and x < l + tw and l < x + w and y < b + th and b < y + h then return false end
	end
	for _, q in ipairs(Plate.all) do
		local box = q.box
		if q.laid and q.l and not q.hidden and not q.aside and box ~= own then
			if x < q.l + q.w + reach and q.l - reach < x + w and y < q.b + q.h + reach and q.b - reach < y + h then
				return false
			end
		end
	end
	return true
end

-- Runs on each step of a drag or resize. Updates the position or size shown for that piece, on its tab if it is picked,
-- else on the chip, and the distances around it. The other names stay as they are.
function Plate.Hand(box)
	box = box or dragging
	local o = box and box.mover and box.mover.overlay
	local tabbed = o ~= nil and Focus.box == box and Focus.frame ~= nil
	if not (o and (tabbed or Plate.chipOn == o) and (box == dragging or box == Plate.sizing)) then
		Plate.Dirty()
		return
	end
	local l, b, w, h = Rect(o.over or o.frame)
	if not l then return end
	local sized = box == Plate.sizing
	local said
	if tabbed then said = Focus.frame.tab.also else said = Plate.chip.said end
	if l == o.l and b == o.b and w == o.w and h == o.h and said ~= nil and (not sized or said == Plate.sized) then return end
	o.l, o.b, o.w, o.h = l, b, w, h
	local words = sized and Plate.sized or Plate.Where(box)
	if tabbed then
		Focus.Say(o.said, words)
		Focus.Lay()
	else
		Plate.Chip(o, o.said, words, true)
	end
	Measure.Lay()
end

-- Returns true if the frame of the picked piece or the chip covers part of this outline's name, else nil. The chip of a
-- dragged piece doesn't count, because it moves every frame.
function Plate.Covered(o)
	local p, chip = o.plate, Plate.chip
	if o.box ~= Focus.box and Focus.Covers(p.x, p.y, p.wide, p.tall) then return true end
	if not Plate.chipOn or Plate.chipOn == o or HUD.InHand() then return nil end
	return (p.x < chip.px + chip.wide and chip.px < p.x + p.wide and p.y < chip.py + chip.tall and chip.py < p.y + p.tall) or nil
end

-- Hides the names that are covered, and shows the others again.
function Plate.Under()
	local at = Plate.at
	for i = 1, #at do
		local o = at[i]
		local under = Plate.Covered(o)
		if o.under ~= under then
			o.under = under
			Plate.Shown(o, o.way ~= nil and o.state ~= "picked" and not o.aside and not under)
		end
	end
end

-- Shows a piece's size as `words` while it is resized with a handle (Grip.lua). nil ends it. Returns false if the piece
-- has no visible outline, so the caller has to show the size itself.
function HUD.SaySize(box, words)
	local m = box and box.mover
	if words and not (unlocked and m and m:IsShown() and m.overlay) then return false end
	local was = Plate.sizing
	Plate.sizing, Plate.sized = words and box or false, words or false
	-- Its example may have to show or hide.
	if was ~= Plate.sizing then
		if was then Show.Follow(was) end
		if Plate.sizing then Show.Follow(Plate.sizing) end
		Plate.Dirty()
	elseif Plate.sizing then
		Plate.Hand(box)
	end
	return true
end

-- Places all names.
function Plate.Lay()
	Plate.dirty = false
	local items, n = Plate.items, 0
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	local hot, hand
	for _, o in ipairs(Plate.all) do
		local l, b, w, h
		if not o.hidden and Visible(o.frame) then l, b, w, h = Rect(o.over or o.frame) end
		local up = l ~= nil and w > 0 and h > 0
		if up then
			o.l, o.b, o.w, o.h = l, b, w, h
			if o.box ~= nil and (o.box == dragging or o.box == Plate.sizing) then hand = o elseif o.state == "hover" then hot = o end
		end
		o.laid, o.vacant = up, o:Empty()
		if up and o.vacant then
			o:Named()
			if o.drawn == "dash" then o:Dash() end   -- the dashes depend on its size
			if o.box then Plate.Dim(o.box) end
			n = n + 1
			items[n] = o
			local wide = o.label:GetStringWidth()
			if not wide or issecretvalue(wide) then wide = 40 end
			wide = math.ceil(wide)
			o.fits = wide + 2 * Plate.FIT
		else
			o.way = nil
			Plate.Shown(o, false)
		end
	end
	for i = #items, n + 1, -1 do items[i] = nil end
	-- During a drag the lines stay as they are, except the dragged piece's.
	if HUD.InHand() then
		local held = dragging and dragging.mover and dragging.mover.overlay
		if held then held:Paint() end
	else
		Plate.Groups()
	end
	-- The position or size of the dragged piece goes on its tab if it is picked, else on the chip.
	local tabbed = hand ~= nil and hand.box == Focus.box and Focus.frame ~= nil
	if hand and not tabbed then
		Plate.Chip(hand, hand.said, hand.box == Plate.sizing and Plate.sized or Plate.Where(hand.box), true)
	else
		Plate.Chip(nil)
	end
	local picked = Focus.frame and Focus.box and Focus.box.mover
	if picked then
		Focus.Say(picked.overlay.said, tabbed and (hand.box == Plate.sizing and Plate.sized or Plate.Where(hand.box)) or nil)
		Focus.Lay()
	end
	-- The other names are placed after the drop.
	if tabbed then
		Measure.Lay()
		return
	end
	table.sort(items, Plate.Before)
	local at, laid = Plate.at, 0
	local chip = Plate.chipOn and Plate.chip
	for i = 1, n do
		local o = items[i]
		-- Plate.WAYS[1] is "CENTER". Skipped if the piece is smaller than its name.
		local first = (o.fits <= o.w and Plate.SIZE <= o.h) and 1 or 2
		local way, x, y, wide, tall
		for c = o.inside and 4 or first, 3 do
			local tw, tt = o.fits + 2 * (Plate.BACK.x - Plate.FIT), Plate.TALL + 2 * Plate.BACK.y
			if c == 1 then tw, tt = o.fits, math.min(Plate.TALL, o.h) end
			local tx, ty = Plate.At(o, Plate.WAYS[c], tw, tt, sw, sh)
			-- Above or below its piece, a name must not cover another piece's outline.
			if tx and not Plate.Touches(tx, ty, tw, tt, laid) and (c == 1 or Plate.Free(tx, ty, tw, tt, o.box)) then
				way, x, y, wide, tall = Plate.WAYS[c], tx, ty, tw, tt
				break
			end
		end
		-- No name where the chip is.
		if way and chip and x < chip.px + chip.wide and chip.px < x + wide and y < chip.py + chip.tall and chip.py < y + tall then
			way = nil
		end
		if way then
			laid = laid + 1
			at[laid] = o
			o.plate.x, o.plate.y = x, y
			Plate.Put(o.plate, o, way, x, y, wide, tall, Plate.Level(o))
		end
		o.way = way
		-- The picked piece keeps the place for its name, so the other names don't move when the pick changes.
		o.under = way ~= nil and Plate.Covered(o) or nil
		Plate.Shown(o, way ~= nil and o.state ~= "picked" and not o.aside and not o.under)
	end
	for i = #at, laid + 1, -1 do at[i] = nil end
	hot = hot or Plate.theirs
	if not hand and hot and Plate.Chips(hot) then
		Plate.Chip(hot, hot.said, nil, not hot.vacant)
		Plate.Under()
	end
	Measure.Lay()
end
-- Runs Plate.Lay on the frame after Plate.Dirty. During a drag it runs once at the start, for the chip or the tab, and
-- again after the drop. Plate.Hand updates the dragged piece in between.
Plate.run = Shy.Driver(Plate.driver, "hud: names laid", function()
	if not unlocked then
		Plate.inHand = false
		return false
	end
	if HUD.InHand() then
		if Plate.dirty and not Plate.inHand then
			Plate.inHand = true
			Plate.Lay()
		end
		return false
	end
	Plate.inHand = false
	if Plate.dirty then Plate.Lay() end
	return false
end)

-- Places the names again if a piece has moved or changed size since. Runs now and then in Edit Mode, because an addon
-- can move its piece without telling anyone.
function Plate.Moved()
	if Plate.dirty then return end
	for _, o in ipairs(Plate.all) do
		local l, b, w, h
		if not o.hidden and Visible(o.frame) then l, b, w, h = Rect(o.over or o.frame) end
		local up = l ~= nil and w > 0 and h > 0
		if up ~= (o.laid == true) or (up and (l ~= o.l or b ~= o.b or w ~= o.w or h ~= o.h)) then
			Plate.Dirty()
			return
		end
	end
end
for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED", "SHY_HUD_SCALED", "SHY_HUD_PLACES", "SHY_HUD_RELAID", "SHY_HUD_SAMPLES",
	"SHY_HUD_BARE", "SHY_HUD_GROUPS", "SHY_HOUSINGS" }) do
	Shy:On(event, Plate.Dirty)
end
-- A theme can switch between our line and the game's highlight.
Shy:On("SHY_THEME", function()
	for _, o in ipairs(Plate.all) do o:Paint() end
	Focus.Art()
	guides.Dress()
	Plate.Refit()
	Plate.Dirty()
end)
Shy:On("SHY_HUD_SIZING", function(box) Plate.Hand(box) end)

-- Where a piece's name is. Returns whether it shows, "CENTER", "ABOVE" or "BELOW", its left, bottom and width, the width
-- of the text, and whether it is on the chip.
function HUD.Plate(box)
	Plate.Lay()
	local o = box.mover and box.mover.overlay
	if not o then return false end
	if Plate.chipOn == o then
		local chip = Plate.chip
		return true, chip.way, chip.px, chip.py, chip.wide, chip.name:GetStringWidth(), true
	end
	if not (o.plate and o.way) or o.state == "picked" or o.aside or o.under then return false end
	return true, o.way, o.plate.x, o.plate.y, o.plate.wide, o.label:GetStringWidth(), false
end

-- A list of all names that show, except on the chip. The highlights of the game's Edit Mode have names too. Fields:
--   words, left, bottom, width, tall
--   wide         width of the text
--   where        "CENTER", "ABOVE" or "BELOW"
--   midX, midY   the middle of the piece
--   box          nil for a highlight of the game
--   on           "place" if it is in its place, or "chip" for a dark plate above or below it
--   ink          alpha of the text
function HUD.Plates()
	Plate.Lay()
	local list = {}
	for _, o in ipairs(Plate.at) do
		local _, _, _, ink = o.label:GetTextColor()
		if o.state ~= "picked" and not o.aside and not o.under then list[#list + 1] = { words = o.label:GetText(), left = o.plate.x, bottom = o.plate.y, width = o.plate.wide, tall = o.plate.tall,
			wide = o.label:GetStringWidth(), where = o.way, midX = o.l + o.w / 2, midY = o.b + o.h / 2, box = o.box,
			on = o.way ~= "CENTER" and "chip" or "place", ink = ink } end
	end
	return list
end

-- Returns how a piece's outline is drawn (o.drawn in Overlay:Paint), then the left, bottom, width and height of its mover.
-- nil if the mover is hidden.
function HUD.Mark(box)
	local m = box.mover
	local o = m and m.overlay
	if not (o and o.dressed and m:IsShown()) then return nil end
	return o.drawn, Rect(m)
end

-- What the chip shows and where, or nil while it is hidden.
function HUD.Chip()
	Plate.Lay()
	local chip = Plate.chipOn and Plate.chip
	if not chip then return nil end
	return { words = chip.words, more = chip.said, where = chip.way, left = chip.px, bottom = chip.py, width = chip.wide,
		tall = chip.tall, box = Plate.chipOn.box }
end

---------------------------------------------------------------------------
-- Measure: distances around the piece being moved or sized
---------------------------------------------------------------------------
-- A line with a number goes to the nearest piece on each side and to the nearest edges of the screen. If the piece is
-- centered on the screen, the middle line of the screen shows too.
--   NEAR, EDGE, MID   alpha of those three kinds of lines
--   LEAST             a smaller distance gets no line
--   IN                how far from the edge of the screen the number is
Measure.NEAR, Measure.EDGE, Measure.MID, Measure.LEAST, Measure.IN = 0.7, 0.4, 0.22, 1, 22
Measure.PILL = { tall = 14, pad = 5, size = UI.TYPE.small }
Measure.lines, Measure.pills, Measure.used, Measure.said = {}, {}, 0, 0
Measure.layer = CreateFrame("Frame", nil, UIParent)
Measure.layer:SetAllPoints()
Measure.layer:SetFrameStrata("HIGH")
Measure.layer:SetFrameLevel(Plate.LEVEL - 10)
Measure.layer:Hide()

-- Draws a line from (x, y) to the right, or upwards with `up`.
function Measure.Line(x, y, long, up, alpha)
	local i = Measure.used + 1
	Measure.used = i
	local line = Measure.lines[i]
	if not line then
		line = Measure.layer:CreateTexture(nil, "ARTWORK")
		line:SetSnapToPixelGrid(false)
		line:SetTexelSnappingBias(0)
		Measure.lines[i] = line
	end
	if line.alpha ~= alpha then
		line.alpha = alpha
		Theme.Paint(line, Theme.Accent, alpha)
	end
	if line.x ~= x or line.y ~= y or line.long ~= long or line.up ~= up then
		line.x, line.y, line.long, line.up = x, y, long, up
		line:ClearAllPoints()
		line:SetPoint("BOTTOMLEFT", Measure.layer, "BOTTOMLEFT", x, y)
		line:SetSize(up and 1 or long, up and long or 1)
	end
	if not line.on then
		line.on = true
		line:Show()
	end
end

-- Draws the number of a distance centered on (x, y). `side` is only for HUD.Measured.
function Measure.Say(x, y, gap, side)
	local i = Measure.said + 1
	Measure.said = i
	local pill = Measure.pills[i]
	if not pill then
		pill = CreateFrame("Frame", nil, Measure.layer)
		pill:SetHeight(Measure.PILL.tall)
		pill.fill = pill:CreateTexture(nil, "ARTWORK")
		pill.fill:SetAllPoints()
		Theme.Paint(pill.fill, UI.colors.fill)
		pill.text = UI.Words(pill, UI.NameFont(Measure.PILL.size), UI.colors.onFill, { wrap = false, justify = "CENTER" })
		pill.text:SetPoint("CENTER")
		Measure.pills[i] = pill
	end
	gap = math.floor(gap + 0.5)
	if pill.gap ~= gap then
		pill.gap = gap
		pill.text:SetText(gap)
		local wide = pill.text:GetStringWidth()
		if not wide or issecretvalue(wide) then wide = 12 end
		pill:SetWidth(math.ceil(wide) + 2 * Measure.PILL.pad)
	end
	pill.side = side
	x, y = math.floor(x + 0.5), math.floor(y + 0.5)
	if pill.x ~= x or pill.y ~= y then
		pill.x, pill.y = x, y
		pill:ClearAllPoints()
		pill:SetPoint("CENTER", Measure.layer, "BOTTOMLEFT", x, y)
	end
	if not pill.on then
		pill.on = true
		pill:Show()
	end
end

-- Shows the distances of a piece for a moment, after an arrow key moved it.
Measure.STAY = 1.2   -- seconds
Measure.MOST = 6     -- the most distances shown at once: four to other pieces, two to the screen's edges
function Measure.Nudged(box)
	Measure.nudged, Measure.stamp = box, (Measure.stamp or 0) + 1
	local stamp = Measure.stamp
	C_Timer.After(Measure.STAY, function()
		if Measure.stamp ~= stamp then return end
		Measure.nudged = nil
		Measure.Lay()
	end)
	Measure.Lay()
end

-- Draws all lines and numbers for the piece being dragged, sized or nudged, or hides them.
function Measure.Lay()
	local box = unlocked and not HUD.bare and (dragging or Plate.sizing or Measure.nudged) or nil
	local l, b, w, h
	if box and box.mover and box.mover:IsShown() then l, b, w, h = Rect(Face(box)) end
	Measure.used, Measure.said, Measure.mid = 0, 0, false
	if l and w > 0 and h > 0 then
		local r, t = l + w, b + h
		local sw, sh = Hand.sw, Hand.sh
		if not Hand.held then sw, sh = UIParent:GetWidth(), UIParent:GetHeight() end
		local cx, cy = l + w / 2, b + h / 2
		-- The nearest piece on the left, right, bottom and top that overlaps it the other way. g*: the distance. a*: where
		-- the line goes, in the middle of the part both share.
		local gl, gr, gb, gt, al, ar, ab, at
		-- During a drag the other pieces were measured once, at its start.
		local hand = Hand.held and Hand.box == box
		for i = 1, hand and Hand.n or #boxes do
			local ol, ob, ow, oh
			if hand then
				local e = Hand.others[i]
				if e.shown then ol, ob, ow, oh = e.l, e.b, e.w, e.h end
			else
				local other = boxes[i]
				local m = other.mover
				if other ~= box and m and m:IsShown() and Visible(m) then ol, ob, ow, oh = Rect(Face(other)) end
			end
			do
				if ol and ow > 0 and oh > 0 then
					local o_r, ot = ol + ow, ob + oh
					local low, high = math.max(b, ob), math.min(t, ot)
					if high - low > 0 then
						if o_r <= l + 0.01 and (not gl or l - o_r < gl) then gl, al = l - o_r, (low + high) / 2 end
						if ol >= r - 0.01 and (not gr or ol - r < gr) then gr, ar = ol - r, (low + high) / 2 end
					end
					low, high = math.max(l, ol), math.min(r, o_r)
					if high - low > 0 then
						if ot <= b + 0.01 and (not gb or b - ot < gb) then gb, ab = b - ot, (low + high) / 2 end
						if ob >= t - 0.01 and (not gt or ob - t < gt) then gt, at = ob - t, (low + high) / 2 end
					end
				end
			end
		end
		local least, near = Measure.LEAST, Measure.NEAR
		if gl and gl >= least then
			Measure.Line(l - gl, al, gl, false, near)
			Measure.Say(l - gl / 2, al, gl, "LEFT")
		end
		if gr and gr >= least then
			Measure.Line(r, ar, gr, false, near)
			Measure.Say(r + gr / 2, ar, gr, "RIGHT")
		end
		if gb and gb >= least then
			Measure.Line(ab, b - gb, gb, true, near)
			Measure.Say(ab, b - gb / 2, gb, "BOTTOM")
		end
		if gt and gt >= least then
			Measure.Line(at, t, gt, true, near)
			Measure.Say(at, t + gt / 2, gt, "TOP")
		end
		-- The same rule as in HUD.Stands, without measuring again.
		local across = cx < sw / 3 and "LEFT" or cx > sw * 2 / 3 and "RIGHT" or "CENTER"
		local up = cy < sh / 3 and "BOTTOM" or cy > sh * 2 / 3 and "TOP" or "CENTER"
		local edge, inn = Measure.EDGE, Measure.IN
		if across == "LEFT" and l >= least then
			Measure.Line(0, cy, l, false, edge)
			Measure.Say(math.min(inn, l / 2), cy, l, "SCREEN_LEFT")
		elseif across == "RIGHT" and sw - r >= least then
			Measure.Line(r, cy, sw - r, false, edge)
			Measure.Say(sw - math.min(inn, (sw - r) / 2), cy, sw - r, "SCREEN_RIGHT")
		end
		if up == "BOTTOM" and b >= least then
			Measure.Line(cx, 0, b, true, edge)
			Measure.Say(cx, math.min(inn, b / 2), b, "SCREEN_BOTTOM")
		elseif up == "TOP" and sh - t >= least then
			Measure.Line(cx, t, sh - t, true, edge)
			Measure.Say(cx, sh - math.min(inn, (sh - t) / 2), sh - t, "SCREEN_TOP")
		end
		if math.abs(cx - sw / 2) < 0.5 then
			Measure.mid = true
			Measure.Line(sw / 2, 0, sh, true, Measure.MID)
		end
		if math.abs(cy - sh / 2) < 0.5 then
			Measure.mid = true
			Measure.Line(0, sh / 2, sw, false, Measure.MID)
		end
	end
	for i = Measure.used + 1, #Measure.lines do
		local line = Measure.lines[i]
		if line.on then
			line.on = false
			line:Hide()
		end
	end
	for i = Measure.said + 1, #Measure.pills do
		local pill = Measure.pills[i]
		if pill.on then
			pill.on = false
			pill:Hide()
		end
	end
	local up = Measure.used > 0
	if Measure.up ~= up then
		Measure.up = up
		Measure.layer:SetShown(up)
	end
end

-- What Measure shows now:
--   lines   how many lines
--   mid     whether a middle line of the screen shows
--   gaps    side -> distance. "LEFT", "RIGHT", "TOP" and "BOTTOM" are the nearest pieces, "SCREEN_LEFT" and so on the
--           edges of the screen.
function HUD.Measured()
	Measure.Lay()
	local gaps = {}
	for i = 1, Measure.said do gaps[Measure.pills[i].side] = Measure.pills[i].gap end
	return { lines = Measure.used, mid = Measure.mid, gaps = gaps }
end

-- Opens or closes Shy's Edit Mode. `along`: the game's Edit Mode is open, so Shy only shows its movers, without its grid
-- and panel.
local function Unlock(on, along)
	-- Updates old saved entries first, because Revert goes back to what is saved when Edit Mode opens.
	if on and not unlocked then Edge.Sweep() end
	unlocked, alongside = on, on and along or false
	if not on then Edge.Later() end
	StopDrag()
	-- Fired before anything is hidden, so that a piece with secure buttons in its box can take them out in time. In combat
	-- the box couldn't be hidden with them, and Edit Mode also closes during PLAYER_REGEN_DISABLED.
	if not on then
		Shy:Fire("SHY_HUD_CLOSING")
		Select(nil)
		Focus.Wait(nil)
		Focus.clicked = nil
	end
	toolbar:SetShown(on and not along)
	watch:SetShown(on)
	watch.flash = nil
	-- The outlines fade in over LINE.FADE seconds.
	watch.fade = on and 0 or nil
	watch.Fade(on and 0 or 1)
	if on then watch.run:Wake() end
	-- The grid and the chip are created a little after opening, so that neither opening nor the first drag stutters.
	if on and not along and Shy.Grid and Shy.Grid.Warm then Shy.Grid.Warm() end
	if on and not Plate.chip and not Plate.chipSoon then
		Plate.chipSoon = true
		C_Timer.After(Plate.CHIP.soon, function()
			Plate.chipSoon = false
			if not unlocked then return end
			Plate.MakeChip()
			-- The tables a drag fills with the measurements of the other pieces.
			for i = #Hand.others + 1, #boxes do Hand.others[i] = Hand.Entry() end
			-- Lines and numbers for the distances. Measure.Lay hides them again.
			Measure.used, Measure.said = 0, 0
			for i = 1, Measure.MOST do
				Measure.Line(0, 0, 1, false, Measure.NEAR)
				Measure.Say(0, 0, i)
			end
			Measure.Lay()
		end)
	end
	if on then
		for _, box in ipairs(boxes) do watch.Hook(box) end
		if not watch.slow then
			watch.slow = true
			C_Timer.After(watch.SLOW, watch.Slow)
		end
	else
		watch.Forget()
	end
	watch.Units(on)
	if on then watch:RegisterEvent("GLOBAL_MOUSE_DOWN") else watch:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
	if not on and HUD.bare then
		HUD.bare = nil
		Shy:Fire("SHY_HUD_BARE", false)
	end
	Samples.Mode()
	for _, box in ipairs(boxes) do
		StepDown(box, on)
		if not on then box.found = nil end
		HUD.Update(box)
	end
	if not on then Show.only = nil end
	-- Before SHY_HUD_LAYOUT, because its listeners measure the screen.
	Samples.Look()
	ShowMovers()
	-- When closing, Plate.Lay hides all names at once.
	if on then Plate.Dirty() else Plate.Lay() end
	HUD.keys:SetShown(on)
	Shy:Fire("SHY_HUD_LAYOUT", on)
	if on and not along then Bar.Look() end   -- after all boxes show
end

function HUD.Switched(box)
	Shy:Fire("SHY_SWITCH", box.id)
end

-- Fired when a piece was turned on or off, in its panel or in Settings. No id: all pieces with a switch.
Shy:On("SHY_SWITCH", function(id)
	for _, box in ipairs(boxes) do
		if box.switch and (id == nil or box.id == id) then
			Look(box)
			Samples.Follow(box)
			HUD.Update(box)
		end
	end
end)

function HUD.SetUnlocked(on)
	if on and InCombatLockdown() then
		core:Print("you can't move your pieces in a fight.")
		return
	end
	if on and EditModeManagerFrame:IsEditModeActive() then return end   -- the movers show already
	on = on and true or false
	if on == unlocked and not alongside then return end
	if on and SettingsPanel:IsShown() then SettingsPanel:Close(true) end
	Unlock(on, false)
end

-- Deletes the saved positions and sizes of all pieces except windows.
function HUD.ResetAll()
	local kept = {}
	for _, box in ipairs(boxes) do
		if box.window then kept[box.id] = Saved(box) end
	end
	-- Emptied and not replaced, because the active layout uses this same table (Editor.lua).
	wipe(core.db.hud)
	for id, saved in pairs(kept) do core.db.hud[id] = saved end
	for _, box in ipairs(boxes) do
		HUD.Apply(box)
		if box.mover then Look(box) end
	end
	Changed(nil, "reset everything")
	Bar.Readout()
end

-- Bar is the panel of Edit Mode. LayoutBar.lua fills it and provides these functions:
--   Bar.Saved()     the table its position is saved in
--   Bar.Place()     places it
--   Bar.Lay()       lays out what is on it
--   Bar.Readout()   updates what it says about the picked piece
Bar.frame, Bar.bare = toolbar, true
function Bar.Readout() end

function Bar.Look()
	if Bar.Lay then Bar.Lay() end
	Bar.Readout()
	if Bar.Place then Bar.Place() end
end

Bar.driver = CreateFrame("Frame")
function Bar.Drop()
	Bar.driver:UnregisterEvent("GLOBAL_MOUSE_UP")
	if not Bar.moving then return end
	Bar.moving = nil
	toolbar:StopMovingOrSizing()
	toolbar:SetUserPlaced(false)
	if not Bar.Saved then return end
	local saved = Bar.Saved()
	saved.x = toolbar:GetCenter()
	saved.top = toolbar:GetTop()
	Bar.Place()
end
-- GLOBAL_MOUSE_UP, because a dragged frame sometimes gets no OnMouseUp in this client.
Bar.driver:SetScript("OnEvent", Bar.Drop)

-- Makes a frame drag the panel. A right click on it puts the panel back in its default place.
function Bar.Grip(frame)
	frame:EnableMouse(true)
	frame:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		Bar.moving = true
		toolbar:StartMoving()
		Bar.driver:RegisterEvent("GLOBAL_MOUSE_UP")
	end)
	frame:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			Bar.Drop()
		elseif button == "RightButton" and Bar.Saved then
			local saved = Bar.Saved()
			saved.x, saved.top = nil, nil
			Bar.Place()
		end
	end)
end
Bar.Grip(toolbar)
HUD.Bar = Bar

-- Functions of this file for the other HUD files (PiecePanel.lua, Grip.lua, Editor.lua...). Other addons use HUD.*.
HUD.Act = {
	Scalable = Scalable, IsLocked = Held, SetScale = SetScale, ResetScale = ResetScale, Outline = Outline,
	Center = Center, Nudge = Nudge, Select = Select, Look = Look,
	Selected = function() return selected end,
	-- A click on the picked piece picks the one below it, but only after the time for a double click has passed. Waited
	-- ends that time now. Once forgets the last click, so the next one is no double click.
	Waited = function()
		local w = Focus.waiter
		if w and w:IsShown() then w:GetScript("OnUpdate")(w, Focus.TWICE) end
	end,
	Once = function() Focus.clicked = nil end,
	-- Whether a piece is pressed and the mouse hasn't moved far enough for a drag.
	Pressed = function() return pending ~= nil end,
	-- Puts all outlines above their pieces now. Normally that is spread over several frames.
	Over = function()
		for _, box in ipairs(boxes) do
			if box.mover and box.mover:IsShown() then Focus.Over(box, true) end
		end
		Focus.Nest(true)
	end,
	-- The scale of a piece the player hasn't scaled.
	Base = function(box) return box.foreign and (box.homeScale or 1) or box.givenScale or 1 end,
	Rect = Rect, Place = Place, Remember = Remember, Keep = Keep, Reach = Reach, Busy = Busy, Active = Active, Face = Face,
	Rescale = Rescale, ResetSize = ResetSize,
	-- How far each gliding piece is from its real place. Glide.lua writes it, Rect takes it off.
	Shifts = Hand.shift, Hand = Hand,
	-- A piece's position as text. For a dragged piece the seat it would take, or why there is none.
	Where = function(box) return Plate.Where(box) end,
	-- Whether a seat is about to be previewed, while the piece is held near it (Hand.Waited).
	Waiting = function() return Hand.wait:Awake() end,
	Docked = function(box) return DockSide(box) ~= nil end,
	-- Whether the outline of a seat shows, and whether the side of its host is lit.
	Shown = function() return seat.up == true, join.up == true end,
	-- The outline where the dragged piece would land (left, bottom, width, height), then the positions of the vertical
	-- and the horizontal guide. nil for what isn't there.
	Marks = function()
		local x, y = guideV.up and guideV.at or nil, guideH.up and guideH.at or nil
		if not seat.up then return nil, nil, nil, nil, x, y end
		return seat.ml, seat.mb, seat.mw, seat.mh, x, y
	end,
	-- The edge of a docked box that faces its host, like "TOP" for a box below it. nil if it isn't docked.
	Facing = function(box)
		local side = DockSide(box) and (box.dockedOn or DockSide(box))
		return side and OTHER_SIDE[side] or nil
	end,
	-- Undocks a box without moving it, for a handle that pulls the edge facing the host. A box that was as wide as its
	-- host goes back to its normal width and keeps its left edge.
	Undock = function(box)
		if not DockSide(box) then return end
		local own = not box.foreign and HUD.DockWide(box) and HUD.OwnWidth and HUD.OwnWidth(box)
		local left, bottom = Rect(box)
		Loosen(box)
		box.alongNow = nil
		if own then HUD.Resize(box, own, box:GetHeight()) end
		if left then Place(box, left, bottom) end
	end,
	-- Places a docked box while a handle resizes it. left, bottom, width and height are the rect it should have.
	--   byLeft, byTop   the handle moves the left or top edge, so the other edge stays still along the host's side
	--   done            the handle was released: saves which edge it lines up with, and its offset
	HoldDocked = function(box, left, bottom, width, height, byLeft, byTop, done)
		local host, side = Host(box), box.dockedOn
		local hl, hb, hw, hh
		if host then hl, hb, hw, hh = Rect(HostFace(box.dockedBy or host, box)) end
		if hl and side then
			local edge, off
			if UPRIGHT[side] then
				edge = byTop and "BOTTOM" or "TOP"
				off = edge == "TOP" and (bottom + height) - (hb + hh) or bottom - hb
			else
				edge = byLeft and "RIGHT" or "LEFT"
				off = edge == "LEFT" and left - hl or (left + width) - (hl + hw)
			end
			box.alongNow = { edge, off }
		end
		if done then
			local along = box.alongNow
			box.alongNow = nil
			if along then
				along[2] = math.abs(along[2]) < 0.5 and 0 or along[2]
				Keep(box).along = along
			end
		end
		HUD.Apply(box)
	end,
	HasSize = function(box)
		local saved = Saved(box)
		return saved ~= nil and saved.w ~= nil
	end,
	ResetPosition = function(box)
		local saved = Saved(box)
		if saved then
			saved.x, saved.y, saved.top, saved.foot, saved.off = nil, nil, nil, nil, nil
			saved.dock, saved.dockTo, saved.along, saved.snug, saved.order = nil, nil, nil, nil, nil
			Edge.Drop(saved)
		end
		Tidy(box)
		HUD.Apply(box)
		Look(box)
		Told.Moved(box)
	end,
	-- Fires SHY_HUD_MOVED if the box has moved since the last time.
	Moved = Told.Moved,
	Menu = function(box, owner, row) OpenMenu(box, owner, box.menu, row) end,
	-- For the drag handle in Grip.lua: a left press on it, and its release.
	Press = Header.Take, LetGo = StopDrag,
	-- Places all boxes again after core.db.hud was replaced or changed as a whole.
	ApplyAll = function()
		Told.ForgetAll()
		for _, box in ipairs(boxes) do
			HUD.Apply(box)
			if box.mover then Look(box) end
		end
		if HUD.Undo then HUD.Undo.Restart() end
		Bar.Readout()
	end,
	-- Movers updates which movers show. Showing says whether a box's mover does.
	Movers = ShowMovers,
	Showing = function(box) return box.mover ~= nil and MoverShown(box) end,
}

-- Lights up one piece with a few words on it, for picking another piece in Match.lua. nil turns it off.
function HUD.Light(box, words)
	watch.flash = nil
	local left, bottom, width, height
	if box then left, bottom, width, height = Rect(Face(box)) end
	if not left then
		guides.Lit(seat, false)
		return
	end
	Mark(seat, left, bottom, width, height, words)
end

-- Shows a piece in Edit Mode even if its group is off. Returns whether it shows now.
function Show.Bring(box)
	if not (box and box.mover and unlocked) then return false end
	if MoverShown(box) then return true end
	box.found = true
	Show.Follow(box)
	ShowMovers()
	if MoverShown(box) then return true end
	box.found = nil
	Show.Follow(box)
	return false
end

-- Opens Edit Mode for one piece (a box or its id): shows it, picks it and flashes it twice. If this call opens Edit
-- Mode, the groups stay hidden (HUD.Only). Returns whether Edit Mode is open, and the box if it could be picked. A
-- window can't be, nor a piece that another one moves.
function HUD.OpenAt(box, words)
	if type(box) == "string" then box = HUD.Find(box) end
	if not unlocked then
		Show.only = (box ~= nil and box.mover ~= nil) or nil
		HUD.SetUnlocked(true)
	end
	if not unlocked then
		Show.only = nil
		return false
	end
	if not Show.Bring(box) then
		if Show.only then
			Show.only = nil
			Show.Changed()
		end
		return true, nil
	end
	Select(box)
	HUD.Light(box, words)
	watch.flash = { box = box, words = words, at = 0, step = 0 }
	watch.run:Wake()
	return true, box
end

-- The same for an addon: opens on its piece `id`, or without one, on its first piece that shows or can show.
function HUD.OpenFor(addon, id)
	if not unlocked then
		Show.only = true
		HUD.SetUnlocked(true)
	end
	if not unlocked then
		Show.only = nil
		return false
	end
	local box = id and HUD.Find(id) or nil
	if not Show.Bring(box) then
		box = nil
		for _, other in ipairs(boxes) do
			if not box and other.addon == addon and other.mover and MoverShown(other) then box = other end
		end
		for _, other in ipairs(boxes) do
			if not box and other.addon == addon and Show.Bring(other) then box = other end
		end
	end
	return HUD.OpenAt(box)
end

-- Whether an addon has a piece for Edit Mode, so that its Position row in Settings makes sense. False if all its pieces
-- are windows or moved by their header. True if it hasn't made any yet.
function HUD.Arranges(addon)
	local any = false
	for _, box in ipairs(boxes) do
		if box.addon == addon then
			if not box.window and not box.ownDrag then return true end
			any = true
		end
	end
	return not any
end

function HUD.HasSize(box) return HUD.Act.HasSize(box) end

-- The game's Edit Mode and taint
-- Opening the game's Edit Mode from addon code would taint it. So Shy's "Edit Mode" buttons put one secure button (the
-- key) over themselves while the mouse is on them, and that runs /editmode. The key is a child of UIParent and placed by
-- coordinates. Anchored or parented to the button it would make the button's window protected. In combat it is hidden,
-- and the button's normal click runs instead.
-- After addon code has applied a game layout, the game's Edit Mode is tainted until the next reload. When opened then it
-- fails, because it may not clear the target or read secret values. So until that reload, Shy's buttons open Shy's Edit
-- Mode or reload the UI, and so does the button in the game menu.
--   Shy.HUD.WroteEditMode()     has to be called after applying a layout from addon code
--   Shy.HUD.EditModeWritten()   whether that has happened since the last reload
--   Shy.HUD.EditModeUsable()    whether the game's Edit Mode can be opened now

-- Whether Shy's buttons open Shy's Edit Mode: once the character is set up, unless the player chose the game's in
-- Settings.
function HUD.Ours()
	return not Shy.Bare() and core.db ~= nil and core.db.editMode ~= "game"
end

HUD.RELOAD_FIRST = { "Reload first", "Trying layouts changed Edit Mode. It opens again after a reload." }
function HUD.WroteEditMode() HUD.written = true end
function HUD.EditModeWritten() return HUD.written == true end
function HUD.EditModeUsable()
	return not HUD.EditModeWritten() and EditModeManagerFrame:CanEnterEditMode() == true
end

-- Saving and switching game layouts
-- Shy code has to use these functions instead of C_EditMode. During those calls the game lays out its Edit Mode frames
-- again (EDIT_MODE_LAYOUTS_UPDATED), so everything it sets on them is tainted. The gamepad action bars keep such fields
-- (showHighlight, showButtonIcons) and read them whenever a window, the map or a chat line takes the gamepad or gives it
-- back. The game then blocks them until a reload: "ShyCore is not allowed to call SetPreferredGamepadInteractTarget()".
-- So in gamepad mode each write asks for a reload. Outside of gamepad mode those bars don't show, and switching to it
-- reloads anyway.
-- For the same reason nothing in gamepad mode should write a layout if it can be avoided. Theirs.lua saves the places of
-- game frames with Shy's, and PadScreen.lua only moves Shy's pieces.
--   Shy.HUD.SaveLayouts(info)       C_EditMode.SaveLayouts
--   Shy.HUD.SetActiveLayout(index)  C_EditMode.SetActiveLayout
--   Shy.HUD.Through(index)          another layout to switch to first, see below
--   Shy.HUD.PadHolds()              whether it is gamepad mode, so places are saved by Shy and not in a game layout
HUD.PAD_RELOAD = "That changed the game's layout. On a gamepad, a reload keeps your buttons working."
function HUD.PadHolds()
	local UI = Shy.UI
	return UI ~= nil and UI.PadOn ~= nil and UI.PadOn() == true
end
local function LaidByUs()
	if HUD.PadHolds() and Shy.Reload then Shy.Reload(HUD.PAD_RELOAD, nil, "hud: pad layouts") end
end
-- The game does nothing when told to switch to the layout it is on. To make it lay out its frames again, switch to the
-- one this returns and back. It is one of the game's presets for the current input: Gamepad in gamepad mode, else Modern
-- or Classic. Only for the Gamepad layout itself there is no other one, so that goes through Modern.
function HUD.Through(index)
	local pad = Enum.EditModePresetLayouts and Enum.EditModePresetLayouts.Gamepad
	if pad ~= nil and HUD.PadHolds() and index ~= pad + 1 then return pad + 1 end
	return index == 1 and 2 or 1
end
-- Shy.Errors.laying is true during the call, see FromLayout in Errors.lua.
function HUD.SaveLayouts(info)
	local errors = Shy.Errors
	if errors then errors.laying = true end
	C_EditMode.SaveLayouts(info)
	if errors then errors.laying = nil end
	LaidByUs()
end
function HUD.SetActiveLayout(index)
	local errors = Shy.Errors
	if errors then errors.laying = true end
	C_EditMode.SetActiveLayout(index)
	if errors then errors.laying = nil end
	LaidByUs()
end

local function Key()
	if HUD.key then return HUD.key end
	local key = CreateFrame("Button", "ShyLayoutKey", UIParent, "SecureActionButtonTemplate")
	key:SetFrameStrata("FULLSCREEN_DIALOG")
	key:SetFrameLevel(500)
	key:RegisterForClicks("AnyUp", "AnyDown")
	key:SetAttribute("type", "macro")
	key:SetAttribute("macrotext", SLASH_EDITMODE1)
	key:Hide()
	-- Passes hover and press on to the button below, so it looks right. Only for Shy's buttons (key.forward).
	local function Tell(script)
		return function(self, ...)
			local owner = self.forward and self.owner
			local fn = owner and owner:GetScript(script)
			if fn then fn(owner, ...) end
		end
	end
	key:SetScript("OnEnter", function(self, ...)
		Tell("OnEnter")(self, ...)
		if self.reload and not self.before then UI.Tip(self, HUD.RELOAD_FIRST[1], HUD.RELOAD_FIRST[2], { side = "TOP" }) end
	end)
	key:SetScript("OnLeave", function(self)
		Tell("OnLeave")(self)
		UI.TipHide(self)
		self.owner, self.before = nil, nil
		if not InCombatLockdown() then self:Hide() end
	end)
	key:HookScript("OnMouseDown", Tell("OnMouseDown"))
	key:HookScript("OnMouseUp", Tell("OnMouseUp"))
	key:SetScript("PreClick", function(self, _, down)
		-- key.before (HUD.ReloadKey) runs once, on the press or the release, whichever comes first. HoldReload keeps it from
		-- opening the reload panel, because this click reloads. If it returns false, this click does nothing.
		local before = self.before
		if before then
			self.before = nil
			Shy.HoldReload(true)
			local ok = before() ~= false
			Shy.HoldReload(false)
			if not ok then self:SetAttribute("type", nil) end
		end
		if down or self.reload then return end
		if SettingsPanel:IsShown() then SettingsPanel:Close(true) end
		if unlocked and not alongside then Unlock(false) end
	end)
	HUD.key = key
	return key
end

-- Puts the key over `button`. reload: it reloads instead of opening the game's Edit Mode. forward: passes hover and
-- press on, only for Shy's buttons.
local function Lay(button, reload, forward)
	local left, bottom, width, height = button:GetLeft(), button:GetBottom(), button:GetWidth(), button:GetHeight()
	if not left then return end
	local key, s = Key(), button:GetEffectiveScale() / UIParent:GetEffectiveScale()
	key.owner, key.reload, key.forward, key.before = button, reload, forward, nil
	-- PreClick removes the type if `before` returned false.
	key:SetAttribute("type", "macro")
	key:SetAttribute("macrotext", reload and SLASH_RELOAD1 or SLASH_EDITMODE1)
	key:ClearAllPoints()
	key:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
	key:SetSize(width * s, height * s)
	key:Show()   -- it is under the mouse now, so it gets OnEnter
end

-- Lets a Shy button open the game's Edit Mode. reload: while that is tainted, a click reloads. Otherwise the button's
-- normal click runs then, which opens Shy's Edit Mode.
function HUD.EditModeKey(button, reload)
	local function Ready(self)
		-- With Shy's Edit Mode the normal click is enough.
		if InCombatLockdown() or HUD.Ours() then return end
		if HUD.EditModeUsable() then
			Lay(self, false, true)
		elseif reload and HUD.EditModeWritten() then   -- a reload doesn't help if the game itself keeps it closed
			Lay(self, true, true)
		end
	end
	button:HookScript("OnEnter", Ready)
	HUD.PadKey(button, Ready)
end

-- The same for a gamepad, which has no OnEnter. A on the button runs ready(button) and clicks the key through the
-- footer's secure button. If there is no key then, A is a normal click.
function HUD.PadKey(button, ready)
	Shy.UI.PadAction(button, "A", {
		text = "Select",
		secure = function()
			ready(button)
			local key = HUD.key
			if key and key.owner == button and key:IsShown() then return { type = "click", clickbutton = key } end
		end,
		run = function() if button:IsVisible() then button:Click("LeftButton") end end,
	})
end

-- Makes a click on a Shy button reload the UI. Addon code isn't allowed to reload, so the key does it.
--   when()     whether a click should reload now
--   before()   runs on the click, before the reload. false cancels the reload.
-- The button's normal click still runs when there is no key, like in combat. If that click makes when() true, like "Turn
-- all off" that becomes "Reload", the key is placed right away, since there will be no OnEnter.
function HUD.ReloadKey(button, when, before)
	local function Ready(self)
		if InCombatLockdown() or not when() then return end
		Lay(self, true, true)
		if HUD.key then HUD.key.before = before end
	end
	button:HookScript("OnEnter", Ready)
	button:HookScript("OnClick", function(self)
		if self:IsVisible() and self:IsMouseOver() then Ready(self) end
	end)
	HUD.PadKey(button, Ready)
end

-- For the Edit Mode button in the game menu: puts the reload key over it while the game's Edit Mode is tainted. Its
-- scripts are the game's, so they are never called from here.
function HUD.ReloadForEditMode(button)
	button:HookScript("OnEnter", function(self)
		if InCombatLockdown() or not HUD.EditModeWritten() or HUD.Ours() then return end
		if self:GetText() ~= HUD_EDIT_MODE_MENU then return end
		Lay(self, true, false)
	end)
end

-- Creates an "Edit Mode" button for a page or window. reload: see HUD.EditModeKey.
function HUD.LayoutButton(parent, width, text, reload)
	local b = UI.Button(parent, text or "Edit Mode", width, function() HUD.SetUnlocked(true) end)
	HUD.EditModeKey(b, reload)
	return b
end

-- Keys in Edit Mode. The arrow keys move the picked box by 1, with Shift by 10, as in the game's Edit Mode. Escape cancels
-- a drag or closes Shy's Edit Mode, not the game's. Other keys go on to the game. Another file can handle keys first by
-- wrapping HUD.KeyDown(key), which returns true for a key it has used. LayoutBar.lua does so for the other uses of Escape.
local NUDGE = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 }, far = 10 }
local keys = CreateFrame("Frame", nil, UIParent)
keys:SetFrameStrata("FULLSCREEN_DIALOG")
keys:EnableKeyboard(true)
keys:Hide()
keys:SetScript("OnKeyDown", function(self, key)
	local step = NUDGE[key]
	if key == "ESCAPE" and dragging then
		self:SetPropagateKeyboardInput(false)
		Hand.cancel = true
		StopDrag()
	elseif HUD.KeyDown and HUD.KeyDown(key) then
		self:SetPropagateKeyboardInput(false)
	elseif key == "ESCAPE" and not alongside then
		self:SetPropagateKeyboardInput(false)
		HUD.SetUnlocked(false)
	elseif step and selected then
		self:SetPropagateKeyboardInput(false)
		local by = IsShiftKeyDown() and NUDGE.far or 1
		Nudge(selected, step[1] * by, step[2] * by)
		Measure.Nudged(selected)
	else
		self:SetPropagateKeyboardInput(true)
	end
end)
HUD.keys = keys

-- Shows the screen as it will look in play while Alt is held: hides Shy's panel, grid, outlines and examples. Not
-- during a drag. Fires "SHY_HUD_BARE" (on).
HUD.BARE = { key = "ALT", LALT = true, RALT = true, says = "Hold Alt" }
function HUD.Bare(on)
	on = on and unlocked and not dragging and true or nil
	if HUD.bare == on then return end
	HUD.bare = on
	local out = unlocked and not on
	toolbar:SetShown(out and not alongside)
	Samples.Mode()
	for _, box in ipairs(boxes) do HUD.Update(box) end
	Samples.Look()
	ShowMovers()
	Shy:Fire("SHY_HUD_BARE", on == true)
end
function HUD.IsBare() return HUD.bare == true end
keys:RegisterEvent("MODIFIER_STATE_CHANGED")
keys:SetScript("OnEvent", function(_, _, key, down)
	if unlocked and HUD.BARE[key] then HUD.Bare(down == 1) end
end)

function HUD.IsAlongside() return alongside end

-- The key binding that opens and closes Edit Mode. The names below put it in the game's Key Bindings list. In combat it
-- makes Edit Mode open after combat, and a second press cancels that.
HUD.TOGGLE = "CLICK ShyLayoutToggle:LeftButton"
BINDING_HEADER_SHYUI = B.FAMILY
_G["BINDING_NAME_" .. HUD.TOGGLE] = "Edit Mode"

function HUD.Toggle()
	if alongside then return end   -- the game's Edit Mode is open
	if unlocked then
		HUD.SetUnlocked(false)
	elseif not InCombatLockdown() then
		HUD.SetUnlocked(true)
	elseif HUD.wanted then
		HUD.wanted = nil
		core:Print("Edit Mode stays shut.")
	else
		HUD.wanted = true
		core:Print("Edit Mode opens when the fight ends. Press the key again to call it off.")
	end
end
CreateFrame("Button", "ShyLayoutToggle", UIParent):SetScript("OnClick", function() HUD.Toggle() end)

-- Shy's movers also show while the game's Edit Mode is open.
EventRegistry:RegisterCallback("EditMode.Enter", function()
	if InCombatLockdown() then return end
	if unlocked then Unlock(false) end
	Unlock(true, true)
end, HUD)
EventRegistry:RegisterCallback("EditMode.Exit", function()
	if alongside then Unlock(false) end
end, HUD)

-- Hides all boxes while the world map is maximized. The game puts a black background behind the map, at a low strata, so
-- boxes would show on top of it. Secure boxes are hidden after combat. Fires SHY_HUD_COVERED for addons that draw
-- something that isn't a box.
function HUD.IsCovered() return covered end

local function Covered()
	local map = rawget(_G, "WorldMapFrame")
	local now = map ~= nil and map:IsVisible() == true and map:IsMaximized() == true
	if now == covered then return end
	covered = now
	for _, box in ipairs(boxes) do HUD.Update(box) end
	Shy:Fire("SHY_HUD_COVERED", covered)
end
for _, event in ipairs({ "WorldMapMaximized", "WorldMapMinimized", "WorldMapOnShow", "WorldMapOnHide" }) do
	EventRegistry:RegisterCallback(event, Covered, HUD)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
-- Layouts.lua keeps a copy of the game's layouts. It is cleared here because this frame gets the event before any other
-- frame of Shy.
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:SetScript("OnEvent", function(_, event)
	if event == "EDIT_MODE_LAYOUTS_UPDATED" then
		local layouts = Shy.Layouts
		if layouts and layouts.Stale then layouts.Stale() end
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		Edge.stale = true
		Edge.Later()
		Edge.Fit()
	elseif event == "PLAYER_REGEN_DISABLED" then
		Hand.Fight()
		if unlocked then Unlock(false) end
		if HUD.key then HUD.key:Hide() end
		-- The key frame can also be shown for a drag outside Edit Mode, for Escape.
		if Hand.keyed then
			Hand.keyed = false
			if not unlocked then keys:Hide() end
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if Focus.late then
			for _, e in ipairs(Focus.late) do Focus.Put(e) end
			Focus.late = nil
		end
		if next(waiting) then Hand.Glide(Hand.Flush) end
		-- The Edit Mode key was pressed in combat (HUD.Toggle).
		if HUD.wanted then
			HUD.wanted = nil
			if not UnitIsDeadOrGhost("player") then HUD.SetUnlocked(true) end
		end
	end
end)
